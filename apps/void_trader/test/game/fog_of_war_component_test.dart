import 'package:flutter_test/flutter_test.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/fog_of_war_component.dart';

void main() {
  group('FogOfWarComponent', () {
    test('lässt sich mit einem ExplorationTracker und Ausschnitt erstellen', () {
      final tracker = vt_world.ExplorationTracker();
      final component = FogOfWarComponent(
        explorationTracker: tracker,
        visibleTilesProvider: () => (minX: -4, minY: -4, maxX: 4, maxY: 4),
        zProvider: () => 0,
      );

      expect(component.explorationTracker, same(tracker));
      expect(component.visibleTilesProvider().maxX, 4);
    });

    test('Bekanntes ist an der Oberfläche nur leicht, unter Tage stärker abgedunkelt', () {
      expect(
        FogOfWarComponent.rememberedSurfaceColor.a,
        lessThan(FogOfWarComponent.rememberedUndergroundColor.a),
      );
      expect(
        FogOfWarComponent.rememberedUndergroundColor.a,
        lessThan(FogOfWarComponent.unseenColor.a),
      );
    });
  });
}
