part of '../void_trader_game.dart';

/// Eine Schaltfläche im Gebäudemenü.
class BuildingAction {
  final String label;
  final String? detail;
  final bool enabled;
  final String? blockedReason;
  final void Function() run;

  const BuildingAction({
    required this.label,
    required this.run,
    this.detail,
    this.enabled = true,
    this.blockedReason,
  });
}

/// Inhalt des Gebäudemenüs, das sich beim Interagieren öffnet.
class BuildingPanelState {
  final String title;
  final List<String> info;
  final List<BuildingAction> actions;

  const BuildingPanelState({required this.title, this.info = const [], this.actions = const []});
}

/// Interaktion mit Gebäuden und Bewohnern (Konzept-Neustart 28.11.2026):
/// Klick mit der Hand oder Taste E öffnet ein Gebäudemenü mit allen
/// Aktionen, statt für jede Aktion ein eigenes Werkzeug zu brauchen.
extension VoidTraderInteraction on VoidTraderGame {
  /// Wie weit (Kacheln bis zur Grundfläche) man von einem Gebäude
  /// entfernt sein darf, um es zu benutzen.
  static const int interactionReach = 3;

  /// Interagiert mit dem, was unter [worldPosition] liegt: Bewohner
  /// ansprechen oder das Gebäudemenü öffnen. `false`, wenn dort nichts ist
  /// oder es zu weit weg ist.
  bool interactAt(Vector2 worldPosition) {
    final tile = _worldTileFor(worldPosition);
    final here = _worldTileFor(player.position);
    final villager = npcComponentAt(tile.x, tile.y);
    if (villager != null) {
      if (math.max((tile.x - here.x).abs(), (tile.y - here.y).abs()) > 2) {
        feedbackMessage.value = 'Zu weit weg — geh näher heran.';
        return false;
      }
      talkTo(villager);
      return true;
    }

    final z = currentZLevel.value;
    final type = simulationWorld.buildingAt(tile.x, tile.y, z);
    if (type == null) return false;
    final anchor = simulationWorld.buildingAnchorAt(tile.x, tile.y, z)!;
    if (_distanceToFootprint(here, anchor, type) > interactionReach) {
      feedbackMessage.value = 'Zu weit weg — geh näher heran.';
      return false;
    }
    openBuilding.value = anchor;
    return true;
  }

  /// Taste E: Bewohner in der Nähe ansprechen, sonst das Gebäude vor oder
  /// neben dem Spieler öffnen. `false`, wenn nichts in Reichweite ist.
  bool interactNearby() {
    final villager = villagerNearPlayer();
    if (villager != null) {
      talkTo(villager);
      return true;
    }
    final z = currentZLevel.value;
    final faced = _worldTileFor(_facedTilePosition());
    if (simulationWorld.buildingAt(faced.x, faced.y, z) != null) {
      return interactAt(_pixelForWorldTile(faced.x, faced.y));
    }
    final here = _worldTileFor(player.position);
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (simulationWorld.buildingAt(here.x + dx, here.y + dy, z) != null) {
          return interactAt(_pixelForWorldTile(here.x + dx, here.y + dy));
        }
      }
    }
    return false;
  }

  /// Schließt das Gebäudemenü, sobald sich der Spieler entfernt.
  void _closeDistantPanels() {
    final anchor = openBuilding.value;
    if (anchor == null) return;
    final z = currentZLevel.value;
    final type = simulationWorld.buildingAt(anchor.x, anchor.y, z);
    if (type == null ||
        _distanceToFootprint(_worldTileFor(player.position), anchor, type) > interactionReach + 2) {
      openBuilding.value = null;
    }
  }

  /// Inhalt des offenen Gebäudemenüs, oder `null`.
  BuildingPanelState? buildingPanel() {
    final anchor = openBuilding.value;
    if (anchor == null) return null;
    final z = currentZLevel.value;
    final type = simulationWorld.buildingAt(anchor.x, anchor.y, z);
    if (type == null) return null;
    final position = _pixelForWorldTile(anchor.x, anchor.y);
    final title = buildingDefinitionFor(type).name;

    switch (type) {
      case BuildingType.workbench:
      case BuildingType.smelter:
      case BuildingType.refinery:
        return BuildingPanelState(
          title: title,
          info: [
            ?_jobInfo(anchor),
            if (type != BuildingType.workbench)
              isPowered(anchor) ? 'Strom: ja (doppeltes Tempo)' : 'Strom: nein',
          ],
          actions: _recipeActions(type, position),
        );
      case BuildingType.shipyard:
        return BuildingPanelState(
          title: title,
          info: [
            isPowered(anchor) ? 'Strom: ja' : 'Strom: nein — ein Generator in der Nähe fehlt.',
            if (shipAssembled) 'Dein Schiff ist fertig.',
          ],
          actions: [
            ..._recipeActions(type, position),
            BuildingAction(
              label: 'Schiff montieren',
              detail: shipAssemblyCost.entries
                  .map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}')
                  .join(', '),
              enabled:
                  !shipAssembled &&
                  research.hasEffect(TechEffect.shipAssembly) &&
                  inventory.hasAll(shipAssemblyCost),
              blockedReason: shipAssembled
                  ? 'Schon fertig'
                  : !research.hasEffect(TechEffect.shipAssembly)
                  ? 'Erforschen: ${techFor(TechId.launchClearance).name}'
                  : 'Es fehlt: ${missingText(shipAssemblyCost)}',
              run: assembleShip,
            ),
          ],
        );
      case BuildingType.market:
        final sellValue = sellPrices.entries.fold<int>(
          0,
          (sum, e) => sum + inventory.count(e.key) * e.value,
        );
        final buyCost = localBuyBundle.entries.fold<int>(
          0,
          (sum, e) => sum + e.value * (localBuyPrices[e.key] ?? 0),
        );
        return BuildingPanelState(
          title: title,
          info: const ['Tamsin kauft Stein, Erz, Holz und Bauteile.'],
          actions: [
            BuildingAction(
              label: 'Alles verkaufen',
              detail: '$sellValue Credits',
              enabled: sellValue > 0,
              blockedReason: 'Nichts zu verkaufen',
              run: () => sellAllAt(position),
            ),
            BuildingAction(
              label: 'Vorräte kaufen',
              detail: '4 Stein, 4 Holz für $buyCost Credits',
              enabled: inventory.has(Resource.credits, buyCost),
              blockedReason: 'Nicht genug Credits',
              run: () => buyLocalSuppliesAt(position),
            ),
          ],
        );
      case BuildingType.workshop:
        return BuildingPanelState(
          title: title,
          info: const ['Okan zahlt für eine Schicht in der Werkstatt.'],
          actions: [
            BuildingAction(
              label: 'Schicht arbeiten',
              detail: '+$workshopWagePerShift Credits, ${VoidTraderDailyLife.shiftCost.round()} Ausdauer',
              enabled: _workCooldownRemaining <= 0,
              blockedReason: 'Pause: noch ${_workCooldownRemaining.ceil()} s',
              run: () => workAt(position),
            ),
          ],
        );
      case BuildingType.landingPad:
        final owned = ownedBuildings.contains((x: anchor.x, y: anchor.y, z: z));
        return BuildingPanelState(
          title: owned ? 'Eigenes Landepad' : 'Dorf-Landepad',
          info: [
            'Schiffsfracht: ${ship.cargoUsed}/${Ship.cargoCapacity}, Treibstoff ${ship.cargo.count(Resource.fuel)}',
            if (owned && shipAssembled && !launched) 'Dein Schiff steht startbereit.',
          ],
          actions: [
            BuildingAction(label: 'Fracht laden', run: () => loadCargoAt(position)),
            BuildingAction(label: 'Fracht entladen', run: () => unloadCargoAt(position)),
            if (owned)
              BuildingAction(
                label: launched ? 'Systemkarte öffnen' : 'Schiff starten',
                enabled: shipAssembled,
                blockedReason: 'Noch kein Schiff — es entsteht in der Werft.',
                run: launched ? () => showSystemMap.value = true : launchShip,
              ),
          ],
        );
      case BuildingType.hut:
        return BuildingPanelState(
          title: 'Deine Hütte',
          info: ['Ausdauer ${stamina.value.round()}/${Stamina.max.round()}'],
          actions: [BuildingAction(label: 'Schlafen bis 6 Uhr', run: sleep)],
        );
      case BuildingType.terminal:
        final samples = inventory.count(Resource.sample);
        return BuildingPanelState(
          title: title,
          info: [
            'Forschungspunkte: ${research.points}',
            'Erforscht: ${research.researched.length}/${TechId.values.length}',
          ],
          actions: [
            BuildingAction(
              label: 'Proben analysieren',
              detail: '$samples Proben → $samples FP',
              enabled: samples > 0,
              blockedReason: 'Keine Proben dabei',
              run: analyzeSamples,
            ),
            BuildingAction(label: 'Tech-Tree öffnen', detail: 'Taste K', run: () => showTechTree.value = true),
          ],
        );
      case BuildingType.noticeBoard:
        final open = quests.openQuests(currentDay);
        return BuildingPanelState(
          title: title,
          info: [
            if (open.isEmpty) 'Heute keine offenen Aufträge — morgen wieder vorbeischauen.',
            for (final quest in open)
              '${_villagerName(quest.giverId)}: ${quest.title} — ${wantsText(quest.wants)}',
            'Ansehen im Dorf: ${quests.reputation}',
          ],
        );
      case BuildingType.house:
        final owners = [
          for (final villager in vt_world.villagers)
            if (vt_world.villageSpots[villager.home] == (x: anchor.x + 1, y: anchor.y + 3)) villager.name,
        ];
        return BuildingPanelState(
          title: title,
          info: [owners.isEmpty ? 'Steht leer.' : 'Hier wohnen ${owners.join(' und ')}.'],
        );
      case BuildingType.wreck:
        return const BuildingPanelState(
          title: 'Shuttle-Wrack',
          info: [
            'Dein Shuttle. Der Antrieb ist zerstört, die Hülle aufgerissen.',
            'Jun meint, ein neues Schiff ließe sich bauen — mit Werft und viel Arbeit.',
          ],
        );
      case BuildingType.miningDrone:
        final drone = drones[(x: anchor.x, y: anchor.y, z: z)];
        return BuildingPanelState(
          title: title,
          info: [
            if (drone != null) 'Status: ${VoidTraderGame.droneStatusLabel(drone.status)}',
            isPowered(anchor) ? 'Strom: ja' : 'Strom: nein — ohne Generator steht die Drohne still.',
          ],
        );
      case BuildingType.generator:
        return const BuildingPanelState(
          title: 'Generator',
          info: ['Versorgt Gebäude im Umkreis von 10 Kacheln mit Strom.'],
        );
      case BuildingType.well:
      case BuildingType.wall:
      case BuildingType.storage:
      case BuildingType.fence:
      case BuildingType.ladder:
      case BuildingType.pump:
        return BuildingPanelState(title: title);
    }
  }

  String? _jobInfo(({int x, int y}) anchor) {
    final job = productionJobs[anchor];
    if (job == null) return null;
    return 'In Arbeit: ${job.recipe.name} — ${(job.progress * 100).round()} %';
  }

  List<BuildingAction> _recipeActions(BuildingType station, Vector2 position) => [
    for (final recipe in recipesFor(station))
      BuildingAction(
        label: recipe.name,
        detail:
            '${recipe.input.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(' + ')}'
            ' → ${recipe.outputAmount} ${VoidTraderGame.resourceLabel(recipe.output)}',
        enabled: research.isRecipeUnlocked(recipe.id) && inventory.hasAll(recipe.input),
        blockedReason: !research.isRecipeUnlocked(recipe.id)
            ? 'Erforschen: ${techFor(techUnlockingRecipe(recipe.id)!).name}'
            : 'Es fehlt: ${missingText(recipe.input)}',
        run: () => craftRecipeAt(position, recipe.id),
      ),
  ];

  String _villagerName(String id) =>
      vt_world.villagers.firstWhere((v) => v.id == id, orElse: () => vt_world.villagers.first).name;
}
