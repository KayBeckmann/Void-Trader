part of '../void_trader_game.dart';

/// Sprungantrieb und Erkundung (Roadmap Galaxie, Etappe 4; Kays
/// Entscheidung 01.12.2026): Mit einem Sprungantrieb springt das Schiff ohne
/// Tor in ein System in Reichweite — langsam und teuer, aber der einzige Weg
/// in die unerkundeten Systeme.
extension VoidTraderJumpDrive on VoidTraderGame {
  ShipModule? get jumpDrive => shipStats.jumpDrive;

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
        if (s.id != here.id && s.zone != SystemZone.tutorial && s.distanceTo(here) <= drive.jumpRange) s,
    ];
  }

  /// Wählt [systemId] als Sprungziel (Galaxiekarte). Ist das Schiff schon
  /// aus dem Schwerefeld, lädt der Antrieb sofort.
  bool selectJumpTarget(String systemId) {
    final target = galaxy.system(systemId);
    if (target == null) return false;
    if (jumpDrive == null) {
      feedbackMessage.value = 'Ohne Sprungantrieb geht es nur durch Tore. Sprungantriebe gibt es an Werften und Forschungsstationen.';
      return false;
    }
    if (!jumpTargetsInRange.contains(target)) {
      feedbackMessage.value = '${target.name} liegt außerhalb der Sprungreichweite (${jumpDrive!.jumpRange.round()} Lj).';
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
    if (ship.cargo.count(Resource.fuel) < drive.jumpFuel) {
      feedbackMessage.value = 'Zu wenig Treibstoff: Der Sprung braucht ${drive.jumpFuel}.';
      return false;
    }
    ship.cargo.remove(Resource.fuel, drive.jumpFuel);
    space.jumpCharge = drive.jumpCharge;
    feedbackMessage.value = 'Sprungantrieb lädt — Sprung nach ${target.name} in ${drive.jumpCharge.round()} s.';
    return true;
  }

  /// Lädt den Antrieb; am Ende springt das Schiff.
  void _tickJumpDrive(double dt) {
    if (!jumpCharging) return;
    space.jumpCharge = math.max(0, space.jumpCharge - dt);
    if (space.jumpCharge > 0) return;
    final origin = space.system.id;
    final target = space.jumpTarget!;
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
