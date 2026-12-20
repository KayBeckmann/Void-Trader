import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:vt_system/vt_system.dart';

import '../design_tokens.dart';

/// Galaxiekarte (Roadmap Galaxie 01.12.2026): Allianz-Kern, freie Systeme,
/// unerkundete Systeme außen. Linien sind Torverbindungen, der Hintergrund
/// zeigt den Hyperraum (hell = dicht, rot = Loch).
class GalaxyMapPanel extends StatelessWidget {
  final Galaxy galaxy;
  final String currentSystemId;
  final Set<String> visited;
  final VoidCallback onShowSystem;
  final VoidCallback onClose;

  /// Reichweite des Sprungantriebs (Lj), oder `null` ohne Antrieb.
  final double? jumpRange;
  final String? jumpTargetId;

  /// Hyperraum-Feld als Hintergrund, oder `null`.
  final HyperspaceField? hyperspace;

  /// Unter dieser Dichte springt der eingebaute Antrieb nicht.
  final double holeThreshold;

  /// Systeme, die der Antrieb von hier erreicht (auch über den Kreis
  /// hinaus auf Hyperraum-Straßen).
  final Set<String> reachable;

  /// Tipp auf ein System: auswählen (Sprungziel, Satellit, Aufklärung in
  /// [details]).
  final ValueChanged<String>? onSelectSystem;

  /// Ausgewähltes System und was sich dort tun lässt (unter der Karte).
  final String? selectedId;
  final Widget? details;

  /// Satelliten je System (Kays Entscheidung 20.12.2026).
  final Map<String, SatelliteStatus> satellites;

  const GalaxyMapPanel({
    super.key,
    required this.galaxy,
    required this.currentSystemId,
    required this.visited,
    required this.onShowSystem,
    required this.onClose,
    this.jumpRange,
    this.jumpTargetId,
    this.hyperspace,
    this.holeThreshold = HyperspaceField.holeThreshold,
    this.reachable = const {},
    this.onSelectSystem,
    this.selectedId,
    this.details,
    this.satellites = const {},
  });

  static Color zoneColor(SystemZone zone) => switch (zone) {
    SystemZone.alliance => const Color(0xFF5FD1FF),
    SystemZone.free => const Color(0xFFE0A030),
    SystemZone.unexplored => const Color(0xFF7A7F8C),
    SystemZone.tutorial => const Color(0xFF6FE08A),
  };

  @override
  Widget build(BuildContext context) {
    final current = galaxy.system(currentSystemId);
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
                  const Icon(Icons.blur_on, color: VtColors.accentCyan, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Galaxiekarte${current == null ? '' : ' · du bist in ${current.name}'}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: VtColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${current == null || current.description.isEmpty ? '' : '${current.description} · '}Linien: Sternentore · '
                          '${jumpRange == null ? 'ohne Sprungantrieb nur durch Tore' : 'grün: in Sprungreichweite'} · Tippe ein System an · M/Esc schließt',
                          style: const TextStyle(color: VtColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(onPressed: onShowSystem, icon: const Icon(Icons.public, size: 16), label: const Text('System')),
                  IconButton(onPressed: onClose, icon: const Icon(Icons.close, color: VtColors.textPrimary), tooltip: 'Schließen'),
                ],
              ),
              const SizedBox(height: 8),
              const Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _Legend(zone: SystemZone.alliance, label: 'Allianz — volle Infrastruktur'),
                  _Legend(zone: SystemZone.free, label: 'Freie Systeme — brüchig'),
                  _Legend(zone: SystemZone.unexplored, label: 'Unerkundet — selbst aufbauen'),
                  _HyperLegend(),
                  _SatelliteLegend(),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRect(
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 6,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final layout = _GalaxyLayout(galaxy, currentSystemId, Size(constraints.maxWidth, constraints.maxHeight));
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: onSelectSystem == null
                              ? null
                              : (details) {
                                  final hit = layout.systemAt(details.localPosition);
                                  if (hit != null && hit.id != currentSystemId) onSelectSystem!(hit.id);
                                },
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: _GalaxyPainter(
                              layout: layout,
                              visited: visited,
                              jumpRange: jumpRange,
                              jumpTargetId: jumpTargetId,
                              hyperspace: hyperspace,
                              holeThreshold: holeThreshold,
                              reachable: reachable,
                              selectedId: selectedId,
                              satellites: satellites,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (details case final details?) ...[const SizedBox(height: 8), details],
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final SystemZone zone;
  final String label;

  const _Legend({required this.zone, required this.label});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: GalaxyMapPanel.zoneColor(zone), shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(color: VtColors.textSecondary, fontSize: 12)),
    ],
  );
}

class _HyperLegend extends StatelessWidget {
  const _HyperLegend();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, color: _GalaxyPainter.hyperColor(2, 0.25)),
      const SizedBox(width: 6),
      const Text('Hyperraum — hell: Straße, rot: Loch', style: TextStyle(color: VtColors.textSecondary, fontSize: 12)),
    ],
  );
}

class _SatelliteLegend extends StatelessWidget {
  const _SatelliteLegend();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.satellite_alt, size: 12, color: VtColors.accentCyan),
      SizedBox(width: 6),
      Text('Satellit — blass: unterwegs, rot: verstummt', style: TextStyle(color: VtColors.textSecondary, fontSize: 12)),
    ],
  );
}

/// Lage der Systeme auf dem Bildschirm.
class _GalaxyLayout {
  final Galaxy galaxy;
  final String currentId;
  final Size size;
  late final List<GalaxySystem> shown;
  late final double scale;
  late final Offset center;

  _GalaxyLayout(this.galaxy, this.currentId, this.size) {
    // Das Tutorial-System liegt weit ab — es kommt nur auf die Karte,
    // solange man noch dort ist.
    shown = [
      for (final s in galaxy.systems)
        if (s.zone != SystemZone.tutorial || s.id == currentId) s,
    ];
    final extent = shown.fold(1.0, (m, s) => math.max(m, math.max(s.x.abs(), s.y.abs()))) + 6;
    scale = math.min(size.width, size.height) / (2 * extent);
    center = Offset(size.width / 2, size.height / 2);
  }

  Offset at(GalaxySystem s) => center + Offset(s.x, s.y) * scale;

  GalaxySystem? systemAt(Offset point) {
    GalaxySystem? best;
    var bestDistance = 22.0;
    for (final s in shown) {
      final d = (at(s) - point).distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = s;
      }
    }
    return best;
  }
}

class _GalaxyPainter extends CustomPainter {
  final _GalaxyLayout layout;
  final Set<String> visited;
  final double? jumpRange;
  final String? jumpTargetId;

  final HyperspaceField? hyperspace;
  final double holeThreshold;
  final Set<String> reachable;
  final String? selectedId;
  final Map<String, SatelliteStatus> satellites;

  _GalaxyPainter({
    this.selectedId,
    this.satellites = const {},
    required this.layout,
    required this.visited,
    this.jumpRange,
    this.jumpTargetId,
    this.hyperspace,
    this.holeThreshold = HyperspaceField.holeThreshold,
    this.reachable = const {},
  });

  /// Farbe einer Hyperraum-Zelle: Löcher rot, sonst Violett, je dichter
  /// desto heller.
  static Color hyperColor(double density, double holeThreshold) {
    if (density < holeThreshold) return const Color(0x55C0392B);
    final t = ((density - holeThreshold) / (HyperspaceField.maxDensity - holeThreshold)).clamp(0.0, 1.0);
    return Color.lerp(const Color(0x109B7BFF), const Color(0x889B7BFF), t)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final galaxy = layout.galaxy;
    final currentId = layout.currentId;
    final current = galaxy.system(currentId);
    Offset at(GalaxySystem s) => layout.at(s);

    final field = hyperspace;
    if (field != null) {
      const n = HyperspaceField.size, cell = HyperspaceField.cellSize, extent = HyperspaceField.extent;
      final side = cell * layout.scale;
      for (var row = 0; row < n; row++) {
        for (var col = 0; col < n; col++) {
          final topLeft = layout.center + Offset(-extent + col * cell, -extent + row * cell) * layout.scale;
          canvas.drawRect(Rect.fromLTWH(topLeft.dx, topLeft.dy, side + 0.5, side + 0.5), Paint()..color = hyperColor(field.density[row * n + col], holeThreshold));
        }
      }
    }

    // Sprungreichweite um das aktuelle System.
    final range = jumpRange;
    if (range != null && current != null && current.zone != SystemZone.tutorial) {
      canvas.drawCircle(at(current), range * layout.scale, Paint()..color = const Color(0x146FE08A));
      canvas.drawCircle(
        at(current),
        range * layout.scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x886FE08A),
      );
    }

    final linkPaint = Paint()
      ..color = const Color(0x665FD1FF)
      ..strokeWidth = 1.5;
    for (final (a, b) in galaxy.links) {
      canvas.drawLine(at(a), at(b), linkPaint);
    }
    for (final s in layout.shown) {
      final p = at(s);
      final color = GalaxyMapPanel.zoneColor(s.zone);
      final known = s.zone != SystemZone.unexplored || visited.contains(s.id);
      canvas.drawCircle(p, s.zone == SystemZone.alliance ? 7 : 5, Paint()..color = known ? color : color.withValues(alpha: 0.5));
      if (visited.contains(s.id)) {
        canvas.drawCircle(
          p,
          10,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = color.withValues(alpha: 0.6),
        );
      }
      if (reachable.contains(s.id) && s.id != jumpTargetId) {
        canvas.drawCircle(
          p,
          12,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xAA6FE08A),
        );
      }
      if (s.id == jumpTargetId) {
        canvas.drawCircle(
          p,
          13,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFF6FE08A),
        );
      }
      if (s.id == selectedId) {
        canvas.drawRect(
          Rect.fromCenter(center: p, width: 34, height: 34),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFFFDBE53),
        );
      }
      if (satellites[s.id] case final status?) {
        final q = p + const Offset(11, -11);
        final color = switch (status) {
          SatelliteStatus.active => VtColors.accentCyan,
          SatelliteStatus.travelling => VtColors.accentCyan.withValues(alpha: 0.45),
          SatelliteStatus.lost => const Color(0xFFE44537),
        };
        canvas.drawRect(Rect.fromCenter(center: q, width: 5, height: 5), Paint()..color = color);
        canvas.drawLine(q - const Offset(6, 0), q + const Offset(6, 0), Paint()..color = color..strokeWidth = 1.5);
      }
      if (s.id == currentId) {
        canvas.drawCircle(
          p,
          15,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white,
        );
      }
      if (s.zone == SystemZone.unexplored && !visited.contains(s.id) && s.id != jumpTargetId && s.id != selectedId && !satellites.containsKey(s.id)) continue;
      final text = TextPainter(
        text: TextSpan(
          text: s.name,
          style: TextStyle(color: s.id == currentId ? Colors.white : color, fontSize: 11, fontWeight: s.id == currentId ? FontWeight.bold : FontWeight.normal),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, p + Offset(-text.width / 2, 12));
    }
  }

  @override
  bool shouldRepaint(_GalaxyPainter old) =>
      old.layout.currentId != layout.currentId || old.visited.length != visited.length || old.jumpRange != jumpRange || old.jumpTargetId != jumpTargetId || old.layout.size != layout.size ||
      old.hyperspace != hyperspace || old.reachable.length != reachable.length || old.selectedId != selectedId || !mapEquals(old.satellites, satellites);
}
