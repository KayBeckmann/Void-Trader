part of '../void_trader_game.dart';

/// Sprungantrieb und Erkundung (Roadmap Galaxie, Etappe 4; Kays
/// Entscheidung 01.12.2026): Mit einem Sprungantrieb springt das Schiff ohne
/// Tor in ein System in Reichweite — langsam und teuer, aber der einzige Weg
/// in die unerkundeten Systeme.
///
/// Hyperraum (Kays Entscheidung 20.12.2026): Jeder Sprung führt durch den
/// Hyperraum ([HyperspaceField]). Antriebe arbeiten erst mit Forschung
/// (Zweig Raumfahrt). Dichter Hyperraum am Start verkürzt die Ladezeit,
/// dichter Hyperraum auf der Strecke spart Treibstoff und trägt weiter; aus
/// zu dünnem Hyperraum (und in ihn hinein) gelingt kein Sprung.
extension VoidTraderJumpDrive on VoidTraderGame {
  /// Bester eingebauter Sprungantrieb, dessen Forschung abgeschlossen ist.
  ShipModule? get jumpDrive {
    ShipModule? best;
    for (final id in loadout.slots) {
      final module = id == null ? null : moduleById(id);
      if (module == null || module.kind != ModuleKind.jumpDrive || !research.isModuleUnlocked(module.id)) continue;
      if (best == null || module.jumpRange > best.jumpRange) best = module;
    }
    return best;
  }

  /// Ein eingebauter Antrieb, der mangels Forschung nicht arbeitet.
  ShipModule? get lockedJumpDrive => jumpDrive == null ? shipStats.jumpDrive : null;

  /// Hyperraum-Dichte im aktuellen System (1 = Grunddichte).
  double get hyperspaceHere => hyperspace.densityOf(currentGalaxySystem);

  int get hyperspacePercentHere => (hyperspaceHere * 100).round();

  /// Ob der eingebaute Antrieb bei der Dichte [density] noch springt.
  bool hyperspaceUsable(double density) => density >= (jumpDrive?.hyperThreshold ?? HyperspaceField.holeThreshold);

  /// Reichweite zu [target]: Dichter Hyperraum auf der Strecke trägt bis
  /// zu 50 % weiter.
  double jumpRangeTo(GalaxySystem target) =>
      (jumpDrive?.jumpRange ?? 0) * hyperspace.meanAlong(currentGalaxySystem, target).clamp(1.0, 1.5);

  /// Treibstoff für den Sprung nach [target]: halb so viel auf einer
  /// Hyperraum-Straße, bis doppelt so viel durch dünnen Hyperraum.
  int jumpFuelTo(GalaxySystem target) {
    final mean = hyperspace.meanAlong(currentGalaxySystem, target);
    return math.max(1, ((jumpDrive?.jumpFuel ?? 0) * (1 / math.max(mean, 0.01)).clamp(0.5, 2.0)).round());
  }

  /// Ladezeit hier: im dichten Hyperraum bis 60 % kürzer, im dünnen bis
  /// zweieinhalbmal so lang.
  double get jumpChargeHere => (jumpDrive?.jumpCharge ?? 0) * (1 / math.max(hyperspaceHere, 0.01)).clamp(0.4, 2.5);

  /// Ein Tag Hyperraum: NPC-Verkehr formt die Straßen; wo das eigene
  /// Schiff liegt, sammelt sich etwas Hyperraum (so bleibt man nie
  /// dauerhaft in einem Loch gefangen).
  void _hyperspaceDays(int days) {
    final routes = HyperspaceField.npcRoutes(galaxy);
    final here = galaxy.system(space.system.id);
    for (var day = 0; day < days.clamp(0, 60); day++) {
      if (here != null && here.zone != SystemZone.tutorial) hyperspace.recordJump(here, here, 0.5);
      // Satelliten funken als Relais: ein wenig Verkehr an ihrem Ort.
      for (final satellite in satellites.satellites) {
        final at = satellite.status == SatelliteStatus.active ? galaxy.system(satellite.systemId) : null;
        if (at != null) hyperspace.recordJump(at, at, SatelliteBalance.relayTraffic);
      }
      hyperspace.simulateDay(routes);
    }
  }

  /// Innerhalb dieses Abstands zur Sonne stört das Schwerefeld den Sprung:
  /// ein Stück jenseits des äußersten Planeten.
  double get gravityWellRadius {
    var outer = 0.0;
    for (final body in space.system.bodies) {
      if (body.type != CelestialBodyType.planet && body.type != CelestialBodyType.gasGiant && body.type != CelestialBodyType.homePlanet) continue;
      outer = math.max(outer, math.sqrt(body.startX * body.startX + body.startY * body.startY));
    }
    return outer + 600;
  }

  double get _shipSunDistance => math.sqrt(space.flight.x * space.flight.x + space.flight.y * space.flight.y);

  bool get outsideGravityWell => _shipSunDistance >= gravityWellRadius;

  bool get jumpCharging => space.jumpCharge > 0;

  /// Systeme in Reichweite des eingebauten Sprungantriebs.
  List<GalaxySystem> get jumpTargetsInRange {
    final drive = jumpDrive;
    final here = galaxy.system(space.system.id);
    if (drive == null || here == null || here.zone == SystemZone.tutorial) return const [];
    return [
      for (final s in galaxy.systems)
        if (s.id != here.id && s.zone != SystemZone.tutorial && s.distanceTo(here) <= jumpRangeTo(s)) s,
    ];
  }

  /// Wählt [systemId] als Sprungziel (Galaxiekarte). Ist das Schiff schon
  /// aus dem Schwerefeld, lädt der Antrieb sofort.
  bool selectJumpTarget(String systemId) {
    final target = galaxy.system(systemId);
    if (target == null) return false;
    if (jumpDrive == null) {
      final locked = lockedJumpDrive;
      feedbackMessage.value = locked != null
          ? '${locked.label} arbeitet erst mit der Forschung „${techFor(techUnlockingModule(locked.id)!).name}“ [K].'
          : 'Ohne Sprungantrieb geht es nur durch Tore. Sprungantriebe gibt es an Werften und Forschungsstationen.';
      return false;
    }
    if (!jumpTargetsInRange.contains(target)) {
      feedbackMessage.value = '${target.name} liegt außerhalb der Sprungreichweite (${jumpRangeTo(target).round()} Lj).';
      return false;
    }
    if (!hyperspaceUsable(hyperspace.densityOf(target))) {
      feedbackMessage.value = '${target.name} liegt in einem Hyperraumloch (${(hyperspace.densityOf(target) * 100).round()} %) — dort kommt man nicht mehr heraus.';
      return false;
    }
    space.jumpTarget = target.id;
    showSystemMap.value = false;
    if (outsideGravityWell) return startJump();
    feedbackMessage.value = 'Sprungziel ${target.name}. Flieg aus dem Schwerefeld (jenseits des äußersten Planeten), dann [J].';
    return true;
  }

  /// Taste J: Sprungantrieb laden.
  bool startJump() {
    final drive = jumpDrive;
    final target = space.jumpTarget == null ? null : galaxy.system(space.jumpTarget!);
    if (drive == null || target == null) {
      feedbackMessage.value = drive == null ? 'Kein Sprungantrieb eingebaut.' : 'Erst ein Sprungziel auf der Galaxiekarte wählen ([M] → Galaxie).';
      return false;
    }
    if (jumpCharging) return false;
    if (space.docked || space.inLane) {
      feedbackMessage.value = 'Springen geht nur im freien Flug.';
      return false;
    }
    if (!outsideGravityWell) {
      feedbackMessage.value = 'Das Schwerefeld stört den Sprung — noch ${((gravityWellRadius - _shipSunDistance) / 1000).toStringAsFixed(1)} km nach außen.';
      return false;
    }
    if (!hyperspaceUsable(hyperspaceHere)) {
      feedbackMessage.value =
          'Hier ist kaum Hyperraum ($hyperspacePercentHere %), der Antrieb braucht ${(drive.hyperThreshold * 100).round()} %. Er sammelt sich in ein paar Tagen um das Schiff — oder durch ein Tor.';
      return false;
    }
    if (!hyperspaceUsable(hyperspace.densityOf(target))) {
      feedbackMessage.value = '${target.name} liegt in einem Hyperraumloch — dort kommt man nicht mehr heraus.';
      return false;
    }
    final fuel = jumpFuelTo(target);
    if (ship.cargo.count(Resource.fuel) < fuel) {
      feedbackMessage.value = 'Zu wenig Treibstoff: Der Sprung braucht $fuel.';
      return false;
    }
    ship.cargo.remove(Resource.fuel, fuel);
    space.jumpCharge = jumpChargeHere;
    feedbackMessage.value = 'Sprungantrieb lädt — Sprung nach ${target.name} in ${space.jumpCharge.round()} s (Hyperraum $hyperspacePercentHere %, $fuel Treibstoff).';
    return true;
  }

  /// Lädt den Antrieb; am Ende springt das Schiff.
  void _tickJumpDrive(double dt) {
    if (!jumpCharging) return;
    space.jumpCharge = math.max(0, space.jumpCharge - dt);
    if (space.jumpCharge > 0) return;
    final origin = space.system.id;
    final target = space.jumpTarget!;
    hyperspace.recordJump(galaxy.system(origin)!, galaxy.system(target)!);
    recordStat(StatId.hyperJumps);
    jumpToSystem(target, driveFrom: origin);
    final info = galaxy.system(target)!;
    feedbackMessage.value = switch (info.zone) {
      SystemZone.unexplored => '${info.name}: unerkundet — keine Stationen, keine Routen, kein Tor. Treibstoff einteilen; Gas gibt es an Gasriesen.',
      _ => 'Sprung geglückt: ${space.system.name} (${VoidTraderGalaxy.zoneLabel(info.zone)}).',
    };
  }

  /// Unerkundete Systeme zeigen auf der Karte nur, was das Radar schon
  /// gesehen hat (doppelte Radarreichweite).
  void _discoverBodies() {
    final range = radarRange * 2;
    for (final body in space.system.bodies) {
      if (space.seenBodies.contains(body.id)) continue;
      if (body.type == CelestialBodyType.star || body.distanceTo(space.flight.x, space.flight.y) <= range + body.radius) {
        space.seenBodies.add(body.id);
      }
    }
  }

  /// Das System, wie es die Karte zeigt: unerkundete nur mit gesehenen
  /// Körpern.
  StarSystem get mappedSystem {
    final system = space.system;
    if (galaxy.system(system.id)?.zone != SystemZone.unexplored) return system;
    return StarSystem(
      id: system.id,
      name: system.name,
      bodies: [
        for (final body in system.bodies)
          if (space.seenBodies.contains(body.id)) body,
      ],
      belts: system.belts,
      sites: system.sites,
      boundaryRadius: system.boundaryRadius,
    )..time = system.time;
  }
}
