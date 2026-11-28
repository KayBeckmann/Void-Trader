import 'package:flutter/material.dart';

import '../game/void_trader_game.dart';
import 'design_tokens.dart';
import 'game_ui_state.dart';
import 'tool_mode.dart';
import 'widgets/build_menu.dart';
import 'widgets/building_panel_view.dart';
import 'widgets/dialog_panel.dart';
import 'widgets/feedback_toast.dart';
import 'widgets/hud_panel.dart';
import 'widgets/inspector_panel.dart';
import 'widgets/minimap_panel.dart';
import 'widgets/objective_panel.dart';
import 'widgets/resource_bar.dart';
import 'widgets/system_map_panel.dart';
import 'widgets/tech_tree_panel.dart';
import 'widgets/tutorial_panel.dart';
import 'widgets/toolbelt_panel.dart';
import 'widgets/top_status_bar.dart';

/// Flutter-HUD-Overlay für [VoidTraderGame] — komponiert aus eigenständigen
/// Panels (Roadmap UI-02) statt einer monolithischen Widget-Datei. Jedes
/// Panel bekommt reine Daten aus einem [GameUiState]-Snapshot, nicht die
/// [VoidTraderGame]-Instanz selbst — das macht die Panels ohne echtes Spiel
/// mit Beispielzustand testbar (siehe test/ui/widgets/).
///
/// Nur die reinen Info-Panels (Topbar/Ressourcen/Inspector/Feedback/Ziele)
/// stecken in [IgnorePointer] — [ToolbeltPanel] und [BuildMenu] brauchen
/// echten Touch-Input, um Klicks in Modus-/Gebäudeauswahl zu übersetzen
/// (Roadmap UI-04/UI-05). [BuildMenu] erscheint nur, während [ToolMode.
/// build] aktiv ist.
class GameHud extends StatelessWidget {
  final VoidTraderGame game;

  const GameHud({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        game.hudTick,
        game.activeTool,
        game.selectedBuildingType,
        game.selectedTile,
        game.feedbackMessage,
        game.currentZLevel,
        game.showSystemMap,
        game.shipLocationBodyId,
        game.showTechTree,
        game.openBuilding,
        game.dialog,
        game.tutorialRevision,
      ]),
      builder: (context, _) {
        final state = GameUiState.from(game);
        if (state.showSystemMap) {
          // Vollbild-Overlay (Roadmap Phase 9) — ersetzt bewusst das
          // gesamte übrige HUD statt es zu überlagern, damit während der
          // Kartenansicht keine Spielinteraktion (Bauen/Graben/…)
          // versehentlich durchschlägt.
          return SystemMapPanel(
            system: state.system,
            currentBodyId: state.shipLocationBodyId,
            shipFuel: state.shipFuel,
            onSelectBody: (id) => game.travelTo(id),
            onSellCargo: () => game.sellDockedShipCargo(),
            onBuySupplies: () => game.buyStationSupplies(),
            onClose: () => game.showSystemMap.value = false,
          );
        }
        if (state.showTechTree) {
          return TechTreePanel(
            techs: state.techs,
            researchPoints: state.researchPoints,
            samples: state.samples,
            nearTerminal: state.nearTerminal,
            onAnalyze: game.analyzeSamples,
            onResearch: game.researchTech,
            onClose: () => game.showTechTree.value = false,
          );
        }
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Vollbreite Topbar (Roadmap HUD-11) — bewusst NICHT in der
                // folgenden Row, damit sie über die volle Breite gestreckt
                // wird (CrossAxisAlignment.stretch der äußeren Column)
                // statt nur so breit wie ihr Inhalt zu sein.
                IgnorePointer(
                  child: TopStatusBar(
                    isDay: state.isDay,
                    timeLabel: state.timeLabel,
                    weather: state.weather,
                    zLevelLabel: state.zLevelLabel,
                    credits: state.credits,
                    shipCargoCount: state.shipCargoCount,
                    shipCargoCapacity: state.shipCargoCapacity,
                    day: state.day,
                    stamina: state.stamina,
                    researchPoints: state.researchPoints,
                  ),
                ),
                const SizedBox(height: 6),
                IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ResourceBar(inventory: state.inventory),
                      // Minimap "rechts oben unter/innerhalb der Topbar"
                      // (Roadmap HUD-13), Zielkette direkt darunter im
                      // selben rechten Streifen.
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MinimapPanel(
                            grid: state.minimapGrid,
                            facingX: state.facingX,
                            facingY: state.facingY,
                          ),
                          const SizedBox(height: 6),
                          ObjectivePanel(
                            objectives: state.objectives,
                            title: state.objectivesTitle,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                if (state.tutorialStep != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TutorialPanel(
                      step: state.tutorialStep!,
                      index: state.tutorialIndex,
                      total: tutorialSteps.length,
                      onNext: game.confirmTutorialStep,
                      onSkip: game.skipTutorial,
                      onHide: game.toggleTutorial,
                    ),
                  ),
                if (state.tutorialStep != null && state.buildingPanel != null) const SizedBox(height: 6),
                if (state.buildingPanel != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BuildingPanelView(
                      panel: state.buildingPanel!,
                      onClose: () => game.openBuilding.value = null,
                    ),
                  ),
                const Spacer(),
                IgnorePointer(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.dialog != null) ...[
                        DialogPanel(line: state.dialog!),
                        const SizedBox(height: 6),
                      ],
                      InspectorPanel(info: state.inspector),
                      const SizedBox(height: 6),
                      FeedbackToast(message: state.feedbackMessage),
                      const SizedBox(height: 6),
                      const _ControlsLegend(),
                    ],
                  ),
                ),
                if (state.activeTool == ToolMode.build) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BuildMenu(
                      selected: state.selectedBuildingType,
                      inventory: state.inventory,
                      onSelect: (type) =>
                          game.selectedBuildingType.value = type,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Align(
                  child: ToolbeltPanel(
                    activeTool: state.activeTool,
                    modes: primaryToolModes,
                    onSelect: (mode) => game.activeTool.value = mode,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ControlsLegend extends StatelessWidget {
  const _ControlsLegend();

  @override
  Widget build(BuildContext context) {
    return const HudPanel(
      color: VtColors.panelBackgroundSubtle,
      bordered: false,
      child: Text(
        'WASD Laufen · E/Klick Benutzen & Reden · Leertaste Abbauen · '
        'N Acker · Q Essen · Z Schlafen (Hütte) · K Tech-Tree · H Tutorial · Esc Schließen',
        style: TextStyle(color: VtColors.textSecondary, fontSize: 11),
        textAlign: TextAlign.center,
      ),
    );
  }
}
