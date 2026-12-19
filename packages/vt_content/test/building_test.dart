import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';

void main() {
  group('BuildingDefinition', () {
    test('jeder BuildingType hat eine Definition', () {
      for (final type in BuildingType.values) {
        expect(buildingDefinitions.containsKey(type), isTrue, reason: '$type fehlt');
      }
    });

    test('buildingDefinitionFor liefert die passende Definition', () {
      final wall = buildingDefinitionFor(BuildingType.wall);
      expect(wall.type, BuildingType.wall);
      expect(wall.buildCost, {Resource.stone: 3});
    });

    test('Baukosten baubarer Gebäude sind nie leer', () {
      for (final definition in buildingDefinitions.values) {
        if (!definition.playerBuildable) continue;
        expect(definition.buildCost, isNotEmpty, reason: '${definition.name} hat keine Kosten');
      }
    });

    test('Dorfgebäude sind nicht vom Spieler baubar', () {
      // Der Brunnen ist seit Kolonie Etappe 3 baubar (Wasser für Siedler).
      for (final type in [
        BuildingType.house,
        BuildingType.noticeBoard,
        BuildingType.terminal,
        BuildingType.wreck,
        BuildingType.workshop,
      ]) {
        expect(playerBuildableTypes, isNot(contains(type)));
      }
      expect(playerBuildableTypes, contains(BuildingType.smelter));
      expect(playerBuildableTypes, contains(BuildingType.well));
    });
  });

  group('BuildingFootprint', () {
    test('große Gebäude belegen mehrere Kacheln', () {
      expect(BuildingType.house.footprint, (width: 3, height: 3));
      expect(BuildingType.landingPad.footprint, (width: 3, height: 3));
      expect(BuildingType.smelter.footprint, (width: 2, height: 2));
      expect(BuildingType.wall.footprint, (width: 1, height: 1));
    });
  });

  group('BuildingMovement', () {
    test('jedes Gebäude blockiert die Bewegung, außer Leiter und Stromkabel (Roadmap MOV-01)', () {
      for (final type in BuildingType.values) {
        if (type == BuildingType.ladder || type == BuildingType.cable) continue;
        expect(type.blocksMovement, isTrue, reason: '$type sollte blockieren');
      }
    });

    test(
      'Leiter und Kabel blockieren bewusst nicht (Klettermechanik, begehbare Leitungen)',
      () {
        expect(BuildingType.ladder.blocksMovement, isFalse);
        expect(BuildingType.cable.blocksMovement, isFalse);
      },
    );
  });
}
