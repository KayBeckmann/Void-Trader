import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Roadmap-Sofort-Korrektur "Bewegung, Kollision, Startzone und Sicht/Fog
/// of War", Teil MOV-02: [VoidTraderGame] verdrahtet [PlayerComponent.
/// canMoveTo] gegen die vt_world-Kollisionsregel aus MOV-01.
void main() {
  group('VoidTraderGame Bewegungskollision', () {
    test('Wasser blockiert die Bewegung und setzt eine deutsche Meldung', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        1,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.water),
      );

      final startPosition = game.player.position.clone();
      game.player.velocity = Vector2(VoidTraderGame.tileSize, 0);
      game.player.update(1.0);

      expect(game.player.position, startPosition);
      expect(game.feedbackMessage.value, contains('Wasser'));
    });

    test('begehbares Tile lässt die Bewegung normal zu', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        1,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.grass),
      );

      final startPosition = game.player.position.clone();
      game.player.velocity = Vector2(VoidTraderGame.tileSize, 0);
      game.player.update(1.0);

      expect(game.player.position, isNot(startPosition));
    });

    test('ein platziertes Gebäude blockiert die Bewegung', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        1,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.grass),
      );
      game.inventory.add(Resource.stone, 3);
      final buildPosition = Vector2(1.5 * VoidTraderGame.tileSize, 0.5 * VoidTraderGame.tileSize);
      game.buildAt(buildPosition, BuildingType.wall);

      final startPosition = game.player.position.clone();
      game.player.velocity = Vector2(VoidTraderGame.tileSize, 0);
      game.player.update(1.0);

      expect(game.player.position, startPosition);
      expect(game.feedbackMessage.value, contains('Gebäude'));
    });

    test('an einer blockierten Achse entlanggleiten bleibt möglich', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      // Direkt östlich blockiert (Wasser), südlich weiterhin begehbare
      // Wiese (Startzone) — diagonale Bewegung sollte trotzdem in
      // y-Richtung vorankommen statt komplett zu stoppen.
      game.simulationWorld.setTileAt(
        1,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.water),
      );

      final startPosition = game.player.position.clone();
      game.player.velocity = Vector2(VoidTraderGame.tileSize, VoidTraderGame.tileSize);
      game.player.update(1.0);

      expect(game.player.position.x, startPosition.x);
      expect(game.player.position.y, isNot(startPosition.y));
    });
  });

  group('VoidTraderGame z-Achsen-Wechsel über Rampen (Roadmap MOV-03)', () {
    test('Betreten einer Rampe wechselt von Oberfläche zu Hügeln', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        1,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.slope),
      );

      expect(game.currentZLevel.value, vt_world.ZLevel.surface);

      game.player.position = Vector2(1.5 * VoidTraderGame.tileSize, 0.5 * VoidTraderGame.tileSize);
      game.update(0.01);

      expect(game.currentZLevel.value, vt_world.ZLevel.hills);
      expect(game.feedbackMessage.value, contains('Hügel'));
    });

    test('hinunter geht es erst, wenn das Gelände wieder tief liegt', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final world = game.simulationWorld;
      // Ein tief gelegenes, begehbares Feld in der Nähe suchen.
      ({int x, int y})? low;
      for (var x = 3; x < 60 && low == null; x++) {
        if (world.heightAt(x, 0) < vt_world.World.hillsLeaveHeight && world.canEnter(x, 0, vt_world.ZLevel.surface)) low = (x: x, y: 0);
      }
      expect(low, isNotNull);
      for (final z in [vt_world.ZLevel.surface, vt_world.ZLevel.hills]) {
        world.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.slope));
      }

      void stepTo(int x) {
        game.player.position = Vector2((x + 0.5) * VoidTraderGame.tileSize, 0.5 * VoidTraderGame.tileSize);
        game.update(0.01);
      }

      stepTo(1);
      expect(game.currentZLevel.value, vt_world.ZLevel.hills);
      // Zurück aufs Rampenfeld: bleibt oben.
      stepTo(low!.x);
      expect(game.currentZLevel.value, vt_world.ZLevel.surface);
      expect(game.feedbackMessage.value, contains('Oberfläche'));
      stepTo(1);
      expect(game.currentZLevel.value, vt_world.ZLevel.hills);
      stepTo(2);
      stepTo(1);
      expect(game.currentZLevel.value, vt_world.ZLevel.hills, reason: 'Rampenfeld von oben betreten');
    });

    test('über ein breites Rampenband wechselt die Ebene nur einmal (Kays Feedback 01.12.2026)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final world = game.simulationWorld;
      const surface = vt_world.ZLevel.surface;
      // Eine Zeile suchen: Wiese vor dem Hang, mindestens drei Rampenfelder, dahinter Hochland.
      ({int y, int from, int to})? band;
      for (var y = -290; y < 290 && band == null; y += 2) {
        for (var x = -400; x < 400 && band == null; x++) {
          if (world.tileAt(x, y, surface).type != vt_world.TileType.slope || world.heightAt(x - 1, y) >= 0.78) continue;
          var end = x;
          while (world.tileAt(end + 1, y, surface).type == vt_world.TileType.slope) {
            end++;
          }
          if (end - x >= 2 && world.heightAt(end + 1, y) >= 0.78 && world.heightAt(end + 2, y) >= 0.78) band = (y: y, from: x, to: end);
        }
      }
      expect(band, isNotNull);
      final changes = <int>[];
      game.currentZLevel.addListener(() => changes.add(game.currentZLevel.value));

      void walk(int from, int to) {
        final step = to > from ? 1 : -1;
        for (var x = from; x != to + step; x += step) {
          game.player.position = Vector2((x + 0.5) * VoidTraderGame.tileSize, (band!.y + 0.5) * VoidTraderGame.tileSize);
          game.update(0.01);
        }
      }

      // Hinauf: vom tiefen Feld über das Band bis auf den Fels.
      walk(band!.from - 1, band.to + 2);
      expect(changes, [vt_world.ZLevel.hills]);
      // Hinunter: zurück übers Band bis ins Tiefland.
      var low = band.from - 1;
      while (world.heightAt(low, band.y) >= vt_world.World.hillsLeaveHeight || !world.canEnter(low, band.y, surface)) {
        low--;
      }
      walk(band.to + 2, low);
      expect(changes, [vt_world.ZLevel.hills, surface]);
    });

    test('Stehenbleiben auf einer Rampe löst keinen wiederholten Wechsel aus', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        1,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.slope),
      );

      game.player.position = Vector2(1.5 * VoidTraderGame.tileSize, 0.5 * VoidTraderGame.tileSize);
      game.update(0.01);
      expect(game.currentZLevel.value, vt_world.ZLevel.hills);

      game.update(0.01);
      game.update(0.01);
      expect(game.currentZLevel.value, vt_world.ZLevel.hills);
    });
  });

  group('VoidTraderGame.zLevelLabel', () {
    test('liefert deutsche Bezeichnungen je Ebene', () {
      expect(VoidTraderGame.zLevelLabel(vt_world.ZLevel.surface), 'Oberfläche');
      expect(VoidTraderGame.zLevelLabel(vt_world.ZLevel.hills), 'Hügel');
      expect(VoidTraderGame.zLevelLabel(vt_world.ZLevel.mountains), 'Berge');
      expect(VoidTraderGame.zLevelLabel(vt_world.ZLevel.cellar), 'Keller');
    });
  });

  group('VoidTraderGame Fog of War (Roadmap FOW-04)', () {
    test('onLoad() berechnet das Sichtfeld sofort, kein leerer erster Frame', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final tile = (
        x: (game.player.position.x / VoidTraderGame.tileSize).floor(),
        y: (game.player.position.y / VoidTraderGame.tileSize).floor(),
      );
      expect(game.explorationTracker.stateAt(tile.x, tile.y), vt_world.VisibilityState.visible);
    });

    test('update() aktualisiert das Sichtfeld periodisch, wenn sich der Spieler bewegt', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      game.player.position = Vector2(20 * VoidTraderGame.tileSize, 20 * VoidTraderGame.tileSize);
      // Über den Visibility-Tick-Intervall hinaus simulieren.
      game.update(0.2);

      expect(game.explorationTracker.stateAt(20, 20), vt_world.VisibilityState.visible);
    });

    test('einmal entdeckte Tiles bleiben seenButNotVisible, wenn der Spieler weiterzieht', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.update(0.2);

      final startTile = (
        x: (game.player.position.x / VoidTraderGame.tileSize).floor(),
        y: (game.player.position.y / VoidTraderGame.tileSize).floor(),
      );

      game.player.position = Vector2(40 * VoidTraderGame.tileSize, 40 * VoidTraderGame.tileSize);
      game.update(0.2);

      expect(
        game.explorationTracker.stateAt(startTile.x, startTile.y),
        vt_world.VisibilityState.seenButNotVisible,
      );
    });

    test(
      'Sichtbarkeit ist je z-Ebene getrennt (Kays Feedback 2026-09-27): '
      'auf der Oberfläche entdeckte Koordinaten sind in einer Höhle weiter unseen',
      () async {
        final game = await loadedGameAtOrigin(seed: 1);
        // Oberfläche entdecken.
        game.update(0.2);
        final tile = (
          x: (game.player.position.x / VoidTraderGame.tileSize).floor(),
          y: (game.player.position.y / VoidTraderGame.tileSize).floor(),
        );
        expect(
          game.explorationTracker.stateAt(tile.x, tile.y, z: vt_world.ZLevel.surface),
          vt_world.VisibilityState.visible,
        );

        // Dieselbe (x,y)-Koordinate in den Höhlen wurde nie besucht.
        expect(
          game.explorationTracker.stateAt(tile.x, tile.y, z: vt_world.ZLevel.caves),
          vt_world.VisibilityState.unseen,
        );

        // Jetzt tatsächlich in die Höhlen wechseln und dort dieselbe Stelle
        // entdecken — darf die Oberflächen-Sicht nicht rückwirkend ändern.
        game.currentZLevel.value = vt_world.ZLevel.caves;
        game.update(0.2);

        expect(
          game.explorationTracker.stateAt(tile.x, tile.y, z: vt_world.ZLevel.caves),
          vt_world.VisibilityState.visible,
        );
        expect(
          game.explorationTracker.stateAt(tile.x, tile.y, z: vt_world.ZLevel.surface),
          vt_world.VisibilityState.seenButNotVisible,
        );
      },
    );
  });
}
