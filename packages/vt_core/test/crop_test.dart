import 'package:test/test.dart';
import 'package:vt_core/vt_core.dart';

void main() {
  group('Crop', () {
    test('startet ungewachsen und nicht erntereif', () {
      final crop = Crop();
      expect(crop.growthProgress, 0.0);
      expect(crop.isReady, isFalse);
    });

    test('Konstruktion wirft bei growthProgress außerhalb [0,1]', () {
      expect(() => Crop(growthProgress: -0.1), throwsA(isA<AssertionError>()));
      expect(() => Crop(growthProgress: 1.1), throwsA(isA<AssertionError>()));
    });

    test('tick lässt den Fortschritt über die Zeit wachsen', () {
      final crop = Crop();
      crop.tick(Crop.growthDurationSeconds / 2);
      expect(crop.growthProgress, closeTo(0.5, 0.0001));
      expect(crop.isReady, isFalse);
    });

    test('ist erntereif, sobald die Wachstumsdauer erreicht ist', () {
      final crop = Crop();
      crop.tick(Crop.growthDurationSeconds);
      expect(crop.isReady, isTrue);
      expect(crop.growthProgress, 1.0);
    });

    test('wächst nicht über 1.0 hinaus, auch bei überschüssiger Zeit', () {
      final crop = Crop();
      crop.tick(Crop.growthDurationSeconds * 2);
      expect(crop.growthProgress, 1.0);
    });

    test('tut nichts, sobald erntereif', () {
      final crop = Crop(growthProgress: 1.0);
      crop.tick(100);
      expect(crop.growthProgress, 1.0);
    });

    test('tut nichts bei dtSeconds <= 0', () {
      final crop = Crop();
      crop.tick(0);
      expect(crop.growthProgress, 0.0);
      crop.tick(-1);
      expect(crop.growthProgress, 0.0);
    });

    test('mehrere kleine Ticks summieren sich korrekt', () {
      final crop = Crop();
      // Absichtlich etwas mehr als genau 1/11 je Tick: zehn exakte
      // Zehntel-Ticks könnten durch Fließkomma-Rundung knapp unter 1.0
      // bleiben (0.1 ist binär nicht exakt darstellbar) — das Verhalten
      // an der Grenze interessiert hier nicht, nur dass viele kleine
      // Ticks insgesamt zur Erntereife führen.
      for (var i = 0; i < 11; i++) {
        crop.tick(Crop.growthDurationSeconds / 10);
      }
      expect(crop.isReady, isTrue);
    });
  });
}
