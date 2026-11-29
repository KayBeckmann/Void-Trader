import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Landezonen auf fremden Welten (Weltraum-Roadmap 29.11.2026, Etappe 5)
/// und Außenposten darin (Kays Wunsch 29.11.2026: Drohnenhub auf einem
/// Planeten, Lager, Transporter zur Basis).
void main() {
  const z = vt_world.ZLevel.surface;
  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  Future<VoidTraderGame> gameInSpace() async {
    final game = await loadedGameAtOrigin();
    game.inventory
      ..add(Resource.stone, 8)
      ..add(Resource.ore, 4)
      ..add(Resource.component, 2);
    expect(game.buildAt(tileCenter(2, 2), BuildingType.landingPad), isTrue);
    game.shipAssembled = true;
    game.player.position = tileCenter(1, 2);
    expect(game.launchShip(), isTrue);
    game.spaceTutorial.dismissed = true;
    return game;
  }

  Future<VoidTraderGame> landedOn(String bodyId) async {
    final game = await gameInSpace();
    final body = game.space.system.body(bodyId)!;
    game.space.flight
      ..x = body.x
      ..y = body.y + body.radius + 40;
    expect(game.spaceInteract(), isTrue);
    expect(game.onExpedition, isTrue);
    return game;
  }

  /// Stellt die Figur auf (0, 0) mit Blick nach rechts und legt [type] davor.
  void facing(VoidTraderGame game, vt_world.TileType type) {
    game.expedition!.world.setTileAt(1, 0, z, vt_world.Tile(type));
    game.player
      ..position = tileCenter(0, 0)
      ..facingDirection = Vector2(1, 0);
  }

  test('alle fremden Planeten und Monde haben eine Landezone mit eigenem Biom', () async {
    final game = await gameInSpace();
    final biomes = <String>{};
    for (final body in starterSystem.bodies.where((b) => b.type == CelestialBodyType.planet || b.type == CelestialBodyType.moon)) {
      expect(game.landOnPlanet(body), isTrue, reason: body.id);
      final state = game.expedition!;
      biomes.add(state.biome);
      expect(state.cache, isNotNull, reason: '${body.id} braucht ein Fundstück');
      expect(state.world.buildingAt(ExpeditionState.shipAnchor.x, ExpeditionState.shipAnchor.y, z), BuildingType.landingPad);
      var ore = 0, special = 0;
      for (var y = -ExpeditionState.radius; y <= ExpeditionState.radius; y++) {
        for (var x = -ExpeditionState.radius; x <= ExpeditionState.radius; x++) {
          final type = state.world.tileAt(x, y, z).type;
          if (type == vt_world.TileType.ore) ore++;
          if (type == vt_world.TileType.coal) special++;
          expect(type, isNot(vt_world.TileType.slope), reason: '${body.id} hat nur eine Ebene');
          expect(type, isNot(vt_world.TileType.caveEntrance), reason: body.id);
        }
      }
      expect(ore, greaterThan(5), reason: body.id);
      expect(special, greaterThan(5), reason: body.id);
      expect(game.takeOffFromExpedition(), isTrue);
    }
    expect(biomes, containsAll(['desert', 'ice', 'volcanic', 'rocky']));
  });

  test('Landen und Abheben: Figur am Schiff, zurück im Orbit des Planeten', () async {
    final game = await landedOn('sandor');
    expect(game.expedition!.biome, 'desert');
    expect(game.site.biome, 'desert');
    expect(game.inSpace, isFalse);
    expect(game.player.isActive!(), isFalse, reason: 'nicht im Frame der Landung');
    game.update(0.016);
    expect(game.player.isActive!(), isTrue);
    expect(game.expeditionHint, contains('Abheben'));
    expect(game.primaryAction(), isTrue);
    expect(game.inSpace, isTrue);
    final sandor = game.space.system.body('sandor')!;
    expect(sandor.distanceTo(game.space.flight.x, game.space.flight.y), lessThan(sandor.radius + 120));
  });

  test('zurück auf der Heimatwelt zeigt die Karte wieder das Dorf', () async {
    final game = await landedOn('ferrum');
    expect(game.spriteMap.biome, 'rocky');
    expect(game.takeOffFromExpedition(), isTrue);
    expect(game.landOnHomePlanet(), isTrue);
    expect(game.site.isHome, isTrue);
    expect(game.spriteMap.biome, isNull);
    expect(game.fogOfWar.explorationTracker, same(game.home.explorationTracker));
  });

  test('Abbau je Biom: Erz überall, Kristall auf Eis, Kohle auf Vulkanwelten, Proben möglich', () async {
    final ice = await landedOn('glacis');
    facing(ice, vt_world.TileType.coal);
    expect(ice.expeditionHint, contains('Kristall'));
    expect(ice.expeditionDig(), isTrue);
    expect(ice.inventory.count(Resource.crystal), 1);
    facing(ice, vt_world.TileType.ore);
    ice.expeditionDig();
    expect(ice.inventory.count(Resource.ore), 1);

    final volcano = await landedOn('ignis');
    facing(volcano, vt_world.TileType.coal);
    volcano.expeditionDig();
    expect(volcano.inventory.count(Resource.coal), 1);
    for (var i = 0; i < 30; i++) {
      volcano.stamina.refill();
      facing(volcano, vt_world.TileType.stone);
      volcano.expeditionDig();
    }
    expect(volcano.inventory.count(Resource.sample), greaterThan(0));
  });

  test('der Rucksack begrenzt den Abbau', () async {
    final game = await landedOn('ferrum');
    game.inventory.add(Resource.stone, backpackCapacity);
    facing(game, vt_world.TileType.ore);
    expect(game.expeditionDig(), isFalse);
  });

  test('Grenzen der Zone und das Schiff blockieren', () async {
    final game = await landedOn('ferrum');
    final player = game.player;
    expect(player.canMoveTo!(tileCenter(ExpeditionState.radius + 1, 0)), isFalse);
    const ship = ExpeditionState.shipAnchor;
    expect(player.canMoveTo!(tileCenter(ship.x + 1, ship.y + 1)), isFalse);
    expect(player.canMoveTo!(tileCenter(2, 1)), isTrue);
  });

  test('das Fundstück bringt Proben, Material und ein Modul — einmal', () async {
    final game = await landedOn('mira');
    final cache = game.expedition!.cache!;
    game.player.position = tileCenter(cache.x - 1, cache.y);
    expect(game.expeditionHint, contains('Fundstück'));
    expect(game.primaryAction(), isTrue);
    expect(game.moduleStorage, contains(siteLoot['zone-mira']!.moduleId));
    expect(game.inventory.count(Resource.sample), greaterThanOrEqualTo(2));
    game.primaryAction();
    expect(game.moduleStorage.where((id) => id == siteLoot['zone-mira']!.moduleId), hasLength(1));
  });

  test('L am Schiff lädt den Rucksack in den Frachtraum', () async {
    final game = await landedOn('lyra');
    game.inventory
      ..add(Resource.ore, 5)
      ..add(Resource.sample, 2)
      ..add(Resource.credits, 10);
    expect(game.loadBackpackIntoShip(), 5);
    expect(game.ship.cargo.count(Resource.ore), 5);
    expect(game.inventory.count(Resource.sample), 2, reason: 'Proben bleiben fürs Terminal im Rucksack');
    game.player.position = tileCenter(20, 20);
    expect(game.loadBackpackIntoShip(), 0);
  });

  test('Gasriese und Heimatwelt sind keine Landezonen', () async {
    final game = await gameInSpace();
    expect(game.landOnPlanet(game.space.system.body('titanor')!), isFalse);
    expect(game.landOnPlanet(game.space.system.homePlanet), isFalse);
  });

  test('Speichern in der Landezone: weiter dort, abgebaute Kacheln bleiben weg', () async {
    final game = await landedOn('ferrum');
    facing(game, vt_world.TileType.ore);
    game.expeditionDig();
    final save = SaveGame.capture(game);

    final restored = await loadedGameAtOrigin();
    restored.inventory
      ..add(Resource.stone, 8)
      ..add(Resource.ore, 4)
      ..add(Resource.component, 2);
    SaveGame.restore(restored, Map<String, dynamic>.from(save));
    expect(restored.onExpedition, isTrue);
    expect(restored.expedition!.body.id, 'ferrum');
    expect(restored.expedition!.world.tileAt(1, 0, z).type, isNot(vt_world.TileType.ore));
    expect(restored.player.position, tileCenter(0, 0), reason: 'die Figur steht, wo sie war');
  });

  group('Außenposten', () {
    /// Lager auf (3, 0), Generator auf (3, 3), Drohnenhub auf (6, 0) mit
    /// einer Drohne; Erz liegt in Reichweite auf (10, 2).
    Future<VoidTraderGame> outpostOn(String bodyId) async {
      final game = await landedOn(bodyId);
      game.enableDeveloperMode();
      game.player.position = tileCenter(4, 2);
      for (var y = -2; y <= 6; y++) {
        for (var x = 2; x <= 14; x++) {
          game.simulationWorld.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
        }
      }
      game.simulationWorld.setTileAt(10, 2, z, const vt_world.Tile(vt_world.TileType.ore));
      expect(game.buildAt(tileCenter(3, 0), BuildingType.storage), isTrue);
      placeFueledGenerator(game, 3, 3);
      expect(game.buildAt(tileCenter(6, 0), BuildingType.droneHub), isTrue);
      expect(game.buildDroneAt((x: 6, y: 0, z: z)), isTrue);
      return game;
    }

    test('in der Landezone baut man wie im Dorf, die Bauten gehören zur Zone', () async {
      final game = await outpostOn('ferrum');
      final zone = game.site;
      expect(zone.id, 'ferrum');
      expect(zone.storages.keys, contains((x: 3, y: 0, z: z)));
      expect(zone.drones, hasLength(1));
      expect(game.home.drones, isEmpty);
      expect(game.home.storages.keys, isNot(contains((x: 3, y: 0, z: z))));
      expect(game.home.world.buildingAt(6, 0, z), isNot(BuildingType.droneHub));
    });

    test('außerhalb der Zone und auf dem Landeplatz wird nicht gebaut', () async {
      final game = await landedOn('ferrum');
      game.enableDeveloperMode();
      game.player.position = tileCenter(ExpeditionState.radius - 1, 0);
      expect(game.buildAt(tileCenter(ExpeditionState.radius, 0), BuildingType.droneHub), isFalse);
      expect(game.feedbackMessage.value, contains('Landezone'));
      game.player.position = tileCenter(0, -1);
      expect(game.buildAt(tileCenter(0, -3), BuildingType.storage), isFalse);
    });

    test('Drohnen bauen weiter ab und lagern ein, während man im All ist', () async {
      final game = await outpostOn('ferrum');
      final zone = game.site;
      expect(game.takeOffFromExpedition(), isTrue);
      expect(game.inSpace, isTrue);
      for (var i = 0; i < 900; i++) {
        game.update(0.1);
      }
      final stored = zone.storages[(x: 3, y: 0, z: z)]!.items;
      expect(stored.bulkUnits, greaterThan(0), reason: 'die Drohne liefert ins Lager der Zone');
      expect(zone.world.tileAt(10, 2, z).type, isNot(vt_world.TileType.ore));
    });

    test('der Außenposten übersteht Speichern und Laden', () async {
      final game = await outpostOn('glacis');
      game.site.storages[(x: 3, y: 0, z: z)]!.items.add(Resource.crystal, 7);
      expect(game.takeOffFromExpedition(), isTrue);
      expect(game.landOnHomePlanet(), isTrue);
      final save = SaveGame.capture(game);

      final restored = await loadedGameAtOrigin();
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.site.isHome, isTrue);
      final zone = restored.settlements['glacis']!;
      expect(zone.world.buildingAt(6, 0, z), BuildingType.droneHub);
      expect(zone.ownedBuildings, contains((x: 6, y: 0, z: z)));
      expect(zone.storages[(x: 3, y: 0, z: z)]!.items.count(Resource.crystal), 7);
      expect(zone.drones, hasLength(1));
      expect(restored.home.drones, isEmpty);
    });

    test('Bewohner sieht man nur auf der Heimatwelt', () async {
      final game = await landedOn('ferrum');
      game.update(0.1);
      expect(game.npcComponents.every((c) => c.hidden), isTrue);
      game.takeOffFromExpedition();
      game.landOnHomePlanet();
      game.dayNightCycle.update(0);
      game.update(0.1);
      expect(game.npcComponents.any((c) => !c.hidden), isTrue);
    });
  });
}
