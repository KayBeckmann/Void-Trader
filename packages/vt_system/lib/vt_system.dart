/// Weltraum für Void Trader (Weltraum-Roadmap 29.11.2026): Sternsystem mit
/// Himmelskörpern und Asteroidengürtel, Arcade-Flugphysik des Schiffs.
///
/// Reine Dart-Simulation ohne Flutter-/Flame-Bezug (siehe
/// docs/ARCHITECTURE.md: "Dart-Core zuerst") — Darstellung, Andocken,
/// Handel und Eingabe leben in der Spielschicht (`apps/void_trader`).
library;

export 'src/asteroid_field.dart';
export 'src/celestial_body.dart';
export 'src/combat.dart';
export 'src/construction.dart';
export 'src/freight_route.dart';
export 'src/galaxy.dart';
export 'src/hyperspace.dart';
export 'src/satellites.dart';
export 'src/ship_flight.dart';
export 'src/star_system.dart';
export 'src/trade_lane.dart';
