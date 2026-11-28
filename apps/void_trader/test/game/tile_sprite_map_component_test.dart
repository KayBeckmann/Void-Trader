import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_world/vt_world.dart' as vt_world;
import 'package:void_trader/game/tile_sprite_map_component.dart';

void main() {
  group('TileSpriteMapComponent Sprites', () {
    test('jede Sprite-Datei existiert im Asset-Ordner', () {
      for (final file in TileSpriteMapComponent.spriteFiles) {
        expect(File('assets/pixel-art/$file').existsSync(), isTrue, reason: file);
      }
    });

    test('jeder Gebäudetyp hat ein Sprite aus der Liste', () {
      for (final type in BuildingType.values) {
        final file = TileSpriteMapComponent.buildingFileFor(type);
        expect(TileSpriteMapComponent.buildingFiles, contains(file), reason: '$type');
      }
    });

    test('Zäune wählen ihr Sprite nach den Nachbarn', () {
      expect(
        TileSpriteMapComponent.buildingFileFor(BuildingType.fence, fenceHorizontal: true),
        'buildings/fence_h.png',
      );
      expect(
        TileSpriteMapComponent.buildingFileFor(BuildingType.fence, fenceVertical: true),
        'buildings/fence_v.png',
      );
      expect(TileSpriteMapComponent.buildingFileFor(BuildingType.fence), 'buildings/fence_post.png');
    });
  });

  group('TileSpriteMapComponent.groundFor', () {
    test('Wald, Fels und Erz stehen an der Oberfläche auf Wiese', () {
      for (final type in [
        vt_world.TileType.forest,
        vt_world.TileType.stone,
        vt_world.TileType.ore,
      ]) {
        expect(TileSpriteMapComponent.groundFor(type, vt_world.ZLevel.surface), GroundStyle.grass);
      }
    });

    test('unter Tage gibt es Höhlenboden und Felswand', () {
      expect(
        TileSpriteMapComponent.groundFor(vt_world.TileType.path, vt_world.ZLevel.caves),
        GroundStyle.caveFloor,
      );
      expect(
        TileSpriteMapComponent.groundFor(vt_world.TileType.rockWall, vt_world.ZLevel.caves),
        GroundStyle.rockWall,
      );
    });

    test('Wald bekommt einen Baum, Fels einen Felsbrocken', () {
      expect(
        TileSpriteMapComponent.objectFileFor(vt_world.TileType.forest, 0, 1),
        startsWith('objects/'),
      );
      expect(
        TileSpriteMapComponent.objectFileFor(vt_world.TileType.stone, 0, 1),
        startsWith('objects/rock_'),
      );
      expect(TileSpriteMapComponent.objectFileFor(vt_world.TileType.grass, 0, 1), isNull);
    });

    test('Varianten-Hash ist stabil und nicht negativ', () {
      expect(TileSpriteMapComponent.variantFor(3, -7), TileSpriteMapComponent.variantFor(3, -7));
      expect(TileSpriteMapComponent.variantFor(-100, 55), greaterThanOrEqualTo(0));
    });
  });
}
