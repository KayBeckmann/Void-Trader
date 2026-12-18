import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/ui/tool_mode.dart';
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/game_hud.dart';

import '../../game/test_game.dart';

void main() {
  testWidgets('Baumenü prüft Werkhöfe am Spielerstandort je Gebäudetyp', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = (await tester.runAsync(() => loadedGameAtOrigin()))!;
    game.research.unlockAll();
    for (final resource in Resource.values) {
      game.inventory.remove(resource, game.inventory.count(resource));
    }
    const z = vt_world.ZLevel.surface;
    game.registerBuilding(BuildingType.storage, 14, 0, z);
    final stock = game.storages[(x: 14, y: 0, z: z)]!.items;
    for (final type in [BuildingType.workbench, BuildingType.storage]) {
      buildingDefinitionFor(type).buildCost.forEach(stock.add);
    }
    game.activeTool.value = ToolMode.build;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: GameHud(game: game))));
    Finder iconFor(BuildingType type, IconData icon) => find.descendant(
      of: find.widgetWithText(InkWell, buildingDefinitionFor(type).name),
      matching: find.byIcon(icon),
    );
    expect(iconFor(BuildingType.workbench, Icons.check_circle_outline), findsOneWidget);
    expect(iconFor(BuildingType.storage, Icons.block), findsOneWidget);
    expect(game.buildAt(game.player.position, BuildingType.workbench), isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(360, 740), const Size(1280, 800)]) {
    testWidgets('Zweige, Querpfad und Skill-Kauf im HUD $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final game = VoidTraderGame(seed: 1);
      await tester.runAsync(game.onLoad);
      game.research = ResearchState.fromJson({
        'researched': ['workbench', 'stonework', 'farming', 'carpentry'],
      });
      game.showTechTree.value = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(size: size, textScaler: TextScaler.linear(1.15)),
              child: GameHud(game: game),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(ChoiceChip, 'Produktion'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Produktion'));
      await tester.pumpAndSettle();
      expect(find.text('Förderbänder'), findsOneWidget);
      expect(find.text('Hofküche'), findsNothing);
      expect(find.textContaining('Landwirtschaft & Gebäude · Werkhöfe'), findsOneWidget);
      await tester.tap(find.textContaining('Skills · 1'));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('learn-analysis'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(game.research.knows(SkillId.analysis), isTrue);
      expect(find.textContaining('Skills · 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
