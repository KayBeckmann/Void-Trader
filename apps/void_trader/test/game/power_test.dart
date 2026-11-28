import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Stromnetz, Brennstoffe und Förderaufzug (Feedback 28.11.2026).
void main() {
  const z = vt_world.ZLevel.surface;
  const cellar = vt_world.ZLevel.cellar;

  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  void place(VoidTraderGame game, BuildingType type, int x, int y, {int level = z}) {
    expect(game.simulationWorld.placeBuildingAt(x, y, level, type), isTrue, reason: '$type bei ($x, $y)');
    game.registerBuilding(type, x, y, level);
  }

  void runFor(VoidTraderGame game, double seconds) {
    for (var t = 0.0; t < seconds; t += 0.5) {
      game.update(0.5);
    }
  }

  group('Generator und Brennstoff', () {
    test('ohne Brennstoff kein Strom, mit Holz im Lager schon', () async {
      final game = await loadedGameAtOrigin();
      place(game, BuildingType.generator, 0, 2);
      place(game, BuildingType.smelter, 4, 2);
      place(game, BuildingType.storage, 3, 5);
      runFor(game, 1);
      expect(game.isPowered((x: 4, y: 2), type: BuildingType.smelter), isFalse);

      game.storages[(x: 3, y: 5, z: z)]!.items.add(Resource.wood, 3);
      runFor(game, 1);
      expect(game.isPowered((x: 4, y: 2), type: BuildingType.smelter), isTrue);
      expect(game.networkAt((x: 0, y: 2))!.supply, powerOutput[BuildingType.generator]);
    });

    test('verbrennt nur bei Bedarf und nimmt Kohle vor Holz', () async {
      final game = await loadedGameAtOrigin();
      place(game, BuildingType.generator, 0, 2);
      place(game, BuildingType.storage, 3, 5);
      final items = game.storages[(x: 3, y: 5, z: z)]!.items
        ..add(Resource.wood, 2)
        ..add(Resource.coal, 1);
      runFor(game, 10);
      expect(items.count(Resource.coal) + items.count(Resource.wood), 3, reason: 'ohne Verbraucher brennt nichts');

      place(game, BuildingType.smelter, 4, 2);
      game.inventory
        ..add(Resource.ore, 1)
        ..add(Resource.wood, 1);
      game.player.position = tileCenter(4, 1);
      expect(game.craftRecipeAt(tileCenter(4, 2), 'ingot'), isTrue, reason: game.feedbackMessage.value);
      runFor(game, 2);
      expect(items.count(Resource.coal), 0);
      expect(items.count(Resource.wood), 2);
      expect(game.generators[(x: 0, y: 2, z: z)]!.burning, Resource.coal);
    });

    test('Treibstoff brennt nur, wenn erlaubt; Nachlegen aus dem Rucksack', () async {
      final game = await loadedGameAtOrigin();
      place(game, BuildingType.generator, 0, 2);
      final key = (x: 0, y: 2, z: z);
      game.inventory.add(Resource.fuel, 1);
      expect(game.feedGenerator(key), isFalse);
      game.generators[key]!.burnFuel = true;
      expect(game.feedGenerator(key), isTrue);
      expect(game.generators[key]!.fuelSeconds, fuelBurnSeconds[Resource.fuel]);
      expect(fuelBurnSeconds[Resource.wood]!, lessThan(fuelBurnSeconds[Resource.coal]!));
      expect(fuelBurnSeconds[Resource.coal]!, lessThan(fuelBurnSeconds[Resource.fuel]!));
    });

    test('Kohlenmeiler macht aus Holz Kohle, Kohleflöze liefern Kohle', () async {
      final game = await loadedGameAtOrigin();
      place(game, BuildingType.charcoalKiln, 2, 2);
      game.inventory.add(Resource.wood, 2);
      game.player.position = tileCenter(2, 1);
      expect(game.craftRecipeAt(tileCenter(2, 2), 'coal'), isTrue, reason: game.feedbackMessage.value);
      runFor(game, 9);
      expect(game.collectProduction((x: 2, y: 2)), isTrue);
      expect(game.inventory.count(Resource.coal), 1);

      game.simulationWorld.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.coal));
      game.player.position = tileCenter(0, 0);
      expect(game.digAt(tileCenter(1, 0)), isTrue);
      expect(game.inventory.count(Resource.coal), 2);
    });
  });

  group('Sonne, Akku, Wasser', () {
    test('Solarzellen liefern nur bei Tag, Akkus puffern für die Nacht', () async {
      final game = await loadedGameAtOrigin();
      place(game, BuildingType.solarPanel, 2, 2);
      place(game, BuildingType.battery, 3, 2);
      runFor(game, 30);
      expect(game.networkAt((x: 2, y: 2))!.supply, powerOutput[BuildingType.solarPanel]);
      expect(game.batteries.values.single, greaterThan(0));

      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds * 0.55);
      expect(game.dayNightCycle.isDay, isFalse);
      place(game, BuildingType.droneHub, 5, 2);
      runFor(game, 1);
      expect(game.networkAt((x: 2, y: 2))!.supply, 0);
      expect(game.isPowered((x: 5, y: 2), type: BuildingType.droneHub), isTrue, reason: 'Akku liefert');
    });

    test('Wasserkraftwerk nur am Wasser', () async {
      final game = await loadedGameAtOrigin();
      game.inventory
        ..add(Resource.stone, 20)
        ..add(Resource.wood, 20)
        ..add(Resource.ingot, 10)
        ..add(Resource.component, 10);
      expect(game.buildAt(tileCenter(2, 2), BuildingType.waterWheel), isFalse);
      expect(game.feedbackMessage.value, contains('Wasser'));
      game.simulationWorld.setTileAt(4, 2, z, const vt_world.Tile(vt_world.TileType.water, waterLevel: 1));
      expect(game.buildAt(tileCenter(2, 2), BuildingType.waterWheel), isTrue, reason: game.feedbackMessage.value);
      runFor(game, 1);
      expect(game.networkAt((x: 2, y: 2))!.supply, powerOutput[BuildingType.waterWheel]);
    });
  });

  group('Stromkabel und getrennte Netze', () {
    test('ein entferntes Gebäude ist erst mit Kabel am Netz', () async {
      final game = await loadedGameAtOrigin();
      placeFueledGenerator(game, 0, 2);
      place(game, BuildingType.smelter, 30, 2);
      runFor(game, 1);
      expect(game.isPowered((x: 30, y: 2), type: BuildingType.smelter), isFalse);
      expect(game.networkAt((x: 30, y: 2)), isNot(same(game.networkAt((x: 0, y: 2)))));

      game.inventory.add(Resource.ore, 40);
      game.selectedBuildingType.value = BuildingType.cable;
      expect(game.layCableAt(tileCenter(2, 2)), isFalse, reason: 'erster Klick setzt nur den Startpunkt');
      expect(game.cableStart, (x: 2, y: 2));
      expect(game.layCableAt(tileCenter(29, 2)), isTrue, reason: game.feedbackMessage.value);
      expect(game.inventory.count(Resource.ore), 40 - 28);
      expect(game.simulationWorld.tileAt(10, 2, z).isWalkable, isTrue);
      expect(game.simulationWorld.canEnter(10, 2, z), isTrue, reason: 'Kabel sind begehbar');

      runFor(game, 1);
      expect(game.networkAt((x: 30, y: 2)), same(game.networkAt((x: 0, y: 2))));
      expect(game.isPowered((x: 30, y: 2), type: BuildingType.smelter), isTrue);
    });

    test('blockierte Strecke legt nichts und kostet nichts', () async {
      final game = await loadedGameAtOrigin();
      game.inventory.add(Resource.ore, 40);
      game.simulationWorld.setTileAt(5, 2, z, const vt_world.Tile(vt_world.TileType.stone));
      game.cableStart = (x: 2, y: 2);
      expect(game.layCableAt(tileCenter(9, 2)), isFalse);
      expect(game.feedbackMessage.value, contains('blockiert'));
      expect(game.inventory.count(Resource.ore), 40);
      expect(game.simulationWorld.buildingAt(3, 2, z), isNull);
    });

    test('Überschuss in einem Netz hilft dem anderen nicht; die Statusleiste warnt', () async {
      final game = await loadedGameAtOrigin();
      // Netz A: Generator, kaum Bedarf.
      placeFueledGenerator(game, 0, 2);
      // Netz B weit weg: Solarzelle, aber viel Bedarf.
      place(game, BuildingType.solarPanel, 40, 2);
      place(game, BuildingType.smelter, 42, 2);
      place(game, BuildingType.smelter, 42, 5);
      place(game, BuildingType.storage, 45, 2);
      game.storages[(x: 45, y: 2, z: z)]!.items
        ..add(Resource.ore, 4)
        ..add(Resource.wood, 4);
      game.toggleAutoProduction((x: 42, y: 2), 'ingot');
      game.toggleAutoProduction((x: 42, y: 5), 'ingot');
      runFor(game, 2);

      final far = game.networkAt((x: 42, y: 2))!;
      expect(far.short, isTrue);
      expect(far.satisfaction, closeTo(0.5, 0.01));
      expect(game.networkAt((x: 0, y: 2))!.short, isFalse);
      expect(game.powerStatusLabel, contains('1 Netz mit Mangel'));
      expect(game.anyNetworkShort, isTrue);
    });
  });

  group('Förderaufzug', () {
    Future<VoidTraderGame> gameWithShaft() async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.setTileAt(3, 3, z, const vt_world.Tile(vt_world.TileType.caveEntrance));
      game.simulationWorld.setTileAt(3, 3, cellar, const vt_world.Tile(vt_world.TileType.caveEntrance));
      game.inventory
        ..add(Resource.stone, 20)
        ..add(Resource.ingot, 10)
        ..add(Resource.component, 10);
      return game;
    }

    test('steht nur neben einem Höhleneingang', () async {
      final game = await gameWithShaft();
      expect(game.buildAt(tileCenter(9, 9), BuildingType.elevator), isFalse);
      expect(game.feedbackMessage.value, contains('Höhleneingang'));
      expect(game.buildAt(tileCenter(4, 3), BuildingType.elevator), isTrue, reason: game.feedbackMessage.value);
    });

    test('hebt Material aus der Tiefe ins Lager oben und bringt Strom hinunter', () async {
      final game = await gameWithShaft();
      expect(game.buildAt(tileCenter(4, 3), BuildingType.elevator), isTrue);
      place(game, BuildingType.storage, 6, 3);
      place(game, BuildingType.storage, 5, 6, level: cellar);
      final below = game.storages[(x: 5, y: 6, z: cellar)]!.items..add(Resource.ore, 6);
      final above = game.storages[(x: 6, y: 3, z: z)]!.items;

      runFor(game, 5);
      expect(above.count(Resource.ore), 0, reason: 'ohne Strom steht der Aufzug');

      placeFueledGenerator(game, 0, 6);
      runFor(game, 5);
      expect(above.count(Resource.ore), 6);
      expect(below.count(Resource.ore), 0);

      place(game, BuildingType.droneHub, 8, 8, level: cellar);
      runFor(game, 1);
      expect(game.powerFactor((x: 8, y: 8), z: cellar, type: BuildingType.droneHub), greaterThan(0));
    });
  });
}
