import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_system/vt_system.dart';
import 'package:void_trader/ui/widgets/system_map_panel.dart';

void main() {
  Widget panel({String? navTarget, ValueChanged<String>? onSelect, VoidCallback? onClose}) {
    final home = starterSystem.homePlanet;
    return MaterialApp(
      home: SystemMapPanel(
        system: starterSystem,
        shipX: home.x,
        shipY: home.y - 120,
        shipAngle: 0,
        navTargetId: navTarget,
        onSelectBody: onSelect ?? (_) {},
        onClose: onClose ?? () {},
      ),
    );
  }

  setUp(() {
    // Breite Fläche: Karte links, Liste rechts.
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('zeigt das Startsystem mit Name und allen Zielen in der Liste', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(panel());
    expect(find.textContaining(starterSystem.name), findsOneWidget);
    expect(find.text('Handelsstation Kepler'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Sternentor'), 80, scrollable: find.byType(Scrollable).last);
    expect(find.text('Sternentor'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Schließen ruft onClose', (tester) async {
    var closed = false;
    await tester.pumpWidget(panel(onClose: () => closed = true));
    await tester.tap(find.byIcon(Icons.close));
    expect(closed, isTrue);
  });

  testWidgets('ein Eintrag der Liste wählt das Ziel', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? selected;
    await tester.pumpWidget(panel(onSelect: (id) => selected = id));
    await tester.tap(find.text('Handelsstation Kepler'));
    expect(selected, 'trading-station');
  });

  testWidgets('ein Tipp auf die Sonnenmitte wählt nichts, auf das Sternentor schon', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? selected;
    await tester.pumpWidget(panel(onSelect: (id) => selected = id));
    final canvas = find.byKey(systemMapCanvasKey);
    final rect = tester.getRect(canvas);
    await tester.tapAt(rect.center);
    expect(selected, isNull);

    final scale = (rect.shortestSide / 2 - 16) / starterSystem.boundaryRadius;
    final gate = starterSystem.body('stargate')!;
    await tester.tapAt(rect.center + Offset(gate.x, gate.y) * scale);
    expect(selected, 'stargate');
  });

  testWidgets('passt auch aufs Handy (Karte oben, Liste unten)', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(panel(navTarget: 'titanor'));
    expect(tester.takeException(), isNull);
    expect(find.byKey(systemMapCanvasKey), findsOneWidget);
  });
}
