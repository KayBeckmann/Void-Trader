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

/// Verlust einer Kolonie (Roadmap Kolonie 19.12.2026, Etappe 7).
void main() {
  const z = vt_world.ZLevel.surface;

  Future<(VoidTraderGame, ColonyRecord, CelestialBody)> colonyIn(String systemId) async {
    final game = await gameInSystem(systemId);
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!..adminName = 'Test';
    return (game, record, body);
  }

  /// Treibt die Kolonie in den Verlust: der letzte Streiktag steht an.
  void loseNow(VoidTraderGame game, ColonyRecord record) {
    record
      ..population[SettlerRole.farmer] = 3
      ..satisfaction = 100
      ..unrest = ColonyHardship.unrestDaysToLoss - 1;
    record.shortages[ColonyNeed.food] = game.currentDay - 10;
    for (final storage in game.settlements[record.bodyId]!.storages.values) {
      storage.items.remove(Resource.food, storage.items.count(Resource.food));
    }
    nextDay(game);
    expect(record.lost, isTrue);
  }

  int stored(VoidTraderGame game, ColonyRecord record) =>
      game.settlements[record.bodyId]!.storages.values.fold(0, (sum, s) => sum + s.items.bulkUnits);

  test('kleine Kolonie in einem freien System verfällt zur Ruine', () async {
    final (game, record, body) = await colonyIn('kessel');
    final settlement = game.site;
    final buildings = settlement.ownedBuildings.length;
    final before = stored(game, record);
    expect(game.colonyThreat(record), 1);
    loseNow(game, record);
    expect(record.occupiedBy, isNull);
    expect(game.colonySiteStatus(body), ColonySiteStatus.ruin);
    expect(stored(game, record), lessThan(before * 0.5));
    expect(settlement.ownedBuildings.length, lessThanOrEqualTo(buildings));
    expect(game.feedbackMessage.value, contains('Ruine'));
    expect(game.coloniesOverview.single.lost, isTrue);
  });

  test('Allianz-Raum: keine Übernahme, immer Ruine', () async {
    final game = await gameInSystem('vesta');
    dockAt(game, 'trade');
    expect(game.acceptAllianceAssignment(), isTrue);
    game.undock();
    final body = game.space.system.body(game.allianceContract!.bodyId)!;
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!
      ..adminName = 'Test'
      ..stage = 3;
    expect(game.colonyThreat(record), 0);
    loseNow(game, record);
    expect(record.occupiedBy, isNull);
    expect(game.colonySiteStatus(body), ColonySiteStatus.ruin);
  });

  test('lohnende Kolonie im unerkundeten Raum wird von Piraten übernommen', () async {
    final game = await loadedGameAtOrigin();
    game.launched = true;
    final unexplored = game.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored);
    game.jumpToSystem(unexplored.id);
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    // Ohne Station: nur über eine Landung ins All.
    game.landOnPlanet(body);
    game.takeOffFromExpedition();
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!
      ..adminName = 'Test'
      ..stage = 2;
    expect(game.colonyThreat(record), 2);
    loseNow(game, record);
    expect(record.occupiedBy, isNotNull);
    expect(ColonyLoss.pirates, contains(record.occupiedBy));
    expect(game.colonySiteStatus(body), ColonySiteStatus.occupied);
    expect(game.feedbackMessage.value, contains('übernommen'));

    // Landen geht nicht, zurückkaufen schon.
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    expect(game.landOnPlanet(body), isFalse);
    expect(game.feedbackMessage.value, contains('nicht landen'));
    game.inventory.remove(Resource.credits, game.inventory.count(Resource.credits));
    expect(game.buyBackColony(body), isFalse);
    game.inventory.add(Resource.credits, record.ransom);
    expect(game.buyBackColony(body), isTrue);
    expect(record.lost, isFalse);
    expect(record.occupiedBy, isNull);
    expect(stored(game, record), 0, reason: 'die Besatzer haben die Lager geleert');
    expect(game.colonySiteStatus(body), ColonySiteStatus.ownColony);
    expect(game.landOnPlanet(body), isTrue);
  });

  test('Neugründung auf der Ruine: Kit, Grundmodule, Startvorrat, neue Verwaltung', () async {
    final (game, record, body) = await colonyIn('kessel');
    loseNow(game, record);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    placeShipNear(game, body);
    expect(game.foundingBlocker(body), contains('Kit'));
    game.ship.cargo.add(Resource.colonyKit, 1);
    game.togglePlanetScan();
    expect(game.planetScan.value!.status, ColonySiteStatus.ruin);
    expect(game.planetScan.value!.canFound, isTrue);
    expect(game.foundColony(body), isTrue);
    expect(record.lost, isFalse);
    expect(record.stage, 0);
    expect(record.adminName, isNull);
    expect(game.colonies.length, 1, reason: 'derselbe Eintrag, keine zweite Kolonie');
    const pad = ExpeditionState.shipAnchor;
    for (final module in ColonyBalance.modules) {
      expect(game.site.world.buildingAt(pad.x + module.dx, pad.y + module.dy, z), module.type, reason: module.type.name);
    }
    final central = game.storages.values.firstWhere((s) => s.central).items;
    expect(central.count(Resource.food), greaterThanOrEqualTo(ColonyBalance.starterSupplies[Resource.food]!));
  });

  test('Spielstand: Besatzer und Rückkaufpreis bleiben erhalten', () async {
    final (game, record, _) = await colonyIn('kessel');
    record
      ..lost = true
      ..occupiedBy = 'Rostbande'
      ..ransom = 1234;
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    final again = restored.colonies[record.bodyId]!;
    expect(again.occupiedBy, 'Rostbande');
    expect(again.ransom, 1234);
    expect(restored.coloniesOverview.single.occupiedBy, 'Rostbande');
  });

  test('Attraktivität wächst mit Stufe, Gebäuden und Lager', () {
    final small = ColonyLoss.attractiveness(stage: 0, buildings: 4, stored: 100);
    final big = ColonyLoss.attractiveness(stage: 2, buildings: 20, stored: 400);
    expect(small, lessThan(ColonyLoss.takeoverThreshold));
    expect(big * 1, greaterThanOrEqualTo(ColonyLoss.takeoverThreshold));
  });
}
