import 'package:vt_core/vt_core.dart';

import 'building.dart';

/// Stromnetz (Feedback 28.11.2026: „Leistung und Verbrauch“): Kraftwerke
/// liefern Leistung, Verbraucher brauchen sie. Reicht die Leistung nicht,
/// arbeiten die Verbraucher anteilig langsamer; Akkus puffern Überschuss.

/// Grundleistung je Kraftwerk. Solarzellen liefern nur bei Tag, Windräder
/// schwanken mit dem Wetter, Generatoren brauchen Brennstoff.
const Map<BuildingType, double> powerOutput = {
  BuildingType.generator: 10,
  // Kolonie Etappe 5: Kernkraft aus Kristall.
  BuildingType.reactor: 40,
  // Kolonie Etappe 8: Fusion aus Gas.
  BuildingType.fusionReactor: 120,
  BuildingType.solarPanel: 3,
  BuildingType.windTurbine: 3,
  BuildingType.waterWheel: 6,
};

/// Bedarf je Verbraucher, solange er arbeitet (Öfen nur mit Auftrag, das
/// Labor erst ab Stufe 2, der Drohnenhub zusätzlich je Drohne).
const Map<BuildingType, double> powerDemand = {
  BuildingType.smelter: 3,
  BuildingType.refinery: 3,
  BuildingType.shipyard: 2,
  BuildingType.heater: 2,
  BuildingType.airFilter: 1,
  BuildingType.waterPurifier: 2,
  BuildingType.hydroponics: 2,
  BuildingType.infirmary: 1,
  BuildingType.droneHub: 2,
  BuildingType.terminal: 3,
  BuildingType.elevator: 3,
};

/// Zusätzlicher Bedarf je Drohne am Hub.
const double powerPerDrone = 1;

/// Speicher eines Akkus in Leistung × Sekunden (ein voller Akku trägt einen
/// Verbrauch von 10 gut zwei Spielminuten).
const double batteryCapacity = 1500;

/// Wie lange eine Einheit Brennstoff einen Generator betreibt, in Sekunden —
/// Holz ist der schlechteste, Treibstoff der beste Brennstoff.
const Map<Resource, double> fuelBurnSeconds = {
  Resource.wood: 20,
  Resource.coal: 60,
  Resource.fuel: 120,
  // Brennstab des Kernkraftwerks (Kolonie Etappe 5).
  Resource.crystal: 600,
  // Brennstoff des Fusionskraftwerks (Kolonie Etappe 8).
  Resource.gas: 900,
};

/// Brennstoffe je Kraftwerk mit Brennstoff, bester zuerst; Treibstoff nur,
/// wenn ein Generator ihn verbrennen darf.
List<Resource> fuelsFor(BuildingType type, {bool burnFuel = false}) => switch (type) {
  BuildingType.reactor => const [Resource.crystal],
  BuildingType.fusionReactor => const [Resource.gas],
  _ => [if (burnFuel) Resource.fuel, Resource.coal, Resource.wood],
};

/// Kraftwerke, die Brennstoff aus Lagern in Reichweite verbrennen.
const Set<BuildingType> fueledPlants = {BuildingType.generator, BuildingType.reactor, BuildingType.fusionReactor};

/// Ergebnis einer Netzberechnung.
class PowerBalance {
  /// Leistung, die die Kraftwerke gerade liefern.
  final double supply;

  /// Bedarf aller verbundenen Verbraucher.
  final double demand;

  /// Anteil des Bedarfs, der gedeckt ist (0 bis 1; 1 ohne Bedarf).
  final double satisfaction;

  /// Änderung der Akkuladung in diesem Schritt (positiv = laden).
  final double batteryDelta;

  const PowerBalance({
    required this.supply,
    required this.demand,
    required this.satisfaction,
    required this.batteryDelta,
  });

  /// Rechnet einen Netzschritt über [dt] Sekunden: Überschuss lädt die
  /// Akkus bis [batteryRoom], ein Defizit wird aus [batteryStored]
  /// gedeckt, soweit es reicht.
  factory PowerBalance.compute({
    required double supply,
    required double demand,
    required double batteryStored,
    required double batteryRoom,
    required double dt,
  }) {
    if (dt <= 0) {
      return PowerBalance(supply: supply, demand: demand, satisfaction: demand <= 0 || supply >= demand ? 1 : supply / demand, batteryDelta: 0);
    }
    if (supply >= demand) {
      final charge = ((supply - demand) * dt).clamp(0.0, batteryRoom);
      return PowerBalance(supply: supply, demand: demand, satisfaction: 1, batteryDelta: charge);
    }
    final missing = (demand - supply) * dt;
    final fromBattery = missing.clamp(0.0, batteryStored);
    final delivered = supply * dt + fromBattery;
    return PowerBalance(
      supply: supply,
      demand: demand,
      satisfaction: (delivered / (demand * dt)).clamp(0.0, 1.0),
      batteryDelta: -fromBattery,
    );
  }
}
