import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import 'space_sprites.dart';

/// Sternenhimmel mit Parallax: mehrere Ebenen Pixelsterne und ferne Nebel,
/// die sich langsamer bewegen als der Vordergrund. Alles wird aus der
/// Zellposition erwürfelt — nichts muss gespeichert werden.
class StarfieldComponent extends Component {
  final Rect Function() visibleRect;
  final Vector2 Function() cameraCenter;
  final SpaceSprites Function() sprites;

  StarfieldComponent({required this.visibleRect, required this.cameraCenter, required this.sprites}) : super(priority: -100);

  static const _layers = [
    _StarLayer(parallax: 0.06, cell: 150, perCell: 2, colors: [Color(0xFF3A4466), Color(0xFF5A6988)]),
    _StarLayer(parallax: 0.18, cell: 170, perCell: 2, colors: [Color(0xFF8B9BB4), Color(0xFF5A6988), Color(0xFF9B4CA3)]),
    _StarLayer(parallax: 0.4, cell: 260, perCell: 1, colors: [Color(0xFFC0CBDC), Color(0xFFE4EDF9), Color(0xFFFDBE53), Color(0xFF76E4FF)], bright: true),
  ];

  double _time = 0;
  final Paint _paint = Paint()..isAntiAlias = false;
  final Paint _nebulaPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;

  @override
  void update(double dt) {
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final view = visibleRect();
    if (!view.isFinite || view.isEmpty) return;
    final center = cameraCenter();
    canvas.drawRect(view.inflate(4), _paint..color = const Color(0xFF0A0C18));
    _renderNebulae(canvas, view, center);
    for (var i = 0; i < _layers.length; i++) {
      _renderLayer(canvas, view, center, _layers[i], i);
    }
  }

  void _renderNebulae(Canvas canvas, Rect view, Vector2 center) {
    const parallax = 0.04;
    const cell = 1300.0;
    const scale = 4.0;
    final offsetX = center.x * (1 - parallax);
    final offsetY = center.y * (1 - parallax);
    final layerView = view.translate(-offsetX, -offsetY).inflate(128 * scale);
    final images = sprites().nebulae;
    for (var cy = (layerView.top / cell).floor(); cy <= (layerView.bottom / cell).floor(); cy++) {
      for (var cx = (layerView.left / cell).floor(); cx <= (layerView.right / cell).floor(); cx++) {
        final h = _hash(cx, cy, 99);
        if (h % 100 > 38) continue;
        final image = images[h % images.length];
        final x = (cx + _unit(h, 1)) * cell + offsetX;
        final y = (cy + _unit(h, 2)) * cell + offsetY;
        drawPixelSprite(canvas, image, x, y, scale: scale, paint: _nebulaPaint);
      }
    }
  }

  void _renderLayer(Canvas canvas, Rect view, Vector2 center, _StarLayer layer, int index) {
    final offsetX = center.x * (1 - layer.parallax);
    final offsetY = center.y * (1 - layer.parallax);
    final layerView = view.translate(-offsetX, -offsetY);
    for (var cy = (layerView.top / layer.cell).floor(); cy <= (layerView.bottom / layer.cell).floor(); cy++) {
      for (var cx = (layerView.left / layer.cell).floor(); cx <= (layerView.right / layer.cell).floor(); cx++) {
        for (var k = 0; k < layer.perCell; k++) {
          final h = _hash(cx, cy, index * 7 + k);
          final x = ((cx + _unit(h, 1)) * layer.cell + offsetX) / spacePixel;
          final y = ((cy + _unit(h, 2)) * layer.cell + offsetY) / spacePixel;
          var color = layer.colors[h % layer.colors.length];
          var size = spacePixel;
          if (layer.bright && h % 7 == 0) {
            size = spacePixel * 2;
            // Funkeln
            final twinkle = 0.6 + 0.4 * math.sin(_time * 2 + (h % 100));
            color = color.withValues(alpha: twinkle);
          }
          canvas.drawRect(Rect.fromLTWH(x.roundToDouble() * spacePixel, y.roundToDouble() * spacePixel, size, size), _paint..color = color);
        }
      }
    }
  }

  static int _hash(int x, int y, int salt) {
    var h = (x * 374761393 + y * 668265263 + salt * 982451653) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
    return h ^ (h >> 16);
  }

  static double _unit(int h, int channel) => ((h >> (channel * 5)) & 0x3ff) / 1024;
}

class _StarLayer {
  final double parallax;
  final double cell;
  final int perCell;
  final List<Color> colors;
  final bool bright;

  const _StarLayer({required this.parallax, required this.cell, required this.perCell, required this.colors, this.bright = false});
}
