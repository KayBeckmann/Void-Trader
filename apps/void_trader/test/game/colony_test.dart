import 'dart:convert';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'test_game.dart';

/// Eigene Kolonien (Roadmap Kolonie 19.12.2026, Etappe 1): Planetenscan,
/// Kolonie-Kit, Allianz-Zuweisung, Gründung auf einem ganzen Planeten.
void main() {
  const z = vt_world.ZLevel.surface;
  Vector2 tileCenter(int x, int y) => Vector2((x + 0.5) * VoidTraderGame.tileSize, (y + 0.5) * VoidTraderGame.tileSize);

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

  test('Planetenscan: Karte über den ganzen Umfang, Biom, Gefahr und Status', () async {
    final game = await gameInSystem('kessel');
    final body = firstColonizable(game);
    placeShipNear(game, body);
    expect(game.scannableBody, isNotNull);
    game.setNavTarget(body.id);
    expect(game.scannableBody!.id, body.id);
    game.togglePlanetScan();
    final survey = game.planetScan.value!;
    expect(survey.body.id, body.id);
    expect(survey.mapWidth, vt_world.World.planetCircumference ~/ VoidTraderColony.surveyStep);
    expect(survey.map, hasLength(survey.mapWidth * survey.mapHeight));
    // Oben und unten liegen die Pole.
    expect(survey.map.first, vt_world.TileType.rockWall);
    expect(survey.map.last, vt_world.TileType.rockWall);
    expect(survey.biome, VoidTraderColony.colonyBiomeFor(body.kind));
    expect(survey.zone, SystemZone.free);
    expect(survey.danger, inInclusiveRange(2, 3));
    expect(survey.status, ColonySiteStatus.free);
    for (final share in [survey.water, survey.forest, survey.rock]) {
      expect(share, inInclusiveRange(0, 1));
    }
    game.togglePlanetScan();
    expect(game.planetScan.value, isNull);
  });

  test('ohne Planet in Radarreichweite gibt es keinen Scan', () async {
    final game = await gameInSystem('kessel');
    game.space.flight
      ..x = 0
      ..y = game.space.system.boundaryRadius - 50;
    game.space.navTargetId = null;
    expect(game.scannableBody, isNull);
    game.togglePlanetScan();
    expect(game.planetScan.value, isNull);
    expect(game.feedbackMessage.value, contains('Kein Planet'));
  });

  test('Kolonie-Kits gibt es an Allianz-Werften', () async {
    final game = await gameInSystem('vesta');
    game.inventory.add(Resource.credits, 5000 - game.inventory.count(Resource.credits));
    dockAt(game, 'trade');
    expect(game.colonyService!.kitPrice, isNull);
    expect(game.buyColonyKit(), isFalse);
    game.undock();
    dockAt(game, 'shipyard');
    expect(game.colonyService!.kitPrice, ColonyBalance.kitPrice);
    expect(game.buyColonyKit(), isTrue);
    expect(game.ship.cargo.count(Resource.colonyKit), 1);
    expect(game.inventory.count(Resource.credits), 5000 - ColonyBalance.kitPrice);
    expect(game.colonyService!.kitsAboard, 1);
  });

  test('freie Systeme haben keine Allianz-Verwaltung', () async {
    final game = await gameInSystem('kessel');
    final station = game.space.system.stations.first;
    placeShipNear(game, station);
    game.spaceInteract();
    expect(game.colonyService, isNull);
  });

  test('Allianz-Zuweisung: einmal je Spieler, nur dort ist im Allianz-Raum eine Kolonie erlaubt', () async {
    final game = await gameInSystem('vesta');
    dockAt(game, 'trade');
    final service = game.colonyService!;
    expect(service.offerName, isNotNull);
    expect(game.acceptAllianceAssignment(), isTrue);
    final contract = game.allianceContract!;
    expect(contract.systemId, 'vesta');
    expect(game.space.navTargetId, contract.bodyId);
    expect(game.acceptAllianceAssignment(), isFalse);
    expect(game.colonyService!.assignedName, isNotNull);

    final assigned = game.space.system.body(contract.bodyId)!;
    expect(game.colonySiteStatus(assigned), ColonySiteStatus.allianceAssigned);
    for (final other in game.space.system.bodies.where(VoidTraderColony.colonizable)) {
      if (other.id == assigned.id) continue;
      expect(game.colonySiteStatus(other), ColonySiteStatus.allianceRestricted, reason: other.id);
    }
    // Andere Spieler bekommen womöglich einen anderen Planeten, aber nie
    // einen Gasriesen oder Mond.
    expect(assigned.type, CelestialBodyType.planet);
  });

  test('Gründen braucht ein Kit an Bord und Landeweite', () async {
    final game = await gameInSystem('kessel');
    final body = firstColonizable(game);
    placeShipNear(game, body);
    expect(game.foundingBlocker(body), contains('Kolonie-Kit'));
    expect(game.foundColony(body), isFalse);
    game.ship.cargo.add(Resource.colonyKit, 1);
    game.space.flight.y += 2000;
    expect(game.foundingBlocker(body), contains('Landeweite'));
    placeShipNear(game, body);
    expect(game.foundingBlocker(body), isNull);
  });

  test('Gründung: ganzer Planet, Grundmodule, Startvorrat, Kit verbraucht', () async {
    final (game, body) = await foundedColony();
    expect(game.onExpedition, isTrue);
    final colony = game.expedition!;
    expect(colony.colony, isTrue);
    expect(game.isColony(body.id), isTrue);
    expect(game.colonies[body.id]!.systemId, 'kessel');
    expect(colony.world.wrapWidth, vt_world.World.planetCircumference);
    expect(colony.settlement.boundsRadius, isNull);
    expect(game.ship.cargo.count(Resource.colonyKit), 0);
    const pad = ExpeditionState.shipAnchor;
    expect(colony.world.buildingAt(pad.x, pad.y, z), BuildingType.landingPad);
    for (final module in ColonyBalance.modules) {
      expect(colony.world.buildingAt(pad.x + module.dx, pad.y + module.dy, z), module.type, reason: module.type.name);
      expect(colony.settlement.ownedBuildings, contains((x: pad.x + module.dx, y: pad.y + module.dy, z: z)));
    }
    final storage = game.storages.values.single;
    expect(storage.central, isTrue);
    for (final entry in ColonyBalance.starterSupplies.entries) {
      expect(storage.items.count(entry.key), entry.value);
    }
    // Generator, Hütte und Terminal hängen am selben Netz.
    expect(game.powerNetworks, isNotEmpty);
    expect(game.currentInteractionHint() ?? game.feedbackMessage.value, isNotNull);
    expect(game.planetScan.value, isNull);
    expect(game.colonySiteStatus(body), ColonySiteStatus.ownColony);
  });

  test('Kolonie-Welten haben Höhlen und Hügel, Erz und Kohle bzw. Kristall ums Lager', () async {
    final (game, _) = await foundedColony();
    final world = game.expedition!.world;
    var ore = 0, special = 0, caves = 0;
    for (var y = -60; y <= 60; y++) {
      for (var x = -60; x <= 60; x++) {
        final type = world.tileAt(x, y, z).type;
        if (type == vt_world.TileType.ore) ore++;
        if (type == vt_world.TileType.coal) special++;
      }
    }
    for (var y = -250; y <= 250 && caves == 0; y += 2) {
      for (var x = -400; x <= 400; x += 2) {
        if (world.surfaceTypeAt(x, y) == vt_world.TileType.caveEntrance) caves++;
      }
    }
    expect(ore, greaterThan(10));
    expect(special, greaterThan(10));
    expect(caves, greaterThan(0));
  });

  test('Abheben und wieder Landen führt zurück in die Kolonie', () async {
    final (game, body) = await foundedColony();
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    expect(game.primaryAction(), isTrue);
    expect(game.inSpace, isTrue);
    placeShipNear(game, body);
    expect(game.spaceInteractionHint, contains('Kolonie'));
    expect(game.spaceInteract(), isTrue);
    expect(game.expedition!.colony, isTrue);
    expect(game.feedbackMessage.value, contains('Kolonie'));
    expect(game.storages.values.single.items.count(Resource.food), ColonyBalance.starterSupplies[Resource.food]);
  });

  test('eine besuchte, unbebaute Landezone weicht der Kolonie, ein Außenposten nicht', () async {
    final game = await gameInSystem('kessel');
    final bodies = game.space.system.bodies.where(VoidTraderColony.colonizable).take(2).toList();
    expect(game.landOnPlanet(bodies[0]), isTrue);
    expect(game.expedition!.colony, isFalse);
    expect(game.takeOffFromExpedition(), isTrue);
    expect(game.landOnPlanet(bodies[1]), isTrue);
    game.inventory.add(Resource.stone, 4);
    expect(game.buildAt(tileCenter(4, 4), BuildingType.storage), isTrue);
    expect(game.takeOffFromExpedition(), isTrue);
    expect(game.colonySiteStatus(bodies[0]), ColonySiteStatus.free);
    expect(game.colonySiteStatus(bodies[1]), ColonySiteStatus.outpost);

    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, bodies[1]);
    expect(game.foundColony(bodies[1]), isFalse);
    placeShipNear(game, bodies[0]);
    expect(game.foundColony(bodies[0]), isTrue);
    expect(game.expedition!.world.wrapWidth, vt_world.World.planetCircumference);
  });

  test('im Tutorial-System gibt es keine Kolonien', () async {
    final game = await loadedGameAtOrigin();
    final body = game.space.system.body('sandor')!;
    expect(game.colonySiteStatus(body), ColonySiteStatus.tutorial);
    expect(game.colonySiteStatus(game.space.system.homePlanet), ColonySiteStatus.unsuitable);
  });

  test('Allianz-Kolonie: Pacht je Tag, Schulden, Bezahlen und Bauradius', () async {
    final game = await gameInSystem('vesta');
    dockAt(game, 'trade');
    expect(game.acceptAllianceAssignment(), isTrue);
    game.undock();
    final body = game.space.system.body(game.allianceContract!.bodyId)!;
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    expect(game.colonies[body.id]!.alliance, isTrue);

    game.inventory.remove(Resource.credits, game.inventory.count(Resource.credits));
    game.inventory.add(Resource.credits, 30);
    nextDay(game);
    expect(game.inventory.count(Resource.credits), 30 - ColonyBalance.allianceLeasePerDay);
    expect(game.allianceContract!.debt, 0);
    nextDay(game);
    expect(game.inventory.count(Resource.credits), 0);
    expect(game.allianceContract!.debt, 2 * ColonyBalance.allianceLeasePerDay - 30);

    // Bauauflage: nur im Umkreis ums Landepad.
    game.inventory.add(Resource.stone, 20);
    const far = ColonyBalance.allianceBuildRadius + 10;
    expect(game.buildAt(tileCenter(far, 0), BuildingType.storage), isFalse);
    expect(game.feedbackMessage.value, contains('Bauauflage'));
    expect(game.buildAt(tileCenter(6, 8), BuildingType.storage), isTrue);

    game.inventory.add(Resource.credits, 100);
    game.takeOffFromExpedition();
    dockAt(game, 'trade');
    expect(game.colonyService!.debt, greaterThan(0));
    expect(game.payAllianceDebt(), greaterThan(0));
    expect(game.allianceContract!.debt, 0);
  });

  test('freie Kolonien zahlen keine Pacht und haben keinen Bauradius', () async {
    final (game, _) = await foundedColony();
    final credits = game.inventory.count(Resource.credits);
    nextDay(game);
    expect(game.inventory.count(Resource.credits), credits);
    game.inventory.add(Resource.stone, 4);
    expect(game.buildAt(tileCenter(ColonyBalance.allianceBuildRadius + 10, 3), BuildingType.storage), isTrue);
  });

  test('Spielstand v5: Kolonie, Bauten, Lager und Zuweisung bleiben erhalten', () async {
    final game = await gameInSystem('vesta');
    dockAt(game, 'trade');
    expect(game.acceptAllianceAssignment(), isTrue);
    game.undock();
    game.jumpToSystem('kessel');
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    expect(game.foundColony(body), isTrue);
    game.inventory.add(Resource.stone, 4);
    expect(game.buildAt(tileCenter(8, 8), BuildingType.storage), isTrue);
    game.expedition!.world.mineTileAt(14, 0, z);

    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    expect(json['version'], 5);
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    expect(restored.colonies.keys, [body.id]);
    expect(restored.allianceContract!.systemId, 'vesta');
    expect(restored.space.system.id, 'kessel');
    final colony = restored.expedition!;
    expect(colony.colony, isTrue);
    expect(colony.world.wrapWidth, vt_world.World.planetCircumference);
    expect(colony.world.buildingAt(8, 8, z), BuildingType.storage);
    expect(colony.world.tileAt(14, 0, z).type, isNot(vt_world.TileType.stone));
    final central = restored.storages.values.where((s) => s.central).single;
    expect(central.items.count(Resource.food), ColonyBalance.starterSupplies[Resource.food]);
  });

  test('Spielstände ohne Kolonien (v4) laden weiter', () async {
    final game = await gameInSystem('kessel');
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>
      ..remove('colonies')
      ..['version'] = 4;
    expect(SaveGame.supportsVersion(4), isTrue);
    final restored = await loadedGameAtOrigin();
    SaveGame.restore(restored, json);
    expect(restored.colonies, isEmpty);
    expect(restored.allianceContract, isNull);
  });

  test('Abheben in einem System ohne Station', () async {
    final game = await loadedGameAtOrigin();
    game.launched = true;
    final unexplored = game.galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored);
    game.jumpToSystem(unexplored.id);
    expect(game.space.system.stations, isEmpty);
    final body = firstColonizable(game);
    expect(game.landOnPlanet(body), isTrue);
    expect(game.takeOffFromExpedition(), isTrue);
    expect(game.inSpace, isTrue);
  });
}
