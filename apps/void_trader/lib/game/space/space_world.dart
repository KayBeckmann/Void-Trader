import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:vt_system/vt_system.dart';

import '../tutorial_marker_component.dart';
import '../void_trader_game.dart';
import 'combat_layer_component.dart';
import 'construction_layer_component.dart';
import 'freighter_layer_component.dart';
import 'lane_layer_component.dart';
import 'ship_component.dart';
import 'space_sprites.dart';
import 'starfield_component.dart';
import 'system_bodies_component.dart';

/// Eigene Flame-[World] der Flugszene (Weltraum-Roadmap 29.11.2026). Die
/// Kamera schaltet zwischen der Planetenwelt und dieser um; beide bleiben
/// eingehängt, damit das Dorf weiterläuft, während man fliegt.
class SpaceWorld extends World {
  final StarSystem system;
  final List<Asteroid> asteroids;
  final LaneNetwork lanes;
  final LaneTravel? Function() laneTravel;
  final ShipFlight flight;
  final FlightInput input;
  final Rect Function() visibleRect;
  final Vector2 Function() cameraCenter;
  final bool Function() isActive;
  final void Function(LogicalKeyboardKey key) onAction;
  final bool Function() sputtering;
  final String? Function() navTargetId;
  final void Function(bool held) onToolHeld;
  final void Function(bool held) onFireHeld;
  final CombatField? combat;
  final List<LaserFlash> Function() laserFlashes;
  final List<Explosion> Function() explosions;
  final List<SpaceDrone> Function() drones;
  final double Function() shieldFlash;
  final ({double x, double y, bool gas})? Function() beam;
  final bool Function(SpaceSite site) siteVisible;
  final bool Function(SpaceSite site) siteLooted;
  final Vector2? Function() tutorialTarget;
  final List<({double x, double y, double angle, int id})> Function() freighters;
  final List<({double x, double y, String label, double progress})> Function() constructionSites;

  SpaceWorld({
    required this.system,
    required this.asteroids,
    required this.lanes,
    required this.laneTravel,
    required this.flight,
    required this.input,
    required this.visibleRect,
    required this.cameraCenter,
    required this.isActive,
    required this.onAction,
    required this.sputtering,
    required this.navTargetId,
    required this.onToolHeld,
    required this.onFireHeld,
    required this.combat,
    required this.laserFlashes,
    required this.explosions,
    required this.drones,
    required this.shieldFlash,
    required this.beam,
    required this.siteVisible,
    required this.siteLooted,
    required this.tutorialTarget,
    required this.freighters,
    required this.constructionSites,
  });

  late SpaceSprites sprites;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    sprites = await SpaceSprites.load(system);
    SpaceSprites spritesNow() => sprites;
    await addAll([
      StarfieldComponent(visibleRect: visibleRect, cameraCenter: cameraCenter, sprites: spritesNow),
      SystemBodiesComponent(
        system: system,
        sprites: spritesNow,
        visibleRect: visibleRect,
        shipPosition: () => Vector2(flight.x, flight.y),
        navTarget: navTargetId,
      ),
      LaneLayerComponent(lanes: lanes, sprites: spritesNow, visibleRect: visibleRect, travel: laneTravel),
      AsteroidLayerComponent(asteroids: asteroids, sprites: spritesNow, visibleRect: visibleRect),
      FreighterLayerComponent(freighters: freighters, sprites: spritesNow, visibleRect: visibleRect),
      ConstructionLayerComponent(sites: constructionSites, visibleRect: visibleRect),
      ShipComponent(
        flight: flight,
        input: input,
        sprites: spritesNow,
        isActive: isActive,
        onAction: onAction,
        sputtering: sputtering,
        onToolHeld: onToolHeld,
        onFireHeld: onFireHeld,
        beam: beam,
      ),
      CombatLayerComponent(
        combat: combat,
        sprites: spritesNow,
        visibleRect: visibleRect,
        laserFlashes: laserFlashes,
        explosions: explosions,
        drones: drones,
        shieldFlash: shieldFlash,
        flight: flight,
      ),
      SiteLayerComponent(sites: system.sites, sprites: spritesNow, visibleRect: visibleRect, visible: siteVisible, looted: siteLooted),
      TutorialMarkerComponent(
        targetProvider: () {
          final id = navTargetId();
          final body = id == null ? null : system.body(id);
          return body == null ? null : Vector2(body.x, body.y - body.radius + 12);
        },
        visibleRectProvider: visibleRect,
        color: const Color(0xFF76E4FF),
      )..priority = 20,
      TutorialMarkerComponent(targetProvider: tutorialTarget, visibleRectProvider: visibleRect)..priority = 21,
    ]);
  }
}
