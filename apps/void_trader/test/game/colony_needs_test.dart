import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Bedürfnisse, Stufen und Mangel-Kette (Roadmap Kolonie 19.12.2026,
/// Etappe 3).
void main() {
  const z = vt_world.ZLevel.surface;

  Future<(VoidTraderGame, ColonyRecord)> colonyWith(Map<SettlerRole, int> settlers) async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!;
    record.population.addAll(settlers);
    record.adminName = 'Test';
    return (game, record);
  }

  StorageState central(VoidTraderGame game) => game.storages.values.firstWhere((s) => s.central);

  /// Ein Tag, an dem die Hütten durchgehend Strom hatten.
  void poweredDay(VoidTraderGame game, ColonyRecord record) {
    record
      ..poweredSeconds = 100
      ..sampledSeconds = 100;
    nextDay(game);
  }

  /// Baut Hütten, bis [settlers] Wohnraum haben, und Brunnen fürs Wasser.
  void provide(VoidTraderGame game, {int housing = 0, int wells = 0}) {
    final world = game.simulationWorld;
    var x = 12;
    for (var i = 0; i < housing; i++, x += 3) {
      world.placeBuildingAt(x, 8, z, BuildingType.hut);
      game.site.ownedBuildings.add((x: x, y: 8, z: z));
    }
    for (var i = 0; i < wells; i++) {
      world.placeBuildingAt(12 + i * 2, 12, z, BuildingType.well);
      game.site.ownedBuildings.add((x: 12 + i * 2, y: 12, z: z));
    }
  }

  test('Strom: der Generator des Kits versorgt das Wohnmodul mit Kohle aus dem Lager', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 2});
    for (var i = 0; i < 20; i++) {
      game.update(0.5);
    }
    expect(record.sampledSeconds, greaterThan(5));
    expect(record.poweredSeconds / record.sampledSeconds, greaterThan(0.8));
    expect(central(game).items.count(Resource.coal), lessThan(ColonyBalance.starterSupplies[Resource.coal]!));
  });

  test('ohne Brennstoff fehlt der Strom', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 2});
    final items = central(game).items;
    items
      ..remove(Resource.coal, items.count(Resource.coal))
      ..remove(Resource.wood, items.count(Resource.wood));
    for (var i = 0; i < 20; i++) {
      game.update(0.5);
    }
    expect(record.poweredSeconds, 0);
    nextDay(game);
    expect(record.lastNeeds[ColonyNeed.power], isFalse);
    expect(record.shortages.keys, contains(ColonyNeed.power));
    expect(game.feedbackMessage.value, contains('Strom'));
  });

  test('alle Bedürfnisse erfüllt: Nahrung verbraucht, Zufriedenheit steigt, kein Mangel', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 4});
    final food = central(game).items.count(Resource.food);
    final before = record.satisfaction;
    poweredDay(game, record);
    expect(record.lastNeeds.values, everyElement(isTrue));
    expect(central(game).items.count(Resource.food), food - 4);
    expect(record.satisfaction, before + ColonyHardship.satisfactionGain);
    expect(record.shortages, isEmpty);
    expect(record.satisfiedStreak, 1);
  });

  test('Wasser: Landekapsel für vier, Brunnen je nach Biom, nahe am Wasser doppelt', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 4});
    final settlement = game.site;
    expect(game.colonyWaterCapacity(settlement), ColonyHardship.capsuleWater);
    provide(game, wells: 1);
    final well = ColonyHardship.wellWater(settlement.biome);
    expect(game.colonyWaterCapacity(settlement), ColonyHardship.capsuleWater + well);
    game.simulationWorld.setTileAt(14, 12, z, const vt_world.Tile(vt_world.TileType.water, waterLevel: 1));
    expect(game.colonyWaterCapacity(settlement), ColonyHardship.capsuleWater + 2 * well);
    record.population[SettlerRole.miner] = 20;
    provide(game, housing: 6);
    poweredDay(game, record);
    expect(record.lastNeeds[ColonyNeed.water], isFalse);
    expect(record.sick, greaterThan(0), reason: 'ohne sauberes Wasser werden Leute krank');
  });

  test('Mangel-Kette: Funkmeldung mit Frist, Streik nach der Frist, am Ende Verlust', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 4});
    // Hohe Zufriedenheit, damit niemand vorher abwandert.
    record.satisfaction = 100;
    central(game).items.remove(Resource.food, central(game).items.count(Resource.food));
    poweredDay(game, record);
    expect(record.shortages.keys, [ColonyNeed.food]);
    expect(game.feedbackMessage.value, contains('Nahrung'));
    expect(game.feedbackMessage.value, contains('${ColonyHardship.graceDays} Tagen'));
    expect(record.unrest, 0);
    for (var i = 1; i < ColonyHardship.graceDays; i++) {
      poweredDay(game, record);
      expect(record.unrest, 0, reason: 'Tag $i liegt noch in der Frist');
    }
    poweredDay(game, record);
    expect(record.unrest, 1);
    expect(game.colonyProductivity(record), 0, reason: 'im Streik arbeitet niemand');
    for (var i = 1; i < ColonyHardship.unrestDaysToLoss; i++) {
      expect(record.lost, isFalse);
      poweredDay(game, record);
    }
    expect(record.lost, isTrue);
    expect(record.totalPopulation, 0);
    expect(game.colonyFigures, isEmpty);
    expect(game.feedbackMessage.value, contains('verloren'));
  });

  test('ist der Mangel behoben, endet die Frist und der Streik', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 4});
    final items = central(game).items;
    items.remove(Resource.food, items.count(Resource.food));
    for (var i = 0; i <= ColonyHardship.graceDays; i++) {
      poweredDay(game, record);
    }
    expect(record.unrest, 1);
    items.add(Resource.food, 20);
    poweredDay(game, record);
    expect(record.shortages, isEmpty);
    expect(record.unrest, 0);
    expect(record.lost, isFalse);
  });

  test('niedrige Zufriedenheit: weniger Arbeit, dann Abwanderung', () async {
    final (game, record) = await colonyWith({SettlerRole.miner: 3});
    record.satisfaction = 25;
    expect(game.colonyProductivity(record), closeTo(0.5, 0.01));
    expect(game.colonyWorkingToday(record, game.site)[SettlerRole.miner], 2);
    central(game).items.remove(Resource.food, central(game).items.count(Resource.food));
    poweredDay(game, record);
    expect(record.totalPopulation, 2);
    expect(game.feedbackMessage.value, contains('verlassen'));
  });

  test('Wachstum bei hoher Zufriedenheit und freiem Wohnraum', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 2});
    record.satisfaction = 95;
    poweredDay(game, record);
    expect(record.totalPopulation, 2);
    poweredDay(game, record);
    expect(record.totalPopulation, 3);
    expect(game.feedbackMessage.value, contains('Nachwuchs'));
  });

  test('Tempo: von der Gründung bis zur Stufe Kolonie mehr als fünf Stunden (Kay 19.12.2026)', () async {
    final game = await loadedGameAtOrigin();
    // Schnellster Weg: Bevölkerung sofort da, nie ein Mangel — dann zählen
    // nur die Tage am Stück je Stufe.
    final days = colonyStages[1].daysSatisfied + colonyStages[2].daysSatisfied;
    expect(days * game.dayNightCycle.dayLengthSeconds, greaterThan(5 * 3600));
  });

  test('Stufe Siedlung: ab 11 Siedlern und sieben Tagen ohne Mangel, mit neuen Bedürfnissen', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 11});
    provide(game, housing: 2, wells: 3);
    central(game).items.add(Resource.food, 11 * colonyStages[1].daysSatisfied + 10);
    expect(record.stageInfo.name, 'Lager');
    for (var i = 0; i < colonyStages[1].daysSatisfied; i++) {
      poweredDay(game, record);
      expect(record.lastNeeds.values, everyElement(isTrue), reason: '${record.lastNeeds}');
    }
    expect(record.stageInfo.name, 'Siedlung');
    expect(game.feedbackMessage.value, contains('Siedlung'));
    expect(record.stageInfo.needs, containsAll([ColonyNeed.medicine, ColonyNeed.buildingMaterial]));

    // Die Kolonie liegt auf einer Vulkanwelt: ab Siedlung braucht es
    // Luftfilter (Etappe 5).
    for (var i = 0; i < 2; i++) {
      game.simulationWorld.placeBuildingAt(6 + i, 4, z, BuildingType.airFilter);
      game.site.ownedBuildings.add((x: 6 + i, y: 4, z: z));
    }
    for (var i = 0; i < 4; i++) {
      game.update(0.5);
    }
    expect(game.colonyLifeSupport(game.site), greaterThanOrEqualTo(11));

    // Ohne Medizin: Mangel und Krankheit.
    poweredDay(game, record);
    expect(record.lastNeeds[ColonyNeed.medicine], isFalse);
    expect(record.sick, greaterThan(0));
    central(game).items.add(Resource.medicine, 10);
    final sick = record.sick;
    poweredDay(game, record);
    expect(record.lastNeeds[ColonyNeed.medicine], isTrue);
    expect(record.sick, lessThan(sick));
  });

  test('Kolonie-Übersicht zeigt Stufe, Berufe und Bedürfnisse mit Frist', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 2, SettlerRole.miner: 1});
    final items = central(game).items;
    items.remove(Resource.food, items.count(Resource.food));
    poweredDay(game, record);
    final status = game.colonyStatus!;
    expect(status.stage, 'Lager');
    expect(status.population, 3);
    expect(status.roles.firstWhere((r) => r.role == SettlerRole.miner).jobs, ColonyBalance.minersPerStorage);
    final food = status.needs.firstWhere((n) => n.need == ColonyNeed.food);
    expect(food.met, isFalse);
    expect(food.demand, 3);
    expect(food.daysLeft, ColonyHardship.graceDays);
    expect(status.nextStage, contains('Siedlung'));
    game.toggleColonyStatus();
    expect(game.showColonyStatus.value, isTrue);
  });

  test('Spielstand: Stufe, Zufriedenheit, Mangel und Streik bleiben erhalten', () async {
    final (game, record) = await colonyWith({SettlerRole.farmer: 4});
    record
      ..stage = 1
      ..satisfaction = 33
      ..sick = 2
      ..unrest = 1
      ..satisfiedStreak = 2;
    record.shortages[ColonyNeed.water] = 3;
    record.lastNeeds[ColonyNeed.water] = false;
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    final again = restored.colonies[record.bodyId]!;
    expect(again.stage, 1);
    expect(again.satisfaction, 33);
    expect(again.sick, 2);
    expect(again.unrest, 1);
    expect(again.satisfiedStreak, 2);
    expect(again.shortages, {ColonyNeed.water: 3});
    expect(again.lastNeeds, {ColonyNeed.water: false});
  });

  test('aufgegebene Kolonien nehmen keine Siedler mehr auf', () async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!..lost = true;
    installCabin(game);
    game.passengers[SettlerRole.farmer] = 2;
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    game.landOnPlanet(body);
    expect(record.totalPopulation, 0);
    expect(game.passengersAboard, 2);
  });
}
