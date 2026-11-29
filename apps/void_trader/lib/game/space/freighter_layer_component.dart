import 'dart:ui';

import 'package:flame/components.dart';

import 'space_sprites.dart';

/// Transporter auf dem Weg zwischen Außenposten und Basis (Kays Wunsch
/// 29.11.2026: sichtbar im All), im selben Drehrichtungs-Streifen-Stil wie
/// das eigene Schiff.
class FreighterLayerComponent extends Component {
  final List<({double x, double y, double angle, int id})> Function() freighters;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;

  FreighterLayerComponent({required this.freighters, required this.sprites, required this.visibleRect}) : super(priority: 9);

  @override
  void render(Canvas canvas) {
    final view = visibleRect().inflate(60);
    final image = sprites().freighter;
    for (final f in freighters()) {
      if (!view.contains(Offset(f.x, f.y))) continue;
      final frame = rotationFrame(f.angle);
      drawPixelSprite(canvas, image, f.x, f.y, src: Rect.fromLTWH(frame * shipFrameSize, 0, shipFrameSize, shipFrameSize));
    }
  }
}
