import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';

/// Zeichnet die fliegenden Arbeitsdrohnen der aktuellen Ebene (Feedback
/// 28.11.2026: „Die Drohnen sollen sich bewegen“): Sprite mit leichtem
/// Schweben, Schatten am Boden und einem farbigen Kästchen, solange sie etwas
/// tragen. Die Position kommt jeden Frame aus [Drone.x]/[Drone.y].
class DroneLayerComponent extends Component {
  final List<Drone> Function() dronesProvider;
  final double tileSize;

  DroneLayerComponent({required this.dronesProvider, required this.tileSize});

  Image? _image;
  double _time = 0;
  final Paint _spritePaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;
  final Paint _shadowPaint = Paint()..color = const Color(0x55000000);
  final Paint _cargoPaint = Paint();
  final Paint _fallbackPaint = Paint()..color = const Color(0xFFFDBE53);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    try {
      _image = await Flame.images.load('buildings/drone.png');
    } on Object {
      // Ohne Sprite (Tests) zeichnen wir einen einfachen Ersatz.
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    for (final drone in dronesProvider()) {
      final cx = drone.x * tileSize;
      final cy = drone.y * tileSize;
      final docked = drone.state == DroneState.charging || (drone.state == DroneState.idle && drone.atHome);
      final bob = docked ? 0.0 : math.sin(_time * 5 + drone.id) * 2;
      final lift = docked ? 4.0 : 12.0;

      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy + tileSize * 0.3), width: tileSize * 0.5, height: tileSize * 0.18),
        _shadowPaint,
      );
      final rect = Rect.fromCenter(
        center: Offset(cx, (cy - lift + bob).roundToDouble()),
        width: tileSize,
        height: tileSize,
      );
      final image = _image;
      if (image == null) {
        canvas.drawOval(rect.deflate(tileSize * 0.25), _fallbackPaint);
      } else {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          rect,
          _spritePaint,
        );
      }
      final carried = _mainCargo(drone);
      if (carried != null) {
        _cargoPaint.color = _cargoColor(carried);
        canvas.drawRect(
          Rect.fromCenter(center: rect.bottomCenter.translate(0, -2), width: tileSize * 0.25, height: tileSize * 0.2),
          _cargoPaint,
        );
      }
    }
  }

  static Resource? _mainCargo(Drone drone) {
    Resource? best;
    var bestAmount = 0;
    for (final entry in drone.cargo.snapshot.entries) {
      if (entry.value > bestAmount) {
        bestAmount = entry.value;
        best = entry.key;
      }
    }
    return best;
  }

  static Color _cargoColor(Resource resource) => switch (resource) {
    Resource.ore => const Color(0xFFE38628),
    Resource.wood => const Color(0xFF763B36),
    Resource.food => const Color(0xFF84C669),
    Resource.stone => const Color(0xFF8B9BB4),
    _ => const Color(0xFFE4EDF9),
  };
}
