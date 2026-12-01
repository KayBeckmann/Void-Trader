import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:void_trader/ui/widgets/galaxy_map_panel.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  testWidgets('Galaxiekarte zeigt das aktuelle System und die Zonen', (tester) async {
    var system = false;
    await tester.pumpWidget(
      MaterialApp(
        home: GalaxyMapPanel(galaxy: Galaxy.standard(), currentSystemId: Galaxy.arrivalId, visited: const {Galaxy.arrivalId}, onShowSystem: () => system = true, onClose: () {}),
      ),
    );
    expect(find.textContaining('du bist in Vesta'), findsOneWidget);
    expect(find.textContaining('Allianz — volle'), findsOneWidget);
    expect(find.textContaining('Grenzsystem'), findsOneWidget);
    await tester.tap(find.text('System'));
    expect(system, isTrue);
  });
}
