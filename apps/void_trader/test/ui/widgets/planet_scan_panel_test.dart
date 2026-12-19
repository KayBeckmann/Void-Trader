import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/space_hud.dart';

import '../../game/test_game.dart';

/// Planetenscan und Reiter „Kolonie“ im HUD der Flugszene (Roadmap Kolonie
/// 19.12.2026, Etappe 1).
void main() {
  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  Future<VoidTraderGame> gameInSystem(WidgetTester tester, String systemId) async {
    final game = (await tester.runAsync(() => loadedGameAtOrigin()))!;
    game.inventory
      ..add(Resource.stone, 8)
      ..add(Resource.ore, 4)
      ..add(Resource.component, 2);
    expect(game.buildAt(tileCenter(2, 2), BuildingType.landingPad), isTrue);
    game.shipAssembled = true;
    game.player.position = tileCenter(1, 2);
    expect(game.launchShip(), isTrue);
    game.spaceTutorial.dismissed = true;
    game.jumpToSystem(systemId);
    return game;
  }

  void placeShipNear(VoidTraderGame game, CelestialBody body) {
    game.space.flight
      ..x = body.x
      ..y = body.y + body.radius + 40;
  }

  Future<void> pumpHud(WidgetTester tester, VoidTraderGame game, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(backgroundColor: Colors.black, body: SpaceHud(game: game))));
  }

  for (final size in [const Size(360, 740), const Size(1280, 800)]) {
    testWidgets('Scan-Knopf, Planetenkarte und Gründen $size', (tester) async {
      final game = await gameInSystem(tester, 'kessel');
      final body = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && VoidTraderColony.colonizable(b));
      placeShipNear(game, body);
      game.space.navTargetId = body.id;
      await pumpHud(tester, game, size);
      expect(find.textContaining('Scan: ${body.name}'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('hud-scan')));
      await tester.pumpWidget(MaterialApp(home: Scaffold(backgroundColor: Colors.black, body: SpaceHud(game: game))));
      expect(find.textContaining('Planetenscan: ${body.name}'), findsOneWidget);
      expect(find.textContaining('Kolonie-Kit an Bord'), findsOneWidget);
      expect(tester.takeException(), isNull);

      game.ship.cargo.add(Resource.colonyKit, 1);
      await tester.pumpWidget(MaterialApp(home: Scaffold(backgroundColor: Colors.black, body: SpaceHud(game: game))));
      // Standortwahl: Tipp auf die Karte, dann der erste Vorschlag.
      expect(find.textContaining('Gewählter Standort'), findsOneWidget);
      final map = find.byKey(const ValueKey('planet-map'));
      await tester.tapAt(tester.getTopLeft(map) + Offset(tester.getSize(map).width * 0.25, tester.getSize(map).height * 0.6));
      await tester.pump();
      final tapped = game.planetScan.value!.site;
      expect(tapped.x, lessThan(0));
      expect(tapped.y, greaterThan(0));
      await tester.tap(find.byKey(const ValueKey('next-site')));
      await tester.pump();
      final chosen = game.planetScan.value!.site;
      expect(chosen, game.planetScan.value!.suggestions.first);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('found-colony')));
      await tester.tap(find.byKey(const ValueKey('found-colony')));
      expect(game.isColony(body.id), isTrue);
      expect(game.colonies[body.id]!.site, chosen);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Reiter Kolonie an der Allianz-Werft $size', (tester) async {
      final game = await gameInSystem(tester, 'vesta');
      game.inventory.add(Resource.credits, 3000);
      final yard = game.space.system.stations.firstWhere((s) => s.role == 'shipyard');
      placeShipNear(game, yard);
      expect(game.spaceInteract(), isTrue);
      await pumpHud(tester, game, size);
      expect(tester.takeException(), isNull, reason: 'Markt');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Kolonie'));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Kolonie');
      expect(find.textContaining('Allianz-Verwaltung'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('buy-colony-kit')));
      await tester.tap(find.byKey(const ValueKey('buy-colony-kit')));
      expect(game.ship.cargo.count(Resource.colonyKit), 1);
      await tester.ensureVisible(find.byKey(const ValueKey('accept-assignment')));
      await tester.tap(find.byKey(const ValueKey('accept-assignment')));
      expect(game.allianceContract, isNotNull);
      await tester.pumpWidget(MaterialApp(home: Scaffold(backgroundColor: Colors.black, body: SpaceHud(game: game))));
      expect(find.textContaining('Dein zugewiesener Planet'), findsOneWidget);
      expect(find.textContaining('Passagiermodul'), findsWidgets);

      // Mit Passagiermodul lassen sich Siedler anwerben.
      final index = game.loadout.slots.indexOf('cargo_s1');
      game.loadout.slots[index] = 'cabin_s1';
      game.applyLoadout();
      await tester.pumpWidget(MaterialApp(home: Scaffold(backgroundColor: Colors.black, body: SpaceHud(game: game))));
      final engineer = find.byKey(const ValueKey('recruit-engineer'));
      await tester.ensureVisible(engineer);
      await tester.tap(engineer);
      expect(game.passengers[SettlerRole.engineer], 1);
      expect(tester.takeException(), isNull);
    });
  }
}
