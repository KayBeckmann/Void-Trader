import 'dart:ui';

import 'package:flame/components.dart';

/// Zeigt die Reichweite eines Gebäudes als halbtransparentes Feld (Feedback
/// 28.11.2026: Lager, Generator, Pumpe und Drohnenhub wirken „in einem
/// Umkreis“) — beim Bauen um die Vorschau, sonst um das offene Gebäude.
class RangeOverlayComponent extends Component {
  final ({int minX, int minY, int maxX, int maxY})? Function() rectProvider;

  /// Einzelne Kacheln, etwa die Vorschau einer Kabelstrecke.
  final List<({int x, int y})> Function()? tilesProvider;
  final double tileSize;

  RangeOverlayComponent({required this.rectProvider, this.tilesProvider, required this.tileSize});

  final Paint _tilePaint = Paint()..color = const Color(0x66FDBE53);

  final Paint _fill = Paint()..color = const Color(0x1F76E4FF);
  final Paint _stroke = Paint()
    ..color = const Color(0xAA76E4FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  @override
  void render(Canvas canvas) {
    for (final tile in tilesProvider?.call() ?? const <({int x, int y})>[]) {
      canvas.drawRect(Rect.fromLTWH(tile.x * tileSize, tile.y * tileSize, tileSize, tileSize).deflate(4), _tilePaint);
    }
    final area = rectProvider();
    if (area == null) return;
    final rect = Rect.fromLTRB(
      area.minX * tileSize,
      area.minY * tileSize,
      (area.maxX + 1) * tileSize,
      (area.maxY + 1) * tileSize,
    );
    canvas.drawRect(rect, _fill);
    canvas.drawRect(rect.deflate(1), _stroke);
  }
}
