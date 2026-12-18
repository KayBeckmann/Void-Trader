import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Transportschiffe zwischen Außenposten und Heimatwelt (Kays Wunsch
/// 29.11.2026).
void main() {
  const z = vt_world.ZLevel.surface;
  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  /// Heimat: eigenes Landepad (2, 2) mit Lager (6, 2). Außenposten auf
  /// Ferrum: eigenes Landepad (4, 0) mit Lager (8, 0), darin 90 Erz.
  Future<VoidTraderGame> outpostWithPad() async {
    final game = await loadedGameAtOrigin();
    game.enableDeveloperMode();
    expect(game.buildAt(tileCenter(2, 2), BuildingType.landingPad), isTrue);
    expect(game.buildAt(tileCenter(6, 2), BuildingType.storage), isTrue);
    game.shipAssembled = true;
    game.player.position = tileCenter(1, 2);
    expect(game.launchShip(), isTrue);
    game.spaceTutorial.dismissed = true;
    expect(game.landOnPlanet(game.space.system.body('ferrum')!), isTrue);
    for (var y = -2; y <= 5; y++) {
      for (var x = 3; x <= 10; x++) {
        game.simulationWorld.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
      }
    }
    game.player.position = tileCenter(3, 4);
    expect(game.buildAt(tileCenter(4, 0), BuildingType.landingPad), isTrue);
    expect(game.buildAt(tileCenter(8, 0), BuildingType.storage), isTrue);
    game.site.storages[(x: 8, y: 0, z: z)]!.items.add(Resource.ore, 90);
    return game;
  }

  void run(VoidTraderGame game, double seconds) {
    for (var t = 0.0; t < seconds; t += 0.1) {
      game.update(0.1);
    }
  }

  test('die Werft baut Transporter aus Material in Reichweite', () async {
    final game = await loadedGameAtOrigin();
    game.enableDeveloperMode();
    expect(game.buildAt(tileCenter(3, 3), BuildingType.shipyard), isTrue);
    expect(game.buildFreighter((x: 3, y: 3)), isTrue);
    expect(game.freighters, hasLength(1));
    expect(game.freighters.single.state, FreighterState.hangar);
    for (final r in Resource.values) {
      game.inventory.remove(r, game.inventory.count(r));
    }
    expect(game.buildFreighter((x: 3, y: 3)), isFalse);
    expect(game.feedbackMessage.value, contains('fehlt'));
  });

  test('anfordern geht nur am Außenposten mit eigenem Landepad', () async {
    final game = await outpostWithPad();
    expect(game.assignFreighterHere(), isFalse, reason: 'noch kein Transporter');
    game.freighters.add(Freighter(id: 1));
    expect(game.assignFreighterHere(), isTrue);
    expect(game.freighters.single.outpostId, 'ferrum');
    expect(game.assignFreighterHere(), isFalse, reason: 'keiner mehr frei');
  });

  test('Leerlauf beim Beladen gibt kein Bonusbudget beim Entladen', () async {
    final game = await outpostWithPad();
    game.research.unlockAll();
    final f = Freighter(id: 1)
      ..outpostId = 'ferrum'
      ..tripOutpostId = 'ferrum'
      ..state = FreighterState.loading;
    game.freighters.add(f);
    for (var i = 0; i < 10000 && f.state != FreighterState.unloading; i++) {
      game.update(0.1);
    }
    expect(f.state, FreighterState.unloading);
    final before = f.cargo.bulkUnits;
    expect(before, VoidTraderFreight.capacity);
    for (var i = 0; i < 4; i++) {
      game.update(0.1);
    }
    expect(before - f.cargo.bulkUnits, (game.handlingRate * 0.4).floor());
  });

  test('Frachtbrücken verkürzen nicht die Mindeststandzeit am Außenposten', () async {
    final game = await outpostWithPad();
    game.research.unlockAll();
    final freighter = Freighter(id: 1)
      ..outpostId = 'ferrum'
      ..tripOutpostId = 'ferrum'
      ..state = FreighterState.loading;
    game.freighters.add(freighter);
    for (var i = 0; i < 29; i++) {
      game.update(0.1);
    }
    expect(freighter.cargo.bulkUnits, VoidTraderFreight.capacity);
    expect(freighter.state, FreighterState.loading);
    game.update(0.11);
    expect(freighter.state, FreighterState.toBase);
  });

  test('ein Transporter leert das Lager des Außenpostens ins Lager am Heimat-Landepad', () async {
    final game = await outpostWithPad();
    final zone = game.site;
    game.freighters.add(Freighter(id: 1));
    game.assignFreighterHere();
    expect(game.takeOffFromExpedition(), isTrue);

    run(game, 1);
    final freighter = game.freighters.single;
    expect(freighter.state, FreighterState.toOutpost);
    expect(game.flyingFreighters, hasLength(1), reason: 'sichtbar im All');

    run(game, 240);
    final homeStorage = game.home.storages[(x: 6, y: 2, z: z)]!.items;
    expect(homeStorage.count(Resource.ore), 90, reason: 'zwei Fahrten à ${VoidTraderFreight.capacity}');
    expect(zone.storages[(x: 8, y: 0, z: z)]!.items.count(Resource.ore), 0);
    expect(freighter.deliveries, 2);
  });

  test('ohne Landepad zuhause wartet der Transporter mit Hinweis', () async {
    final game = await outpostWithPad();
    game.freighters.add(Freighter(id: 1));
    game.assignFreighterHere();
    game.home.world.removeBuildingAt(2, 2, z);
    game.home.ownedBuildings.remove((x: 2, y: 2, z: z));
    run(game, 120);
    final freighter = game.freighters.single;
    expect(freighter.state, FreighterState.unloading);
    expect(game.freighterStatus(freighter), contains('kein eigenes Landepad'));
    expect(freighter.cargo.count(Resource.ore), greaterThan(0));
  });

  test('abziehen: der Transporter liefert ab und kehrt in die Werft zurück', () async {
    final game = await outpostWithPad();
    game.freighters.add(Freighter(id: 1));
    game.assignFreighterHere();
    run(game, 3);
    expect(game.releaseFreighter(game.freighters.single), isTrue);
    run(game, 120);
    expect(game.freighters.single.state, FreighterState.hangar);
    expect(game.freighters.single.cargo.bulkUnits, 0);
  });

  test('Transporter überstehen Speichern und Laden — auch mitten im Flug', () async {
    final game = await outpostWithPad();
    game.freighters.add(Freighter(id: 1));
    game.assignFreighterHere();
    run(game, 40);
    final before = game.freighters.single;
    final save = SaveGame.capture(game);

    final restored = await loadedGameAtOrigin();
    SaveGame.restore(restored, Map<String, dynamic>.from(save));
    final after = restored.freighters.single;
    expect(after.state, before.state);
    expect(after.outpostId, 'ferrum');
    expect(after.cargo.count(Resource.ore), before.cargo.count(Resource.ore));
    run(restored, 240);
    expect(restored.home.storages[(x: 6, y: 2, z: z)]!.items.count(Resource.ore), 90);
  });
}
