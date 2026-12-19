import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Siedler (Roadmap Kolonie 19.12.2026, Etappe 2): Passagiermodul,
/// Anwerben, Aussteigen, Wohnraum, Arbeit und Verwaltung.
void main() {
  const z = vt_world.ZLevel.surface;

  /// Kolonie mit [settlers] Siedlern des Berufs [role] (Wohnraum wird bei
  /// Bedarf mit Hütten geschaffen).
  Future<(VoidTraderGame, ColonyRecord)> colonyWith(Map<SettlerRole, int> settlers) async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!;
    record.population.addAll(settlers);
    record.adminName = 'Test';
    return (game, record);
  }

  void setCredits(VoidTraderGame game, int amount) {
    game.inventory
      ..remove(Resource.credits, game.inventory.count(Resource.credits))
      ..add(Resource.credits, amount);
  }

  test('Passagiermodul im Frachtslot gibt Kojen und kostet Laderaum', () async {
    final game = await gameInSystem('vesta');
    final before = game.ship.cargoCapacity;
    expect(game.berths, 0);
    installCabin(game);
    expect(game.berths, 6);
    expect(game.ship.cargoCapacity, before - 25);
    expect(moduleById('cabin_s1')!.summary, contains('6 Kojen'));
  });

  test('Anwerben: nur mit Kojen, gegen Handgeld, begrenztes Angebot je Tag', () async {
    final game = await gameInSystem('vesta');
    setCredits(game, 2000);
    dockAt(game, 'trade');
    final offer = game.recruitOffer;
    expect(offer[SettlerRole.trader], greaterThanOrEqualTo(3), reason: 'Handelsstationen werben vor allem Handel an');
    expect(game.recruitSettler(SettlerRole.trader), isFalse);
    expect(game.feedbackMessage.value, contains('Passagiermodul'));

    installCabin(game);
    final available = offer[SettlerRole.trader]!;
    for (var i = 0; i < available; i++) {
      expect(game.recruitSettler(SettlerRole.trader), isTrue);
    }
    expect(game.recruitSettler(SettlerRole.trader), isFalse, reason: 'heute niemand mehr');
    expect(game.passengers[SettlerRole.trader], available);
    expect(game.inventory.count(Resource.credits), 2000 - available * ColonyBalance.recruitPrice);

    // Morgen kommen neue Leute.
    nextDay(game);
    expect(game.recruitOffer[SettlerRole.trader], greaterThan(0));
  });

  test('Anwerben endet, wenn alle Kojen belegt sind', () async {
    final game = await gameInSystem('vesta');
    setCredits(game, 5000);
    installCabin(game);
    var recruited = 0;
    for (final role in ['trade', 'agri', 'shipyard']) {
      if (game.space.dockedAt != null) game.undock();
      if (!game.space.system.stations.any((s) => s.role == role)) continue;
      dockAt(game, role);
      for (final r in SettlerRole.values) {
        while (game.recruitSettler(r)) {
          recruited++;
        }
      }
    }
    expect(recruited, 6);
    expect(game.freeBerths, 0);
    expect(game.feedbackMessage.value, anyOf(contains('Kojen'), contains('niemand')));
  });

  test('freie Systeme werben keine Siedler an', () async {
    final game = await gameInSystem('kessel');
    installCabin(game);
    placeShipNear(game, game.space.system.stations.first);
    game.spaceInteract();
    expect(game.recruitOffer, isEmpty);
    expect(game.recruitSettler(SettlerRole.farmer), isFalse);
  });

  test('Passagiermodul mit Siedlern an Bord lässt sich nicht ausbauen', () async {
    final game = await gameInSystem('vesta');
    setCredits(game, 2000);
    installCabin(game);
    dockAt(game, 'trade');
    expect(game.recruitSettler(SettlerRole.trader), isTrue);
    final index = game.loadout.slots.indexOf('cabin_s1');
    expect(game.unequipModule(index), isFalse);
    expect(game.feedbackMessage.value, contains('Siedler'));
  });

  test('Aussteigen: so viele, wie Wohnraum da ist; die ersten bringen die Verwaltung', () async {
    final game = await gameInSystem('kessel');
    installCabin(game);
    game.passengers
      ..[SettlerRole.farmer] = 3
      ..[SettlerRole.miner] = 3;
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue, reason: game.feedbackMessage.value);
    // Die Gründung landet, dabei steigen die ersten aus.
    final record = game.colonies[body.id]!;
    expect(record.totalPopulation, ColonyBalance.hutHousing);
    expect(game.passengersAboard, 6 - ColonyBalance.hutHousing);
    expect(record.adminName, isNotNull);
    expect(game.colonyFigures[body.id], isNotNull);
    expect(game.colonyFigures[body.id]!.hidden, isFalse);

    // Eine zweite Hütte schafft Platz für den Rest.
    game.inventory
      ..add(Resource.wood, 6)
      ..add(Resource.stone, 2);
    expect(game.buildAt(tileCenter(8, -6), BuildingType.hut), isTrue, reason: game.feedbackMessage.value);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    expect(game.takeOffFromExpedition(), isTrue);
    game.update(0.001);
    expect(game.colonyFigures[body.id]!.hidden, isTrue, reason: 'im All ist die Verwaltung nicht zu sehen');
    expect(game.landOnPlanet(body), isTrue);
    expect(record.totalPopulation, 6);
    expect(game.passengersAboard, 0);
    expect(game.feedbackMessage.value, contains('Funk'));
  });

  test('Arbeitsplätze: Felder, Lager, Stationen, Terminal, Landepad', () async {
    final (game, record) = await colonyWith({SettlerRole.miner: 5, SettlerRole.scientist: 1});
    final settlement = game.site;
    final jobs = game.colonyJobs(settlement);
    expect(jobs[SettlerRole.farmer], 0);
    expect(jobs[SettlerRole.miner], ColonyBalance.minersPerStorage);
    expect(jobs[SettlerRole.engineer], 0);
    expect(jobs[SettlerRole.scientist], ColonyBalance.scientistsPerTerminal);
    expect(jobs[SettlerRole.trader], ColonyBalance.tradersPerPad);
    final workers = game.colonyWorkers(record, settlement);
    expect(workers[SettlerRole.miner], ColonyBalance.minersPerStorage);
    expect(workers[SettlerRole.scientist], 1);
    for (var x = 10; x < 17; x++) {
      game.simulationWorld.setTileAt(x, 6, z, const vt_world.Tile(vt_world.TileType.farmland));
    }
    expect(game.colonyJobs(settlement)[SettlerRole.farmer], 2);
  });

  test('Arbeitstag: Bergbau, Forschung und Handel bringen täglich etwas', () async {
    final (game, _) = await colonyWith({SettlerRole.miner: 2, SettlerRole.scientist: 2, SettlerRole.trader: 1});
    final central = game.storages.values.firstWhere((s) => s.central).items;
    final stone = central.count(Resource.stone);
    final ore = central.count(Resource.ore);
    final points = game.research.points;
    final credits = game.inventory.count(Resource.credits);
    nextDay(game);
    expect(central.count(Resource.stone), stone + 2 * ColonyBalance.minerDaily[Resource.stone]!);
    expect(central.count(Resource.ore), ore + 2 * ColonyBalance.minerDaily[Resource.ore]!);
    expect(game.research.points, points + 2 * ColonyBalance.scientistPointsPerDay);
    expect(game.inventory.count(Resource.credits), credits + ColonyBalance.traderCreditsPerDay);
  });

  test('Arbeitstag läuft auch, wenn man nicht in der Kolonie ist', () async {
    final (game, _) = await colonyWith({SettlerRole.miner: 1});
    final central = game.storages.values.firstWhere((s) => s.central).items;
    final stone = central.count(Resource.stone);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    expect(game.takeOffFromExpedition(), isTrue);
    nextDay(game);
    expect(central.count(Resource.stone), stone + ColonyBalance.minerDaily[Resource.stone]!);
  });

  test('Agrar bestellt Felder und erntet in den Hauptlager', () async {
    final (game, _) = await colonyWith({SettlerRole.farmer: 1});
    for (var x = 10; x < 16; x++) {
      game.simulationWorld.setTileAt(x, 6, z, const vt_world.Tile(vt_world.TileType.farmland));
    }
    final central = game.storages.values.firstWhere((s) => s.central).items;
    final food = central.count(Resource.food);
    nextDay(game);
    expect(game.crops.length, 6, reason: 'am ersten Tag bestellt');
    // Die Siedlerin isst selbst eine Nahrung am Tag (Etappe 3).
    expect(central.count(Resource.food), food - 1);
    nextDay(game);
    expect(central.count(Resource.food), food - 2 + 6 * game.droneYield);
    expect(game.crops.length, 6, reason: 'gleich neu bestellt');
  });

  test('Technik macht eine Station schneller', () async {
    Future<double> remainingAfter(int engineers) async {
      final (game, _) = await colonyWith({SettlerRole.engineer: engineers});
      final world = game.simulationWorld;
      for (var y = 20; y < 22; y++) {
        for (var x = 30; x < 32; x++) {
          world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
        }
      }
      expect(world.placeBuildingAt(30, 20, z, BuildingType.smelter), isTrue);
      game.site.ownedBuildings.add((x: 30, y: 20, z: z));
      game.registerBuilding(BuildingType.smelter, 30, 20, z);
      final job = ProductionJob(recipeById('ingot'));
      game.site.ensureProductionLayer(z).jobs[(x: 30, y: 20)] = job;
      final before = job.remaining;
      game.update(2);
      return before - job.remaining;
    }

    final idle = await remainingAfter(0);
    final staffed = await remainingAfter(1);
    expect(staffed, closeTo(idle * (1 + ColonyBalance.engineerBoost), 0.01));
  });

  test('Verwaltung: Aufträge der Reihe nach mit Belohnung', () async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!;
    record.population[SettlerRole.farmer] = 1;
    game.ship.cargo.add(Resource.colonyKit, 0);
    // Die Verwaltung kommt mit den ersten Siedlern.
    game.passengers[SettlerRole.miner] = 1;
    installCabin(game);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    game.landOnPlanet(body);
    expect(record.adminName, isNotNull);

    // Neben die Verwaltung stellen.
    final spot = VoidTraderSettlers.adminSpot;
    game.player.position = tileCenter(spot.x - 1, spot.y);
    expect(game.currentInteractionHint(), contains('Verwaltung'));
    expect(game.primaryAction(), isTrue);
    expect(game.dialog.value!.text, colonyTasks.first.request);
    expect(record.taskIndex, 0);

    game.inventory
      ..add(Resource.wood, 6)
      ..add(Resource.stone, 2);
    expect(game.buildAt(tileCenter(8, -6), BuildingType.hut), isTrue, reason: game.feedbackMessage.value);
    final credits = game.inventory.count(Resource.credits);
    expect(game.primaryAction(), isTrue);
    expect(record.taskIndex, 1);
    expect(game.inventory.count(Resource.credits), credits + colonyTasks.first.rewardCredits);
    expect(game.dialog.value!.hint, contains('Belohnung'));

    // Felder: noch nicht erfüllt.
    expect(game.primaryAction(), isTrue);
    expect(record.taskIndex, 1);
    expect(game.dialog.value!.hint, contains('0/6 Felder'));
    for (var x = 10; x < 16; x++) {
      game.simulationWorld.setTileAt(x, 6, z, const vt_world.Tile(vt_world.TileType.farmland));
    }
    expect(game.primaryAction(), isTrue);
    expect(record.taskIndex, 2);

    // Nahrung: aus Rucksack und Lager.
    final central = game.storages.values.firstWhere((s) => s.central).items;
    central.remove(Resource.food, central.count(Resource.food));
    central.add(Resource.food, 12);
    game.inventory.add(Resource.food, 8);
    expect(game.primaryAction(), isTrue);
    expect(record.taskIndex, 3);
    expect(central.count(Resource.food) + game.inventory.count(Resource.food), 0);
  });

  test('Spielstand: Siedler an Bord, Bevölkerung, Verwaltung und Anwerbung bleiben erhalten', () async {
    final game = await gameInSystem('vesta');
    setCredits(game, 3000);
    installCabin(game);
    dockAt(game, 'trade');
    expect(game.recruitSettler(SettlerRole.trader), isTrue);
    game.undock();
    game.jumpToSystem('kessel');
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    game.passengers[SettlerRole.farmer] = 2;
    final record = game.colonies[body.id]!..taskIndex = 2;

    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    restored.applyLoadout();
    final again = restored.colonies[body.id]!;
    expect(again.population, record.population);
    expect(again.adminName, record.adminName);
    expect(again.taskIndex, 2);
    expect(restored.passengers[SettlerRole.farmer], 2);
    expect(restored.recruited['vesta-station-1'] ?? restored.recruited.values.first, isNotNull);
    expect(restored.colonyFigures.keys, [body.id]);
  });

  test('Anwerbe-Angebot je Stationsrolle', () {
    final agri = ColonyBalance.recruitPool(StationRole.agri, 12345);
    expect(agri.entries.reduce((a, b) => a.value >= b.value ? a : b).key, SettlerRole.farmer);
    final yard = ColonyBalance.recruitPool(StationRole.shipyard, 7);
    expect(yard[SettlerRole.engineer], greaterThanOrEqualTo(3));
    for (final role in StationRole.values) {
      final pool = ColonyBalance.recruitPool(role, 99);
      expect(pool.values.fold(0, (a, b) => a + b), inInclusiveRange(4, 12));
    }
  });
}
