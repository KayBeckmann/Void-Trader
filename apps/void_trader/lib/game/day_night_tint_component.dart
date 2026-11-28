import 'dart:ui';

import 'package:flame/components.dart';

/// Färbt den sichtbaren Ausschnitt je nach Tageszeit ein (Konzept-Neustart
/// 28.11.2026): mittags neutral, abends warm, nachts dunkelblau. Unter Tage
/// gibt es keinen Tageslichtwechsel.
class DayNightTintComponent extends PositionComponent {
  /// Tageszeit in `[0, 1)`, 0 = Mitternacht, 0.5 = Mittag.
  final double Function() timeOfDayProvider;
  final bool Function() isUndergroundProvider;
  final ({int minX, int minY, int maxX, int maxY}) Function() visibleTilesProvider;
  final double tileSize;

  DayNightTintComponent({
    required this.timeOfDayProvider,
    required this.isUndergroundProvider,
    required this.visibleTilesProvider,
    this.tileSize = 32,
  });

  final Paint _paint = Paint();

  /// Tönung für eine Tageszeit; transparent tagsüber.
  static Color tintFor(double timeOfDay) {
    final hour = timeOfDay * 24;
    if (hour >= 8 && hour < 17) return const Color(0x00000000);
    if (hour >= 17 && hour < 19.5) {
      final t = (hour - 17) / 2.5;
      return Color.fromARGB((t * 70).round(), 0xE3, 0x86, 0x28);
    }
    if (hour >= 19.5 && hour < 21) {
      final t = (hour - 19.5) / 1.5;
      return Color.lerp(const Color(0x46E38628), const Color(0x9E101838), t)!;
    }
    if (hour >= 21 || hour < 5) return const Color(0x9E101838);
    final t = (hour - 5) / 3;
    return Color.lerp(const Color(0x9E101838), const Color(0x00FFE0B0), t)!;
  }

  @override
  void render(Canvas canvas) {
    if (isUndergroundProvider()) return;
    final color = tintFor(timeOfDayProvider());
    if (color.a == 0) return;
    final view = visibleTilesProvider();
    _paint.color = color;
    canvas.drawRect(
      Rect.fromLTRB(
        view.minX * tileSize,
        view.minY * tileSize,
        (view.maxX + 1) * tileSize,
        (view.maxY + 1) * tileSize,
      ),
      _paint,
    );
  }
}
