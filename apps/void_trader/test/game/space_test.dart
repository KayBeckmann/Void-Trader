import 'dart:convert';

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

    test('Planeten und Sonne sind massiv: das Schiff prallt ab', () async {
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
    test('Andocken, kaufen, verkaufen, tanken, abdocken', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      expect(game.spaceInteractionHint, contains('Andocken'));
      expect(game.spaceInteract(), isTrue);
      expect(game.space.dockedAt, 'trading-station');
      final menu = game.stationMenu!;
      expect(menu.title, 'Handelsstation Kepler');
      expect(menu.goods.map((g) => g.resource), contains(Resource.food));

      final market = stationMarketFor('trading-station');
      game.inventory.add(Resource.credits, 100);
      expect(game.buyAtStation(Resource.food, 5), 5);
      expect(game.ship.cargo.count(Resource.food), 5);
      expect(game.inventory.count(Resource.credits), 100 - 5 * market.sells[Resource.food]!);

      game.ship.cargo.add(Resource.stone, 4);
      expect(game.sellAtStation(Resource.stone, 3), 3 * market.buys[Resource.stone]!);
      expect(game.ship.cargo.count(Resource.stone), 1);

      game.ship.cargo.remove(Resource.fuel, game.ship.cargo.count(Resource.fuel));
      game.inventory.add(Resource.credits, 1000);
      final credits = game.inventory.count(Resource.credits);
      expect(game.refuel(), Ship.fuelCapacity);
      expect(game.inventory.count(Resource.credits), credits - Ship.fuelCapacity * stationFuelPriceFor('trading-station'));

      fly(game, 1, thrust: 1);
      expect(game.space.flight.speed, 0, reason: 'angedockt bewegt sich nichts');
      expect(game.spaceInteract(), isTrue);
      expect(game.space.docked, isFalse);
    });

    test('kaufen und verkaufen sind innerhalb einer Station nie ein Gewinn', () {
      for (final market in stationMarkets.values) {
        for (final entry in market.sells.entries) {
          final buyBack = market.buys[entry.key];
          if (buyBack != null) expect(buyBack, lessThan(entry.value), reason: '${entry.key}');
        }
      }
    });

    test('Handel zwischen Stationen lohnt sich: der Außenposten zahlt mehr für Erz und Nahrung', () async {
      final kepler = stationMarketFor('trading-station');
      final outpost = stationMarketFor('outpost-station');
      expect(outpost.buys[Resource.ore]!, greaterThan(kepler.buys[Resource.ore]!));
      expect(outpost.buys[Resource.food]!, greaterThan(kepler.sells[Resource.food]!));

      final game = await gameInSpace();
      placeShipNear(game, 'outpost-station');
      expect(game.spaceInteract(), isTrue);
      game.ship.cargo.add(Resource.ore, 4);
      expect(game.sellDockedShipCargo(), 4 * outpost.buys[Resource.ore]!);
    });

    test('ohne Andocken kein Handel', () async {
      final game = await gameInSpace();
      game.ship.cargo.add(Resource.stone, 5);
      game.inventory.add(Resource.credits, 100);
      expect(game.sellDockedShipCargo(), 0);
      expect(game.buyAtStation(Resource.food, 1), 0);
      expect(game.sellAtStation(Resource.stone, 1), 0);
      expect(game.refuel(), 0);
      expect(game.ship.cargo.count(Resource.stone), 5);
    });

    test('Credits und Laderaum begrenzen den Kauf', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      game.spaceInteract();
      expect(game.buyAtStation(Resource.food, 1), 0);
      expect(game.feedbackMessage.value, contains('Nicht genug Credits'));
      game.inventory.add(Resource.credits, 1000);
      game.ship.cargo.add(Resource.ore, game.ship.cargoCapacity - 3);
      expect(game.buyAtStation(Resource.food, 5), 3);
      expect(game.buyAtStation(Resource.food, 1), 0);
      expect(game.feedbackMessage.value, contains('Laderaum voll'));
      expect(game.buyAtStation(Resource.crystal, 1), 0, reason: 'Kristall verkauft die Handelsstation nicht');
    });

    test('Gasriese und Sternentor (erst Warnung) geben Hinweise, fremde Planeten bieten Landen an', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'stargate');
      expect(game.spaceInteract(), isTrue);
      expect(game.feedbackMessage.value, contains('keinen Rückweg'));
      expect(game.space.system.id, Galaxy.tutorialId);
      placeShipNear(game, 'titanor');
      expect(game.spaceInteract(), isFalse);
      expect(game.feedbackMessage.value, contains('Gas-Sammler'));
      placeShipNear(game, 'ferrum');
      expect(game.spaceInteractionHint, contains('Landen'));
    });
  });

  group('Reiserouten', () {
    /// Stellt das Schiff an einen Ausstieg von [laneId], Nase in
    /// Richtung [direction] der Route.
    void placeAtExit(VoidTraderGame game, String laneId, int index, {int direction = 1}) {
      final lane = game.space.lane(laneId)!;
      final exit = lane.exits[index];
      final angle = lane.angleAt(exit.s);
      game.space.flight
        ..x = exit.x
        ..y = exit.y
        ..vx = 0
        ..vy = 0
        ..angle = direction > 0 ? angle : angle + 3.14159;
    }

    test('Speiche: am Ausstieg einsteigen, mit hoher Geschwindigkeit bis zum nächsten Ring', () async {
      final game = await gameInSpace();
      placeAtExit(game, 'home-ring-ferrum-ring-ost', 0);
      expect(game.spaceInteractionHint, contains('Ferrum-Ring'));
      expect(game.spaceInteract(), isTrue);
      expect(game.space.inLane, isTrue);
      final fuel = game.ship.cargo.count(Resource.fuel);
      fly(game, 1.2);
      expect(game.space.flight.speed, greaterThan(1000));
      fly(game, 10);
      expect(game.space.inLane, isFalse);
      final end = game.space.lane('home-ring-ferrum-ring-ost')!.exits.last;
      expect(Vector2(end.x, end.y).distanceTo(Vector2(game.space.flight.x, game.space.flight.y)), lessThan(200));
      expect(game.ship.cargo.count(Resource.fuel), fuel, reason: 'Routen kosten keinen Treibstoff');
    });

    test('an der Kreuzung entscheidet die Nase: Ring oder Speiche', () async {
      final game = await gameInSpace();
      // Ausstieg 0 des Heimat-Rings liegt oben (Norden); dort beginnt auch die Nord-Speiche.
      placeAtExit(game, 'home-ring', 0);
      expect(game.space.boardingOption!.lane.id, 'home-ring');
      expect(game.space.boardingOption!.direction, 1);
      game.space.flight.angle = 0; // Nase nach oben = nach außen
      expect(game.space.boardingOption!.lane.id, 'home-ring-ferrum-ring-nord');
      expect(game.space.boardingOption!.direction, 1);
      game.space.flight.angle = 3.14159; // nach innen
      expect(game.space.boardingOption!.lane.id, 'ignis-ring-home-ring-nord');
      expect(game.space.boardingOption!.direction, -1);
    });

    test('Ringbahn: ohne Ziel kreist man, E hält am nächsten Ausstieg, zweites E steigt sofort aus', () async {
      final game = await gameInSpace();
      placeAtExit(game, 'ferrum-ring', 2, direction: -1);
      expect(game.spaceInteract(), isTrue);
      expect(game.space.laneTravel!.direction, -1);
      expect(game.space.laneTravel!.stopAt, isNull);
      fly(game, 15);
      expect(game.space.inLane, isTrue, reason: 'ohne Halt geht es im Kreis weiter');
      expect(game.spaceInteract(), isTrue);
      final stop = game.space.laneTravel!.stopAt;
      expect(stop, isNotNull);
      expect(game.space.lane('ferrum-ring')!.exits.map((e) => e.s), contains(stop));
      fly(game, 10);
      expect(game.space.inLane, isFalse);
      expect(game.space.lanesExited, 1);

      placeAtExit(game, 'ferrum-ring', 0);
      game.spaceInteract();
      fly(game, 1);
      game.spaceInteract();
      expect(game.space.inLane, isTrue);
      game.spaceInteract();
      expect(game.space.inLane, isFalse, reason: 'zweites E');
      expect(game.space.flight.speed, greaterThan(100));
    });

    test('mit Navigationsziel fährt der Autopilot durchs Netz bis zum Ausstieg nahe dem Ziel', () async {
      final game = await gameInSpace();
      game.setNavTarget('glacis');
      final ring = game.space.lane('glacis-ring')!;
      final glacis = game.space.system.body('glacis')!;
      final target = ring.nearestExit(glacis.x, glacis.y);
      final startIndex = (ring.exits.indexOf(target) + ring.exits.length ~/ 2) % ring.exits.length;
      placeAtExit(game, 'glacis-ring', startIndex);
      game.spaceInteract();
      expect(game.space.laneAutopilot, isTrue);
      expect(game.spaceInteractionHint, contains('Autopilot zu Glacis'));
      fly(game, 60);
      expect(game.space.inLane, isFalse);
      expect(glacis.distanceTo(game.space.flight.x, game.space.flight.y), lessThan(1500));
    });

    test('Autopilot zum Sternentor: steigt an Kreuzungen um statt im Kreis zu fahren (Kays Test 30.11.2026)', () async {
      final game = await gameInSpace();
      game.setNavTarget('stargate');
      final gate = game.space.system.body('stargate')!;
      final home = game.space.lane('home-ring')!;
      // Den Ausstieg wählen, der dem Tor am nächsten liegt — dort gab es vorher keinen Halt.
      placeAtExit(game, 'home-ring', home.exits.indexOf(home.nearestExit(gate.x, gate.y)));
      expect(game.spaceInteract(), isTrue);
      final lanes = <String>{};
      for (var i = 0; i < 1500 && game.space.inLane; i++) {
        lanes.add(game.space.laneTravel!.lane.id);
        fly(game, 0.1);
      }
      expect(game.space.inLane, isFalse);
      expect(lanes, contains('gate-route-stargate'));
      expect(gate.distanceTo(game.space.flight.x, game.space.flight.y), lessThan(gate.radius + 400));
    });

    test('A/D auf der Ringbahn: an der nächsten Kreuzung auf die Speiche abbiegen', () async {
      final game = await gameInSpace();
      // Im Uhrzeigersinn liegt rechts die Sonne, also innen.
      placeAtExit(game, 'home-ring', 1);
      game.spaceInteract();
      expect(game.space.laneTravel!.lane.id, 'home-ring');
      fly(game, 0.1, turn: 1);
      expect(game.space.laneTurn, 1);
      expect(game.spaceInteractionHint, contains('rechts'));
      for (var i = 0; i < 300 && game.space.laneTravel?.lane.id == 'home-ring'; i++) {
        fly(game, 0.1);
      }
      final travel = game.space.laneTravel!;
      expect(travel.lane, isA<SpokeLane>());
      expect(travel.lane.destinationLabel(travel.direction), 'Ignis-Ring');

      // Links auf dem Weg nach innen = am Ignis-Ring im Uhrzeigersinn weiter.
      fly(game, 0.1, turn: -1);
      for (var i = 0; i < 300 && game.space.laneTravel?.lane is SpokeLane; i++) {
        fly(game, 0.1);
      }
      expect(game.space.inLane, isTrue);
      expect(game.space.laneTravel!.lane.id, 'ignis-ring');
    });

    test('das Radar zeigt Ausstiege in der Nähe', () async {
      final game = await gameInSpace();
      placeAtExit(game, 'home-ring', 1);
      expect(game.radarContacts().any((c) => c.kind == RadarKind.ring), isTrue);
    });
  });

  group('Umlaufbahnen', () {
    test('die Planeten ziehen weiter, auch während man auf dem Planeten ist', () async {
      final game = await gameReadyToLaunch();
      final ferrum = game.space.system.body('ferrum')!;
      final start = Vector2(ferrum.x, ferrum.y);
      for (var i = 0; i < 60; i++) {
        game.update(1 / 6);
      }
      expect(game.space.system.time, closeTo(10, 0.01));
      expect(Vector2(ferrum.x, ferrum.y).distanceTo(start), greaterThan(100));
    });

    test('nah am Planeten und angedockt fliegt das Schiff mit', () async {
      final game = await gameInSpace();
      placeShipNear(game, 'trading-station');
      game.spaceInteract();
      final station = game.space.system.body('trading-station')!;
      final offset = Vector2(game.space.flight.x - station.x, game.space.flight.y - station.y);
      fly(game, 20);
      expect(Vector2(game.space.flight.x - station.x, game.space.flight.y - station.y).distanceTo(offset), lessThan(1));
      expect(game.space.nearbyBody?.id, 'trading-station');

      game.spaceInteract(); // abdocken
      placeShipNear(game, 'ferrum');
      fly(game, 30);
      expect(game.space.nearbyBody?.id, 'ferrum', reason: 'Ferrum fliegt nicht davon');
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
      expect(game.spaceTutorial.currentStep!.title, 'Schießstand');
      expect(game.tutorialTargetPosition, isNotNull);
      game.space.targetsDestroyed = 1;
      fly(game, 0.1);
      expect(game.spaceTutorial.currentStep!.title, 'Reiseroute');
      expect(game.tutorialTargetPosition, isNotNull);
      game.spaceInteract(); // abdocken
      final lane = game.space.lane('home-ring')!;
      final exit = lane.exits.first;
      game.space.flight
        ..x = exit.x
        ..y = exit.y
        ..angle = lane.angleAt(exit.s);
      game.spaceInteract();
      fly(game, 0.5);
      expect(game.spaceTutorial.currentStep!.title, 'Aussteigen');
      game.spaceInteract();
      game.spaceInteract();
      fly(game, 0.1);
      expect(game.spaceTutorial.currentStep!.title, 'Bergbau');
      game.space.minedUnits = 1;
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
      expect(restored.space.system.time, closeTo(game.space.system.time, 1e-6));
      expect(restored.space.system.homePlanet.x, closeTo(game.space.system.homePlanet.x, 1e-6));
      expect(restored.spaceTutorial.stepIndex, game.spaceTutorial.stepIndex);
    });
  });

  group('Galaxie (Roadmap 01.12.2026)', () {
    /// Schiff direkt vor das Tor [gate] stellen.
    void placeAtGate(VoidTraderGame game, CelestialBody gate) {
      game.space.flight
        ..x = gate.x - 140
        ..y = gate.y
        ..vx = 0
        ..vy = 0;
    }

    Future<VoidTraderGame> gameAfterFault() async {
      final game = await gameInSpace();
      game.inventory.add(Resource.credits, 5000);
      game.ship.cargo.add(Resource.ore, 20);
      game.moduleStorage.add('laser_s1');
      placeAtGate(game, game.space.system.body('stargate')!);
      expect(game.spaceInteractionHint, contains('unkalibriert'));
      expect(game.spaceInteract(), isTrue);
      expect(game.feedbackMessage.value, contains('keinen Rückweg'));
      expect(game.space.system.id, Galaxy.tutorialId, reason: 'erst die Warnung');
      expect(game.spaceInteract(), isTrue);
      expect(game.inSystemFault, isTrue);
      fly(game, GalaxyStart.faultSeconds + 0.5);
      return game;
    }

    test('Tutorial-Tor: Warnung, Systemfehler, Ankunft im Allianz-Raum mit festem Neustart', () async {
      final game = await gameAfterFault();
      expect(game.inSystemFault, isFalse);
      expect(game.space.system.id, Galaxy.arrivalId);
      expect(game.currentGalaxySystem.zone, SystemZone.alliance);
      expect(game.loadout.slots, ShipLoadout.starter().slots);
      expect(game.moduleStorage, isEmpty);
      expect(game.inventory.count(Resource.credits), GalaxyStart.credits);
      expect(game.ship.cargo.count(Resource.ore), 0);
      expect(game.ship.cargo.count(Resource.fuel), Ship.fuelCapacity);
      expect(game.spaceTutorial.dismissed, isTrue);
      // Weit weg von jedem Tor — es gibt keinen Rückweg nach Kepler-9.
      for (final gate in game.space.system.bodies.where((b) => b.type == CelestialBodyType.stargate)) {
        expect(gate.distanceTo(game.space.flight.x, game.space.flight.y), greaterThan(1500));
        expect(gate.leadsTo, isNot(Galaxy.tutorialId));
      }
      expect(game.galaxy.neighbours(Galaxy.arrivalId).map((s) => s.id), isNot(contains(Galaxy.tutorialId)));
    });

    test('Tore im Allianz-Raum: Sprung hin und zurück, Fundorte bleiben durchsucht', () async {
      final game = await gameAfterFault();
      game.space.lootedSites.add('vesta-wreck-x');
      final gate = game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.stargate);
      final target = gate.leadsTo!;
      placeAtGate(game, gate);
      expect(game.spaceInteractionHint, contains('Sprung'));
      expect(game.spaceInteract(), isTrue);
      expect(game.space.system.id, target);
      final back = game.space.system.bodies.firstWhere((b) => b.leadsTo == Galaxy.arrivalId);
      expect(back.distanceTo(game.space.flight.x, game.space.flight.y), lessThan(back.interactionRadius));
      expect(game.visitedSystems, containsAll([Galaxy.arrivalId, target]));
      fly(game, 1);
      expect(game.spaceInteract(), isTrue);
      expect(game.space.system.id, Galaxy.arrivalId);
      expect(game.space.lootedSites, contains('vesta-wreck-x'));
    });

    test('nach dem Sprung: Spielstand merkt sich System und Zustand', () async {
      final game = await gameAfterFault();
      fly(game, 2, thrust: 1);
      final save = SaveGame.capture(game);
      final restored = await loadedGameAtOrigin();
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.space.system.id, Galaxy.arrivalId);
      expect(restored.space.flight.x, closeTo(game.space.flight.x, 0.01));
      expect(restored.visitedSystems, contains(Galaxy.arrivalId));
      expect(restored.systemStates.keys, contains(Galaxy.tutorialId));
      expect(restored.inventory.count(Resource.credits), GalaxyStart.credits);
    });

    test('Allianz-Stationen: die Rolle bestimmt Markt, Treibstoff und Sortiment (Etappe 2)', () async {
      final game = await gameAfterFault();
      game.jumpToSystem('castor');
      game.inventory.add(Resource.credits, 5000);
      final garrison = game.space.system.stations.firstWhere((s) => s.role == 'military');
      placeShipNear(game, garrison.id);
      expect(game.spaceInteract(), isTrue);
      expect(game.space.dockedAt, garrison.id);
      expect(game.stationMenu!.title, startsWith('Garnison'));
      expect(game.outfitter.modules.map((m) => m.id), contains('railgun_s1'));
      expect(game.outfitter.hullsForSale.map((h) => h.id), ['falke']);
      expect(game.buyModule('railgun_s1'), isTrue);
      game.undock();

      final trade = game.space.system.stations.firstWhere((s) => s.role == 'trade');
      placeShipNear(game, trade.id);
      game.spaceInteract();
      expect(game.space.dockedAt, trade.id);
      expect(game.buyModule('railgun_s1'), isFalse);
      expect(game.outfitter.modules.map((m) => m.id), contains('cargo_s1'));
      // Preise weichen je Station ab — Handel zwischen Systemen lohnt sich.
      final market = game.dockedMarket!;
      expect(market.sells, isNot(equals(stationMarketFor('trading-station').sells)));
      for (final resource in market.buys.keys) {
        if (market.sells[resource] case final sell?) expect(market.buys[resource]!, lessThan(sell));
      }
    });

    test('freie Systeme: verfallene Stationen mit teurem Treibstoff', () async {
      final game = await gameAfterFault();
      game.jumpToSystem('kessel');
      final derelict = game.space.system.stations.first;
      expect(derelict.role, 'derelict');
      placeShipNear(game, derelict.id);
      game.spaceInteract();
      expect(game.fuelPriceHere, greaterThan(stationFuelPriceFor('trading-station')));
      expect(game.outfitter.modules.every((m) => moduleById(m.id)!.tier == 1), isTrue);
    });
  });

  group('Brüchige Infrastruktur (Etappe 3)', () {
    Future<VoidTraderGame> gameInFreeSystem(bool Function(VoidTraderGame game) wanted) async {
      final game = await gameInSpace();
      for (final info in game.galaxy.systems.where((s) => s.zone == SystemZone.free)) {
        game.jumpToSystem(info.id);
        if (wanted(game)) return game;
      }
      fail('kein passendes freies System');
    }

    void placeAt(VoidTraderGame game, LaneExit exit, TradeLane lane, int direction) {
      final angle = lane.angleAt(exit.s);
      game.space.flight
        ..x = exit.x
        ..y = exit.y
        ..vx = 0
        ..vy = 0
        ..angle = direction > 0 ? angle : angle + 3.14159;
    }

    test('ausgefallener Ausstieg: kein Einstieg, Reparatur mit Material aus dem Frachtraum', () async {
      final game = await gameInFreeSystem((g) => g.space.network.brokenExits.isNotEmpty);
      final network = game.space.network;
      final key = network.brokenExits.first;
      final lane = network.lane(key.split('@').first)!;
      final exit = lane.exits[int.parse(key.split('@').last)];
      placeAt(game, exit, lane, 1);
      expect(game.space.boardingOption, isNull);
      expect(game.spaceInteractionHint, contains('reparieren'));
      game.ship.cargo.remove(Resource.ingot, game.ship.cargo.count(Resource.ingot));
      expect(game.spaceInteract(), isFalse);
      expect(game.feedbackMessage.value, contains('fehlt'));
      game.ship.cargo
        ..add(Resource.ingot, 3)
        ..add(Resource.component, 2);
      expect(game.spaceInteract(), isTrue);
      expect(network.brokenExits, isNot(contains(key)));
      expect(game.ship.cargo.count(Resource.ingot), 0);
      if (!network.nodeBroken(exit.node)) expect(game.space.boardingOption, isNotNull);

      // Die Reparatur übersteht Speichern und Laden.
      final save = SaveGame.capture(game);
      final restored = await loadedGameAtOrigin();
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.space.system.id, game.space.system.id);
      expect(restored.space.network.brokenExits, isNot(contains(key)));
    });

    test('Fahrt endet vor einer Unterbrechung', () async {
      late TradeLane lane;
      late LaneExit start;
      late LaneExit stop;
      await gameInFreeSystem((g) {
        final network = g.space.network;
        for (final key in network.brokenSegments) {
          final candidate = network.lane(key.split('@').first);
          if (candidate is! RingLane) continue;
          final i = int.parse(key.split('@').last);
          final n = candidate.exits.length;
          final a = candidate.exits[(i - 2) % n], b = candidate.exits[(i - 1) % n], c = candidate.exits[i];
          if ([a, b, c].any((e) => network.nodeBroken(e.node))) continue;
          if (network.segmentBroken(candidate, a, 1) || network.segmentBroken(candidate, b, 1)) continue;
          lane = candidate;
          start = a;
          stop = c;
          return true;
        }
        return false;
      }).then((game) {
        placeAt(game, start, lane, 1);
        expect(game.spaceInteract(), isTrue);
        expect(game.space.laneTravel!.stopAt, stop.s);
        for (var i = 0; i < 600 && game.space.inLane; i++) {
          fly(game, 0.1);
        }
        expect(game.space.inLane, isFalse);
        expect(Vector2(stop.x, stop.y).distanceTo(Vector2(game.space.flight.x, game.space.flight.y)), lessThan(150));
        expect(game.feedbackMessage.value, contains('unterbrochen'));
      });
    });
  });

  group('Sprungantrieb und unerkundete Systeme (Etappe 4)', () {
    Future<VoidTraderGame> gameWithDrive() async {
      final game = await gameInSpace();
      game.jumpToSystem('kessel');
      game.loadout.slots[game.loadout.slots.indexOf('mining_s1')] = 'jumpdrive_s1';
      game.applyLoadout();
      game.research.grantModuleTech(TechId.jumpDrive);
      return game;
    }

    void leaveWell(VoidTraderGame game) {
      final r = game.gravityWellRadius + 200;
      game.space.flight
        ..x = 0
        ..y = -r
        ..vx = 0
        ..vy = 0;
    }

    test('ohne Antrieb kein Sprung', () async {
      final game = await gameInSpace();
      game.jumpToSystem('kessel');
      expect(game.selectJumpTarget('vesta'), isFalse);
      expect(game.feedbackMessage.value, contains('Sprungantrieb'));
    });

    test('Sprung ins Unerkundete: Schwerefeld verlassen, laden, Treibstoff, Ankunft am Rand', () async {
      final game = await gameWithDrive();
      final target = game.jumpTargetsInRange.firstWhere((s) => s.zone == SystemZone.unexplored && game.hyperspaceUsable(game.hyperspace.densityOf(s)));
      game.space.flight
        ..x = 0
        ..y = -500;
      expect(game.selectJumpTarget(target.id), isTrue);
      expect(game.jumpCharging, isFalse, reason: 'im Schwerefeld');
      expect(game.spaceInteractionHint, contains('Schwerefeld'));
      expect(game.startJump(), isFalse);

      leaveWell(game);
      final fuel = game.ship.cargo.count(Resource.fuel);
      final cost = game.jumpFuelTo(target);
      final charge = game.jumpChargeHere;
      final jumps = game.research.stat(StatId.hyperJumps);
      expect(game.startJump(), isTrue);
      expect(game.ship.cargo.count(Resource.fuel), fuel - cost);
      fly(game, charge + 0.5);
      expect(game.space.system.id, target.id);
      expect(game.research.stat(StatId.hyperJumps), jumps + 1);
      expect(game.currentGalaxySystem.zone, SystemZone.unexplored);
      expect(game.feedbackMessage.value, contains('unerkundet'));
      expect(game.space.system.stations, isEmpty);
      expect(game.visitedSystems, contains(target.id));
      final r = Vector2(game.space.flight.x, game.space.flight.y).length;
      expect(r, closeTo(game.gravityWellRadius + 400, 1));

      // Die Karte zeigt nur, was das Radar gesehen hat.
      fly(game, 1);
      final mapped = game.mappedSystem.bodies.length;
      expect(mapped, lessThan(game.space.system.bodies.length));
      expect(game.mappedSystem.bodies.any((b) => b.type == CelestialBodyType.star), isTrue);
    });

    test('Sprungziel auf der Galaxiekarte nur in Reichweite', () async {
      final game = await gameWithDrive();
      final far = game.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored && !game.jumpTargetsInRange.contains(s));
      expect(game.selectJumpTarget(far.id), isFalse);
      expect(game.feedbackMessage.value, contains('außerhalb'));
    });
  });

  group('Antriebsforschung und Hyperraum (20.12.2026)', () {
    Future<VoidTraderGame> gameWithDrive({bool researched = true}) async {
      final game = await gameInSpace();
      game.jumpToSystem('kessel');
      game.loadout.slots[game.loadout.slots.indexOf('mining_s1')] = 'jumpdrive_s1';
      game.applyLoadout();
      if (researched) game.research.grantModuleTech(TechId.jumpDrive);
      final r = game.gravityWellRadius + 200;
      game.space.flight
        ..x = 0
        ..y = -r;
      return game;
    }

    GalaxySystem usableTarget(VoidTraderGame game) =>
        game.jumpTargetsInRange.firstWhere((s) => game.hyperspaceUsable(game.hyperspace.densityOf(s)));

    void setDensity(VoidTraderGame game, GalaxySystem a, GalaxySystem b, double density) {
      for (final cell in HyperspaceField.cellsAlong(a.x, a.y, b.x, b.y)) {
        game.hyperspace.density[cell] = density;
      }
    }

    test('ohne Forschung arbeitet der Sprungantrieb nicht', () async {
      final game = await gameWithDrive(researched: false);
      expect(game.jumpDrive, isNull);
      expect(game.lockedJumpDrive?.id, 'jumpdrive_s1');
      expect(game.selectJumpTarget(game.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored).id), isFalse);
      expect(game.feedbackMessage.value, contains('Forschung „Sprungantrieb“'));
      game.research.grantModuleTech(TechId.jumpDrive);
      expect(game.jumpDrive?.id, 'jumpdrive_s1');
    });

    test('Mk II braucht die Sprungkalibrierung, der Hyperraumantrieb seine Forschung', () {
      expect(techUnlockingModule('jumpdrive_s1'), TechId.jumpDrive);
      expect(techUnlockingModule('jumpdrive_m1'), TechId.jumpCalibration);
      expect(techUnlockingModule('hyperdrive_m1'), TechId.hyperDrive);
      final research = ResearchState()..grantModuleTech(TechId.hyperDrive);
      expect(research.researched, {TechId.jumpDrive, TechId.jumpCalibration, TechId.hyperDrive});
    });

    test('aus einem Hyperraumloch gelingt kein Sprung, in eines hinein auch nicht', () async {
      final game = await gameWithDrive();
      final target = usableTarget(game);
      game.hyperspace.density[HyperspaceField.cellOf(game.currentGalaxySystem.x, game.currentGalaxySystem.y)] = 0.1;
      expect(game.selectJumpTarget(target.id), isFalse);
      expect(game.feedbackMessage.value, contains('kaum Hyperraum'));
      expect(game.jumpCharging, isFalse);

      final other = await gameWithDrive();
      final hole = usableTarget(other);
      other.hyperspace.density[HyperspaceField.cellOf(hole.x, hole.y)] = 0.1;
      expect(other.selectJumpTarget(hole.id), isFalse);
      expect(other.feedbackMessage.value, contains('Hyperraumloch'));
    });

    test('Hyperraumantrieb springt noch aus dünnem Hyperraum', () async {
      final game = await gameWithDrive();
      // Nur die Antriebswahl zählt hier, nicht die Slotgröße.
      game.loadout.slots[game.loadout.slots.indexOf('jumpdrive_s1')] = 'hyperdrive_m1';
      expect(game.jumpDrive, isNull, reason: 'ohne Forschung');
      game.research.grantModuleTech(TechId.hyperDrive);
      expect(game.jumpDrive?.id, 'hyperdrive_m1');
      expect(game.hyperspaceUsable(0.1), isTrue);
      expect(game.hyperspaceUsable(0.05), isFalse);
    });

    test('Hyperraum-Straße: kürzer laden, weniger Treibstoff, weiter springen', () async {
      final game = await gameWithDrive();
      final here = game.currentGalaxySystem;
      final target = usableTarget(game);
      setDensity(game, here, target, 1);
      expect(game.jumpFuelTo(target), game.jumpDrive!.jumpFuel);
      expect(game.jumpChargeHere, closeTo(game.jumpDrive!.jumpCharge, 1e-9));

      setDensity(game, here, target, 2.5);
      expect(game.jumpFuelTo(target), lessThan(game.jumpDrive!.jumpFuel));
      expect(game.jumpChargeHere, lessThan(game.jumpDrive!.jumpCharge * 0.5));
      expect(game.jumpRangeTo(target), closeTo(game.jumpDrive!.jumpRange * 1.5, 1e-9));

      setDensity(game, here, target, 0.5);
      game.hyperspace.density[HyperspaceField.cellOf(here.x, here.y)] = 1;
      expect(game.jumpFuelTo(target), greaterThan(game.jumpDrive!.jumpFuel));
      expect(game.jumpRangeTo(target), game.jumpDrive!.jumpRange, reason: 'dünner Hyperraum kürzt die Reichweite nicht');
    });

    test('der Sprung zählt als Verkehr, Tage formen das Feld, alles im Spielstand', () async {
      final game = await gameWithDrive();
      final target = usableTarget(game);
      final total = game.hyperspace.total;
      final road = HyperspaceField.cellsAlong(game.currentGalaxySystem.x, game.currentGalaxySystem.y, target.x, target.y);
      final before = road.fold(0.0, (s, c) => s + game.hyperspace.traffic[c]);
      expect(game.selectJumpTarget(target.id), isTrue);
      fly(game, game.space.jumpCharge + 0.5);
      expect(game.space.system.id, target.id);
      expect(road.fold(0.0, (s, c) => s + game.hyperspace.traffic[c]), greaterThan(before + road.length - 0.01));

      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds);
      fly(game, 0.1);
      expect(game.hyperspace.total, closeTo(total, 1e-6));

      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
      final restored = await loadedGameAtOrigin();
      restored.launched = true;
      SaveGame.restore(restored, json);
      for (var i = 0; i < game.hyperspace.density.length; i++) {
        expect(restored.hyperspace.density[i], closeTo(game.hyperspace.density[i], 0.001));
      }
      expect(restored.research.isResearched(TechId.jumpDrive), isTrue);
    });

    test('alte Spielstände: eingebauter Antrieb bringt seine Forschung mit', () async {
      final game = await gameWithDrive(researched: false);
      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
      (json['space'] as Map).remove('hyperspace');
      final restored = await loadedGameAtOrigin();
      restored.launched = true;
      SaveGame.restore(restored, json);
      expect(restored.research.isResearched(TechId.jumpDrive), isTrue);
      expect(restored.research.stat(StatId.systemsVisited), greaterThanOrEqualTo(1));
      expect(restored.jumpDrive?.id, 'jumpdrive_s1');
    });

    test('besuchte Systeme zählen für den Meilenstein', () async {
      final game = await gameInSpace();
      final before = game.research.stat(StatId.systemsVisited);
      game.jumpToSystem('vesta');
      game.jumpToSystem('kessel');
      game.jumpToSystem('vesta');
      expect(game.research.stat(StatId.systemsVisited), before + 2);
    });
  });

  group('Bauen im All (Etappe 5)', () {
    void fill(VoidTraderGame game, Map<Resource, int> cost, {double share = 1}) {
      for (final e in cost.entries) {
        game.ship.cargo.add(e.key, (e.value * share).ceil());
      }
    }

    SpaceBuildOption option(VoidTraderGame game, ConstructionKind kind, {String? target}) =>
        game.spaceBuildOptions.firstWhere((o) => o.kind == kind && (target == null || o.target == target));

    test('im Tutorial-System wird im All nicht gebaut', () async {
      final game = await gameInSpace();
      expect(game.spaceBuildOptions.every((o) => o.blocker != null), isTrue);
    });

    test('Handelsposten: Baustelle, Lieferung in zwei Flügen, Andocken, Spielstand', () async {
      final game = await gameInSpace();
      game.jumpToSystem('vesta');
      game.space.flight
        ..x = 0
        ..y = -(game.gravityWellRadius + 300);
      final station = option(game, ConstructionKind.station);
      expect(station.blocker, isNull);
      fill(game, station.cost, share: 0.5);
      expect(game.placeConstruction(station), isTrue);
      expect(game.constructionSites, hasLength(1));
      expect(game.constructionSites.single.progress, closeTo(0.5, 0.05));
      expect(game.spaceInteractionHint, contains('Baustelle'));
      fill(game, station.cost);
      expect(game.spaceInteract(), isTrue);
      expect(game.constructionSites, isEmpty);
      final built = game.space.system.stations.firstWhere((b) => b.role == 'frontier');
      expect(built.id, contains(game.playerId));
      placeShipNear(game, built.id);
      game.spaceInteract();
      expect(game.space.dockedAt, built.id);
      expect(game.fuelPriceHere, 5);

      final save = SaveGame.capture(game);
      final restored = await loadedGameAtOrigin();
      SaveGame.restore(restored, Map<String, dynamic>.from(save));
      expect(restored.space.system.stations.map((b) => b.id), contains(built.id));
      expect(restored.constructions.single.ownerId, game.playerId);
    });

    test('Ringbahnen im Unerkundeten: zwei Ringe, dazwischen Speichen', () async {
      final game = await gameInSpace();
      final ux = game.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored);
      game.jumpToSystem(ux.id);
      expect(game.space.network.lanes, isEmpty);
      final built = <double>[];
      for (var r = 1600.0; r < game.space.system.boundaryRadius - 2500 && built.length < 2; r += 150) {
        game.space.flight
          ..x = 0
          ..y = -r;
        final ring = option(game, ConstructionKind.ring);
        if (ring.blocker != null) continue;
        fill(game, ring.cost);
        expect(game.placeConstruction(ring), isTrue);
        built.add(r);
      }
      expect(built, hasLength(2));
      expect(game.space.system.laneRings, hasLength(2));
      expect(game.space.network.lanes.whereType<SpokeLane>(), hasLength(4));
    });

    test('Sternentor in ein besuchtes System: Baustelle am Rand, Gegenstück, Sprung hin und zurück', () async {
      final game = await gameInSpace();
      game.jumpToSystem('kessel');
      final kessel = game.galaxy.system('kessel')!;
      final target = game.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored && s.distanceTo(kessel) <= VoidTraderSpaceBuild.gateSpan);
      expect(game.spaceBuildOptions.any((o) => o.target == target.id), isFalse, reason: 'noch nicht besucht');
      game.visitedSystems.add(target.id);
      final gate = option(game, ConstructionKind.gate, target: target.id);
      expect(game.placeConstruction(gate), isTrue);
      final site = game.constructionSites.single;
      game.space.flight
        ..x = site.x
        ..y = site.y;
      fill(game, gate.cost, share: 0.5);
      game.spaceInteract();
      expect(game.constructionSites, hasLength(1));
      fill(game, gate.cost);
      game.spaceInteract();
      expect(game.galaxy.linked('kessel', target.id), isTrue);
      final built = game.space.system.bodies.firstWhere((b) => b.leadsTo == target.id);
      placeShipNear(game, built.id);
      expect(game.spaceInteract(), isTrue);
      expect(game.space.system.id, target.id);
      expect(game.space.system.bodies.where((b) => b.leadsTo == 'kessel'), hasLength(1));
    });
  });

  group('Mehrspieler-Grundlage (Etappe 6)', () {
    test('jeder Spieler hat eine eigene Kennung, die im Spielstand bleibt', () async {
      final a = await gameInSpace();
      final b = await gameInSpace();
      expect(a.playerId, isNot(b.playerId));
      expect(a.playerId, hasLength(12));
      final restored = await loadedGameAtOrigin();
      SaveGame.restore(restored, Map<String, dynamic>.from(SaveGame.capture(a)));
      expect(restored.playerId, a.playerId);
    });

    test('Bauten eines anderen Spielers übernehmen: Station und Tor erscheinen, doppelt zählt nicht', () async {
      final a = await gameInSpace();
      a.jumpToSystem('kessel');
      a.space.flight
        ..x = 0
        ..y = -(a.gravityWellRadius + 300);
      final stationOption = a.spaceBuildOptions.firstWhere((o) => o.kind == ConstructionKind.station);
      for (final e in stationOption.cost.entries) {
        a.ship.cargo.add(e.key, e.value);
      }
      a.placeConstruction(stationOption);
      final ux = a.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored && s.distanceTo(a.galaxy.system('kessel')!) <= VoidTraderSpaceBuild.gateSpan);
      a.visitedSystems.add(ux.id);
      final gateOption = a.spaceBuildOptions.firstWhere((o) => o.target == ux.id);
      a.placeConstruction(gateOption);
      final site = a.constructionSites.single;
      a.space.flight
        ..x = site.x
        ..y = site.y;
      for (final e in gateOption.cost.entries) {
        a.ship.cargo.add(e.key, e.value);
      }
      a.spaceInteract();
      final export = a.exportConstructions();
      expect(export, hasLength(2));

      final b = await gameInSpace();
      b.jumpToSystem('kessel');
      expect(b.galaxy.linked('kessel', ux.id), isFalse);
      expect(b.importConstructions(export), 2);
      expect(b.galaxy.linked('kessel', ux.id), isTrue);
      expect(b.space.system.stations.map((s) => s.name), contains('Handelsposten von ${a.playerId.substring(0, 6)}'));
      expect(b.space.system.bodies.where((g) => g.leadsTo == ux.id), hasLength(1));
      expect(b.importConstructions(export), 0);
      expect(b.exportConstructions(), isEmpty, reason: 'fremde Bauten lädt B nicht wieder hoch');
    });
  });

  group('Erkundungssatelliten (20.12.2026)', () {
    Future<VoidTraderGame> gameWithSatellite({bool researched = true, int count = 1}) async {
      final game = await gameInSpace();
      game.jumpToSystem('kessel');
      if (researched) game.research.unlockAll();
      game.ship.cargo.add(Resource.satellite, count);
      return game;
    }

    GalaxySystem target(VoidTraderGame game) => game.galaxy.systems.firstWhere(
      (s) =>
          s.zone == SystemZone.unexplored &&
          game.satelliteBlocker(s.id) == null &&
          !SatelliteNetwork.hideouts(game.galaxy).contains(s.id),
    );

    void passDay(VoidTraderGame game) {
      game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds);
      fly(game, 0.05);
    }

    test('ohne Forschung oder Satellit an Bord startet keiner', () async {
      final locked = await gameWithSatellite(researched: false);
      final id = locked.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored).id;
      expect(locked.launchSatellite(id), isFalse);
      expect(locked.feedbackMessage.value, contains('Forschung „Erkundungssatelliten“'));

      final empty = await gameWithSatellite(count: 0);
      expect(empty.satelliteBlocker('vesta'), contains('Kein Satellit an Bord'));
      expect(techFor(TechId.satellites).unlocksRecipes, ['satellite']);
      expect(stationProfileFor('x', role: 'research').market.sells[Resource.satellite], isNotNull);
    });

    test('springt selbst, deckt das System nach und nach auf, der Scan geht aus der Ferne', () async {
      final game = await gameWithSatellite();
      final goal = target(game);
      expect(game.launchSatellite(goal.id), isTrue);
      expect(game.satellitesAboard, 0);
      expect(game.launchSatellite(goal.id), isFalse, reason: 'dort ist schon einer');
      final sat = game.satellites.satellites.single;
      expect(sat.status, SatelliteStatus.travelling);
      while (game.currentDay < sat.arrivalDay) {
        passDay(game);
      }
      expect(sat.status, SatelliteStatus.active);
      final intel = game.satellites.intel[goal.id]!;
      expect(intel.seen.length, SatelliteNetwork.observationsPerDay);
      final total = game.intelSystem(goal.id).bodies.length;
      expect(total, lessThan(game.buildSystem(goal.id).bodies.length));
      expect(game.intelSummary(goal.id), contains('Satellit funkt'));

      // Ein paar Tage später ist mehr bekannt, aber nicht alles gleich alt.
      for (var i = 0; i < 6 && sat.status == SatelliteStatus.active; i++) {
        passDay(game);
      }
      expect(game.intelSystem(goal.id).bodies.length, greaterThan(total));
      expect(intel.seen.values.toSet().length, greaterThan(1));

      final scanned = intel.scanned.keys.firstOrNull;
      if (scanned != null) {
        game.openIntelScan(goal.id, scanned);
        expect(game.planetScan.value?.body.id, scanned);
        expect(game.foundingBlocker(game.planetScan.value!.body), isNotNull, reason: 'gründen nur vor Ort');
      }

      // Bei der Ankunft steht schon auf der Karte, was der Satellit kennt.
      game.jumpToSystem(goal.id);
      expect(game.space.seenBodies, containsAll(intel.seen.keys));
    });

    test('Satellit verstummt im unerkundeten Raum irgendwann, Daten bleiben', () async {
      final game = await gameWithSatellite();
      final goal = target(game);
      game.launchSatellite(goal.id);
      final sat = game.satellites.satellites.single;
      for (var i = 0; i < 400 && sat.status != SatelliteStatus.lost; i++) {
        passDay(game);
      }
      expect(sat.status, SatelliteStatus.lost);
      expect(game.intelSummary(goal.id), contains('verstummt'));
      final frozen = Map.of(game.satellites.intel[goal.id]!.seen);
      expect(frozen, isNotEmpty);
      for (var i = 0; i < SatelliteNetwork.staleDays; i++) {
        passDay(game);
      }
      expect(game.satellites.intel[goal.id]!.seen, frozen, reason: 'der Stand friert ein');
      expect(game.staleIntel(goal.id), frozen.keys.toSet());
      // Danach darf ein neuer Satellit hin.
      game.ship.cargo.add(Resource.satellite, 1);
      expect(game.satelliteBlocker(goal.id), isNull);
    });

    test('Spielstand: Satelliten und Aufklärung bleiben erhalten', () async {
      final game = await gameWithSatellite();
      final goal = target(game);
      game.launchSatellite(goal.id);
      final sat = game.satellites.satellites.single;
      while (game.currentDay <= sat.arrivalDay) {
        passDay(game);
      }
      final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
      final restored = await loadedGameAtOrigin();
      restored.launched = true;
      SaveGame.restore(restored, json);
      expect(restored.satellites.satellites.single.status, sat.status);
      expect(restored.satellites.intel[goal.id]!.seen, game.satellites.intel[goal.id]!.seen);
    });

    test('Galaxiekarte: erster Tipp wählt aus, zweiter auf ein erreichbares System setzt das Sprungziel', () async {
      final game = await gameWithSatellite();
      game.loadout.slots[game.loadout.slots.indexOf('mining_s1')] = 'jumpdrive_s1';
      game.applyLoadout();
      final r = game.gravityWellRadius + 200;
      game.space.flight
        ..x = 0
        ..y = -r;
      final reachable = game.jumpTargetsInRange.firstWhere((s) => game.hyperspaceUsable(game.hyperspace.densityOf(s)));
      game.selectGalaxySystem(reachable.id);
      expect(game.galaxySelection.value, reachable.id);
      expect(game.space.jumpTarget, isNull);
      game.selectGalaxySystem(reachable.id);
      expect(game.space.jumpTarget, reachable.id);
    });
  });
}
