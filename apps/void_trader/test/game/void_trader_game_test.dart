import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

void main() {
  group('VoidTraderGame Sprite-/Debug-Ansicht', () {
    test('onLoad erzeugt spriteMap als Standardansicht, Debug-Overlay ist aus', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      expect(game.spriteMap, isNotNull);
      expect(game.map.enabled, isFalse);
    });

    test('F1 schaltet das Debug-Overlay um', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      game.player.onAction?.call(LogicalKeyboardKey.f1, game.player.position);
      expect(game.map.enabled, isTrue);

      game.player.onAction?.call(LogicalKeyboardKey.f1, game.player.position);
      expect(game.map.enabled, isFalse);
    });

    test('Interaktionen funktionieren auch weit entfernt vom Weltursprung', () async {
      // Die Karte war früher an ein festes Fenster um (0,0) gebunden —
      // dieser Test würde fehlschlagen, wenn diese Kopplung zurückkäme.
      final game = await loadedGameAtOrigin(seed: 1);

      game.player.position = Vector2(500 * VoidTraderGame.tileSize, -300 * VoidTraderGame.tileSize);
      game.simulationWorld.setTileAt(
        500,
        -300,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.stone),
      );

      final success = game.digAt(game.player.position);

      expect(success, isTrue);
      expect(
        game.simulationWorld.tileAt(500, -300, vt_world.ZLevel.surface).type,
        vt_world.TileType.path,
      );
    });
  });

  group('VoidTraderGame Systemkarte (Roadmap Phase 9)', () {
    test('ist standardmäßig geschlossen und zeigt das Standard-Heimatsystem', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      expect(game.showSystemMap.value, isFalse);
      expect(game.currentSystem.name, isNotEmpty);
      expect(game.currentSystem.bodies, isNotEmpty);
    });

    test('Taste M öffnet/schließt die Systemkarte nach dem Start des eigenen Schiffs', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.launched = true;

      game.player.onAction?.call(LogicalKeyboardKey.keyM, game.player.position);
      expect(game.showSystemMap.value, isTrue);

      game.player.onAction?.call(LogicalKeyboardKey.keyM, game.player.position);
      expect(game.showSystemMap.value, isFalse);
    });

    test('Taste M öffnet die Systemkarte nicht vor dem Start (Ziel von Akt 3)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 8);
      game.inventory.add(Resource.ore, 4);
      game.inventory.add(Resource.component, 2);
      game.buildAt(game.player.position, BuildingType.landingPad);

      game.player.onAction?.call(LogicalKeyboardKey.keyM, game.player.position);

      expect(game.showSystemMap.value, isFalse);
      expect(game.feedbackMessage.value, contains('Schiff'));
    });

    test('Schiff startet am Heimatplaneten', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      expect(game.shipLocationBodyId.value, game.currentSystem.homePlanet.id);
    });

    test('travelTo wechselt den Schiffsstandort zu einem existierenden Körper', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final destination = game.currentSystem.bodies.firstWhere(
        (body) => body.id != game.currentSystem.homePlanet.id,
      );

      final success = game.travelTo(destination.id);

      expect(success, isTrue);
      expect(game.shipLocationBodyId.value, destination.id);
      expect(game.feedbackMessage.value, contains(destination.name));
    });

    test('travelTo scheitert für eine unbekannte Körper-id', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final before = game.shipLocationBodyId.value;

      final success = game.travelTo('kein-echter-koerper');

      expect(success, isFalse);
      expect(game.shipLocationBodyId.value, before);
    });

    test('travelTo zum aktuellen Standort ist ein No-op', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final currentId = game.shipLocationBodyId.value;

      final success = game.travelTo(currentId);

      expect(success, isFalse);
      expect(game.shipLocationBodyId.value, currentId);
    });

    test('travelTo lässt die Spielzeit um die Reisedauer voranschreiten (Roadmap V6)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final before = game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay;
      final destination = game.currentSystem.bodies.firstWhere(
        (body) => body.id != game.currentSystem.homePlanet.id,
      );

      game.travelTo(destination.id);

      final after = game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay;
      expect(after, greaterThan(before));
    });

    test('eine weitere Reise kostet mehr Spielzeit als eine nahe (Roadmap V6)', () async {
      // Zwei getrennte Spiele, damit sich die Reisen nicht gegenseitig
      // beeinflussen (beide starten identisch am Heimatplaneten).
      final gameNear = VoidTraderGame(seed: 1);
      await gameNear.onLoad();
      final near = gameNear.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station && body.priceMultiplier == 1.0,
      );
      final beforeNear = gameNear.dayNightCycle.dayNumber + gameNear.dayNightCycle.timeOfDay;
      gameNear.travelTo(near.id);
      final elapsedNear =
          (gameNear.dayNightCycle.dayNumber + gameNear.dayNightCycle.timeOfDay) - beforeNear;

      final gameFar = VoidTraderGame(seed: 1);
      await gameFar.onLoad();
      final far = gameFar.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station && body.priceMultiplier != 1.0,
      );
      final beforeFar = gameFar.dayNightCycle.dayNumber + gameFar.dayNightCycle.timeOfDay;
      gameFar.travelTo(far.id);
      final elapsedFar =
          (gameFar.dayNightCycle.dayNumber + gameFar.dayNightCycle.timeOfDay) - beforeFar;

      expect(elapsedFar, greaterThan(elapsedNear));
    });

    test('eine fehlgeschlagene Reise kostet keine Spielzeit', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final before = game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay;

      game.travelTo('kein-echter-koerper');

      final after = game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay;
      expect(after, before);
    });

    test('sellDockedShipCargo scheitert ohne Andocken an einer Station', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.ship.cargo.add(Resource.stone, 5);

      final earned = game.sellDockedShipCargo();

      expect(earned, 0);
      expect(game.feedbackMessage.value, contains('keine Handelsstation'));
      expect(game.ship.cargo.count(Resource.stone), 5);
    });

    test('sellDockedShipCargo verkauft die Fracht an einer Handelsstation für Credits', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.ship.cargo.add(Resource.stone, 5);
      game.ship.cargo.add(Resource.ore, 2);
      final station = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station,
      );
      game.travelTo(station.id);
      final creditsBefore = game.inventory.count(Resource.credits);

      final earned = game.sellDockedShipCargo();

      expect(earned, greaterThan(0));
      expect(game.inventory.count(Resource.credits), creditsBefore + earned);
      expect(game.ship.cargo.count(Resource.stone), 0);
      expect(game.ship.cargo.count(Resource.ore), 0);
      expect(game.feedbackMessage.value, contains('Fracht verkauft'));
    });

    test('sellDockedShipCargo nutzt die Stationspreise, nicht die Planet-Marktpreise', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.ship.cargo.add(Resource.stone, 4);
      final station = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station,
      );
      game.travelTo(station.id);

      final earned = game.sellDockedShipCargo();

      expect(earned, 4 * stationSellPrices[Resource.stone]!);
      expect(earned, isNot(4 * sellPrices[Resource.stone]!));
    });

    test('sellDockedShipCargo skaliert mit dem Preisniveau der Station (Roadmap V5)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.ship.cargo.add(Resource.stone, 4);
      final outpost = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station && body.priceMultiplier != 1.0,
      );
      game.travelTo(outpost.id);

      final earned = game.sellDockedShipCargo();

      expect(
        earned,
        (4 * stationSellPrices[Resource.stone]! * outpost.priceMultiplier).round(),
      );
      expect(earned, greaterThan(4 * stationSellPrices[Resource.stone]!));
    });

    test('sellDockedShipCargo meldet leere Fracht statt eines Fehlers', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final station = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station,
      );
      game.travelTo(station.id);

      final earned = game.sellDockedShipCargo();

      expect(earned, 0);
      expect(game.feedbackMessage.value, contains('Keine verkäufliche Fracht'));
    });
  });

  group('VoidTraderGame.travelTo Treibstoffverbrauch (Roadmap Phase 9 V9)', () {
    test('Schiff startet mit einer Treibstoff-Reserve', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      expect(game.ship.cargo.count(Resource.fuel), Ship.startingFuel);
    });

    test('eine erfolgreiche Reise verbraucht Treibstoff', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final destination = game.currentSystem.bodies.firstWhere(
        (body) => body.id != game.currentSystem.homePlanet.id,
      );
      final fuelBefore = game.ship.cargo.count(Resource.fuel);

      final success = game.travelTo(destination.id);

      expect(success, isTrue);
      expect(game.ship.cargo.count(Resource.fuel), lessThan(fuelBefore));
    });

    test('eine weitere Reise verbraucht mehr Treibstoff als eine nahe', () async {
      // Zwei getrennte Spiele, damit sich die Reisen nicht gegenseitig
      // beeinflussen (beide starten identisch am Heimatplaneten), analog
      // zum entsprechenden Test für die Reisedauer (Roadmap V6).
      final gameNear = VoidTraderGame(seed: 1);
      await gameNear.onLoad();
      final near = gameNear.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station && body.priceMultiplier == 1.0,
      );
      gameNear.travelTo(near.id);
      final consumedNear = Ship.startingFuel - gameNear.ship.cargo.count(Resource.fuel);

      final gameFar = VoidTraderGame(seed: 1);
      await gameFar.onLoad();
      final far = gameFar.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station && body.priceMultiplier != 1.0,
      );
      gameFar.travelTo(far.id);
      final consumedFar = Ship.startingFuel - gameFar.ship.cargo.count(Resource.fuel);

      expect(consumedFar, greaterThan(consumedNear));
    });

    test('eine fehlgeschlagene Reise (unbekannter Körper) verbraucht keinen Treibstoff', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final fuelBefore = game.ship.cargo.count(Resource.fuel);

      game.travelTo('kein-echter-koerper');

      expect(game.ship.cargo.count(Resource.fuel), fuelBefore);
    });

    test('scheitert ohne genug Treibstoff und lässt Standort/Zeit/Tank unverändert', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      // Kompletten Tank abbauen, damit garantiert nicht genug für irgendeine
      // Reise übrig ist, unabhängig vom genauen Distanz-/Kostenwert.
      game.ship.cargo.remove(Resource.fuel, game.ship.cargo.count(Resource.fuel));
      final locationBefore = game.shipLocationBodyId.value;
      final timeBefore = game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay;
      final destination = game.currentSystem.bodies.firstWhere(
        (body) => body.id != game.currentSystem.homePlanet.id,
      );

      final success = game.travelTo(destination.id);

      expect(success, isFalse);
      expect(game.shipLocationBodyId.value, locationBefore);
      expect(game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay, timeBefore);
      expect(game.ship.cargo.count(Resource.fuel), 0);
      expect(game.feedbackMessage.value, contains('Treibstoff'));
    });

    test('mit exakt genug Treibstoff gelingt die Reise und der Tank ist danach leer', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final destination = game.currentSystem.bodies.firstWhere(
        (body) => body.id != game.currentSystem.homePlanet.id,
      );
      final origin = game.currentSystem.homePlanet;
      final dx = destination.x - origin.x;
      final dy = destination.y - origin.y;
      final distance = math.sqrt(dx * dx + dy * dy);
      final exactFuelCost = (distance * 0.1).ceil();
      game.ship.cargo.remove(Resource.fuel, game.ship.cargo.count(Resource.fuel));
      game.ship.cargo.add(Resource.fuel, exactFuelCost);

      final success = game.travelTo(destination.id);

      expect(success, isTrue);
      expect(game.ship.cargo.count(Resource.fuel), 0);
    });
  });

  group('VoidTraderGame.buyStationSupplies (Roadmap Phase 9 V8)', () {
    test('scheitert ohne Andocken an einer Station', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.credits, 1000);

      final spent = game.buyStationSupplies();

      expect(spent, 0);
      expect(game.feedbackMessage.value, contains('keine Handelsstation'));
      expect(game.inventory.count(Resource.credits), 1000);
      expect(game.ship.cargo.count(Resource.stone), 0);
    });

    test('kauft das Ankaufbündel an einer Handelsstation und zieht Credits ab', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.credits, 1000);
      final station = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station,
      );
      game.travelTo(station.id);
      // Treibstoff ist beim Andocken bereits nicht mehr 0 (Ship.startingFuel
      // abzüglich der Reisekosten, Roadmap V9) — für Treibstoff also relativ
      // zum Stand vor dem Kauf prüfen statt auf einen absoluten Wert, anders
      // als bei stone/ore/component, die im Schiff bei 0 starten.
      final fuelBeforePurchase = game.ship.cargo.count(Resource.fuel);

      final spent = game.buyStationSupplies();

      expect(spent, greaterThan(0));
      expect(game.inventory.count(Resource.credits), 1000 - spent);
      for (final entry in stationBuyBundle.entries) {
        if (entry.key == Resource.fuel) {
          expect(game.ship.cargo.count(Resource.fuel), fuelBeforePurchase + entry.value);
        } else {
          expect(game.ship.cargo.count(entry.key), entry.value);
        }
      }
      expect(game.feedbackMessage.value, contains('Vorräte'));
    });

    test('scheitert bei zu wenig Laderaum und lässt Credits/Fracht unverändert (Roadmap V10)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.credits, 1000);
      final station = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station,
      );
      game.travelTo(station.id);
      game.ship.cargo.add(Resource.ore, Ship.cargoCapacity - 5);
      final fuelBefore = game.ship.cargo.count(Resource.fuel);

      final spent = game.buyStationSupplies();

      expect(spent, 0);
      expect(game.feedbackMessage.value, contains('Laderaum voll'));
      expect(game.inventory.count(Resource.credits), 1000);
      expect(game.ship.cargo.count(Resource.stone), 0);
      expect(game.ship.cargo.count(Resource.fuel), fuelBefore);
    });

    test('scheitert ohne genug Credits und lässt Fracht/Inventar unverändert', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final station = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station,
      );
      game.travelTo(station.id);

      final spent = game.buyStationSupplies();

      expect(spent, 0);
      expect(game.feedbackMessage.value, contains('Nicht genug Credits'));
      expect(game.ship.cargo.count(Resource.stone), 0);
    });

    test('skaliert mit dem Preisniveau der Station wie der Verkauf (Roadmap V5)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.credits, 1000);
      final outpost = game.currentSystem.bodies.firstWhere(
        (body) => body.type == CelestialBodyType.station && body.priceMultiplier != 1.0,
      );
      game.travelTo(outpost.id);

      final spent = game.buyStationSupplies();

      var expectedCost = 0;
      for (final entry in stationBuyBundle.entries) {
        expectedCost += (entry.value * stationBuyPrices[entry.key]! * outpost.priceMultiplier)
            .round();
      }
      expect(spent, expectedCost);
    });
  });

  group('VoidTraderGame.digAt', () {
    test(
      'Leertaste baut das Tile in Blickrichtung ab, nicht den eigenen Standort '
      '(Regressionstest für Kays Screenshot 2026-09-27)',
      () async {
        final game = await loadedGameAtOrigin(seed: 1);
        // Standardspawn (0,0), Standard-Blickrichtung nach unten (0,1).
        game.simulationWorld.setTileAt(
          0,
          1,
          vt_world.ZLevel.surface,
          const vt_world.Tile(vt_world.TileType.ore),
        );

        game.player.onAction?.call(LogicalKeyboardKey.space, game.player.position);

        expect(game.inventory.count(Resource.ore), 1);
        expect(
          game.simulationWorld.tileAt(0, 1, vt_world.ZLevel.surface).type,
          vt_world.TileType.path,
        );
      },
    );

    test('baut ein Stein-Tile ab und legt Stein ins Inventar', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final tileX = (game.player.position.x / VoidTraderGame.tileSize).floor();
      final tileY = (game.player.position.y / VoidTraderGame.tileSize).floor();
      game.simulationWorld.setTileAt(
        tileX,
        tileY,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.stone),
      );

      final success = game.digAt(game.player.position);

      expect(success, isTrue);
      expect(game.minedResourceCount, 1);
      expect(game.inventory.count(Resource.stone), 1);
      expect(
        game.simulationWorld.tileAt(tileX, tileY, vt_world.ZLevel.surface).type,
        vt_world.TileType.path,
      );
    });

    test('baut Erz ab und legt Erz statt Stein ins Inventar', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final tileX = (game.player.position.x / VoidTraderGame.tileSize).floor();
      final tileY = (game.player.position.y / VoidTraderGame.tileSize).floor();
      game.simulationWorld.setTileAt(
        tileX,
        tileY,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.ore),
      );

      game.digAt(game.player.position);

      expect(game.inventory.count(Resource.ore), 1);
      expect(game.inventory.count(Resource.stone), 0);
    });

    test('fällt Wald und legt Holz statt Stein ins Inventar (Roadmap: Holz/Wald)', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final tileX = (game.player.position.x / VoidTraderGame.tileSize).floor();
      final tileY = (game.player.position.y / VoidTraderGame.tileSize).floor();
      game.simulationWorld.setTileAt(
        tileX,
        tileY,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.forest),
      );

      final success = game.digAt(game.player.position);

      expect(success, isTrue);
      expect(game.inventory.count(Resource.wood), 1);
      expect(game.inventory.count(Resource.stone), 0);
      expect(
        game.simulationWorld.tileAt(tileX, tileY, vt_world.ZLevel.surface).type,
        vt_world.TileType.grass,
      );
    });

    test('liefert false für nicht abbaubare Tiles und zählt nichts', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final tileX = (game.player.position.x / VoidTraderGame.tileSize).floor();
      final tileY = (game.player.position.y / VoidTraderGame.tileSize).floor();
      game.simulationWorld.setTileAt(
        tileX,
        tileY,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.grass),
      );

      final success = game.digAt(game.player.position);

      expect(success, isFalse);
      expect(game.minedResourceCount, 0);
    });
  });

  group('VoidTraderGame.sealAt (Roadmap MVP: "Graben/Pumpe/Abdichten")', () {
    test('dichtet ein geflutetes Tile sofort vollständig ab', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final tileX = (game.player.position.x / VoidTraderGame.tileSize).floor();
      final tileY = (game.player.position.y / VoidTraderGame.tileSize).floor();
      game.simulationWorld.setTileAt(
        tileX,
        tileY,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.path, waterLevel: 0.7),
      );

      final success = game.sealAt(game.player.position);

      expect(success, isTrue);
      expect(game.feedbackMessage.value, 'Abgedichtet.');
      expect(
        game.simulationWorld.tileAt(tileX, tileY, vt_world.ZLevel.surface).waterLevel,
        0,
      );
    });

    test('liefert false auf einem trockenen Tile', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final success = game.sealAt(game.player.position);

      expect(success, isFalse);
      expect(game.feedbackMessage.value, 'Hier steht kein Wasser.');
    });
  });

  group('VoidTraderGame Fluid-Tick', () {
    test('update() lässt Wasser über die Zeit ins Nachbar-Tile fließen', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      const z = vt_world.ZLevel.surface;
      game.simulationWorld.setTileAt(
        0,
        0,
        z,
        const vt_world.Tile(vt_world.TileType.water, waterLevel: 1.0),
      );
      game.simulationWorld.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.path));

      // Genug Zeit für mehrere Fluid-Ticks (Intervall 0.5s) simulieren.
      for (var i = 0; i < 10; i++) {
        game.update(0.5);
      }

      expect(game.simulationWorld.tileAt(1, 0, z).waterLevel, greaterThan(0));
    });

    test('update() unterhalb des Tick-Intervalls simuliert noch nichts', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      const z = vt_world.ZLevel.surface;
      game.simulationWorld.setTileAt(
        0,
        0,
        z,
        const vt_world.Tile(vt_world.TileType.water, waterLevel: 1.0),
      );
      game.simulationWorld.setTileAt(1, 0, z, const vt_world.Tile(vt_world.TileType.path));

      game.update(0.1);

      expect(game.simulationWorld.tileAt(1, 0, z).waterLevel, 0);
    });
  });

  group('VoidTraderGame Waldwachstum-Tick (Roadmap: Wald regeneriert/breitet sich aus)', () {
    test('update() lässt über die Zeit Wald neben einer Wald-Quelle nachwachsen', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      const z = vt_world.ZLevel.surface;
      // Wald-Quelle direkt neben dem Spieler-Standort (0,0 ist Startzone —
      // dort wächst nie Wald, siehe World.stepForestGrowth), Wiese
      // dazwischen als einziger Wachstumskandidat.
      // Außerhalb der (seit dem Dorf-Neustart größeren) sicheren Startzone.
      game.simulationWorld.setTileAt(20, 20, z, const vt_world.Tile(vt_world.TileType.grass));
      game.simulationWorld.setTileAt(19, 20, z, const vt_world.Tile(vt_world.TileType.forest));
      game.player.position = Vector2(20 * VoidTraderGame.tileSize, 20 * VoidTraderGame.tileSize);

      var grew = false;
      // Genug Zeit für viele Wachstums-Ticks (Intervall 5s) simulieren.
      for (var i = 0; i < 400; i++) {
        game.update(5.0);
        if (game.simulationWorld.tileAt(20, 20, z).type == vt_world.TileType.forest) {
          grew = true;
          break;
        }
      }

      expect(grew, isTrue, reason: 'Wiese neben Wald-Quelle sollte über genug Ticks nachwachsen');
    });

    test('update() unterhalb des Tick-Intervalls lässt Wald noch nicht wachsen', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      const z = vt_world.ZLevel.surface;
      game.simulationWorld.setTileAt(10, 10, z, const vt_world.Tile(vt_world.TileType.grass));
      game.simulationWorld.setTileAt(9, 10, z, const vt_world.Tile(vt_world.TileType.forest));
      game.player.position = Vector2(10 * VoidTraderGame.tileSize, 10 * VoidTraderGame.tileSize);

      game.update(0.1);

      expect(game.simulationWorld.tileAt(10, 10, z).type, vt_world.TileType.grass);
    });
  });

  group('VoidTraderGame z-Ebenen-Übergänge (Rampe/Leiter)', () {
    test('Rampe wechselt automatisch zwischen Oberfläche und Hügeln beim Betreten', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        20,
        20,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.slope),
      );
      game.player.position = Vector2(20 * VoidTraderGame.tileSize, 20 * VoidTraderGame.tileSize);

      game.update(0.016);

      expect(game.currentZLevel.value, vt_world.ZLevel.hills);
      expect(game.feedbackMessage.value, contains('Hügeln'));
    });

    test('Leiter lässt sich nur auf Hügeln bauen (Roadmap: Klettermechanik)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.wood, 4);

      final success = game.buildAt(game.player.position, BuildingType.ladder);

      expect(success, isFalse);
      expect(game.feedbackMessage.value, contains('nur auf Hügeln'));
      expect(game.inventory.count(Resource.wood), 4);
    });

    test(
      'Leiter auf Hügeln bricht eine Lichtung in den Bergen und erlaubt den Aufstieg',
      () async {
        final game = await loadedGameAtOrigin(seed: 1);
        game.inventory.add(Resource.wood, 4);
        game.currentZLevel.value = vt_world.ZLevel.hills;
        game.simulationWorld.setTileAt(
          30,
          30,
          vt_world.ZLevel.hills,
          const vt_world.Tile(vt_world.TileType.dirt),
        );
        game.player.position = Vector2(30 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);

        final success = game.buildAt(game.player.position, BuildingType.ladder);

        expect(success, isTrue);
        expect(
          game.simulationWorld.buildingAt(30, 30, vt_world.ZLevel.hills),
          BuildingType.ladder,
        );
        // Lichtung in den Bergen: Zielfeld + vier Nachbarn begehbar statt Stein.
        for (final coord in [(30, 30), (31, 30), (29, 30), (30, 31), (30, 29)]) {
          expect(
            game.simulationWorld.tileAt(coord.$1, coord.$2, vt_world.ZLevel.mountains).isWalkable,
            isTrue,
            reason: '(${coord.$1},${coord.$2}) sollte in den Bergen begehbar sein',
          );
        }

        // Spieler steht bereits "in" der frisch gebauten Leiter (siehe
        // buildAt-Doc). Verlassen und erneutes Betreten löst den
        // automatischen Aufstieg aus (Übergänge feuern nur beim
        // Tile-Wechsel, siehe _checkTileTransitions).
        game.player.position = Vector2(31 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
        game.update(0.016);
        game.player.position = Vector2(30 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
        game.update(0.016);

        expect(game.currentZLevel.value, vt_world.ZLevel.mountains);
        expect(game.feedbackMessage.value, contains('Bergen'));
      },
    );

    test('Leiter führt von den Bergen wieder zurück zu den Hügeln', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.wood, 4);
      game.currentZLevel.value = vt_world.ZLevel.hills;
      game.simulationWorld.setTileAt(
        30,
        30,
        vt_world.ZLevel.hills,
        const vt_world.Tile(vt_world.TileType.dirt),
      );
      game.player.position = Vector2(30 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
      game.buildAt(game.player.position, BuildingType.ladder);
      // Einmal hoch (wie im Test zuvor).
      game.player.position = Vector2(31 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
      game.update(0.016);
      game.player.position = Vector2(30 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
      game.update(0.016);
      expect(game.currentZLevel.value, vt_world.ZLevel.mountains);

      // Wieder weg und zurück auf dasselbe Tile, jetzt von den Bergen aus.
      game.player.position = Vector2(31 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
      game.update(0.016);
      game.player.position = Vector2(30 * VoidTraderGame.tileSize, 30 * VoidTraderGame.tileSize);
      game.update(0.016);

      expect(game.currentZLevel.value, vt_world.ZLevel.hills);
      expect(game.feedbackMessage.value, contains('Hügeln'));
    });
  });

  group('VoidTraderGame.buildAt', () {
    test('platziert nur mit ausreichend Rohstoffen und zieht Kosten ab', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final failedWithoutResources = game.buildAt(game.player.position, BuildingType.wall);
      expect(failedWithoutResources, isFalse);

      game.inventory.add(Resource.stone, 3);
      final success = game.buildAt(game.player.position, BuildingType.wall);

      expect(success, isTrue);
      expect(game.inventory.count(Resource.stone), 0);

      final tileX = (game.player.position.x / VoidTraderGame.tileSize).floor();
      final tileY = (game.player.position.y / VoidTraderGame.tileSize).floor();
      expect(
        game.simulationWorld.buildingAt(tileX, tileY, vt_world.ZLevel.surface),
        BuildingType.wall,
      );
    });

    test('scheitert auf bereits belegtem Tile, ohne Kosten abzuziehen', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 10);

      game.buildAt(game.player.position, BuildingType.wall);
      final stoneAfterFirst = game.inventory.count(Resource.stone);
      final second = game.buildAt(game.player.position, BuildingType.wall);

      expect(second, isFalse);
      expect(game.inventory.count(Resource.stone), stoneAfterFirst);
    });

    test('nimmt Baumaterial auch aus einem Lager in Reichweite', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.placeBuildingAt(5, 0, vt_world.ZLevel.surface, BuildingType.storage);
      game.registerBuilding(BuildingType.storage, 5, 0, vt_world.ZLevel.surface);
      final storage = game.storages[(x: 5, y: 0, z: vt_world.ZLevel.surface)]!;
      storage.items.add(Resource.stone, 5);

      final success = game.buildAt(game.player.position, BuildingType.wall);

      expect(success, isTrue);
      expect(storage.items.count(Resource.stone), 2);
    });

    test('ein Lager außer Reichweite zählt nicht', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.placeBuildingAt(storageRange + 2, 0, vt_world.ZLevel.surface, BuildingType.storage);
      game.registerBuilding(BuildingType.storage, storageRange + 2, 0, vt_world.ZLevel.surface);
      game.storages.values.single.items.add(Resource.stone, 5);

      final success = game.buildAt(game.player.position, BuildingType.wall);

      expect(success, isFalse);
      expect(game.feedbackMessage.value, contains('Lager in Reichweite'));
    });

    test('Pumpe lässt sich auch ohne Wasser in der Nähe bauen', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 20);
      game.inventory.add(Resource.component, 20);

      expect(game.buildAt(game.player.position, BuildingType.pump), isTrue);
    });

    test('Pumpe wird mit geflutetem Nachbar-Tile platziert', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 20);
      game.inventory.add(Resource.component, 20);

      final buildPosition = Vector2(3 * VoidTraderGame.tileSize, 3 * VoidTraderGame.tileSize);
      game.simulationWorld.setTileAt(
        4,
        3,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.path, waterLevel: 0.5),
      );

      final success = game.buildAt(buildPosition, BuildingType.pump);

      expect(success, isTrue);
      expect(
        game.simulationWorld.buildingAt(3, 3, vt_world.ZLevel.surface),
        BuildingType.pump,
      );
    });
  });

  group('VoidTraderGame Pumpen-Tick (Roadmap MVP: "Graben/Pumpe/Abdichten")', () {
    // Baut weit entfernt vom Weltursprung (analog zum Test "Interaktionen
    // funktionieren auch weit entfernt vom Weltursprung" oben) — der
    // Fluid-Tick simuliert nur ein Fenster um die (unbewegte) Spielerfigur
    // bei Spawn, damit bleibt das echte, prozedural generierte Gewässer
    // in der Seed-1-Welt außen vor und beeinflusst diese Tests nicht.
    Future<VoidTraderGame> buildGameWithOneFloodedNeighbor({double waterLevel = 0.5}) async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 20);
      game.inventory.add(Resource.component, 20);
      final buildPosition = Vector2(500 * VoidTraderGame.tileSize, 300 * VoidTraderGame.tileSize);
      // Der Standort liegt weit weg vom Ursprung — die Umgebung im
      // Pumpenradius wird deshalb explizit trockengelegt, statt sich auf
      // echte prozedurale Generierung zu verlassen.
      for (var dy = -pumpRange; dy <= pumpRange; dy++) {
        for (var dx = -pumpRange; dx <= pumpRange; dx++) {
          game.simulationWorld.setTileAt(
            500 + dx,
            300 + dy,
            vt_world.ZLevel.surface,
            const vt_world.Tile(vt_world.TileType.grass),
          );
        }
      }
      game.simulationWorld.setTileAt(
        501,
        300,
        vt_world.ZLevel.surface,
        vt_world.Tile(vt_world.TileType.path, waterLevel: waterLevel),
      );
      final built = game.buildAt(buildPosition, BuildingType.pump);
      assert(built, 'Testvoraussetzung: Pumpe muss sich hier platzieren lassen');
      return game;
    }

    test('pumpt über mehrere Ticks Wasser aus dem Nachbar-Tile ab', () async {
      final game = await buildGameWithOneFloodedNeighbor(waterLevel: 0.5);

      game.update(1.0);

      final afterOneTick = game.simulationWorld
          .tileAt(501, 300, vt_world.ZLevel.surface)
          .waterLevel;
      expect(afterOneTick, lessThan(0.5));
      expect(afterOneTick, greaterThan(0));
    });

    test('legt ein Nachbar-Tile über genug Ticks vollständig trocken', () async {
      final game = await buildGameWithOneFloodedNeighbor(waterLevel: 0.3);

      // 0.3 / 0.15 pro Tick = 2 Ticks bis vollständig trocken.
      for (var i = 0; i < 5; i++) {
        game.update(1.0);
      }

      expect(game.simulationWorld.tileAt(501, 300, vt_world.ZLevel.surface).waterLevel, 0);
      expect(
        game.simulationWorld.buildingAt(500, 300, vt_world.ZLevel.surface),
        BuildingType.pump,
      );
    });

    test('bleibt untätig stehen, ohne Fehler, wenn kein Wasser mehr in Reichweite ist', () async {
      final game = await buildGameWithOneFloodedNeighbor(waterLevel: 0.1);

      for (var i = 0; i < 10; i++) {
        game.update(1.0);
      }

      expect(game.simulationWorld.tileAt(501, 300, vt_world.ZLevel.surface).waterLevel, 0);
      expect(
        game.simulationWorld.buildingAt(500, 300, vt_world.ZLevel.surface),
        BuildingType.pump,
      );
    });

    test('Inspector zeigt aktiven Pump-Status mit gefluteter Nachbarschaft', () async {
      final game = await buildGameWithOneFloodedNeighbor();

      final info = game.inspectTile(500, 300);

      expect(info.details.any((line) => line.contains('Pumpt aktiv')), isTrue);
    });
  });

  group('VoidTraderGame Drohnen (Feedback 28.11.2026)', () {
    // Hub bei (0, 2), Lager bei (4, 0), Fels bei (6, 3), Generator in
    // Reichweite — eine Drohne hat genau eine Aufgabe.
    Future<VoidTraderGame> gameWithHub({bool powered = true}) async {
      final game = await loadedGameAtOrigin(seed: 1);
      const z = vt_world.ZLevel.surface;
      game.inventory
        ..add(Resource.stone, 20)
        ..add(Resource.ingot, 20)
        ..add(Resource.component, 20)
        ..add(Resource.circuit, 10);
      game.simulationWorld.placeBuildingAt(4, 0, z, BuildingType.storage);
      game.registerBuilding(BuildingType.storage, 4, 0, z);
      if (powered) game.simulationWorld.placeBuildingAt(-6, -6, z, BuildingType.generator);
      expect(game.buildAt(Vector2(0.5, 2.5) * VoidTraderGame.tileSize, BuildingType.droneHub), isTrue);
      game.simulationWorld.setTileAt(6, 3, z, const vt_world.Tile(vt_world.TileType.stone));
      return game;
    }

    void runFor(VoidTraderGame game, double seconds) {
      for (var t = 0.0; t < seconds; t += 0.1) {
        game.update(0.1);
      }
    }

    test('eine neue Drohne fliegt zum Fels, baut ab und bringt den Stein ins Lager', () async {
      final game = await gameWithHub();
      const hub = (x: 0, y: 2, z: vt_world.ZLevel.surface);
      expect(game.buildDroneAt(hub), isTrue);
      final storage = game.storages[(x: 4, y: 0, z: vt_world.ZLevel.surface)]!;
      final backpackStone = game.inventory.count(Resource.stone);

      runFor(game, 3);
      final drone = game.drones.single;
      expect(drone.atHome, isFalse, reason: 'Die Drohne fliegt sichtbar los.');

      runFor(game, 20);
      expect(game.simulationWorld.tileAt(6, 3, vt_world.ZLevel.surface).type.isMinable, isFalse);
      expect(storage.items.count(Resource.stone), 1);
      expect(game.inventory.count(Resource.stone), backpackStone);
      expect(game.research.stat(StatId.droneDeliveries), 1);
    });

    test('ohne Strom bleibt die Drohne am Hub und meldet das', () async {
      final game = await gameWithHub(powered: false);
      game.buildDroneAt((x: 0, y: 2, z: vt_world.ZLevel.surface));

      runFor(game, 5);

      final drone = game.drones.single;
      expect(drone.atHome, isTrue);
      expect(drone.problem, DroneProblem.noPower);
      expect(game.simulationWorld.tileAt(6, 3, vt_world.ZLevel.surface).type.isMinable, isTrue);
    });

    test('Feldarbeit pflanzt leere Äcker und erntet reife Pflanzen', () async {
      final game = await gameWithHub();
      const z = vt_world.ZLevel.surface;
      game.simulationWorld.setTileAt(6, 3, z, const vt_world.Tile(vt_world.TileType.grass));
      for (final x in [2, 3]) {
        game.simulationWorld.setTileAt(x, 5, z, const vt_world.Tile(vt_world.TileType.farmland));
      }
      game.crops[(x: 2, y: 5, z: z)] = Crop()..growOvernight();
      game.buildDroneAt((x: 0, y: 2, z: z));
      game.cycleDroneJob(game.drones.single); // Holz
      game.cycleDroneJob(game.drones.single); // Feldarbeit
      expect(game.drones.single.job, DroneJob.farm);

      runFor(game, 20);

      final storage = game.storages[(x: 4, y: 0, z: z)]!;
      expect(storage.items.count(Resource.food), game.harvestYield);
      expect(game.crops.containsKey((x: 3, y: 5, z: z)), isTrue, reason: 'leerer Acker wurde bepflanzt');
    });

    test('Transportdrohnen bringen Nebenlager ins Hauptlager', () async {
      final game = await gameWithHub();
      const z = vt_world.ZLevel.surface;
      game.simulationWorld.placeBuildingAt(-4, 4, z, BuildingType.storage);
      game.registerBuilding(BuildingType.storage, -4, 4, z);
      final central = game.storages[(x: 4, y: 0, z: z)]!;
      final side = game.storages[(x: -4, y: 4, z: z)]!;
      expect(central.central, isTrue);
      expect(side.central, isFalse);
      side.items.add(Resource.ore, 6);
      game.buildDroneAt((x: 0, y: 2, z: z));
      game.drones.single.assignJob(DroneJob.haul);

      runFor(game, 20);

      expect(side.items.count(Resource.ore), 0);
      expect(central.items.count(Resource.ore), 6);
    });

    test('der Hub fasst nur begrenzt viele Drohnen', () async {
      final game = await gameWithHub();
      const hub = (x: 0, y: 2, z: vt_world.ZLevel.surface);
      for (var i = 0; i < game.droneHubCapacity; i++) {
        expect(game.buildDroneAt(hub), isTrue);
      }
      expect(game.buildDroneAt(hub), isFalse);
      expect(game.feedbackMessage.value, contains('voll'));
    });
  });

  group('VoidTraderGame.craftAt', () {
    test('craftet nur an einer Werkbank mit genug Rohstoffen', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 10);
      game.inventory.add(Resource.ore, 10);
      game.inventory.add(Resource.wood, 10);

      final withoutWorkbench = game.craftAt(game.player.position);
      expect(withoutWorkbench, isFalse);

      game.buildAt(game.player.position, BuildingType.workbench);
      final success = game.craftAt(game.player.position);

      expect(success, isTrue);
      expect(game.inventory.count(Resource.component), 1);
    });

    test('scheitert ohne genug Rohstoffe, auch an einer Werkbank', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      // Reicht exakt für den Bau der Werkbank, danach ist nichts mehr übrig.
      final workbenchCost = buildingDefinitionFor(BuildingType.workbench).buildCost;
      workbenchCost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.workbench);

      final success = game.craftAt(game.player.position);

      expect(success, isFalse);
      expect(game.inventory.count(Resource.component), 0);
    });
  });

  group('VoidTraderGame.sellAllAt', () {
    test('verkauft alle handelbaren Ressourcen an einem Marktkiosk', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 5 + 5); // Baukosten + zu verkaufen
      game.inventory.add(Resource.ore, 2 + 2); // Baukosten + zu verkaufen
      game.buildAt(game.player.position, BuildingType.market);

      final earned = game.sellAllAt(game.player.position);

      expect(earned, sellPrices[Resource.stone]! * 5 + sellPrices[Resource.ore]! * 2);
      expect(game.inventory.count(Resource.stone), 0);
      expect(game.inventory.count(Resource.ore), 0);
      expect(game.inventory.count(Resource.credits), earned);
    });

    test('liefert 0 ohne Marktkiosk an der Position', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 5);

      final earned = game.sellAllAt(game.player.position);

      expect(earned, 0);
      expect(game.inventory.count(Resource.stone), 5);
    });
  });

  group('VoidTraderGame.buyLocalSuppliesAt (Kays Feedback: Resourcen handeln)', () {
    test('kauft das Vorräte-Bündel an einem Marktkiosk und zieht Credits ab', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final marketCost = buildingDefinitionFor(BuildingType.market).buildCost;
      marketCost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.market);
      final totalCost = localBuyBundle.entries.fold<int>(
        0,
        (sum, entry) => sum + entry.value * localBuyPrices[entry.key]!,
      );
      game.inventory.add(Resource.credits, totalCost + 10);

      final spent = game.buyLocalSuppliesAt(game.player.position);

      expect(spent, totalCost);
      expect(game.inventory.count(Resource.credits), 10);
      for (final entry in localBuyBundle.entries) {
        expect(game.inventory.count(entry.key), entry.value);
      }
    });

    test('liefert 0 ohne Marktkiosk an der Position', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.credits, 1000);

      final spent = game.buyLocalSuppliesAt(game.player.position);

      expect(spent, 0);
      expect(game.inventory.count(Resource.credits), 1000);
    });

    test('scheitert ohne genug Credits und lässt Inventar unverändert', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final marketCost = buildingDefinitionFor(BuildingType.market).buildCost;
      marketCost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.market);

      final spent = game.buyLocalSuppliesAt(game.player.position);

      expect(spent, 0);
      expect(game.feedbackMessage.value, contains('Nicht genug Credits'));
      for (final resource in localBuyBundle.keys) {
        expect(game.inventory.count(resource), 0);
      }
    });
  });

  group('VoidTraderGame.loadCargoAt', () {
    test('lädt Rohstoffe/Bauteile ins Schiff, Credits bleiben beim Spieler', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.inventory.add(Resource.stone, 5); // zusätzlich zu verladen
      game.inventory.add(Resource.credits, 50);
      game.buildAt(game.player.position, BuildingType.landingPad);

      final loaded = game.loadCargoAt(game.player.position);

      expect(loaded, 5);
      expect(game.inventory.count(Resource.stone), 0);
      expect(game.ship.cargo.count(Resource.stone), 5);
      expect(game.inventory.count(Resource.credits), 50);
      expect(game.ship.cargo.count(Resource.credits), 0);
    });

    test('lädt nur bis zum Laderaum-Limit, Rest bleibt im Inventar (Roadmap V10)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.landingPad);
      game.ship.cargo.add(Resource.ore, Ship.cargoCapacity - 3);
      game.inventory.add(Resource.stone, 10);

      final loaded = game.loadCargoAt(game.player.position);

      expect(loaded, 3);
      expect(game.ship.cargoUsed, Ship.cargoCapacity);
      expect(game.inventory.count(Resource.stone), 7);
      expect(game.feedbackMessage.value, contains('Laderaum voll'));
      expect(game.feedbackMessage.value, contains('7'));
    });

    test('lädt nichts bei vollem Laderaum', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.landingPad);
      game.ship.cargo.add(Resource.ore, Ship.cargoCapacity);
      game.inventory.add(Resource.stone, 4);

      final loaded = game.loadCargoAt(game.player.position);

      expect(loaded, 0);
      expect(game.inventory.count(Resource.stone), 4);
      expect(game.feedbackMessage.value, contains('Laderaum voll'));
    });

    test('liefert 0 ohne Landepad an der Position', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.inventory.add(Resource.stone, 5);

      final loaded = game.loadCargoAt(game.player.position);

      expect(loaded, 0);
      expect(game.inventory.count(Resource.stone), 5);
      expect(game.ship.cargo.count(Resource.stone), 0);
    });
  });

  group('VoidTraderGame.unloadCargoAt (Roadmap Phase 9 V8)', () {
    test('entlädt Schiffsfracht zurück ins Spieler-Inventar, Credits bleiben im Schiff', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.landingPad);
      game.ship.cargo.add(Resource.component, 3);
      game.ship.cargo.add(Resource.credits, 20);

      final unloaded = game.unloadCargoAt(game.player.position);

      expect(unloaded, 3);
      expect(game.inventory.count(Resource.component), 3);
      expect(game.ship.cargo.count(Resource.component), 0);
      expect(game.ship.cargo.count(Resource.credits), 20);
      expect(game.feedbackMessage.value, contains('entladen'));
    });

    test('liefert 0 ohne Landepad an der Position', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.ship.cargo.add(Resource.stone, 5);

      final unloaded = game.unloadCargoAt(game.player.position);

      expect(unloaded, 0);
      expect(game.ship.cargo.count(Resource.stone), 5);
      expect(game.inventory.count(Resource.stone), 0);
    });

    test('meldet leere Fracht statt eines Fehlers', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.landingPad);

      final unloaded = game.unloadCargoAt(game.player.position);

      expect(unloaded, 0);
      expect(game.feedbackMessage.value, contains('Nichts zu entladen'));
    });
  });

  group('VoidTraderGame NPCs + Tag/Nacht-Zyklus', () {
    test('onLoad erzeugt mindestens 3 NPCs mit passenden Komponenten', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      expect(game.npcs.length, greaterThanOrEqualTo(3));
      expect(game.npcComponents.length, game.npcs.length);
      for (var i = 0; i < game.npcs.length; i++) {
        expect(game.npcComponents[i].npc, same(game.npcs[i]));
      }
    });

    test('update() lässt die Tageszeit voranschreiten', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final before = game.dayNightCycle.timeOfDay;

      game.update(10);

      expect(game.dayNightCycle.timeOfDay, isNot(before));
    });

    test('update() tickt alle NPCs, ihre Bedürfnisse verändern sich', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      for (var i = 0; i < 20; i++) {
        game.update(1.0);
      }

      // Nach genug Zeit sollte sich mindestens ein Bedürfnis irgendeines
      // NPCs von seinem vollen Startwert entfernt haben.
      final anyChanged = game.npcs.any(
        (npc) =>
            npc.needs.hunger < 1.0 || npc.needs.thirst < 1.0 || npc.needs.tiredness < 1.0,
      );
      expect(anyChanged, isTrue);
    });
  });

  group('VoidTraderGame.resourceLabel', () {
    test('liefert für jede Resource ein Label', () {
      for (final resource in Resource.values) {
        expect(VoidTraderGame.resourceLabel(resource), isNotEmpty);
      }
    });
  });

  group('VoidTraderGame.currentInteractionHint', () {
    test('ist null ohne Gebäude auf nicht abbaubarem Tile', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.grass),
      );

      expect(game.currentInteractionHint(), isNull);
    });

    test('zeigt Abbau-Hinweis für das Tile in Blickrichtung, nicht den eigenen Standort', () async {
      // Regressionstest für einen echten Bug (Kays Screenshot 2026-09-27):
      // abbaubare Tiles blockieren die Bewegung, der Spieler kann dort nie
      // selbst stehen — der Hinweis (und Leertaste, siehe digAt-Tests
      // unten) muss also das Nachbar-Tile in Blickrichtung prüfen.
      final game = await loadedGameAtOrigin(seed: 1);
      // Standardspawn (0,0), Standard-Blickrichtung nach unten (0,1) —
      // siehe PlayerComponent.facingDirection.
      game.simulationWorld.setTileAt(
        0,
        1,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.stone),
      );

      expect(game.currentInteractionHint(), contains('Abbauen'));
    });

    test('zeigt keinen Abbau-Hinweis, wenn nur der eigene Standort abbaubar wäre', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      // Kann in echtem Gameplay nie vorkommen (Kollision verhindert es),
      // dient hier nur als Beleg, dass wirklich das Blickrichtungs-Tile
      // geprüft wird, nicht der eigene Standort.
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.stone),
      );

      expect(game.currentInteractionHint(), isNot(contains('Abbauen')));
    });

    test('zeigt Craft-Hinweis an einer Werkbank', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final workbenchCost = buildingDefinitionFor(BuildingType.workbench).buildCost;
      workbenchCost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.workbench);

      expect(game.currentInteractionHint(), contains('Craften'));
    });

    test('zeigt Abdichten-Hinweis auf geflutetem Tile (Roadmap MVP)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.grass, waterLevel: 0.4),
      );

      expect(game.currentInteractionHint(), contains('Abdichten'));
    });

    test('zeigt Entladen-Hinweis am Landepad, wenn nur Schiffsfracht wartet (Roadmap V8)', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.landingPad);
      game.ship.cargo.add(Resource.stone, 2);

      expect(game.currentInteractionHint(), contains('Fracht entladen'));
    });

    test('bevorzugt den Laden-Hinweis am Landepad, wenn beides möglich ist', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      final cost = buildingDefinitionFor(BuildingType.landingPad).buildCost;
      cost.forEach((resource, amount) => game.inventory.add(resource, amount));
      game.buildAt(game.player.position, BuildingType.landingPad);
      game.inventory.add(Resource.stone, 1);
      game.ship.cargo.add(Resource.stone, 2);

      expect(game.currentInteractionHint(), contains('Fracht laden'));
    });
  });

  group('VoidTraderGame.descendCaveShaft/ascendCaveShaft (Höhlen-Mechanik)', () {
    /// Erzeugt ein Spiel mit einem kontrollierten Höhlenschacht bei (10,10)
    /// über alle vier Ebenen — unabhängig von der noise-basierten
    /// natürlichen Platzierung, damit der Test nicht von einer bestimmten
    /// Fundstelle im Seed abhängt.
    Future<VoidTraderGame> gameWithShaftAt(int x, int y) async {
      final game = await loadedGameAtOrigin(seed: 1);
      for (final z in [
        vt_world.ZLevel.surface,
        vt_world.ZLevel.cellar,
        vt_world.ZLevel.caves,
        vt_world.ZLevel.deepCaves,
      ]) {
        game.simulationWorld.setTileAt(
          x,
          y,
          z,
          const vt_world.Tile(vt_world.TileType.caveEntrance),
        );
      }
      game.player.position = Vector2(x * VoidTraderGame.tileSize, y * VoidTraderGame.tileSize);
      return game;
    }

    test('steigt Ebene für Ebene bis deepCaves hinab', () async {
      final game = await gameWithShaftAt(10, 10);

      expect(game.descendCaveShaft(), isTrue);
      expect(game.currentZLevel.value, vt_world.ZLevel.cellar);
      expect(game.feedbackMessage.value, contains('Keller'));

      expect(game.descendCaveShaft(), isTrue);
      expect(game.currentZLevel.value, vt_world.ZLevel.caves);

      expect(game.descendCaveShaft(), isTrue);
      expect(game.currentZLevel.value, vt_world.ZLevel.deepCaves);
    });

    test('scheitert am unteren Ende des Schachts', () async {
      final game = await gameWithShaftAt(10, 10);
      game.currentZLevel.value = vt_world.ZLevel.deepCaves;

      expect(game.descendCaveShaft(), isFalse);
      expect(game.currentZLevel.value, vt_world.ZLevel.deepCaves);
      expect(game.feedbackMessage.value, contains('nicht tiefer'));
    });

    test('steigt Ebene für Ebene zurück zur Oberfläche hinauf', () async {
      final game = await gameWithShaftAt(10, 10);
      game.currentZLevel.value = vt_world.ZLevel.deepCaves;

      expect(game.ascendCaveShaft(), isTrue);
      expect(game.currentZLevel.value, vt_world.ZLevel.caves);

      expect(game.ascendCaveShaft(), isTrue);
      expect(game.currentZLevel.value, vt_world.ZLevel.cellar);

      expect(game.ascendCaveShaft(), isTrue);
      expect(game.currentZLevel.value, vt_world.ZLevel.surface);
      expect(game.feedbackMessage.value, contains('Oberfläche'));
    });

    test('scheitert an der Oberfläche beim Aufsteigen', () async {
      final game = await gameWithShaftAt(10, 10);

      expect(game.ascendCaveShaft(), isFalse);
      expect(game.currentZLevel.value, vt_world.ZLevel.surface);
      expect(game.feedbackMessage.value, contains('bereits an der Oberfläche'));
    });

    test('scheitert ohne Höhleneingang unter dem Spieler', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.player.position = Vector2.zero(); // Startzone: begehbare Wiese, kein Höhleneingang

      expect(game.descendCaveShaft(), isFalse);
      expect(game.feedbackMessage.value, contains('kein Höhleneingang'));
    });

    test('F/G-Tasten lösen dieselben Aktionen aus wie die Methoden', () async {
      final game = await gameWithShaftAt(10, 10);

      game.player.onAction?.call(LogicalKeyboardKey.keyF, game.player.position);
      expect(game.currentZLevel.value, vt_world.ZLevel.cellar);

      game.player.onAction?.call(LogicalKeyboardKey.keyG, game.player.position);
      expect(game.currentZLevel.value, vt_world.ZLevel.surface);
    });

    test('currentInteractionHint zeigt Hinab-/Hinauf-Hinweise passend zur Ebene', () async {
      final game = await gameWithShaftAt(10, 10);

      // Oberfläche: nur hinab möglich.
      expect(game.currentInteractionHint(), contains('Hinabsteigen'));
      expect(game.currentInteractionHint(), isNot(contains('Hinaufsteigen')));

      // Zwischenebene: beide Richtungen möglich.
      game.currentZLevel.value = vt_world.ZLevel.caves;
      expect(game.currentInteractionHint(), contains('Hinabsteigen'));
      expect(game.currentInteractionHint(), contains('Hinaufsteigen'));

      // Tiefste Ebene: nur hinauf möglich.
      game.currentZLevel.value = vt_world.ZLevel.deepCaves;
      expect(game.currentInteractionHint(), contains('Hinaufsteigen'));
      expect(game.currentInteractionHint(), isNot(contains('Hinabsteigen')));
    });
  });

  group('VoidTraderGame.feedbackMessage', () {
    test('meldet Erfolg und Misserfolg beim Bauen', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      game.buildAt(game.player.position, BuildingType.wall);
      expect(game.feedbackMessage.value, contains('fehlt'));

      game.inventory.add(Resource.stone, 3);
      game.buildAt(game.player.position, BuildingType.wall);
      expect(game.feedbackMessage.value, contains('gebaut'));
    });

    test('meldet erfolgreichen Abbau mit Ressourcenname', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.stone),
      );
      game.player.position = Vector2.zero();

      game.digAt(game.player.position);

      expect(game.feedbackMessage.value, contains('Stein'));
    });
  });

  group('VoidTraderGame.tendFarmlandAt (Roadmap Phase 1: Feld vorbereiten)', () {
    test('pflanzt kostenlos auf einem leeren Acker-Tile', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.farmland),
      );
      game.player.position = Vector2.zero();

      final harvested = game.tendFarmlandAt(game.player.position);

      expect(harvested, 0);
      expect(game.feedbackMessage.value, contains('Angepflanzt'));
      expect(game.crops, hasLength(1));
      expect(game.foodEverHarvested, isFalse);
    });

    test('meldet die verbleibende Wachstumszeit, solange die Pflanze nicht reif ist', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.farmland),
      );
      game.player.position = Vector2.zero();
      game.tendFarmlandAt(game.player.position);

      final harvested = game.tendFarmlandAt(game.player.position);

      expect(harvested, 0);
      expect(game.feedbackMessage.value, contains('Wächst noch'));
      expect(game.crops, hasLength(1));
    });

    test('erntet Nahrung, sobald die Pflanze reif ist', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.farmland),
      );
      game.player.position = Vector2.zero();
      game.tendFarmlandAt(game.player.position);
      // Pflanzen wachsen über Nacht (Konzept-Neustart 28.11.2026): zwei
      // Tage vorspulen, update() verarbeitet den Tageswechsel.
      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds * 2);
      game.update(0.016);

      final harvested = game.tendFarmlandAt(game.player.position);

      expect(harvested, game.harvestYield);
      expect(game.inventory.count(Resource.food), game.harvestYield);
      expect(game.foodEverHarvested, isTrue);
      expect(game.crops, isEmpty);
    });

    test('liefert 0 ohne Acker an der Position', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.setTileAt(
        0,
        0,
        vt_world.ZLevel.surface,
        const vt_world.Tile(vt_world.TileType.path),
      );
      game.player.position = Vector2.zero();

      final harvested = game.tendFarmlandAt(game.player.position);

      expect(harvested, 0);
      expect(game.feedbackMessage.value, contains('kein Acker'));
      expect(game.crops, isEmpty);
    });

    test('gräbt Wiese mit erforschtem Feldbau zu Acker um', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.player.position = Vector2.zero();

      game.tendFarmlandAt(game.player.position);

      expect(
        game.simulationWorld.tileAt(0, 0, vt_world.ZLevel.surface).type,
        vt_world.TileType.farmland,
      );
      expect(game.stamina.value, Stamina.max - VoidTraderDailyLife.tillCost);
    });

    test('ohne Feldbau bleibt Wiese Wiese, mit Hinweis auf die Tech', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      clearVillage(game);
      game.player.position = Vector2.zero();

      game.tendFarmlandAt(game.player.position);

      expect(
        game.simulationWorld.tileAt(0, 0, vt_world.ZLevel.surface).type,
        vt_world.TileType.grass,
      );
      expect(game.feedbackMessage.value, contains('Feldbau'));
    });
  });

  group('VoidTraderGame.workAt', () {
    test('verdient Credits an einer Werkstatt, ohne Rohstoffe zu verbrauchen', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      // Die Werkstatt gehört dem Dorf und ist nicht selbst baubar.
      game.simulationWorld.placeBuildingAt(0, 0, vt_world.ZLevel.surface, BuildingType.workshop);
      game.inventory.add(Resource.stone, 2);

      final earned = game.workAt(game.player.position);

      expect(earned, workshopWagePerShift);
      expect(game.inventory.count(Resource.credits), workshopWagePerShift);
      expect(game.workedAtWorkshopEver, isTrue);
      // Arbeiten verbraucht keine Rohstoffe, aber Ausdauer.
      expect(game.inventory.count(Resource.stone), 2);
      expect(game.stamina.value, Stamina.max - VoidTraderDailyLife.shiftCost);
    });

    test('liefert 0 ohne Werkstatt an der Position', () async {
      final game = await loadedGameAtOrigin(seed: 1);

      final earned = game.workAt(game.player.position);

      expect(earned, 0);
      expect(game.inventory.count(Resource.credits), 0);
      expect(game.workedAtWorkshopEver, isFalse);
    });

    test('zweite Schicht direkt danach scheitert an der Abklingzeit', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.placeBuildingAt(0, 0, vt_world.ZLevel.surface, BuildingType.workshop);
      game.workAt(game.player.position);

      final secondEarned = game.workAt(game.player.position);

      expect(secondEarned, 0);
      expect(game.inventory.count(Resource.credits), workshopWagePerShift);
      expect(game.feedbackMessage.value, contains('Schicht'));
    });

    test('nach Ablauf der Abklingzeit ist eine neue Schicht möglich', () async {
      final game = await loadedGameAtOrigin(seed: 1);
      game.simulationWorld.placeBuildingAt(0, 0, vt_world.ZLevel.surface, BuildingType.workshop);
      game.workAt(game.player.position);

      game.update(workshopCooldownSeconds + 0.1);
      final secondEarned = game.workAt(game.player.position);

      expect(secondEarned, workshopWagePerShift);
      expect(game.inventory.count(Resource.credits), workshopWagePerShift * 2);
    });
  });

  group('VoidTraderGame Startdorf (Konzept-Neustart 28.11.2026)', () {
    test('onLoad baut das Dorf aus dem Grundriss auf', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();

      const z = vt_world.ZLevel.surface;
      for (final building in vt_world.villageBuildings) {
        expect(game.simulationWorld.buildingAt(building.x, building.y, z), building.type);
      }
    });

    test('der Spieler startet vor seiner Hütte, das Dorf ist schon aufgedeckt', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();

      final spawn = vt_world.villageSpots[vt_world.VillageSpot.playerSpawn]!;
      expect(
        (
          x: (game.player.position.x / VoidTraderGame.tileSize).floor(),
          y: (game.player.position.y / VoidTraderGame.tileSize).floor(),
        ),
        spawn,
      );
      expect(
        game.explorationTracker.stateAt(10, -10),
        isNot(vt_world.VisibilityState.unseen),
      );
    });

    test('alle Dorfbewohner sind da und tragen ihren Steckbrief', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();

      expect(game.npcComponents.length, vt_world.villagers.length);
      expect(
        game.npcComponents.map((c) => c.villager!.name),
        containsAll(['Mara', 'Ingrid', 'Okan', 'Lio']),
      );
    });

    test('Bewohner laufen zu ihrem Arbeitsplatz, sobald der Tag beginnt', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();
      final okan = game.npcComponents.firstWhere((c) => c.villager!.id == 'okan');
      final work = vt_world.villageSpots[okan.villager!.work]!;

      // Start 06:00 → bis 09:00 ist reichlich Zeit für den Weg.
      for (var i = 0; i < 600; i++) {
        game.update(0.1);
      }

      final tile = (
        x: (okan.position.x / VoidTraderGame.tileSize).floor(),
        y: (okan.position.y / VoidTraderGame.tileSize).floor(),
      );
      expect(tile, work);
      expect(okan.hidden, isFalse);
    });

    test('Startdorf-Gebäude zählen nicht als vom Spieler gebaut (Systemkarten-Gate V7 bleibt bestehen)', () async {
      final game = VoidTraderGame(seed: 1);
      await game.onLoad();

      expect(game.builtBuildingTypes, isEmpty);
    });
  });
}
