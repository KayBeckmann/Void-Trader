import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vt_system/vt_system.dart';

import '../design_tokens.dart';

/// Key der Kartenfläche (für Tests).
const systemMapCanvasKey = Key('systemMapCanvas');

/// Vollbild-Systemkarte der Flugszene (Taste M, Weltraum-Roadmap
/// 29.11.2026): Sonne, Umlaufbahnen, Planeten, Gasriese mit Monden,
/// Asteroidengürtel, Stationen, Sternentor und das eigene Schiff. Ein Tipp
/// auf einen Ort setzt ihn als Navigationsziel; die Liste rechts tut
/// dasselbe (bequemer auf dem Handy).
class SystemMapPanel extends StatelessWidget {
  final StarSystem system;
  final double shipX;
  final double shipY;
  final double shipAngle;
  final String? navTargetId;

  /// Entdeckte Wracks und Anomalien; durchsuchte erscheinen blass.
  final List<SpaceSite> sites;
  final Set<String> lootedSites;
  final List<({double x, double y})> freighters;
  final Set<String> outpostIds;
  final ValueChanged<String> onSelectBody;
  final VoidCallback onClose;

  /// Wechselt zur Galaxiekarte; ohne Rückruf kein Knopf.
  final VoidCallback? onShowGalaxy;

  /// Baustellen im All (bernsteinfarben).
  final List<({double x, double y})> buildSites;

  /// Aufklärungsbild eines fremden Systems (Satelliten, 20.12.2026): Stand
  /// je Körper statt Entfernung, kein eigenes Schiff. Veraltete Körper
  /// ([staleBodies]) erscheinen blass.
  final Map<String, String>? bodyNotes;
  final Set<String> staleBodies;

  /// Zweite Kopfzeile statt der Bedienhilfe.
  final String? subtitle;

  const SystemMapPanel({
    this.onShowGalaxy,
    this.buildSites = const [],
    this.bodyNotes,
    this.staleBodies = const {},
    this.subtitle,
    super.key,
    required this.system,
    required this.shipX,
    required this.shipY,
    required this.shipAngle,
    required this.navTargetId,
    this.sites = const [],
    this.lootedSites = const {},
    this.freighters = const [],
    this.outpostIds = const {},
    required this.onSelectBody,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final selectable = system.bodies.where((b) => b.type != CelestialBodyType.star).toList()
      ..sort((a, b) => a.distanceTo(shipX, shipY).compareTo(b.distanceTo(shipX, shipY)));
    return Container(
      color: const Color(0xF20A0C18),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.public, color: VtColors.accentCyan, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${bodyNotes == null ? 'Systemkarte' : 'Aufklärung'}: ${system.name}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: VtColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(subtitle ?? 'Grün: Reiserouten · Tippe ein Ziel an · Mausrad/zwei Finger zoomen · M/Esc schließt', style: const TextStyle(color: VtColors.textMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                  if (onShowGalaxy != null) TextButton.icon(onPressed: onShowGalaxy, icon: const Icon(Icons.blur_on, size: 16), label: const Text('Galaxie')),
                  IconButton(onPressed: onClose, icon: const Icon(Icons.close, color: VtColors.textPrimary), tooltip: 'Schließen'),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth > 700;
                    final map = _MapCanvas(
                      buildSites: buildSites,
                      sites: sites,
                      lootedSites: lootedSites,
                      freighters: freighters,
                      outpostIds: outpostIds,
                      system: system,
                      shipX: shipX,
                      shipY: shipY,
                      shipAngle: shipAngle,
                      navTargetId: navTargetId,
                      onSelectBody: onSelectBody,
                      showShip: bodyNotes == null,
                      staleBodies: staleBodies,
                    );
                    final list = _BodyList(bodies: selectable, shipX: shipX, shipY: shipY, navTargetId: navTargetId, onSelect: onSelectBody, notes: bodyNotes);
                    if (!wide) {
                      return Column(
                        children: [
                          Expanded(flex: 3, child: map),
                          const SizedBox(height: 8),
                          Expanded(flex: 2, child: list),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: map),
                        const SizedBox(width: 12),
                        SizedBox(width: 260, child: list),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapCanvas extends StatefulWidget {
  final List<({double x, double y})> buildSites;
  final List<SpaceSite> sites;
  final Set<String> lootedSites;
  final List<({double x, double y})> freighters;
  final Set<String> outpostIds;
  final StarSystem system;
  final double shipX;
  final double shipY;
  final double shipAngle;
  final String? navTargetId;
  final ValueChanged<String> onSelectBody;
  final bool showShip;
  final Set<String> staleBodies;

  const _MapCanvas({
    this.showShip = true,
    this.staleBodies = const {},
    this.buildSites = const [],
    required this.sites,
    required this.lootedSites,
    this.freighters = const [],
    this.outpostIds = const {},
    required this.system,
    required this.shipX,
    required this.shipY,
    required this.shipAngle,
    required this.navTargetId,
    required this.onSelectBody,
  });

  @override
  State<_MapCanvas> createState() => _MapCanvasState();
}

/// Karte mit Zoom (Mausrad, zwei Finger): Punkte und Namen bleiben dabei
/// gleich groß, nur die Abstände wachsen — so trennt sich das enge innere
/// System.
class _MapCanvasState extends State<_MapCanvas> {
  final TransformationController _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final projection = _Projection(widget.system, size);
        return ClipRect(
          child: InteractiveViewer(
            transformationController: _transform,
            minScale: 1,
            maxScale: 12,
            child: AnimatedBuilder(
              animation: _transform,
              builder: (context, _) {
                final zoom = _transform.value.getMaxScaleOnAxis();
                return GestureDetector(
                  key: systemMapCanvasKey,
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    CelestialBody? best;
                    var bestDistance = double.infinity;
                    for (final body in widget.system.bodies) {
                      if (body.type == CelestialBodyType.star) continue;
                      final distance = (projection.toScreen(body.x, body.y) - details.localPosition).distance;
                      if (distance < 28 / zoom && distance < bestDistance) {
                        best = body;
                        bestDistance = distance;
                      }
                    }
                    if (best != null) widget.onSelectBody(best.id);
                  },
                  child: CustomPaint(
                    size: size,
                    painter: _SystemMapPainter(
                      buildSites: widget.buildSites,
                      sites: widget.sites,
                      lootedSites: widget.lootedSites,
                      freighters: widget.freighters,
                      outpostIds: widget.outpostIds,
                      system: widget.system,
                      projection: projection,
                      shipX: widget.shipX,
                      shipY: widget.shipY,
                      shipAngle: widget.shipAngle,
                      navTargetId: widget.navTargetId,
                      zoom: zoom,
                      showShip: widget.showShip,
                      staleBodies: widget.staleBodies,
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Bildet Weltraum-Einheiten auf die Kartenfläche ab (Sonne in der Mitte,
/// Systemgrenze passt hinein).
class _Projection {
  final Offset center;
  final double scale;

  _Projection(StarSystem system, Size size)
    : center = Offset(size.width / 2, size.height / 2),
      scale = (math.min(size.width, size.height) / 2 - 16) / system.boundaryRadius;

  Offset toScreen(double x, double y) => center + Offset(x, y) * scale;
}

class _SystemMapPainter extends CustomPainter {
  final List<({double x, double y})> buildSites;
  final List<SpaceSite> sites;
  final Set<String> lootedSites;
  final List<({double x, double y})> freighters;
  final Set<String> outpostIds;
  final StarSystem system;
  final _Projection projection;
  final double shipX;
  final double shipY;
  final double shipAngle;
  final String? navTargetId;

  /// Aktueller Zoom der Karte; Punkte, Linien und Schrift werden durch ihn
  /// geteilt, damit sie auf dem Bildschirm gleich groß bleiben.
  final double zoom;

  final bool showShip;
  final Set<String> staleBodies;

  _SystemMapPainter({
    this.showShip = true,
    this.staleBodies = const {},
    this.buildSites = const [],
    this.sites = const [],
    this.lootedSites = const {},
    this.freighters = const [],
    this.outpostIds = const {},
    required this.system,
    required this.projection,
    required this.shipX,
    required this.shipY,
    required this.shipAngle,
    required this.navTargetId,
    this.zoom = 1,
  });

  static Color colorFor(CelestialBody body) => switch (body.type) {
    CelestialBodyType.star => const Color(0xFFFDBE53),
    CelestialBodyType.homePlanet => VtColors.accentGreen,
    CelestialBodyType.station => VtColors.accentCyan,
    CelestialBodyType.stargate => const Color(0xFFB57EDC),
    CelestialBodyType.gasGiant => const Color(0xFFEAA56C),
    _ => switch (body.kind) {
      PlanetKind.ice => const Color(0xFFC0E8FF),
      PlanetKind.volcanic => const Color(0xFFE38628),
      PlanetKind.desert => const Color(0xFFFCBC8F),
      _ => const Color(0xFF8B9BB4),
    },
  };

  @override
  void paint(Canvas canvas, Size size) {
    final z = zoom;
    final orbit = Paint()
      ..color = const Color(0x553A4466)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / z;
    final center = projection.center;

    for (final belt in system.belts) {
      final band = Paint()
        ..color = const Color(0x338B9BB4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (belt.outerRadius - belt.innerRadius) * projection.scale;
      canvas.drawCircle(center, (belt.innerRadius + belt.outerRadius) / 2 * projection.scale, band);
    }
    for (final body in system.bodies) {
      if (body.type == CelestialBodyType.planet || body.type == CelestialBodyType.homePlanet || body.type == CelestialBodyType.gasGiant) {
        canvas.drawCircle(center, body.distanceTo(0, 0) * projection.scale, orbit);
      }
    }
    canvas.drawCircle(center, system.boundaryRadius * projection.scale, orbit..color = const Color(0x33E44537));

    // Reiserouten: Ringbahnen, Speichen und Ausstiege.
    final lanePaint = Paint()
      ..color = const Color(0x8843E1B3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / z;
    final exitPaint = Paint()..color = const Color(0xFF43E1B3);
    final brokenPaint = Paint()
      ..color = const Color(0xCCE44537)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 / z;
    for (final lane in lanes.lanes) {
      switch (lane) {
        case RingLane(:final radius):
          canvas.drawCircle(center, radius * projection.scale, lanePaint);
        case SpokeLane():
          canvas.drawLine(projection.toScreen(lane.startX, lane.startY), projection.toScreen(lane.endX, lane.endY), lanePaint);
      }
      // Unterbrochene Abschnitte rot (Etappe 3).
      for (final exit in lane.exits) {
        if (!lanes.segmentBroken(lane, exit, 1)) continue;
        final next = lanes.nextExitAfter(lane, exit, 1);
        if (next == null) continue;
        final length = lane.travelDistance(exit.s, next.s, 1);
        final path = Path();
        for (var i = 0; i <= 16; i++) {
          final p = lane.pointAt((exit.s + length * i / 16) % lane.length);
          final q = projection.toScreen(p.x, p.y);
          i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
        }
        canvas.drawPath(path, brokenPaint);
      }
    }
    final brokenExitPaint = Paint()..color = const Color(0xFFE44537);
    for (final (index, node) in lanes.nodes.indexed) {
      canvas.drawCircle(projection.toScreen(node.x, node.y), (lanes.nodeBroken(index) ? 3 : 2) / z, lanes.nodeBroken(index) ? brokenExitPaint : exitPaint);
    }

    for (final body in system.bodies) {
      final p = projection.toScreen(body.x, body.y);
      final color = colorFor(body);
      final paint = Paint()..color = staleBodies.contains(body.id) ? color.withValues(alpha: 0.4) : color;
      final r = switch (body.type) {
            CelestialBodyType.star => 10.0,
            CelestialBodyType.gasGiant => 8.0,
            CelestialBodyType.moon => 3.0,
            CelestialBodyType.station => 4.0,
            _ => 5.5,
          } /
          z;
      if (body.type == CelestialBodyType.station) {
        canvas.drawRect(Rect.fromCenter(center: p, width: r * 2, height: r * 2), paint);
      } else if (body.type == CelestialBodyType.stargate) {
        canvas.drawCircle(p, 6 / z, paint..style = PaintingStyle.stroke..strokeWidth = 2.5 / z);
      } else {
        canvas.drawCircle(p, r, paint);
      }
      if (outpostIds.contains(body.id)) {
        // Außenposten: oranger Rahmen.
        canvas.drawRect(
          Rect.fromCenter(center: p, width: r * 2 + 8 / z, height: r * 2 + 8 / z),
          Paint()
            ..color = const Color(0xFFE38628)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / z,
        );
      }
      if (body.id == navTargetId) {
        canvas.drawCircle(
          p,
          r + 6 / z,
          Paint()
            ..color = const Color(0xFF76E4FF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 / z,
        );
      }
      // Monde und Stationen erst beim Hineinzoomen beschriften, sonst
      // überdecken sie die Namen ihrer Planeten.
      final crowded = body.type == CelestialBodyType.moon || body.type == CelestialBodyType.station;
      if (!crowded || z >= 3) {
        final text = TextPainter(
          text: TextSpan(text: body.name, style: TextStyle(color: VtColors.textSecondary, fontSize: 11 / z)),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(canvas, p + Offset(-text.width / 2, r + 3 / z));
      }
    }

    // Baustellen als bernsteinfarbene Quadrate (Etappe 5).
    final sitePaint = Paint()
      ..color = const Color(0xFFE0A030)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 / z;
    for (final b in buildSites) {
      canvas.drawRect(Rect.fromCenter(center: projection.toScreen(b.x, b.y), width: 9 / z, height: 9 / z), sitePaint);
    }

    // Transporter als kleine orange Rauten.
    final freighterPaint = Paint()..color = const Color(0xFFE38628);
    for (final f in freighters) {
      final p = projection.toScreen(f.x, f.y);
      final d = 3.5 / z;
      canvas.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - d)
          ..lineTo(p.dx + d, p.dy)
          ..lineTo(p.dx, p.dy + d)
          ..lineTo(p.dx - d, p.dy)
          ..close(),
        freighterPaint,
      );
    }
    for (final site in sites) {
      final p = projection.toScreen(site.x, site.y);
      final looted = lootedSites.contains(site.id);
      final color = site.kind == SiteKind.wreck ? const Color(0xFFE44537) : const Color(0xFFB57EDC);
      final paint = Paint()..color = looted ? color.withValues(alpha: 0.35) : color;
      final r = 4 / z;
      canvas.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - r)
          ..lineTo(p.dx + r, p.dy)
          ..lineTo(p.dx, p.dy + r)
          ..lineTo(p.dx - r, p.dy)
          ..close(),
        paint,
      );
      if (!looted && z >= 2) {
        final text = TextPainter(
          text: TextSpan(text: site.name, style: TextStyle(color: color, fontSize: 10 / z)),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(canvas, p + Offset(-text.width / 2, r + 2 / z));
      }
    }

    if (!showShip) return;
    // Schiff
    final ship = projection.toScreen(shipX, shipY);
    canvas.save();
    canvas.translate(ship.dx, ship.dy);
    canvas.scale(1 / z);
    canvas.rotate(shipAngle);
    canvas.drawPath(
      Path()
        ..moveTo(0, -8)
        ..lineTo(6, 6)
        ..lineTo(0, 3)
        ..lineTo(-6, 6)
        ..close(),
      Paint()..color = Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SystemMapPainter old) => true;

  /// Das Routennetz steht fest — einmal je System bauen.
  static final Expando<LaneNetwork> _networks = Expando();
  LaneNetwork get lanes => _networks[system] ??= system.buildLanes();
}

class _BodyList extends StatelessWidget {
  final List<CelestialBody> bodies;
  final double shipX;
  final double shipY;
  final String? navTargetId;
  final ValueChanged<String> onSelect;

  /// Stand je Körper (Aufklärung) statt der Entfernung zum Schiff.
  final Map<String, String>? notes;

  const _BodyList({required this.bodies, required this.shipX, required this.shipY, required this.navTargetId, required this.onSelect, this.notes});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: VtColors.panelBackground,
        borderRadius: BorderRadius.circular(VtRadii.panel),
        border: Border.all(color: VtColors.panelBorder),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
        padding: const EdgeInsets.all(6),
        children: [
          for (final body in bodies)
            ListTile(
              dense: true,
              selected: body.id == navTargetId,
              selectedTileColor: const Color(0x335FD1FF),
              leading: Icon(Icons.circle, size: 12, color: _SystemMapPainter.colorFor(body)),
              title: Text(body.name, style: const TextStyle(color: VtColors.textPrimary, fontSize: 13)),
              subtitle: Text(
                '${body.description} · ${notes?[body.id] ?? _distance(body.distanceTo(shipX, shipY) - body.radius)}',
                style: const TextStyle(color: VtColors.textMuted, fontSize: 11),
              ),
              onTap: () => onSelect(body.id),
            ),
        ],
        ),
      ),
    );
  }

  static String _distance(double units) {
    final value = math.max(0.0, units);
    if (value < 1000) return '${value.round()} m';
    return '${(value / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }
}
