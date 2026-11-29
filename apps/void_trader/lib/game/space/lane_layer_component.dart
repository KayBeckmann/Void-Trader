import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:vt_system/vt_system.dart';

import 'space_sprites.dart';

/// Zeichnet die Reiserouten: eine gepunktete Leitlinie und die Ringe quer
/// zur Flugrichtung. Auf der Route, auf der man gerade fährt, laufen die
/// Punkte in Fahrtrichtung.
class LaneLayerComponent extends Component {
  final List<TradeLane> lanes;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;
  final LaneTravel? Function() travel;

  LaneLayerComponent({required this.lanes, required this.sprites, required this.visibleRect, required this.travel}) : super(priority: -45);

  double _time = 0;
  final Paint _dot = Paint()..isAntiAlias = false;

  @override
  void update(double dt) {
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final view = visibleRect().inflate(40);
    if (!view.isFinite || view.isEmpty) return;
    final active = travel();
    final image = sprites().laneRing;
    for (final lane in lanes) {
      final bounds = Rect.fromPoints(Offset(lane.startX, lane.startY), Offset(lane.endX, lane.endY)).inflate(40);
      if (!bounds.overlaps(view)) continue;
      final riding = active?.lane == lane;
      const spacing = 48.0;
      final shift = riding ? (_time * 160 * active!.direction) % spacing : 0.0;
      final count = (lane.length / spacing).floor();
      _dot.color = riding ? const Color(0xCC76E4FF) : const Color(0xAA43E1B3);
      for (var i = 0; i <= count; i++) {
        final s = i * spacing + shift;
        if (s < 0 || s > lane.length) continue;
        final p = lane.pointAt(s);
        if (!view.contains(Offset(p.x, p.y))) continue;
        canvas.drawRect(Rect.fromLTWH((p.x / spacePixel).roundToDouble() * spacePixel, (p.y / spacePixel).roundToDouble() * spacePixel, spacePixel, spacePixel), _dot);
      }
      final frame = rotationFrame(lane.angle);
      final src = Rect.fromLTWH(frame * laneRingSize, 0, laneRingSize, laneRingSize);
      for (final ring in lane.rings) {
        if (!view.contains(Offset(ring.x, ring.y))) continue;
        drawPixelSprite(canvas, image, ring.x, ring.y, src: src);
      }
      if (riding) {
        // Leuchten um den nächsten Ring in Fahrtrichtung.
        final next = active!.direction > 0
            ? lane.rings.firstWhere((r) => lane.ringPosition(r) > active.position, orElse: () => lane.rings.last)
            : lane.rings.lastWhere((r) => lane.ringPosition(r) < active.position, orElse: () => lane.rings.first);
        _dot.color = Color.fromRGBO(118, 228, 255, 0.25 + 0.15 * math.sin(_time * 8));
        canvas.drawCircle(Offset(next.x, next.y), 30, _dot);
      }
    }
  }
}
