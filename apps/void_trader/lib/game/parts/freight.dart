part of '../void_trader_game.dart';

/// Was ein Transporter in der Werft kostet.
const Map<Resource, int> freighterBuildCost = {
  Resource.ingot: 6,
  Resource.component: 4,
  Resource.circuit: 2,
  Resource.thruster: 1,
};

enum FreighterState {
  /// Wartet in der Werft auf einen Außenposten.
  hangar,

  /// Fliegt zum Außenposten.
  toOutpost,

  /// Lädt am Landepad des Außenpostens.
  loading,

  /// Fliegt zur Basis.
  toBase,

  /// Entlädt am Landepad der Basis.
  unloading,
}

/// Ein Drohnen-Transportschiff (Kays Wunsch 29.11.2026: „Vom Lager aus
/// sollen Drohnen-Transport-Raumschiffe das Lager leeren können und zu
/// meiner Basis fliegen“). Es pendelt zwischen dem eigenen Landepad eines
/// Außenpostens und dem eigenen Landepad der Basis — im Startsystem der
/// Heimatwelt — und fliegt dabei sichtbar durchs System.
class Freighter {
  final int id;

  /// Himmelskörper des Außenpostens, `null` solange nicht zugewiesen.
  String? outpostId;

  /// Außenposten der laufenden Fahrt (bleibt, auch wenn [outpostId]
  /// unterwegs zurückgenommen wird).
  String? tripOutpostId;

  FreighterState state = FreighterState.hangar;
  final Inventory cargo = Inventory();

  /// Laufende Flugstrecke und vergangene Zeit darauf.
  FreightRoute? route;
  double elapsed = 0;

  /// Sekunden am Landepad (Laden/Entladen).
  double dwell = 0;
  double _transfer = 0;

  /// Warum der Transporter gerade nicht weiterkommt, sonst `null`.
  String? problem;

  /// Abgeschlossene Lieferungen.
  int deliveries = 0;

  Freighter({required this.id});

  bool get flying => state == FreighterState.toOutpost || state == FreighterState.toBase;

  Map<String, Object?> toJson() => {
    'id': id,
    'outpost': outpostId,
    'trip': tripOutpostId,
    'state': state.name,
    'cargo': cargo.toJson(),
    'elapsed': elapsed,
    'dwell': dwell,
    'deliveries': deliveries,
  };

  factory Freighter.fromJson(Map<String, dynamic> json) {
    final freighter = Freighter(id: json['id'] as int)
      ..outpostId = json['outpost'] as String?
      ..tripOutpostId = json['trip'] as String?
      ..state = FreighterState.values.where((s) => s.name == json['state']).firstOrNull ?? FreighterState.hangar
      ..elapsed = (json['elapsed'] as num?)?.toDouble() ?? 0
      ..dwell = (json['dwell'] as num?)?.toDouble() ?? 0
      ..deliveries = json['deliveries'] as int? ?? 0;
    final cargo = json['cargo'];
    if (cargo is Map) freighter.cargo.restoreFromJson(cargo.cast<String, dynamic>());
    return freighter;
  }
}

/// Transporter bauen, zuweisen und pendeln lassen.
extension VoidTraderFreight on VoidTraderGame {
  /// Laderaum eines Transporters.
  static const int capacity = 60;

  /// Einheiten pro Sekunde beim Laden und Entladen.
  static const double transferRate = 15;
  double get handlingRate => transferRate * (research.isResearched(TechId.cargoGantry) ? 1.5 : 1) *
      (research.knows(SkillId.freight) ? 1.2 : 1);

  /// So lange steht ein Transporter mindestens am Pad.
  static const double minDwell = 3;

  /// Himmelskörper der Basis (im Startsystem die Heimatwelt).
  String get baseBodyId => space.system.homePlanet.id;

  /// Eigenes Landepad (Oberfläche) in [settlement], sonst `null`. In
  /// Landezonen zählt der Landeplatz des eigenen Schiffs nicht — dort
  /// braucht es ein selbst gebautes Pad.
  ({int x, int y})? freightPadOf(Settlement settlement) {
    for (final owned in settlement.ownedBuildings) {
      if (owned.z != vt_world.ZLevel.surface) continue;
      if (settlement.world.buildingAt(owned.x, owned.y, owned.z) == BuildingType.landingPad) return (x: owned.x, y: owned.y);
    }
    return null;
  }

  /// Transporter, die [outpostId] anfliegen.
  List<Freighter> freightersOf(String outpostId) => [
    for (final f in freighters)
      if (f.outpostId == outpostId) f,
  ];

  /// Baut in der Werft an [shipyard] einen Transporter.
  bool buildFreighter(({int x, int y}) shipyard) {
    // In Kolonien: Kolonie-Transporter für die Handelsroute (Etappe 6).
    if (colonies[_site.id] case final record?) return _buildColonyFreighter(record, shipyard);
    if (!research.hasEffect(TechEffect.shipAssembly)) {
      feedbackMessage.value = 'Noch nicht erforscht: „${techFor(TechId.launchClearance).name}“.';
      return false;
    }
    final supply = supplyAt(shipyard, BuildingType.shipyard);
    if (!supply.hasAll(freighterBuildCost)) {
      feedbackMessage.value = 'Für einen Transporter fehlt: ${missingText(freighterBuildCost, supply)}.';
      return false;
    }
    supply.take(freighterBuildCost);
    final id = freighters.fold(0, (highest, f) => math.max(highest, f.id)) + 1;
    freighters.add(Freighter(id: id));
    feedbackMessage.value = 'Transporter $id ist fertig — weise ihn am Landepad eines Außenpostens zu.';
    return true;
  }

  /// Schickt einen freien Transporter zum Außenposten, auf dem der Spieler
  /// gerade steht.
  bool assignFreighterHere() {
    final zone = expedition;
    if (zone == null) {
      feedbackMessage.value = 'Transporter werden am Landepad eines Außenpostens angefordert.';
      return false;
    }
    if (freightPadOf(zone.settlement) == null) {
      feedbackMessage.value = 'Der Außenposten braucht ein eigenes Landepad.';
      return false;
    }
    final free = freighters.where((f) => f.outpostId == null).firstOrNull;
    if (free == null) {
      feedbackMessage.value = 'Kein freier Transporter — bau einen in der Werft.';
      return false;
    }
    free
      ..outpostId = zone.body.id
      ..problem = null;
    feedbackMessage.value = 'Transporter ${free.id} fliegt jetzt für ${zone.body.name}.';
    return true;
  }

  /// Holt einen Transporter vom Außenposten zurück in die Werft; was er
  /// geladen hat, liefert er vorher ab.
  bool releaseFreighter(Freighter freighter) {
    if (freighter.outpostId == null) return false;
    freighter.outpostId = null;
    feedbackMessage.value = 'Transporter ${freighter.id} kehrt zur Basis zurück.';
    return true;
  }

  /// Ein Schritt für alle Transporter.
  void _tickFreighters(double dt) {
    // Transporter fliegen im Kepler-9-System; dorthin führt nach dem
    // Systemfehler kein Weg zurück — sie bleiben stehen.
    if (!inTutorialSystem) return;
    for (final freighter in freighters) {
      _tickFreighter(freighter, dt);
    }
  }

  void _tickFreighter(Freighter f, double dt) {
    switch (f.state) {
      case FreighterState.hangar:
        if (f.outpostId == null) return;
        _depart(f, from: baseBodyId, to: f.outpostId!, next: FreighterState.toOutpost);
      case FreighterState.toOutpost:
      case FreighterState.toBase:
        f.elapsed += dt;
        final route = f.route ??= _routeFor(f);
        if (f.elapsed < route.duration) return;
        f
          ..route = null
          ..elapsed = 0
          ..dwell = 0
          .._transfer = 0
          ..state = f.state == FreighterState.toOutpost ? FreighterState.loading : FreighterState.unloading;
      case FreighterState.loading:
        final outpost = f.outpostId == null || f.outpostId != f.tripOutpostId ? null : settlementForId(f.outpostId!);
        if (outpost == null) {
          // Abgezogen: mit dem, was an Bord ist, nach Hause.
          _depart(f, from: f.tripOutpostId ?? baseBodyId, to: baseBodyId, next: FreighterState.toBase);
          return;
        }
        f.dwell += dt;
        final pad = freightPadOf(outpost);
        if (pad == null) {
          f.problem = 'kein eigenes Landepad am Außenposten';
          return;
        }
        final loaded = _inSite(outpost, () => _loadFreighter(f, pad, dt));
        final full = f.cargo.bulkUnits >= capacity;
        if (f.dwell >= minDwell && f.cargo.bulkUnits > 0 && (full || loaded == 0)) {
          f.problem = null;
          _depart(f, from: f.outpostId!, to: baseBodyId, next: FreighterState.toBase);
        } else if (f.dwell >= minDwell && f.cargo.bulkUnits == 0) {
          f.problem = 'wartet auf Fracht';
        }
      case FreighterState.unloading:
        f.dwell += dt;
        final pad = freightPadOf(home);
        if (pad == null) {
          f.problem = 'kein eigenes Landepad auf der Heimatwelt';
          return;
        }
        if (f.cargo.bulkUnits > 0) {
          final moved = _inSite(home, () => _unloadFreighter(f, pad, dt));
          f.problem = moved == 0 && f._transfer >= 1 ? 'Lager am Heimat-Landepad voll' : null;
          if (f.cargo.bulkUnits > 0) return;
          f.deliveries++;
        }
        if (f.dwell < minDwell) return;
        f.problem = null;
        if (f.outpostId == null) {
          f
            .._transfer = 0
            ..state = FreighterState.hangar;
        } else {
          _depart(f, from: baseBodyId, to: f.outpostId!, next: FreighterState.toOutpost);
        }
    }
  }

  void _depart(Freighter f, {required String from, required String to, required FreighterState next}) {
    if (next == FreighterState.toOutpost) f.tripOutpostId = to;
    f
      ..state = next
      ..elapsed = 0
      ..dwell = 0
      .._transfer = 0
      ..route = from == to ? const FreightRoute([]) : _planRoute(from, to);
  }

  /// Route nach dem Laden eines Spielstands neu berechnen — abgeflogen
  /// ist der Transporter vor [Freighter.elapsed] Sekunden.
  FreightRoute _routeFor(Freighter f) {
    final outpost = f.tripOutpostId ?? baseBodyId;
    final departure = space.system.time - f.elapsed;
    return f.state == FreighterState.toOutpost
        ? _planRoute(baseBodyId, outpost, departure: departure)
        : _planRoute(outpost, baseBodyId, departure: departure);
  }

  /// Die Planeten kreisen: jede Route wird beim Abflug neu geplant und
  /// endet dort, wo das Ziel beim Eintreffen steht.
  FreightRoute _planRoute(String from, String to, {double? departure}) {
    if (from == to) return const FreightRoute([]);
    return FreightRoute.plan(system: space.system, lanes: space.network, fromId: from, toId: to, departure: departure);
  }

  /// Lädt aus den Lagern in Reichweite des Pads; liefert die Menge.
  int _loadFreighter(Freighter f, ({int x, int y}) pad, double dt) {
    f._transfer += handlingRate * dt;
    var budget = math.min(f._transfer.floor(), capacity - f.cargo.bulkUnits);
    var moved = 0;
    for (final source in storagesInRange(pad, BuildingType.landingPad, z: vt_world.ZLevel.surface)) {
      for (final entry in source.storage.items.snapshot.entries.toList()) {
        if (budget <= 0) break;
        if (entry.key == Resource.credits) continue;
        final amount = math.min(entry.value, budget);
        source.storage.items.remove(entry.key, amount);
        f.cargo.add(entry.key, amount);
        budget -= amount;
        moved += amount;
      }
    }
    f._transfer -= moved;
    if (moved == 0) f._transfer = math.min(f._transfer, 1);
    return moved;
  }

  /// Entlädt in die Lager in Reichweite des Heimat-Pads.
  int _unloadFreighter(Freighter f, ({int x, int y}) pad, double dt) {
    f._transfer += handlingRate * dt;
    final batch = <Resource, int>{};
    var budget = f._transfer.floor();
    for (final entry in f.cargo.snapshot.entries) {
      if (budget <= 0) break;
      final amount = math.min(entry.value, budget);
      batch[entry.key] = amount;
      budget -= amount;
    }
    if (batch.isEmpty) return 0;
    final left = _storeNear(pad, BuildingType.landingPad, batch, z: vt_world.ZLevel.surface);
    var moved = 0;
    for (final entry in batch.entries) {
      final stored = entry.value - (left[entry.key] ?? 0);
      if (stored <= 0) continue;
      f.cargo.remove(entry.key, stored);
      moved += stored;
    }
    f._transfer -= moved;
    if (moved == 0) f._transfer = math.min(f._transfer, 1);
    if (moved > 0) recordStat(StatId.droneDeliveries, moved);
    return moved;
  }

  /// Position und Winkel aller fliegenden Transporter (für die Flugszene).
  List<({double x, double y, double angle, int id})> get flyingFreighters => [
    if (inTutorialSystem)
    for (final f in freighters)
      if (f.flying)
        if ((f.route ??= _routeFor(f)).segments.isNotEmpty)
          () {
            final p = f.route!.at(f.elapsed);
            return (x: p.x, y: p.y, angle: p.angle, id: f.id);
          }(),
  ];

  /// „unterwegs nach Ferrum (40 s)“ usw.
  String freighterStatus(Freighter f) {
    final outpost = f.outpostId == null ? null : space.system.body(f.outpostId!)?.name;
    final remaining = f.route == null ? null : (f.route!.duration - f.elapsed).ceil();
    final eta = remaining == null || remaining <= 0 ? '' : ' (${remaining}s)';
    final text = switch (f.state) {
      FreighterState.hangar => 'in der Werft, frei',
      FreighterState.toOutpost => 'fliegt nach ${outpost ?? 'Hause'}$eta',
      FreighterState.loading => 'lädt auf ${outpost ?? '—'} (${f.cargo.bulkUnits}/$capacity)',
      FreighterState.toBase => 'bringt ${f.cargo.bulkUnits} Einheiten zur Heimatwelt$eta',
      FreighterState.unloading => 'entlädt auf der Heimatwelt (${f.cargo.bulkUnits} an Bord)',
    };
    return f.problem == null ? text : '$text — ${f.problem}';
  }
}
