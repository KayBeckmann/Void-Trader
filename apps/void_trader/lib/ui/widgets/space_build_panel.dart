import 'package:flutter/material.dart';
import 'package:vt_core/vt_core.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Baumenü im All (Roadmap Galaxie, Etappe 5): Handelsposten, Ringbahn,
/// Sternentore. Jede Wahl legt eine Baustelle an, die man beliefert.
class SpaceBuildPanel extends StatelessWidget {
  final List<SpaceBuildOption> options;

  /// Menge je Ressource im Frachtraum.
  final int Function(Resource resource) inCargo;
  final ValueChanged<SpaceBuildOption> onBuild;
  final VoidCallback onClose;

  const SpaceBuildPanel({super.key, required this.options, required this.inCargo, required this.onBuild, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return HudPanel(
      child: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.construction, color: VtColors.accentAmber, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Bauen im All', style: TextStyle(color: VtColors.textPrimary, fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                IconButton(onPressed: onClose, icon: const Icon(Icons.close, color: VtColors.textPrimary, size: 18), tooltip: 'Schließen (B)'),
              ],
            ),
            const Text('Jede Wahl legt eine Baustelle an. Material aus dem Frachtraum lieferst du mit [E] — auch in mehreren Flügen.', style: TextStyle(color: VtColors.textMuted, fontSize: 12)),
            const SizedBox(height: 8),
            for (final option in options) ...[
              _OptionTile(option: option, inCargo: inCargo, onBuild: () => onBuild(option)),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final SpaceBuildOption option;
  final int Function(Resource resource) inCargo;
  final VoidCallback onBuild;

  const _OptionTile({required this.option, required this.inCargo, required this.onBuild});

  @override
  Widget build(BuildContext context) {
    final blocked = option.blocker != null;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: VtColors.panelBackgroundSubtle, borderRadius: BorderRadius.circular(VtRadii.chip)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(option.label, style: TextStyle(color: blocked ? VtColors.textMuted : VtColors.textPrimary, fontWeight: FontWeight.bold)),
              ),
              FilledButton(onPressed: blocked ? null : onBuild, child: const Text('Baustelle anlegen')),
            ],
          ),
          Text(option.description, style: const TextStyle(color: VtColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            children: [
              for (final e in option.cost.entries)
                Text(
                  '${e.value} ${VoidTraderGame.resourceLabel(e.key)} (${inCargo(e.key)} an Bord)',
                  style: TextStyle(color: inCargo(e.key) >= e.value ? VtColors.accentGreen : VtColors.accentAmber, fontSize: 12),
                ),
            ],
          ),
          if (blocked) Text(option.blocker!, style: const TextStyle(color: VtColors.accentRed, fontSize: 12)),
        ],
      ),
    );
  }
}
