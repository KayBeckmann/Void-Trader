part of '../void_trader_game.dart';

/// Was eine neue Drohne am Hub kostet.
const Map<Resource, int> droneBuildCost = {
  Resource.ingot: 1,
  Resource.component: 2,
  Resource.circuit: 1,
};

/// Drohnenhubs und ihre Drohnen (Feedback 28.11.2026: „Die Drohnen sollen
/// sich bewegen und die Rohstoffe ins Lager bringen … Nahrung anbauen und
/// ernten können, sowie Rohstoffe abbauen können“).
extension VoidTraderDrones on VoidTraderGame {
  /// Drohnen je Hub, mit „Logistik“ mehr.
  static const int hubCapacity = 3;
  static const int largeHubCapacity = 5;

  int get droneHubCapacity => research.hasEffect(TechEffect.largerHubs) ? largeHubCapacity : hubCapacity;

  /// Drohnen, die zu dem Hub an [hub] gehören.
  List<Drone> dronesOf(({int x, int y, int z}) hub) => [
    for (final drone in drones)
      if (drone.hub == hub) drone,
  ];

  /// Aufträge, die der Spieler schon vergeben kann.
  List<DroneJob> get availableDroneJobs => [
    DroneJob.mine,
    DroneJob.lumber,
    if (research.hasEffect(TechEffect.farmDrones)) DroneJob.farm,
    if (research.hasEffect(TechEffect.haulDrones)) DroneJob.haul,
  ];

  /// Baut am Hub an [hub] eine neue Drohne aus Material in Reichweite.
  bool buildDroneAt(({int x, int y, int z}) hub) {
    if (simulationWorld.buildingAt(hub.x, hub.y, hub.z) != BuildingType.droneHub) return false;
    if (dronesOf(hub).length >= droneHubCapacity) {
      feedbackMessage.value = 'Der Hub ist voll ($droneHubCapacity Drohnen).';
      return false;
    }
    final supply = supplyAt((x: hub.x, y: hub.y), BuildingType.droneHub, z: hub.z);
    if (!supply.hasAll(droneBuildCost)) {
      feedbackMessage.value = 'Für eine Drohne fehlt: ${missingText(droneBuildCost, supply)}.';
      return false;
    }
    supply.take(droneBuildCost);
    final drone = Drone(id: _nextDroneId++, hub: hub, homeX: hub.x + 1.0, homeY: hub.y + 1.0);
    drones.add(drone);
    feedbackMessage.value = 'Drohne ${drone.id} startklar — sie baut Stein und Erz ab.';
    return true;
  }

  /// Nach dem Laden: neue Drohnen bekommen Nummern hinter den vorhandenen.
  void restoreDroneIds() {
    var highest = 0;
    for (final settlement in settlements.values) {
      highest = settlement.drones.fold(highest, (h, drone) => math.max(h, drone.id));
    }
    _nextDroneId = highest + 1;
  }

  /// Gibt [drone] den nächsten freigeschalteten Auftrag.
  void cycleDroneJob(Drone drone) {
    final jobs = availableDroneJobs;
    final next = jobs[(jobs.indexOf(drone.job) + 1) % jobs.length];
    drone.assignJob(next);
    feedbackMessage.value = 'Drohne ${drone.id}: ${droneJobLabel(next)}.';
  }

  /// Lässt alle Drohnen jeden Frame ein Stück fliegen und arbeiten.
  void _tickDrones(double dt) {
    if (drones.isEmpty) return;
    final world = _GameDroneWorld(this);
    final speed = (research.isResearched(TechId.dispatcher) ? 1.2 : 1) * (research.knows(SkillId.pilot) ? 1.1 : 1);
    for (final drone in drones) {
      drone.tick(dt * speed, world);
    }
  }

  static String droneJobLabel(DroneJob job) => switch (job) {
    DroneJob.mine => 'Abbau (Stein, Erz)',
    DroneJob.lumber => 'Holz fällen',
    DroneJob.farm => 'Feldarbeit',
    DroneJob.haul => 'Transport ins Hauptlager',
  };

  static String droneStateLabel(Drone drone) => switch (drone.problem) {
    DroneProblem.noPower => 'kein Strom am Hub',
    DroneProblem.noTarget => 'nichts zu tun in Reichweite',
    DroneProblem.noStorage => 'kein Lager mit Platz in Reichweite',
    DroneProblem.none => switch (drone.state) {
      DroneState.idle => 'wartet',
      DroneState.toTarget => 'fliegt zur Arbeit',
      DroneState.working => 'arbeitet',
      DroneState.toStorage => 'bringt Ladung ins Lager',
      DroneState.toHub => 'fliegt zum Hub',
      DroneState.charging => 'lädt',
    },
  };
}

/// Die Spielwelt aus Sicht einer Drohne: Ziele im Umkreis des Hubs, Abbau,
/// Feldarbeit und Lager.
class _GameDroneWorld implements DroneWorld {
  final VoidTraderGame game;

  _GameDroneWorld(this.game);

  vt_world.World get _world => game.simulationWorld;

  /// Lager im Umkreis des Hubs, das nächste zuerst.
  List<({({int x, int y, int z}) key, StorageState storage})> _storagesOf(Drone drone) =>
      game.storagesInRange((x: drone.hub.x, y: drone.hub.y), BuildingType.droneHub, z: drone.hub.z, range: droneHubRange);

  /// Ziele, die andere Drohnen gerade ansteuern oder bearbeiten.
  Set<DroneTile> _claimed(Drone except) => {
    for (final other in game.drones)
      if (other != except &&
          other.target != null &&
          (other.state == DroneState.toTarget || other.state == DroneState.working))
        other.target!,
  };

  @override
  double hubPower(Drone drone) => _world.buildingAt(drone.hub.x, drone.hub.y, drone.hub.z) == BuildingType.droneHub
      ? game.powerFactor((x: drone.hub.x, y: drone.hub.y), z: drone.hub.z, type: BuildingType.droneHub)
      : 0;

  @override
  DroneTile? findTarget(Drone drone) {
    final z = drone.hub.z;
    final claimed = _claimed(drone);
    if (drone.job == DroneJob.haul) {
      final central = _centralStorage(drone);
      if (central == null || central.storage.freeSpace == 0) return null;
      for (final source in _storagesOf(drone)) {
        final tile = (x: source.key.x, y: source.key.y);
        if (source.storage.central || source.storage.items.bulkUnits == 0 || claimed.contains(tile)) continue;
        return tile;
      }
      return null;
    }

    final footprint = BuildingType.droneHub.footprint;
    DroneTile? best;
    var bestScore = double.infinity;
    for (var y = drone.hub.y - droneHubRange; y <= drone.hub.y + footprint.height - 1 + droneHubRange; y++) {
      for (var x = drone.hub.x - droneHubRange; x <= drone.hub.x + footprint.width - 1 + droneHubRange; x++) {
        final tile = (x: x, y: y);
        if (claimed.contains(tile)) continue;
        final penalty = _penalty(drone, tile, z);
        if (penalty == null) continue;
        final dx = x + 0.5 - drone.x;
        final dy = y + 0.5 - drone.y;
        final score = dx * dx + dy * dy + penalty;
        if (score < bestScore) {
          bestScore = score;
          best = tile;
        }
      }
    }
    game.droneWorkLevel.remove(drone.id);
    if (best != null || drone.job == DroneJob.farm) return best;
    return _targetBelow(drone, claimed);
  }

  /// Schachtdrohnen (Kolonie Etappe 5): Findet eine Drohne auf ihrer Ebene
  /// nichts, arbeitet sie über einen Förderaufzug in Hub-Reichweite in den
  /// Ebenen unter seinem Schacht — im Umkreis des Schachts.
  DroneTile? _targetBelow(Drone drone, Set<DroneTile> claimed) {
    if (!game.research.hasEffect(TechEffect.crossLevelDrones)) return null;
    final hub = drone.hub;
    for (final entry in game.elevators.entries) {
      final elevator = entry.key;
      if (elevator.z != hub.z) continue;
      final gap = game._footprintGap((x: hub.x, y: hub.y), BuildingType.droneHub, (x: elevator.x, y: elevator.y), BuildingType.elevator);
      if (gap > droneHubRange) continue;
      final shaft = entry.value;
      for (final z in VoidTraderGame._caveShaftLevels) {
        if (z >= hub.z) continue;
        DroneTile? best;
        var bestScore = double.infinity;
        for (var y = shaft.y - droneHubRange; y <= shaft.y + droneHubRange; y++) {
          for (var x = shaft.x - droneHubRange; x <= shaft.x + droneHubRange; x++) {
            final tile = (x: x, y: y);
            if (claimed.contains(tile)) continue;
            final penalty = _penalty(drone, tile, z);
            if (penalty == null) continue;
            final score = ((x - shaft.x) * (x - shaft.x) + (y - shaft.y) * (y - shaft.y)) + penalty;
            if (score < bestScore) {
              bestScore = score;
              best = tile;
            }
          }
        }
        if (best != null) {
          game.droneWorkLevel[drone.id] = z;
          return best;
        }
      }
    }
    return null;
  }

  /// `null`, wenn [tile] kein Ziel für [drone] ist; sonst ein Aufschlag auf
  /// die Entfernung (kleiner = lieber). Erz und reife Pflanzen gehen vor.
  double? _penalty(Drone drone, DroneTile tile, int z) {
    final type = _world.tileAt(tile.x, tile.y, z).type;
    switch (drone.job) {
      case DroneJob.mine:
        if (type == vt_world.TileType.ore || type == vt_world.TileType.coal) return 0;
        if (type == vt_world.TileType.stone || type == vt_world.TileType.rockWall) return 40;
        return null;
      case DroneJob.lumber:
        return type == vt_world.TileType.forest ? 0 : null;
      case DroneJob.farm:
        if (type != vt_world.TileType.farmland || _world.buildingAt(tile.x, tile.y, z) != null) return null;
        final crop = game.crops[(x: tile.x, y: tile.y, z: z)];
        if (crop == null) return 20;
        if (!crop.isReady) return null;
        return drone.cargo.bulkUnits + game.droneYield <= drone.cargoCapacity ? 0 : null;
      case DroneJob.haul:
        return null;
    }
  }

  @override
  Map<Resource, int> work(Drone drone, DroneTile target) {
    final z = game.droneWorkLevel[drone.id] ?? drone.hub.z;
    switch (drone.job) {
      case DroneJob.mine:
      case DroneJob.lumber:
        final type = _world.tileAt(target.x, target.y, z).type;
        final fits = drone.job == DroneJob.lumber
            ? type == vt_world.TileType.forest
            : type.isMinable && type != vt_world.TileType.forest;
        if (!fits) return const {};
        final mined = _world.mineTileAt(target.x, target.y, z);
        final resource = mined == null ? null : game._resourceForMinedTile(mined);
        if (resource == null) return const {};
        game._recordGathered(resource);
        return {resource: 1};
      case DroneJob.farm:
        if (_world.tileAt(target.x, target.y, z).type != vt_world.TileType.farmland) return const {};
        final key = (x: target.x, y: target.y, z: z);
        final crop = game.crops[key];
        if (crop == null) {
          game.crops[key] = Crop();
          return const {};
        }
        if (!crop.isReady) return const {};
        final amount = game.droneYield;
        if (drone.cargo.bulkUnits + amount > drone.cargoCapacity) return const {};
        game.crops.remove(key);
        game.foodEverHarvested = true;
        game.recordStat(StatId.foodHarvested, amount);
        return {Resource.food: amount};
      case DroneJob.haul:
        final source = game.storages[(x: target.x, y: target.y, z: z)];
        if (source == null || source.central) return const {};
        final taken = <Resource, int>{};
        var room = drone.cargoCapacity - drone.cargo.bulkUnits;
        for (final entry in source.items.snapshot.entries.toList()) {
          if (room <= 0) break;
          if (entry.key == Resource.credits) continue;
          final amount = math.min(entry.value, room);
          if (amount <= 0) continue;
          source.items.remove(entry.key, amount);
          taken[entry.key] = amount;
          room -= amount;
        }
        return taken;
    }
  }

  ({({int x, int y, int z}) key, StorageState storage})? _centralStorage(Drone drone) {
    for (final entry in _storagesOf(drone)) {
      if (entry.storage.central) return entry;
    }
    return null;
  }

  @override
  DroneTile? findDropOff(Drone drone) {
    if (drone.job == DroneJob.haul) {
      final central = _centralStorage(drone);
      if (central == null || central.storage.freeSpace == 0) return null;
      return (x: central.key.x, y: central.key.y);
    }
    DroneTile? best;
    var bestDistance = double.infinity;
    for (final entry in _storagesOf(drone)) {
      if (entry.storage.freeSpace == 0) continue;
      final dx = entry.key.x + 0.5 - drone.x;
      final dy = entry.key.y + 0.5 - drone.y;
      final distance = dx * dx + dy * dy;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = (x: entry.key.x, y: entry.key.y);
      }
    }
    return best;
  }

  @override
  int deposit(Drone drone, DroneTile storage, Resource resource, int amount) {
    final target = game.storages[(x: storage.x, y: storage.y, z: drone.hub.z)];
    if (target == null) return 0;
    final accepted = math.min(amount, target.freeSpace);
    if (accepted <= 0) return 0;
    target.items.add(resource, accepted);
    // Umlagern zählt nicht als neue Lieferung.
    if (drone.job != DroneJob.haul) game.recordStat(StatId.droneDeliveries, accepted);
    return accepted;
  }
}
