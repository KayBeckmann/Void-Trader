import 'package:vt_core/vt_core.dart';

/// Slot-Typen eines Schiffsrumpfs (Weltraum-Roadmap 29.11.2026, Kays
/// Entscheidung „Rumpf mit Slot-Typen“).
enum SlotType {
  /// Energiekern — liefert die Leistung für alle anderen Module.
  core,

  /// Antrieb — Geschwindigkeit, Beschleunigung, Wendigkeit.
  engine,

  /// Waffen: Laser, Railgun, Raketenwerfer.
  weapon,

  /// Werkzeuge: Bergbau-Laser, Gas-Sammler.
  tool,

  /// Verteidigung: Energieschild, Panzerung.
  defense,

  /// Frachtraum.
  cargo,

  /// Radar mit Reichweite und Detailgrad.
  sensor,

  /// Drohnenbucht.
  drone,
}

/// Größe von Slot und Modul. Ein Modul passt in einen Slot gleicher oder
/// größerer Größe.
enum ModuleSize { s, m, l }

/// Was ein Modul tut — bestimmt, welche Werte von [ShipModule] gelten.
enum ModuleKind {
  energyCore,
  engine,
  cargoHold,
  radar,
  miningLaser,
  gasCollector,
  shield,
  armor,
  laser,
  railgun,
  missileLauncher,
  droneBay,

  /// Sprungantrieb: springt ohne Tor in ein nahes System (Roadmap Galaxie,
  /// Etappe 4).
  jumpDrive,

  /// Passagiermodul im Frachtslot: Kojen für Siedler (Roadmap Kolonie
  /// 19.12.2026, Etappe 2).
  passengerCabin,
}

/// Ein Schiffsmodul. Nur die Werte, die zu [kind] passen, sind gesetzt;
/// alle anderen bleiben 0.
class ShipModule {
  final String id;
  final String name;
  final ModuleKind kind;
  final ModuleSize size;

  /// Stufe (Mk I, Mk II, Mk III).
  final int tier;

  /// Leistung: positiv liefert (Energiekern), negativ verbraucht.
  final int power;

  /// Kaufpreis am Ausrüster; Verkauf bringt die Hälfte.
  final int price;

  /// Herstellung in der Werft im Dorf (leer: nicht herstellbar).
  final Map<Resource, int> buildCost;

  /// Wo es das Modul zu kaufen gibt (Stations-IDs); leer: nur als Fund.
  final Set<String> soldAt;

  // Antrieb
  final double maxSpeed;
  final double acceleration;
  final double turnRate;

  // Frachtraum
  final int cargo;

  // Passagiermodul: Kojen für Siedler.
  final int berths;

  // Radar
  final double radarRange;

  /// 1 = Punkte, 2 = Art (Erz/Kristall, Wracks), 3 = Inhalt (Mengen, Anomalien).
  final int radarDetail;

  // Werkzeuge: Sekunden je abgebauter/gesammelter Einheit und Reichweite.
  final double toolInterval;
  final double toolRange;

  // Verteidigung
  final double shield;
  final double shieldRegen;
  final double armor;

  // Waffen
  final double damage;
  final double weaponRange;
  final double cooldown;
  final double projectileSpeed;

  // Drohnen
  final int drones;

  // Sprungantrieb: Reichweite auf der Galaxiekarte, Ladezeit (s),
  // Treibstoff je Sprung.
  final double jumpRange;
  final double jumpCharge;
  final int jumpFuel;

  /// Geringste Hyperraum-Dichte, aus der der Antrieb noch springt
  /// (Hyperraum, Kays Entscheidung 20.12.2026).
  final double hyperThreshold;

  const ShipModule({
    required this.id,
    required this.name,
    required this.kind,
    required this.size,
    this.tier = 1,
    this.power = 0,
    this.price = 0,
    this.buildCost = const {},
    this.soldAt = const {},
    this.maxSpeed = 0,
    this.acceleration = 0,
    this.turnRate = 0,
    this.cargo = 0,
    this.berths = 0,
    this.radarRange = 0,
    this.radarDetail = 0,
    this.toolInterval = 0,
    this.toolRange = 0,
    this.shield = 0,
    this.shieldRegen = 0,
    this.armor = 0,
    this.damage = 0,
    this.weaponRange = 0,
    this.cooldown = 0,
    this.projectileSpeed = 0,
    this.drones = 0,
    this.jumpRange = 0,
    this.jumpCharge = 0,
    this.jumpFuel = 0,
    this.hyperThreshold = 0.25,
  });

  SlotType get slot => switch (kind) {
    ModuleKind.energyCore => SlotType.core,
    ModuleKind.engine => SlotType.engine,
    ModuleKind.cargoHold || ModuleKind.passengerCabin => SlotType.cargo,
    ModuleKind.radar => SlotType.sensor,
    ModuleKind.miningLaser || ModuleKind.gasCollector || ModuleKind.jumpDrive => SlotType.tool,
    ModuleKind.shield || ModuleKind.armor => SlotType.defense,
    ModuleKind.laser || ModuleKind.railgun || ModuleKind.missileLauncher => SlotType.weapon,
    ModuleKind.droneBay => SlotType.drone,
  };

  /// Verkaufserlös am Ausrüster.
  int get resalePrice => price ~/ 2;

  bool get craftable => buildCost.isNotEmpty;

  /// Kurzname mit Größe und Stufe, z. B. „Bergbau-Laser S Mk II“.
  String get label => '$name ${sizeLabel(size)} Mk ${'I' * tier}';

  /// Die wichtigsten Werte in einer Zeile, für Listen.
  String get summary {
    final parts = <String>[
      switch (kind) {
        ModuleKind.energyCore => '+$power Energie',
        ModuleKind.engine => '${maxSpeed.round()} m/s, Wendigkeit ${_de(turnRate)}',
        ModuleKind.cargoHold => '$cargo Fracht',
        ModuleKind.passengerCabin => '$berths Kojen für Siedler',
        ModuleKind.radar => 'Reichweite ${_de(radarRange / 1000)} km, ${radarDetailLabel(radarDetail)}',
        ModuleKind.miningLaser => '${_de(1 / toolInterval)} Einh./s, ${toolRange.round()} m',
        ModuleKind.gasCollector => '${_de(1 / toolInterval)} Gas/s am Gasriesen',
        ModuleKind.shield => 'Schild ${shield.round()}, +${shieldRegen.round()}/s',
        ModuleKind.armor => 'Panzerung +${armor.round()}',
        ModuleKind.laser || ModuleKind.railgun => '${damage.round()} Schaden, ${weaponRange.round()} m, alle ${_de(cooldown, 2)} s',
        ModuleKind.missileLauncher => 'Raketen, alle ${_de(cooldown, 2)} s',
        ModuleKind.droneBay => '$drones Drohne${drones == 1 ? '' : 'n'}',
        ModuleKind.jumpDrive => 'Sprung ${_de(jumpRange)} Lj, ${_de(jumpCharge)} s Ladezeit, $jumpFuel Treibstoff, ab ${(hyperThreshold * 100).round()} % Hyperraum',
      },
      if (kind != ModuleKind.energyCore && power != 0) '${-power} Energie',
    ];
    return parts.join(' · ');
  }
}

/// Zahl mit deutschem Dezimalkomma, ohne überflüssige Nullen.
String _de(double value, [int digits = 1]) {
  var text = value.toStringAsFixed(digits);
  if (text.contains('.')) text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return text.replaceAll('.', ',');
}

String sizeLabel(ModuleSize size) => switch (size) {
  ModuleSize.s => 'S',
  ModuleSize.m => 'M',
  ModuleSize.l => 'L',
};

String slotTypeLabel(SlotType type) => switch (type) {
  SlotType.core => 'Kern',
  SlotType.engine => 'Antrieb',
  SlotType.weapon => 'Waffe',
  SlotType.tool => 'Werkzeug',
  SlotType.defense => 'Verteidigung',
  SlotType.cargo => 'Fracht',
  SlotType.sensor => 'Sensor',
  SlotType.drone => 'Drohnen',
};

String radarDetailLabel(int detail) => switch (detail) {
  <= 1 => 'zeigt Punkte',
  2 => 'erkennt Art und Wracks',
  _ => 'zeigt Inhalt und Anomalien',
};

const _kepler = 'trading-station';
const _outpost = 'outpost-station';

/// Alle Module: Kern, Antrieb, Fracht, Radar, Werkzeuge (Etappe 3) sowie
/// Waffen, Verteidigung und Drohnenbuchten (Etappe 4).
const List<ShipModule> shipModules = [
  // Energiekerne
  ShipModule(id: 'core_s1', name: 'Energiekern', kind: ModuleKind.energyCore, size: ModuleSize.s, power: 14, price: 150, soldAt: {_kepler}),
  ShipModule(
    id: 'core_s2',
    name: 'Energiekern',
    kind: ModuleKind.energyCore,
    size: ModuleSize.s,
    tier: 2,
    power: 19,
    price: 520,
    soldAt: {_kepler},
    buildCost: {Resource.ingot: 4, Resource.circuit: 3, Resource.crystal: 1},
  ),
  ShipModule(id: 'core_m1', name: 'Energiekern', kind: ModuleKind.energyCore, size: ModuleSize.m, power: 26, price: 1100, soldAt: {_kepler}),
  ShipModule(id: 'core_m2', name: 'Energiekern', kind: ModuleKind.energyCore, size: ModuleSize.m, tier: 2, power: 34, price: 2200),
  // Antriebe
  ShipModule(
    id: 'engine_s1',
    name: 'Antrieb',
    kind: ModuleKind.engine,
    size: ModuleSize.s,
    power: -2,
    price: 120,
    maxSpeed: 260,
    acceleration: 420,
    turnRate: 3.4,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'engine_s2',
    name: 'Antrieb',
    kind: ModuleKind.engine,
    size: ModuleSize.s,
    tier: 2,
    power: -3,
    price: 480,
    maxSpeed: 300,
    acceleration: 500,
    turnRate: 3.8,
    soldAt: {_kepler},
    buildCost: {Resource.ingot: 4, Resource.circuit: 2, Resource.component: 2},
  ),
  ShipModule(
    id: 'engine_m1',
    name: 'Antrieb',
    kind: ModuleKind.engine,
    size: ModuleSize.m,
    power: -4,
    price: 950,
    maxSpeed: 320,
    acceleration: 520,
    turnRate: 3.4,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'engine_m2',
    name: 'Antrieb',
    kind: ModuleKind.engine,
    size: ModuleSize.m,
    tier: 2,
    power: -5,
    price: 1900,
    maxSpeed: 360,
    acceleration: 600,
    turnRate: 3.6,
  ),
  // Frachträume
  ShipModule(id: 'cargo_s1', name: 'Frachtraum', kind: ModuleKind.cargoHold, size: ModuleSize.s, cargo: 25, price: 100, soldAt: {_kepler, _outpost}),
  ShipModule(
    id: 'cargo_s2',
    name: 'Frachtraum',
    kind: ModuleKind.cargoHold,
    size: ModuleSize.s,
    tier: 2,
    cargo: 35,
    price: 360,
    soldAt: {_kepler, _outpost},
    buildCost: {Resource.ingot: 5, Resource.component: 3},
  ),
  ShipModule(id: 'cargo_m1', name: 'Frachtraum', kind: ModuleKind.cargoHold, size: ModuleSize.m, cargo: 55, price: 800, soldAt: {_kepler}),
  ShipModule(id: 'cargo_m2', name: 'Frachtraum', kind: ModuleKind.cargoHold, size: ModuleSize.m, tier: 2, cargo: 75, price: 1600),
  // Passagiermodule (Kolonie Etappe 2): im Frachtslot statt Laderaum.
  ShipModule(id: 'cabin_s1', name: 'Passagiermodul', kind: ModuleKind.passengerCabin, size: ModuleSize.s, power: -1, berths: 6, price: 300),
  ShipModule(id: 'cabin_m1', name: 'Passagiermodul', kind: ModuleKind.passengerCabin, size: ModuleSize.m, power: -2, berths: 16, price: 950),
  // Radar
  ShipModule(
    id: 'radar_s1',
    name: 'Radar',
    kind: ModuleKind.radar,
    size: ModuleSize.s,
    power: -1,
    price: 90,
    radarRange: 1800,
    radarDetail: 1,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'radar_s2',
    name: 'Radar',
    kind: ModuleKind.radar,
    size: ModuleSize.s,
    tier: 2,
    power: -2,
    price: 420,
    radarRange: 2600,
    radarDetail: 2,
    soldAt: {_kepler, _outpost},
    buildCost: {Resource.circuit: 3, Resource.ingot: 2, Resource.crystal: 1},
  ),
  ShipModule(
    id: 'radar_m1',
    name: 'Radar',
    kind: ModuleKind.radar,
    size: ModuleSize.m,
    power: -2,
    price: 900,
    radarRange: 3600,
    radarDetail: 2,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'radar_s3',
    name: 'Tiefenradar',
    kind: ModuleKind.radar,
    size: ModuleSize.s,
    tier: 3,
    power: -3,
    price: 1400,
    radarRange: 3000,
    radarDetail: 3,
  ),
  // Werkzeuge
  ShipModule(
    id: 'mining_s1',
    name: 'Bergbau-Laser',
    kind: ModuleKind.miningLaser,
    size: ModuleSize.s,
    power: -2,
    price: 140,
    toolInterval: 1.4,
    toolRange: 170,
    soldAt: {_kepler, _outpost},
  ),
  ShipModule(
    id: 'mining_s2',
    name: 'Bergbau-Laser',
    kind: ModuleKind.miningLaser,
    size: ModuleSize.s,
    tier: 2,
    power: -3,
    price: 560,
    toolInterval: 0.9,
    toolRange: 210,
    soldAt: {_outpost},
    buildCost: {Resource.ingot: 4, Resource.circuit: 2, Resource.crystal: 1},
  ),
  ShipModule(
    id: 'mining_m1',
    name: 'Bergbau-Laser',
    kind: ModuleKind.miningLaser,
    size: ModuleSize.m,
    power: -4,
    price: 1200,
    toolInterval: 0.6,
    toolRange: 250,
    soldAt: {_outpost},
  ),
  ShipModule(
    id: 'gas_s1',
    name: 'Gas-Sammler',
    kind: ModuleKind.gasCollector,
    size: ModuleSize.s,
    power: -2,
    price: 380,
    toolInterval: 1.5,
    soldAt: {_kepler, _outpost},
    buildCost: {Resource.ingot: 3, Resource.component: 2, Resource.circuit: 1},
  ),
  ShipModule(id: 'gas_m1', name: 'Gas-Sammler', kind: ModuleKind.gasCollector, size: ModuleSize.m, power: -3, price: 1100, toolInterval: 0.8),
  // Sprungantriebe (Kays Entscheidung 01.12.2026): langsam und teuer, dafür
  // ohne Tor — der Weg in die unerkundeten Systeme.
  ShipModule(
    id: 'jumpdrive_s1',
    name: 'Sprungantrieb',
    kind: ModuleKind.jumpDrive,
    size: ModuleSize.s,
    power: -5,
    price: 2400,
    jumpRange: 16,
    jumpCharge: 8,
    jumpFuel: 15,
  ),
  ShipModule(
    id: 'jumpdrive_m1',
    name: 'Sprungantrieb',
    kind: ModuleKind.jumpDrive,
    size: ModuleSize.m,
    tier: 2,
    power: -9,
    price: 6200,
    jumpRange: 26,
    jumpCharge: 6,
    jumpFuel: 12,
  ),
  // Hyperraumantrieb: springt noch aus dünnem Hyperraum und weit.
  ShipModule(
    id: 'hyperdrive_m1',
    name: 'Hyperraumantrieb',
    kind: ModuleKind.jumpDrive,
    size: ModuleSize.m,
    tier: 3,
    power: -12,
    price: 14000,
    jumpRange: 34,
    jumpCharge: 5,
    jumpFuel: 10,
    hyperThreshold: 0.08,
  ),
  // Waffen: Laser treffen sofort, Railguns verschießen schnelle Projektile,
  // Raketenwerfer feuern Raketen aus dem Magazin.
  ShipModule(
    id: 'laser_s1',
    name: 'Laser',
    kind: ModuleKind.laser,
    size: ModuleSize.s,
    power: -3,
    price: 220,
    damage: 6,
    weaponRange: 450,
    cooldown: 0.25,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'laser_s2',
    name: 'Laser',
    kind: ModuleKind.laser,
    size: ModuleSize.s,
    tier: 2,
    power: -4,
    price: 700,
    damage: 9,
    weaponRange: 520,
    cooldown: 0.22,
    soldAt: {_kepler},
    buildCost: {Resource.ingot: 3, Resource.circuit: 3, Resource.crystal: 2},
  ),
  ShipModule(
    id: 'laser_m1',
    name: 'Laser',
    kind: ModuleKind.laser,
    size: ModuleSize.m,
    power: -6,
    price: 1500,
    damage: 15,
    weaponRange: 600,
    cooldown: 0.25,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'railgun_s1',
    name: 'Railgun',
    kind: ModuleKind.railgun,
    size: ModuleSize.s,
    power: -4,
    price: 600,
    damage: 28,
    weaponRange: 1100,
    cooldown: 1.2,
    projectileSpeed: 2400,
    soldAt: {_kepler},
    buildCost: {Resource.ingot: 6, Resource.circuit: 2, Resource.component: 2},
  ),
  ShipModule(
    id: 'railgun_m1',
    name: 'Railgun',
    kind: ModuleKind.railgun,
    size: ModuleSize.m,
    power: -6,
    price: 1800,
    damage: 50,
    weaponRange: 1400,
    cooldown: 1.4,
    projectileSpeed: 2800,
  ),
  ShipModule(
    id: 'launcher_s1',
    name: 'Raketenwerfer',
    kind: ModuleKind.missileLauncher,
    size: ModuleSize.s,
    power: -1,
    price: 400,
    cooldown: 0.8,
    soldAt: {_kepler, _outpost},
    buildCost: {Resource.ingot: 4, Resource.component: 3},
  ),
  ShipModule(id: 'launcher_m1', name: 'Raketenwerfer', kind: ModuleKind.missileLauncher, size: ModuleSize.m, power: -2, price: 1200, cooldown: 0.5, soldAt: {_kepler}),
  // Verteidigung
  ShipModule(
    id: 'shield_s1',
    name: 'Energieschild',
    kind: ModuleKind.shield,
    size: ModuleSize.s,
    power: -4,
    price: 260,
    shield: 40,
    shieldRegen: 5,
    soldAt: {_kepler},
  ),
  ShipModule(
    id: 'shield_s2',
    name: 'Energieschild',
    kind: ModuleKind.shield,
    size: ModuleSize.s,
    tier: 2,
    power: -5,
    price: 800,
    shield: 65,
    shieldRegen: 7,
    soldAt: {_kepler},
    buildCost: {Resource.circuit: 4, Resource.crystal: 2, Resource.ingot: 2},
  ),
  ShipModule(id: 'shield_m1', name: 'Energieschild', kind: ModuleKind.shield, size: ModuleSize.m, power: -6, price: 1600, shield: 100, shieldRegen: 9, soldAt: {_kepler}),
  ShipModule(id: 'armor_s1', name: 'Panzerung', kind: ModuleKind.armor, size: ModuleSize.s, price: 180, armor: 50, soldAt: {_kepler, _outpost}, buildCost: {Resource.ingot: 6, Resource.stone: 6}),
  ShipModule(id: 'armor_m1', name: 'Panzerung', kind: ModuleKind.armor, size: ModuleSize.m, price: 900, armor: 110, soldAt: {_outpost}),
  // Drohnenbuchten
  ShipModule(
    id: 'dronebay_s1',
    name: 'Drohnenbucht',
    kind: ModuleKind.droneBay,
    size: ModuleSize.s,
    power: -2,
    price: 600,
    drones: 1,
    soldAt: {_outpost},
    buildCost: {Resource.ingot: 4, Resource.circuit: 3, Resource.component: 2},
  ),
  ShipModule(id: 'dronebay_m1', name: 'Drohnenbucht', kind: ModuleKind.droneBay, size: ModuleSize.m, power: -3, price: 1400, drones: 2, soldAt: {_outpost}),
];

/// Raketentypen für den Raketenwerfer (Weltraum-Roadmap 29.11.2026: „Raketen-
/// werfer mit unterschiedlichen Raketen“). Raketen liegen im Magazin, nicht
/// im Frachtraum.
class MissileType {
  final String id;
  final String name;
  final String description;
  final double damage;
  final double speed;

  /// Lenkung in Bogenmaß pro Sekunde (0 = fliegt geradeaus).
  final double homing;

  /// Zerfällt nach [splitAfter] Sekunden in so viele Splitter (0 = nie).
  final int fragments;
  final double splitAfter;
  final int price;
  final Map<Resource, int> buildCost;

  const MissileType({
    required this.id,
    required this.name,
    required this.description,
    required this.damage,
    required this.speed,
    this.homing = 0,
    this.fragments = 0,
    this.splitAfter = 0,
    required this.price,
    this.buildCost = const {},
  });
}

const List<MissileType> missileTypes = [
  MissileType(
    id: 'standard',
    name: 'Standardrakete',
    description: 'Fliegt geradeaus, kräftiger Treffer.',
    damage: 32,
    speed: 560,
    price: 12,
    buildCost: {Resource.ingot: 1, Resource.coal: 1},
  ),
  MissileType(
    id: 'seeker',
    name: 'Suchkopfrakete',
    description: 'Lenkt sich selbst ins nächste Ziel.',
    damage: 24,
    speed: 480,
    homing: 3.2,
    price: 22,
    buildCost: {Resource.ingot: 1, Resource.circuit: 1},
  ),
  MissileType(
    id: 'cluster',
    name: 'Streurakete',
    description: 'Zerfällt nach kurzer Zeit in fünf Splitter.',
    damage: 10,
    speed: 520,
    fragments: 5,
    splitAfter: 0.45,
    price: 18,
    buildCost: {Resource.ingot: 1, Resource.coal: 2},
  ),
];

/// So viele Raketen je Typ fasst das Magazin.
const int missileMagazine = 20;

MissileType? missileById(String id) {
  for (final type in missileTypes) {
    if (type.id == id) return type;
  }
  return null;
}

/// Modul mit der [id], oder `null`.
ShipModule? moduleById(String id) {
  for (final module in shipModules) {
    if (module.id == id) return module;
  }
  return null;
}

/// Ein Slot eines Rumpfs.
class HullSlot {
  final SlotType type;
  final ModuleSize size;

  const HullSlot(this.type, this.size);

  bool accepts(ShipModule module) => module.slot == type && module.size.index <= size.index;
}

/// Ein Schiffsrumpf mit seinen Slots.
class HullDefinition {
  final String id;
  final String name;
  final String description;
  final List<HullSlot> slots;

  /// Rumpfpunkte ohne Panzerung.
  final double hull;

  /// Größere Rümpfe sind träger (Faktor auf Beschleunigung und Wendigkeit).
  final double agility;
  final int price;
  final Set<String> soldAt;

  const HullDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.slots,
    required this.hull,
    this.agility = 1,
    this.price = 0,
    this.soldAt = const {},
  });
}

const List<HullDefinition> hulls = [
  HullDefinition(
    id: 'kundschafter',
    name: 'Kundschafter',
    description: 'Leichtes Erkundungsschiff: zwei Werkzeugslots für Sprungantrieb und Bergbau, gutes Radar.',
    hull: 120,
    agility: 1.05,
    price: 2600,
    slots: [
      HullSlot(SlotType.core, ModuleSize.s),
      HullSlot(SlotType.engine, ModuleSize.m),
      HullSlot(SlotType.weapon, ModuleSize.s),
      HullSlot(SlotType.tool, ModuleSize.s),
      HullSlot(SlotType.tool, ModuleSize.m),
      HullSlot(SlotType.defense, ModuleSize.s),
      HullSlot(SlotType.cargo, ModuleSize.s),
      HullSlot(SlotType.cargo, ModuleSize.s),
      HullSlot(SlotType.sensor, ModuleSize.m),
    ],
  ),
  HullDefinition(
    id: 'pionier',
    name: 'Pionier',
    description: 'Kleiner Allrounder, dein erstes Schiff.',
    hull: 100,
    slots: [
      HullSlot(SlotType.core, ModuleSize.s),
      HullSlot(SlotType.engine, ModuleSize.s),
      HullSlot(SlotType.weapon, ModuleSize.s),
      HullSlot(SlotType.weapon, ModuleSize.s),
      HullSlot(SlotType.tool, ModuleSize.s),
      HullSlot(SlotType.defense, ModuleSize.s),
      HullSlot(SlotType.cargo, ModuleSize.s),
      HullSlot(SlotType.cargo, ModuleSize.s),
      HullSlot(SlotType.sensor, ModuleSize.s),
    ],
  ),
  HullDefinition(
    id: 'prospektor',
    name: 'Prospektor',
    description: 'Mittleres Bergbauschiff: zwei Werkzeuge, viel Fracht, eine Drohnenbucht.',
    hull: 160,
    agility: 0.85,
    price: 3200,
    soldAt: {_outpost},
    slots: [
      HullSlot(SlotType.core, ModuleSize.m),
      HullSlot(SlotType.engine, ModuleSize.m),
      HullSlot(SlotType.weapon, ModuleSize.s),
      HullSlot(SlotType.tool, ModuleSize.m),
      HullSlot(SlotType.tool, ModuleSize.m),
      HullSlot(SlotType.defense, ModuleSize.m),
      HullSlot(SlotType.cargo, ModuleSize.m),
      HullSlot(SlotType.cargo, ModuleSize.m),
      HullSlot(SlotType.cargo, ModuleSize.s),
      HullSlot(SlotType.sensor, ModuleSize.m),
      HullSlot(SlotType.drone, ModuleSize.m),
    ],
  ),
  HullDefinition(
    id: 'falke',
    name: 'Falke',
    description: 'Mittleres Kampfschiff: drei Waffen, zwei Verteidigungsslots.',
    hull: 200,
    agility: 0.95,
    price: 3600,
    soldAt: {_kepler},
    slots: [
      HullSlot(SlotType.core, ModuleSize.m),
      HullSlot(SlotType.engine, ModuleSize.m),
      HullSlot(SlotType.weapon, ModuleSize.m),
      HullSlot(SlotType.weapon, ModuleSize.m),
      HullSlot(SlotType.weapon, ModuleSize.s),
      HullSlot(SlotType.tool, ModuleSize.s),
      HullSlot(SlotType.defense, ModuleSize.m),
      HullSlot(SlotType.defense, ModuleSize.m),
      HullSlot(SlotType.cargo, ModuleSize.s),
      HullSlot(SlotType.sensor, ModuleSize.m),
      HullSlot(SlotType.drone, ModuleSize.s),
    ],
  ),
];

HullDefinition? hullById(String id) {
  for (final hull in hulls) {
    if (hull.id == id) return hull;
  }
  return null;
}
