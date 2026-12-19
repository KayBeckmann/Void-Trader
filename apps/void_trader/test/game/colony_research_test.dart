import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Kolonie-Forschung (Roadmap Kolonie 19.12.2026, Etappe 5).
void main() {
  const z = vt_world.ZLevel.surface;

  /// Kolonie auf dem ersten Körper der Planetenart [kind] in Kessel.
  Future<(VoidTraderGame, ColonyRecord)> colonyOn(PlanetKind kind) async {
    final game = await gameInSystem('kessel');
    final body = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && b.kind == kind);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!..adminName = 'Test';
    game.research.unlockAll();
    return (game, record);
  }

  /// Stellt ein eigenes Gebäude auf und rechnet das Netz.
  void own(VoidTraderGame game, BuildingType type, int x, int y) {
    final world = game.simulationWorld;
    final footprint = type.footprint;
    for (var dy = 0; dy < footprint.height; dy++) {
      for (var dx = 0; dx < footprint.width; dx++) {
        world.setTileAt(x + dx, y + dy, z, const vt_world.Tile(vt_world.TileType.grass));
      }
    }
    expect(world.placeBuildingAt(x, y, z, type), isTrue, reason: type.name);
    game.site.ownedBuildings.add((x: x, y: y, z: z));
    game.registerBuilding(type, x, y, z);
  }

  /// Ein paar Netzschritte, damit Verbraucher Strom haben.
  void powerUp(VoidTraderGame game) {
    for (var i = 0; i < 4; i++) {
      game.update(0.5);
    }
  }

  void poweredDay(VoidTraderGame game, ColonyRecord record) {
    record
      ..poweredSeconds = 100
      ..sampledSeconds = 100;
    nextDay(game);
  }

  test('der Kolonie-Zweig öffnet sich mit der ersten Gründung', () async {
    final game = await gameInSystem('kessel');
    game.research.points = 100;
    expect(game.research.status(TechId.lifeSupport), TechStatus.needsMilestone);
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    expect(game.research.stat(StatId.coloniesFounded), 1);
    expect(game.research.status(TechId.lifeSupport), TechStatus.ready);
    expect(TechBranch.values, contains(TechBranch.frontier));
    expect(techFor(TechId.lifeSupport).unlocksBuildings, containsAll([BuildingType.heater, BuildingType.airFilter, BuildingType.waterPurifier]));
  });

  test('Siedler zählen für die Meilensteine, Stufen ebenso', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    installCabin(game, 'cabin_m1');
    game.passengers[SettlerRole.farmer] = 3;
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    game.landOnPlanet(game.space.system.body(record.bodyId)!);
    expect(game.research.stat(StatId.settlersArrived), 3);
  });

  test('Eiswelt: ab Siedlung braucht es Heizung mit Strom', () async {
    final (game, record) = await colonyOn(PlanetKind.ice);
    record
      ..stage = 1
      ..population[SettlerRole.farmer] = 8;
    expect(game.colonyLifeSupport(game.site), 0);
    poweredDay(game, record);
    expect(record.lastNeeds[ColonyNeed.lifeSupport], isFalse);
    own(game, BuildingType.heater, 6, -6);
    powerUp(game);
    expect(game.colonyLifeSupport(game.site), ColonyBalance.lifeSupportPerBuilding);
    poweredDay(game, record);
    expect(record.lastNeeds[ColonyNeed.lifeSupport], isTrue);
    expect(game.colonyStatus!.needs.map((n) => n.need), contains(ColonyNeed.lifeSupport));
  });

  test('gemäßigte Welten brauchen keine Lebenserhaltung', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record
      ..stage = 1
      ..population[SettlerRole.farmer] = 4;
    expect(game.colonyLifeSupport(game.site), isNull);
    poweredDay(game, record);
    expect(record.lastNeeds[ColonyNeed.lifeSupport], isTrue);
    expect(game.colonyStatus!.needs.map((n) => n.need), isNot(contains(ColonyNeed.lifeSupport)));
  });

  test('Wasseraufbereitung und Hydroponik arbeiten nur mit Strom', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record.population[SettlerRole.farmer] = 2;
    final water = game.colonyWaterCapacity(game.site);
    own(game, BuildingType.waterPurifier, 7, 4);
    own(game, BuildingType.hydroponics, 7, 7);
    powerUp(game);
    expect(game.colonyWaterCapacity(game.site), water + ColonyBalance.purifierWater);
    final central = game.storages.values.firstWhere((s) => s.central).items;
    final food = central.count(Resource.food);
    poweredDay(game, record);
    expect(central.count(Resource.food), food + ColonyBalance.hydroponicsFood - 2);
  });

  test('Krankenstation: weniger neue Fälle und volle Genesung', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record
      ..stage = 1
      ..population[SettlerRole.farmer] = 10;
    for (var i = 0; i < 3; i++) {
      game.simulationWorld.placeBuildingAt(14 + 3 * i, 8, z, BuildingType.hut);
      game.site.ownedBuildings.add((x: 14 + 3 * i, y: 8, z: z));
    }
    poweredDay(game, record);
    final without = record.sick;
    expect(without, greaterThan(0), reason: 'ohne Medizin werden Leute krank');
    own(game, BuildingType.infirmary, 7, 4);
    // Sauberes Wasser für alle, sonst werden weiter Leute krank.
    own(game, BuildingType.waterPurifier, 10, 4);
    powerUp(game);
    expect(game.colonyCare(game.site), ColonyBalance.infirmaryCapacity);
    final central = game.storages.values.firstWhere((s) => s.central).items;
    central
      ..add(Resource.medicine, 5)
      ..add(Resource.stone, 10);
    poweredDay(game, record);
    expect(record.sick, 0, reason: 'mit Medizin und Krankenstation alle gesund');
  });

  test('Medizin an der Werkbank aus Nahrung und Kristall', () async {
    final (game, _) = await colonyOn(PlanetKind.terran);
    expect(techUnlockingRecipe('medicine'), TechId.medicine);
    own(game, BuildingType.workbench, 6, 4);
    game.inventory
      ..add(Resource.food, 2)
      ..add(Resource.crystal, 1);
    game.player.position = tileCenter(6, 5);
    expect(game.craftRecipeAt(tileCenter(6, 4), 'medicine'), isTrue, reason: game.feedbackMessage.value);
    expect(game.inventory.count(Resource.medicine), 2);
  });

  test('Kernkraftwerk: ab Stufe Kolonie, verbrennt Kristall, viel Strom', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    buildingDefinitionFor(BuildingType.reactor).buildCost.forEach(game.inventory.add);
    expect(game.buildAt(tileCenter(8, 6), BuildingType.reactor), isFalse);
    expect(game.feedbackMessage.value, contains('Kolonie'));
    record.stage = 2;
    expect(game.buildAt(tileCenter(8, 6), BuildingType.reactor), isTrue, reason: game.feedbackMessage.value);
    final central = game.storages.values.firstWhere((s) => s.central).items;
    central
      ..remove(Resource.coal, central.count(Resource.coal))
      ..remove(Resource.wood, central.count(Resource.wood))
      ..add(Resource.crystal, 3);
    powerUp(game);
    final network = game.networkAt((x: 8, y: 6))!;
    expect(network.supply, greaterThanOrEqualTo(powerOutput[BuildingType.reactor]!));
    expect(central.count(Resource.crystal), 2, reason: 'ein Brennstab eingesetzt');
  });

  test('Allianz-Kolonie: Kernkraft nur mit gekaufter Genehmigung', () async {
    final game = await gameInSystem('vesta');
    game.research.unlockAll();
    game.inventory.add(Resource.credits, 5000);
    dockAt(game, 'trade');
    expect(game.acceptAllianceAssignment(), isTrue);
    game.undock();
    final body = game.space.system.body(game.allianceContract!.bodyId)!;
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    game.colonies[body.id]!.stage = 2;
    buildingDefinitionFor(BuildingType.reactor).buildCost.forEach(game.inventory.add);
    expect(game.buildAt(tileCenter(8, 6), BuildingType.reactor), isFalse);
    expect(game.feedbackMessage.value, contains('Genehmigung'));
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    dockAt(game, 'trade');
    expect(game.colonyService!.nuclearPermit, isFalse);
    expect(game.buyNuclearPermit(), isTrue);
    expect(game.allianceContract!.nuclearPermit, isTrue);
    game.undock();
    game.landOnPlanet(body);
    expect(game.buildAt(tileCenter(8, 6), BuildingType.reactor), isTrue, reason: game.feedbackMessage.value);
  });

  test('Schachtdrohnen arbeiten über einen Förderaufzug in der Ebene darunter', () async {
    final (game, _) = await colonyOn(PlanetKind.terran);
    final world = game.simulationWorld;
    // Freie Fläche ohne Abbauziele um den Hub.
    const hx = 40, hy = 40;
    for (var y = hy - 16; y <= hy + 16; y++) {
      for (var x = hx - 16; x <= hx + 16; x++) {
        world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
      }
    }
    // Schacht neben dem Aufzug, unten Erz.
    for (final level in [z, vt_world.ZLevel.cellar, vt_world.ZLevel.caves, vt_world.ZLevel.deepCaves]) {
      world.setTileAt(hx + 6, hy, level, const vt_world.Tile(vt_world.TileType.caveEntrance));
    }
    world.setTileAt(hx + 8, hy + 2, vt_world.ZLevel.cellar, const vt_world.Tile(vt_world.TileType.ore));
    own(game, BuildingType.droneHub, hx, hy);
    own(game, BuildingType.elevator, hx + 5, hy);
    own(game, BuildingType.storage, hx + 2, hy + 3);
    placeFueledGenerator(game, hx - 3, hy);
    expect(game.elevators.keys, contains((x: hx + 5, y: hy, z: z)));
    game.drones.add(Drone(id: 900, hub: (x: hx, y: hy, z: z), homeX: hx + 1.0, homeY: hy + 1.0));
    final storage = game.storages[(x: hx + 2, y: hy + 3, z: z)]!.items;
    for (var i = 0; i < 240 && storage.count(Resource.ore) == 0; i++) {
      game.update(0.5);
    }
    expect(storage.count(Resource.ore), 1, reason: 'Erz aus dem Keller angeliefert');
    expect(world.tileAt(hx + 8, hy + 2, vt_world.ZLevel.cellar).type, isNot(vt_world.TileType.ore));
  });

  test('ohne Forschung bleiben Drohnen auf ihrer Ebene', () async {
    final game = await loadedGameAtOrigin();
    expect(game.research.hasEffect(TechEffect.crossLevelDrones), isFalse);
  });
}
