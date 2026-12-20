import 'package:vt_core/vt_core.dart';

import 'ship_modules.dart';
import 'station_market.dart';

/// Wofür eine Station in den Systemen der Galaxie steht (Roadmap Galaxie
/// 01.12.2026, Etappe 2). Bestimmt Markt, Treibstoffpreis und Sortiment.
enum StationRole {
  /// Handelsstation: breiter Markt, Grundausstattung.
  trade,

  /// Bergbau-Außenposten: kauft Erz und Kristall, verkauft Bergbau-Module.
  mining,

  /// Werft: Rümpfe und Module bis Mk II.
  shipyard,

  /// Allianz-Garnison: Waffen und Verteidigung bis Mk III.
  military,

  /// Forschungsstation: Radar, Sammler, zahlt gut für Kristall.
  research,

  /// Agrarring: billige Nahrung.
  agri,

  /// Verfallene Station in freien Systemen: teurer Treibstoff, wenig Ware.
  derelict,

  /// Selbst gebauter Handelsposten (Etappe 5): kauft Rohstoffe aus der
  /// Gegend, verkauft Treibstoff und das Nötigste.
  frontier,
}

/// Markt, Treibstoff und Sortiment einer Station.
class StationProfile {
  final String stationId;

  /// `null` bei den Stationen des Startsystems — dort gelten die festen
  /// Tabellen ([stationMarkets], `soldAt`).
  final StationRole? role;
  final StationMarket market;
  final int fuelPrice;

  const StationProfile({required this.stationId, required this.role, required this.market, required this.fuelPrice});

  String get roleLabel => switch (role) {
    null => 'Station',
    StationRole.trade => 'Handelsstation',
    StationRole.mining => 'Bergbau-Außenposten',
    StationRole.shipyard => 'Werft',
    StationRole.military => 'Allianz-Garnison',
    StationRole.research => 'Forschungsstation',
    StationRole.agri => 'Agrarring',
    StationRole.derelict => 'Verfallene Station',
    StationRole.frontier => 'Handelsposten',
  };

  static const Set<ModuleKind> _weapons = {ModuleKind.laser, ModuleKind.railgun, ModuleKind.missileLauncher};

  bool sellsModule(ShipModule module) => switch (role) {
    null => module.soldAt.contains(stationId),
    StationRole.trade =>
      module.tier == 1 &&
          module.size == ModuleSize.s &&
          const {ModuleKind.cargoHold, ModuleKind.passengerCabin, ModuleKind.radar, ModuleKind.energyCore, ModuleKind.engine, ModuleKind.miningLaser}.contains(module.kind),
    StationRole.shipyard => module.tier <= 2 && !(_weapons.contains(module.kind) && module.tier > 1),
    StationRole.military =>
      _weapons.contains(module.kind) ||
          const {ModuleKind.shield, ModuleKind.armor, ModuleKind.droneBay}.contains(module.kind) ||
          (module.kind == ModuleKind.energyCore && module.tier <= 2),
    StationRole.research =>
      const {ModuleKind.radar, ModuleKind.gasCollector, ModuleKind.miningLaser, ModuleKind.jumpDrive}.contains(module.kind) || module.kind == ModuleKind.energyCore,
    StationRole.mining => module.tier <= 2 && const {ModuleKind.miningLaser, ModuleKind.cargoHold, ModuleKind.gasCollector}.contains(module.kind),
    StationRole.agri => (module.kind == ModuleKind.cargoHold || module.kind == ModuleKind.passengerCabin) && module.tier == 1,
    StationRole.derelict =>
      module.tier == 1 &&
          module.size == ModuleSize.s &&
          const {ModuleKind.engine, ModuleKind.cargoHold, ModuleKind.miningLaser, ModuleKind.radar, ModuleKind.energyCore}.contains(module.kind),
    StationRole.frontier => false,
  };

  bool sellsHull(HullDefinition hull) => switch (role) {
    null => hull.soldAt.contains(stationId),
    StationRole.shipyard => true,
    StationRole.military => hull.id == 'falke',
    StationRole.mining => hull.id == 'prospektor',
    StationRole.research => hull.id == 'kundschafter',
    _ => false,
  };

  bool get hasOutfitter => shipModules.any(sellsModule) || hulls.any(sellsHull);
}

StationRole? stationRoleByName(String? name) {
  for (final role in StationRole.values) {
    if (role.name == name) return role;
  }
  return null;
}

/// Grundpreise je Rolle (verkauft, angekauft); jede Station weicht davon
/// etwas ab, damit sich Handel zwischen Systemen lohnt.
const Map<StationRole, StationMarket> _roleMarkets = {
  StationRole.trade: StationMarket(
    sells: {
      Resource.stone: 4,
      Resource.wood: 4,
      Resource.ore: 9,
      Resource.coal: 6,
      Resource.food: 5,
      Resource.ingot: 14,
      Resource.component: 20,
      Resource.circuit: 34,
      Resource.medicine: 22,
      Resource.luxury: 26,
    },
    buys: {
      Resource.stone: 2,
      Resource.wood: 2,
      Resource.ore: 5,
      Resource.coal: 3,
      Resource.food: 3,
      Resource.ingot: 9,
      Resource.component: 12,
      Resource.circuit: 22,
      Resource.crystal: 30,
      Resource.gas: 6,
    },
  ),
  StationRole.mining: StationMarket(
    sells: {Resource.food: 9, Resource.component: 26, Resource.ore: 11, Resource.crystal: 48},
    buys: {
      Resource.stone: 3,
      Resource.ore: 8,
      Resource.coal: 5,
      Resource.food: 7,
      Resource.wood: 4,
      Resource.ingot: 13,
      Resource.component: 18,
      Resource.crystal: 36,
      Resource.gas: 9,
      Resource.medicine: 26,
      Resource.luxury: 34,
    },
  ),
  StationRole.shipyard: StationMarket(
    sells: {Resource.ingot: 13, Resource.component: 18, Resource.circuit: 30},
    buys: {Resource.stone: 2, Resource.ore: 6, Resource.coal: 4, Resource.ingot: 10, Resource.crystal: 32, Resource.gas: 7},
  ),
  StationRole.military: StationMarket(
    sells: {Resource.food: 8, Resource.component: 24, Resource.medicine: 20},
    buys: {Resource.food: 6, Resource.ingot: 11, Resource.component: 15, Resource.circuit: 26, Resource.crystal: 34},
  ),
  StationRole.research: StationMarket(
    sells: {Resource.circuit: 28, Resource.crystal: 44, Resource.medicine: 16, Resource.satellite: 380},
    buys: {Resource.ore: 5, Resource.circuit: 24, Resource.crystal: 40, Resource.gas: 10},
  ),
  StationRole.agri: StationMarket(
    sells: {Resource.food: 3, Resource.wood: 3},
    buys: {Resource.food: 2, Resource.coal: 4, Resource.ingot: 11, Resource.component: 16, Resource.circuit: 25},
  ),
  StationRole.derelict: StationMarket(
    sells: {Resource.food: 10, Resource.ore: 12, Resource.component: 30},
    buys: {Resource.stone: 2, Resource.ore: 6, Resource.food: 8, Resource.ingot: 10, Resource.component: 22, Resource.gas: 8, Resource.medicine: 30, Resource.luxury: 38},
  ),
  StationRole.frontier: StationMarket(
    sells: {Resource.food: 8, Resource.ingot: 15, Resource.component: 28, Resource.circuit: 40},
    buys: {Resource.stone: 3, Resource.ore: 9, Resource.coal: 5, Resource.crystal: 40, Resource.gas: 10, Resource.ingot: 11, Resource.medicine: 28, Resource.luxury: 36},
  ),
};

/// Grundpreise einer Handelsstation ohne Abweichung — Maßstab für den
/// Kolonie-Markt (Kolonie Etappe 6).
StationMarket get baseTradeMarket => _roleMarkets[StationRole.trade]!;

const Map<StationRole, int> _roleFuel = {
  StationRole.trade: 3,
  StationRole.mining: 4,
  StationRole.shipyard: 3,
  StationRole.military: 3,
  StationRole.research: 4,
  StationRole.agri: 3,
  StationRole.derelict: 6,
  StationRole.frontier: 5,
};

int _hash(String text) => text.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7fffffff);

/// Abweichung (−15 % … +15 %) für [resource] an [stationId], immer gleich.
double _variation(String stationId, Resource resource) => 0.85 + (_hash('$stationId/${resource.name}') % 31) / 100;

/// Profil der Station [stationId]. Ohne [role] gelten die festen Tabellen
/// des Startsystems.
StationProfile stationProfileFor(String stationId, {String? role}) {
  final parsed = stationRoleByName(role);
  if (parsed == null) {
    return StationProfile(stationId: stationId, role: null, market: stationMarketFor(stationId), fuelPrice: stationFuelPriceFor(stationId));
  }
  final base = _roleMarkets[parsed]!;
  int vary(Resource r, int price) => (price * _variation(stationId, r)).round().clamp(1, 1 << 20);
  final sells = {for (final e in base.sells.entries) e.key: vary(e.key, e.value)};
  final buys = <Resource, int>{};
  for (final e in base.buys.entries) {
    var price = vary(e.key, e.value);
    // Nie teurer ankaufen als selbst verkaufen.
    final sell = sells[e.key];
    if (sell != null && price >= sell) price = sell - 1;
    if (price > 0) buys[e.key] = price;
  }
  return StationProfile(stationId: stationId, role: parsed, market: StationMarket(sells: sells, buys: buys), fuelPrice: _roleFuel[parsed]!);
}
