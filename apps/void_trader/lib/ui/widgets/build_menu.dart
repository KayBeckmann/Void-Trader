import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';

/// Kleines Bau-/Craft-Menü V1 (Roadmap UI-05): listet jeden [BuildingType]
/// mit Kosten und markiert, ob sie gerade leistbar sind. Ein Tap wählt den
/// Typ nur aus (setzt [VoidTraderGame.selectedBuildingType]) — platziert
/// wird weiterhin per Klick auf die Karte über [VoidTraderGame.
/// performActionAt], inklusive Bauvorschau im Inspector-Panel.
///
/// Nur sichtbar/sinnvoll, wenn [ToolMode.build] aktiv ist — das entscheidet
/// [GameHud], nicht dieses Widget selbst.
class BuildMenu extends StatelessWidget {
  final BuildingType? selected;
  final Map<Resource, int> inventory;
  final Set<BuildingType>? affordableBuildings;
  final ValueChanged<BuildingType> onSelect;

  /// Noch nicht erforschte Gebäude mit dem Grund („Erforschen: Zimmerei“).
  final Map<BuildingType, String> lockedReasons;

  /// Schließt das Menü (zurück zur Hand) — Kays Feedback 28.11.2026: „ich
  /// weiß nicht, wie ich das Baumenü wieder schließe“.
  final VoidCallback? onClose;

  /// Höchste Höhe; darüber scrollt die Liste, statt andere Anzeigen zu
  /// verschieben.
  final double maxHeight;

  const BuildMenu({
    super.key,
    required this.selected,
    required this.inventory,
    this.affordableBuildings,
    required this.onSelect,
    this.lockedReasons = const {},
    this.onClose,
    this.maxHeight = double.infinity,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 360, maxHeight: maxHeight),
      child: HudPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Baumenü',
                    style: TextStyle(color: VtColors.textPrimary, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    key: const Key('build-menu-close'),
                    tooltip: 'Schließen (Esc)',
                    visualDensity: VisualDensity.compact,
                    onPressed: onClose,
                    icon: const Icon(Icons.close, color: VtColors.textSecondary, size: 18),
                  ),
              ],
            ),
            const Text(
              'Gebäude wählen, dann auf die Karte klicken.',
              style: TextStyle(color: VtColors.textMuted, fontSize: 11),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final type in playerBuildableTypes)
                      _BuildMenuEntry(
                        type: type,
                        active: type == selected,
                        affordable: affordableBuildings?.contains(type) ??
                            _canAfford(inventory, buildingDefinitionFor(type).buildCost),
                        lockedReason: lockedReasons[type],
                        onTap: () => onSelect(type),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _canAfford(Map<Resource, int> inventory, Map<Resource, int> cost) {
    for (final entry in cost.entries) {
      if ((inventory[entry.key] ?? 0) < entry.value) return false;
    }
    return true;
  }
}

class _BuildMenuEntry extends StatelessWidget {
  final BuildingType type;
  final bool active;
  final bool affordable;
  final String? lockedReason;
  final VoidCallback onTap;

  const _BuildMenuEntry({
    required this.type,
    required this.active,
    required this.affordable,
    required this.onTap,
    this.lockedReason,
  });

  @override
  Widget build(BuildContext context) {
    final definition = buildingDefinitionFor(type);
    final locked = lockedReason != null;
    final costText = locked
        ? lockedReason!
        : definition.buildCost.entries
            .map((e) => '${VoidTraderGame.resourceLabel(e.key)} ${e.value}')
            .join(', ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(VtRadii.button),
      child: Container(
        margin: const EdgeInsets.only(top: VtSpacing.xs),
        padding: const EdgeInsets.symmetric(horizontal: VtSpacing.sm, vertical: VtSpacing.xs),
        decoration: BoxDecoration(
          color: active ? VtColors.accentAmber : const Color(0x30FFFFFF),
          borderRadius: BorderRadius.circular(VtRadii.button),
          border: Border.all(color: active ? VtColors.accentAmber : VtColors.panelBorder),
          boxShadow: active ? VtGlow.soft(VtColors.accentAmber) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked ? Icons.lock_outline : (affordable ? Icons.check_circle_outline : Icons.block),
              color: locked ? VtColors.textMuted : (affordable ? VtColors.accentGreen : VtColors.accentRed),
              size: 13,
            ),
            const SizedBox(width: VtSpacing.sm),
            Text(
              definition.name,
              style: TextStyle(
                color: active ? Colors.black : VtColors.textPrimary,
                fontSize: 12,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            const SizedBox(width: VtSpacing.sm),
            Flexible(
              child: Text(
                costText,
                style: TextStyle(
                  color: active ? Colors.black87 : (locked ? VtColors.textMuted : VtColors.textSecondary),
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
