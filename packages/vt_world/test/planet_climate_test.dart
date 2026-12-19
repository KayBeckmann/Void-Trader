import 'package:test/test.dart';
import 'package:vt_world/vt_world.dart';

/// Klima je Planetenart (Roadmap Kolonie 19.12.2026, Etappe 1).
void main() {
  /// Anteil je Kacheltyp der Oberfläche, grob abgetastet.
  Map<TileType, double> shares(World world) {
    final counts = <TileType, int>{};
    var total = 0;
    for (var y = -280; y < 280; y += 7) {
      for (var x = -840; x < 840; x += 7) {
        final type = world.surfaceTypeAt(x, y);
        counts[type] = (counts[type] ?? 0) + 1;
        total++;
      }
    }
    return {for (final e in counts.entries) e.key: e.value / total};
  }

  test('gemäßigtes Klima entspricht der bisherigen Biom-Regel', () {
    expect(surfaceTileForBiome(height: 0.25, moisture: 0.5, temperature: 0.5, climate: PlanetClimate.temperate), TileType.water);
    expect(surfaceTileForBiome(height: 0.5, moisture: 0.8, temperature: 0.5), TileType.forest);
  });

  test('Wüste: Senken sind trocken, kaum Wald', () {
    expect(surfaceTileForBiome(height: 0.25, moisture: 0.5, temperature: 0.5, climate: PlanetClimate.desert), isNot(TileType.water));
    expect(surfaceTileForBiome(height: 0.2, moisture: 0.5, temperature: 0.5, climate: PlanetClimate.desert), TileType.dirt);
    expect(surfaceTileForBiome(height: 0.5, moisture: 0.8, temperature: 0.5, climate: PlanetClimate.desert), TileType.grass);
  });

  test('Vulkan: früher Fels', () {
    expect(surfaceTileForBiome(height: 0.82, moisture: 0.4, temperature: 0.5, climate: PlanetClimate.volcanic), TileType.stone);
    expect(surfaceTileForBiome(height: 0.82, moisture: 0.4, temperature: 0.5), TileType.grass);
  });

  test('Fels liegt bei jedem Klima über der Rampenschwelle', () {
    for (final climate in [PlanetClimate.temperate, PlanetClimate.desert, PlanetClimate.ice, PlanetClimate.volcanic, PlanetClimate.rocky]) {
      expect(climate.rockLine, greaterThan(0.78));
    }
  });

  test('forBiome ordnet die Biome der Spielschicht zu', () {
    expect(PlanetClimate.forBiome('desert'), PlanetClimate.desert);
    expect(PlanetClimate.forBiome('volcanic'), PlanetClimate.volcanic);
    expect(PlanetClimate.forBiome(null), PlanetClimate.temperate);
    expect(PlanetClimate.forBiome('terran'), PlanetClimate.temperate);
  });

  test('Wüstenplaneten haben deutlich weniger Wasser und Wald als gemäßigte', () {
    final temperate = shares(World.planet(42));
    final desert = shares(World.planet(42, climate: PlanetClimate.desert));
    expect(desert[TileType.water] ?? 0, lessThan((temperate[TileType.water] ?? 0) / 2));
    expect(desert[TileType.forest] ?? 0, lessThan((temperate[TileType.forest] ?? 0) / 2));
  });

  test('surfaceTypeAt stimmt mit der erzeugten Oberfläche überein', () {
    final world = World.planet(7, climate: PlanetClimate.rocky);
    final probe = World.planet(7, climate: PlanetClimate.rocky);
    for (final (x, y) in [(0, 0), (14, 0), (100, 40), (-300, -120), (839, 5), (-840, 250), (500, 299), (3, 300)]) {
      expect(probe.surfaceTypeAt(x, y), world.tileAt(x, y, ZLevel.surface).type, reason: '($x, $y)');
    }
    // Ohne einen Chunk zu erzeugen.
    expect(probe.loadedChunkCount, 0);
  });

  test('Rampen haben auch auf Kolonie-Welten ein Gegenstück auf den Hügeln', () {
    final world = World.planet(11, climate: PlanetClimate.volcanic);
    var slopes = 0;
    for (var y = -200; y < 200; y += 3) {
      for (var x = -400; x < 400; x += 3) {
        if (world.surfaceTypeAt(x, y) != TileType.slope) continue;
        slopes++;
        expect(world.tileAt(x, y, ZLevel.hills).type, TileType.slope, reason: '($x, $y)');
        if (slopes > 40) return;
      }
    }
    expect(slopes, greaterThan(0));
  });
}
