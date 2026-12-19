import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_physics/vt_physics.dart';

import '../game/void_trader_game.dart';
import 'minimap_data.dart';
import 'objective.dart';
import 'tile_inspector_info.dart';
import 'tool_mode.dart';
import 'widgets/tech_tree_panel.dart';

/// Sichtradius der Minimap in Tiles (Roadmap HUD-13: "Renderbudget klein
/// halten") — bewusst GRÖSSER als der Kamera-/Fog-of-War-Sichtradius
/// ([VoidTraderGame._viewRadius] = 16): genau darin liegt der Sinn einer
/// Minimap, mehr von der bereits erkundeten Umgebung zu zeigen als gerade
/// auf dem Bildschirm sichtbar ist. `peekTileAt`/`ExplorationTracker`
/// bleiben trotzdem strikt auf bereits geladene/entdeckte Chunks
/// beschränkt (siehe [buildMinimapGrid]), das Budget wächst also nur bei
/// tatsächlich erkundeter Fläche, nicht bei frischer Chunk-Generierung.
const int _minimapRadiusTiles = 24;

/// Unveränderlicher Snapshot des UI-relevanten Spielzustands (Roadmap
/// UI-01). Wird periodisch aus [VoidTraderGame] gebaut, damit HUD-Widgets
/// nicht direkt an die Spiel-Engine gekoppelt sein müssen und sich mit
/// Beispielzustand ohne echtes Spiel testen lassen (siehe UI-02-Tests).
class GameUiState {
  final Map<Resource, int> inventory;

  /// Belegte Rucksackplätze (ohne Credits).
  final int backpackUsed;

  /// Stromnetz „Bedarf/Leistung“ (mit Akkustand), `null` ohne Kraftwerk.
  final String? power;
  final bool powerShort;

  /// Rucksack plus Lager in Grundreichweite des Spielers.
  final Map<Resource, int> nearbySupply;
  final Set<BuildingType> affordableBuildings;
  final bool isDay;
  final String timeLabel;
  final Weather weather;
  final ToolMode activeTool;
  final BuildingType? selectedBuildingType;
  final TileInspectorInfo inspector;
  final String? feedbackMessage;
  final List<ObjectiveStatus> objectives;

  /// Überschrift der Zielkarte, z. B. „Akt 1 · Ankommen“.
  final String objectivesTitle;

  /// Laufender Spieltag, Ausdauer (0–1), Forschungspunkte und Proben
  /// (Konzept-Neustart 28.11.2026).
  final int day;
  final double stamina;
  final int researchPoints;
  final int samples;

  /// Tech-Tree-Vollbild und dessen Inhalt.
  final bool showTechTree;
  final List<TechCardData> techs;
  final bool nearTerminal;
  final int skillPoints;
  final Set<SkillId> learned;
  final int analysisYield;

  /// Offenes Gebäudemenü und aktueller Dialog, falls vorhanden.
  final BuildingPanelState? buildingPanel;
  final DialogLine? dialog;

  /// Aktueller Tutorial-Schritt (`null`, wenn beendet oder ausgeblendet)
  /// und seine Position in der Kette.
  final TutorialStep? tutorialStep;
  final int tutorialIndex;
  final int tutorialTotal;

  /// Noch nicht erforschte Gebäude mit Grund, fürs Baumenü.
  final Map<BuildingType, String> lockedBuildings;

  /// Aktuelle z-Ebene des Spielers (Roadmap MOV-03) — deutsches Label fürs
  /// HUD, siehe [VoidTraderGame.zLevelLabel].
  final String zLevelLabel;

  /// Credits separat vom übrigen Inventar (Roadmap HUD-11: TopStatusBar
  /// zeigt Credits prominent, nicht nur als Eintrag in der Ressourcenliste).
  final int credits;

  /// Summe aller Fracht-Einheiten im Schiffslager (Roadmap HUD-11:
  /// "Schiff/Fracht-Kurzstatus"), Credits UND Treibstoff ausgenommen —
  /// Credits liegen beim Spieler, nicht im Frachtraum (siehe
  /// VoidTraderGame.loadCargoAt); Treibstoff ist seit Roadmap Phase 9 V9
  /// kein Frachtgut, sondern der Antrieb des Schiffs (siehe [shipFuel]
  /// für dessen eigenen, separaten Stand).
  final int shipCargoCount;

  /// Kapazität des Laderaums (Roadmap Phase 9, V10: "Frachtraum-
  /// Kapazitätslimit") — fürs HUD als "belegt/Kapazität".
  final int shipCargoCapacity;

  /// Aktueller Treibstoffstand im Schiff (Roadmap Phase 9, V9:
  /// "Treibstoffverbrauch") — separat von [shipCargoCount], damit das HUD
  /// den Tankstand als eigene Größe zeigen kann statt ihn in der
  /// allgemeinen Fracht-Summe zu verstecken.
  final int shipFuel;

  /// Minimap-Raster um die Spielerposition (Roadmap HUD-13), Spieler ist
  /// per Konstruktion immer die Mitte — siehe [buildMinimapGrid].
  final List<List<MinimapCell>> minimapGrid;

  /// Blickrichtung des Spielers für den Minimap-Richtungspfeil (Roadmap
  /// FOW-02/HUD-13), als eigenständige Doubles statt Flame-Vector2 — die
  /// Widgets sollen nicht an die Flame-Typen gekoppelt sein.
  final double facingX;
  final double facingY;

  const GameUiState({
    required this.inventory,
    this.backpackUsed = 0,
    this.power,
    this.powerShort = false,
    this.nearbySupply = const {},
    this.affordableBuildings = const {},
    required this.isDay,
    required this.timeLabel,
    required this.weather,
    required this.activeTool,
    required this.selectedBuildingType,
    required this.inspector,
    required this.feedbackMessage,
    required this.objectives,
    this.objectivesTitle = 'Ziele',
    this.day = 1,
    this.stamina = 1,
    this.researchPoints = 0,
    this.samples = 0,
    this.showTechTree = false,
    this.techs = const [],
    this.nearTerminal = false,
    this.skillPoints = 0,
    this.learned = const {},
    this.analysisYield = 0,
    this.buildingPanel,
    this.dialog,
    this.tutorialStep,
    this.tutorialIndex = 0,
    this.tutorialTotal = 0,
    this.lockedBuildings = const {},
    required this.zLevelLabel,
    required this.credits,
    required this.shipCargoCount,
    required this.shipCargoCapacity,
    required this.shipFuel,
    required this.minimapGrid,
    required this.facingX,
    required this.facingY,
  });

  factory GameUiState.from(VoidTraderGame game) {
    final tile = game.inspectedTile;
    final journey = buildJourneyObjectives(
      researched: game.research.researched,
      labLevel: game.research.labLevel,
      questsCompleted: game.quests.completedCount,
      foodEverHarvested: game.foodEverHarvested,
      storedInStorage: game.tutorial.deposited,
      built: game.builtBuildingTypes,
      droneCount: game.drones.length,
      droneDeliveries: game.research.stat(StatId.droneDeliveries),
      shipAssembled: game.shipAssembled,
      launched: game.launched,
      colonies: game.colonies.length,
      readyToResearch: [
        for (final id in TechId.values)
          if (game.research.status(id) == TechStatus.ready) id,
      ],
    );
    final playerTile = (
      x: (game.player.position.x / VoidTraderGame.tileSize).floor(),
      y: (game.player.position.y / VoidTraderGame.tileSize).floor(),
    );
    return GameUiState(
      inventory: game.inventory.snapshot,
      backpackUsed: game.inventory.bulkUnits,
      power: game.hasPowerGrid ? game.powerStatusLabel : null,
      powerShort: game.anyNetworkShort,
      nearbySupply: game.supplyAtPlayer.totals,
      affordableBuildings: game.activeTool.value == ToolMode.build
          ? playerBuildableTypes.where(game.canAffordBuildingAtPlayer).toSet()
          : const <BuildingType>{},
      isDay: game.dayNightCycle.isDay,
      timeLabel: _timeLabel(game.dayNightCycle),
      weather: game.weather.current,
      activeTool: game.activeTool.value,
      selectedBuildingType: game.selectedBuildingType.value,
      inspector: game.inspectTile(tile.x, tile.y),
      feedbackMessage: game.feedbackMessage.value,
      objectives: journey.objectives,
      objectivesTitle: journey.title,
      day: game.currentDay,
      stamina: game.stamina.fraction,
      researchPoints: game.research.points,
      samples: game.inventory.count(Resource.sample),
      showTechTree: game.showTechTree.value,
      techs: game.showTechTree.value ? _techCards(game) : const [],
      nearTerminal: game.isNearTerminal,
      skillPoints: game.research.skillPoints,
      learned: {for (final skill in SkillId.values) if (game.research.knows(skill)) skill},
      analysisYield: game.research.sampleValue(game.inventory.count(Resource.sample)),
      buildingPanel: game.buildingPanel(),
      dialog: game.dialog.value,
      // Das Dorf-Tutorial gehört auf die Heimatwelt.
      tutorialStep: game.tutorial.hidden || game.onExpedition ? null : game.tutorial.currentStep,
      tutorialIndex: game.tutorial.stepIndex,
      tutorialTotal: game.tutorial.steps.length,
      lockedBuildings: {
        for (final type in playerBuildableTypes)
          if (!game.research.isBuildingUnlocked(type))
            type: 'Erforschen: ${techFor(techUnlockingBuilding(type)!).name}',
      },
      // In einer Landezone steht statt der Ebene der Ort.
      zLevelLabel: switch (game.expedition) {
        // Kolonien haben wie die Heimatwelt Hügel und Höhlen.
        final zone? when zone.colony =>
          'Kolonie ${zone.body.name} · ${game.colonies[zone.body.id]?.totalPopulation ?? 0} Siedler · ${VoidTraderGame.zLevelLabel(game.currentZLevel.value)}',
        final zone? => '${zone.body.name} · ${zone.biomeLabel}',
        null => VoidTraderGame.zLevelLabel(game.currentZLevel.value),
      },
      credits: game.inventory.count(Resource.credits),
      shipCargoCount: game.ship.cargoUsed,
      shipCargoCapacity: game.ship.cargoCapacity,
      shipFuel: game.ship.cargo.count(Resource.fuel),
      minimapGrid: buildMinimapGrid(
        world: game.simulationWorld,
        explorationTracker: game.explorationTracker,
        centerX: playerTile.x,
        centerY: playerTile.y,
        z: game.currentZLevel.value,
        radiusTiles: _minimapRadiusTiles,
      ),
      facingX: game.player.facingDirection.x,
      facingY: game.player.facingDirection.y,
    );
  }

  static List<TechCardData> _techCards(VoidTraderGame game) => [
    for (final tech in techTree.values)
      TechCardData(
        id: tech.id,
        name: tech.name,
        description: tech.description,
        act: tech.act,
        cost: tech.researchCost,
        status: game.research.status(tech.id),
        milestoneLabel: tech.milestone.label,
        milestoneProgress: game.research.stat(tech.milestone.stat),
        milestoneTarget: tech.milestone.target,
        prerequisites: [
          for (final pre in tech.prerequisites)
            '${game.research.isResearched(pre) ? '✓' : '○'} ${techFor(pre).branch.label} · ${techFor(pre).name}',
        ],
        unlocks: game.unlockSummary(tech.id),
      ),
  ];

  static String _timeLabel(DayNightCycle cycle) {
    final totalMinutes = (cycle.timeOfDay * 24 * 60).floor();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }
}
