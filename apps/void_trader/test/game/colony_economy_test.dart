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

/// Wirtschaft der Kolonien (Roadmap Kolonie 19.12.2026, Etappe 6).
void main() {
  const z = vt_world.ZLevel.surface;

  Future<(VoidTraderGame, ColonyRecord)> colonyOn(PlanetKind kind, {String system = 'kessel'}) async {
    final game = await gameInSystem(system);
    final body = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && b.kind == kind);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!..adminName = 'Test';
    game.research.unlockAll();
    return (game, record);
  }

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

  void setCredits(VoidTraderGame game, int amount) {
    game.inventory
      ..remove(Resource.credits, game.inventory.count(Resource.credits))
      ..add(Resource.credits, amount);
  }

  Inventory central(VoidTraderGame game) => game.storages.values.firstWhere((s) => s.central).items;

  test('Spezialität je Biom', () {
    expect(ColonyBalance.specialtyFor('volcanic'), Resource.coal);
    expect(ColonyBalance.specialtyFor('ice'), Resource.crystal);
    expect(ColonyBalance.specialtyFor('rocky'), Resource.ore);
    expect(ColonyBalance.specialtyFor('terran'), Resource.food);
    expect(ColonyBalance.exportPrice(Resource.ore, specialty: true)!, greaterThan(ColonyBalance.exportPrice(Resource.ore, specialty: false)!));
  });

  test('Spezialität: Bergbau fördert mehr vom Planetenschatz, Agrar auf gemäßigten Welten', () async {
    final (volcanic, record) = await colonyOn(PlanetKind.volcanic);
    record.population[SettlerRole.miner] = 2;
    final coal = central(volcanic).count(Resource.coal);
    nextDay(volcanic);
    // Zweitrohstoff (1 je 2 Bergleute) plus Spezialität (1 je Bergmann).
    expect(central(volcanic).count(Resource.coal), greaterThanOrEqualTo(coal + 2));

    final (terran, farmers) = await colonyOn(PlanetKind.terran);
    farmers.population[SettlerRole.farmer] = 2;
    for (var x = 10; x < 22; x++) {
      terran.simulationWorld.setTileAt(x, 8, z, const vt_world.Tile(vt_world.TileType.farmland));
    }
    final food = central(terran).count(Resource.food);
    nextDay(terran);
    // Zwei essen, zwei bringen die Spezialität (die Felder sind erst bestellt).
    expect(central(terran).count(Resource.food), food - 2 + 2);
  });

  test('Kolonie-Markt: Händler exportieren über der Reserve und kaufen Bedarf ein', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record
      ..stage = 1
      ..population[SettlerRole.trader] = 2
      ..population[SettlerRole.farmer] = 2;
    own(game, BuildingType.market, 8, 6);
    final items = central(game);
    items
      ..add(Resource.coal, 40 - items.count(Resource.coal))
      ..remove(Resource.food, items.count(Resource.food));
    setCredits(game, 1000);
    game.toggleColonyExport(Resource.coal);
    game.toggleColonyImport(Resource.food);
    expect(record.exports, {Resource.coal});
    expect(game.colonyMarket!.capacity, 2 * ColonyBalance.traderUnitsPerDay);
    nextDay(game);
    final foodPrice = ColonyBalance.importPrice(Resource.food)!;
    final coalPrice = ColonyBalance.exportPrice(Resource.coal, specialty: true)!;
    // Erst Nahrung (Bedarf 4 für 3 Tage = 12, aber 4 gleich gegessen), dann Kohle mit dem Rest.
    expect(record.lastCost, 12 * foodPrice);
    final soldCoal = 2 * ColonyBalance.traderUnitsPerDay - 12;
    expect(record.lastIncome, soldCoal * coalPrice);
    expect(game.inventory.count(Resource.credits), 1000 - 12 * foodPrice + soldCoal * coalPrice);
    expect(items.count(Resource.food), 12 - 4);
  });

  test('ohne Markt bleibt es beim Kleinhandel', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record.population[SettlerRole.trader] = 1;
    setCredits(game, 0);
    nextDay(game);
    expect(game.inventory.count(Resource.credits), ColonyBalance.traderCreditsPerDay);
    expect(game.colonyMarket!.lastIncome, 0);
  });

  test('Allianz-Lieferquote: alle sieben Tage, fester Preis, Strafe bei Fehlmenge', () async {
    final game = await gameInSystem('vesta');
    dockAt(game, 'trade');
    expect(game.acceptAllianceAssignment(), isTrue);
    game.undock();
    final body = game.space.system.body(game.allianceContract!.bodyId)!;
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!;
    final contract = game.allianceContract!;
    expect(contract.quotaDay, record.foundedDay + ColonyBalance.quotaIntervalDays);
    final specialty = game.specialtyOf(record);
    expect(game.colonyService, isNull, reason: 'nicht angedockt');
    setCredits(game, 10000);
    while (game.currentDay < contract.quotaDay! - 1) {
      nextDay(game);
    }
    central(game).add(specialty, 10);
    final credits = game.inventory.count(Resource.credits);
    nextDay(game);
    expect(contract.lastQuota, '10/10 geliefert');
    expect(contract.quotaDay, game.currentDay + ColonyBalance.quotaIntervalDays);
    expect(game.inventory.count(Resource.credits), greaterThan(credits - ColonyBalance.allianceLeasePerDay));
    // Nächstes Mal fehlt alles.
    for (final storage in game.storages.values) {
      storage.items.remove(specialty, storage.items.count(specialty));
    }
    final debt = contract.debt;
    for (var i = 0; i < ColonyBalance.quotaIntervalDays; i++) {
      nextDay(game);
    }
    expect(contract.debt, debt + 10 * ColonyBalance.quotaPenaltyPerUnit);
    expect(game.feedbackMessage.value, contains('verfehlt'));
  });

  test('Orbitaldepot: Fracht abladen und Exportware laden, ohne zu landen', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record.stage = 2;
    own(game, BuildingType.orbitalDepot, 8, 6);
    record.exports.add(Resource.coal);
    central(game).add(Resource.coal, 30);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    final body = game.space.system.body(record.bodyId)!;
    placeShipNear(game, body);
    expect(game.depotColony, record);
    game.ship.cargo.add(Resource.medicine, 5);
    expect(game.depotUnload(), greaterThanOrEqualTo(5));
    expect(game.ship.cargo.count(Resource.medicine), 0);
    final loaded = game.depotLoadExports();
    expect(loaded, greaterThan(0));
    expect(game.ship.cargo.count(Resource.coal), loaded);
    game.space.flight.y += 3000;
    expect(game.depotColony, isNull);
  });

  test('Kolonie-Transporter: aus der Werft der Kolonie, Handelsroute zur Station', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record.stage = 2;
    own(game, BuildingType.shipyard, 10, 6);
    freighterBuildCost.forEach(game.inventory.add);
    game.player.position = tileCenter(9, 7);
    expect(game.buildFreighter((x: 10, y: 6)), isTrue);
    expect(record.freighters, 1);
    expect(game.freighters, isEmpty, reason: 'kein Transporter für Kepler-9');

    game.cycleTradeRoute();
    expect(record.routeStationId, isNotNull);
    // Die verfallene Station in Kessel kauft Erz, aber keine Kohle.
    record.exports.add(Resource.ore);
    central(game).add(Resource.ore, 50);
    setCredits(game, 100);
    final trip = game.tradeTripSeconds(record);
    expect(trip, greaterThan(60));
    for (var t = 0.0; t < trip + 1; t += 1) {
      game.update(1);
    }
    expect(record.lastTrip, contains('verkauft'));
    expect(game.inventory.count(Resource.credits), greaterThan(100));
    expect(game.colonyMarket!.routeStation, isNotNull);
  });

  test('Kolonie-Transporter sind im All zu sehen: hin zur Station, zurück zur Kolonie', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record
      ..freighters = 2
      ..routeStationId = 'kessel-station-1';
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    final colony = game.space.system.body(record.bodyId)!;
    final station = game.space.system.body('kessel-station-1')!;
    double distanceTo(CelestialBody body, ({double x, double y, double angle, int id, String label}) ship) =>
        body.distanceTo(ship.x, ship.y);

    record.routeProgress = 0.1;
    var ships = game.colonyFreighterShips;
    expect(ships, hasLength(2));
    expect(ships.first.label, contains(record.name));
    final early = ships.first;
    expect(distanceTo(colony, early), lessThan(distanceTo(station, early)));
    record.routeProgress = 0.45;
    final late = game.colonyFreighterShips.first;
    expect(distanceTo(station, late), lessThan(distanceTo(station, early)));
    // Auf dem Rückweg zeigt der Bug zur Kolonie.
    record.routeProgress = 0.55;
    final back = game.colonyFreighterShips.first;
    expect((back.angle - late.angle).abs(), closeTo(3.14159, 0.01));
    // Kurz vor der Ankunft auf dem Radar des Schiffs, das an der Kolonie steht.
    record.routeProgress = 0.99;
    expect(game.radarContacts().where((c) => c.label == 'Transporter ${record.name}'), isNotEmpty);

    // In einem anderen System sieht man sie nicht.
    game.jumpToSystem('vesta');
    expect(game.colonyFreighterShips, isEmpty);
  });

  test('Spielstand: Markt, Route und Quote bleiben erhalten', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record
      ..freighters = 2
      ..routeStationId = 'kessel-station-1'
      ..routeProgress = 0.4
      ..lastTrip = 'x'
      ..lastIncome = 12
      ..lastCost = 3;
    record.exports.add(Resource.coal);
    record.imports.add(Resource.food);
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    final again = restored.colonies[record.bodyId]!;
    expect(again.exports, {Resource.coal});
    expect(again.imports, {Resource.food});
    expect(again.freighters, 2);
    expect(again.routeStationId, 'kessel-station-1');
    expect(again.routeProgress, closeTo(0.4, 1e-9));
    expect(again.lastIncome, 12);
    expect(again.lastCost, 3);
  });

  test('Markt-Panel in der Kolonie statt Dorfmarkt', () async {
    final (game, record) = await colonyOn(PlanetKind.volcanic);
    record.stage = 1;
    own(game, BuildingType.market, 8, 6);
    game.player.position = tileCenter(7, 7);
    game.openBuilding.value = (x: 8, y: 6);
    final panel = game.buildingPanel()!;
    expect(panel.title, contains('Kolonie-Markt'));
    final export = panel.actions.firstWhere((a) => a.label.startsWith('Export Kohle'));
    export.run();
    expect(record.exports, contains(Resource.coal));
  });
}
