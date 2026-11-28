import 'dart:convert';

import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

void main() {
  const z = vt_world.ZLevel.surface;
  Vector2 tile(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  Future<VoidTraderGame> freshGame() async {
    final game = VoidTraderGame(seed: 1);
    await game.onLoad();
    return game;
  }

  String stepTitle(VoidTraderGame game) => game.tutorial.currentStep?.title ?? '(fertig)';

  void tick(VoidTraderGame game) => game.update(0.016);

  group('Tutorial', () {
    test('startet mit dem ersten Schritt und rückt durch Laufen weiter', () async {
      final game = await freshGame();
      expect(game.tutorial.stepIndex, 0);
      expect(game.tutorial.currentStep, isNotNull);

      final spawn = vt_world.villageSpots[vt_world.VillageSpot.playerSpawn]!;
      game.player.position = tile(spawn.x + 3, spawn.y);
      tick(game);

      expect(stepTitle(game), contains('Mara'));
      expect(game.tutorialTargetPosition, isNotNull);
    });

    test('lässt sich mit echten Spielaktionen komplett durchspielen', () async {
      final game = await freshGame();
      final mara = game.npcComponents.firstWhere((c) => c.villager!.id == 'mara');

      // 1: laufen
      game.player.position = tile(0, 7);
      tick(game);
      // 2: Mara ansprechen
      game.talkTo(mara);
      tick(game);
      expect(stepTitle(game), 'Holz fällen');
      // 3: drei Bäume fällen
      for (var i = 0; i < 3; i++) {
        game.simulationWorld.setTileAt(1, 7, z, const vt_world.Tile(vt_world.TileType.forest));
        expect(game.digAt(tile(1, 7)), isTrue);
      }
      tick(game);
      expect(stepTitle(game), 'Auftrag abgeben');
      // 4: abgeben
      game.talkTo(mara);
      tick(game);
      expect(stepTitle(game), 'Forschen am Terminal');
      // 5: Probe analysieren
      final terminalSpot = vt_world.villageSpots[vt_world.VillageSpot.terminal]!;
      game.player.position = tile(terminalSpot.x, terminalSpot.y);
      expect(game.analyzeSamples(), greaterThan(0));
      tick(game);
      // 6: Tech-Tree öffnen
      expect(stepTitle(game), 'Der Tech-Tree');
      game.player.onAction?.call(LogicalKeyboardKey.keyK, game.player.position);
      tick(game);
      game.showTechTree.value = false;
      // 7: Werkbank erforschen (zwei weitere Bäume für den Meilenstein)
      expect(stepTitle(game), 'Die Werkbank erforschen');
      for (var i = 0; i < 2; i++) {
        game.simulationWorld.setTileAt(terminalSpot.x + 1, terminalSpot.y, z, const vt_world.Tile(vt_world.TileType.forest));
        game.digAt(tile(terminalSpot.x + 1, terminalSpot.y));
      }
      game.analyzeSamples();
      expect(game.researchTech(TechId.workbench), isTrue, reason: game.feedbackMessage.value);
      tick(game);
      // 8: Material — Stein und Erz abbauen
      expect(stepTitle(game), 'Stein und Erz');
      for (final type in [vt_world.TileType.stone, vt_world.TileType.stone, vt_world.TileType.ore]) {
        game.stamina.refill();
        game.simulationWorld.setTileAt(6, 4, z, vt_world.Tile(type));
        game.digAt(tile(6, 4));
      }
      tick(game);
      // 9: Werkbank bauen
      expect(stepTitle(game), 'Die erste Werkbank');
      expect(game.buildAt(tile(6, 4), BuildingType.workbench), isTrue, reason: game.feedbackMessage.value);
      tick(game);
      // 10: Bauteil herstellen
      expect(stepTitle(game), 'Herstellen');
      game.inventory.add(Resource.stone, 2);
      game.inventory.add(Resource.ore, 1);
      game.inventory.add(Resource.wood, 1);
      game.player.position = tile(5, 4);
      expect(game.craftAt(tile(6, 4)), isTrue, reason: game.feedbackMessage.value);
      tick(game);
      // 11: einlagern
      expect(stepTitle(game), 'Rucksack und Lager');
      final storage = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.storage);
      expect(game.depositToStorage((x: storage.x, y: storage.y, z: z)), greaterThan(0));
      tick(game);
      // 12: pflanzen
      expect(stepTitle(game), 'Felder bestellen');
      game.tendFarmlandAt(tile(-7, 0));
      tick(game);
      // 13: schlafen
      expect(stepTitle(game), 'Schlafen');
      final door = vt_world.villageSpots[vt_world.VillageSpot.playerHomeDoor]!;
      game.player.position = tile(door.x, door.y);
      expect(game.sleep(), isTrue);
      tick(game);
      // 14: Abschluss mit „Weiter“
      expect(stepTitle(game), 'Wie es weitergeht');
      game.confirmTutorialStep();
      expect(game.tutorial.isFinished, isTrue);
      expect(game.tutorialTargetPosition, isNull);
    });

    test('Aufgabenschritte lassen sich nicht einfach wegklicken', () async {
      final game = await freshGame();
      game.confirmTutorialStep();
      expect(game.tutorial.stepIndex, 0);
    });

    test('Überspringen beendet, H startet neu, H blendet aus', () async {
      final game = await freshGame();
      game.skipTutorial();
      expect(game.tutorial.currentStep, isNull);

      game.player.onAction?.call(LogicalKeyboardKey.keyH, game.player.position);
      expect(game.tutorial.isActive, isTrue);
      expect(game.tutorial.stepIndex, 0);

      game.player.onAction?.call(LogicalKeyboardKey.keyH, game.player.position);
      expect(game.tutorial.hidden, isTrue);
      expect(game.tutorialTargetPosition, isNull);
    });

    test('wer schon weiter ist, überspringt erledigte Schritte', () async {
      final game = await freshGame();
      game.player.position = tile(0, 7);
      game.tutorial.talkedTo.add('mara');
      game.inventory.add(Resource.wood, 3);
      game.quests.turnIn('mara', game.currentDay, game.inventory);
      tick(game);
      expect(stepTitle(game), 'Forschen am Terminal');
    });

    test('Fortschritt übersteht den Spielstand', () async {
      final game = await freshGame();
      game.tutorial
        ..stepIndex = 5
        ..analyzed = true
        ..talkedTo.add('mara');
      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;

      final loaded = await freshGame();
      SaveGame.restore(loaded, json);

      expect(loaded.tutorial.stepIndex, 5);
      expect(loaded.tutorial.analyzed, isTrue);
      expect(loaded.tutorial.talkedTo, contains('mara'));
    });
  });
}
