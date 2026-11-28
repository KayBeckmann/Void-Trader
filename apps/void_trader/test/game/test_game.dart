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
  // Mechanik-Tests prüfen Bauen/Herstellen, nicht den Tech-Tree; der hat
  // eigene Tests.
  game.research.unlockAll();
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
