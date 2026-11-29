import 'package:flutter/material.dart';

import '../design_tokens.dart';

/// Drei Zoomstufen auf dem Planeten (Mausrad, +/− oder diese Knöpfe).
class ZoomControl extends StatelessWidget {
  final int level;
  final List<String> labels;
  final ValueChanged<int> onChange;

  const ZoomControl({super.key, required this.level, required this.labels, required this.onChange});

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String tooltip, int delta, bool enabled) => Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? () => onChange(delta) : null,
        borderRadius: BorderRadius.circular(VtRadii.button),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 18, color: enabled ? VtColors.textPrimary : VtColors.textMuted),
        ),
      ),
    );
    return Material(
      color: VtColors.panelBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VtRadii.panel),
        side: const BorderSide(color: VtColors.panelBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(Icons.add, 'Hineinzoomen (+)', -1, level > 0),
          Text(labels[level], style: const TextStyle(color: VtColors.textSecondary, fontSize: 10)),
          button(Icons.remove, 'Herauszoomen (−)', 1, level < labels.length - 1),
        ],
      ),
    );
  }
}
