import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Konzept-Neustart 28.11.2026: Tech-Tree, Forschung, Aufträge, Tage mit
/// Ausdauer und Produktionsketten bis zum eigenen Schiff.
void main() {
  const z = vt_world.ZLevel.surface;

  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  test('Auftrag in der Tiefe nutzt keine Technik der Oberflächenstation', () async {
    final game = await loadedGameAtOrigin();
    const origin = (x: 2, y: 0);
    const caves = vt_world.ZLevel.caves;
    game.research.unlockAll();
    for (final level in [z, caves]) {
      for (var x = 2; x < 5; x++) {
        for (var y = 0; y < 3; y++) {
          game.simulationWorld.setTileAt(x, y, level, const vt_world.Tile(vt_world.TileType.dirt));
        }
      }
      expect(game.simulationWorld.placeBuildingAt(2, 0, level, BuildingType.smelter), isTrue);
      expect(game.simulationWorld.buildingAt(2, 0, level), BuildingType.smelter);
    }
    game.registerBuilding(BuildingType.storage, 18, 0, z);
    final store = game.storages[(x: 18, y: 0, z: z)]!.items;
    game.toggleAutoProduction(origin, 'ingot');
    game.currentZLevel.value = caves;
    game.inventory
      ..add(Resource.ore, 1)
      ..add(Resource.wood, 1);
    expect(game.craftRecipeAt(tileCenter(2, 0), 'ingot'), isTrue);
    for (var i = 0; i < 8; i++) {
      game.update(1);
    }
    expect([game.productionJobs[origin]?.remaining, store.count(Resource.ingot)], [2.0, 0]);
    game.registerBuilding(BuildingType.storage, 5, 0, caves);
    final nearby = game.storages[(x: 5, y: 0, z: caves)]!.items;
    game.currentZLevel.value = z;
    for (var i = 0; i < 2; i++) {
      game.update(1);
    }
    expect(nearby.count(Resource.ingot), 2);
    expect(store.count(Resource.ingot), 0);

    // Auch nach einem Ebenenwechsel läuft der unterirdische Dauerbetrieb weiter.
    game.currentZLevel.value = caves;
    game.toggleAutoProduction(origin, 'ingot');
    game.registerBuilding(BuildingType.storage, 18, 0, caves);
    final distant = game.storages[(x: 18, y: 0, z: caves)]!.items
      ..add(Resource.ore, 1)
      ..add(Resource.wood, 1);
    game.currentZLevel.value = z;
    for (var i = 0; i < 8; i++) {
      game.update(1);
    }
    expect(distant.count(Resource.ore), 0);
    expect(nearby.count(Resource.ingot), 4);
    expect(store.count(Resource.ingot), 0);
  });

  test('Neubaubudget am automatisierten Ofen enthält keinen Förderbonus', () async {
    final game = await loadedGameAtOrigin();
    for (final r in Resource.values) {
      game.inventory.remove(r, game.inventory.count(r));
    }
    game.research.unlockAll();
    const oven = BuildingType.smelter;
    game.simulationWorld.placeBuildingAt(0, 0, z, oven);
    game.toggleAutoProduction((x: 0, y: 0), 'ingot');
    game.registerBuilding(BuildingType.storage, 16, 0, z);
    final stock = game.storages[(x: 16, y: 0, z: z)]!.items;
    buildingDefinitionFor(oven).buildCost.forEach(stock.add);
    final preview = game.canAffordBuildingAtPlayer(oven);
    final actual = game.buildAt(tileCenter(0, 3), oven);
    expect(game.feedbackMessage.value, contains('Reichweite 12'));
    expect([preview, actual], [false, false]);
  });

  test('Volles Lager blockiert die Aussaat nicht, wenn noch Platz im Frachtraum ist', () async {
    final game = await loadedGameAtOrigin();
    game.inventory
      ..add(Resource.stone, 20)
      ..add(Resource.ingot, 20)
      ..add(Resource.component, 20)
      ..add(Resource.circuit, 10);
    game.simulationWorld.placeBuildingAt(4, 0, z, BuildingType.storage);
    game.registerBuilding(BuildingType.storage, 4, 0, z);
    placeFueledGenerator(game, -6, -6);
    expect(game.buildAt(tileCenter(0, 2), BuildingType.droneHub), isTrue);
    for (final x in [2, 3]) {
      game.simulationWorld.setTileAt(x, 5, z, const vt_world.Tile(vt_world.TileType.farmland));
      game.crops[(x: x, y: 5, z: z)] = Crop()..growOvernight();
    }
    expect(game.buildDroneAt((x: 0, y: 2, z: z)), isTrue);
    final drone = game.drones.single..assignJob(DroneJob.farm);
    final storage = game.storages[(x: 4, y: 0, z: z)]!;
    storage.items.add(Resource.stone, storage.freeSpace);
    expect(game.droneYield, 2);
    for (var i = 0; i < 200; i++) {
      game.update(0.1);
    }
    expect(drone.cargo.bulkUnits, 4);
    expect(
      [
        for (final x in [2, 3]) game.crops[(x: x, y: 5, z: z)] != null,
      ],
      [true, true],
    );
  });

  /// Spiel mit Dorf, aber ohne Forschung (so wie ein neuer Spielstand).
  Future<VoidTraderGame> freshGame() async {
    final game = VoidTraderGame(seed: 1);
    await game.onLoad();
    return game;
  }

  /// Stellt den Spieler auf eine Kachel neben ein Dorfgebäude.
  void standAt(VoidTraderGame game, vt_world.VillageSpot spot) {
    final tile = vt_world.villageSpots[spot]!;
    game.player.position = tileCenter(tile.x, tile.y);
  }

  test('Markt zahlt den verhandelten Preis genau einmal', () async {
    final game = await loadedGameAtOrigin();
    final state = game.research;
    expect(state.learn(SkillId.broker), isFalse);
    expect(state.learn(SkillId.negotiation), isTrue);
    expect(state.learn(SkillId.negotiation), isFalse);
    game.inventory.add(Resource.stone, 10);
    game.inventory.add(Resource.ore, 4);
    game.buildAt(game.player.position, BuildingType.market);
    final balance = game.inventory.count(Resource.credits);
    expect(game.sellAllAt(game.player.position), 12);
    expect(game.inventory.count(Resource.credits), balance + 12);
    expect(game.sellAllAt(game.player.position), 0);
  });

  test('Bonusproben bleiben über mehrere Besuche und Laden erhalten', () async {
    final game = await freshGame();
    game.research.unlockAll();
    expect(game.research.learn(SkillId.analysis), isTrue);
    standAt(game, vt_world.VillageSpot.terminal);
    game.inventory.add(Resource.sample, 3);
    expect(game.analyzeSamples(), 3);
    game.research = ResearchState.fromJson(game.research.toJson());
    game.inventory.add(Resource.sample, 1);
    expect(game.analyzeSamples(), 1);
    expect(game.research.points, 5);
    expect(game.analyzeSamples(), 0);
  });

  test('Förderband gilt nur für die automatisierte Station auf ihrer Ebene', () async {
    final game = await loadedGameAtOrigin();
    const oven = (x: 2, y: 0);
    const caves = vt_world.ZLevel.caves;
    game.research.unlockAll();
    game.simulationWorld.placeBuildingAt(oven.x, oven.y, z, BuildingType.smelter);
    for (final level in [z, caves]) {
      game.registerBuilding(BuildingType.storage, 18, 0, level);
    }
    game.toggleAutoProduction(oven, 'ingot');
    game.currentZLevel.value = caves;
    expect(game.storagesInRange(oven, BuildingType.smelter, z: z), hasLength(1));
    expect(game.storagesInRange(oven, BuildingType.charcoalKiln), isEmpty);
    expect(game.storagesInRange(oven, BuildingType.smelter, z: caves), isEmpty);
    expect(game.storagesInRange(oven, BuildingType.charcoalKiln, z: z), isEmpty);
    game.simulationWorld.removeBuildingAt(oven.x, oven.y, z);
    expect(game.storagesInRange(oven, BuildingType.smelter, z: z), isEmpty);
  });

  test('Band holt nur im Dauerbetrieb Material aus einem entfernteren Lager', () async {
    final game = await loadedGameAtOrigin();
    const oven = (x: 2, y: 0);
    const key = (x: 2 + storageRange + 4, y: 0, z: z);
    game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.smelter);
    game.registerBuilding(BuildingType.storage, key.x, key.y, z);
    final stock = game.storages[key]!.items
      ..add(Resource.ore, 1)
      ..add(Resource.wood, 1);
    expect(game.supplyAt(oven, BuildingType.smelter).hasAll(recipeById('ingot').input), isFalse);
    game.toggleAutoProduction(oven, 'ingot');
    game.update(1);
    expect(stock.count(Resource.ore), 1);
    game.research.unlockAll();
    for (var n = 0; n < 8; n++) {
      game.update(1);
    }
    expect(stock.count(Resource.ingot), 2);
    expect(stock.count(Resource.ore), 0);
    expect(game.inventory.count(Resource.ingot), 0);
  });

  test('Ein Greifer räumt eine ganze blockierte Charge genau einmal ab', () async {
    final game = await loadedGameAtOrigin();
    game.research.unlockAll();
    const oven = (x: 2, y: 0);
    game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.smelter);
    game.registerBuilding(BuildingType.storage, 5, 0, z);
    final stock = game.storages[(x: 5, y: 0, z: z)]!.items..add(Resource.stone, storageCapacity - 1);
    game.productionJobs[oven] = ProductionJob(recipeById('ingot'))..remaining = 0.1;
    game.update(1);
    expect(stock.count(Resource.ingot), 0);
    expect(game.productionJobs[oven]!.awaitingPickup, isTrue);
    stock.remove(Resource.stone, 1);
    game.update(1);
    game.update(1);
    expect(stock.count(Resource.ingot), 2);
    expect(game.research.stat(StatId.ingotsMade), 2);
    expect(game.collectProduction(oven), isFalse);
  });

  test('Technik verstärkt eingebaute Module, ohne sie zu ersetzen', () async {
    final game = await freshGame();
    final base = game.shipStats;
    game.research.unlockAll();
    expect(game.shipStats.hullPoints, base.hullPoints + 20);
    expect(game.radarRange, base.radarRange * 1.25);
    expect(game.shipStats.radarDetail, 2);
    expect(game.shipStats.shieldRegen, base.shieldRegen * 1.25);
    game.loadout.slots[5] = null;
    game.loadout.slots[8] = null;
    expect(game.shipStats.shieldRegen, 0);
    expect(game.radarRange, baseRadarRange);
    expect(game.shipStats.radarDetail, 1);
  });

  test('Gewächshaus, Handernte und Prospektion sind getrennt', () async {
    final game = await freshGame();
    game.research.unlockAll();
    expect(game.harvestYield, 3);
    game.research
      ..learn(SkillId.analysis)
      ..learn(SkillId.geology)
      ..learn(SkillId.craft)
      ..learn(SkillId.gardener);
    expect(game.harvestYield, 4);
    expect(game.sampleChanceFor(vt_world.TileType.ore, z), closeTo(0.5, 0.001));
  });
  Future<VoidTraderGame> gameInSpace() async {
    final game = await loadedGameAtOrigin();
    game.inventory
      ..add(Resource.stone, 8)
      ..add(Resource.ore, 4)
      ..add(Resource.component, 2);
    expect(game.buildAt(tileCenter(2, 2), BuildingType.landingPad), isTrue);
    game.shipAssembled = true;
    game.player.position = tileCenter(1, 2);
    expect(game.launchShip(), isTrue);
    game.spaceTutorial.dismissed = true;
    return game;
  }

  test('Laser trifft härter und lädt schneller, aber nur mit Erweiterung', () async {
    final game = await gameInSpace();
    game.research.unlockAll();
    final laser = game.shipStats.weapons.first;
    final buoy = game.space.combat!.targets.firstWhere((t) => t.kind == TargetKind.buoy);
    game.space.flight
      ..x = buoy.x
      ..y = buoy.y + 200
      ..vx = 0
      ..vy = 0
      ..angle = 0;
    game.space.firing = true;
    game.update(1 / 30);
    expect(buoy.maxHp - buoy.hp, closeTo(laser.damage * 1.15, 0.001));
    expect(game.space.weaponCooldowns[2], closeTo(laser.cooldown * 0.85, 0.001));
  });

  test('Station: gleicher Kurs bei Anzeige, Einzel- und Sammelverkauf', () async {
    final game = await gameInSpace();
    game.research
      ..learn(SkillId.negotiation)
      ..learn(SkillId.broker);
    final body = game.space.system.body('trading-station')!;
    game.space.flight
      ..x = body.x
      ..y = body.y + body.radius + 40
      ..vx = 0
      ..vy = 0;
    expect(game.spaceInteract(), isTrue);
    expect(game.stationMenu!.goods.firstWhere((r) => r.resource == Resource.circuit).sellPrice, 24);
    game.ship.cargo.add(Resource.circuit, 3);
    expect(game.sellAtStation(Resource.circuit, 1), 24);
    expect(game.sellDockedShipCargo(), 48);
    expect(stationMarketFor('trading-station').buys[Resource.circuit], 22);
  });

  test('Hofküche meldet nur die tatsächlich wiederhergestellte Ausdauer', () async {
    final game = await freshGame();
    standAt(game, vt_world.VillageSpot.playerHomeDoor);
    game.research.unlockAll();
    game.stamina.set(75);
    game.inventory.add(Resource.food, 1);
    expect(game.eat(), isTrue);
    expect(game.stamina.value, Stamina.max);
    expect(game.feedbackMessage.value, 'Gegessen: +25 Ausdauer.');
  });

  test('Baumeldung zeigt die tatsächliche Reichweite mit und ohne Werkhöfe', () async {
    final game = await loadedGameAtOrigin();
    for (final resource in Resource.values) {
      game.inventory.remove(resource, game.inventory.count(resource));
    }
    for (final range in [12, 16]) {
      if (range == 16) game.research.unlockAll();
      for (final type in [BuildingType.workbench, BuildingType.shipyard]) {
        expect(game.buildAt(tileCenter(2, 2), type), isFalse);
        expect(game.feedbackMessage.value, contains('Reichweite $range)'));
      }
    }
  });

  test('Ernteschwarm liefert zwei volle Ernten ohne Überladung und Verlust', () async {
    final game = await loadedGameAtOrigin();
    game.research.unlockAll();
    game.inventory
      ..add(Resource.stone, 20)
      ..add(Resource.ingot, 20)
      ..add(Resource.component, 20)
      ..add(Resource.circuit, 10);
    game.simulationWorld.placeBuildingAt(4, 0, z, BuildingType.storage);
    game.registerBuilding(BuildingType.storage, 4, 0, z);
    placeFueledGenerator(game, -6, -6);
    expect(game.buildAt(tileCenter(0, 2), BuildingType.droneHub), isTrue);
    for (final x in [2, 3]) {
      game.simulationWorld.setTileAt(x, 5, z, const vt_world.Tile(vt_world.TileType.farmland));
      game.crops[(x: x, y: 5, z: z)] = Crop()..growOvernight();
    }
    expect(game.buildDroneAt((x: 0, y: 2, z: z)), isTrue);
    final drone = game.drones.single..assignJob(DroneJob.farm);
    for (var i = 0; i < 200; i++) {
      game.update(0.1);
      expect(drone.cargo.bulkUnits, lessThanOrEqualTo(drone.cargoCapacity));
    }
    final stock = game.storages[(x: 4, y: 0, z: z)]!.items;
    expect(stock.count(Resource.food), 8);
    expect(drone.isCarrying, isFalse);
  });

  test('Hofküche, Ernteschwarm und Landepad nutzen verschiedene Boni', () async {
    final game = await freshGame();
    standAt(game, vt_world.VillageSpot.playerHomeDoor);
    game.research.unlockAll();
    game.stamina.set(10);
    game.inventory.add(Resource.food, 1);
    expect(game.eat(), isTrue);
    expect(game.stamina.value, 45);
    expect(game.droneYield, 4);
    expect(game.harvestYield, 3);
    expect(game.handlingRate, 22.5);
    game.research
      ..learn(SkillId.analysis)
      ..learn(SkillId.craft)
      ..learn(SkillId.pilot)
      ..learn(SkillId.negotiation)
      ..learn(SkillId.broker)
      ..learn(SkillId.freight);
    expect(game.handlingRate, 27);
  });
}
