import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Ruinen (Roadmap Kolonie 19.12.2026, Etappe 9): alte Ruinen mit
/// Fragmenten alter Forschung, Ruinen anderer Spieler.
void main() {
  const z = vt_world.ZLevel.surface;

  /// Ein Körper mit alter Ruine in einem freien System.
  Future<(VoidTraderGame, CelestialBody)> ruinBody() async {
    final game = await loadedGameAtOrigin();
    game.launched = true;
    for (final info in game.galaxy.systems.where((s) => s.zone == SystemZone.free)) {
      game.jumpToSystem(info.id);
      for (final body in game.space.system.bodies) {
        if (game.hasAncientRuin(body)) return (game, body);
      }
    }
    fail('keine alte Ruine in freien Systemen');
  }

  test('alte Ruinen: nur in freien und unerkundeten Systemen, etwa jeder dritte Körper', () async {
    final game = await loadedGameAtOrigin();
    var bodies = 0, ruins = 0;
    for (final info in game.galaxy.systems) {
      game.jumpToSystem(info.id);
      for (final body in game.space.system.bodies.where(VoidTraderColony.colonizable)) {
        final ruin = game.hasAncientRuin(body);
        if (info.zone == SystemZone.alliance || info.zone == SystemZone.tutorial) {
          expect(ruin, isFalse, reason: body.id);
          continue;
        }
        bodies++;
        if (ruin) ruins++;
      }
    }
    expect(ruins / bodies, inInclusiveRange(0.15, 0.45));
  });

  test('Ruine erforschen: Fundstücke und ein Fragment, nur einmal', () async {
    final (game, body) = await ruinBody();
    expect(game.landOnPlanet(body), isTrue);
    const anchor = AncientRuins.anchor;
    expect(game.expedition!.world.buildingAt(anchor.x, anchor.y, z), BuildingType.ancientRuin);
    game.player.position = tileCenter(anchor.x - 1, anchor.y);
    game.openBuilding.value = (x: anchor.x, y: anchor.y);
    final panel = game.buildingPanel()!;
    expect(panel.title, 'Alte Ruine');
    final samples = game.inventory.count(Resource.sample);
    panel.actions.single.run();
    expect(game.research.stat(StatId.ancientFragments), 1);
    expect(game.inventory.count(Resource.sample), samples + AncientRuins.loot[Resource.sample]!);
    expect(game.exploreAncientRuin(), isFalse);
    expect(game.buildingPanel()!.actions, isEmpty);

    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    expect(restored.exploredRuins, {body.id});
  });

  test('auch eine Kolonie-Welt hat die alte Ruine', () async {
    final (game, body) = await ruinBody();
    game.landOnPlanet(body);
    game.takeOffFromExpedition();
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    game.togglePlanetScan();
    expect(game.planetScan.value!.ancientRuin, isTrue);
    expect(game.foundColony(body), isTrue);
    expect(game.expedition!.world.buildingAt(AncientRuins.anchor.x, AncientRuins.anchor.y, z), BuildingType.ancientRuin);
  });

  test('Zweig Altertum: nur über Fragmente', () async {
    final (game, _) = await ruinBody();
    game.research.points = 100;
    expect(game.research.status(TechId.ancientMasonry), TechStatus.needsMilestone);
    expect(techFor(TechId.ancientMasonry).branch, TechBranch.ancient);
    game.recordStat(StatId.ancientFragments, 3);
    for (final id in [TechId.ancientMasonry, TechId.ancientMining]) {
      expect(game.research.status(id), TechStatus.ready, reason: id.name);
    }
    // Die alte Heilkunst baut auf der eigenen Medizin auf.
    expect(game.research.status(TechId.ancientHealing), TechStatus.locked);
  });

  test('alte Baukunst und alte Bergbautechnik wirken in Kolonien', () async {
    final (game, body) = await foundedColony();
    final record = game.colonies[body.id]!..population[SettlerRole.miner] = 2;
    final housing = game.colonyHousing(game.site);
    final central = game.storages.values.firstWhere((s) => s.central).items;
    var stone = central.count(Resource.stone);
    nextDay(game);
    final without = central.count(Resource.stone) - stone;
    game.research.unlockAll();
    expect(game.colonyHousing(game.site), housing + 1);
    stone = central.count(Resource.stone);
    nextDay(game);
    expect(central.count(Resource.stone) - stone, without + 2);
    expect(record.totalPopulation, 2);
  });

  test('fremde Ruinen: Abgleich, plündern, übernehmen', () async {
    // Spieler A verliert eine Kolonie.
    final (a, bodyA) = await foundedColony();
    final recordA = a.colonies[bodyA.id]!
      ..lost = true
      ..adminName = 'A';
    a.storages.values.first.items.add(Resource.ore, 40);
    final exported = jsonDecode(jsonEncode(a.exportColonyRuins())) as List<dynamic>;
    expect(exported, hasLength(1));
    expect(a.importColonyRuins(exported), 0, reason: 'eigene Ruinen werden übergangen');
    expect(recordA.lost, isTrue);

    // Spieler B in demselben System.
    final b = await gameInSystem('kessel');
    expect(b.playerId, isNot(a.playerId));
    expect(b.importColonyRuins(exported), 1);
    expect(b.importColonyRuins(exported), 0, reason: 'zweimal übernehmen ändert nichts');
    final body = b.space.system.body(bodyA.id)!;
    expect(b.colonySiteStatus(body), ColonySiteStatus.foreignRuin);
    expect(b.plunderForeignRuin(body), 0, reason: 'nicht in Landeweite');
    placeShipNear(b, body);
    final loot = b.foreignRuins[body.id]!.loot;
    expect(loot[Resource.ore], greaterThanOrEqualTo(20));
    final cargo = b.ship.cargo.count(Resource.ore);
    expect(b.plunderForeignRuin(body), greaterThan(0));
    expect(b.ship.cargo.count(Resource.ore), greaterThan(cargo));
    expect(b.plunderForeignRuin(body), 0, reason: 'nur einmal');

    // Übernehmen mit einem Kit.
    b.ship.cargo.add(Resource.colonyKit, 1);
    expect(b.foundColony(body), isTrue);
    expect(b.foreignRuins, isEmpty);
    expect(b.colonies.keys, [body.id]);

    // Spielstand mit fremder Ruine.
    final c = await gameInSystem('kessel');
    c.importColonyRuins(exported);
    final json = jsonDecode(jsonEncode(SaveGame.capture(c))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    expect(restored.foreignRuins.keys, [bodyA.id]);
  });
}
