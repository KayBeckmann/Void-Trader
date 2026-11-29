import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Flugszene (Weltraum-Roadmap 29.11.2026, Etappe 1).
void main() {
  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

  /// Spiel mit fertigem Schiff auf eigenem Landepad, Spieler daneben.
  Future<VoidTraderGame> gameReadyToLaunch() async {
    final game = await loadedGameAtOrigin();
    game.inventory
      ..add(Resource.stone, 8)
      ..add(Resource.ore, 4)
      ..add(Resource.component, 2);
    expect(game.buildAt(tileCenter(2, 2), BuildingType.landingPad), isTrue);
    game.shipAssembled = true;
    game.player.position = tileCenter(1, 2);
    return game;
  }

  Future<VoidTraderGame> gameInSpace() async {
    final game = await gameReadyToLaunch();
    expect(game.launchShip(), isTrue);
    return game;
  }

  void fly(VoidTraderGame game, double seconds, {double thrust = 0, double turn = 0}) {
    game.space.input
      ..thrust = thrust
      ..turn = turn;
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      game.update(1 / 30);
    }
    game.space.input.clear();
  }

  void placeShipNear(VoidTraderGame game, String bodyId) {
    final body = game.space.system.body(bodyId)!;
    game.space.flight
      ..x = body.x
      ..y = body.y + body.radius + 40
      ..vx = 0
      ..vy = 0;
  }

  group('Starten und Landen', () {
    test('Start vom eigenen Landepad setzt das Schiff in den Orbit der Heimatwelt', () async {
      final game = await gameInSpace();
      expect(game.inSpace, isTrue);
      expect(game.launched, isTrue);
      final home = game.space.system.homePlanet;
      expect(home.distanceTo(game.space.flight.x, game.space.flight.y), lessThan(home.radius + 100));
      expect(game.parkedShipAnchor, isNull, reason: 'das Schiff ist ja unterwegs');
      expect(game.spaceTutorial.isActive, isTrue, reason: 'erster Flug startet das Flugtutorial');
    });

    test('Landen an der Heimatwelt führt zurück aufs Landepad', () async {
      final game = await gameInSpace();
      expect(game.space.nearbyBody?.id, 'home-planet');
      expect(game.spaceInteract(), isTrue);
      expect(game.inSpace, isFalse);
      expect(game.parkedShipAnchor, (x: 2, y: 2));
      final tile = (x: (game.player.position.x / VoidTraderGame.tileSize).floor(), y: (game.player.position.y / VoidTraderGame.tileSize).floor());
      expect((tile.x - 2).abs() + (tile.y - 2).abs(), lessThanOrEqualTo(4));
    });

    test('die Figur hört im All nicht auf Tasten, auch nicht im Frame der Landung', () async {
      final game = await gameInSpace();
      expect(game.player.isActive!(), isFalse);
      game.landOnHomePlanet();
      expect(game.player.isActive!(), isFalse, reason: 'das E der Landung gehört nicht der Figur');
      game.update(0.016);
      expect(game.player.isActive!(), isTrue);
    });
  });

  group('Fliegen', () {
    test('Schub bewegt das Schiff, ohne Schub bremst es von selbst', () async {
      final game = await gameInSpace();
      final start = Vector2(game.space.flight.x, game.space.flight.y);
      fly(game, 1.5, thrust: 1);
      expect(Vector2(game.space.flight.x, game.space.flight.y).distanceTo(start), greaterThan(150));
      fly(game, 6);
      expect(game.space.flight.speed, 0);
      expect(game.space.brakedAfterThrust, isTrue);
    });

    test('Schub verbraucht Treibstoff, leer gibt es den Notantrieb', () async {
      final game = await gameInSpace();
      final fuel = game.ship.cargo.count(Resource.fuel);
      fly(game, 40, thrust: 1, turn: 0.3);
      expect(game.ship.cargo.count(Resource.fuel), lessThan(fuel));

      game.ship.cargo.remove(Resource.fuel, game.ship.cargo.count(Resource.fuel));
      expect(game.outOfFuel, isTrue);
      fly(game, 4, thrust: 1);
      expect(game.space.flight.speed, closeTo(game.shipFlightStats.maxSpeed * VoidTraderSpace.emergencyFactor, 2));
    });

    test('Planeten und Sonne sind fest: das Schiff prallt ab', () async {
      final game = await gameInSpace();
      final home = game.space.system.homePlanet;
      game.space.flight
        ..x = home.x
        ..y = home.y - home.radius - 30
        ..angle = 3.14159;
      fly(game, 2, thrust: 1);
      expect(home.distanceTo(game.space.flight.x, game.space.flight.y), greaterThanOrEqualTo(home.radius + 15));
      expect(game.feedbackMessage.value, contains('keinen Schaden'));
    });

    test('am Systemrand ist Schluss', () async {
      final game = await gameInSpace();
      game.space.flight
        ..x = starterSystem.boundaryRadius + 500
        ..y = 0;
      fly(game, 0.1);
      expect(game.space.flight.x, lessThanOrEqualTo(starterSystem.boundaryRadius));
    });

    test('Tastatur im All: E dockt an, M öffnet die Karte, Esc schließt', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      game.spaceWorld.onAction(LogicalKeyboardKey.keyE);
      expect(game.space.docked, isTrue);
      game.spaceWorld.onAction(LogicalKeyboardKey.keyM);
      expect(game.showSystemMap.value, isTrue);
      game.spaceWorld.onAction(LogicalKeyboardKey.escape);
      expect(game.showSystemMap.value, isFalse);
      game.spaceWorld.onAction(LogicalKeyboardKey.escape);
      expect(game.space.docked, isFalse);
    });
  });

  group('Ziele, Karte, Radar', () {
    test('Navigationsziel setzen und wieder aufheben', () async {
      final game = await gameInSpace();
      game.setNavTarget('titanor');
      expect(game.space.navTarget?.name, 'Titanor');
      game.setNavTarget('titanor');
      expect(game.space.navTargetId, isNull);
    });

    test('ein Klick auf einen Körper wählt ihn als Ziel', () async {
      final game = await gameInSpace();
      final station = game.space.system.body('trading-station')!;
      game.selectBodyAt(Vector2(station.x, station.y));
      expect(game.space.navTargetId, 'trading-station');
    });

    test('M auf dem Planeten öffnet keine Karte', () async {
      final game = await gameReadyToLaunch();
      game.toggleSpaceMap();
      expect(game.showSystemMap.value, isFalse);
    });

    test('das Radar zeigt Heimatwelt und Station, aber nicht das ferne Sternentor', () async {
      final game = await gameInSpace();
      final contacts = game.radarContacts();
      expect(contacts.any((c) => c.label == 'Heimatwelt'), isTrue);
      expect(contacts.any((c) => c.label == 'Handelsstation Kepler'), isTrue);
      expect(contacts.any((c) => c.label == 'Sternentor'), isFalse);
    });

    test('im Gürtel meldet das Radar Asteroiden', () async {
      final game = await gameInSpace();
      final asteroid = game.space.asteroids.first;
      game.space.flight
        ..x = asteroid.x + 200
        ..y = asteroid.y;
      expect(game.radarContacts().any((c) => c.kind == RadarKind.asteroid), isTrue);
      expect(game.spaceLocationLabel, 'Asteroidengürtel');
    });
  });

  group('Stationen', () {
    test('Andocken, verkaufen, Vorräte kaufen, tanken, abdocken', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      expect(game.spaceInteractionHint, contains('Andocken'));
      expect(game.spaceInteract(), isTrue);
      expect(game.space.dockedAt, 'trading-station');
      expect(game.stationPanel!.title, 'Handelsstation Kepler');

      game.ship.cargo.add(Resource.stone, 4);
      final earned = game.sellDockedShipCargo();
      expect(earned, 4 * stationSellPrices[Resource.stone]!);

      game.inventory.add(Resource.credits, 1000);
      final spent = game.buyStationSupplies();
      expect(spent, greaterThan(0));

      game.ship.cargo.remove(Resource.fuel, game.ship.cargo.count(Resource.fuel));
      final credits = game.inventory.count(Resource.credits);
      expect(game.refuel(), Ship.fuelCapacity);
      expect(game.inventory.count(Resource.credits), credits - Ship.fuelCapacity * VoidTraderSpace.fuelPrice);

      fly(game, 1, thrust: 1);
      expect(game.space.flight.speed, 0, reason: 'angedockt bewegt sich nichts');
      expect(game.spaceInteract(), isTrue);
      expect(game.space.docked, isFalse);
    });

    test('der Außenposten zahlt besser', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'outpost-station');
      expect(game.spaceInteract(), isTrue);
      game.ship.cargo.add(Resource.stone, 4);
      expect(game.sellDockedShipCargo(), (4 * stationSellPrices[Resource.stone]! * 1.5).round());
    });

    test('ohne Andocken kein Handel', () async {
      final game = await gameInSpace();
      game.ship.cargo.add(Resource.stone, 5);
      expect(game.sellDockedShipCargo(), 0);
      expect(game.buyStationSupplies(), 0);
      expect(game.refuel(), 0);
      expect(game.ship.cargo.count(Resource.stone), 5);
    });

    test('zu wenig Laderaum oder Credits: kein Kauf', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      game.spaceInteract();
      expect(game.buyStationSupplies(), 0);
      expect(game.feedbackMessage.value, contains('Nicht genug Credits'));
      game.inventory.add(Resource.credits, 1000);
      game.ship.cargo.add(Resource.ore, game.ship.cargoCapacity - 5);
      expect(game.buyStationSupplies(), 0);
      expect(game.feedbackMessage.value, contains('Laderaum voll'));
    });

    test('Gasriese, fremde Planeten und Sternentor geben Hinweise', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'stargate');
      expect(game.spaceInteract(), isFalse);
      expect(game.feedbackMessage.value, contains('Gate-Lizenz'));
      placeShipNear(game, 'titanor');
      expect(game.spaceInteract(), isFalse);
      expect(game.feedbackMessage.value, contains('Gas-Sammler'));
      placeShipNear(game, 'ferrum');
      expect(game.spaceInteract(), isFalse);
      expect(game.feedbackMessage.value, contains('Landezonen'));
    });
  });

  group('Flugtutorial', () {
    test('führt vom Schub bis zum Andocken', () async {
      final game = await gameInSpace();
      expect(game.activeTutorial, same(game.spaceTutorial));
      expect(game.spaceTutorial.currentStep!.title, 'Im Orbit');
      game.confirmTutorialStep();

      fly(game, 2, thrust: 1);
      expect(game.spaceTutorial.stepIndex, greaterThanOrEqualTo(2));
      fly(game, 2.5, turn: 1);
      fly(game, 6);
      expect(game.spaceTutorial.currentStep!.title, 'Systemkarte');
      expect(game.tutorialTargetPosition, isNull);
      placeShipNear(game, 'ignis');
      game.toggleSpaceMap();
      game.toggleSpaceMap();
      fly(game, 0.1);
      expect(game.spaceTutorial.currentStep!.title, 'Zur Handelsstation');
      expect(game.tutorialTargetPosition, isNotNull);

      placeShipNear(game, 'trading-station');
      fly(game, 0.1);
      expect(game.spaceTutorial.currentStep!.title, 'Andocken');
      game.spaceInteract();
      fly(game, 0.1);
      expect(game.spaceTutorial.currentStep!.title, 'Frei fliegen');
      game.confirmTutorialStep();
      expect(game.spaceTutorial.isFinished, isTrue);
    });

    test('das Dorf-Tutorial bleibt davon unberührt', () async {
      final game = await gameInSpace();
      final villageStep = game.tutorial.stepIndex;
      game.confirmTutorialStep();
      expect(game.tutorial.stepIndex, villageStep);
    });
  });

  group('Spielstand', () {
    test('Position, Andockstatus und Flugtutorial überstehen Speichern/Laden', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      game.spaceInteract();
      game.setNavTarget('titanor');
      game.confirmTutorialStep();
      final save = SaveGame.capture(game);

      final restored = await loadedGameAtOrigin();
      restored.inventory
        ..add(Resource.stone, 8)
        ..add(Resource.ore, 4)
        ..add(Resource.component, 2);
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.inSpace, isTrue);
      expect(restored.space.dockedAt, 'trading-station');
      expect(restored.space.navTargetId, 'titanor');
      expect(restored.space.flight.x, closeTo(game.space.flight.x, 0.01));
      expect(restored.spaceTutorial.stepIndex, game.spaceTutorial.stepIndex);
    });
  });
}
