part of '../void_trader_game.dart';

/// Was das Werkzeug gerade tut — für die Darstellung des Strahls.
enum ToolBeam { none, mining, gas }

/// Werkzeuge und Fundorte im All (Weltraum-Roadmap 29.11.2026, Etappe 3):
/// Bergbau-Laser an Asteroiden, Gas-Sammler am Gasriesen, Wracks
/// durchsuchen, Anomalien scannen.
extension VoidTraderSpaceTools on VoidTraderGame {
  /// Nach so vielen Sekunden ist ein abgebauter Asteroid nachgewachsen
  /// (neue Brocken treiben in den Gürtel).
  static const double asteroidRespawnSeconds = 600;

  /// Halber Öffnungswinkel, in dem der Bergbau-Laser Ziele vor der Nase
  /// findet.
  static const double miningCone = 0.7;

  /// Bis zu diesem Abstand vom Rand des Gasriesen arbeitet der Gas-Sammler.
  static const double gasReach = 260;

  /// Ein Werkzeugschritt: Space bzw. Touch-Knopf gedrückt halten.
  void _tickTools(double dt) {
    space.beam = ToolBeam.none;
    space.beamTarget = null;
    _tickAsteroidRespawn(dt);
    if (!space.toolHeld || space.docked || space.inLane) {
      space.toolProgress = 0;
      return;
    }
    final stats = shipStats;
    final giant = _gasGiantInReach;
    if (giant != null && stats.gasCollector != null) {
      _collectGas(dt, giant, stats.gasCollector!);
      return;
    }
    final laser = stats.miningLaser;
    if (laser == null) {
      if (space.toolHintCooldown <= 0) {
        feedbackMessage.value = giant != null ? 'Für Gas brauchst du einen Gas-Sammler (Ausrüster).' : 'Kein Bergbau-Laser eingebaut.';
        space.toolHintCooldown = 3;
      }
      return;
    }
    final target = miningTarget(laser);
    if (target == null) {
      space.toolProgress = 0;
      if (space.toolHintCooldown <= 0) {
        feedbackMessage.value = giant != null
            ? 'Für Gas brauchst du einen Gas-Sammler (Ausrüster) — er kommt in den Werkzeug-Slot.'
            : 'Kein Asteroid vor der Nase — dreh das Schiff auf einen Brocken in ${laser.toolRange.round()} m.';
        space.toolHintCooldown = 3;
      }
      return;
    }
    space.beam = ToolBeam.mining;
    space.beamTarget = (x: target.x, y: target.y);
    space.toolProgress += dt;
    if (space.toolProgress < laser.toolInterval) return;
    space.toolProgress -= laser.toolInterval;
    if (ship.freeCargoSpace <= 0) {
      feedbackMessage.value = 'Laderaum voll — verkauf an einer Station oder bring es nach Hause.';
      return;
    }
    final resource = asteroidYield(target.kind);
    target.remaining--;
    ship.cargo.add(resource, 1);
    space.minedUnits++;
    if (target.depleted) {
      space.asteroidRespawn[target.id] = asteroidRespawnSeconds;
      feedbackMessage.value = '+1 ${VoidTraderGame.resourceLabel(resource)} — der Asteroid ist abgebaut.';
    } else {
      feedbackMessage.value = '+1 ${VoidTraderGame.resourceLabel(resource)} (Fracht ${ship.cargoUsed}/${ship.cargoCapacity})';
    }
  }

  void _tickAsteroidRespawn(double dt) {
    if (space.asteroidRespawn.isEmpty) return;
    final done = <int>[];
    for (final entry in space.asteroidRespawn.entries) {
      final left = entry.value - dt;
      if (left <= 0) {
        done.add(entry.key);
      } else {
        space.asteroidRespawn[entry.key] = left;
      }
    }
    for (final id in done) {
      space.asteroidRespawn.remove(id);
      final asteroid = space.asteroids[id];
      asteroid.remaining = initialAsteroidAmount(asteroid);
    }
  }

  /// Startmenge eines Asteroiden.
  static int initialAsteroidAmount(Asteroid asteroid) => (asteroid.radius / 4).round();

  /// Was ein Asteroid beim Abbau liefert.
  static Resource asteroidYield(AsteroidKind kind) => switch (kind) {
    AsteroidKind.rock => Resource.stone,
    AsteroidKind.ore => Resource.ore,
    AsteroidKind.crystal => Resource.crystal,
  };

  /// Nächster Asteroid vor der Nase in Reichweite des Lasers.
  Asteroid? miningTarget(ShipModule laser) {
    final flight = space.flight;
    Asteroid? best;
    var bestDistance = double.infinity;
    for (final asteroid in space.asteroids) {
      if (asteroid.depleted) continue;
      final dx = asteroid.x - flight.x;
      final dy = asteroid.y - flight.y;
      if (dx.abs() > laser.toolRange + 40 || dy.abs() > laser.toolRange + 40) continue;
      final distance = math.sqrt(dx * dx + dy * dy) - asteroid.radius;
      if (distance > laser.toolRange) continue;
      final bearing = math.atan2(dx, -dy);
      if (normalizeAngle(bearing - flight.angle).abs() > miningCone) continue;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = asteroid;
      }
    }
    return best;
  }

  CelestialBody? get _gasGiantInReach {
    for (final body in space.system.bodies) {
      if (body.type != CelestialBodyType.gasGiant) continue;
      if (body.distanceTo(space.flight.x, space.flight.y) <= body.radius + gasReach) return body;
    }
    return null;
  }

  void _collectGas(double dt, CelestialBody giant, ShipModule collector) {
    space.beam = ToolBeam.gas;
    space.beamTarget = (x: giant.x, y: giant.y);
    space.toolProgress += dt;
    if (space.toolProgress < collector.toolInterval) return;
    space.toolProgress -= collector.toolInterval;
    if (ship.freeCargoSpace <= 0) {
      feedbackMessage.value = 'Laderaum voll.';
      return;
    }
    ship.cargo.add(Resource.gas, 1);
    space.gasCollected++;
    feedbackMessage.value = '+1 Gas (Fracht ${ship.cargoUsed}/${ship.cargoCapacity}) — die Raffinerie im Dorf macht Treibstoff daraus.';
  }

  /// Ob ein Fundort für das Schiff sichtbar ist: Wracks sieht man immer aus
  /// der Nähe, Anomalien nur mit Tiefenradar.
  bool siteVisible(SpaceSite site) => site.kind == SiteKind.wreck || shipStats.radarDetail >= 3;

  /// Fundort in Reichweite (sichtbar und noch nicht geplündert), oder `null`.
  SpaceSite? get nearbySite {
    for (final site in space.system.sites) {
      if (!siteVisible(site)) continue;
      if (site.distanceTo(space.flight.x, space.flight.y) <= SpaceSite.reach) return site;
    }
    return null;
  }

  /// Durchsucht ein Wrack bzw. scannt eine Anomalie (einmalig).
  bool exploreSite(SpaceSite site) {
    if (space.lootedSites.contains(site.id)) {
      feedbackMessage.value = '${site.name}: hier ist nichts mehr zu holen.';
      return false;
    }
    final loot = siteLoot[site.id] ?? const SiteLoot();
    space.lootedSites.add(site.id);
    space.discoveredSites.add(site.id);
    final found = <String>[];
    var leftBehind = 0;
    for (final entry in loot.resources.entries) {
      if (entry.key == Resource.sample) {
        // Proben gehören in den Rucksack — fürs Forschungsterminal.
        inventory.add(Resource.sample, entry.value);
        found.add('${entry.value} ${VoidTraderGame.resourceLabel(entry.key)}');
        continue;
      }
      final fits = entry.key == Resource.fuel
          ? math.min(entry.value, Ship.fuelCapacity - ship.cargo.count(Resource.fuel))
          : math.min(entry.value, ship.freeCargoSpace);
      if (fits > 0) {
        ship.cargo.add(entry.key, fits);
        found.add('$fits ${VoidTraderGame.resourceLabel(entry.key)}');
      }
      leftBehind += entry.value - fits;
    }
    final module = loot.moduleId == null ? null : moduleById(loot.moduleId!);
    if (module != null) {
      moduleStorage.add(module.id);
      found.add('Modul ${module.label}');
    }
    final verb = site.kind == SiteKind.wreck ? 'durchsucht' : 'gescannt';
    feedbackMessage.value =
        '${site.name} $verb: ${found.isEmpty ? 'nichts Brauchbares' : found.join(', ')}${leftBehind > 0 ? ' ($leftBehind passten nicht mehr in den Laderaum)' : ''}.';
    return true;
  }

  /// Merkt sich Fundorte, die das Radar gerade erfasst (für Karte).
  void _discoverSites() {
    final range = radarRange;
    final detail = shipStats.radarDetail;
    for (final site in space.system.sites) {
      if (space.discoveredSites.contains(site.id)) continue;
      final needed = site.kind == SiteKind.wreck ? 2 : 3;
      final distance = site.distanceTo(space.flight.x, space.flight.y);
      if ((detail >= needed && distance <= range) || (site.kind == SiteKind.wreck && distance <= 500)) {
        space.discoveredSites.add(site.id);
        feedbackMessage.value = 'Radar: ${site.name} entdeckt.';
      }
    }
  }
}
