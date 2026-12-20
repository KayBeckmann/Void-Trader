import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:vt_system/vt_system.dart';

import '../void_trader_game.dart';
import 'space_sprites.dart';

/// Zeichnet Schießstand, Schüsse, Laserstrahlen, Explosionen, eigene Drohnen
/// und das Aufblitzen des Schilds (Weltraum-Roadmap 29.11.2026, Etappe 4).
class CombatLayerComponent extends Component {
  final CombatField? combat;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;
  final List<LaserFlash> Function() laserFlashes;
  final List<Explosion> Function() explosions;
  final List<SpaceDrone> Function() drones;
  final double Function() shieldFlash;
  final ShipFlight flight;

  CombatLayerComponent({
    required this.combat,
    required this.sprites,
    required this.visibleRect,
    required this.laserFlashes,
    required this.explosions,
    required this.drones,
    required this.shieldFlash,
    required this.flight,
  }) : super(priority: 12);

  final Paint _paint = Paint()..isAntiAlias = false;
  final Paint _sprite = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;

  @override
  void render(Canvas canvas) {
    final view = visibleRect().inflate(60);
    if (!view.isFinite || view.isEmpty) return;
    final images = sprites();
    final field = combat;
    if (field != null) {
      for (final target in field.targets) {
        if (!target.alive || !view.contains(Offset(target.x, target.y))) continue;
        drawPixelSprite(canvas, target.kind == TargetKind.buoy ? images.targetBuoy : images.targetDrone, target.x, target.y);
        if (target.hp < target.maxHp) {
          final w = target.radius * 2;
          final top = target.y - target.radius - 8;
          _paint.color = const Color(0xFF3F2631);
          canvas.drawRect(Rect.fromLTWH(target.x - w / 2, top, w, 4), _paint);
          _paint.color = const Color(0xFF6FE08A);
          canvas.drawRect(Rect.fromLTWH(target.x - w / 2, top, w * target.hp / target.maxHp, 4), _paint);
        }
      }
      for (final p in field.projectiles) {
        if (!view.contains(Offset(p.x, p.y))) continue;
        switch (p.kind) {
          case ProjectileKind.slug:
            // Leuchtender Strich entgegen der Flugrichtung.
            final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
            final ux = p.vx / speed, uy = p.vy / speed;
            for (var i = 0; i < 10; i++) {
              _paint.color = i < 3 ? const Color(0xFFE4EDF9) : const Color(0xAA76E4FF);
              canvas.drawRect(Rect.fromLTWH(p.x - ux * i * spacePixel, p.y - uy * i * spacePixel, spacePixel, spacePixel), _paint);
            }
          case ProjectileKind.missile:
            final frame = rotationFrame(p.angle);
            drawPixelSprite(canvas, images.missile, p.x, p.y, src: Rect.fromLTWH(frame * 12.0, 0, 12, 12));
            _paint.color = const Color(0xCCFDBE53);
            final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
            canvas.drawRect(Rect.fromLTWH(p.x - p.vx / speed * 12, p.y - p.vy / speed * 12, spacePixel * 2, spacePixel * 2), _paint);
          case ProjectileKind.fragment:
            _paint.color = const Color(0xFFFDBE53);
            canvas.drawRect(Rect.fromLTWH(p.x, p.y, spacePixel * 2, spacePixel * 2), _paint);
        }
      }
    }
    for (final flash in laserFlashes()) {
      _renderBeam(canvas, flash);
    }
    for (final drone in drones()) {
      drawPixelSprite(canvas, images.spaceDrone, drone.x, drone.y);
    }
    for (final explosion in explosions()) {
      final frames = images.explosion.width ~/ images.explosion.height;
      final frame = math.min(frames - 1, (explosion.age / Explosion.duration * frames).floor());
      drawPixelSprite(
        canvas,
        images.explosion,
        explosion.x,
        explosion.y,
        src: Rect.fromLTWH(frame * 16.0, 0, 16, 16),
        scale: explosion.big ? spacePixel * 2 : spacePixel,
        paint: _sprite,
      );
    }
    final flash = shieldFlash();
    if (flash > 0) {
      // Schildblase: gepixelter Kreis um das Schiff.
      _paint.color = Color.fromRGBO(118, 228, 255, flash * 2.5);
      const r = 30.0;
      for (var i = 0; i < 48; i++) {
        final a = i / 48 * math.pi * 2;
        canvas.drawRect(Rect.fromLTWH(((flight.x + math.cos(a) * r) / spacePixel).roundToDouble() * spacePixel, ((flight.y + math.sin(a) * r) / spacePixel).roundToDouble() * spacePixel, spacePixel, spacePixel), _paint);
      }
    }
  }

  void _renderBeam(Canvas canvas, LaserFlash flash) {
    final dx = flash.x2 - flash.x1;
    final dy = flash.y2 - flash.y1;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length < 1) return;
    final steps = (length / spacePixel).floor();
    _paint.color = flash.fromDrone ? const Color(0xFF43E1B3) : const Color(0xFFE44537);
    for (var i = 0; i < steps; i++) {
      canvas.drawRect(Rect.fromLTWH(flash.x1 + dx / length * i * spacePixel, flash.y1 + dy / length * i * spacePixel, spacePixel, spacePixel), _paint);
    }
  }
}
