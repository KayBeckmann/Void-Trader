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
class TechTreePanel extends StatefulWidget {
  final List<TechCardData> techs;
  final int researchPoints;
  final int samples;
  final bool nearTerminal;
  final VoidCallback onAnalyze;
  final ValueChanged<TechId> onResearch;
  final VoidCallback onClose;
  final int skillPoints;
  final Set<SkillId> learned;
  final int? analysisYield;
  final ValueChanged<SkillId>? onLearn;

  const TechTreePanel({
    super.key,
    required this.techs,
    required this.researchPoints,
    required this.samples,
    required this.nearTerminal,
    required this.onAnalyze,
    required this.onResearch,
    required this.onClose,
    this.skillPoints = 0,
    this.learned = const {},
    this.analysisYield,
    this.onLearn,
  });

  @override
  State<TechTreePanel> createState() => _TechTreePanelState();
}

class _TechTreePanelState extends State<TechTreePanel> {
  TechBranch? branch;
  bool skills = false;

  static const _actTitles = {1: 'Akt 1 · Ankommen · Terminal', 2: 'Akt 2 · Aufbauen · Labor', 3: 'Akt 3 · Abheben · Forschungszentrum'};

  @override
  Widget build(BuildContext context) {
    final entries = widget.techs.where((t) => branch == null || techFor(t.id).branch == branch);
    final columns = [
      for (final act in _actTitles.keys)
        if (entries.any((t) => t.act == act))
          _ActColumn(
            title: _actTitles[act]!,
            techs: entries.where((t) => t.act == act).toList(),
            nearTerminal: widget.nearTerminal,
            onResearch: widget.onResearch,
          ),
    ];
    return Material(
      color: const Color(0xF0070B14),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(VtSpacing.sm),
          child: LayoutBuilder(
            builder: (context, box) {
              final header = _header();
              final wide = box.maxWidth >= 900 && box.maxHeight >= 520;
              if (wide && !skills) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final column in columns)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: VtSpacing.sm),
                                child: SingleChildScrollView(key: ValueKey('${branch?.name}-${column.title}'), child: column),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              final content = SingleChildScrollView(
                key: ValueKey(skills ? 'skills' : branch?.name ?? 'all'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [if (box.maxHeight < 600) header, if (skills) _skillList() else ...columns],
                ),
              );
              if (box.maxHeight < 600) return content;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(child: content),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _filter(String title, {TechBranch? group, bool personal = false}) {
    final active = personal ? skills : !skills && branch == group;
    return ChoiceChip(
      label: Text(title),
      showCheckmark: false,
      selected: active,
      selectedColor: VtColors.accentCyan,
      backgroundColor: VtColors.panelBackground,
      labelStyle: TextStyle(color: active ? Colors.black : VtColors.textPrimary, fontSize: 12),
      onSelected: (_) => setState(() {
        skills = personal;
        branch = group;
      }),
    );
  }

  Widget _header() => HudPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: VtSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Tech-Tree',
              style: TextStyle(color: VtColors.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              'Forschungspunkte: ${widget.researchPoints}',
              key: const Key('tech-points'),
              style: const TextStyle(color: VtColors.accentCyan, fontSize: 13),
            ),
            TextButton(onPressed: widget.onClose, child: const Text('Schließen (K)')),
            if (!skills && widget.nearTerminal)
              FilledButton.tonal(
                onPressed: widget.samples > 0 ? widget.onAnalyze : null,
                child: Text('${widget.samples} Proben analysieren → ${widget.analysisYield ?? widget.samples} FP'),
              ),
            if (!skills && !widget.nearTerminal)
              Text(
                '${widget.samples} Proben · Forschung nur am Terminal',
                style: const TextStyle(color: VtColors.textSecondary, fontSize: 12),
              ),
          ],
        ),
        Wrap(
          spacing: VtSpacing.xs,
          children: [
            _filter('Alle'),
            for (final group in TechBranch.values) _filter(group.label, group: group),
            _filter('Skills · ${widget.skillPoints}', personal: true),
          ],
        ),
      ],
    ),
  );

  Widget _skillList() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.all(VtSpacing.md),
            child: Text(
              'Je ${ResearchState.technologiesPerSkill} erforschte Technologien erhältst du einen Skillpunkt. '
              'Jede Fähigkeit kostet einen Punkt. Forschungspunkte bleiben dir erhalten.',
              style: TextStyle(color: VtColors.textSecondary),
            ),
          ),
          for (final skill in SkillId.values) _skill(skill),
        ],
      ),
    ),
  );

  Widget _skill(SkillId skill) {
    final known = widget.learned.contains(skill);
    final missing = skill.requires.where((s) => !widget.learned.contains(s)).map((s) => s.label);
    final enabled = !known && missing.isEmpty && widget.skillPoints > 0 && widget.onLearn != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: VtSpacing.sm),
      child: HudPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              skill.label,
              style: TextStyle(fontWeight: FontWeight.bold, color: known ? VtColors.accentGreen : VtColors.accentCyan),
            ),
            Text(skill.description, style: const TextStyle(color: VtColors.textPrimary, fontSize: 13)),
            if (missing.isNotEmpty) Text('Zuerst: ${missing.join(' + ')}', style: const TextStyle(color: VtColors.accentAmber)),
            if (known)
              const Text('Gelernt', style: TextStyle(color: VtColors.accentGreen))
            else
              FilledButton.tonal(
                key: ValueKey('learn-${skill.name}'),
                onPressed: enabled ? () => widget.onLearn!(skill) : null,
                child: const Text('Lernen · 1 SP'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActColumn extends StatelessWidget {
  final String title;
  final List<TechCardData> techs;
  final bool nearTerminal;
  final ValueChanged<TechId> onResearch;

  const _ActColumn({required this.title, required this.techs, required this.nearTerminal, required this.onResearch});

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
        border: Border.all(
          color: color.withValues(alpha: done ? 0.8 : 0.5),
          width: done ? 1.5 : 1,
        ),
        boxShadow: tech.status == TechStatus.ready ? VtGlow.soft(VtColors.accentAmber) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(techFor(tech.id).branch.label, style: const TextStyle(color: VtColors.accentCyan, fontSize: 11)),
          Row(
            children: [
              Expanded(
                child: Text(
                  tech.name,
                  style: const TextStyle(color: VtColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                labelFor(tech.status),
                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(tech.description, style: const TextStyle(color: VtColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 2),
          if (tech.unlocks != tech.description) Text(tech.unlocks, style: const TextStyle(color: VtColors.accentCyan, fontSize: 11)),
          if (!done) ...[
            const SizedBox(height: VtSpacing.xs),
            if (tech.prerequisites.isNotEmpty)
              Text(
                'Benötigt:\n${tech.prerequisites.join('\n')}',
                style: TextStyle(color: tech.status == TechStatus.locked ? VtColors.accentRed : VtColors.textMuted, fontSize: 11),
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
