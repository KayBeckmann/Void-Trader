import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Waffen, Schild und Drohnen (Weltraum-Roadmap 29.11.2026, Etappe 4).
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

  void run(VoidTraderGame game, double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      game.update(1 / 30);
    }
  }

  /// Schiff vor eine Zielscheibe stellen, Nase darauf.
  CombatTarget aimAtBuoy(VoidTraderGame game, {double distance = 200}) {
    final buoy = game.space.combat!.targets.firstWhere((t) => t.kind == TargetKind.buoy);
    game.space.flight
      ..x = buoy.x
      ..y = buoy.y + distance
      ..vx = 0
      ..vy = 0
      ..angle = 0;
    return buoy;
  }

  group('Laser und Railgun', () {
    test('der Start-Laser trifft die Zielscheibe vor der Nase und zerstört sie', () async {
      final game = await gameInSpace();
      final buoy = aimAtBuoy(game);
      game.space.firing = true;
      run(game, 0.3);
      expect(buoy.hp, lessThan(buoy.maxHp));
      expect(game.space.laserFlashes.isNotEmpty || game.space.explosions.isNotEmpty, isTrue);
      run(game, 2.5);
      expect(game.space.targetsDestroyed, greaterThanOrEqualTo(1));
      expect(game.feedbackMessage.value, contains('Zielscheibe'));
    });

    test('außer Reichweite trifft der Laser nicht', () async {
      final game = await gameInSpace();
      final buoy = aimAtBuoy(game, distance: 900);
      game.space.firing = true;
      run(game, 1);
      expect(buoy.hp, buoy.maxHp);
    });

    test('die Railgun verschießt ein Projektil mit großer Reichweite', () async {
      final game = await gameInSpace();
      game.loadout.slots[3] = 'railgun_s1';
      final buoy = aimAtBuoy(game, distance: 900);
      game.space.firing = true;
      run(game, 0.6);
      expect(buoy.hp, lessThan(buoy.maxHp));
    });

    test('ohne Waffe gibt es einen Hinweis', () async {
      final game = await gameInSpace();
      game.loadout.slots[2] = null;
      game.space.firing = true;
      run(game, 0.2);
      expect(game.feedbackMessage.value, contains('Keine Waffe'));
    });

    test('F im All hält das Feuer, die Figur bekommt nichts davon mit', () async {
      final game = await gameInSpace();
      final component = game.spaceWorld;
      expect(component, isNotNull);
      // Tastatur geht über ShipComponent; hier reicht der Zustand.
      game.space.firing = true;
      expect(game.player.isActive!(), isFalse);
    });
  });

  group('Raketen', () {
    test('ohne Werfer keine Rakete; mit Werfer und Magazin fliegt sie und trifft', () async {
      final game = await gameInSpace();
      expect(game.fireMissile(), isFalse);
      expect(game.feedbackMessage.value, contains('Kein Raketenwerfer'));

      game.loadout.slots[3] = 'launcher_s1';
      expect(game.fireMissile(), isFalse);
      expect(game.feedbackMessage.value, contains('Keine'));

      game.missileAmmo['standard'] = 3;
      final buoy = aimAtBuoy(game, distance: 300);
      expect(game.fireMissile(), isTrue);
      expect(game.missileAmmo['standard'], 2);
      expect(game.fireMissile(), isFalse, reason: 'Werfer lädt nach');
      run(game, 1);
      expect(buoy.hp, lessThan(buoy.maxHp));
    });

    test('T wechselt den Raketentyp; Suchkopfraketen treffen auch schräg', () async {
      final game = await gameInSpace();
      game.loadout.slots[3] = 'launcher_s1';
      game.missileAmmo['seeker'] = 2;
      game.spaceWorld.onAction(LogicalKeyboardKey.keyT);
      expect(game.selectedMissile, 'seeker');
      final buoy = aimAtBuoy(game, distance: 300);
      game.space.flight.angle = 0.5; // schräg daneben
      expect(game.fireMissile(), isTrue);
      run(game, 2);
      expect(buoy.hp, lessThan(buoy.maxHp));
    });

    test('Raketen kauft man an Stationen und baut man in der Werft', () async {
      final game = await gameInSpace();
      expect(game.buyMissiles('standard', 5), isFalse);
      final station = game.space.system.body('trading-station')!;
      game.space.flight
        ..x = station.x
        ..y = station.y + station.radius + 40;
      game.spaceInteract();
      game.inventory.add(Resource.credits, 1000);
      expect(game.buyMissiles('cluster', 5), isTrue);
      expect(game.missileAmmo['cluster'], 5);
      expect(game.buyMissiles('cluster', 100), isTrue);
      expect(game.missileAmmo['cluster'], missileMagazine);
      expect(game.buyMissiles('cluster', 1), isFalse);

      final village = await loadedGameAtOrigin();
      village.simulationWorld.placeBuildingAt(2, 0, vt_world.ZLevel.surface, BuildingType.shipyard);
      village.registerBuilding(BuildingType.shipyard, 2, 0, vt_world.ZLevel.surface);
      placeFueledGenerator(village, 6, 0);
      village.player.position = tileCenter(2, 2);
      missileById('seeker')!.buildCost.forEach(village.inventory.add);
      expect(village.craftMissiles('seeker'), isTrue);
      expect(village.missileAmmo['seeker'], 5);
    });
  });

  group('Schild', () {
    test('ein Zusammenstoß kostet Schild, nie Rumpf; der Schild lädt nach', () async {
      final game = await gameInSpace();
      expect(game.space.shield, 40);
      final home = game.space.system.homePlanet;
      game.space.flight
        ..x = home.x
        ..y = home.y - home.radius - 20
        ..vy = 200
        ..angle = math.pi;
      run(game, 0.1);
      expect(game.space.shield, lessThan(40));
      expect(game.shipStats.hullPoints, 100);
      game.space.flight
        ..x = home.x + 2000
        ..y = home.y;
      run(game, 4);
      expect(game.space.shield, 40);
    });
  });

  group('Drohnenbucht', () {
    Future<VoidTraderGame> prospektor() async {
      final game = await gameInSpace();
      game.loadout.changeHull(hullById('prospektor')!);
      game.loadout.slots[10] = 'dronebay_m1';
      game.applyLoadout();
      return game;
    }

    test('ohne Bucht keine Drohnen', () async {
      final game = await gameInSpace();
      game.cycleDroneMode();
      expect(game.feedbackMessage.value, contains('Keine Drohnenbucht'));
      expect(game.space.droneMode, SpaceDroneMode.docked);
    });

    test('Bergbau-Drohnen bauen Asteroiden ab und bringen die Ausbeute an Bord', () async {
      final game = await prospektor();
      final asteroid = game.space.asteroids.first;
      game.space.flight
        ..x = asteroid.x + 150
        ..y = asteroid.y;
      game.cycleDroneMode();
      expect(game.space.droneMode, SpaceDroneMode.mining);
      run(game, 1);
      expect(game.space.drones.length, 2);
      run(game, 20);
      expect(game.ship.cargoUsed, greaterThan(0));
    });

    test('Kampfdrohnen greifen Übungsziele an; G fährt sie wieder ein', () async {
      final game = await prospektor();
      aimAtBuoy(game, distance: 300);
      game.cycleDroneMode();
      game.cycleDroneMode();
      expect(game.space.droneMode, SpaceDroneMode.combat);
      run(game, 8);
      expect(game.space.combat!.targets.any((t) => t.hp < t.maxHp || !t.alive), isTrue);
      game.cycleDroneMode();
      run(game, 6);
      expect(game.space.drones, isEmpty);
    });
  });

  test('Magazin und gewählter Raketentyp überstehen Speichern/Laden', () async {
    final game = await gameInSpace();
    game.missileAmmo['seeker'] = 7;
    game.selectedMissile = 'seeker';
    final save = SaveGame.capture(game);
    final restored = await loadedGameAtOrigin();
    restored.inventory
      ..add(Resource.stone, 8)
      ..add(Resource.ore, 4)
      ..add(Resource.component, 2);
    SaveGame.restore(restored, Map<String, dynamic>.from(save));
    expect(restored.missileAmmo['seeker'], 7);
    expect(restored.selectedMissile, 'seeker');
  });
}
