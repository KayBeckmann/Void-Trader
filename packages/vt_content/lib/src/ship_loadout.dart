import 'ship_modules.dart';

/// Kennwerte eines ausgerüsteten Schiffs, aus Rumpf und Modulen berechnet.
class ShipStats {
  final int powerSupply;
  final int powerDraw;
  final double maxSpeed;
  final double acceleration;
  final double turnRate;
  final int cargoCapacity;

  /// Kojen für Siedler aus Passagiermodulen.
  final int berths;
  final double radarRange;
  final int radarDetail;

  /// Bestes eingebautes Werkzeug je Art, oder `null`.
  final ShipModule? miningLaser;
  final ShipModule? gasCollector;
  final double shieldCapacity;
  final double shieldRegen;
  final double hullPoints;
  final List<ShipModule> weapons;
  final int droneSlots;

  /// Bester eingebauter Sprungantrieb, oder `null`.
  final ShipModule? jumpDrive;

  const ShipStats({
    this.jumpDrive,
    required this.powerSupply,
    required this.powerDraw,
    required this.maxSpeed,
    required this.acceleration,
    required this.turnRate,
    required this.cargoCapacity,
    this.berths = 0,
    required this.radarRange,
    required this.radarDetail,
    required this.miningLaser,
    required this.gasCollector,
    required this.shieldCapacity,
    required this.shieldRegen,
    required this.hullPoints,
    required this.weapons,
    required this.droneSlots,
  });

  int get powerFree => powerSupply - powerDraw;
}

/// Ohne Radar-Modul bleibt der Bordcomputer mit kurzer Reichweite.
const double baseRadarRange = 700;

/// Welche Module in welchem Slot eines Rumpfs stecken (Weltraum-Roadmap
/// 29.11.2026, Etappe 3). Slots werden über ihren Index im Rumpf
/// angesprochen.
class ShipLoadout {
  String hullId;
  final List<String?> slots;

  ShipLoadout({required this.hullId, required List<String?> slots}) : slots = List.of(slots);

  /// Das erste Schiff (wie in Kays gewählter Vorschau vom 29.11.2026):
  /// Pionier mit Kern, Antrieb, Laser, Bergbau-Laser, Energieschild, zwei
  /// Frachträumen und Radar — ein Waffenslot bleibt frei.
  factory ShipLoadout.starter() => ShipLoadout(
    hullId: 'pionier',
    slots: ['core_s1', 'engine_s1', 'laser_s1', null, 'mining_s1', 'shield_s1', 'cargo_s1', 'cargo_s1', 'radar_s1'],
  );

  HullDefinition get hull => hullById(hullId) ?? hulls.first;

  List<ShipModule?> get modules => [for (final id in slots) id == null ? null : moduleById(id)];

  /// Kennwerte aus Rumpf und Modulen.
  ShipStats get stats => effectiveStats();

  /// Spezialisierungen gelten nur für vorhandene Systeme. Moduldefinitionen
  /// und die Grundwerte im Händlerkatalog bleiben unverändert.
  ShipStats effectiveStats({
    bool plated = false,
    bool wideScan = false,
    bool spectral = false,
    double regenFactor = 1,
  }) {
    var supply = 0, draw = 0, cargo = 0, drones = 0, berths = 0;
    double radarRange = baseRadarRange, shield = 0, regen = 0, armor = 0;
    var radarDetail = 1;
    var hasRadar = false;
    ShipModule? engine, mining, gas, jump;
    final weapons = <ShipModule>[];
    for (final module in modules) {
      if (module == null) continue;
      if (module.power > 0) {
        supply += module.power;
      } else {
        draw -= module.power;
      }
      switch (module.kind) {
        case ModuleKind.energyCore:
          break;
        case ModuleKind.engine:
          if (engine == null || module.maxSpeed > engine.maxSpeed) engine = module;
        case ModuleKind.cargoHold:
          cargo += module.cargo;
        case ModuleKind.passengerCabin:
          berths += module.berths;
        case ModuleKind.radar:
          hasRadar = true;
          if (module.radarRange > radarRange) radarRange = module.radarRange;
          if (module.radarDetail > radarDetail) radarDetail = module.radarDetail;
        case ModuleKind.miningLaser:
          if (mining == null || module.toolInterval < mining.toolInterval) mining = module;
        case ModuleKind.gasCollector:
          if (gas == null || module.toolInterval < gas.toolInterval) gas = module;
        case ModuleKind.shield:
          shield += module.shield;
          regen += module.shieldRegen;
        case ModuleKind.armor:
          armor += module.armor;
        case ModuleKind.laser:
        case ModuleKind.railgun:
        case ModuleKind.missileLauncher:
          weapons.add(module);
        case ModuleKind.droneBay:
          drones += module.drones;
        case ModuleKind.jumpDrive:
          if (jump == null || module.jumpRange > jump.jumpRange) jump = module;
      }
    }
    final agility = hull.agility;
    return ShipStats(
      powerSupply: supply,
      powerDraw: draw,
      maxSpeed: engine?.maxSpeed ?? 80,
      acceleration: (engine?.acceleration ?? 150) * agility,
      turnRate: (engine?.turnRate ?? 2) * agility,
      cargoCapacity: cargo,
      berths: berths,
      radarRange: hasRadar && wideScan ? radarRange * 1.25 : radarRange,
      radarDetail: hasRadar && spectral && radarDetail < 3 ? radarDetail + 1 : radarDetail,
      miningLaser: mining,
      gasCollector: gas,
      shieldCapacity: shield,
      shieldRegen: regen * regenFactor,
      hullPoints: hull.hull + armor + (plated ? 20 : 0),
      weapons: weapons,
      droneSlots: drones,
      jumpDrive: jump,
    );
  }

  /// Bester Slot für [module]: erst ein freier passender, sonst der erste
  /// belegte passende. `null`, wenn der Rumpf keinen passenden Slot hat.
  int? slotFor(ShipModule module) {
    final slotsOfHull = hull.slots;
    int? occupied;
    for (var i = 0; i < slotsOfHull.length; i++) {
      if (!slotsOfHull[i].accepts(module)) continue;
      if (slots[i] == null) return i;
      occupied ??= i;
    }
    return occupied;
  }

  /// Warum [module] nicht in Slot [index] kann, oder `null`, wenn es geht.
  String? installBlocker(ShipModule module, int index) {
    if (index < 0 || index >= hull.slots.length) return 'Diesen Slot gibt es nicht.';
    final slot = hull.slots[index];
    if (slot.type != module.slot) return 'Passt nicht: ${module.label} braucht einen ${slotTypeLabel(module.slot)}-Slot.';
    if (module.size.index > slot.size.index) return 'Zu groß: der Slot ist nur ${sizeLabel(slot.size)}.';
    final current = slots[index] == null ? null : moduleById(slots[index]!);
    final before = stats;
    final supply = before.powerSupply - (current != null && current.power > 0 ? current.power : 0) + (module.power > 0 ? module.power : 0);
    final draw = before.powerDraw - (current != null && current.power < 0 ? -current.power : 0) + (module.power < 0 ? -module.power : 0);
    if (draw > supply) return 'Energiekern zu schwach: $draw Bedarf, $supply Leistung.';
    return null;
  }

  /// Baut [module] in Slot [index] ein und gibt das ersetzte Modul zurück.
  /// Wirft, wenn [installBlocker] etwas meldet.
  ShipModule? install(ShipModule module, int index) {
    final blocker = installBlocker(module, index);
    if (blocker != null) throw StateError(blocker);
    final replaced = slots[index] == null ? null : moduleById(slots[index]!);
    slots[index] = module.id;
    return replaced;
  }

  /// Warum Slot [index] nicht geleert werden kann, oder `null`.
  String? removeBlocker(int index) {
    final module = slots[index] == null ? null : moduleById(slots[index]!);
    if (module == null) return 'Der Slot ist schon leer.';
    if (module.kind == ModuleKind.energyCore) return 'Ohne Energiekern fliegt nichts — tausch ihn gegen einen anderen.';
    if (module.kind == ModuleKind.engine) return 'Ohne Antrieb fliegt nichts — tausch ihn gegen einen anderen.';
    return null;
  }

  /// Leert Slot [index] und gibt das Modul zurück.
  ShipModule? remove(int index) {
    final blocker = removeBlocker(index);
    if (blocker != null) throw StateError(blocker);
    final module = moduleById(slots[index]!);
    slots[index] = null;
    return module;
  }

  /// Wechselt auf den Rumpf [next]. Module wandern in passende Slots (Kern
  /// und Antrieb zuerst); was nicht passt, kommt als Liste zurück.
  List<ShipModule> changeHull(HullDefinition next) {
    final old = [for (final m in modules) ?m];
    old.sort((a, b) => _installOrder(a).compareTo(_installOrder(b)));
    hullId = next.id;
    slots
      ..clear()
      ..addAll(List<String?>.filled(next.slots.length, null));
    final leftovers = <ShipModule>[];
    for (final module in old) {
      int? free;
      for (var i = 0; i < next.slots.length; i++) {
        if (slots[i] == null && next.slots[i].accepts(module)) {
          free = i;
          break;
        }
      }
      if (free != null && installBlocker(module, free) == null) {
        slots[free] = module.id;
      } else {
        leftovers.add(module);
      }
    }
    return leftovers;
  }

  static int _installOrder(ShipModule module) => switch (module.kind) {
    ModuleKind.energyCore => 0,
    ModuleKind.engine => 1,
    _ => 2,
  };

  Map<String, Object?> toJson() => {'hull': hullId, 'slots': slots};

  static ShipLoadout fromJson(Map<String, dynamic> json) {
    final hull = hullById(json['hull'] as String? ?? '') ?? hulls.first;
    final raw = (json['slots'] as List? ?? const []).cast<String?>();
    final slots = List<String?>.generate(hull.slots.length, (i) {
      final id = i < raw.length ? raw[i] : null;
      final module = id == null ? null : moduleById(id);
      return module != null && hull.slots[i].accepts(module) ? id : null;
    });
    return ShipLoadout(hullId: hull.id, slots: slots);
  }
}
