import 'package:flutter/painting.dart';

/// Kartenfarben je Biom (Roadmap Kolonie 19.12.2026): Planetenscan und
/// Minikarte zeigen fremde Welten in den Farben ihrer Kachelsätze statt im
/// Grün der Heimatwelt. `null` und `terran` stehen für die Heimatwelt.
abstract final class BiomePalette {
  static Color ground(String? biome) => switch (biome) {
    'desert' => const Color(0xFFD8B26A),
    'ice' => const Color(0xFFDCEBF2),
    'volcanic' => const Color(0xFF4A3F3C),
    'rocky' => const Color(0xFF8C7F70),
    _ => const Color(0xFF5E9E4A),
  };

  static Color growth(String? biome) => switch (biome) {
    'desert' => const Color(0xFF8E9A4E),
    'ice' => const Color(0xFF7FA5A0),
    'volcanic' => const Color(0xFF2B2624),
    'rocky' => const Color(0xFF6E6A62),
    _ => const Color(0xFF2F6B32),
  };

  static Color water(String? biome) => biome == 'ice' ? const Color(0xFF9FD3E8) : const Color(0xFF3B6FB0);

  static const Color rock = Color(0xFF7D7D85);
}
