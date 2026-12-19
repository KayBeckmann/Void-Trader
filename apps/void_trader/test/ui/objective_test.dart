import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:void_trader/ui/objective.dart';

void main() {
  JourneyObjectives build({
    Set<TechId> researched = const {},
    int labLevel = 1,
    int quests = 0,
    bool food = false,
    bool stored = false,
    Set<BuildingType> built = const {},
    int drones = 0,
    int deliveries = 0,
    bool assembled = false,
    bool launched = false,
    List<TechId> ready = const [],
  }) => buildJourneyObjectives(
    researched: researched,
    labLevel: labLevel,
    questsCompleted: quests,
    foodEverHarvested: food,
    storedInStorage: stored,
    built: built,
    droneCount: drones,
    droneDeliveries: deliveries,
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
      final journey = build(quests: 1, food: true, stored: true, built: {BuildingType.workbench});
      expect(journey.objectives.take(3).every((o) => o.isComplete), isTrue);
    });

    test('der Akt folgt der Laborstufe, nicht der Zahl erforschter Techs', () {
      final act1 = techTree.values.where((t) => t.act == 1).map((t) => t.id).toSet();
      expect(build(researched: act1).title, contains('Akt 1'));
      expect(currentAct(2), 2);
      expect(build(labLevel: 2).title, contains('Akt 2'));
      expect(build(labLevel: 3).title, contains('Akt 3'));
    });

    test('Akt 2 zählt Drohnenlieferungen', () {
      final journey = build(labLevel: 2, drones: 1, deliveries: 7);
      expect(journey.objectives.any((o) => o.description.contains('7/20')), isTrue);
      expect(journey.objectives.firstWhere((o) => o.description.contains('Drohnenhub')).isComplete, isTrue);
    });

    test('erforschbare Tech erscheint als Hinweis', () {
      final journey = build(ready: [TechId.workbench]);
      expect(journey.objectives.last.description, contains('Werkbank'));
    });

    test('nach dem Start ist die Reise geschafft, als Nächstes kommt die eigene Kolonie', () {
      final journey = build(launched: true);
      expect(journey.title, 'Void Trader');
      expect(journey.objectives.first.isComplete, isTrue);
      expect(journey.objectives.last.description, contains('Kolonie'));
      expect(journey.objectives.last.isComplete, isFalse);
      final founded = buildJourneyObjectives(
        researched: const {},
        labLevel: 3,
        questsCompleted: 0,
        foodEverHarvested: false,
        storedInStorage: false,
        built: const {},
        droneCount: 0,
        droneDeliveries: 0,
        shipAssembled: true,
        launched: true,
        readyToResearch: const [],
        colonies: 1,
      );
      expect(founded.objectives.last.isComplete, isTrue);
    });
  });
}
