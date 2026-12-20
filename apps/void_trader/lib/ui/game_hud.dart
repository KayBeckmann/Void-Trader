import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../game/void_trader_game.dart';
import 'design_tokens.dart';
import 'game_ui_state.dart';
import 'space_hud.dart';
import 'widgets/touch_flight_controls.dart';
import 'tool_mode.dart';
import 'widgets/build_menu.dart';
import 'widgets/building_panel_view.dart';
import 'widgets/colony_status_panel.dart';
import 'widgets/dialog_panel.dart';
import 'widgets/feedback_toast.dart';
import 'widgets/hud_panel.dart';
import 'widgets/inspector_panel.dart';
import 'widgets/minimap_panel.dart';
import 'widgets/missile_shop_view.dart';
import 'widgets/objective_panel.dart';
import 'widgets/outfitter_view.dart';
import 'widgets/resource_bar.dart';
import 'widgets/tech_tree_panel.dart';
import 'widgets/tutorial_panel.dart';
import 'widgets/zoom_control.dart';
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
        game.showGalaxyMap,
        game.galaxySelection,
        game.intelSystemId,
        game.showSpaceBuild,
        game.showOutfitter,
        game.mode,
        game.zoomLevel,
        game.showTechTree,
        game.openBuilding,
        game.dialog,
        game.tutorialRevision,
        game.showColonyStatus,
        touchInputSeen,
      ]),
      builder: (context, _) {
        if (game.inSpace) return SpaceHud(game: game);
        if (game.showOutfitter.value) {
          if (!game.canOutfit) {
            // Weggegangen: Ausrüster schließen (nach dem Bauen des Frames).
            WidgetsBinding.instance.addPostFrameCallback((_) => game.showOutfitter.value = false);
          } else {
            return _WorkshopOutfitter(game: game);
          }
        }
        final state = GameUiState.from(game);
        if (state.showTechTree) {
          return TechTreePanel(
            techs: state.techs,
            skillPoints: state.skillPoints,
            learned: state.learned,
            analysisYield: state.analysisYield,
            onLearn: game.learnSkill,
            researchPoints: state.researchPoints,
            samples: state.samples,
            nearTerminal: state.nearTerminal,
            onAnalyze: game.analyzeSamples,
            onResearch: game.researchTech,
            onClose: () => game.showTechTree.value = false,
          );
        }
        // Feste Ankerpunkte statt einer Spalte (Kays Feedback 28.11.2026:
        // „Die Menüs springen … Die Anzeigen sollten statisch bleiben“):
        // Jede Anzeige hat ihren eigenen Platz und verschiebt keine andere,
        // wenn sie erscheint oder wächst.
        final touch = touchInputSeen.value;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.touch && !touchInputSeen.value) touchInputSeen.value = true;
          },
          child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final panelMaxHeight = constraints.maxHeight * 0.5;
                return Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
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
                          power: state.power,
                          powerShort: state.powerShort,
                        ),
                      ),
                    ),
                    Positioned(
                      top: HudLayout.belowStatusBar,
                      left: 0,
                      child: IgnorePointer(
                        child: ResourceBar(inventory: state.inventory, backpackUsed: state.backpackUsed),
                      ),
                    ),
                    Positioned(
                      top: HudLayout.belowStatusBar,
                      right: 0,
                      child: IgnorePointer(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MinimapPanel(
                              grid: state.minimapGrid,
                              facingX: state.facingX,
                              facingY: state.facingY,
                              biome: game.site.biome,
                            ),
                            const SizedBox(height: 6),
                            ObjectivePanel(
                              objectives: state.objectives,
                              title: state.objectivesTitle,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: HudLayout.belowStatusBar,
                      right: 198,
                      child: ZoomControl(level: game.zoomLevel.value, labels: VoidTraderGame.zoomLabels, onChange: game.changeZoom),
                    ),
                    // Touch (Kays Wunsch 29.11.2026): Stick links, Aktionen
                    // rechts — Menüs unten links liegen darüber.
                    if (touch) ...[
                      Positioned(left: 4, bottom: 96, child: VirtualStick(onChanged: game.player.setStick)),
                      Positioned(
                        right: 4,
                        bottom: constraints.maxHeight * 0.36,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TouchActionButton(icon: Icons.touch_app, label: 'Aktion', onPressed: game.primaryAction, highlighted: game.currentInteractionHint() != null, size: 68),
                            const SizedBox(height: 10),
                            TouchActionButton(icon: Icons.hardware, label: 'Abbauen', onPressed: game.expeditionDig, size: 52),
                          ],
                        ),
                      ),
                    ],
                    // Kolonie-Übersicht (Kolonie Etappe 3): in Kolonien statt
                    // des Tutorials links oben.
                    if (game.colonyStatus case final colony?)
                      Positioned(
                        top: HudLayout.leftColumnTop,
                        left: 0,
                        child: game.showColonyStatus.value
                            ? ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: panelMaxHeight, maxWidth: constraints.maxWidth),
                                child: SingleChildScrollView(
                                  child: ColonyStatusPanel(
                                    state: colony,
                                    onClose: game.toggleColonyStatus,
                                    others: [for (final row in game.coloniesOverview) if (!row.here) row],
                                  ),
                                ),
                              )
                            : HudPanel(
                                child: InkWell(
                                  key: const ValueKey('colony-status-open'),
                                  onTap: game.toggleColonyStatus,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.holiday_village_outlined,
                                        size: 16,
                                        color: colony.unrest > 0 || colony.needs.any((n) => n.met == false) ? VtColors.accentRed : VtColors.accentGreen,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${colony.stage} · ${colony.population} Siedler · ${colony.satisfaction.round()} % [O]',
                                        style: const TextStyle(color: VtColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    // Außerhalb der Kolonien: die Liste aller (Etappe 4).
                    if (game.colonyStatus == null && game.showColonyStatus.value && game.colonies.isNotEmpty)
                      Positioned(
                        top: HudLayout.leftColumnTop,
                        left: 0,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: panelMaxHeight, maxWidth: constraints.maxWidth),
                          child: SingleChildScrollView(child: ColoniesOverviewPanel(rows: game.coloniesOverview, onClose: game.toggleColonyStatus)),
                        ),
                      ),
                    if (state.tutorialStep != null)
                      Positioned(
                        top: HudLayout.leftColumnTop,
                        left: 0,
                        child: TutorialPanel(
                          step: state.tutorialStep!,
                          index: state.tutorialIndex,
                          total: state.tutorialTotal,
                          onNext: game.confirmTutorialStep,
                          onSkip: game.skipTutorial,
                          onHide: game.toggleTutorial,
                        ),
                      ),
                    // Unten links: entweder das Baumenü oder ein Gebäudemenü,
                    // nach oben wachsend und bei Bedarf scrollbar.
                    if (state.activeTool == ToolMode.build)
                      Positioned(
                        left: 0,
                        bottom: 0,
                        child: BuildMenu(
                          selected: state.selectedBuildingType,
                          inventory: state.nearbySupply,
                          affordableBuildings: state.affordableBuildings,
                          lockedReasons: state.lockedBuildings,
                          maxHeight: panelMaxHeight,
                          onSelect: (type) => game.selectedBuildingType.value = type,
                          onClose: game.closeBuildMenu,
                        ),
                      )
                    else if (state.buildingPanel != null)
                      Positioned(
                        left: 0,
                        bottom: 0,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: panelMaxHeight),
                          child: SingleChildScrollView(
                            child: BuildingPanelView(
                              panel: state.buildingPanel!,
                              onClose: () => game.openBuilding.value = null,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: InspectorPanel(info: state.inspector),
                        ),
                      ),
                    ),
                    if (state.dialog != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: HudLayout.dialogBottom,
                        child: IgnorePointer(child: Center(child: DialogPanel(line: state.dialog!))),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: HudLayout.toastBottom,
                      child: IgnorePointer(
                        child: Center(child: FeedbackToast(message: state.feedbackMessage)),
                      ),
                    ),
                    if (!touch)
                      const Positioned(
                        left: 0,
                        right: 0,
                        bottom: HudLayout.legendBottom,
                        child: IgnorePointer(child: Center(child: _ControlsLegend())),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Center(
                        child: ToolbeltPanel(
                          activeTool: state.activeTool,
                          modes: primaryToolModes,
                          onSelect: (mode) => game.activeTool.value = mode,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          ),
        );
      },
    );
  }
}

/// Ausrüster der Werft im Dorf als Vollbild (Weltraum-Roadmap 29.11.2026).
class _WorkshopOutfitter extends StatelessWidget {
  final VoidTraderGame game;

  const _WorkshopOutfitter({required this.game});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xE60A0C18),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: HudPanel(
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.construction, color: VtColors.accentAmber, size: 18),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text('Werft: Schiff ausrüsten', style: TextStyle(color: VtColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            onPressed: () => game.showOutfitter.value = false,
                            icon: const Icon(Icons.close, color: VtColors.textPrimary),
                            tooltip: 'Schließen',
                          ),
                        ],
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          child: OutfitterView(
                            state: game.outfitter,
                            onUnequip: game.unequipModule,
                            onEquip: game.equipStoredModule,
                            onSellStored: game.sellStoredModule,
                            onOffer: game.craftModule,
                            onBuyHull: game.buyHull,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      MissileShopView(ammo: game.missileAmmo, workshop: true, onGet: game.craftMissiles),
                      const SizedBox(height: 6),
                      Center(child: FeedbackToast(message: game.feedbackMessage.value)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Feste Abstände der HUD-Anker (in logischen Pixeln innerhalb des
/// Randabstands).
abstract final class HudLayout {
  /// Unterkante der Statusleiste.
  static const double belowStatusBar = 52;

  /// Platz für bis zu zwei Zeilen Ressourcen-Chips.
  static const double leftColumnTop = 128;

  /// Über der Werkzeugleiste: Tastenleiste, Meldung, Dialog.
  static const double legendBottom = 80;
  static const double toastBottom = 132;
  static const double dialogBottom = 176;

  /// Die Tastenleiste bricht höchstens in zwei Zeilen um, damit sie dem
  /// Infokasten rechts unten nicht in die Quere kommt.
  static const double legendMaxWidth = 520;
}

class _ControlsLegend extends StatelessWidget {
  const _ControlsLegend();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: HudLayout.legendMaxWidth),
      child: _legendPanel,
    );
  }

  static const _legendPanel = HudPanel(
    color: VtColors.panelBackgroundSubtle,
    bordered: false,
    child: Text(
      'WASD Laufen · E/Klick Benutzen & Reden · Leertaste Abbauen · '
      'N Acker · Q Essen · Z Schlafen (Hütte) · K Tech-Tree · O Kolonie · H Tutorial · +/−/Mausrad Zoom · Esc Schließen',
      style: TextStyle(color: VtColors.textSecondary, fontSize: 11),
      textAlign: TextAlign.center,
    ),
  );
}
