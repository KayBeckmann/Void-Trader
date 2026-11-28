/// Eine angebaute Pflanze auf einem Acker-Tile (Roadmap Phase 1: "Feld
/// vorbereiten", Leitentscheidung: Harvest-Moon-Identität).
///
/// Seit dem Konzept-Neustart (28.11.2026) wächst eine Pflanze über Nacht
/// statt im Sekundentakt: mit jedem neuen Tag ([growOvernight]) eine Stufe,
/// erntereif nach [nightsToRipen] Nächten (seit dem Feedback vom
/// 28.11.2026 eine: das Startdorf soll in unter einer Stunde zu schaffen
/// sein). Agrartechnik (Tech) verdoppelt den Ertrag in der Spielschicht.
///
/// Bewusst ohne Bezug zu vt_world/Position, analog zu `vt_drones.Drone`
/// und `vt_npc.Npc`: die Spielschicht entscheidet, wo eine Crop steht und
/// was Ernten bedeutet.
class Crop {
  int nightsGrown;
  final int nightsToRipen;

  Crop({this.nightsGrown = 0, this.nightsToRipen = defaultNightsToRipen})
    : assert(nightsGrown >= 0, 'nightsGrown darf nicht negativ sein'),
      assert(nightsToRipen > 0, 'nightsToRipen muss positiv sein');

  /// Nächte bis zur Ernte.
  static const int defaultNightsToRipen = 1;

  /// Wachstumsfortschritt in `[0, 1]`.
  double get growthProgress => (nightsGrown / nightsToRipen).clamp(0.0, 1.0);

  bool get isReady => nightsGrown >= nightsToRipen;

  /// Ein Tag ist vergangen: eine Wachstumsstufe (bei [stages] > 1 mehrere).
  void growOvernight([int stages = 1]) {
    if (stages <= 0 || isReady) return;
    nightsGrown = (nightsGrown + stages).clamp(0, nightsToRipen);
  }
}
