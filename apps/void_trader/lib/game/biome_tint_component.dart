import 'dart:ui';

import 'package:flame/components.dart';

/// Leichte Farbstimmung über einer Landezone (Glut, Kälte, Hitze, Staub);
/// auf der Heimatwelt ohne Biom unsichtbar.
class BiomeTintComponent extends Component {
  final String? Function() biomeProvider;
  final Rect Function() visibleRect;

  BiomeTintComponent({required this.biomeProvider, required this.visibleRect});

  static Color? tintFor(String? biome) => switch (biome) {
    null => null,
    'volcanic' => const Color(0x22E44537),
    'ice' => const Color(0x1876E4FF),
    'desert' => const Color(0x14FDBE53),
    _ => const Color(0x103A4466),
  };

  @override
  void render(Canvas canvas) {
    final color = tintFor(biomeProvider());
    if (color == null) return;
    final view = visibleRect();
    if (!view.isFinite || view.isEmpty) return;
    canvas.drawRect(view, Paint()..color = color);
  }
}
