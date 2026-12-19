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
    if (_isAdminTile(tile)) {
      final near = colonyFigureNearPlayer;
      if (near == null) {
        feedbackMessage.value = 'Zu weit weg — geh näher heran.';
        return false;
      }
      talkToColonyFigure(near.record, near.role);
      return true;
    }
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
    final figure = colonyFigureNearPlayer;
    if (figure != null) {
      talkToColonyFigure(figure.record, figure.role);
      return true;
    }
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
        return BuildingPanelState(
          title: title,
          info: [_supplyInfo(anchor, type)],
          actions: _recipeActions(type, position),
        );
      case BuildingType.smelter:
      case BuildingType.refinery:
      case BuildingType.charcoalKiln:
        final layer = _site.productionLayers[z];
        final job = layer?.jobs[anchor];
        final auto = layer?.autoProduction[anchor];
        final range = supplyRange(anchor, type, z: z);
        return BuildingPanelState(
          title: title,
          info: [
            ?_jobInfo(job),
            if (type == BuildingType.charcoalKiln)
              'Verschwelt Holz zu Kohle — ohne Strom.'
            else
              _powerInfo(anchor, type, 'mit vollem Strom doppeltes Tempo'),
            _supplyInfo(anchor, type),
            if (research.isResearched(TechId.gripper))
              'Greifer: lagert wartende Chargen automatisch ein.'
            else
              'Fertige Ware geht ins nächste Lager in Reichweite.',
            if (range > storageRange) 'Förderband aktiv · $range Kacheln',
          ],
          actions: [
            if (job != null && job.awaitingPickup)
              BuildingAction(
                label: 'Abholen',
                detail:
                    '${job.recipe.outputAmount} ${VoidTraderGame.resourceLabel(job.recipe.output)} '
                    '— kein Lager mit Platz',
                run: () => collectProduction(anchor),
              ),
            ..._recipeActions(type, position),
            for (final recipe in recipesFor(type))
              if (research.isRecipeUnlocked(recipe.id))
                BuildingAction(
                  label: auto == recipe.id ? 'Dauerbetrieb: an' : 'Dauerbetrieb: ${recipe.name}',
                  detail: auto == recipe.id
                      ? 'Läuft, solange die Lager genug haben · Klick: aus'
                      : 'Immer wieder herstellen, Material nur aus Lagern',
                  run: () => toggleAutoProduction(anchor, recipe.id),
                ),
          ],
        );
      case BuildingType.shipyard:
        return BuildingPanelState(
          title: title,
          info: [
            _powerInfo(anchor, type, 'nötig für Schiffsteile'),
            _supplyInfo(anchor, type),
            if (shipAssembled) 'Dein Schiff ist fertig.',
            if (freighters.isNotEmpty) 'Transporter: ${freighters.length}, davon frei: ${freighters.where((f) => f.outpostId == null).length}',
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
                  supplyAt(anchor, type).hasAll(shipAssemblyCost),
              blockedReason: shipAssembled
                  ? 'Schon fertig'
                  : !research.hasEffect(TechEffect.shipAssembly)
                  ? 'Erforschen: ${techFor(TechId.launchClearance).name}'
                  : 'Es fehlt: ${missingText(shipAssemblyCost, supplyAt(anchor, type))}',
              run: assembleShip,
            ),
            BuildingAction(
              label: 'Transporter bauen',
              detail: freighterBuildCost.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', '),
              enabled: research.hasEffect(TechEffect.shipAssembly) && supplyAt(anchor, type).hasAll(freighterBuildCost),
              blockedReason: !research.hasEffect(TechEffect.shipAssembly)
                  ? 'Erforschen: ${techFor(TechId.launchClearance).name}'
                  : 'Es fehlt: ${missingText(freighterBuildCost, supplyAt(anchor, type))}',
              run: () => buildFreighter(anchor),
            ),
            BuildingAction(
              label: 'Schiff ausrüsten und Module bauen',
              detail: 'Rumpf, Slots, Modullager',
              enabled: shipAssembled,
              blockedReason: 'Erst das Schiff montieren',
              run: () => showOutfitter.value = true,
            ),
          ],
        );
      case BuildingType.market when colonyMarket != null:
        return _colonyMarketPanel(colonyMarket!);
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
          info: const ['Tamsin kauft Stein, Erz, Holz und Bauteile — aus deinem Rucksack.'],
          actions: [
            BuildingAction(
              label: 'Alles verkaufen',
              detail: '${sellValue + research.marketBonus(sellValue)} Credits',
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
        if (onExpedition && !owned) {
          return BuildingPanelState(
            title: 'Landeplatz deines Schiffs',
            info: ['Schiffsfracht: ${ship.cargoUsed}/${ship.cargoCapacity}, Treibstoff ${ship.cargo.count(Resource.fuel)}'],
            actions: [
              BuildingAction(label: 'Rucksack in den Frachtraum', run: loadBackpackIntoShip),
              BuildingAction(label: 'Fracht entladen', run: () => unloadCargoAt(position)),
              BuildingAction(label: 'Abheben', run: takeOffFromExpedition),
            ],
          );
        }
        // Transporter: am Außenposten die zugewiesenen, zuhause alle.
        final zone = expedition;
        final serving = !owned ? const <Freighter>[] : zone != null ? freightersOf(zone.body.id) : freighters;
        return BuildingPanelState(
          title: zone != null ? 'Landepad des Außenpostens' : owned ? 'Eigenes Landepad' : 'Dorf-Landepad',
          info: [
            if (zone == null) 'Schiffsfracht: ${ship.cargoUsed}/${ship.cargoCapacity}, Treibstoff ${ship.cargo.count(Resource.fuel)}',
            if (owned && shipAssembled && zone == null) 'Dein Schiff steht startbereit.',
            if (owned && zone != null) 'Transporter holen hier ab, was in den Lagern in Reichweite $storageRange liegt.',
            if (owned && zone == null && freighters.isNotEmpty) 'Transporter liefern in die Lager in Reichweite $storageRange.',
            for (final f in serving) 'Transporter ${f.id}: ${freighterStatus(f)}',
          ],
          actions: [
            if (owned && zone != null) ...[
              BuildingAction(
                label: 'Transporter anfordern',
                enabled: freighters.any((f) => f.outpostId == null),
                blockedReason: freighters.isEmpty ? 'Erst einen Transporter in der Werft bauen' : 'Kein freier Transporter',
                run: assignFreighterHere,
              ),
              if (serving.isNotEmpty) BuildingAction(label: 'Einen Transporter abziehen', run: () => releaseFreighter(serving.last)),
            ],
            BuildingAction(label: 'Fracht laden', run: () => loadCargoAt(position)),
            BuildingAction(label: 'Fracht entladen', run: () => unloadCargoAt(position)),
            if (owned && zone == null)
              BuildingAction(
                label: 'Schiff starten',
                enabled: shipAssembled,
                blockedReason: 'Noch kein Schiff — es entsteht in der Werft.',
                run: launchShip,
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
        final next = nextLabStage;
        final blocker = labUpgradeBlocker(anchor);
        return BuildingPanelState(
          title: labStageFor(research.labLevel).name,
          info: [
            'Laborstufe ${research.labLevel}/$maxLabLevel — erforscht Techs bis Akt ${research.labLevel}',
            'Forschungspunkte: ${research.points}',
            'Erforscht: ${research.researched.length}/${TechId.values.length}',
            if (research.labLevel >= 2 || (next?.needsPower ?? false))
              _powerInfo(anchor, type, 'nötig für Ausbau und Forschung ab Akt 2'),
          ],
          actions: [
            if (next != null)
              BuildingAction(
                label: 'Ausbauen: ${next.name}',
                detail:
                    '${next.upgradeCost.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', ')}'
                    '${next.needsPower ? ' · braucht Strom' : ''}',
                enabled: blocker == null,
                blockedReason: blocker,
                run: upgradeLab,
              ),
            BuildingAction(
              label: 'Proben analysieren',
              detail: '$samples Proben → ${research.sampleValue(samples)} FP',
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
        final zone = expedition;
        if (zone != null) {
          return BuildingPanelState(
            title: 'Fundstück',
            info: [_cacheLooted ? 'Schon durchsucht.' : 'Ein altes Wrack — vielleicht ist noch etwas Brauchbares darin.'],
            actions: [
              if (!_cacheLooted)
                BuildingAction(
                  label: 'Durchsuchen',
                  run: () => _lootExpeditionCache(SpaceSite(id: zone.siteId, name: 'Fundstück auf ${zone.body.name}', kind: SiteKind.wreck, x: 0, y: 0)),
                ),
            ],
          );
        }
        return const BuildingPanelState(
          title: 'Shuttle-Wrack',
          info: [
            'Dein Shuttle. Der Antrieb ist zerstört, die Hülle aufgerissen.',
            'Jun meint, ein neues Schiff ließe sich bauen — mit Werft und viel Arbeit.',
          ],
        );
      case BuildingType.droneHub:
        return _droneHubPanel(anchor, z, title);
      case BuildingType.storage:
        return _storagePanel(anchor, z, title);
      case BuildingType.generator:
        return _generatorPanel(anchor, z, title);
      case BuildingType.reactor:
      case BuildingType.fusionReactor:
        return _reactorPanel(anchor, z, title, type);
      case BuildingType.ancientRuin:
        final explored = expedition != null && exploredRuins.contains(expedition!.body.id);
        return BuildingPanelState(
          title: title,
          info: [
            explored
                ? 'Erforscht. Die Fragmente adaptierst du am Terminal im Zweig „Altertum“.'
                : 'Verfallene Bauten einer früheren Zivilisation — vielleicht steckt noch Wissen darin.',
            'Gefundene Fragmente: ${research.stat(StatId.ancientFragments)}',
          ],
          actions: [if (!explored) BuildingAction(label: 'Erforschen', run: exploreAncientRuin)],
        );
      case BuildingType.orbitalDepot:
        return BuildingPanelState(
          title: title,
          info: [
            'Im Orbit über der Kolonie tauscht das Schiff Fracht mit den Lagern, ohne zu landen:',
            'Fracht abladen geht in die Lager der Kolonie, Exportware über der Reserve kommt an Bord.',
          ],
        );
      case BuildingType.heater:
      case BuildingType.airFilter:
      case BuildingType.waterPurifier:
      case BuildingType.hydroponics:
      case BuildingType.infirmary:
        return BuildingPanelState(
          title: title,
          info: [
            _powerInfo(anchor, type, 'arbeitet nur mit Strom'),
            switch (type) {
              BuildingType.heater => 'Wärme für ${ColonyBalance.lifeSupportPerBuilding} Siedler — auf Eiswelten ab Stufe Siedlung nötig.',
              BuildingType.airFilter => 'Saubere Luft für ${ColonyBalance.lifeSupportPerBuilding} Siedler — auf Vulkanwelten ab Stufe Siedlung nötig.',
              BuildingType.waterPurifier => 'Wasser für ${ColonyBalance.purifierWater} weitere Siedler.',
              BuildingType.hydroponics => 'Liefert jeden Tag ${ColonyBalance.hydroponicsFood} Nahrung ins Hauptlager.',
              _ => 'Betreut ${ColonyBalance.infirmaryCapacity} Siedler: weniger Krankheit, schnellere Genesung.',
            },
          ],
        );
      case BuildingType.solarPanel:
      case BuildingType.windTurbine:
      case BuildingType.waterWheel:
        final output = renewableOutput(type, anchor, z);
        return BuildingPanelState(
          title: title,
          info: [
            'Liefert gerade ${output.toStringAsFixed(1)} Strom (bis ${powerOutput[type]!.round()}'
                '${type == BuildingType.windTurbine ? ', bei Sturm das Doppelte' : ''}).',
            switch (type) {
              BuildingType.solarPanel => 'Nur bei Tag und an der Oberfläche.',
              BuildingType.windTurbine => 'Je mehr Wind, desto mehr Strom.',
              _ => 'Gleichmäßig, solange Wasser daneben fließt.',
            },
            'Verbindet Gebäude im Umkreis von $generatorRange Kacheln mit dem Netz.',
            networkSummary(anchor, z: z),
          ],
        );
      case BuildingType.battery:
        final charge = batteries[(x: anchor.x, y: anchor.y, z: z)] ?? 0;
        return BuildingPanelState(
          title: title,
          info: [
            'Ladung: ${(charge / batteryCapacity * 100).round()} %',
            'Speichert Überschuss und gibt ihn ab, wenn die Kraftwerke nicht reichen.',
            networkSummary(anchor, z: z),
          ],
        );
      case BuildingType.elevator:
        final key = (x: anchor.x, y: anchor.y, z: z);
        final sources = elevatorSources(key);
        final waiting = sources.fold(0, (sum, s) => sum + s.items.bulkUnits);
        return BuildingPanelState(
          title: title,
          info: [
            _powerInfo(anchor, type, 'hebt bis zu ${VoidTraderPower.elevatorUnitsPerSecond.round()} Einheiten pro Sekunde'),
            sources.isEmpty
                ? 'Unten am Schacht steht noch kein Lager (Umkreis $storageRange).'
                : '${sources.length} Lager unten am Schacht, $waiting Einheiten warten.',
            storagesInRange(anchor, type).isEmpty
                ? 'Hier oben fehlt ein Lager in Reichweite — wohin mit dem Material?'
                : 'Liefert ins nächste Lager hier oben.',
            'Führt Strom den Schacht hinunter: Gebäude unten im Umkreis $storageRange sind am Netz.',
          ],
        );
      case BuildingType.pump:
        return BuildingPanelState(
          title: title,
          info: [
            'Pumpt Wasser im Umkreis von $pumpRange Kacheln ab.',
            _findFloodedTileNear(anchor, z) != null ? 'Pumpt gerade.' : 'Alles trocken.',
          ],
        );
      case BuildingType.cable:
        return BuildingPanelState(
          title: title,
          info: [
            networkSummary(anchor, z: z),
            'Verbindet Gebäude und Kabel direkt daneben mit diesem Netz.',
          ],
        );
      case BuildingType.well:
      case BuildingType.wall:
      case BuildingType.fence:
      case BuildingType.ladder:
        return BuildingPanelState(title: title);
    }
  }

  BuildingPanelState _droneHubPanel(({int x, int y}) anchor, int z, String title) {
    final hub = (x: anchor.x, y: anchor.y, z: z);
    final own = dronesOf(hub);
    final supply = supplyAt(anchor, BuildingType.droneHub);
    final full = own.length >= droneHubCapacity;
    return BuildingPanelState(
      title: title,
      info: [
        _powerInfo(anchor, BuildingType.droneHub, 'Reichweite $droneHubRange Kacheln'),
        'Drohnen: ${own.length}/$droneHubCapacity · Klick auf eine Drohne wechselt den Auftrag.',
        if (storagesInRange(anchor, BuildingType.droneHub, range: droneHubRange).isEmpty)
          'Kein Lager in Reichweite — die Drohnen wissen nicht, wohin mit dem Ertrag.',
      ],
      actions: [
        for (final drone in own)
          BuildingAction(
            label: 'Drohne ${drone.id}: ${VoidTraderDrones.droneJobLabel(drone.job)}',
            detail:
                '${VoidTraderDrones.droneStateLabel(drone)} · Energie ${(drone.energy * 100).round()} %'
                '${drone.isCarrying ? ' · trägt ${drone.cargo.bulkUnits}' : ''}',
            enabled: availableDroneJobs.length > 1,
            blockedReason: '${VoidTraderDrones.droneStateLabel(drone)} · weitere Aufträge mit Agrartechnik und Logistik',
            run: () => cycleDroneJob(drone),
          ),
        BuildingAction(
          label: 'Drohne bauen',
          detail: droneBuildCost.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', '),
          enabled: !full && supply.hasAll(droneBuildCost),
          blockedReason: full ? 'Hub voll' : 'Es fehlt: ${missingText(droneBuildCost, supply)}',
          run: () => buildDroneAt(hub),
        ),
      ],
    );
  }

  BuildingPanelState _storagePanel(({int x, int y}) anchor, int z, String title) {
    final key = (x: anchor.x, y: anchor.y, z: z);
    final storage = storages[key];
    if (storage == null) return BuildingPanelState(title: title);
    final contents = storage.items.snapshot.entries.where((e) => e.value > 0).toList();
    final food = inventory.count(Resource.food);
    return BuildingPanelState(
      title: storage.central ? 'Hauptlager' : title,
      info: [
        'Belegt: ${storage.items.bulkUnits}/$storageCapacity · Rucksack: ${inventory.bulkUnits}/$backpackCapacity',
        'Gebäude im Umkreis von $storageRange Kacheln nehmen Material direkt von hier.',
        contents.isEmpty
            ? 'Leer.'
            : contents.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(' · '),
      ],
      actions: [
        BuildingAction(
          label: 'Alles einlagern',
          detail: 'Außer Nahrung, Proben und Credits',
          run: () => depositToStorage(key),
        ),
        if (food > 0)
          BuildingAction(
            label: 'Nahrung einlagern',
            detail: '$food Nahrung',
            run: () => depositToStorage(key, only: Resource.food),
          ),
        for (final entry in contents)
          BuildingAction(
            label: 'Nehmen: ${VoidTraderGame.resourceLabel(entry.key)}',
            detail: '${entry.value} im Lager · bis zu 10',
            enabled: backpackFree > 0,
            blockedReason: 'Rucksack voll',
            run: () => takeFromStorage(key, entry.key),
          ),
        if (!storage.central)
          BuildingAction(
            label: 'Zum Hauptlager machen',
            detail: 'Transportdrohnen bringen alles hierher',
            run: () => setCentralStorage(key),
          ),
      ],
    );
  }

  BuildingPanelState _generatorPanel(({int x, int y}) anchor, int z, String title) {
    final key = (x: anchor.x, y: anchor.y, z: z);
    final state = generators.putIfAbsent(key, GeneratorState.new);
    final fuelInRange = supplyAt(anchor, BuildingType.generator, withBackpack: false, z: z);
    String stock(Resource r) => '${fuelInRange.count(r)} ${VoidTraderGame.resourceLabel(r)}';
    return BuildingPanelState(
      title: title,
      info: [
        state.fuelSeconds > 0
            ? 'Brennt: ${VoidTraderGame.resourceLabel(state.burning ?? Resource.wood)}, noch ${state.fuelSeconds.ceil()} s'
            : 'Kein Brennstoff im Ofen.',
        'In Lagern in Reichweite: ${stock(Resource.coal)}, ${stock(Resource.wood)}'
            '${state.burnFuel ? ', ${stock(Resource.fuel)}' : ''}',
        'Holz brennt ${fuelBurnSeconds[Resource.wood]!.round()} s, Kohle ${fuelBurnSeconds[Resource.coal]!.round()} s, '
            'Treibstoff ${fuelBurnSeconds[Resource.fuel]!.round()} s · läuft nur bei Bedarf.',
        networkSummary(anchor, z: z),
      ],
      actions: [
        BuildingAction(label: 'Nachlegen', detail: 'Eine Einheit aus dem Rucksack', run: () => feedGenerator(key)),
        BuildingAction(
          label: state.burnFuel ? 'Treibstoff verbrennen: an' : 'Treibstoff verbrennen: aus',
          detail: state.burnFuel ? 'Bester Brennstoff — fehlt dann aber fürs Schiff' : 'Nur Kohle und Holz',
          run: () => state.burnFuel = !state.burnFuel,
        ),
      ],
    );
  }

  /// Kolonie-Markt (Etappe 6): Exporte und Importe der Händler,
  /// Handelsroute der Kolonie-Transporter, Lieferquote.
  BuildingPanelState _colonyMarketPanel(ColonyMarketState market) {
    final percent = (market.routeProgress * 100).round();
    return BuildingPanelState(
      title: 'Kolonie-Markt ${market.name}',
      info: [
        'Spezialität: ${VoidTraderGame.resourceLabel(market.specialty)} (beste Preise) · ${market.traders} im Handel, ${market.capacity} Einheiten je Tag.',
        'Letzter Handelstag: +${market.lastIncome} Cr Export, −${market.lastCost} Cr Import. Export lässt ${ColonyBalance.exportReserve} je Ware im Lager.',
        if (market.freighters > 0)
          'Kolonie-Transporter: ${market.freighters} · Route: ${market.routeStation ?? 'keine'}${market.routeStation == null ? '' : ' ($percent %)'}',
        if (market.lastTrip != null) 'Letzte Fahrt: ${market.lastTrip}',
        ?market.quota,
      ],
      actions: [
        for (final row in market.exports)
          BuildingAction(
            label: 'Export ${VoidTraderGame.resourceLabel(row.resource)}: ${row.active ? 'an' : 'aus'}',
            detail: '${row.price} Cr je Einheit · ${row.stock} im Lager',
            run: () => toggleColonyExport(row.resource),
          ),
        for (final row in market.imports)
          BuildingAction(
            label: 'Import ${VoidTraderGame.resourceLabel(row.resource)}: ${row.active ? 'an' : 'aus'}',
            detail: '${row.price} Cr je Einheit · ${row.stock} im Lager',
            run: () => toggleColonyImport(row.resource),
          ),
        if (market.freighters > 0) BuildingAction(label: 'Handelsroute wechseln', detail: 'Station im System', run: cycleTradeRoute),
      ],
    );
  }

  /// Kernkraftwerk: wie ein Generator, aber mit Kristall.
  BuildingPanelState _reactorPanel(({int x, int y}) anchor, int z, String title, BuildingType type) {
    final key = (x: anchor.x, y: anchor.y, z: z);
    final state = generators.putIfAbsent(key, GeneratorState.new);
    final fuel = fuelsFor(type).first;
    final label = VoidTraderGame.resourceLabel(fuel);
    final stock = supplyAt(anchor, type, withBackpack: false, z: z).count(fuel);
    return BuildingPanelState(
      title: title,
      info: [
        state.fuelSeconds > 0 ? 'Brennstoff: noch ${state.fuelSeconds.ceil()} s bei Volllast' : 'Kein Brennstoff eingesetzt.',
        '$label in Lagern in Reichweite: $stock · eine Einheit hält ${fuelBurnSeconds[fuel]!.round()} s bei Volllast.',
        'Leistung ${powerOutput[type]!.round()} · läuft nur bei Bedarf.',
        networkSummary(anchor, z: z),
      ],
      actions: [BuildingAction(label: '$label einsetzen', detail: 'Eine Einheit aus dem Rucksack', run: () => feedGenerator(key))],
    );
  }

  /// „Strom: 80 % · …“ für Verbraucher.
  String _powerInfo(({int x, int y}) anchor, BuildingType type, String note) {
    final factor = powerFactor(anchor, type: type);
    if (factor <= 0) return 'Strom: nein — kein Kraftwerk oder Akku in der Nähe, oder das Netz ist leer.';
    return 'Strom: ${(factor * 100).round()} % · $note';
  }

  String? _jobInfo(ProductionJob? job) {
    if (job == null) return null;
    if (job.awaitingPickup) return 'Fertig: ${job.recipe.name} — wartet aufs Abholen';
    return 'In Arbeit: ${job.recipe.name} — ${(job.progress * 100).round()} %';
  }

  /// „Material: Rucksack + 2 Lager in Reichweite“.
  String _supplyInfo(({int x, int y}) anchor, BuildingType type) {
    final count = storagesInRange(anchor, type).length;
    return count == 0
        ? 'Material: nur aus dem Rucksack (kein Lager in Reichweite ${supplyRange(anchor, type)})'
        : 'Material: Rucksack + $count Lager in Reichweite';
  }

  List<BuildingAction> _recipeActions(BuildingType station, Vector2 position) => [
    for (final recipe in recipesFor(station))
      // Kolonie-Kits entstehen nur in den Werften der Kolonien (Etappe 4).
      if (recipe.output != Resource.colonyKit || isColony(_site.id))
      BuildingAction(
        label: recipe.name,
        detail:
            '${recipe.input.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(' + ')}'
            ' → ${recipe.outputAmount} ${VoidTraderGame.resourceLabel(recipe.output)}',
        enabled: research.isRecipeUnlocked(recipe.id) && _stationSupply(station, position).hasAll(recipe.input),
        blockedReason: !research.isRecipeUnlocked(recipe.id)
            ? 'Erforschen: ${techFor(techUnlockingRecipe(recipe.id)!).name}'
            : 'Es fehlt: ${missingText(recipe.input, _stationSupply(station, position))}',
        run: () => craftRecipeAt(position, recipe.id),
      ),
  ];

  MaterialSupply _stationSupply(BuildingType station, Vector2 position) {
    final tile = _worldTileFor(position);
    final anchor = simulationWorld.buildingAnchorAt(tile.x, tile.y, currentZLevel.value) ?? tile;
    return supplyAt(anchor, station);
  }

  String _villagerName(String id) =>
      vt_world.villagers.firstWhere((v) => v.id == id, orElse: () => vt_world.villagers.first).name;
}
