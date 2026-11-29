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

  /// Werkzeugtaste (Leertaste) gedrückt bzw. losgelassen.
  final void Function(bool held) onToolHeld;

  /// Feuertaste (F) gedrückt bzw. losgelassen.
  final void Function(bool held) onFireHeld;

  /// Ziel des Werkzeugstrahls und ob es Gas ist, oder `null`.
  final ({double x, double y, bool gas})? Function() beam;

  ShipComponent({
    required this.flight,
    required this.input,
    required this.sprites,
    required this.isActive,
    required this.onAction,
    required this.sputtering,
    required this.onToolHeld,
    required this.onFireHeld,
    required this.beam,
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
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.keyF,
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
    onToolHeld(keysPressed.contains(LogicalKeyboardKey.space));
    onFireHeld(keysPressed.contains(LogicalKeyboardKey.keyF));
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
    _renderBeam(canvas);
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
    final frame = rotationFrame(flight.angle);
    final src = Rect.fromLTWH(frame * shipFrameSize, 0, shipFrameSize, shipFrameSize);
    drawPixelSprite(canvas, sprites().ship, flight.x, flight.y, src: src);
  }
}

extension on ShipComponent {
  /// Bergbau-Laser: gepixelter Strahl von der Nase zum Asteroiden mit
  /// Funken; Gas-Sammler: Partikelstrom vom Gasriesen zum Schiff.
  void _renderBeam(Canvas canvas) {
    final target = beam();
    if (target == null) return;
    final noseX = flight.x + flight.headingX * 20;
    final noseY = flight.y + flight.headingY * 20;
    final dx = target.x - noseX;
    final dy = target.y - noseY;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length < 1) return;
    final time = DateTime.now().millisecondsSinceEpoch / 1000;
    if (target.gas) {
      // Strom aus Gaspixeln, die zum Schiff wandern (nur das letzte Stück).
      final reach = math.min(length, 260.0);
      for (var i = 0; i < 18; i++) {
        final t = ((time * 0.8 + i / 18) % 1);
        final d = reach * (1 - t);
        final px = noseX + dx / length * d + math.sin(time * 3 + i) * 6;
        final py = noseY + dy / length * d + math.cos(time * 3 + i) * 6;
        _paint.color = i.isEven ? const Color(0xCCEAA56C) : const Color(0xCCFCBC8F);
        canvas.drawRect(Rect.fromLTWH((px / spacePixel).roundToDouble() * spacePixel, (py / spacePixel).roundToDouble() * spacePixel, spacePixel * 2, spacePixel * 2), _paint);
      }
      return;
    }
    final steps = (length / spacePixel).floor();
    for (var i = 0; i < steps; i++) {
      final px = noseX + dx / length * i * spacePixel;
      final py = noseY + dy / length * i * spacePixel;
      _paint.color = (i + (time * 30).floor()) % 6 < 3 ? const Color(0xFF43E1B3) : const Color(0xFF76E4FF);
      canvas.drawRect(Rect.fromLTWH((px / spacePixel).roundToDouble() * spacePixel, (py / spacePixel).roundToDouble() * spacePixel, spacePixel, spacePixel), _paint);
    }
    // Funken am Auftreffpunkt
    for (var i = 0; i < 4; i++) {
      final a = time * 9 + i * 1.7;
      final r = 4 + (i * 3 + (time * 20).floor()) % 7;
      _paint.color = i.isEven ? const Color(0xFFFDBE53) : const Color(0xFFE4EDF9);
      canvas.drawRect(Rect.fromLTWH(target.x + math.cos(a) * r, target.y + math.sin(a) * r, spacePixel, spacePixel), _paint);
    }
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
