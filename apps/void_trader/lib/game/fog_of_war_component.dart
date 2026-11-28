import 'package:flame/components.dart';
import 'package:flutter/rendering.dart';
// Alias nötig: siehe debug_map_component.dart — Namenskollision mit
// flame/components.dart World + Component/FlameGame world-Getter.
import 'package:vt_world/vt_world.dart' as vt_world;

/// Verdunkelt den sichtbaren Kartenausschnitt anhand des
/// [vt_world.ExplorationTracker] (Roadmap FOW-04: "Fog-Renderer") — liegt
/// über [TileSpriteMapComponent]/[DebugMapComponent], aber unter
/// Tile-Hervorhebung, Spieler und NPCs (siehe VoidTraderGame.onLoad), damit
/// die eigene Figur nie im Nebel verschwindet.
///
/// Seit dem Konzept-Neustart (28.11.2026) weicher: Bekanntes, aber gerade
/// nicht Sichtbares wird an der Oberfläche nur leicht abgedunkelt; unter
/// Tage bleibt der Kontrast stärker, damit Höhlen bedrohlich wirken.
/// [vt_world.VisibilityState.unseen] bleibt dunkel.
class FogOfWarComponent extends PositionComponent {
  final vt_world.ExplorationTracker explorationTracker;
  final ({int minX, int minY, int maxX, int maxY}) Function() visibleTilesProvider;
  final double tileSize;

  /// Aktuelle z-Ebene (Roadmap MOV-03/Kays Feedback 2026-09-27: Fog of War
  /// getrennt je Ebene).
  final int Function() zProvider;

  FogOfWarComponent({
    required this.explorationTracker,
    required this.visibleTilesProvider,
    required this.zProvider,
    this.tileSize = 32,
  });

  static const Color unseenColor = Color(0xF20E1320);
  static const Color rememberedSurfaceColor = Color(0x2E0E1320);
  static const Color rememberedUndergroundColor = Color(0xA00E1320);

  final Paint _unseenPaint = Paint()..color = unseenColor;
  final Paint _rememberedPaint = Paint();

  @override
  void render(Canvas canvas) {
    final view = visibleTilesProvider();
    final z = zProvider();
    _rememberedPaint.color = z < vt_world.ZLevel.surface
        ? rememberedUndergroundColor
        : rememberedSurfaceColor;

    for (var y = view.minY; y <= view.maxY; y++) {
      for (var x = view.minX; x <= view.maxX; x++) {
        final state = explorationTracker.stateAt(x, y, z: z);
        if (state == vt_world.VisibilityState.visible) continue;
        canvas.drawRect(
          Rect.fromLTWH(x * tileSize, y * tileSize, tileSize, tileSize),
          state == vt_world.VisibilityState.unseen ? _unseenPaint : _rememberedPaint,
        );
      }
    }
  }
}
