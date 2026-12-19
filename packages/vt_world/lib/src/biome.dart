import 'tile.dart';

/// Klima einer Planetenwelt (Roadmap Kolonie 19.12.2026, Etappe 1): je
/// Planetenart andere Schwellen für Wasser, Fels und Wald. Die Heimatwelt
/// ist [temperate]; Kolonie-Welten nehmen das Klima ihrer Planetenart.
/// Fels bleibt oberhalb der Rampenschwelle (0.78), damit es auf jeder Welt
/// Hügel gibt.
class PlanetClimate {
  /// Darunter liegt Wasser, bis [waterLine] + 0.05 ein Uferstreifen.
  final double waterLine;

  /// Darüber liegt felsiges Hochland.
  final double rockLine;

  /// Wird auf die Feuchte addiert: negativ = trockener, weniger Wald.
  final double moistureShift;

  const PlanetClimate({this.waterLine = 0.30, this.rockLine = 0.85, this.moistureShift = 0});

  /// Wie die Heimatwelt.
  static const PlanetClimate temperate = PlanetClimate();

  /// Kaum Seen, wenig Bewuchs.
  static const PlanetClimate desert = PlanetClimate(waterLine: 0.18, moistureShift: -0.3);

  /// Seen wie auf der Heimatwelt (im Eis-Look gefroren), etwas weniger Bewuchs.
  static const PlanetClimate ice = PlanetClimate(waterLine: 0.28, moistureShift: -0.12);

  /// Wenig Wasser, viel Fels.
  static const PlanetClimate volcanic = PlanetClimate(waterLine: 0.2, rockLine: 0.8, moistureShift: -0.2);

  /// Karges Gestein: wenig Wasser, mehr Fels.
  static const PlanetClimate rocky = PlanetClimate(waterLine: 0.22, rockLine: 0.81, moistureShift: -0.25);

  /// Klima zu einem Biom-Namen der Spielschicht (`desert`, `ice`,
  /// `volcanic`, `rocky`); alles andere ist gemäßigt.
  static PlanetClimate forBiome(String? biome) => switch (biome) {
    'desert' => desert,
    'ice' => ice,
    'volcanic' => volcanic,
    'rocky' => rocky,
    _ => temperate,
  };
}

/// Reine, headless testbare Klassifikationsfunktion für die
/// Oberflächengenerierung (Roadmap Phase 2: Biome, Höhen-/Feuchtigkeits-/
/// Temperaturkarten).
///
/// Alle Eingaben werden als Werte in `[0, 1)` erwartet (siehe `NoiseField`
/// in noise.dart). Absichtlich simpel gehalten (Schwellenwerte statt
/// komplexer Übergangsfunktionen) — "Generation V1" nach Roadmap.
TileType surfaceTileForBiome({
  required double height,
  required double moisture,
  required double temperature,
  PlanetClimate climate = PlanetClimate.temperate,
}) {
  // Niedrig gelegene Bereiche: Wasserquellen/kleine Seen, mit schmalem
  // Uferstreifen davor.
  if (height < climate.waterLine) return TileType.water;
  if (height < climate.waterLine + 0.05) return TileType.dirt;

  // Hoch gelegene Bereiche: felsiges Hochland.
  if (height > climate.rockLine) return TileType.stone;

  moisture += climate.moistureShift;

  // Feuchtes Klima: Wald.
  if (moisture > 0.62) return TileType.forest;

  // Trockenes, warmes Klima: karger Boden statt Wiese.
  if (moisture < 0.25 && temperature > 0.55) return TileType.dirt;

  // Standardfall: Wiese.
  return TileType.grass;
}
