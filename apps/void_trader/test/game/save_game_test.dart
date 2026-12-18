import 'dart:convert';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/app/void_trader_app.dart';
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

class MemorySaveStore implements SaveStore {
  String? data;

  MemorySaveStore([this.data]);

  @override
  Future<void> clear() async => data = null;

  @override
  Future<String?> load() async => data;

  @override
  Future<void> save(String value) async => data = value;
}

void main() {
  const z = vt_world.ZLevel.surface;

  group('SaveGame', () {
    const oven = (x: 8, y: 4);
    const below = vt_world.ZLevel.caves;
    for (final ambiguous in [false, true]) {
      test(
        'Alte Produktionsdaten ohne Ebene: ${ambiguous ? 'Oberfläche hat Vorrang' : 'einzige passende Station'}',
        () async {
          final game = VoidTraderGame(seed: 1);
          await game.onLoad();
          final old = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
          old['version'] = 3;
          old['buildings'] = [
            [oven.x, oven.y, below, 'smelter'],
            [oven.x, oven.y, z, ambiguous ? 'smelter' : 'charcoalKiln'],
          ];
          old['jobs'] = [
            [oven.x, oven.y, 'ingot', 3],
          ];
          old['autoProduction'] = [
            [oven.x, oven.y, 'ingot'],
          ];
          final loaded = VoidTraderGame(seed: 1);
          await loaded.onLoad();
          SaveGame.restore(loaded, old);
          loaded.currentZLevel.value = ambiguous ? z : below;
          expect(loaded.productionJobs[oven]?.remaining, 3);
          expect(loaded.autoProduction[oven], 'ingot');
          loaded.currentZLevel.value = ambiguous ? below : z;
          expect(loaded.productionJobs[oven], isNull);
          expect(loaded.autoProduction[oven], isNull);
        },
      );
    }

    test('Gleiche XY: zwei Aufträge und Dauerbetrieb bleiben beim Laden getrennt', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      for (final level in [z, below]) {
        game.currentZLevel.value = level;
        game.productionJobs[oven] = ProductionJob(recipeById('ingot'))
          ..remaining = level == z ? 0 : 7
          ..awaitingPickup = level == z;
      }
      game.toggleAutoProduction(oven, 'ingot');
      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
      expect(json['jobs'], hasLength(2));
      final loaded = VoidTraderGame(seed: 1);
      await loaded.onLoad();
      SaveGame.restore(loaded, json);
      loaded.currentZLevel.value = z;
      expect(loaded.productionJobs[oven]?.awaitingPickup, isTrue);
      expect(loaded.autoProduction[oven], isNull);
      loaded.currentZLevel.value = below;
      expect(loaded.autoProduction[oven], 'ingot');
      expect(loaded.productionJobs[oven]?.remaining, 7);
      expect(loaded.productionJobs[oven]?.awaitingPickup, isFalse);
    });

    test('Spielstand übersteht Speichern und Laden in ein frisches Spiel', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      game.inventory.add(Resource.wood, 7);
      game.inventory.add(Resource.sample, 2);
      game.research.record(StatId.woodGathered, 5);
      game.research.points = 9;
      game.stamina.set(42);
      game.simulationWorld.setTileAt(6, 5, z, const vt_world.Tile(vt_world.TileType.farmland));
      game.crops[(x: 6, y: 5, z: z)] = Crop(nightsGrown: 1);
      game.simulationWorld.placeBuildingAt(8, 4, z, BuildingType.smelter);
      game.ownedBuildings.add((x: 8, y: 4, z: z));
      game.inventory.add(Resource.wood, 3);
      game.quests.turnIn('mara', game.currentDay, game.inventory);
      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds * 1.3);
      game.update(0.016);
      game.productionJobs[(x: 8, y: 4)] = ProductionJob(recipeById('ingot'))..remaining = 3;
      game.player.position = Vector2(100, 120);
      game.explorationTracker.reveal([(x: 40, y: 40)]);
      game.shipAssembled = true;

      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;

      final loaded = VoidTraderGame(seed: 1);
      await loaded.onLoad();
      SaveGame.restore(loaded, json);

      expect(loaded.inventory.snapshot, game.inventory.snapshot);
      expect(loaded.research.points, 9);
      expect(loaded.research.stat(StatId.woodGathered), 5);
      expect(loaded.stamina.value, game.stamina.value);
      expect(loaded.simulationWorld.tileAt(6, 5, z).type, vt_world.TileType.farmland);
      expect(loaded.crops[(x: 6, y: 5, z: z)]!.nightsGrown, game.crops[(x: 6, y: 5, z: z)]!.nightsGrown);
      expect(loaded.simulationWorld.buildingAt(9, 5, z), BuildingType.smelter);
      expect(loaded.ownedBuildings, contains((x: 8, y: 4, z: z)));
      expect(loaded.productionJobs[(x: 8, y: 4)]!.remaining, closeTo(3, 0.01));
      expect(loaded.quests.completedCount, 1);
      expect(loaded.currentDay, game.currentDay);
      expect(loaded.dayNightCycle.timeOfDay, closeTo(game.dayNightCycle.timeOfDay, 0.001));
      expect(loaded.player.position, Vector2(100, 120));
      expect(loaded.explorationTracker.stateAt(40, 40), isNot(vt_world.VisibilityState.unseen));
      expect(loaded.shipAssembled, isTrue);
    });

    test('Lager, Drohnen, Dauerbetrieb und Laborstufe überstehen Speichern und Laden', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      game.research.unlockAll();
      game.research.labLevel = 2;
      final villageStorage = vt_world.villageBuildings.firstWhere((b) => b.type == BuildingType.storage);
      game.storages[(x: villageStorage.x, y: villageStorage.y, z: z)]!.items.add(Resource.ore, 12);
      game.inventory
        ..add(Resource.stone, 20)
        ..add(Resource.ingot, 10)
        ..add(Resource.component, 10)
        ..add(Resource.circuit, 5);
      expect(game.buildAt(Vector2(8.5, 5.5) * VoidTraderGame.tileSize, BuildingType.droneHub), isTrue);
      expect(game.buildDroneAt((x: 8, y: 5, z: z)), isTrue);
      game.drones.single
        ..assignJob(DroneJob.farm)
        ..cargo.add(Resource.food, 2);
      game.simulationWorld.placeBuildingAt(-8, 8, z, BuildingType.smelter);
      game.toggleAutoProduction((x: -8, y: 8), 'ingot');
      game.tutorial.deposited = true;

      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
      final loaded = VoidTraderGame(seed: 1);
      await loaded.onLoad();
      SaveGame.restore(loaded, json);

      expect(loaded.research.labLevel, 2);
      expect(loaded.storages[(x: villageStorage.x, y: villageStorage.y, z: z)]!.items.count(Resource.ore), 12);
      expect(loaded.storages[(x: villageStorage.x, y: villageStorage.y, z: z)]!.central, isTrue);
      final drone = loaded.drones.single;
      expect(drone.job, DroneJob.farm);
      expect(drone.cargo.count(Resource.food), 2);
      expect(loaded.autoProduction[(x: -8, y: 8)], 'ingot');
      expect(loaded.tutorial.deposited, isTrue);
      // Neue Drohnen bekommen eine neue Nummer.
      loaded.buildDroneAt((x: 8, y: 5, z: z));
      expect(loaded.drones.last.id, greaterThan(drone.id));
    });

    test('Laden lässt Pflanzen nicht nachwachsen', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      game.simulationWorld.setTileAt(6, 5, z, const vt_world.Tile(vt_world.TileType.farmland));
      game.crops[(x: 6, y: 5, z: z)] = Crop();
      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds * 3);
      game.update(0.016);
      game.crops[(x: 6, y: 5, z: z)] = Crop();
      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;

      final loaded = VoidTraderGame(seed: 1);
      await loaded.onLoad();
      SaveGame.restore(loaded, json);
      loaded.update(0.016);

      expect(loaded.crops[(x: 6, y: 5, z: z)]!.nightsGrown, 0);
    });

    test('Schlafen löst eine Sicherung aus', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      var saves = 0;
      game.onAutosave = () => saves++;
      final door = vt_world.villageSpots[vt_world.VillageSpot.playerHomeDoor]!;
      game.player.position = Vector2((door.x + 0.5) * 32, (door.y + 0.5) * 32);

      game.sleep();

      expect(saves, 1);
    });
  });

  group('Startdialog', () {
    testWidgets('mit Spielstand fragt die App nach Weiterspielen oder Neustart', (tester) async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      final store = MemorySaveStore(jsonEncode(SaveGame.capture(game)));

      await tester.pumpWidget(VoidTraderApp(store: store));
      await tester.pump();
      await tester.pump();

      expect(find.text('Weiterspielen'), findsOneWidget);
      await tester.tap(find.text('Neues Spiel'));
      await tester.pump();
      expect(store.data, isNull);
      expect(find.text('Weiterspielen'), findsNothing);
    });

    testWidgets('ohne Spielstand startet das Spiel direkt', (tester) async {
      await tester.pumpWidget(VoidTraderApp(store: MemorySaveStore()));
      await tester.pump();
      expect(find.text('Weiterspielen'), findsNothing);
      expect(find.byType(MaterialApp), findsOneWidget);
    });

    testWidgets('Startdialog bietet einen Spielstand der Version 3 zum Weiterspielen an', (tester) async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      final old = SaveGame.capture(game)
        ..['version'] = 3
        ..['jobs'] = [
          [8, 4, 'ingot', 3, false],
        ]
        ..['autoProduction'] = [
          [8, 4, 'ingot'],
        ];
      final encoded = jsonEncode(old);
      final store = MemorySaveStore(encoded);
      await tester.pumpWidget(VoidTraderApp(store: store));
      await tester.pump();
      await tester.pump();
      final resume = find.widgetWithText(FilledButton, 'Weiterspielen');
      expect(resume, findsOneWidget);
      expect(tester.widget<FilledButton>(resume).onPressed, isNotNull);
      expect(store.data, encoded);
    });
  });
}
