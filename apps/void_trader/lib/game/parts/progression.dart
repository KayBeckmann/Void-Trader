part of '../void_trader_game.dart';

/// Was ein Dorfbewohner gerade sagt (Dialogfeld im HUD).
class DialogLine {
  final String speaker;
  final String text;

  /// Zusatzinfo unter dem Text, z. B. was für einen Auftrag noch fehlt.
  final String? hint;

  const DialogLine({required this.speaker, required this.text, this.hint});
}

/// Forschung, Meilensteine, Proben und Aufträge (Konzept-Neustart
/// 28.11.2026, Mischmodell aus Forschungspunkten und Meilensteinen).
extension VoidTraderProgression on VoidTraderGame {
  /// Laufender Spieltag, beginnend mit Tag 1.
  int get currentDay => dayNightCycle.dayNumber + 1;

  /// Zählt eine Tat. Erstmals erreichte Meilensteine werden als
  /// „Erkenntnis“ gemeldet und bringen einen Bonus-Forschungspunkt.
  void recordStat(StatId stat, [int amount = 1]) {
    final reached = research.record(stat, amount);
    for (final id in reached) {
      final tech = techFor(id);
      feedbackMessage.value =
          'Erkenntnis: ${tech.milestone.label} — Meilenstein für „${tech.name}“ erreicht (+${ResearchState.milestoneBonusPoints} FP).';
    }
  }

  /// Chance auf eine Probe beim Abbau eines Tiles. Unter Tage ist die Chance
  /// höher, mit Höhlenkunde noch einmal doppelt so hoch.
  double sampleChanceFor(vt_world.TileType type, int z) {
    final underground = z < vt_world.ZLevel.surface;
    var chance = switch (type) {
      vt_world.TileType.ore => 0.4,
      vt_world.TileType.coal => 0.2,
      vt_world.TileType.stone || vt_world.TileType.rockWall => 0.15,
      vt_world.TileType.forest => 0.06,
      _ => 0.0,
    };
    if (underground) {
      chance *= 1.5;
      if (research.hasEffect(TechEffect.caveExpertise)) chance *= 2;
    }
    if (research.knows(SkillId.geology) &&
        (type == vt_world.TileType.stone || type == vt_world.TileType.rockWall || type == vt_world.TileType.ore)) {
      chance += 0.1;
    }
    return chance.clamp(0.0, 0.95);
  }

  /// Zählt einen gewonnenen Rohstoff für die Meilensteine (Spieler und
  /// Drohnen).
  void _recordGathered(Resource resource) {
    recordStat(StatId.tilesMined);
    switch (resource) {
      case Resource.wood:
        recordStat(StatId.woodGathered);
      case Resource.stone:
        recordStat(StatId.stoneMined);
      case Resource.ore:
        recordStat(StatId.oreMined);
      default:
        break;
    }
  }

  /// Würfelt eine Probe aus; liefert `true`, wenn eine gefunden wurde.
  bool _rollSample(double chance) {
    if (chance <= 0 || _random.nextDouble() >= chance) return false;
    inventory.add(Resource.sample, 1);
    return true;
  }

  /// Ob der Spieler nah genug an einem Forschungsterminal steht.
  bool get isNearTerminal => _isNearBuildingType(BuildingType.terminal, 3);

  /// Wandelt alle mitgebrachten Proben in Forschungspunkte um. Rückgabe: Zahl der Proben.
  int analyzeSamples() {
    if (!isNearTerminal) {
      feedbackMessage.value = 'Proben analysiert man am Forschungsterminal.';
      return 0;
    }
    final count = inventory.count(Resource.sample);
    if (count == 0) {
      feedbackMessage.value = 'Keine Proben dabei — sie fallen beim Abbau und Ernten an.';
      return 0;
    }
    inventory.remove(Resource.sample, count);
    final earned = research.creditSamples(count);
    tutorial.analyzed = true;
    feedbackMessage.value = '$count Proben analysiert: +$earned Forschungspunkte.';
    return count;
  }

  /// Erforscht [id] am Terminal, falls Voraussetzungen, Meilenstein und
  /// Punkte reichen; sonst eine Meldung, was fehlt.
  bool researchTech(TechId id) {
    final tech = techFor(id);
    if (!isNearTerminal) {
      feedbackMessage.value = 'Forschen kannst du nur am Forschungsterminal.';
      return false;
    }
    switch (research.status(id)) {
      case TechStatus.researched:
        feedbackMessage.value = '„${tech.name}“ ist schon erforscht.';
        return false;
      case TechStatus.locked:
        final missing = tech.prerequisites
            .where((pre) => !research.isResearched(pre))
            .map((pre) => techFor(pre).name)
            .join(', ');
        feedbackMessage.value = 'Erst erforschen: $missing.';
        return false;
      case TechStatus.needsLab:
        feedbackMessage.value =
            '„${tech.name}“ braucht ein besseres Labor: Stufe ${tech.labLevel} '
            '(${labStageFor(tech.labLevel).name}). Bau das Terminal aus.';
        return false;
      case TechStatus.needsMilestone:
        final milestone = tech.milestone;
        feedbackMessage.value =
            'Noch nicht so weit: ${milestone.label} '
            '${research.stat(milestone.stat)}/${milestone.target}.';
        return false;
      case TechStatus.needsPoints:
        feedbackMessage.value =
            'Zu wenig Forschungspunkte: ${research.points}/${tech.researchCost}.';
        return false;
      case TechStatus.ready:
        final terminal = _nearestBuilding(BuildingType.terminal, 3);
        if (tech.labLevel >= 2 && (terminal == null || !isPowered(terminal, type: BuildingType.terminal))) {
          feedbackMessage.value = 'Das Labor hat keinen Strom — ohne Strom keine Forschung ab Akt 2.';
          return false;
        }
        research.research(id);
        feedbackMessage.value = 'Erforscht: ${tech.name}! ${unlockSummary(id)}';
        return true;
    }
  }

  /// Die nächste Laborstufe, oder `null`, wenn das Terminal fertig
  /// ausgebaut ist.
  LabStage? get nextLabStage => research.labLevel >= maxLabLevel ? null : labStageFor(research.labLevel + 1);

  /// Warum das Terminal gerade nicht ausgebaut werden kann, oder `null`.
  String? labUpgradeBlocker(({int x, int y}) terminal) {
    final next = nextLabStage;
    if (next == null) return 'Voll ausgebaut';
    if (next.needsPower && !isPowered(terminal, type: BuildingType.terminal)) {
      return 'Braucht Strom — bau einen Generator in der Nähe (Reichweite $generatorRange).';
    }
    final supply = supplyAt(terminal, BuildingType.terminal);
    if (!supply.hasAll(next.upgradeCost)) return 'Es fehlt: ${missingText(next.upgradeCost, supply)}';
    return null;
  }

  /// Baut das Forschungsterminal eine Stufe aus (Feedback 28.11.2026:
  /// „Forschungsgebäude ausbauen“). Material aus Rucksack und Lagern in
  /// Reichweite, ab Stufe 2 mit Strom.
  bool upgradeLab() {
    final terminal = _nearestBuilding(BuildingType.terminal, 3);
    if (terminal == null) {
      feedbackMessage.value = 'Ausbauen kannst du das Labor nur am Forschungsterminal.';
      return false;
    }
    final next = nextLabStage;
    final blocker = labUpgradeBlocker(terminal);
    if (next == null || blocker != null) {
      feedbackMessage.value = blocker;
      return false;
    }
    supplyAt(terminal, BuildingType.terminal).take(next.upgradeCost);
    research.labLevel = next.level;
    feedbackMessage.value = 'Ausgebaut: ${next.name}! Techs aus Akt ${next.level} sind jetzt erforschbar.';
    return true;
  }

  /// Kurzer Satz, was eine Tech freischaltet.
  String unlockSummary(TechId id) {
    final tech = techFor(id);
    final parts = <String>[
      for (final type in tech.unlocksBuildings) buildingDefinitionFor(type).name,
      for (final recipeId in tech.unlocksRecipes) 'Rezept ${recipeById(recipeId).name}',
      for (final effect in tech.effects)
        ?switch (effect) {
          TechEffect.farmDrones => 'Drohnenauftrag Feldarbeit',
          TechEffect.haulDrones => 'Drohnenauftrag Transport',
          TechEffect.largerHubs => '${VoidTraderDrones.largeHubCapacity} Drohnen je Hub',
          _ => null,
        },
    ];
    if (parts.isEmpty) return tech.description;
    return 'Neu: ${parts.join(', ')}.';
  }

  void learnSkill(SkillId skill) {
    if (!research.learn(skill)) return;
    feedbackMessage.value = 'Gelernt: ${skill.label}.';
    hudTick.value++;
  }

  /// Öffnet oder schließt den Tech-Tree (Taste K).
  void toggleTechTree() => showTechTree.value = !showTechTree.value;

  /// Zeigt eine Dialogzeile für einige Sekunden.
  void say(DialogLine line, {double seconds = 7}) {
    dialog.value = line;
    _dialogRemaining = seconds;
  }

  void _tickDialog(double dt) {
    if (dialog.value == null) return;
    _dialogRemaining -= dt;
    if (_dialogRemaining <= 0) dialog.value = null;
  }

  /// Gespräch mit einem Bewohner: offenen Auftrag abgeben, falls möglich,
  /// sonst sagen, was gebraucht wird.
  void talkTo(NpcComponent component) {
    final villager = component.villager;
    if (villager == null) return;
    tutorial.talkedTo.add(villager.id);
    final quest = quests.currentFor(villager.id, currentDay);
    if (quest == null) {
      final chainDone = quests.completedFor(villager.id) >= (questChains[villager.id]?.length ?? 0);
      say(
        DialogLine(
          speaker: '${villager.name} · ${villager.role}',
          text: villager.greeting,
          hint: chainDone
              ? 'Für dich hat ${villager.name} gerade nichts zu tun.'
              : 'Morgen hat ${villager.name} wieder einen Auftrag.',
        ),
      );
      return;
    }

    final result = quests.turnIn(villager.id, currentDay, inventory);
    if (result == QuestTurnIn.completed) {
      research.points += quest.rewardPoints;
      recordStat(StatId.questsCompleted);
      say(
        DialogLine(
          speaker: '${villager.name} · ${quest.title}',
          text: quest.thanks,
          hint: 'Belohnung: ${rewardText(quest)}',
        ),
      );
      feedbackMessage.value = 'Auftrag „${quest.title}“ erledigt: ${rewardText(quest)}.';
      return;
    }

    say(
      DialogLine(
        speaker: '${villager.name} · ${quest.title}',
        text: quest.request,
        hint: 'Gesucht: ${wantsText(quest.wants)} · Belohnung: ${rewardText(quest)}',
      ),
    );
  }

  /// „3 Holz (2/3)“ für jede gewünschte Ressource.
  String wantsText(Map<Resource, int> wants) => wants.entries
      .map(
        (e) =>
            '${e.value} ${VoidTraderGame.resourceLabel(e.key)} '
            '(${inventory.count(e.key)}/${e.value})',
      )
      .join(', ');

  String rewardText(QuestDefinition quest) => [
    if (quest.rewardCredits > 0) '${quest.rewardCredits} Credits',
    if (quest.rewardSamples > 0) '${quest.rewardSamples} Proben',
    if (quest.rewardPoints > 0) '${quest.rewardPoints} FP',
  ].join(', ');

  /// Bewohner direkt vor oder neben dem Spieler (für Taste E).
  NpcComponent? villagerNearPlayer() {
    final here = _worldTileFor(player.position);
    final faced = _worldTileFor(_facedTilePosition());
    final inFront = npcComponentAt(faced.x, faced.y);
    if (inFront != null) return inFront;
    for (final component in npcComponents) {
      if (component.hidden) continue;
      final tile = _worldTileFor(component.position);
      if ((tile.x - here.x).abs() <= 1 && (tile.y - here.y).abs() <= 1) return component;
    }
    return null;
  }

  /// Anker des nächsten Gebäudes vom Typ [type] höchstens [range] Kacheln
  /// vom Spieler entfernt, oder `null`.
  ({int x, int y})? _nearestBuilding(BuildingType type, int range) {
    final z = currentZLevel.value;
    final here = _worldTileFor(player.position);
    ({int x, int y})? best;
    var bestDistance = range + 1;
    for (final building in simulationWorld.buildingsOn(z)) {
      if (building.type != type) continue;
      final distance = _distanceToFootprint(here, (x: building.x, y: building.y), type);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = (x: building.x, y: building.y);
      }
    }
    return best;
  }

  /// Ob der Spieler höchstens [range] Kacheln von einem Gebäude des Typs
  /// [type] entfernt steht (gemessen zur nächsten Kachel der Grundfläche).
  bool _isNearBuildingType(BuildingType type, int range, {bool ownedOnly = false}) {
    final z = currentZLevel.value;
    final here = _worldTileFor(player.position);
    for (final building in simulationWorld.buildingsOn(z)) {
      if (building.type != type) continue;
      if (ownedOnly && !ownedBuildings.contains((x: building.x, y: building.y, z: z))) continue;
      if (_distanceToFootprint(here, (x: building.x, y: building.y), type) <= range) return true;
    }
    return false;
  }

  /// Schachbrett-Abstand von [tile] zur nächsten Kachel der Grundfläche.
  int _distanceToFootprint(({int x, int y}) tile, ({int x, int y}) anchor, BuildingType type) {
    final footprint = type.footprint;
    final dx = tile.x < anchor.x
        ? anchor.x - tile.x
        : (tile.x > anchor.x + footprint.width - 1 ? tile.x - (anchor.x + footprint.width - 1) : 0);
    final dy = tile.y < anchor.y
        ? anchor.y - tile.y
        : (tile.y > anchor.y + footprint.height - 1 ? tile.y - (anchor.y + footprint.height - 1) : 0);
    return math.max(dx, dy);
  }
}
