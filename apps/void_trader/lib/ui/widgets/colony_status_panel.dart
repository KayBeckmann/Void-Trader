import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Kolonie-Übersicht (Roadmap Kolonie 19.12.2026, Etappe 3): Stufe,
/// Zufriedenheit, Siedler je Beruf, Bedürfnisse mit Frist.
class ColonyStatusPanel extends StatelessWidget {
  final ColonyStatusState state;
  final VoidCallback onClose;

  /// Die übrigen Kolonien (Etappe 4).
  final List<ColonyOverviewRow> others;

  const ColonyStatusPanel({super.key, required this.state, required this.onClose, this.others = const []});

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(color: VtColors.textSecondary, fontSize: 12);
    const header = TextStyle(color: VtColors.textMuted, fontSize: 11);
    final mood = state.satisfaction >= 70 ? VtColors.accentGreen : (state.satisfaction >= 40 ? VtColors.accentAmber : VtColors.accentRed);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: HudPanel(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.holiday_village_outlined, color: VtColors.accentGreen, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${state.name} · ${state.lost ? 'aufgegeben' : state.stage}',
                      style: const TextStyle(color: VtColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('colony-status-close'),
                    onPressed: onClose,
                    tooltip: 'Schließen [O]',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, color: VtColors.textSecondary, size: 16),
                  ),
                ],
              ),
              Row(
                children: [
                  const Text('Zufriedenheit ', style: text),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: state.satisfaction / 100,
                        minHeight: 6,
                        color: mood,
                        backgroundColor: const Color(0x22FFFFFF),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('${state.satisfaction.round()} %', style: TextStyle(color: mood, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${state.population} Siedler · Wohnraum ${state.housing}'
                '${state.sick > 0 ? ' · ${state.sick} krank' : ''}',
                style: text,
              ),
              if (state.unrest > 0)
                Text(
                  'STREIK seit ${state.unrest} ${state.unrest == 1 ? 'Tag' : 'Tagen'} — nach ${ColonyHardship.unrestDaysToLoss} Tagen ist die Kolonie verloren.',
                  style: const TextStyle(color: VtColors.accentRed, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              const SizedBox(height: 6),
              const Text('Beruf · Siedler / Arbeitsplätze · arbeiten heute', style: header),
              for (final row in state.roles)
                if (row.people > 0 || row.jobs > 0)
                  Text('${settlerRoleLabel(row.role)}: ${row.people} / ${row.jobs} · ${row.working}', style: text),
              const SizedBox(height: 6),
              const Text('Bedürfnis · Bedarf je Tag · Vorrat bzw. Versorgung', style: header),
              for (final need in state.needs) _NeedLine(row: need),
              if (state.nextStage != null) ...[
                const SizedBox(height: 6),
                Text('Nächste Stufe — ${state.nextStage}', style: const TextStyle(color: VtColors.textMuted, fontSize: 11)),
              ],
              if (state.goals.isNotEmpty) ...[
                const SizedBox(height: 6),
                const Text('Ausbauziele', style: header),
                for (final row in state.goals)
                  Row(
                    children: [
                      Icon(row.done ? Icons.check_circle_outline : Icons.radio_button_unchecked, size: 14, color: row.done ? VtColors.accentGreen : VtColors.textMuted),
                      const SizedBox(width: 4),
                      Expanded(child: Text('${row.goal.label} — ${row.goal.bonus}', style: text)),
                    ],
                  ),
              ],
              if (others.isNotEmpty) ...[
                const SizedBox(height: 6),
                const Text('Weitere Kolonien', style: header),
                for (final row in others) ColonyOverviewLine(row: row),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NeedLine extends StatelessWidget {
  final ColonyNeedRow row;

  const _NeedLine({required this.row});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (row.met) {
      true => (Icons.check_circle_outline, VtColors.accentGreen),
      false => (Icons.error_outline, VtColors.accentRed),
      null => (Icons.radio_button_unchecked, VtColors.textMuted),
    };
    final amount = switch (row.need) {
      ColonyNeed.power => '${row.supply} % des Tages versorgt',
      ColonyNeed.water || ColonyNeed.housing => 'für ${row.supply} von ${row.demand}',
      _ => '${row.demand} · ${row.supply} auf Lager',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              '${colonyNeedLabel(row.need)}: $amount${row.daysLeft == null ? '' : ' · Frist ${row.daysLeft} ${row.daysLeft == 1 ? 'Tag' : 'Tage'}'}',
              style: TextStyle(color: row.met == false ? VtColors.textPrimary : VtColors.textSecondary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Übersicht aller Kolonien (Etappe 4): Stufe, Siedler, Zufriedenheit,
/// Mangel und Streik auf einen Blick. Ein Tipp auf eine Kolonie im selben
/// System setzt das Navigationsziel.
class ColoniesOverviewPanel extends StatelessWidget {
  final List<ColonyOverviewRow> rows;
  final VoidCallback onClose;
  final void Function(String bodyId)? onSelect;

  const ColoniesOverviewPanel({super.key, required this.rows, required this.onClose, this.onSelect});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: HudPanel(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.public, color: VtColors.accentCyan, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Deine Kolonien (${rows.length})', style: const TextStyle(color: VtColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    key: const ValueKey('colonies-overview-close'),
                    onPressed: onClose,
                    tooltip: 'Schließen [O]',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, color: VtColors.textSecondary, size: 16),
                  ),
                ],
              ),
              for (final row in rows) ColonyOverviewLine(row: row, onTap: onSelect == null ? null : () => onSelect!(row.bodyId)),
            ],
          ),
        ),
      ),
    );
  }
}

class ColonyOverviewLine extends StatelessWidget {
  final ColonyOverviewRow row;
  final VoidCallback? onTap;

  const ColonyOverviewLine({super.key, required this.row, this.onTap});

  @override
  Widget build(BuildContext context) {
    final alarm = row.lost || row.unrest > 0 || row.shortages.isNotEmpty;
    final color = row.lost ? VtColors.textMuted : (alarm ? VtColors.accentRed : VtColors.accentGreen);
    final state = row.occupiedBy != null
        ? 'besetzt von ${row.occupiedBy}'
        : row.lost
        ? 'Ruine'
        : row.unrest > 0
        ? 'STREIK (${row.unrest}. Tag)'
        : row.shortages.isNotEmpty
        ? 'Mangel: ${row.shortages.map(colonyNeedLabel).join(', ')}'
        : 'alles versorgt';
    return InkWell(
      key: ValueKey('colony-row-${row.bodyId}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(row.here ? Icons.my_location : Icons.holiday_village_outlined, size: 14, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${row.name} ', style: const TextStyle(color: VtColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold)),
                    TextSpan(
                      text: '(${row.system}) · ${row.stage} · ${row.population} Siedler · ${row.satisfaction.round()} % · ',
                      style: const TextStyle(color: VtColors.textSecondary, fontSize: 12),
                    ),
                    TextSpan(text: state, style: TextStyle(color: color, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
