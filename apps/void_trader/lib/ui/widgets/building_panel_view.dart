import 'package:flutter/material.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Aktionsmenü eines Gebäudes (Konzept-Neustart 28.11.2026): öffnet sich
/// per Klick mit der Hand oder Taste E und listet alles, was man dort tun
/// kann — Rezepte, Handel, Schlafen, Forschen, Starten.
class BuildingPanelView extends StatelessWidget {
  final BuildingPanelState panel;
  final VoidCallback onClose;

  const BuildingPanelView({super.key, required this.panel, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: HudPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    panel.title,
                    style: const TextStyle(color: VtColors.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Schließen (Esc)',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose,
                  icon: const Icon(Icons.close, color: VtColors.textSecondary, size: 18),
                ),
              ],
            ),
            for (final line in panel.info)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(line, style: const TextStyle(color: VtColors.textSecondary, fontSize: 12)),
              ),
            for (final action in panel.actions)
              Padding(
                padding: const EdgeInsets.only(top: VtSpacing.xs),
                child: _ActionButton(action: action),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final BuildingAction action;

  const _ActionButton({required this.action});

  @override
  Widget build(BuildContext context) {
    final subtitle = action.enabled ? action.detail : (action.blockedReason ?? action.detail);
    return Material(
      color: action.enabled ? const Color(0x33E0A030) : const Color(0x1AFFFFFF),
      borderRadius: BorderRadius.circular(VtRadii.button),
      child: InkWell(
        borderRadius: BorderRadius.circular(VtRadii.button),
        onTap: action.enabled ? action.run : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VtSpacing.md, vertical: VtSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                action.label,
                style: TextStyle(
                  color: action.enabled ? VtColors.textPrimary : VtColors.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: TextStyle(
                    color: action.enabled ? VtColors.textSecondary : VtColors.accentRed.withValues(alpha: 0.8),
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
