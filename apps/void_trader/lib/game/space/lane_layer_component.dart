import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:vt_system/vt_system.dart';

import 'space_sprites.dart';

/// Zeichnet die Reiserouten: Ringbahnen um die Sonne und Speichen
/// dazwischen, je mit gepunkteter Leitlinie und Ringen quer zur
/// Flugrichtung. Ausstiege leuchten. Auf der Route, auf der man gerade
/// fährt, laufen die Punkte in Fahrtrichtung.
class LaneLayerComponent extends Component {
  final LaneNetwork lanes;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;
  final LaneTravel? Function() travel;

  LaneLayerComponent({required this.lanes, required this.sprites, required this.visibleRect, required this.travel}) : super(priority: -45);

  double _time = 0;
  final Paint _dot = Paint()..isAntiAlias = false;
  final Paint _glow = Paint()..isAntiAlias = false;

  /// Bis zu diesem Abstand zu einem Ausstieg entfällt der gewöhnliche Ring.
  static const double _exitGap = 250;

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
    final halfDiagonal = math.sqrt(view.width * view.width + view.height * view.height) / 2;
    for (final lane in lanes.lanes) {
      // Sichtbarer Abschnitt der Route (Positionen entlang der Route).
      final double from, to;
      switch (lane) {
        case RingLane(:final radius):
          if ((view.center.distance - radius).abs() > halfDiagonal) continue;
          final center = lane.project(view.center.dx, view.center.dy);
          final span = math.min(lane.length / 2, halfDiagonal * 1.6);
          from = center - span;
          to = center + span;
        case SpokeLane():
          final bounds = Rect.fromPoints(Offset(lane.startX, lane.startY), Offset(lane.endX, lane.endY)).inflate(40);
          if (!bounds.overlaps(view)) continue;
          from = 0;
          to = lane.length;
      }
      double wrap(double s) => lane.closed ? s % lane.length : s;

      final riding = active?.lane == lane;
      const spacing = 48.0;
      final shift = riding ? (_time * 160 * active!.direction) % spacing : 0.0;
      final normal = riding ? const Color(0xCC76E4FF) : const Color(0xAA43E1B3);
      // Unterbrochene Abschnitte (Etappe 3): rote, lückenhafte Punkte.
      final broken = [
        for (final exit in lane.exits)
          if (lanes.segmentBroken(lane, exit, 1))
            if (lanes.nextExitAfter(lane, exit, 1) case final next?) (from: exit.s, length: lane.travelDistance(exit.s, next.s, 1)),
      ];
      var index = 0;
      for (var s = (from / spacing).floor() * spacing + shift; s <= to; s += spacing) {
        index++;
        if (!lane.closed && (s < 0 || s > lane.length)) continue;
        final at = wrap(s);
        final p = lane.pointAt(at);
        if (!view.contains(Offset(p.x, p.y))) continue;
        final damaged = broken.any((b) => lane.travelDistance(b.from, at, 1) <= b.length);
        if (damaged && index % 3 != 0) continue;
        _dot.color = damaged ? const Color(0xCCE44537) : normal;
        canvas.drawRect(Rect.fromLTWH((p.x / spacePixel).roundToDouble() * spacePixel, (p.y / spacePixel).roundToDouble() * spacePixel, spacePixel, spacePixel), _dot);
      }

      void drawRing(double s) {
        final p = lane.pointAt(s);
        if (!view.contains(Offset(p.x, p.y))) return;
        final frame = rotationFrame(lane.angleAt(s));
        drawPixelSprite(canvas, image, p.x, p.y, src: Rect.fromLTWH(frame * laneRingSize, 0, laneRingSize, laneRingSize));
      }

      for (final s in lane.ringPositions) {
        if (lane.exits.any((e) => lane.travelDistance(s, e.s, 1).abs() < _exitGap || lane.travelDistance(e.s, s, 1).abs() < _exitGap)) continue;
        drawRing(s);
      }
      // Ausstiege: leuchtender Hof unter dem Ring.
      for (final exit in lane.exits) {
        if (!view.contains(Offset(exit.x, exit.y))) continue;
        // Ausgefallene Ausstiege flackern rot.
        _glow.color = lanes.exitBroken(lane, exit)
            ? Color.fromRGBO(228, 69, 55, 0.18 + 0.14 * (math.sin(_time * 11) > 0.3 ? 1 : 0))
            : Color.fromRGBO(67, 225, 179, 0.16 + 0.06 * math.sin(_time * 2.4));
        canvas.drawCircle(Offset(exit.x, exit.y), 34, _glow);
        drawRing(exit.s);
      }
      if (riding) {
        // Leuchten um den Ausstieg, an dem die Fahrt hält.
        final stop = active!.stopAt;
        if (stop != null) {
          final p = lane.pointAt(stop);
          _glow.color = Color.fromRGBO(118, 228, 255, 0.25 + 0.15 * math.sin(_time * 8));
          canvas.drawCircle(Offset(p.x, p.y), 40, _glow);
        }
      }
    }
  }
}
