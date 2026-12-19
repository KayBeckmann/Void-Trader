part of '../void_trader_game.dart';

/// Kolonie-Markt im Panel des Marktkiosks einer Kolonie.
class ColonyMarketState {
  final String name;
  final Resource specialty;
  final int traders;
  final int capacity;

  /// Je Ware: Preis beim Export (Ankauf durch Händler) bzw. Import, im
  /// Lager, ob markiert.
  final List<({Resource resource, int price, int stock, bool active})> exports;
  final List<({Resource resource, int price, int stock, bool active})> imports;
  final int lastIncome;
  final int lastCost;

  /// Handelsroute der Kolonie-Transporter.
  final int freighters;
  final String? routeStation;
  final double routeProgress;
  final String? lastTrip;

  /// Lieferquote der Allianz-Kolonie, sonst `null`.
  final String? quota;

  const ColonyMarketState({
    required this.name,
    required this.specialty,
    required this.traders,
    required this.capacity,
    required this.exports,
    required this.imports,
    required this.lastIncome,
    required this.lastCost,
    required this.freighters,
    required this.routeStation,
    required this.routeProgress,
    required this.lastTrip,
    required this.quota,
  });
}

/// Wirtschaft der Kolonien (Roadmap Kolonie 19.12.2026, Etappe 6):
/// Spezialisierung, Kolonie-Markt mit Händlern, Lieferquoten der Allianz,
/// Orbitaldepot und Handelsrouten der Kolonie-Transporter.
extension VoidTraderColonyEconomy on VoidTraderGame {
  /// Waren, die der Kolonie-Markt exportieren kann.
  static const List<Resource> exportGoods = [
    Resource.food,
    Resource.stone,
    Resource.ore,
    Resource.wood,
    Resource.coal,
    Resource.crystal,
    Resource.ingot,
    Resource.component,
    Resource.circuit,
  ];

  /// Waren, die der Kolonie-Markt einführen kann.
  static const List<Resource> importGoods = [
    Resource.food,
    Resource.medicine,
    Resource.stone,
    Resource.component,
    Resource.luxury,
    Resource.coal,
    Resource.wood,
  ];

  Resource specialtyOf(ColonyRecord record) => ColonyBalance.specialtyFor(settlements[record.bodyId]?.biome);

  bool _hasMarket(Settlement settlement) => _countOwned(settlement, BuildingType.market) > 0;

  /// Zielbestand eines Imports: Bedarf für [ColonyBalance.importDays] Tage,
  /// sonst die Export-Reserve.
  int _importTarget(ColonyRecord record, Resource resource) {
    for (final need in record.stageInfo.needs) {
      if (colonyNeedResource(need) == resource) {
        return colonyDailyDemand(need, record.totalPopulation, record.stage) * ColonyBalance.importDays;
      }
    }
    return ColonyBalance.exportReserve;
  }

  /// Ein Handelstag am Kolonie-Markt: erst Importe (Bedarf), dann Exporte;
  /// zusammen höchstens so viele Einheiten, wie die Händler schaffen.
  void _tradeAtColonyMarket(ColonyRecord record, Settlement settlement, int traders) {
    // Eigene Station im System: 50 % mehr Umsatz (Ausbauziel, Etappe 8).
    var budget = (traders * ColonyBalance.traderUnitsPerDay * (cityGoalReached(record, CityGoal.station) ? 1.5 : 1)).round();
    var cost = 0, income = 0;
    for (final resource in importGoods) {
      if (budget <= 0) break;
      if (!record.imports.contains(resource)) continue;
      final price = ColonyBalance.importPrice(resource);
      if (price == null) continue;
      final want = _importTarget(record, resource) - _inStorages(resource);
      final affordable = inventory.count(Resource.credits) ~/ price;
      final amount = [want, budget, affordable].reduce(math.min);
      if (amount <= 0) continue;
      final stored = amount - (_storeAnywhere({resource: amount})[resource] ?? 0);
      if (stored <= 0) continue;
      inventory.remove(Resource.credits, stored * price);
      cost += stored * price;
      budget -= stored;
    }
    final specialty = specialtyOf(record);
    for (final resource in exportGoods) {
      if (budget <= 0) break;
      if (!record.exports.contains(resource)) continue;
      final price = ColonyBalance.exportPrice(resource, specialty: resource == specialty);
      if (price == null) continue;
      final amount = math.min(budget, _inStorages(resource) - ColonyBalance.exportReserve);
      if (amount <= 0) continue;
      _takeFromStorages(resource, amount);
      inventory.add(Resource.credits, amount * price);
      income += amount * price;
      budget -= amount;
    }
    record
      ..lastIncome = income
      ..lastCost = cost;
    if (income > 0) record.lastExportDay = currentDay;
  }

  // --- Ausbauziele (Etappe 8) ----------------------------------------------

  /// Ob die Kolonie ein Ausbauziel erreicht hat.
  bool cityGoalReached(ColonyRecord record, CityGoal goal) => switch (goal) {
    CityGoal.station => constructions.any((c) => c.kind == ConstructionKind.station && c.complete && c.systemId == record.systemId && c.ownerId == playerId),
    CityGoal.gate => galaxy.neighbours(record.systemId).isNotEmpty,
    CityGoal.fusion => settlements[record.bodyId] != null && _countOwned(settlements[record.bodyId]!, BuildingType.fusionReactor) > 0,
  };

  /// Legt Ware in die Lager der aktiven Siedlung, das Hauptlager zuerst;
  /// liefert, was nicht mehr passte.
  Map<Resource, int> _storeAnywhere(Map<Resource, int> items) {
    final left = Map.of(items);
    final ordered = storages.values.toList()..sort((a, b) => (b.central ? 1 : 0) - (a.central ? 1 : 0));
    for (final storage in ordered) {
      for (final entry in left.entries.toList()) {
        final put = math.min(entry.value, storage.freeSpace);
        if (put <= 0) continue;
        storage.items.add(entry.key, put);
        left[entry.key] = entry.value - put;
      }
    }
    left.removeWhere((_, n) => n <= 0);
    return left;
  }

  ColonyRecord? get _colonyHere => mode.value == GameMode.planet ? colonies[_site.id] : null;

  void toggleColonyExport(Resource resource) {
    final record = _colonyHere;
    if (record == null) return;
    if (!record.exports.remove(resource)) record.exports.add(resource);
    feedbackMessage.value = 'Export ${VoidTraderGame.resourceLabel(resource)}: ${record.exports.contains(resource) ? 'an' : 'aus'}.';
  }

  void toggleColonyImport(Resource resource) {
    final record = _colonyHere;
    if (record == null) return;
    if (!record.imports.remove(resource)) record.imports.add(resource);
    feedbackMessage.value = 'Import ${VoidTraderGame.resourceLabel(resource)}: ${record.imports.contains(resource) ? 'an' : 'aus'}.';
  }

  /// Panel des Marktkiosks in der Kolonie, in der man steht.
  ColonyMarketState? get colonyMarket {
    final record = _colonyHere;
    if (record == null) return null;
    final settlement = _site;
    final specialty = specialtyOf(record);
    final traders = colonyWorkingToday(record, settlement)[SettlerRole.trader] ?? 0;
    final station = record.routeStationId == null ? null : galaxyBody(record.routeStationId!);
    final contract = allianceContract;
    return ColonyMarketState(
      name: record.name,
      specialty: specialty,
      traders: traders,
      capacity: traders * ColonyBalance.traderUnitsPerDay,
      exports: [
        for (final resource in exportGoods)
          if (ColonyBalance.exportPrice(resource, specialty: resource == specialty) case final price?)
            (resource: resource, price: price, stock: _inStorages(resource), active: record.exports.contains(resource)),
      ],
      imports: [
        for (final resource in importGoods)
          if (ColonyBalance.importPrice(resource) case final price?)
            (resource: resource, price: price, stock: _inStorages(resource), active: record.imports.contains(resource)),
      ],
      lastIncome: record.lastIncome,
      lastCost: record.lastCost,
      freighters: record.freighters,
      routeStation: station?.name,
      routeProgress: record.routeProgress,
      lastTrip: record.lastTrip,
      quota: record.alliance && contract != null ? quotaLabel(record, contract) : null,
    );
  }

  // --- Lieferquote ---------------------------------------------------------

  String quotaLabel(ColonyRecord record, AllianceContract contract) {
    final due = contract.quotaDay ?? (record.foundedDay + ColonyBalance.quotaIntervalDays);
    final amount = ColonyBalance.quotaAmount(record.totalPopulation);
    final resource = VoidTraderGame.resourceLabel(specialtyOf(record));
    return 'Lieferquote: $amount $resource bis Tag $due (aus den Lagern der Kolonie)'
        '${contract.lastQuota == null ? '' : ' · zuletzt: ${contract.lastQuota}'}';
  }

  /// Ist die Quote fällig, holt die Allianz sie aus den Lagern der Kolonie
  /// ab und zahlt den festen Preis; was fehlt, wird als Strafe Schuld.
  void _checkAllianceQuota(ColonyRecord record, int day) {
    final contract = allianceContract;
    if (!record.alliance || contract == null || record.lost) return;
    contract.quotaDay ??= record.foundedDay + ColonyBalance.quotaIntervalDays;
    if (day < contract.quotaDay!) return;
    final resource = specialtyOf(record);
    final amount = ColonyBalance.quotaAmount(record.totalPopulation);
    final delivered = _takeFromStorages(resource, amount);
    final price = ((ColonyBalance.exportPrice(resource, specialty: false) ?? 5) * ColonyBalance.quotaPriceFactor).round();
    inventory.add(Resource.credits, delivered * price);
    final missing = amount - delivered;
    contract
      ..debt += missing * ColonyBalance.quotaPenaltyPerUnit
      ..quotaDay = day + ColonyBalance.quotaIntervalDays
      ..lastQuota = '$delivered/$amount geliefert';
    _radio(
      record,
      missing == 0
          ? 'Die Allianz hat die Lieferquote abgeholt: $delivered ${VoidTraderGame.resourceLabel(resource)} für ${delivered * price} Credits.'
          : 'Lieferquote verfehlt: nur $delivered von $amount ${VoidTraderGame.resourceLabel(resource)}. Strafe ${missing * ColonyBalance.quotaPenaltyPerUnit} Credits auf die Pacht.',
    );
  }

  // --- Orbitaldepot --------------------------------------------------------

  /// Kolonie mit Orbitaldepot, an deren Planet das Schiff gerade ist.
  ColonyRecord? get depotColony {
    if (!inSpace) return null;
    final body = space.nearbyBody;
    final record = body == null ? null : colonies[body.id];
    final settlement = record == null ? null : settlements[record.bodyId];
    if (record == null || settlement == null || record.lost) return null;
    return _countOwned(settlement, BuildingType.orbitalDepot) > 0 ? record : null;
  }

  /// Lädt die ganze Fracht (ohne Treibstoff) über das Depot in die Kolonie.
  int depotUnload() {
    final record = depotColony;
    if (record == null) return 0;
    final items = {
      for (final entry in ship.cargo.snapshot.entries)
        if (entry.key != Resource.fuel && entry.value > 0) entry.key: entry.value,
    };
    final left = _inSite(settlements[record.bodyId]!, () => _storeAnywhere(items));
    var moved = 0;
    for (final entry in items.entries) {
      final stored = entry.value - (left[entry.key] ?? 0);
      ship.cargo.remove(entry.key, stored);
      moved += stored;
    }
    feedbackMessage.value = moved > 0 ? '$moved Einheiten über das Orbitaldepot nach ${record.name} geliefert.' : 'Nichts abzuladen oder die Lager sind voll.';
    return moved;
  }

  /// Holt Exportwaren (über der Reserve) aus der Kolonie in den Frachtraum.
  int depotLoadExports() {
    final record = depotColony;
    if (record == null) return 0;
    var moved = 0;
    _inSite(settlements[record.bodyId]!, () {
      for (final resource in exportGoods) {
        if (!record.exports.contains(resource)) continue;
        final amount = math.min(ship.freeCargoSpace, _inStorages(resource) - ColonyBalance.exportReserve);
        if (amount <= 0) continue;
        _takeFromStorages(resource, amount);
        ship.cargo.add(resource, amount);
        moved += amount;
      }
    });
    feedbackMessage.value = moved > 0 ? '$moved Einheiten Exportware über das Orbitaldepot geladen.' : 'Keine Exportware über der Reserve (oder Laderaum voll).';
    return moved;
  }

  // --- Handelsroute --------------------------------------------------------

  /// Stationen im System der Kolonie.
  List<CelestialBody> _routeStations(ColonyRecord record) {
    final system = _systemCache.putIfAbsent(record.systemId, () => buildSystem(record.systemId));
    return system.stations.toList();
  }

  /// Wechselt die Handelsroute der Kolonie-Transporter zur nächsten Station
  /// im System (zuletzt: keine).
  void cycleTradeRoute() {
    final record = _colonyHere;
    if (record == null) return;
    final stations = _routeStations(record);
    if (stations.isEmpty) {
      feedbackMessage.value = 'In diesem System gibt es keine Station — bau einen Handelsposten im All.';
      return;
    }
    final index = stations.indexWhere((s) => s.id == record.routeStationId);
    final next = index + 1 < stations.length ? stations[index + 1] : null;
    record
      ..routeStationId = next?.id
      ..routeProgress = 0;
    feedbackMessage.value = next == null ? 'Handelsroute aufgehoben.' : 'Handelsroute: ${record.name} ⇄ ${next.name}.';
  }

  /// Fahrzeit der Handelsroute einer Kolonie in Sekunden.
  double tradeTripSeconds(ColonyRecord record) {
    final colony = galaxyBody(record.bodyId);
    final station = record.routeStationId == null ? null : galaxyBody(record.routeStationId!);
    if (colony == null || station == null) return double.infinity;
    final dx = colony.startX - station.startX, dy = colony.startY - station.startY;
    return ColonyBalance.tripSeconds(math.sqrt(dx * dx + dy * dy));
  }

  /// Kolonie-Transporter auf ihrer Handelsroute im aktuellen System (für
  /// Flugszene und Radar): bis zur Hälfte der Rundfahrt zur Station, dann
  /// zurück; mehrere fliegen im Verband. Kennungen ab 1000, damit sie sich
  /// nicht mit den Transportern der Heimatwelt überschneiden.
  List<({double x, double y, double angle, int id, String label})> get colonyFreighterShips {
    final ships = <({double x, double y, double angle, int id, String label})>[];
    var id = 1000;
    for (final record in colonies.values) {
      if (record.freighters <= 0 || record.routeStationId == null || record.lost) continue;
      final colony = space.system.body(record.bodyId);
      final station = space.system.body(record.routeStationId!);
      if (colony == null || station == null) continue;
      final outbound = record.routeProgress < 0.5;
      final t = outbound ? record.routeProgress * 2 : (1 - record.routeProgress) * 2;
      // Start und Ziel am Rand der Körper, nicht in ihrer Mitte.
      final dx = station.x - colony.x, dy = station.y - colony.y;
      final length = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      final ux = dx / length, uy = dy / length;
      final fromX = colony.x + ux * colony.radius, fromY = colony.y + uy * colony.radius;
      final toX = station.x - ux * station.radius, toY = station.y - uy * station.radius;
      final x = fromX + (toX - fromX) * t, y = fromY + (toY - fromY) * t;
      final angle = math.atan2(outbound ? dy : -dy, outbound ? dx : -dx);
      for (var i = 0; i < math.min(record.freighters, 4); i++) {
        // Verband: seitlich versetzt hintereinander.
        final back = i * 18.0, side = (i.isOdd ? 1 : -1) * (i == 0 ? 0 : 12.0);
        ships.add((
          x: x - math.cos(angle) * back - math.sin(angle) * side,
          y: y - math.sin(angle) * back + math.cos(angle) * side,
          angle: angle,
          id: id++,
          label: 'Transporter ${record.name}',
        ));
      }
    }
    return ships;
  }

  /// Die Kolonie-Transporter fahren ihre Routen, auch wenn man woanders ist.
  void _tickColonyRoutes(double dt) {
    for (final record in colonies.values) {
      if (record.freighters <= 0 || record.routeStationId == null || record.lost) continue;
      final trip = tradeTripSeconds(record);
      if (!trip.isFinite) continue;
      record.routeProgress += dt / trip;
      while (record.routeProgress >= 1) {
        record.routeProgress -= 1;
        _completeTrip(record);
      }
    }
  }

  /// Eine Rundfahrt: Exporte an der Station verkaufen, Importe dort kaufen.
  void _completeTrip(ColonyRecord record) {
    final settlement = settlements[record.bodyId];
    final station = galaxyBody(record.routeStationId!);
    if (settlement == null || station == null) return;
    final market = stationProfileFor(station.id, role: station.role).market;
    // Tor-Anbindung: die Transporter laden doppelt (Ausbauziel, Etappe 8).
    final capacity = ColonyBalance.freighterCapacity * record.freighters * (cityGoalReached(record, CityGoal.gate) ? 2 : 1);
    _inSite(settlement, () {
      var room = capacity;
      var income = 0, cost = 0, sold = 0, bought = 0;
      for (final resource in exportGoods) {
        if (room <= 0) break;
        final price = market.buys[resource];
        if (!record.exports.contains(resource) || price == null) continue;
        final amount = math.min(room, _inStorages(resource) - ColonyBalance.exportReserve);
        if (amount <= 0) continue;
        _takeFromStorages(resource, amount);
        inventory.add(Resource.credits, amount * price);
        income += amount * price;
        sold += amount;
        room -= amount;
      }
      room = capacity;
      for (final resource in importGoods) {
        if (room <= 0) break;
        final price = market.sells[resource];
        if (!record.imports.contains(resource) || price == null) continue;
        final want = _importTarget(record, resource) - _inStorages(resource);
        final amount = [want, room, inventory.count(Resource.credits) ~/ price].reduce(math.min);
        if (amount <= 0) continue;
        final stored = amount - (_storeAnywhere({resource: amount})[resource] ?? 0);
        inventory.remove(Resource.credits, stored * price);
        cost += stored * price;
        bought += stored;
        room -= stored;
      }
      record.lastTrip = '$sold verkauft (+$income Cr), $bought gekauft (−$cost Cr) bei ${station.name}';
      if (income > 0) record.lastExportDay = currentDay;
    });
  }

  /// Baut in der Werft einer Kolonie einen Kolonie-Transporter für ihre
  /// Handelsroute.
  bool _buildColonyFreighter(ColonyRecord record, ({int x, int y}) shipyard) {
    final supply = supplyAt(shipyard, BuildingType.shipyard);
    if (!supply.hasAll(freighterBuildCost)) {
      feedbackMessage.value = 'Für einen Transporter fehlt: ${missingText(freighterBuildCost, supply)}.';
      return false;
    }
    supply.take(freighterBuildCost);
    record.freighters++;
    feedbackMessage.value = 'Kolonie-Transporter fertig (${record.freighters}) — die Handelsroute wählst du am Marktkiosk.';
    return true;
  }
}
