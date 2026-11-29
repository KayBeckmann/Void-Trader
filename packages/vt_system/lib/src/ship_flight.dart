import 'dart:math' as math;

/// Flugwerte eines Schiffs (aus Rumpf und Antrieb; Etappe 3 berechnet sie
/// aus den Modulen).
class FlightStats {
  /// Höchstgeschwindigkeit in Einheiten pro Sekunde.
  final double maxSpeed;

  /// Beschleunigung bei vollem Schub (Einheiten/s²).
  final double acceleration;

  /// Drehgeschwindigkeit in Bogenmaß pro Sekunde.
  final double turnRate;

  /// Rückwärtsschub im Verhältnis zum Vorwärtsschub.
  final double reverseFactor;

  /// Wie schnell das Schiff ohne Schub von selbst abbremst (je Sekunde).
  final double brakeDamping;

  /// Wie schnell seitliches Rutschen verschwindet (je Sekunde).
  final double lateralDamping;

  const FlightStats({
    this.maxSpeed = 260,
    this.acceleration = 420,
    this.turnRate = 3.4,
    this.reverseFactor = 0.5,
    this.brakeDamping = 1.4,
    this.lateralDamping = 2.6,
  });

  /// Dieselben Werte mit [factor] auf Geschwindigkeit und Beschleunigung
  /// (Notantrieb ohne Treibstoff).
  FlightStats scaled(double factor) => FlightStats(
    maxSpeed: maxSpeed * factor,
    acceleration: acceleration * factor,
    turnRate: turnRate,
    reverseFactor: reverseFactor,
    brakeDamping: brakeDamping,
    lateralDamping: lateralDamping,
  );
}

/// Steuereingaben eines Frames. Tastatur setzt [thrust]/[turn], der
/// Touch-Stick setzt [stickX]/[stickY] (Bildschirmrichtung, Länge 0–1);
/// ein Stick-Ausschlag hat Vorrang.
class FlightInput {
  /// -1 (rückwärts) bis 1 (vorwärts).
  double thrust = 0;

  /// -1 (links) bis 1 (rechts).
  double turn = 0;

  double stickX = 0;
  double stickY = 0;

  /// Unter diesem Ausschlag zählt der Stick als losgelassen.
  static const double stickDeadZone = 0.15;

  bool get usesStick => math.sqrt(stickX * stickX + stickY * stickY) > stickDeadZone;

  void clear() {
    thrust = 0;
    turn = 0;
    stickX = 0;
    stickY = 0;
  }
}

/// Position, Geschwindigkeit und Ausrichtung des Schiffs im System mit
/// Arcade-Flugmodell (Kays Entscheidung 29.11.2026): Schub entlang der Nase,
/// Drehen um die eigene Achse, ohne Schub bremst das Schiff von selbst ab,
/// seitliches Rutschen verschwindet schnell.
///
/// Winkel 0 zeigt nach oben (negative y-Richtung), positive Winkel drehen im
/// Uhrzeigersinn — wie auf dem Bildschirm.
class ShipFlight {
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double angle;

  /// Schub des letzten Schritts (0–1, Betrag) — für Treibstoff und
  /// Triebwerksflamme.
  double lastThrust = 0;

  ShipFlight({this.x = 0, this.y = 0, this.angle = 0});

  double get speed => math.sqrt(vx * vx + vy * vy);
  double get headingX => math.sin(angle);
  double get headingY => -math.cos(angle);

  /// Ein Simulationsschritt über [dt] Sekunden.
  void step(double dt, FlightInput input, FlightStats stats) {
    if (dt <= 0) return;
    var thrust = input.thrust.clamp(-1.0, 1.0);
    var turn = input.turn.clamp(-1.0, 1.0);

    if (input.usesStick) {
      // Stick: Schiff dreht zur Stickrichtung und gibt Schub, sobald es
      // ungefähr in diese Richtung zeigt.
      final magnitude = math.min(1.0, math.sqrt(input.stickX * input.stickX + input.stickY * input.stickY));
      final target = math.atan2(input.stickX, -input.stickY);
      final diff = normalizeAngle(target - angle);
      turn = (diff * 4).clamp(-1.0, 1.0);
      thrust = magnitude * math.max(0, math.cos(diff));
    }

    angle = normalizeAngle(angle + turn * stats.turnRate * dt);

    final hx = headingX;
    final hy = headingY;
    final accel = thrust >= 0 ? stats.acceleration * thrust : stats.acceleration * stats.reverseFactor * thrust;
    vx += hx * accel * dt;
    vy += hy * accel * dt;

    // In Längs- und Querrichtung zerlegen und getrennt dämpfen.
    var forward = vx * hx + vy * hy;
    var lateral = vx * -hy + vy * hx;
    lateral *= math.exp(-stats.lateralDamping * dt);
    if (thrust.abs() < 0.05) forward *= math.exp(-stats.brakeDamping * dt);
    vx = hx * forward + -hy * lateral;
    vy = hy * forward + hx * lateral;

    final currentSpeed = speed;
    if (currentSpeed > stats.maxSpeed) {
      vx *= stats.maxSpeed / currentSpeed;
      vy *= stats.maxSpeed / currentSpeed;
    }
    if (currentSpeed < 0.5 && thrust.abs() < 0.05) {
      vx = 0;
      vy = 0;
    }

    x += vx * dt;
    y += vy * dt;
    lastThrust = thrust.abs();
  }

  /// Schiebt das Schiff (Radius [shipRadius]) aus einem Kreis heraus und
  /// lässt es weich abprallen. `true`, wenn es eine Berührung gab. Im
  /// Startsystem gibt es dabei keinen Schaden.
  bool collideCircle(double cx, double cy, double radius, {double shipRadius = 16, double bounce = 0.5}) {
    final dx = x - cx;
    final dy = y - cy;
    final distance = math.sqrt(dx * dx + dy * dy);
    final minDistance = radius + shipRadius;
    if (distance >= minDistance) return false;
    final nx = distance == 0 ? 0.0 : dx / distance;
    final ny = distance == 0 ? -1.0 : dy / distance;
    x = cx + nx * minDistance;
    y = cy + ny * minDistance;
    final inward = vx * nx + vy * ny;
    if (inward < 0) {
      vx -= (1 + bounce) * inward * nx;
      vy -= (1 + bounce) * inward * ny;
    }
    return true;
  }

  /// Zieht das Schiff zurück, wenn es weiter als [radius] von der Mitte
  /// entfernt ist. `true`, wenn es dabei korrigiert wurde.
  bool keepInside(double radius) {
    final distance = math.sqrt(x * x + y * y);
    if (distance <= radius) return false;
    final nx = x / distance;
    final ny = y / distance;
    x = nx * radius;
    y = ny * radius;
    final outward = vx * nx + vy * ny;
    if (outward > 0) {
      vx -= outward * nx;
      vy -= outward * ny;
    }
    return true;
  }
}

/// Winkel auf (-π, π].
double normalizeAngle(double value) {
  var a = value % (math.pi * 2);
  if (a > math.pi) a -= math.pi * 2;
  if (a <= -math.pi) a += math.pi * 2;
  return a;
}
