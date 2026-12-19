part of '../void_trader_game.dart';

/// Eine Zeile der Kolonie-Übersicht: ein Bedürfnis mit Tagesbedarf,
/// Vorrat bzw. Versorgung und ob es am letzten Tag erfüllt war.
class ColonyNeedRow {
  final ColonyNeed need;

  /// Tagesbedarf (Waren) bzw. Siedlerzahl (Versorgung).
  final int demand;

  /// Vorrat in den Lagern bzw. Kapazität (Wasser, Wohnraum), beim Strom
  /// der versorgte Anteil des Tages in Prozent.
  final int supply;

  /// Ergebnis des letzten Tages, `null`, wenn noch kein Tag vergangen ist.
  final bool? met;

  /// Spieltage bis zum Ende der Frist, falls ein Mangel läuft.
  final int? daysLeft;

  const ColonyNeedRow({required this.need, required this.demand, required this.supply, required this.met, required this.daysLeft});
}

/// Bedürfnisse, Zufriedenheit, Stufen und die harte Mangel-Kette (Roadmap
/// Kolonie 19.12.2026, Etappe 3). Abgerechnet wird je Spieltag beim
/// Tageswechsel, in allen Kolonien — auch dort, wo man gerade nicht ist.
extension VoidTraderColonyNeeds on VoidTraderGame {
  /// Misst, wie lange die Hütten einer Kolonie Strom haben.
  void _sampleColonyPower(Settlement settlement, double dt) {
    final record = colonies[settlement.id];
    if (record == null) return;
    var huts = 0, powered = 0;
    for (final owned in settlement.ownedBuildings) {
      if (simulationWorld.buildingAt(owned.x, owned.y, owned.z) != BuildingType.hut) continue;
      if (simulationWorld.buildingAnchorAt(owned.x, owned.y, owned.z) != (x: owned.x, y: owned.y)) continue;
      huts++;
      if (isPowered((x: owned.x, y: owned.y), z: owned.z)) powered++;
    }
    record.sampledSeconds += dt;
    if (huts > 0) record.poweredSeconds += dt * powered / huts;
  }

  /// Wasser für so viele Siedler: Recycler der Landekapsel plus Brunnen
  /// (je nach Biom, doppelt nahe am Wasser) plus Wasseraufbereitungen mit
  /// Strom (Etappe 5).
  int colonyWaterCapacity(Settlement settlement) {
    var capacity = ColonyHardship.capsuleWater;
    for (final owned in settlement.ownedBuildings) {
      if (settlement.world.buildingAt(owned.x, owned.y, owned.z) != BuildingType.well) continue;
      final near = _waterWithin(settlement.world, owned.x, owned.y, owned.z, 3);
      capacity += ColonyHardship.wellWater(settlement.biome) * (near ? 2 : 1);
    }
    return capacity + _poweredCount(settlement, BuildingType.waterPurifier) * ColonyBalance.purifierWater;
  }

  /// Eigene Gebäude vom Typ [type] mit Strom in der aktiven Siedlung.
  int _poweredCount(Settlement settlement, BuildingType type) {
    var count = 0;
    for (final owned in settlement.ownedBuildings) {
      if (settlement.world.buildingAt(owned.x, owned.y, owned.z) != type) continue;
      if (settlement.world.buildingAnchorAt(owned.x, owned.y, owned.z) != (x: owned.x, y: owned.y)) continue;
      if (_inSite(settlement, () => isPowered((x: owned.x, y: owned.y), z: owned.z))) count++;
    }
    return count;
  }

  /// Wie viele Siedler die Lebenserhaltung versorgt, oder `null`, wenn das
  /// Biom keine braucht (Etappe 5).
  int? colonyLifeSupport(Settlement settlement) {
    final type = ColonyBalance.lifeSupportFor(settlement.biome);
    if (type == null) return null;
    return _poweredCount(settlement, type) * ColonyBalance.lifeSupportPerBuilding;
  }

  /// Wie viele Siedler Krankenstationen mit Strom betreuen.
  int colonyCare(Settlement settlement) => _poweredCount(settlement, BuildingType.infirmary) * ColonyBalance.infirmaryCapacity;

  static bool _waterWithin(vt_world.World world, int x, int y, int z, int range) {
    for (var dy = -range; dy <= range; dy++) {
      for (var dx = -range; dx <= range; dx++) {
        if (world.tileAt(x + dx, y + dy, z).type == vt_world.TileType.water) return true;
      }
    }
    return false;
  }

  /// Anteil des laufenden Tages, an dem die Hütten Strom hatten (0 … 1).
  double _poweredShare(ColonyRecord record) => record.sampledSeconds <= 0 ? 0 : record.poweredSeconds / record.sampledSeconds;

  /// Ware aus allen Lagern der aktiven Siedlung nehmen, so viel da ist.
  int _takeFromStorages(Resource resource, int amount) {
    var missing = amount;
    for (final storage in storages.values) {
      if (missing <= 0) break;
      final take = math.min(missing, storage.items.count(resource));
      if (take <= 0) continue;
      storage.items.remove(resource, take);
      missing -= take;
    }
    return amount - missing;
  }

  int _inStorages(Resource resource) => storages.values.fold(0, (sum, s) => sum + s.items.count(resource));

  /// Arbeitsleistung 0 … 1: unter der Schwelle anteilig, im Streik nichts.
  double colonyProductivity(ColonyRecord record) {
    if (record.unrest > 0) return 0;
    return (record.satisfaction / ColonyHardship.fullWorkFrom).clamp(0.0, 1.0);
  }

  /// Ein Spieltag Bedürfnisse für [record] (aktive Siedlung = Kolonie):
  /// verbrauchen, Mangel melden, Zufriedenheit, Abwanderung, Krankheit,
  /// Unruhen, Verlust, Wachstum, Stufe.
  void _colonyNeedsDay(ColonyRecord record, Settlement settlement, int day) {
    final population = record.totalPopulation;
    final powerShare = _poweredShare(record);
    record
      ..poweredSeconds = 0
      ..sampledSeconds = 0;
    if (population <= 0 || record.lost) return;

    final needs = record.stageInfo.needs;
    final met = <ColonyNeed, bool>{};
    for (final need in needs) {
      final resource = colonyNeedResource(need);
      if (resource != null) {
        final demand = colonyDailyDemand(need, population, record.stage);
        met[need] = _takeFromStorages(resource, demand) >= demand;
        continue;
      }
      met[need] = switch (need) {
        ColonyNeed.water => colonyWaterCapacity(settlement) >= population,
        ColonyNeed.housing => colonyHousing(settlement) >= population,
        ColonyNeed.power => powerShare >= ColonyHardship.powerShare,
        ColonyNeed.lifeSupport => (colonyLifeSupport(settlement) ?? population) >= population,
        _ => true,
      };
    }
    record.lastNeeds
      ..clear()
      ..addAll(met);
    final missing = [for (final e in met.entries) if (!e.value) e.key];

    // Mangel melden bzw. beenden.
    final started = <ColonyNeed>[];
    for (final need in needs) {
      if (met[need]!) {
        record.shortages.remove(need);
      } else if (!record.shortages.containsKey(need)) {
        record.shortages[need] = day;
        started.add(need);
      }
    }
    if (started.isNotEmpty) {
      _radio(
        record,
        'Uns fehlt ${started.map(colonyNeedLabel).join(', ')}. In ${ColonyHardship.graceDays} Tagen gibt es Unruhen, wenn sich nichts ändert.',
      );
    }

    // Zufriedenheit.
    record.satisfaction = missing.isEmpty
        ? math.min(100, record.satisfaction + ColonyHardship.satisfactionGain)
        : math.max(0, record.satisfaction - ColonyHardship.satisfactionLossPerNeed * missing.length);
    record.satisfiedStreak = missing.isEmpty ? record.satisfiedStreak + 1 : 0;

    // Krankheit: ohne Medizin, sauberes Wasser oder Lebenserhaltung.
    // Krankenstationen halbieren neue Fälle und heilen schneller (Etappe 5).
    final unhealthy = missing.contains(ColonyNeed.medicine) || missing.contains(ColonyNeed.water) || missing.contains(ColonyNeed.lifeSupport);
    final care = population == 0 ? 0.0 : math.min(1.0, colonyCare(settlement) / population);
    if (unhealthy) {
      final healing = research.hasEffect(TechEffect.ancientHealing) ? 0.5 : 1.0;
      final cases = (population * ColonyHardship.sicknessRate * (1 - care / 2) * healing).ceil();
      record.sick = math.min(population, record.sick + cases);
    } else {
      record.sick = care >= 1 ? 0 : record.sick ~/ 2;
    }

    // Abwanderung.
    if (record.satisfaction < ColonyHardship.migrationBelow) {
      final leaving = math.max(1, (population * 0.05).round());
      _removeSettlers(record, leaving);
      // Sind alle fort, ist die Kolonie verloren.
      if (record.totalPopulation == 0) {
        _loseColony(record);
        return;
      }
      _radio(record, '$leaving ${leaving == 1 ? 'Siedler hat' : 'Siedler haben'} die Kolonie verlassen. Es fehlt: ${missing.map(colonyNeedLabel).join(', ')}.');
    }

    // Unruhen nach Ablauf der Frist, am Ende der Verlust.
    final overdue = record.shortages.values.any((start) => day - start >= ColonyHardship.graceDays);
    if (overdue) {
      record.unrest++;
      if (record.unrest >= ColonyHardship.unrestDaysToLoss) {
        _loseColony(record);
        return;
      }
      _radio(
        record,
        record.unrest == ColonyHardship.unrestDaysToLoss - 1
            ? 'Letzte Warnung: Morgen geben die Leute die Kolonie auf!'
            : 'Streik! Niemand arbeitet, bis ${record.shortages.keys.map(colonyNeedLabel).join(', ')} wieder da ist.',
      );
    } else if (record.shortages.isEmpty) {
      record.unrest = 0;
    }

    _growColony(record, settlement);
    _checkStage(record);
  }

  /// Nimmt [count] Siedler aus den stärksten Berufen weg.
  void _removeSettlers(ColonyRecord record, int count) {
    for (var i = 0; i < count; i++) {
      final largest = record.population.entries.where((e) => e.value > 0).fold<MapEntry<SettlerRole, int>?>(
        null,
        (best, e) => best == null || e.value > best.value ? e : best,
      );
      if (largest == null) break;
      record.population[largest.key] = largest.value - 1;
    }
    record.population.removeWhere((_, n) => n <= 0);
    record.sick = math.min(record.sick, record.totalPopulation);
  }

  /// Bei hoher Zufriedenheit und freiem Wohnraum kommt alle zwei Tage
  /// jemand dazu — in den Beruf mit den meisten freien Arbeitsplätzen.
  void _growColony(ColonyRecord record, Settlement settlement) {
    if (record.satisfaction < ColonyHardship.growthFrom || record.shortages.isNotEmpty || colonyHousing(settlement) <= record.totalPopulation) {
      record.growthDays = 0;
      return;
    }
    record.growthDays++;
    if (record.growthDays < 2) return;
    record.growthDays = 0;
    final jobs = colonyJobs(settlement);
    var role = SettlerRole.farmer;
    var bestFree = 0;
    for (final r in SettlerRole.values) {
      final free = (jobs[r] ?? 0) - (record.population[r] ?? 0);
      if (free > bestFree) {
        bestFree = free;
        role = r;
      }
    }
    record.population[role] = (record.population[role] ?? 0) + 1;
    _radio(record, 'Nachwuchs: jemand Neues arbeitet jetzt in ${settlerRoleLabel(role)}. ${record.totalPopulation} Siedler.');
  }

  /// Steigt die Kolonie eine Stufe auf, wenn genug Siedler da sind und die
  /// Bedürfnisse lange genug erfüllt waren.
  void _checkStage(ColonyRecord record) {
    if (record.stage + 1 >= colonyStages.length) return;
    final next = colonyStages[record.stage + 1];
    if (record.totalPopulation < next.minPopulation || record.satisfiedStreak < next.daysSatisfied) return;
    // Zur Stadt gehört laufender Export (Konzept: „alles erfüllt, Export läuft“).
    if (record.stage + 1 >= 3 && currentDay - record.lastExportDay > 2) return;
    record.stage++;
    record.satisfiedStreak = 0;
    final best = research.stat(StatId.colonyStage);
    if (record.stage > best) recordStat(StatId.colonyStage, record.stage - best);
    final newNeeds = next.needs.where((n) => !colonyStages[record.stage - 1].needs.contains(n));
    _radio(
      record,
      '${record.name} ist jetzt eine ${next.name}! Neu gebraucht: ${newNeeds.map(colonyNeedLabel).join(', ')}. Freigeschaltet: ${next.unlocks}.',
    );
    // Neue Hauptfiguren kommen mit der Stufe (Etappe 8).
    _showColonyFigure(record);
  }

  /// Übersicht einer Kolonie für die Anzeige.
  List<ColonyNeedRow> colonyNeedRows(ColonyRecord record) {
    final settlement = settlements[record.bodyId];
    if (settlement == null) return const [];
    final population = record.totalPopulation;
    return _inSite(settlement, () => [
      for (final need in record.stageInfo.needs)
        if (need != ColonyNeed.lifeSupport || ColonyBalance.lifeSupportFor(settlement.biome) != null)
        ColonyNeedRow(
          need: need,
          demand: colonyNeedResource(need) == null ? population : colonyDailyDemand(need, population, record.stage),
          supply: switch (need) {
            ColonyNeed.water => colonyWaterCapacity(settlement),
            ColonyNeed.housing => colonyHousing(settlement),
            ColonyNeed.lifeSupport => colonyLifeSupport(settlement) ?? population,
            ColonyNeed.power => (_poweredShare(record) * 100).round(),
            _ => _inStorages(colonyNeedResource(need)!),
          },
          met: record.lastNeeds[need],
          daysLeft: record.shortages[need] == null ? null : math.max(0, record.shortages[need]! + ColonyHardship.graceDays - currentDay),
        ),
    ]);
  }
}

/// Eine Zeile der Übersicht aller Kolonien (Etappe 4).
class ColonyOverviewRow {
  final String bodyId;
  final String name;
  final String system;
  final String stage;
  final int population;
  final double satisfaction;
  final List<ColonyNeed> shortages;
  final int unrest;
  final bool lost;

  /// Hier steht der Spieler gerade.
  final bool here;

  /// Wer die Kolonie übernommen hat (Etappe 7).
  final String? occupiedBy;

  const ColonyOverviewRow({
    this.occupiedBy,
    required this.bodyId,
    required this.name,
    required this.system,
    required this.stage,
    required this.population,
    required this.satisfaction,
    required this.shortages,
    required this.unrest,
    required this.lost,
    required this.here,
  });
}

/// Alles für die Kolonie-Übersicht (Taste O) der Kolonie, in der man steht.
class ColonyStatusState {
  final String name;
  final String stage;
  final double satisfaction;
  final int population;
  final int housing;
  final int sick;
  final int unrest;
  final bool lost;

  /// Je Beruf: Siedler, Arbeitsplätze, heute Arbeitende.
  final List<({SettlerRole role, int people, int jobs, int working})> roles;
  final List<ColonyNeedRow> needs;

  /// Was zur nächsten Stufe fehlt, `null` auf der höchsten.
  final String? nextStage;

  /// Ausbauziele ab Stufe Kolonie (Etappe 8), sonst leer.
  final List<({CityGoal goal, bool done})> goals;

  const ColonyStatusState({
    required this.name,
    required this.stage,
    required this.satisfaction,
    required this.population,
    required this.housing,
    required this.sick,
    required this.unrest,
    required this.lost,
    required this.roles,
    required this.needs,
    required this.nextStage,
    this.goals = const [],
  });
}

extension VoidTraderColonyStatus on VoidTraderGame {
  /// Übersicht der Kolonie, in der man gerade steht, sonst `null`.
  ColonyStatusState? get colonyStatus {
    final record = colonies[_site.id];
    if (record == null || mode.value != GameMode.planet) return null;
    final settlement = _site;
    final jobs = colonyJobs(settlement);
    final working = colonyWorkingToday(record, settlement);
    final next = record.stage + 1 < colonyStages.length ? colonyStages[record.stage + 1] : null;
    return ColonyStatusState(
      name: record.name,
      stage: record.stageInfo.name,
      satisfaction: record.satisfaction,
      population: record.totalPopulation,
      housing: colonyHousing(settlement),
      sick: record.sick,
      unrest: record.unrest,
      lost: record.lost,
      roles: [
        for (final role in SettlerRole.values)
          (role: role, people: record.population[role] ?? 0, jobs: jobs[role] ?? 0, working: working[role] ?? 0),
      ],
      needs: colonyNeedRows(record),
      nextStage: next == null
          ? null
          : '${next.name}: ab ${next.minPopulation} Siedlern und ${next.daysSatisfied} Tagen am Stück ohne Mangel '
                '(jetzt ${record.totalPopulation} Siedler, ${record.satisfiedStreak} Tage)'
                '${record.stage + 1 >= 3 ? ', dazu laufender Export' : ''}.',
      goals: record.stage < 2 ? const [] : [for (final goal in CityGoal.values) (goal: goal, done: cityGoalReached(record, goal))],
    );
  }

  /// Taste O: Kolonie-Übersicht ein- oder ausblenden — in einer Kolonie
  /// ihr Stand, sonst die Liste aller Kolonien.
  void toggleColonyStatus() {
    if (colonies.isEmpty) {
      feedbackMessage.value = 'Noch keine Kolonie — gründe eine mit einem Kolonie-Kit (Scan [P] im All).';
      return;
    }
    showColonyStatus.value = !showColonyStatus.value;
  }

  /// Alle Kolonien, die aktuelle zuerst (Etappe 4).
  List<ColonyOverviewRow> get coloniesOverview {
    final hereId = mode.value == GameMode.planet ? _site.id : null;
    final rows = [
      for (final record in colonies.values)
        ColonyOverviewRow(
          occupiedBy: record.occupiedBy,
          bodyId: record.bodyId,
          name: record.name,
          system: galaxy.system(record.systemId)?.name ?? record.systemId,
          stage: record.stageInfo.name,
          population: record.totalPopulation,
          satisfaction: record.satisfaction,
          shortages: record.shortages.keys.toList(),
          unrest: record.unrest,
          lost: record.lost,
          here: record.bodyId == hereId,
        ),
    ];
    rows.sort((a, b) => a.here == b.here ? 0 : (a.here ? -1 : 1));
    return rows;
  }
}
