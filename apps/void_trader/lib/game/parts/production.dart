part of '../void_trader_game.dart';

/// Aufträge und Dauerbetrieb einer einzelnen Ebene einer Siedlung.
class ProductionLayer {
  final Map<({int x, int y}), ProductionJob> jobs = {};
  final Map<({int x, int y}), String> autoProduction = {};
}

/// Ein laufender Auftrag in einem Schmelzofen oder einer Raffinerie.
class ProductionJob {
  final CraftingRecipe recipe;
  double remaining;

  /// Ob die Ware fertig ist, aber in kein Lager in Reichweite passte und
  /// darauf wartet, abgeholt zu werden.
  bool awaitingPickup = false;
  double retryIn = 0;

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
    if (recipe.output == Resource.colonyKit && !isColony(_site.id)) {
      feedbackMessage.value = 'Kolonie-Kits baut man in der Werft einer Kolonie.';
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

    if (!spendStamina(research.knows(SkillId.craft) ? 1 : VoidTraderDailyLife.craftCost, 'Herstellen')) return false;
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
    final jobs = _site.productionLayers[currentZLevel.value]?.jobs;
    if (jobs == null) return false;
    final job = jobs[anchor];
    if (job == null || !job.awaitingPickup) return false;
    final recipe = job.recipe;
    if (!_canCarry(recipe.outputAmount)) return false;
    jobs.remove(anchor);
    inventory.add(recipe.output, recipe.outputAmount);
    feedbackMessage.value = '${recipe.outputAmount} ${VoidTraderGame.resourceLabel(recipe.output)} abgeholt.';
    return true;
  }

  /// Lässt laufende Aufträge fortschreiten, liefert fertige Ware ins nächste
  /// Lager und startet Stationen im Dauerbetrieb neu.
  void _tickProduction(double dt, int z, ProductionLayer layer) {
    final jobs = layer.jobs;
    final auto = layer.autoProduction;
    for (final entry in auto.entries) {
      if (jobs.containsKey(entry.key)) continue;
      final recipe = recipeById(entry.value);
      if (!_site.hasStationAt(entry.key, z, recipe.station) || !research.isRecipeUnlocked(recipe.id)) continue;
      final supply = supplyAt(entry.key, recipe.station, withBackpack: false, z: z);
      if (!supply.hasAll(recipe.input)) continue;
      supply.take(recipe.input);
      jobs[entry.key] = ProductionJob(recipe);
    }
    if (jobs.isEmpty) return;
    for (final entry in jobs.entries) {
      final job = entry.value;
      if (job.awaitingPickup) {
        if (!research.isResearched(TechId.gripper)) continue;
        job.retryIn -= dt;
        if (job.retryIn > 0) continue;
        job.retryIn = 1;
        job.awaitingPickup = !_storeBatch(entry.key, job.recipe, z);
        continue;
      }
      final station = job.recipe.station;
      final speed = 1 + (powerDemand.containsKey(station) ? powerFactor(entry.key, z: z, type: station) : 0);
      final recovered = research.isResearched(TechId.heatRecovery) && auto[entry.key] == job.recipe.id;
      job.remaining -= dt * speed * (recovered ? 1.25 : 1) * _staffFactor(entry.key, z);
      if (job.remaining > 0) continue;
      final recipe = job.recipe;
      _recordCrafted(recipe.output, recipe.outputAmount);
      job.awaitingPickup = !_storeBatch(entry.key, recipe, z);
      if (!auto.containsKey(entry.key)) {
        feedbackMessage.value = '${buildingDefinitionFor(recipe.station).name}: '
            '${recipe.outputAmount} ${VoidTraderGame.resourceLabel(recipe.output)} fertig'
            '${!job.awaitingPickup ? ' — liegt im Lager.' : ' — kein Lager mit Platz, bitte abholen.'}';
      }
    }
    jobs.removeWhere((_, job) => job.remaining <= 0 && !job.awaitingPickup);
  }

  bool _storeBatch(({int x, int y}) anchor, CraftingRecipe recipe, int z) => _storeNear(
    anchor, recipe.station, {recipe.output: recipe.outputAmount}, z: z, wholeBatch: true,
  ).isEmpty;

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

  /// Anker des eigenen Landepads, auf dem das fertige Schiff steht (für den
  /// Renderer), oder `null`.
  ({int x, int y})? get parkedShipAnchor {
    if (!shipAssembled || mode.value != GameMode.planet) return null;
    for (final owned in ownedBuildings) {
      if (owned.z != currentZLevel.value) continue;
      if (simulationWorld.buildingAt(owned.x, owned.y, owned.z) == BuildingType.landingPad) {
        return (x: owned.x, y: owned.y);
      }
    }
    return null;
  }
}
