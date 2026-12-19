import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/save_game.dart';
import 'package:void_trader/game/void_trader_game.dart';

import 'colony_helpers.dart';
import 'test_game.dart';

/// Standortwahl auf dem Planeten (19.12.2026, offener Punkt nach der
/// Kolonie-Roadmap): Vorschläge im Scan, Tipp auf die Karte, Gründung dort.
void main() {
  Future<VoidTraderGame> scanning() async {
    final game = await gameInSystem('kessel');
    final body = firstColonizable(game);
    game.ship.cargo.add(Resource.colonyKit, 1);
    placeShipNear(game, body);
    game.togglePlanetScan();
    expect(game.planetScan.value, isNotNull);
    return game;
  }

  test('Scan: Standort am Äquator, bis zu drei Vorschläge weit auseinander', () async {
    final game = await scanning();
    final scan = game.planetScan.value!;
    expect(scan.site, (x: 0, y: 0));
    expect(scan.siteFixed, isFalse);
    expect(scan.suggestions, isNotEmpty);
    expect(scan.suggestions.length, lessThanOrEqualTo(3));
    const limit = vt_world.World.planetPolarLatitude - VoidTraderColony.sitePolarMargin;
    for (final site in scan.suggestions) {
      expect(site.y.abs(), lessThanOrEqualTo(limit));
    }
    // Der beste Vorschlag ist mindestens so gut wie jeder andere.
    final scores = [for (final s in scan.suggestions) game.siteReportFor(scan.body, s).score];
    expect(scores.first, greaterThanOrEqualTo(scores.last));
  });

  test('Standort wählen: rastet ein, bleibt fern der Pole, N blättert', () async {
    final game = await scanning();
    expect(game.selectColonySite((x: 123, y: 999)), isTrue);
    final scan = game.planetScan.value!;
    expect(scan.site.x, 120);
    expect(scan.site.y, vt_world.World.planetPolarLatitude - VoidTraderColony.sitePolarMargin);
    expect(game.selectColonySite((x: 900, y: 0)), isTrue);
    expect(game.planetScan.value!.site.x, 900 - vt_world.World.planetCircumference);
    expect(game.nextColonySite(), isTrue);
    expect(game.planetScan.value!.site, scan.suggestions.first);
    game.nextColonySite();
    if (scan.suggestions.length > 1) expect(game.planetScan.value!.site, scan.suggestions[1]);
    // Kartenzelle und Standort passen zueinander.
    final cell = scan.cellOf((x: 120, y: -40));
    expect(PlanetSurvey.siteAt(cell.col, cell.row), (x: 120, y: -40));
  });

  test('Gründung am gewählten Standort: Gelände wie dort auf dem Planeten', () async {
    final game = await scanning();
    final body = game.planetScan.value!.body;
    const site = (x: -400, y: 60);
    game.selectColonySite(site);
    expect(game.foundColony(body), isTrue);
    final record = game.colonies[body.id]!;
    expect(record.site, site);
    final world = game.expedition!.world;
    expect(world.origin, site);
    final planet = game.colonyWorldFor(body);
    var compared = 0;
    for (var y = -90; y <= 90; y += 15) {
      for (var x = -90; x <= 90; x += 15) {
        if (x.abs() < 70 && y.abs() < 70) continue; // Startzone und Rohstoffadern
        compared++;
        expect(world.surfaceTypeAt(x, y), planet.surfaceTypeAt(x + site.x, y + site.y), reason: '($x, $y)');
      }
    }
    expect(compared, greaterThan(20));

    // Danach steht der Standort fest.
    game.player.position = tileCenter(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    game.takeOffFromExpedition();
    placeShipNear(game, body);
    game.togglePlanetScan();
    expect(game.planetScan.value!.siteFixed, isTrue);
    expect(game.planetScan.value!.site, site);
    expect(game.selectColonySite((x: 0, y: 0)), isFalse);
  });

  test('Spielstand: der Standort bleibt erhalten', () async {
    final game = await scanning();
    final body = game.planetScan.value!.body;
    game.selectColonySite((x: 300, y: -100));
    game.foundColony(body);
    final json = jsonDecode(jsonEncode(SaveGame.capture(game))) as Map<String, dynamic>;
    final restored = await loadedGameAtOrigin();
    restored.launched = true;
    SaveGame.restore(restored, json);
    expect(restored.colonies[body.id]!.site, (x: 300, y: -100));
    expect(restored.settlements[body.id]!.world.origin, (x: 300, y: -100));
  });

  test('fremde Ruinen behalten ihren Standort', () async {
    final a = await scanning();
    final body = a.planetScan.value!.body;
    a.selectColonySite((x: 500, y: 80));
    a.foundColony(body);
    a.colonies[body.id]!.lost = true;
    final exported = jsonDecode(jsonEncode(a.exportColonyRuins())) as List<dynamic>;
    final b = await gameInSystem('kessel');
    b.importColonyRuins(exported);
    b.ship.cargo.add(Resource.colonyKit, 1);
    final target = b.space.system.body(body.id)!;
    placeShipNear(b, target);
    b.togglePlanetScan();
    expect(b.planetScan.value!.siteFixed, isTrue);
    expect(b.planetScan.value!.site, (x: 500, y: 80));
    expect(b.foundColony(target), isTrue);
    expect(b.colonies[body.id]!.site, (x: 500, y: 80));
  });
}
