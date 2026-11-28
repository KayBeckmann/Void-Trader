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
          'Erkenntnis: ${tech.milestone.label} — „${tech.name}“ ist am '
          'Forschungsterminal erforschbar (+${ResearchState.milestoneBonusPoints} FP).';
    }
  }

  /// Chance auf eine Probe beim Abbau eines Tiles. Unter Tage ist die Chance
  /// höher, mit Höhlenkunde noch einmal doppelt so hoch.
  double sampleChanceFor(vt_world.TileType type, int z) {
    final underground = z < vt_world.ZLevel.surface;
    var chance = switch (type) {
      vt_world.TileType.ore => 0.4,
      vt_world.TileType.stone || vt_world.TileType.rockWall => 0.15,
      vt_world.TileType.forest => 0.06,
      _ => 0.0,
    };
    if (underground) {
      chance *= 1.5;
      if (research.hasEffect(TechEffect.caveExpertise)) chance *= 2;
    }
    return chance.clamp(0.0, 0.95);
  }

  /// Würfelt eine Probe aus; liefert `true`, wenn eine gefunden wurde.
  bool _rollSample(double chance) {
    if (chance <= 0 || _random.nextDouble() >= chance) return false;
    inventory.add(Resource.sample, 1);
    return true;
  }

  /// Ob der Spieler nah genug an einem Forschungsterminal steht.
  bool get isNearTerminal => _isNearBuildingType(BuildingType.terminal, 3);

  /// Wandelt alle mitgebrachten Proben in Forschungspunkte um (1 : 1).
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
    research.points += count;
    tutorial.analyzed = true;
    feedbackMessage.value = '$count Proben analysiert: +$count Forschungspunkte.';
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
        research.research(id);
        feedbackMessage.value = 'Erforscht: ${tech.name}! ${unlockSummary(id)}';
        return true;
    }
  }

  /// Kurzer Satz, was eine Tech freischaltet.
  String unlockSummary(TechId id) {
    final tech = techFor(id);
    final parts = <String>[
      for (final type in tech.unlocksBuildings) buildingDefinitionFor(type).name,
      for (final recipeId in tech.unlocksRecipes) 'Rezept ${recipeById(recipeId).name}',
    ];
    if (parts.isEmpty) return tech.description;
    return 'Neu: ${parts.join(', ')}.';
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
