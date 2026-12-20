part of '../void_trader_game.dart';

/// Ein Slot im Ausrüster.
class OutfitSlotView {
  final int index;
  final SlotType type;
  final ModuleSize size;
  final ShipModule? module;

  /// Warum der Slot nicht geleert werden kann, oder `null`.
  final String? removeBlocker;

  const OutfitSlotView({required this.index, required this.type, required this.size, required this.module, required this.removeBlocker});
}

/// Ein Modul im Modullager.
class StoredModuleView {
  final int index;
  final ShipModule module;

  /// Slot, in den „Einbauen“ es setzen würde, oder `null`.
  final int? targetSlot;

  /// Warum es nicht eingebaut werden kann, oder `null`.
  final String? installBlocker;

  /// Ob es hier verkauft werden kann (nur an Stationen).
  final bool sellable;

  const StoredModuleView({required this.index, required this.module, required this.targetSlot, required this.installBlocker, required this.sellable});
}

/// Ein Angebot im Laden (Modul, Rumpf oder Werftauftrag).
class OutfitOffer {
  final String id;
  final String label;
  final String summary;

  /// Kosten als Text („560 Credits“ bzw. „4 Barren, 2 Schaltkreise“).
  final String cost;
  final bool affordable;

  const OutfitOffer({required this.id, required this.label, required this.summary, required this.cost, required this.affordable});
}

/// Alles, was der Ausrüster zeigt.
class OutfitterState {
  final String hullName;
  final String hullDescription;
  final ShipStats stats;
  final List<OutfitSlotView> slots;
  final List<StoredModuleView> storage;

  /// Module zum Kaufen (Station) bzw. zum Bauen (Werft).
  final List<OutfitOffer> modules;
  final List<OutfitOffer> hullsForSale;

  /// `true` in der Werft im Dorf: Angebote werden gebaut statt gekauft.
  final bool workshop;

  const OutfitterState({
    required this.hullName,
    required this.hullDescription,
    required this.stats,
    required this.slots,
    required this.storage,
    required this.modules,
    required this.hullsForSale,
    required this.workshop,
  });
}

/// Modulares Schiff (Weltraum-Roadmap 29.11.2026, Etappe 3): Ausrüster an
/// Stationen, Werft im Dorf, Modullager.
extension VoidTraderOutfitting on VoidTraderGame {
  /// Kennwerte des ausgerüsteten Schiffs.
  ShipStats get shipStats => loadout.effectiveStats(
    plated: research.isResearched(TechId.compositeArmor),
    wideScan: research.isResearched(TechId.scanner),
    spectral: research.isResearched(TechId.spectrum),
    regenFactor: (research.isResearched(TechId.shieldGrid) ? 1.25 : 1.0) * (research.knows(SkillId.engineer) ? 1.15 : 1.0),
  );

  /// Darf gerade umgerüstet werden? Angedockt an einer Station oder im Dorf
  /// an der Werft, solange das Schiff auf dem Landepad steht.
  bool get canOutfit =>
      (inSpace && space.docked) || (mode.value == GameMode.planet && shipAssembled && _nearestBuilding(BuildingType.shipyard, 3) != null);

  /// Übernimmt Kennwerte, die anderswo gespeichert sind (Laderaum).
  void applyLoadout() {
    ship.cargoCapacity = shipStats.cargoCapacity;
  }

  /// Prüft, ob nach einer Änderung noch alle Fracht passt.
  String? _cargoBlocker(ShipStats after) {
    if (after.cargoCapacity < ship.cargoUsed) return 'Erst Fracht loswerden: ${ship.cargoUsed} an Bord, danach nur ${after.cargoCapacity} Platz.';
    // Siedler bleiben nicht ohne Koje an Bord (Kolonie Etappe 2).
    if (after.berths < passengersAboard) return 'Erst Siedler absetzen: $passengersAboard an Bord, danach nur ${after.berths} Kojen.';
    return null;
  }

  /// Baut das Modul aus Slot [index] aus ins Modullager.
  bool unequipModule(int index) {
    if (!canOutfit) {
      feedbackMessage.value = 'Umrüsten geht angedockt an einer Station oder an der Werft im Dorf.';
      return false;
    }
    final blocker = loadout.removeBlocker(index);
    if (blocker != null) {
      feedbackMessage.value = blocker;
      return false;
    }
    final trial = ShipLoadout(hullId: loadout.hullId, slots: loadout.slots)..remove(index);
    final cargo = _cargoBlocker(trial.stats);
    if (cargo != null) {
      feedbackMessage.value = cargo;
      return false;
    }
    final module = loadout.remove(index)!;
    moduleStorage.add(module.id);
    applyLoadout();
    feedbackMessage.value = '${module.label} ausgebaut — liegt im Modullager.';
    return true;
  }

  /// Baut das Modul [storageIndex] aus dem Modullager ein; ein ersetztes
  /// Modul wandert ins Lager.
  bool equipStoredModule(int storageIndex) {
    if (!canOutfit) {
      feedbackMessage.value = 'Umrüsten geht angedockt an einer Station oder an der Werft im Dorf.';
      return false;
    }
    if (storageIndex < 0 || storageIndex >= moduleStorage.length) return false;
    final module = moduleById(moduleStorage[storageIndex]);
    if (module == null) return false;
    final slot = loadout.slotFor(module);
    if (slot == null) {
      feedbackMessage.value = 'Kein passender Slot: ${module.label} braucht einen ${slotTypeLabel(module.slot)}-Slot ${sizeLabel(module.size)}.';
      return false;
    }
    final blocker = loadout.installBlocker(module, slot);
    if (blocker != null) {
      feedbackMessage.value = blocker;
      return false;
    }
    final trial = ShipLoadout(hullId: loadout.hullId, slots: loadout.slots)..install(module, slot);
    final cargo = _cargoBlocker(trial.stats);
    if (cargo != null) {
      feedbackMessage.value = cargo;
      return false;
    }
    moduleStorage.removeAt(storageIndex);
    final replaced = loadout.install(module, slot);
    if (replaced != null) moduleStorage.add(replaced.id);
    applyLoadout();
    feedbackMessage.value = replaced == null ? '${module.label} eingebaut.' : '${module.label} eingebaut, ${replaced.label} ins Lager.';
    return true;
  }

  /// Kauft ein Modul am Ausrüster der angedockten Station ins Modullager.
  bool buyModule(String moduleId) {
    final station = space.dockedStation;
    final module = moduleById(moduleId);
    if (!inSpace || station == null || module == null || !(dockedProfile?.sellsModule(module) ?? false)) {
      feedbackMessage.value = 'Das gibt es hier nicht.';
      return false;
    }
    if (!inventory.has(Resource.credits, module.price)) {
      feedbackMessage.value = 'Nicht genug Credits: ${module.label} kostet ${module.price}.';
      return false;
    }
    inventory.remove(Resource.credits, module.price);
    moduleStorage.add(module.id);
    feedbackMessage.value = '${module.label} gekauft — liegt im Modullager, „Einbauen“ setzt es ein.';
    return true;
  }

  /// Verkauft ein Modul aus dem Lager an der angedockten Station (halber
  /// Preis).
  bool sellStoredModule(int storageIndex) {
    if (!inSpace || !space.docked) {
      feedbackMessage.value = 'Module verkaufst du am Ausrüster einer Station.';
      return false;
    }
    if (storageIndex < 0 || storageIndex >= moduleStorage.length) return false;
    final module = moduleById(moduleStorage.removeAt(storageIndex))!;
    inventory.add(Resource.credits, module.resalePrice);
    feedbackMessage.value = '${module.label} verkauft für ${module.resalePrice} Credits.';
    return true;
  }

  /// Kauft einen neuen Rumpf; passende Module ziehen um, der Rest kommt ins
  /// Lager. Der alte Rumpf wird mit einem Viertel seines Preises verrechnet.
  bool buyHull(String hullId) {
    final station = space.dockedStation;
    final hull = hullById(hullId);
    if (!inSpace || station == null || hull == null || !(dockedProfile?.sellsHull(hull) ?? false)) {
      feedbackMessage.value = 'Diesen Rumpf gibt es hier nicht.';
      return false;
    }
    if (hull.id == loadout.hullId) {
      feedbackMessage.value = 'Du fliegst schon einen ${hull.name}.';
      return false;
    }
    final price = hull.price - loadout.hull.price ~/ 4;
    if (!inventory.has(Resource.credits, price)) {
      feedbackMessage.value = 'Nicht genug Credits: der ${hull.name} kostet $price (mit Inzahlungnahme).';
      return false;
    }
    final trial = ShipLoadout(hullId: loadout.hullId, slots: loadout.slots);
    trial.changeHull(hull);
    final cargo = _cargoBlocker(trial.stats);
    if (cargo != null) {
      feedbackMessage.value = cargo;
      return false;
    }
    inventory.remove(Resource.credits, price);
    final leftovers = loadout.changeHull(hull);
    moduleStorage.addAll(leftovers.map((m) => m.id));
    applyLoadout();
    feedbackMessage.value = leftovers.isEmpty
        ? 'Willkommen an Bord deines ${hull.name}!'
        : 'Willkommen an Bord deines ${hull.name}! ${leftovers.length} Modul(e) passten nicht und liegen im Lager.';
    return true;
  }

  /// Baut ein Modul in der Werft im Dorf (Material aus Rucksack und Lagern in
  /// Reichweite, Werft braucht Strom).
  bool craftModule(String moduleId) {
    final module = moduleById(moduleId);
    final shipyard = _nearestBuilding(BuildingType.shipyard, 3);
    if (module == null || !module.craftable) return false;
    if (inSpace || shipyard == null) {
      feedbackMessage.value = 'Module baut die Werft im Dorf.';
      return false;
    }
    if (!isPowered(shipyard, type: BuildingType.shipyard)) {
      feedbackMessage.value = 'Die Werft hat keinen Strom.';
      return false;
    }
    final supply = supplyAt(shipyard, BuildingType.shipyard);
    if (!supply.hasAll(module.buildCost)) {
      feedbackMessage.value = 'Für ${module.label} fehlt: ${missingText(module.buildCost, supply)}.';
      return false;
    }
    supply.take(module.buildCost);
    moduleStorage.add(module.id);
    feedbackMessage.value = '${module.label} gebaut — liegt im Modullager.';
    return true;
  }

  /// Werte eines Angebots; Module, die noch Forschung brauchen, sagen es.
  String _offerSummary(ShipModule module) {
    final tech = techUnlockingModule(module.id);
    if (tech == null || research.isResearched(tech)) return module.summary;
    return '${module.summary} · arbeitet erst mit Forschung „${techFor(tech).name}“';
  }

  /// Inhalt des Ausrüsters an der angedockten Station bzw. an der Werft.
  OutfitterState get outfitter {
    final station = inSpace ? space.dockedStation : null;
    final workshop = station == null;
    final stats = shipStats;
    final credits = inventory.count(Resource.credits);
    final shipyard = workshop ? _nearestBuilding(BuildingType.shipyard, 3) : null;
    final supply = shipyard == null ? null : supplyAt(shipyard, BuildingType.shipyard);
    return OutfitterState(
      hullName: loadout.hull.name,
      hullDescription: loadout.hull.description,
      stats: stats,
      slots: [
        for (var i = 0; i < loadout.hull.slots.length; i++)
          OutfitSlotView(
            index: i,
            type: loadout.hull.slots[i].type,
            size: loadout.hull.slots[i].size,
            module: loadout.modules[i],
            removeBlocker: loadout.modules[i] == null ? null : loadout.removeBlocker(i),
          ),
      ],
      storage: [
        for (var i = 0; i < moduleStorage.length; i++)
          if (moduleById(moduleStorage[i]) case final module?)
            () {
              final slot = loadout.slotFor(module);
              return StoredModuleView(
                index: i,
                module: module,
                targetSlot: slot,
                installBlocker: slot == null ? 'Kein passender Slot' : loadout.installBlocker(module, slot),
                sellable: !workshop,
              );
            }(),
      ],
      modules: workshop
          ? [
              for (final module in shipModules.where((m) => m.craftable))
                OutfitOffer(
                  id: module.id,
                  label: module.label,
                  summary: _offerSummary(module),
                  cost: module.buildCost.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', '),
                  affordable: supply?.hasAll(module.buildCost) ?? false,
                ),
            ]
          : [
              for (final module in shipModules.where((m) => dockedProfile?.sellsModule(m) ?? false))
                OutfitOffer(id: module.id, label: module.label, summary: _offerSummary(module), cost: '${module.price} Credits', affordable: credits >= module.price),
            ],
      hullsForSale: workshop
          ? const []
          : [
              for (final hull in hulls.where((h) => dockedProfile?.sellsHull(h) ?? false))
                OutfitOffer(
                  id: hull.id,
                  label: 'Rumpf ${hull.name}',
                  summary: '${hull.description} ${hull.slots.length} Slots.',
                  cost: '${hull.price - loadout.hull.price ~/ 4} Credits',
                  affordable: hull.id != loadout.hullId && credits >= hull.price - loadout.hull.price ~/ 4,
                ),
            ],
      workshop: workshop,
    );
  }
}
