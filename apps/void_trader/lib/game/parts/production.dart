part of '../void_trader_game.dart';

/// Ein laufender Auftrag in einem Schmelzofen oder einer Raffinerie.
class ProductionJob {
  final CraftingRecipe recipe;
  double remaining;

  /// Ob die Ware fertig ist, aber in kein Lager in Reichweite passte und
  /// darauf wartet, abgeholt zu werden.
  bool awaitingPickup = false;

  ProductionJob(this.recipe) : remaining = recipe.durationSeconds;

  /// Fortschritt in `[0, 1]`.
  double get progress =>
      recipe.durationSeconds <= 0 ? 1 : (1 - remaining / recipe.durationSeconds).clamp(0.0, 1.0);
}

/// Produktionsketten, Strom und das eigene Schiff (Konzept-Neustart
/// 28.11.2026, Akt 2 und 3).
extension VoidTraderProduction on VoidTraderGame {
  /// Stellt [recipeId] an der Station unter [worldPosition] her. Das
  /// Material kommt aus dem Rucksack und aus Lagern in Reichweite der
  /// Station. Rezepte mit Laufzeit (Schmelzofen, Raffinerie) werden
  /// beschickt und liefern ihre Ware ins nächste Lager; die übrigen sind
  /// sofort fertig, landen im Rucksack und kosten etwas Ausdauer.
  bool craftRecipeAt(Vector2 worldPosition, String recipeId) {
    final recipe = recipeById(recipeId);
    final tile = _worldTileFor(worldPosition);
    final z = currentZLevel.value;
    final building = simulationWorld.buildingAt(tile.x, tile.y, z);
    if (building != recipe.station) {
      feedbackMessage.value = recipe.station == BuildingType.workbench
          ? 'Hier steht keine Werkbank.'
          : '${recipe.name} entsteht nur in: ${buildingDefinitionFor(recipe.station).name}.';
      return false;
    }
    if (!research.isRecipeUnlocked(recipeId)) {
      final tech = techUnlockingRecipe(recipeId)!;
      feedbackMessage.value = 'Noch nicht erforscht: „${techFor(tech).name}“.';
      return false;
    }
    final anchor = simulationWorld.buildingAnchorAt(tile.x, tile.y, z)!;
    if (recipe.station == BuildingType.shipyard && !isPowered(anchor)) {
      feedbackMessage.value = 'Die Werft braucht Strom — bau einen Generator in der Nähe.';
      return false;
    }
    final supply = supplyAt(anchor, recipe.station);
    if (!supply.hasAll(recipe.input)) {
      feedbackMessage.value = 'Es fehlt: ${missingText(recipe.input, supply)}.';
      return false;
    }

    if (recipe.durationSeconds > 0) {
      if (productionJobs.containsKey(anchor)) {
        feedbackMessage.value = 'Hier läuft schon ein Auftrag.';
        return false;
      }
      supply.take(recipe.input);
      productionJobs[anchor] = ProductionJob(recipe);
      feedbackMessage.value =
          '${buildingDefinitionFor(recipe.station).name} beschickt: ${recipe.name} '
          'in ${recipe.durationSeconds.round()} s${isPowered(anchor) ? ' (mit Strom doppelt so schnell)' : ''}.';
      return true;
    }

    if (!spendStamina(VoidTraderDailyLife.craftCost, 'Herstellen')) return false;
    supply.take(recipe.input);
    inventory.add(recipe.output, recipe.outputAmount);
    _recordCrafted(recipe.output, recipe.outputAmount);
    feedbackMessage.value = '${recipe.name} hergestellt.';
    return true;
  }

  /// Schaltet den Dauerbetrieb einer Station mit Laufzeit um: Sie startet
  /// [recipeId] immer wieder, solange die Lager in Reichweite genug Material
  /// haben (der Rucksack bleibt dabei unangetastet).
  void toggleAutoProduction(({int x, int y}) anchor, String recipeId) {
    if (autoProduction[anchor] == recipeId) {
      autoProduction.remove(anchor);
      feedbackMessage.value = 'Dauerbetrieb aus.';
    } else {
      autoProduction[anchor] = recipeId;
      feedbackMessage.value = 'Dauerbetrieb: ${recipeById(recipeId).name} — Material aus den Lagern in Reichweite.';
    }
  }

  /// Holt fertige Ware ab, die in kein Lager mehr passte.
  bool collectProduction(({int x, int y}) anchor) {
    final job = productionJobs[anchor];
    if (job == null || !job.awaitingPickup) return false;
    final recipe = job.recipe;
    if (!_canCarry(recipe.outputAmount)) return false;
    productionJobs.remove(anchor);
    inventory.add(recipe.output, recipe.outputAmount);
    feedbackMessage.value = '${recipe.outputAmount} ${VoidTraderGame.resourceLabel(recipe.output)} abgeholt.';
    return true;
  }

  /// Lässt laufende Aufträge fortschreiten, liefert fertige Ware ins nächste
  /// Lager und startet Stationen im Dauerbetrieb neu.
  void _tickProduction(double dt) {
    const z = vt_world.ZLevel.surface;
    for (final entry in autoProduction.entries) {
      if (productionJobs.containsKey(entry.key)) continue;
      final station = simulationWorld.buildingAt(entry.key.x, entry.key.y, z);
      final recipe = recipeById(entry.value);
      if (station != recipe.station) continue;
      final supply = supplyAt(entry.key, station!, withBackpack: false, z: z);
      if (!supply.hasAll(recipe.input)) continue;
      supply.take(recipe.input);
      productionJobs[entry.key] = ProductionJob(recipe);
    }
    if (productionJobs.isEmpty) return;
    for (final entry in productionJobs.entries) {
      final job = entry.value;
      if (job.awaitingPickup) continue;
      final station = job.recipe.station;
      final speed = 1 + (powerDemand.containsKey(station) ? powerFactor(entry.key, z: z, type: station) : 0);
      job.remaining -= dt * speed;
      if (job.remaining > 0) continue;
      final recipe = job.recipe;
      _recordCrafted(recipe.output, recipe.outputAmount);
      final left = _storeNear(entry.key, recipe.station, {recipe.output: recipe.outputAmount}, z: z);
      job.awaitingPickup = left.isNotEmpty;
      if (!autoProduction.containsKey(entry.key)) {
        feedbackMessage.value = '${buildingDefinitionFor(recipe.station).name}: '
            '${recipe.outputAmount} ${VoidTraderGame.resourceLabel(recipe.output)} fertig'
            '${left.isEmpty ? ' — liegt im Lager.' : ' — kein Lager mit Platz, bitte abholen.'}';
      }
    }
    productionJobs.removeWhere((_, job) => job.remaining <= 0 && !job.awaitingPickup);
  }

  void _recordCrafted(Resource output, int amount) {
    switch (output) {
      case Resource.component:
        totalCrafted += amount;
        recordStat(StatId.componentsMade, amount);
      case Resource.ingot:
        recordStat(StatId.ingotsMade, amount);
      case Resource.circuit:
        recordStat(StatId.circuitsMade, amount);
      default:
        break;
    }
  }

  /// „2 Erz (1 da)“ für alles, was in [cost] noch fehlt — gezählt über
  /// [supply] (Standard: nur der Rucksack).
  String missingText(Map<Resource, int> cost, [MaterialSupply? supply]) {
    final source = supply ?? MaterialSupply(backpack: inventory);
    return cost.entries
        .where((e) => source.count(e.key) < e.value)
        .map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)} (${source.count(e.key)} da)')
        .join(', ');
  }

  /// Montiert das eigene Schiff in der Werft (Akt 3, Tech „Startfreigabe“).
  /// Der Treibstoff kommt in den Tank.
  bool assembleShip() {
    if (shipAssembled) {
      feedbackMessage.value = 'Dein Schiff ist schon fertig — starte es von deinem Landepad.';
      return false;
    }
    final shipyard = _nearestBuilding(BuildingType.shipyard, 3);
    if (shipyard == null) {
      feedbackMessage.value = 'Das Schiff wird in der Werft montiert.';
      return false;
    }
    if (!research.hasEffect(TechEffect.shipAssembly)) {
      feedbackMessage.value = 'Noch nicht erforscht: „${techFor(TechId.launchClearance).name}“.';
      return false;
    }
    final supply = supplyAt(shipyard, BuildingType.shipyard);
    if (!supply.hasAll(shipAssemblyCost)) {
      feedbackMessage.value = 'Für das Schiff fehlt: ${missingText(shipAssemblyCost, supply)}.';
      return false;
    }
    supply.take(shipAssemblyCost);
    ship.cargo.add(Resource.fuel, shipAssemblyCost[Resource.fuel]!);
    shipAssembled = true;
    feedbackMessage.value = 'Dein Schiff ist fertig! Starte es von deinem eigenen Landepad.';
    return true;
  }

  /// Startet das fertige Schiff von einem selbst gebauten Landepad — Ende
  /// von Akt 3, ab hier ist die Systemkarte frei.
  bool launchShip() {
    if (!shipAssembled) {
      feedbackMessage.value = 'Du hast noch kein Schiff — es entsteht in der Werft.';
      return false;
    }
    if (!_isNearBuildingType(BuildingType.landingPad, 2, ownedOnly: true)) {
      feedbackMessage.value = 'Starten kannst du nur von deinem eigenen Landepad.';
      return false;
    }
    launched = true;
    showSystemMap.value = true;
    feedbackMessage.value =
        'Abgehoben! Du bist jetzt ein Void Trader. Deine eigene Kolonie wartet auf einer neuen Welt.';
    return true;
  }

  /// Anker des eigenen Landepads, auf dem das fertige Schiff steht (für den
  /// Renderer), oder `null`.
  ({int x, int y})? get parkedShipAnchor {
    if (!shipAssembled || launched) return null;
    for (final owned in ownedBuildings) {
      if (owned.z != currentZLevel.value) continue;
      if (simulationWorld.buildingAt(owned.x, owned.y, owned.z) == BuildingType.landingPad) {
        return (x: owned.x, y: owned.y);
      }
    }
    return null;
  }
}
