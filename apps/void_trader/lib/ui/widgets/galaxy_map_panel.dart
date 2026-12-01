import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vt_system/vt_system.dart';

import '../design_tokens.dart';

/// Galaxiekarte (Roadmap Galaxie 01.12.2026): Allianz-Kern, freie Systeme,
/// unerkundete Systeme außen. Linien sind Torverbindungen.
class GalaxyMapPanel extends StatelessWidget {
  final Galaxy galaxy;
  final String currentSystemId;
  final Set<String> visited;
  final VoidCallback onShowSystem;
  final VoidCallback onClose;

  const GalaxyMapPanel({super.key, required this.galaxy, required this.currentSystemId, required this.visited, required this.onShowSystem, required this.onClose});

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
                          '${current == null || current.description.isEmpty ? '' : '${current.description} · '}Linien: Sternentore · Mausrad/zwei Finger zoomen · M/Esc schließt',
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
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRect(
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 6,
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _GalaxyPainter(galaxy: galaxy, currentId: currentSystemId, visited: visited),
                    ),
                  ),
                ),
              ),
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

class _GalaxyPainter extends CustomPainter {
  final Galaxy galaxy;
  final String currentId;
  final Set<String> visited;

  _GalaxyPainter({required this.galaxy, required this.currentId, required this.visited});

  @override
  void paint(Canvas canvas, Size size) {
    // Das Tutorial-System liegt weit ab — es kommt nur auf die Karte, solange
    // man noch dort ist.
    final shown = [
      for (final s in galaxy.systems)
        if (s.zone != SystemZone.tutorial || s.id == currentId) s,
    ];
    final extent = shown.fold(1.0, (m, s) => math.max(m, math.max(s.x.abs(), s.y.abs()))) + 6;
    final scale = math.min(size.width, size.height) / (2 * extent);
    final center = Offset(size.width / 2, size.height / 2);
    Offset at(GalaxySystem s) => center + Offset(s.x, s.y) * scale;

    final linkPaint = Paint()
      ..color = const Color(0x665FD1FF)
      ..strokeWidth = 1.5;
    for (final (a, b) in galaxy.links) {
      canvas.drawLine(at(a), at(b), linkPaint);
    }
    for (final s in shown) {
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
      if (s.zone == SystemZone.unexplored && !visited.contains(s.id)) continue;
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
  bool shouldRepaint(_GalaxyPainter old) => old.currentId != currentId || old.visited.length != visited.length;
}
