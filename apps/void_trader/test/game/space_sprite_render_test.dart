import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:void_trader/game/space/space_sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ui.Image> atlas() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 3072, 96),
      ui.Paint()..color = const ui.Color(0xFFFF0000),
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(2976, 0, 96, 96),
      ui.Paint()..color = const ui.Color(0xFF0000FF),
    );
    final picture = recorder.endRecording();
    final result = await picture.toImage(3072, 96);
    picture.dispose();
    return result;
  }

  test(
    'last ship frame samples physical texels and keeps the 48-unit footprint',
    () async {
      final image = await atlas();
      addTearDown(image.dispose);
      const logical = ui.Rect.fromLTWH(31 * 24, 0, 24, 24);
      expect(
        spriteSourceRect(image, logical),
        const ui.Rect.fromLTWH(2976, 0, 96, 96),
      );
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      drawPixelSprite(canvas, image, 50, 50, src: logical);
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(100, 100);
      addTearDown(rendered.dispose);
      picture.dispose();
      final bytes = (await rendered.toByteData())!;
      int channel(int x, int y, int c) => bytes.getUint8((y * 100 + x) * 4 + c);
      expect(channel(50, 50, 2), 255); // Blue last frame, not red first frame.
      expect(channel(50, 50, 0), 0);
      expect(channel(26, 50, 3), 255);
      expect(channel(73, 50, 3), 255);
      expect(channel(24, 50, 3), 0);
      expect(channel(75, 50, 3), 0);
    },
  );

  test('whole images and generated planet scale preserve world size', () async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      const ui.Rect.fromLTWH(0, 0, 224, 224),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(224, 224);
    picture.dispose();
    addTearDown(image.dispose);
    expect(
      spriteSourceRect(image, null),
      const ui.Rect.fromLTWH(0, 0, 224, 224),
    );
    final output = ui.PictureRecorder();
    // A generated planet twice the template radius: 224 world units.
    drawPixelSprite(ui.Canvas(output), image, 150, 150, scale: spacePixel * 2);
    final outputPicture = output.endRecording();
    final rendered = await outputPicture.toImage(300, 300);
    outputPicture.dispose();
    addTearDown(rendered.dispose);
    final bytes = (await rendered.toByteData())!;
    int alpha(int x) => bytes.getUint8((150 * 300 + x) * 4 + 3);
    expect(alpha(38), 255);
    expect(alpha(261), 255);
    expect(alpha(36), 0);
    expect(alpha(263), 0);
  });
}
