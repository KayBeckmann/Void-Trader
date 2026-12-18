part of '../void_trader_game.dart';

/// Was die eigenen Drohnen im All tun (Taste G schaltet weiter).
enum SpaceDroneMode { docked, mining, combat }

/// Eine eigene Drohne aus der Drohnenbucht.
class SpaceDrone {
  double x;
  double y;

  /// Asteroid (Bergbau) bzw. Übungsziel (Kampf), das sie gerade bearbeitet.
  int? targetId;
  int cargo = 0;
  Resource? cargoType;
  bool returning = false;
  double timer = 0;

  SpaceDrone(this.x, this.y);
}

/// Kurzlebige Effekte für die Darstellung.
class LaserFlash {
  final double x1, y1, x2, y2;
  final bool fromDrone;
  double life;

  LaserFlash(this.x1, this.y1, this.x2, this.y2, {this.fromDrone = false}) : life = 0.08;
}

class Explosion {
  final double x;
  final double y;
  final bool big;
  double age = 0;

  Explosion(this.x, this.y, {this.big = false});

  static const double duration = 0.5;
}

/// Waffen, Schild und Drohnen (Weltraum-Roadmap 29.11.2026, Etappe 4). Im
/// Startsystem gibt es nur Übungsziele; das eigene Schiff nimmt keinen
/// Schaden, der Schild fängt Zusammenstöße ab.
extension VoidTraderSpaceCombat on VoidTraderGame {
  /// Fluggeschwindigkeit der eigenen Drohnen.
  static const double droneSpeed = 240;
  static const double droneRange = 800;
  static const int droneCapacity = 3;

  /// Nach einem Treffer wartet der Schild so lange, bevor er nachlädt.
  static const double shieldDelay = 2;

  /// Was ein Zusammenstoß dem Schild abzieht.
  static const double bumpShieldCost = 8;

  void _tickCombat(double dt) {
    final combat = space.combat;
    final stats = shipStats;
    // Schild lädt nach.
    space.shieldDelay = math.max(0, space.shieldDelay - dt);
    if (space.shieldDelay <= 0) space.shield = math.min(stats.shieldCapacity, space.shield + stats.shieldRegen * dt);
    space.shield = math.min(space.shield, stats.shieldCapacity);
    space.shieldFlash = math.max(0, space.shieldFlash - dt);

    for (final key in space.weaponCooldowns.keys.toList()) {
      space.weaponCooldowns[key] = math.max(0, space.weaponCooldowns[key]! - dt);
    }
    if (space.firing && !space.docked && !space.inLane) _fireWeapons();

    if (combat != null) {
      for (final hit in combat.step(dt)) {
        _registerHit(hit);
      }
    }
    for (final flash in space.laserFlashes) {
      flash.life -= dt;
    }
    space.laserFlashes.removeWhere((f) => f.life <= 0);
    for (final explosion in space.explosions) {
      explosion.age += dt;
    }
    space.explosions.removeWhere((e) => e.age >= Explosion.duration);
    _tickSpaceDrones(dt);
  }

  /// Ein Zusammenstoß kostet Schild statt Rumpf (Startsystem).
  void _shieldBump() {
    if (shipStats.shieldCapacity <= 0) return;
    space.shield = math.max(0, space.shield - bumpShieldCost * (research.isResearched(TechId.compositeArmor) ? 0.5 : 1));
    space.shieldDelay = shieldDelay;
    space.shieldFlash = 0.3;
  }

  /// Feuert alle Laser und Railguns, die bereit sind, in Flugrichtung.
  void _fireWeapons() {
    final flight = space.flight;
    final modules = loadout.modules;
    var fired = false;
    for (var i = 0; i < modules.length; i++) {
      final module = modules[i];
      if (module == null) continue;
      if (module.kind != ModuleKind.laser && module.kind != ModuleKind.railgun) continue;
      if ((space.weaponCooldowns[i] ?? 0) > 0) continue;
      space.weaponCooldowns[i] = module.cooldown * (research.isResearched(TechId.fireControl) ? 0.85 : 1);
      final damage = module.damage * (research.isResearched(TechId.cooledWeapons) ? 1.15 : 1);
      fired = true;
      // Zwei Waffen feuern leicht versetzt links/rechts der Nase.
      final side = (i.isEven ? 1 : -1) * 5.0;
      final x = flight.x + flight.headingX * 22 + -flight.headingY * side;
      final y = flight.y + flight.headingY * 22 + flight.headingX * side;
      if (module.kind == ModuleKind.laser) {
        final hit = space.combat?.raycast(x, y, flight.angle, module.weaponRange);
        final length = hit?.distance ?? module.weaponRange;
        space.laserFlashes.add(LaserFlash(x, y, x + flight.headingX * length, y + flight.headingY * length));
        if (hit != null) _registerHit(space.combat!.damage(hit.target, damage, x + flight.headingX * length, y + flight.headingY * length));
      } else {
        space.combat?.projectiles.add(
          Projectile(
            kind: ProjectileKind.slug,
            x: x,
            y: y,
            vx: flight.vx + flight.headingX * module.projectileSpeed,
            vy: flight.vy + flight.headingY * module.projectileSpeed,
            damage: damage,
            life: module.weaponRange / module.projectileSpeed,
          ),
        );
      }
    }
    if (!fired && shipStats.weapons.every((w) => w.kind == ModuleKind.missileLauncher) && space.toolHintCooldown <= 0) {
      feedbackMessage.value = shipStats.weapons.isEmpty ? 'Keine Waffe eingebaut — der Ausrüster hat Laser und Railguns.' : 'Raketen feuerst du mit R.';
      space.toolHintCooldown = 3;
    }
  }

  /// Raketenwerfer: eine Rakete des gewählten Typs (Taste R).
  bool fireMissile() {
    if (!inSpace || space.docked || space.inLane) return false;
    final modules = loadout.modules;
    int? launcher;
    for (var i = 0; i < modules.length; i++) {
      if (modules[i]?.kind == ModuleKind.missileLauncher && (space.weaponCooldowns[i] ?? 0) <= 0) {
        launcher = i;
        break;
      }
    }
    if (launcher == null) {
      feedbackMessage.value = modules.any((m) => m?.kind == ModuleKind.missileLauncher)
          ? 'Der Raketenwerfer lädt noch.'
          : 'Kein Raketenwerfer eingebaut — es gibt ihn am Ausrüster.';
      return false;
    }
    final type = missileById(selectedMissile) ?? missileTypes.first;
    if ((missileAmmo[type.id] ?? 0) <= 0) {
      feedbackMessage.value = 'Keine ${type.name}n mehr — Munition gibt es an Stationen und in der Werft. T wechselt den Typ.';
      return false;
    }
    missileAmmo[type.id] = missileAmmo[type.id]! - 1;
    space.weaponCooldowns[launcher] = modules[launcher]!.cooldown;
    final flight = space.flight;
    space.combat?.projectiles.add(
      Projectile(
        kind: ProjectileKind.missile,
        x: flight.x + flight.headingX * 20,
        y: flight.y + flight.headingY * 20,
        vx: flight.vx * 0.5 + flight.headingX * type.speed,
        vy: flight.vy * 0.5 + flight.headingY * type.speed,
        damage: type.damage,
        life: 3.2,
        homing: type.homing,
        fragments: type.fragments,
        splitIn: type.splitAfter,
        missileId: type.id,
      ),
    );
    space.missilesFired++;
    return true;
  }

  /// Wechselt den Raketentyp (Taste T).
  void cycleMissileType() {
    final index = missileTypes.indexWhere((t) => t.id == selectedMissile);
    selectedMissile = missileTypes[(index + 1) % missileTypes.length].id;
    final type = missileById(selectedMissile)!;
    feedbackMessage.value = 'Rakete: ${type.name} (${missileAmmo[type.id] ?? 0} im Magazin) — ${type.description}';
  }

  void _registerHit(CombatHit hit) {
    if (hit.destroyed) {
      space.targetsDestroyed++;
      space.explosions.add(Explosion(hit.target.x, hit.target.y, big: true));
      feedbackMessage.value = hit.target.kind == TargetKind.drone
          ? 'Übungsdrohne getroffen! (${space.targetsDestroyed} Ziele)'
          : 'Zielscheibe zerstört! (${space.targetsDestroyed} Ziele)';
    } else {
      space.explosions.add(Explosion(hit.x, hit.y));
    }
  }

  /// Taste G: Drohnen einfahren → Bergbau → Kampf → einfahren.
  void cycleDroneMode() {
    if (shipStats.droneSlots <= 0) {
      feedbackMessage.value = 'Keine Drohnenbucht eingebaut (Prospektor oder Falke haben einen Slot dafür).';
      return;
    }
    space.droneMode = SpaceDroneMode.values[(space.droneMode.index + 1) % SpaceDroneMode.values.length];
    feedbackMessage.value = switch (space.droneMode) {
      SpaceDroneMode.docked => 'Drohnen kehren in die Bucht zurück.',
      SpaceDroneMode.mining => 'Drohnen bauen Asteroiden in der Nähe ab.',
      SpaceDroneMode.combat => 'Drohnen greifen Übungsziele in der Nähe an.',
    };
  }

  void _tickSpaceDrones(double dt) {
    final wanted = space.docked || space.inLane ? 0 : shipStats.droneSlots;
    final flight = space.flight;
    while (space.drones.length < wanted && space.droneMode != SpaceDroneMode.docked) {
      space.drones.add(SpaceDrone(flight.x, flight.y));
    }
    final keep = <SpaceDrone>[];
    for (final drone in space.drones) {
      final home = space.droneMode == SpaceDroneMode.docked || keep.length >= wanted;
      if (home || drone.returning) {
        if (_moveDrone(drone, flight.x, flight.y, dt, 20)) {
          if (drone.cargo > 0 && drone.cargoType != null) {
            final fits = math.min(drone.cargo, ship.freeCargoSpace);
            if (fits > 0) {
              ship.cargo.add(drone.cargoType!, fits);
              space.minedUnits += fits;
            }
            drone.cargo = 0;
          }
          drone.returning = false;
          if (home) continue; // eingefahren
        }
        keep.add(drone);
        continue;
      }
      switch (space.droneMode) {
        case SpaceDroneMode.mining:
          _droneMine(drone, dt);
        case SpaceDroneMode.combat:
          _droneFight(drone, dt);
        case SpaceDroneMode.docked:
          break;
      }
      keep.add(drone);
    }
    space.drones
      ..clear()
      ..addAll(keep);
  }

  void _droneMine(SpaceDrone drone, double dt) {
    final flight = space.flight;
    Asteroid? target = drone.targetId == null ? null : space.asteroids[drone.targetId!];
    if (target == null || target.depleted) {
      target = null;
      var best = droneRange * droneRange;
      for (final asteroid in space.asteroids) {
        if (asteroid.depleted) continue;
        final dx = asteroid.x - flight.x;
        final dy = asteroid.y - flight.y;
        final d = dx * dx + dy * dy;
        if (d < best) {
          best = d;
          target = asteroid;
        }
      }
      drone.targetId = target?.id;
    }
    if (target == null) {
      _moveDrone(drone, flight.x + 40, flight.y + 40, dt, 10);
      return;
    }
    if (!_moveDrone(drone, target.x, target.y, dt, target.radius + 10)) return;
    drone.timer += dt;
    if (drone.timer < 2) return;
    drone.timer = 0;
    final resource = VoidTraderSpaceTools.asteroidYield(target.kind);
    if (drone.cargoType != null && drone.cargoType != resource && drone.cargo > 0) {
      drone.returning = true;
      return;
    }
    target.remaining--;
    if (target.depleted) space.asteroidRespawn[target.id] = VoidTraderSpaceTools.asteroidRespawnSeconds;
    drone.cargoType = resource;
    drone.cargo++;
    if (drone.cargo >= droneCapacity || target.depleted) drone.returning = true;
  }

  void _droneFight(SpaceDrone drone, double dt) {
    final combat = space.combat;
    final flight = space.flight;
    final target = combat?.nearestTarget(flight.x, flight.y, droneRange);
    if (combat == null || target == null) {
      _moveDrone(drone, flight.x - 40, flight.y + 40, dt, 10);
      return;
    }
    if (!_moveDrone(drone, target.x + 90, target.y, dt, 30)) return;
    drone.timer += dt;
    if (drone.timer < 0.6) return;
    drone.timer = 0;
    space.laserFlashes.add(LaserFlash(drone.x, drone.y, target.x, target.y, fromDrone: true));
    _registerHit(combat.damage(target, 4, target.x, target.y));
  }

  /// Fliegt die Drohne Richtung Ziel; `true`, sobald sie näher als [arrive] ist.
  bool _moveDrone(SpaceDrone drone, double tx, double ty, double dt, double arrive) {
    final dx = tx - drone.x;
    final dy = ty - drone.y;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance <= arrive) return true;
    final step = math.min(distance, droneSpeed * dt);
    drone.x += dx / distance * step;
    drone.y += dy / distance * step;
    return distance - step <= arrive;
  }

  /// Raketen an der angedockten Station kaufen.
  bool buyMissiles(String typeId, int amount) {
    final type = missileById(typeId);
    if (type == null || !inSpace || !space.docked) {
      feedbackMessage.value = 'Raketen gibt es an Stationen.';
      return false;
    }
    final room = missileMagazine - (missileAmmo[type.id] ?? 0);
    final affordable = inventory.count(Resource.credits) ~/ type.price;
    final bought = [amount, room, affordable].reduce(math.min);
    if (bought <= 0) {
      feedbackMessage.value = room <= 0 ? 'Magazin voll ($missileMagazine ${type.name}n).' : 'Nicht genug Credits (${type.price} je Rakete).';
      return false;
    }
    inventory.remove(Resource.credits, bought * type.price);
    missileAmmo[type.id] = (missileAmmo[type.id] ?? 0) + bought;
    feedbackMessage.value = '$bought ${type.name}n gekauft.';
    return true;
  }

  /// Raketen in der Werft im Dorf bauen (je 5 Stück).
  bool craftMissiles(String typeId) {
    final type = missileById(typeId);
    final shipyard = _nearestBuilding(BuildingType.shipyard, 3);
    if (type == null || inSpace || shipyard == null) {
      feedbackMessage.value = 'Raketen baut die Werft im Dorf.';
      return false;
    }
    if (!isPowered(shipyard, type: BuildingType.shipyard)) {
      feedbackMessage.value = 'Die Werft hat keinen Strom.';
      return false;
    }
    final room = missileMagazine - (missileAmmo[type.id] ?? 0);
    if (room <= 0) {
      feedbackMessage.value = 'Magazin voll.';
      return false;
    }
    final supply = supplyAt(shipyard, BuildingType.shipyard);
    if (!supply.hasAll(type.buildCost)) {
      feedbackMessage.value = 'Für ${type.name}n fehlt: ${missingText(type.buildCost, supply)}.';
      return false;
    }
    supply.take(type.buildCost);
    final made = math.min(5, room);
    missileAmmo[type.id] = (missileAmmo[type.id] ?? 0) + made;
    feedbackMessage.value = '$made ${type.name}n gebaut.';
    return true;
  }
}
