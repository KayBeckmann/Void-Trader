import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/game_hud.dart';

import '../../game/test_game.dart';

/// Kolonie-Übersicht im HUD (Roadmap Kolonie 19.12.2026, Etappe 3).
void main() {
  for (final size in [const Size(360, 740), const Size(1280, 800)]) {
    testWidgets('Kolonie-Knopf öffnet die Übersicht $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final game = (await tester.runAsync(() => loadedGameAtOrigin()))!;
      game.launched = true;
      game.jumpToSystem('kessel');
      final body = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && VoidTraderColony.colonizable(b));
      game.landOnPlanet(body);
      game.takeOffFromExpedition();
      game.space.flight
        ..x = body.x
        ..y = body.y + body.radius + 40;
      game.ship.cargo.add(Resource.colonyKit, 1);
      expect(game.foundColony(body), isTrue);
      final record = game.colonies[body.id]!;
      record.population[SettlerRole.farmer] = 3;
      record.shortages[ColonyNeed.food] = game.currentDay;
      record.lastNeeds[ColonyNeed.food] = false;
      record.unrest = 1;

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: GameHud(game: game))));
      expect(find.textContaining('Lager · 3 Siedler'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('colony-status-open')));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: GameHud(game: game))));
      expect(find.textContaining('Zufriedenheit'), findsOneWidget);
      expect(find.textContaining('STREIK'), findsOneWidget);
      expect(find.textContaining('Nahrung: 3'), findsOneWidget);
      expect(find.textContaining('Frist'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('colony-status-close')));
      expect(game.showColonyStatus.value, isFalse);
    });
  }
}
