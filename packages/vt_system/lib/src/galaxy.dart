import 'dart:math' as math;

import 'celestial_body.dart';
import 'star_system.dart';
import 'trade_lane.dart';

/// Zone eines Systems in der Galaxie (Roadmap Galaxie 01.12.2026).
enum SystemZone {
  /// Das Tutorial-System — weit ab, ohne Rückweg.
  tutorial,

  /// Einer der fünf inneren Systeme der Allianz: volle Infrastruktur.
  alliance,

  /// Freie Systeme rund um den Allianz-Kern: brüchige Infrastruktur.
  free,

  /// Unerkundete Systeme außen: keine Infrastruktur, Spieler bauen selbst.
  unexplored,
}

/// Ein System auf der Galaxiekarte. [x]/[y] sind Kartenkoordinaten
/// (Lichtjahre), [seed] bestimmt den Aufbau des Systems.
class GalaxySystem {
  final String id;
  final String name;
  final SystemZone zone;
  final double x;
  final double y;
  final int seed;

  /// Kurzbeschreibung für die Galaxiekarte.
  final String description;

  /// Rollen der Stationen in dieser Reihenfolge (Allianz-Systeme sind so
  /// von Hand gestaltet); weitere Stationen handeln (`trade`).
  final List<String> stationRoles;

  const GalaxySystem({
    required this.id,
    required this.name,
    required this.zone,
    required this.x,
    required this.y,
    required this.seed,
    this.description = '',
    this.stationRoles = const [],
  });

  double distanceTo(GalaxySystem other) => math.sqrt((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y));
}

/// Die Galaxie: fester Kern aus Allianz- und freien Systemen, dazu
/// unerkundete Systeme aus einem Generator. Gleicher [seed] → gleiche
/// Galaxie für alle Spieler (Kays Entscheidung 01.12.2026, Grundlage für
/// späteren Mehrspieler).
class Galaxy {
  final int seed;
  final List<GalaxySystem> systems;

  /// Torverbindungen (beidseitig).
  final Map<String, Set<String>> _links;

  Galaxy._(this.seed, this.systems, this._links);

  static const int defaultSeed = 9001;

  /// Das Tutorial-System; sein Tor löst den Systemfehler aus.
  static const String tutorialId = 'kepler-9';

  /// Hier landet man nach dem Systemfehler: am Rand des Allianz-Raums.
  static const String arrivalId = 'vesta';

  /// Die fünf Allianz-Systeme, von Hand gestaltet: Charakter und
  /// Stationen (Roadmap Galaxie, Etappe 2).
  static const List<({String name, String description, List<String> roles})> _alliance = [
    (name: 'Vesta', description: 'Grenzsystem der Allianz — Anlaufstelle für Gestrandete', roles: ['trade', 'shipyard', 'agri']),
    (name: 'Aurelia', description: 'Sitz des Allianzrats, größter Handelsplatz', roles: ['trade', 'research', 'trade', 'agri']),
    (name: 'Helion', description: 'Industriesystem mit Werften und Hütten', roles: ['shipyard', 'trade', 'shipyard']),
    (name: 'Castor', description: 'Flottenstützpunkt der Allianz', roles: ['military', 'trade', 'military']),
    (name: 'Meridian', description: 'Forschungssystem am Kern', roles: ['research', 'agri', 'trade']),
  ];
  static const List<String> _freeNames = ['Kessel', 'Dunmore', 'Rost', 'Halde', 'Ashby', 'Tarn', 'Brack', 'Morrow'];

  /// Größter Abstand eines unerkundeten Systems zum nächsten erreichbaren —
  /// so kommt man mit dem kleinsten Sprungantrieb (16 Lj) überall hin.
  static const double maxExplorationStep = 15;

  /// Ringe der unerkundeten Systeme: Abstand zur Mitte und Anzahl.
  static const List<({double radius, int count})> _unexploredRings = [(radius: 33, count: 12), (radius: 45, count: 16)];

  factory Galaxy.standard({int seed = defaultSeed}) {
    final random = math.Random(seed);
    final systems = <GalaxySystem>[];
    final links = <String, Set<String>>{};
    void link(String a, String b) {
      links.putIfAbsent(a, () => {}).add(b);
      links.putIfAbsent(b, () => {}).add(a);
    }

    // Kartenwinkel: 0 = Norden, im Uhrzeigersinn.
    ({double x, double y}) at(double radius, double angle) => (x: math.sin(angle) * radius, y: -math.cos(angle) * radius);

    final alliance = <GalaxySystem>[];
    for (final (i, design) in _alliance.indexed) {
      final p = at(9, 2 * math.pi * i / _alliance.length);
      alliance.add(
        GalaxySystem(
          id: design.name.toLowerCase(),
          name: design.name,
          zone: SystemZone.alliance,
          x: p.x,
          y: p.y,
          seed: seed * 31 + i,
          description: design.description,
          stationRoles: design.roles,
        ),
      );
    }
    for (var i = 0; i < alliance.length; i++) {
      link(alliance[i].id, alliance[(i + 1) % alliance.length].id);
    }

    final free = <GalaxySystem>[];
    for (final (i, name) in _freeNames.indexed) {
      final p = at(22, 2 * math.pi * (i + 0.5) / _freeNames.length);
      free.add(
        GalaxySystem(
          id: name.toLowerCase(),
          name: name,
          zone: SystemZone.free,
          x: p.x,
          y: p.y,
          seed: seed * 37 + i,
          description: 'Freies System — die Infrastruktur verfällt',
          stationRoles: const ['derelict', 'derelict'],
        ),
      );
    }
    for (var i = 0; i < free.length; i++) {
      link(free[i].id, free[(i + 1) % free.length].id);
      final nearest = alliance.reduce((a, b) => a.distanceTo(free[i]) <= b.distanceTo(free[i]) ? a : b);
      link(free[i].id, nearest.id);
    }

    final unexplored = <GalaxySystem>[];
    var number = 100;
    for (final ring in _unexploredRings) {
      for (var i = 0; i < ring.count; i++) {
        final angle = 2 * math.pi * (i + 0.5 + (random.nextDouble() - 0.5) * 0.6) / ring.count;
        var p = at(ring.radius + (random.nextDouble() - 0.5) * 5, angle);
        number += 1 + random.nextInt(90);
        // Mit dem kleinen Sprungantrieb erreichbar: höchstens
        // [maxExplorationStep] vom nächsten schon erreichbaren System.
        final reachable = [...alliance, ...free, ...unexplored];
        final nearest = reachable.reduce((a, b) => (a.x - p.x) * (a.x - p.x) + (a.y - p.y) * (a.y - p.y) <= (b.x - p.x) * (b.x - p.x) + (b.y - p.y) * (b.y - p.y) ? a : b);
        final dx = p.x - nearest.x, dy = p.y - nearest.y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > maxExplorationStep) p = (x: nearest.x + dx / d * maxExplorationStep, y: nearest.y + dy / d * maxExplorationStep);
        unexplored.add(
          GalaxySystem(id: 'ux-$number', name: 'UX-$number', zone: SystemZone.unexplored, x: p.x, y: p.y, seed: seed * 41 + number, description: 'Unerkundet'),
        );
      }
    }

    const tutorial = GalaxySystem(id: tutorialId, name: 'Kepler-9', zone: SystemZone.tutorial, x: 74, y: -58, seed: 9, description: 'Tutorial-System, weit ab');
    systems
      ..add(tutorial)
      ..addAll(alliance)
      ..addAll(free)
      ..addAll(unexplored);
    return Galaxy._(seed, List.unmodifiable(systems), links);
  }

  GalaxySystem? system(String id) {
    for (final system in systems) {
      if (system.id == id) return system;
    }
    return null;
  }

  /// Systeme, in die von [id] aus ein Tor führt.
  List<GalaxySystem> neighbours(String id) => [
    for (final other in _links[id] ?? const <String>{}) ?system(other),
  ];

  bool linked(String a, String b) => _links[a]?.contains(b) ?? false;

  /// Verbindet [a] und [b] durch ein selbst gebautes Tor (Etappe 5).
  void addLink(String a, String b) {
    _links.putIfAbsent(a, () => {}).add(b);
    _links.putIfAbsent(b, () => {}).add(a);
  }

  /// Alle Torverbindungen, jede einmal.
  List<(GalaxySystem, GalaxySystem)> get links => [
    for (final entry in _links.entries)
      for (final other in entry.value)
        if (entry.key.compareTo(other) < 0) (system(entry.key)!, system(other)!),
  ];

  /// Baut das Sternsystem [id] neu (Zeit 0).
  StarSystem build(String id) {
    if (id == tutorialId) return buildStarterSystem();
    final info = system(id);
    if (info == null) throw ArgumentError.value(id, 'id', 'unbekanntes System');
    return generateSystem(info, neighbours(id));
  }
}

String _stationName(String role, String near) => switch (role) {
  'trade' => 'Handelsstation $near',
  'shipyard' => 'Werft $near',
  'military' => 'Garnison $near',
  'research' => 'Forschungsstation $near',
  'agri' => 'Agrarring $near',
  'mining' => 'Außenposten $near',
  _ => 'Station $near',
};

String _stationDescription(String role) => switch (role) {
  'trade' => 'Handel, Treibstoff, Grundausstattung',
  'shipyard' => 'Rümpfe und Module bis Mk II',
  'military' => 'Allianz-Garnison: Waffen und Schilde',
  'research' => 'Radar, Sammler, kauft Kristall',
  'agri' => 'Billige Nahrung',
  'mining' => 'Kauft Erz und Kristall, Bergbau-Module',
  _ => 'Heruntergekommen: teurer Treibstoff, wenig Ware',
};

const List<String> _roman = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];

/// Umlaufzeit (s) für eine Bahn mit Radius [r] — wie im Startsystem: innen
/// rund 8 Minuten, nach außen nach Kepler länger.
double _periodFor(double r) => 480 * math.pow(r / 1750, 1.5).toDouble();

/// Erzeugt ein System aus [info]; [neighbours] bekommen je ein Sternentor
/// am Rand in Richtung ihrer Lage auf der Galaxiekarte.
///
/// - Allianz: jede Umlaufbahn mit Ringbahn, Stationen an jedem zweiten
///   Planeten, Tore mit Tor-Routen.
/// - Frei: Ringbahnen nur an einem Teil der Bahnen, ein bis zwei Stationen.
/// - Unerkundet: keine Ringbahnen, keine Stationen, keine Tore.
StarSystem generateSystem(GalaxySystem info, List<GalaxySystem> neighbours) {
  final random = math.Random(info.seed);
  final id = info.id;
  final zone = info.zone;
  final bodies = <CelestialBody>[];
  final rings = <OrbitLaneSpec>[];
  final belts = <AsteroidBelt>[];
  final sites = <SpaceSite>[];

  final starKinds = ['Gelber Zwergstern', 'Roter Zwergstern', 'Weißer Stern', 'Orangefarbener Stern'];
  bodies.add(
    CelestialBody(
      id: '$id-star',
      name: info.name,
      type: CelestialBodyType.star,
      x: 0,
      y: 0,
      radius: 140 + random.nextInt(60).toDouble(),
      description: starKinds[random.nextInt(starKinds.length)],
    ),
  );

  final planetCount = switch (zone) {
    SystemZone.alliance => 5 + random.nextInt(2),
    SystemZone.free => 4 + random.nextInt(3),
    _ => 3 + random.nextInt(5),
  };
  final beltAt = random.nextDouble() < 0.7 ? 1 + random.nextInt(planetCount - 1) : -1;
  final withRings = zone == SystemZone.alliance || zone == SystemZone.free;
  var stationsLeft = switch (zone) {
    SystemZone.alliance => 99,
    SystemZone.free => 1 + random.nextInt(2),
    _ => 0,
  };
  var orbit = 1700 + random.nextDouble() * 300;
  var stationNumber = 0;
  var roleIndex = 0;
  final roles = info.stationRoles;
  String nextRole() => roleIndex < roles.length ? roles[roleIndex++] : (zone == SystemZone.free ? 'derelict' : 'trade');

  CelestialBody station({required String role, required String near, required double x, required double y, String? orbitsAround, double? period}) {
    stationNumber++;
    return CelestialBody(
      id: '$id-station-$stationNumber',
      name: _stationName(role, near),
      type: CelestialBodyType.station,
      x: x,
      y: y,
      radius: role == 'mining' ? 40 : 44,
      variant: role == 'mining' || role == 'derelict' ? 1 : 0,
      orbitsAround: orbitsAround,
      orbitPeriod: period,
      role: role,
      description: _stationDescription(role),
    );
  }

  ({double x, double y}) place(double radius, double angle) => (x: math.sin(angle) * radius, y: -math.cos(angle) * radius);

  for (var i = 0; i < planetCount; i++) {
    if (i == beltAt) {
      final period = _periodFor(orbit);
      belts.add(AsteroidBelt(innerRadius: orbit - 480, outerRadius: orbit + 480, count: 260 + random.nextInt(180), seed: info.seed * 7 + i, period: period));
      if (withRings) rings.add(OrbitLaneSpec(id: '$id-belt-ring', name: 'Gürtel-Ring', shortName: 'Gürtel', radius: orbit));
      if (stationsLeft > 0 && random.nextBool()) {
        stationsLeft--;
        final p = place(orbit + 250, random.nextDouble() * 2 * math.pi);
        bodies.add(station(role: zone == SystemZone.free ? 'derelict' : 'mining', near: 'Gürtel ${info.name}', x: p.x, y: p.y, period: period));
      }
      orbit += 1700 + random.nextDouble() * 500;
    }

    final outer = i >= planetCount - 2;
    final gas = outer && random.nextDouble() < 0.45;
    final kind = gas
        ? PlanetKind.gas
        : i == 0
        ? (random.nextBool() ? PlanetKind.volcanic : PlanetKind.desert)
        : outer
        ? (random.nextBool() ? PlanetKind.ice : PlanetKind.rocky)
        : const [PlanetKind.terran, PlanetKind.rocky, PlanetKind.desert, PlanetKind.ice][random.nextInt(4)];
    final radius = gas ? 120 + random.nextInt(40).toDouble() : 34 + random.nextInt(22).toDouble();
    final planetId = '$id-p${i + 1}';
    final name = '${info.name} ${_roman[i]}';
    final angle = random.nextDouble() * 2 * math.pi;
    final period = _periodFor(orbit);
    final p = place(orbit, angle);
    bodies.add(
      CelestialBody(
        id: planetId,
        name: name,
        type: gas ? CelestialBodyType.gasGiant : CelestialBodyType.planet,
        kind: kind,
        x: p.x,
        y: p.y,
        radius: radius,
        orbitPeriod: period,
        description: switch (kind) {
          PlanetKind.gas => 'Gasriese',
          PlanetKind.volcanic => 'Vulkanwelt',
          PlanetKind.desert => 'Wüstenplanet',
          PlanetKind.ice => 'Eisplanet',
          PlanetKind.terran => 'Gemäßigte Welt',
          PlanetKind.rocky => 'Felsplanet',
        },
      ),
    );

    // Monde um Gasriesen; die Ringbahn läuft innen an ihnen vorbei.
    var clearance = radius + 230;
    if (gas) {
      final moons = random.nextInt(3);
      for (var m = 0; m < moons; m++) {
        final distance = radius + 150 + m * 110;
        final moonAngle = random.nextDouble() * 2 * math.pi;
        final q = place(distance, moonAngle);
        bodies.add(
          CelestialBody(
            id: '$planetId-m${m + 1}',
            name: '$name-${String.fromCharCode(97 + m)}',
            type: CelestialBodyType.moon,
            kind: random.nextBool() ? PlanetKind.ice : PlanetKind.rocky,
            x: p.x + q.x,
            y: p.y + q.y,
            radius: 18 + random.nextInt(6).toDouble(),
            orbitsAround: planetId,
            orbitPeriod: 150 + m * 90.0,
            description: 'Mond von $name',
          ),
        );
        clearance = distance + 140;
      }
    }

    if (withRings && (zone == SystemZone.alliance || random.nextDouble() < 0.6)) {
      rings.add(OrbitLaneSpec(id: '$planetId-ring', name: '$name-Ring', shortName: name, radius: orbit - clearance));
    }

    // Stationen: Allianz nach dem Entwurf des Systems an den inneren
    // Planeten, frei nur wenige. Gleiche Umlaufzeit wie der Planet — die
    // Station bleibt neben ihm, bei Gasriesen außerhalb der Monde.
    final wantsStation = zone == SystemZone.alliance ? roleIndex < roles.length : random.nextDouble() < 0.5;
    if (stationsLeft > 0 && wantsStation) {
      stationsLeft--;
      final q = place(orbit + math.max(radius + 260, clearance + 120), angle);
      bodies.add(station(role: nextRole(), near: name, x: q.x, y: q.y, orbitsAround: planetId, period: period));
    }
    orbit += (gas ? 2400 : 1500) + random.nextDouble() * 1000;
  }

  // Jedes freie System hat mindestens eine Station — am innersten Planeten.
  if (zone == SystemZone.free && stationNumber == 0) {
    final planet = bodies.firstWhere((b) => b.type == CelestialBodyType.planet);
    final r = math.sqrt(planet.x * planet.x + planet.y * planet.y);
    final q = place(r + planet.radius + 260, math.atan2(planet.x, -planet.y));
    bodies.add(station(role: nextRole(), near: planet.name, x: q.x, y: q.y, orbitsAround: planet.id, period: planet.orbitPeriod));
  }

  // Fundorte: draußen mehr Wracks als im Allianz-Raum.
  final wrecks = switch (zone) {
    SystemZone.alliance => random.nextInt(2),
    SystemZone.free => 2 + random.nextInt(2),
    _ => 1 + random.nextInt(3),
  };
  for (var w = 0; w < wrecks; w++) {
    final r = 2000 + random.nextDouble() * (orbit - 2500);
    final p = place(r, random.nextDouble() * 2 * math.pi);
    sites.add(SpaceSite(id: '$id-wreck-${w + 1}', name: 'Treibendes Wrack', kind: SiteKind.wreck, x: p.x, y: p.y, orbitPeriod: _periodFor(r)));
  }
  if (zone != SystemZone.alliance && random.nextBool()) {
    final r = 2500 + random.nextDouble() * (orbit - 3000);
    final p = place(r, random.nextDouble() * 2 * math.pi);
    sites.add(SpaceSite(id: '$id-anomaly-1', name: 'Unbekanntes Signal', kind: SiteKind.anomaly, x: p.x, y: p.y, orbitPeriod: _periodFor(r)));
  }

  // Tore am Rand, jeweils in Richtung des Nachbarsystems auf der Karte.
  final gateDistance = orbit + 1400;
  final gateIds = <String>[];
  for (final other in neighbours) {
    final angle = math.atan2(other.x - info.x, -(other.y - info.y));
    final p = place(gateDistance, angle);
    final gateId = '$id-gate-${other.id}';
    gateIds.add(gateId);
    bodies.add(
      CelestialBody(
        id: gateId,
        name: 'Tor nach ${other.name}',
        type: CelestialBodyType.stargate,
        x: p.x,
        y: p.y,
        radius: 70,
        leadsTo: other.id,
        description: switch (other.zone) {
          SystemZone.alliance => 'Allianz-Raum',
          SystemZone.free => 'Freies System',
          _ => 'Unbekannt',
        },
      ),
    );
  }

  final system = StarSystem(
    id: id,
    name: '${info.name}-System',
    bodies: bodies,
    belts: belts,
    laneRings: rings..sort((a, b) => a.radius.compareTo(b.radius)),
    gateLanesTo: rings.isEmpty ? const [] : gateIds,
    sites: sites,
    boundaryRadius: gateDistance + 2000,
  );
  if (zone == SystemZone.free) _breakInfrastructure(system, random);
  return system;
}

/// Freie Systeme: Ein Teil der Ausstiege ist ausgefallen, manche Abschnitte
/// sind unterbrochen (Roadmap Galaxie, Etappe 3). Jeder Ring behält
/// mindestens zwei intakte Ausstiege; Tor-Routen bleiben heil.
void _breakInfrastructure(StarSystem system, math.Random random) {
  final network = system.buildLanes();
  final gateNodes = {
    for (final lane in network.lanes)
      if (lane.id.startsWith('gate-route-')) lane.exits.first.node,
  };
  for (final lane in network.lanes) {
    if (lane.id.startsWith('gate-route-')) continue;
    if (lane is RingLane) {
      final candidates = [
        for (final exit in lane.exits)
          if (!gateNodes.contains(exit.node)) exit,
      ]..shuffle(random);
      final broken = (lane.exits.length * (0.2 + random.nextDouble() * 0.2)).round().clamp(0, lane.exits.length - 2);
      for (final exit in candidates.take(broken)) {
        system.brokenExits.add(LaneNetwork.exitKey(lane, exit));
      }
      if (random.nextDouble() < 0.6) system.brokenSegments.add('${lane.id}@${random.nextInt(lane.exits.length)}');
    } else if (random.nextDouble() < 0.25) {
      system.brokenSegments.add('${lane.id}@0');
    }
  }
}
