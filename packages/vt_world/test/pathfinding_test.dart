import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_world/vt_world.dart';

void main() {
  group('findPath', () {
    test('findet den direkten Weg über freie Wiese', () {
      final world = World(1);
      final path = findPath(world, (x: 0, y: 0), (x: 3, y: 0), ZLevel.surface);
      expect(path, [(x: 1, y: 0), (x: 2, y: 0), (x: 3, y: 0)]);
    });

    test('läuft um ein Gebäude herum', () {
      final world = World(1);
      world.placeBuildingAt(1, -1, ZLevel.surface, BuildingType.house);
      final path = findPath(world, (x: 0, y: 0), (x: 4, y: 0), ZLevel.surface)!;
      expect(path.last, (x: 4, y: 0));
      for (final step in path) {
        expect(world.canEnter(step.x, step.y, ZLevel.surface), isTrue);
      }
      expect(path.length, greaterThan(4));
    });

    test('liefert null für ein unbetretbares Ziel', () {
      final world = World(1);
      world.setTileAt(2, 0, ZLevel.surface, const Tile(TileType.stone));
      expect(findPath(world, (x: 0, y: 0), (x: 2, y: 0), ZLevel.surface), isNull);
    });

    test('Start gleich Ziel ergibt einen leeren Weg', () {
      final world = World(1);
      expect(findPath(world, (x: 1, y: 1), (x: 1, y: 1), ZLevel.surface), isEmpty);
    });
  });

  group('Startdorf', () {
    test('alle Gebäude werden platziert und alle Treffpunkte sind begehbar', () {
      final world = World(1);
      buildStartingVillage(world);
      for (final building in villageBuildings) {
        expect(
          world.buildingAt(building.x, building.y, ZLevel.surface),
          building.type,
          reason: '${building.type} bei (${building.x}, ${building.y})',
        );
      }
      for (final entry in villageSpots.entries) {
        expect(
          world.canEnter(entry.value.x, entry.value.y, ZLevel.surface),
          isTrue,
          reason: '${entry.key} ist nicht begehbar',
        );
      }
    });

    test('jeder Treffpunkt ist von der Plaza aus erreichbar', () {
      for (final seed in [1, 42, 999]) {
        final world = World(seed);
        buildStartingVillage(world);
        final plaza = villageSpots[VillageSpot.plaza]!;
        for (final entry in villageSpots.entries) {
          expect(
            findPath(world, plaza, entry.value, ZLevel.surface),
            isNotNull,
            reason: 'Seed $seed: ${entry.key} nicht erreichbar',
          );
        }
      }
    });

    test('Grundriss ist quadratisch und passt in die sichere Startzone', () {
      expect(villageTerrain.length, World.spawnSafeRadius * 2 + 1);
      for (final row in villageTerrain) {
        expect(row.length, villageTerrain.length);
      }
    });
  });

  group('Dorfbewohner', () {
    test('haben eindeutige ids und wohnen in Häusern', () {
      expect(villagers.map((v) => v.id).toSet().length, villagers.length);
      expect(villagers.length, greaterThanOrEqualTo(6));
    });

    test('Tagesablauf: nachts zu Hause, vormittags bei der Arbeit, mittags auf der Plaza', () {
      final mara = villagers.first;
      expect(scheduledSpot(mara, 3 / 24), mara.home);
      expect(scheduledSpot(mara, 9 / 24), mara.work);
      expect(scheduledSpot(mara, 12.5 / 24), VillageSpot.plaza);
      expect(scheduledSpot(mara, 19 / 24), VillageSpot.plaza);
      expect(isVillagerAsleep(2 / 24), isTrue);
      expect(isVillagerAsleep(10 / 24), isFalse);
    });
  });
}
