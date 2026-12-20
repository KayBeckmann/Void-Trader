import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextStyle;
import 'package:vt_system/vt_system.dart';

import 'space_sprites.dart';

/// Zeichnet Umlaufbahnen, Sonne, Planeten, Monde, Stationen und das
/// Sternentor samt Namen, wenn das Schiff in der Nähe ist.
class SystemBodiesComponent extends Component {
  final StarSystem system;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;
  final Vector2 Function() shipPosition;

  /// Gerade gewähltes Navigationsziel (bekommt einen Rahmen).
  final String? Function() navTarget;

  SystemBodiesComponent({
    required this.system,
    required this.sprites,
    required this.visibleRect,
    required this.shipPosition,
    required this.navTarget,
  }) : super(priority: -50);

  double _time = 0;
  final Paint _orbitPaint = Paint()
    ..color = const Color(0x995A6988)
    ..isAntiAlias = false;
  final Paint _glowPaint = Paint()..isAntiAlias = false;
  final Paint _corePaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;
  final Paint _targetPaint = Paint()
    ..color = const Color(0xFF76E4FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..isAntiAlias = false;

  static final TextPaint _label = TextPaint(
    style: const TextStyle(color: Color(0xFFC0CBDC), fontSize: 10, fontWeight: FontWeight.bold, shadows: [Shadow(color: Color(0xFF0A0C18), offset: Offset(1, 1))]),
  );

  @override
  void update(double dt) {
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final view = visibleRect();
    if (!view.isFinite || view.isEmpty) return;
    final images = sprites();
    _renderOrbits(canvas, view);
    final ship = shipPosition();
    final target = navTarget();
    for (final body in system.bodies) {
      final reach = body.radius * 1.8 + 120;
      if (body.x + reach < view.left || body.x - reach > view.right || body.y + reach < view.top || body.y - reach > view.bottom) continue;
      switch (body.type) {
        case CelestialBodyType.star:
          _renderSun(canvas, body, images);
        case CelestialBodyType.station:
          drawPixelSprite(canvas, body.variant == 1 ? images.stationOutpost : images.stationTrade, body.x, body.y);
          _renderBeacon(canvas, body);
        case CelestialBodyType.stargate:
          drawPixelSprite(canvas, images.gateRing, body.x, body.y);
          _corePaint.color = Color.fromRGBO(255, 255, 255, 0.55 + 0.25 * math.sin(_time * 1.6));
          drawPixelSprite(canvas, images.gateCore, body.x, body.y, paint: _corePaint);
        default:
          final image = images.planets[body.id];
          if (image != null) drawPixelSprite(canvas, image, body.x, body.y, scale: images.planetScales[body.id] ?? spacePixel);
      }
      if (body.id == target) {
        final r = body.radius + 14;
        canvas.drawRect(Rect.fromCenter(center: Offset(body.x, body.y), width: r * 2, height: r * 2), _targetPaint);
      }
      final dx = body.x - ship.x;
      final dy = body.y - ship.y;
      if (body.type != CelestialBodyType.star && dx * dx + dy * dy < 900 * 900) {
        _label.render(canvas, body.name, Vector2(body.x, body.y + body.radius + 10), anchor: Anchor.topCenter);
      }
    }
  }

  /// Gepunktete Umlaufbahnen der Planeten um die Sonne — nur der sichtbare
  /// Bogen wird gezeichnet.
  void _renderOrbits(Canvas canvas, Rect view) {
    final centerAngle = math.atan2(view.center.dy, view.center.dx);
    final halfDiagonal = math.sqrt(view.width * view.width + view.height * view.height) / 2;
    for (final body in system.bodies) {
      if (body.type != CelestialBodyType.planet && body.type != CelestialBodyType.homePlanet && body.type != CelestialBodyType.gasGiant) continue;
      final r = body.distanceTo(0, 0);
      final distanceToView = (view.center.distance - r).abs();
      if (distanceToView > halfDiagonal) continue;
      const spacing = 24.0;
      final steps = (2 * math.pi * r / spacing).floor();
      var from = 0, to = steps;
      if (r > halfDiagonal * 2) {
        final span = math.min(math.pi, halfDiagonal * 1.5 / r);
        from = ((centerAngle - span) / (2 * math.pi) * steps).floor();
        to = ((centerAngle + span) / (2 * math.pi) * steps).ceil();
      }
      for (var i = from; i <= to; i++) {
        final a = i / steps * 2 * math.pi;
        final x = math.cos(a) * r;
        final y = math.sin(a) * r;
        if (!view.contains(Offset(x, y))) continue;
        canvas.drawRect(Rect.fromLTWH((x / spacePixel).roundToDouble() * spacePixel, (y / spacePixel).roundToDouble() * spacePixel, spacePixel, spacePixel), _orbitPaint);
      }
    }
  }

  void _renderSun(Canvas canvas, CelestialBody body, SpaceSprites images) {
    // Weiches, pulsierendes Leuchten in gestuften Ringen hinter der Sonne.
    final pulse = 1 + 0.04 * math.sin(_time * 0.8);
    for (final (scale, alpha) in const [(3.2, 0.05), (2.4, 0.08), (1.8, 0.12)]) {
      _glowPaint.color = Color.fromRGBO(253, 190, 83, alpha);
      canvas.drawCircle(Offset(body.x, body.y), body.radius * scale * pulse, _glowPaint);
    }
    drawPixelSprite(canvas, images.sun, body.x, body.y);
  }

  /// Blinkendes Positionslicht an Stationen.
  void _renderBeacon(Canvas canvas, CelestialBody body) {
    if ((_time * 1.5) % 1 > 0.5) return;
    _glowPaint.color = const Color(0xFFE44537);
    canvas.drawRect(Rect.fromLTWH(body.x - spacePixel, body.y - body.radius - 4, spacePixel * 2, spacePixel * 2), _glowPaint);
  }
}

/// Zeichnet die sichtbaren Asteroiden aus den Größen-Sheets.
class AsteroidLayerComponent extends Component {
  final List<Asteroid> asteroids;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;

  AsteroidLayerComponent({required this.asteroids, required this.sprites, required this.visibleRect}) : super(priority: -40);

  @override
  void render(Canvas canvas) {
    final view = visibleRect().inflate(40);
    if (!view.isFinite || view.isEmpty) return;
    final sheets = sprites().asteroids;
    for (final asteroid in asteroids) {
      if (asteroid.depleted || !view.contains(Offset(asteroid.x, asteroid.y))) continue;
      final size = asteroid.radius.round();
      final sheet = sheets[size] ?? sheets[16]!;
      final px = size.toDouble();
      final src = Rect.fromLTWH(asteroid.variant * px, asteroid.kind.index * px, px, px);
      drawPixelSprite(canvas, sheet, asteroid.x, asteroid.y, src: src);
    }
  }
}

/// Wracks und (mit Tiefenradar) Anomalien. Durchsuchte Wracks werden blass.
class SiteLayerComponent extends Component {
  final List<SpaceSite> sites;
  final SpaceSprites Function() sprites;
  final Rect Function() visibleRect;
  final bool Function(SpaceSite site) visible;
  final bool Function(SpaceSite site) looted;

  SiteLayerComponent({required this.sites, required this.sprites, required this.visibleRect, required this.visible, required this.looted})
    : super(priority: -42);

  double _time = 0;
  final Paint _paint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;

  static final TextPaint _label = TextPaint(
    style: const TextStyle(color: Color(0xFFB57EDC), fontSize: 9, shadows: [Shadow(color: Color(0xFF0A0C18), offset: Offset(1, 1))]),
  );

  @override
  void update(double dt) {
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final view = visibleRect().inflate(60);
    if (!view.isFinite || view.isEmpty) return;
    final images = sprites();
    for (final site in sites) {
      if (!view.contains(Offset(site.x, site.y)) || !visible(site)) continue;
      final done = looted(site);
      if (site.kind == SiteKind.wreck) {
        _paint.color = Color.fromRGBO(255, 255, 255, done ? 0.45 : 1);
        drawPixelSprite(canvas, images.wreck, site.x, site.y, paint: _paint);
      } else {
        _paint.color = Color.fromRGBO(255, 255, 255, done ? 0.25 : 0.55 + 0.35 * math.sin(_time * 2.2));
        drawPixelSprite(canvas, images.anomaly, site.x, site.y, paint: _paint);
      }
      if (!done) _label.render(canvas, site.name, Vector2(site.x, site.y + 36), anchor: Anchor.topCenter);
    }
  }
}
