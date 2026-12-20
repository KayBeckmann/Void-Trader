part of '../void_trader_game.dart';

/// Wo der Spieler gerade ist: zu Fuß auf dem Planeten oder im Schiff.
enum GameMode { planet, space }

/// Zustand der Flugszene (Weltraum-Roadmap 29.11.2026): Schiffsposition,
/// Eingaben, Andockstatus, Navigationsziel und die Asteroiden des Systems.
class SpaceState {
  final StarSystem system;
  final List<Asteroid> asteroids;

  /// Reiserouten des Systems: Ringbahnen und Speichen.
  final LaneNetwork network;
  List<TradeLane> get lanes => network.lanes;

  /// Laufende Fahrt auf einer Reiseroute, sonst `null`.
  LaneTravel? laneTravel;

  /// Der Autopilot fährt durchs Netz zum Navigationsziel und steigt an
  /// Kreuzungen selbst um (Kays Wunsch 30.11.2026).
  bool laneAutopilot = false;

  /// Abbiegewunsch an der nächsten Kreuzung: −1 links, +1 rechts, 0 keiner.
  int laneTurn = 0;

  /// Zuletzt gelesene Lenkrichtung — abgebogen wird nur beim Drücken,
  /// nicht solange die Taste gehalten wird.
  int laneTurnInput = 0;

  /// Die laufende Fahrt endet vor einer Unterbrechung (Etappe 3).
  bool laneBreakStop = false;

  /// Reparierte Ausstiege (`x:<Schlüssel>`) und Abschnitte (`s:<Schlüssel>`)
  /// in diesem System — für den Spielstand.
  final Set<String> repairs = {};

  /// Gewähltes Sprungziel und Restladezeit des Sprungantriebs (Etappe 4).
  String? jumpTarget;
  double jumpCharge = 0;

  /// In unerkundeten Systemen schon gesehene Körper (Systemkarte).
  final Set<String> seenBodies = {};

  /// Restzeit des Systemfehlers nach dem Tutorial-Tor (Sekunden, 0: keiner).
  double faultTimer = 0;

  /// Die Warnung am Tutorial-Tor wurde gezeigt; das nächste E springt.
  bool gateWarned = false;

  /// Wie oft auf eine Route eingestiegen bzw. ausgestiegen wurde (Tutorial).
  int lanesEntered = 0;
  int lanesExited = 0;

  /// Werkzeugtaste (Leertaste bzw. Touch-Knopf) gehalten.
  bool toolHeld = false;
  double toolProgress = 0;
  double toolHintCooldown = 0;

  /// Was das Werkzeug gerade bearbeitet (für den Strahl).
  ToolBeam beam = ToolBeam.none;
  ({double x, double y})? beamTarget;

  /// Abgebaute bzw. gesammelte Einheiten insgesamt.
  int minedUnits = 0;
  int gasCollected = 0;

  /// Abgebaute Asteroiden: ID → Sekunden bis zum Nachwachsen.
  final Map<int, double> asteroidRespawn = {};

  /// Durchsuchte bzw. gescannte und bereits entdeckte Fundorte.
  final Set<String> lootedSites = {};
  final Set<String> discoveredSites = {};

  double _discoverTimer = 0;

  /// Schießstand mit Übungszielen und fliegenden Schüssen.
  final CombatField? combat;

  /// Waffen: gehaltene Feuertaste, Abklingzeiten je Slot, Effekte.
  bool firing = false;
  final Map<int, double> weaponCooldowns = {};
  final List<LaserFlash> laserFlashes = [];
  final List<Explosion> explosions = [];
  int targetsDestroyed = 0;
  int missilesFired = 0;

  /// Schild: aktueller Stand, Wartezeit nach Treffern, Aufblitzen.
  double shield = 0;
  double shieldDelay = 0;
  double shieldFlash = 0;

  /// Eigene Drohnen aus der Drohnenbucht.
  SpaceDroneMode droneMode = SpaceDroneMode.docked;
  final List<SpaceDrone> drones = [];
  final ShipFlight flight = ShipFlight();
  final FlightInput input = FlightInput();

  /// Station, an der das Schiff gerade angedockt ist (Menü offen).
  String? dockedAt;

  /// Vom Spieler gewähltes Ziel (Karte oder Tipp auf einen Körper).
  String? navTargetId;

  /// Angebrochener Treibstoffverbrauch (ganze Einheiten werden abgebucht).
  double fuelDebt = 0;

  /// Für das Flugtutorial.
  double turnedRadians = 0;
  double topSpeed = 0;
  bool brakedAfterThrust = false;
  bool mapOpened = false;

  /// Zuletzt berührter Körper/Asteroid — damit „Kein Schaden“ nicht bei
  /// jedem Frame neu gemeldet wird.
  double bumpCooldown = 0;

  SpaceState(this.system)
    : asteroids = system.generateAsteroids(),
      network = system.buildLanes(),
      combat = system.trainingRange == null ? null : CombatField.trainingRange(system.trainingRange!.x, system.trainingRange!.y);

  bool get inLane => laneTravel != null;

  /// Route und Richtung, die man am Ausstieg in Einstiegsweite nehmen
  /// würde, oder `null`. An Kreuzungen (Ring und Speichen) entscheidet die
  /// Nase des Schiffs.
  ({TradeLane lane, LaneExit exit, int direction})? get boardingOption {
    final options = network.exitsNear(flight.x, flight.y);
    ({TradeLane lane, LaneExit exit, int direction})? best;
    var bestAlong = -double.infinity;
    for (final option in options) {
      final lane = option.lane;
      // Ausgefallene Ausstiege nehmen niemanden auf.
      if (network.nodeBroken(option.exit.node)) continue;
      final d = lane.directionAt(option.exit.s);
      final along = flight.headingX * d.x + flight.headingY * d.y;
      for (final direction in const [1, -1]) {
        // Am Ende einer Speiche geht es nur zurück.
        if (!lane.closed && lane.travelDistance(option.exit.s, direction > 0 ? lane.length : 0, direction) < 1) continue;
        if (network.segmentBroken(lane, option.exit, direction)) continue;
        final score = along * direction;
        if (score > bestAlong) {
          bestAlong = score;
          best = (lane: lane, exit: option.exit, direction: direction);
        }
      }
    }
    return best;
  }

  TradeLane? lane(String id) => network.lane(id);

  bool get docked => dockedAt != null;
  CelestialBody? get dockedStation => dockedAt == null ? null : system.body(dockedAt!);
  CelestialBody? get navTarget => navTargetId == null ? null : system.body(navTargetId!);

  /// Körper in Andock-/Landeweite des Schiffs.
  CelestialBody? get nearbyBody => system.interactableAt(flight.x, flight.y);
}

/// Flugszene: Starten, Fliegen, Andocken, Landen (Weltraum-Roadmap
/// 29.11.2026, Etappe 1).
extension VoidTraderSpace on VoidTraderGame {
  /// Treibstoff je Sekunde Vollschub.
  static const double fuelPerThrustSecond = 0.04;

  /// Ohne Treibstoff fliegt das Schiff mit diesem Anteil der Leistung
  /// (Notantrieb — Annahme 29.11.2026).
  static const double emergencyFactor = 0.35;


  bool get inSpace => mode.value == GameMode.space;

  /// Flugwerte des Schiffs aus Rumpf und Antrieb.
  FlightStats get shipFlightStats {
    final stats = shipStats;
    return FlightStats(maxSpeed: stats.maxSpeed, acceleration: stats.acceleration, turnRate: stats.turnRate);
  }

  bool get outOfFuel => ship.cargo.count(Resource.fuel) <= 0;

  /// Ein Schritt der Flugszene.
  void _tickSpace(double dt) {
    if (_tickSystemFault(dt)) return;
    _tickJumpDrive(dt);
    final flight = space.flight;
    space.toolHintCooldown = math.max(0, space.toolHintCooldown - dt);
    _tickTools(dt);
    _tickCombat(dt);
    space._discoverTimer -= dt;
    if (space._discoverTimer <= 0) {
      space._discoverTimer = 0.5;
      _discoverSites();
      _discoverBodies();
    }
    if (space.inLane) {
      _tickLane(dt);
      return;
    }
    _driftWithNearbyBody();
    if (space.docked) {
      flight.vx = 0;
      flight.vy = 0;
      space.input.clear();
    } else {
      final stats = outOfFuel ? shipFlightStats.scaled(emergencyFactor) : shipFlightStats;
      final before = flight.angle;
      flight.step(dt, space.input, stats);
      space.turnedRadians += normalizeAngle(flight.angle - before).abs();
      _burnFuel(dt * flight.lastThrust);
    }
    space.topSpeed = math.max(space.topSpeed, flight.speed);
    if (space.topSpeed > 120 && flight.speed < 15) space.brakedAfterThrust = true;

    var bumped = false;
    for (final body in space.system.bodies) {
      if (flight.collideCircle(body.x, body.y, body.radius, shipRadius: _shipRadius)) bumped = true;
    }
    for (final asteroid in space.asteroids) {
      if (asteroid.depleted) continue;
      final dx = asteroid.x - flight.x;
      final dy = asteroid.y - flight.y;
      if (dx.abs() > 80 || dy.abs() > 80) continue;
      if (flight.collideCircle(asteroid.x, asteroid.y, asteroid.radius, shipRadius: _shipRadius)) bumped = true;
    }
    if (flight.keepInside(space.system.boundaryRadius)) {
      feedbackMessage.value = 'Rand des Systems — weiter hinaus reicht der Treibstoff nicht. Das Sternentor führt in andere Systeme.';
    }
    space.bumpCooldown = math.max(0, space.bumpCooldown - dt);
    if (bumped) {
      if (space.shieldFlash <= 0) _shieldBump();
      if (space.bumpCooldown <= 0) {
        space.bumpCooldown = 3;
        feedbackMessage.value = 'Abgeprallt — der Schild fängt es ab. Im Startsystem nimmt das Schiff keinen Schaden.';
      }
    }
  }

  static const double _shipRadius = 16;

  /// Auch knapp neben dem Gürtel dreht das Schiff noch mit ihm mit.
  static const double _beltFrameMargin = 300;

  /// Umlaufzeit: Körper, Fundorte und Asteroiden ziehen weiter — auch
  /// wenn man gerade zu Fuß unterwegs ist (Kays Wunsch 30.11.2026).
  void _advanceOrbits(double dt) {
    final system = space.system;
    final flying = inSpace && !space.inLane;
    final body = flying ? _frameBody() : null;
    final before = body == null ? null : (x: body.x, y: body.y);
    system.advanceTo(system.time + dt);
    advanceAsteroids(space.asteroids, system.time);
    if (body != null && before != null) {
      _frameShift = (x: body.x - before.x, y: body.y - before.y, angle: 0.0);
      return;
    }
    // Im Gürtel dreht sich das Schiff mit den Asteroiden mit — sonst zögen
    // sie einem beim Abbau unter der Nase weg.
    final flight = space.flight;
    for (final belt in system.belts) {
      final period = belt.period;
      final r = math.sqrt(flight.x * flight.x + flight.y * flight.y);
      if (!flying || period == null || r < belt.innerRadius - _beltFrameMargin || r > belt.outerRadius + _beltFrameMargin) continue;
      final a = 2 * math.pi * dt / period;
      final cos = math.cos(a), sin = math.sin(a);
      _frameShift = (x: flight.x * cos - flight.y * sin - flight.x, y: flight.x * sin + flight.y * cos - flight.y, angle: a);
      return;
    }
  }

  /// Körper, in dessen Bezugssystem das Schiff gerade mitfliegt: angedockt
  /// die Station, sonst der nächste Körper in [CelestialBody.influenceRadius].
  CelestialBody? _frameBody() {
    if (space.docked) return space.dockedStation;
    final flight = space.flight;
    CelestialBody? best;
    var bestDistance = double.infinity;
    for (final body in space.system.bodies) {
      final distance = body.distanceTo(flight.x, flight.y);
      if (distance > body.influenceRadius) continue;
      final surface = distance - body.radius;
      if (surface < bestDistance) {
        bestDistance = surface;
        best = body;
      }
    }
    return best;
  }

  /// Nahe an einem Körper zieht das Schiff mit ihm auf seiner Bahn mit —
  /// sonst flöge einem der Planet beim Landen davon.
  void _driftWithNearbyBody() {
    final shift = _frameShift;
    _frameShift = null;
    if (shift == null) return;
    space.flight
      ..x += shift.x
      ..y += shift.y
      ..angle = normalizeAngle(space.flight.angle + shift.angle);
  }

  /// Fahrt auf einer Reiseroute: Position und Geschwindigkeit kommen von der
  /// Route, Kollisionen und Treibstoff entfallen.
  void _tickLane(double dt) {
    _readLaneTurn();
    final travel = space.laneTravel!;
    travel.step(dt);
    final point = travel.lane.pointAt(travel.position);
    final flight = space.flight
      ..x = point.x
      ..y = point.y
      ..angle = normalizeAngle(travel.heading)
      ..lastThrust = 1;
    flight
      ..vx = flight.headingX * travel.speed
      ..vy = flight.headingY * travel.speed;
    if (!travel.arrived) return;
    final exit = _exitAt(travel.lane, travel.position);
    if (exit != null && space.laneAutopilot) {
      final legs = _planRide(exit.node, lane: travel.lane, direction: travel.direction);
      if (legs.isNotEmpty) {
        _rideLeg(legs.first, last: legs.length == 1, speed: travel.speed);
        return;
      }
    } else if (exit != null && travel.transfer && space.laneTurn != 0) {
      final branch = _turnBranch(exit.node, travel, space.laneTurn);
      if (branch != null) {
        space.laneTurn = 0;
        _startTravel(LaneTravel(lane: branch.lane, direction: branch.direction, position: branch.exit.s, speed: travel.speed));
        feedbackMessage.value = 'Abgebogen: ${branch.lane.name} · ${branch.lane.destinationLabel(branch.direction)}.';
        return;
      }
    }
    _leaveLane(arrived: true);
  }

  /// Setzt die Fahrt [travel] und lässt sie vor einer Unterbrechung enden.
  void _startTravel(LaneTravel travel) {
    space
      ..laneTravel = travel
      ..laneBreakStop = false;
    _clampToBreak(travel);
  }

  /// Liegt vor dem Halt der Fahrt eine Unterbrechung, endet sie am
  /// Ausstieg davor (Etappe 3: brüchige Infrastruktur).
  void _clampToBreak(LaneTravel travel) {
    final stop = space.network.breakAhead(travel.lane, travel.position, travel.direction);
    if (stop == null) return;
    final limit = travel.lane.travelDistance(travel.position, stop.s, travel.direction);
    final current = travel.stopAt == null ? double.infinity : travel.remaining;
    if (limit >= current - 0.5) return;
    travel
      ..stopAt = stop.s
      ..transfer = false;
    space
      ..laneAutopilot = false
      ..laneTurn = 0
      ..laneBreakStop = true;
  }

  LaneExit? _exitAt(TradeLane lane, double s) {
    for (final exit in lane.exits) {
      if ((exit.s - s).abs() < 0.5) return exit;
    }
    return null;
  }

  /// Fahrt vom Knoten [node] zum Navigationsziel, leer ohne Ziel oder wenn
  /// Aussteigen hier am besten ist.
  List<LaneLeg> _planRide(int node, {TradeLane? lane, int? direction}) {
    final target = space.navTarget;
    if (target == null) return const [];
    return space.network.plan(node: node, lane: lane, direction: direction, targetX: target.x, targetY: target.y, targetRadius: target.interactionRadius);
  }

  /// Fährt den Abschnitt [leg]; nur am letzten wird abgebremst.
  void _rideLeg(LaneLeg leg, {required bool last, required double speed}) {
    final previous = space.laneTravel?.lane;
    _startTravel(LaneTravel(lane: leg.lane, direction: leg.direction, position: leg.from.s, speed: speed, stopAt: leg.to.s, transfer: !last));
    if (previous != null && previous != leg.lane) {
      feedbackMessage.value = 'Autopilot: weiter auf ${leg.lane.name} · ${leg.lane.destinationLabel(leg.direction)}.';
    }
  }

  /// Lenken auf der Route (A/D oder Stick quer zur Fahrt) merkt einen
  /// Abzweig an der nächsten Kreuzung vor und schaltet den Autopiloten ab.
  void _readLaneTurn() {
    final input = space.input;
    final travel = space.laneTravel!;
    var side = 0;
    if (input.usesStick) {
      final h = travel.lane.directionAt(travel.position);
      final cross = (h.x * input.stickY - h.y * input.stickX) * travel.direction;
      if (cross.abs() > 0.5) side = cross > 0 ? 1 : -1;
    } else if (input.turn.abs() > 0.5) {
      side = input.turn > 0 ? 1 : -1;
    }
    final pressed = side != 0 && side != space.laneTurnInput;
    space.laneTurnInput = side;
    if (!pressed) return;
    final word = side > 0 ? 'rechts' : 'links';
    // Nächste Kreuzung in Fahrtrichtung mit einem Abzweig zu dieser Seite.
    final ahead = [...travel.lane.exits]..sort((a, b) => travel.lane.travelDistance(travel.position, a.s, travel.direction).compareTo(travel.lane.travelDistance(travel.position, b.s, travel.direction)));
    final breakAt = space.network.breakAhead(travel.lane, travel.position, travel.direction);
    for (final exit in ahead) {
      if (travel.lane.travelDistance(travel.position, exit.s, travel.direction) < 1) continue;
      final pastBreak = breakAt != null && travel.lane.travelDistance(travel.position, exit.s, travel.direction) > travel.lane.travelDistance(travel.position, breakAt.s, travel.direction) + 0.5;
      if (pastBreak) break;
      if (_turnBranch(exit.node, travel, side, at: exit) == null) continue;
      space
        ..laneAutopilot = false
        ..laneTurn = side;
      travel
        ..stopAt = exit.s
        ..transfer = true;
      feedbackMessage.value = 'An der nächsten Kreuzung $word ab.';
      return;
    }
    feedbackMessage.value = 'Auf dieser Route geht es nicht mehr nach $word ab.';
  }

  /// Abzweig am Knoten [node] zur Seite [side] (−1 links, +1 rechts) aus
  /// Sicht der Fahrt [travel], oder `null`.
  ({TradeLane lane, LaneExit exit, int direction})? _turnBranch(int node, LaneTravel travel, int side, {LaneExit? at}) {
    final d = travel.lane.directionAt((at ?? _exitAt(travel.lane, travel.position))?.s ?? travel.position);
    final hx = d.x * travel.direction, hy = d.y * travel.direction;
    ({TradeLane lane, LaneExit exit, int direction})? best;
    var bestScore = 0.5;
    if (space.network.nodeBroken(node)) return null;
    for (final branch in space.network.branchesAt(node)) {
      if (branch.lane == travel.lane) continue;
      if (space.network.segmentBroken(branch.lane, branch.exit, branch.direction)) continue;
      final b = branch.lane.directionAt(branch.exit.s);
      final score = (hx * b.y - hy * b.x) * branch.direction * side;
      if (score > bestScore) {
        bestScore = score;
        best = branch;
      }
    }
    return best;
  }

  /// Steigt am Ausstieg [exit] auf [lane] ein, in [direction]. Ist ein
  /// Navigationsziel gesetzt, übernimmt der Autopilot: er wählt Route und
  /// Richtung selbst und steigt an Kreuzungen um, bis zum Ausstieg, von dem
  /// aus das Ziel am schnellsten erreichbar ist.
  bool enterLane(TradeLane lane, LaneExit exit, int direction) {
    final speed = math.max(200.0, space.flight.speed);
    final target = space.navTarget;
    final legs = _planRide(exit.node);
    space
      ..laneAutopilot = legs.isNotEmpty
      ..laneTurn = 0
      ..laneTurnInput = 0
      ..laneTravel = null
      ..lanesEntered += 1
      ..dockedAt = null;
    if (legs.isNotEmpty) {
      _rideLeg(legs.first, last: legs.length == 1, speed: speed);
      feedbackMessage.value = 'Autopilot zu ${target!.name}: ${legs.first.lane.name} · ${legs.first.lane.destinationLabel(legs.first.direction)}. [E] hält am nächsten Ausstieg, [A/D] abbiegen.';
      return true;
    }
    _startTravel(LaneTravel(lane: lane, direction: direction, position: exit.s, speed: speed));
    final near = target != null ? ' ${target.name} ist von hier aus frei schneller erreicht.' : '';
    feedbackMessage.value = '${lane.name}: ${lane.destinationLabel(direction)}.$near [E] hält am nächsten Ausstieg, [A/D] abbiegen.';
    return true;
  }

  /// Ändert sich das Navigationsziel während der Fahrt, plant der
  /// Autopilot ab dem nächsten Ausstieg neu.
  void _replanRide() {
    final travel = space.laneTravel;
    if (travel == null) return;
    space.laneTurn = 0;
    if (space.navTarget == null) {
      space.laneAutopilot = false;
      travel
        ..stopAt = null
        ..transfer = false;
      return;
    }
    space.laneAutopilot = true;
    travel
      ..stopAt = _nextUsableExit(travel).s
      ..transfer = true;
    _clampToBreak(travel);
  }

  /// Nächster Ausstieg in Fahrtrichtung, an dem man halten kann — nicht
  /// ausgefallen und nicht hinter einer Unterbrechung.
  LaneExit _nextUsableExit(LaneTravel travel) {
    final network = space.network;
    final minimum = math.max(1.0, travel.brakingDistance);
    final breakAt = network.breakAhead(travel.lane, travel.position, travel.direction);
    for (final entry in network.exitsAhead(travel.lane, travel.position, travel.direction)) {
      if (entry.distance < minimum && entry.exit != breakAt) continue;
      if (entry.exit == breakAt) return entry.exit;
      if (!network.nodeBroken(entry.exit.node)) return entry.exit;
    }
    return travel.nextExit();
  }

  /// Taste E auf der Route: Halt am nächsten Ausstieg; ein zweites E
  /// während des Bremsens steigt sofort aus.
  void _requestLaneStop() {
    final travel = space.laneTravel!;
    final exit = _nextUsableExit(travel);
    final planned = space.laneAutopilot || travel.transfer;
    space
      ..laneAutopilot = false
      ..laneTurn = 0;
    if (!planned && (travel.stopAt == exit.s || travel.remaining <= travel.brakingDistance + 1)) {
      _leaveLane(arrived: false);
      return;
    }
    travel
      ..stopAt = exit.s
      ..transfer = false;
    feedbackMessage.value = 'Halt am nächsten Ausstieg. Nochmal [E] steigt sofort aus.';
  }

  /// Verlässt die Reiseroute — am Ausstieg oder sofort per Taste.
  void _leaveLane({required bool arrived}) {
    final travel = space.laneTravel;
    if (travel == null) return;
    space
      ..laneTravel = null
      ..laneAutopilot = false
      ..laneTurn = 0
      ..lanesExited += 1;
    final flight = space.flight;
    final exitSpeed = shipFlightStats.maxSpeed * (arrived ? 0.4 : 0.8);
    flight
      ..vx = flight.headingX * exitSpeed
      ..vy = flight.headingY * exitSpeed;
    final near = _nearestBodyName(flight.x, flight.y);
    if (arrived && space.laneBreakStop) {
      space.laneBreakStop = false;
      feedbackMessage.value = 'Route unterbrochen — Ausstieg vor dem Schaden. Weiter im freien Flug, oder den Abschnitt mit [E] reparieren.';
      return;
    }
    feedbackMessage.value = arrived
        ? 'Ausstieg der ${travel.lane.name} erreicht${near == null ? '' : ' — $near ist nicht weit'}.'
        : 'Aus der ${travel.lane.name} ausgestiegen.';
  }

  /// Name des nächsten Planeten, Mondes oder der nächsten Station im
  /// Umkreis von 2500 Einheiten.
  String? _nearestBodyName(double x, double y) {
    String? name;
    var best = 2500.0;
    for (final body in space.system.bodies) {
      if (body.type == CelestialBodyType.star) continue;
      final d = body.distanceTo(x, y) - body.radius;
      if (d < best) {
        best = d;
        name = body.name;
      }
    }
    return name;
  }

  void _burnFuel(double thrustSeconds) {
    if (thrustSeconds <= 0 || outOfFuel) return;
    space.fuelDebt += thrustSeconds * fuelPerThrustSecond;
    if (space.fuelDebt < 1) return;
    final whole = space.fuelDebt.floor();
    space.fuelDebt -= whole;
    ship.cargo.remove(Resource.fuel, math.min(whole, ship.cargo.count(Resource.fuel)));
    if (outOfFuel) {
      feedbackMessage.value = 'Treibstoff leer — Notantrieb aktiv. An einer Station kannst du tanken.';
    }
  }

  /// Startet das Schiff vom eigenen Landepad in den Orbit der Heimatwelt.
  bool launchShip() {
    // In einer Landezone steht das Schiff auf seinem Landeplatz dort.
    if (onExpedition) return takeOffFromExpedition();
    if (!shipAssembled) {
      feedbackMessage.value = 'Du hast noch kein Schiff — es entsteht in der Werft.';
      return false;
    }
    if (!_isNearBuildingType(BuildingType.landingPad, 2, ownedOnly: true)) {
      feedbackMessage.value = 'Starten kannst du nur von deinem eigenen Landepad.';
      return false;
    }
    final firstFlight = !launched;
    launched = true;
    _enterSpaceNear(space.system.homePlanet);
    if (firstFlight) {
      spaceTutorial
        ..stepIndex = 0
        ..dismissed = false
        ..hidden = false;
      tutorialRevision.value++;
      feedbackMessage.value = 'Abgehoben! Du bist jetzt ein Void Trader. Das Flugtutorial zeigt dir die Steuerung.';
    } else {
      feedbackMessage.value = 'Abgehoben — du bist im Orbit der Heimatwelt.';
    }
    return true;
  }

  /// Setzt das Schiff neben [body] in den Weltraum, mit der Nase zur
  /// Handelsstation bzw. ([faceAway]) von der Sonne weg.
  void _enterSpaceNear(CelestialBody body, {bool faceAway = false}) {
    // Unerkundete Systeme haben keine Station — dann von der Sonne weg.
    final station = faceAway ? null : space.system.stations.firstOrNull;
    final dx = station == null ? body.x : station.x - body.x;
    final dy = station == null ? body.y : station.y - body.y;
    final length = math.sqrt(dx * dx + dy * dy);
    final flight = space.flight
      ..x = body.x + dx / length * (body.radius + 70)
      ..y = body.y + dy / length * (body.radius + 70)
      ..vx = 0
      ..vy = 0
      ..angle = math.atan2(dx, -dy);
    space.dockedAt = null;
    space.input.clear();
    space.toolHeld = false;
    space.firing = false;
    space.shield = shipStats.shieldCapacity;
    _setMode(GameMode.space);
    _snapSpaceCamera(flight);
  }

  /// Taste E bzw. Aktionsknopf im Weltraum: andocken, abdocken, landen —
  /// je nachdem, was in Reichweite ist.
  bool spaceInteract() {
    if (space.inLane) {
      _requestLaneStop();
      return true;
    }
    if (space.docked) {
      undock();
      return true;
    }
    final site = nearbySite;
    if (site != null && !space.lootedSites.contains(site.id)) return exploreSite(site);
    final buildSite = nearbyBuildSite;
    if (buildSite != null && space.nearbyBody == null) return deliverToConstruction(buildSite);
    final repair = laneRepairOption;
    if (repair != null && space.nearbyBody == null) return repairLane(repair);
    final boarding = space.boardingOption;
    final body = space.nearbyBody;
    if (boarding != null && body == null) return enterLane(boarding.lane, boarding.exit, boarding.direction);
    if (body == null) {
      feedbackMessage.value = 'Nichts in Reichweite — flieg näher an eine Station oder einen Planeten.';
      return false;
    }
    switch (body.type) {
      case CelestialBodyType.station:
        space.dockedAt = body.id;
        space.flight
          ..vx = 0
          ..vy = 0;
        feedbackMessage.value = 'Angedockt an ${body.name}.';
        return true;
      case CelestialBodyType.homePlanet:
        return landOnHomePlanet();
      case CelestialBodyType.planet:
      case CelestialBodyType.moon:
        return landOnPlanet(body);
      case CelestialBodyType.gasGiant:
        feedbackMessage.value = '${body.name}: Gas schöpfen kann man mit einem Gas-Sammler (Modul).';
        return false;
      case CelestialBodyType.stargate:
        return useStargate(body);
      case CelestialBodyType.star:
        return false;
    }
  }

  void undock() {
    final station = space.dockedStation;
    space.dockedAt = null;
    if (station != null) feedbackMessage.value = 'Abgedockt von ${station.name}.';
  }

  /// Landet auf der Heimatwelt: zurück aufs eigene Landepad im Dorf.
  bool landOnHomePlanet() {
    final pad = _inSite(home, () => _ownLandingPad);
    final spot = pad == null
        ? vt_world.villageSpots[vt_world.VillageSpot.playerSpawn]!
        : (x: pad.x + BuildingType.landingPad.footprint.width, y: pad.y);
    _enterSettlement(home, spot);
    space.input.clear();
    _setMode(GameMode.planet);
    feedbackMessage.value = 'Gelandet. Dein Schiff steht auf dem Landepad — von dort startest du wieder.';
    return true;
  }

  ({int x, int y})? get _ownLandingPad {
    for (final owned in ownedBuildings) {
      if (owned.z != vt_world.ZLevel.surface) continue;
      if (simulationWorld.buildingAt(owned.x, owned.y, owned.z) == BuildingType.landingPad) {
        return (x: owned.x, y: owned.y);
      }
    }
    return null;
  }

  void _setMode(GameMode next) {
    if (mode.value == next) return;
    mode.value = next;
    _modeSwitchFrame = _frame;
    showSystemMap.value = false;
    planetScan.value = null;
    openBuilding.value = null;
    dialog.value = null;
    if (activeTool.value == ToolMode.build) closeBuildMenu();
    camera.world = switch (next) {
      GameMode.space => spaceWorld,
      GameMode.planet => world,
    };
    if (hasLayout) {
      camera.viewfinder.zoom = _sceneZoom;
    }
  }

  /// Ganzzahliger Zoom im Weltraum: etwas mehr Überblick als zu Fuß, aber
  /// dieselbe Pixelgröße oder eine Stufe kleiner.
  static double spaceZoomForWidth(double width) {
    final pixelScale = (width / (30 * 16)).floor().clamp(2, 5);
    return pixelScale * 16 / VoidTraderGame.tileSize;
  }

  /// Kamera mit leichtem Vorlauf in Flugrichtung, auf ganze Bildschirm-
  /// pixel gerundet.
  void _updateSpaceCamera(double dt) {
    final flight = space.flight;
    // Vorlauf in Flugrichtung, begrenzt — auf Reiserouten bliebe das
    // Schiff sonst am Bildrand.
    var targetLeadX = flight.vx * 0.35;
    var targetLeadY = flight.vy * 0.35;
    final lead = math.sqrt(targetLeadX * targetLeadX + targetLeadY * targetLeadY);
    if (lead > 160) {
      targetLeadX *= 160 / lead;
      targetLeadY *= 160 / lead;
    }
    final blend = 1 - math.exp(-3 * dt);
    _cameraLead
      ..x += (targetLeadX - _cameraLead.x) * blend
      ..y += (targetLeadY - _cameraLead.y) * blend;
    final zoom = camera.viewfinder.zoom;
    camera.viewfinder.position = Vector2(
      ((flight.x + _cameraLead.x) * zoom).roundToDouble() / zoom,
      ((flight.y + _cameraLead.y) * zoom).roundToDouble() / zoom,
    );
  }

  void _snapSpaceCamera(ShipFlight flight) {
    _cameraLead.setZero();
    camera.viewfinder.position = Vector2(flight.x, flight.y);
  }

  /// Weltposition eines Körpers (für Tutorial- und Navigationspfeil).
  Vector2 spacePositionOf(CelestialBody body) => Vector2(body.x, body.y);

  /// Setzt das Navigationsziel (Karte oder Tipp); erneut gewählt hebt es auf.
  void setNavTarget(String? bodyId) {
    if (bodyId != null && space.navTargetId == bodyId) {
      space.navTargetId = null;
      _replanRide();
      feedbackMessage.value = 'Navigationsziel aufgehoben.';
      return;
    }
    space.navTargetId = bodyId;
    _replanRide();
    final body = space.navTarget;
    if (body != null) {
      feedbackMessage.value = space.inLane ? 'Autopilot: Kurs auf ${body.name} ab dem nächsten Ausstieg.' : 'Kurs auf ${body.name} — folge dem blauen Pfeil.';
    }
  }

  /// Tipp/Klick in der Flugszene: wählt den angetippten Körper als Ziel.
  void selectBodyAt(Vector2 worldPosition) {
    CelestialBody? hit;
    for (final body in space.system.bodies) {
      if (body.type == CelestialBodyType.star) continue;
      if (body.distanceTo(worldPosition.x, worldPosition.y) <= body.radius + 24) hit = body;
    }
    if (hit != null) setNavTarget(hit.id);
  }

  /// Taste M bzw. Kartenknopf: Systemkarte im Weltraum.
  void toggleSpaceMap() {
    if (!inSpace) {
      feedbackMessage.value = launched
          ? 'Die Systemkarte gibt es im Cockpit — starte vom eigenen Landepad.'
          : 'Ins All kommst du erst mit eigenem Schiff — Ziel von Akt 3.';
      return;
    }
    showSystemMap.value = !showSystemMap.value;
    if (showSystemMap.value) {
      space.mapOpened = true;
      intelSystemId.value = null;
    }
  }

  /// Hinweis, was Taste E gerade tut, oder `null`.
  String? get spaceInteractionHint {
    final travel = space.laneTravel;
    if (travel != null) {
      final String action;
      if (space.laneAutopilot) {
        action = 'Autopilot zu ${space.navTarget?.name ?? 'Ziel'} · [E] Halt am nächsten Ausstieg';
      } else if (space.laneTurn != 0) {
        action = 'biegt an der nächsten Kreuzung ${space.laneTurn > 0 ? 'rechts' : 'links'} ab · [E] Halt';
      } else {
        action = travel.stopAt == null ? '[E] Halt am nächsten Ausstieg' : 'hält am Ausstieg · [E] sofort aussteigen';
      }
      return '${travel.lane.name} · ${travel.lane.destinationLabel(travel.direction)} · $action · [A/D] abbiegen';
    }
    if (space.docked) return '[E] Abdocken';
    if (jumpCharging) return 'Sprungantrieb lädt … ${space.jumpCharge.ceil()} s';
    final target = space.jumpTarget == null ? null : galaxy.system(space.jumpTarget!);
    if (target != null && jumpDrive != null) {
      return outsideGravityWell
          ? '[J] Sprung nach ${target.name} (${jumpFuelTo(target)} Treibstoff, Hyperraum $hyperspacePercentHere %)'
          : 'Sprungziel ${target.name}: aus dem Schwerefeld fliegen (noch ${((gravityWellRadius - math.sqrt(space.flight.x * space.flight.x + space.flight.y * space.flight.y)) / 1000).toStringAsFixed(1)} km)';
    }
    final site = nearbySite;
    if (site != null && !space.lootedSites.contains(site.id)) {
      return site.kind == SiteKind.wreck ? '[E] ${site.name} durchsuchen' : '[E] ${site.name} scannen';
    }
    final body = space.nearbyBody;
    final buildSite = nearbyBuildSite;
    if (body == null && buildSite != null) return '[E] Baustelle ${buildSite.label} beliefern (fehlt: ${missingLabel(buildSite)})';
    final repair = laneRepairOption;
    if (body == null && repair != null) return '[E] ${repair.label} reparieren (${costLabel(repair.cost)})';
    final boarding = space.boardingOption;
    if (body == null && boarding != null) {
      return '[E] ${boarding.lane.name} · ${boarding.lane.destinationLabel(boarding.direction)} (Nase bestimmt die Richtung)';
    }
    if (body == null) return null;
    return switch (body.type) {
      CelestialBodyType.station => '[E] Andocken: ${body.name}',
      CelestialBodyType.homePlanet => '[E] Landen: ${body.name}',
      CelestialBodyType.planet || CelestialBodyType.moon => switch (colonies[body.id]) {
        final record? when record.occupiedBy != null => '${body.name}: besetzt von ${record.occupiedBy}',
        final record? when record.lost => '[E] Landen: ${body.name} (Ruine)',
        _ => '[E] Landen: ${body.name} (${isColony(body.id) ? 'Kolonie' : 'Landezone'})',
      },
      CelestialBodyType.gasGiant => '${body.name} — Gas-Sammler nötig',
      CelestialBodyType.stargate =>
        body.leadsTo == null
            ? (space.gateWarned ? '[E] SPRINGEN — kein Rückweg!' : '[E] Sternentor (unkalibriert)')
            : '[E] Sprung: ${body.name}',
      CelestialBodyType.star => null,
    };
  }

  /// Name des nächstgelegenen Körpers, fürs HUD („bei Heimatwelt“).
  String get spaceLocationLabel {
    if (space.docked) return 'Angedockt: ${space.dockedStation!.name}';
    if (space.inLane) return space.laneTravel!.lane.name;
    CelestialBody? nearest;
    var best = double.infinity;
    for (final body in space.system.bodies) {
      final distance = body.distanceTo(space.flight.x, space.flight.y) - body.radius;
      if (distance < best) {
        best = distance;
        nearest = body;
      }
    }
    if (space.system.belts.any((b) => b.contains(space.flight.x, space.flight.y))) return 'Asteroidengürtel';
    final range = space.system.trainingRange;
    if (range != null) {
      final dx = range.x - space.flight.x;
      final dy = range.y - space.flight.y;
      if (dx * dx + dy * dy < 700 * 700) return 'Schießstand';
    }
    if (nearest == null || best > 1500) return space.system.name;
    return 'bei ${nearest.name}';
  }

  /// Markt, Treibstoff und Sortiment der angedockten Station (Rolle aus
  /// dem Systemgenerator, im Startsystem feste Tabellen).
  StationProfile? get dockedProfile {
    final station = space.dockedStation;
    return station == null ? null : stationProfileFor(station.id, role: station.role);
  }

  /// Treibstoffpreis an der angedockten Station.
  int get fuelPriceHere => dockedProfile?.fuelPrice ?? stationFuelPriceFor('');

  /// Tankt an der angedockten Station voll (so weit die Credits reichen).
  /// Gibt die getankte Menge zurück.
  int refuel() {
    final station = space.dockedStation;
    if (station == null) {
      feedbackMessage.value = 'Tanken kann man nur angedockt an einer Station.';
      return 0;
    }
    final missing = Ship.fuelCapacity - ship.cargo.count(Resource.fuel);
    if (missing <= 0) {
      feedbackMessage.value = 'Der Tank ist voll.';
      return 0;
    }
    final unitPrice = fuelPriceHere;
    final affordable = inventory.count(Resource.credits) ~/ unitPrice;
    final amount = math.min(missing, affordable);
    if (amount <= 0) {
      feedbackMessage.value = 'Nicht genug Credits zum Tanken ($unitPrice je Einheit).';
      return 0;
    }
    inventory.remove(Resource.credits, amount * unitPrice);
    ship.cargo.add(Resource.fuel, amount);
    feedbackMessage.value = '$amount Treibstoff getankt für ${amount * unitPrice} Credits.';
    return amount;
  }

  /// Markt der angedockten Station, oder `null`.
  StationMarket? get dockedMarket {
    final market = dockedProfile?.market;
    if (market == null || !research.knows(SkillId.broker)) return market;
    // Quote, Einzelverkauf und „Alles verkaufen“ nutzen dieselbe Preisliste.
    final prices = <Resource, int>{};
    for (final entry in market.buys.entries) {
      final offer = entry.value + entry.value ~/ 10;
      prices[entry.key] = math.min(offer, market.sells[entry.key] ?? offer);
    }
    return StationMarket(sells: market.sells, buys: prices);
  }

  /// Kauft [amount] Einheiten [resource] an der angedockten Station in den
  /// Frachtraum. Gibt die gekaufte Menge zurück (weniger, wenn Credits oder
  /// Laderaum nicht reichen).
  int buyAtStation(Resource resource, int amount) {
    final market = dockedMarket;
    final price = market?.sells[resource];
    if (market == null || price == null) {
      feedbackMessage.value = 'Das gibt es hier nicht zu kaufen.';
      return 0;
    }
    final affordable = inventory.count(Resource.credits) ~/ price;
    final bought = [amount, affordable, ship.freeCargoSpace].reduce(math.min);
    if (bought <= 0) {
      feedbackMessage.value = affordable <= 0 ? 'Nicht genug Credits ($price je Einheit).' : 'Laderaum voll.';
      return 0;
    }
    inventory.remove(Resource.credits, bought * price);
    ship.cargo.add(resource, bought);
    feedbackMessage.value = '$bought ${VoidTraderGame.resourceLabel(resource)} gekauft für ${bought * price} Credits.';
    return bought;
  }

  /// Verkauft [amount] Einheiten [resource] aus dem Frachtraum an die
  /// angedockte Station. Gibt die erzielten Credits zurück.
  int sellAtStation(Resource resource, int amount) {
    final market = dockedMarket;
    final price = market?.buys[resource];
    if (market == null || price == null) {
      feedbackMessage.value = 'Das kauft diese Station nicht an.';
      return 0;
    }
    final sold = math.min(amount, ship.cargo.count(resource));
    if (sold <= 0) {
      feedbackMessage.value = 'Keine ${VoidTraderGame.resourceLabel(resource)} an Bord.';
      return 0;
    }
    ship.cargo.remove(resource, sold);
    inventory.add(Resource.credits, sold * price);
    feedbackMessage.value = '$sold ${VoidTraderGame.resourceLabel(resource)} verkauft für ${sold * price} Credits.';
    return sold * price;
  }

  /// Verkauft alles im Frachtraum, was die angedockte Station ankauft.
  int sellDockedShipCargo() {
    final market = dockedMarket;
    if (market == null) {
      feedbackMessage.value = 'Hier gibt es keine Handelsstation.';
      return 0;
    }
    var total = 0;
    for (final entry in market.buys.entries) {
      final amount = ship.cargo.count(entry.key);
      if (amount <= 0) continue;
      ship.cargo.remove(entry.key, amount);
      total += amount * entry.value;
    }
    inventory.add(Resource.credits, total);
    feedbackMessage.value = total > 0 ? 'Fracht verkauft für $total Credits.' : 'Nichts an Bord, was diese Station ankauft.';
    return total;
  }

  /// Menü der angedockten Station fürs HUD.
  StationMenuState? get stationMenu {
    final station = space.dockedStation;
    final market = dockedMarket;
    if (station == null || market == null) return null;
    return StationMenuState(
      stationId: station.id,
      title: station.name,
      description: station.description,
      credits: inventory.count(Resource.credits),
      cargoUsed: ship.cargoUsed,
      cargoCapacity: ship.cargoCapacity,
      fuel: ship.cargo.count(Resource.fuel),
      fuelCapacity: Ship.fuelCapacity,
      fuelPrice: fuelPriceHere,
      goods: [
        for (final resource in market.goods)
          MarketRow(resource: resource, inCargo: ship.cargo.count(resource), buyPrice: market.sells[resource], sellPrice: market.buys[resource]),
      ],
    );
  }

  /// Spielstand der Flugszene.
  Map<String, Object?> spaceToJson() => {
    'inSpace': inSpace,
    'expedition': expedition?.body.id,
    'zones': expeditionsToJson(),
    'x': space.flight.x,
    'y': space.flight.y,
    'angle': space.flight.angle,
    'docked': space.dockedAt,
    'nav': space.navTargetId,
    'orbitTime': space.system.time,
    'system': space.system.id,
    'systems': {...systemStates, space.system.id: _systemStateToJson(space)},
    'visited': visitedSystems.toList(),
    'playerId': playerId,
    'constructions': constructionsToJson(),
    'constructionCounter': constructionCounter,
    'hyperspace': hyperspace.toJson(),
    'satellites': satellites.toJson(),
    'tutorial': spaceTutorial.toJson(),
    'looted': space.lootedSites.toList(),
    'discovered': space.discoveredSites.toList(),
    'asteroids': [
      for (final asteroid in space.asteroids)
        if (asteroid.remaining != VoidTraderSpaceTools.initialAsteroidAmount(asteroid)) [asteroid.id, asteroid.remaining, space.asteroidRespawn[asteroid.id] ?? 0],
    ],
  };

  /// Stellt [spaceToJson] wieder her; war man im All, geht es dort weiter.
  void restoreSpaceFromJson(Map<String, dynamic> json) {
    final systems = json['systems'];
    systemStates.clear();
    if (systems is Map) {
      for (final entry in systems.entries) {
        if (entry.value is Map) systemStates[entry.key as String] = (entry.value as Map).cast<String, dynamic>();
      }
    }
    visitedSystems.addAll((json['visited'] as List? ?? const []).cast<String>());
    final field = json['hyperspace'];
    if (field is Map) hyperspace = HyperspaceField.fromJson(field.cast<String, dynamic>()) ?? hyperspace;
    final network = json['satellites'];
    if (network is Map) satellites = SatelliteNetwork.fromJson(network.cast<String, dynamic>());
    // Ältere Stände: besuchte Systeme nachzählen.
    final uncounted = visitedSystems.length - 1 - research.stat(StatId.systemsVisited);
    if (uncounted > 0) research.record(StatId.systemsVisited, uncounted);
    if (json['playerId'] case final String id) playerId = id;
    restoreConstructionsFromJson(json['constructions'] as List? ?? const []);
    constructionCounter = (json['constructionCounter'] as num?)?.toInt() ?? constructions.length;
    final systemId = json['system'] as String? ?? space.system.id;
    final touched = constructions.any((c) => c.complete && (c.systemId == systemId || c.target == systemId));
    if ((systemId != space.system.id || touched) && galaxy.system(systemId) != null) {
      space = SpaceState(buildSystem(systemId));
      _replaceSpaceWorld();
    }
    _applyRepairs(space, (systemStates[space.system.id]?['repairs'] as List? ?? const []).cast<String>());
    space.seenBodies.addAll((systemStates[space.system.id]?['seen'] as List? ?? const []).cast<String>());
    final orbitTime = (json['orbitTime'] as num?)?.toDouble();
    if (orbitTime != null) {
      space.system.advanceTo(orbitTime);
      advanceAsteroids(space.asteroids, orbitTime);
    }
    final flight = space.flight;
    flight
      ..x = (json['x'] as num?)?.toDouble() ?? flight.x
      ..y = (json['y'] as num?)?.toDouble() ?? flight.y
      ..angle = (json['angle'] as num?)?.toDouble() ?? 0
      ..vx = 0
      ..vy = 0;
    final docked = json['docked'] as String?;
    space.dockedAt = docked != null && space.system.body(docked) != null ? docked : null;
    final nav = json['nav'] as String?;
    space.navTargetId = nav != null && space.system.body(nav) != null ? nav : null;
    space.lootedSites
      ..clear()
      ..addAll((json['looted'] as List? ?? const []).cast<String>());
    space.discoveredSites
      ..clear()
      ..addAll((json['discovered'] as List? ?? const []).cast<String>());
    space.asteroidRespawn.clear();
    for (final raw in (json['asteroids'] as List? ?? const [])) {
      final entry = raw as List;
      final id = (entry[0] as num).toInt();
      if (id < 0 || id >= space.asteroids.length) continue;
      space.asteroids[id].remaining = (entry[1] as num).toInt();
      final respawn = (entry[2] as num).toDouble();
      if (respawn > 0) space.asteroidRespawn[id] = respawn;
    }
    final tutorialJson = json['tutorial'];
    if (tutorialJson is Map) spaceTutorial.restoreFromJson(tutorialJson.cast<String, dynamic>());
    space.shield = shipStats.shieldCapacity;
    final zones = json['zones'];
    if (zones is Map) restoreExpeditionsFromJson(zones.cast<String, dynamic>());
    final zoneBody = json['expedition'] is String ? space.system.body(json['expedition'] as String) : null;
    if (zoneBody != null && launched) {
      // Die Figur bleibt, wo sie beim Speichern stand.
      final position = player.position.clone();
      landOnPlanet(zoneBody, arrive: false);
      player.position = position;
      _updateFieldOfView();
      return;
    }
    if (json['inSpace'] == true && launched) {
      _setMode(GameMode.space);
      _snapSpaceCamera(flight);
    }
  }

  /// Radarkontakte im Umkreis [radarRange] relativ zum Schiff.
  List<RadarContact> radarContacts() {
    final flight = space.flight;
    final range = radarRange;
    final contacts = <RadarContact>[];
    for (final body in space.system.bodies) {
      final dx = body.x - flight.x;
      final dy = body.y - flight.y;
      if (dx * dx + dy * dy > (range + body.radius) * (range + body.radius)) continue;
      contacts.add(RadarContact(dx: dx, dy: dy, kind: _radarKindOf(body), radius: body.radius, label: body.name));
    }
    final detail = shipStats.radarDetail;
    for (final asteroid in space.asteroids) {
      if (asteroid.depleted) continue;
      final dx = asteroid.x - flight.x;
      final dy = asteroid.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      // Ab Detailgrad 2 unterscheidet das Radar Erz und Kristall.
      final kind = detail < 2
          ? RadarKind.asteroid
          : switch (asteroid.kind) {
              AsteroidKind.rock => RadarKind.asteroid,
              AsteroidKind.ore => RadarKind.oreAsteroid,
              AsteroidKind.crystal => RadarKind.crystalAsteroid,
            };
      contacts.add(RadarContact(dx: dx, dy: dy, kind: kind, radius: asteroid.radius));
    }
    for (final site in space.system.sites) {
      if (site.kind == SiteKind.wreck && detail < 2) continue;
      if (site.kind == SiteKind.anomaly && detail < 3) continue;
      final dx = site.x - flight.x;
      final dy = site.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      contacts.add(
        RadarContact(dx: dx, dy: dy, kind: site.kind == SiteKind.wreck ? RadarKind.wreck : RadarKind.anomaly, radius: 10, label: site.name),
      );
    }
    for (final target in space.combat?.targets ?? const <CombatTarget>[]) {
      if (!target.alive) continue;
      final dx = target.x - flight.x;
      final dy = target.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      contacts.add(RadarContact(dx: dx, dy: dy, kind: RadarKind.target, radius: target.radius));
    }
    for (final f in flyingFreighters) {
      final dx = f.x - flight.x;
      final dy = f.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      contacts.add(RadarContact(dx: dx, dy: dy, kind: RadarKind.freighter, radius: 10, label: 'Transporter ${f.id}'));
    }
    for (final f in colonyFreighterShips) {
      final dx = f.x - flight.x;
      final dy = f.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      contacts.add(RadarContact(dx: dx, dy: dy, kind: RadarKind.freighter, radius: 10, label: f.label));
    }
    for (final node in space.network.nodes) {
      final dx = node.x - flight.x;
      final dy = node.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      contacts.add(RadarContact(dx: dx, dy: dy, kind: RadarKind.ring, radius: 8));
    }
    return contacts;
  }

  /// Radarreichweite aus dem Sensor-Modul.
  double get radarRange => shipStats.radarRange;

  static RadarKind _radarKindOf(CelestialBody body) => switch (body.type) {
    CelestialBodyType.star => RadarKind.star,
    CelestialBodyType.station => RadarKind.station,
    CelestialBodyType.stargate => RadarKind.gate,
    _ => RadarKind.planet,
  };
}

/// Was ein Radarkontakt ist (Farbe/Form auf dem Radar).
enum RadarKind { star, planet, station, gate, asteroid, oreAsteroid, crystalAsteroid, ring, wreck, anomaly, target, freighter }

/// Ein Kontakt auf dem Radar, relativ zum Schiff.
class RadarContact {
  final double dx;
  final double dy;
  final RadarKind kind;
  final double radius;
  final String? label;

  const RadarContact({required this.dx, required this.dy, required this.kind, required this.radius, this.label});
}

/// Eine Zeile des Stationsmarkts.
class MarketRow {
  final Resource resource;
  final int inCargo;

  /// Preis, zu dem die Station verkauft (`null`: verkauft sie nicht).
  final int? buyPrice;

  /// Preis, zu dem die Station ankauft (`null`: kauft sie nicht an).
  final int? sellPrice;

  const MarketRow({required this.resource, required this.inCargo, this.buyPrice, this.sellPrice});
}

/// Inhalt des Stationsmenüs (Markt, Dienste).
class StationMenuState {
  final String stationId;
  final String title;
  final String description;
  final int credits;
  final int cargoUsed;
  final int cargoCapacity;
  final int fuel;
  final int fuelCapacity;
  final int fuelPrice;
  final List<MarketRow> goods;

  const StationMenuState({
    required this.stationId,
    required this.title,
    required this.description,
    required this.credits,
    required this.cargoUsed,
    required this.cargoCapacity,
    required this.fuel,
    required this.fuelCapacity,
    required this.fuelPrice,
    required this.goods,
  });
}
