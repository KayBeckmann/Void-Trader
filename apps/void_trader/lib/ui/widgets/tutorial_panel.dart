import 'package:flutter/material.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Panel des Einführungs-Tutorials: aktueller Schritt, Erklärung, Tasten
/// und — bei reinen Erklärschritten — „Weiter“.
class TutorialPanel extends StatelessWidget {
  final TutorialStep step;
  final int index;
  final int total;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback onHide;

  const TutorialPanel({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.onNext,
    required this.onSkip,
    required this.onHide,
  });

  @override
  Widget build(BuildContext context) {
    final last = index == total - 1;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: HudPanel(
        color: const Color(0xEE14120A),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.school_outlined, color: VtColors.accentAmber, size: 16),
                const SizedBox(width: VtSpacing.xs),
                Expanded(
                  child: Text(
                    'Tutorial ${index + 1}/$total · ${step.title}',
                    style: const TextStyle(color: VtColors.accentAmber, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Ausblenden (H)',
                  visualDensity: VisualDensity.compact,
                  onPressed: onHide,
                  icon: const Icon(Icons.expand_less, color: VtColors.textSecondary, size: 18),
                ),
              ],
            ),
            Text(step.text, style: const TextStyle(color: VtColors.textPrimary, fontSize: 13)),
            const SizedBox(height: VtSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: VtSpacing.sm, vertical: VtSpacing.xs),
              decoration: BoxDecoration(
                color: const Color(0x2E5FD1FF),
                borderRadius: BorderRadius.circular(VtRadii.chip),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.keyboard_outlined, color: VtColors.accentCyan, size: 14),
                  const SizedBox(width: VtSpacing.xs),
                  Flexible(
                    child: Text(step.controls, style: const TextStyle(color: VtColors.accentCyan, fontSize: 12)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: VtSpacing.sm),
            Row(
              children: [
                if (step.needsConfirmation)
                  FilledButton(
                    onPressed: onNext,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: VtColors.accentAmber,
                      foregroundColor: Colors.black,
                    ),
                    child: Text(last ? 'Tutorial beenden' : 'Weiter'),
                  )
                else
                  const Expanded(
                    child: Text(
                      'Erledige die Aufgabe, dann geht es weiter.',
                      style: TextStyle(color: VtColors.textMuted, fontSize: 11),
                    ),
                  ),
                if (step.needsConfirmation) const Spacer(),
                if (!last)
                  TextButton(onPressed: onSkip, child: const Text('Überspringen')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
