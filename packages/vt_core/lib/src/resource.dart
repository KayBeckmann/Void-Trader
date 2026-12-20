/// Sammelbare/verarbeitbare Rohstoffe (Roadmap Phase 4: Produktionskette).
///
/// Startet bewusst schmal mit dem, was aktuell tatsächlich gesammelt werden
/// kann (Abbau von Stein/Erz, siehe vt_world). Wasser (Fluid-Entnahme) kommt
/// als eigene Interaktion später dazu.
enum Resource {
  stone,
  ore,

  /// Holz aus abgeholztem Wald (Roadmap: "Holz/Wald", Kays Feedback
  /// 2026-09-27). Baumaterial für Hütte/Zaun/Leiter und Zutat für
  /// Bauteile/Werkzeuge neben Stein/Erz — siehe `basicComponentRecipe` und
  /// die entsprechenden `BuildingDefinition`s in vt_content.
  wood,

  /// Verarbeitetes Bauteil (Roadmap Phase 4: Werkbank/Schmelzer-Ausgabe).
  /// Wird aus Rohstoffen gecraftet, nicht direkt in der Welt gesammelt.
  component,

  /// Zahlungsmittel (Roadmap Phase 6: planetare Wirtschaft). Entsteht durch
  /// Verkauf am Markt, wird nirgends direkt in der Welt gesammelt. Lebt
  /// bewusst im selben Inventar wie alle anderen Ressourcen statt in einer
  /// separaten "Wallet" — Verkaufen ist damit einfach eine weitere
  /// Umwandlung wie [Inventory.craft].
  credits,

  /// Schiffs-Treibstoff (Roadmap Phase 9, V9: "Treibstoffverbrauch").
  /// Bewusst nur an Handelsstationen käuflich (siehe
  /// `stationBuyPrices`/`stationBuyBundle` in vt_content), nicht auf dem
  /// Planeten abbaubar oder zurückverkaufbar — echte Förderung/Raffinerie
  /// sind ein späterer Schritt. Lebt ausschließlich im Schiffsfrachtraum
  /// ([Ship.cargo]), nicht im Spieler-Inventar — siehe
  /// `VoidTraderGame._isTransportableCargo`, das Treibstoff bewusst von
  /// `loadCargoAt`/`unloadCargoAt` ausnimmt.
  fuel,

  /// Nahrung aus geernteten Feldern (Roadmap Phase 1: "Feld vorbereiten",
  /// Leitentscheidung: Harvest-Moon-Identität). Entsteht ausschließlich
  /// über die Acker-Ernte (siehe `Crop` in vt_core, `VoidTraderGame.
  /// tendFarmlandAt`), nicht durch Abbau. Noch ohne Verbrauch durch
  /// NPCs/Spieler (Roadmap Phase 6: "NPCs verbrauchen Nahrung/Wasser" ist
  /// ein späterer Schritt) — V1 ist bewusst nur die Sammel-/Anbauseite.
  food,

  /// Gesteins-, Erz- oder Pflanzenprobe für die Forschung (Konzept-Neustart
  /// 28.11.2026). Fällt beim Abbau und Ernten zufällig an und wird am
  /// Forschungsterminal in Forschungspunkte umgewandelt.
  sample,

  /// Metallbarren aus dem Schmelzofen (Erz + Holz), Grundstoff für
  /// Metallbau, Generator, Werft und Schiffsteile.
  ingot,

  /// Schaltkreis (Elektronik), aus Barren und Erz an der Werkbank.
  circuit,

  /// Kohle — Steinkohle aus Höhlenflözen oder Holzkohle aus dem
  /// Kohlenmeiler, im Spiel dasselbe (Feedback 28.11.2026). Brennstoff für
  /// den Generator: besser als Holz, schlechter als Treibstoff.
  coal,

  /// Schiffsteile aus der Werft (Akt 3): Rumpfplatte, Triebwerk und
  /// Navigationskern. Zusammen mit Treibstoff ergeben sie das eigene Schiff.
  hullPlate,
  thruster,
  navCore,

  /// Seltene Kristalle aus Asteroiden und Landezonen (Weltraum-Roadmap
  /// 29.11.2026) — wertvolle Handelsware und Stoff für bessere Module.
  crystal,

  /// Gas aus der Atmosphäre des Gasriesen (Gas-Sammler), wird in der
  /// Raffinerie zu Treibstoff.
  gas,

  /// Kolonie-Kit (Roadmap Kolonie 19.12.2026, Etappe 1): Landekapsel,
  /// Wohnmodul, Generator, Lager und Forschungsterminal samt Startvorrat in
  /// einer Fracht. Gekauft an Allianz-Werften; beim Gründen einer Kolonie
  /// wird es verbraucht.
  colonyKit,

  /// Medizin (Kolonie Etappe 3): Bedarf der Siedlungen ab Stufe Siedlung,
  /// fehlt sie, werden Siedler krank. Gibt es an Forschungs-, Handels- und
  /// Garnisonsstationen.
  medicine,

  /// Luxusgüter (Kolonie Etappe 3): Bedarf ab Stufe Kolonie, an
  /// Handelsstationen.
  luxury,

  /// Erkundungssatellit (20.12.2026): springt selbst in ein fremdes System
  /// und deckt es nach und nach auf. An Forschungsstationen, mit Forschung
  /// auch aus der eigenen Werft.
  satellite,
}
