part of '../void_trader_game.dart';

/// Etwas Reparierbares an den Reiserouten in der Nähe des Schiffs.
typedef LaneRepair = ({String key, bool segment, String label, Map<Resource, int> cost});

/// Reparatur brüchiger Infrastruktur in freien Systemen (Roadmap Galaxie,
/// Etappe 3): ausgefallene Ausstiege und unterbrochene Abschnitte der
/// Reiserouten. Material kommt aus dem Frachtraum.
extension VoidTraderLaneRepair on VoidTraderGame {
  static const Map<Resource, int> exitRepairCost = {Resource.ingot: 3, Resource.component: 2};
  static const Map<Resource, int> segmentRepairCost = {Resource.ingot: 6, Resource.component: 4, Resource.circuit: 1};

  /// So nah muss das Schiff an einem unterbrochenen Abschnitt sein.
  static const double segmentReach = 160;

  String costLabel(Map<Resource, int> cost) => cost.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', ');

  /// Ausgefallener Ausstieg oder unterbrochener Abschnitt in Reichweite.
  LaneRepair? get laneRepairOption {
    if (!inSpace || space.inLane || space.docked) return null;
    final network = space.network;
    if (network.brokenExits.isEmpty && network.brokenSegments.isEmpty) return null;
    final x = space.flight.x, y = space.flight.y;
    for (final lane in network.lanes) {
      for (final exit in lane.exits) {
        if (!network.exitBroken(lane, exit)) continue;
        final dx = exit.x - x, dy = exit.y - y;
        if (dx * dx + dy * dy <= TradeLane.boardingRadius * TradeLane.boardingRadius * 2) {
          return (key: LaneNetwork.exitKey(lane, exit), segment: false, label: 'Ausstieg der ${lane.name}', cost: exitRepairCost);
        }
      }
    }
    for (final lane in network.lanes) {
      if (lane.distanceTo(x, y) > segmentReach) continue;
      final s = lane.project(x, y);
      for (final exit in lane.exits) {
        if (!network.segmentBroken(lane, exit, 1)) continue;
        final next = network.nextExitAfter(lane, exit, 1);
        if (next == null) continue;
        if (lane.travelDistance(exit.s, s, 1) <= lane.travelDistance(exit.s, next.s, 1)) {
          return (key: LaneNetwork.segmentKey(lane, exit, 1), segment: true, label: 'Abschnitt der ${lane.name}', cost: segmentRepairCost);
        }
      }
    }
    return null;
  }

  /// Repariert [repair] mit Material aus dem Frachtraum.
  bool repairLane(LaneRepair repair) {
    final missing = [
      for (final e in repair.cost.entries)
        if (ship.cargo.count(e.key) < e.value) '${e.value - ship.cargo.count(e.key)} ${VoidTraderGame.resourceLabel(e.key)}',
    ];
    if (missing.isNotEmpty) {
      feedbackMessage.value = 'Für die Reparatur fehlt im Frachtraum: ${missing.join(', ')}.';
      return false;
    }
    for (final e in repair.cost.entries) {
      ship.cargo.remove(e.key, e.value);
    }
    final network = space.network;
    (repair.segment ? network.brokenSegments : network.brokenExits).remove(repair.key);
    space.repairs.add('${repair.segment ? 's' : 'x'}:${repair.key}');
    // Auch als Bau-Datensatz — so sehen andere Spieler die Reparatur (Etappe 6).
    final now = DateTime.now().millisecondsSinceEpoch;
    constructions.add(
      SpaceConstruction(
        id: '$playerId-${++constructionCounter}',
        kind: ConstructionKind.repair,
        systemId: space.system.id,
        ownerId: playerId,
        createdAt: now,
        key: repair.key,
        segment: repair.segment,
      ),
    );
    feedbackMessage.value = '${repair.label} repariert — die Route ist hier wieder frei.';
    return true;
  }

  /// Übernimmt gespeicherte Reparaturen in [state].
  void _applyRepairs(SpaceState state, Iterable<String> repairs) {
    for (final entry in repairs) {
      final key = entry.substring(2);
      (entry.startsWith('s:') ? state.system.brokenSegments : state.system.brokenExits).remove(key);
      state.repairs.add(entry);
    }
  }
}
