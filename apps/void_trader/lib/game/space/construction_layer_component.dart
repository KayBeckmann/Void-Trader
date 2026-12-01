import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

/// Baustellen im All (Roadmap Galaxie, Etappe 5): Gerüst aus Streben mit
/// Fortschrittsbalken, pulsierend in Bernstein.
class ConstructionLayerComponent extends Component {
  final List<({double x, double y, String label, double progress})> Function() sites;
  final Rect Function() visibleRect;

  ConstructionLayerComponent({required this.sites, required this.visibleRect}) : super(priority: -10);

  double _time = 0;
  final Paint _strut = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4
    ..isAntiAlias = false;
  final Paint _bar = Paint()..isAntiAlias = false;

  @override
  void update(double dt) => _time += dt;

  @override
  void render(Canvas canvas) {
    final view = visibleRect().inflate(120);
    for (final site in sites()) {
      if (!view.contains(Offset(site.x, site.y))) continue;
      const half = 56.0;
      final alpha = 0.55 + 0.25 * math.sin(_time * 3);
      _strut.color = Color.fromRGBO(224, 160, 48, alpha);
      final box = Rect.fromCenter(center: Offset(site.x, site.y), width: half * 2, height: half * 2);
      canvas
        ..drawRect(box, _strut)
        ..drawLine(box.topLeft, box.bottomRight, _strut)
        ..drawLine(box.topRight, box.bottomLeft, _strut);
      _bar.color = const Color(0x66000000);
      canvas.drawRect(Rect.fromLTWH(box.left, box.bottom + 10, box.width, 8), _bar);
      _bar.color = const Color(0xFFE0A030);
      canvas.drawRect(Rect.fromLTWH(box.left, box.bottom + 10, box.width * site.progress.clamp(0.0, 1.0), 8), _bar);
    }
  }
}
