import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Bilanz-Simulation abwesender Kolonien (Roadmap Kolonie 19.12.2026,
/// Etappe 4): Wechseln darf weder Vor- noch Nachteile bringen.
void main() {
  const z = vt_world.ZLevel.surface;

  /// Kolonie mit Schmelzofen im Dauerbetrieb, Drohnenhub mit zwei
  /// Bergbau-Drohnen, Generator und Vorräten.
  Future<(VoidTraderGame, ColonyRecord)> industrialColony() async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!;
    record
      ..adminName = 'Test'
      ..population[SettlerRole.miner] = 2;
    final world = game.simulationWorld;
    void own(BuildingType type, int x, int y) {
      expect(world.placeBuildingAt(x, y, z, type), isTrue, reason: '${type.name} bei ($x, $y)');
      game.site.ownedBuildings.add((x: x, y: y, z: z));
      game.registerBuilding(type, x, y, z);
    }

    own(BuildingType.smelter, 6, 4);
    own(BuildingType.droneHub, -7, 4);
    // Ein zweites Lager mit den Vorräten, damit Platz für Barren und
    // Ausbeute bleibt (ein Lager fasst 150).
    own(BuildingType.storage, 9, 6);
    game.site.ensureProductionLayer(z).autoProduction[(x: 6, y: 4)] = 'ingot';
    game.storages[(x: 9, y: 6, z: z)]!.items
      ..add(Resource.coal, 30)
      ..add(Resource.ore, 30)
      ..add(Resource.wood, 20);
    for (var i = 0; i < 2; i++) {
      game.drones.add(Drone(id: 100 + i, hub: (x: -7, y: 4, z: z), homeX: -6, homeY: 5));
    }
    game.update(0.5);
    return (game, record);
  }

  Map<Resource, int> totals(VoidTraderGame game, ColonyRecord record) {
    final settlement = game.settlements[record.bodyId]!;
    final sums = <Resource, int>{};
    for (final storage in settlement.storages.values) {
      for (final resource in Resource.values) {
        sums[resource] = (sums[resource] ?? 0) + storage.items.count(resource);
      }
    }
    return sums;
  }

  void run(VoidTraderGame game, double seconds) {
    for (var t = 0.0; t < seconds; t += 0.5) {
      game.update(0.5);
    }
  }

  test('abwesende Kolonien ticken nicht mit, sondern sammeln Zeit', () async {
    final (game, record) = await industrialColony();
    final job = game.site.productionLayers[z]!.jobs[(x: 6, y: 4)];
    expect(job, isNotNull);
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    expect(game.takeOffFromExpedition(), isTrue);
    final remaining = job!.remaining;
    run(game, 10);
    expect(job.remaining, remaining, reason: 'abwesend läuft nichts');
    expect(record.pendingSeconds, closeTo(10, 0.6));
    // Beim Landen wird nachgerechnet.
    expect(game.landOnPlanet(game.space.system.body(record.bodyId)!), isTrue);
    expect(record.pendingSeconds, 0);
    expect(job.remaining, lessThan(remaining));
  });

  test('Vergleich: ein Tag voll simuliert und ein Tag nachgerechnet liegen nah beieinander', () async {
    final (present, presentRecord) = await industrialColony();
    final (absent, absentRecord) = await industrialColony();
    absent.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    expect(absent.takeOffFromExpedition(), isTrue);
    final day = present.dayNightCycle.dayLengthSeconds;
    run(present, day);
    run(absent, day);
    // Den Rest nach dem Tageswechsel ebenfalls nachrechnen.
    absent.landOnPlanet(absent.space.system.body(absentRecord.bodyId)!);

    final full = totals(present, presentRecord);
    final balanced = totals(absent, absentRecord);
    final batch = recipeById('ingot').outputAmount;
    final start = ColonyBalance.starterSupplies;
    expect(full[Resource.ingot]!, greaterThan(start[Resource.ingot]! + batch), reason: 'der Ofen hat gearbeitet: $full');
    final deliveries = present.research.stat(StatId.droneDeliveries);
    expect(deliveries, greaterThan(5), reason: 'die Drohnen haben geliefert');
    expect(absent.research.stat(StatId.droneDeliveries), closeTo(deliveries, deliveries * 0.15 + 2));
    expect((balanced[Resource.ingot]! - full[Resource.ingot]!).abs(), lessThanOrEqualTo(2 * batch), reason: 'Barren $full / $balanced');
    expect((balanced[Resource.coal]! - full[Resource.coal]!).abs(), lessThanOrEqualTo(3), reason: 'Kohle');
    final minedFull = full[Resource.stone]! + full[Resource.ore]!;
    final minedBalanced = balanced[Resource.stone]! + balanced[Resource.ore]!;
    expect(minedBalanced, closeTo(minedFull, minedFull * 0.15 + 4), reason: 'Stein und Erz (Drohnen, Bergbau)');
    expect(absentRecord.lastNeeds, presentRecord.lastNeeds);
    expect(absentRecord.satisfaction, presentRecord.satisfaction);
    expect(absentRecord.totalPopulation, presentRecord.totalPopulation);
  });

  test('Strom wird beim Nachrechnen gemessen: ohne Brennstoff fehlt er auch abwesend', () async {
    final (game, record) = await foundedColony().then((r) => (r.$1, r.$1.colonies[r.$2.id]!));
    record.population[SettlerRole.farmer] = 2;
    final central = game.storages.values.firstWhere((s) => s.central).items;
    central
      ..remove(Resource.coal, central.count(Resource.coal))
      ..remove(Resource.wood, central.count(Resource.wood));
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    run(game, game.dayNightCycle.dayLengthSeconds);
    expect(record.lastNeeds[ColonyNeed.power], isFalse);
  });

  test('Schlafen zählt auch für abwesende Kolonien nicht als Arbeitszeit', () async {
    final (game, record) = await industrialColony();
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    run(game, 5);
    final pending = record.pendingSeconds;
    game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds / 2);
    expect(record.pendingSeconds, pending);
  });

  test('Spielstand: noch nicht nachgerechnete Zeit bleibt erhalten', () async {
    final (game, record) = await industrialColony();
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    run(game, 30);
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    expect(restored.colonies[record.bodyId]!.pendingSeconds, closeTo(record.pendingSeconds, 0.01));
  });
}
