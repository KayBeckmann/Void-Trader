/// Ausdauer des Spielers (Konzept-Neustart 28.11.2026, Harvest-Moon-Tage):
/// Arbeit kostet Ausdauer, Schlaf füllt sie auf, Essen gibt etwas zurück.
class Stamina {
  static const double max = 100;

  double _value;

  Stamina([double value = max]) : _value = value.clamp(0, max).toDouble();

  double get value => _value;

  double get fraction => _value / max;

  bool get isExhausted => _value <= 0;

  bool canSpend(double amount) => _value >= amount;

  /// Zieht [amount] ab, falls genug da ist; sonst bleibt alles unverändert.
  bool spend(double amount) {
    if (amount <= 0) return true;
    if (!canSpend(amount)) return false;
    _value -= amount;
    return true;
  }

  void restore(double amount) {
    if (amount <= 0) return;
    _value = (_value + amount).clamp(0, max).toDouble();
  }

  void set(double value) => _value = value.clamp(0, max).toDouble();

  void refill() => _value = max;
}
