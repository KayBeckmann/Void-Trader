part of '../void_trader_game.dart';

/// Ein Lager mit eigenem Inhalt (Feedback 28.11.2026: „Vom Lager aus möchte
/// ich die Rohstoffe dann benutzen können“).
class StorageState {
  final Inventory items = Inventory();

  /// Hauptlager: Transportdrohnen bringen den Inhalt der Nebenlager hierher.
  bool central;

  StorageState({this.central = false});

  int get freeSpace => math.max(0, storageCapacity - items.bulkUnits);
}

/// Material, das an einem Ort greifbar ist: der Rucksack (falls der Spieler
/// dabei ist) plus alle Lager in Reichweite, das nächste zuerst.
class MaterialSupply {
  final Inventory? backpack;
  final List<Inventory> storages;

  const MaterialSupply({this.backpack, this.storages = const []});

  Iterable<Inventory> get _sources sync* {
    if (backpack != null) yield backpack!;
    yield* storages;
  }

  int count(Resource resource) => _sources.fold(0, (sum, source) => sum + source.count(resource));

  /// Summe je Ressource über alle Quellen.
  Map<Resource, int> get totals => {
    for (final resource in Resource.values)
      if (count(resource) > 0) resource: count(resource),
  };

  bool hasAll(Map<Resource, int> cost) => cost.entries.every((e) => count(e.key) >= e.value);

  /// Zieht [cost] ab — erst aus dem Rucksack, dann aus den Lagern. Wirft,
  /// wenn nicht alles da ist; dann wird nichts abgezogen.
  void take(Map<Resource, int> cost) {
    if (!hasAll(cost)) throw StateError('Nicht genug Material für $cost');
    for (final entry in cost.entries) {
      var missing = entry.value;
      for (final source in _sources) {
        if (missing == 0) break;
        final amount = math.min(missing, source.count(entry.key));
        source.remove(entry.key, amount);
        missing -= amount;
      }
    }
  }
}

/// Rucksack, Lager und Reichweiten (Feedback 28.11.2026: „Lager in
/// Reichweite und die Drohnen können Material von einem Lager zum anderen
/// umlagern. Pumpen und Generator haben Reichweite in einem Umkreis“).
extension VoidTraderLogistics on VoidTraderGame {
  /// Freier Platz im Rucksack.
  int get backpackFree => math.max(0, backpackCapacity - inventory.bulkUnits);

  /// Prüft, ob [amount] Einheiten in den Rucksack passen, sonst Meldung.
  bool _canCarry(int amount) {
    if (backpackFree >= amount) return true;
    feedbackMessage.value = 'Rucksack voll (${inventory.bulkUnits}/$backpackCapacity) — bring etwas ins Lager.';
    return false;
  }

  /// Legt die Daten an, die zu einem neu platzierten Gebäude gehören
  /// (Lagerinhalt, Pumpe) — beim Bauen, im Dorf und beim Laden. Das erste
  /// Lager einer Ebene wird automatisch Hauptlager.
  void registerBuilding(BuildingType type, int x, int y, int z, {bool central = false}) {
    final key = (x: x, y: y, z: z);
    switch (type) {
      case BuildingType.storage:
        final hasCentral = storages.entries.any((e) => e.key.z == z && e.value.central);
        storages.putIfAbsent(key, () => StorageState(central: central || !hasCentral));
      case BuildingType.pump:
        pumps.add(key);
      case BuildingType.generator:
      case BuildingType.reactor:
      case BuildingType.fusionReactor:
        generators.putIfAbsent(key, GeneratorState.new);
      case BuildingType.battery:
        batteries.putIfAbsent(key, () => 0);
      case BuildingType.elevator:
        final shaft = shaftNear(x, y, z);
        if (shaft != null) elevators[key] = shaft;
      default:
        break;
    }
  }

  /// Werkhöfe helfen schon beim Bau, Förderbänder erst im Betrieb.
  int _buildSupplyRange(BuildingType type) {
    if (research.isResearched(TechId.workYard) &&
        (type == BuildingType.workbench || type == BuildingType.terminal || type == BuildingType.shipyard)) {
      return storageRange + 4;
    }
    return storageRange;
  }

  int supplyRange(({int x, int y}) anchor, BuildingType? type, {int? z}) {
    if (type == null) return storageRange;
    final level = z ?? currentZLevel.value;
    final recipeId = _site.productionLayers[level]?.autoProduction[anchor];
    if (recipeId != null &&
        research.isResearched(TechId.conveyor) &&
        (type == BuildingType.smelter || type == BuildingType.charcoalKiln || type == BuildingType.refinery) &&
        _site.hasStationAt(anchor, level, type) &&
        recipesFor(type).any((recipe) => recipe.id == recipeId)) {
      return storageRange + 6;
    }
    return _buildSupplyRange(type);
  }

  /// Lager auf Ebene [z] (Standard: aktuelle), deren Kachel höchstens
  /// [range] von der Grundfläche ([anchor], [type]) entfernt ist — das
  /// nächste zuerst. Ohne [type] zählt [anchor] als einzelne Kachel.
  List<({({int x, int y, int z}) key, StorageState storage})> storagesInRange(
    ({int x, int y}) anchor,
    BuildingType? type, {
    int? z,
    int? range,
  }) {
    final level = z ?? currentZLevel.value;
    range ??= supplyRange(anchor, type, z: level);
    final found = <({({int x, int y, int z}) key, StorageState storage, int distance})>[];
    for (final entry in storages.entries) {
      if (entry.key.z != level) continue;
      final tile = (x: entry.key.x, y: entry.key.y);
      final distance = type == null
          ? math.max((tile.x - anchor.x).abs(), (tile.y - anchor.y).abs())
          : _distanceToFootprint(tile, anchor, type);
      if (distance <= range) found.add((key: entry.key, storage: entry.value, distance: distance));
    }
    found.sort((a, b) => a.distance.compareTo(b.distance));
    return [for (final f in found) (key: f.key, storage: f.storage)];
  }

  /// Material für eine Station oder Baustelle: Lager in Reichweite, dazu der
  /// Rucksack, wenn [withBackpack].
  MaterialSupply supplyAt(
    ({int x, int y}) anchor,
    BuildingType? type, {
    bool withBackpack = true,
    int? z,
    int? range,
  }) => MaterialSupply(
    backpack: withBackpack ? inventory : null,
    storages: [for (final s in storagesInRange(anchor, type, z: z, range: range)) s.storage.items],
  );

  /// Rucksack und Lager in Grundreichweite des Spielers.
  MaterialSupply get supplyAtPlayer => supplyAt(_worldTileFor(player.position), null);

  MaterialSupply _buildSupplyAt(({int x, int y}) anchor, BuildingType type) =>
      supplyAt(anchor, type, range: _buildSupplyRange(type));

  bool canAffordBuildingAtPlayer(BuildingType type) =>
      _buildSupplyAt(_worldTileFor(player.position), type).hasAll(buildingDefinitionFor(type).buildCost);

  /// Legt aus [items] so viel wie möglich in Lager in Reichweite von
  /// [anchor]. Liefert, was nicht mehr hineinpasste.
  Map<Resource, int> _storeNear(({int x, int y}) anchor, BuildingType type, Map<Resource, int> items, {int? z, bool wholeBatch = false}) {
    final targets = storagesInRange(anchor, type, z: z);
    // Produktionsaufträge merken nur „wartet auf Abholung“, keine Teilmengen.
    if (wholeBatch && targets.fold<int>(0, (n, t) => n + t.storage.freeSpace) <
        items.values.fold<int>(0, (n, units) => n + units)) {
      return items;
    }
    final left = Map<Resource, int>.of(items);
    for (final target in targets) {
      for (final resource in left.keys.toList()) {
        final amount = math.min(left[resource]!, target.storage.freeSpace);
        if (amount <= 0) continue;
        target.storage.items.add(resource, amount);
        left[resource] = left[resource]! - amount;
      }
    }
    left.removeWhere((_, amount) => amount <= 0);
    return left;
  }

  /// Was beim Einlagern im Rucksack bleibt: Credits, Proben (fürs Terminal)
  /// und Nahrung (zum Essen).
  static const Set<Resource> keptInBackpack = {Resource.credits, Resource.sample, Resource.food};

  /// Bringt alles aus dem Rucksack (außer [keptInBackpack]) ins Lager an
  /// [key]; mit [only] genau diese eine Ressource.
  int depositToStorage(({int x, int y, int z}) key, {Resource? only}) {
    final storage = storages[key];
    if (storage == null) return 0;
    var moved = 0;
    for (final entry in inventory.snapshot.entries.toList()) {
      if (entry.key == Resource.credits) continue;
      if (only != null ? entry.key != only : keptInBackpack.contains(entry.key)) continue;
      final amount = math.min(entry.value, storage.freeSpace);
      if (amount <= 0) continue;
      inventory.remove(entry.key, amount);
      storage.items.add(entry.key, amount);
      moved += amount;
    }
    if (moved > 0) tutorial.deposited = true;
    feedbackMessage.value = moved > 0
        ? '$moved Einheiten eingelagert (Lager ${storage.items.bulkUnits}/$storageCapacity).'
        : storage.freeSpace == 0
        ? 'Das Lager ist voll.'
        : 'Nichts einzulagern.';
    return moved;
  }

  /// Nimmt bis zu [amount] Einheiten [resource] aus dem Lager an [key] in
  /// den Rucksack, soweit Platz ist.
  int takeFromStorage(({int x, int y, int z}) key, Resource resource, {int amount = 10}) {
    final storage = storages[key];
    if (storage == null) return 0;
    if (!_canCarry(1)) return 0;
    final taken = math.min(math.min(amount, storage.items.count(resource)), backpackFree);
    if (taken <= 0) return 0;
    storage.items.remove(resource, taken);
    inventory.add(resource, taken);
    feedbackMessage.value = '$taken ${VoidTraderGame.resourceLabel(resource)} genommen.';
    return taken;
  }

  /// Macht [key] zum Hauptlager (es gibt höchstens eins je Ebene).
  void setCentralStorage(({int x, int y, int z}) key) {
    for (final entry in storages.entries) {
      if (entry.key.z == key.z) entry.value.central = entry.key == key;
    }
    feedbackMessage.value = 'Hauptlager festgelegt — Transportdrohnen bringen alles hierher.';
  }

  /// Schachbrett-Abstand zwischen zwei Grundflächen (0 = berühren sich).
  int _footprintGap(({int x, int y}) a, BuildingType typeA, ({int x, int y}) b, BuildingType typeB) {
    final fa = typeA.footprint;
    final fb = typeB.footprint;
    final dx = math.max(0, math.max(a.x - (b.x + fb.width - 1), b.x - (a.x + fa.width - 1)));
    final dy = math.max(0, math.max(a.y - (b.y + fb.height - 1), b.y - (a.y + fa.height - 1)));
    return math.max(dx, dy);
  }

  /// Kachelbereich, den die Reichweitenanzeige gerade zeigen soll: beim
  /// Bauen um die Vorschau, sonst um das offene Gebäude.
  ({int minX, int minY, int maxX, int maxY})? get rangeHighlight {
    BuildingType? type;
    ({int x, int y})? anchor;
    if (activeTool.value == ToolMode.build && selectedBuildingType.value != null) {
      type = selectedBuildingType.value;
      anchor = hoveredTile.value ?? selectedTile.value;
    } else if (openBuilding.value != null) {
      anchor = openBuilding.value;
      type = simulationWorld.buildingAt(anchor!.x, anchor.y, currentZLevel.value);
    }
    if (type == null || anchor == null) return null;
    final range = rangeOf(type);
    if (range == null) return null;
    final footprint = type.footprint;
    return (
      minX: anchor.x - range,
      minY: anchor.y - range,
      maxX: anchor.x + footprint.width - 1 + range,
      maxY: anchor.y + footprint.height - 1 + range,
    );
  }
}
