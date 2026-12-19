import 'package:flutter/material.dart';
import 'package:vt_physics/vt_physics.dart';

import '../design_tokens.dart';
import 'hud_panel.dart';

/// Obere Statusleiste (Roadmap HUD-11: "TopStatusBar V2") — segmentierte,
/// (fast) vollbreite Leiste am oberen Bildschirmrand statt eines kompakten
/// Textblocks: Zeit/Wetter/z-Ebene/Credits/Fracht-Kurzstatus, jedes Segment
/// mit eigenem Icon und Akzentfarbe.
class TopStatusBar extends StatelessWidget {
  final bool isDay;
  final String timeLabel;
  final Weather weather;
  final String zLevelLabel;
  final int credits;
  final int shipCargoCount;

  /// Laderaum-Kapazität (Roadmap Phase 9 V10); `null` zeigt nur die Menge.
  final int? shipCargoCapacity;

  /// Laufender Spieltag (Konzept-Neustart 28.11.2026); `null` blendet ihn aus.
  final int? day;

  /// Ausdauer in `[0, 1]`; `null` blendet die Anzeige aus.
  final double? stamina;

  /// Forschungspunkte; `null` blendet sie aus.
  final int? researchPoints;

  /// Stromnetz als „Bedarf/Leistung“ (Feedback 28.11.2026); `null`, solange
  /// es kein Kraftwerk gibt.
  final String? power;

  /// Ob das Netz gerade zu wenig liefert (rot).
  final bool powerShort;

  const TopStatusBar({
    super.key,
    required this.isDay,
    required this.timeLabel,
    required this.weather,
    required this.zLevelLabel,
    required this.credits,
    required this.shipCargoCount,
    this.shipCargoCapacity,
    this.day,
    this.stamina,
    this.researchPoints,
    this.power,
    this.powerShort = false,
  });

  @override
  Widget build(BuildContext context) {
    // Auf schmalen Bildschirmen verkleinert statt überzulaufen.
    return HudPanel(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (day != null) ...[
              _StatusSegment(icon: Icons.calendar_today_outlined, label: 'Tag $day', color: VtColors.accentAmber),
              const _SegmentDivider(),
            ],
            _StatusSegment(
              icon: isDay ? Icons.wb_sunny : Icons.nightlight_round,
              label: timeLabel,
              color: VtColors.accentAmber,
            ),
            if (stamina != null) ...[
              const _SegmentDivider(),
              _StaminaSegment(value: stamina!),
            ],
            const _SegmentDivider(),
            _StatusSegment(
              icon: _weatherIcon(weather),
              label: _weatherLabel(weather),
              color: VtColors.accentCyan,
            ),
            const _SegmentDivider(),
            // Ortsnamen (Landezone, Kolonie) werden gekürzt statt überzulaufen.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: _StatusSegment(
                icon: Icons.layers_outlined,
                label: zLevelLabel,
                color: VtColors.accentCyan,
                shrink: true,
              ),
            ),
            const _SegmentDivider(),
            _StatusSegment(
              icon: Icons.paid_outlined,
              label: '$credits Cr',
              color: VtColors.accentGreen,
            ),
            if (power != null) ...[
              const _SegmentDivider(),
              _StatusSegment(
                icon: Icons.electrical_services,
                label: power!,
                color: powerShort ? VtColors.accentRed : VtColors.accentAmber,
              ),
            ],
            if (researchPoints != null) ...[
              const _SegmentDivider(),
              _StatusSegment(icon: Icons.science_outlined, label: '$researchPoints FP', color: VtColors.accentCyan),
            ],
            const _SegmentDivider(),
            _StatusSegment(
              icon: Icons.local_shipping_outlined,
              label: shipCargoCapacity == null
                  ? '$shipCargoCount Fracht'
                  : '$shipCargoCount/$shipCargoCapacity Fracht',
              color: VtColors.accentCyan,
            ),
          ],
        ),
      ),
    );
  }

  static IconData _weatherIcon(Weather weather) {
    switch (weather) {
      case Weather.clear:
        return Icons.wb_sunny_outlined;
      case Weather.cloudy:
        return Icons.cloud_outlined;
      case Weather.rain:
        return Icons.grain;
      case Weather.storm:
        return Icons.thunderstorm_outlined;
    }
  }

  static String _weatherLabel(Weather weather) {
    switch (weather) {
      case Weather.clear:
        return 'Klar';
      case Weather.cloudy:
        return 'Bewölkt';
      case Weather.rain:
        return 'Regen';
      case Weather.storm:
        return 'Sturm';
    }
  }
}

class _StatusSegment extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  /// Text darf mit „…“ gekürzt werden.
  final bool shrink;

  const _StatusSegment({required this.icon, required this.label, required this.color, this.shrink = false});

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      overflow: shrink ? TextOverflow.ellipsis : null,
      softWrap: !shrink,
      style: TextStyle(color: VtColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: VtSpacing.xs),
        if (shrink) Flexible(child: text) else text,
      ],
    );
  }
}

/// Ausdauerbalken (Konzept-Neustart 28.11.2026): grün, bei wenig Kraft rot.
class _StaminaSegment extends StatelessWidget {
  final double value;

  const _StaminaSegment({required this.value});

  @override
  Widget build(BuildContext context) {
    final color = value > 0.5 ? VtColors.accentGreen : (value > 0.2 ? VtColors.accentAmber : VtColors.accentRed);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.bolt, color: color, size: 16),
        const SizedBox(width: VtSpacing.xs),
        SizedBox(
          width: 70,
          height: 8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              backgroundColor: const Color(0x33FFFFFF),
              color: color,
            ),
          ),
        ),
        const SizedBox(width: VtSpacing.xs),
        Text(
          '${(value * 100).round()}',
          style: const TextStyle(color: VtColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// Dünne vertikale Trennlinie zwischen Segmenten — "segmentierte Bereiche
/// statt Textblock" laut Roadmap-Vorgabe.
class _SegmentDivider extends StatelessWidget {
  const _SegmentDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VtSpacing.md),
      child: Container(width: 1, height: 16, color: VtColors.panelBorder),
    );
  }
}
