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

  /// Sekunden für eine Umdrehung des Gürtels; `null`: steht still.
  final double? period;

  const AsteroidBelt({required this.innerRadius, required this.outerRadius, required this.count, required this.seed, this.period});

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

/// Ein Fundort im System (Weltraum-Roadmap 29.11.2026, Etappe 3). Wracks
/// und Anomalien treiben auf eigenen Bahnen (Kays Wunsch 30.11.2026).
class SpaceSite implements Orbiting {
  final String id;
  final String name;
  final SiteKind kind;

  @override
  final double startX;
  @override
  final double startY;
  @override
  final String? orbitsAround;
  @override
  final double? orbitPeriod;

  /// Aktuelle Position.
  double x;
  double y;

  SpaceSite({required this.id, required this.name, required this.kind, required this.x, required this.y, this.orbitsAround, this.orbitPeriod})
    : startX = x,
      startY = y;

  /// So nah muss man heran, um zu durchsuchen bzw. zu scannen.
  static const double reach = 100;

  double distanceTo(double px, double py) => math.sqrt((px - x) * (px - x) + (py - y) * (py - y));
}

/// Ein Sternsystem: Himmelskörper, Asteroidengürtel, Reiserouten und
/// Fundorte. Körper und Fundorte kreisen; [advanceTo] stellt sie auf die
/// Systemzeit.
class StarSystem {
  final String id;
  final String name;
  final List<CelestialBody> bodies;
  final List<AsteroidBelt> belts;

  /// Ringbahnen (innen nach außen); Speichen verbinden benachbarte Ringe.
  final List<OrbitLaneSpec> laneRings;

  /// Zu diesen Körpern (Sternentoren) führt je eine Tor-Route vom
  /// äußersten Ring.
  final List<String> gateLanesTo;

  /// Wracks und Anomalien.
  final List<SpaceSite> sites;

  /// Mitte des Schießstands mit Übungszielen, oder `null`. Er steht fest
  /// zwischen den Bahnen von Ferrum und Sandor.
  final ({double x, double y})? trainingRange;

  /// Bis hierher reicht das System; weiter draußen zieht der Bordcomputer
  /// das Schiff sanft zurück.
  final double boundaryRadius;

  /// Systemzeit in Sekunden (Stand der Umläufe).
  double time = 0;

  /// Brüchige Infrastruktur: ausgefallene Ausstiege und unterbrochene
  /// Abschnitte der Reiserouten (siehe [LaneNetwork.brokenExits]).
  final Set<String> brokenExits;
  final Set<String> brokenSegments;

  StarSystem({
    this.id = 'system',
    required this.name,
    required this.bodies,
    this.belts = const [],
    this.laneRings = const [],
    this.gateLanesTo = const [],
    this.sites = const [],
    this.trainingRange,
    this.boundaryRadius = 15000,
    Set<String>? brokenExits,
    Set<String>? brokenSegments,
  }) : brokenExits = brokenExits ?? {},
       brokenSegments = brokenSegments ?? {};

  /// Der Heimatplanet — genau einer pro Startsystem. Wirft, statt still
  /// `null` zu liefern, wenn ein System diese Regel verletzt.
  CelestialBody get homePlanet => bodies.firstWhere((body) => body.type == CelestialBodyType.homePlanet);

  /// Der Heimatplanet, falls das System einen hat (nur das Startsystem).
  CelestialBody? get homePlanetOrNull {
    for (final body in bodies) {
      if (body.type == CelestialBodyType.homePlanet) return body;
    }
    return null;
  }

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

  /// Position von [object] zur Zeit [t] (Sekunden).
  ({double x, double y}) positionAt(Orbiting object, double t) {
    final parentId = object.orbitsAround;
    final parent = parentId == null ? null : body(parentId);
    final center = parent == null ? (x: 0.0, y: 0.0) : positionAt(parent, t);
    final period = object.orbitPeriod;
    if (period == null) {
      if (parent == null) return (x: object.startX, y: object.startY);
      return (x: center.x + object.startX - parent.startX, y: center.y + object.startY - parent.startY);
    }
    final dx = object.startX - (parent?.startX ?? 0);
    final dy = object.startY - (parent?.startY ?? 0);
    final a = 2 * math.pi * t / period;
    final cos = math.cos(a), sin = math.sin(a);
    return (x: center.x + dx * cos - dy * sin, y: center.y + dx * sin + dy * cos);
  }

  /// Stellt alle Körper und Fundorte auf die Zeit [t].
  void advanceTo(double t) {
    time = t;
    for (final body in bodies) {
      final p = positionAt(body, t);
      body
        ..x = p.x
        ..y = p.y;
    }
    for (final site in sites) {
      final p = positionAt(site, t);
      site
        ..x = p.x
        ..y = p.y;
    }
  }

  /// Baut das Netz aus Ringbahnen und Speichen.
  LaneNetwork buildLanes() {
    return LaneNetwork.build(
      laneRings,
      gates: [
        for (final id in gateLanesTo)
          if (body(id) case final gate?) (id: gate.id, x: gate.startX, y: gate.startY, radius: gate.radius, name: gate.name),
      ],
      brokenExits: brokenExits,
      brokenSegments: brokenSegments,
    );
  }

  /// Alle Asteroiden aller Gürtel, ohne die Umgebung von Körpern (Stationen
  /// im Gürtel bleiben frei anfliegbar) und ohne die Ringbahnen. Die
  /// Ringbahnen sind Kreise um die Sonne — die Lücke bleibt frei, auch wenn
  /// sich der Gürtel dreht.
  List<Asteroid> generateAsteroids() => [
    for (final belt in belts)
      ...generateBeltAsteroids(
        belt,
        keepClear: [
          for (final b in bodies) (x: b.startX, y: b.startY, radius: b.radius + 260),
          for (final site in sites) (x: site.startX, y: site.startY, radius: 180.0),
        ],
        keepClearOf: (x, y) {
          final r = math.sqrt(x * x + y * y);
          return laneRings.any((ring) => (r - ring.radius).abs() < 220);
        },
      ),
  ];
}

/// Umlaufzeiten im Startsystem (Sekunden, Kays Wahl 30.11.2026: innen rund
/// 8 Minuten, Heimatwelt 20, außen 60).
const double _beltPeriod = 2400;
const double _homePeriod = 1200;

/// Das Startsystem (Weltraum-Roadmap 29.11.2026): Sonne, Heimatwelt mit
/// Handelsstation, vier weitere Planeten, ein Gasriese mit zwei Monden, ein
/// Asteroidengürtel mit Außenposten und das Sternentor am Rand.
///
/// Seit 30.11.2026 kreist alles außer Sonne, Sternentor und Schießstand:
/// Planeten um die Sonne, Monde um Titanor, die Handelsstation bleibt
/// neben der Heimatwelt, Gürtel samt Außenposten dreht sich. Die
/// Positionen unten gelten zur Zeit 0. Jede Umlaufbahn hat eine Ringbahn
/// mit Ausstiegen; Speichen verbinden die Ringe.
StarSystem buildStarterSystem() => StarSystem(
  id: 'kepler-9',
  name: 'Kepler-9-System',
  boundaryRadius: 15000,
  belts: const [AsteroidBelt(innerRadius: 5700, outerRadius: 6700, count: 460, seed: 9, period: _beltPeriod)],
  trainingRange: (x: 3940, y: -2275),
  gateLanesTo: const ['stargate'],
  laneRings: const [
    OrbitLaneSpec(id: 'ignis-ring', name: 'Ignis-Ring', shortName: 'Ignis', radius: 1750),
    // Innen an der Heimatwelt vorbei — außen liegt die Handelsstation.
    OrbitLaneSpec(id: 'home-ring', name: 'Heimat-Ring', shortName: 'Heimat', radius: 2230),
    OrbitLaneSpec(id: 'ferrum-ring', name: 'Ferrum-Ring', shortName: 'Ferrum', radius: 3975),
    OrbitLaneSpec(id: 'sandor-ring', name: 'Sandor-Ring', shortName: 'Sandor', radius: 5590),
    OrbitLaneSpec(id: 'belt-ring', name: 'Gürtel-Ring', shortName: 'Gürtel', radius: 6500),
    // Innen an Titanor vorbei, damit die Monde frei kreisen.
    OrbitLaneSpec(id: 'titanor-ring', name: 'Titanor-Ring', shortName: 'Titanor', radius: 8250),
    OrbitLaneSpec(id: 'glacis-ring', name: 'Glacis-Ring', shortName: 'Glacis', radius: 11150),
  ],
  sites: [
    SpaceSite(id: 'wreck-belt', name: 'Frachterwrack', kind: SiteKind.wreck, x: -5900, y: 1500, orbitPeriod: _beltPeriod),
    SpaceSite(id: 'wreck-ignis', name: 'Ausgebranntes Wrack', kind: SiteKind.wreck, x: -1750, y: -950, orbitPeriod: 720),
    SpaceSite(id: 'wreck-sandor', name: 'Bergungsschiff', kind: SiteKind.wreck, x: 4750, y: -3450, orbitPeriod: _beltPeriod),
    SpaceSite(id: 'wreck-titanor', name: 'Gasfrachter', kind: SiteKind.wreck, x: 9480, y: 3510, orbitsAround: 'titanor', orbitPeriod: 360),
    SpaceSite(id: 'wreck-glacis', name: 'Eisbrecher-Wrack', kind: SiteKind.wreck, x: -9810, y: 4450, orbitsAround: 'glacis', orbitPeriod: 240),
    SpaceSite(id: 'anomaly-corona', name: 'Koronaflimmern', kind: SiteKind.anomaly, x: 650, y: -700, orbitPeriod: 360),
    SpaceSite(id: 'anomaly-belt', name: 'Gravitationsknoten', kind: SiteKind.anomaly, x: 6150, y: -1300, orbitPeriod: _beltPeriod),
    SpaceSite(id: 'anomaly-edge', name: 'Signal vom Rand', kind: SiteKind.anomaly, x: -6200, y: -11200, orbitPeriod: 4500),
  ],
  bodies: [
    CelestialBody(id: 'kepler-9', name: 'Kepler-9', type: CelestialBodyType.star, x: 0, y: 0, radius: 170, description: 'Gelber Zwergstern'),
    CelestialBody(
      id: 'ignis',
      name: 'Ignis',
      type: CelestialBodyType.planet,
      kind: PlanetKind.volcanic,
      x: -1350,
      y: -520,
      radius: 38,
      orbitPeriod: 480,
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
      orbitPeriod: _homePeriod,
      description: 'Dein Startdorf',
    ),
    // Gleiche Umlaufzeit wie die Heimatwelt: die Station bleibt auf
    // derselben Seite neben ihr.
    CelestialBody(
      id: 'trading-station',
      name: 'Handelsstation Kepler',
      type: CelestialBodyType.station,
      x: 3060,
      y: 120,
      radius: 44,
      orbitsAround: 'home-planet',
      orbitPeriod: _homePeriod,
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
      orbitPeriod: 1560,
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
      orbitPeriod: 2040,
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
      orbitPeriod: _beltPeriod,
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
      orbitPeriod: 3000,
      description: 'Gasriese',
    ),
    CelestialBody(
      id: 'lyra',
      name: 'Lyra',
      type: CelestialBodyType.moon,
      kind: PlanetKind.rocky,
      x: 9104,
      y: 2772,
      radius: 22,
      orbitsAround: 'titanor',
      orbitPeriod: 150,
      description: 'Mond des Titanor',
    ),
    CelestialBody(
      id: 'mira',
      name: 'Mira',
      type: CelestialBodyType.moon,
      kind: PlanetKind.ice,
      x: 8404,
      y: 3516,
      radius: 18,
      orbitsAround: 'titanor',
      orbitPeriod: 240,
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
      orbitPeriod: 3600,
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

/// Ein gemeinsames Startsystem zur Zeit 0 — für Nachschlagen und Tests.
/// Das Spiel baut sich mit [buildStarterSystem] ein eigenes, das kreist.
final StarSystem starterSystem = buildStarterSystem();
