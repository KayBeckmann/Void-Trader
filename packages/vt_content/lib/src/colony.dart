import 'package:vt_core/vt_core.dart';

import 'building.dart';
import 'station_profile.dart';

/// Balancing der eigenen Kolonie (Roadmap Kolonie 19.12.2026, Etappe 1).
/// Alle Werte sind Vorschläge, die Kay beim Spielen prüft.
abstract final class ColonyBalance {
  /// Preis eines Kolonie-Kits an einer Allianz-Werft.
  static const int kitPrice = 1500;

  /// Pacht der Allianz-Kolonie je Spieltag ab der Gründung (Abgabe).
  static const int allianceLeasePerDay = 25;

  /// Bauauflage der Allianz-Kolonie: gebaut wird nur in diesem Umkreis
  /// (Chebyshev-Abstand in Kacheln) um das Landepad.
  static const int allianceBuildRadius = 80;

  /// Was das Kit beim Gründen ins Hauptlager legt.
  static const Map<Resource, int> starterSupplies = {
    Resource.stone: 30,
    Resource.wood: 20,
    Resource.ingot: 6,
    Resource.component: 6,
    Resource.circuit: 2,
    Resource.coal: 12,
    Resource.food: 15,
  };

  /// Grundmodule des Kits relativ zur linken oberen Kachel des Landepads
  /// (das Landepad selbst ist die Landekapsel). Der Platz um den Landeplatz
  /// ist auf jeder Planetenwelt freie Wiese (Startzone der Generierung).
  static const List<({BuildingType type, int dx, int dy})> modules = [
    (type: BuildingType.hut, dx: 5, dy: 0),
    (type: BuildingType.generator, dx: 5, dy: 4),
    (type: BuildingType.storage, dx: -3, dy: 1),
    (type: BuildingType.terminal, dx: -4, dy: 4),
  ];

  /// Ob eine Station dieser Rolle Kolonie-Kits verkauft (Allianz-Werften;
  /// ob die Station im Allianz-Raum liegt, prüft die Spielschicht).
  static bool sellsKit(StationRole? role) => role == StationRole.shipyard;
}
