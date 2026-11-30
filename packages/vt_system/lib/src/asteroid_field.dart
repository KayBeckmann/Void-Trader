import 'dart:math' as math;

import 'star_system.dart';

/// Was ein Asteroid beim Abbau hergibt (Etappe 3: Bergbau-Laser).
enum AsteroidKind {
  /// Gewöhnliches Gestein.
  rock,

  /// Mit Erzadern.
  ore,

  /// Selten, mit Kristallen.
  crystal,
}

/// Ein Asteroid im Gürtel. Er dreht sich mit dem Gürtel um die Sonne
/// ([advanceAsteroids]); [remaining] sinkt beim Abbau.
class Asteroid {
  final int id;

  /// Position zur Zeit 0.
  final double startX;
  final double startY;

  /// Aktuelle Position.
  double x;
  double y;

  /// Sekunden je Umdrehung des Gürtels; `null`: steht still.
  final double? period;

  /// 16, 24 oder 32 — passend zu den Sprite-Größen.
  final double radius;
  final AsteroidKind kind;

  /// Welche Sprite-Variante gezeichnet wird.
  final int variant;

  /// Wie viele Einheiten noch abbaubar sind.
  int remaining;

  Asteroid({
    required this.id,
    required this.x,
    required this.y,
    required this.radius,
    required this.kind,
    required this.variant,
    required this.remaining,
    this.period,
  }) : startX = x,
       startY = y;

  bool get depleted => remaining <= 0;
}

/// Erzeugt die Asteroiden eines Gürtels aus seinem Seed. Punkte im Umkreis
/// [keepClear] bleiben frei.
/// [keepClearOf] kann weitere Flächen sperren (z. B. Reiserouten).
List<Asteroid> generateBeltAsteroids(
  AsteroidBelt belt, {
  List<({double x, double y, double radius})> keepClear = const [],
  bool Function(double x, double y)? keepClearOf,
}) {
  final random = math.Random(belt.seed);
  final asteroids = <Asteroid>[];
  var attempts = 0;
  while (asteroids.length < belt.count && attempts < belt.count * 20) {
    attempts++;
    final angle = random.nextDouble() * math.pi * 2;
    // Dichter in der Mitte des Gürtels als an den Rändern.
    final t = (random.nextDouble() + random.nextDouble()) / 2;
    final distance = belt.innerRadius + (belt.outerRadius - belt.innerRadius) * t;
    final x = math.cos(angle) * distance;
    final y = math.sin(angle) * distance;
    if (keepClear.any((c) => _dist(c.x, c.y, x, y) < c.radius)) continue;
    if (keepClearOf != null && keepClearOf(x, y)) continue;

    final size = random.nextDouble();
    // Drei feste Größen, passend zu den Sprites (16/24/32 px = Radius 16/24/32).
    final double radius = size < 0.5 ? 16 : (size < 0.85 ? 24 : 32);
    if (asteroids.any((a) => _dist(a.x, a.y, x, y) < a.radius + radius + 10)) continue;

    final roll = random.nextDouble();
    final kind = roll < 0.07 ? AsteroidKind.crystal : (roll < 0.40 ? AsteroidKind.ore : AsteroidKind.rock);
    asteroids.add(
      Asteroid(
        id: asteroids.length,
        x: x,
        y: y,
        radius: radius,
        kind: kind,
        variant: random.nextInt(4),
        remaining: (radius / 4).round(),
        period: belt.period,
      ),
    );
  }
  return asteroids;
}

/// Dreht alle [asteroids] mit ihrem Gürtel auf die Zeit [t].
void advanceAsteroids(List<Asteroid> asteroids, double t) {
  for (final asteroid in asteroids) {
    final period = asteroid.period;
    if (period == null) continue;
    final a = 2 * math.pi * t / period;
    final cos = math.cos(a), sin = math.sin(a);
    asteroid
      ..x = asteroid.startX * cos - asteroid.startY * sin
      ..y = asteroid.startX * sin + asteroid.startY * cos;
  }
}

double _dist(double ax, double ay, double bx, double by) {
  final dx = ax - bx;
  final dy = ay - by;
  return math.sqrt(dx * dx + dy * dy);
}
