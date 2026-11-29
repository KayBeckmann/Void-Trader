import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';

/// Radar rechts oben in der Flugszene: das Schiff in der Mitte (Norden
/// oben), Kontakte im Umkreis [range] als farbige Punkte, das
/// Navigationsziel als Pfeil am Rand.
class RadarPanel extends StatelessWidget {
  final List<RadarContact> contacts;
  final double range;
  final double shipAngle;

  /// Richtung zum Navigationsziel (0 = oben), `null` ohne Ziel.
  final double? targetBearing;
  final double size;

  const RadarPanel({super.key, required this.contacts, required this.range, required this.shipAngle, this.targetBearing, this.size = 170});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: VtColors.panelBackground,
        shape: BoxShape.circle,
        border: Border.all(color: VtColors.panelBorder),
      ),
      child: CustomPaint(
        painter: _RadarPainter(contacts: contacts, range: range, shipAngle: shipAngle, targetBearing: targetBearing),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final List<RadarContact> contacts;
  final double range;
  final double shipAngle;
  final double? targetBearing;

  _RadarPainter({required this.contacts, required this.range, required this.shipAngle, required this.targetBearing});

  static Color colorFor(RadarKind kind) => switch (kind) {
    RadarKind.star => const Color(0xFFFDBE53),
    RadarKind.planet => VtColors.accentGreen,
    RadarKind.station => VtColors.accentCyan,
    RadarKind.gate => const Color(0xFFB57EDC),
    RadarKind.asteroid => const Color(0xFF8B9BB4),
    RadarKind.ring => const Color(0xFF43E1B3),
    RadarKind.oreAsteroid => const Color(0xFFE38628),
    RadarKind.crystalAsteroid => const Color(0xFF76E4FF),
    RadarKind.wreck => const Color(0xFFE44537),
    RadarKind.anomaly => const Color(0xFFB57EDC),
    RadarKind.target => const Color(0xFFFDBE53),
    RadarKind.freighter => const Color(0xFFE38628),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;
    final ring = Paint()
      ..color = VtColors.panelBorder
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius * 0.5, ring);
    canvas.drawLine(center.translate(-radius, 0), center.translate(radius, 0), ring);
    canvas.drawLine(center.translate(0, -radius), center.translate(0, radius), ring);

    final scale = radius / range;
    final dot = Paint();
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius)));
    for (final contact in contacts) {
      final p = center + Offset(contact.dx, contact.dy) * scale;
      dot.color = colorFor(contact.kind);
      final r = switch (contact.kind) {
        RadarKind.asteroid || RadarKind.oreAsteroid || RadarKind.crystalAsteroid || RadarKind.ring => 1.5,
        RadarKind.wreck || RadarKind.anomaly || RadarKind.target || RadarKind.freighter => 3.0,
        _ => math.max(3.0, contact.radius * scale),
      };
      if (contact.kind == RadarKind.station) {
        canvas.drawRect(Rect.fromCenter(center: p, width: 6, height: 6), dot);
      } else {
        canvas.drawCircle(p, r, dot);
      }
    }
    canvas.restore();

    // Schiff als Dreieck in Flugrichtung.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(shipAngle);
    final ship = Path()
      ..moveTo(0, -7)
      ..lineTo(5, 5)
      ..lineTo(0, 2)
      ..lineTo(-5, 5)
      ..close();
    canvas.drawPath(ship, Paint()..color = Colors.white);
    canvas.restore();

    final bearing = targetBearing;
    if (bearing != null) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(bearing);
      final arrow = Path()
        ..moveTo(0, -radius - 2)
        ..lineTo(6, -radius + 9)
        ..lineTo(-6, -radius + 9)
        ..close();
      canvas.drawPath(arrow, Paint()..color = const Color(0xFF76E4FF));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => true;
}
