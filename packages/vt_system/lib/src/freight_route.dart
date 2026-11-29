import 'dart:math' as math;

import 'celestial_body.dart';
import 'star_system.dart';
import 'trade_lane.dart';

/// Ein gerades Stück einer Transporter-Route mit fester Geschwindigkeit.
class RouteSegment {
  final double fromX;
  final double fromY;
  final double toX;
  final double toY;
  final double speed;

  /// Reiseroute, auf der dieses Stück liegt, sonst `null` (freier Flug).
  final String? laneId;

  const RouteSegment({required this.fromX, required this.fromY, required this.toX, required this.toY, required this.speed, this.laneId});

  double get length => math.sqrt((toX - fromX) * (toX - fromX) + (toY - fromY) * (toY - fromY));
  double get duration => length / speed;

  /// Flugwinkel (0 = oben, im Uhrzeigersinn).
  double get angle => math.atan2(toX - fromX, -(toY - fromY));
}

/// Weg eines Transporters zwischen zwei Körpern (Kays Wunsch 29.11.2026:
/// Transport-Raumschiffe fliegen sichtbar zwischen Außenposten und Basis).
/// Reiserouten werden genutzt, wo sie schneller sind; freie Strecken
/// meiden die Sonne.
class FreightRoute {
  final List<RouteSegment> segments;

  const FreightRoute(this.segments);

  /// Freie Fluggeschwindigkeit eines beladenen Transporters (etwas
  /// langsamer als der Pionier).
  static const double freeSpeed = 220;

  /// Auf Reiserouten halb so schnell wie ein Schiff — schwere Frachter, und
  /// so sieht man sie auch fliegen.
  static const double laneSpeed = TradeLane.cruiseSpeed / 2;

  /// Abstand von der Planetenoberfläche beim Ab- und Anflug.
  static const double surfaceClearance = 40;

  /// Freie Strecken bleiben so weit vom Sternrand weg.
  static const double starClearance = 300;

  double get duration => segments.fold(0.0, (sum, s) => sum + s.duration);

  /// Ob die Route eine Reiseroute benutzt.
  bool get usesLanes => segments.any((s) => s.laneId != null);

  /// Position und Flugwinkel nach [elapsed] Sekunden.
  ({double x, double y, double angle, String? laneId}) at(double elapsed) {
    var t = math.max(0.0, elapsed);
    for (final segment in segments) {
      final d = segment.duration;
      if (t <= d || identical(segment, segments.last)) {
        final f = d <= 0 ? 1.0 : (t / d).clamp(0.0, 1.0);
        return (
          x: segment.fromX + (segment.toX - segment.fromX) * f,
          y: segment.fromY + (segment.toY - segment.fromY) * f,
          angle: segment.angle,
          laneId: segment.laneId,
        );
      }
      t -= d;
    }
    return (x: 0, y: 0, angle: 0, laneId: null);
  }

  /// Schnellster Weg von [fromId] nach [toId] — frei geflogen oder über
  /// [lanes] (in beide Richtungen befahrbar).
  static FreightRoute plan({
    required StarSystem system,
    required List<TradeLane> lanes,
    required String fromId,
    required String toId,
    double speed = freeSpeed,
  }) {
    final from = system.body(fromId);
    final to = system.body(toId);
    if (from == null || to == null) throw ArgumentError('Unbekannter Körper: $fromId oder $toId');
    final stars = [for (final b in system.bodies) if (b.type == CelestialBodyType.star) b];

    // Knoten: Start, Ziel und beide Enden jeder Reiseroute.
    final nodes = <({double x, double y})>[(x: from.x, y: from.y), (x: to.x, y: to.y)];
    for (final lane in lanes) {
      nodes
        ..add((x: lane.startX, y: lane.startY))
        ..add((x: lane.endX, y: lane.endY));
    }

    bool clearOfStars(({double x, double y}) a, ({double x, double y}) b) =>
        stars.every((star) => _distanceToSegment(star.x, star.y, a, b) > star.radius + starClearance);

    double distance(({double x, double y}) a, ({double x, double y}) b) => math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));

    // Kanten: frei zwischen allen Knoten (ohne Sternquerung), entlang jeder
    // Route mit Reisegeschwindigkeit.
    final edges = List.generate(nodes.length, (_) => <({int to, double cost, String? laneId})>[]);
    for (var i = 0; i < nodes.length; i++) {
      for (var j = 0; j < nodes.length; j++) {
        if (i == j || !clearOfStars(nodes[i], nodes[j])) continue;
        edges[i].add((to: j, cost: distance(nodes[i], nodes[j]) / speed, laneId: null));
      }
    }
    for (var k = 0; k < lanes.length; k++) {
      final a = 2 + k * 2;
      final b = a + 1;
      final cost = lanes[k].length / laneSpeed;
      edges[a].add((to: b, cost: cost, laneId: lanes[k].route.id));
      edges[b].add((to: a, cost: cost, laneId: lanes[k].route.id));
    }

    // Dijkstra über die paar Dutzend Knoten.
    final best = List.filled(nodes.length, double.infinity);
    final previous = List<({int from, String? laneId})?>.filled(nodes.length, null);
    final done = List.filled(nodes.length, false);
    best[0] = 0;
    while (true) {
      var current = -1;
      for (var i = 0; i < nodes.length; i++) {
        if (!done[i] && best[i].isFinite && (current == -1 || best[i] < best[current])) current = i;
      }
      if (current == -1 || current == 1) break;
      done[current] = true;
      for (final edge in edges[current]) {
        final cost = best[current] + edge.cost;
        if (cost < best[edge.to]) {
          best[edge.to] = cost;
          previous[edge.to] = (from: current, laneId: edge.laneId);
        }
      }
    }

    final path = <({int node, String? laneId})>[];
    if (previous[1] == null) {
      // Kein Weg ohne Sternquerung: notfalls direkt.
      path.add((node: 1, laneId: null));
    } else {
      for (var node = 1; node != 0;) {
        final step = previous[node]!;
        path.insert(0, (node: node, laneId: step.laneId));
        node = step.from;
      }
    }

    final segments = <RouteSegment>[];
    var current = nodes[0];
    for (final step in path) {
      final target = nodes[step.node];
      segments.add(
        RouteSegment(
          fromX: current.x,
          fromY: current.y,
          toX: target.x,
          toY: target.y,
          speed: step.laneId == null ? speed : laneSpeed,
          laneId: step.laneId,
        ),
      );
      current = target;
    }
    _trimAtBody(segments, from, atStart: true);
    _trimAtBody(segments, to, atStart: false);
    return FreightRoute(segments);
  }

  /// Start und Ziel liegen nicht in der Planetenmitte, sondern knapp über
  /// der Oberfläche.
  static void _trimAtBody(List<RouteSegment> segments, CelestialBody body, {required bool atStart}) {
    if (segments.isEmpty) return;
    final index = atStart ? 0 : segments.length - 1;
    final s = segments[index];
    final length = s.length;
    final cut = body.radius + surfaceClearance;
    if (length <= cut) return;
    final ux = (s.toX - s.fromX) / length;
    final uy = (s.toY - s.fromY) / length;
    segments[index] = atStart
        ? RouteSegment(fromX: s.fromX + ux * cut, fromY: s.fromY + uy * cut, toX: s.toX, toY: s.toY, speed: s.speed, laneId: s.laneId)
        : RouteSegment(fromX: s.fromX, fromY: s.fromY, toX: s.toX - ux * cut, toY: s.toY - uy * cut, speed: s.speed, laneId: s.laneId);
  }

  static double _distanceToSegment(double px, double py, ({double x, double y}) a, ({double x, double y}) b) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final lengthSquared = dx * dx + dy * dy;
    final t = lengthSquared == 0 ? 0.0 : (((px - a.x) * dx + (py - a.y) * dy) / lengthSquared).clamp(0.0, 1.0);
    final x = a.x + dx * t;
    final y = a.y + dy * t;
    return math.sqrt((px - x) * (px - x) + (py - y) * (py - y));
  }
}
