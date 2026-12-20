part of '../void_trader_game.dart';

/// Fester Neustart nach dem Systemfehler — für alle Spieler gleich (Kays
/// Entscheidung 01.12.2026).
abstract final class GalaxyStart {
  static const int credits = 600;

  /// So lange dauert die Systemfehler-Sequenz.
  static const double faultSeconds = 4;
}

/// Galaxie (Roadmap Galaxie 01.12.2026): Sprünge durch Sternentore, der
/// Systemfehler beim Verlassen des Tutorial-Systems, Zustand je System.
extension VoidTraderGalaxy on VoidTraderGame {
  bool get inTutorialSystem => space.system.id == Galaxy.tutorialId;

  GalaxySystem get currentGalaxySystem => galaxy.system(space.system.id)!;

  /// Läuft gerade der Systemfehler?
  bool get inSystemFault => space.faultTimer > 0;

  /// Fortschritt der Systemfehler-Sequenz (0 … 1) oder `null`.
  double? get systemFaultProgress => inSystemFault ? 1 - space.faultTimer / GalaxyStart.faultSeconds : null;

  static String zoneLabel(SystemZone zone) => switch (zone) {
    SystemZone.tutorial => 'Tutorial-System',
    SystemZone.alliance => 'Allianz-Raum',
    SystemZone.free => 'freies System',
    SystemZone.unexplored => 'unerkundet',
  };

  /// E am Sternentor. Das Tor des Tutorial-Systems will zweimal bestätigt
  /// werden — danach gibt es keinen Rückweg.
  bool useStargate(CelestialBody gate) {
    final target = gate.leadsTo == null ? null : galaxy.system(gate.leadsTo!);
    if (target == null) {
      if (!space.gateWarned) {
        space.gateWarned = true;
        feedbackMessage.value =
            'WARNUNG: Dieses Tor ist nicht kalibriert. Ein Sprung führt aus dem Kepler-9-System hinaus — es gibt keinen Rückweg, '
            'Dorf, Außenposten und Ladung bleiben zurück. Nochmal [E] zum Springen.';
        return true;
      }
      space
        ..faultTimer = GalaxyStart.faultSeconds
        ..laneTravel = null
        ..navTargetId = null;
      space.input.clear();
      feedbackMessage.value = 'SYSTEMFEHLER — Sprungkoordinaten beschädigt!';
      return true;
    }
    jumpToSystem(target.id, arriveFrom: space.system.id);
    feedbackMessage.value = 'Sprung geglückt: ${space.system.name} (${zoneLabel(target.zone)}).';
    return true;
  }

  /// Zählt den Systemfehler herunter; `true`, solange er läuft (die
  /// Steuerung ist dann gesperrt, das Schiff trudelt).
  bool _tickSystemFault(double dt) {
    if (!inSystemFault) return false;
    space.faultTimer = math.max(0, space.faultTimer - dt);
    final flight = space.flight
      ..angle = normalizeAngle(space.flight.angle + dt * (3 + 6 * (1 - space.faultTimer / GalaxyStart.faultSeconds)))
      ..vx *= 0.96
      ..vy *= 0.96;
    flight
      ..x += flight.vx * dt
      ..y += flight.vy * dt;
    space.input.clear();
    if (space.faultTimer <= 0) _completeSystemFault();
    return true;
  }

  /// Ende des Systemfehlers: Ankunft am Rand des Allianz-Raums, fester
  /// Neustart für alle.
  void _completeSystemFault() {
    jumpToSystem(Galaxy.arrivalId);
    final system = space.system;
    // Weit draußen treiben, abseits der Tore: hinter dem äußersten Planeten.
    final outermost = system.bodies
        .where((b) => b.type == CelestialBodyType.planet || b.type == CelestialBodyType.gasGiant)
        .map((b) => math.sqrt(b.startX * b.startX + b.startY * b.startY))
        .fold(0.0, math.max);
    final gates = system.bodies.where((b) => b.type == CelestialBodyType.stargate).toList();
    var bestAngle = 0.0, bestClearance = -1.0;
    for (var i = 0; i < 16; i++) {
      final angle = 2 * math.pi * i / 16;
      final clearance = gates.fold(double.infinity, (m, g) => math.min(m, normalizeAngle(math.atan2(g.x, -g.y) - angle).abs()));
      if (clearance > bestClearance) {
        bestClearance = clearance;
        bestAngle = angle;
      }
    }
    final r = outermost + 800;
    space.flight
      ..x = math.sin(bestAngle) * r
      ..y = -math.cos(bestAngle) * r
      ..vx = 0
      ..vy = 0
      ..angle = normalizeAngle(bestAngle + math.pi);
    _applyFixedRestart();
    spaceTutorial
      ..dismissed = true
      ..hidden = true;
    tutorialRevision.value++;
    _snapSpaceCamera(space.flight);
    feedbackMessage.value =
        'Der Sprung ist entgleist. Du treibst am Rand des ${galaxy.system(Galaxy.arrivalId)!.name}-Systems im Allianz-Raum — '
        'weit weg von Kepler-9, ohne Rückweg. Das Schiff ist notdürftig instand gesetzt. Die Karte [M] zeigt die Galaxie.';
  }

  /// Gleiche Startbedingungen für alle: Pionier in Grundausstattung, voller
  /// Tank, leerer Laderaum, feste Credits, kein Modullager.
  void _applyFixedRestart() {
    loadout = ShipLoadout.starter();
    moduleStorage.clear();
    applyLoadout();
    for (final entry in ship.cargo.snapshot.entries.toList()) {
      ship.cargo.remove(entry.key, entry.value);
    }
    ship.cargo.add(Resource.fuel, Ship.fuelCapacity);
    for (final entry in inventory.snapshot.entries.toList()) {
      inventory.remove(entry.key, entry.value);
    }
    inventory.add(Resource.credits, GalaxyStart.credits);
    space.shield = shipStats.shieldCapacity;
    space.fuelDebt = 0;
  }

  /// Wechselt ins System [id]. Der Zustand des alten Systems (Umlaufzeit,
  /// Fundorte, Asteroiden) bleibt für die Rückkehr erhalten. Mit
  /// [arriveFrom] steht das Schiff am Tor, das dorthin zurückführt.
  void jumpToSystem(String id, {String? arriveFrom, String? driveFrom}) {
    systemStates[space.system.id] = _systemStateToJson(space);
    final next = SpaceState(buildSystem(id));
    final saved = systemStates[id];
    if (saved != null) _restoreSystemState(next, saved);
    next.seenBodies.addAll(satellites.intel[id]?.seen.keys ?? const <String>[]);
    space = next;
    if (visitedSystems.add(id)) recordStat(StatId.systemsVisited);
    final gate = arriveFrom == null ? null : next.system.bodies.where((b) => b.leadsTo == arriveFrom).firstOrNull;
    if (gate != null) {
      // Vor dem Tor, Nase zur Sonne.
      final r = math.sqrt(gate.x * gate.x + gate.y * gate.y);
      final away = gate.radius + 100;
      next.flight
        ..x = gate.x - gate.x / r * away
        ..y = gate.y - gate.y / r * away
        ..angle = math.atan2(-gate.x, gate.y);
    }
    final origin = driveFrom == null ? null : galaxy.system(driveFrom);
    final here = galaxy.system(id);
    if (origin != null && here != null) {
      // Nach einem Sprung ohne Tor: am Rand des Schwerefelds, auf der Seite
      // des Herkunftssystems.
      final angle = math.atan2(origin.x - here.x, -(origin.y - here.y));
      final r = gravityWellRadius + 400;
      next.flight
        ..x = math.sin(angle) * r
        ..y = -math.cos(angle) * r
        ..angle = normalizeAngle(angle + math.pi);
    }
    space.shield = shipStats.shieldCapacity;
    _replaceSpaceWorld();
  }

  /// Baut die Flugszene für das aktuelle System neu auf.
  void _replaceSpaceWorld() {
    final old = spaceWorld;
    spaceWorld = _createSpaceWorld();
    add(spaceWorld);
    old.removeFromParent();
    if (inSpace) camera.world = spaceWorld;
    _snapSpaceCamera(space.flight);
  }

  SpaceWorld _createSpaceWorld() => SpaceWorld(
    system: space.system,
    asteroids: space.asteroids,
    lanes: space.network,
    laneTravel: () => space.laneTravel,
    flight: space.flight,
    input: space.input,
    visibleRect: () => camera.visibleWorldRect,
    cameraCenter: () => camera.viewfinder.position,
    isActive: () => inSpace && _modeSwitchFrame != _frame && !inSystemFault,
    onAction: _handleSpaceAction,
    sputtering: () => outOfFuel,
    navTargetId: () => space.navTargetId,
    onToolHeld: (held) => space.toolHeld = held,
    onFireHeld: (held) => space.firing = held,
    combat: space.combat,
    laserFlashes: () => space.laserFlashes,
    explosions: () => space.explosions,
    drones: () => space.drones,
    shieldFlash: () => space.shieldFlash,
    beam: () {
      final target = space.beamTarget;
      return target == null ? null : (x: target.x, y: target.y, gas: space.beam == ToolBeam.gas);
    },
    siteVisible: siteVisible,
    siteLooted: (site) => space.lootedSites.contains(site.id),
    tutorialTarget: () => inSpace ? tutorialTargetPosition : null,
    freighters: () => [...flyingFreighters, for (final f in colonyFreighterShips) (x: f.x, y: f.y, angle: f.angle, id: f.id)],
    constructionSites: () => constructionSites,
  );

  /// Was je System gespeichert wird.
  Map<String, Object?> _systemStateToJson(SpaceState state) => {
    'orbitTime': state.system.time,
    'looted': state.lootedSites.toList(),
    'discovered': state.discoveredSites.toList(),
    'repairs': state.repairs.toList(),
    'seen': state.seenBodies.toList(),
    'asteroids': [
      for (final asteroid in state.asteroids)
        if (asteroid.remaining != VoidTraderSpaceTools.initialAsteroidAmount(asteroid)) [asteroid.id, asteroid.remaining, state.asteroidRespawn[asteroid.id] ?? 0],
    ],
  };

  void _restoreSystemState(SpaceState state, Map<String, dynamic> json) {
    _applyRepairs(state, (json['repairs'] as List? ?? const []).cast<String>());
    state.seenBodies.addAll((json['seen'] as List? ?? const []).cast<String>());
    final orbitTime = (json['orbitTime'] as num?)?.toDouble();
    if (orbitTime != null) {
      state.system.advanceTo(orbitTime);
      advanceAsteroids(state.asteroids, orbitTime);
    }
    state.lootedSites
      ..clear()
      ..addAll((json['looted'] as List? ?? const []).cast<String>());
    state.discoveredSites
      ..clear()
      ..addAll((json['discovered'] as List? ?? const []).cast<String>());
    state.asteroidRespawn.clear();
    for (final raw in (json['asteroids'] as List? ?? const [])) {
      final entry = raw as List;
      final id = (entry[0] as num).toInt();
      if (id < 0 || id >= state.asteroids.length) continue;
      state.asteroids[id].remaining = (entry[1] as num).toInt();
      final respawn = (entry[2] as num).toDouble();
      if (respawn > 0) state.asteroidRespawn[id] = respawn;
    }
  }

  /// Körper mit [id] in irgendeinem System — fürs Laden von Siedlungen auf
  /// Planeten anderer Systeme. IDs generierter Systeme beginnen mit der
  /// System-ID.
  CelestialBody? galaxyBody(String id) {
    final here = space.system.body(id);
    if (here != null) return here;
    for (final info in galaxy.systems) {
      if (info.zone == SystemZone.tutorial || !id.startsWith('${info.id}-')) continue;
      return _systemCache.putIfAbsent(info.id, () => buildSystem(info.id)).body(id);
    }
    return _systemCache.putIfAbsent(Galaxy.tutorialId, () => galaxy.build(Galaxy.tutorialId)).body(id);
  }
}
