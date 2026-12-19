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

  /// Gebäude, die eine Kolonie erst ab einer Stufe bauen darf (Index in
  /// [colonyStages]): Markt ab Siedlung, Werft ab Kolonie (Etappe 4).
  static const Map<BuildingType, int> buildingStage = {
    BuildingType.market: 1,
    BuildingType.shipyard: 2,
    BuildingType.reactor: 2,
    BuildingType.orbitalDepot: 2,
    BuildingType.fusionReactor: 3,
  };

  // --- Kolonie-Forschung (Etappe 5) -----------------------------------------

  /// So viele Siedler versorgt eine Heizung bzw. ein Luftfilter.
  static const int lifeSupportPerBuilding = 8;

  /// Wasser einer Wasseraufbereitung (Siedler).
  static const int purifierWater = 10;

  /// Nahrung einer Hydroponik je Tag.
  static const int hydroponicsFood = 5;

  /// So viele Siedler betreut eine Krankenstation.
  static const int infirmaryCapacity = 15;

  /// Preis der Kernkraft-Genehmigung der Allianz.
  static const int nuclearPermitPrice = 2000;

  // --- Wirtschaft (Etappe 6) -------------------------------------------------

  /// Was ein Planet gut kann (Konzept: Erz auf Gestein, Kristalle auf Eis,
  /// Kohle auf Vulkan, Nahrung in fruchtbaren Biomen; Wüste: Erz).
  static Resource specialtyFor(String? biome) => switch (biome) {
    'rocky' || 'desert' => Resource.ore,
    'ice' => Resource.crystal,
    'volcanic' => Resource.coal,
    _ => Resource.food,
  };

  /// So viele Einheiten setzt ein Siedler im Handel am Kolonie-Markt je Tag um.
  static const int traderUnitsPerDay = 8;

  /// Aufschlag auf den Ankaufspreis für die Spezialität des Planeten.
  static const double specialtyPremium = 1.25;

  /// Aufschlag der Händler auf Importe.
  static const double importMarkup = 1.25;

  /// So viel bleibt beim Export im Lager (je Ware).
  static const int exportReserve = 20;

  /// Importe füllen bis zum Bedarf von so vielen Tagen auf.
  static const int importDays = 3;

  /// Was der Kolonie-Markt für eine Ware zahlt bzw. verlangt (Credits je
  /// Einheit), `null`, wenn sie dort nicht gehandelt wird.
  static int? exportPrice(Resource resource, {required bool specialty}) {
    final base = baseTradeMarket.buys[resource];
    if (base == null) return null;
    return (base * (specialty ? specialtyPremium : 1)).round();
  }

  static int? importPrice(Resource resource) {
    final base = baseTradeMarket.sells[resource];
    return base == null ? null : (base * importMarkup).round();
  }

  /// Lieferquote der Allianz-Kolonie: alle so vielen Tage.
  static const int quotaIntervalDays = 7;

  /// Menge der Quote (Spezialität des Planeten) nach Siedlerzahl.
  static int quotaAmount(int population) => population < 10 ? 10 : population;

  /// Die Allianz zahlt diesen Anteil des Marktpreises.
  static const double quotaPriceFactor = 0.6;

  /// Strafe je fehlender Einheit (wird zur Schuld).
  static const int quotaPenaltyPerUnit = 10;

  /// Laderaum eines Kolonie-Transporters auf der Handelsroute.
  static const int freighterCapacity = 40;

  /// Fahrzeit einer Handelsroute: fester Anteil plus Hin- und Rückweg.
  static double tripSeconds(double distance) => 60 + 2 * distance / 300;

  /// Welche Lebenserhaltung ein Biom ab Stufe Siedlung braucht, oder `null`.
  static BuildingType? lifeSupportFor(String? biome) => switch (biome) {
    'ice' => BuildingType.heater,
    'volcanic' => BuildingType.airFilter,
    _ => null,
  };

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

// --- Bedürfnisse und Stufen (Etappe 3) ---------------------------------------

/// Was die Siedler einer Kolonie brauchen (Kay 19.12.2026, Konzept Kolonie:
/// Stufen mit neuen Bedürfnissen, harte Mangel-Kette).
enum ColonyNeed {
  /// 1 Nahrung je Siedler und Tag aus den Lagern der Kolonie.
  food,

  /// Wasserversorgung (Landekapsel, Brunnen) für alle Siedler.
  water,

  /// Strom: die Hütten hängen den größten Teil des Tages an einem
  /// versorgten Netz.
  power,

  /// Wohnraum (Hütten) für alle Siedler.
  housing,

  /// Ab Siedlung: Medizin je 10 Siedler und Tag.
  medicine,

  /// Ab Siedlung: Stein je 5 Siedler und Tag für Instandhaltung.
  buildingMaterial,

  /// Ab Kolonie: Bauteile je 10 Siedler und Tag als Ersatzteile.
  spareParts,

  /// Ab Kolonie: Luxusgüter je 20 Siedler (Stadt: je 10) und Tag.
  luxury,

  /// Ab Siedlung auf Eis- und Vulkanwelten: Heizung bzw. Luftfilter für
  /// alle Siedler (Etappe 5).
  lifeSupport,
}

String colonyNeedLabel(ColonyNeed need) => switch (need) {
  ColonyNeed.food => 'Nahrung',
  ColonyNeed.water => 'Wasser',
  ColonyNeed.power => 'Strom',
  ColonyNeed.housing => 'Wohnraum',
  ColonyNeed.medicine => 'Medizin',
  ColonyNeed.buildingMaterial => 'Baumaterial',
  ColonyNeed.spareParts => 'Ersatzteile',
  ColonyNeed.luxury => 'Luxusgüter',
  ColonyNeed.lifeSupport => 'Lebenserhaltung',
};

/// Ware, die ein Bedürfnis verbraucht, oder `null` (Versorgung).
Resource? colonyNeedResource(ColonyNeed need) => switch (need) {
  ColonyNeed.food => Resource.food,
  ColonyNeed.medicine => Resource.medicine,
  ColonyNeed.buildingMaterial => Resource.stone,
  ColonyNeed.spareParts => Resource.component,
  ColonyNeed.luxury => Resource.luxury,
  _ => null,
};

/// Eine Ausbaustufe der Kolonie.
class ColonyStage {
  final String name;

  /// Ab so vielen Siedlern ist die Stufe erreichbar.
  final int minPopulation;

  /// So viele Tage am Stück müssen alle Bedürfnisse der Vorstufe erfüllt
  /// sein.
  final int daysSatisfied;

  /// Bedürfnisse auf dieser Stufe.
  final List<ColonyNeed> needs;

  /// Was die Stufe freischaltet (Anzeige; umgesetzt in späteren Etappen).
  final String unlocks;

  const ColonyStage({required this.name, required this.minPopulation, required this.daysSatisfied, required this.needs, required this.unlocks});
}

/// Lager → Siedlung → Kolonie → Stadt. Die Grenzen sind so gewählt, dass
/// der Weg bis „Kolonie“ mehr als fünf Stunden dauert (Kay 19.12.2026);
/// ein Spieltag dauert 15 Minuten. Siedler lassen sich an Allianz-Stationen
/// schnell anwerben, deshalb tragen die Tage am Stück das Tempo: 7 + 14
/// Tage sind mindestens 21 Spieltage, gut fünfeinviertel Stunden.
const List<ColonyStage> colonyStages = [
  ColonyStage(
    name: 'Lager',
    minPopulation: 0,
    daysSatisfied: 0,
    needs: [ColonyNeed.food, ColonyNeed.water, ColonyNeed.power, ColonyNeed.housing],
    unlocks: 'Grundgebäude',
  ),
  ColonyStage(
    name: 'Siedlung',
    minPopulation: 11,
    daysSatisfied: 7,
    needs: [
      ColonyNeed.food,
      ColonyNeed.water,
      ColonyNeed.power,
      ColonyNeed.housing,
      ColonyNeed.lifeSupport,
      ColonyNeed.medicine,
      ColonyNeed.buildingMaterial,
    ],
    unlocks: 'Markt, Labor, eigene Händler',
  ),
  ColonyStage(
    name: 'Kolonie',
    minPopulation: 51,
    daysSatisfied: 14,
    needs: [
      ColonyNeed.food,
      ColonyNeed.water,
      ColonyNeed.power,
      ColonyNeed.housing,
      ColonyNeed.lifeSupport,
      ColonyNeed.medicine,
      ColonyNeed.buildingMaterial,
      ColonyNeed.spareParts,
      ColonyNeed.luxury,
    ],
    unlocks: 'Werft, Orbitaldepot, Kernkraft',
  ),
  ColonyStage(
    name: 'Stadt',
    minPopulation: 200,
    daysSatisfied: 10,
    needs: [
      ColonyNeed.food,
      ColonyNeed.water,
      ColonyNeed.power,
      ColonyNeed.housing,
      ColonyNeed.lifeSupport,
      ColonyNeed.medicine,
      ColonyNeed.buildingMaterial,
      ColonyNeed.spareParts,
      ColonyNeed.luxury,
    ],
    unlocks: 'Fusionskraft, Station im Orbit, Tor-Anbindung',
  ),
];

/// Tagesbedarf einer Ware für [population] Siedler auf Stufe [stage].
int colonyDailyDemand(ColonyNeed need, int population, int stage) => switch (need) {
  ColonyNeed.food => population,
  ColonyNeed.medicine => (population / 10).ceil(),
  ColonyNeed.buildingMaterial => (population / 5).ceil(),
  ColonyNeed.spareParts => (population / 10).ceil(),
  ColonyNeed.luxury => (population / (stage >= 3 ? 10 : 20)).ceil(),
  _ => 0,
};

/// Balancing der Mangel-Kette (Kay 19.12.2026: hart, mit Funkmeldung und
/// Frist). Alle Werte sind Vorschläge.
abstract final class ColonyHardship {
  /// Spieltage ab der ersten Funkmeldung, bis Unruhen beginnen.
  static const int graceDays = 3;

  /// Tage mit Unruhen (Streik), nach denen die Kolonie verloren ist.
  static const int unrestDaysToLoss = 4;

  /// Zufriedenheit: + je Tag ohne Mangel, − je fehlendem Bedürfnis.
  static const double satisfactionGain = 8;
  static const double satisfactionLossPerNeed = 12;

  /// Unter dieser Zufriedenheit wandern Siedler ab (5 %, mindestens 1).
  static const double migrationBelow = 40;

  /// Unter dieser Zufriedenheit sinkt die Arbeitsleistung anteilig.
  static const double fullWorkFrom = 50;

  /// Ab dieser Zufriedenheit wächst die Kolonie (1 Siedler je 2 Tage).
  static const double growthFrom = 80;

  /// Anteil, der bei fehlender Medizin oder fehlendem Wasser erkrankt.
  static const double sicknessRate = 0.1;

  /// Wasser aus der Landekapsel (Recycler).
  static const int capsuleWater = 4;

  /// Wasser je Brunnen nach Biom (Eis: gefroren, Vulkan: belastet, Wüste:
  /// tiefes Grundwasser); doppelt, wenn Wasser höchstens 3 Felder entfernt.
  static int wellWater(String? biome) => switch (biome) {
    'ice' || 'volcanic' => 3,
    'desert' || 'rocky' => 4,
    _ => 6,
  };

  /// Anteil des Tages, den die Hütten Strom haben müssen.
  static const double powerShare = 0.75;
}

// --- Verlust (Etappe 7) --------------------------------------------------------

/// Was mit einer verlorenen Kolonie geschieht (Kay 19.12.2026: je nachdem,
/// ob Fraktionen oder Piraten in der Gegend sind und wie attraktiv die
/// Siedlung ist — Ruine oder Übernahme). Alle Werte sind Vorschläge.
abstract final class ColonyLoss {
  /// Ab diesem Wert (Bedrohung × Attraktivität) wird übernommen statt
  /// aufgegeben.
  static const double takeoverThreshold = 4;

  /// Attraktivität: Stufe, Gebäude und Lagerbestand.
  static double attractiveness({required int stage, required int buildings, required int stored}) =>
      stage * 2 + buildings / 5 + stored / 100;

  /// Was in den Lagern einer Ruine übrig bleibt.
  static const double ruinKeepShare = 0.4;

  /// Anteil der Gebäude, die beim Verfall einstürzen.
  static const double ruinCollapseShare = 0.3;

  /// Rückkauf einer übernommenen Kolonie.
  static int ransom({required int buildings, required int stage}) => 500 + 40 * buildings + 400 * stage;

  /// Wer übernimmt: Fraktionen in freien Systemen, Piraten im unerkundeten
  /// Raum.
  static const List<String> factions = ['Freie Händlergilde', 'Bund von Dunmore', 'Kesselsyndikat'];
  static const List<String> pirates = ['Rostbande', 'Leere Klinge', 'Schwarzmond-Piraten'];
}

// --- Ausbau und Hauptfiguren (Etappe 8) ----------------------------------------

/// Hauptfiguren einer Kolonie (Kay 19.12.2026: wenige benannte Figuren
/// neben der Bevölkerung als Zahl). Die Verwaltung kommt mit den ersten
/// Siedlern, die anderen mit den Stufen.
enum ColonyFigureRole {
  admin('Verwaltung', 0, 5, 2),
  medic('Medizin', 1, 7, 2),
  engineer('Technik', 2, -2, 3);

  const ColonyFigureRole(this.label, this.fromStage, this.dx, this.dy);
  final String label;

  /// Ab dieser Stufe ist die Figur da.
  final int fromStage;

  /// Standort relativ zur linken oberen Kachel des Landepads.
  final int dx;
  final int dy;
}

/// Ein Wunsch einer Hauptfigur (Harvest-Moon-Schicht, Konzept Kolonie).
class ColonyWish {
  final Resource resource;
  final int amount;
  final String text;

  const ColonyWish(this.resource, this.amount, this.text);
}

/// Wünsche je Figur; jeden Tag ist einer davon dran.
const Map<ColonyFigureRole, List<ColonyWish>> colonyWishes = {
  ColonyFigureRole.admin: [
    ColonyWish(Resource.luxury, 2, 'Ein bisschen Luxus täte allen gut — hast du zwei Luxusgüter?'),
    ColonyWish(Resource.wood, 10, 'Für neue Möbel bräuchte ich zehn Holz.'),
    ColonyWish(Resource.food, 8, 'Ein Fest zur Feier des Tages? Acht Nahrung würden reichen.'),
  ],
  ColonyFigureRole.medic: [
    ColonyWish(Resource.medicine, 3, 'Die Krankenstation braucht Nachschub: drei Medizin.'),
    ColonyWish(Resource.food, 6, 'Gesunde Ernährung hilft am besten — sechs Nahrung für die Kranken?'),
    ColonyWish(Resource.crystal, 1, 'Für die Geräte bräuchte ich einen Kristall.'),
  ],
  ColonyFigureRole.engineer: [
    ColonyWish(Resource.component, 4, 'Die Maschinen klappern. Vier Bauteile für die Wartung?'),
    ColonyWish(Resource.circuit, 2, 'Zwei Schaltkreise, und die Steuerung läuft wieder rund.'),
    ColonyWish(Resource.ingot, 5, 'Fünf Metallbarren für Ersatzteile, bitte.'),
  ],
};

/// Belohnung eines erfüllten Wunsches.
abstract final class ColonyWishReward {
  static const double satisfaction = 6;
  static const int credits = 40;
}

/// Ausbauziele einer Stadt (Konzept: eigene Station und Tor-Anbindung als
/// Ziele) mit ihrem Vorteil.
enum CityGoal {
  station('Eigene Station im System', 'Handel 50 % mehr Umsatz'),
  gate('Sternentor-Anbindung des Systems', 'Kolonie-Transporter laden doppelt'),
  fusion('Fusionskraftwerk', 'Strom für eine Großstadt');

  const CityGoal(this.label, this.bonus);
  final String label;
  final String bonus;
}

// --- Ruinen (Etappe 9) ---------------------------------------------------------

/// Alte, generierte Ruinen und Ruinen anderer Spieler. Alle Werte sind
/// Vorschläge.
abstract final class AncientRuins {
  /// Anteil der Planeten und Monde in freien und unerkundeten Systemen mit
  /// einer alten Ruine (in Prozent).
  static const int chancePercent = 30;

  /// Lage der Ruine relativ zum Landeplatz (linke obere Kachel).
  static const ({int x, int y}) anchor = (x: 12, y: 8);

  /// Was beim Erforschen gefunden wird (dazu ein Fragment).
  static const Map<Resource, int> loot = {Resource.sample: 4, Resource.crystal: 3, Resource.component: 4};

  /// Anteil des Lagerbestands einer fremden Ruine, der sich plündern lässt.
  static const double plunderShare = 0.5;
}
