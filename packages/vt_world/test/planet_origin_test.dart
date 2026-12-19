import 'package:test/test.dart';
import 'package:vt_world/vt_world.dart';

/// Standortwahl einer Kolonie (19.12.2026): eine Welt mit [World.origin]
/// zeigt denselben Planeten, nur verschoben; die Startzone wandert mit.
void main() {
  const origin = (x: 420, y: -130);
  final planet = World.planet(5, climate: PlanetClimate.desert);
  final shifted = World.planet(5, climate: PlanetClimate.desert, origin: origin);

  test('Gelände entspricht dem Planeten an der gewählten Stelle', () {
    var same = 0, total = 0;
    for (var y = -60; y <= 60; y += 7) {
      for (var x = -80; x <= 80; x += 9) {
        // Startzonen (Puffer um (0, 0) beider Welten) ausnehmen.
        if (x.abs() <= 20 && y.abs() <= 20) continue;
        final ax = x + origin.x, ay = y + origin.y;
        if (ax.abs() <= 20 && ay.abs() <= 20) continue;
        total++;
        if (shifted.surfaceTypeAt(x, y) == planet.surfaceTypeAt(ax, ay)) same++;
      }
    }
    expect(same, total);
  });

  test('Pole wandern mit, die Startzone bleibt begehbar', () {
    const latitude = World.planetPolarLatitude;
    expect(shifted.isPolar(latitude - origin.y), isTrue);
    expect(shifted.isPolar(latitude - origin.y - 1), isFalse);
    expect(shifted.isPolar(-latitude - origin.y + 1), isFalse);
    expect(shifted.latitudeOf(0), origin.y);
    for (var y = -3; y <= 3; y++) {
      for (var x = -3; x <= 3; x++) {
        expect(shifted.tileAt(x, y, ZLevel.surface).isWalkable, isTrue, reason: '($x, $y)');
      }
    }
  });

  test('ohne Verschiebung bleibt alles wie bisher', () {
    final plain = World.planet(5, climate: PlanetClimate.desert, origin: (x: 0, y: 0));
    for (var x = -100; x <= 100; x += 13) {
      expect(plain.surfaceTypeAt(x, 40), planet.surfaceTypeAt(x, 40));
    }
  });
}
