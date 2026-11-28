import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart';

import '../design_tokens.dart';
import 'hud_panel.dart';

/// Anzeigedaten einer Technologie im Tech-Tree.
class TechCardData {
  final TechId id;
  final String name;
  final String description;
  final int act;
  final int cost;
  final TechStatus status;
  final String milestoneLabel;
  final int milestoneProgress;
  final int milestoneTarget;
  final List<String> prerequisites;
  final String unlocks;

  const TechCardData({
    required this.id,
    required this.name,
    required this.description,
    required this.act,
    required this.cost,
    required this.status,
    required this.milestoneLabel,
    required this.milestoneProgress,
    required this.milestoneTarget,
    required this.prerequisites,
    required this.unlocks,
  });
}

/// Vollbild-Tech-Tree (Konzept-Neustart 28.11.2026): drei Spalten für die
/// drei Akte, je Tech Status, Meilenstein-Fortschritt, Kosten,
/// Voraussetzungen und Freischaltungen. Erforschen geht nur am Terminal
/// ([nearTerminal]).
class TechTreePanel extends StatelessWidget {
  final List<TechCardData> techs;
  final int researchPoints;
  final int samples;
  final bool nearTerminal;
  final VoidCallback onAnalyze;
  final ValueChanged<TechId> onResearch;
  final VoidCallback onClose;

  const TechTreePanel({
    super.key,
    required this.techs,
    required this.researchPoints,
    required this.samples,
    required this.nearTerminal,
    required this.onAnalyze,
    required this.onResearch,
    required this.onClose,
  });

  static const _actTitles = {
    1: 'Akt 1 · Ankommen · Terminal',
    2: 'Akt 2 · Aufbauen · Labor',
    3: 'Akt 3 · Abheben · Forschungszentrum',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xF0070B14),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(VtSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              const SizedBox(height: VtSpacing.md),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = [
                      for (final act in [1, 2, 3])
                        _ActColumn(
                          title: _actTitles[act]!,
                          techs: techs.where((t) => t.act == act).toList(),
                          nearTerminal: nearTerminal,
                          onResearch: onResearch,
                        ),
                    ];
                    if (constraints.maxWidth >= 900) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final column in columns)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: VtSpacing.sm),
                                child: SingleChildScrollView(child: column),
                              ),
                            ),
                        ],
                      );
                    }
                    return SingleChildScrollView(child: Column(children: columns));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return HudPanel(
      child: Wrap(
        spacing: VtSpacing.lg,
        runSpacing: VtSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'Tech-Tree',
            style: TextStyle(color: VtColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Text(
            'Forschungspunkte: $researchPoints',
            key: const Key('tech-points'),
            style: const TextStyle(color: VtColors.accentCyan, fontSize: 14, fontWeight: FontWeight.w600),
          ),
          Text('Proben: $samples', style: const TextStyle(color: VtColors.textSecondary, fontSize: 13)),
          FilledButton.tonal(
            onPressed: nearTerminal && samples > 0 ? onAnalyze : null,
            child: const Text('Proben analysieren'),
          ),
          Text(
            nearTerminal
                ? 'Am Terminal: Forschen möglich.'
                : 'Nur ansehen — erforschen kannst du am Forschungsterminal.',
            style: const TextStyle(color: VtColors.textMuted, fontSize: 12),
          ),
          TextButton(onPressed: onClose, child: const Text('Schließen (K)')),
        ],
      ),
    );
  }
}

class _ActColumn extends StatelessWidget {
  final String title;
  final List<TechCardData> techs;
  final bool nearTerminal;
  final ValueChanged<TechId> onResearch;

  const _ActColumn({
    required this.title,
    required this.techs,
    required this.nearTerminal,
    required this.onResearch,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: VtSpacing.sm),
          child: Text(
            title,
            style: const TextStyle(color: VtColors.accentAmber, fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        for (final tech in techs)
          Padding(
            padding: const EdgeInsets.only(bottom: VtSpacing.sm),
            child: _TechCard(tech: tech, nearTerminal: nearTerminal, onResearch: onResearch),
          ),
      ],
    );
  }
}

class _TechCard extends StatelessWidget {
  final TechCardData tech;
  final bool nearTerminal;
  final ValueChanged<TechId> onResearch;

  const _TechCard({required this.tech, required this.nearTerminal, required this.onResearch});

  static Color colorFor(TechStatus status) => switch (status) {
    TechStatus.researched => VtColors.accentGreen,
    TechStatus.ready => VtColors.accentAmber,
    TechStatus.needsPoints => VtColors.accentCyan,
    TechStatus.needsMilestone => VtColors.textSecondary,
    TechStatus.needsLab => VtColors.accentRed,
    TechStatus.locked => VtColors.textMuted,
  };

  static String labelFor(TechStatus status) => switch (status) {
    TechStatus.researched => 'Erforscht',
    TechStatus.ready => 'Bereit',
    TechStatus.needsPoints => 'Punkte fehlen',
    TechStatus.needsMilestone => 'Meilenstein offen',
    TechStatus.needsLab => 'Labor ausbauen',
    TechStatus.locked => 'Gesperrt',
  };

  @override
  Widget build(BuildContext context) {
    final color = colorFor(tech.status);
    final done = tech.status == TechStatus.researched;
    final progress = (tech.milestoneProgress / tech.milestoneTarget).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(VtSpacing.md),
      decoration: BoxDecoration(
        color: VtColors.panelBackground,
        borderRadius: BorderRadius.circular(VtRadii.panel),
        border: Border.all(color: color.withValues(alpha: done ? 0.8 : 0.5), width: done ? 1.5 : 1),
        boxShadow: tech.status == TechStatus.ready ? VtGlow.soft(VtColors.accentAmber) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tech.name,
                  style: const TextStyle(color: VtColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              Text(labelFor(tech.status), style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 2),
          Text(tech.description, style: const TextStyle(color: VtColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 2),
          Text(tech.unlocks, style: const TextStyle(color: VtColors.accentCyan, fontSize: 11)),
          if (!done) ...[
            const SizedBox(height: VtSpacing.xs),
            if (tech.prerequisites.isNotEmpty)
              Text(
                'Benötigt: ${tech.prerequisites.join(', ')}',
                style: TextStyle(
                  color: tech.status == TechStatus.locked ? VtColors.accentRed : VtColors.textMuted,
                  fontSize: 11,
                ),
              ),
            Text(
              '${tech.milestoneLabel}: ${tech.milestoneProgress.clamp(0, tech.milestoneTarget)}/${tech.milestoneTarget}',
              style: const TextStyle(color: VtColors.textSecondary, fontSize: 11),
            ),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: const Color(0x33FFFFFF),
                color: progress >= 1 ? VtColors.accentGreen : VtColors.accentCyan,
              ),
            ),
            const SizedBox(height: VtSpacing.xs),
            Row(
              children: [
                Text('${tech.cost} FP', style: const TextStyle(color: VtColors.textPrimary, fontSize: 12)),
                const Spacer(),
                FilledButton(
                  onPressed: tech.status == TechStatus.ready && nearTerminal ? () => onResearch(tech.id) : null,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: VtColors.accentAmber,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Erforschen'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
