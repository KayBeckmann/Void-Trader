part of '../void_trader_game.dart';

/// Eine Bauoption im Baumenü des Alls.
class SpaceBuildOption {
  final ConstructionKind kind;
  final String label;
  final String description;
  final Map<Resource, int> cost;

  /// Warum hier nicht gebaut werden kann, oder `null`.
  final String? blocker;

  /// Tor: Zielsystem.
  final String? target;

  const SpaceBuildOption({required this.kind, required this.label, required this.description, required this.cost, this.blocker, this.target});
}

/// Bauen im All (Roadmap Galaxie, Etappe 5): Stationen, Ringbahnen und
/// Sternentore. Jedes Vorhaben ist erst eine Baustelle, die mit Material
/// aus dem Frachtraum beliefert wird — auch in mehreren Flügen.
extension VoidTraderSpaceBuild on VoidTraderGame {
  static const Map<Resource, int> stationCost = {Resource.ingot: 30, Resource.component: 20, Resource.circuit: 8};
  static const Map<Resource, int> gateCost = {Resource.ingot: 40, Resource.component: 30, Resource.circuit: 20, Resource.crystal: 10};

  /// Größte Entfernung (Lj) für ein selbst gebautes Tor.
  static const double gateSpan = 18;

  /// So nah muss das Schiff an einer Baustelle sein, um zu liefern.
  static const double siteReach = 260;

  static Map<Resource, int> ringCost(double radius) => {
    Resource.ingot: (8 + radius / 800).round(),
    Resource.component: (6 + radius / 1200).round(),
    Resource.circuit: 4,
  };

  /// Das System [id] mit allen fertigen Bauten und Reparaturen.
  StarSystem buildSystem(String id) => applyConstructions(galaxy.build(id), constructions, galaxy, localOwner: playerId);

  bool get _buildAllowedHere => !inTutorialSystem;

  double get _shipRadius => math.sqrt(space.flight.x * space.flight.x + space.flight.y * space.flight.y);

  /// Was sich an der Position des Schiffs bauen lässt.
  List<SpaceBuildOption> get spaceBuildOptions {
    final system = space.system;
    final general = !_buildAllowedHere
        ? 'Im Kepler-9-System kann man im All nicht bauen.'
        : space.inLane || space.docked
        ? 'Bauen geht nur im freien Flug.'
        : null;
    final x = space.flight.x, y = space.flight.y;
    final r = _shipRadius;

    String? stationBlocker = general;
    if (stationBlocker == null) {
      if (r < 1500) stationBlocker = 'Zu nah an der Sonne.';
      for (final body in system.bodies) {
        if (body.type == CelestialBodyType.star) continue;
        if (body.distanceTo(x, y) < body.radius + 500) stationBlocker = 'Zu nah an ${body.name}.';
      }
      if (_pendingSites.any((c) => c.kind == ConstructionKind.station && (c.x - x).abs() < 600 && (c.y - y).abs() < 600)) stationBlocker = 'Hier ist schon eine Baustelle.';
    }

    String? ringBlocker = general;
    if (ringBlocker == null) {
      if (r < 1400) ringBlocker = 'Zu nah an der Sonne.';
      if (r > system.boundaryRadius - 2500) ringBlocker = 'Zu weit draußen — die Tor-Routen brauchen Platz.';
      for (final ring in system.laneRings) {
        if ((ring.radius - r).abs() < 700) ringBlocker = 'Zu nah an der ${ring.name}.';
      }
      for (final c in _pendingSites) {
        if (c.kind == ConstructionKind.ring && (c.radius - r).abs() < 700) ringBlocker = 'Hier ist schon eine Ringbahn im Bau.';
      }
      final crossing = _bodyOnRing(r);
      if (crossing != null) ringBlocker = 'Die Bahn von ${crossing.name} kreuzt hier.';
    }

    final here = galaxy.system(system.id);
    final gates = <SpaceBuildOption>[];
    if (here != null && _buildAllowedHere) {
      for (final other in galaxy.systems) {
        if (other.id == here.id || other.zone == SystemZone.tutorial || !visitedSystems.contains(other.id)) continue;
        if (galaxy.linked(here.id, other.id) || other.distanceTo(here) > gateSpan) continue;
        final building = _pendingSites.any((c) => c.kind == ConstructionKind.gate && (c.target == other.id || c.systemId == other.id));
        gates.add(
          SpaceBuildOption(
            kind: ConstructionKind.gate,
            label: 'Sternentor nach ${other.name}',
            description: 'Feste Verbindung, mit Gegenstück in ${other.name}. Baustelle am Systemrand.',
            cost: gateCost,
            target: other.id,
            blocker: general ?? (building ? 'Schon im Bau.' : null),
          ),
        );
      }
    }
    if (gates.isEmpty) {
      gates.add(
        const SpaceBuildOption(
          kind: ConstructionKind.gate,
          label: 'Sternentor',
          description: 'Verbindet mit einem besuchten System in bis zu 18 Lj Entfernung, das noch kein Tor hierher hat.',
          cost: gateCost,
          blocker: 'Kein besuchtes System in Reichweite ohne Torverbindung.',
        ),
      );
    }

    return [
      SpaceBuildOption(
        kind: ConstructionKind.station,
        label: 'Handelsposten',
        description: 'Eigene Station hier: Andocken, Treibstoff, kauft Rohstoffe.',
        cost: stationCost,
        blocker: stationBlocker,
      ),
      SpaceBuildOption(
        kind: ConstructionKind.ring,
        label: 'Ringbahn bei ${(r / 1000).toStringAsFixed(1)} km',
        description: 'Ringbahn um die Sonne auf Höhe des Schiffs; Speichen verbinden sie mit den Nachbarringen.',
        cost: ringCost(r),
        blocker: ringBlocker,
      ),
      ...gates,
    ];
  }

  /// Ein Körper, dessen Bahn den Ring mit Radius [r] kreuzen würde.
  CelestialBody? _bodyOnRing(double r) {
    final system = space.system;
    for (final body in system.bodies) {
      if (body.type == CelestialBodyType.star || body.type == CelestialBodyType.stargate) continue;
      final parent = body.orbitsAround == null ? null : system.body(body.orbitsAround!);
      final own = math.sqrt(body.startX * body.startX + body.startY * body.startY);
      var lo = own, hi = own;
      if (parent != null && parent.orbitPeriod != body.orbitPeriod) {
        final p = math.sqrt(parent.startX * parent.startX + parent.startY * parent.startY);
        final offset = math.sqrt(math.pow(body.startX - parent.startX, 2) + math.pow(body.startY - parent.startY, 2).toDouble());
        lo = p - offset;
        hi = p + offset;
      }
      if (r > lo - body.radius - 200 && r < hi + body.radius + 200) return body;
    }
    return null;
  }

  /// Unfertige Baustellen im aktuellen System.
  List<SpaceConstruction> get _pendingSites => [
    for (final c in constructions)
      if (!c.complete && c.systemId == space.system.id && c.kind != ConstructionKind.repair) c,
  ];

  /// Baustellen für Flugszene und Karte.
  List<({double x, double y, String label, double progress})> get constructionSites => [
    for (final c in _pendingSites) (x: c.x, y: c.y, label: c.label, progress: _progress(c)),
  ];

  double _progress(SpaceConstruction c) {
    final total = _costOf(c).values.fold(0, (a, b) => a + b);
    final missing = c.missing.values.fold(0, (a, b) => a + b);
    return total == 0 ? 1 : 1 - missing / total;
  }

  Map<Resource, int> _costOf(SpaceConstruction c) => switch (c.kind) {
    ConstructionKind.station => stationCost,
    ConstructionKind.ring => ringCost(c.radius),
    ConstructionKind.gate => gateCost,
    ConstructionKind.repair => const {},
  };

  /// Baustelle in Lieferweite.
  SpaceConstruction? get nearbyBuildSite {
    final x = space.flight.x, y = space.flight.y;
    for (final c in _pendingSites) {
      if ((c.x - x) * (c.x - x) + (c.y - y) * (c.y - y) <= siteReach * siteReach) return c;
    }
    return null;
  }

  String missingLabel(SpaceConstruction c) => [
    for (final e in c.missing.entries)
      if (e.value > 0) '${e.value} ${VoidTraderGame.resourceLabel(Resource.values.byName(e.key))}',
  ].join(', ');

  /// Legt die Baustelle für [option] an und liefert gleich, was im
  /// Frachtraum ist.
  bool placeConstruction(SpaceBuildOption option) {
    if (option.blocker != null) {
      feedbackMessage.value = option.blocker!;
      return false;
    }
    final here = galaxy.system(space.system.id)!;
    var x = space.flight.x, y = space.flight.y;
    if (option.kind == ConstructionKind.gate) {
      final spot = gateSpot(space.system, here, galaxy.system(option.target!)!);
      x = spot.x;
      y = spot.y;
    }
    final site = SpaceConstruction(
      id: '$playerId-${++constructionCounter}',
      kind: option.kind,
      systemId: space.system.id,
      ownerId: playerId,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      x: x,
      y: y,
      radius: option.kind == ConstructionKind.ring ? _shipRadius : 0,
      target: option.target,
      missing: {for (final e in option.cost.entries) e.key.name: e.value},
    );
    constructions.add(site);
    showSpaceBuild.value = false;
    final far = option.kind == ConstructionKind.gate ? ' Die Baustelle liegt am Systemrand.' : '';
    feedbackMessage.value = 'Baustelle ${option.label} angelegt.$far Liefere Material mit [E] an der Baustelle.';
    if (nearbyBuildSite == site) deliverToConstruction(site);
    return true;
  }

  /// Taste E an einer Baustelle: liefert passendes Material aus dem
  /// Frachtraum.
  bool deliverToConstruction(SpaceConstruction site) {
    var delivered = 0;
    for (final e in site.missing.entries.toList()) {
      final resource = Resource.values.byName(e.key);
      final amount = math.min(e.value, ship.cargo.count(resource));
      if (amount <= 0) continue;
      ship.cargo.remove(resource, amount);
      site.missing[e.key] = e.value - amount;
      delivered += amount;
    }
    site.missing.removeWhere((_, v) => v <= 0);
    if (delivered > 0) site.updatedAt = DateTime.now().millisecondsSinceEpoch;
    if (site.complete) {
      _completeConstruction(site);
      return true;
    }
    feedbackMessage.value = delivered == 0
        ? 'Baustelle ${site.label}: es fehlt ${missingLabel(site)} — nichts davon an Bord.'
        : '$delivered Einheiten geliefert. Baustelle ${site.label}: es fehlt noch ${missingLabel(site)}.';
    return delivered > 0;
  }

  void _completeConstruction(SpaceConstruction site) {
    if (site.kind == ConstructionKind.gate && site.target != null) galaxy.addLink(site.systemId, site.target!);
    _rebuildCurrentSystem();
    feedbackMessage.value = switch (site.kind) {
      ConstructionKind.station => 'Handelsposten fertig — Händler docken bald an. [E] zum Andocken.',
      ConstructionKind.ring => 'Ringbahn fertig — Speichen verbinden sie mit den Nachbarringen.',
      ConstructionKind.gate => 'Sternentor nach ${galaxy.system(site.target!)?.name} fertig — auch dort steht jetzt das Gegenstück.',
      ConstructionKind.repair => 'Repariert.',
    };
  }

  /// Baut das aktuelle System mit allen Bauten neu auf; Zustand und
  /// Schiffsposition bleiben.
  void _rebuildCurrentSystem() {
    final state = _systemStateToJson(space);
    final old = space;
    final next = SpaceState(buildSystem(old.system.id));
    _restoreSystemState(next, state);
    next.flight
      ..x = old.flight.x
      ..y = old.flight.y
      ..vx = old.flight.vx
      ..vy = old.flight.vy
      ..angle = old.flight.angle;
    next.navTargetId = old.navTargetId != null && next.system.body(old.navTargetId!) != null ? old.navTargetId : null;
    next
      ..shield = old.shield
      ..jumpTarget = old.jumpTarget;
    space = next;
    _systemCache.remove(next.system.id);
    _replaceSpaceWorld();
  }

  /// Taste B: Baumenü im All.
  void toggleSpaceBuild() {
    if (!inSpace) return;
    showSpaceBuild.value = !showSpaceBuild.value;
  }

  List<Map<String, Object?>> constructionsToJson() => constructionLog.toJson();

  void restoreConstructionsFromJson(List<dynamic> raw) {
    constructions
      ..clear()
      ..addAll(ConstructionLog.decode(raw));
    _linkBuiltGates(constructions);
  }

  void _linkBuiltGates(Iterable<SpaceConstruction> list) {
    for (final c in list) {
      if (c.kind == ConstructionKind.gate && c.complete && c.target != null) galaxy.addLink(c.systemId, c.target!);
    }
  }

  /// Eigene Bauten, die seit [since] (ms) neu sind — zum Hochladen auf einen
  /// späteren Galaxie-Server (Etappe 6).
  List<Map<String, Object?>> exportConstructions({int since = 0}) => [
    for (final c in constructionLog.changesSince(since, ownerId: playerId)) c.toJson(),
  ];

  /// Übernimmt Bauten anderer Spieler; das aktuelle System wird neu gebaut,
  /// wenn sie es betreffen. Gibt die Zahl der neuen/geänderten Einträge
  /// zurück.
  int importConstructions(List<dynamic> raw) {
    final changed = constructionLog.merge(ConstructionLog.decode(raw));
    _linkBuiltGates(changed);
    _systemCache.clear();
    final here = space.system.id;
    if (changed.any((c) => c.systemId == here || c.target == here)) _rebuildCurrentSystem();
    return changed.length;
  }
}
