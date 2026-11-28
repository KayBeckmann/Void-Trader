import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Konzept-Neustart 28.11.2026: Tech-Tree, Forschung, Aufträge, Tage mit
/// Ausdauer und Produktionsketten bis zum eigenen Schiff.
void main() {
  const z = vt_world.ZLevel.surface;

  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  /// Spiel mit Dorf, aber ohne Forschung (so wie ein neuer Spielstand).
  Future<VoidTraderGame> freshGame() async {
    final game = VoidTraderGame(seed: 1);
    await game.onLoad();
    return game;
  }

  /// Stellt den Spieler auf eine Kachel neben ein Dorfgebäude.
  void standAt(VoidTraderGame game, vt_world.VillageSpot spot) {
    final tile = vt_world.villageSpots[spot]!;
    game.player.position = tileCenter(tile.x, tile.y);
  }

  group('Labor ausbauen (Feedback 28.11.2026)', () {
    test('braucht Strom und Material, danach sind Techs aus Akt 2 erforschbar', () async {
      final game = await freshGame();
      standAt(game, vt_world.VillageSpot.terminal);
      final terminal = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.terminal);
      for (final stat in StatId.values) {
        game.research.record(stat, 99);
      }
      game.research.points = 99;
      for (final id in [TechId.workbench, TechId.stonework, TechId.smelting]) {
        expect(game.researchTech(id), isTrue, reason: game.feedbackMessage.value);
      }
      expect(game.researchTech(TechId.metalwork), isFalse);
      expect(game.feedbackMessage.value, contains('Labor'));

      expect(game.upgradeLab(), isFalse);
      expect(game.feedbackMessage.value, contains('Strom'));

      game.simulationWorld.placeBuildingAt(terminal.x - 3, terminal.y, z, BuildingType.generator);
      expect(game.upgradeLab(), isFalse);
      expect(game.feedbackMessage.value, contains('fehlt'));

      // Material liegt im Dorflager, das in Reichweite des Terminals steht.
      final storage = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.storage);
      final items = game.storages[(x: storage.x, y: storage.y, z: z)]!.items;
      labStageFor(2).upgradeCost.forEach(items.add);
      expect(game.upgradeLab(), isTrue, reason: game.feedbackMessage.value);
      expect(game.research.labLevel, 2);
      expect(items.bulkUnits, 0);
      expect(game.researchTech(TechId.metalwork), isTrue, reason: game.feedbackMessage.value);
    });
  });

  group('Lager im Spiel', () {
    test('Lagermenü zeigt Inhalt, lagert ein und gibt heraus', () async {
      final game = await freshGame();
      final storage = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.storage);
      final key = (x: storage.x, y: storage.y, z: z);
      game.player.position = tileCenter(storage.x - 1, storage.y);
      game.inventory
        ..add(Resource.stone, 4)
        ..add(Resource.food, 2)
        ..add(Resource.sample, 1);
      expect(game.interactAt(tileCenter(storage.x, storage.y)), isTrue);

      var panel = game.buildingPanel()!;
      expect(panel.title, 'Hauptlager');
      panel.actions.firstWhere((a) => a.label == 'Alles einlagern').run();
      expect(game.storages[key]!.items.count(Resource.stone), 4);
      expect(game.inventory.count(Resource.food), 2, reason: 'Nahrung bleibt zum Essen im Rucksack');
      expect(game.inventory.count(Resource.sample), 1, reason: 'Proben bleiben fürs Terminal im Rucksack');

      panel = game.buildingPanel()!;
      expect(panel.info.join(' '), contains('4 Stein'));
      panel.actions.firstWhere((a) => a.label == 'Nehmen: Stein').run();
      expect(game.inventory.count(Resource.stone), 4);
      expect(game.storages[key]!.items.count(Resource.stone), 0);
    });

    test('voller Rucksack: Abbauen geht nicht mehr, Hinweis aufs Lager', () async {
      final game = await loadedGameAtOrigin();
      game.inventory.add(Resource.stone, backpackCapacity);
      game.simulationWorld.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.stone));

      expect(game.digAt(tileCenter(1, 0)), isFalse);
      expect(game.feedbackMessage.value, contains('Rucksack voll'));
      expect(game.simulationWorld.tileAt(1, 0, z).type, vt_world.TileType.stone);
    });
  });

  group('Tech-Tree im Spiel', () {
    test('ohne Forschung lässt sich keine Werkbank bauen', () async {
      final game = await freshGame();
      game.inventory.add(Resource.stone, 10);
      game.inventory.add(Resource.ore, 10);
      game.inventory.add(Resource.wood, 10);

      expect(game.buildAt(tileCenter(5, 5), BuildingType.workbench), isFalse);
      expect(game.feedbackMessage.value, contains('Werkbank'));
      expect(game.feedbackMessage.value, contains('Forschungsterminal'));
    });

    test('Holz fällen erfüllt den Meilenstein, am Terminal wird geforscht', () async {
      final game = await freshGame();
      for (var i = 0; i < 5; i++) {
        game.simulationWorld.setTileAt(6, 5, z, const vt_world.Tile(vt_world.TileType.forest));
        expect(game.digAt(tileCenter(6, 5)), isTrue);
      }
      expect(game.research.stat(StatId.woodGathered), 5);
      expect(game.feedbackMessage.value, contains('Erkenntnis'));
      expect(game.research.status(TechId.workbench), TechStatus.needsPoints);

      // Weg vom Terminal: keine Forschung.
      game.research.points = 5;
      expect(game.researchTech(TechId.workbench), isFalse);
      expect(game.feedbackMessage.value, contains('Forschungsterminal'));

      standAt(game, vt_world.VillageSpot.terminal);
      expect(game.researchTech(TechId.workbench), isTrue);
      expect(game.research.isBuildingUnlocked(BuildingType.workbench), isTrue);
    });

    test('Proben werden am Terminal zu Forschungspunkten', () async {
      final game = await freshGame();
      game.inventory.add(Resource.sample, 4);

      expect(game.analyzeSamples(), 0);
      standAt(game, vt_world.VillageSpot.terminal);
      expect(game.analyzeSamples(), 4);
      expect(game.research.points, 4);
      expect(game.inventory.count(Resource.sample), 0);
    });

    test('Abbau unter Tage liefert über viele Versuche Proben', () async {
      final game = await loadedGameAtOrigin();
      game.currentZLevel.value = vt_world.ZLevel.caves;
      for (var i = 0; i < 40; i++) {
        game.stamina.refill();
        game.simulationWorld.setTileAt(1, 0, vt_world.ZLevel.caves, const vt_world.Tile(vt_world.TileType.ore));
        game.digAt(tileCenter(1, 0));
      }
      expect(game.inventory.count(Resource.sample), greaterThan(5));
    });
  });

  group('Ausdauer und Tage', () {
    test('Abbauen kostet Ausdauer, erschöpft geht nichts mehr', () async {
      final game = await loadedGameAtOrigin();
      game.research = ResearchState();
      game.stamina.set(VoidTraderDailyLife.mineCost - 1);
      game.simulationWorld.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.stone));

      expect(game.digAt(tileCenter(1, 0)), isFalse);
      expect(game.feedbackMessage.value, contains('erschöpft'));
      expect(game.simulationWorld.tileAt(1, 0, z).type, vt_world.TileType.stone);
    });

    test('gehärtete Werkzeuge halbieren die Kosten', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.stone));
      game.digAt(tileCenter(1, 0));
      expect(game.stamina.value, Stamina.max - VoidTraderDailyLife.mineCost / 2);
    });

    test('Essen gibt Ausdauer zurück', () async {
      final game = await loadedGameAtOrigin();
      game.stamina.set(10);
      game.inventory.add(Resource.food, 1);
      expect(game.eat(), isTrue);
      expect(game.stamina.value, 10 + VoidTraderDailyLife.mealStamina);
      expect(game.inventory.count(Resource.food), 0);
    });

    test('Schlafen in der Hütte: neuer Tag um 6 Uhr, Ausdauer voll, Pflanzen wachsen', () async {
      final game = await freshGame();
      game.stamina.set(5);
      game.simulationWorld.setTileAt(2, 5, z, const vt_world.Tile(vt_world.TileType.farmland));
      game.tendFarmlandAt(tileCenter(2, 5));

      expect(game.sleep(), isFalse, reason: 'nicht an der Hütte');

      standAt(game, vt_world.VillageSpot.playerHomeDoor);
      expect(game.sleep(), isTrue);
      expect(game.currentDay, 2);
      expect(game.dayNightCycle.timeOfDay * 24, closeTo(6, 0.01));
      expect(game.stamina.value, Stamina.max);
      expect(game.crops.values.single.nightsGrown, 1);
      expect(game.research.stat(StatId.daysPassed), 1);
    });

    test('wer um 2 Uhr noch wach ist, bricht zusammen', () async {
      final game = await loadedGameAtOrigin();
      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds * (20.5 / 24));
      game.update(0.016);

      expect(game.dayNightCycle.timeOfDay * 24, closeTo(6, 0.01));
      expect(game.stamina.value, VoidTraderDailyLife.passOutStamina);
      expect(game.feedbackMessage.value, contains('zusammengebrochen'));
    });
  });

  group('Aufträge', () {
    test('Gespräch nennt den Auftrag, Abgabe zahlt aus und zählt für Meilensteine', () async {
      final game = await freshGame();
      final mara = game.npcComponents.firstWhere((c) => c.villager!.id == 'mara');

      game.talkTo(mara);
      expect(game.dialog.value!.text, contains('Holz'));
      expect(game.quests.completedCount, 0);

      game.inventory.add(Resource.wood, 3);
      game.talkTo(mara);
      expect(game.quests.completedCount, 1);
      expect(game.inventory.count(Resource.credits), 15);
      expect(game.research.stat(StatId.questsCompleted), 1);
      expect(game.dialog.value!.hint, contains('Belohnung'));
    });

    test('Forschungspunkte als Auftragsbelohnung', () async {
      final game = await freshGame();
      final ingrid = game.npcComponents.firstWhere((c) => c.villager!.id == 'ingrid');
      game.inventory.add(Resource.sample, 2);

      game.talkTo(ingrid);

      expect(game.research.points, 3);
    });

    test('Klick auf einen Bewohner in Reichweite spricht ihn an', () async {
      final game = await freshGame();
      final lio = game.npcComponents.firstWhere((c) => c.villager!.id == 'lio');
      lio.position = tileCenter(-2, 7);
      game.player.position = tileCenter(-3, 7);

      expect(game.interactAt(tileCenter(-2, 7)), isTrue);
      expect(game.dialog.value!.speaker, contains('Lio'));
    });
  });

  group('Gebäudemenü', () {
    test('Klick auf das Terminal öffnet das Menü mit Forschungsaktionen', () async {
      final game = await freshGame();
      standAt(game, vt_world.VillageSpot.terminal);
      final terminal = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.terminal);

      expect(game.interactAt(tileCenter(terminal.x, terminal.y)), isTrue);
      final panel = game.buildingPanel()!;
      expect(panel.title, 'Forschungsterminal');
      expect(panel.actions.map((a) => a.label), contains('Tech-Tree öffnen'));
    });

    test('zu weit weg öffnet nichts', () async {
      final game = await freshGame();
      final terminal = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.terminal);

      expect(game.interactAt(tileCenter(terminal.x, terminal.y)), isFalse);
      expect(game.openBuilding.value, isNull);
      expect(game.feedbackMessage.value, contains('Zu weit'));
    });

    test('Auftragsbrett listet die offenen Aufträge', () async {
      final game = await freshGame();
      standAt(game, vt_world.VillageSpot.noticeBoard);
      game.interactAt(tileCenter(2, -2));

      final panel = game.buildingPanel()!;
      expect(panel.info.any((line) => line.contains('Feuerholz')), isTrue);
    });
  });

  group('Produktion und Schiff', () {
    test('Schmelzofen braucht Forschung, beschickt sich und liefert nach Laufzeit', () async {
      final game = await loadedGameAtOrigin();
      game.research = ResearchState();
      game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.smelter);
      game.inventory.add(Resource.ore, 1);
      game.inventory.add(Resource.wood, 1);

      expect(game.craftRecipeAt(tileCenter(2, 0), 'ingot'), isFalse);
      expect(game.feedbackMessage.value, contains('Schmelzofen'));

      game.research.unlockAll();
      expect(game.craftRecipeAt(tileCenter(2, 0), 'ingot'), isTrue);
      expect(game.inventory.count(Resource.ore), 0);
      expect(game.productionJobs, hasLength(1));

      for (var i = 0; i < 11; i++) {
        game.update(1.0);
      }
      // Kein Lager in Reichweite: die Barren warten im Ofen aufs Abholen.
      expect(game.research.stat(StatId.ingotsMade), 2);
      expect(game.productionJobs.values.single.awaitingPickup, isTrue);
      expect(game.collectProduction((x: 2, y: 0)), isTrue);
      expect(game.inventory.count(Resource.ingot), 2);
      expect(game.productionJobs, isEmpty);
    });

    test('fertige Ware landet im Lager in Reichweite, Dauerbetrieb nimmt nur aus Lagern', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.smelter);
      game.simulationWorld.placeBuildingAt(5, 0, z, BuildingType.storage);
      game.registerBuilding(BuildingType.storage, 5, 0, z);
      final storage = game.storages[(x: 5, y: 0, z: z)]!;
      storage.items
        ..add(Resource.ore, 2)
        ..add(Resource.wood, 2);
      game.inventory.add(Resource.ore, 10);
      game.toggleAutoProduction((x: 2, y: 0), 'ingot');

      for (var i = 0; i < 25; i++) {
        game.update(1.0);
      }

      expect(storage.items.count(Resource.ingot), 4);
      expect(storage.items.count(Resource.ore), 0);
      expect(game.inventory.count(Resource.ore), 10, reason: 'Dauerbetrieb lässt den Rucksack in Ruhe');
    });

    test('mit Generator läuft die Produktion doppelt so schnell', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.smelter);
      game.simulationWorld.placeBuildingAt(5, 0, z, BuildingType.generator);
      game.inventory.add(Resource.ore, 2);
      game.inventory.add(Resource.wood, 1);
      game.craftRecipeAt(tileCenter(2, 0), 'ingot');

      for (var i = 0; i < 6; i++) {
        game.update(1.0);
      }
      expect(game.productionJobs.values.single.awaitingPickup, isTrue);
    });

    test('Werft ohne Strom stellt nichts her', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.shipyard);
      game.inventory.add(Resource.ingot, 3);
      game.inventory.add(Resource.component, 2);

      expect(game.craftRecipeAt(tileCenter(2, 0), 'hullPlate'), isFalse);
      expect(game.feedbackMessage.value, contains('Strom'));
    });

    test('Schiff montieren, auf eigenem Landepad starten, dann Systemkarte', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.placeBuildingAt(2, 0, z, BuildingType.shipyard);
      game.simulationWorld.placeBuildingAt(6, 0, z, BuildingType.generator);
      shipAssemblyCost.forEach(game.inventory.add);

      expect(game.launchShip(), isFalse);
      expect(game.assembleShip(), isTrue);
      expect(game.shipAssembled, isTrue);

      // Vom Dorf-Landepad aus geht es nicht, nur vom eigenen.
      game.inventory.add(Resource.stone, 8);
      game.inventory.add(Resource.ore, 4);
      game.inventory.add(Resource.component, 2);
      expect(game.buildAt(tileCenter(-6, 4), BuildingType.landingPad), isTrue);
      expect(game.launchShip(), isFalse);

      game.player.position = tileCenter(-7, 5);
      expect(game.parkedShipAnchor, (x: -6, y: 4));
      expect(game.launchShip(), isTrue);
      expect(game.launched, isTrue);
      expect(game.showSystemMap.value, isTrue);
    });
  });
}
