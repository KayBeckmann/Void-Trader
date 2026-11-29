import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Umlaufende Heimatwelt mit Polen und drei Zoomstufen (Kays Wünsche vom
/// 29.11.2026).
void main() {
  const z = vt_world.ZLevel.surface;
  const w = vt_world.World.planetCircumference;
  const t = VoidTraderGame.tileSize;

  group('Umlaufende Welt', () {
    test('wer über die Naht läuft, kommt auf der anderen Seite an', () async {
      final game = await loadedGameAtOrigin();
      game.player.position = Vector2((w / 2) * t + 4, 10.5 * t);
      game.update(0.016);
      expect(game.player.position.x, lessThan(0));
      expect((game.player.position.x / t).floor(), -w ~/ 2);

      game.player.position = Vector2(-(w / 2) * t - 4, 10.5 * t);
      game.update(0.016);
      expect(game.player.position.x, greaterThan(0));
    });

    test('Abbauen jenseits der Naht trifft dieselbe Kachel', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.setTileAt(-w ~/ 2 + 1, 40, z, const vt_world.Tile(vt_world.TileType.stone));
      game.player.position = Vector2((w ~/ 2 + 1 + 0.5) * t, 40.5 * t);
      expect(game.digAt(game.player.position), isTrue);
      expect(game.simulationWorld.tileAt(-w ~/ 2 + 1, 40, z).type, isNot(vt_world.TileType.stone));
    });

    test('an der Naht wird nicht gebaut, weiter innen schon', () async {
      final game = await loadedGameAtOrigin();
      game.inventory.add(Resource.stone, 40);
      final seamTile = w ~/ 2 - 3;
      game.simulationWorld.setTileAt(seamTile, 40, z, const vt_world.Tile(vt_world.TileType.grass));
      game.player.position = Vector2((seamTile - 1 + 0.5) * t, 40.5 * t);
      expect(game.buildAt(Vector2((seamTile + 0.5) * t, 40.5 * t), BuildingType.wall), isFalse);
      expect(game.feedbackMessage.value, contains('Datumsgrenze'));
      expect(game.nearWorldSeam(0), isFalse);
      expect(game.nearWorldSeam(-w ~/ 2), isTrue);
    });

    test('am Pol geht es nicht weiter', () async {
      final game = await loadedGameAtOrigin();
      const pole = vt_world.World.planetPolarLatitude;
      expect(game.simulationWorld.movementBlockReasonAt(0, -pole, z), contains('Polareis'));
      expect(game.simulationWorld.movementBlockReasonAt(0, pole + 5, z), contains('Polareis'));
    });

    test('die Landezonen bleiben kleine, begrenzte Gebiete ohne Umlauf', () async {
      final game = await loadedGameAtOrigin();
      final body = game.space.system.body('ferrum')!;
      game.launched = true;
      game.landOnPlanet(body);
      expect(game.expedition!.world.wrapWidth, isNull);
      expect(game.expedition!.world.polarLatitude, isNull);
    });

    test('Gebäude aus älteren Spielständen gehen auf neuem Gelände nicht verloren', () async {
      final game = await loadedGameAtOrigin();
      final save = SaveGame.capture(game);
      save['buildings'] = [
        [200, 50, z, BuildingType.storage.name],
      ];
      game.simulationWorld.setTileAt(200, 50, z, const vt_world.Tile(vt_world.TileType.water));
      final restored = await loadedGameAtOrigin();
      restored.simulationWorld.setTileAt(200, 50, z, const vt_world.Tile(vt_world.TileType.water));
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.simulationWorld.buildingAt(200, 50, z), BuildingType.storage);
    });
  });

  group('Zoom', () {
    test('drei Stufen, jede zeigt mehr als die vorige', () {
      for (final width in [400.0, 800.0, 1280.0, 1920.0, 2560.0]) {
        final zooms = [for (var level = 0; level < 3; level++) VoidTraderGame.zoomForWidth(width, level: level)];
        expect(zooms[1], lessThan(zooms[0]), reason: '$width');
        expect(zooms[2], lessThan(zooms[1]), reason: '$width');
      }
      // Auf großen Bildschirmen bleiben alle Stufen ganzzahlige Pixel.
      for (var level = 0; level < 3; level++) {
        final pixel = VoidTraderGame.zoomForWidth(1920, level: level) * VoidTraderGame.tileSize / 16;
        expect(pixel, pixel.roundToDouble());
      }
    });

    test('changeZoom bleibt in den Grenzen und wirkt nicht im All', () async {
      final game = await loadedGameAtOrigin();
      game.changeZoom(-1);
      expect(game.zoomLevel.value, 0);
      game.changeZoom(1);
      game.changeZoom(1);
      game.changeZoom(1);
      expect(game.zoomLevel.value, 2);
      expect(game.feedbackMessage.value, contains('weit'));
      game.mode.value = GameMode.space;
      game.changeZoom(-1);
      expect(game.zoomLevel.value, 2);
    });
  });
}
