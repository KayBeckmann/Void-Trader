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

  // --- Siedler (Etappe 2) ---------------------------------------------------

  /// Handgeld je angeworbenem Siedler.
  static const int recruitPrice = 80;

  /// Wohnraum einer Hütte (Wohnmodul) in Siedlern.
  static const int hutHousing = 4;

  /// So viele Felder bestellt ein Siedler der Agrar.
  static const int fieldsPerFarmer = 6;

  /// Was ein Siedler im Bergbau je Tag ins Hauptlager bringt (dazu eine
  /// Einheit des Zweitrohstoffs der Welt jeden zweiten Tag).
  static const Map<Resource, int> minerDaily = {Resource.stone: 2, Resource.ore: 1};

  /// Bergbau-Arbeitsplätze je Lager.
  static const int minersPerStorage = 3;

  /// Forschungspunkte je Siedler der Forschung und Tag (mit Terminal).
  static const int scientistPointsPerDay = 1;

  /// Forschungs-Arbeitsplätze je Terminal.
  static const int scientistsPerTerminal = 4;

  /// Credits je Siedler im Handel und Tag (bis zum Kolonie-Markt).
  static const int traderCreditsPerDay = 6;

  /// Handels-Arbeitsplätze je Landepad.
  static const int tradersPerPad = 2;

  /// Eine besetzte Station (Ofen, Raffinerie, Kohlenmeiler, Werft) arbeitet
  /// um diesen Anteil schneller.
  static const double engineerBoost = 0.5;

  /// Stationen, an denen Siedler der Technik arbeiten.
  static const Set<BuildingType> engineerStations = {
    BuildingType.smelter,
    BuildingType.refinery,
    BuildingType.charcoalKiln,
    BuildingType.shipyard,
  };

  /// Wer an einer Allianz-Station dieser Rolle heute anheuert: der Beruf
  /// der Station häufiger, die übrigen vereinzelt. [roll] ist ein fester
  /// Zufallswert je Station und Tag.
  static Map<SettlerRole, int> recruitPool(StationRole? role, int roll) {
    final main = switch (role) {
      StationRole.agri => SettlerRole.farmer,
      StationRole.mining => SettlerRole.miner,
      StationRole.shipyard || StationRole.military => SettlerRole.engineer,
      StationRole.research => SettlerRole.scientist,
      _ => SettlerRole.trader,
    };
    return {
      for (final (i, r) in SettlerRole.values.indexed)
        r: r == main ? 3 + roll % 3 : (roll >> (i + 2)) % 2 + (r == SettlerRole.farmer || r == SettlerRole.miner ? 1 : 0),
    };
  }
}

/// Berufe der Siedler (Kay 19.12.2026: Bevölkerung als Zahl je Beruf).
enum SettlerRole {
  /// Bestellt Felder in der Kolonie.
  farmer,

  /// Fördert Stein und Erz ins Hauptlager.
  miner,

  /// Besetzt Öfen, Raffinerie, Kohlenmeiler und Werft.
  engineer,

  /// Forscht am Terminal der Kolonie.
  scientist,

  /// Handelt mit Durchreisenden (bis zum Kolonie-Markt: Credits).
  trader,
}

String settlerRoleLabel(SettlerRole role) => switch (role) {
  SettlerRole.farmer => 'Agrar',
  SettlerRole.miner => 'Bergbau',
  SettlerRole.engineer => 'Technik',
  SettlerRole.scientist => 'Forschung',
  SettlerRole.trader => 'Handel',
};

/// Was ein Kolonie-Auftrag verlangt.
enum ColonyTaskKind {
  /// So viele Gebäude einer Art in der Kolonie.
  build,

  /// So viele Ackerfelder in der Kolonie.
  fields,

  /// Ware abgeben (Rucksack und Lager in der Kolonie).
  deliver,

  /// So viele Siedler in der Kolonie.
  population,
}

/// Auftrag der Verwaltung einer Kolonie (Etappe 2, Harvest-Moon-Schicht).
class ColonyTask {
  final String id;
  final String title;
  final String request;
  final String thanks;
  final ColonyTaskKind kind;
  final BuildingType? building;
  final Resource? resource;
  final int amount;
  final int rewardCredits;
  final int rewardPoints;

  const ColonyTask({
    required this.id,
    required this.title,
    required this.request,
    required this.thanks,
    required this.kind,
    this.building,
    this.resource,
    required this.amount,
    this.rewardCredits = 0,
    this.rewardPoints = 0,
  });
}

/// Die ersten Aufträge der Verwaltung, der Reihe nach.
const List<ColonyTask> colonyTasks = [
  ColonyTask(
    id: 'housing',
    title: 'Mehr Wohnraum',
    request: 'Das Wohnmodul ist voll, sobald die ersten vier da sind. Bau eine zweite Hütte, dann können mehr Leute nachkommen.',
    thanks: 'Danke! Jetzt haben acht Leute ein Dach über dem Kopf.',
    kind: ColonyTaskKind.build,
    building: BuildingType.hut,
    amount: 2,
    rewardCredits: 150,
  ),
  ColonyTask(
    id: 'fields',
    title: 'Felder anlegen',
    request: 'Wer in der Agrar arbeitet, braucht Äcker. Leg mindestens sechs Felder an — umgraben mit N.',
    thanks: 'Die Felder sind bestellt. Jetzt kann die Agrar loslegen.',
    kind: ColonyTaskKind.fields,
    amount: 6,
    rewardPoints: 2,
  ),
  ColonyTask(
    id: 'food',
    title: 'Vorräte',
    request: 'Bis die erste Ernte reif ist, brauchen wir etwas zu essen. Bring 20 Nahrung ins Hauptlager oder gib sie mir direkt.',
    thanks: 'Damit kommen wir über die ersten Tage.',
    kind: ColonyTaskKind.deliver,
    resource: Resource.food,
    amount: 20,
    rewardCredits: 120,
    rewardPoints: 1,
  ),
  ColonyTask(
    id: 'settlers',
    title: 'Eine echte Siedlung',
    request: 'Mit zehn Leuten wird das hier eine richtige Gemeinschaft. Wirb weitere Siedler an den Allianz-Stationen an.',
    thanks: 'Zehn Leute! Jetzt sind wir eine Siedlung — fast.',
    kind: ColonyTaskKind.population,
    amount: 10,
    rewardCredits: 300,
    rewardPoints: 2,
  ),
];

/// Namen der Verwaltung je Kolonie (fest je Körper).
const List<String> colonyAdminNames = ['Ilka Brandt', 'Ravi Okafor', 'Saskia Lind', 'Tomas Weyer', 'Noor Haddad', 'Jelle Vos', 'Mina Sato', 'Pavel Kurz'];
