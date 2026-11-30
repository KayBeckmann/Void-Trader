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
  /// die Reiserouten in [lanes] (in beide Richtungen befahrbar).
  ///
  /// Die Körper kreisen: Start ist die Position bei [departure] (ohne
  /// Angabe die aktuelle Systemzeit), Ziel die Position beim Eintreffen.
  static FreightRoute plan({
    required StarSystem system,
    required LaneNetwork lanes,
    required String fromId,
    required String toId,
    double? departure,
    double speed = freeSpeed,
  }) {
    final from = system.body(fromId);
    final to = system.body(toId);
    if (from == null || to == null) throw ArgumentError('Unbekannter Körper: $fromId oder $toId');
    final t0 = departure ?? system.time;
    final start = system.positionAt(from, t0);
    var route = const FreightRoute([]);
    var arrival = t0;
    // Das Ziel zieht weiter, während der Transporter fliegt: ein paarmal
    // nachrechnen, bis der Treffpunkt passt.
    for (var i = 0; i < 4; i++) {
      final end = system.positionAt(to, arrival);
      route = _planBetween(system, lanes, start, end, speed);
      _trimAtBody(route.segments, from.radius, atStart: true);
      _trimAtBody(route.segments, to.radius, atStart: false);
      final next = t0 + route.duration;
      if ((next - arrival).abs() < 0.05) break;
      arrival = next;
    }
    return route;
  }

  static FreightRoute _planBetween(
    StarSystem system,
    LaneNetwork network,
    ({double x, double y}) from,
    ({double x, double y}) to,
    double speed,
  ) {
    final stars = [for (final b in system.bodies) if (b.type == CelestialBodyType.star) b];

    // Knoten: Start, Ziel und alle Ausstiege.
    final nodes = <({double x, double y})>[from, to, ...network.nodes];
    const offset = 2;

    bool clearOfStars(({double x, double y}) a, ({double x, double y}) b) =>
        stars.every((star) => _distanceToSegment(star.x, star.y, a, b) > star.radius + starClearance);

    double distance(({double x, double y}) a, ({double x, double y}) b) => math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));

    // Kanten: frei vom Start zu allen Knoten und von allen Knoten zum Ziel
    // (ohne Sternquerung), dazu entlang jeder Route von Ausstieg zu
    // Ausstieg mit Reisegeschwindigkeit. Zwischen zwei Ausstiegen frei zu
    // fliegen lohnt nie gegenüber der Route selbst.
    final edges = List.generate(nodes.length, (_) => <({int to, double cost, TradeLane? lane, double fromS, double toS, int direction})>[]);
    void free(int i, int j) {
      if (!clearOfStars(nodes[i], nodes[j])) return;
      edges[i].add((to: j, cost: distance(nodes[i], nodes[j]) / speed, lane: null, fromS: 0, toS: 0, direction: 0));
    }

    free(0, 1);
    for (var i = offset; i < nodes.length; i++) {
      free(0, i);
      free(i, 1);
    }
    for (final lane in network.lanes) {
      final exits = lane.exits;
      for (var k = 0; k < exits.length; k++) {
        if (!lane.closed && k == exits.length - 1) break;
        final a = exits[k], b = exits[(k + 1) % exits.length];
        final length = lane.travelDistance(a.s, b.s, 1);
        final cost = length / laneSpeed;
        edges[a.node + offset].add((to: b.node + offset, cost: cost, lane: lane, fromS: a.s, toS: b.s, direction: 1));
        edges[b.node + offset].add((to: a.node + offset, cost: cost, lane: lane, fromS: b.s, toS: a.s, direction: -1));
      }
    }

    // Dijkstra über die paar Dutzend Knoten.
    final best = List.filled(nodes.length, double.infinity);
    final previous = List<({int from, TradeLane? lane, double fromS, double toS, int direction})?>.filled(nodes.length, null);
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
          previous[edge.to] = (from: current, lane: edge.lane, fromS: edge.fromS, toS: edge.toS, direction: edge.direction);
        }
      }
    }

    final segments = <RouteSegment>[];
    if (previous[1] == null) {
      // Kein Weg ohne Sternquerung: notfalls direkt.
      segments.add(RouteSegment(fromX: from.x, fromY: from.y, toX: to.x, toY: to.y, speed: speed));
      return FreightRoute(segments);
    }
    final steps = <({int node, TradeLane? lane, double fromS, double toS, int direction})>[];
    for (var node = 1; node != 0;) {
      final step = previous[node]!;
      steps.insert(0, (node: node, lane: step.lane, fromS: step.fromS, toS: step.toS, direction: step.direction));
      node = step.from;
    }
    var current = nodes[0];
    for (final step in steps) {
      final target = nodes[step.node];
      final lane = step.lane;
      if (lane == null) {
        segments.add(RouteSegment(fromX: current.x, fromY: current.y, toX: target.x, toY: target.y, speed: speed));
      } else {
        // Ringbahnen als Sehnen von höchstens [arcStep] Länge.
        final length = lane.travelDistance(step.fromS, step.toS, step.direction);
        final pieces = math.max(1, (length / arcStep).ceil());
        for (var i = 1; i <= pieces; i++) {
          final s = step.fromS + step.direction * length * i / pieces;
          final p = i == pieces ? target : lane.pointAt(lane.closed ? s % lane.length : s);
          segments.add(RouteSegment(fromX: current.x, fromY: current.y, toX: p.x, toY: p.y, speed: laneSpeed, laneId: lane.id));
          current = p;
        }
      }
      current = target;
    }
    return FreightRoute(segments);
  }

  /// Länge der Sehnen, aus denen Bögen auf Ringbahnen bestehen.
  static const double arcStep = 300;

  /// Start und Ziel liegen nicht in der Planetenmitte, sondern knapp über
  /// der Oberfläche.
  static void _trimAtBody(List<RouteSegment> segments, double radius, {required bool atStart}) {
    if (segments.isEmpty) return;
    final index = atStart ? 0 : segments.length - 1;
    final s = segments[index];
    final length = s.length;
    final cut = radius + surfaceClearance;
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
