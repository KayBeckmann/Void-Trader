import 'package:test/test.dart';
import 'package:vt_core/vt_core.dart';

void main() {
  group('Crop', () {
    test('startet ungewachsen und nicht erntereif', () {
      final crop = Crop();
      expect(crop.growthProgress, 0.0);
      expect(crop.isReady, isFalse);
    });

    test('wächst pro Nacht eine Stufe und ist nach zwei Nächten reif', () {
      final crop = Crop();
      crop.growOvernight();
      expect(crop.growthProgress, closeTo(0.5, 0.0001));
      expect(crop.isReady, isFalse);
      crop.growOvernight();
      expect(crop.isReady, isTrue);
      expect(crop.growthProgress, 1.0);
    });

    test('doppeltes Wachstum (Bewässerung) macht in einer Nacht reif', () {
      final crop = Crop()..growOvernight(2);
      expect(crop.isReady, isTrue);
    });

    test('wächst nicht über die Reife hinaus', () {
      final crop = Crop()..growOvernight(5);
      expect(crop.nightsGrown, Crop.defaultNightsToRipen);
    });
  });

  group('Stamina', () {
    test('startet voll und zieht nur ab, wenn genug da ist', () {
      final stamina = Stamina();
      expect(stamina.value, Stamina.max);
      expect(stamina.spend(30), isTrue);
      expect(stamina.value, 70);
      expect(stamina.spend(80), isFalse);
      expect(stamina.value, 70);
    });

    test('restore deckelt bei max, refill füllt auf', () {
      final stamina = Stamina(10);
      stamina.restore(500);
      expect(stamina.value, Stamina.max);
      stamina.set(0);
      expect(stamina.isExhausted, isTrue);
      stamina.refill();
      expect(stamina.fraction, 1.0);
    });
  });

  group('Inventory Spielstand', () {
    test('toJson/restoreFromJson ergeben denselben Inhalt', () {
      final inventory = Inventory()
        ..add(Resource.stone, 3)
        ..add(Resource.sample, 2);
      final restored = Inventory()
        ..add(Resource.wood, 9)
        ..restoreFromJson(inventory.toJson());
      expect(restored.snapshot, inventory.snapshot);
    });
  });
}
