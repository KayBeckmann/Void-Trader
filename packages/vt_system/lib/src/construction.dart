import 'dart:math' as math;

import 'celestial_body.dart';
import 'galaxy.dart';
import 'star_system.dart';
import 'trade_lane.dart';

/// Was Spieler im All bauen (Roadmap Galaxie, Etappen 5 und 6).
enum ConstructionKind {
  /// Eigene Station: Handelsposten für Rohstoffe und Treibstoff.
  station,

  /// Eigene Ringbahn um die Sonne; Speichen verbinden sie mit den
  /// Nachbarringen.
  ring,

  /// Sternentor in ein bekanntes System — mit Gegenstück dort.
  gate,

  /// Reparatur eines Ausstiegs oder Abschnitts (freie Systeme).
  repair,
}

/// Ein Bauvorhaben oder eine Reparatur im All. Bewusst als eigener,
/// serialisierbarer Datensatz mit Besitzer und Zeitstempel: so lassen sich
/// die Bauten später über einen Server mit anderen Spielern abgleichen
/// (Kays Entscheidung 01.12.2026: Mehrspieler vorbereiten).
///
/// Solange [missing] nicht leer ist, ist es eine Baustelle, die beliefert
/// werden muss; erst danach wirkt es im System.
class SpaceConstruction {
  /// Weltweit eindeutig: `<Besitzer>-<laufende Nummer>`.
  final String id;
  final ConstructionKind kind;
  final String systemId;
  final String ownerId;

  /// Millisekunden seit 1970 (Reihenfolge beim Abgleich).
  final int createdAt;

  /// Letzte Änderung (Lieferung), Millisekunden seit 1970 — beim Abgleich
  /// gewinnt der neuere Stand.
  int updatedAt;

  /// Ort der Baustelle (Station: der Bauplatz; Ring: wo geplant wurde;
  /// Tor: der Torplatz).
  final double x;
  final double y;

  /// Ringbahn: Abstand zur Sonne.
  final double radius;

  /// Tor: Zielsystem.
  final String? target;

  /// Reparatur: Schlüssel des Ausstiegs bzw. Abschnitts.
  final String? key;
  final bool segment;

  /// Noch fehlendes Material (Ressourcenname → Menge).
  final Map<String, int> missing;

  SpaceConstruction({
    required this.id,
    required this.kind,
    required this.systemId,
    required this.ownerId,
    required this.createdAt,
    this.x = 0,
    this.y = 0,
    this.radius = 0,
    this.target,
    this.key,
    this.segment = false,
    Map<String, int>? missing,
    int? updatedAt,
  }) : missing = missing ?? {},
       updatedAt = updatedAt ?? createdAt;

  bool get complete => missing.values.every((v) => v <= 0);

  /// Kurzname für Karte und Hinweise.
  String get label => switch (kind) {
    ConstructionKind.station => 'Station',
    ConstructionKind.ring => 'Ringbahn',
    ConstructionKind.gate => 'Sternentor',
    ConstructionKind.repair => 'Reparatur',
  };

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'system': systemId,
    'owner': ownerId,
    'at': createdAt,
    if (updatedAt != createdAt) 'upd': updatedAt,
    if (x != 0) 'x': x,
    if (y != 0) 'y': y,
    if (radius != 0) 'r': radius,
    'target': ?target,
    'key': ?key,
    if (segment) 'segment': true,
    if (!complete) 'missing': missing,
  };

  static SpaceConstruction? fromJson(Map<String, dynamic> json) {
    final kind = ConstructionKind.values.where((k) => k.name == json['kind']).firstOrNull;
    final id = json['id'], system = json['system'], owner = json['owner'];
    if (kind == null || id is! String || system is! String || owner is! String) return null;
    return SpaceConstruction(
      id: id,
      kind: kind,
      systemId: system,
      ownerId: owner,
      createdAt: (json['at'] as num?)?.toInt() ?? 0,
      updatedAt: (json['upd'] as num?)?.toInt(),
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      radius: (json['r'] as num?)?.toDouble() ?? 0,
      target: json['target'] as String?,
      key: json['key'] as String?,
      segment: json['segment'] == true,
      missing: {for (final e in (json['missing'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()},
    );
  }
}

/// Abstand der Tore zur Sonne in [system] (wie beim Generator).
double gateDistanceOf(StarSystem system) => system.boundaryRadius - 2000;

/// Platz eines Tors in [system] Richtung [other] auf der Galaxiekarte.
({double x, double y}) gateSpot(StarSystem system, GalaxySystem here, GalaxySystem other) {
  final angle = math.atan2(other.x - here.x, -(other.y - here.y));
  final r = gateDistanceOf(system);
  return (x: math.sin(angle) * r, y: -math.cos(angle) * r);
}

/// Wendet die fertigen Bauten und Reparaturen aus [constructions] auf
/// [base] an (neu gebautes System zur Zeit 0) und gibt das ergänzte System
/// zurück.
///
/// Bauten anderer Spieler (Besitzer ≠ [localOwner]) tragen deren Kennung im
/// Namen.
StarSystem applyConstructions(StarSystem base, Iterable<SpaceConstruction> constructions, Galaxy galaxy, {String? localOwner}) {
  final here = galaxy.system(base.id);
  final bodies = [...base.bodies];
  final rings = [...base.laneRings];
  final gates = [...base.gateLanesTo];
  var stationNumber = 0;
  for (final c in constructions) {
    if (!c.complete) continue;
    final mine = c.systemId == base.id;
    switch (c.kind) {
      case ConstructionKind.station when mine:
        stationNumber++;
        bodies.add(
          CelestialBody(
            id: '${base.id}-built-${c.id}',
            name: localOwner == null || c.ownerId == localOwner
                ? 'Handelsposten ${here?.name ?? base.name} $stationNumber'
                : 'Handelsposten von ${shortOwner(c.ownerId)}',
            type: CelestialBodyType.station,
            x: c.x,
            y: c.y,
            radius: 44,
            variant: 1,
            role: 'frontier',
            description: 'Selbst gebaut: kauft Rohstoffe, verkauft Treibstoff',
          ),
        );
      case ConstructionKind.ring when mine:
        rings.add(OrbitLaneSpec(id: '${base.id}-ring-${c.id}', name: 'Neuer Ring ${(c.radius / 1000).toStringAsFixed(1)} km', shortName: 'Neu', radius: c.radius));
      case ConstructionKind.gate:
        final otherId = mine ? c.target : (c.target == base.id ? c.systemId : null);
        final other = otherId == null ? null : galaxy.system(otherId);
        if (other == null || here == null) break;
        final id = '${base.id}-gate-${other.id}';
        if (bodies.any((b) => b.id == id)) break;
        final spot = gateSpot(base, here, other);
        bodies.add(
          CelestialBody(
            id: id,
            name: 'Tor nach ${other.name}',
            type: CelestialBodyType.stargate,
            x: spot.x,
            y: spot.y,
            radius: 70,
            leadsTo: other.id,
            description: localOwner == null || c.ownerId == localOwner ? 'Selbst gebautes Tor' : 'Tor von ${shortOwner(c.ownerId)}',
          ),
        );
        gates.add(id);
      case ConstructionKind.repair when mine:
        final key = c.key;
        if (key != null) (c.segment ? base.brokenSegments : base.brokenExits).remove(key);
      default:
        break;
    }
  }
  rings.sort((a, b) => a.radius.compareTo(b.radius));
  return StarSystem(
    id: base.id,
    name: base.name,
    bodies: bodies,
    belts: base.belts,
    laneRings: rings,
    gateLanesTo: rings.isEmpty ? const [] : gates,
    sites: base.sites,
    trainingRange: base.trainingRange,
    boundaryRadius: base.boundaryRadius,
    brokenExits: base.brokenExits,
    brokenSegments: base.brokenSegments,
  )..time = base.time;
}

/// Kurze, lesbare Spielerkennung für Namen auf der Karte.
String shortOwner(String ownerId) => ownerId.length <= 6 ? ownerId : ownerId.substring(0, 6);

/// Alle Bauten der Galaxie aus Sicht eines Spielers — eigene und
/// abgeglichene fremde (Roadmap Galaxie, Etappe 6: Mehrspieler-Grundlage).
///
/// Der Abgleich mit einem Server tauscht nur Datensätze aus: [changesSince]
/// liefert, was hochgeladen werden muss, [merge] übernimmt, was von
/// anderen kommt. Gleiche ID: der neuere Stand ([SpaceConstruction.updatedAt])
/// gewinnt, bei Gleichstand der weiter fortgeschrittene. So ist das
/// Ergebnis unabhängig von der Reihenfolge, in der Datensätze ankommen.
class ConstructionLog {
  final List<SpaceConstruction> entries;

  ConstructionLog([List<SpaceConstruction>? entries]) : entries = entries ?? [];

  SpaceConstruction? byId(String id) => entries.where((c) => c.id == id).firstOrNull;

  static int _missingTotal(SpaceConstruction c) => c.missing.values.fold(0, (a, b) => a + b);

  static bool _newer(SpaceConstruction a, SpaceConstruction b) =>
      a.updatedAt != b.updatedAt ? a.updatedAt > b.updatedAt : _missingTotal(a) < _missingTotal(b);

  /// Übernimmt [remote]; gibt die neuen oder geänderten Einträge zurück.
  List<SpaceConstruction> merge(Iterable<SpaceConstruction> remote) {
    final changed = <SpaceConstruction>[];
    for (final incoming in remote) {
      final index = entries.indexWhere((c) => c.id == incoming.id);
      if (index < 0) {
        entries.add(incoming);
        changed.add(incoming);
      } else if (_newer(incoming, entries[index])) {
        entries[index] = incoming;
        changed.add(incoming);
      }
    }
    entries.sort((a, b) => a.createdAt != b.createdAt ? a.createdAt.compareTo(b.createdAt) : a.id.compareTo(b.id));
    return changed;
  }

  /// Eigene Einträge, die seit [timestamp] neu sind oder sich geändert haben.
  List<SpaceConstruction> changesSince(int timestamp, {required String ownerId}) => [
    for (final c in entries)
      if (c.ownerId == ownerId && c.updatedAt > timestamp) c,
  ];

  List<Map<String, Object?>> toJson() => [for (final c in entries) c.toJson()];

  static List<SpaceConstruction> decode(List<dynamic> raw) => [
    for (final entry in raw)
      if (entry is Map) ?SpaceConstruction.fromJson(entry.cast<String, dynamic>()),
  ];
}
