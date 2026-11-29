import 'dart:ui';

import 'package:flame/flame.dart';
import 'package:vt_system/vt_system.dart';

/// Ein Sprite-Pixel deckt zwei Weltraum-Einheiten ab — wie auf dem Planeten
/// (16-px-Kachel = 32 Einheiten). So haben beide Szenen dieselbe Pixelgröße.
const double spacePixel = 2;

/// Anzahl der Drehrichtungen im Schiffs-Streifen (siehe
/// tools/art/space_art.py).
const int shipFrames = 32;
const double shipFrameSize = 24;

/// Alle Bilder der Flugszene, einmal geladen.
class SpaceSprites {
  final Image ship;
  final Image sun;
  final Image gateRing;
  final Image gateCore;
  final Image stationTrade;
  final Image stationOutpost;
  final Map<String, Image> planets;
  final Map<int, Image> asteroids;
  final List<Image> nebulae;

  SpaceSprites._({
    required this.ship,
    required this.sun,
    required this.gateRing,
    required this.gateCore,
    required this.stationTrade,
    required this.stationOutpost,
    required this.planets,
    required this.asteroids,
    required this.nebulae,
  });

  static Future<SpaceSprites> load(StarSystem system) async {
    Future<Image> img(String name) => Flame.images.load('space/$name.png');
    final planets = <String, Image>{};
    for (final body in system.bodies) {
      if (body.kind != null) planets[body.id] = await img('planet_${body.id}');
    }
    return SpaceSprites._(
      ship: await img('ship_pionier'),
      sun: await img('sun'),
      gateRing: await img('gate_ring'),
      gateCore: await img('gate_core'),
      stationTrade: await img('station_trade'),
      stationOutpost: await img('station_outpost'),
      planets: planets,
      asteroids: {for (final size in const [16, 24, 32]) size: await img('asteroids_$size')},
      nebulae: [for (var i = 0; i < 3; i++) await img('nebula_$i')],
    );
  }
}

final Paint pixelPaint = Paint()
  ..filterQuality = FilterQuality.none
  ..isAntiAlias = false;

/// Zeichnet [image] (oder einen Ausschnitt [src]) mittig auf ([x], [y]) in
/// doppelter Größe (ein Sprite-Pixel = [spacePixel] Einheiten).
void drawPixelSprite(Canvas canvas, Image image, double x, double y, {Rect? src, double scale = spacePixel, Paint? paint}) {
  final source = src ?? Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
  final w = source.width * scale;
  final h = source.height * scale;
  // Auf das Sprite-Pixelraster runden, damit nichts zwischen Pixeln liegt.
  final left = ((x - w / 2) / scale).roundToDouble() * scale;
  final top = ((y - h / 2) / scale).roundToDouble() * scale;
  canvas.drawImageRect(image, source, Rect.fromLTWH(left, top, w, h), paint ?? pixelPaint);
}
