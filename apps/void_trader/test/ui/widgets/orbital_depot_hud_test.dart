import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/space_hud.dart';

import '../../game/colony_helpers.dart';

/// Orbitaldepot im HUD der Flugszene (Roadmap Kolonie 19.12.2026, Etappe 6).
void main() {
  for (final size in [const Size(360, 740), const Size(1280, 800)]) {
    testWidgets('Depot-Knöpfe über der Kolonie $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final game = (await tester.runAsync(() => gameInSystem('kessel')))!;
      final body = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && VoidTraderColony.colonizable(b));
      game.ship.cargo.add(Resource.colonyKit, 1);
      placeShipNear(game, body);
      expect(game.foundColony(body), isTrue);
      const z = vt_world.ZLevel.surface;
      game.simulationWorld.placeBuildingAt(8, 6, z, BuildingType.orbitalDepot);
      game.site.ownedBuildings.add((x: 8, y: 6, z: z));
      game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
      game.takeOffFromExpedition();
      placeShipNear(game, body);
      game.ship.cargo.add(Resource.food, 4);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SpaceHud(game: game))));
      expect(find.textContaining('Orbitaldepot'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('depot-unload')));
      expect(game.ship.cargo.count(Resource.food), 0);
      expect(tester.takeException(), isNull);
    });
  }
}
