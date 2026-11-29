import 'dart:ui';

import 'package:flame/components.dart';
import 'package:vt_world/vt_world.dart' as vt_world;

import 'player_component.dart';
import 'tile_sprite_map_component.dart';
import 'void_trader_game.dart';

/// Flame-[World] der Landezonen (Weltraum-Roadmap 29.11.2026, Etappe 5):
/// Biom-Kacheln der jeweiligen Welt, das gelandete Schiff und die
/// Spielfigur. [show] wechselt die Welt beim Landen.
class ExpeditionWorld extends World {
  final PlayerComponent player;
  final ({int minX, int minY, int maxX, int maxY}) Function() visibleTiles;
  final Rect Function() visibleRect;

  ExpeditionWorld({required this.player, required this.visibleTiles, required this.visibleRect});

  TileSpriteMapComponent? _map;
  _BiomeTint? _tint;
  bool _playerAdded = false;

  /// Zeigt die Landezone [state].
  void show(ExpeditionState state) {
    _map?.removeFromParent();
    _tint?.removeFromParent();
    _map = TileSpriteMapComponent(
      gameWorld: state.world,
      visibleTilesProvider: visibleTiles,
      zProvider: () => vt_world.ZLevel.surface,
      shipAnchorProvider: () => ExpeditionState.shipAnchor,
      biome: state.biome,
      boundsRadius: ExpeditionState.radius,
      tileSize: VoidTraderGame.tileSize,
    )..priority = -10;
    _tint = _BiomeTint(color: _tintFor(state.biome), visibleRect: visibleRect)..priority = 50;
    add(_map!);
    add(_tint!);
    if (!_playerAdded) {
      _playerAdded = true;
      add(player);
    }
  }

  static Color _tintFor(String biome) => switch (biome) {
    'volcanic' => const Color(0x22E44537),
    'ice' => const Color(0x1876E4FF),
    'desert' => const Color(0x14FDBE53),
    _ => const Color(0x103A4466),
  };
}

/// Leichte Farbstimmung über der ganzen Zone (Glut, Kälte, Hitze, Staub).
class _BiomeTint extends Component {
  final Color color;
  final Rect Function() visibleRect;

  _BiomeTint({required this.color, required this.visibleRect});

  @override
  void render(Canvas canvas) {
    final view = visibleRect();
    if (!view.isFinite || view.isEmpty) return;
    canvas.drawRect(view, Paint()..color = color);
  }
}
