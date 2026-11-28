import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_world/vt_world.dart';

void main() {
  group('World Gebäude-Platzierung', () {
    test('platziert ein Gebäude auf einem begehbaren Tile', () {
      final world = World(1);
      world.setTileAt(0, 0, ZLevel.surface, const Tile(TileType.grass));

      final success = world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.wall);

      expect(success, isTrue);
      expect(world.buildingAt(0, 0, ZLevel.surface), BuildingType.wall);
    });

    test('verweigert Platzierung auf soliden Tiles', () {
      final world = World(1);
      world.setTileAt(0, 0, ZLevel.surface, const Tile(TileType.stone));

      final success = world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.wall);

      expect(success, isFalse);
      expect(world.buildingAt(0, 0, ZLevel.surface), isNull);
    });

    test('verweigert Platzierung auf bereits belegtem Tile', () {
      final world = World(1);
      world.setTileAt(0, 0, ZLevel.surface, const Tile(TileType.grass));
      world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.wall);

      final second = world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.workbench);

      expect(second, isFalse);
      expect(world.buildingAt(0, 0, ZLevel.surface), BuildingType.wall);
    });

    test('buildingAt liefert null ohne Platzierung', () {
      final world = World(1);
      expect(world.buildingAt(0, 0, ZLevel.surface), isNull);
    });

    test('removeBuildingAt entfernt ein Gebäude und meldet Erfolg', () {
      final world = World(1);
      world.setTileAt(0, 0, ZLevel.surface, const Tile(TileType.grass));
      world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.wall);

      final removed = world.removeBuildingAt(0, 0, ZLevel.surface);

      expect(removed, isTrue);
      expect(world.buildingAt(0, 0, ZLevel.surface), isNull);
    });

    test('removeBuildingAt meldet false, wenn nichts zu entfernen war', () {
      final world = World(1);
      expect(world.removeBuildingAt(5, 5, ZLevel.surface), isFalse);
    });

    test('Gebäude an unterschiedlichen Koordinaten/Ebenen beeinflussen sich nicht', () {
      final world = World(1);
      world.setTileAt(0, 0, ZLevel.surface, const Tile(TileType.grass));
      world.setTileAt(0, 0, ZLevel.cellar, const Tile(TileType.dirt));

      world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.wall);
      world.placeBuildingAt(0, 0, ZLevel.cellar, BuildingType.workbench);

      expect(world.buildingAt(0, 0, ZLevel.surface), BuildingType.wall);
      expect(world.buildingAt(0, 0, ZLevel.cellar), BuildingType.workbench);
    });

    test('mehrkachelige Gebäude belegen ihre ganze Grundfläche', () {
      final world = World(1);
      expect(world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.house), isTrue);

      for (var x = 0; x < 3; x++) {
        for (var y = 0; y < 3; y++) {
          expect(world.buildingAt(x, y, ZLevel.surface), BuildingType.house);
          expect(world.buildingAnchorAt(x, y, ZLevel.surface), (x: 0, y: 0));
        }
      }
      expect(world.buildingAt(3, 0, ZLevel.surface), isNull);
      expect(world.canEnter(2, 2, ZLevel.surface), isFalse);
    });

    test('mehrkachelige Gebäude überlappen nicht', () {
      final world = World(1);
      world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.house);
      expect(world.placeBuildingAt(2, 2, ZLevel.surface, BuildingType.market), isFalse);
      expect(world.placeBuildingAt(3, 0, ZLevel.surface, BuildingType.market), isTrue);
    });

    test('Abriss entfernt die ganze Grundfläche, auch über eine Randkachel', () {
      final world = World(1);
      world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.smelter);
      expect(world.removeBuildingAt(1, 1, ZLevel.surface), isTrue);
      expect(world.buildingAt(0, 0, ZLevel.surface), isNull);
      expect(world.buildingAt(1, 1, ZLevel.surface), isNull);
    });

    test('buildingsIntersecting findet große Gebäude auch mit Anker außerhalb', () {
      final world = World(1);
      world.placeBuildingAt(0, 0, ZLevel.surface, BuildingType.house);
      final found = world
          .buildingsIntersecting(minX: 2, minY: 2, maxX: 10, maxY: 10, z: ZLevel.surface)
          .toList();
      expect(found, [(x: 0, y: 0, type: BuildingType.house)]);
      expect(
        world.buildingsIntersecting(minX: 3, minY: 0, maxX: 10, maxY: 10, z: ZLevel.surface),
        isEmpty,
      );
    });

    test('Typänderungen werden für den Spielstand protokolliert, Wasserstände nicht', () {
      final world = World(1);
      world.setTileAt(30, 30, ZLevel.surface, const Tile(TileType.farmland));
      final before = world.tileAt(31, 30, ZLevel.surface);
      world.setTileAt(31, 30, ZLevel.surface, before.copyWith(waterLevel: before.isSolid ? 0 : 0.5));
      expect(world.tileTypeChanges[(x: 30, y: 30, z: ZLevel.surface)], TileType.farmland);
      expect(world.tileTypeChanges.containsKey((x: 31, y: 30, z: ZLevel.surface)), isFalse);
    });
  });
}
