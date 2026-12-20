import 'package:flame/components.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_world/vt_world.dart' as vt_world;

import 'void_trader_game.dart';

/// Spielstand als JSON-fähige Map (Konzept-Neustart 28.11.2026: ein
/// 2–3-Stunden-Spiel braucht Speichern). Die Welt selbst wird nicht
/// gespeichert, sondern aus dem Seed neu erzeugt; gesichert werden nur
/// Änderungen (Kacheltypen, eigene Gebäude) und der Spielerzustand.
abstract final class SaveGame {
  /// 2: Lager mit Inhalt, fliegende Drohnen, Dauerbetrieb, Laborstufe.
  /// 3: Außenposten in Landezonen (`outposts`), Transporter.
  /// 4: Ebene am Ende jedes Eintrags in `jobs` und `autoProduction`.
  /// 5: Kolonien und Allianz-Zuweisung (`colonies`).
  static const int version = 5;

  /// Version 3 lässt sich beim Laden um die Produktionsebenen ergänzen,
  /// Versionen 3 und 4 haben noch keine Kolonien.
  static bool supportsVersion(Object? value) => value == 3 || value == 4 || value == version;

  static Map<String, Object?> capture(VoidTraderGame game) => {
    'version': version,
    'seed': game.seed,
    'clock': game.dayNightCycle.dayNumber + game.dayNightCycle.timeOfDay,
    'player': {
      'x': game.player.position.x,
      'y': game.player.position.y,
      'z': game.currentZLevel.value,
    },
    'inventory': game.inventory.toJson(),
    'shipCargo': game.ship.cargo.toJson(),
    'space': game.spaceToJson(),
    'loadout': game.loadout.toJson(),
    'moduleStorage': game.moduleStorage,
    'missiles': game.missileAmmo,
    'selectedMissile': game.selectedMissile,
    'stamina': game.stamina.value,
    'research': game.research.toJson(),
    'quests': game.quests.toJson(),
    'colonies': game.coloniesToJson(),
    // Die Heimatwelt liegt aus Kompatibilitätsgründen auf oberster Ebene.
    ...game.inSettlement(game.home, () => _captureSettlement(game)),
    'outposts': {
      for (final settlement in game.settlements.values)
        if (!settlement.isHome)
          settlement.id: game.inSettlement(settlement, () => _captureSettlement(game)),
    },
    'freighters': [for (final f in game.freighters) f.toJson()],
    'tutorial': game.tutorial.toJson(),
    'flags': {
      'shipAssembled': game.shipAssembled,
      'launched': game.launched,
      'totalCrafted': game.totalCrafted,
      'minedResourceCount': game.minedResourceCount,
      'foodEverHarvested': game.foodEverHarvested,
      'cargoEverLoaded': game.cargoEverLoaded,
      'workedAtWorkshopEver': game.workedAtWorkshopEver,
      'built': [for (final type in game.builtBuildingTypes) type.name],
    },
  };

  /// Bauten, Lager, Strom, Drohnen, Felder und Erkundung der gerade aktiven
  /// Siedlung.
  static Map<String, Object?> _captureSettlement(VoidTraderGame game) => {
    'tiles': [
      for (final entry in game.simulationWorld.tileTypeChanges.entries)
        [entry.key.x, entry.key.y, entry.key.z, entry.value.name],
    ],
    'buildings': [
      for (final owned in game.ownedBuildings)
        if (game.simulationWorld.buildingAt(owned.x, owned.y, owned.z) case final type?)
          [owned.x, owned.y, owned.z, type.name],
    ],
    'crops': [
      for (final entry in game.crops.entries)
        [entry.key.x, entry.key.y, entry.key.z, entry.value.nightsGrown, entry.value.nightsToRipen],
    ],
    'jobs': [
      for (final layer in game.site.productionLayers.entries)
        for (final entry in layer.value.jobs.entries)
          [entry.key.x, entry.key.y, entry.value.recipe.id, entry.value.remaining, entry.value.awaitingPickup, layer.key],
    ],
    'storages': [
      for (final entry in game.storages.entries)
        [entry.key.x, entry.key.y, entry.key.z, entry.value.central, entry.value.items.toJson()],
    ],
    'drones': [for (final drone in game.drones) drone.toJson()],
    'generators': [
      for (final entry in game.generators.entries)
        [entry.key.x, entry.key.y, entry.key.z, entry.value.fuelSeconds, entry.value.burnFuel],
    ],
    'batteries': [
      for (final entry in game.batteries.entries) [entry.key.x, entry.key.y, entry.key.z, entry.value],
    ],
    'autoProduction': [
      for (final layer in game.site.productionLayers.entries)
        for (final entry in layer.value.autoProduction.entries) [entry.key.x, entry.key.y, entry.value, layer.key],
    ],
    'explored': {
      for (final entry in game.explorationTracker.discoveredByLevel.entries)
        '${entry.key}': [for (final tile in entry.value) ...[tile.x, tile.y]],
    },
  };

  /// Kurzbeschreibung für den Startdialog, z. B. „Tag 4“.
  static String summary(Map<String, dynamic> json) {
    final clock = (json['clock'] as num?)?.toDouble() ?? 0;
    return 'Tag ${clock.floor() + 1}';
  }

  /// Überträgt einen gespeicherten Stand auf ein frisch geladenes Spiel mit
  /// demselben Seed.
  static void restore(VoidTraderGame game, Map<String, dynamic> json) {
    // Vor den Siedlungen: Kolonie-Körper bekommen ihren ganzen Planeten.
    game.restoreColoniesFromJson((json['colonies'] as Map?)?.cast<String, dynamic>());
    game.inSettlement(game.home, () => _restoreSettlement(game, json));
    final outposts = json['outposts'];
    if (outposts is Map) {
      for (final entry in outposts.entries) {
        final settlement = game.settlementForId(entry.key as String);
        if (settlement == null || settlement.isHome) continue;
        game.inSettlement(settlement, () => _restoreSettlement(game, (entry.value as Map).cast<String, dynamic>()));
      }
    }

    game.freighters
      ..clear()
      ..addAll([for (final raw in (json['freighters'] as List? ?? const [])) Freighter.fromJson((raw as Map).cast<String, dynamic>())]);

    game.inventory.restoreFromJson((json['inventory'] as Map).cast<String, dynamic>());
    game.ship.cargo.restoreFromJson((json['shipCargo'] as Map).cast<String, dynamic>());
    game.stamina.set((json['stamina'] as num?)?.toDouble() ?? Stamina.max);
    game.research = ResearchState.fromJson((json['research'] as Map).cast<String, dynamic>());
    game.restoreQuests(QuestLog.fromJson((json['quests'] as Map).cast<String, dynamic>()));

    final flags = (json['flags'] as Map? ?? const {}).cast<String, dynamic>();
    game.shipAssembled = flags['shipAssembled'] as bool? ?? false;
    game.launched = flags['launched'] as bool? ?? false;
    game.totalCrafted = flags['totalCrafted'] as int? ?? 0;
    game.minedResourceCount = flags['minedResourceCount'] as int? ?? 0;
    game.foodEverHarvested = flags['foodEverHarvested'] as bool? ?? false;
    game.cargoEverLoaded = flags['cargoEverLoaded'] as bool? ?? false;
    game.workedAtWorkshopEver = flags['workedAtWorkshopEver'] as bool? ?? false;
    for (final name in (flags['built'] as List? ?? const [])) {
      final type = BuildingType.values.where((t) => t.name == name).firstOrNull;
      if (type != null) game.builtBuildingTypes.add(type);
    }

    final tutorial = json['tutorial'];
    if (tutorial is Map) game.tutorial.restoreFromJson(tutorial.cast<String, dynamic>());

    final player = (json['player'] as Map).cast<String, dynamic>();
    game.player.position = Vector2((player['x'] as num).toDouble(), (player['y'] as num).toDouble());
    game.currentZLevel.value = player['z'] as int;

    game.restoreClock((json['clock'] as num).toDouble());

    final loadoutJson = json['loadout'];
    if (loadoutJson is Map) game.loadout = ShipLoadout.fromJson(loadoutJson.cast<String, dynamic>());
    game.moduleStorage
      ..clear()
      ..addAll([for (final id in (json['moduleStorage'] as List? ?? const []).cast<String>()) if (moduleById(id) != null) id]);
    game.applyLoadout();
    // Vor der Antriebsforschung gekaufte Sprungantriebe arbeiten weiter.
    for (final id in [...game.loadout.slots.whereType<String>(), ...game.moduleStorage]) {
      final tech = techUnlockingModule(id);
      if (tech != null) game.research.grantModuleTech(tech);
    }
    game.missileAmmo
      ..clear()
      ..addAll({
        for (final entry in (json['missiles'] as Map? ?? const {}).entries)
          if (missileById(entry.key as String) != null) entry.key as String: (entry.value as num).toInt(),
      });
    game.selectedMissile = missileById(json['selectedMissile'] as String? ?? '')?.id ?? game.selectedMissile;

    final spaceJson = json['space'];
    if (spaceJson is Map) game.restoreSpaceFromJson(spaceJson.cast<String, dynamic>());
  }

  /// Ohne gespeicherte Ebene ist nur ein eindeutiger Stationsanker verlässlich.
  /// Im Zweifel gilt wie beim alten Produktionstick die Oberfläche.
  static int _legacyProductionZ(Settlement site, ({int x, int y}) anchor, BuildingType station) {
    int? match;
    for (final z in vt_world.ZLevel.all) {
      if (!site.hasStationAt(anchor, z, station)) continue;
      if (match != null) return vt_world.ZLevel.surface;
      match = z;
    }
    return match ?? vt_world.ZLevel.surface;
  }

  /// Gegenstück zu [_captureSettlement] für die gerade aktive Siedlung.
  static void _restoreSettlement(VoidTraderGame game, Map<String, dynamic> json) {
    final world = game.simulationWorld;

    for (final raw in (json['tiles'] as List? ?? const [])) {
      final entry = raw as List;
      final type = vt_world.TileType.values.where((t) => t.name == entry[3]).firstOrNull;
      if (type == null) continue;
      world.setTileAt(entry[0] as int, entry[1] as int, entry[2] as int, vt_world.Tile(type));
    }

    for (final raw in (json['buildings'] as List? ?? const [])) {
      final entry = raw as List;
      final type = BuildingType.values.where((t) => t.name == entry[3]).firstOrNull;
      if (type == null) continue;
      final x = entry[0] as int, y = entry[1] as int, z = entry[2] as int;
      if (!world.placeBuildingAt(x, y, z, type)) {
        // Ältere Spielstände entstanden auf anderem Gelände (vor der
        // umlaufenden Welt): Grund unter dem Gebäude freiräumen statt es zu
        // verlieren.
        final footprint = type.footprint;
        for (var dy = 0; dy < footprint.height; dy++) {
          for (var dx = 0; dx < footprint.width; dx++) {
            if (world.buildingAt(x + dx, y + dy, z) == null) world.setTileAt(x + dx, y + dy, z, const vt_world.Tile(vt_world.TileType.grass));
          }
        }
        if (!world.placeBuildingAt(x, y, z, type)) continue;
      }
      game.ownedBuildings.add((x: x, y: y, z: z));
      game.registerBuilding(type, x, y, z);
    }

    for (final raw in (json['storages'] as List? ?? const [])) {
      final entry = raw as List;
      final storage = game.storages[(x: entry[0] as int, y: entry[1] as int, z: entry[2] as int)];
      if (storage == null) continue;
      storage.central = entry[3] as bool;
      storage.items.restoreFromJson((entry[4] as Map).cast<String, dynamic>());
    }

    for (final raw in (json['generators'] as List? ?? const [])) {
      final entry = raw as List;
      final state = game.generators[(x: entry[0] as int, y: entry[1] as int, z: entry[2] as int)];
      if (state == null) continue;
      state
        ..fuelSeconds = (entry[3] as num).toDouble()
        ..burnFuel = entry[4] as bool;
    }
    for (final raw in (json['batteries'] as List? ?? const [])) {
      final entry = raw as List;
      final key = (x: entry[0] as int, y: entry[1] as int, z: entry[2] as int);
      if (game.batteries.containsKey(key)) game.batteries[key] = (entry[3] as num).toDouble();
    }

    game.drones.clear();
    for (final raw in (json['drones'] as List? ?? const [])) {
      final drone = Drone.fromJson((raw as Map).cast<String, dynamic>());
      if (world.buildingAt(drone.hub.x, drone.hub.y, drone.hub.z) != BuildingType.droneHub) continue;
      game.drones.add(drone);
    }
    game.restoreDroneIds();

    game.crops.clear();
    for (final raw in (json['crops'] as List? ?? const [])) {
      final entry = raw as List;
      game.crops[(x: entry[0] as int, y: entry[1] as int, z: entry[2] as int)] = Crop(
        nightsGrown: entry[3] as int,
        nightsToRipen: entry[4] as int,
      );
    }

    final site = game.site;
    site.productionLayers.clear();
    for (final raw in (json['autoProduction'] as List? ?? const [])) {
      final entry = raw as List;
      final recipe = craftingRecipes.where((r) => r.id == entry[2]).firstOrNull;
      if (recipe == null) continue;
      final anchor = (x: entry[0] as int, y: entry[1] as int);
      final z = entry.length > 3 ? entry[3] as int : _legacyProductionZ(site, anchor, recipe.station);
      site.ensureProductionLayer(z).autoProduction[anchor] = recipe.id;
    }
    for (final raw in (json['jobs'] as List? ?? const [])) {
      final entry = raw as List;
      final recipe = craftingRecipes.where((r) => r.id == entry[2]).firstOrNull;
      if (recipe == null) continue;
      final anchor = (x: entry[0] as int, y: entry[1] as int);
      final z = entry.length > 5 ? entry[5] as int : _legacyProductionZ(site, anchor, recipe.station);
      site.ensureProductionLayer(z).jobs[anchor] = ProductionJob(recipe)
        ..remaining = (entry[3] as num).toDouble()
        ..awaitingPickup = entry.length > 4 && entry[4] == true;
    }

    final explored = json['explored'] as Map? ?? const {};
    for (final entry in explored.entries) {
      final flat = (entry.value as List).cast<int>();
      game.explorationTracker.reveal([
        for (var i = 0; i + 1 < flat.length; i += 2) (x: flat[i], y: flat[i + 1]),
      ], z: int.parse(entry.key as String));
    }

  }
}

/// Ablage des Spielstands (austauschbar für Tests).
abstract class SaveStore {
  Future<String?> load();
  Future<void> save(String data);
  Future<void> clear();
}

/// Spielstand in `shared_preferences` (Web: LocalStorage).
class PreferencesSaveStore implements SaveStore {
  static const _key = 'void_trader.save.v1';

  @override
  Future<String?> load() async => (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> save(String data) async => (await SharedPreferences.getInstance()).setString(_key, data);

  @override
  Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);
}
