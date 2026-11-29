import 'package:vt_core/vt_core.dart';

/// Verkaufspreise in Credits pro Einheit (Roadmap Phase 6: planetare
/// Wirtschaft). Nur tatsächlich handelbare Güter sind gelistet — Credits
/// selbst haben keinen Preis, sie sind das Ergebnis eines Verkaufs.
const Map<Resource, int> sellPrices = {
  Resource.stone: 1,
  Resource.ore: 3,
  Resource.wood: 1,
  Resource.component: 8,
};

/// Ankaufpreise am lokalen Dorf-Marktkiosk (Kays Feedback: "Resourcen
/// handeln" — der Markt soll nicht nur verkaufen, sondern ein echter
/// Handelsplatz sein). Bewusst höher als [sellPrices], damit Kaufen-und-
/// sofort-Zurückverkaufen kein risikoloser Gewinn ist — dasselbe Prinzip
/// wie [stationBuyPrices] vs. [stationSellPrices]. Nur Stein/Holz, keine
/// geförderten/gefertigten Güter (Erz, Bauteile) — der Markt verkauft
/// Grundbaumaterial, keine Produktion, die der Spieler sich selbst
/// erarbeiten soll.
const Map<Resource, int> localBuyPrices = {
  Resource.stone: 3,
  Resource.wood: 3,
};

/// Feste Einkaufsmenge für "Vorräte kaufen" am Dorf-Marktkiosk — hilft
/// über die ersten Baukosten hinweg, bevor man selbst abgebaut hat.
/// Bewusst kleiner als [stationBuyBundle] (kein Ersatz fürs eigene
/// Sammeln/Fördern, nur ein Starthelfer).
const Map<Resource, int> localBuyBundle = {
  Resource.stone: 4,
  Resource.wood: 4,
};

/// Lohn für eine Schicht in der Werkstatt (Kays Feedback: "eine Werkstatt,
/// in der man für Credits arbeiten kann", Roadmap Phase 6: "planetare
/// Wirtschaft"). Bewusst deutlich unter dem, was sich mit Erz/Bauteil-
/// verkauf verdienen lässt (siehe [sellPrices]) — Lohnarbeit ist der
/// verlässliche Grundeinkommen-Weg ohne Rohstoffe, nicht die lohnendste
/// Einnahmequelle, sonst bräuchte man Produktion/Handel gar nicht.
const int workshopWagePerShift = 6;

/// Abklingzeit zwischen zwei Werkstatt-Schichten in Sekunden Spielzeit
/// (siehe [workshopWagePerShift]) — verhindert, dass ein einzelner
/// Tastendruck/Klick zu einer trivialen Credits-Dauerschleife wird.
const double workshopCooldownSeconds = 15;

/// Verkauft [amount] von [resource] aus [inventory] zum hinterlegten
/// Marktpreis (siehe [sellPrices]) und legt den Erlös als [Resource.credits]
/// ins selbe Inventar.
///
/// Gibt die erzielten Credits zurück, oder `null`, wenn [resource] nicht
/// handelbar ist oder nicht genug davon vorhanden war — in beiden Fällen
/// bleibt [inventory] unverändert (kein Teilverkauf).
int? sellResource(Inventory inventory, Resource resource, int amount) {
  if (amount <= 0) return null;
  final price = sellPrices[resource];
  if (price == null) return null;
  if (!inventory.has(resource, amount)) return null;

  final earned = amount * price;
  inventory.craft({resource: amount}, Resource.credits, outputAmount: earned);
  return earned;
}
