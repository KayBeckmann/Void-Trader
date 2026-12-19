part of '../void_trader_game.dart';

/// Siedler (Roadmap Kolonie 19.12.2026, Etappe 2): Anwerben an
/// Allianz-Stationen, Passagiermodul, Aussteigen in der Kolonie, Wohnraum,
/// Arbeitsplätze und die Verwaltung als erste Hauptfigur.
extension VoidTraderSettlers on VoidTraderGame {
  /// Kojen aus eingebauten Passagiermodulen.
  int get berths => shipStats.berths;

  int get passengersAboard => passengers.values.fold(0, (sum, n) => sum + n);

  int get freeBerths => math.max(0, berths - passengersAboard);

  int _stationRoll(String stationId, int day) => _bodyHash(stationId, day * 7919);

  /// Wer an der angedockten Allianz-Station heute noch anheuern würde.
  Map<SettlerRole, int> get recruitOffer {
    final station = space.dockedStation;
    if (station == null || !dockedAtAlliance) return const {};
    final pool = ColonyBalance.recruitPool(dockedProfile?.role, _stationRoll(station.id, currentDay));
    final taken = recruitedOn(station.id);
    return {for (final e in pool.entries) e.key: math.max(0, e.value - (taken[e.key] ?? 0))};
  }

  /// Heute an [stationId] schon Angeworbene.
  Map<SettlerRole, int> recruitedOn(String stationId) {
    final entry = recruited[stationId];
    if (entry == null || entry.day != currentDay) return const {};
    return entry.counts;
  }

  /// Wirbt einen Siedler mit Beruf [role] an der angedockten Station an.
  bool recruitSettler(SettlerRole role) {
    final station = space.dockedStation;
    if (station == null || !dockedAtAlliance) {
      feedbackMessage.value = 'Siedler werben nur die Allianz-Stationen an.';
      return false;
    }
    if (berths <= 0) {
      feedbackMessage.value = 'Für Siedler braucht das Schiff ein Passagiermodul (Frachtslot) — es gibt sie beim Ausrüster.';
      return false;
    }
    if (freeBerths <= 0) {
      feedbackMessage.value = 'Alle $berths Kojen sind belegt.';
      return false;
    }
    if ((recruitOffer[role] ?? 0) <= 0) {
      feedbackMessage.value = 'Heute meldet sich hier niemand mehr für ${settlerRoleLabel(role)} — morgen wieder.';
      return false;
    }
    if (!inventory.has(Resource.credits, ColonyBalance.recruitPrice)) {
      feedbackMessage.value = 'Das Handgeld beträgt ${ColonyBalance.recruitPrice} Credits.';
      return false;
    }
    inventory.remove(Resource.credits, ColonyBalance.recruitPrice);
    passengers[role] = (passengers[role] ?? 0) + 1;
    final entry = recruited[station.id];
    final counts = entry != null && entry.day == currentDay ? entry.counts : <SettlerRole, int>{};
    counts[role] = (counts[role] ?? 0) + 1;
    recruited[station.id] = (day: currentDay, counts: counts);
    feedbackMessage.value = 'Siedlerin oder Siedler für ${settlerRoleLabel(role)} an Bord — $passengersAboard/$berths Kojen belegt.';
    return true;
  }

  // --- Wohnraum und Arbeitsplätze -----------------------------------------

  Iterable<BuildingType> _ownedTypes(Settlement settlement) sync* {
    for (final owned in settlement.ownedBuildings) {
      final type = settlement.world.buildingAt(owned.x, owned.y, owned.z);
      if (type != null && settlement.world.buildingAnchorAt(owned.x, owned.y, owned.z) == (x: owned.x, y: owned.y)) yield type;
    }
  }

  int _countOwned(Settlement settlement, BuildingType type) => _ownedTypes(settlement).where((t) => t == type).length;

  /// Wohnraum einer Kolonie: Hütten (Wohnmodule).
  int colonyHousing(Settlement settlement) => _countOwned(settlement, BuildingType.hut) * ColonyBalance.hutHousing;

  /// Ackerfelder einer Siedlung (selbst umgegraben).
  int _fieldCount(Settlement settlement) => settlement.world.tileTypeChanges.values.where((t) => t == vt_world.TileType.farmland).length;

  /// Arbeitsplätze je Beruf in einer Kolonie.
  Map<SettlerRole, int> colonyJobs(Settlement settlement) {
    var engineerSlots = 0;
    for (final type in _ownedTypes(settlement)) {
      if (ColonyBalance.engineerStations.contains(type)) engineerSlots += type == BuildingType.shipyard ? 2 : 1;
    }
    final pads = 1 + _countOwned(settlement, BuildingType.landingPad);
    return {
      SettlerRole.farmer: (_fieldCount(settlement) / ColonyBalance.fieldsPerFarmer).ceil(),
      SettlerRole.miner: _countOwned(settlement, BuildingType.storage) * ColonyBalance.minersPerStorage,
      SettlerRole.engineer: engineerSlots,
      SettlerRole.scientist: _countOwned(settlement, BuildingType.terminal) * ColonyBalance.scientistsPerTerminal,
      SettlerRole.trader: pads * ColonyBalance.tradersPerPad,
    };
  }

  /// Wer von [record] tatsächlich arbeitet: höchstens so viele wie
  /// Arbeitsplätze.
  Map<SettlerRole, int> colonyWorkers(ColonyRecord record, Settlement settlement) {
    final jobs = colonyJobs(settlement);
    return {for (final role in SettlerRole.values) role: math.min(record.population[role] ?? 0, jobs[role] ?? 0)};
  }

  // --- Aussteigen ---------------------------------------------------------

  /// Siedler an Bord steigen in der Kolonie aus, so weit der Wohnraum
  /// reicht. Die ersten bringen die Verwaltung mit.
  void _disembarkSettlers(ExpeditionState colony) {
    final record = colonies[colony.body.id];
    if (record == null || passengersAboard <= 0) return;
    if (record.lost) {
      feedbackMessage.value = '${record.name} ist aufgegeben — hier bleibt niemand.';
      return;
    }
    final free = colonyHousing(colony.settlement) - record.totalPopulation;
    if (free <= 0) {
      _radio(record, 'Wir haben keinen Platz mehr — die $passengersAboard an Bord bleiben, bis eine weitere Hütte steht.');
      return;
    }
    var moved = 0;
    for (final role in SettlerRole.values) {
      final aboard = passengers[role] ?? 0;
      final take = math.min(aboard, free - moved);
      if (take <= 0) continue;
      passengers[role] = aboard - take;
      record.population[role] = (record.population[role] ?? 0) + take;
      moved += take;
    }
    passengers.removeWhere((_, n) => n <= 0);
    recordStat(StatId.settlersArrived, moved);
    final first = record.adminName == null;
    if (first) record.adminName = colonyAdminNames[_bodyHash(colony.body.id, 0xad) % colonyAdminNames.length];
    _showColonyFigure(record);
    final rest = passengersAboard > 0 ? ' $passengersAboard bleiben an Bord — es fehlt Wohnraum.' : '';
    _radio(
      record,
      first
          ? 'Hier ${record.adminName}, ich übernehme die Verwaltung. $moved Leute sind angekommen.$rest Sprich mich an, ich habe Aufträge.'
          : '$moved Leute sind ausgestiegen — jetzt ${record.totalPopulation} in ${record.name}.$rest',
    );
  }

  /// Funkmeldung der Verwaltung einer Kolonie.
  void _radio(ColonyRecord record, String text) {
    feedbackMessage.value = 'Funk aus ${record.name}${record.adminName == null ? '' : ' (${record.adminName})'}: $text';
  }

  // --- Arbeitstag ---------------------------------------------------------

  /// Was die Siedler aller Kolonien an [days] vergangenen Tagen geschafft
  /// haben: Felder ernten und bestellen, fördern, forschen, handeln.
  void _colonyWorkday(int days) {
    if (days <= 0) return;
    for (final record in colonies.values) {
      final settlement = settlements[record.bodyId];
      if (settlement == null || record.lost) continue;
      _inSite(settlement, () {
        for (var i = 0; i < days; i++) {
          final day = currentDay - days + 1 + i;
          if (record.totalPopulation > 0) _workColony(record, settlement, day);
          _colonyNeedsDay(record, settlement, day);
          _checkAllianceQuota(record, day);
        }
      });
    }
  }

  /// Wer heute arbeitet: Arbeitsplätze besetzt, ohne Kranke, gemindert
  /// durch geringe Zufriedenheit, im Streik niemand (Etappe 3).
  Map<SettlerRole, int> colonyWorkingToday(ColonyRecord record, Settlement settlement) {
    final population = record.totalPopulation;
    if (population == 0) return {for (final role in SettlerRole.values) role: 0};
    final factor = colonyProductivity(record) * (population - record.sick) / population;
    return {for (final e in colonyWorkers(record, settlement).entries) e.key: (e.value * factor).round()};
  }

  void _workColony(ColonyRecord record, Settlement settlement, int day) {
    final workers = colonyWorkingToday(record, settlement);
    final central = storages.values.where((s) => s.central).firstOrNull ?? storages.values.firstOrNull;
    void store(Resource resource, int amount) {
      if (central == null || amount <= 0) return;
      central.items.add(resource, math.min(amount, central.freeSpace));
    }

    // Agrar: reife Felder ernten, leere neu bestellen.
    var fields = workers[SettlerRole.farmer]! * ColonyBalance.fieldsPerFarmer;
    final farmland = [
      for (final entry in settlement.world.tileTypeChanges.entries)
        if (entry.value == vt_world.TileType.farmland) entry.key,
    ]..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
    for (final key in farmland) {
      if (fields <= 0) break;
      fields--;
      final crop = crops[key];
      if (crop == null) {
        crops[key] = Crop();
      } else if (crop.isReady) {
        store(Resource.food, droneYield);
        crops[key] = Crop();
      }
    }

    // Hydroponik mit Strom (Etappe 5).
    store(Resource.food, _poweredCount(settlement, BuildingType.hydroponics) * ColonyBalance.hydroponicsFood);

    // Bergbau.
    final secondary = settlement.biome == 'volcanic' || settlement.biome == 'terran' || settlement.biome == null ? Resource.coal : Resource.crystal;
    final miners = workers[SettlerRole.miner]!;
    for (final entry in ColonyBalance.minerDaily.entries) {
      store(entry.key, entry.value * miners);
    }
    store(secondary, (miners + day % 2) ~/ 2);
    // Spezialität des Planeten (Etappe 6): eine Einheit mehr je Siedler im
    // Bergbau bzw. — auf gemäßigten Welten — je Siedler in der Agrar.
    final specialty = ColonyBalance.specialtyFor(settlement.biome);
    store(specialty, specialty == Resource.food ? workers[SettlerRole.farmer]! : miners);

    // Forschung und Handel: mit Markt handeln die Händler (Etappe 6), ohne
    // nur Kleinhandel.
    research.points += workers[SettlerRole.scientist]! * ColonyBalance.scientistPointsPerDay;
    final traders = workers[SettlerRole.trader]!;
    if (_hasMarket(settlement)) {
      _tradeAtColonyMarket(record, settlement, traders);
    } else {
      inventory.add(Resource.credits, traders * ColonyBalance.traderCreditsPerDay);
    }
  }

  /// Ob die Station bei [anchor] in einer Kolonie von Technik besetzt ist:
  /// die Stationen der Reihe nach (Ebene, Zeile, Spalte), so viele wie
  /// Siedler in der Technik arbeiten.
  bool _staffedStation(({int x, int y}) anchor, int z) {
    final record = colonies[_site.id];
    final engineers = record?.population[SettlerRole.engineer] ?? 0;
    if (engineers <= 0) return false;
    final stations = <({int x, int y, int z})>[];
    for (final owned in _site.ownedBuildings) {
      final type = simulationWorld.buildingAt(owned.x, owned.y, owned.z);
      if (type == null || !ColonyBalance.engineerStations.contains(type)) continue;
      if (simulationWorld.buildingAnchorAt(owned.x, owned.y, owned.z) != (x: owned.x, y: owned.y)) continue;
      for (var i = 0; i < (type == BuildingType.shipyard ? 2 : 1); i++) {
        stations.add(owned);
      }
    }
    stations.sort((a, b) => a.z != b.z ? b.z.compareTo(a.z) : (a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x)));
    return stations.take(engineers).any((s) => s.x == anchor.x && s.y == anchor.y && s.z == z);
  }

  /// Geschwindigkeitsfaktor durch Technik (1 ohne Besetzung).
  double _staffFactor(({int x, int y}) anchor, int z) => _staffedStation(anchor, z) ? 1 + ColonyBalance.engineerBoost : 1;

  // --- Verwaltung ---------------------------------------------------------

  /// Wo die Verwaltung steht: neben dem Wohnmodul des Kits.
  static ({int x, int y}) get adminSpot => (x: ExpeditionState.shipAnchor.x + 5, y: ExpeditionState.shipAnchor.y + 2);

  void _showColonyFigure(ColonyRecord record) {
    if (record.adminName == null || colonyFigures.containsKey(record.bodyId)) return;
    final villager = vt_world.Villager(
      id: 'admin-${record.bodyId}',
      name: record.adminName!,
      role: 'Verwaltung',
      sprite: _bodyHash(record.bodyId, 0x5) % 2 == 0 ? 'villager_4' : 'villager_5',
      home: vt_world.VillageSpot.houseA,
      work: vt_world.VillageSpot.noticeBoard,
      greeting: '',
    );
    final spot = adminSpot;
    final component = NpcComponent(npc: Npc(id: villager.id, type: NpcType.colonist), villager: villager, position: _pixelForWorldTile(spot.x, spot.y))
      ..hidden = _site.id != record.bodyId;
    colonyFigures[record.bodyId] = component;
    world.add(component);
  }

  /// Nur die Verwaltung der Kolonie, in der man steht, ist zu sehen.
  void _updateColonyFigures() {
    for (final entry in colonyFigures.entries) {
      entry.value.hidden = mode.value != GameMode.planet || _site.id != entry.key || currentZLevel.value != vt_world.ZLevel.surface;
    }
  }

  /// Verwaltung in Reichweite des Spielers, oder `null`.
  ColonyRecord? get adminNearPlayer {
    final figure = colonyFigures[_site.id];
    if (figure == null || figure.hidden) return null;
    final here = _worldTileFor(player.position);
    final there = _worldTileFor(figure.position);
    // Eine Kachel Abstand: so kommt man sich mit dem Schiff daneben nicht in die Quere.
    if (math.max(simulationWorld.deltaX(here.x, there.x).abs(), (here.y - there.y).abs()) > 1) return null;
    return colonies[_site.id];
  }

  /// Ob [tile] die Kachel der Verwaltung ist.
  bool _isAdminTile(({int x, int y}) tile) {
    final figure = colonyFigures[_site.id];
    if (figure == null || figure.hidden) return false;
    return _worldTileFor(figure.position) == tile;
  }

  /// Fortschritt eines Auftrags als Text, z. B. „1/2 Hütten“.
  (int have, String label) _taskProgress(ColonyRecord record, ColonyTask task, Settlement settlement) {
    switch (task.kind) {
      case ColonyTaskKind.build:
        return (_countOwned(settlement, task.building!), buildingDefinitionFor(task.building!).name);
      case ColonyTaskKind.fields:
        return (_fieldCount(settlement), 'Felder');
      case ColonyTaskKind.deliver:
        return (_colonySupply().count(task.resource!), VoidTraderGame.resourceLabel(task.resource!));
      case ColonyTaskKind.population:
        return (record.totalPopulation, 'Siedler');
    }
  }

  MaterialSupply _colonySupply() => MaterialSupply(backpack: inventory, storages: [for (final s in storages.values) s.items]);

  /// Spricht die Verwaltung an: Lagebericht und Auftrag; ist der Auftrag
  /// erfüllt, gibt es die Belohnung und den nächsten.
  void talkToColonyAdmin(ColonyRecord record) {
    final settlement = settlements[record.bodyId]!;
    final speaker = '${record.adminName} · Verwaltung ${record.name}';
    final status = colonyStatusLine(record, settlement);
    if (record.taskIndex >= colonyTasks.length) {
      say(DialogLine(speaker: speaker, text: 'Alles läuft. Wir melden uns, wenn wir etwas brauchen.', hint: status));
      return;
    }
    final task = colonyTasks[record.taskIndex];
    final (have, label) = _taskProgress(record, task, settlement);
    if (have >= task.amount) {
      if (task.kind == ColonyTaskKind.deliver) _colonySupply().take({task.resource!: task.amount});
      record.taskIndex++;
      inventory.add(Resource.credits, task.rewardCredits);
      research.points += task.rewardPoints;
      final reward = [
        if (task.rewardCredits > 0) '${task.rewardCredits} Credits',
        if (task.rewardPoints > 0) '${task.rewardPoints} FP',
      ].join(' und ');
      say(DialogLine(speaker: '$speaker · ${task.title}', text: task.thanks, hint: 'Belohnung: $reward'));
      feedbackMessage.value = 'Auftrag „${task.title}“ erledigt: $reward.';
      return;
    }
    say(DialogLine(speaker: '$speaker · ${task.title}', text: task.request, hint: 'Stand: $have/${task.amount} $label · $status'));
  }

  /// Einzeilige Lage einer Kolonie: Siedler, Wohnraum, Arbeit.
  String colonyStatusLine(ColonyRecord record, Settlement settlement) {
    final workers = colonyWorkingToday(record, settlement);
    final working = workers.values.fold(0, (sum, n) => sum + n);
    return '${record.stageInfo.name}: ${record.totalPopulation} Siedler, Wohnraum ${colonyHousing(settlement)}, $working arbeiten, '
        'Zufriedenheit ${record.satisfaction.round()} %${record.shortages.isEmpty ? '' : ' · Mangel: ${record.shortages.keys.map(colonyNeedLabel).join(', ')}'}';
  }

  // --- Spielstand ---------------------------------------------------------

  Map<String, Object?> settlersToJson() => {
    'passengers': {for (final e in passengers.entries) e.key.name: e.value},
    'recruited': {
      for (final e in recruited.entries)
        e.key: {'day': e.value.day, 'counts': {for (final c in e.value.counts.entries) c.key.name: c.value}},
    },
  };

  void restoreSettlersFromJson(Map<String, dynamic> json) {
    SettlerRole? role(Object? name) => SettlerRole.values.where((r) => r.name == name).firstOrNull;
    for (final e in (json['passengers'] as Map? ?? const {}).entries) {
      if (role(e.key) case final r?) passengers[r] = (e.value as num).toInt();
    }
    for (final e in (json['recruited'] as Map? ?? const {}).entries) {
      final raw = (e.value as Map).cast<String, dynamic>();
      recruited[e.key as String] = (
        day: (raw['day'] as num).toInt(),
        counts: {
          for (final c in (raw['counts'] as Map? ?? const {}).entries)
            ?role(c.key): (c.value as num).toInt(),
        },
      );
    }
    for (final record in colonies.values) {
      _showColonyFigure(record);
    }
  }
}
