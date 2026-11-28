/// Drohnenlogik für Void Trader (Roadmap Phase 8: "Drohnenlogik und
/// Automatisierung").
///
/// Reine Dart-Simulation ohne Flutter-/Flame-Bezug (siehe
/// docs/ARCHITECTURE.md: "Dart-Core zuerst"): eine [Drone] fliegt per
/// Zustandsautomat zwischen Hub, Arbeitsziel und Lager. Was ein Ziel ist und
/// was Arbeit bewirkt, liefert die Spielschicht über [DroneWorld].
library;

export 'src/drone.dart';
