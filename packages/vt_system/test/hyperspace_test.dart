import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final galaxy = Galaxy.standard();
  GalaxySystem sys(String id) => galaxy.system(id)!;

  group('HyperspaceField', () {
    test('startet fast gleichmäßig um die Grunddichte', () {
      final field = HyperspaceField.initial(galaxy.seed);
      for (final d in field.density) {
        expect(d, inInclusiveRange(0.7, 1.3));
      }
      expect(field.total / field.density.length, closeTo(HyperspaceField.baseDensity, 0.05));
    });

    test('Nutzung verdichtet die Strecke, die Gesamtmenge bleibt erhalten', () {
      final field = HyperspaceField.initial(1);
      final total = field.total;
      final a = sys('vesta'), b = sys('kessel');
      final before = field.meanAlong(a, b);
      for (var day = 0; day < 20; day++) {
        field.recordJump(a, b, 2);
        field.advanceDay();
      }
      expect(field.meanAlong(a, b), greaterThan(before * 1.5));
      expect(field.total, closeTo(total, 1e-6));
      for (final d in field.density) {
        expect(d, inInclusiveRange(0, HyperspaceField.maxDensity));
      }
    });

    test('neben einer viel genutzten Straße dünnt das Feld aus', () {
      final field = HyperspaceField.initial(1);
      final a = sys('vesta'), b = sys('kessel');
      final road = HyperspaceField.cellsAlong(a.x, a.y, b.x, b.y).toSet();
      // Zellen zwei Schritte neben der Straße: dort entsteht der Graben.
      const n = HyperspaceField.size;
      int distance(int cell) => road.map((r) => ((r % n) - (cell % n)).abs() > ((r ~/ n) - (cell ~/ n)).abs()
          ? ((r % n) - (cell % n)).abs()
          : ((r ~/ n) - (cell ~/ n)).abs()).reduce((a, b) => a < b ? a : b);
      final beside = {for (var cell = 0; cell < n * n; cell++) if (distance(cell) == 2) cell};
      double mean(Iterable<int> cells) => cells.fold(0.0, (s, c) => s + field.density[c]) / cells.length;
      final before = mean(beside);
      for (var day = 0; day < 40; day++) {
        field.recordJump(a, b, 3);
        field.advanceDay();
      }
      expect(mean(beside), lessThan(before * 0.8));
    });

    test('ungenutzt glättet sich eine Straße langsam wieder', () {
      final field = HyperspaceField.initial(1);
      final a = sys('vesta'), b = sys('kessel');
      for (var day = 0; day < 30; day++) {
        field.recordJump(a, b, 3);
        field.advanceDay();
      }
      final peak = field.meanAlong(a, b);
      for (var day = 0; day < 200; day++) {
        field.advanceDay();
      }
      expect(field.meanAlong(a, b), lessThan(peak));
    });

    test('NPC-Verkehr: Straßen im Allianz-Raum, Löcher daneben, Rand unberührt', () {
      final field = HyperspaceField.forGalaxy(galaxy);
      // Allianz-Ring ist eine Straße.
      expect(field.meanAlong(sys('vesta'), sys('aurelia')), greaterThan(1.5));
      expect(field.density.where((d) => d < HyperspaceField.holeThreshold), isNotEmpty);
      // Weit draußen (Ecke des Rasters) bleibt es bei der Grunddichte.
      expect(field.density.first, closeTo(HyperspaceField.baseDensity, 0.35));
      expect(field.total, closeTo(HyperspaceField.initial(galaxy.seed).total, 1e-6));
    });

    test('gleiche Galaxie, gleiches Feld', () {
      expect(HyperspaceField.forGalaxy(galaxy).density, HyperspaceField.forGalaxy(Galaxy.standard()).density);
    });

    test('Spielstand: toJson und fromJson', () {
      final field = HyperspaceField.forGalaxy(galaxy);
      final copy = HyperspaceField.fromJson(field.toJson())!;
      for (var i = 0; i < field.density.length; i++) {
        expect(copy.density[i], closeTo(field.density[i], 0.001));
        expect(copy.traffic[i], closeTo(field.traffic[i], 0.001));
      }
      expect(HyperspaceField.fromJson({'density': [1], 'traffic': [0]}), isNull);
    });
  });
}
