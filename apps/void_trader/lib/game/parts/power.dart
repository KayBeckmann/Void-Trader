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

/// Stromnetz (Feedback 28.11.2026: „Leistung und Verbrauch“, „Generatoren
/// brauchen Brennstoffe“, PV, Wind, Wasser, Akkus). Alle Kraftwerke speisen
/// ein gemeinsames Netz; ein Verbraucher ist angeschlossen, wenn ein
/// Kraftwerk oder Akku höchstens [generatorRange] Kacheln entfernt steht —
/// oder er unter einem Förderaufzug in Reichweite des Schachts liegt.
extension VoidTraderPower on VoidTraderGame {
  static const Set<BuildingType> _gridNodes = {
    BuildingType.generator,
    BuildingType.solarPanel,
    BuildingType.windTurbine,
    BuildingType.waterWheel,
    BuildingType.battery,
  };

  /// Sekunden zwischen zwei Netzberechnungen.
  static const double tickSeconds = 0.5;

  /// Einheiten, die ein voll versorgter Förderaufzug pro Sekunde hebt.
  static const double elevatorUnitsPerSecond = 2;

  /// Gesamtladung und -kapazität aller Akkus.
  double get batteryStored => batteries.values.fold(0.0, (sum, charge) => sum + charge);
  double get batteryCapacityTotal => batteries.length * batteryCapacity;

  /// Wie gut ein Gebäude gerade versorgt ist: 0 = kein Strom, 1 = voll.
  double powerFactor(({int x, int y}) anchor, {int? z, BuildingType? type}) {
    final level = z ?? currentZLevel.value;
    final footprintType = type ?? simulationWorld.buildingAt(anchor.x, anchor.y, level);
    if (footprintType == null || !_isConnected(anchor, footprintType, level)) return 0;
    final balance = powerBalance;
    if (balance.supply <= 0 && batteryStored <= 0) return 0;
    return balance.satisfaction;
  }

  /// Ob ein Gebäude Strom hat (irgendetwas davon).
  bool isPowered(({int x, int y}) anchor, {int? z, BuildingType? type}) => powerFactor(anchor, z: z, type: type) > 0;

  /// Ob ein Gebäude ans Netz angeschlossen ist (unabhängig davon, ob gerade
  /// genug Strom fließt).
  bool _isConnected(({int x, int y}) anchor, BuildingType type, int z) {
    for (final building in simulationWorld.buildingsOn(z)) {
      if (!_gridNodes.contains(building.type)) continue;
      if (_footprintGap((x: building.x, y: building.y), building.type, anchor, type) <= generatorRange) return true;
    }
    // Unter Tage: Strom kommt über den Schacht eines Förderaufzugs.
    for (final entry in elevators.entries) {
      final elevatorZ = entry.key.z;
      if (z >= elevatorZ || !VoidTraderGame._caveShaftLevels.contains(z)) continue;
      if (_distanceToFootprint(entry.value, anchor, type) > storageRange) continue;
      if (_isConnectedOnLevel((x: entry.key.x, y: entry.key.y), BuildingType.elevator, elevatorZ)) return true;
    }
    return false;
  }

  bool _isConnectedOnLevel(({int x, int y}) anchor, BuildingType type, int z) {
    for (final building in simulationWorld.buildingsOn(z)) {
      if (!_gridNodes.contains(building.type)) continue;
      if (_footprintGap((x: building.x, y: building.y), building.type, anchor, type) <= generatorRange) return true;
    }
    return false;
  }

  /// Was ein Kraftwerk ohne Brennstoff gerade liefert: Sonne nur bei Tag
  /// und an der Oberfläche, Wind je nach Wetter, Wasser nur am Wasser.
  double renewableOutput(BuildingType type, ({int x, int y}) anchor, int z) {
    final base = powerOutput[type] ?? 0;
    switch (type) {
      case BuildingType.solarPanel:
        return z >= vt_world.ZLevel.surface && dayNightCycle.isDay ? base : 0;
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
    final base = powerDemand[type];
    if (base == null) return 0;
    switch (type) {
      case BuildingType.smelter:
      case BuildingType.refinery:
        final job = productionJobs[anchor];
        return job != null && !job.awaitingPickup ? base : 0;
      case BuildingType.terminal:
        return research.labLevel >= 2 ? base : 0;
      case BuildingType.droneHub:
        return base + dronesOf((x: anchor.x, y: anchor.y, z: z)).length * powerPerDrone;
      default:
        return base;
    }
  }

  /// Ein Netzschritt: Bedarf zählen, Sonne/Wind/Wasser, Generatoren nach
  /// Bedarf anwerfen (Brennstoff aus Lagern in Reichweite), Akkus laden oder
  /// leeren, dann Förderaufzüge heben lassen.
  void _tickPower(double dt) {
    var demand = 0.0;
    var renewable = 0.0;
    final generatorAnchors = <({int x, int y, int z})>[];
    for (final z in vt_world.ZLevel.all) {
      for (final building in simulationWorld.buildingsOn(z)) {
        final anchor = (x: building.x, y: building.y);
        if (building.type == BuildingType.generator) {
          generatorAnchors.add((x: building.x, y: building.y, z: z));
          continue;
        }
        renewable += renewableOutput(building.type, anchor, z);
        if (powerDemand.containsKey(building.type) && _isConnected(anchor, building.type, z)) {
          demand += _demandOf(building.type, anchor, z);
        }
      }
    }

    // Generatoren mit Brennstoff stellen ihre volle Leistung bereit, verbrennen
    // aber nur anteilig, so viel wie Sonne, Wind und Wasser nicht decken —
    // solange Akkus Platz haben, laufen sie voll.
    final batteryRoom = batteryCapacityTotal - batteryStored;
    final ready = <({({int x, int y, int z}) key, GeneratorState state})>[];
    for (final key in generatorAnchors) {
      final state = generators.putIfAbsent(key, GeneratorState.new);
      if (state.fuelSeconds > 0 || _hasFuelNear(key, state)) ready.add((key: key, state: state));
    }
    final generatorCapacity = ready.length * powerOutput[BuildingType.generator]!;
    final load = generatorCapacity <= 0
        ? 0.0
        : batteryRoom > 0
        ? 1.0
        : ((demand - renewable) / generatorCapacity).clamp(0.0, 1.0);
    if (load > 0) {
      for (final generator in ready) {
        if (generator.state.fuelSeconds <= 0 && !_refuel(generator.key, generator.state)) continue;
        generator.state.fuelSeconds -= dt * load;
      }
    }
    final supply = renewable + generatorCapacity;

    powerBalance = PowerBalance.compute(
      supply: supply,
      demand: demand,
      batteryStored: batteryStored,
      batteryRoom: batteryRoom,
      dt: dt,
    );
    _applyBatteryDelta(powerBalance.batteryDelta);
    _tickElevators(dt);
  }

  /// Ob in einem Lager in Reichweite erlaubter Brennstoff liegt.
  bool _hasFuelNear(({int x, int y, int z}) key, GeneratorState state) {
    final supply = supplyAt((x: key.x, y: key.y), BuildingType.generator, withBackpack: false, z: key.z);
    return [if (state.burnFuel) Resource.fuel, Resource.coal, Resource.wood].any((fuel) => supply.count(fuel) > 0);
  }

  /// Legt die beste erlaubte Einheit Brennstoff aus einem Lager in Reichweite
  /// nach: Treibstoff (falls erlaubt), dann Kohle, dann Holz.
  bool _refuel(({int x, int y, int z}) key, GeneratorState state) {
    final supply = supplyAt((x: key.x, y: key.y), BuildingType.generator, withBackpack: false, z: key.z);
    for (final fuel in [if (state.burnFuel) Resource.fuel, Resource.coal, Resource.wood]) {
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
    for (final fuel in [if (state.burnFuel) Resource.fuel, Resource.coal, Resource.wood]) {
      if (!inventory.has(fuel, 1)) continue;
      inventory.remove(fuel, 1);
      state
        ..fuelSeconds += fuelBurnSeconds[fuel]!
        ..burning = fuel;
      feedbackMessage.value = '1 ${VoidTraderGame.resourceLabel(fuel)} nachgelegt (+${fuelBurnSeconds[fuel]!.round()} s).';
      return true;
    }
    feedbackMessage.value = 'Kein Brennstoff dabei — Holz, Kohle${state.burnFuel ? ' oder Treibstoff' : ''}.';
    return false;
  }

  void _applyBatteryDelta(double delta) {
    if (delta == 0 || batteries.isEmpty) return;
    var left = delta;
    for (final key in batteries.keys.toList()) {
      final charge = batteries[key]!;
      final next = (charge + left).clamp(0.0, batteryCapacity);
      left -= next - charge;
      batteries[key] = next;
      if (left.abs() < 1e-9) break;
    }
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

  /// Ob es irgendein Kraftwerk oder einen Akku gibt.
  bool get hasPowerGrid =>
      generators.isNotEmpty ||
      batteries.isNotEmpty ||
      vt_world.ZLevel.all.any((z) => simulationWorld.buildingsOn(z).any((b) => _gridNodes.contains(b.type)));

  /// „6/10 · 80 %“ — Bedarf, Leistung, Akkustand — für die Statusleiste.
  String get powerShortLabel {
    final balance = powerBalance;
    final battery = batteries.isEmpty ? '' : ' · ${(batteryStored / batteryCapacityTotal * 100).round()} %';
    return '${balance.demand.round()}/${balance.supply.round()}$battery';
  }

  /// „Strom 14/20“ als kurzer Text fürs HUD.
  String get powerSummary {
    final balance = powerBalance;
    final battery = batteries.isEmpty ? '' : ' · Akku ${(batteryStored / batteryCapacityTotal * 100).round()} %';
    return 'Strom ${balance.demand.round()}/${balance.supply.round()}$battery';
  }
}
