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

/// Auf einen Himmelskörper in der Flugszene.
class BodyTarget extends TutorialTarget {
  final String bodyId;
  const BodyTarget(this.bodyId);
}

/// Auf den Ausstieg einer Reiseroute, der dem Schiff am nächsten ist.
class LaneExitTarget extends TutorialTarget {
  final String laneId;
  const LaneExitTarget(this.laneId);
}

/// Auf einen festen Punkt in der Flugszene.
class PointTarget extends TutorialTarget {
  final double x;
  final double y;
  const PointTarget(this.x, this.y);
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

/// Die Schritte des Flugtutorials (Weltraum-Roadmap 29.11.2026: „ein
/// kleines Tutorial, in dem man die Steuerung kennenlernt, wie auf dem
/// Planeten“). Startet beim ersten Abheben.
final List<TutorialStep> spaceTutorialSteps = [
  const TutorialStep(
    title: 'Im Orbit',
    text:
        'Du schwebst im Orbit deiner Heimatwelt. Das Schiff fliegt wie ein Gleiter: '
        'Schub schiebt es nach vorn, ohne Schub bremst es von selbst ab. '
        'Im Startsystem nimmt es keinen Schaden — probier ruhig alles aus.',
    controls: 'Weiter',
  ),
  TutorialStep(
    title: 'Schub geben',
    text: 'Gib Schub, bis das Schiff richtig Fahrt aufnimmt. Hinten leuchten die Triebwerke.',
    controls: 'W / ↑ · Touch: Stick in Flugrichtung',
    isDone: (game) => game.space.topSpeed > 150,
  ),
  TutorialStep(
    title: 'Drehen',
    text: 'Dreh das Schiff einmal ganz im Kreis. Wer im Flug dreht, rutscht kurz weiter und schwenkt dann ein.',
    controls: 'A / D bzw. ← / → · Touch: Stick in die neue Richtung',
    isDone: (game) => game.space.turnedRadians > math.pi * 2,
  ),
  TutorialStep(
    title: 'Abbremsen',
    text: 'Lass den Schub los — das Schiff bremst von selbst. Mit S geht es schneller. Komm einmal zum Stillstand.',
    controls: 'W loslassen, S bremst · Touch: Stick loslassen',
    isDone: (game) => game.space.brakedAfterThrust,
  ),
  TutorialStep(
    title: 'Systemkarte',
    text:
        'Die Systemkarte zeigt Sonne, Planeten, den Gasriesen, den Asteroidengürtel und das Sternentor am Rand. '
        'Tippe einen Ort an, um ihn als Ziel zu setzen — ein blauer Pfeil zeigt dann den Weg. '
        'Oben rechts siehst du das Radar mit allem in der Nähe.',
    controls: 'M · Touch: Kartenknopf',
    isDone: (game) => game.space.mapOpened,
  ),
  TutorialStep(
    title: 'Zur Handelsstation',
    text: 'Flieg zur Handelsstation Kepler gleich neben deiner Heimatwelt. Der gelbe Pfeil zeigt den Weg.',
    controls: 'W/A/S/D',
    target: const BodyTarget('trading-station'),
    isDone: (game) => game.space.nearbyBody?.id == 'trading-station' || game.space.docked,
  ),
  TutorialStep(
    title: 'Andocken',
    text: 'Dock an. An der Station verkaufst du Fracht, kaufst Vorräte und tankst.',
    controls: 'E · Touch: Aktionsknopf',
    target: const BodyTarget('trading-station'),
    isDone: (game) => game.space.docked,
  ),
  TutorialStep(
    title: 'Schießstand',
    text:
        'Zwischen den Bahnen von Ferrum und Sandor liegt ein Schießstand mit Zielscheiben und Übungsdrohnen. Dein Pionier hat einen Laser: '
        'Nase aufs Ziel, F halten. Echte Gegner gibt es erst hinter dem Sternentor — hier lernst du zielen. '
        'Raketenwerfer, Railguns und stärkere Schilde gibt es beim Ausrüster.',
    controls: 'F halten · Touch: Feuer-Knopf',
    target: PointTarget(starterSystem.trainingRange!.x, starterSystem.trainingRange!.y),
    isDone: (game) => game.space.targetsDestroyed > 0,
  ),
  TutorialStep(
    title: 'Reiseroute',
    text:
        'Alle Planeten kreisen um die Sonne, und neben jeder Umlaufbahn liegt eine Ringbahn aus Reiseringen. '
        'Speichen verbinden die Ringbahnen. Flieg zum nächsten Ausstieg des Heimat-Rings (der helle Ring) und drück E: '
        'die Route zieht dich mit hoher Geschwindigkeit mit. Die Richtung bestimmt die Nase deines Schiffs. '
        'Mit einem Navigationsziel hält die Fahrt am passenden Ausstieg.',
    controls: 'E am Ausstieg · Touch: Aktionsknopf',
    target: const LaneExitTarget('home-ring'),
    isDone: (game) => game.space.lanesEntered > 0,
  ),
  TutorialStep(
    title: 'Aussteigen',
    text: 'Mit E hält die Route am nächsten Ausstieg, ein zweites E steigt sofort aus. Speichen enden von selbst am nächsten Ring.',
    controls: 'E · Touch: Aktionsknopf',
    isDone: (game) => game.space.lanesExited > 0,
  ),
  TutorialStep(
    title: 'Bergbau',
    text:
        'Im Asteroidengürtel steckt Erz, Gestein und selten Kristall. Dreh die Nase auf einen Brocken und halte die '
        'Leertaste: der Bergbau-Laser baut ihn Stück für Stück in deinen Frachtraum ab. Am Außenposten im Gürtel '
        'bekommst du dafür gute Preise.',
    controls: 'Leertaste halten · Touch: Werkzeug-Knopf halten',
    isDone: (game) => game.space.minedUnits > 0,
  ),
  const TutorialStep(
    title: 'Frei fliegen',
    text:
        'Mehr musst du zum Fliegen nicht wissen. Zurück aufs Dorf kommst du, indem du an der Heimatwelt mit E landest. '
        'An Stationen rüstest du dein Schiff beim Ausrüster um: besseres Radar zeigt Wracks und Erz, '
        'in Wracks findest du Module. Auf den anderen Planeten und Monden landest du mit E und erkundest '
        'kleine Landezonen mit seltenen Rohstoffen. Am Rand wartet das Sternentor.',
    controls: 'Weiter',
  ),
];

/// Fortschritt im Tutorial; gehört zum Spielstand.
class TutorialState {
  /// Die Schritte dieses Tutorials (Dorf oder Flug).
  final List<TutorialStep> steps;

  TutorialState({List<TutorialStep>? steps}) : steps = steps ?? tutorialSteps;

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

  bool get isFinished => stepIndex >= steps.length;
  bool get isActive => !dismissed && !isFinished;

  TutorialStep? get currentStep => isActive ? steps[stepIndex] : null;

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
    final state = activeTutorial;
    var advanced = false;
    while (true) {
      final step = state.currentStep;
      if (step == null || step.needsConfirmation || !step.isDone!(this)) break;
      state.stepIndex++;
      advanced = true;
    }
    if (advanced) tutorialRevision.value++;
  }

  /// Das Tutorial der aktuellen Szene: Flugtutorial im Weltraum, sonst das
  /// Dorf-Tutorial.
  TutorialState get activeTutorial => inSpace ? spaceTutorial : tutorial;

  /// „Weiter“ für reine Erklärschritte; bei Schritten mit Aufgabe passiert
  /// nichts.
  void confirmTutorialStep() {
    final state = activeTutorial;
    final step = state.currentStep;
    if (step == null || !step.needsConfirmation) return;
    state.stepIndex++;
    tutorialRevision.value++;
  }

  /// Beendet das Tutorial vorzeitig.
  void skipTutorial() {
    activeTutorial.dismissed = true;
    tutorialRevision.value++;
  }

  /// Taste H: Panel ein-/ausblenden; nach dem Ende oder Überspringen
  /// startet H das Tutorial neu.
  void toggleTutorial() {
    final state = activeTutorial;
    if (!state.isActive) {
      state
        ..dismissed = false
        ..hidden = false
        ..stepIndex = 0;
      _tickTutorial();
    } else {
      state.hidden = !state.hidden;
    }
    tutorialRevision.value++;
  }

  /// Weltposition (Pixel), auf die der Tutorial-Pfeil zeigt, oder `null`.
  Vector2? get tutorialTargetPosition {
    final state = activeTutorial;
    final step = state.currentStep;
    if (step == null || state.hidden) return null;
    switch (step.target) {
      case null:
        return null;
      case LaneExitTarget(:final laneId):
        final lane = space.lane(laneId);
        if (lane == null) return null;
        final exit = lane.nearestExit(space.flight.x, space.flight.y);
        return Vector2(exit.x, exit.y - 10);
      case PointTarget(:final x, :final y):
        return Vector2(x, y);
      case BodyTarget(:final bodyId):
        final body = space.system.body(bodyId);
        return body == null ? null : Vector2(body.x, body.y - body.radius + 12);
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
