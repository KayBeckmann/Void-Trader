import 'dart:math' as math;

import 'package:vt_content/vt_content.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_system/vt_system.dart';

import '../game/void_trader_game.dart';

/// Ziel mit Entfernung und Richtung, fürs HUD.
class NavTargetInfo {
  final String id;
  final String name;
  final double distance;

  /// Richtung zum Ziel relativ zur Bildschirm-Oben-Richtung (Bogenmaß).
  final double bearing;

  const NavTargetInfo({required this.id, required this.name, required this.distance, required this.bearing});
}

/// Snapshot der Flugszene fürs Weltraum-HUD (analog zu [GameUiState]).
class SpaceUiState {
  final double speed;
  final double maxSpeed;
  final int fuel;
  final int fuelCapacity;
  final bool outOfFuel;
  final int cargoUsed;
  final int cargoCapacity;
  final int credits;
  final String location;
  final String timeLabel;
  final bool isDay;
  final String? interactionHint;
  final String? feedbackMessage;

  final List<RadarContact> radar;
  final double radarRange;

  /// Ausrichtung des Schiffs (0 = oben) fürs Radar.
  final double shipAngle;

  final NavTargetInfo? navTarget;
  final TutorialStep? tutorialStep;
  final int tutorialIndex;
  final int tutorialTotal;
  final StationMenuState? stationMenu;

  /// Ausrüster der angedockten Station, sonst `null`.
  final OutfitterState? outfitter;

  /// Entdeckte Fundorte (für die Karte).
  final List<SpaceSite> discoveredSites;
  final Set<String> lootedSites;

  /// Fliegende Transporter und Körper mit Außenposten (Systemkarte).
  final List<({double x, double y})> freighters;
  final Set<String> outpostIds;

  /// Ob ein Werkzeug eingebaut ist (für den Touch-Knopf).
  final bool hasTool;

  /// Schild und Rumpf.
  final double shield;
  final double shieldCapacity;
  final double hull;

  /// Waffen: Laser/Railgun eingebaut, Raketenwerfer eingebaut, gewählte
  /// Rakete mit Vorrat, Magazin je Typ.
  final bool hasGuns;
  final bool hasLauncher;
  final String missileName;
  final int missileCount;
  final Map<String, int> ammo;

  /// Drohnen: Anzahl Buchtplätze und aktueller Auftrag (Text), `null` ohne Bucht.
  final String? droneStatus;
  final int targetsDestroyed;

  /// Gerade auf einer Reiseroute unterwegs.
  final bool inLane;
  final bool showMap;
  final StarSystem system;
  final double shipX;
  final double shipY;

  const SpaceUiState({
    required this.speed,
    required this.maxSpeed,
    required this.fuel,
    required this.fuelCapacity,
    required this.outOfFuel,
    required this.cargoUsed,
    required this.cargoCapacity,
    required this.credits,
    required this.location,
    required this.timeLabel,
    required this.isDay,
    required this.interactionHint,
    required this.feedbackMessage,
    required this.radar,
    required this.radarRange,
    required this.shipAngle,
    required this.navTarget,
    required this.tutorialStep,
    required this.tutorialIndex,
    required this.tutorialTotal,
    required this.stationMenu,
    required this.outfitter,
    required this.discoveredSites,
    required this.lootedSites,
    this.freighters = const [],
    this.outpostIds = const {},
    required this.hasTool,
    required this.shield,
    required this.shieldCapacity,
    required this.hull,
    required this.hasGuns,
    required this.hasLauncher,
    required this.missileName,
    required this.missileCount,
    required this.ammo,
    required this.droneStatus,
    required this.targetsDestroyed,
    required this.inLane,
    required this.showMap,
    required this.system,
    required this.shipX,
    required this.shipY,
  });

  factory SpaceUiState.from(VoidTraderGame game) {
    final space = game.space;
    final flight = space.flight;
    final target = space.navTarget;
    NavTargetInfo? nav;
    if (target != null) {
      final dx = target.x - flight.x;
      final dy = target.y - flight.y;
      nav = NavTargetInfo(
        id: target.id,
        name: target.name,
        distance: math.max(0, math.sqrt(dx * dx + dy * dy) - target.radius),
        bearing: math.atan2(dx, -dy),
      );
    }
    final cycle = game.dayNightCycle;
    final minutes = (cycle.timeOfDay * 24 * 60).floor();
    final tutorial = game.spaceTutorial;
    return SpaceUiState(
      speed: flight.speed,
      maxSpeed: game.shipFlightStats.maxSpeed,
      fuel: game.ship.cargo.count(Resource.fuel),
      fuelCapacity: Ship.fuelCapacity,
      outOfFuel: game.outOfFuel,
      cargoUsed: game.ship.cargoUsed,
      cargoCapacity: game.ship.cargoCapacity,
      credits: game.inventory.count(Resource.credits),
      location: game.spaceLocationLabel,
      timeLabel: '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}',
      isDay: cycle.isDay,
      interactionHint: game.spaceInteractionHint,
      feedbackMessage: game.feedbackMessage.value,
      radar: game.radarContacts(),
      radarRange: game.radarRange,
      shipAngle: flight.angle,
      navTarget: nav,
      tutorialStep: tutorial.hidden ? null : tutorial.currentStep,
      tutorialIndex: tutorial.stepIndex,
      tutorialTotal: tutorial.steps.length,
      stationMenu: game.stationMenu,
      outfitter: space.docked ? game.outfitter : null,
      discoveredSites: [for (final site in space.system.sites) if (space.discoveredSites.contains(site.id)) site],
      lootedSites: space.lootedSites,
      freighters: [for (final f in game.flyingFreighters) (x: f.x, y: f.y), for (final f in game.colonyFreighterShips) (x: f.x, y: f.y)],
      outpostIds: {for (final s in game.settlements.values) if (!s.isHome && s.ownedBuildings.isNotEmpty) s.id},
      hasTool: game.shipStats.miningLaser != null || game.shipStats.gasCollector != null,
      shield: space.shield,
      shieldCapacity: game.shipStats.shieldCapacity,
      hull: game.shipStats.hullPoints,
      hasGuns: game.shipStats.weapons.any((w) => w.kind != ModuleKind.missileLauncher),
      hasLauncher: game.shipStats.weapons.any((w) => w.kind == ModuleKind.missileLauncher),
      missileName: (missileById(game.selectedMissile) ?? missileTypes.first).name,
      missileCount: game.missileAmmo[game.selectedMissile] ?? 0,
      ammo: Map.of(game.missileAmmo),
      droneStatus: game.shipStats.droneSlots <= 0
          ? null
          : '${game.shipStats.droneSlots} Drohne${game.shipStats.droneSlots == 1 ? '' : 'n'}: ${switch (space.droneMode) {
              SpaceDroneMode.docked => 'eingefahren',
              SpaceDroneMode.mining => 'Bergbau',
              SpaceDroneMode.combat => 'Kampf',
            }}',
      targetsDestroyed: space.targetsDestroyed,
      inLane: space.inLane,
      showMap: game.showSystemMap.value,
      system: space.system,
      shipX: flight.x,
      shipY: flight.y,
    );
  }

  /// Entfernung lesbar: „850 m“ bzw. „12,4 km“ (eine Einheit = ein Meter).
  static String distanceLabel(double units) {
    if (units < 1000) return '${units.round()} m';
    return '${(units / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }
}
