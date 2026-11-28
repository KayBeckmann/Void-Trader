import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';

void main() {
  group('QuestLog', () {
    test('erster Auftrag ist sofort offen, ids sind eindeutig', () {
      final log = QuestLog();
      expect(log.currentFor('mara', 0)?.id, 'mara_1');
      final ids = [for (final chain in questChains.values) ...chain.map((q) => q.id)];
      expect(ids.toSet().length, ids.length);
      for (final entry in questChains.entries) {
        for (final quest in entry.value) {
          expect(quest.giverId, entry.key);
          expect(quest.wants, isNotEmpty);
        }
      }
    });

    test('Abgabe ohne Ware scheitert ohne Änderung', () {
      final log = QuestLog();
      final inventory = Inventory();
      expect(log.turnIn('mara', 0, inventory), QuestTurnIn.missingItems);
      expect(log.completedCount, 0);
    });

    test('Abgabe zieht Ware ab, zahlt aus, nächster Auftrag kommt morgen', () {
      final log = QuestLog();
      final inventory = Inventory()..add(Resource.wood, 5);
      expect(log.turnIn('mara', 0, inventory), QuestTurnIn.completed);
      expect(inventory.count(Resource.wood), 2);
      expect(inventory.count(Resource.credits), 15);
      expect(inventory.count(Resource.sample), 1);
      expect(log.completedCount, 1);
      expect(log.reputation, 1);
      expect(log.currentFor('mara', 0), isNull);
      expect(log.currentFor('mara', 1)?.id, 'mara_2');
    });

    test('openQuests listet je Bewohner höchstens einen Auftrag', () {
      final log = QuestLog();
      final open = log.openQuests(0);
      expect(open.length, questChains.length);
    });

    test('unbekannter Auftraggeber hat keinen Auftrag', () {
      expect(QuestLog().turnIn('niemand', 0, Inventory()), QuestTurnIn.noQuest);
    });
  });
}
