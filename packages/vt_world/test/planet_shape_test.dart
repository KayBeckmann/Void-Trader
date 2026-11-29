import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_world/vt_world.dart';

/// Umlaufende Welten mit Polen (Kays Entscheidung 29.11.2026: Variante 2 für
/// alle Welten).
void main() {
  const z = ZLevel.surface;
  final world = World.planet(1);
  const w = World.planetCircumference;

  test('wer nach Osten läuft, kommt von Westen wieder an', () {
    for (final x in [0, 17, -300, 839, -840]) {
      for (final y in [-20, 5, 120]) {
        expect(world.tileAt(x + w, y, z).type, world.tileAt(x, y, z).type, reason: '($x, $y)');
        expect(world.tileAt(x - w, y, z).type, world.tileAt(x, y, z).type);
      }
    }
    expect(world.wrapX(w ~/ 2), -w ~/ 2);
    expect(world.wrapX(-w ~/ 2 - 1), w ~/ 2 - 1);
    expect(world.deltaX(w ~/ 2 - 2, -w ~/ 2 + 3), 5);
  });

  test('die Naht ist unsichtbar: das Rauschen ist in x periodisch', () {
    final noise = NoiseField(seed: 7, scale: 40, periodX: w);
    for (var y = -50; y < 50; y += 7) {
      expect(noise.valueAt(w ~/ 2, y), closeTo(noise.valueAt(-w ~/ 2, y), 1e-12));
      expect(noise.valueAt(w ~/ 2 - 1, y), closeTo(noise.valueAt(-w ~/ 2 - 1, y), 1e-12));
    }
  });

  test('Änderungen und Gebäude gelten über die Naht hinweg', () {
    world.setTileAt(w ~/ 2 + 3, 10, z, const Tile(TileType.farmland));
    expect(world.tileAt(-w ~/ 2 + 3, 10, z).type, TileType.farmland);
    expect(world.tileTypeChanges.keys.any((k) => k.x == -w ~/ 2 + 3 && k.y == 10), isTrue);

    world.setTileAt(w ~/ 2 - 1, 30, z, const Tile(TileType.grass));
    world.setTileAt(-w ~/ 2, 30, z, const Tile(TileType.grass));
    expect(world.placeBuildingAt(w ~/ 2 - 1, 30, z, BuildingType.storage), isTrue);
    expect(world.buildingAt(-w ~/ 2 - 1, 30, z), BuildingType.storage);
    final visible = world.buildingsIntersecting(minX: -w ~/ 2 - 3, minY: 29, maxX: -w ~/ 2 + 3, maxY: 31, z: z).toList();
    expect(visible.single.x, -w ~/ 2 - 1, reason: 'Kopie jenseits der Naht an der Bildschirmposition');
  });

  test('am Pol ist Schluss: Polareis blockiert, lässt sich nicht abbauen oder bebauen', () {
    const pole = World.planetPolarLatitude;
    expect(world.movementBlockReasonAt(0, pole, z), contains('Polareis'));
    expect(world.movementBlockReasonAt(0, -pole, z), contains('Polareis'));
    expect(world.mineTileAt(0, pole + 2, z), isNull);
    expect(world.placeBuildingAt(0, pole - 1, z, BuildingType.landingPad), isFalse, reason: 'ragt ins Polareis');
    expect(world.isPolar(pole - 1), isFalse);
  });

  test('ohne Form bleibt die Welt eine unendliche Ebene (Landezonen)', () {
    final plain = World(1);
    expect(plain.wrapX(5000), 5000);
    expect(plain.isPolar(100000), isFalse);
  });

  test('das Sichtgedächtnis zählt beide Seiten der Naht als dieselbe Kachel', () {
    final tracker = ExplorationTracker(wrapWidth: w);
    tracker.update({(x: w ~/ 2 + 1, y: 0)});
    expect(tracker.stateAt(-w ~/ 2 + 1, 0), VisibilityState.visible);
    tracker.reveal([(x: -w ~/ 2 - 4, y: 2)]);
    expect(tracker.stateAt(w ~/ 2 - 4, 2), VisibilityState.seenButNotVisible);
  });
}
