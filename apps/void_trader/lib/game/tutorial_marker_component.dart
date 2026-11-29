import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

/// Wippender gelber Pfeil über dem Ziel des aktuellen Tutorial-Schritts.
/// Liegt das Ziel außerhalb des Bildes, zeigt ein Pfeil am Bildrand in seine
/// Richtung.
class TutorialMarkerComponent extends PositionComponent {
  final Vector2? Function() targetProvider;

  /// Sichtbarer Weltausschnitt (Kamera); `null` oder leer: kein Randpfeil.
  final Rect Function()? visibleRectProvider;

  TutorialMarkerComponent({required this.targetProvider, this.visibleRectProvider, Color color = const Color(0xFFFDBE53)})
    : _fill = Paint()..color = color;

  double _time = 0;
  final Paint _fill;
  final Paint _outline = Paint()
    ..color = const Color(0xFF3F2631)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final target = targetProvider();
    if (target == null) return;
    final view = visibleRectProvider?.call();
    if (view != null && view.isFinite && !view.isEmpty) {
      // Oben Statusleiste, unten Werkzeugleiste: dort mehr Abstand.
      final inner = Rect.fromLTRB(view.left + 28, view.top + 64, view.right - 28, view.bottom - 84);
      if (!inner.contains(Offset(target.x, target.y - 20))) {
        _renderEdgeArrow(canvas, inner, target);
        return;
      }
    }
    final bob = math.sin(_time * 5) * 4;
    final tipY = target.y - 22 + bob;
    final path = Path()
      ..moveTo(target.x, tipY)
      ..lineTo(target.x - 9, tipY - 12)
      ..lineTo(target.x - 4, tipY - 12)
      ..lineTo(target.x - 4, tipY - 22)
      ..lineTo(target.x + 4, tipY - 22)
      ..lineTo(target.x + 4, tipY - 12)
      ..lineTo(target.x + 9, tipY - 12)
      ..close();
    canvas.drawPath(path, _fill);
    canvas.drawPath(path, _outline);
  }

  void _renderEdgeArrow(Canvas canvas, Rect inner, Vector2 target) {
    final center = inner.center;
    final direction = Offset(target.x - center.dx, target.y - center.dy);
    if (direction.distance == 0) return;
    // Schnittpunkt der Linie Mitte→Ziel mit dem Innenrand.
    final scaleX = direction.dx == 0 ? double.infinity : (inner.width / 2) / direction.dx.abs();
    final scaleY = direction.dy == 0 ? double.infinity : (inner.height / 2) / direction.dy.abs();
    final scale = math.min(scaleX, scaleY);
    final tip = center + direction * scale;
    final pulse = 1 + math.sin(_time * 5) * 0.12;
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(math.atan2(direction.dy, direction.dx));
    canvas.scale(pulse);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(-16, -11)
      ..lineTo(-16, 11)
      ..close();
    canvas.drawPath(path, _fill);
    canvas.drawPath(path, _outline);
    canvas.restore();
  }
}
