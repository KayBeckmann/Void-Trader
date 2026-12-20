import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:vt_system/vt_system.dart';

import '../game/void_trader_game.dart';
import 'design_tokens.dart';
import 'space_ui_state.dart';
import 'widgets/colony_status_panel.dart';
import 'widgets/feedback_toast.dart';
import 'widgets/galaxy_map_panel.dart';
import 'widgets/hud_panel.dart';
import 'widgets/missile_shop_view.dart';
import 'widgets/outfitter_view.dart';
import 'widgets/planet_scan_panel.dart';
import 'widgets/radar_panel.dart';
import 'widgets/space_build_panel.dart';
import 'widgets/station_menu_panel.dart';
import 'widgets/system_map_panel.dart';
import 'widgets/touch_flight_controls.dart';
import 'widgets/tutorial_panel.dart';

/// Ob schon einmal per Touch bedient wurde — dann erscheinen Stick und
/// Knöpfe (auf Android/iOS immer).
final ValueNotifier<bool> touchInputSeen = ValueNotifier(
  !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS),
);

/// HUD der Flugszene (Weltraum-Roadmap 29.11.2026): Statusleiste, Radar,
/// Navigationsziel, Tutorial, Stationsmenü, Systemkarte und — bei Touch —
/// virtueller Stick mit Aktionsknöpfen.
class SpaceHud extends StatelessWidget {
  final VoidTraderGame game;

  const SpaceHud({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    final state = SpaceUiState.from(game);
    if (state.showMap && game.showGalaxyMap.value) {
      return GalaxyMapPanel(
        galaxy: game.galaxy,
        currentSystemId: state.system.id,
        visited: game.visitedSystems,
        jumpRange: game.jumpDrive?.jumpRange,
        jumpTargetId: game.space.jumpTarget,
        hyperspace: game.hyperspace,
        holeThreshold: game.jumpDrive?.hyperThreshold ?? HyperspaceField.holeThreshold,
        reachable: {for (final s in game.jumpTargetsInRange) s.id},
        onSelectSystem: game.selectGalaxySystem,
        selectedId: game.galaxySelection.value,
        satellites: {for (final s in game.satellites.satellites) s.systemId: s.status},
        details: switch (game.galaxySelection.value) {
          final id? when game.galaxy.system(id) != null => _GalaxySelectionBar(game: game, systemId: id),
          _ => null,
        },
        onShowSystem: () => game.showGalaxyMap.value = false,
        onClose: game.toggleSpaceMap,
      );
    }
    if (state.showMap && game.intelSystemId.value != null) {
      final id = game.intelSystemId.value!;
      return SystemMapPanel(
        onShowGalaxy: () {
          game.intelSystemId.value = null;
          game.showGalaxyMap.value = true;
        },
        system: game.intelSystem(id),
        bodyNotes: game.intelNotes(id),
        staleBodies: game.staleIntel(id),
        subtitle: 'Satellitendaten — nicht in Echtzeit, blass: veraltet · Tippe einen gescannten Planeten an · M/Esc schließt',
        shipX: 0,
        shipY: 0,
        shipAngle: 0,
        navTargetId: null,
        onSelectBody: (bodyId) => game.openIntelScan(id, bodyId),
        onClose: game.toggleSpaceMap,
      );
    }
    if (state.showMap) {
      return SystemMapPanel(
        onShowGalaxy: () => game.showGalaxyMap.value = true,
        system: game.mappedSystem,
        buildSites: [for (final site in game.constructionSites) (x: site.x, y: site.y)],
        shipX: state.shipX,
        shipY: state.shipY,
        shipAngle: state.shipAngle,
        navTargetId: state.navTarget?.id,
        sites: state.discoveredSites,
        lootedSites: state.lootedSites,
        freighters: state.freighters,
        outpostIds: state.outpostIds,
        onSelectBody: game.setNavTarget,
        onClose: game.toggleSpaceMap,
      );
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.touch) touchInputSeen.value = true;
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: touchInputSeen,
        builder: (context, touch, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                children: [
                  Positioned(top: 0, left: 0, right: 0, child: IgnorePointer(child: Center(child: _SpaceStatusBar(state: state)))),
                  if (state.stationMenu == null && !game.space.inLane && game.planetScan.value == null)
                    Positioned(
                      top: 52,
                      left: 0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!game.inTutorialSystem)
                            game.showSpaceBuild.value
                                ? SpaceBuildPanel(
                                    options: game.spaceBuildOptions,
                                    inCargo: game.ship.cargo.count,
                                    onBuild: game.placeConstruction,
                                    onClose: game.toggleSpaceBuild,
                                  )
                                : const _HudButton(icon: Icons.construction, label: 'Bauen [B]', action: _HudAction.build),
                          if (game.scannableBody case final body?) ...[
                            const SizedBox(height: 6),
                            _HudButton(icon: Icons.radar, label: 'Scan: ${body.name} [P]', action: _HudAction.scan),
                          ],
                          // Orbitaldepot (Kolonie Etappe 6): Fracht tauschen ohne Landung.
                          if (game.depotColony case final depot?) ...[
                            const SizedBox(height: 6),
                            HudPanel(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('Orbitaldepot ${depot.name}', style: const TextStyle(color: VtColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold)),
                                  TextButton(key: const ValueKey('depot-unload'), onPressed: game.depotUnload, child: const Text('Fracht abladen')),
                                  TextButton(key: const ValueKey('depot-load'), onPressed: game.depotLoadExports, child: const Text('Exportware laden')),
                                ],
                              ),
                            ),
                          ],
                          if (game.colonies.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            game.showColonyStatus.value
                                ? ColoniesOverviewPanel(
                                    rows: game.coloniesOverview,
                                    onClose: game.toggleColonyStatus,
                                    onSelect: (id) {
                                      if (game.space.system.body(id) != null) game.setNavTarget(id);
                                    },
                                  )
                                : _HudButton(icon: Icons.public, label: 'Kolonien (${game.colonies.length}) [O]', action: _HudAction.colonies),
                          ],
                        ],
                      ),
                    ),
                  if (game.planetScan.value case final survey?)
                    Positioned(
                      left: 0,
                      top: 52,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: constraints.maxHeight - 52 - (touch ? 124 : 44), maxWidth: constraints.maxWidth),
                        child: SingleChildScrollView(
                          child: PlanetScanPanel(
                            survey: survey,
                            foundingBlocker: game.foundingBlocker(survey.body),
                            onFound: () => game.foundColony(survey.body),
                            onClose: game.togglePlanetScan,
                            occupation: switch (game.colonies[survey.body.id]) {
                              final record? when record.occupiedBy != null => (occupier: record.occupiedBy!, ransom: record.ransom),
                              _ => null,
                            },
                            onBuyBack: () => game.buyBackColony(survey.body),
                            onSelectSite: game.selectColonySite,
                            onNextSite: game.nextColonySite,
                            onPlunder: switch (game.foreignRuins[survey.body.id]) {
                              final ruin? when !ruin.plundered => () => game.plunderForeignRuin(survey.body),
                              _ => null,
                            },
                          ),
                        ),
                      ),
                    ),
                  if (state.stationMenu == null)
                  Positioned(
                    top: 52,
                    right: 0,
                    child: IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          RadarPanel(contacts: state.radar, range: state.radarRange, shipAngle: state.shipAngle, targetBearing: state.navTarget?.bearing),
                          if (state.navTarget != null) ...[
                            const SizedBox(height: 6),
                            HudPanel(
                              child: Text(
                                'Ziel: ${state.navTarget!.name} · ${SpaceUiState.distanceLabel(state.navTarget!.distance)}',
                                style: const TextStyle(color: Color(0xFF76E4FF), fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (state.tutorialStep != null)
                    Positioned(
                      top: 52,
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
                  if (state.stationMenu != null)
                    Positioned(
                      right: 0,
                      top: 52,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: constraints.maxHeight - 52 - (touch ? 124 : 44), maxWidth: constraints.maxWidth),
                        child: SingleChildScrollView(
                          child: StationMenuPanel(
                            menu: state.stationMenu!,
                            onBuy: game.buyAtStation,
                            onSell: game.sellAtStation,
                            onSellAll: game.sellDockedShipCargo,
                            onRefuel: game.refuel,
                            onUndock: game.undock,
                            extraTabs: {
                              if (state.outfitter != null)
                                'Ausrüster': OutfitterView(
                                  state: state.outfitter!,
                                  onUnequip: game.unequipModule,
                                  onEquip: game.equipStoredModule,
                                  onSellStored: game.sellStoredModule,
                                  onOffer: game.buyModule,
                                  onBuyHull: game.buyHull,
                                ),
                              'Munition': MissileShopView(ammo: state.ammo, workshop: false, onGet: (id) => game.buyMissiles(id, 5)),
                              if (game.colonyService case final colony?)
                                'Kolonie': ColonyServiceView(
                                  state: colony,
                                  onAccept: game.acceptAllianceAssignment,
                                  onPayDebt: game.payAllianceDebt,
                                  onBuyKit: game.buyColonyKit,
                                  onRecruit: game.recruitSettler,
                                  onBuyPermit: game.buyNuclearPermit,
                                ),
                            },
                          ),
                        ),
                      ),
                    ),
                  if (touch && state.stationMenu == null)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: VirtualStick(
                        onChanged: (x, y) => game.space.input
                          ..stickX = x
                          ..stickY = y,
                      ),
                    ),
                  if (touch)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          TouchActionButton(icon: Icons.map_outlined, label: 'Karte', onPressed: game.toggleSpaceMap, size: 52),
                          const SizedBox(width: 12),
                          if (state.hasTool && state.stationMenu == null) ...[
                            HoldActionButton(icon: Icons.flare, label: 'Werkzeug', onChanged: (held) => game.space.toolHeld = held),
                            const SizedBox(width: 12),
                          ],
                          if (state.hasLauncher && state.stationMenu == null) ...[
                            TouchActionButton(icon: Icons.rocket_launch_outlined, label: 'Rakete', onPressed: game.fireMissile, size: 52),
                            const SizedBox(width: 12),
                          ],
                          if (state.hasGuns && state.stationMenu == null) ...[
                            HoldActionButton(icon: Icons.gps_fixed, label: 'Feuer', onChanged: (held) => game.space.firing = held),
                            const SizedBox(width: 12),
                          ],
                          TouchActionButton(
                            icon: state.stationMenu != null ? Icons.logout : (state.inLane ? Icons.exit_to_app : Icons.touch_app),
                            label: state.stationMenu != null ? 'Abdocken' : (state.inLane ? 'Aussteigen' : 'Aktion'),
                            highlighted: state.interactionHint != null,
                            onPressed: game.spaceInteract,
                            size: 72,
                          ),
                        ],
                      ),
                    ),
                  if (state.interactionHint != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: touch ? 150 : 110,
                      child: IgnorePointer(
                        child: Center(
                          child: HudPanel(
                            child: Text(state.interactionHint!, style: const TextStyle(color: VtColors.accentAmber, fontSize: 14, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: touch ? 196 : 150,
                    child: IgnorePointer(child: Center(child: FeedbackToast(message: state.feedbackMessage))),
                  ),
                  if (!touch)
                    const Positioned(left: 0, right: 0, bottom: 0, child: IgnorePointer(child: Center(child: _FlightLegend()))),
                  if (game.systemFaultProgress case final progress?) Positioned.fill(child: IgnorePointer(child: _SystemFaultOverlay(progress: progress))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Systemfehler beim Sprung aus dem Tutorial-System: rotes Flackern,
/// Störstreifen, Warntext (Roadmap Galaxie 01.12.2026).
class _SystemFaultOverlay extends StatelessWidget {
  final double progress;

  const _SystemFaultOverlay({required this.progress});

  @override
  Widget build(BuildContext context) {
    final flicker = (progress * 23).floor().isEven ? 0.28 : 0.12;
    final lines = [
      'SYSTEMFEHLER',
      'Sprungkoordinaten beschädigt',
      if (progress > 0.3) 'Navigationskern: Neustart …',
      if (progress > 0.6) 'Rücksprung nicht möglich',
      if (progress > 0.85) 'Position unbekannt',
    ];
    return Container(
      color: Color.fromRGBO(255, 40, 40, flicker * (0.5 + progress)),
      child: Stack(
        children: [
          for (var i = 0; i < 6; i++)
            Positioned(
              left: 0,
              right: 0,
              top: ((i * 0.17 + progress * 3.1 * (i + 1)) % 1) * MediaQuery.sizeOf(context).height,
              child: Container(height: 3 + (i % 3) * 4.0, color: const Color(0x55FFFFFF)),
            ),
          Center(
            child: HudPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, line) in lines.indexed)
                    Text(
                      line,
                      style: TextStyle(color: i == 0 ? VtColors.accentRed : VtColors.textPrimary, fontSize: i == 0 ? 28 : 14, fontWeight: FontWeight.bold, letterSpacing: i == 0 ? 4 : 0),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpaceStatusBar extends StatelessWidget {
  final SpaceUiState state;

  const _SpaceStatusBar({required this.state});

  @override
  Widget build(BuildContext context) {
    final fuelColor = state.outOfFuel ? VtColors.accentRed : (state.fuel < 10 ? VtColors.accentAmber : VtColors.accentGreen);
    return HudPanel(
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Segment(icon: Icons.place_outlined, label: state.location, color: VtColors.accentCyan),
          _Segment(icon: Icons.speed, label: '${state.speed.round()} m/s', color: VtColors.textPrimary),
          _Segment(
            icon: Icons.local_gas_station_outlined,
            label: state.outOfFuel ? 'Notantrieb' : 'Treibstoff ${state.fuel}/${state.fuelCapacity}',
            color: fuelColor,
          ),
          _Segment(icon: Icons.inventory_2_outlined, label: 'Fracht ${state.cargoUsed}/${state.cargoCapacity}', color: VtColors.textPrimary),
          if (state.shieldCapacity > 0)
            _Segment(icon: Icons.shield_outlined, label: 'Schild ${state.shield.round()}/${state.shieldCapacity.round()}', color: VtColors.accentCyan),
          _Segment(icon: Icons.health_and_safety_outlined, label: 'Rumpf ${state.hull.round()}', color: VtColors.textSecondary),
          if (state.hasLauncher) _Segment(icon: Icons.rocket_launch_outlined, label: '${state.missileName} ${state.missileCount}', color: VtColors.accentAmber),
          if (state.droneStatus != null) _Segment(icon: Icons.hub_outlined, label: state.droneStatus!, color: VtColors.accentGreen),
          _Segment(icon: Icons.toll_outlined, label: '${state.credits} Cr', color: VtColors.accentAmber),
          _Segment(icon: state.isDay ? Icons.wb_sunny : Icons.nightlight_round, label: state.timeLabel, color: VtColors.textSecondary),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _Segment({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        // Lange Ortsnamen kürzen statt auf schmalen Bildschirmen überzulaufen.
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600))),
      ],
    );
  }
}

class _FlightLegend extends StatelessWidget {
  const _FlightLegend();

  @override
  Widget build(BuildContext context) {
    return const HudPanel(
      color: VtColors.panelBackgroundSubtle,
      bordered: false,
      child: Text(
        'W/S Schub · A/D Drehen · Leertaste Werkzeug · F Feuer · R Rakete · T Raketentyp · G Drohnen · E Andocken/Landen/Route/Reparieren · M Karte · J Sprung · B Bauen · P Scan · O Kolonien · H Tutorial · Esc',
        style: TextStyle(color: VtColors.textSecondary, fontSize: 11),
        textAlign: TextAlign.center,
      ),
    );
  }
}

enum _HudAction { build, scan, colonies }

/// Kleiner Knopf links oben in der Flugszene (Bauen, Scan).
class _HudButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final _HudAction action;

  const _HudButton({required this.icon, required this.label, required this.action});

  @override
  Widget build(BuildContext context) {
    final game = context.findAncestorWidgetOfExactType<SpaceHud>()!.game;
    return HudPanel(
      child: InkWell(
        key: ValueKey('hud-${action.name}'),
        onTap: switch (action) {
          _HudAction.build => game.toggleSpaceBuild,
          _HudAction.scan => game.togglePlanetScan,
          _HudAction.colonies => game.toggleColonyStatus,
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: VtColors.accentAmber, size: 16),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: VtColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

/// Detailzeile der Galaxiekarte zum ausgewählten System: Sprungziel,
/// Satellit senden, Aufklärung ansehen.
class _GalaxySelectionBar extends StatelessWidget {
  final VoidTraderGame game;
  final String systemId;

  const _GalaxySelectionBar({required this.game, required this.systemId});

  @override
  Widget build(BuildContext context) {
    final system = game.galaxy.system(systemId)!;
    final here = system.id == game.space.system.id;
    final distance = game.currentGalaxySystem.distanceTo(system);
    final summary = game.intelSummary(systemId);
    final blocker = game.satelliteBlocker(systemId);
    final showSatellite = !here && (game.satellitesResearched || game.satellitesAboard > 0);
    final hasIntel = game.satellites.intel[systemId]?.seen.isNotEmpty ?? false;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: VtColors.panelBackground,
        borderRadius: BorderRadius.circular(VtRadii.panel),
        border: Border.all(color: VtColors.panelBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${system.name} · ${VoidTraderGalaxy.zoneLabel(system.zone)}${here ? ' · hier' : ' · ${distance.round()} Lj'} · Hyperraum ${(game.hyperspace.densityOf(system) * 100).round()} %',
            style: const TextStyle(color: VtColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
          ),
          if (summary.isNotEmpty) Text(summary, style: const TextStyle(color: VtColors.textSecondary, fontSize: 12)),
          if (showSatellite && blocker != null) Text(blocker, style: const TextStyle(color: VtColors.textMuted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!here && game.jumpDrive != null)
                OutlinedButton.icon(onPressed: () => game.selectJumpTarget(systemId), icon: const Icon(Icons.rocket_launch, size: 16), label: const Text('Sprungziel')),
              if (showSatellite)
                OutlinedButton.icon(
                  onPressed: blocker == null ? () => game.launchSatellite(systemId) : null,
                  icon: const Icon(Icons.satellite_alt, size: 16),
                  label: Text('Satellit senden (${game.satellitesAboard} an Bord)'),
                ),
              if (hasIntel) OutlinedButton.icon(onPressed: () => game.showIntel(systemId), icon: const Icon(Icons.travel_explore, size: 16), label: const Text('Aufklärung')),
            ],
          ),
        ],
      ),
    );
  }
}
