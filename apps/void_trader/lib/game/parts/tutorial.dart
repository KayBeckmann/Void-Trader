part of '../void_trader_game.dart';

/// Wohin der Tutorial-Pfeil zeigt.
sealed class TutorialTarget {
  const TutorialTarget();
}

/// Auf einen Dorfbewohner (folgt ihm, wenn er läuft).
class VillagerTarget extends TutorialTarget {
  final String villagerId;
  const VillagerTarget(this.villagerId);
}

/// Auf das nächstgelegene Gebäude eines Typs (Dorf oder eigenes).
class BuildingTarget extends TutorialTarget {
  final BuildingType type;
  const BuildingTarget(this.type);
}

/// Auf eine feste Kachel.
class TileTarget extends TutorialTarget {
  final int x;
  final int y;
  const TileTarget(this.x, this.y);
}

/// Ein Schritt des Einführungs-Tutorials (Feedback 28.11.2026: „ein
/// Einführungs-Tutorial, in dem man die Spielmechanik und die Bedienung
/// lernt“). Ein Schritt ist erledigt, sobald [isDone] wahr wird; Schritte
/// ohne Prüfung ([isDone] `null`) bestätigt der Spieler mit „Weiter“.
class TutorialStep {
  final String title;
  final String text;

  /// Tasten bzw. Bedienung, die in diesem Schritt gebraucht werden.
  final String controls;
  final TutorialTarget? target;
  final bool Function(VoidTraderGame game)? isDone;

  const TutorialStep({
    required this.title,
    required this.text,
    required this.controls,
    this.target,
    this.isDone,
  });

  bool get needsConfirmation => isDone == null;
}

/// Die Schritte des Tutorials: von den ersten Schritten im Dorf bis zur
/// ersten Forschung, dem ersten Gebäude, dem ersten Feld und der ersten
/// Nacht — danach übernimmt die Zielkarte.
final List<TutorialStep> tutorialSteps = [
  const TutorialStep(
    title: 'Gestrandet',
    text:
        'Dein Shuttle ist bei Hollow Meadow abgestürzt — das Wrack liegt am Dorfrand. '
        'Ohne Schiff kommst du hier nicht weg. Dein Ziel: dir im Dorf eine Existenz '
        'aufbauen, forschen und am Ende ein eigenes Schiff starten. Sieh dich erst einmal um.',
    controls: 'WASD oder Pfeiltasten: laufen',
    isDone: _hasWalked,
  ),
  const TutorialStep(
    title: 'Mara, die Dorfvorsteherin',
    text:
        'Die Bewohner haben Aufträge für dich. Geh zu Mara (gelber Pfeil) und sprich sie an. '
        'Wer Aufträge erledigt, bekommt Credits, Proben und Ansehen.',
    controls: 'E vor einem Bewohner · oder Klick mit der Hand',
    target: VillagerTarget('mara'),
    isDone: _talkedToMara,
  ),
  const TutorialStep(
    title: 'Holz fällen',
    text:
        'Mara braucht 3 Holz. Stell dich vor einen Baum und fälle ihn. Jeder Schlag kostet '
        'Ausdauer — der Blitz-Balken oben in der Statusleiste. Was du sammelst, landet im '
        'Rucksack (oben links, 40 Plätze). Manchmal findest du eine Probe für die Forschung.',
    controls: 'Leertaste: abbauen in Blickrichtung · oder Werkzeug „Abbauen“ + Klick',
    target: TileTarget(-12, 6),
    isDone: _hasThreeWood,
  ),
  const TutorialStep(
    title: 'Auftrag abgeben',
    text: 'Bring Mara das Holz. Sprich sie einfach noch einmal an, dann gibst du ab.',
    controls: 'E vor Mara',
    target: VillagerTarget('mara'),
    isDone: _firstQuestDone,
  ),
  const TutorialStep(
    title: 'Forschen am Terminal',
    text:
        'Proben werden am Forschungsterminal zu Forschungspunkten (FP). Geh zum Terminal, '
        'öffne es und analysiere deine Probe.',
    controls: 'E oder Klick am Terminal → „Proben analysieren“',
    target: BuildingTarget(BuildingType.terminal),
    isDone: _hasAnalyzed,
  ),
  const TutorialStep(
    title: 'Der Tech-Tree',
    text:
        'Jede Technologie braucht Forschungspunkte, oft eine andere Technologie vorher und '
        'einen Meilenstein — etwas, das du getan haben musst. Öffne den Tech-Tree und sieh '
        'dir die Werkbank an.',
    controls: 'K: Tech-Tree öffnen und schließen',
    isDone: _openedTechTree,
  ),
  const TutorialStep(
    title: 'Die Werkbank erforschen',
    text:
        'Meilenstein der Werkbank: 5 Holz gesammelt. Fäll also noch zwei Bäume — beim Erreichen '
        'gibt es eine „Erkenntnis“ und einen Bonus-FP. Dann am Terminal die Werkbank erforschen.',
    controls: 'Leertaste: fällen · am Terminal: K → „Erforschen“',
    target: BuildingTarget(BuildingType.terminal),
    isDone: _researchedWorkbench,
  ),
  const TutorialStep(
    title: 'Stein und Erz',
    text:
        'Eine Werkbank kostet 2 Stein, 1 Erz und 2 Holz. Im Nordosten des Dorfs liegt ein '
        'Steinbruch mit Felsen und Erzadern (die mit den orangen Punkten), gleich dahinter '
        'ein größeres Erzfeld.',
    controls: 'Leertaste vor Fels oder Erz',
    target: TileTarget(8, -11),
    isDone: _hasWorkbenchMaterial,
  ),
  const TutorialStep(
    title: 'Die erste Werkbank',
    text:
        'Wähle das Werkzeug „Bauen“, im Baumenü die Werkbank und klick auf eine freie Stelle — '
        'am besten in der Nähe des Dorflagers östlich der Plaza. Der Infokasten unten zeigt '
        'vorher, ob es geht und was fehlt.',
    controls: 'Werkzeug „Bauen“ oder Taste 2 · Klick auf die Karte',
    isDone: _builtWorkbench,
  ),
  const TutorialStep(
    title: 'Herstellen',
    text:
        'Gebäude haben Menüs mit allem, was man dort tun kann. Öffne deine Werkbank und stell '
        'ein Bauteil her (2 Stein, 1 Erz, 1 Holz). Bauteile brauchst du für fast alles.',
    controls: 'E oder Klick mit der Hand an der Werkbank',
    target: BuildingTarget(BuildingType.workbench),
    isDone: _craftedComponent,
  ),
  const TutorialStep(
    title: 'Rucksack und Lager',
    text:
        'Dein Rucksack ist klein. Das Dorflager ist dein Hauptlager: Bring Holz, Stein und Erz '
        'dorthin. Werkbänke, Öfen und Baustellen im Umkreis von 12 Kacheln — das blaue Feld, '
        'wenn das Lager offen ist — nehmen ihr Material direkt aus dem Lager.',
    controls: 'E am Lager → „Alles einlagern“ · „Nehmen“ holt etwas zurück',
    target: BuildingTarget(BuildingType.storage),
    isDone: _hasDeposited,
  ),
  const TutorialStep(
    title: 'Felder bestellen',
    text:
        'Ohne Ernte keine Kolonie. Geh auf den Dorfacker und pflanz etwas. Pflanzen wachsen '
        'über Nacht — am nächsten Morgen kannst du ernten. Nahrung gibt Ausdauer zurück.',
    controls: 'N auf dem Acker: pflanzen/ernten · Q: essen',
    target: TileTarget(-7, 0),
    isDone: _plantedSomething,
  ),
  const TutorialStep(
    title: 'Schlafen',
    text:
        'Um 2 Uhr nachts bricht zusammen, wer noch draußen ist. Schlaf lieber in deiner Hütte: '
        'Das füllt die Ausdauer auf, lässt die Pflanzen wachsen und sichert den Spielstand.',
    controls: 'Z an der Hütte · oder E an der Hütte → „Schlafen“',
    target: BuildingTarget(BuildingType.hut),
    isDone: _sleptOnce,
  ),
  const TutorialStep(
    title: 'Wie es weitergeht',
    text:
        'Forschung hängt am Ausbau: Mit Strom vom Generator und Material wird das Terminal zum '
        'Labor und später zum Forschungszentrum — erst dann sind die Techs des nächsten Akts '
        'erforschbar. Ein Drohnenhub lässt Drohnen für dich abbauen, ernten und umlagern. '
        'Die Zielkarte rechts zeigt, was als Nächstes ansteht. Viel Erfolg, künftiger Void Trader!',
    controls: 'E am Terminal: Labor ausbauen · H: Tutorial ein-/ausblenden',
  ),
];

bool _hasWalked(VoidTraderGame game) {
  final spawn = vt_world.villageSpots[vt_world.VillageSpot.playerSpawn]!;
  final here = game._worldTileFor(game.player.position);
  return (here.x - spawn.x).abs() + (here.y - spawn.y).abs() >= 3;
}

bool _talkedToMara(VoidTraderGame game) => game.tutorial.talkedTo.contains('mara');

bool _hasThreeWood(VoidTraderGame game) =>
    game.inventory.count(Resource.wood) >= 3 || game.quests.completedFor('mara') > 0;

bool _firstQuestDone(VoidTraderGame game) => game.quests.completedFor('mara') > 0;

bool _hasAnalyzed(VoidTraderGame game) => game.tutorial.analyzed;

bool _openedTechTree(VoidTraderGame game) => game.tutorial.openedTechTree;

bool _researchedWorkbench(VoidTraderGame game) => game.research.isResearched(TechId.workbench);

bool _hasWorkbenchMaterial(VoidTraderGame game) =>
    game.builtBuildingTypes.contains(BuildingType.workbench) ||
    game.supplyAtPlayer.hasAll(buildingDefinitionFor(BuildingType.workbench).buildCost);

bool _builtWorkbench(VoidTraderGame game) => game.builtBuildingTypes.contains(BuildingType.workbench);

bool _craftedComponent(VoidTraderGame game) => game.research.stat(StatId.componentsMade) > 0;

bool _hasDeposited(VoidTraderGame game) => game.tutorial.deposited;

bool _plantedSomething(VoidTraderGame game) => game.crops.isNotEmpty || game.foodEverHarvested;

bool _sleptOnce(VoidTraderGame game) => game.research.stat(StatId.daysPassed) > 0;

/// Fortschritt im Tutorial; gehört zum Spielstand.
class TutorialState {
  int stepIndex = 0;

  /// Vom Spieler übersprungen oder beendet.
  bool dismissed = false;

  /// Panel ausgeblendet (Taste H), das Tutorial läuft im Hintergrund weiter.
  bool hidden = false;

  final Set<String> talkedTo = {};
  bool analyzed = false;
  bool openedTechTree = false;

  /// Schon einmal etwas ins Lager gebracht.
  bool deposited = false;

  bool get isFinished => stepIndex >= tutorialSteps.length;
  bool get isActive => !dismissed && !isFinished;

  TutorialStep? get currentStep => isActive ? tutorialSteps[stepIndex] : null;

  Map<String, Object> toJson() => {
    'step': stepIndex,
    'dismissed': dismissed,
    'hidden': hidden,
    'talkedTo': talkedTo.toList(),
    'analyzed': analyzed,
    'openedTechTree': openedTechTree,
    'deposited': deposited,
  };

  void restoreFromJson(Map<String, dynamic> json) {
    stepIndex = (json['step'] as num?)?.toInt() ?? 0;
    dismissed = json['dismissed'] as bool? ?? false;
    hidden = json['hidden'] as bool? ?? false;
    talkedTo
      ..clear()
      ..addAll((json['talkedTo'] as List? ?? const []).cast<String>());
    analyzed = json['analyzed'] as bool? ?? false;
    openedTechTree = json['openedTechTree'] as bool? ?? false;
    deposited = json['deposited'] as bool? ?? false;
  }
}

/// Steuerung des Tutorials (Konzept-Neustart, Feedback 28.11.2026).
extension VoidTraderTutorial on VoidTraderGame {
  /// Prüft den aktuellen Schritt und rückt weiter, solange Schritte
  /// erledigt sind — wer schon weiter ist, überspringt erledigte Schritte
  /// automatisch.
  void _tickTutorial() {
    if (showTechTree.value) tutorial.openedTechTree = true;
    var advanced = false;
    while (true) {
      final step = tutorial.currentStep;
      if (step == null || step.needsConfirmation || !step.isDone!(this)) break;
      tutorial.stepIndex++;
      advanced = true;
    }
    if (advanced) tutorialRevision.value++;
  }

  /// „Weiter“ für reine Erklärschritte; bei Schritten mit Aufgabe passiert
  /// nichts.
  void confirmTutorialStep() {
    final step = tutorial.currentStep;
    if (step == null || !step.needsConfirmation) return;
    tutorial.stepIndex++;
    tutorialRevision.value++;
  }

  /// Beendet das Tutorial vorzeitig.
  void skipTutorial() {
    tutorial.dismissed = true;
    tutorialRevision.value++;
  }

  /// Taste H: Panel ein-/ausblenden; nach dem Ende oder Überspringen
  /// startet H das Tutorial neu.
  void toggleTutorial() {
    if (!tutorial.isActive) {
      tutorial
        ..dismissed = false
        ..hidden = false
        ..stepIndex = 0;
      _tickTutorial();
    } else {
      tutorial.hidden = !tutorial.hidden;
    }
    tutorialRevision.value++;
  }

  /// Weltposition (Pixel), auf die der Tutorial-Pfeil zeigt, oder `null`.
  Vector2? get tutorialTargetPosition {
    final step = tutorial.currentStep;
    if (step == null || tutorial.hidden) return null;
    switch (step.target) {
      case null:
        return null;
      case VillagerTarget(:final villagerId):
        for (final component in npcComponents) {
          if (component.villager?.id == villagerId && !component.hidden) {
            return component.position.clone();
          }
        }
        return null;
      case TileTarget(:final x, :final y):
        return currentZLevel.value == vt_world.ZLevel.surface ? _pixelForWorldTile(x, y) : null;
      case BuildingTarget(:final type):
        final here = _worldTileFor(player.position);
        Vector2? best;
        var bestDistance = 1 << 30;
        for (final building in simulationWorld.buildingsOn(currentZLevel.value)) {
          if (building.type != type) continue;
          final distance = _distanceToFootprint(here, (x: building.x, y: building.y), type);
          if (distance < bestDistance) {
            bestDistance = distance;
            final footprint = type.footprint;
            best = Vector2(
              (building.x + footprint.width / 2) * VoidTraderGame.tileSize,
              (building.y + 0.5) * VoidTraderGame.tileSize,
            );
          }
        }
        return best;
    }
  }
}
