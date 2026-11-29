import 'dart:math' as math;

import 'celestial_body.dart';

/// Eine Reiseroute zwischen zwei Körpern, wie sie im Systemplan steht.
class LaneRoute {
  final String id;
  final String name;
  final String fromId;
  final String toId;

  const LaneRoute({required this.id, required this.name, required this.fromId, required this.toId});
}

/// Ein Ring der Route. [index] zählt vom Start (`from`) aus.
class LaneRing {
  final int index;
  final double x;
  final double y;

  const LaneRing(this.index, this.x, this.y);
}

/// Eine Reiseroute wie bei Freelancer (Weltraum-Roadmap 29.11.2026): eine
/// gerade Kette von Ringen zwischen zwei Körpern. Wer an einem Ring
/// einsteigt, wird mit hoher Geschwindigkeit bis zum letzten Ring gezogen —
/// oder steigt unterwegs aus.
class TradeLane {
  final LaneRoute route;
  final double startX;
  final double startY;
  final double endX;
  final double endY;
  final List<LaneRing> rings;

  /// Abstand der Ringe entlang der Route.
  static const double ringSpacing = 700;

  /// Abstand des ersten/letzten Rings vom Rand des Körpers.
  static const double endClearance = 200;

  /// Reisegeschwindigkeit auf der Route (Einheiten/s) — rund siebenmal so
  /// schnell wie freier Flug.
  static const double cruiseSpeed = 1800;

  /// So nah muss das Schiff an einem Ring sein, um einzusteigen.
  static const double boardingRadius = 90;

  TradeLane._(this.route, this.startX, this.startY, this.endX, this.endY, this.rings);

  /// Baut die Route zwischen den Körpern [from] und [to].
  factory TradeLane.between(LaneRoute route, CelestialBody from, CelestialBody to) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    final distance = math.sqrt(dx * dx + dy * dy);
    final ux = dx / distance;
    final uy = dy / distance;
    final startX = from.x + ux * (from.radius + endClearance);
    final startY = from.y + uy * (from.radius + endClearance);
    final endX = to.x - ux * (to.radius + endClearance);
    final endY = to.y - uy * (to.radius + endClearance);
    final length = math.sqrt((endX - startX) * (endX - startX) + (endY - startY) * (endY - startY));
    final segments = math.max(1, (length / ringSpacing).round());
    final rings = [
      for (var i = 0; i <= segments; i++) LaneRing(i, startX + (endX - startX) * i / segments, startY + (endY - startY) * i / segments),
    ];
    return TradeLane._(route, startX, startY, endX, endY, rings);
  }

  double get length => math.sqrt((endX - startX) * (endX - startX) + (endY - startY) * (endY - startY));
  double get dirX => (endX - startX) / length;
  double get dirY => (endY - startY) / length;

  /// Flugwinkel in Richtung `to` (0 = oben, im Uhrzeigersinn).
  double get angle => math.atan2(dirX, -dirY);

  /// Punkt nach [s] Einheiten vom Start.
  ({double x, double y}) pointAt(double s) => (x: startX + dirX * s, y: startY + dirY * s);

  /// Position eines Punkts entlang der Route (kann außerhalb 0…length liegen).
  double project(double x, double y) => (x - startX) * dirX + (y - startY) * dirY;

  /// Abstand eines Punkts zur Strecke.
  double distanceTo(double x, double y) {
    final s = project(x, y).clamp(0.0, length);
    final p = pointAt(s);
    return math.sqrt((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y));
  }

  /// Ring in Einstiegsweite von ([x], [y]), oder `null`.
  LaneRing? ringNear(double x, double y) {
    for (final ring in rings) {
      final dx = ring.x - x;
      final dy = ring.y - y;
      if (dx * dx + dy * dy <= boardingRadius * boardingRadius) return ring;
    }
    return null;
  }

  /// Position eines Rings entlang der Route.
  double ringPosition(LaneRing ring) => length * ring.index / (rings.length - 1);
}

/// Laufende Fahrt auf einer Route.
class LaneTravel {
  final TradeLane lane;

  /// +1 Richtung `to`, -1 Richtung `from`.
  final int direction;

  /// Aktuelle Position entlang der Route.
  double position;

  /// Aktuelle Geschwindigkeit (beschleunigt auf [TradeLane.cruiseSpeed]).
  double speed;

  LaneTravel({required this.lane, required this.direction, required this.position, this.speed = 200});

  static const double acceleration = 1400;

  /// Am Ende wird abgebremst, damit man nicht über das Ziel schießt.
  static const double arrivalSpeed = 220;

  double get remaining => direction > 0 ? lane.length - position : position;
  bool get arrived => remaining <= 0.5;

  /// Flugwinkel in Fahrtrichtung.
  double get heading => direction > 0 ? lane.angle : lane.angle + math.pi;

  /// Ein Schritt über [dt] Sekunden.
  void step(double dt) {
    speed = math.min(TradeLane.cruiseSpeed, speed + acceleration * dt);
    // Bremsweg: v² / (2a)
    final brakeSpeed = math.sqrt(math.max(0, 2 * acceleration * remaining)) + arrivalSpeed * 0.5;
    speed = math.max(arrivalSpeed, math.min(speed, brakeSpeed));
    position = (position + direction * speed * dt).clamp(0.0, lane.length);
  }
}
