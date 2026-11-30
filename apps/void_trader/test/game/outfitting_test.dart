import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Modulares Schiff, Werkzeuge und Fundorte (Weltraum-Roadmap 29.11.2026,
/// Etappe 3).
void main() {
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

  void dockAt(VoidTraderGame game, String stationId) {
    final station = game.space.system.body(stationId)!;
    game.space.flight
      ..x = station.x
      ..y = station.y + station.radius + 40;
    expect(game.spaceInteract(), isTrue);
    expect(game.space.dockedAt, stationId);
  }

  void run(VoidTraderGame game, double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      game.update(1 / 30);
    }
  }

  /// Stellt das Schiff vor einen frei liegenden Asteroiden und richtet die
  /// Nase darauf.
  Asteroid aimAt(VoidTraderGame game, bool Function(Asteroid a) where) {
    final all = game.space.asteroids;
    double clearance(Asteroid a) =>
        all.where((b) => b != a).map((b) => (b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).reduce(math.min);
    final candidates = all.where((a) => !a.depleted && where(a)).toList()..sort((a, b) => clearance(b).compareTo(clearance(a)));
    final asteroid = candidates.first;
    final flight = game.space.flight
      ..x = asteroid.x
      ..y = asteroid.y + asteroid.radius + 60
      ..vx = 0
      ..vy = 0
      ..angle = 0;
    expect(flight.angle, 0);
    return asteroid;
  }

  group('Ausrüster', () {
    test('das Startschiff: Pionier mit 50 Fracht, Bergbau-Laser, Radar', () async {
      final game = await gameInSpace();
      expect(game.loadout.hull.name, 'Pionier');
      expect(game.ship.cargoCapacity, 50);
      expect(game.shipStats.miningLaser, isNotNull);
      expect(game.radarRange, 1800);
      expect(game.shipFlightStats.maxSpeed, 260);
    });

    test('Modul kaufen, einbauen, Altes ins Lager, Altes verkaufen', () async {
      final game = await gameInSpace();
      dockAt(game, 'trading-station');
      game.inventory.add(Resource.credits, 1000);
      expect(game.buyModule('radar_s2'), isTrue);
      expect(game.moduleStorage, ['radar_s2']);
      expect(game.inventory.count(Resource.credits), 1000 - moduleById('radar_s2')!.price);

      expect(game.equipStoredModule(0), isTrue);
      expect(game.radarRange, 2600);
      expect(game.shipStats.radarDetail, 2);
      expect(game.moduleStorage, ['radar_s1']);

      final credits = game.inventory.count(Resource.credits);
      expect(game.sellStoredModule(0), isTrue);
      expect(game.inventory.count(Resource.credits), credits + moduleById('radar_s1')!.resalePrice);
      expect(game.moduleStorage, isEmpty);
    });

    test('ein besserer Antrieb macht das Schiff schneller', () async {
      final game = await gameInSpace();
      dockAt(game, 'trading-station');
      game.inventory.add(Resource.credits, 1000);
      game.buyModule('engine_s2');
      game.equipStoredModule(0);
      expect(game.shipFlightStats.maxSpeed, 300);
    });

    test('nur angedockt bzw. an der Werft, und nur, was die Station führt', () async {
      final game = await gameInSpace();
      game.inventory.add(Resource.credits, 5000);
      expect(game.buyModule('radar_s2'), isFalse, reason: 'nicht angedockt');
      game.moduleStorage.add('cargo_s2');
      expect(game.equipStoredModule(0), isFalse);
      expect(game.unequipModule(4), isFalse);
      dockAt(game, 'trading-station');
      expect(game.buyModule('mining_m1'), isFalse, reason: 'gibt es nur am Außenposten');
      expect(game.buyModule('radar_s3'), isFalse, reason: 'nur als Fund');
    });

    test('Frachträume lassen sich nicht ausbauen, solange die Fracht nicht passt', () async {
      final game = await gameInSpace();
      dockAt(game, 'trading-station');
      game.ship.cargo.add(Resource.ore, 40);
      expect(game.unequipModule(6), isFalse);
      expect(game.feedbackMessage.value, contains('Fracht'));
      game.ship.cargo.remove(Resource.ore, 30);
      expect(game.unequipModule(6), isTrue);
      expect(game.ship.cargoCapacity, 25);
    });

    test('Kern und Antrieb lassen sich nur tauschen', () async {
      final game = await gameInSpace();
      dockAt(game, 'trading-station');
      expect(game.unequipModule(0), isFalse);
      expect(game.feedbackMessage.value, contains('Energiekern'));
    });

    test('neuer Rumpf am Außenposten: Prospektor mit Inzahlungnahme', () async {
      final game = await gameInSpace();
      dockAt(game, 'outpost-station');
      final prospektor = hullById('prospektor')!;
      game.inventory.add(Resource.credits, prospektor.price);
      expect(game.buyHull('prospektor'), isTrue);
      expect(game.loadout.hull.id, 'prospektor');
      expect(game.inventory.count(Resource.credits), 0, reason: 'der Pionier bringt keine Inzahlungnahme');
      expect(game.shipStats.miningLaser, isNotNull);
      expect(game.outfitter.slots.length, prospektor.slots.length);
    });

    test('Ausrüster-Ansicht: Slots, Lager, Angebot', () async {
      final game = await gameInSpace();
      dockAt(game, 'trading-station');
      game.moduleStorage.add('cargo_m1');
      final state = game.outfitter;
      expect(state.workshop, isFalse);
      expect(state.slots.first.module?.id, 'core_s1');
      expect(state.storage.single.installBlocker, isNotNull, reason: 'M passt nicht in den Pionier');
      expect(state.modules.map((o) => o.id), contains('radar_s2'));
      expect(state.hullsForSale.map((o) => o.id), contains('falke'));
    });
  });

  group('Werft im Dorf', () {
    test('baut Module aus Material, mit Strom, und rüstet das Schiff auf dem Landepad um', () async {
      final game = await loadedGameAtOrigin();
      game.simulationWorld.placeBuildingAt(2, 0, vt_world.ZLevel.surface, BuildingType.shipyard);
      game.registerBuilding(BuildingType.shipyard, 2, 0, vt_world.ZLevel.surface);
      game.shipAssembled = true;
      game.player.position = tileCenter(2, 2);
      expect(game.craftModule('cargo_s2'), isFalse, reason: 'ohne Strom');
      placeFueledGenerator(game, 6, 0);
      expect(game.craftModule('cargo_s2'), isFalse);
      expect(game.feedbackMessage.value, contains('fehlt'));
      moduleById('cargo_s2')!.buildCost.forEach(game.inventory.add);
      expect(game.craftModule('cargo_s2'), isTrue);
      expect(game.moduleStorage, ['cargo_s2']);
      expect(game.canOutfit, isTrue);
      expect(game.outfitter.workshop, isTrue);
      expect(game.equipStoredModule(0), isTrue);
      expect(game.ship.cargoCapacity, 60);
      expect(game.craftModule('radar_s1'), isFalse, reason: 'nicht herstellbar');
    });
  });

  group('Bergbau-Laser', () {
    test('baut den Asteroiden vor der Nase ab, Stück für Stück in den Frachtraum', () async {
      final game = await gameInSpace();
      final asteroid = aimAt(game, (a) => a.kind == AsteroidKind.ore);
      final amount = asteroid.remaining;
      game.space.toolHeld = true;
      run(game, moduleById('mining_s1')!.toolInterval * 2 + 0.1);
      expect(game.space.beam, ToolBeam.mining);
      expect(game.ship.cargo.count(Resource.ore), 2);
      expect(asteroid.remaining, amount - 2);
      run(game, moduleById('mining_s1')!.toolInterval * amount);
      expect(asteroid.depleted, isTrue);
      expect(game.space.asteroidRespawn, contains(asteroid.id));
      game.space.toolHeld = false;
      run(game, 0.1);
      expect(game.space.beam, ToolBeam.none);
    });

    test('abgebaute Asteroiden wachsen nach', () async {
      final game = await gameInSpace();
      final asteroid = game.space.asteroids.first..remaining = 0;
      game.space.asteroidRespawn[asteroid.id] = 1;
      run(game, 1.2);
      expect(asteroid.depleted, isFalse);
      expect(asteroid.remaining, VoidTraderSpaceTools.initialAsteroidAmount(asteroid));
    });

    test('ohne Ziel vor der Nase passiert nichts; seitlich liegende Brocken zählen nicht', () async {
      final game = await gameInSpace();
      aimAt(game, (a) => true);
      game.space.flight.angle = math.pi; // Nase weg vom Asteroiden
      game.space.toolHeld = true;
      run(game, 3);
      expect(game.space.minedUnits, 0);
      expect(game.feedbackMessage.value, contains('Kein Asteroid'));
    });

    test('voller Laderaum stoppt den Abbau', () async {
      final game = await gameInSpace();
      aimAt(game, (a) => a.kind != AsteroidKind.crystal);
      game.ship.cargo.add(Resource.stone, game.ship.cargoCapacity);
      game.space.toolHeld = true;
      run(game, 3);
      expect(game.space.minedUnits, 0);
      expect(game.feedbackMessage.value, contains('Laderaum voll'));
    });

    test('Kristall-Asteroiden liefern Kristall', () async {
      final game = await gameInSpace();
      aimAt(game, (a) => a.kind == AsteroidKind.crystal);
      game.space.toolHeld = true;
      run(game, 1.6);
      expect(game.ship.cargo.count(Resource.crystal), 1);
    });
  });

  group('Gas-Sammler', () {
    test('sammelt am Gasriesen Gas; die Raffinerie macht Treibstoff daraus', () async {
      final game = await gameInSpace();
      final titanor = game.space.system.body('titanor')!;
      game.space.flight
        ..x = titanor.x
        ..y = titanor.y + titanor.radius + 100;
      game.space.toolHeld = true;
      run(game, 2);
      expect(game.ship.cargo.count(Resource.gas), 0, reason: 'ohne Gas-Sammler');
      expect(game.feedbackMessage.value, contains('Gas-Sammler'));

      game.loadout.slots[4] = 'gas_s1';
      run(game, 3.2);
      expect(game.ship.cargo.count(Resource.gas), 2);
      expect(game.space.beam, ToolBeam.gas);
      expect(recipeById('fuelFromGas').input, {Resource.gas: 2});
    });
  });

  group('Wracks und Anomalien', () {
    void flyTo(VoidTraderGame game, String siteId) {
      final site = game.space.system.sites.firstWhere((s) => s.id == siteId);
      game.space.flight
        ..x = site.x + 40
        ..y = site.y;
    }

    test('ein Wrack durchsuchen bringt Material und ein Modul — einmal', () async {
      final game = await gameInSpace();
      flyTo(game, 'wreck-belt');
      expect(game.spaceInteractionHint, contains('durchsuchen'));
      expect(game.spaceInteract(), isTrue);
      expect(game.ship.cargo.count(Resource.ingot), 4);
      expect(game.moduleStorage, ['radar_s3']);
      expect(game.space.lootedSites, contains('wreck-belt'));
      expect(game.spaceInteractionHint, isNot(contains('durchsuchen')));
    });

    test('Anomalien sieht und scannt nur, wer ein Tiefenradar hat', () async {
      final game = await gameInSpace();
      flyTo(game, 'anomaly-corona');
      final anomaly = game.space.system.sites.firstWhere((s) => s.id == 'anomaly-corona');
      expect(game.siteVisible(anomaly), isFalse);
      expect(game.nearbySite, isNull);

      game.loadout.slots[8] = 'radar_s3';
      expect(game.siteVisible(anomaly), isTrue);
      final samples = game.inventory.count(Resource.sample);
      expect(game.spaceInteract(), isTrue);
      expect(game.inventory.count(Resource.sample), samples + 3, reason: 'Proben gehen in den Rucksack');
    });

    test('das Radar zeigt mit höherem Detailgrad Erz, Kristall und Wracks', () async {
      final game = await gameInSpace();
      flyTo(game, 'wreck-belt');
      var contacts = game.radarContacts();
      expect(contacts.any((c) => c.kind == RadarKind.oreAsteroid), isFalse);
      expect(contacts.any((c) => c.kind == RadarKind.wreck), isFalse);
      game.loadout.slots[8] = 'radar_s2';
      contacts = game.radarContacts();
      expect(contacts.any((c) => c.kind == RadarKind.oreAsteroid || c.kind == RadarKind.crystalAsteroid), isTrue);
      expect(contacts.any((c) => c.kind == RadarKind.wreck), isTrue);
    });

    test('das Radar entdeckt Wracks für die Karte', () async {
      final game = await gameInSpace();
      game.loadout.slots[8] = 'radar_s2';
      flyTo(game, 'wreck-sandor');
      run(game, 0.6);
      expect(game.space.discoveredSites, contains('wreck-sandor'));
    });
  });

  group('Spielstand', () {
    test('Ausrüstung, Modullager, Fundorte und Asteroiden überstehen Speichern/Laden', () async {
      final game = await gameInSpace();
      dockAt(game, 'trading-station');
      game.inventory.add(Resource.credits, 1000);
      game.buyModule('cargo_s2');
      game.equipStoredModule(0);
      game.moduleStorage.add('gas_s1');
      game.space.lootedSites.add('wreck-ignis');
      game.space.asteroids[3].remaining = 1;
      game.space.asteroids[4].remaining = 0;
      game.space.asteroidRespawn[4] = 100;
      final save = SaveGame.capture(game);

      final restored = await loadedGameAtOrigin();
      restored.inventory
        ..add(Resource.stone, 8)
        ..add(Resource.ore, 4)
        ..add(Resource.component, 2);
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.loadout.slots, game.loadout.slots);
      expect(restored.ship.cargoCapacity, 60);
      expect(restored.moduleStorage, ['cargo_s1', 'gas_s1']);
      expect(restored.space.lootedSites, contains('wreck-ignis'));
      expect(restored.space.asteroids[3].remaining, 1);
      expect(restored.space.asteroidRespawn[4], 100);
    });
  });
}
