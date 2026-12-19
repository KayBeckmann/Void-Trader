import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Gemeinsame Helfer der Kolonie-Tests (Roadmap Kolonie 19.12.2026).

Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

/// Ein Spiel im All des Systems [systemId], gestartet vom eigenen Landepad.
Future<VoidTraderGame> gameInSystem(String systemId) async {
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
  game.jumpToSystem(systemId);
  return game;
}

void placeShipNear(VoidTraderGame game, CelestialBody body) {
  game.space.flight
    ..x = body.x
    ..y = body.y + body.radius + 40
    ..vx = 0
    ..vy = 0;
}

CelestialBody firstColonizable(VoidTraderGame game) =>
    game.space.system.bodies.firstWhere((b) => b.type == CelestialBodyType.planet && VoidTraderColony.colonizable(b));

void dockAt(VoidTraderGame game, String role) {
  final station = game.space.system.stations.firstWhere((s) => s.role == role);
  placeShipNear(game, station);
  expect(game.spaceInteract(), isTrue);
  expect(game.space.dockedAt, station.id);
}

/// Ein ganzer Spieltag vergeht.
void nextDay(VoidTraderGame game) {
  game.dayNightCycle.update(game.dayNightCycle.dayLengthSeconds);
  game.update(0.001);
}

/// Gründet in einem freien System eine Kolonie und steht danach dort.
Future<(VoidTraderGame, CelestialBody)> foundedColony() async {
  final game = await gameInSystem('kessel');
  final body = firstColonizable(game);
  game.ship.cargo.add(Resource.colonyKit, 1);
  placeShipNear(game, body);
  expect(game.foundColony(body), isTrue, reason: game.feedbackMessage.value);
  return (game, body);
}

/// Tauscht einen Frachtraum gegen das Passagiermodul [moduleId].
void installCabin(VoidTraderGame game, [String moduleId = 'cabin_s1']) {
  final index = game.loadout.slots.indexOf('cargo_s1');
  game.loadout.slots[index] = moduleId;
  game.applyLoadout();
}
