import 'dart:math' as math;

import 'package:flame/events.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flame/input.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';
import 'package:vt_npc/vt_npc.dart';
import 'package:vt_physics/vt_physics.dart';
import 'package:vt_system/vt_system.dart';
// Alias nötig: FlameGame definiert selbst einen `world`-Getter/Kamera-World —
// Namenskollision mit vt_world.World.
import 'package:vt_world/vt_world.dart' as vt_world;

import '../ui/tile_inspector_info.dart';
import '../ui/tool_mode.dart';
import 'day_night_tint_component.dart';
import 'drone_layer_component.dart';
import 'debug_map_component.dart';
import 'fog_of_war_component.dart';
import 'npc_component.dart';
import 'player_component.dart';
import 'range_overlay_component.dart';
import 'tile_highlight_component.dart';
import 'tile_sprite_map_component.dart';
import 'tutorial_marker_component.dart';

part 'parts/daily_life.dart';
part 'parts/drones.dart';
part 'parts/interaction.dart';
part 'parts/logistics.dart';
part 'parts/power.dart';
part 'parts/production.dart';
part 'parts/progression.dart';
part 'parts/tutorial.dart';

/// Welcher [NpcType] (Bedürfnis-Simulation aus vt_npc) zu einem
/// Dorfbewohner passt.
NpcType _npcTypeFor(vt_world.Villager villager) {
  switch (villager.id) {
    case 'lio':
      return NpcType.farmer;
    case 'bram':
      return NpcType.miner;
    case 'okan':
      return NpcType.mechanic;
    case 'tamsin':
      return NpcType.trader;
    case 'jun':
      return NpcType.pilot;
    default:
      return NpcType.colonist;
  }
}

/// Root Flame game.
///
/// Zeigt [TileSpriteMapComponent] (Pixel-Art-Tiles + Wasserzustand) als
/// normale Ansicht plus eine steuerbare [PlayerComponent] mit
/// Kamera-Follow. Die Spielfigur bleibt dabei **immer im Bildmittelpunkt**
/// — die Karte rendert stattdessen jeden Frame neu ein Fenster rund um die
/// Spielerposition, die Welt scrollt also unter dem Spieler statt an ein
/// festes Fenster gebunden zu sein (siehe TileSpriteMapComponent).
/// [DebugMapComponent] liegt als schaltbares Debug-Overlay (F1) darüber.
///
/// Interaktionen funktionieren über **zwei gleichwertige Wege** (Roadmap
/// UI-Slice 1): Tastatur (Space/E graben, 1-5 wählt Baumodus + Gebäudetyp,
/// C craften, V verkaufen, L Fracht laden, U Fracht entladen) und Maus/
/// Touch (Klick führt die per [activeTool] gewählte Aktion an der
/// Klickposition aus, siehe [performActionAt]) — beide rufen dieselben
/// Aktionsmethoden auf. Ein periodischer Fluid-Tick ([WorldFluidBridge])
/// lässt echtes Wasser aus vt_world im sichtbaren Fenster fließen
/// (Phase 3). Ein [DayNightCycle]
/// und ein [WeatherSystem] treiben drei NPCs mit einfacher Tagesroutine an
/// (Phase 5).
class VoidTraderGame extends FlameGame
    with HasKeyboardHandlerComponents, TapCallbacks, PointerMoveCallbacks {
  VoidTraderGame({this.seed = 1})
    : simulationWorld = vt_world.World(seed),
      weather = WeatherSystem(seed: seed),
      _random = math.Random(seed) {
    // In der Initializer-Liste kann fluidBridge noch nicht auf
    // simulationWorld verweisen (Felder dürfen sich dort nicht gegenseitig
    // referenzieren) — daher hier im Konstruktor-Body zugewiesen, wo
    // simulationWorld bereits gesetzt ist. Beide müssen zwingend dieselbe
    // World-Instanz teilen, sonst simuliert die Fluid-Brücke eine andere
    // Welt als die, in der der Spieler tatsächlich gräbt/läuft.
    fluidBridge = WorldFluidBridge(simulationWorld, vt_world.ZLevel.surface);
  }

  /// Sichtradius der Karte um die Spielfigur (in Tiles). Das gerenderte
  /// Fenster ist damit `2 * _viewRadius + 1` Tiles breit/hoch.
  static const int _viewRadius = 16;

  /// Sekunden zwischen zwei Fluid-Simulationsschritten. Nicht jeden Frame,
  /// damit die Simulation chunk-basiert budgetiert bleibt (Roadmap
  /// Designregel Phase 3) statt jeden Tick das ganze Fenster neu zu bauen.
  static const double _fluidTickInterval = 0.5;

  /// Sekunden zwischen zwei Waldwachstums-Schritten (Roadmap: "Wald sollte
  /// sich regenerieren und ausbreiten können", Kays Feedback 2026-09-27).
  /// Deutlich seltener als der Fluid-Tick — Waldwachstum ist ein
  /// Hintergrundprozess über Minuten/Stunden, keine Simulation, die auf
  /// Sekunden reagieren muss.
  static const double _forestGrowthTickInterval = 5.0;

  /// Sekunden zwischen zwei HUD-Aktualisierungen. Das Flutter-Overlay muss
  /// nicht jeden Frame neu bauen, nur oft genug für ein reaktionsfreudiges
  /// Interface.
  static const double _hudTickInterval = 0.2;

  /// Kachelgröße in Pixeln — an die importierten Pixel-Art-Assets angelehnt
  /// (siehe assets/pixel-art/manifest.json), von Sprite- und Debug-Karte
  /// gemeinsam genutzt, damit beide exakt dasselbe Fenster zeigen.
  static const double tileSize = 32;

  /// Welt-Seed — gehört zum Spielstand.
  final int seed;

  final vt_world.World simulationWorld;

  /// Wird regelmäßig und nach dem Schlafen aufgerufen, damit die App den
  /// Spielstand sichert (siehe SaveGame).
  void Function()? onAutosave;

  /// Sekunden zwischen zwei automatischen Speicherungen.
  static const double autosaveInterval = 120;
  double _autosaveAccumulator = 0;
  final Inventory inventory = Inventory();
  final Ship ship = Ship();
  /// 24 Spielstunden dauern 15 Minuten; wach ist man von 6 bis 2 Uhr,
  /// also gut 12 Minuten pro Tag (Konzept-Neustart 28.11.2026).
  final DayNightCycle dayNightCycle = DayNightCycle(dayLengthSeconds: 900);

  /// Forschungsstand: Punkte, Meilensteine, erforschte Techs.
  ResearchState research = ResearchState();

  /// Aufträge der Dorfbewohner.
  QuestLog quests = QuestLog();

  /// Ausdauer des Spielers (Harvest-Moon-Tage).
  final Stamina stamina = Stamina();

  /// Zufall für Probenfunde — mit dem Welt-Seed, damit Läufe
  /// reproduzierbar bleiben.
  final math.Random _random;

  /// Laufende Produktionsaufträge (Schmelzofen, Raffinerie) je
  /// Gebäude-Anker.
  final Map<({int x, int y}), ProductionJob> productionJobs = {};

  /// Anker der Gebäude, die der Spieler selbst gebaut hat (das Dorf-Landepad
  /// gehört der Siedlung, das eigene Schiff startet vom eigenen).
  final Set<({int x, int y, int z})> ownedBuildings = {};

  /// Das eigene Schiff ist in der Werft montiert (Akt 3).
  bool shipAssembled = false;

  /// Das Schiff ist gestartet — Ende von Akt 3, ab hier Systemkarte.
  bool launched = false;

  /// Ob der Tech-Tree als Vollbild angezeigt wird (Taste K oder Terminal).
  final ValueNotifier<bool> showTechTree = ValueNotifier(false);

  /// Gebäude, dessen Aktionsmenü gerade offen ist (Anker), sonst `null`.
  final ValueNotifier<({int x, int y})?> openBuilding = ValueNotifier(null);

  /// Was ein Bewohner gerade sagt (Dialogfeld), sonst `null`.
  final ValueNotifier<DialogLine?> dialog = ValueNotifier(null);

  /// Einführungs-Tutorial (siehe [VoidTraderTutorial]).
  final TutorialState tutorial = TutorialState();

  /// Erhöht sich, sobald das Tutorial einen Schritt weiter ist — fürs HUD.
  final ValueNotifier<int> tutorialRevision = ValueNotifier(0);
  double _dialogRemaining = 0;

  /// Zuletzt verarbeiteter Tag (für Wachstum über Nacht, siehe
  /// [VoidTraderDailyLife]).
  int _lastDayNumber = 0;
  final WeatherSystem weather;
  final List<Npc> npcs = [];
  late final WorldFluidBridge fluidBridge;
  late final TileSpriteMapComponent spriteMap;
  late final DebugMapComponent map;
  late final FogOfWarComponent fogOfWar;
  late final TileHighlightComponent tileHighlight;
  late final TileHighlightComponent hoverHighlight;
  late final DayNightTintComponent dayNightTint;
  late final PlayerComponent player;
  late final List<NpcComponent> npcComponents;

  /// Welche Tiles der Spieler entdeckt hat/gerade sieht (Roadmap FOW-01
  /// bis FOW-03) — von [fogOfWar] gerendert, von [_updateFieldOfView]
  /// periodisch aktualisiert.
  final vt_world.ExplorationTracker explorationTracker =
      vt_world.ExplorationTracker();

  /// Sekunden zwischen zwei Sichtfeld-Berechnungen — budgetiert statt jeden
  /// Frame neu zu berechnen (Roadmap FOW-02: "FOV-Berechnung muss
  /// budgetiert ... sein").
  static const double _visibilityTickInterval = 0.15;
  double _visibilityTickAccumulator = 0;

  /// Alle Arbeitsdrohnen; jede gehört zu einem Drohnenhub (siehe
  /// [VoidTraderDrones]). Sie fliegen jeden Frame ein Stück weiter.
  final List<Drone> drones = [];
  int _nextDroneId = 1;

  /// Inhalt jedes Lagers (Dorflager und eigene), indiziert über den Anker
  /// samt Ebene (siehe [VoidTraderLogistics]).
  final Map<({int x, int y, int z}), StorageState> storages = {};

  /// Brennstoff und Einstellung je Generator (siehe [VoidTraderPower]).
  final Map<({int x, int y, int z}), GeneratorState> generators = {};

  /// Ladung je Akku (Leistung × Sekunden).
  final Map<({int x, int y, int z}), double> batteries = {};

  /// Förderaufzüge → Kachel ihres Schachts.
  final Map<({int x, int y, int z}), ({int x, int y})> elevators = {};
  final Map<({int x, int y, int z}), double> _elevatorProgress = {};

  /// Die Stromnetze aus der letzten Berechnung (siehe [VoidTraderPower]).
  List<PowerNetwork> powerNetworks = [];
  final Map<({int x, int y, int z}), int> _networkIndex = {};

  /// Startpunkt einer Kabelstrecke, die gerade gelegt wird.
  ({int x, int y})? cableStart;
  double _powerTickAccumulator = 0;

  /// Stationen im Dauerbetrieb: Anker → Rezept-ID (siehe
  /// [VoidTraderProduction.toggleAutoProduction]).
  final Map<({int x, int y}), String> autoProduction = {};

  /// Platzierte Pumpen, indiziert über ihre Welt-Tile-Koordinate + z-Ebene
  /// (Roadmap MVP-Definition Punkt 5) — nur die Position zählt, sie pumpen
  /// im Umkreis [pumpRange].
  final Set<({int x, int y, int z})> pumps = {};

  /// Sekunden zwischen zwei Pumpen-Simulationsschritten — budgetiert statt
  /// jeden Frame.
  static const double _pumpTickInterval = 1.0;
  double _pumpTickAccumulator = 0;

  /// Wasserstand, den eine Pumpe pro Tick aus einem gefluteten Tile in
  /// Reichweite abpumpt. Bei [_pumpTickInterval] von 1s dauert das Trockenlegen
  /// eines voll gefluteten Tiles (waterLevel 1.0) rund 7 Sekunden — spürbar
  /// langsamer als die Sofortwirkung von [VoidTraderGame.sealAt], aber
  /// ohne Spielerklick.
  static const double _pumpDrainPerTick = 0.15;

  /// Angebaute Pflanzen, indiziert über ihre Welt-Tile-Koordinate + z-Ebene
  /// (Roadmap Phase 1: "Feld vorbereiten") — dasselbe Muster wie [drones]/
  /// [pumps]: Acker-Tiles selbst bleiben in vt_world unverändert, der
  /// Anbau-Zustand lebt separat in der Spielschicht.
  final Map<({int x, int y, int z}), Crop> crops = {};

  double _fluidTickAccumulator = 0;
  double _hudTickAccumulator = 0;
  double _forestGrowthTickAccumulator = 0;

  /// Zählt jeden [_tickForestGrowth]-Aufruf hoch — Eingabe für
  /// [vt_world.World.stepForestGrowth]s [tick]-Parameter, damit
  /// aufeinanderfolgende Aufrufe unterschiedliche, aber deterministische
  /// Zufallsmuster ziehen (siehe dortige Doc).
  int _forestGrowthTick = 0;

  /// Spieler-Tile im letzten Frame (Roadmap MOV-03) — vergleicht sich jeden
  /// Frame gegen die aktuelle Position, um eine Rampe nur EINMAL beim
  /// Betreten auszulösen statt bei jedem Frame, in dem der Spieler auf ihr
  /// steht (sonst würde die Ebene bei stehendem Spieler ständig hin- und
  /// herspringen).
  ({int x, int y})? _lastPlayerTile;

  /// Aktuelle z-Ebene des Spielers (Roadmap MOV-03: "Kamera/Rendering muss
  /// die aktuelle z-Ebene visuell kommunizieren"). Karte, Kollision und
  /// Interaktionen (Graben/Bauen/Craften/Verkaufen/Fracht laden) beziehen
  /// sich immer auf diese Ebene, nicht mehr fest auf die Oberfläche.
  final ValueNotifier<int> currentZLevel = ValueNotifier(
    vt_world.ZLevel.surface,
  );

  /// Das System, in dem der Spieler unterwegs ist (Roadmap Phase 9) — in
  /// V1/V2 immer [defaultHomeSystem], da prozedurale Systemgenerierung
  /// und Reise zwischen Systemen (statt nur zwischen Körpern innerhalb
  /// eines Systems) noch nicht Teil dieser Schritte sind.
  final StarSystem currentSystem = defaultHomeSystem;

  /// Ob die Systemkarte gerade als Vollbild-Overlay angezeigt wird
  /// (Taste M schaltet um, siehe [_handleAction]) — blockiert bewusst die
  /// übrige Spielinteraktion, solange sie offen ist (siehe
  /// SystemMapPanel).
  final ValueNotifier<bool> showSystemMap = ValueNotifier(false);

  /// An welchem Himmelskörper das Schiff gerade steht (Roadmap Phase 9,
  /// V2: "Schiffsstandort + Reise zwischen Systemkörpern") — startet am
  /// Heimatplaneten. Ein Tap auf einen anderen Körper in der Systemkarte
  /// setzt diesen Wert über [travelTo]. Bewusst noch ohne Reisedauer/
  /// -animation und ohne jede Auswirkung auf die Planetenoberfläche
  /// (Andocken/Ankunft folgen später) — reine Standort-Buchhaltung.
  late final ValueNotifier<String> shipLocationBodyId = ValueNotifier(
    currentSystem.homePlanet.id,
  );

  /// Zähler für erfolgreich abgebaute Tiles (nützlich für UI/Debug,
  /// unabhängig vom Inventarstand).
  int minedResourceCount = 0;

  /// Fortschritts-Tracking fürs Ziel-/Tutorialpanel (Roadmap UI-07) —
  /// bewusst als einfache Zähler/Sets statt eines Quest-Systems.
  final Set<BuildingType> builtBuildingTypes = {};
  int totalCrafted = 0;
  bool cargoEverLoaded = false;
  bool workedAtWorkshopEver = false;
  bool foodEverHarvested = false;

  /// Verbleibende Abklingzeit bis zur nächsten Werkstatt-Schicht (siehe
  /// [workAt]), in Sekunden Spielzeit. Zählt in [update] herunter.
  double _workCooldownRemaining = 0;

  /// Aktiver Toolbelt-Modus (Roadmap UI-04). Bestimmt, was ein Klick auf
  /// die Karte tut — siehe [performActionAt].
  final ValueNotifier<ToolMode> activeTool = ValueNotifier(ToolMode.inspect);

  /// Welches Gebäude im Baumenü ausgewählt ist (Roadmap UI-05), relevant
  /// wenn [activeTool] auf [ToolMode.build] steht.
  final ValueNotifier<BuildingType?> selectedBuildingType = ValueNotifier(null);

  /// Tile unter dem Mauszeiger/Finger (Roadmap UI-03: Hover-Highlight),
  /// `null` wenn außerhalb der Karte oder auf Touch-Geräten ohne Hover.
  final ValueNotifier<({int x, int y})?> hoveredTile = ValueNotifier(null);

  /// Zuletzt angeklicktes Tile (Roadmap UI-03: Selected-Highlight +
  /// Inspector). `null` bis zum ersten Klick — der Inspector fällt in dem
  /// Fall auf die Spielerposition zurück, siehe [inspectedTile].
  final ValueNotifier<({int x, int y})?> selectedTile = ValueNotifier(null);

  /// Erhöht sich periodisch (siehe [_hudTickInterval]) — das Flutter-HUD
  /// hört darauf, um Inventar/Status regelmäßig neu anzuzeigen, ohne dass
  /// jede einzelne Änderung explizit gemeldet werden muss.
  final ValueNotifier<int> hudTick = ValueNotifier(0);

  /// Letzte Rückmeldung zu einer Spieleraktion (Erfolg oder Misserfolg),
  /// für das HUD gedacht — "der Spieler muss mit der Umwelt interagieren
  /// können" heißt auch: er muss sehen, was dabei passiert.
  final ValueNotifier<String?> feedbackMessage = ValueNotifier(null);

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    // Flame sucht Bilder standardmäßig unter "assets/images/" — unsere
    // Pixel-Art liegt unter "assets/pixel-art/" (siehe Manifest dort).
    Flame.images.prefix = 'assets/pixel-art/';

    // Startdorf aus dem Grundriss in vt_world (Konzept-Neustart
    // 28.11.2026) — vor allem anderen, damit Spieler und Bewohner auf den
    // fertigen Wegen stehen.
    vt_world.buildStartingVillage(simulationWorld);
    for (final building in vt_world.villageBuildings) {
      // Das Dorflager ist von Anfang an das Hauptlager.
      registerBuilding(building.type, building.x, building.y, vt_world.ZLevel.surface, central: true);
    }
    _revealVillage();

    final spawn = vt_world.villageSpots[vt_world.VillageSpot.playerSpawn]!;
    player = PlayerComponent(
      position: _pixelForWorldTile(spawn.x, spawn.y),
      onAction: _handleAction,
      canMoveTo: _canPlayerMoveTo,
    );

    spriteMap = TileSpriteMapComponent(
      gameWorld: simulationWorld,
      visibleTilesProvider: visibleTileRect,
      zProvider: () => currentZLevel.value,
      cropStageProvider: cropStageAt,
      shipAnchorProvider: () => parkedShipAnchor,
      labLevelProvider: () => research.labLevel,
      tileSize: tileSize,
    );

    // Schaltbares Debug-Overlay (F1) — dasselbe mitscrollende Fenster wie
    // spriteMap, standardmäßig aus (siehe DebugMapComponent-Doc).
    map = DebugMapComponent(
      gameWorld: simulationWorld,
      centerProvider: () => player.position,
      viewRadiusTiles: _viewRadius,
      zProvider: () => currentZLevel.value,
      tileSize: tileSize,
    );

    // Fog of War (Roadmap FOW-04) — liegt über der Karte, aber unter
    // Tile-Hervorhebung/Spieler/NPCs (siehe addAll unten), damit die
    // eigene Figur nie im Nebel verschwindet.
    fogOfWar = FogOfWarComponent(
      explorationTracker: explorationTracker,
      visibleTilesProvider: visibleTileRect,
      zProvider: () => currentZLevel.value,
      tileSize: tileSize,
    );

    // Visuelle Entsprechung zum HUD-Interaktionshinweis: hebt das Tile
    // hervor, auf das sich currentInteractionHint() gerade bezieht.
    tileHighlight = TileHighlightComponent(
      tileProvider: () => currentInteractionHint() == null
          ? null
          : _worldTileFor(player.position),
      tileSize: tileSize,
    );

    // Dünne Hover-Umrandung unter dem Mauszeiger (Roadmap UI-03) — bewusst
    // eine eigene Komponente statt denselben Effekt wie tileHighlight zu
    // teilen, damit Hover und tatsächliche Interaktion visuell klar
    // unterscheidbar bleiben.
    hoverHighlight = TileHighlightComponent(
      tileProvider: () => hoveredTile.value,
      tileSize: tileSize,
      color: const Color(0x99FFFFFF),
      strokeWidth: 2,
    );

    dayNightTint = DayNightTintComponent(
      timeOfDayProvider: () => dayNightCycle.timeOfDay,
      isUndergroundProvider: () => currentZLevel.value < vt_world.ZLevel.surface,
      visibleTilesProvider: visibleTileRect,
      tileSize: tileSize,
    );

    npcComponents = [for (final villager in vt_world.villagers) _spawnVillager(villager)];

    // Wichtig: Komponenten müssen in `world` (nicht direkt via `add()` auf
    // dem Game) liegen, damit sie von der Kamera transformiert werden.
    // Reihenfolge = Zeichenreihenfolge: spriteMap zuunterst, Debug-Overlay
    // und Fog of War direkt darüber, Figuren obenauf, die Tageszeit-Tönung
    // über allem (Fog darf die eigene Figur nie verdecken).
    await world.addAll([
      spriteMap,
      map,
      ...npcComponents,
      player,
      DroneLayerComponent(
        dronesProvider: () => [
          for (final drone in drones)
            if (drone.hub.z == currentZLevel.value) drone,
        ],
        tileSize: tileSize,
      ),
      RangeOverlayComponent(
        rectProvider: () => rangeHighlight,
        tilesProvider: () => cablePreview,
        tileSize: tileSize,
      ),
      fogOfWar,
      hoverHighlight,
      tileHighlight,
      dayNightTint,
      TutorialMarkerComponent(
        targetProvider: () => tutorialTargetPosition,
        visibleRectProvider: () => camera.visibleWorldRect,
      ),
    ]);

    _updateCamera();

    // Sofort einmal berechnen, statt bis zum ersten Visibility-Tick zu
    // warten — sonst wäre der allererste Frame komplett schwarz (Fog of
    // War, Roadmap FOW-04).
    _updateFieldOfView();
  }

  @override
  void update(double dt) {
    super.update(dt);

    _checkTileTransitions();

    dayNightCycle.update(dt);
    _checkDayRollover();
    _checkPassOut();
    _tickVillagers(dt);
    _tickProduction(dt);
    _tickDialog(dt);
    _tickTutorial();
    _closeDistantPanels();
    _updateCamera();

    _autosaveAccumulator += dt;
    if (_autosaveAccumulator >= autosaveInterval) {
      _autosaveAccumulator = 0;
      onAutosave?.call();
    }
    weather.update(dt);
    for (final npc in npcs) {
      npc.tick(dt, isDaytime: dayNightCycle.isDay);
    }
    if (_workCooldownRemaining > 0) {
      _workCooldownRemaining = (_workCooldownRemaining - dt).clamp(
        0,
        workshopCooldownSeconds,
      );
    }

    _hudTickAccumulator += dt;
    if (_hudTickAccumulator >= _hudTickInterval) {
      _hudTickAccumulator -= _hudTickInterval;
      hudTick.value++;
    }

    _visibilityTickAccumulator += dt;
    if (_visibilityTickAccumulator >= _visibilityTickInterval) {
      _visibilityTickAccumulator -= _visibilityTickInterval;
      _updateFieldOfView();
    }

    _powerTickAccumulator += dt;
    while (_powerTickAccumulator >= VoidTraderPower.tickSeconds) {
      _powerTickAccumulator -= VoidTraderPower.tickSeconds;
      _tickPower(VoidTraderPower.tickSeconds);
    }

    _tickDrones(dt);

    _pumpTickAccumulator += dt;
    if (_pumpTickAccumulator >= _pumpTickInterval) {
      _pumpTickAccumulator -= _pumpTickInterval;
      _tickPumps();
    }

    _forestGrowthTickAccumulator += dt;
    if (_forestGrowthTickAccumulator >= _forestGrowthTickInterval) {
      _forestGrowthTickAccumulator -= _forestGrowthTickInterval;
      _tickForestGrowth();
    }

    _fluidTickAccumulator += dt;
    if (_fluidTickAccumulator < _fluidTickInterval) return;
    _fluidTickAccumulator -= _fluidTickInterval;

    final playerTile = _worldTileFor(player.position);
    fluidBridge.step(
      originX: playerTile.x - _viewRadius,
      originY: playerTile.y - _viewRadius,
      width: _viewRadius * 2 + 1,
      height: _viewRadius * 2 + 1,
    );
  }

  /// Ein Schritt Waldregeneration/-ausbreitung im sichtbaren Fenster um den
  /// Spieler (Roadmap: "Wald sollte sich regenerieren und ausbreiten
  /// können") — periodisch statt jeden Frame, siehe
  /// [_forestGrowthTickInterval]. Nur auf der aktuellen z-Ebene: Wald gibt
  /// es nur auf der Oberfläche, ein Wachstumsschritt in einer Höhle wäre
  /// wirkungslos (kein Gras dort), aber unnötige Arbeit.
  void _tickForestGrowth() {
    if (currentZLevel.value != vt_world.ZLevel.surface) return;
    final playerTile = _worldTileFor(player.position);
    simulationWorld.stepForestGrowth(
      originX: playerTile.x - _viewRadius,
      originY: playerTile.y - _viewRadius,
      width: _viewRadius * 2 + 1,
      height: _viewRadius * 2 + 1,
      tick: _forestGrowthTick++,
    );
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    final worldPosition = camera.globalToLocal(event.canvasPosition);
    selectedTile.value = _worldTileFor(worldPosition);
    performActionAt(worldPosition);
  }

  @override
  void onPointerMove(PointerMoveEvent event) {
    super.onPointerMove(event);
    final worldPosition = camera.globalToLocal(event.canvasPosition);
    hoveredTile.value = _worldTileFor(worldPosition);
  }

  /// Führt die durch [activeTool] bestimmte Aktion an [worldPosition] aus
  /// (Roadmap UI-04: "Toolbelt-Auswahl bestimmt, was Klick/Leertaste tut").
  /// Ruft dieselben Aktionsmethoden wie die Tastatursteuerung auf — Maus/
  /// Touch und Tastatur lösen also garantiert dasselbe Verhalten aus.
  void performActionAt(Vector2 worldPosition) {
    switch (activeTool.value) {
      case ToolMode.inspect:
        interactAt(worldPosition);
      case ToolMode.dig:
        digAt(worldPosition);
      case ToolMode.build:
        final type = selectedBuildingType.value;
        if (type == null) {
          feedbackMessage.value = 'Zuerst ein Gebäude im Baumenü wählen.';
        } else if (type == BuildingType.cable) {
          layCableAt(worldPosition);
        } else {
          buildAt(worldPosition, type);
        }
      case ToolMode.craft:
        craftAt(worldPosition);
      case ToolMode.sell:
        sellAllAt(worldPosition);
      case ToolMode.cargo:
        loadCargoAt(worldPosition);
      case ToolMode.seal:
        sealAt(worldPosition);
      case ToolMode.unloadCargo:
        unloadCargoAt(worldPosition);
      case ToolMode.work:
        workAt(worldPosition);
      case ToolMode.buy:
        buyLocalSuppliesAt(worldPosition);
      case ToolMode.farm:
        tendFarmlandAt(worldPosition);
    }
  }

  /// Welches Tile der Inspector gerade zeigen soll: das zuletzt
  /// angeklickte, sonst das unter dem Spieler.
  ({int x, int y}) get inspectedTile =>
      selectedTile.value ?? _worldTileFor(player.position);

  /// Baut die Inspector-Information für ein beliebiges Welt-Tile (Roadmap
  /// UI-03) — unabhängig davon, ob der Spieler dort gerade steht. Zeigt bei
  /// [ToolMode.build] zusätzlich eine Bauvorschau für
  /// [selectedBuildingType], falls dort eines ausgewählt ist.
  TileInspectorInfo inspectTile(int worldX, int worldY) {
    final z = currentZLevel.value;
    final tile = simulationWorld.tileAt(worldX, worldY, z);
    final building = simulationWorld.buildingAt(worldX, worldY, z);

    final details = <String>[
      tile.isWalkable ? 'Begehbar' : 'Nicht begehbar',
      if (tile.waterLevel > 0)
        'Wasserstand: ${(tile.waterLevel.clamp(0.0, 1.0) * 100).round()}%',
    ];

    final actions = <InspectorActionInfo>[];
    final String title;

    if (building != null) {
      final definition = buildingDefinitionFor(building);
      title = definition.name;
      if (!const {
        BuildingType.wall,
        BuildingType.fence,
        BuildingType.ladder,
        BuildingType.well,
        BuildingType.pump,
      }.contains(building)) {
        actions.add(
          const InspectorActionInfo(label: 'Benutzen', keyHint: 'E / Klick', available: true),
        );
      }
      switch (building) {
        case BuildingType.workbench:
          final anchor = simulationWorld.buildingAnchorAt(worldX, worldY, z)!;
          final available = supplyAt(anchor, building).hasAll(basicComponentRecipe.input);
          actions.add(
            InspectorActionInfo(
              label: 'Craften: ${basicComponentRecipe.name}',
              keyHint: 'C',
              available: available,
              blockedReason: available ? null : 'Nicht genug Rohstoffe',
            ),
          );
        case BuildingType.market:
          final canSell = sellPrices.keys.any((r) => inventory.count(r) > 0);
          actions.add(
            InspectorActionInfo(
              label: 'Verkaufen',
              keyHint: 'V',
              available: canSell,
              blockedReason: canSell ? null : 'Nichts zu verkaufen',
            ),
          );
          final buyCost = localBuyBundle.entries.fold<int>(
            0,
            (sum, entry) => sum + entry.value * (localBuyPrices[entry.key] ?? 0),
          );
          final canBuy = inventory.has(Resource.credits, buyCost);
          actions.add(
            InspectorActionInfo(
              label: 'Vorräte kaufen ($buyCost Credits)',
              keyHint: 'B',
              available: canBuy,
              blockedReason: canBuy ? null : 'Nicht genug Credits',
            ),
          );
        case BuildingType.landingPad:
          final canLoad = Resource.values.any(
            (r) => _isTransportableCargo(r) && inventory.count(r) > 0,
          );
          actions.add(
            InspectorActionInfo(
              label: 'Fracht laden',
              keyHint: 'L',
              available: canLoad,
              blockedReason: canLoad ? null : 'Nichts zu verladen',
            ),
          );
          final canUnload = Resource.values.any(
            (r) => _isTransportableCargo(r) && ship.cargo.count(r) > 0,
          );
          actions.add(
            InspectorActionInfo(
              label: 'Fracht entladen',
              keyHint: 'U',
              available: canUnload,
              blockedReason: canUnload ? null : 'Nichts an Bord zu entladen',
            ),
          );
        case BuildingType.storage:
          final storage = storages[(x: worldX, y: worldY, z: z)];
          if (storage != null) {
            details.add(
              '${storage.central ? 'Hauptlager' : 'Lager'}: ${storage.items.bulkUnits}/$storageCapacity · '
              'Reichweite $storageRange',
            );
          }
        case BuildingType.droneHub:
          final anchor = simulationWorld.buildingAnchorAt(worldX, worldY, z)!;
          final own = dronesOf((x: anchor.x, y: anchor.y, z: z));
          details.add('Drohnen: ${own.length}/$droneHubCapacity · Reichweite $droneHubRange');
          details.add(isPowered(anchor, type: building) ? 'Strom: ja' : 'Strom: nein');
        case BuildingType.wall:
        case BuildingType.hut:
        case BuildingType.fence:
        case BuildingType.ladder:
        case BuildingType.house:
        case BuildingType.well:
        case BuildingType.noticeBoard:
        case BuildingType.terminal:
        case BuildingType.smelter:
        case BuildingType.refinery:
        case BuildingType.shipyard:
        case BuildingType.wreck:
        case BuildingType.charcoalKiln:
          break;
        case BuildingType.generator:
        case BuildingType.solarPanel:
        case BuildingType.windTurbine:
        case BuildingType.waterWheel:
        case BuildingType.battery:
        case BuildingType.elevator:
        case BuildingType.cable:
          details.add(networkSummary(simulationWorld.buildingAnchorAt(worldX, worldY, z)!, z: z));
        case BuildingType.pump:
          final hasTarget = _findFloodedTileNear((x: worldX, y: worldY), z) != null;
          details.add(
            hasTarget ? 'Pumpt aktiv Wasser ab.' : 'Kein Wasser in Reichweite.',
          );
        case BuildingType.workshop:
          final onCooldown = _workCooldownRemaining > 0;
          actions.add(
            InspectorActionInfo(
              label: 'Arbeiten: $workshopWagePerShift Credits',
              keyHint: 'T',
              available: !onCooldown,
              blockedReason: onCooldown
                  ? 'Noch ${_workCooldownRemaining.ceil()}s bis zur nächsten Schicht'
                  : null,
            ),
          );
      }
    } else {
      final villagerComponent = npcComponentAt(worldX, worldY);
      if (villagerComponent != null) {
        // Dorfbewohner inspizieren: Name, Beruf, Gruß und Zustand
        // (Konzept-Neustart 28.11.2026).
        final npc = villagerComponent.npc;
        final villager = villagerComponent.villager;
        title = villager == null
            ? npcTypeLabel(npc.type)
            : '${villager.name} · ${villager.role}';
        if (villager != null) details.add('„${villager.greeting}“');
        details.add('Aktivität: ${npcActivityLabel(npc.activity)}');
        details.add(
          'Hunger ${(npc.needs.hunger * 100).round()}% · '
          'Durst ${(npc.needs.thirst * 100).round()}% · '
          'Moral ${(npc.needs.morale * 100).round()}%',
        );
      } else {
        title = tileTypeLabel(tile.type);
        if (tile.type.isMinable) {
          actions.add(
            const InspectorActionInfo(
              label: 'Abbauen',
              keyHint: 'Leertaste',
              available: true,
            ),
          );
        }
        if (tile.type == vt_world.TileType.farmland) {
          final crop = crops[(x: worldX, y: worldY, z: z)];
          if (crop == null) {
            actions.add(
              const InspectorActionInfo(
                label: 'Pflanzen',
                keyHint: 'N',
                available: true,
              ),
            );
          } else if (crop.isReady) {
            actions.add(
              const InspectorActionInfo(label: 'Ernten', keyHint: 'N', available: true),
            );
          } else {
            final nights = crop.nightsToRipen - crop.nightsGrown;
            details.add('Wächst noch — reif in $nights ${nights == 1 ? 'Nacht' : 'Nächten'}.');
          }
        }
      }
    }

    if (building == null &&
        activeTool.value == ToolMode.build &&
        selectedBuildingType.value != null) {
      final type = selectedBuildingType.value!;
      final definition = buildingDefinitionFor(type);
      final canAfford = supplyAt((x: worldX, y: worldY), type).hasAll(definition.buildCost);
      final unlocked = research.isBuildingUnlocked(type);
      final available = tile.isWalkable && canAfford && unlocked;
      actions.add(
        InspectorActionInfo(
          label: 'Bauen: ${definition.name}',
          keyHint: 'Klick',
          available: available,
          blockedReason: !unlocked
              ? 'Erforschen: ${techFor(techUnlockingBuilding(type)!).name}'
              : !tile.isWalkable
              ? 'Nicht begehbar'
              : (canAfford ? null : 'Nicht genug Rohstoffe (Rucksack + Lager in Reichweite)'),
        ),
      );
    }

    return TileInspectorInfo(title: title, details: details, actions: actions);
  }

  /// Deutsches Label für einen Tile-Typ, fürs Inspector-Panel.
  static String tileTypeLabel(vt_world.TileType type) {
    switch (type) {
      case vt_world.TileType.grass:
        return 'Wiese';
      case vt_world.TileType.dirt:
        return 'Erde';
      case vt_world.TileType.stone:
        return 'Stein';
      case vt_world.TileType.water:
        return 'Wasser';
      case vt_world.TileType.forest:
        return 'Wald';
      case vt_world.TileType.farmland:
        return 'Ackerboden';
      case vt_world.TileType.path:
        return 'Weg';
      case vt_world.TileType.rockWall:
        return 'Felswand';
      case vt_world.TileType.empty:
        return 'Leerfläche';
      case vt_world.TileType.caveEntrance:
        return 'Höhleneingang';
      case vt_world.TileType.ore:
        return 'Erzader';
      case vt_world.TileType.coal:
        return 'Kohleflöz';
      case vt_world.TileType.slope:
        return 'Rampe';
    }
  }

  /// Liefert den [Npc], der gerade sichtbar auf dem Welt-Tile (worldX,
  /// worldY) steht, falls einer dort ist.
  Npc? npcAt(int worldX, int worldY) => npcComponentAt(worldX, worldY)?.npc;

  /// Wie [npcAt], aber mit der Komponente (Steckbrief, Weg, Sichtbarkeit).
  /// Schlafende Bewohner im Haus zählen nicht.
  NpcComponent? npcComponentAt(int worldX, int worldY) {
    for (final component in npcComponents) {
      if (component.hidden) continue;
      final tile = _worldTileFor(component.position);
      if (tile.x == worldX && tile.y == worldY) return component;
    }
    return null;
  }

  /// Deutsches Label für einen [NpcType], fürs Inspector-Panel.
  static String npcTypeLabel(NpcType type) {
    switch (type) {
      case NpcType.colonist:
        return 'Kolonist';
      case NpcType.farmer:
        return 'Farmer';
      case NpcType.miner:
        return 'Miner';
      case NpcType.mechanic:
        return 'Mechaniker';
      case NpcType.trader:
        return 'Händler';
      case NpcType.pilot:
        return 'Pilot';
    }
  }

  /// Deutsches Label für eine [NpcActivity], fürs Inspector-Panel.
  static String npcActivityLabel(NpcActivity activity) {
    switch (activity) {
      case NpcActivity.idle:
        return 'Leerlauf';
      case NpcActivity.working:
        return 'Arbeitet';
      case NpcActivity.eating:
        return 'Isst';
      case NpcActivity.drinking:
        return 'Trinkt';
      case NpcActivity.sleeping:
        return 'Schläft';
    }
  }

  /// Pixel-Position des Nachbar-Tiles, dem der Spieler gerade zugewandt ist
  /// (Roadmap-Bugfix: Abbauen per Leertaste). Abbaubare Tiles (Fels/Erz)
  /// blockieren per Definition die Bewegung ([TileMovement.blocksMovement]),
  /// der Spieler kann also nie selbst darauf stehen — Abbauen per Leertaste
  /// muss deshalb auf das Tile in Blickrichtung zielen statt auf
  /// [player.position] selbst, sonst schlägt es immer fehl, egal wie nah
  /// man an einer Erzader steht. Klick/Tap ist davon nicht betroffen, der
  /// zielt schon immer auf die angeklickte Position (siehe [onTapDown]).
  Vector2 _facedTilePosition() => player.position + player.facingDirection * tileSize;

  /// Menschenlesbarer Hinweis, was der Spieler an seiner aktuellen Position
  /// gerade tun kann (fürs HUD) — "der Spieler muss mit der Umwelt
  /// interagieren können" heißt auch: er muss sehen, *womit* gerade.
  /// `null`, wenn hier nichts Interaktives ist.
  String? currentInteractionHint() {
    final tile = _worldTileFor(player.position);
    final z = currentZLevel.value;
    final building = simulationWorld.buildingAt(tile.x, tile.y, z);

    if (building == BuildingType.workbench) return '[C] Craften';
    if (building == BuildingType.workshop) {
      return _workCooldownRemaining > 0
          ? 'Noch ${_workCooldownRemaining.ceil()}s bis zur nächsten Schicht'
          : '[T] Arbeiten';
    }
    if (building == BuildingType.market) return '[V] Verkaufen · [B] Vorräte kaufen';
    if (building == BuildingType.landingPad) {
      // Beide Frachtrichtungen sind hier möglich (Roadmap Phase 9 V8) —
      // zeigt bevorzugt "laden", solange am Boden noch etwas wartet, sonst
      // "entladen", falls das Schiff etwas mitbringt, das sonst nirgends
      // ankäme.
      final hasCargoToLoad = Resource.values.any(
        (r) => _isTransportableCargo(r) && inventory.count(r) > 0,
      );
      if (hasCargoToLoad) return '[L] Fracht laden';
      final hasCargoToUnload = Resource.values.any(
        (r) => _isTransportableCargo(r) && ship.cargo.count(r) > 0,
      );
      if (hasCargoToUnload) return '[U] Fracht entladen';
      return '[L] Fracht laden';
    }

    // Ab hier können mehrere Hinweise gleichzeitig zutreffen (z.B. Abbauen
    // UND Höhlenschacht, wenn der Spieler auf einem Höhleneingang steht und
    // dabei eine Erzader anschaut) — deshalb sammeln statt beim ersten
    // Treffer zurückzukehren, sonst würde ein Hinweis den anderen
    // verstecken.
    final playerTile = simulationWorld.tileAt(tile.x, tile.y, z);
    final hints = <String>[];

    // Abbaubare Tiles prüfen wir am Nachbar-Tile in Blickrichtung, nicht am
    // eigenen Standort (siehe [_facedTilePosition]) — der Spieler kann auf
    // einer Erzader/Felswand nie selbst stehen.
    final facedTile = _worldTileFor(_facedTilePosition());
    if (simulationWorld.tileAt(facedTile.x, facedTile.y, z).type.isMinable) {
      hints.add('[Leertaste] Abbauen');
    }
    if (playerTile.waterLevel > 0) hints.add('[R] Abdichten');

    if (playerTile.type == vt_world.TileType.farmland) {
      final crop = crops[(x: tile.x, y: tile.y, z: z)];
      if (crop == null) {
        hints.add('[N] Pflanzen');
      } else if (crop.isReady) {
        hints.add('[N] Ernten');
      }
    }

    if (playerTile.type == vt_world.TileType.caveEntrance) {
      final shaftIndex = _caveShaftLevels.indexOf(z);
      if (shaftIndex != -1 && shaftIndex < _caveShaftLevels.length - 1) {
        hints.add('[F] Hinabsteigen');
      }
      if (shaftIndex > 0) hints.add('[G] Hinaufsteigen');
    }

    return hints.isEmpty ? null : hints.join(' · ');
  }

  /// Deckt das Startdorf von Anfang an auf — der Spieler kennt den Ort, an
  /// dem er gestrandet ist (Konzept-Neustart 28.11.2026: keine schwarze
  /// Leere um die Startinsel).
  void _revealVillage() {
    final radius = vt_world.World.spawnSafeRadius + 1;
    const field = vt_world.villageOreFieldOrigin;
    final fieldHeight = vt_world.villageOreField.length;
    final fieldWidth = vt_world.villageOreField.first.length;
    explorationTracker.reveal([
      for (var y = -radius; y <= radius; y++)
        for (var x = -radius; x <= radius; x++) (x: x, y: y),
      // Das Erzfeld gleich hinter dem Steinbruch kennt man vom Dorf aus.
      for (var y = field.y - 1; y <= field.y + fieldHeight; y++)
        for (var x = field.x - 1; x <= field.x + fieldWidth; x++) (x: x, y: y),
    ]);
  }

  /// Erzeugt einen Dorfbewohner samt [NpcComponent] an seinem Zuhause und
  /// registriert ihn in [npcs].
  NpcComponent _spawnVillager(vt_world.Villager villager) {
    final npc = Npc(id: villager.id, type: _npcTypeFor(villager));
    npcs.add(npc);
    final start = vt_world.villageSpots[scheduledVillagerSpot(villager)]!;
    return NpcComponent(
      npc: npc,
      villager: villager,
      position: _pixelForWorldTile(start.x, start.y),
    );
  }

  /// Wo [villager] jetzt hin will (Tagesablauf aus vt_world).
  vt_world.VillageSpot scheduledVillagerSpot(vt_world.Villager villager) =>
      vt_world.scheduledSpot(villager, dayNightCycle.timeOfDay);

  /// Laufgeschwindigkeit der Bewohner in Pixeln pro Sekunde.
  static const double _villagerSpeed = 56;

  /// Bewegt jeden Bewohner entlang seines Weges zum Ort, den sein
  /// Tagesablauf gerade vorsieht. Ein neuer Weg wird nur berechnet, wenn
  /// sich das Ziel ändert oder der alte Weg blockiert ist.
  void _tickVillagers(double dt) {
    final asleep = vt_world.isVillagerAsleep(dayNightCycle.timeOfDay);
    for (final component in npcComponents) {
      final villager = component.villager;
      if (villager == null) continue;
      final spot = scheduledVillagerSpot(villager);
      final target = vt_world.villageSpots[spot]!;
      final here = _worldTileFor(component.position);

      if (component.pathTarget != spot) {
        component.pathTarget = spot;
        component.path = vt_world.findPath(
              simulationWorld,
              here,
              target,
              vt_world.ZLevel.surface,
            ) ??
            [];
      }

      final atHome = here == target && spot == villager.home;
      component.hidden = asleep && atHome;

      if (component.path.isEmpty) {
        component.moving = false;
        continue;
      }
      final next = component.path.first;
      if (!simulationWorld.canEnter(next.x, next.y, vt_world.ZLevel.surface)) {
        // Weg inzwischen verbaut (z. B. vom Spieler) — beim nächsten Tick neu.
        component.pathTarget = null;
        component.moving = false;
        continue;
      }
      final goal = _pixelForWorldTile(next.x, next.y);
      final delta = goal - component.position;
      final step = _villagerSpeed * dt;
      component.moving = true;
      if (delta.x.abs() > 0.5) component.facingLeft = delta.x < 0;
      if (delta.length <= step) {
        component.position = goal;
        component.path.removeAt(0);
      } else {
        component.position += delta.normalized() * step;
      }
    }
  }

  /// Ganzzahliger Zoom, damit jedes 16-px-Pixel gleich groß erscheint:
  /// etwa 22 Kacheln in der Breite, mindestens doppelte Pixelgröße.
  static double zoomForWidth(double width) {
    final pixelScale = (width / (22 * 16)).floor().clamp(2, 6);
    return pixelScale * 16 / tileSize;
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    camera.viewfinder.zoom = zoomForWidth(size.x);
  }

  /// Kamera mittig auf den Spieler, auf ganze Bildschirmpixel gerundet —
  /// verhindert flimmernde Fugen zwischen Kacheln.
  void _updateCamera() {
    final zoom = camera.viewfinder.zoom;
    camera.viewfinder.position = Vector2(
      (player.position.x * zoom).roundToDouble() / zoom,
      (player.position.y * zoom).roundToDouble() / zoom,
    );
  }

  /// Sichtbarer Ausschnitt in Welt-Kacheln (mit einer Kachel Rand) — aus
  /// dem Kamerarechteck; ohne gültige Bildschirmgröße (Tests) ein Fenster
  /// von [_viewRadius] um den Spieler.
  ({int minX, int minY, int maxX, int maxY}) visibleTileRect() {
    final rect = camera.visibleWorldRect;
    if (rect.width <= 0 || rect.height <= 0 || !rect.isFinite) {
      final center = _worldTileFor(player.position);
      return (
        minX: center.x - _viewRadius,
        minY: center.y - _viewRadius,
        maxX: center.x + _viewRadius,
        maxY: center.y + _viewRadius,
      );
    }
    return (
      minX: (rect.left / tileSize).floor() - 1,
      minY: (rect.top / tileSize).floor() - 1,
      maxX: (rect.right / tileSize).floor() + 1,
      maxY: (rect.bottom / tileSize).floor() + 1,
    );
  }

  /// Wachstumsstufe (0–3) einer Pflanze für den Renderer, oder `null`.
  int? cropStageAt(int x, int y, int z) {
    final crop = crops[(x: x, y: y, z: z)];
    if (crop == null) return null;
    if (crop.isReady) return 3;
    if (crop.growthProgress >= 0.5) return 2;
    return crop.nightsGrown > 0 ? 1 : 0;
  }

  /// Pixel-Position der Mitte des Welt-Tiles (worldX, worldY) im
  /// (kameraweiten) Weltkoordinatensystem — jedes Tile liegt fest auf
  /// `worldX * tileSize`, unabhängig davon, welches Kartenfenster gerade
  /// sichtbar ist.
  Vector2 _pixelForWorldTile(int worldX, int worldY) {
    return Vector2((worldX + 0.5) * tileSize, (worldY + 0.5) * tileSize);
  }

  /// Kehrt [_pixelForWorldTile] um: zu welchem Welt-Tile gehört eine
  /// Pixel-Position im Weltkoordinatensystem.
  ({int x, int y}) _worldTileFor(Vector2 position) {
    return (
      x: (position.x / tileSize).floor(),
      y: (position.y / tileSize).floor(),
    );
  }

  /// Sucht das nächste geflutete Tile im Umkreis [pumpRange] um [tile] auf
  /// Ebene [z] (Feedback 28.11.2026: Pumpen haben eine Reichweite), Ring für
  /// Ring von innen nach außen. `null`, wenn dort alles trocken ist.
  ({int x, int y})? _findFloodedTileNear(({int x, int y}) tile, int z) {
    for (var ring = 0; ring <= pumpRange; ring++) {
      for (var dy = -ring; dy <= ring; dy++) {
        for (var dx = -ring; dx <= ring; dx++) {
          if (math.max(dx.abs(), dy.abs()) != ring) continue;
          if (simulationWorld.tileAt(tile.x + dx, tile.y + dy, z).waterLevel > 0) {
            return (x: tile.x + dx, y: tile.y + dy);
          }
        }
      }
    }
    return null;
  }

  /// Prüft beim TILE-WECHSEL (nicht jeden Frame, sonst würde ein auf der
  /// Stelle stehender Spieler jeden Frame hin- und herspringen) beide
  /// automatischen z-Ebenen-Übergänge: Rampen (Oberfläche↔Hügel, Roadmap
  /// MOV-03) und Leitern (Hügel↔Berge, Roadmap: Klettermechanik). Eine
  /// gemeinsame Methode statt zwei unabhängiger, weil beide denselben
  /// "neues Tile betreten"-Zustand ([_lastPlayerTile]) brauchen — getrennte
  /// Tracker würden sich gegenseitig den Wechsel wegschnappen, je nachdem
  /// welche zuerst aufgerufen wird.
  void _checkTileTransitions() {
    final tile = _worldTileFor(player.position);
    final last = _lastPlayerTile;
    final enteredNewTile = last == null || last.x != tile.x || last.y != tile.y;
    _lastPlayerTile = tile;
    if (!enteredNewTile) return;

    _checkSlopeTransition(tile);
    _checkLadderTransition(tile);
  }

  void _checkSlopeTransition(({int x, int y}) tile) {
    final type = simulationWorld
        .tileAt(tile.x, tile.y, currentZLevel.value)
        .type;
    if (type != vt_world.TileType.slope) return;

    final wasOnSurface = currentZLevel.value == vt_world.ZLevel.surface;
    currentZLevel.value = wasOnSurface
        ? vt_world.ZLevel.hills
        : vt_world.ZLevel.surface;
    feedbackMessage.value = wasOnSurface
        ? 'Rampe erklommen — jetzt auf den Hügeln.'
        : 'Rampe hinabgestiegen — zurück auf der Oberfläche.';
  }

  /// Wechselt zwischen [vt_world.ZLevel.hills] und [vt_world.ZLevel.
  /// mountains], sobald der Spieler ein Tile mit einer platzierten
  /// [BuildingType.ladder] betritt (Roadmap: "Leitern, um auf Berge zu
  /// klettern"). Die Leiter existiert als Gebäude nur auf der Hügel-Ebene
  /// (siehe [buildAt]), deshalb wird hier unabhängig von der aktuellen
  /// z-Ebene immer explizit dort nachgeschaut — anders als bei der Rampe
  /// (ein Tile-*Typ*, der auf beiden Ebenen existiert) gibt es keinen
  /// entsprechenden Gebäude-Eintrag auf der Berge-Ebene, den man
  /// stattdessen prüfen könnte.
  void _checkLadderTransition(({int x, int y}) tile) {
    if (currentZLevel.value != vt_world.ZLevel.hills &&
        currentZLevel.value != vt_world.ZLevel.mountains) {
      return;
    }
    final hasLadder =
        simulationWorld.buildingAt(tile.x, tile.y, vt_world.ZLevel.hills) ==
        BuildingType.ladder;
    if (!hasLadder) return;

    final wasOnHills = currentZLevel.value == vt_world.ZLevel.hills;
    currentZLevel.value = wasOnHills ? vt_world.ZLevel.mountains : vt_world.ZLevel.hills;
    feedbackMessage.value = wasOnHills
        ? 'Leiter erklommen — jetzt in den Bergen.'
        : 'Leiter hinabgestiegen — zurück auf den Hügeln.';
  }

  /// Ebenen, die vt_world an einem Oberflächen-Höhleneingang als
  /// durchgehenden Schacht anlegt (siehe World._isCaveEntranceAt), oben
  /// nach unten sortiert. Bewusst als eigene Liste statt [vt_world.
  /// ZLevel.all]: Berge/Hügel laufen weiterhin über die separate
  /// Rampen-Mechanik ([_checkSlopeTransition]), nicht über Höhleneingänge.
  static const List<int> _caveShaftLevels = [
    vt_world.ZLevel.surface,
    vt_world.ZLevel.cellar,
    vt_world.ZLevel.caves,
    vt_world.ZLevel.deepCaves,
  ];

  /// Steigt einen Höhleneingang eine Ebene tiefer hinab (Taste F) — vom
  /// Höhleneingang auf der Oberfläche bis hinunter zu [vt_world.
  /// ZLevel.deepCaves]. Anders als die automatische Rampen-Mechanik
  /// ([_checkSlopeTransition]) bewusst eine explizite Aktion mit eigener
  /// Taste: bei mehr als zwei verketteten Ebenen ist "hoch" vs. "runter"
  /// keine reine Umkehrung mehr, die sich beim bloßen Betreten des Tiles
  /// automatisch ergibt.
  bool descendCaveShaft() => _moveAlongCaveShaft(down: true);

  /// Kehrt [descendCaveShaft] um (Taste G) — steigt eine Ebene höher.
  bool ascendCaveShaft() => _moveAlongCaveShaft(down: false);

  bool _moveAlongCaveShaft({required bool down}) {
    final currentIndex = _caveShaftLevels.indexOf(currentZLevel.value);
    if (currentIndex == -1) {
      feedbackMessage.value = 'Hier gibt es keinen Höhlenschacht.';
      return false;
    }

    final tile = _worldTileFor(player.position);
    final hereType = simulationWorld
        .tileAt(tile.x, tile.y, currentZLevel.value)
        .type;
    if (hereType != vt_world.TileType.caveEntrance) {
      feedbackMessage.value = 'Hier ist kein Höhleneingang.';
      return false;
    }

    final targetIndex = down ? currentIndex + 1 : currentIndex - 1;
    if (targetIndex < 0 || targetIndex >= _caveShaftLevels.length) {
      feedbackMessage.value = down
          ? 'Hier geht es nicht tiefer.'
          : 'Du bist bereits an der Oberfläche.';
      return false;
    }

    final targetZ = _caveShaftLevels[targetIndex];
    final targetType = simulationWorld.tileAt(tile.x, tile.y, targetZ).type;
    if (targetType != vt_world.TileType.caveEntrance) {
      // Sollte durch die World-Generation (siehe World._isCaveEntranceAt)
      // nie vorkommen — Sicherheitsnetz statt stillem Fehlverhalten, falls
      // doch mal ein Schacht nicht durchgängig ist.
      feedbackMessage.value = 'Der Schacht ist hier unterbrochen.';
      return false;
    }

    currentZLevel.value = targetZ;
    if (down) recordStat(StatId.cavesEntered);
    feedbackMessage.value = down
        ? 'Du steigst hinab — jetzt in ${VoidTraderGame.zLevelLabel(targetZ)}.'
        : 'Du steigst hinauf — jetzt in ${VoidTraderGame.zLevelLabel(targetZ)}.';
    return true;
  }

  /// Berechnet das aktuelle Sichtfeld neu und aktualisiert
  /// [explorationTracker] (Roadmap FOW-02/FOW-03) — periodisch statt jeden
  /// Frame, siehe [_visibilityTickInterval]. Nutzt [PlayerComponent.
  /// facingDirection] als Blickrichtung und die aktuelle z-Ebene
  /// (Roadmap MOV-03), damit Sichtfeld und Kollision immer zur selben
  /// Ebene gehören.
  void _updateFieldOfView() {
    final tile = _worldTileFor(player.position);
    final visible = vt_world.computeFieldOfView(
      world: simulationWorld,
      originX: tile.x,
      originY: tile.y,
      z: currentZLevel.value,
      facingX: player.facingDirection.x,
      facingY: player.facingDirection.y,
      viewRadius: sightRadius,
      nearRadius: nearSightRadius,
    );
    explorationTracker.update(visible, z: currentZLevel.value);
  }

  /// Sichtweite in Kacheln: tagsüber an der Oberfläche weit, nachts
  /// kürzer, unter Tage eng (Konzept-Neustart 28.11.2026: kein schwarzer
  /// Rautenausschnitt mehr bei Tag).
  int get sightRadius {
    if (currentZLevel.value < vt_world.ZLevel.surface) {
      return research.hasEffect(TechEffect.caveExpertise) ? 9 : 6;
    }
    return dayNightCycle.isDay ? 15 : 9;
  }

  /// Rundum-Sicht (unabhängig von der Blickrichtung) in Kacheln.
  int get nearSightRadius {
    if (currentZLevel.value < vt_world.ZLevel.surface) return 2;
    return dayNightCycle.isDay ? 9 : 5;
  }

  /// Simuliert einen Schritt für jede platzierte Pumpe (Roadmap MVP-
  /// Definition Punkt 5) — periodisch statt jeden Frame, siehe
  /// [_pumpTickInterval]. Sucht jeden Tick frisch ein geflutetes Tile im
  /// Umkreis [pumpRange] und pumpt dort [_pumpDrainPerTick] ab; ohne
  /// Wasser in Reichweite bleibt die Pumpe einfach untätig — Wasser kann
  /// jederzeit zurückfließen (Roadmap Phase 3: Fluid-Simulation).
  void _tickPumps() {
    for (final position in pumps) {
      final flooded = _findFloodedTileNear((x: position.x, y: position.y), position.z);
      if (flooded == null) continue;
      simulationWorld.drainWaterAt(
        flooded.x,
        flooded.y,
        position.z,
        _pumpDrainPerTick,
      );
    }
  }

  /// Prüft für [PlayerComponent], ob eine Zielposition betreten werden darf
  /// (Roadmap MOV-02) — löst nur die Welt-Tile-Koordinate auf und fragt
  /// [vt_world.World.movementBlockReasonAt]; die eigentliche Regel
  /// (welches Tile/Gebäude blockiert und warum) lebt komplett in
  /// vt_world (MOV-01). Setzt bei Blockade [feedbackMessage], damit der
  /// Spieler sieht, warum er nicht weiterkommt, statt still stehen zu
  /// bleiben ("Der Spieler muss mit der Umwelt interagieren können").
  bool _canPlayerMoveTo(Vector2 targetPosition) {
    final tile = _worldTileFor(targetPosition);
    final reason = simulationWorld.movementBlockReasonAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (reason != null) {
      feedbackMessage.value = reason;
      return false;
    }
    return true;
  }

  /// Ordnet Tastendrücke den Interaktionen zu. Lebt bewusst im Spiel statt
  /// in [PlayerComponent], damit die Steuerung unabhängig von den
  /// konkreten Interaktionen testbar bleibt.
  ///
  /// Die Zifferntasten bauen NICHT mehr sofort (das tat vor Roadmap UI-04/05
  /// nur diese eine versteckte Tastenkombination) — sie wählen wie ein Klick
  /// auf [ToolbeltPanel]/Baumenü nur noch Werkzeug + Gebäudetyp aus. Die
  /// eigentliche Platzierung passiert einheitlich über [performActionAt]
  /// (Klick/Tap), inklusive Bauvorschau im Inspector. So lösen Tastatur und
  /// UI-Buttons dieselbe Aktion aus, statt zwei parallele, unterschiedlich
  /// funktionierende Bauwege zu pflegen.
  void _handleAction(LogicalKeyboardKey key, Vector2 position) {
    if (key == LogicalKeyboardKey.keyE) {
      // E: erst Bewohner/Gebäude in der Nähe benutzen, sonst wie die
      // Leertaste abbauen (Konzept-Neustart 28.11.2026).
      if (!interactNearby()) {
        final faced = _worldTileFor(_facedTilePosition());
        if (simulationWorld.tileAt(faced.x, faced.y, currentZLevel.value).type.isMinable) {
          digAt(_facedTilePosition());
        } else {
          feedbackMessage.value = 'Nichts in Reichweite — stell dich vor ein Gebäude oder einen Bewohner.';
        }
      }
    } else if (key == LogicalKeyboardKey.space) {
      // Bewusst NICHT `position` (== Spielerstandort): abbaubare Tiles
      // blockieren die Bewegung, der Spieler kann dort also nie selbst
      // stehen. Siehe [_facedTilePosition].
      digAt(_facedTilePosition());
    } else if (key == LogicalKeyboardKey.keyQ) {
      eat();
    } else if (key == LogicalKeyboardKey.keyK) {
      toggleTechTree();
    } else if (key == LogicalKeyboardKey.keyH) {
      toggleTutorial();
    } else if (key == LogicalKeyboardKey.keyZ) {
      sleep();
    } else if (key == LogicalKeyboardKey.escape) {
      openBuilding.value = null;
      showTechTree.value = false;
      dialog.value = null;
      if (activeTool.value == ToolMode.build) closeBuildMenu();
    } else if (key == LogicalKeyboardKey.digit1) {
      _selectBuildTool(BuildingType.wall);
    } else if (key == LogicalKeyboardKey.digit2) {
      _selectBuildTool(BuildingType.workbench);
    } else if (key == LogicalKeyboardKey.digit3) {
      _selectBuildTool(BuildingType.market);
    } else if (key == LogicalKeyboardKey.digit4) {
      _selectBuildTool(BuildingType.landingPad);
    } else if (key == LogicalKeyboardKey.digit5) {
      _selectBuildTool(BuildingType.storage);
    } else if (key == LogicalKeyboardKey.keyC) {
      craftAt(position);
    } else if (key == LogicalKeyboardKey.keyV) {
      sellAllAt(position);
    } else if (key == LogicalKeyboardKey.keyL) {
      loadCargoAt(position);
    } else if (key == LogicalKeyboardKey.keyU) {
      unloadCargoAt(position);
    } else if (key == LogicalKeyboardKey.keyR) {
      sealAt(position);
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleSystemMap();
    } else if (key == LogicalKeyboardKey.keyF) {
      descendCaveShaft();
    } else if (key == LogicalKeyboardKey.keyG) {
      ascendCaveShaft();
    } else if (key == LogicalKeyboardKey.keyT) {
      workAt(position);
    } else if (key == LogicalKeyboardKey.keyB) {
      buyLocalSuppliesAt(position);
    } else if (key == LogicalKeyboardKey.keyN) {
      // Auf dem eigenen Tile pflanzen/ernten, sonst das Tile davor
      // umgraben/bestellen.
      final here = _worldTileFor(position);
      final onField =
          simulationWorld.tileAt(here.x, here.y, currentZLevel.value).type == vt_world.TileType.farmland;
      tendFarmlandAt(onField ? position : _facedTilePosition());
    } else if (key == LogicalKeyboardKey.f1) {
      map.enabled = !map.enabled;
    } else if (key == LogicalKeyboardKey.f2) {
      // Entwicklertaste: drei Stunden vorspulen (Tag/Nacht prüfen).
      dayNightCycle.update(dayNightCycle.dayLengthSeconds / 8);
      _checkDayRollover();
    } else if (key == LogicalKeyboardKey.f3) {
      enableDeveloperMode();
    }
  }

  /// Übernimmt einen geladenen Auftragsstand (Spielstand).
  void restoreQuests(QuestLog log) => quests = log;

  /// Stellt Tag und Uhrzeit eines Spielstands ein ([clock] = Tag +
  /// Tageszeit). Pflanzen wachsen dabei nicht nach, Bewohner gehen direkt
  /// an ihren Platz laut Tagesablauf.
  void restoreClock(double clock) {
    final now = dayNightCycle.dayNumber + dayNightCycle.timeOfDay;
    if (clock > now) dayNightCycle.update((clock - now) * dayNightCycle.dayLengthSeconds);
    _lastDayNumber = dayNightCycle.dayNumber;
    for (final component in npcComponents) {
      final villager = component.villager;
      if (villager == null) continue;
      final spot = vt_world.villageSpots[scheduledVillagerSpot(villager)]!;
      component.position = _pixelForWorldTile(spot.x, spot.y);
      component.path = [];
      component.pathTarget = null;
    }
    _updateFieldOfView();
  }

  /// Entwicklermodus (Taste F3): alle Techs erforscht und von allem genug
  /// Material, um späte Spielinhalte schnell auszuprobieren.
  void enableDeveloperMode() {
    research.unlockAll();
    for (final resource in Resource.values) {
      inventory.add(resource, resource == Resource.credits ? 500 : 50);
    }
    stamina.refill();
    feedbackMessage.value = 'Entwicklermodus: alle Techs erforscht, Material aufgefüllt.';
  }

  /// Schließt das Baumenü: zurück zur Hand, keine Bauauswahl mehr.
  void closeBuildMenu() {
    cableStart = null;
    activeTool.value = ToolMode.inspect;
    selectedBuildingType.value = null;
  }

  /// Setzt Werkzeug auf Bauen + wählt [type] — dieselbe Wirkung wie ein Tap
  /// auf den passenden Eintrag im Baumenü (Roadmap UI-05).
  void _selectBuildTool(BuildingType type) {
    activeTool.value = ToolMode.build;
    selectedBuildingType.value = type;
  }

  /// Öffnet/schließt die Systemkarte (Taste M) — Öffnen setzt voraus, dass
  /// mindestens ein Landepad gebaut wurde (Roadmap Phase 9, V7:
  /// "Systemkarte erfordert gebautes Landepad"). Verknüpft den
  /// Weltraum-Layer erstmals mit einer echten Voraussetzung auf der
  /// Planetenoberfläche, statt jederzeit als bloßer Menübutton verfügbar
  /// zu sein — "Fracht in den Orbit wird eine eigene Tech-/
  /// Infrastrukturprogression" (Roadmap Phase 7, Ergebnis). Schließen
  /// bleibt immer erlaubt, unabhängig vom Landepad-Status.
  void _toggleSystemMap() {
    if (showSystemMap.value) {
      showSystemMap.value = false;
      return;
    }
    if (!launched) {
      feedbackMessage.value =
          'Ins All kommst du erst mit eigenem Schiff — Ziel von Akt 3.';
      return;
    }
    showSystemMap.value = true;
  }

  /// Versucht, das Tile unter [worldPosition] (Pixel-Koordinaten im
  /// `world`-Raum der Kamera) abzubauen. Die eigentliche Abbau-Regel lebt
  /// bewusst in vt_world (Dart-Core), hier wird nur Pixel- auf
  /// Welt-Tile-Koordinaten umgerechnet, das Ergebnis gezählt und passende
  /// Rohstoffe ins Inventar gelegt.
  bool digAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final z = currentZLevel.value;
    final type = simulationWorld.tileAt(tile.x, tile.y, z).type;
    if (!type.isMinable) {
      feedbackMessage.value = 'Hier gibt es nichts abzubauen.';
      return false;
    }
    if (!_canCarry(1)) return false;
    // Ausdauer (Konzept-Neustart 28.11.2026): Fällen und Abbauen kosten
    // Kraft, gehärtete Werkzeuge halbieren das.
    if (!spendStamina(
      miningCostFor(type),
      type == vt_world.TileType.forest ? 'Fällen' : 'Abbauen',
    )) {
      return false;
    }
    final mined = simulationWorld.mineTileAt(tile.x, tile.y, z)!;

    minedResourceCount++;
    final resource = _resourceForMinedTile(mined);
    final sample = _rollSample(sampleChanceFor(mined, z));
    if (resource != null) {
      inventory.add(resource, 1);
      feedbackMessage.value = '+1 ${resourceLabel(resource)}${sample ? ' · +1 Probe' : ''}';
    }
    if (resource != null) _recordGathered(resource);
    return true;
  }

  /// Dichtet das Tile unter [worldPosition] sofort ab (Roadmap MVP-
  /// Definition: "Spieler kann mit Graben/Pumpe/Abdichten reagieren") —
  /// pumpt das gesamte dort stehende Wasser in einem Schritt ab. Die
  /// eigentliche Regel lebt in vt_world ([World.drainWaterAt]), hier wird
  /// nur die Pixel- auf Welt-Tile-Koordinate umgerechnet und Feedback
  /// gesetzt.
  bool sealAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final drained = simulationWorld.drainWaterAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (drained == null) {
      feedbackMessage.value = 'Hier steht kein Wasser.';
      return false;
    }
    feedbackMessage.value = 'Abgedichtet.';
    return true;
  }

  /// Sekunden Spielzeit pro Einheit Entfernung im System (Roadmap Phase
  /// 9, V6: "Reisedauer/-kosten statt Instant-Reise") — die Reise selbst
  /// braucht weiterhin keine Echtzeit-Wartezeit, kostet aber Spielzeit
  /// (der Tag/Nacht-Zyklus rückt sofort um die Reisedauer vor). Macht
  /// die Standortwahl zusätzlich zum Preisniveau (siehe [CelestialBody.
  /// priceMultiplier]) zu einer echten Abwägung: der besser zahlende,
  /// aber weiter entfernte Außenposten kostet auch mehr Zeit.
  static const double _travelSecondsPerDistanceUnit = 1.0;

  /// Treibstoff-Verbrauch pro Entfernungseinheit im System (Roadmap Phase
  /// 9, V9: "Treibstoffverbrauch") — macht Reisen zusätzlich zu den
  /// Zeitkosten (siehe [_travelSecondsPerDistanceUnit]) auch zu einer
  /// Ressourcen-Entscheidung: ohne genug [Resource.fuel] im Schiffs-
  /// frachtraum scheitert [travelTo] vollständig (kein Teilverbrauch, keine
  /// Zeitkosten), statt das Schiff mit leerem Tank stranden zu lassen.
  /// Kosten werden aufgerundet (`ceil()`), damit jede tatsächliche Distanz
  /// mindestens 1 Treibstoffeinheit kostet und keine "kostenlosen"
  /// Bruchteil-Reisen durch Abrunden entstehen.
  static const double _fuelPerDistanceUnit = 0.1;

  /// Bewegt das Schiff zu einem anderen Himmelskörper im aktuellen System
  /// (Roadmap Phase 9, V2: "Schiffsstandort + Reise zwischen
  /// Systemkörpern", V6: "Reisedauer/-kosten", V9: "Treibstoffverbrauch")
  /// — ausgelöst durch einen Tap auf einen Körper in der Systemkarte.
  /// Weiterhin ohne echte Fluganimation und ohne Auswirkung außerhalb der
  /// Karte selbst (kein Andocken, keine neue Umgebung) — nur Standort-
  /// Buchhaltung plus Zeit-/Treibstoffkosten, nicht die volle Flugmechanik.
  /// Gibt `true` bei Erfolg zurück, `false` wenn [bodyId] nicht im
  /// aktuellen System existiert, das Schiff dort bereits steht, oder nicht
  /// genug Treibstoff für die Strecke im Schiffsfrachtraum liegt.
  bool travelTo(String bodyId) {
    if (bodyId == shipLocationBodyId.value) return false;

    CelestialBody? target;
    CelestialBody? origin;
    for (final body in currentSystem.bodies) {
      if (body.id == bodyId) target = body;
      if (body.id == shipLocationBodyId.value) origin = body;
    }
    if (target == null) return false;

    var distance = 0.0;
    if (origin != null) {
      final dx = target.x - origin.x;
      final dy = target.y - origin.y;
      distance = math.sqrt(dx * dx + dy * dy);
    }

    final fuelCost = (distance * _fuelPerDistanceUnit).ceil();
    if (fuelCost > 0 && !ship.cargo.has(Resource.fuel, fuelCost)) {
      feedbackMessage.value =
          'Nicht genug Treibstoff für die Reise zu ${target.name} '
          '($fuelCost benötigt, ${ship.cargo.count(Resource.fuel)} an Bord).';
      return false;
    }

    if (origin != null) {
      dayNightCycle.update(distance * _travelSecondsPerDistanceUnit);
    }
    if (fuelCost > 0) {
      ship.cargo.remove(Resource.fuel, fuelCost);
    }

    shipLocationBodyId.value = bodyId;
    feedbackMessage.value = 'Schiff unterwegs zu ${target.name}.';
    return true;
  }

  /// Der Körper, an dem das Schiff gerade "angedockt" steht, sofern es
  /// eine Handelsstation ist — gemeinsame Grundlage für
  /// [sellDockedShipCargo] und [buyStationSupplies], damit beide Richtungen
  /// (verkaufen/kaufen) exakt dieselbe Docking-Regel und denselben
  /// [CelestialBody.priceMultiplier] verwenden statt zweier Kopien derselben
  /// Suche.
  CelestialBody? get _dockedStation {
    for (final body in currentSystem.bodies) {
      if (body.id == shipLocationBodyId.value) {
        return body.type == CelestialBodyType.station ? body : null;
      }
    }
    return null;
  }

  /// Verkauft die gesamte Schiffsfracht für Credits, sofern das Schiff
  /// gerade an einem Körper vom Typ [CelestialBodyType.station]
  /// "angedockt" ist (Roadmap Phase 9, V3: "Andocken an Station verkauft
  /// Schiffsfracht", V4: "Eigene Stationspreise", V5: "Zweite Station
  /// mit eigenem Preisniveau") — der erste spielmechanische Effekt des
  /// Schiffsstandorts über die reine Kartenanzeige hinaus. Credits gehen
  /// an den Spieler, nicht an den Frachtraum (dieselbe Regel wie beim
  /// Beladen in [loadCargoAt]: Credits sind keine physische Fracht).
  /// Nutzt [stationSellPrices] als Basis, skaliert mit dem
  /// [CelestialBody.priceMultiplier] der jeweiligen Station — macht
  /// "wohin verkaufe ich" zu einer echten Entscheidung statt überall
  /// gleich viel Wert zu sein. Gibt die erzielten Credits zurück (0,
  /// wenn nicht an einer Station angedockt oder nichts verkäuflich war).
  int sellDockedShipCargo() {
    final current = _dockedStation;
    if (current == null) {
      feedbackMessage.value = 'Hier gibt es keine Handelsstation.';
      return 0;
    }

    var totalEarned = 0;
    for (final entry in stationSellPrices.entries) {
      final amount = ship.cargo.count(entry.key);
      if (amount <= 0) continue;
      ship.cargo.remove(entry.key, amount);
      final earned = (amount * entry.value * current.priceMultiplier).round();
      inventory.add(Resource.credits, earned);
      totalEarned += earned;
    }

    feedbackMessage.value = totalEarned > 0
        ? 'Fracht verkauft für $totalEarned Credits.'
        : 'Keine verkäufliche Fracht an Bord.';
    return totalEarned;
  }

  /// Kauft das feste [stationBuyBundle] an Vorräten ein, sofern das Schiff
  /// an einer Handelsstation angedockt ist und genug Credits vorhanden sind
  /// (Roadmap Phase 9, V8: "Ankauf an der Station") — das Gegenstück zu
  /// [sellDockedShipCargo]: erstmals fließt Fracht auch in die andere
  /// Richtung, ins Schiff hinein statt nur heraus. Credits werden direkt
  /// aus dem Spieler-[inventory] bezahlt (dieselbe Buchungsregel wie beim
  /// Verkauf: Credits sind keine physische Fracht, egal wo das Schiff
  /// gerade steht). Die eingekaufte Fracht landet im Schiffsfrachtraum und
  /// muss über [unloadCargoAt] am Landepad erst zurück auf den Planeten
  /// gebracht werden, um nutzbar zu sein. Skaliert mit
  /// [CelestialBody.priceMultiplier] wie der Verkauf — an einer teuren
  /// Station zahlt man für beide Richtungen drauf. Gibt die ausgegebenen
  /// Credits zurück (0 bei fehlgeschlagenem Kauf).
  int buyStationSupplies() {
    final current = _dockedStation;
    if (current == null) {
      feedbackMessage.value = 'Hier gibt es keine Handelsstation.';
      return 0;
    }

    var totalCost = 0;
    for (final entry in stationBuyBundle.entries) {
      final price = stationBuyPrices[entry.key];
      if (price == null) continue;
      totalCost += (entry.value * price * current.priceMultiplier).round();
    }

    // Treibstoff belegt keinen Laderaum (siehe [Ship.cargoUsed]); alles
    // andere im Bündel schon — Kapazitätslimit, Roadmap Phase 9 V10.
    final bundleCargo = stationBuyBundle.entries
        .where((entry) => _isTransportableCargo(entry.key))
        .fold(0, (sum, entry) => sum + entry.value);
    if (bundleCargo > ship.freeCargoSpace) {
      feedbackMessage.value =
          'Laderaum voll: $bundleCargo Einheiten benötigt, '
          '${ship.freeCargoSpace} frei.';
      return 0;
    }

    if (!inventory.has(Resource.credits, totalCost)) {
      feedbackMessage.value =
          'Nicht genug Credits für Vorräte ($totalCost benötigt).';
      return 0;
    }

    inventory.remove(Resource.credits, totalCost);
    for (final entry in stationBuyBundle.entries) {
      ship.cargo.add(entry.key, entry.value);
    }

    feedbackMessage.value = 'Vorräte für $totalCost Credits gekauft.';
    return totalCost;
  }

  /// Versucht, [type] unter [worldPosition] zu platzieren — nur wenn die
  /// Baukosten im Inventar vorhanden sind und vt_world die Platzierung
  /// erlaubt (begehbares, unbelegtes Tile). Zieht die Kosten erst nach
  /// erfolgreicher Platzierung ab.
  bool buildAt(Vector2 worldPosition, BuildingType type) {
    final tile = _worldTileFor(worldPosition);
    final definition = buildingDefinitionFor(type);
    if (!definition.playerBuildable) {
      feedbackMessage.value = '${definition.name} kann man nicht selbst bauen.';
      return false;
    }
    // Tech-Tree (Konzept-Neustart 28.11.2026): viele Gebäude müssen erst
    // am Forschungsterminal freigeschaltet werden.
    if (!research.isBuildingUnlocked(type)) {
      final tech = techUnlockingBuilding(type)!;
      feedbackMessage.value =
          'Noch nicht erforscht: „${techFor(tech).name}“ — am Forschungsterminal.';
      return false;
    }
    // Baumaterial kommt aus dem Rucksack und aus Lagern in Reichweite der
    // Baustelle (Feedback 28.11.2026).
    final supply = supplyAt(tile, type);
    if (!supply.hasAll(definition.buildCost)) {
      feedbackMessage.value =
          'Für ${definition.name} fehlt: ${missingText(definition.buildCost, supply)} '
          '(Rucksack + Lager in Reichweite $storageRange).';
      return false;
    }

    if (type == BuildingType.elevator && shaftNear(tile.x, tile.y, currentZLevel.value) == null) {
      feedbackMessage.value = 'Ein Förderaufzug gehört direkt neben einen Höhleneingang (höchstens 2 Felder).';
      return false;
    }
    if (type == BuildingType.waterWheel && !touchesWater(tile, type, currentZLevel.value)) {
      feedbackMessage.value = 'Ein Wasserkraftwerk muss am Wasser stehen.';
      return false;
    }

    // Leitern verbinden gezielt Hügel und Berge (Roadmap: Klettermechanik)
    // — auf jeder anderen Ebene gebaut, hätten sie keine Berge-Ebene
    // darüber, in die [_carveMountainClearingAt] eine Lichtung schlagen
    // könnte.
    if (type == BuildingType.ladder && currentZLevel.value != vt_world.ZLevel.hills) {
      feedbackMessage.value = 'Leitern lassen sich nur auf Hügeln bauen.';
      return false;
    }

    final placed = simulationWorld.placeBuildingAt(
      tile.x,
      tile.y,
      currentZLevel.value,
      type,
    );
    if (!placed) {
      feedbackMessage.value = 'Hier kann nicht gebaut werden.';
      return false;
    }

    supply.take(definition.buildCost);
    builtBuildingTypes.add(type);
    ownedBuildings.add((x: tile.x, y: tile.y, z: currentZLevel.value));
    registerBuilding(type, tile.x, tile.y, currentZLevel.value);
    _rebuildPowerNetworks();
    feedbackMessage.value = type == BuildingType.droneHub
        ? 'Drohnenhub gebaut — öffne ihn und bau die erste Drohne.'
        : '${definition.name} gebaut.';

    if (type == BuildingType.ladder) {
      _carveMountainClearingAt(tile.x, tile.y);
    }

    return true;
  }

  /// Bricht rund um (worldX, worldY) auf der Berge-Ebene eine kleine
  /// begehbare Lichtung aus dem sonst durchgehend massiven Fels (siehe
  /// vt_world `_generateUniformLayer`) — sonst würde eine frisch gebaute
  /// Leiter oben auf einem isolierten Ein-Tile-Fleck enden, umzingelt von
  /// unpassierbarem Stein. Plus-förmig (Zielfeld + die vier Nachbarn) statt
  /// nur das eine Tile, damit oben ein winziger Spielraum zum Umschauen
  /// bleibt. Bewusst nur eine kleine Lichtung, keine echte Berg-Terrain-
  /// Generierung — die bleibt wie in der ursprünglichen Roadmap-Notiz
  /// "Generation V1" für später.
  void _carveMountainClearingAt(int worldX, int worldY) {
    const z = vt_world.ZLevel.mountains;
    const clearedTile = vt_world.Tile(vt_world.TileType.path);
    simulationWorld.setTileAt(worldX, worldY, z, clearedTile);
    for (final neighbor in [
      (x: worldX + 1, y: worldY),
      (x: worldX - 1, y: worldY),
      (x: worldX, y: worldY + 1),
      (x: worldX, y: worldY - 1),
    ]) {
      simulationWorld.setTileAt(neighbor.x, neighbor.y, z, clearedTile);
    }
  }

  /// Craftet [basicComponentRecipe], falls unter [worldPosition] eine
  /// Werkbank steht und genug Rohstoffe vorhanden sind — die erste
  /// vollständige "Sammeln → Verarbeiten"-Stufe der Produktionskette.
  bool craftAt(Vector2 worldPosition, {String recipeId = 'component'}) =>
      craftRecipeAt(worldPosition, recipeId);

  /// Verdient [workshopWagePerShift] Credits durch eine Schicht in der
  /// Werkstatt (Kays Feedback: "eine Werkstatt, in der man für Credits
  /// arbeiten kann") — Lohnarbeit ohne Rohstoffeinsatz, anders als
  /// [craftAt]/[sellAllAt]. [_workCooldownRemaining] verhindert, dass ein
  /// einzelner Tastendruck zu einer trivialen Credits-Dauerschleife wird.
  /// Gibt die verdienten Credits zurück (0 ohne Werkstatt an der Position
  /// oder solange die Abklingzeit noch läuft).
  int workAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final building = simulationWorld.buildingAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (building != BuildingType.workshop) {
      feedbackMessage.value = 'Hier steht keine Werkstatt.';
      return 0;
    }
    if (_workCooldownRemaining > 0) {
      feedbackMessage.value =
          'Noch ${_workCooldownRemaining.ceil()}s bis zur nächsten Schicht.';
      return 0;
    }
    if (!spendStamina(VoidTraderDailyLife.shiftCost, 'Arbeiten')) return 0;

    inventory.add(Resource.credits, workshopWagePerShift);
    _workCooldownRemaining = workshopCooldownSeconds;
    workedAtWorkshopEver = true;
    feedbackMessage.value = '$workshopWagePerShift Credits verdient.';
    return workshopWagePerShift;
  }

  /// Verkauft alle handelbaren Ressourcen im Inventar auf einmal, sofern
  /// unter [worldPosition] ein Marktkiosk steht — "Produktionsüberschuss
  /// kann verkauft werden" aus Phase 6. Gibt die insgesamt erzielten
  /// Credits zurück (0, wenn kein Markt dort steht oder nichts verkäuflich
  /// war).
  int sellAllAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final building = simulationWorld.buildingAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (building != BuildingType.market) {
      feedbackMessage.value = 'Hier steht kein Marktkiosk.';
      return 0;
    }

    var totalEarned = 0;
    for (final resource in sellPrices.keys) {
      final amount = inventory.count(resource);
      if (amount <= 0) continue;
      totalEarned += sellResource(inventory, resource, amount) ?? 0;
    }

    feedbackMessage.value = totalEarned > 0
        ? 'Verkauft für $totalEarned Credits.'
        : 'Nichts zu verkaufen.';
    return totalEarned;
  }

  /// Kauft das feste [localBuyBundle] an Grundbaumaterial, sofern unter
  /// [worldPosition] ein Marktkiosk steht und genug Credits vorhanden sind
  /// (Kays Feedback: "Resourcen handeln" — der Markt soll nicht nur
  /// verkaufen). Das Gegenstück zu [sellAllAt]: erstmals fließen
  /// Ressourcen am Dorf-Markt auch in die andere Richtung, direkt ins
  /// Spieler-[inventory] (anders als [buyStationSupplies], das in den
  /// Schiffsfrachtraum liefert — hier gibt es kein Schiff, das die Waren
  /// erst zurückbringen müsste). Gibt die ausgegebenen Credits zurück (0
  /// bei fehlgeschlagenem Kauf).
  int buyLocalSuppliesAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final building = simulationWorld.buildingAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (building != BuildingType.market) {
      feedbackMessage.value = 'Hier steht kein Marktkiosk.';
      return 0;
    }

    var totalCost = 0;
    for (final entry in localBuyBundle.entries) {
      final price = localBuyPrices[entry.key];
      if (price == null) continue;
      totalCost += entry.value * price;
    }

    if (!inventory.has(Resource.credits, totalCost)) {
      feedbackMessage.value =
          'Nicht genug Credits für Vorräte ($totalCost benötigt).';
      return 0;
    }
    if (!_canCarry(localBuyBundle.values.fold(0, (sum, amount) => sum + amount))) return 0;

    inventory.remove(Resource.credits, totalCost);
    for (final entry in localBuyBundle.entries) {
      inventory.add(entry.key, entry.value);
    }

    feedbackMessage.value = 'Vorräte für $totalCost Credits gekauft.';
    return totalCost;
  }

  /// Ob [resource] als "Fracht" zwischen Planet und Schiff über Landepad
  /// ([loadCargoAt]/[unloadCargoAt]) transportiert werden kann. Credits
  /// bleiben beim Spieler (keine physische Fracht, siehe [loadCargoAt]-
  /// Doc). [Resource.fuel] bleibt seit Roadmap Phase 9 V9 aus demselben
  /// Grund ausgenommen — es ist kein Frachtgut, sondern der Antrieb des
  /// Schiffs selbst (siehe [travelTo]); ohne diese Ausnahme würde ein
  /// simples "Fracht entladen" den Tank leerräumen, weil
  /// [Ship.startingFuel] den Frachtraum nie leer sein lässt.
  static bool _isTransportableCargo(Resource resource) =>
      resource != Resource.credits && resource != Resource.fuel;

  /// Lädt alle Rohstoffe/Bauteile aus dem Spieler-Inventar ins Schiff,
  /// sofern unter [worldPosition] ein Landepad steht — "Ressourcen vom
  /// Planeten ins Schiff laden" aus Phase 7 (erste Oberfläche↔Orbit-
  /// Brücke). Credits bleiben beim Spieler, sie sind keine physische
  /// Fracht. Gibt die Gesamtmenge geladener Einheiten zurück (0, wenn kein
  /// Landepad dort steht oder nichts zu laden war).
  int loadCargoAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final building = simulationWorld.buildingAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (building != BuildingType.landingPad) {
      feedbackMessage.value = 'Hier steht kein Landepad.';
      return 0;
    }

    // Nur so viel laden, wie in den Laderaum passt (Roadmap Phase 9 V10);
    // der Rest bleibt im Spieler-Inventar.
    var totalLoaded = 0;
    var carriedOver = 0;
    for (final resource in Resource.values) {
      if (!_isTransportableCargo(resource)) continue;
      final available = inventory.count(resource);
      if (available <= 0) continue;
      final amount = available.clamp(0, ship.freeCargoSpace);
      carriedOver += available - amount;
      if (amount <= 0) continue;
      inventory.remove(resource, amount);
      ship.cargo.add(resource, amount);
      totalLoaded += amount;
    }

    if (totalLoaded > 0) cargoEverLoaded = true;
    if (totalLoaded == 0 && carriedOver > 0) {
      feedbackMessage.value = 'Laderaum voll — nichts verladen.';
    } else if (carriedOver > 0) {
      feedbackMessage.value =
          '$totalLoaded Einheiten verladen, Laderaum voll '
          '($carriedOver bleiben zurück).';
    } else {
      feedbackMessage.value = totalLoaded > 0
          ? '$totalLoaded Einheiten Fracht verladen.'
          : 'Nichts zu verladen.';
    }
    return totalLoaded;
  }

  /// Kehrt [loadCargoAt] um: entlädt die gesamte Schiffsfracht zurück ins
  /// Spieler-Inventar, sofern unter [worldPosition] ein Landepad steht
  /// (Roadmap Phase 9, V8: "Ankauf an der Station") — ohne diese Aktion
  /// wäre an einer Station eingekaufte Fracht (siehe [buyStationSupplies])
  /// eine Sackgasse: Sie könnte das Schiff nie wieder verlassen und stünde
  /// dem Planeten-Inventar (Bauen/Craften) nie zur Verfügung. Credits sind
  /// wie beim Beladen keine physische Fracht und bleiben unberührt. Gibt
  /// die Gesamtmenge entladener Einheiten zurück (0, wenn kein Landepad
  /// dort steht oder nichts zu entladen war).
  int unloadCargoAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final building = simulationWorld.buildingAt(
      tile.x,
      tile.y,
      currentZLevel.value,
    );
    if (building != BuildingType.landingPad) {
      feedbackMessage.value = 'Hier steht kein Landepad.';
      return 0;
    }

    var totalUnloaded = 0;
    for (final resource in Resource.values) {
      if (!_isTransportableCargo(resource)) continue;
      final amount = ship.cargo.count(resource);
      if (amount <= 0) continue;
      ship.cargo.remove(resource, amount);
      inventory.add(resource, amount);
      totalUnloaded += amount;
    }

    feedbackMessage.value = totalUnloaded > 0
        ? '$totalUnloaded Einheiten Fracht entladen.'
        : 'Nichts zu entladen.';
    return totalUnloaded;
  }

  /// Welcher Rohstoff (falls überhaupt einer) beim Abbau von [type] anfällt.
  /// Fels aus Bergen (`stone`) und Höhlenwänden (`rockWall`) liefert
  /// dasselbe Material, nur Erzadern liefern `ore`.
  Resource? _resourceForMinedTile(vt_world.TileType type) {
    switch (type) {
      case vt_world.TileType.stone:
      case vt_world.TileType.rockWall:
        return Resource.stone;
      case vt_world.TileType.ore:
        return Resource.ore;
      case vt_world.TileType.coal:
        return Resource.coal;
      case vt_world.TileType.forest:
        return Resource.wood;
      default:
        return null;
    }
  }

  /// Deutsches Label für eine Ressource, fürs HUD.
  static String resourceLabel(Resource resource) {
    switch (resource) {
      case Resource.stone:
        return 'Stein';
      case Resource.ore:
        return 'Erz';
      case Resource.wood:
        return 'Holz';
      case Resource.component:
        return 'Bauteil';
      case Resource.credits:
        return 'Credits';
      case Resource.fuel:
        return 'Treibstoff';
      case Resource.food:
        return 'Nahrung';
      case Resource.sample:
        return 'Probe';
      case Resource.ingot:
        return 'Metallbarren';
      case Resource.circuit:
        return 'Schaltkreis';
      case Resource.hullPlate:
        return 'Rumpfplatte';
      case Resource.thruster:
        return 'Triebwerk';
      case Resource.navCore:
        return 'Navigationskern';
      case Resource.coal:
        return 'Kohle';
    }
  }

  /// Deutsches Label für eine z-Ebene, fürs HUD (Roadmap MOV-03: "Kamera/
  /// Rendering muss die aktuelle z-Ebene visuell kommunizieren").
  static String zLevelLabel(int z) {
    switch (z) {
      case vt_world.ZLevel.mountains:
        return 'Berge';
      case vt_world.ZLevel.hills:
        return 'Hügel';
      case vt_world.ZLevel.surface:
        return 'Oberfläche';
      case vt_world.ZLevel.cellar:
        return 'Keller';
      case vt_world.ZLevel.caves:
        return 'Höhle';
      case vt_world.ZLevel.deepCaves:
        return 'Tiefe Höhle';
      default:
        return 'Ebene $z';
    }
  }

}
