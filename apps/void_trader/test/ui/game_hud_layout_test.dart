import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/game_hud.dart';
import 'package:void_trader/ui/tool_mode.dart';
import 'package:void_trader/ui/widgets/build_menu.dart';
import 'package:void_trader/ui/widgets/inspector_panel.dart';
import 'package:void_trader/ui/widgets/toolbelt_panel.dart';

/// Kays Feedback 28.11.2026: „Die Menüs springen, wenn man das Baumenü
/// öffnet … Die Anzeigen sollten auch statisch bleiben.“
void main() {
  Future<VoidTraderGame> pumpHud(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final game = VoidTraderGame(seed: 1);
    await tester.runAsync(game.onLoad);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: GameHud(game: game))));
    return game;
  }

  for (final size in const [Size(1920, 1080), Size(1280, 800)]) {
    testWidgets('Baumenü öffnen verschiebt keine anderen Anzeigen (${size.width.toInt()}×${size.height.toInt()})',
        (tester) async {
      final game = await pumpHud(tester, size);
      final toolbeltBefore = tester.getRect(find.byType(ToolbeltPanel));
      final inspectorBefore = tester.getRect(find.byType(InspectorPanel));

      game.activeTool.value = ToolMode.build;
      await tester.pump();

      expect(find.byType(BuildMenu), findsOneWidget);
      expect(tester.getRect(find.byType(ToolbeltPanel)), toolbeltBefore);
      expect(tester.getRect(find.byType(InspectorPanel)).bottomRight, inspectorBefore.bottomRight);
      expect(tester.takeException(), isNull);
      // Das Menü bleibt im Bild.
      final menu = tester.getRect(find.byType(BuildMenu));
      expect(menu.top, greaterThanOrEqualTo(0));
      expect(menu.bottom, lessThanOrEqualTo(size.height));
    });
  }

  testWidgets('Baumenü schließt per Knopf zurück zur Hand', (tester) async {
    final game = await pumpHud(tester, const Size(1280, 800));
    game.activeTool.value = ToolMode.build;
    await tester.pump();

    await tester.tap(find.byKey(const Key('build-menu-close')));
    await tester.pump();

    expect(game.activeTool.value, ToolMode.inspect);
    expect(find.byType(BuildMenu), findsNothing);
  });

  testWidgets('Dialog und Meldung verschieben den Infokasten nicht', (tester) async {
    final game = await pumpHud(tester, const Size(1280, 800));
    final inspectorBefore = tester.getRect(find.byType(InspectorPanel));

    game.feedbackMessage.value = 'Eine Meldung';
    game.say(const DialogLine(speaker: 'Mara', text: 'Hallo!', hint: 'Bring 3 Holz'));
    await tester.pump();

    expect(tester.getRect(find.byType(InspectorPanel)), inspectorBefore);
  });
}
