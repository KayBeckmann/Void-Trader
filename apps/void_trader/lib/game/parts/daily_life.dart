part of '../void_trader_game.dart';

/// Harvest-Moon-Tage (Konzept-Neustart 28.11.2026): Ausdauer, Essen,
/// Schlafen in der Hütte, Wachstum über Nacht und Zusammenbruch um 2 Uhr.
extension VoidTraderDailyLife on VoidTraderGame {
  /// Ausdauerkosten je Tätigkeit.
  static const double mineCost = 6;
  static const double chopCost = 5;
  static const double tillCost = 4;
  static const double plantCost = 2;
  static const double harvestCost = 1;
  static const double craftCost = 2;
  static const double shiftCost = 20;

  /// Ausdauer, die eine Portion Nahrung zurückgibt.
  static const double mealStamina = 25;

  /// Ausdauer beim Aufwachen nach einem Zusammenbruch.
  static const double passOutStamina = Stamina.max / 2;

  /// Zieht Ausdauer ab oder meldet, dass der Spieler zu erschöpft ist.
  bool spendStamina(double cost, String activity) {
    if (stamina.spend(cost)) return true;
    feedbackMessage.value =
        'Zu erschöpft zum $activity — iss etwas (Q) oder schlaf in deiner Hütte.';
    return false;
  }

  /// Abbau-/Fällkosten, mit gehärteten Werkzeugen halbiert.
  double miningCostFor(vt_world.TileType type) {
    final base = type == vt_world.TileType.forest ? chopCost : mineCost;
    return research.hasEffect(TechEffect.halfStaminaMining) ? base / 2 : base;
  }

  /// Isst eine Portion Nahrung (Taste Q).
  bool eat() {
    if (!inventory.has(Resource.food, 1)) {
      feedbackMessage.value = 'Keine Nahrung dabei — ernte auf dem Acker.';
      return false;
    }
    if (stamina.value >= Stamina.max) {
      feedbackMessage.value = 'Du bist satt und ausgeruht.';
      return false;
    }
    inventory.remove(Resource.food, 1);
    final value = mealStamina + (research.isResearched(TechId.fieldKitchen) && isNearHut ? 10 : 0);
    final before = stamina.value;
    stamina.restore(value);
    final gained = stamina.value - before;
    feedbackMessage.value = 'Gegessen: +${gained % 1 == 0 ? gained.toInt() : gained} Ausdauer.';
    return true;
  }

  /// Ob der Spieler an einer Hütte steht (die Dorfhütte gehört ihm).
  bool get isNearHut => _isNearBuildingType(BuildingType.hut, 1);

  /// Schläft bis zum nächsten Morgen um 6 Uhr und füllt die Ausdauer auf.
  bool sleep() {
    if (!isNearHut) {
      feedbackMessage.value = 'Schlafen kannst du nur in deiner Hütte.';
      return false;
    }
    _advanceTo(6);
    stamina.refill();
    feedbackMessage.value = 'Tag $currentDay beginnt. Du bist ausgeruht. Spielstand gesichert.';
    onAutosave?.call();
    return true;
  }

  /// Spult die Uhr bis zur nächsten [hour] vor (immer vorwärts) und
  /// verarbeitet dabei den Tageswechsel.
  void _advanceTo(double hour) {
    final now = dayNightCycle.timeOfDay * 24;
    var delta = hour - now;
    if (delta <= 0) delta += 24;
    dayNightCycle.update(delta / 24 * dayNightCycle.dayLengthSeconds);
    _checkDayRollover();
  }

  /// Verarbeitet jeden neu begonnenen Tag: Pflanzen wachsen, die Zahl der
  /// überlebten Tage steigt.
  void _checkDayRollover() {
    final day = dayNightCycle.dayNumber;
    if (day == _lastDayNumber) return;
    final days = day - _lastDayNumber;
    _lastDayNumber = day;
    // Erst den vergangenen Tag der abwesenden Kolonien nachrechnen.
    _catchUpAbsentColonies();
    for (final settlement in settlements.values) {
      for (final crop in settlement.crops.values) {
        crop.growOvernight(days);
      }
    }
    recordStat(StatId.daysPassed, days);
    _chargeAllianceLease(currentDay);
    _colonyWorkday(days);
    _hyperspaceDays(days);
    _satelliteDays(days);
  }

  /// Wer zwischen 2 und 6 Uhr noch wach ist, bricht zusammen und wacht um
  /// 6 Uhr mit halber Ausdauer auf.
  void _checkPassOut() {
    final hour = dayNightCycle.timeOfDay * 24;
    if (hour < 2 || hour >= 6) return;
    _advanceTo(6);
    stamina.set(passOutStamina);
    feedbackMessage.value =
        'Du bist vor Erschöpfung zusammengebrochen. Tag $currentDay — schlaf nächstes Mal in deiner Hütte.';
  }

  /// Nahrung je Ernte; Agrartechnik verdoppelt sie.
  int get _cropYield => (research.hasEffect(TechEffect.doubleHarvest) ? 2 : 1) +
      (research.isResearched(TechId.greenhouse) ? 1 : 0);
  int get harvestYield => _cropYield + (research.knows(SkillId.gardener) ? 1 : 0);
  int get droneYield => _cropYield + (research.isResearched(TechId.harvestBots) ? 1 : 0);
  double get _fieldCost => research.isResearched(TechId.orbitalFarming) ? 0.5 : 1;

  /// Pflanzt, erntet oder legt einen Acker an (Taste N), je nach Tile:
  ///
  /// - Acker ohne Pflanze: pflanzen;
  /// - reife Pflanze: ernten (Nahrung, manchmal eine Probe);
  /// - wachsende Pflanze: Hinweis, wie viele Nächte noch;
  /// - Wiese/Erde mit erforschtem Feldbau: zu Acker umgraben.
  ///
  /// Gibt die geerntete Menge zurück (0 ohne Ernte in diesem Aufruf).
  int tendFarmlandAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final z = currentZLevel.value;
    final type = simulationWorld.tileAt(tile.x, tile.y, z).type;

    if (type != vt_world.TileType.farmland) {
      final tillable = (type == vt_world.TileType.grass || type == vt_world.TileType.dirt) &&
          simulationWorld.buildingAt(tile.x, tile.y, z) == null;
      if (!tillable) {
        feedbackMessage.value = 'Hier ist kein Acker.';
        return 0;
      }
      if (!research.hasEffect(TechEffect.tillSoil)) {
        feedbackMessage.value = 'Hier ist kein Acker. Eigene Felder anlegen lernst du mit „Feldbau“.';
        return 0;
      }
      if (!spendStamina(tillCost * _fieldCost, 'Umgraben')) return 0;
      simulationWorld.setTileAt(tile.x, tile.y, z, const vt_world.Tile(vt_world.TileType.farmland));
      feedbackMessage.value = 'Acker angelegt.';
      return 0;
    }

    final key = (x: tile.x, y: tile.y, z: z);
    final crop = crops[key];
    if (crop == null) {
      if (!spendStamina(plantCost * _fieldCost, 'Pflanzen')) return 0;
      crops[key] = Crop();
      feedbackMessage.value = 'Angepflanzt — morgen früh reif.';
      return 0;
    }
    if (!crop.isReady) {
      final nights = crop.nightsToRipen - crop.nightsGrown;
      feedbackMessage.value = 'Wächst noch — reif in $nights ${nights == 1 ? 'Nacht' : 'Nächten'}.';
      return 0;
    }

    final amount = harvestYield;
    if (!_canCarry(amount)) return 0;
    if (!spendStamina(harvestCost, 'Ernten')) return 0;
    crops.remove(key);
    inventory.add(Resource.food, amount);
    foodEverHarvested = true;
    final sample = _rollSample(0.2);
    feedbackMessage.value = '$amount Nahrung geerntet${sample ? ' · +1 Probe' : '.'}';
    recordStat(StatId.foodHarvested, amount);
    return amount;
  }
}
