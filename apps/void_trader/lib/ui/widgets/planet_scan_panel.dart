import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_world/vt_world.dart' as vt_world;

import '../../game/void_trader_game.dart';
import '../biome_palette.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Planetenscan (Roadmap Kolonie 19.12.2026, Etappe 1): Karte des ganzen
/// Planeten, Biom, Vorkommen, Wasser, Gefahr und Status — und von hier aus
/// die Gründung einer Kolonie.
class PlanetScanPanel extends StatelessWidget {
  final PlanetSurvey survey;

  /// Warum gerade nicht gegründet werden kann, `null`: es geht.
  final String? foundingBlocker;
  final VoidCallback onFound;
  final VoidCallback onClose;

  /// Plündern einer fremden Ruine (Etappe 9), sonst `null`.
  final VoidCallback? onPlunder;

  /// Rückkauf einer übernommenen Kolonie (Etappe 7), sonst `null`.
  final ({String occupier, int ransom})? occupation;
  final VoidCallback? onBuyBack;

  /// Standortwahl (19.12.2026): Tipp auf die Karte bzw. nächster Vorschlag.
  final void Function(({int x, int y}) site)? onSelectSite;
  final VoidCallback? onNextSite;

  const PlanetScanPanel({
    super.key,
    required this.survey,
    required this.foundingBlocker,
    required this.onFound,
    required this.onClose,
    this.occupation,
    this.onBuyBack,
    this.onPlunder,
    this.onSelectSite,
    this.onNextSite,
  });

  @override
  Widget build(BuildContext context) {
    final body = survey.body;
    final canFound = survey.canFound && foundingBlocker == null;
    final choosable = survey.canFound && !survey.siteFixed && onSelectSite != null;
    String percent(double value) => '${(value * 100).round()} %';
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: HudPanel(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.radar, color: VtColors.accentCyan, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Planetenscan: ${body.name}', style: const TextStyle(color: VtColors.textPrimary, fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    key: const ValueKey('planet-scan-close'),
                    onPressed: onClose,
                    tooltip: 'Schließen [Esc]',
                    icon: const Icon(Icons.close, color: VtColors.textSecondary, size: 18),
                  ),
                ],
              ),
              Text(body.description, style: const TextStyle(color: VtColors.textMuted, fontSize: 12)),
              const SizedBox(height: 6),
              AspectRatio(
                aspectRatio: survey.mapWidth / survey.mapHeight,
                child: LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    key: const ValueKey('planet-map'),
                    onTapDown: choosable
                        ? (details) {
                            final col = (details.localPosition.dx / box.maxWidth * survey.mapWidth).floor().clamp(0, survey.mapWidth - 1);
                            final row = (details.localPosition.dy / box.maxHeight * survey.mapHeight).floor().clamp(0, survey.mapHeight - 1);
                            onSelectSite!(PlanetSurvey.siteAt(col, row));
                          }
                        : null,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(VtRadii.chip),
                      child: CustomPaint(painter: PlanetMapPainter(survey), size: Size(box.maxWidth, box.maxHeight)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${survey.siteFixed ? 'Standort' : 'Gewählter Standort'} ${PlanetSurvey.coordinatesLabel(survey.site)}: ${survey.siteReport.label(survey.biome)}'
                      '${choosable ? ' — Tipp auf die Karte wählt einen anderen.' : ''}',
                      style: const TextStyle(color: VtColors.textSecondary, fontSize: 12),
                    ),
                  ),
                  if (choosable && survey.suggestions.isNotEmpty && onNextSite != null)
                    InkWell(
                      key: const ValueKey('next-site'),
                      onTap: onNextSite,
                      borderRadius: BorderRadius.circular(VtRadii.chip),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0x335FD1FF), borderRadius: BorderRadius.circular(VtRadii.chip)),
                        child: const Text('Vorschlag [N]', style: TextStyle(color: VtColors.textPrimary, fontSize: 12)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 14,
                runSpacing: 2,
                children: [
                  _Fact(label: 'Biom', value: survey.biomeLabel),
                  _Fact(label: 'Raum', value: VoidTraderGalaxy.zoneLabel(survey.zone)),
                  _Fact(label: 'Gefahr', value: survey.dangerLabel, color: survey.danger >= 3 ? VtColors.accentRed : VtColors.textPrimary),
                  _Fact(label: 'Erz', value: PlanetSurvey.richnessLabel(survey.richness)),
                  _Fact(label: VoidTraderGame.resourceLabel(survey.secondary), value: PlanetSurvey.richnessLabel(survey.richness)),
                  _Fact(label: 'Wasser', value: percent(survey.water)),
                  _Fact(label: survey.biome == 'terran' ? 'Wald' : 'Bewuchs', value: percent(survey.forest)),
                  _Fact(label: 'Fels', value: percent(survey.rock)),
                  if (survey.ancientRuin) const _Fact(label: 'Fund', value: 'alte Ruine', color: VtColors.accentAmber),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                VoidTraderColony.statusLabel(survey.status),
                style: TextStyle(color: survey.canFound ? VtColors.accentGreen : VtColors.textSecondary, fontSize: 12),
              ),
              if (onPlunder != null) ...[
                const SizedBox(height: 6),
                InkWell(
                  key: const ValueKey('plunder'),
                  onTap: onPlunder,
                  borderRadius: BorderRadius.circular(VtRadii.button),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0x33E0A030), borderRadius: BorderRadius.circular(VtRadii.button)),
                    child: const Text('Ruine plündern (in den Frachtraum)', style: TextStyle(color: VtColors.textPrimary, fontSize: 13)),
                  ),
                ),
              ],
              if (occupation case final occupied?) ...[
                const SizedBox(height: 6),
                InkWell(
                  key: const ValueKey('buy-back'),
                  onTap: onBuyBack,
                  borderRadius: BorderRadius.circular(VtRadii.button),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0x33E0A030), borderRadius: BorderRadius.circular(VtRadii.button)),
                    child: Text(
                      'Zurückkaufen von ${occupied.occupier}: ${occupied.ransom} Credits',
                      style: const TextStyle(color: VtColors.textPrimary, fontSize: 13),
                    ),
                  ),
                ),
              ],
              if (survey.canFound) ...[
                const SizedBox(height: 6),
                InkWell(
                  key: const ValueKey('found-colony'),
                  onTap: canFound ? onFound : null,
                  borderRadius: BorderRadius.circular(VtRadii.button),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: canFound ? const Color(0x336FE08A) : const Color(0x11FFFFFF),
                      borderRadius: BorderRadius.circular(VtRadii.button),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.holiday_village_outlined, size: 16, color: canFound ? VtColors.accentGreen : VtColors.textMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            canFound
                                ? switch (survey.status) {
                                    ColonySiteStatus.ruin => 'Neu gründen (verbraucht ein Kolonie-Kit)',
                                    ColonySiteStatus.foreignRuin => 'Ruine übernehmen (verbraucht ein Kolonie-Kit)',
                                    _ => 'Kolonie gründen (verbraucht ein Kolonie-Kit)',
                                  }
                                : 'Kolonie gründen — ${foundingBlocker!}',
                            style: TextStyle(color: canFound ? VtColors.textPrimary : VtColors.textMuted, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _Fact({required this.label, required this.value, this.color = VtColors.textPrimary});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label ', style: const TextStyle(color: VtColors.textMuted, fontSize: 12)),
          TextSpan(text: value, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Zeichnet die Planetenkarte: eine Zelle je abgetasteter Kachel, Farben je
/// Biom, Ringe für vorgeschlagene Standorte, ein Kreuz für den gewählten.
class PlanetMapPainter extends CustomPainter {
  final PlanetSurvey survey;

  PlanetMapPainter(this.survey);

  static Color colorFor(String biome, vt_world.TileType type) {
    final ground = BiomePalette.ground(biome);
    return switch (type) {
      vt_world.TileType.water => BiomePalette.water(biome),
      vt_world.TileType.forest => BiomePalette.growth(biome),
      vt_world.TileType.dirt || vt_world.TileType.path || vt_world.TileType.farmland => Color.lerp(ground, const Color(0xFF6B4E2E), 0.35)!,
      vt_world.TileType.stone || vt_world.TileType.ore || vt_world.TileType.coal => BiomePalette.rock,
      vt_world.TileType.slope => Color.lerp(ground, Colors.white, 0.25)!,
      vt_world.TileType.caveEntrance => const Color(0xFF1A1A1A),
      vt_world.TileType.rockWall || vt_world.TileType.empty => const Color(0xFFF2F6FA),
      vt_world.TileType.grass => ground,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / survey.mapWidth;
    final cellH = size.height / survey.mapHeight;
    final paint = Paint();
    for (var row = 0; row < survey.mapHeight; row++) {
      for (var col = 0; col < survey.mapWidth; col++) {
        paint.color = colorFor(survey.biome, survey.map[row * survey.mapWidth + col]);
        canvas.drawRect(Rect.fromLTWH(col * cellW, row * cellH, cellW + 0.5, cellH + 0.5), paint);
      }
    }
    Offset centerOf(({int x, int y}) site) {
      final cell = survey.cellOf(site);
      return Offset((cell.col + 0.5) * cellW, (cell.row + 0.5) * cellH);
    }

    final hint = Paint()
      ..color = VtColors.accentCyan
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (final site in survey.suggestions) {
      if (site != survey.site) canvas.drawCircle(centerOf(site), 5, hint);
    }
    // Landeplatz der Kolonie am gewählten Standort.
    final center = centerOf(survey.site);
    final marker = Paint()
      ..color = VtColors.accentAmber
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, 6, marker);
    canvas.drawLine(center - const Offset(10, 0), center + const Offset(10, 0), marker);
    canvas.drawLine(center - const Offset(0, 10), center + const Offset(0, 10), marker);
  }

  @override
  bool shouldRepaint(PlanetMapPainter oldDelegate) => oldDelegate.survey != survey;
}

/// Reiter „Kolonie“ an Allianz-Stationen: Zuweisung, Pacht und Kolonie-Kit.
class ColonyServiceView extends StatelessWidget {
  final ColonyServiceState state;
  final VoidCallback onAccept;
  final VoidCallback onPayDebt;
  final VoidCallback onBuyKit;
  final void Function(SettlerRole role) onRecruit;
  final VoidCallback? onBuyPermit;

  const ColonyServiceView({
    super.key,
    required this.state,
    required this.onAccept,
    required this.onPayDebt,
    required this.onBuyKit,
    required this.onRecruit,
    this.onBuyPermit,
  });

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(color: VtColors.textSecondary, fontSize: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Allianz-Verwaltung · Kolonien', style: TextStyle(color: VtColors.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        if (state.assignedName == null && state.offerName != null) ...[
          Text(
            'Die Allianz weist jedem Siedler einen Planeten im Allianz-Raum zu — einmal. Hier wäre es ${state.offerName} (${state.offerDescription}).',
            style: text,
          ),
          Text(
            'Auflagen: Pacht ${ColonyBalance.allianceLeasePerDay} Credits je Tag ab der Gründung, gebaut wird nur im Umkreis von '
            '${ColonyBalance.allianceBuildRadius} Feldern ums Landepad, Lieferquoten nach Bedarf der Allianz, Kernkraft nur mit Genehmigung. '
            'Weitere Kolonien entstehen frei in freien und unerkundeten Systemen.',
            style: text,
          ),
          _Action(key: const ValueKey('accept-assignment'), icon: Icons.assignment_turned_in_outlined, label: 'Zuweisung annehmen: ${state.offerName}', onTap: onAccept),
        ],
        if (state.assignedName == null && state.offerName == null)
          const Text('In diesem System vergibt die Allianz keine Planeten.', style: text),
        if (state.assignedName != null) ...[
          Text(
            'Dein zugewiesener Planet: ${state.assignedName} (${state.assignedSystem ?? '?'}) — ${state.founded ? 'Kolonie gegründet' : 'noch nicht gegründet'}.',
            style: text,
          ),
          if (state.founded) Text('Pacht ${ColonyBalance.allianceLeasePerDay} Credits je Tag · offen: ${state.debt} Credits', style: text),
          if (state.quota != null) Text(state.quota!, style: text),
          if (state.debt > 0) _Action(key: const ValueKey('pay-debt'), icon: Icons.payments_outlined, label: 'Offene Pacht bezahlen (${state.debt} Credits)', onTap: state.credits > 0 ? onPayDebt : null),
          if (state.nuclearPermit)
            const Text('Kernkraft-Genehmigung: erteilt.', style: text)
          else
            _Action(
              key: const ValueKey('buy-permit'),
              icon: Icons.bolt_outlined,
              label: 'Kernkraft-Genehmigung kaufen (${ColonyBalance.nuclearPermitPrice} Credits)',
              onTap: state.credits >= ColonyBalance.nuclearPermitPrice ? onBuyPermit : null,
            ),
        ],
        if (state.kitPrice != null) ...[
          const SizedBox(height: 6),
          Text('Kolonie-Kit: Landekapsel, Wohnmodul, Generator, Lager, Forschungsterminal und Startvorrat. An Bord: ${state.kitsAboard}.', style: text),
          _Action(
            key: const ValueKey('buy-colony-kit'),
            icon: Icons.holiday_village_outlined,
            label: 'Kolonie-Kit kaufen (${state.kitPrice} Credits)',
            onTap: state.credits >= state.kitPrice! ? onBuyKit : null,
          ),
        ] else
          const Text('Kolonie-Kits verkaufen die Allianz-Werften.', style: TextStyle(color: VtColors.textMuted, fontSize: 12)),
        const SizedBox(height: 8),
        const Text('Siedler anwerben', style: TextStyle(color: VtColors.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
        Text(
          state.berths == 0
              ? 'Für Siedler braucht das Schiff ein Passagiermodul im Frachtslot (Ausrüster).'
              : 'Handgeld ${ColonyBalance.recruitPrice} Credits · Kojen ${state.passengersAboard}/${state.berths} belegt. Sie steigen in deiner Kolonie aus, so weit Wohnraum da ist.',
          style: text,
        ),
        for (final role in SettlerRole.values)
          if ((state.recruitOffer[role] ?? 0) > 0 || (state.passengers[role] ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${settlerRoleLabel(role)}: ${state.recruitOffer[role] ?? 0} verfügbar · ${state.passengers[role] ?? 0} an Bord',
                      style: text,
                    ),
                  ),
                  InkWell(
                    key: ValueKey('recruit-${role.name}'),
                    onTap: (state.recruitOffer[role] ?? 0) > 0 && state.passengersAboard < state.berths && state.credits >= ColonyBalance.recruitPrice
                        ? () => onRecruit(role)
                        : null,
                    borderRadius: BorderRadius.circular(VtRadii.chip),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0x335FD1FF), borderRadius: BorderRadius.circular(VtRadii.chip)),
                      child: const Text('+1', style: TextStyle(color: VtColors.textPrimary, fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
        if (state.colonies.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Deine Kolonien: ${state.colonies.join(', ')}', style: text),
        ],
      ],
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _Action({super.key, required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(VtRadii.button),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: onTap == null ? const Color(0x11FFFFFF) : const Color(0x33E0A030),
            borderRadius: BorderRadius.circular(VtRadii.button),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: onTap == null ? VtColors.textMuted : VtColors.accentAmber),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: TextStyle(color: onTap == null ? VtColors.textMuted : VtColors.textPrimary, fontSize: 13))),
            ],
          ),
        ),
      ),
    );
  }
}
