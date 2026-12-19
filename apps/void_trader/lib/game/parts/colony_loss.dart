part of '../void_trader_game.dart';

/// Verlust einer Kolonie (Roadmap Kolonie 19.12.2026, Etappe 7): je nach
/// Bedrohung in der Gegend und Attraktivität der Siedlung wird sie zur
/// Ruine — die mit einem neuen Kit wieder gegründet werden kann — oder von
/// einer Fraktion bzw. Piraten übernommen und muss zurückgekauft werden.
/// Solange es die Gegner-Linie noch nicht gibt, steht die Zone des Systems
/// für die Bedrohung: im Allianz-Raum keine, in freien Systemen Fraktionen,
/// im unerkundeten Raum Piraten.
extension VoidTraderColonyLoss on VoidTraderGame {
  /// Bedrohung am Ort einer Kolonie (0 keine, 1 Fraktionen, 2 Piraten).
  int colonyThreat(ColonyRecord record) => switch (galaxy.system(record.systemId)?.zone) {
    SystemZone.free => 1,
    SystemZone.unexplored => 2,
    _ => 0,
  };

  /// Wie lohnend die Kolonie für Fremde ist.
  double colonyAttractiveness(ColonyRecord record) {
    final settlement = settlements[record.bodyId];
    if (settlement == null) return 0;
    final stored = settlement.storages.values.fold(0, (sum, s) => sum + s.items.bulkUnits);
    return ColonyLoss.attractiveness(stage: record.stage, buildings: _ownedTypes(settlement).length, stored: stored);
  }

  /// Die Kolonie ist verloren: alle gehen. Danach Übernahme oder Ruine.
  void _loseColony(ColonyRecord record) {
    final name = record.name;
    record
      ..lost = true
      ..sick = 0
      ..unrest = 0
      ..shortages.clear()
      ..routeStationId = null;
    record.population.clear();
    colonyFigures.remove(record.bodyId)?.removeFromParent();
    final threat = colonyThreat(record);
    if (threat > 0 && threat * colonyAttractiveness(record) >= ColonyLoss.takeoverThreshold) {
      final names = threat >= 2 ? ColonyLoss.pirates : ColonyLoss.factions;
      final settlement = settlements[record.bodyId]!;
      record
        ..occupiedBy = names[_bodyHash(record.bodyId, 0x0cc) % names.length]
        ..ransom = ColonyLoss.ransom(buildings: _ownedTypes(settlement).length, stage: record.stage);
      feedbackMessage.value = 'Die Siedler haben $name aufgegeben — die Kolonie ist verloren, ${record.occupiedBy} haben sie übernommen. '
          'Rückkauf für ${record.ransom} Credits (Planetenscan).';
      return;
    }
    _ruinColony(record);
    feedbackMessage.value = 'Die Siedler haben $name aufgegeben. Die Kolonie ist verloren und verfällt zur Ruine — mit einem neuen Kit lässt sie sich wieder gründen.';
  }

  /// Verfall: Lager verlieren den größten Teil, ein Teil der Gebäude stürzt
  /// ein (fest je Kolonie, nicht zufällig je Lauf).
  void _ruinColony(ColonyRecord record) {
    final settlement = settlements[record.bodyId];
    if (settlement == null) return;
    _inSite(settlement, () {
      for (final storage in storages.values) {
        for (final entry in storage.items.snapshot.entries.toList()) {
          storage.items.remove(entry.key, entry.value - (entry.value * ColonyLoss.ruinKeepShare).floor());
        }
      }
      final random = math.Random(_bodyHash(record.bodyId, 0x7a1));
      for (final owned in settlement.ownedBuildings.toList()) {
        if (random.nextDouble() >= ColonyLoss.ruinCollapseShare) continue;
        final type = simulationWorld.buildingAt(owned.x, owned.y, owned.z);
        if (type == null || type == BuildingType.storage) continue;
        simulationWorld.removeBuildingAt(owned.x, owned.y, owned.z);
        settlement.ownedBuildings.remove(owned);
        generators.remove(owned);
        batteries.remove(owned);
        elevators.remove(owned);
        pumps.remove(owned);
      }
      drones.clear();
      settlement.productionLayers.clear();
      _rebuildPowerNetworks();
    });
  }

  /// Kauft eine übernommene Kolonie zurück: die Gebäude bleiben, die Lager
  /// haben die Besatzer geleert; Siedler müssen neu kommen.
  bool buyBackColony(CelestialBody body) {
    final record = colonies[body.id];
    if (record == null || record.occupiedBy == null) {
      feedbackMessage.value = 'Diese Kolonie ist nicht besetzt.';
      return false;
    }
    if (!inventory.has(Resource.credits, record.ransom)) {
      feedbackMessage.value = '${record.occupiedBy} wollen ${record.ransom} Credits.';
      return false;
    }
    inventory.remove(Resource.credits, record.ransom);
    final settlement = settlements[record.bodyId];
    if (settlement != null) {
      for (final storage in settlement.storages.values) {
        for (final entry in storage.items.snapshot.entries.toList()) {
          storage.items.remove(entry.key, entry.value);
        }
      }
    }
    final occupier = record.occupiedBy;
    _reviveColony(record);
    feedbackMessage.value = '$occupier sind abgezogen — ${record.name} gehört wieder dir. Wirb neue Siedler an.';
    return true;
  }

  /// Setzt eine verlorene Kolonie auf den Anfang zurück (Neugründung oder
  /// Rückkauf); Gebäude bleiben stehen.
  void _reviveColony(ColonyRecord record) {
    record
      ..lost = false
      ..occupiedBy = null
      ..ransom = 0
      ..stage = 0
      ..satisfaction = 70
      ..satisfiedStreak = 0
      ..sick = 0
      ..unrest = 0
      ..growthDays = 0
      ..adminName = null
      ..taskIndex = 0
      ..pendingSeconds = 0;
    record.shortages.clear();
    record.lastNeeds.clear();
  }
}
