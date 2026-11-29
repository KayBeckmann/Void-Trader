import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:vt_system/vt_system.dart';

import 'space_sprites.dart';

/// Das eigene Schiff in der Flugszene: zeichnet den passenden der 32
/// Drehrichtungs-Frames samt Triebwerksflamme und übersetzt die Tastatur in
/// [FlightInput] (W/S Schub, A/D drehen). Aktionstasten (E, M, H, Esc …)
/// reicht es an [onAction] weiter.
class ShipComponent extends Component with KeyboardHandler {
  final ShipFlight flight;
  final FlightInput input;
  final SpaceSprites Function() sprites;
  final bool Function() isActive;
  final void Function(LogicalKeyboardKey key) onAction;

  /// Triebwerk ohne Treibstoff (Notantrieb) — die Flamme stottert.
  final bool Function() sputtering;

  ShipComponent({
    required this.flight,
    required this.input,
    required this.sprites,
    required this.isActive,
    required this.onAction,
    required this.sputtering,
  }) : super(priority: 10);

  final List<_Particle> _particles = [];
  final math.Random _random = math.Random(7);
  double _spawnDebt = 0;
  final Paint _paint = Paint()..isAntiAlias = false;

  static final Set<LogicalKeyboardKey> _flightKeys = {
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  @override
  bool onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    if (!isActive()) return true;
    bool pressed(LogicalKeyboardKey a, LogicalKeyboardKey b) => keysPressed.contains(a) || keysPressed.contains(b);
    final forward = pressed(LogicalKeyboardKey.keyW, LogicalKeyboardKey.arrowUp);
    final back = pressed(LogicalKeyboardKey.keyS, LogicalKeyboardKey.arrowDown);
    final left = pressed(LogicalKeyboardKey.keyA, LogicalKeyboardKey.arrowLeft);
    final right = pressed(LogicalKeyboardKey.keyD, LogicalKeyboardKey.arrowRight);
    input
      ..thrust = (forward ? 1.0 : 0.0) - (back ? 1.0 : 0.0)
      ..turn = (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0);
    if (event is KeyDownEvent && !_flightKeys.contains(event.logicalKey)) onAction(event.logicalKey);
    return true;
  }

  @override
  void update(double dt) {
    for (final particle in _particles) {
      particle.age += dt;
      particle.x += particle.vx * dt;
      particle.y += particle.vy * dt;
    }
    _particles.removeWhere((p) => p.age >= p.life);
    if (!isActive()) return;
    final thrust = flight.lastThrust;
    if (thrust < 0.05) return;
    final rate = 50 * thrust * (sputtering() ? 0.3 : 1);
    _spawnDebt += rate * dt;
    while (_spawnDebt >= 1) {
      _spawnDebt -= 1;
      _emit();
    }
  }

  /// Ein Funken aus einem der beiden Triebwerke.
  void _emit() {
    final hx = flight.headingX;
    final hy = flight.headingY;
    // Triebwerke liegen 18 Einheiten hinter der Mitte, 5 links/rechts.
    final side = _random.nextBool() ? 5.0 : -5.0;
    final ex = flight.x - hx * 18 + -hy * side;
    final ey = flight.y - hy * 18 + hx * side;
    final spread = (_random.nextDouble() - 0.5) * 30;
    _particles.add(
      _Particle(
        x: ex,
        y: ey,
        vx: flight.vx * 0.4 - hx * 90 + -hy * spread,
        vy: flight.vy * 0.4 - hy * 90 + hx * spread,
        life: 0.2 + _random.nextDouble() * 0.25,
      ),
    );
  }

  @override
  void render(Canvas canvas) {
    for (final particle in _particles) {
      final t = particle.age / particle.life;
      final color = t < 0.3 ? const Color(0xFFFDBE53) : (t < 0.65 ? const Color(0xFFE38628) : const Color(0xFFC34B35));
      final size = t < 0.5 ? spacePixel * 2 : spacePixel;
      _paint.color = color;
      canvas.drawRect(
        Rect.fromLTWH((particle.x / spacePixel).roundToDouble() * spacePixel, (particle.y / spacePixel).roundToDouble() * spacePixel, size, size),
        _paint,
      );
    }
    final turns = flight.angle / (2 * math.pi);
    final frame = ((turns * shipFrames).round() % shipFrames + shipFrames) % shipFrames;
    final src = Rect.fromLTWH(frame * shipFrameSize, 0, shipFrameSize, shipFrameSize);
    drawPixelSprite(canvas, sprites().ship, flight.x, flight.y, src: src);
  }
}

class _Particle {
  double x;
  double y;
  final double vx;
  final double vy;
  final double life;
  double age = 0;

  _Particle({required this.x, required this.y, required this.vx, required this.vy, required this.life});
}
