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

/// Ring einer Reiseroute: ebenfalls 32 Drehrichtungen.
const double laneRingSize = 32;

/// Bild-Index im Drehrichtungs-Streifen für den Winkel [angle] (0 = oben).
int rotationFrame(double angle) {
  final turns = angle / (2 * 3.141592653589793);
  return ((turns * shipFrames).round() % shipFrames + shipFrames) % shipFrames;
}

/// Alle Bilder der Flugszene, einmal geladen.
class SpaceSprites {
  final Image ship;
  final Image freighter;
  final Image sun;
  final Image gateRing;
  final Image gateCore;
  final Image stationTrade;
  final Image stationOutpost;
  final Map<String, Image> planets;
  final Map<int, Image> asteroids;
  final List<Image> nebulae;
  final Image laneRing;
  final Image wreck;
  final Image anomaly;
  final Image targetBuoy;
  final Image targetDrone;
  final Image spaceDrone;
  final Image missile;
  final Image explosion;

  SpaceSprites._({
    required this.ship,
    required this.freighter,
    required this.sun,
    required this.gateRing,
    required this.gateCore,
    required this.stationTrade,
    required this.stationOutpost,
    required this.planets,
    required this.asteroids,
    required this.nebulae,
    required this.laneRing,
    required this.wreck,
    required this.anomaly,
    required this.targetBuoy,
    required this.targetDrone,
    required this.spaceDrone,
    required this.missile,
    required this.explosion,
  });

  static Future<SpaceSprites> load(StarSystem system) async {
    Future<Image> img(String name) => Flame.images.load('space/$name.png');
    final planets = <String, Image>{};
    for (final body in system.bodies) {
      if (body.kind != null) planets[body.id] = await img('planet_${body.id}');
    }
    return SpaceSprites._(
      ship: await img('ship_pionier'),
      freighter: await img('freighter'),
      sun: await img('sun'),
      gateRing: await img('gate_ring'),
      gateCore: await img('gate_core'),
      stationTrade: await img('station_trade'),
      stationOutpost: await img('station_outpost'),
      planets: planets,
      asteroids: {for (final size in const [16, 24, 32]) size: await img('asteroids_$size')},
      nebulae: [for (var i = 0; i < 3; i++) await img('nebula_$i')],
      laneRing: await img('lane_ring'),
      wreck: await img('wreck'),
      anomaly: await img('anomaly'),
      targetBuoy: await img('target_buoy'),
      targetDrone: await img('target_drone'),
      spaceDrone: await img('space_drone'),
      missile: await img('missile'),
      explosion: await img('explosion'),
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
