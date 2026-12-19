part of '../void_trader_game.dart';

/// Brennstoffvorrat und Einstellung eines Generators.
class GeneratorState {
  /// Restliche Laufzeit aus dem zuletzt nachgelegten Brennstoff.
  double fuelSeconds;

  /// Ob der Generator auch Treibstoff verbrennen darf (der wird sonst fürs
  /// Schiff gebraucht).
  bool burnFuel;

  /// Was gerade brennt (für die Anzeige).
  Resource? burning;

  GeneratorState({this.fuelSeconds = 0, this.burnFuel = false, this.burning});
}

/// Ein zusammenhängendes Stromnetz mit eigener Bilanz (Feedback 28.11.2026:
/// „Überschuss am einen Ende kann durch Entfernung einen Mangel am anderen
/// Ende erzeugen“).
class PowerNetwork {
  /// Gebäude (Anker samt Ebene) und Kabelkacheln dieses Netzes.
  final List<({int x, int y, int z})> members = [];

  double supply = 0;
  double demand = 0;
  double satisfaction = 1;
  double batteryStored = 0;
  double batteryCapacity = 0;

  /// Ob das Netz überhaupt etwas liefern kann (Kraftwerk oder Akku).
  bool get live => supply > 0 || batteryStored > 0;

  /// Ob der Bedarf gerade nicht gedeckt ist.
  bool get short => demand > 0 && (!live || satisfaction < 0.999);

  /// „6/15 · 80 %“ — Bedarf, Leistung, Akkustand.
  String get label {
    final battery = batteryCapacity <= 0 ? '' : ' · ${(batteryStored / batteryCapacity * 100).round()} %';
    return '${demand.round()}/${supply.round()}$battery';
  }
}

/// Stromnetze (Feedback 28.11.2026: „Leistung und Verbrauch“, Brennstoffe,
/// PV, Wind, Wasser, Akkus, Stromkabel). Gebäude gehören zum selben Netz,
/// wenn ein Kraftwerk oder Akku höchstens [generatorRange] Kacheln von ihnen
/// entfernt steht, wenn ein Stromkabel sie verbindet oder wenn sie unter
/// einem Förderaufzug in Reichweite seines Schachts liegen. Jedes Netz hat
/// seine eigene Bilanz.
extension VoidTraderPower on VoidTraderGame {
  static const Set<BuildingType> _gridNodes = {
    BuildingType.generator,
    BuildingType.reactor,
    BuildingType.fusionReactor,
    BuildingType.solarPanel,
    BuildingType.windTurbine,
    BuildingType.waterWheel,
    BuildingType.battery,
  };

  /// Sekunden zwischen zwei Netzberechnungen.
  static const double tickSeconds = 0.5;

  /// Einheiten, die ein voll versorgter Förderaufzug pro Sekunde hebt.
  static const double elevatorUnitsPerSecond = 2;

  /// Längste Kabelstrecke, die sich in einem Zug legen lässt.
  static const int maxCableLength = 40;

  /// Gebäude, die zu einem Stromnetz gehören können.
  static bool _isPowerNode(BuildingType type) =>
      _gridNodes.contains(type) || powerDemand.containsKey(type) || type == BuildingType.cable;

  /// Wie [_isPowerNode]; in Kolonien brauchen auch die Hütten Strom
  /// (Kolonie Etappe 3: Bedürfnis Strom).
  bool _isPowerNodeHere(BuildingType type) => _isPowerNode(type) || (type == BuildingType.hut && isColony(_site.id));

  /// Bedarf einer Hütte in einer Kolonie (Licht, Wärme, Recycler).
  static const double colonyHutDemand = 1;

  /// Das Netz des Gebäudes mit Anker [anchor] auf Ebene [z], oder `null`.
  PowerNetwork? networkAt(({int x, int y}) anchor, {int? z}) {
    final index = _networkIndex[(x: anchor.x, y: anchor.y, z: z ?? currentZLevel.value)];
    return index == null ? null : powerNetworks[index];
  }

  /// Wie gut ein Gebäude gerade versorgt ist: 0 = kein Strom, 1 = voll.
  double powerFactor(({int x, int y}) anchor, {int? z, BuildingType? type}) {
    final network = networkAt(anchor, z: z);
    if (network == null || !network.live) return 0;
    return network.satisfaction;
  }

  /// Ob ein Gebäude Strom hat (irgendetwas davon).
  bool isPowered(({int x, int y}) anchor, {int? z, BuildingType? type}) => powerFactor(anchor, z: z, type: type) > 0;

  /// Teilt alle Stromgebäude und Kabel in zusammenhängende Netze auf.
  void _rebuildPowerNetworks() {
    final nodes = <({({int x, int y, int z}) key, BuildingType type})>[];
    final indexOf = <({int x, int y, int z}), int>{};
    for (final z in vt_world.ZLevel.all) {
      for (final building in simulationWorld.buildingsOn(z)) {
        if (!_isPowerNodeHere(building.type)) continue;
        final key = (x: building.x, y: building.y, z: z);
        indexOf[key] = nodes.length;
        nodes.add((key: key, type: building.type));
      }
    }
    final parent = List<int>.generate(nodes.length, (i) => i);
    int find(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    void union(int a, int b) => parent[find(a)] = find(b);

    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final anchor = (x: node.key.x, y: node.key.y);
      if (_gridNodes.contains(node.type)) {
        // Kraftwerke und Akkus versorgen alles im Umkreis.
        for (var j = 0; j < nodes.length; j++) {
          final other = nodes[j];
          if (i == j || other.key.z != node.key.z || other.type == BuildingType.cable) continue;
          if (_footprintGap(anchor, node.type, (x: other.key.x, y: other.key.y), other.type) <= generatorRange) {
            union(i, j);
          }
        }
      } else if (node.type == BuildingType.cable) {
        // Kabel verbinden sich mit Kabeln und Gebäuden direkt daneben.
        for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final neighbor = simulationWorld.buildingAnchorAt(node.key.x + dx, node.key.y + dy, node.key.z);
          if (neighbor == null) continue;
          final j = indexOf[(x: neighbor.x, y: neighbor.y, z: node.key.z)];
          if (j != null) union(i, j);
        }
      } else if (node.type == BuildingType.elevator) {
        // Der Förderaufzug führt Strom den Schacht hinunter.
        final shaft = elevators[node.key];
        if (shaft == null) continue;
        for (var j = 0; j < nodes.length; j++) {
          final other = nodes[j];
          if (other.key.z >= node.key.z || !VoidTraderGame._caveShaftLevels.contains(other.key.z)) continue;
          if (_distanceToFootprint(shaft, (x: other.key.x, y: other.key.y), other.type) <= storageRange) union(i, j);
        }
      }
    }

    final byRoot = <int, int>{};
    final networks = <PowerNetwork>[];
    _networkIndex.clear();
    for (var i = 0; i < nodes.length; i++) {
      final root = find(i);
      final index = byRoot.putIfAbsent(root, () {
        networks.add(PowerNetwork());
        return networks.length - 1;
      });
      networks[index].members.add(nodes[i].key);
      _networkIndex[nodes[i].key] = index;
    }
    // Bilanz aus dem letzten Schritt übernehmen, bis neu gerechnet ist.
    for (final network in networks) {
      final previous = powerNetworks.where((p) => p.members.contains(network.members.first)).firstOrNull;
      if (previous == null) continue;
      network
        ..supply = previous.supply
        ..demand = previous.demand
        ..satisfaction = previous.satisfaction;
    }
    for (final network in networks) {
      final ownBatteries = network.members.where(batteries.containsKey);
      network
        ..batteryStored = ownBatteries.fold(0.0, (sum, key) => sum + batteries[key]!)
        ..batteryCapacity = ownBatteries.length * batteryCapacity;
    }
    powerNetworks = networks;
  }

  /// Tag oder Nacht — beim Nachrechnen abwesender Kolonien zur Uhrzeit des
  /// jeweiligen Schritts.
  bool get _isDaylight {
    final virtual = _virtualTimeOfDay;
    return virtual == null ? dayNightCycle.isDay : virtual >= 0.25 && virtual < 0.75;
  }

  /// Was ein Kraftwerk ohne Brennstoff gerade liefert: Sonne nur bei Tag
  /// und an der Oberfläche, Wind je nach Wetter, Wasser nur am Wasser.
  double renewableOutput(BuildingType type, ({int x, int y}) anchor, int z) {
    final base = powerOutput[type] ?? 0;
    switch (type) {
      case BuildingType.solarPanel:
        return z >= vt_world.ZLevel.surface && _isDaylight ? base : 0;
      case BuildingType.windTurbine:
        if (z < vt_world.ZLevel.surface) return 0;
        return switch (weather.current) {
          Weather.clear => base * 2 / 3,
          Weather.cloudy => base,
          Weather.rain => base * 4 / 3,
          Weather.storm => base * 2,
        };
      case BuildingType.waterWheel:
        return touchesWater(anchor, type, z) ? base : 0;
      default:
        return 0;
    }
  }

  /// Ob eine Grundfläche an eine Kachel mit Wasser grenzt.
  bool touchesWater(({int x, int y}) anchor, BuildingType type, int z) {
    final footprint = type.footprint;
    for (var y = anchor.y - 1; y <= anchor.y + footprint.height; y++) {
      for (var x = anchor.x - 1; x <= anchor.x + footprint.width; x++) {
        final tile = simulationWorld.tileAt(x, y, z);
        if (tile.type == vt_world.TileType.water || tile.waterLevel > 0.2) return true;
      }
    }
    return false;
  }

  /// Bedarf eines Verbrauchers, solange er arbeitet.
  double _demandOf(BuildingType type, ({int x, int y}) anchor, int z) {
    if (type == BuildingType.hut && isColony(_site.id)) return colonyHutDemand;
    final base = powerDemand[type];
    if (base == null) return 0;
    switch (type) {
      case BuildingType.smelter:
      case BuildingType.refinery:
        final job = _site.productionLayers[z]?.jobs[anchor];
        return job != null && !job.awaitingPickup ? base : 0;
      case BuildingType.terminal:
        return research.labLevel >= 2 ? base : 0;
      case BuildingType.droneHub:
        return base + dronesOf((x: anchor.x, y: anchor.y, z: z)).length * powerPerDrone;
      default:
        return base;
    }
  }

  /// Ein Netzschritt: Netze bilden, je Netz Bedarf zählen, Sonne/Wind/
  /// Wasser, Generatoren nach Bedarf (Brennstoff aus Lagern in Reichweite),
  /// Akkus laden oder leeren — dann Förderaufzüge heben lassen.
  void _tickPower(double dt, {bool rebuild = true}) {
    if (rebuild) _rebuildPowerNetworks();
    for (final network in powerNetworks) {
      var demand = 0.0;
      var renewable = 0.0;
      final ready = <({({int x, int y, int z}) key, GeneratorState state, BuildingType type})>[];
      for (final key in network.members) {
        final type = simulationWorld.buildingAt(key.x, key.y, key.z);
        if (type == null) continue;
        final anchor = (x: key.x, y: key.y);
        if (fueledPlants.contains(type)) {
          final state = generators.putIfAbsent(key, GeneratorState.new);
          if (state.fuelSeconds > 0 || _hasFuelNear(key, state, type)) ready.add((key: key, state: state, type: type));
          continue;
        }
        renewable += renewableOutput(type, anchor, key.z);
        demand += _demandOf(type, anchor, key.z);
      }

      // Generatoren mit Brennstoff stellen ihre volle Leistung bereit,
      // verbrennen aber nur anteilig, so viel wie Sonne, Wind und Wasser
      // nicht decken — solange Akkus im Netz Platz haben, laufen sie voll.
      final batteryRoom = network.batteryCapacity - network.batteryStored;
      final generatorCapacity = ready.fold(0.0, (sum, plant) => sum + powerOutput[plant.type]!);
      final load = generatorCapacity <= 0
          ? 0.0
          : batteryRoom > 0
          ? 1.0
          : ((demand - renewable) / generatorCapacity).clamp(0.0, 1.0);
      if (load > 0) {
        for (final generator in ready) {
          if (generator.state.fuelSeconds <= 0 && !_refuel(generator.key, generator.state, generator.type)) continue;
          generator.state.fuelSeconds -= dt * load;
        }
      }

      final balance = PowerBalance.compute(
        supply: renewable + generatorCapacity,
        demand: demand,
        batteryStored: network.batteryStored,
        batteryRoom: batteryRoom,
        dt: dt,
      );
      network
        ..supply = balance.supply
        ..demand = balance.demand
        ..satisfaction = balance.satisfaction;
      _applyBatteryDelta(network, balance.batteryDelta);
    }
    _tickElevators(dt);
  }

  /// Ob in einem Lager in Reichweite erlaubter Brennstoff liegt.
  bool _hasFuelNear(({int x, int y, int z}) key, GeneratorState state, [BuildingType type = BuildingType.generator]) {
    final supply = supplyAt((x: key.x, y: key.y), type, withBackpack: false, z: key.z);
    return fuelsFor(type, burnFuel: state.burnFuel).any((fuel) => supply.count(fuel) > 0);
  }

  /// Legt die beste erlaubte Einheit Brennstoff aus einem Lager in Reichweite
  /// nach: Treibstoff (falls erlaubt), dann Kohle, dann Holz.
  bool _refuel(({int x, int y, int z}) key, GeneratorState state, [BuildingType type = BuildingType.generator]) {
    final supply = supplyAt((x: key.x, y: key.y), type, withBackpack: false, z: key.z);
    for (final fuel in fuelsFor(type, burnFuel: state.burnFuel)) {
      if (supply.count(fuel) <= 0) continue;
      supply.take({fuel: 1});
      state
        ..fuelSeconds += fuelBurnSeconds[fuel]!
        ..burning = fuel;
      return true;
    }
    state.burning = null;
    return false;
  }

  /// Legt eine Einheit Brennstoff aus dem Rucksack in den Generator an
  /// [anchor] (die beste erlaubte, die dabei ist).
  bool feedGenerator(({int x, int y, int z}) key) {
    final state = generators.putIfAbsent(key, GeneratorState.new);
    final type = simulationWorld.buildingAt(key.x, key.y, key.z) ?? BuildingType.generator;
    for (final fuel in fuelsFor(type, burnFuel: state.burnFuel)) {
      if (!inventory.has(fuel, 1)) continue;
      inventory.remove(fuel, 1);
      state
        ..fuelSeconds += fuelBurnSeconds[fuel]!
        ..burning = fuel;
      feedbackMessage.value = '1 ${VoidTraderGame.resourceLabel(fuel)} nachgelegt (+${fuelBurnSeconds[fuel]!.round()} s).';
      return true;
    }
    feedbackMessage.value = type == BuildingType.reactor || type == BuildingType.fusionReactor
        ? 'Kein ${VoidTraderGame.resourceLabel(fuelsFor(type).first)} dabei.'
        : 'Kein Brennstoff dabei — Holz, Kohle${state.burnFuel ? ' oder Treibstoff' : ''}.';
    return false;
  }

  void _applyBatteryDelta(PowerNetwork network, double delta) {
    if (delta == 0) return;
    var left = delta;
    for (final key in network.members) {
      final charge = batteries[key];
      if (charge == null) continue;
      final next = (charge + left).clamp(0.0, batteryCapacity);
      left -= next - charge;
      batteries[key] = next;
      if (left.abs() < 1e-9) break;
    }
    network.batteryStored = (network.batteryStored + delta - left).clamp(0.0, network.batteryCapacity);
  }

  /// Sucht neben ([x], [y]) auf Ebene [z] einen Höhleneingang, der weiter
  /// nach unten führt — den Schacht eines Förderaufzugs.
  ({int x, int y})? shaftNear(int x, int y, int z) {
    final index = VoidTraderGame._caveShaftLevels.indexOf(z);
    if (index == -1 || index == VoidTraderGame._caveShaftLevels.length - 1) return null;
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        if (simulationWorld.tileAt(x + dx, y + dy, z).type == vt_world.TileType.caveEntrance) {
          return (x: x + dx, y: y + dy);
        }
      }
    }
    return null;
  }

  /// Lager auf den Ebenen unter dem Förderaufzug an [key], im Umkreis
  /// [storageRange] um seinen Schacht.
  List<StorageState> elevatorSources(({int x, int y, int z}) key) {
    final shaft = elevators[key];
    if (shaft == null) return const [];
    final levels = VoidTraderGame._caveShaftLevels;
    return [
      for (final z in levels.sublist(levels.indexOf(key.z) + 1))
        for (final s in storagesInRange(shaft, null, z: z)) s.storage,
    ];
  }

  /// Förderaufzüge heben Material aus Lagern der unteren Ebenen ins nächste
  /// Lager an ihrem eigenen Standort — so schnell, wie der Strom erlaubt.
  void _tickElevators(double dt) {
    for (final entry in elevators.entries) {
      final key = entry.key;
      final factor = powerFactor((x: key.x, y: key.y), z: key.z, type: BuildingType.elevator);
      if (factor <= 0) continue;
      final progress = (_elevatorProgress[key] ?? 0) + elevatorUnitsPerSecond * dt * factor;
      var units = progress.floor();
      _elevatorProgress[key] = progress - units;
      if (units == 0) continue;
      final targets = storagesInRange((x: key.x, y: key.y), BuildingType.elevator, z: key.z);
      for (final source in elevatorSources(key)) {
        for (final entry in source.items.snapshot.entries.toList()) {
          if (entry.key == Resource.credits) continue;
          while (units > 0 && source.items.count(entry.key) > 0) {
            final target = targets.where((t) => t.storage.freeSpace > 0).firstOrNull;
            if (target == null) return;
            source.items.remove(entry.key, 1);
            target.storage.items.add(entry.key, 1);
            units--;
          }
          if (units == 0) return;
        }
      }
    }
  }

  /// Ob es irgendein Stromnetz gibt.
  bool get hasPowerGrid => powerNetworks.any((n) => n.members.any((key) {
    final type = simulationWorld.buildingAt(key.x, key.y, key.z);
    return type != null && _gridNodes.contains(type);
  }));

  /// Das Netz, in dem der Spieler gerade steht: das eines Kraftwerks, Akkus
  /// oder Kabels in Reichweite.
  PowerNetwork? get networkNearPlayer {
    final here = _worldTileFor(player.position);
    final z = currentZLevel.value;
    PowerNetwork? best;
    var bestDistance = generatorRange + 1;
    for (final network in powerNetworks) {
      for (final key in network.members) {
        if (key.z != z) continue;
        final type = simulationWorld.buildingAt(key.x, key.y, z);
        if (type == null) continue;
        final reach = _gridNodes.contains(type) ? generatorRange : 1;
        final distance = _distanceToFootprint(here, (x: key.x, y: key.y), type);
        if (distance <= reach && distance < bestDistance) {
          bestDistance = distance;
          best = network;
        }
      }
    }
    return best;
  }

  /// Statusleiste: das Netz am Standort, dazu ein Hinweis auf Mangel in
  /// anderen Netzen.
  String get powerStatusLabel {
    final local = networkNearPlayer;
    final shortElsewhere = powerNetworks.where((n) => n != local && n.short && _hasProducerOrConsumer(n)).length;
    final warning = shortElsewhere == 0 ? '' : ' · $shortElsewhere ${shortElsewhere == 1 ? 'Netz' : 'Netze'} mit Mangel';
    if (local == null) {
      final count = powerNetworks.where(_hasProducerOrConsumer).length;
      return '$count ${count == 1 ? 'Netz' : 'Netze'}$warning';
    }
    return '${local.label}$warning';
  }

  /// Ob irgendein Netz zu wenig Strom hat.
  bool get anyNetworkShort => powerNetworks.any((n) => n.short);

  bool _hasProducerOrConsumer(PowerNetwork network) => network.members.any((key) {
    final type = simulationWorld.buildingAt(key.x, key.y, key.z);
    return type != null && type != BuildingType.cable;
  });

  /// „Netz: Strom 6/15 · Akku 80 %“ für das Netz eines Gebäudes.
  String networkSummary(({int x, int y}) anchor, {int? z}) {
    final network = networkAt(anchor, z: z);
    if (network == null) return 'Nicht am Stromnetz.';
    final battery = network.batteryCapacity <= 0
        ? ''
        : ' · Akku ${(network.batteryStored / network.batteryCapacity * 100).round()} %';
    final others = powerNetworks.length > 1 ? ' (eines von ${powerNetworks.length} Netzen)' : '';
    return 'Netz: Bedarf ${network.demand.round()}, Leistung ${network.supply.round()}$battery$others';
  }

  /// Die Kacheln einer Kabelstrecke von [from] nach [to]: erst waagerecht,
  /// dann senkrecht.
  List<({int x, int y})> cablePath(({int x, int y}) from, ({int x, int y}) to) {
    final path = <({int x, int y})>[];
    final stepX = to.x >= from.x ? 1 : -1;
    for (var x = from.x; x != to.x + stepX; x += stepX) {
      path.add((x: x, y: from.y));
    }
    final stepY = to.y >= from.y ? 1 : -1;
    for (var y = from.y + stepY; to.y != from.y && y != to.y + stepY; y += stepY) {
      path.add((x: to.x, y: y));
    }
    return path;
  }

  /// Vorschau der Kabelstrecke vom gesetzten Startpunkt zur Maus.
  List<({int x, int y})> get cablePreview {
    final start = cableStart;
    final end = hoveredTile.value;
    if (start == null || end == null || selectedBuildingType.value != BuildingType.cable) return const [];
    return cablePath(start, end);
  }

  /// Kabel legen (Werkzeug Bauen, Stromkabel): erster Klick setzt den
  /// Startpunkt, der zweite legt die Strecke. Kosten je neuer Kachel, aus
  /// Rucksack und Lagern in Reichweite des Spielers.
  bool layCableAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    if (nearWorldSeam(tile.x)) {
      feedbackMessage.value = VoidTraderGame.seamMessage;
      return false;
    }
    final start = cableStart;
    if (start == null) {
      if (!research.isBuildingUnlocked(BuildingType.cable)) return buildAt(worldPosition, BuildingType.cable);
      cableStart = tile;
      feedbackMessage.value = 'Kabel: Startpunkt gesetzt — jetzt auf den Endpunkt klicken (Esc bricht ab).';
      return false;
    }
    cableStart = null;
    final z = currentZLevel.value;
    final path = cablePath(start, tile);
    if (path.length > maxCableLength) {
      feedbackMessage.value = 'Zu lang: höchstens $maxCableLength Kacheln am Stück.';
      return false;
    }
    final fresh = <({int x, int y})>[];
    for (final step in path) {
      final existing = simulationWorld.buildingAt(step.x, step.y, z);
      if (existing == BuildingType.cable) continue;
      if (existing != null || !simulationWorld.tileAt(step.x, step.y, z).isWalkable) {
        feedbackMessage.value = 'Die Strecke ist bei (${step.x}, ${step.y}) blockiert.';
        return false;
      }
      fresh.add(step);
    }
    if (fresh.isEmpty) {
      feedbackMessage.value = 'Hier liegt schon Kabel.';
      return false;
    }
    final cost = {
      for (final entry in buildingDefinitionFor(BuildingType.cable).buildCost.entries) entry.key: entry.value * fresh.length,
    };
    final supply = supplyAtPlayer;
    if (!supply.hasAll(cost)) {
      feedbackMessage.value = 'Für ${fresh.length} Kabel fehlt: ${missingText(cost, supply)}.';
      return false;
    }
    supply.take(cost);
    for (final step in fresh) {
      simulationWorld.placeBuildingAt(step.x, step.y, z, BuildingType.cable);
      ownedBuildings.add((x: step.x, y: step.y, z: z));
    }
    builtBuildingTypes.add(BuildingType.cable);
    _rebuildPowerNetworks();
    feedbackMessage.value = '${fresh.length} Kabel verlegt.';
    return true;
  }
}
