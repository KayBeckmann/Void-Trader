part of '../void_trader_game.dart';

/// Alles, was zu einer bebauten Welt gehört: Gelände, Gebäudedaten, Strom,
/// Drohnen, Felder, Produktion und Erkundung (Kays Wunsch 29.11.2026:
/// Drohnenhubs auf fremden Planeten, deren Lager Transportschiffe zur Basis
/// leeren). Die Heimatwelt ist eine Siedlung, jede Landezone eine weitere;
/// alle laufen gleichzeitig weiter, egal wo der Spieler gerade ist.
class Settlement {
  /// `home` für die Heimatwelt, sonst die ID des Himmelskörpers.
  final String id;
  final vt_world.World world;

  /// Biom der Landezone (`desert`, `ice`, `volcanic`, `rocky`), `null` auf
  /// der Heimatwelt.
  final String? biome;

  /// Halbe Kantenlänge einer begrenzten Zone in Kacheln, sonst `null`.
  final int? boundsRadius;

  final Map<({int x, int y, int z}), StorageState> storages = {};
  final Map<({int x, int y, int z}), GeneratorState> generators = {};
  final Map<({int x, int y, int z}), double> batteries = {};
  final Map<({int x, int y, int z}), ({int x, int y})> elevators = {};
  final Map<({int x, int y, int z}), double> elevatorProgress = {};
  List<PowerNetwork> powerNetworks = [];
  final Map<({int x, int y, int z}), int> networkIndex = {};
  final Set<({int x, int y, int z})> pumps = {};
  final Map<({int x, int y, int z}), Crop> crops = {};
  final Map<int, ProductionLayer> productionLayers = {};
  final Set<({int x, int y, int z})> ownedBuildings = {};
  final List<Drone> drones = [];
  final vt_world.ExplorationTracker explorationTracker;
  late final WorldFluidBridge fluidBridge = WorldFluidBridge(world, vt_world.ZLevel.surface);

  double powerTickAccumulator = 0;
  double pumpTickAccumulator = 0;

  Settlement({required this.id, required this.world, this.biome, this.boundsRadius})
    : explorationTracker = vt_world.ExplorationTracker(wrapWidth: world.wrapWidth);

  bool get isHome => id == homeId;

  static const String homeId = 'home';

  /// Zum Schreiben; reine Abfragen lesen direkt aus [productionLayers].
  ProductionLayer ensureProductionLayer(int z) => productionLayers.putIfAbsent(z, ProductionLayer.new);

  /// Ein anderes Feld derselben Grundfläche ist kein Stationsanker.
  bool hasStationAt(({int x, int y}) anchor, int z, BuildingType type) =>
      world.buildingAt(anchor.x, anchor.y, z) == type && world.buildingAnchorAt(anchor.x, anchor.y, z) == anchor;

  /// Ob ([x], [y]) innerhalb der Zone liegt (unbegrenzte Welten: immer).
  bool inBounds(int x, int y) {
    final r = boundsRadius;
    return r == null || (x.abs() <= r && y.abs() <= r);
  }
}
