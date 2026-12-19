import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/space_hud.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Mehrere Kolonien (Roadmap Kolonie 19.12.2026, Etappe 4): Werft-Kit,
/// Stufen-Freischaltung, Übersicht.
void main() {
  const z = vt_world.ZLevel.surface;

  test('Markt erst ab Siedlung, Werft erst ab Kolonie — nur in Kolonien', () async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!;
    game.research.unlockAll();
    for (final type in [BuildingType.market, BuildingType.shipyard]) {
      buildingDefinitionFor(type).buildCost.forEach(game.inventory.add);
    }
    expect(game.buildAt(tileCenter(10, 8), BuildingType.market), isFalse);
    expect(game.feedbackMessage.value, contains('Siedlung'));
    record.stage = 1;
    expect(game.buildAt(tileCenter(10, 8), BuildingType.market), isTrue);
    expect(game.buildAt(tileCenter(14, 8), BuildingType.shipyard), isFalse);
    expect(game.feedbackMessage.value, contains('Kolonie'));
    record.stage = 2;
    expect(game.buildAt(tileCenter(14, 8), BuildingType.shipyard), isTrue);
  });

  test('Kolonie-Kit aus der Werft einer Kolonie, nicht aus der Heimat', () async {
    final (game, body) = await foundedColony();
    game.colonies[body.id]!.stage = 2;
    game.research.unlockAll();
    buildingDefinitionFor(BuildingType.shipyard).buildCost.forEach(game.inventory.add);
    expect(game.buildAt(tileCenter(14, 8), BuildingType.shipyard), isTrue);
    recipeById('colonyKit').input.forEach(game.inventory.add);
    game.player.position = tileCenter(13, 9);
    // Die Werft braucht Strom: einen Netzschritt rechnen.
    game.update(0.6);
    expect(game.craftRecipeAt(tileCenter(14, 8), 'colonyKit'), isTrue, reason: game.feedbackMessage.value);
    expect(game.inventory.count(Resource.colonyKit), 1);

    // In der Heimat gibt es das Rezept nicht.
    final home = await loadedGameAtOrigin();
    home.research.unlockAll();
    home.simulationWorld.placeBuildingAt(4, 4, z, BuildingType.shipyard);
    home.registerBuilding(BuildingType.shipyard, 4, 4, z);
    placeFueledGenerator(home, 9, 4);
    recipeById('colonyKit').input.forEach(home.inventory.add);
    home.player.position = tileCenter(3, 5);
    expect(home.craftRecipeAt(tileCenter(4, 4), 'colonyKit'), isFalse);
    home.openBuilding.value = (x: 4, y: 4);
    expect(home.buildingPanel()!.actions.map((a) => a.label), isNot(contains('Kolonie-Kit')));
  });

  test('zwei Kolonien: die Übersicht listet beide, die aktuelle zuerst', () async {
    final game = await gameInSystem('kessel');
    final bodies = game.space.system.bodies.where(VoidTraderColony.colonizable).take(2).toList();
    for (final body in bodies) {
      game.ship.cargo.add(Resource.colonyKit, 1);
      placeShipNear(game, body);
      expect(game.foundColony(body), isTrue);
      game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
      game.takeOffFromExpedition();
    }
    game.colonies[bodies[0].id]!.shortages[ColonyNeed.food] = game.currentDay;
    expect(game.coloniesOverview.map((r) => r.bodyId), bodies.map((b) => b.id));
    game.landOnPlanet(bodies[1]);
    final rows = game.coloniesOverview;
    expect(rows.first.bodyId, bodies[1].id);
    expect(rows.first.here, isTrue);
    expect(rows.last.shortages, [ColonyNeed.food]);
    expect(rows.last.system, 'Kessel');
  });

  test('beide Kolonien arbeiten weiter — die besuchte voll, die andere nachgerechnet', () async {
    final game = await gameInSystem('kessel');
    final bodies = game.space.system.bodies.where(VoidTraderColony.colonizable).take(2).toList();
    for (final body in bodies) {
      game.ship.cargo.add(Resource.colonyKit, 1);
      placeShipNear(game, body);
      expect(game.foundColony(body), isTrue);
      game.colonies[body.id]!.population[SettlerRole.miner] = 2;
      game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
      game.takeOffFromExpedition();
    }
    game.landOnPlanet(bodies[0]);
    nextDay(game);
    for (final body in bodies) {
      final settlement = game.settlements[body.id]!;
      final stone = settlement.storages.values.fold(0, (sum, s) => sum + s.items.count(Resource.stone));
      expect(stone, ColonyBalance.starterSupplies[Resource.stone]! + 2 * ColonyBalance.minerDaily[Resource.stone]!, reason: body.id);
    }
  });

  for (final size in [const Size(360, 740), const Size(1280, 800)]) {
    testWidgets('Kolonien-Knopf im All öffnet die Übersicht $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final game = (await tester.runAsync(() => gameInSystem('kessel')))!;
      final body = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && VoidTraderColony.colonizable(b));
      game.ship.cargo.add(Resource.colonyKit, 1);
      placeShipNear(game, body);
      expect(game.foundColony(body), isTrue);
      game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
      game.takeOffFromExpedition();
      game.space.flight.y += 3000;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SpaceHud(game: game))));
      await tester.tap(find.byKey(const ValueKey('hud-colonies')));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SpaceHud(game: game))));
      expect(find.textContaining('Deine Kolonien (1)'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('colony-row-${body.id}')));
      expect(game.space.navTargetId, body.id);
      expect(tester.takeException(), isNull);
    });
  }
}
