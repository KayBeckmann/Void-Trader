import 'dart:math' as math;

/// Eine Ringbahn im Systemplan: eine kreisförmige Reiseroute um die Sonne
/// entlang der Umlaufbahn eines Körpers (Kays Wunsch 30.11.2026).
class OrbitLaneSpec {
  final String id;
  final String name;

  /// Kurzname für Speichen („Heimat“ in „Nord-Speiche Heimat–Ferrum“).
  final String shortName;

  /// Radius um die Sonne. Die Bahn liegt etwas neben der Umlaufbahn ihres
  /// Körpers, damit der Planet nicht durch die Ringe zieht.
  final double radius;

  const OrbitLaneSpec({required this.id, required this.name, required this.shortName, required this.radius});
}

/// Ein Ausstieg einer Route: hier kann man ein- und aussteigen. Speichen
/// teilen ihre Enden mit den Ausstiegen der Ringbahnen ([node]).
class LaneExit {
  /// Knoten im [LaneNetwork] (gleich bei Ausstiegen am selben Ort).
  final int node;

  /// Position entlang der Route.
  final double s;
  final double x;
  final double y;

  const LaneExit({required this.node, required this.s, required this.x, required this.y});
}

/// Eine Reiseroute wie bei Freelancer: eine Kette von Ringen. Wer an einem
/// Ausstieg einsteigt, wird mit hoher Geschwindigkeit mitgezogen und hält
/// am nächsten Ausstieg, sobald man aussteigen will.
///
/// Positionen entlang der Route heißen `s` (0 … [length]); Richtung +1
/// läuft zu wachsendem `s`.
sealed class TradeLane {
  final String id;
  final String name;

  /// Ausstiege, nach `s` sortiert.
  final List<LaneExit> exits = [];

  TradeLane({required this.id, required this.name});

  /// Abstand der Ringe entlang der Route.
  static const double ringSpacing = 700;

  /// Abstand des letzten Rings einer Speiche vom Rand des Zielkörpers.
  static const double endClearance = 200;

  /// Reisegeschwindigkeit auf der Route (Einheiten/s) — rund siebenmal so
  /// schnell wie freier Flug.
  static const double cruiseSpeed = 1800;

  /// So nah muss das Schiff an einem Ausstieg sein, um einzusteigen.
  static const double boardingRadius = 90;

  /// Ringbahnen sind geschlossen: hinter dem Ende geht es von vorn weiter.
  bool get closed;
  double get length;

  /// Punkt bei [s].
  ({double x, double y}) pointAt(double s);

  /// Einheitsvektor in Richtung +1 bei [s].
  ({double x, double y}) directionAt(double s);

  /// Position des nächstgelegenen Punkts der Route.
  double project(double x, double y);

  /// Wohin die Fahrt in [direction] führt, für Hinweise
  /// („im Uhrzeigersinn“, „Ferrum-Ring“).
  String destinationLabel(int direction);

  /// Flugwinkel bei [s] in Richtung +1 (0 = oben, im Uhrzeigersinn).
  double angleAt(double s) {
    final d = directionAt(s);
    return math.atan2(d.x, -d.y);
  }

  /// Abstand eines Punkts zur Route.
  double distanceTo(double x, double y) {
    final p = pointAt(project(x, y));
    return math.sqrt((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y));
  }

  /// Weg von [from] nach [to] in [direction]; auf Ringbahnen immer
  /// vorwärts herum (0 … [length]), auf Speichen negativ, wenn [to] hinter
  /// einem liegt.
  double travelDistance(double from, double to, int direction) {
    final d = (to - from) * direction;
    return closed ? d % length : d;
  }

  /// Positionen der Ringe (gleichmäßig, rund [ringSpacing] auseinander).
  List<double> get ringPositions {
    final count = math.max(1, (length / ringSpacing).round());
    return [for (var i = 0; i < count + (closed ? 0 : 1); i++) length * i / count];
  }

  /// Ausstieg in Einstiegsweite von ([x], [y]), oder `null`.
  LaneExit? exitNear(double x, double y) {
    for (final exit in exits) {
      final dx = exit.x - x;
      final dy = exit.y - y;
      if (dx * dx + dy * dy <= boardingRadius * boardingRadius) return exit;
    }
    return null;
  }

  /// Ausstieg, der am nächsten an ([x], [y]) liegt.
  LaneExit nearestExit(double x, double y) {
    LaneExit? best;
    var bestDistance = double.infinity;
    for (final exit in exits) {
      final d = (exit.x - x) * (exit.x - x) + (exit.y - y) * (exit.y - y);
      if (d < bestDistance) {
        bestDistance = d;
        best = exit;
      }
    }
    return best!;
  }
}

/// Ringbahn um die Sonne im Abstand [radius]. `s` = 0 liegt oben (Norden),
/// Richtung +1 läuft im Uhrzeigersinn — wie die Planeten.
class RingLane extends TradeLane {
  final double radius;

  RingLane({required super.id, required super.name, required this.radius});

  @override
  bool get closed => true;

  @override
  double get length => 2 * math.pi * radius;

  double angleOf(double s) => s / radius;

  @override
  ({double x, double y}) pointAt(double s) {
    final a = angleOf(s);
    return (x: math.sin(a) * radius, y: -math.cos(a) * radius);
  }

  @override
  ({double x, double y}) directionAt(double s) {
    final a = angleOf(s);
    return (x: math.cos(a), y: math.sin(a));
  }

  @override
  double project(double x, double y) {
    final a = math.atan2(x, -y);
    return (a < 0 ? a + 2 * math.pi : a) * radius;
  }

  @override
  String destinationLabel(int direction) => direction > 0 ? 'im Uhrzeigersinn' : 'gegen den Uhrzeigersinn';
}

/// Gerade Speiche zwischen zwei Ringbahnen (oder vom äußersten Ring zum
/// Sternentor). Richtung +1 führt nach außen.
class SpokeLane extends TradeLane {
  final double startX;
  final double startY;
  final double endX;
  final double endY;

  /// Ziel nach innen (Richtung −1) bzw. außen (+1).
  final String innerLabel;
  final String outerLabel;

  SpokeLane({
    required super.id,
    required super.name,
    required this.startX,
    required this.startY,
    required this.endX,
    required this.endY,
    required this.innerLabel,
    required this.outerLabel,
  });

  @override
  bool get closed => false;

  @override
  double get length => math.sqrt((endX - startX) * (endX - startX) + (endY - startY) * (endY - startY));

  double get dirX => (endX - startX) / length;
  double get dirY => (endY - startY) / length;

  @override
  ({double x, double y}) pointAt(double s) => (x: startX + dirX * s, y: startY + dirY * s);

  @override
  ({double x, double y}) directionAt(double s) => (x: dirX, y: dirY);

  @override
  double project(double x, double y) => ((x - startX) * dirX + (y - startY) * dirY).clamp(0.0, length);

  @override
  String destinationLabel(int direction) => direction > 0 ? outerLabel : innerLabel;
}

/// Alle Reiserouten eines Systems: Ringbahnen und Speichen, verbunden über
/// gemeinsame Ausstiege ([nodes]).
class LaneNetwork {
  final List<TradeLane> lanes;

  /// Orte der Ausstiege; [LaneExit.node] zeigt hier hinein.
  final List<({double x, double y})> nodes;

  /// Ausgefallene Ausstiege (`<Route>@<Index>`) und unterbrochene Abschnitte
  /// (`<Route>@<Index>`: vom Ausstieg Index zum nächsten) — brüchige
  /// Infrastruktur freier Systeme (Roadmap Galaxie, Etappe 3). Die Mengen
  /// teilt sich das Netz mit seinem [StarSystem]; Reparaturen wirken sofort.
  final Set<String> brokenExits;
  final Set<String> brokenSegments;

  LaneNetwork(this.lanes, this.nodes, {Set<String>? brokenExits, Set<String>? brokenSegments})
    : brokenExits = brokenExits ?? {},
      brokenSegments = brokenSegments ?? {};

  /// Mindestzahl Ausstiege je Ringbahn; größere Ringe bekommen mehr.
  static const int minExitsPerRing = 8;

  /// Speichen zwischen benachbarten Ringen (Winkel, 0 = Norden).
  static const List<({double angle, String name})> spokes = [
    (angle: 0, name: 'Nord'),
    (angle: math.pi / 2, name: 'Ost'),
    (angle: math.pi, name: 'Süd'),
    (angle: 3 * math.pi / 2, name: 'West'),
  ];

  /// Baut das Netz aus den Ringbahnen [rings] (innen nach außen) und je
  /// einer Tor-Route vom äußersten Ring zu jedem Tor in [gates] (Route
  /// `gate-route-<id>`).
  factory LaneNetwork.build(
    List<OrbitLaneSpec> rings, {
    List<({String id, double x, double y, double radius, String name})> gates = const [],
    Set<String>? brokenExits,
    Set<String>? brokenSegments,
  }) {
    final nodes = <({double x, double y})>[];
    final lanes = <TradeLane>[];
    final ringLanes = <RingLane>[];
    final gateAngles = [for (final gate in gates) _normalize(math.atan2(gate.x, -gate.y))];

    for (final (index, spec) in rings.indexed) {
      final ring = RingLane(id: spec.id, name: spec.name, radius: spec.radius);
      final count = math.max(minExitsPerRing, 4 * (ring.length / 18000).round());
      final angles = [for (var i = 0; i < count; i++) 2 * math.pi * i / count];
      if (index == rings.length - 1) {
        for (final angle in gateAngles) {
          if (!angles.any((a) => (a - angle).abs() < 1e-6)) angles.add(angle);
        }
      }
      angles.sort();
      for (final angle in angles) {
        final s = angle * ring.radius;
        final p = ring.pointAt(s);
        nodes.add(p);
        ring.exits.add(LaneExit(node: nodes.length - 1, s: s, x: p.x, y: p.y));
      }
      ringLanes.add(ring);
      lanes.add(ring);
    }

    LaneExit exitAt(RingLane ring, double angle) => ring.exits.firstWhere((e) => (ring.angleOf(e.s) - angle).abs() < 1e-6);

    for (var i = 0; i + 1 < ringLanes.length; i++) {
      final inner = ringLanes[i], outer = ringLanes[i + 1];
      for (final spoke in spokes) {
        final a = exitAt(inner, spoke.angle), b = exitAt(outer, spoke.angle);
        final lane = SpokeLane(
          id: '${rings[i].id}-${rings[i + 1].id}-${spoke.name.toLowerCase()}',
          name: '${spoke.name}-Speiche ${rings[i].shortName}–${rings[i + 1].shortName}',
          startX: a.x,
          startY: a.y,
          endX: b.x,
          endY: b.y,
          innerLabel: inner.name,
          outerLabel: outer.name,
        );
        lane.exits
          ..add(LaneExit(node: a.node, s: 0, x: a.x, y: a.y))
          ..add(LaneExit(node: b.node, s: lane.length, x: b.x, y: b.y));
        lanes.add(lane);
      }
    }

    for (final (index, gate) in gates.indexed) {
      if (ringLanes.isEmpty) break;
      final gateAngle = gateAngles[index];
      final outer = ringLanes.last;
      final a = exitAt(outer, gateAngle);
      final distance = math.sqrt(gate.x * gate.x + gate.y * gate.y) - gate.radius - TradeLane.endClearance;
      final end = (x: math.sin(gateAngle) * distance, y: -math.cos(gateAngle) * distance);
      nodes.add(end);
      final lane = SpokeLane(
        id: 'gate-route-${gate.id}',
        name: gates.length == 1 ? 'Tor-Route' : 'Route: ${gate.name}',
        startX: a.x,
        startY: a.y,
        endX: end.x,
        endY: end.y,
        innerLabel: outer.name,
        outerLabel: gate.name,
      );
      lane.exits
        ..add(LaneExit(node: a.node, s: 0, x: a.x, y: a.y))
        ..add(LaneExit(node: nodes.length - 1, s: lane.length, x: end.x, y: end.y));
      lanes.add(lane);
    }
    return LaneNetwork(lanes, nodes, brokenExits: brokenExits, brokenSegments: brokenSegments);
  }

  TradeLane? lane(String id) {
    for (final lane in lanes) {
      if (lane.id == id) return lane;
    }
    return null;
  }

  Iterable<RingLane> get rings => lanes.whereType<RingLane>();

  /// Alle Routen mit einem Ausstieg in Einstiegsweite von ([x], [y]).
  List<({TradeLane lane, LaneExit exit})> exitsNear(double x, double y) => [
    for (final lane in lanes)
      if (lane.exitNear(x, y) case final exit?) (lane: lane, exit: exit),
  ];

  static double _normalize(double a) => a < 0 ? a + 2 * math.pi : a;

  /// Schlüssel des Ausstiegs [exit] auf [lane].
  static String exitKey(TradeLane lane, LaneExit exit) => '${lane.id}@${lane.exits.indexOf(exit)}';

  /// Schlüssel des Abschnitts, den man von [from] in [direction] befährt.
  static String segmentKey(TradeLane lane, LaneExit from, int direction) {
    final index = lane.exits.indexOf(from);
    final start = direction > 0 ? index : index - 1;
    return '${lane.id}@${lane.closed ? start % lane.exits.length : start}';
  }

  /// Ob der Ausstieg [exit] auf [lane] ausgefallen ist.
  bool exitBroken(TradeLane lane, LaneExit exit) => brokenExits.contains(exitKey(lane, exit));

  /// Ob am Knoten [node] irgendein Ausstieg ausgefallen ist — dort kann
  /// man weder ein-, aus- noch umsteigen.
  bool nodeBroken(int node) {
    if (brokenExits.isEmpty) return false;
    for (final lane in lanes) {
      for (final exit in lane.exits) {
        if (exit.node == node && exitBroken(lane, exit)) return true;
      }
    }
    return false;
  }

  /// Ob der Abschnitt hinter [from] in [direction] unterbrochen ist.
  bool segmentBroken(TradeLane lane, LaneExit from, int direction) => brokenSegments.isNotEmpty && brokenSegments.contains(segmentKey(lane, from, direction));

  /// Ausstiege von [lane] in Fahrtrichtung ab [position], nach Entfernung
  /// (eine Runde; auf Speichen nur die vor einem).
  List<({LaneExit exit, double distance})> exitsAhead(TradeLane lane, double position, int direction) {
    final ahead = <({LaneExit exit, double distance})>[];
    for (final exit in lane.exits) {
      var d = lane.travelDistance(position, exit.s, direction);
      if (lane.closed && d > lane.length - 0.5) d = 0;
      if (d < -0.5) continue;
      ahead.add((exit: exit, distance: math.max(0, d)));
    }
    return ahead..sort((a, b) => a.distance.compareTo(b.distance));
  }

  /// Ausstieg, an dem eine Fahrt auf [lane] ab [position] in [direction]
  /// enden muss, weil der Abschnitt dahinter unterbrochen ist; `null`, wenn
  /// der Weg frei ist.
  LaneExit? breakAhead(TradeLane lane, double position, int direction) {
    if (brokenSegments.isEmpty) return null;
    for (final entry in exitsAhead(lane, position, direction)) {
      if (segmentBroken(lane, entry.exit, direction)) return entry.exit;
    }
    return null;
  }

  /// Abzweige am Knoten [node]: jede Route mit Ausstieg dort, in jeder
  /// Richtung, in der es weitergeht.
  List<({TradeLane lane, LaneExit exit, int direction})> branchesAt(int node) => [
    for (final lane in lanes)
      for (final exit in lane.exits)
        if (exit.node == node)
          for (final direction in const [1, -1])
            if (nextExitAfter(lane, exit, direction) != null) (lane: lane, exit: exit, direction: direction),
  ];

  /// Nächster Ausstieg auf [lane] hinter [exit] in [direction]; `null` am
  /// Ende einer Speiche.
  LaneExit? nextExitAfter(TradeLane lane, LaneExit exit, int direction) {
    final index = lane.exits.indexOf(exit) + direction;
    if (lane.closed) return lane.exits[index % lane.exits.length];
    return index < 0 || index >= lane.exits.length ? null : lane.exits[index];
  }

  /// Ein Kilometer freier Flug zählt so viel wie so viele auf der Route —
  /// das Schiff ist frei rund siebenmal langsamer.
  static const double freeFlightFactor = 6;

  /// Aufschlag je Umstieg, damit der Autopilot nicht im Zickzack fährt.
  static const double transferCost = 400;

  /// Plant eine Fahrt vom Knoten [node] durchs Netz bis zu dem Ausstieg,
  /// von dem aus das Ziel ([targetX], [targetY], Rand im Abstand
  /// [targetRadius]) am schnellsten erreichbar ist (Kays Wunsch 30.11.2026:
  /// der Autopilot fährt bis zum Sternentor).
  ///
  /// Kommt man auf [lane] in [direction] an, geht es auf ihr nicht zurück.
  /// Eine leere Liste heißt: hier aussteigen ist am besten.
  List<LaneLeg> plan({required int node, TradeLane? lane, int? direction, required double targetX, required double targetY, double targetRadius = 0}) {
    double finish(int n) {
      final p = nodes[n];
      final d = math.sqrt((p.x - targetX) * (p.x - targetX) + (p.y - targetY) * (p.y - targetY));
      return math.max(0, d - targetRadius) * freeFlightFactor;
    }

    // Zustand: Knoten, Route und Richtung, mit der man dort ankam.
    String key(int n, TradeLane? l, int? d) => '$n|${l?.id}|$d';
    final start = key(node, lane, direction);
    final cost = <String, double>{start: 0};
    final state = <String, ({int node, TradeLane? lane, int? direction})>{start: (node: node, lane: lane, direction: direction)};
    final previous = <String, ({String from, TradeLane lane, int direction, LaneExit exit, LaneExit next})>{};
    final done = <String>{};
    var best = start;
    var bestTotal = nodeBroken(node) && lane != null ? double.infinity : finish(node);

    while (true) {
      String? current;
      for (final entry in cost.entries) {
        if (done.contains(entry.key)) continue;
        if (current == null || entry.value < cost[current]!) current = entry.key;
      }
      if (current == null || cost[current]! >= bestTotal) break;
      done.add(current);
      final here = state[current]!;
      final g = cost[current]!;
      // An ausgefallenen Ausstiegen kann man nicht aussteigen.
      final total = current != start && nodeBroken(here.node) ? double.infinity : g + finish(here.node);
      if (total < bestTotal) {
        bestTotal = total;
        best = current;
      }
      for (final branch in branchesAt(here.node)) {
        if (branch.lane == here.lane && branch.direction != here.direction) continue;
        if (segmentBroken(branch.lane, branch.exit, branch.direction)) continue;
        if (here.lane != null && branch.lane != here.lane && nodeBroken(here.node)) continue;
        final next = nextExitAfter(branch.lane, branch.exit, branch.direction)!;
        final step = branch.lane.travelDistance(branch.exit.s, next.s, branch.direction) + (here.lane != null && branch.lane != here.lane ? transferCost : 0);
        final target = key(next.node, branch.lane, branch.direction);
        if (done.contains(target) || g + step >= (cost[target] ?? double.infinity)) continue;
        cost[target] = g + step;
        state[target] = (node: next.node, lane: branch.lane, direction: branch.direction);
        previous[target] = (from: current, lane: branch.lane, direction: branch.direction, exit: branch.exit, next: next);
      }
    }

    // Rückwärts zusammensetzen; Schritte auf derselben Route verschmelzen.
    final legs = <LaneLeg>[];
    for (var at = best; previous[at] != null; at = previous[at]!.from) {
      final step = previous[at]!;
      if (legs.isNotEmpty && legs.first.lane == step.lane && legs.first.direction == step.direction) {
        legs[0] = LaneLeg(lane: step.lane, direction: step.direction, from: step.exit, to: legs.first.to);
      } else {
        legs.insert(0, LaneLeg(lane: step.lane, direction: step.direction, from: step.exit, to: step.next));
      }
    }
    return legs;
  }
}

/// Ein Abschnitt einer geplanten Fahrt: auf [lane] in [direction] von
/// Ausstieg [from] bis [to].
class LaneLeg {
  final TradeLane lane;
  final int direction;
  final LaneExit from;
  final LaneExit to;

  const LaneLeg({required this.lane, required this.direction, required this.from, required this.to});
}

/// Laufende Fahrt auf einer Route.
class LaneTravel {
  final TradeLane lane;

  /// +1 Richtung wachsendes `s`, −1 zurück.
  final int direction;

  /// Aktuelle Position entlang der Route.
  double position;

  /// Aktuelle Geschwindigkeit (beschleunigt auf [TradeLane.cruiseSpeed]).
  double speed;

  /// Hier hält die Fahrt (ein Ausstieg); `null`: bis zum Ende einer Speiche
  /// bzw. auf Ringbahnen immer weiter im Kreis.
  double? stopAt;

  /// Bei [stopAt] wird nur umgestiegen, nicht gehalten — also nicht
  /// abbremsen.
  bool transfer;

  LaneTravel({required this.lane, required this.direction, required this.position, this.speed = 200, this.stopAt, this.transfer = false});

  static const double acceleration = 1400;

  /// Am Ende wird abgebremst, damit man nicht über das Ziel schießt.
  static const double arrivalSpeed = 220;

  double get remaining {
    final stop = stopAt;
    if (stop != null) return lane.travelDistance(position, stop, direction);
    if (lane.closed) return double.infinity;
    return direction > 0 ? lane.length - position : position;
  }

  bool get arrived => remaining <= 0.5;

  /// Flugwinkel in Fahrtrichtung.
  double get heading => direction > 0 ? lane.angleAt(position) : lane.angleAt(position) + math.pi;

  /// Bremsweg bei der aktuellen Geschwindigkeit.
  double get brakingDistance => speed * speed / (2 * acceleration);

  /// Nächster Ausstieg in Fahrtrichtung, an dem man mit dem Bremsweg noch
  /// halten kann.
  LaneExit nextExit() {
    LaneExit? best;
    var bestDistance = double.infinity;
    final minimum = math.max(1.0, brakingDistance);
    for (final exit in lane.exits) {
      final d = lane.travelDistance(position, exit.s, direction);
      if (d >= minimum && d < bestDistance) {
        bestDistance = d;
        best = exit;
      }
    }
    // Auf einer Speiche kurz vor dem Ende: dort halten.
    return best ?? (direction > 0 ? lane.exits.last : lane.exits.first);
  }

  /// Ein Schritt über [dt] Sekunden.
  void step(double dt) {
    speed = math.min(TradeLane.cruiseSpeed, speed + acceleration * dt);
    final left = remaining;
    // Bremsweg: v² / (2a)
    final brakeSpeed = transfer ? double.infinity : math.sqrt(math.max(0, 2 * acceleration * left)) + arrivalSpeed * 0.5;
    speed = math.max(arrivalSpeed, math.min(speed, brakeSpeed));
    final move = math.min(speed * dt, math.max(0.0, left));
    position += direction * move;
    if (lane.closed) {
      position %= lane.length;
    } else {
      position = position.clamp(0.0, lane.length);
    }
    final stop = stopAt;
    if (stop != null && move >= left) position = stop;
  }
}
