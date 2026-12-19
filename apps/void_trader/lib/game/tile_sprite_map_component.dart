import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:vt_content/vt_content.dart';
// Alias nötig: siehe debug_map_component.dart — Namenskollision mit
// flame/components.dart World + Component/FlameGame world-Getter.
import 'package:vt_world/vt_world.dart' as vt_world;

/// Wie eine Kachel grundsätzlich aussieht (Untergrund), unabhängig von
/// Objekten wie Bäumen oder Felsen, die darüber gezeichnet werden.
enum GroundStyle { grass, dirt, farmland, water, pathStone, caveFloor, rockWall, slope, empty }

/// Normale Spielansicht (Konzept-Neustart 28.11.2026): 16-px-Pixelart aus
/// Kenney „Tiny Town“/„Tiny Dungeon“ plus eigenen Sprites, ganzzahlig auf
/// [tileSize] skaliert und ohne Glättung gezeichnet.
///
/// Gezeichnet wird in drei Durchgängen über den sichtbaren Ausschnitt
/// ([visibleTilesProvider]):
///
/// 1. Untergrund mit Varianten, Grasfransen an Erd-/Ackerrändern und
///    Uferschaum an Wasserkanten.
/// 2. Objekte auf der Kachel: Bäume (Wald), Felsen (Stein), Erz,
///    Höhleneingänge und Pflanzen auf dem Acker.
/// 3. Gebäude über ihre ganze Grundfläche, von oben nach unten sortiert.
///
/// Jede Welt-Kachel liegt fest bei `worldX * tileSize`; die Kamera scrollt
/// darüber.
class TileSpriteMapComponent extends PositionComponent {
  vt_world.World gameWorld;

  /// Sichtbarer Ausschnitt in Welt-Kacheln (inklusive Rand), meist aus dem
  /// Kamerarechteck abgeleitet — siehe VoidTraderGame.visibleTileRect.
  final ({int minX, int minY, int maxX, int maxY}) Function() visibleTilesProvider;

  /// Aktuelle z-Ebene (Roadmap MOV-03).
  final int Function() zProvider;
  final double tileSize;

  /// Wachstumsstufe (0–3) einer Pflanze auf der Kachel oder `null`.
  final int? Function(int x, int y, int z)? cropStageProvider;

  /// Anker des eigenen Landepads, auf dem das fertige Schiff steht.
  ({int x, int y})? Function()? shipAnchorProvider;

  /// Ausbaustufe des Forschungsterminals (eigenes Sprite je Stufe).
  final int Function()? labLevelProvider;

  /// Biom einer Landezone (`desert`, `ice`, `volcanic`, `rocky`): Boden,
  /// Bewuchs und Objekte kommen dann aus `biomes/<biom>/` (Farbtausch, siehe
  /// tools/art/space_art.py). `null` ist die Heimatwelt.
  String? biome;

  /// Bis zu diesem Abstand vom Ursprung (Chebyshev, in Kacheln) wird
  /// gezeichnet; dahinter ist es dunkel. `null`: unbegrenzt.
  int? boundsRadius;

  TileSpriteMapComponent({
    required this.gameWorld,
    required this.visibleTilesProvider,
    required this.zProvider,
    this.cropStageProvider,
    this.shipAnchorProvider,
    this.labLevelProvider,
    this.biome,
    this.boundsRadius,
    this.tileSize = 32,
  });

  /// Alle Sprite-Dateien relativ zu `Flame.images.prefix`
  /// (`assets/pixel-art/`), erzeugt von tools/art/build_pixel_art.py.
  static const List<String> spriteFiles = [
    'tiles/grass_0.png',
    'tiles/grass_1.png',
    'tiles/grass_2.png',
    'tiles/grass_3.png',
    'tiles/dirt.png',
    'tiles/farmland.png',
    'tiles/path_stone.png',
    'tiles/water_0.png',
    'tiles/water_1.png',
    'tiles/cave_floor_0.png',
    'tiles/cave_floor_1.png',
    'tiles/cave_floor_2.png',
    'tiles/rock_wall_0.png',
    'tiles/rock_wall_1.png',
    'tiles/slope.png',
    'tiles/empty.png',
    'overlays/fringe_n.png',
    'overlays/fringe_s.png',
    'overlays/fringe_w.png',
    'overlays/fringe_e.png',
    'overlays/nub_nw.png',
    'overlays/nub_ne.png',
    'overlays/nub_sw.png',
    'overlays/nub_se.png',
    'overlays/foam_n.png',
    'overlays/foam_s.png',
    'overlays/foam_w.png',
    'overlays/foam_e.png',
    'objects/tree_0.png',
    'objects/tree_1.png',
    'objects/tree_2.png',
    'objects/tree_3.png',
    'objects/tree_autumn_0.png',
    'objects/tree_autumn_1.png',
    'objects/tree_autumn_2.png',
    'objects/bush.png',
    'objects/rock_0.png',
    'objects/rock_1.png',
    'objects/ore.png',
    'objects/coal.png',
    'objects/cave_entrance.png',
    'crops/crop_0.png',
    'crops/crop_1.png',
    'crops/crop_2.png',
    'crops/crop_3.png',
    ...buildingFiles,
  ];

  static const List<String> buildingFiles = [
    'buildings/house_red.png',
    'buildings/house_blue.png',
    'buildings/workshop.png',
    'buildings/hut.png',
    'buildings/market.png',
    'buildings/terminal.png',
    'buildings/terminal_2.png',
    'buildings/terminal_3.png',
    'buildings/well.png',
    'buildings/notice_board.png',
    'buildings/ladder.png',
    'buildings/storage.png',
    'buildings/wall.png',
    'buildings/fence_h.png',
    'buildings/fence_v.png',
    'buildings/fence_post.png',
    'buildings/workbench.png',
    'buildings/smelter.png',
    'buildings/generator.png',
    'buildings/refinery.png',
    'buildings/pump.png',
    'buildings/drone_hub.png',
    'buildings/drone.png',
    'buildings/charcoal_kiln.png',
    'buildings/solar_panel.png',
    'buildings/wind_turbine.png',
    'buildings/water_wheel.png',
    'buildings/battery.png',
    'buildings/elevator.png',
    'buildings/cable_h.png',
    'buildings/cable_v.png',
    'buildings/cable_x.png',
    'buildings/landing_pad.png',
    'buildings/shipyard.png',
    'buildings/wreck.png',
    'buildings/ship.png',
    'buildings/heater.png',
    'buildings/air_filter.png',
    'buildings/water_purifier.png',
    'buildings/hydroponics.png',
    'buildings/infirmary.png',
    'buildings/reactor.png',
    'buildings/orbital_depot.png',
    'buildings/fusion_reactor.png',
    'buildings/ancient_ruin.png',
  ];

  /// Untergrund je Tile-Typ und Ebene. Unter Tage (z < 0) sind begehbare
  /// Kacheln Höhlenboden und feste Kacheln Fels.
  static GroundStyle groundFor(vt_world.TileType type, int z) {
    if (z < vt_world.ZLevel.surface) {
      switch (type) {
        case vt_world.TileType.rockWall:
        case vt_world.TileType.stone:
        case vt_world.TileType.ore:
        case vt_world.TileType.coal:
          return GroundStyle.rockWall;
        case vt_world.TileType.empty:
          return GroundStyle.empty;
        case vt_world.TileType.slope:
          return GroundStyle.slope;
        case vt_world.TileType.water:
          return GroundStyle.water;
        case vt_world.TileType.grass:
        case vt_world.TileType.dirt:
        case vt_world.TileType.forest:
        case vt_world.TileType.farmland:
        case vt_world.TileType.path:
        case vt_world.TileType.caveEntrance:
          return GroundStyle.caveFloor;
      }
    }
    switch (type) {
      case vt_world.TileType.grass:
      case vt_world.TileType.forest:
      case vt_world.TileType.stone:
      case vt_world.TileType.ore:
      case vt_world.TileType.coal:
      case vt_world.TileType.caveEntrance:
        return GroundStyle.grass;
      case vt_world.TileType.dirt:
        return GroundStyle.dirt;
      case vt_world.TileType.farmland:
        return GroundStyle.farmland;
      case vt_world.TileType.water:
        return GroundStyle.water;
      case vt_world.TileType.path:
        return GroundStyle.pathStone;
      case vt_world.TileType.rockWall:
        return GroundStyle.rockWall;
      case vt_world.TileType.slope:
        return GroundStyle.slope;
      case vt_world.TileType.empty:
        return GroundStyle.empty;
    }
  }

  /// Sprite für ein Objekt auf der Kachel (Baum, Fels, Erz, Höhleneingang)
  /// oder `null`. [variant] ist ein stabiler Hash der Koordinate.
  static String? objectFileFor(vt_world.TileType type, int z, int variant) {
    switch (type) {
      case vt_world.TileType.forest:
        if (variant % 9 == 0) return 'objects/tree_autumn_${variant % 3}.png';
        if (variant % 7 == 0) return 'objects/bush.png';
        return 'objects/tree_${variant % 4}.png';
      case vt_world.TileType.stone:
        return z < vt_world.ZLevel.surface ? null : 'objects/rock_${variant % 2}.png';
      case vt_world.TileType.ore:
        return 'objects/ore.png';
      case vt_world.TileType.coal:
        return 'objects/coal.png';
      case vt_world.TileType.caveEntrance:
        return 'objects/cave_entrance.png';
      case vt_world.TileType.grass:
      case vt_world.TileType.dirt:
      case vt_world.TileType.water:
      case vt_world.TileType.farmland:
      case vt_world.TileType.path:
      case vt_world.TileType.rockWall:
      case vt_world.TileType.empty:
      case vt_world.TileType.slope:
        return null;
    }
  }

  /// Sprite-Datei eines Gebäudes; Zäune hängen von den Nachbarn ab.
  static String buildingFileFor(
    BuildingType type, {
    int variant = 0,
    bool fenceHorizontal = false,
    bool fenceVertical = false,
    int labLevel = 1,
  }) {
    switch (type) {
      case BuildingType.house:
        return variant.isEven ? 'buildings/house_red.png' : 'buildings/house_blue.png';
      case BuildingType.workshop:
        return 'buildings/workshop.png';
      case BuildingType.hut:
        return 'buildings/hut.png';
      case BuildingType.market:
        return 'buildings/market.png';
      case BuildingType.terminal:
        return switch (labLevel) {
          >= 3 => 'buildings/terminal_3.png',
          2 => 'buildings/terminal_2.png',
          _ => 'buildings/terminal.png',
        };
      case BuildingType.well:
        return 'buildings/well.png';
      case BuildingType.noticeBoard:
        return 'buildings/notice_board.png';
      case BuildingType.ladder:
        return 'buildings/ladder.png';
      case BuildingType.storage:
        return 'buildings/storage.png';
      case BuildingType.wall:
        return 'buildings/wall.png';
      case BuildingType.fence:
        if (fenceHorizontal) return 'buildings/fence_h.png';
        if (fenceVertical) return 'buildings/fence_v.png';
        return 'buildings/fence_post.png';
      case BuildingType.workbench:
        return 'buildings/workbench.png';
      case BuildingType.smelter:
        return 'buildings/smelter.png';
      case BuildingType.generator:
        return 'buildings/generator.png';
      case BuildingType.refinery:
        return 'buildings/refinery.png';
      case BuildingType.pump:
        return 'buildings/pump.png';
      case BuildingType.droneHub:
        return 'buildings/drone_hub.png';
      case BuildingType.charcoalKiln:
        return 'buildings/charcoal_kiln.png';
      case BuildingType.solarPanel:
        return 'buildings/solar_panel.png';
      case BuildingType.windTurbine:
        return 'buildings/wind_turbine.png';
      case BuildingType.waterWheel:
        return 'buildings/water_wheel.png';
      case BuildingType.battery:
        return 'buildings/battery.png';
      case BuildingType.elevator:
        return 'buildings/elevator.png';
      case BuildingType.cable:
        if (fenceHorizontal && fenceVertical) return 'buildings/cable_x.png';
        if (fenceVertical) return 'buildings/cable_v.png';
        return 'buildings/cable_h.png';
      case BuildingType.landingPad:
        return 'buildings/landing_pad.png';
      case BuildingType.shipyard:
        return 'buildings/shipyard.png';
      case BuildingType.wreck:
        return 'buildings/wreck.png';
      case BuildingType.heater:
        return 'buildings/heater.png';
      case BuildingType.airFilter:
        return 'buildings/air_filter.png';
      case BuildingType.waterPurifier:
        return 'buildings/water_purifier.png';
      case BuildingType.hydroponics:
        return 'buildings/hydroponics.png';
      case BuildingType.infirmary:
        return 'buildings/infirmary.png';
      case BuildingType.reactor:
        return 'buildings/reactor.png';
      case BuildingType.orbitalDepot:
        return 'buildings/orbital_depot.png';
      case BuildingType.fusionReactor:
        return 'buildings/fusion_reactor.png';
      case BuildingType.ancientRuin:
        return 'buildings/ancient_ruin.png';
    }
  }

  /// Stabiler, gut gestreuter Hash einer Kachelkoordinate für Varianten.
  static int variantFor(int x, int y) {
    var h = (x * 73856093) ^ (y * 19349663);
    h = (h ^ (h >> 13)) * 1274126177;
    return (h ^ (h >> 16)) & 0x7fffffff;
  }

  final Map<String, Image> _images = {};
  final Paint _paint = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;
  final Paint _waterPaint = Paint();
  double _time = 0;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    for (final name in const ['tiles/grass_0.png', 'tiles/grass_1.png', 'objects/rock_0.png', 'objects/rock_1.png']) {
      _images['polar/$name'] = await Flame.images.load('biomes/ice/$name');
    }
    for (final file in spriteFiles) {
      _images[file] = await Flame.images.load(file);
    }
    final current = biome;
    if (current != null) await _loadBiome(current);
    // Die übrigen Biome im Hintergrund vorladen, damit die Landezone beim
    // Landen gleich richtig aussieht.
    _preloadBiomes();
  }

  static const List<String> biomes = ['rocky', 'desert', 'ice', 'volcanic'];

  Future<void> _preloadBiomes() async {
    for (final name in biomes) {
      await _loadBiome(name);
    }
  }

  /// Biom-Bilder (Boden, Ränder, Objekte) je Biom, bei Bedarf geladen.
  final Map<String, Map<String, Image>> _biomeImages = {};
  final Set<String> _loadingBiomes = {};

  static bool _isThemed(String file) => file.startsWith('tiles/') || file.startsWith('overlays/') || file.startsWith('objects/');

  Future<void> _loadBiome(String name) async {
    // Gemäßigte Kolonien (`terran`) sehen aus wie die Heimatwelt — dafür
    // gibt es keinen eigenen Kachelsatz.
    if (!biomes.contains(name)) return;
    if (_biomeImages.containsKey(name) || !_loadingBiomes.add(name)) return;
    final images = <String, Image>{};
    for (final file in spriteFiles.where(_isThemed)) {
      images[file] = await Flame.images.load('biomes/$name/$file');
    }
    _biomeImages[name] = images;
    _loadingBiomes.remove(name);
  }

  /// Zeigt eine andere Welt (Heimatwelt oder Landezone) — dieselbe
  /// Komponente, nur mit anderer Welt, Biom und Grenze. Bis die Biom-Bilder
  /// geladen sind, wird mit den normalen gezeichnet.
  void show({
    required vt_world.World world,
    String? biome,
    int? boundsRadius,
    ({int x, int y})? Function()? shipAnchorProvider,
  }) {
    gameWorld = world;
    this.biome = biome;
    this.boundsRadius = boundsRadius;
    this.shipAnchorProvider = shipAnchorProvider;
    if (biome != null && isLoaded) _loadBiome(biome);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

  void _draw(Canvas canvas, String file, double x, double y, {double w = 1, double h = 1}) {
    final themed = biome == null || !_isThemed(file) ? null : _biomeImages[biome]?[file];
    final image = themed ?? _images[file];
    if (image == null) return;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(x, y, w * tileSize, h * tileSize),
      _paint,
    );
  }

  GroundStyle _styleAt(int x, int y, int z) => groundFor(gameWorld.tileAt(x, y, z).type, z);

  bool _isGrassLike(GroundStyle style) =>
      style == GroundStyle.grass || style == GroundStyle.pathStone;

  @override
  void render(Canvas canvas) {
    final view = visibleTilesProvider();
    final z = zProvider();
    final waterFrame = (_time * 1.5).floor().isEven ? 0 : 1;

    final bounds = boundsRadius;
    for (var y = view.minY; y <= view.maxY; y++) {
      for (var x = view.minX; x <= view.maxX; x++) {
        if (bounds != null && (x.abs() > bounds || y.abs() > bounds)) continue;
        if (_renderPolar(canvas, x, y, z)) continue;
        final tile = gameWorld.tileAt(x, y, z);
        final style = groundFor(tile.type, z);
        final px = x * tileSize;
        final py = y * tileSize;
        final variant = variantFor(x, y);

        _drawGround(canvas, style, px, py, variant, waterFrame);

        if (style == GroundStyle.dirt || style == GroundStyle.farmland) {
          _drawFringes(canvas, x, y, z, px, py);
        } else if (style == GroundStyle.water) {
          _drawFoam(canvas, x, y, z, px, py);
        }

        if (tile.waterLevel > 0 && style != GroundStyle.water) {
          final alpha = (tile.waterLevel.clamp(0.0, 1.0) * 150).round();
          _waterPaint.color = Color.fromARGB(alpha, 0x00, 0x9A, 0xDC);
          canvas.drawRect(Rect.fromLTWH(px, py, tileSize, tileSize), _waterPaint);
        }

        final object = objectFileFor(tile.type, z, variant);
        if (object != null) _draw(canvas, object, px, py);

        final stage = cropStageProvider?.call(x, y, z);
        if (stage != null) _draw(canvas, 'crops/crop_${stage.clamp(0, 3)}.png', px, py);
      }
    }

    final buildings = gameWorld
        .buildingsIntersecting(
          minX: view.minX,
          minY: view.minY,
          maxX: view.maxX,
          maxY: view.maxY,
          z: z,
        )
        .toList()
      ..sort((a, b) => a.y.compareTo(b.y));
    for (final building in buildings) {
      final footprint = building.type.footprint;
      final file = building.type == BuildingType.fence
          ? buildingFileFor(
              BuildingType.fence,
              fenceHorizontal: _isFence(building.x - 1, building.y, z) || _isFence(building.x + 1, building.y, z),
              fenceVertical: _isFence(building.x, building.y - 1, z) || _isFence(building.x, building.y + 1, z),
            )
          : building.type == BuildingType.cable
          ? buildingFileFor(
              BuildingType.cable,
              fenceHorizontal: _isCableLink(building.x - 1, building.y, z) || _isCableLink(building.x + 1, building.y, z),
              fenceVertical: _isCableLink(building.x, building.y - 1, z) || _isCableLink(building.x, building.y + 1, z),
            )
          : buildingFileFor(
              building.type,
              variant: (building.x < 0) == (building.y < 0) ? 0 : 1,
              labLevel: labLevelProvider?.call() ?? 1,
            );
      _draw(
        canvas,
        file,
        building.x * tileSize,
        building.y * tileSize,
        w: footprint.width.toDouble(),
        h: footprint.height.toDouble(),
      );
    }

    final ship = shipAnchorProvider?.call();
    if (ship != null) {
      _draw(canvas, 'buildings/ship.png', ship.x * tileSize, ship.y * tileSize, w: 3, h: 3);
    }
  }

  /// Pole einer umlaufenden Welt: ein Schneegürtel vor dem Polareis, dahinter
  /// nur Eis und Eisbrocken. `true`, wenn die Kachel damit fertig ist.
  bool _renderPolar(Canvas canvas, int x, int y, int z) {
    final latitude = gameWorld.polarLatitude;
    if (latitude == null || z != vt_world.ZLevel.surface || gameWorld.latitudeOf(y).abs() < latitude - polarSnowBand) return false;
    final px = x * tileSize;
    final py = y * tileSize;
    final variant = variantFor(gameWorld.wrapX(x), y);
    if (gameWorld.isPolar(y)) {
      _draw(canvas, 'polar/tiles/grass_${variant % 2}.png', px, py);
      if (variant % 3 == 0) _draw(canvas, 'polar/objects/rock_${variant % 2}.png', px, py);
      return true;
    }
    // Schneegürtel: Untergrund verschneit, Objekte wie üblich.
    final tile = gameWorld.tileAt(x, y, z);
    final style = groundFor(tile.type, z);
    if (style == GroundStyle.grass || style == GroundStyle.dirt) {
      _draw(canvas, 'polar/tiles/grass_${variant % 2}.png', px, py);
      final object = objectFileFor(tile.type, z, variant);
      if (object != null) _draw(canvas, object, px, py);
      return true;
    }
    return false;
  }

  /// So viele Kacheln vor dem Polareis liegt schon Schnee.
  static const int polarSnowBand = 10;

  bool _isFence(int x, int y, int z) => gameWorld.buildingAt(x, y, z) == BuildingType.fence;

  /// Ob ein Kabel zur Nachbarkachel hin weiterläuft: zu Kabeln und zu
  /// Gebäuden, die Strom liefern, speichern oder brauchen.
  bool _isCableLink(int x, int y, int z) {
    final type = gameWorld.buildingAt(x, y, z);
    return type == BuildingType.cable ||
        type == BuildingType.battery ||
        powerOutput.containsKey(type) ||
        powerDemand.containsKey(type);
  }

  void _drawGround(Canvas canvas, GroundStyle style, double px, double py, int variant, int waterFrame) {
    switch (style) {
      case GroundStyle.grass:
        final roll = variant % 20;
        final index = roll < 11 ? 0 : (roll < 16 ? 1 : (roll < 19 ? 2 : 3));
        _draw(canvas, 'tiles/grass_$index.png', px, py);
      case GroundStyle.dirt:
        _draw(canvas, 'tiles/dirt.png', px, py);
      case GroundStyle.farmland:
        _draw(canvas, 'tiles/farmland.png', px, py);
      case GroundStyle.water:
        _draw(canvas, 'tiles/water_$waterFrame.png', px, py);
      case GroundStyle.pathStone:
        _draw(canvas, 'tiles/grass_0.png', px, py);
        _draw(canvas, 'tiles/path_stone.png', px, py);
      case GroundStyle.caveFloor:
        _draw(canvas, 'tiles/cave_floor_${variant % 3}.png', px, py);
      case GroundStyle.rockWall:
        _draw(canvas, 'tiles/rock_wall_${variant % 2}.png', px, py);
      case GroundStyle.slope:
        _draw(canvas, 'tiles/slope.png', px, py);
      case GroundStyle.empty:
        _draw(canvas, 'tiles/empty.png', px, py);
    }
  }

  void _drawFringes(Canvas canvas, int x, int y, int z, double px, double py) {
    final n = _isGrassLike(_styleAt(x, y - 1, z));
    final s = _isGrassLike(_styleAt(x, y + 1, z));
    final w = _isGrassLike(_styleAt(x - 1, y, z));
    final e = _isGrassLike(_styleAt(x + 1, y, z));
    if (n) _draw(canvas, 'overlays/fringe_n.png', px, py);
    if (s) _draw(canvas, 'overlays/fringe_s.png', px, py);
    if (w) _draw(canvas, 'overlays/fringe_w.png', px, py);
    if (e) _draw(canvas, 'overlays/fringe_e.png', px, py);
    if (!n && !w && _isGrassLike(_styleAt(x - 1, y - 1, z))) _draw(canvas, 'overlays/nub_nw.png', px, py);
    if (!n && !e && _isGrassLike(_styleAt(x + 1, y - 1, z))) _draw(canvas, 'overlays/nub_ne.png', px, py);
    if (!s && !w && _isGrassLike(_styleAt(x - 1, y + 1, z))) _draw(canvas, 'overlays/nub_sw.png', px, py);
    if (!s && !e && _isGrassLike(_styleAt(x + 1, y + 1, z))) _draw(canvas, 'overlays/nub_se.png', px, py);
  }

  void _drawFoam(Canvas canvas, int x, int y, int z, double px, double py) {
    if (_styleAt(x, y - 1, z) != GroundStyle.water) _draw(canvas, 'overlays/foam_n.png', px, py);
    if (_styleAt(x, y + 1, z) != GroundStyle.water) _draw(canvas, 'overlays/foam_s.png', px, py);
    if (_styleAt(x - 1, y, z) != GroundStyle.water) _draw(canvas, 'overlays/foam_w.png', px, py);
    if (_styleAt(x + 1, y, z) != GroundStyle.water) _draw(canvas, 'overlays/foam_e.png', px, py);
  }
}
