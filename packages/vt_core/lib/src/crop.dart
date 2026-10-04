/// Eine angebaute Pflanze auf einem Acker-Tile (Roadmap Phase 1: "Feld
/// vorbereiten", Leitentscheidung: Harvest-Moon-Identität). V1 ist bewusst
/// minimal: keine Wachstumsstufen-Grafik, keine Bewässerung, keine
/// Jahreszeiten, kein Saatgut-Verbrauch — nur ein einzelner Wachstums-
/// fortschritt, der nach [growthDurationSeconds] erntereif ist.
///
/// Bewusst ohne Bezug zu vt_world/Position, analog zu `vt_drones.Drone`
/// und `vt_npc.Npc`: [tick] verwaltet nur den inneren Zustand, die
/// Spielschicht entscheidet, wo eine Crop steht und was Ernten bedeutet.
class Crop {
  /// Wachstumsfortschritt in `[0, 1]`. Bei `1.0` ist die Pflanze erntereif
  /// und wächst nicht weiter (kein Verderben/Überreifen in V1).
  double growthProgress;

  Crop({this.growthProgress = 0.0})
    : assert(
        growthProgress >= 0 && growthProgress <= 1,
        'growthProgress muss in [0,1] liegen',
      );

  /// Wachstumsdauer bis zur Erntereife, in Sekunden Spielzeit.
  static const double growthDurationSeconds = 60;

  bool get isReady => growthProgress >= 1.0;

  /// Ein Simulationsschritt. Tut nichts, wenn bereits erntereif oder
  /// [dtSeconds] nicht positiv ist.
  void tick(double dtSeconds) {
    if (dtSeconds <= 0 || isReady) return;
    growthProgress = (growthProgress + dtSeconds / growthDurationSeconds).clamp(
      0.0,
      1.0,
    );
  }
}
