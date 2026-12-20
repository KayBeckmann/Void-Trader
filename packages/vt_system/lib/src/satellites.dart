import 'dart:math' as math;

import 'celestial_body.dart';
import 'galaxy.dart';
import 'star_system.dart';

enum SatelliteStatus {
  /// Unterwegs durch den Hyperraum.
  travelling,

  /// Im Zielsystem: beobachtet und funkt.
  active,

  /// Verstummt — vermutlich abgeschossen.
  lost,
}

/// Ein Erkundungssatellit (Kays Entscheidung 20.12.2026): springt selbst
/// durch den Hyperraum in genau ein System, deckt es nach und nach auf,
/// bleibt dort als Relais und kann abgeschossen werden.
class Satellite {
  final String id;
  final String systemId;
  final int launchDay;
  final int arrivalDay;
  SatelliteStatus status;

  /// Nächster Körper der Beobachtungsrunde.
  int cursor;
  int? lostDay;

  Satellite({
    required this.id,
    required this.systemId,
    required this.launchDay,
    required this.arrivalDay,
    this.status = SatelliteStatus.travelling,
    this.cursor = 0,
    this.lostDay,
  });

  Map<String, Object?> toJson() => {
    'id': id,
    'system': systemId,
    'launch': launchDay,
    'arrival': arrivalDay,
    'status': status.name,
    'cursor': cursor,
    'lost': lostDay,
  };

  static Satellite? fromJson(Map<String, dynamic> json) {
    final status = SatelliteStatus.values.where((s) => s.name == json['status']).firstOrNull;
    if (json['id'] is! String || json['system'] is! String || status == null) return null;
    return Satellite(
      id: json['id'] as String,
      systemId: json['system'] as String,
      launchDay: (json['launch'] as num? ?? 0).toInt(),
      arrivalDay: (json['arrival'] as num? ?? 0).toInt(),
      status: status,
      cursor: (json['cursor'] as num? ?? 0).toInt(),
      lostDay: (json['lost'] as num?)?.toInt(),
    );
  }
}

/// Was man über ein fremdes System weiß — und von wann. Jeder Körper hat
/// seinen eigenen Stand (Fog of War): Der Satellit sieht nicht alles
/// zugleich.
class SystemIntel {
  /// Körper → Tag der letzten Beobachtung.
  final Map<String, int> seen;

  /// Gescannte Planeten und Monde → Tag des Scans.
  final Map<String, int> scanned;

  SystemIntel({Map<String, int>? seen, Map<String, int>? scanned}) : seen = seen ?? {}, scanned = scanned ?? {};

  /// Tag der jüngsten Meldung, oder `null`.
  int? get lastReport => seen.values.fold<int?>(null, (m, d) => m == null || d > m ? d : m);

  Map<String, Object> toJson() => {'seen': seen, 'scanned': scanned};

  static SystemIntel fromJson(Map<String, dynamic> json) {
    Map<String, int> read(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if (e.key is String && e.value is num) e.key as String: (e.value as num).toInt(),
    };
    return SystemIntel(seen: read(json['seen']), scanned: read(json['scanned']));
  }
}

/// Satelliten und ihre Aufklärung.
class SatelliteNetwork {
  /// Eigene Sprungreichweite eines Satelliten (Lj); dichter Hyperraum auf
  /// der Strecke trägt weiter wie beim Schiff.
  static const double range = 30;

  /// Lichtjahre je Reisetag (mindestens ein Tag).
  static const double lightYearsPerDay = 12;

  /// Körper, die ein Satellit je Tag beobachtet — so ist nie alles auf dem
  /// gleichen Stand.
  static const int observationsPerDay = 3;

  /// Ab so vielen Tagen ohne neue Beobachtung gilt ein Stand als veraltet.
  static const int staleDays = 5;

  final List<Satellite> satellites;
  final Map<String, SystemIntel> intel;
  /// Laufende Nummer für die nächste Satelliten-ID.
  int nextId;

  SatelliteNetwork({List<Satellite>? satellites, Map<String, SystemIntel>? intel, this.nextId = 1})
    : satellites = satellites ?? [],
      intel = intel ?? {};

  static int travelDays(double distance) => math.max(1, (distance / lightYearsPerDay).ceil());

  /// Startet einen Satelliten am Tag [day] nach [target].
  Satellite launch(GalaxySystem from, GalaxySystem target, int day) {
    final satellite = Satellite(id: 'sat-${nextId++}', systemId: target.id, launchDay: day, arrivalDay: day + travelDays(from.distanceTo(target)));
    satellites.add(satellite);
    return satellite;
  }

  Iterable<Satellite> inSystem(String systemId) => satellites.where((s) => s.systemId == systemId);

  /// Ein Satellit, der in [systemId] gerade beobachtet.
  Satellite? activeIn(String systemId) => inSystem(systemId).where((s) => s.status == SatelliteStatus.active).firstOrNull;

  /// Tagesrisiko, abgeschossen zu werden: im Allianz-Raum keines, in freien
  /// Systemen Fraktionen, im unerkundeten Raum Piraten — am meisten in
  /// ihren Verstecken.
  static double lossChance(GalaxySystem system, {bool hideout = false}) => switch (system.zone) {
    SystemZone.tutorial || SystemZone.alliance => 0,
    SystemZone.free => 0.01,
    SystemZone.unexplored => hideout ? 0.08 : 0.03,
  };

  /// Piratenverstecke: das nächste unerkundete System jedes freien Systems
  /// (wie der Piratenverkehr im Hyperraum).
  static Set<String> hideouts(Galaxy galaxy) {
    final unexplored = [for (final s in galaxy.systems) if (s.zone == SystemZone.unexplored) s];
    if (unexplored.isEmpty) return const {};
    return {
      for (final free in galaxy.systems.where((s) => s.zone == SystemZone.free))
        unexplored.reduce((a, b) => a.distanceTo(free) <= b.distanceTo(free) ? a : b).id,
    };
  }

  /// Fester Zufall je Satellit und Tag (0 … 1).
  static double roll(int seed, String satelliteId, int day) {
    var h = seed ^ 0x9e3779b9;
    for (final c in '$satelliteId/$day'.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    h = ((h ^ (h >> 15)) * 0x2c1b3c6d) & 0x7fffffff;
    h = ((h ^ (h >> 12)) * 0x297a2d39) & 0x7fffffff;
    return (h ^ (h >> 15)) / 0x7fffffff;
  }

  /// Körper in Beobachtungsreihenfolge: von außen nach innen (der
  /// Satellit kommt am Rand des Systems an), die Sonne zuerst.
  static List<CelestialBody> observationOrder(StarSystem system) {
    double radius(CelestialBody b) => math.sqrt(b.startX * b.startX + b.startY * b.startY);
    return [
      ...system.bodies.where((b) => b.type == CelestialBodyType.star),
      ...system.bodies.where((b) => b.type != CelestialBodyType.star).toList()..sort((a, b) => radius(b).compareTo(radius(a))),
    ];
  }

  /// Tag [day]: Satelliten kommen an, beobachten je [observationsPerDay]
  /// Körper (Planeten und Monde mit Scan, siehe [scannable]) oder werden
  /// abgeschossen. Gibt zurück, was der Spieler erfahren soll.
  List<SatelliteEvent> advanceDay(
    int day, {
    required Galaxy galaxy,
    required StarSystem Function(String systemId) systemOf,
    required bool Function(CelestialBody body) scannable,
  }) {
    final events = <SatelliteEvent>[];
    final pirateHideouts = hideouts(galaxy);
    for (final satellite in satellites) {
      final info = galaxy.system(satellite.systemId);
      if (info == null || satellite.status == SatelliteStatus.lost) continue;
      if (satellite.status == SatelliteStatus.travelling) {
        if (day < satellite.arrivalDay) continue;
        satellite.status = SatelliteStatus.active;
        events.add((kind: SatelliteEventKind.arrived, satellite: satellite));
      } else if (roll(galaxy.seed, satellite.id, day) < lossChance(info, hideout: pirateHideouts.contains(info.id))) {
        satellite
          ..status = SatelliteStatus.lost
          ..lostDay = day;
        events.add((kind: SatelliteEventKind.lost, satellite: satellite));
        continue;
      }
      final order = observationOrder(systemOf(satellite.systemId));
      if (order.isEmpty) continue;
      final known = intel.putIfAbsent(satellite.systemId, SystemIntel.new);
      final before = known.seen.length;
      for (var i = 0; i < observationsPerDay; i++) {
        final body = order[satellite.cursor % order.length];
        satellite.cursor = (satellite.cursor + 1) % order.length;
        known.seen[body.id] = day;
        if (scannable(body)) known.scanned[body.id] = day;
      }
      if (before < order.length && known.seen.length == order.length) {
        events.add((kind: SatelliteEventKind.mapped, satellite: satellite));
      }
    }
    return events;
  }

  Map<String, Object?> toJson() => {
    'next': nextId,
    'satellites': [for (final s in satellites) s.toJson()],
    'intel': {for (final e in intel.entries) e.key: e.value.toJson()},
  };

  static SatelliteNetwork fromJson(Map<String, dynamic> json) => SatelliteNetwork(
    nextId: (json['next'] as num? ?? 1).toInt(),
    satellites: [
      for (final raw in json['satellites'] as List? ?? const [])
        if (raw is Map<String, dynamic>) ?Satellite.fromJson(raw),
    ],
    intel: {
      for (final e in (json['intel'] as Map? ?? const {}).entries)
        if (e.key is String && e.value is Map<String, dynamic>) e.key as String: SystemIntel.fromJson(e.value as Map<String, dynamic>),
    },
  );
}

enum SatelliteEventKind { arrived, mapped, lost }

typedef SatelliteEvent = ({SatelliteEventKind kind, Satellite satellite});
