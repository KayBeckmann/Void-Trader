part of '../void_trader_game.dart';

/// Bilanz-Simulation (Roadmap Kolonie 19.12.2026, Etappe 4; Kay: „Die
/// Kolonie, auf der der Spieler ist, läuft voll. Alle anderen rechnen nur
/// Bilanzen“). Abwesende Kolonien ticken nicht jeden Frame mit; ihre Zeit
/// sammelt sich in [ColonyRecord.pendingSeconds] und wird beim Tageswechsel
/// und beim Landen in groben Schritten mit denselben Regeln für Produktion,
/// Strom und Drohnen nachgerechnet. Ausgelassene Zeit (Schlafen) zählt wie
/// überall sonst nicht.
extension VoidTraderColonyBalance on VoidTraderGame {
  /// Schrittweite beim Nachrechnen (Sekunden).
  static const double catchUpStep = 1;

  /// Höchstens so viel wird auf einmal nachgerechnet (zwei Spieltage).
  double get _maxCatchUp => dayNightCycle.dayLengthSeconds * 2;

  /// Ob [settlement] eine Kolonie ist, in der der Spieler gerade nicht
  /// steht — dann ihr Eintrag, sonst `null`.
  ColonyRecord? _absentColony(Settlement settlement) {
    final record = colonies[settlement.id];
    if (record == null) return null;
    final here = mode.value == GameMode.planet && _site.id == settlement.id;
    return here ? null : record;
  }

  void _catchUpAbsentColonies() {
    for (final record in colonies.values) {
      final settlement = settlements[record.bodyId];
      if (settlement == null || _absentColony(settlement) == null) continue;
      _catchUpColony(record);
    }
  }

  /// Rechnet die gesammelte Zeit einer Kolonie nach.
  void _catchUpColony(ColonyRecord record) {
    final seconds = math.min(record.pendingSeconds, _maxCatchUp);
    record.pendingSeconds = 0;
    final settlement = settlements[record.bodyId];
    if (settlement == null || seconds <= 0) return;
    final dayLength = dayNightCycle.dayLengthSeconds;
    final now = dayNightCycle.timeOfDay * dayLength;
    _inSite(settlement, () {
      _rebuildPowerNetworks();
      var done = 0.0;
      while (done < seconds) {
        final dt = math.min(catchUpStep, seconds - done);
        done += dt;
        _virtualTimeOfDay = ((now - (seconds - done)) / dayLength) % 1.0;
        for (final layer in settlement.productionLayers.entries) {
          _tickProduction(dt, layer.key, layer.value);
        }
        _tickPower(dt, rebuild: false);
        _sampleColonyPower(settlement, dt);
        _tickDrones(dt);
      }
      _virtualTimeOfDay = null;
    });
  }
}
