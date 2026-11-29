part of '../void_trader_game.dart';

/// Wo der Spieler gerade ist: zu Fuß auf dem Planeten oder im Schiff.
enum GameMode { planet, space }

/// Zustand der Flugszene (Weltraum-Roadmap 29.11.2026): Schiffsposition,
/// Eingaben, Andockstatus, Navigationsziel und die Asteroiden des Systems.
class SpaceState {
  final StarSystem system;
  final List<Asteroid> asteroids;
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

  SpaceState(this.system) : asteroids = system.generateAsteroids();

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

  /// Preis je Einheit Treibstoff an der Station (vor Preisfaktor).
  static const int fuelPrice = 3;

  bool get inSpace => mode.value == GameMode.space;

  /// Flugwerte des Schiffs (Etappe 3 berechnet sie aus den Modulen).
  FlightStats get shipFlightStats => const FlightStats();

  bool get outOfFuel => ship.cargo.count(Resource.fuel) <= 0;

  /// Ein Schritt der Flugszene.
  void _tickSpace(double dt) {
    final flight = space.flight;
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
    if (bumped && space.bumpCooldown <= 0) {
      space.bumpCooldown = 3;
      feedbackMessage.value = 'Abgeprallt — der Bugschild hält. Im Startsystem nimmt das Schiff keinen Schaden.';
    }
  }

  static const double _shipRadius = 16;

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
  /// Handelsstation.
  void _enterSpaceNear(CelestialBody body) {
    final station = space.system.stations.first;
    final dx = station.x - body.x;
    final dy = station.y - body.y;
    final length = math.sqrt(dx * dx + dy * dy);
    final flight = space.flight
      ..x = body.x + dx / length * (body.radius + 70)
      ..y = body.y + dy / length * (body.radius + 70)
      ..vx = 0
      ..vy = 0
      ..angle = math.atan2(dx, -dy);
    space.dockedAt = null;
    space.input.clear();
    _setMode(GameMode.space);
    _snapSpaceCamera(flight);
  }

  /// Taste E bzw. Aktionsknopf im Weltraum: andocken, abdocken, landen —
  /// je nachdem, was in Reichweite ist.
  bool spaceInteract() {
    if (space.docked) {
      undock();
      return true;
    }
    final body = space.nearbyBody;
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
        feedbackMessage.value = '${body.name}: Landezonen auf anderen Welten kommen bald.';
        return false;
      case CelestialBodyType.gasGiant:
        feedbackMessage.value = '${body.name}: Gas schöpfen kann man mit einem Gas-Sammler (Modul).';
        return false;
      case CelestialBodyType.stargate:
        feedbackMessage.value = 'Sternentor: Gate-Lizenz erforderlich.';
        return false;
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
    final pad = _ownLandingPad;
    final spot = pad == null
        ? vt_world.villageSpots[vt_world.VillageSpot.playerSpawn]!
        : (x: pad.x + BuildingType.landingPad.footprint.width, y: pad.y);
    currentZLevel.value = vt_world.ZLevel.surface;
    player.position = _pixelForWorldTile(spot.x, spot.y);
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
    openBuilding.value = null;
    dialog.value = null;
    if (activeTool.value == ToolMode.build) closeBuildMenu();
    camera.world = next == GameMode.space ? spaceWorld : world;
    if (hasLayout) {
      camera.viewfinder.zoom = next == GameMode.space ? spaceZoomForWidth(size.x) : VoidTraderGame.zoomForWidth(size.x);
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
    final targetLeadX = flight.vx * 0.35;
    final targetLeadY = flight.vy * 0.35;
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
      feedbackMessage.value = 'Navigationsziel aufgehoben.';
      return;
    }
    space.navTargetId = bodyId;
    final body = space.navTarget;
    if (body != null) feedbackMessage.value = 'Kurs auf ${body.name} — folge dem blauen Pfeil.';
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
    if (showSystemMap.value) space.mapOpened = true;
  }

  /// Hinweis, was Taste E gerade tut, oder `null`.
  String? get spaceInteractionHint {
    if (space.docked) return '[E] Abdocken';
    final body = space.nearbyBody;
    if (body == null) return null;
    return switch (body.type) {
      CelestialBodyType.station => '[E] Andocken: ${body.name}',
      CelestialBodyType.homePlanet => '[E] Landen: ${body.name}',
      CelestialBodyType.planet || CelestialBodyType.moon => '${body.name} — Landezone folgt',
      CelestialBodyType.gasGiant => '${body.name} — Gas-Sammler nötig',
      CelestialBodyType.stargate => 'Sternentor — Gate-Lizenz erforderlich',
      CelestialBodyType.star => null,
    };
  }

  /// Name des nächstgelegenen Körpers, fürs HUD („bei Heimatwelt“).
  String get spaceLocationLabel {
    if (space.docked) return 'Angedockt: ${space.dockedStation!.name}';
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
    if (nearest == null || best > 1500) return space.system.name;
    return 'bei ${nearest.name}';
  }

  /// Tankt an der angedockten Station voll. Gibt die getankte Menge zurück.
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
    final unitPrice = math.max(1, (fuelPrice * station.priceMultiplier).round());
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

  /// Menü der angedockten Station.
  BuildingPanelState? get stationPanel {
    final station = space.dockedStation;
    if (station == null) return null;
    final unitPrice = math.max(1, (fuelPrice * station.priceMultiplier).round());
    final fuel = ship.cargo.count(Resource.fuel);
    return BuildingPanelState(
      title: station.name,
      info: [
        station.description,
        if (station.priceMultiplier != 1) 'Preisniveau ×${station.priceMultiplier.toStringAsFixed(1)}',
        'Fracht ${ship.cargoUsed}/${ship.cargoCapacity} · Treibstoff $fuel/${Ship.fuelCapacity}',
      ],
      actions: [
        BuildingAction(label: 'Fracht verkaufen', run: () => sellDockedShipCargo()),
        BuildingAction(label: 'Vorräte kaufen', run: () => buyStationSupplies()),
        BuildingAction(
          label: 'Volltanken',
          detail: '$unitPrice Credits je Einheit',
          enabled: fuel < Ship.fuelCapacity,
          blockedReason: 'Tank voll',
          run: () => refuel(),
        ),
        BuildingAction(label: 'Abdocken', run: undock),
      ],
    );
  }

  /// Verkauft die gesamte Schiffsfracht an der angedockten Station.
  int sellDockedShipCargo() {
    final current = space.dockedStation;
    if (current == null) {
      feedbackMessage.value = 'Hier gibt es keine Handelsstation.';
      return 0;
    }
    var totalEarned = 0;
    for (final entry in stationSellPrices.entries) {
      final amount = ship.cargo.count(entry.key);
      if (amount <= 0) continue;
      ship.cargo.remove(entry.key, amount);
      final earned = (amount * entry.value * current.priceMultiplier).round();
      inventory.add(Resource.credits, earned);
      totalEarned += earned;
    }
    feedbackMessage.value = totalEarned > 0 ? 'Fracht verkauft für $totalEarned Credits.' : 'Keine verkäufliche Fracht an Bord.';
    return totalEarned;
  }

  /// Kauft das feste [stationBuyBundle] an der angedockten Station in den
  /// Frachtraum.
  int buyStationSupplies() {
    final current = space.dockedStation;
    if (current == null) {
      feedbackMessage.value = 'Hier gibt es keine Handelsstation.';
      return 0;
    }
    var totalCost = 0;
    for (final entry in stationBuyBundle.entries) {
      final price = stationBuyPrices[entry.key];
      if (price == null) continue;
      totalCost += (entry.value * price * current.priceMultiplier).round();
    }
    final bundleCargo = stationBuyBundle.entries
        .where((entry) => VoidTraderGame._isTransportableCargo(entry.key))
        .fold(0, (sum, entry) => sum + entry.value);
    if (bundleCargo > ship.freeCargoSpace) {
      feedbackMessage.value = 'Laderaum voll: $bundleCargo Einheiten benötigt, ${ship.freeCargoSpace} frei.';
      return 0;
    }
    if (!inventory.has(Resource.credits, totalCost)) {
      feedbackMessage.value = 'Nicht genug Credits für Vorräte ($totalCost benötigt).';
      return 0;
    }
    inventory.remove(Resource.credits, totalCost);
    for (final entry in stationBuyBundle.entries) {
      ship.cargo.add(entry.key, entry.value);
    }
    feedbackMessage.value = 'Vorräte für $totalCost Credits gekauft.';
    return totalCost;
  }

  /// Spielstand der Flugszene.
  Map<String, Object?> spaceToJson() => {
    'inSpace': inSpace,
    'x': space.flight.x,
    'y': space.flight.y,
    'angle': space.flight.angle,
    'docked': space.dockedAt,
    'nav': space.navTargetId,
    'tutorial': spaceTutorial.toJson(),
  };

  /// Stellt [spaceToJson] wieder her; war man im All, geht es dort weiter.
  void restoreSpaceFromJson(Map<String, dynamic> json) {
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
    final tutorialJson = json['tutorial'];
    if (tutorialJson is Map) spaceTutorial.restoreFromJson(tutorialJson.cast<String, dynamic>());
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
    for (final asteroid in space.asteroids) {
      if (asteroid.depleted) continue;
      final dx = asteroid.x - flight.x;
      final dy = asteroid.y - flight.y;
      if (dx * dx + dy * dy > range * range) continue;
      contacts.add(RadarContact(dx: dx, dy: dy, kind: RadarKind.asteroid, radius: asteroid.radius));
    }
    return contacts;
  }

  /// Radarreichweite (Etappe 3: aus dem Sensor-Modul).
  double get radarRange => 1800;

  static RadarKind _radarKindOf(CelestialBody body) => switch (body.type) {
    CelestialBodyType.star => RadarKind.star,
    CelestialBodyType.station => RadarKind.station,
    CelestialBodyType.stargate => RadarKind.gate,
    _ => RadarKind.planet,
  };
}

/// Was ein Radarkontakt ist (Farbe/Form auf dem Radar).
enum RadarKind { star, planet, station, gate, asteroid }

/// Ein Kontakt auf dem Radar, relativ zum Schiff.
class RadarContact {
  final double dx;
  final double dy;
  final RadarKind kind;
  final double radius;
  final String? label;

  const RadarContact({required this.dx, required this.dy, required this.kind, required this.radius, this.label});
}
