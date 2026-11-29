import 'package:vt_core/vt_core.dart';

/// Markt einer Raumstation (Weltraum-Roadmap 29.11.2026, Etappe 2): was sie
/// verkauft und was sie ankauft, je Einheit in Credits. Jede Station hat ihr
/// eigenes Angebot — der Bergbau-Außenposten zahlt gut für Erz und braucht
/// Nahrung, die Handelsstation an der Heimatwelt hat das breiteste Angebot.
class StationMarket {
  /// Was die Station verkauft (Preis je Einheit).
  final Map<Resource, int> sells;

  /// Was die Station ankauft (Preis je Einheit).
  final Map<Resource, int> buys;

  const StationMarket({required this.sells, required this.buys});

  /// Alle Waren, mit denen die Station handelt, in fester Reihenfolge.
  List<Resource> get goods => [
    for (final resource in Resource.values)
      if (resource != Resource.credits && resource != Resource.fuel && (sells.containsKey(resource) || buys.containsKey(resource))) resource,
  ];
}

/// Märkte der Stationen im Startsystem, nach Stations-ID (siehe
/// `starterSystem` in vt_system).
const Map<String, StationMarket> stationMarkets = {
  'trading-station': StationMarket(
    sells: {
      Resource.stone: 4,
      Resource.wood: 4,
      Resource.ore: 9,
      Resource.coal: 6,
      Resource.food: 5,
      Resource.ingot: 14,
      Resource.component: 20,
      Resource.circuit: 34,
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
  'outpost-station': StationMarket(
    sells: {
      Resource.food: 9,
      Resource.component: 26,
      Resource.ore: 11,
      Resource.crystal: 48,
    },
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
    },
  ),
};

/// Markt einer Station; Stationen ohne eigenen Eintrag handeln wie die
/// Handelsstation.
StationMarket stationMarketFor(String stationId) => stationMarkets[stationId] ?? stationMarkets['trading-station']!;

/// Treibstoffpreis je Einheit an einer Station.
const Map<String, int> stationFuelPrices = {'trading-station': 3, 'outpost-station': 4};

int stationFuelPriceFor(String stationId) => stationFuelPrices[stationId] ?? 3;
