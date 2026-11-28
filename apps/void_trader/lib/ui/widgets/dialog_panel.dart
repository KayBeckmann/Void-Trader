import 'package:flutter/material.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Sprechblase eines Dorfbewohners (Konzept-Neustart 28.11.2026).
class DialogPanel extends StatelessWidget {
  final DialogLine line;

  const DialogPanel({super.key, required this.line});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: HudPanel(
        color: const Color(0xEE1A1420),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              line.speaker,
              style: const TextStyle(color: VtColors.accentAmber, fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 3),
            Text(line.text, style: const TextStyle(color: VtColors.textPrimary, fontSize: 14)),
            if (line.hint != null) ...[
              const SizedBox(height: 4),
              Text(line.hint!, style: const TextStyle(color: VtColors.accentCyan, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }
}
