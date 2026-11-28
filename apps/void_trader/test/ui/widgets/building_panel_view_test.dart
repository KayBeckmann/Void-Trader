import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:void_trader/game/void_trader_game.dart';
import 'package:void_trader/ui/widgets/building_panel_view.dart';

void main() {
  testWidgets('zeigt Titel, Infos und löst nur freigegebene Aktionen aus', (tester) async {
    var ran = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BuildingPanelView(
            panel: BuildingPanelState(
              title: 'Werkbank',
              info: const ['Strom: nein'],
              actions: [
                BuildingAction(label: 'Bauteil', detail: '2 Stein', run: () => ran++),
                BuildingAction(
                  label: 'Schaltkreis',
                  enabled: false,
                  blockedReason: 'Erforschen: Elektronik',
                  run: () => ran += 100,
                ),
              ],
            ),
            onClose: () {},
          ),
        ),
      ),
    );

    expect(find.text('Werkbank'), findsOneWidget);
    expect(find.text('Strom: nein'), findsOneWidget);
    expect(find.text('Erforschen: Elektronik'), findsOneWidget);
    await tester.tap(find.text('Bauteil'));
    await tester.tap(find.text('Schaltkreis'));
    expect(ran, 1);
  });
}
