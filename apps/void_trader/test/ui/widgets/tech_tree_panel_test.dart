import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:void_trader/ui/widgets/tech_tree_panel.dart';

void main() {
  TechCardData card(TechId id, TechStatus status) {
    final tech = techFor(id);
    return TechCardData(
      id: id,
      name: tech.name,
      description: tech.description,
      act: tech.act,
      cost: tech.researchCost,
      status: status,
      milestoneLabel: tech.milestone.label,
      milestoneProgress: 2,
      milestoneTarget: tech.milestone.target,
      prerequisites: const [],
      unlocks: 'Neu: Test',
    );
  }

  Future<void> pump(WidgetTester tester, {required bool nearTerminal, required void Function(TechId) onResearch}) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TechTreePanel(
            techs: [card(TechId.workbench, TechStatus.ready), card(TechId.smelting, TechStatus.locked)],
            researchPoints: 7,
            samples: 2,
            nearTerminal: nearTerminal,
            onAnalyze: () {},
            onResearch: onResearch,
            onClose: () {},
          ),
        ),
      ),
    );
  }

  testWidgets('zeigt Akte, Techs und Forschungspunkte', (tester) async {
    await pump(tester, nearTerminal: true, onResearch: (_) {});
    expect(find.text('Akt 1 · Ankommen · Terminal'), findsOneWidget);
    expect(find.text('Werkbank'), findsOneWidget);
    expect(find.text('Schmelzofen'), findsOneWidget);
    expect(find.text('Forschungspunkte: 7'), findsOneWidget);
  });

  testWidgets('Erforschen-Knopf meldet die Tech am Terminal', (tester) async {
    TechId? researched;
    await pump(tester, nearTerminal: true, onResearch: (id) => researched = id);
    await tester.tap(find.widgetWithText(FilledButton, 'Erforschen').first);
    expect(researched, TechId.workbench);
  });

  testWidgets('fern vom Terminal ist Erforschen gesperrt', (tester) async {
    TechId? researched;
    await pump(tester, nearTerminal: false, onResearch: (id) => researched = id);
    await tester.tap(find.widgetWithText(FilledButton, 'Erforschen').first);
    expect(researched, isNull);
  });
}
