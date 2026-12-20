import 'dart:math' as math;

import 'galaxy.dart';

/// Eine Strecke, auf der NPC-Händler oder Piraten im Hintergrund durch den
/// Hyperraum springen; [weight] = Sprünge je Tag.
typedef HyperRoute = ({GalaxySystem from, GalaxySystem to, double weight});

/// Der Hyperraum (Kays Entscheidung 20.12.2026): ein Feld über der
/// Galaxiekarte, anfangs fast überall gleich dicht. Sprünge ziehen Dichte
/// aus der Umgebung auf die genutzte Strecke — die Gesamtmenge bleibt
/// erhalten. So entstehen Hyperraum-Straßen, daneben dünnt das Feld aus,
/// bis Löcher entstehen, aus denen kein Sprung mehr gelingt. Eine schwache
/// Ausgleichsströmung glättet ungenutzte Straßen und Löcher langsam wieder.
///
/// Raster: [size] × [size] Zellen zu [cellSize] Lj um die Galaxiemitte.
class HyperspaceField {
  static const double cellSize = 4;
  static const int size = 28;
  static const double extent = size * cellSize / 2;

  /// Dichte, die ein Feld anfangs im Mittel hat.
  static const double baseDensity = 1;

  /// Höchste Dichte einer Zelle.
  static const double maxDensity = 3;

  /// Unter dieser Dichte gelingt mit einem gewöhnlichen Sprungantrieb kein
  /// Sprung (Hyperraumantriebe kommen mit weniger aus, siehe
  /// `ShipModule.hyperThreshold`).
  static const double holeThreshold = 0.25;

  /// Wie weit eine genutzte Zelle Dichte heranzieht (Zellen, Chebyshev).
  static const int pullRadius = 2;
  static const double pullRate = 0.03;

  /// Höchstens dieser Anteil seiner Dichte fließt an einem Tag aus einer
  /// Zelle ab.
  static const double maxOutflow = 0.3;

  /// Ausgleich zwischen Nachbarzellen je Tag.
  static const double diffusion = 0.01;

  /// So viel Verkehr bleibt nach einem Tag in Erinnerung.
  static const double trafficRetention = 0.85;

  /// Tage NPC-Verkehr vor Spielbeginn: Die Straßen der Allianz gibt es
  /// schon.
  static const int warmupDays = 60;

  final List<double> density;
  final List<double> traffic;

  HyperspaceField._(this.density, this.traffic);

  /// Fast gleichmäßiges Feld: Grunddichte mit leichtem, geglättetem
  /// Rauschen aus [seed].
  factory HyperspaceField.initial(int seed) {
    final random = math.Random(seed * 53 + 7);
    final raw = List<double>.generate(size * size, (_) => random.nextDouble() * 2 - 1);
    final density = List<double>.filled(size * size, baseDensity);
    for (var row = 0; row < size; row++) {
      for (var col = 0; col < size; col++) {
        var sum = 0.0;
        var count = 0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final c = col + dx, r = row + dy;
            if (c < 0 || r < 0 || c >= size || r >= size) continue;
            sum += raw[r * size + c];
            count++;
          }
        }
        density[row * size + col] = baseDensity + 0.4 * sum / count;
      }
    }
    return HyperspaceField._(density, List<double>.filled(size * size, 0));
  }

  /// Anfangsfeld für [galaxy] samt [warmupDays] Tagen NPC-Verkehr.
  factory HyperspaceField.forGalaxy(Galaxy galaxy) {
    final field = HyperspaceField.initial(galaxy.seed);
    final routes = npcRoutes(galaxy);
    for (var day = 0; day < warmupDays; day++) {
      field.simulateDay(routes);
    }
    return field;
  }

  /// Hintergrundverkehr: Händler auf allen Torverbindungen (zwischen
  /// Allianz-Systemen dichter), Piraten von jedem freien System zum
  /// nächsten unerkundeten.
  static List<HyperRoute> npcRoutes(Galaxy galaxy) {
    final routes = <HyperRoute>[];
    for (final (a, b) in galaxy.links) {
      if (a.zone == SystemZone.tutorial || b.zone == SystemZone.tutorial) continue;
      final alliance = (a.zone == SystemZone.alliance ? 1 : 0) + (b.zone == SystemZone.alliance ? 1 : 0);
      routes.add((from: a, to: b, weight: switch (alliance) {
        2 => 3.0,
        1 => 1.5,
        _ => 1.0,
      }));
    }
    final unexplored = [for (final s in galaxy.systems) if (s.zone == SystemZone.unexplored) s];
    if (unexplored.isNotEmpty) {
      for (final free in galaxy.systems.where((s) => s.zone == SystemZone.free)) {
        final hideout = unexplored.reduce((a, b) => a.distanceTo(free) <= b.distanceTo(free) ? a : b);
        routes.add((from: free, to: hideout, weight: 0.5));
      }
    }
    return routes;
  }

  static int _axis(double v) => ((v + extent) / cellSize).floor().clamp(0, size - 1);

  /// Zelle zu einer Position auf der Galaxiekarte (Lj); Positionen
  /// außerhalb liegen in der Randzelle.
  static int cellOf(double x, double y) => _axis(y) * size + _axis(x);

  double densityAt(double x, double y) => density[cellOf(x, y)];

  double densityOf(GalaxySystem system) => densityAt(system.x, system.y);

  /// Zellen auf der Strecke von (ax, ay) nach (bx, by), jede einmal, in
  /// Flugrichtung.
  static List<int> cellsAlong(double ax, double ay, double bx, double by) {
    final length = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    final steps = math.max(1, (length / (cellSize / 4)).ceil());
    final cells = <int>[];
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final cell = cellOf(ax + (bx - ax) * t, ay + (by - ay) * t);
      if (!cells.contains(cell)) cells.add(cell);
    }
    return cells;
  }

  /// Mittlere Dichte auf der Strecke zwischen [from] und [to].
  double meanAlong(GalaxySystem from, GalaxySystem to) {
    final cells = cellsAlong(from.x, from.y, to.x, to.y);
    return cells.fold(0.0, (sum, c) => sum + density[c]) / cells.length;
  }

  /// Ein Sprung von [from] nach [to]: Die Strecke zählt als Verkehr.
  void recordJump(GalaxySystem from, GalaxySystem to, [double weight = 1]) {
    for (final cell in cellsAlong(from.x, from.y, to.x, to.y)) {
      traffic[cell] += weight;
    }
  }

  /// Ein Tag mit dem Hintergrundverkehr [routes].
  void simulateDay(List<HyperRoute> routes) {
    for (final route in routes) {
      recordJump(route.from, route.to, route.weight);
    }
    advanceDay();
  }

  /// Gesamtmenge — bleibt bei [advanceDay] erhalten.
  double get total => density.fold(0.0, (a, b) => a + b);

  /// Ein Tag vergeht: Genutzte Zellen ziehen Dichte aus weniger genutzten
  /// Nachbarn, dann gleicht sich das Feld ein wenig aus, und der Verkehr
  /// verblasst.
  void advanceDay() {
    _pull();
    _diffuse();
    for (var i = 0; i < traffic.length; i++) {
      traffic[i] *= trafficRetention;
    }
  }

  double _pullRequest(int to, int from) {
    final t = traffic[to], tn = traffic[from];
    if (tn >= t) return 0;
    final headroom = math.max(0.0, 1 - density[to] / maxDensity);
    return pullRate * (t - tn) / (t + 1) * density[from] * headroom;
  }

  void _forPullPairs(void Function(int to, int from) visit) {
    for (var row = 0; row < size; row++) {
      for (var col = 0; col < size; col++) {
        final to = row * size + col;
        if (traffic[to] <= 0) continue;
        for (var dy = -pullRadius; dy <= pullRadius; dy++) {
          for (var dx = -pullRadius; dx <= pullRadius; dx++) {
            if (dx == 0 && dy == 0) continue;
            final c = col + dx, r = row + dy;
            if (c < 0 || r < 0 || c >= size || r >= size) continue;
            visit(to, r * size + c);
          }
        }
      }
    }
  }

  void _pull() {
    // Erst alle Anfragen gegen den Stand vom Tagesbeginn, dann je Quelle
    // auf [maxOutflow] begrenzen — so hängt nichts von der Reihenfolge ab.
    final requested = List<double>.filled(density.length, 0);
    _forPullPairs((to, from) => requested[from] += _pullRequest(to, from));
    final scale = [
      for (var i = 0; i < density.length; i++)
        requested[i] > maxOutflow * density[i] ? maxOutflow * density[i] / requested[i] : 1.0,
    ];
    final delta = List<double>.filled(density.length, 0);
    _forPullPairs((to, from) {
      final amount = _pullRequest(to, from) * scale[from];
      delta[to] += amount;
      delta[from] -= amount;
    });
    for (var i = 0; i < density.length; i++) {
      density[i] += delta[i];
    }
  }

  void _diffuse() {
    final delta = List<double>.filled(density.length, 0);
    for (var row = 0; row < size; row++) {
      for (var col = 0; col < size; col++) {
        final a = row * size + col;
        for (final b in [if (col + 1 < size) a + 1, if (row + 1 < size) a + size]) {
          final flux = diffusion * (density[a] - density[b]);
          delta[a] -= flux;
          delta[b] += flux;
        }
      }
    }
    for (var i = 0; i < density.length; i++) {
      density[i] += delta[i];
    }
  }

  /// Spielstand: Dichte und Verkehr in Tausendsteln.
  Map<String, Object> toJson() => {
    'density': [for (final d in density) (d * 1000).round()],
    'traffic': [for (final t in traffic) (t * 1000).round()],
  };

  /// Gegenstück zu [toJson]; ein unpassender Stand liefert `null`.
  static HyperspaceField? fromJson(Map<String, dynamic> json) {
    final d = json['density'], t = json['traffic'];
    if (d is! List || t is! List || d.length != size * size || t.length != size * size) return null;
    return HyperspaceField._(
      [for (final v in d) (v as num) / 1000],
      [for (final v in t) (v as num) / 1000],
    );
  }
}
