import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';

void main() {
  group('Tech-Tree', () {
    test('jede Tech ist definiert, Voraussetzungen liegen im selben oder früheren Akt', () {
      for (final id in TechId.values) {
        final tech = techFor(id);
        expect(tech.id, id);
        for (final pre in tech.prerequisites) {
          expect(techFor(pre).act, lessThanOrEqualTo(tech.act), reason: '$id ← $pre');
          expect(TechId.values.indexOf(pre), lessThan(TechId.values.indexOf(id)));
        }
      }
    });

    test('jedes freigeschaltete Rezept existiert', () {
      for (final tech in techTree.values) {
        for (final recipeId in tech.unlocksRecipes) {
          expect(() => recipeById(recipeId), returnsNormally, reason: recipeId);
        }
      }
    });

    test('jedes forschungspflichtige Gebäude ist vom Spieler baubar', () {
      for (final tech in techTree.values) {
        for (final type in tech.unlocksBuildings) {
          expect(buildingDefinitionFor(type).playerBuildable, isTrue, reason: '$type');
        }
      }
    });
  });

  group('ResearchState', () {
    test('ohne Meilenstein und Punkte ist die Werkbank nicht erforschbar', () {
      final state = ResearchState();
      expect(state.status(TechId.workbench), TechStatus.needsMilestone);
      expect(state.research(TechId.workbench), isFalse);
      expect(state.isBuildingUnlocked(BuildingType.workbench), isFalse);
    });

    test('Meilenstein erreicht gibt eine Erkenntnis und einen Bonuspunkt', () {
      final state = ResearchState();
      expect(state.record(StatId.woodGathered, 4), isEmpty);
      final reached = state.record(StatId.woodGathered);
      expect(reached, contains(TechId.workbench));
      expect(state.points, ResearchState.milestoneBonusPoints);
      // Nur einmal.
      expect(state.record(StatId.woodGathered), isEmpty);
    });

    test('mit Meilenstein und Punkten wird erforscht und freigeschaltet', () {
      final state = ResearchState();
      state.record(StatId.woodGathered, 5);
      state.points = 2;
      expect(state.status(TechId.workbench), TechStatus.ready);
      expect(state.research(TechId.workbench), isTrue);
      expect(state.points, 0);
      expect(state.isBuildingUnlocked(BuildingType.workbench), isTrue);
      expect(state.isRecipeUnlocked('component'), isTrue);
    });

    test('Voraussetzungen sperren Folge-Techs', () {
      final state = ResearchState();
      state.record(StatId.woodGathered, 20);
      state.points = 50;
      expect(state.status(TechId.carpentry), TechStatus.locked);
      state.research(TechId.workbench);
      expect(state.status(TechId.carpentry), TechStatus.ready);
    });

    test('zu wenig Punkte meldet needsPoints', () {
      final state = ResearchState();
      state.record(StatId.stoneMined, 10);
      state.points = 0;
      expect(state.status(TechId.stonework), TechStatus.needsPoints);
    });

    test('Effekte gelten erst nach der Forschung', () {
      final state = ResearchState();
      expect(state.hasEffect(TechEffect.tillSoil), isFalse);
      state.unlockAll();
      expect(state.hasEffect(TechEffect.tillSoil), isTrue);
    });

    test('Markt ist ohne Forschung baubar', () {
      expect(ResearchState().isBuildingUnlocked(BuildingType.market), isTrue);
    });
  });

  group('Rezepte', () {
    test('Schmelzofen- und Raffinerierezepte laufen über Zeit', () {
      expect(recipeById('ingot').station, BuildingType.smelter);
      expect(recipeById('ingot').durationSeconds, greaterThan(0));
      expect(recipesFor(BuildingType.shipyard).map((r) => r.id), ['hullPlate', 'thruster', 'navCore']);
    });
  });

  group('Spielstand', () {
    test('ResearchState übersteht toJson/fromJson', () {
      final state = ResearchState()..record(StatId.woodGathered, 7);
      state.points = 4;
      state.research(TechId.workbench);
      final restored = ResearchState.fromJson(state.toJson());
      expect(restored.points, state.points);
      expect(restored.isResearched(TechId.workbench), isTrue);
      expect(restored.stat(StatId.woodGathered), 7);
      // Bereits gemeldete Meilensteine werden nicht erneut belohnt.
      expect(restored.record(StatId.woodGathered), isEmpty);
    });

    test('QuestLog übersteht toJson/fromJson', () {
      final log = QuestLog();
      log.turnIn('mara', 0, Inventory()..add(Resource.wood, 3));
      final restored = QuestLog.fromJson(log.toJson());
      expect(restored.completedCount, 1);
      expect(restored.currentFor('mara', 0), isNull);
      expect(restored.currentFor('mara', 1)?.id, 'mara_2');
    });
  });
}
