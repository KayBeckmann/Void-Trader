import 'dart:collection';

import 'world.dart';

/// Kürzester Weg über begehbare Kacheln von [from] nach [to] auf Ebene [z]
/// (A* mit Manhattan-Abstand, 4er-Nachbarschaft) — für Dorfbewohner, die
/// zwischen Zuhause, Arbeit und Plaza pendeln (Konzept-Neustart
/// 28.11.2026). Liefert die Kacheln ohne Startpunkt, inklusive Ziel, oder
/// `null`, wenn das Ziel nicht innerhalb von [maxExpanded] untersuchten
/// Kacheln erreichbar ist. Ein leerer Weg bedeutet: schon am Ziel.
List<({int x, int y})>? findPath(
  World world,
  ({int x, int y}) from,
  ({int x, int y}) to,
  int z, {
  int maxExpanded = 3000,
}) {
  if (from == to) return const [];
  if (!world.canEnter(to.x, to.y, z)) return null;

  int heuristic(({int x, int y}) p) => (p.x - to.x).abs() + (p.y - to.y).abs();

  final cameFrom = <({int x, int y}), ({int x, int y})>{};
  final cost = <({int x, int y}), int>{from: 0};
  final open = SplayTreeSet<(int, int, ({int x, int y}))>((a, b) {
    final byScore = a.$1.compareTo(b.$1);
    if (byScore != 0) return byScore;
    return a.$2.compareTo(b.$2);
  });
  var sequence = 0;
  open.add((heuristic(from), sequence++, from));
  var expanded = 0;

  while (open.isNotEmpty) {
    final current = open.first;
    open.remove(current);
    final node = current.$3;
    if (node == to) {
      final path = <({int x, int y})>[node];
      var step = node;
      while (cameFrom[step] != from) {
        step = cameFrom[step]!;
        path.add(step);
      }
      return path.reversed.toList();
    }
    if (++expanded > maxExpanded) return null;

    for (final next in [
      (x: node.x + 1, y: node.y),
      (x: node.x - 1, y: node.y),
      (x: node.x, y: node.y + 1),
      (x: node.x, y: node.y - 1),
    ]) {
      if (!world.canEnter(next.x, next.y, z)) continue;
      final nextCost = cost[node]! + 1;
      final known = cost[next];
      if (known != null && known <= nextCost) continue;
      cost[next] = nextCost;
      cameFrom[next] = node;
      open.add((nextCost + heuristic(next), sequence++, next));
    }
  }
  return null;
}
