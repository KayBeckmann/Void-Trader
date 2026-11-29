import 'dart:math' as math;

import 'asteroid_field.dart';
import 'celestial_body.dart';
import 'trade_lane.dart';

/// Ein ringförmiger Asteroidengürtel um die Systemmitte.
class AsteroidBelt {
  final double innerRadius;
  final double outerRadius;

  /// Wie viele Asteroiden der Gürtel hat.
  final int count;

  /// Startwert für die Erzeugung (gleicher Seed → gleiche Asteroiden).
  final int seed;

  const AsteroidBelt({required this.innerRadius, required this.outerRadius, required this.count, required this.seed});

  /// Ob der Punkt ([x], [y]) im Gürtel liegt.
  bool contains(double x, double y) {
    final r = math.sqrt(x * x + y * y);
    return r >= innerRadius && r <= outerRadius;
  }
}

/// Art eines Fundorts im All.
enum SiteKind {
  /// Treibendes Wrack — durchsuchen bringt Material und manchmal Module.
  wreck,

  /// Messbare Anomalie — nur mit Tiefenradar sichtbar, Scannen bringt Proben.
  anomaly,
}

/// Ein Fundort im System (Weltraum-Roadmap 29.11.2026, Etappe 3).
class SpaceSite {
  final String id;
  final String name;
  final SiteKind kind;
  final double x;
  final double y;

  const SpaceSite({required this.id, required this.name, required this.kind, required this.x, required this.y});

  /// So nah muss man heran, um zu durchsuchen bzw. zu scannen.
  static const double reach = 100;

  double distanceTo(double px, double py) => math.sqrt((px - x) * (px - x) + (py - y) * (py - y));
}

/// Ein Sternsystem: Himmelskörper und Asteroidengürtel.
class StarSystem {
  final String id;
  final String name;
  final List<CelestialBody> bodies;
  final List<AsteroidBelt> belts;

  /// Reiserouten (Ringketten) zwischen Körpern.
  final List<LaneRoute> routes;

  /// Wracks und Anomalien.
  final List<SpaceSite> sites;

  /// Mitte des Schießstands mit Übungszielen, oder `null`.
  final ({double x, double y})? trainingRange;

  /// Bis hierher reicht das System; weiter draußen zieht der Bordcomputer
  /// das Schiff sanft zurück.
  final double boundaryRadius;

  const StarSystem({
    this.id = 'system',
    required this.name,
    required this.bodies,
    this.belts = const [],
    this.routes = const [],
    this.sites = const [],
    this.trainingRange,
    this.boundaryRadius = 15000,
  });

  /// Der Heimatplanet — genau einer pro Startsystem. Wirft, statt still
  /// `null` zu liefern, wenn ein System diese Regel verletzt.
  CelestialBody get homePlanet => bodies.firstWhere((body) => body.type == CelestialBodyType.homePlanet);

  /// Körper mit der [id], oder `null`.
  CelestialBody? body(String id) {
    for (final body in bodies) {
      if (body.id == id) return body;
    }
    return null;
  }

  Iterable<CelestialBody> get stations => bodies.where((b) => b.type == CelestialBodyType.station);

  /// Der nächste Körper, in dessen [CelestialBody.interactionRadius] der
  /// Punkt liegt, oder `null`.
  CelestialBody? interactableAt(double x, double y) {
    CelestialBody? best;
    var bestDistance = double.infinity;
    for (final body in bodies) {
      if (body.type == CelestialBodyType.star) continue;
      final distance = body.distanceTo(x, y) - body.radius;
      if (body.distanceTo(x, y) <= body.interactionRadius && distance < bestDistance) {
        best = body;
        bestDistance = distance;
      }
    }
    return best;
  }

  /// Baut die Ringketten aller [routes].
  List<TradeLane> buildLanes() => [
    for (final route in routes)
      if (body(route.fromId) case final from?)
        if (body(route.toId) case final to?) TradeLane.between(route, from, to),
  ];

  /// Alle Asteroiden aller Gürtel, ohne die Umgebung von Körpern (Stationen
  /// im Gürtel bleiben frei anfliegbar) und ohne die Reiserouten.
  List<Asteroid> generateAsteroids() {
    final lanes = buildLanes();
    return [
      for (final belt in belts)
        ...generateBeltAsteroids(
          belt,
          keepClear: [
            for (final b in bodies) (x: b.x, y: b.y, radius: b.radius + 260),
            for (final site in sites) (x: site.x, y: site.y, radius: 180.0),
          ],
          keepClearOf: (x, y) => lanes.any((lane) => lane.distanceTo(x, y) < 220),
        ),
    ];
  }
}

/// Das Startsystem (Weltraum-Roadmap 29.11.2026): Sonne, Heimatwelt mit
/// Handelsstation, vier weitere Planeten, ein Gasriese mit zwei Monden, ein
/// Asteroidengürtel mit Außenposten und das Sternentor am Rand.
const starterSystem = StarSystem(
  id: 'kepler-9',
  name: 'Kepler-9-System',
  boundaryRadius: 15000,
  belts: [AsteroidBelt(innerRadius: 5700, outerRadius: 6700, count: 460, seed: 9)],
  trainingRange: (x: 3700, y: 1300),
  sites: [
    SpaceSite(id: 'wreck-belt', name: 'Frachterwrack', kind: SiteKind.wreck, x: -5900, y: 1500),
    SpaceSite(id: 'wreck-ignis', name: 'Ausgebranntes Wrack', kind: SiteKind.wreck, x: -1750, y: -950),
    SpaceSite(id: 'wreck-sandor', name: 'Bergungsschiff', kind: SiteKind.wreck, x: 4750, y: -3450),
    SpaceSite(id: 'wreck-titanor', name: 'Gasfrachter', kind: SiteKind.wreck, x: 9300, y: 3350),
    SpaceSite(id: 'wreck-glacis', name: 'Eisbrecher-Wrack', kind: SiteKind.wreck, x: -10150, y: 4250),
    SpaceSite(id: 'anomaly-corona', name: 'Koronaflimmern', kind: SiteKind.anomaly, x: 650, y: -700),
    SpaceSite(id: 'anomaly-belt', name: 'Gravitationsknoten', kind: SiteKind.anomaly, x: 6150, y: -1300),
    SpaceSite(id: 'anomaly-edge', name: 'Signal vom Rand', kind: SiteKind.anomaly, x: -6200, y: -11200),
  ],
  routes: [
    LaneRoute(id: 'sandor-route', name: 'Sandor-Route', fromId: 'trading-station', toId: 'sandor'),
    LaneRoute(id: 'belt-route', name: 'Gürtel-Route', fromId: 'trading-station', toId: 'outpost-station'),
    LaneRoute(id: 'titanor-route', name: 'Titanor-Route', fromId: 'trading-station', toId: 'titanor'),
    LaneRoute(id: 'gate-route', name: 'Tor-Route', fromId: 'titanor', toId: 'stargate'),
    LaneRoute(id: 'ferrum-route', name: 'Ferrum-Route', fromId: 'home-planet', toId: 'ferrum'),
    LaneRoute(id: 'glacis-route', name: 'Glacis-Route', fromId: 'outpost-station', toId: 'glacis'),
  ],
  bodies: [
    CelestialBody(
      id: 'kepler-9',
      name: 'Kepler-9',
      type: CelestialBodyType.star,
      x: 0,
      y: 0,
      radius: 170,
      description: 'Gelber Zwergstern',
    ),
    CelestialBody(
      id: 'ignis',
      name: 'Ignis',
      type: CelestialBodyType.planet,
      kind: PlanetKind.volcanic,
      x: -1350,
      y: -520,
      radius: 38,
      description: 'Vulkanwelt nahe der Sonne',
    ),
    CelestialBody(
      id: 'home-planet',
      name: 'Heimatwelt',
      type: CelestialBodyType.homePlanet,
      kind: PlanetKind.terran,
      x: 2600,
      y: 420,
      radius: 56,
      description: 'Dein Startdorf',
    ),
    CelestialBody(
      id: 'trading-station',
      name: 'Handelsstation Kepler',
      type: CelestialBodyType.station,
      x: 3060,
      y: 120,
      radius: 44,
      description: 'Großer Markt, Treibstoff, Ausrüster',
    ),
    CelestialBody(
      id: 'ferrum',
      name: 'Ferrum',
      type: CelestialBodyType.planet,
      kind: PlanetKind.rocky,
      x: -1500,
      y: 3300,
      radius: 44,
      description: 'Kraterwelt, reich an Erz',
    ),
    CelestialBody(
      id: 'sandor',
      name: 'Sandor',
      type: CelestialBodyType.planet,
      kind: PlanetKind.desert,
      x: 4300,
      y: -3000,
      radius: 50,
      description: 'Wüstenplanet',
    ),
    CelestialBody(
      id: 'outpost-station',
      name: 'Außenposten Gürtel',
      type: CelestialBodyType.station,
      x: -4300,
      y: -4400,
      radius: 40,
      variant: 1,
      description: 'Bergbau-Außenposten: kauft Erz und Kristall, braucht Nahrung',
    ),
    CelestialBody(
      id: 'titanor',
      name: 'Titanor',
      type: CelestialBodyType.gasGiant,
      kind: PlanetKind.gas,
      x: 8800,
      y: 3000,
      radius: 150,
      description: 'Gasriese',
    ),
    CelestialBody(
      id: 'lyra',
      name: 'Lyra',
      type: CelestialBodyType.moon,
      kind: PlanetKind.rocky,
      x: 9200,
      y: 2700,
      radius: 22,
      description: 'Mond des Titanor',
    ),
    CelestialBody(
      id: 'mira',
      name: 'Mira',
      type: CelestialBodyType.moon,
      kind: PlanetKind.ice,
      x: 8470,
      y: 3430,
      radius: 18,
      description: 'Eismond des Titanor',
    ),
    CelestialBody(
      id: 'glacis',
      name: 'Glacis',
      type: CelestialBodyType.planet,
      kind: PlanetKind.ice,
      x: -9600,
      y: 4600,
      radius: 46,
      description: 'Eisplanet am Rand',
    ),
    CelestialBody(
      id: 'stargate',
      name: 'Sternentor',
      type: CelestialBodyType.stargate,
      x: 11800,
      y: -7200,
      radius: 70,
      description: 'Tor zu anderen Systemen',
    ),
  ],
);
