import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:void_trader/ui/objective.dart';

void main() {
  JourneyObjectives build({
    Set<TechId> researched = const {},
    int quests = 0,
    bool food = false,
    bool assembled = false,
    bool launched = false,
    List<TechId> ready = const [],
  }) => buildJourneyObjectives(
    researched: researched,
    questsCompleted: quests,
    foodEverHarvested: food,
    shipAssembled: assembled,
    launched: launched,
    readyToResearch: ready,
  );

  group('buildJourneyObjectives', () {
    test('Spielbeginn: Akt 1, alles offen', () {
      final journey = build();
      expect(journey.title, contains('Akt 1'));
      expect(journey.objectives.every((o) => !o.isComplete), isTrue);
    });

    test('erledigte Schritte werden abgehakt', () {
      final journey = build(researched: {TechId.workbench}, quests: 1, food: true);
      expect(journey.objectives.take(3).every((o) => o.isComplete), isTrue);
    });

    test('nach allen Akt-1-Techs beginnt Akt 2', () {
      final act1 = techTree.values.where((t) => t.act == 1).map((t) => t.id).toSet();
      expect(currentAct(act1), 2);
      expect(build(researched: act1).title, contains('Akt 2'));
    });

    test('erforschbare Tech erscheint als Hinweis', () {
      final journey = build(ready: [TechId.workbench]);
      expect(journey.objectives.last.description, contains('Werkbank'));
    });

    test('nach dem Start ist die Reise geschafft', () {
      final journey = build(launched: true);
      expect(journey.title, 'Void Trader');
      expect(journey.objectives.single.isComplete, isTrue);
    });
  });
}
