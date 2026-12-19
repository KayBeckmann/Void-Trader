import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Ausbau zur Stadt (Roadmap Kolonie 19.12.2026, Etappe 8): Fusionskraft,
/// Stufe Stadt mit Export, Ausbauziele, Hauptfiguren mit Wünschen.
void main() {
  const z = vt_world.ZLevel.surface;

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

  /// Stellt [count] eigene Gebäude [type] in einem Raster auf, ab Zeile [row].
  void grid(VoidTraderGame game, BuildingType type, int count, int row) {
    final world = game.simulationWorld;
    final footprint = type.footprint;
    for (var i = 0; i < count; i++) {
      final x = -60 + (i % 30) * (footprint.width + 1);
      final y = row + (i ~/ 30) * (footprint.height + 1);
      for (var dy = 0; dy < footprint.height; dy++) {
        for (var dx = 0; dx < footprint.width; dx++) {
          world.setTileAt(x + dx, y + dy, z, const vt_world.Tile(vt_world.TileType.grass));
        }
      }
      expect(world.placeBuildingAt(x, y, z, type), isTrue, reason: '${type.name} $i');
      game.site.ownedBuildings.add((x: x, y: y, z: z));
      game.registerBuilding(type, x, y, z);
    }
  }

  void poweredDay(VoidTraderGame game, ColonyRecord record) {
    record
      ..poweredSeconds = 100
      ..sampledSeconds = 100;
    nextDay(game);
  }

  test('Fusionskraftwerk: ab Stufe Stadt, verbrennt Gas, 120 Leistung', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record.stage = 2;
    buildingDefinitionFor(BuildingType.fusionReactor).buildCost.forEach(game.inventory.add);
    expect(game.buildAt(tileCenter(8, 6), BuildingType.fusionReactor), isFalse);
    expect(game.feedbackMessage.value, contains('Stadt'));
    record.stage = 3;
    expect(game.buildAt(tileCenter(8, 6), BuildingType.fusionReactor), isTrue, reason: game.feedbackMessage.value);
    final central = game.storages.values.firstWhere((s) => s.central).items;
    central
      ..remove(Resource.coal, central.count(Resource.coal))
      ..remove(Resource.wood, central.count(Resource.wood))
      ..add(Resource.gas, 2);
    for (var i = 0; i < 4; i++) {
      game.update(0.5);
    }
    expect(game.networkAt((x: 8, y: 6))!.supply, greaterThanOrEqualTo(powerOutput[BuildingType.fusionReactor]!));
    expect(central.count(Resource.gas), 1);
    expect(game.cityGoalReached(record, CityGoal.fusion), isTrue);
  });

  test('Stufe Stadt nur mit laufendem Export', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record
      ..stage = 2
      ..population[SettlerRole.farmer] = 200
      ..satisfaction = 100
      ..satisfiedStreak = 20;
    grid(game, BuildingType.hut, 50, 20);
    grid(game, BuildingType.well, 34, 40);
    grid(game, BuildingType.storage, 8, 50);
    final stores = [for (final s in game.storages.values) s.items];
    var i = 0;
    for (final (resource, amount) in [
      (Resource.food, 400),
      (Resource.medicine, 40),
      (Resource.stone, 80),
      (Resource.component, 40),
      (Resource.luxury, 20),
    ]) {
      var left = amount;
      while (left > 0) {
        final put = left < 100 ? left : 100;
        stores[i++ % stores.length].add(resource, put);
        left -= put;
      }
    }
    poweredDay(game, record);
    expect(record.lastNeeds.values, everyElement(isTrue), reason: '${record.lastNeeds}');
    expect(record.stage, 2, reason: 'ohne Export keine Stadt');
    record.lastExportDay = game.currentDay;
    poweredDay(game, record);
    expect(record.stage, 3);
    expect(game.research.stat(StatId.colonyStage), 3);
  });

  test('Hauptfiguren kommen mit den Stufen und haben Wünsche', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    installCabin(game);
    game.passengers[SettlerRole.farmer] = 2;
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    game.landOnPlanet(game.space.system.body(record.bodyId)!);
    expect(game.colonyFigures.keys, [record.bodyId]);
    record.stage = 2;
    game.passengers[SettlerRole.farmer] = 0;
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    game.passengers[SettlerRole.miner] = 1;
    // Wohnraum für den Neuen.
    grid(game, BuildingType.hut, 1, 20);
    game.landOnPlanet(game.space.system.body(record.bodyId)!);
    expect(game.colonyFigures.keys, containsAll([record.bodyId, '${record.bodyId}/medic', '${record.bodyId}/engineer']));

    final spot = VoidTraderSettlers.spotOf(ColonyFigureRole.medic);
    game.player.position = tileCenter(spot.x + 1, spot.y);
    final near = game.colonyFigureNearPlayer!;
    expect(near.role, ColonyFigureRole.medic);
    expect(game.currentInteractionHint(), contains('Medizin'));
    expect(game.primaryAction(), isTrue);
    final wish = colonyWishes[ColonyFigureRole.medic]!.firstWhere((w) => w.text == game.dialog.value!.text);
    game.inventory.add(wish.resource, wish.amount);
    final satisfaction = record.satisfaction;
    final credits = game.inventory.count(Resource.credits);
    expect(game.primaryAction(), isTrue);
    expect(record.wishDays[ColonyFigureRole.medic], game.currentDay);
    expect(record.satisfaction, satisfaction + ColonyWishReward.satisfaction);
    expect(game.inventory.count(Resource.credits), credits + ColonyWishReward.credits);
    expect(game.primaryAction(), isTrue);
    expect(game.dialog.value!.text, contains('Für heute'));
  });

  test('die Verwaltung wünscht sich etwas, sobald ihre Aufträge erledigt sind', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record.taskIndex = colonyTasks.length;
    game.passengers[SettlerRole.farmer] = 1;
    installCabin(game);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    game.landOnPlanet(game.space.system.body(record.bodyId)!);
    final spot = VoidTraderSettlers.adminSpot;
    game.player.position = tileCenter(spot.x - 1, spot.y);
    expect(game.primaryAction(), isTrue);
    final texts = [...colonyWishes[ColonyFigureRole.admin]!.map((w) => w.text), 'Wunderbar, genau das habe ich gebraucht!'];
    expect(texts, contains(game.dialog.value!.text));
  });

  test('Ausbauziele: eigene Station, Tor-Anbindung — mit Vorteil', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record
      ..stage = 2
      ..population[SettlerRole.trader] = 2;
    expect(game.cityGoalReached(record, CityGoal.gate), isTrue, reason: 'Kessel hat Tore zu den Nachbarn');
    expect(game.cityGoalReached(record, CityGoal.station), isFalse);
    expect(game.colonyStatus!.goals.map((g) => g.goal), CityGoal.values);
    // Für den Handelsvergleich zurück aufs Lager, sonst fehlen Waren der Stufe Kolonie.
    record.stage = 0;

    // Markt mit Station im System: 50 % mehr Umsatz.
    grid(game, BuildingType.market, 1, 20);
    record.exports.add(Resource.stone);
    final central = game.storages.values.firstWhere((s) => s.central).items;
    central.add(Resource.stone, 80);
    nextDay(game);
    final without = record.lastIncome;
    game.constructionLog.entries.add(
      SpaceConstruction(id: 'x-1', kind: ConstructionKind.station, systemId: record.systemId, ownerId: game.playerId, createdAt: 1),
    );
    expect(game.cityGoalReached(record, CityGoal.station), isTrue);
    nextDay(game);
    expect(record.lastIncome, (without * 1.5).round());
  });

  test('Spielstand: Wünsche und letzter Export bleiben erhalten', () async {
    final (game, record) = await colonyOn(PlanetKind.terran);
    record
      ..lastExportDay = 7
      ..wishDays[ColonyFigureRole.medic] = 3;
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    final again = restored.colonies[record.bodyId]!;
    expect(again.lastExportDay, 7);
    expect(again.wishDays, {ColonyFigureRole.medic: 3});
  });
}
