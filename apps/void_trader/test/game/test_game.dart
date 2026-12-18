import 'package:flame/components.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/void_trader_game.dart';

/// Lädt ein Spiel, räumt das Startdorf ab (Wiese, keine Gebäude) und setzt
/// den Spieler auf Kachel (0, 0). Für Mechanik-Tests, die eine freie Fläche
/// um den Ursprung erwarten — das Dorf selbst testen eigene Tests.
Future<VoidTraderGame> loadedGameAtOrigin({int seed = 1}) async {
  final game = VoidTraderGame(seed: seed);
  await game.onLoad();
  clearVillage(game);
  game.player.position = Vector2.all(VoidTraderGame.tileSize / 2);
  // Grundspiel bis zur Startfreigabe. Optionale Spezialisierungen dürfen
  // die Referenzwerte der Basismodule und Rezepte nicht verändern.
  game.research = ResearchState.fromJson({
    'labLevel': maxLabLevel,
    'researched': [for (final id in TechId.values.take(TechId.launchClearance.index + 1)) id.name],
  });
  return game;
}

/// Entfernt alle Dorfgebäude (samt Dorflager) und setzt die sichere
/// Startzone auf Wiese.
void clearVillage(VoidTraderGame game) {
  game.storages.clear();
  const z = vt_world.ZLevel.surface;
  final radius = vt_world.World.spawnSafeRadius;
  for (var y = -radius; y <= radius; y++) {
    for (var x = -radius; x <= radius; x++) {
      game.simulationWorld.removeBuildingAt(x, y, z);
      game.simulationWorld.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
    }
  }
}

/// Stellt einen Generator mit reichlich Brennstoff auf (Strom braucht seit
/// dem Stromnetz Brennstoff) und rechnet das Netz einmal durch.
void placeFueledGenerator(VoidTraderGame game, int x, int y, {int z = vt_world.ZLevel.surface}) {
  game.simulationWorld.placeBuildingAt(x, y, z, BuildingType.generator);
  game.registerBuilding(BuildingType.generator, x, y, z);
  game.generators[(x: x, y: y, z: z)]!.fuelSeconds = 100000;
  game.update(0.6);
}

/// Ein Feld im Hochland (Umgebung ±2 über der Rampenhöhe), auf dem man auf
/// der Hügel-Ebene bleibt.
({int x, int y}) highlandSpot(VoidTraderGame game) {
  final world = game.simulationWorld;
  for (var y = 10; y < 290; y++) {
    for (var x = -400; x < 400; x++) {
      var high = true;
      for (var dy = -2; dy <= 2 && high; dy++) {
        for (var dx = -2; dx <= 2 && high; dx++) {
          if (world.heightAt(x + dx, y + dy) < vt_world.World.hillsLeaveHeight) high = false;
        }
      }
      if (high) return (x: x, y: y);
    }
  }
  throw StateError('kein Hochland gefunden');
}
