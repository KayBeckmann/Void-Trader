part of '../void_trader_game.dart';

/// Eine Landezone auf einem fremden Planeten oder Mond (Weltraum-Roadmap
/// 29.11.2026, Etappe 5). Seit Kays Wunsch vom 29.11.2026 („Drohnen-Hub auf
/// einem Planeten … Transport-Raumschiffe … zu meiner Basis“) ist jede Zone
/// eine eigene [Settlement]: Man baut dort wie im Dorf, Strom, Lager und
/// Drohnen laufen weiter, wenn man wieder abhebt. Die Welt entsteht aus der
/// vorhandenen Weltgenerierung mit eigenem Seed; dazu kommen Rohstoffadern,
/// der Landeplatz des Schiffs und ein Fundstück.
class ExpeditionState {
  final CelestialBody body;
  final Settlement settlement;

  vt_world.World get world => settlement.world;

  /// `desert`, `ice`, `volcanic` oder `rocky` (Sprite-Satz und Ausbeute).
  String get biome => settlement.biome!;

  /// Linke obere Kachel des Landeplatzes, auf dem das Schiff steht (3×3).
  static const ({int x, int y}) shipAnchor = (x: -1, y: -4);

  /// Startkachel der Spielfigur neben dem Schiff.
  static const ({int x, int y}) spawn = (x: 0, y: -1);

  /// Anker des Fundstücks (Wrack, 3×3), falls es Platz gefunden hat.
  final ({int x, int y})? cache;

  /// Abgebaute Einheiten in dieser Zone (für Anzeige und Tests).
  int mined = 0;

  /// Eine Kolonie auf dem ganzen Planeten statt einer begrenzten Zone
  /// (Roadmap Kolonie 19.12.2026). Landeplatz und Schiff stehen gleich.
  final bool colony;

  ExpeditionState({required this.body, required this.settlement, required this.cache, this.colony = false});

  /// Halbe Kantenlänge der Zone: 64×64 Kacheln.
  static const int radius = 32;

  String get siteId => 'zone-${body.id}';

  /// Wie die Zone heißt (für HUD und Meldungen).
  String get biomeLabel => VoidTraderExpedition.biomeLabelFor(biome);
}

/// Landen, erkunden, abbauen und bauen auf fremden Welten.
extension VoidTraderExpedition on VoidTraderGame {
  /// Ob der Spieler gerade in einer Landezone steht.
  bool get onExpedition => mode.value == GameMode.planet && !_site.isHome;

  /// Landezone, in der der Spieler gerade steht, sonst `null`.
  ExpeditionState? get expedition => onExpedition ? _expeditions[_site.id] : null;

  /// Landezone von [settlement], falls es keine Heimatwelt ist.
  ExpeditionState? expeditionOf(Settlement settlement) => _expeditions[settlement.id];

  /// Biom einer Planetenart (die Heimatwelt hat keins).
  static String biomeFor(PlanetKind? kind) => switch (kind) {
    PlanetKind.desert => 'desert',
    PlanetKind.ice => 'ice',
    PlanetKind.volcanic => 'volcanic',
    _ => 'rocky',
  };

  static String biomeLabelFor(String biome) => switch (biome) {
    'terran' => 'Gemäßigt',
    'desert' => 'Wüste',
    'ice' => 'Eis',
    'volcanic' => 'Vulkan',
    _ => 'Gestein',
  };

  /// Chance auf eine Probe je abgebauter Kachel.
  static const double sampleChance = 0.2;

  /// Was eine Kachel in einem Biom beim Abbau hergibt.
  static Resource? yieldFor(String biome, vt_world.TileType type) => switch (type) {
    vt_world.TileType.stone || vt_world.TileType.rockWall => Resource.stone,
    vt_world.TileType.ore => Resource.ore,
    // Kohle-Kacheln sind auf Eis-, Wüsten- und Gesteinswelten Kristalladern.
    vt_world.TileType.coal => biome == 'volcanic' || biome == 'terran' ? Resource.coal : Resource.crystal,
    vt_world.TileType.forest => switch (biome) {
      'volcanic' => Resource.coal,
      'rocky' => Resource.stone,
      _ => Resource.wood,
    },
    _ => null,
  };

  /// Landet auf [body] (Planet oder Mond, nicht die Heimatwelt). Mit
  /// [arrive] steigen in einer Kolonie die Siedler an Bord aus; beim Laden
  /// eines Spielstands nicht.
  bool landOnPlanet(CelestialBody body, {bool arrive = true}) {
    if (body.type != CelestialBodyType.planet && body.type != CelestialBodyType.moon) return false;
    if (colonies[body.id]?.occupiedBy case final occupier?) {
      feedbackMessage.value = '$occupier lassen dich nicht landen — Rückkauf über den Planetenscan [P].';
      return false;
    }
    final state = _ensureExpedition(body);
    space.input.clear();
    space.toolHeld = false;
    space.firing = false;
    // Kolonien: die Zeit seit dem Abflug nachrechnen, dann läuft sie voll.
    if (colonies[body.id] case final record?) _catchUpColony(record);
    _enterSettlement(state.settlement, ExpeditionState.spawn);
    _setMode(GameMode.planet);
    feedbackMessage.value = state.colony
        ? 'Gelandet in deiner Kolonie ${body.name} (${state.biomeLabel}) — E am Schiff hebt wieder ab.'
        : 'Gelandet auf ${body.name} (${state.biomeLabel}). Erkunde, bau ab oder errichte einen Außenposten — E am Schiff hebt wieder ab.';
    if (state.colony && arrive) _disembarkSettlers(state);
    return true;
  }

  /// Landezone von [body], beim ersten Mal erzeugt.
  ExpeditionState _ensureExpedition(CelestialBody body) =>
      _expeditions.putIfAbsent(body.id, () => isColony(body.id) ? _createColonySite(body) : _createExpedition(body));

  ExpeditionState _createExpedition(CelestialBody body) {
    final biome = biomeFor(body.kind);
    final seedHash = body.id.codeUnits.fold<int>(seed * 31, (h, c) => (h * 131 + c) & 0x7fffffff);
    final world = vt_world.World(seedHash);
    const z = vt_world.ZLevel.surface;
    final random = math.Random(seedHash);
    // Rohstoffadern: Erz überall, dazu Kohle bzw. Kristall je nach Biom.
    void vein(vt_world.TileType type, int count) {
      for (var i = 0; i < count; i++) {
        final angle = random.nextDouble() * math.pi * 2;
        final distance = 9 + random.nextDouble() * 20;
        final cx = (math.cos(angle) * distance).round();
        final cy = (math.sin(angle) * distance).round();
        for (var j = 0; j < 4 + random.nextInt(4); j++) {
          final x = cx + random.nextInt(3) - 1;
          final y = cy + random.nextInt(3) - 1;
          if (x.abs() >= ExpeditionState.radius || y.abs() >= ExpeditionState.radius) continue;
          world.setTileAt(x, y, z, vt_world.Tile(type));
        }
      }
    }

    // Landezonen haben nur eine Ebene: Hänge werden Boden, Höhleneingänge Fels.
    for (var y = -ExpeditionState.radius; y <= ExpeditionState.radius; y++) {
      for (var x = -ExpeditionState.radius; x <= ExpeditionState.radius; x++) {
        final type = world.tileAt(x, y, z).type;
        if (type == vt_world.TileType.slope) world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.dirt));
        if (type == vt_world.TileType.caveEntrance) world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.stone));
      }
    }
    vein(vt_world.TileType.ore, 6);
    vein(vt_world.TileType.coal, biome == 'volcanic' ? 6 : 4);
    vein(vt_world.TileType.stone, 4);
    // Landeplatz frei machen; das Schiff steht auf einem Landepad.
    for (var y = -6; y <= 3; y++) {
      for (var x = -4; x <= 4; x++) {
        world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
      }
    }
    const ship = ExpeditionState.shipAnchor;
    world.placeBuildingAt(ship.x, ship.y, z, BuildingType.landingPad);
    _placeAncientRuin(world, body);
    // Fundstück irgendwo im Gelände, wo ein 3×3-Wrack Platz hat.
    ({int x, int y})? cache;
    for (var attempt = 0; attempt < 60 && cache == null; attempt++) {
      final angle = random.nextDouble() * math.pi * 2;
      final distance = 14 + random.nextDouble() * 12;
      final x = (math.cos(angle) * distance).round();
      final y = (math.sin(angle) * distance).round();
      if (x.abs() > ExpeditionState.radius - 4 || y.abs() > ExpeditionState.radius - 4) continue;
      for (var dy = -1; dy <= 3; dy++) {
        for (var dx = -1; dx <= 3; dx++) {
          world.setTileAt(x + dx, y + dy, z, const vt_world.Tile(vt_world.TileType.grass));
        }
      }
      if (world.placeBuildingAt(x, y, z, BuildingType.wreck)) cache = (x: x, y: y);
    }
    final settlement = Settlement(id: body.id, world: world, biome: biome, boundsRadius: ExpeditionState.radius);
    // Den Landeplatz sieht man schon beim Anflug.
    settlement.explorationTracker.reveal([
      for (var y = -8; y <= 5; y++)
        for (var x = -6; x <= 6; x++) (x: x, y: y),
    ]);
    settlements[body.id] = settlement;
    return ExpeditionState(body: body, settlement: settlement, cache: cache);
  }

  bool get _nearLandedShip {
    if (!onExpedition) return false;
    final tile = _worldTileFor(player.position);
    const ship = ExpeditionState.shipAnchor;
    return tile.x >= ship.x - 1 && tile.x <= ship.x + 3 && tile.y >= ship.y - 1 && tile.y <= ship.y + 3;
  }

  bool get _nearCache {
    final cache = expedition?.cache;
    if (cache == null) return false;
    final tile = _worldTileFor(player.position);
    return tile.x >= cache.x - 1 && tile.x <= cache.x + 3 && tile.y >= cache.y - 1 && tile.y <= cache.y + 3;
  }

  bool get _cacheLooted => expedition == null || space.lootedSites.contains(expedition!.siteId);

  /// Baut die Kachel vor der Figur ab (Leertaste).
  bool expeditionDig() => digAt(_facedTilePosition());

  /// E in der Landezone: am Schiff abheben, am Fundstück suchen. `false`,
  /// wenn hier nichts davon in Reichweite ist.
  bool _expeditionSpecialAction() {
    if (!onExpedition) return false;
    if (_nearLandedShip) return takeOffFromExpedition();
    if (_nearCache && !_cacheLooted) {
      final state = expedition!;
      return _lootExpeditionCache(SpaceSite(id: state.siteId, name: 'Fundstück auf ${state.body.name}', kind: SiteKind.wreck, x: 0, y: 0));
    }
    return false;
  }

  /// E bzw. Aktionsknopf: Schiff, Fundstück, Bewohner, Gebäude — sonst
  /// abbauen, was vor der Figur liegt.
  bool primaryAction() {
    if (_expeditionSpecialAction()) return true;
    if (interactNearby()) return true;
    final faced = _worldTileFor(_facedTilePosition());
    if (simulationWorld.tileAt(faced.x, faced.y, currentZLevel.value).type.isMinable) {
      return digAt(_facedTilePosition());
    }
    if (onExpedition && _nearCache) {
      feedbackMessage.value = 'Das Fundstück ist schon durchsucht.';
    } else {
      feedbackMessage.value = 'Nichts in Reichweite — stell dich vor ein Gebäude oder einen Bewohner.';
    }
    return false;
  }

  /// Wie [exploreSite], aber Material geht in den Rucksack.
  bool _lootExpeditionCache(SpaceSite site) {
    final loot = siteLoot[site.id] ?? const SiteLoot();
    space.lootedSites.add(site.id);
    final found = <String>[];
    var leftBehind = 0;
    for (final entry in loot.resources.entries) {
      final room = entry.key == Resource.sample ? entry.value : math.max(0, backpackCapacity - inventory.bulkUnits);
      final fits = math.min(entry.value, room);
      if (fits > 0) {
        inventory.add(entry.key, fits);
        found.add('$fits ${VoidTraderGame.resourceLabel(entry.key)}');
      }
      leftBehind += entry.value - fits;
    }
    final module = loot.moduleId == null ? null : moduleById(loot.moduleId!);
    if (module != null) {
      moduleStorage.add(module.id);
      found.add('Modul ${module.label} (ins Modullager)');
    }
    feedbackMessage.value = '${site.name}: ${found.join(', ')}${leftBehind > 0 ? ' — $leftBehind passten nicht mehr in den Rucksack' : ''}.';
    return true;
  }

  /// L am Schiff: Rucksack (ohne Credits und Proben) in den Frachtraum.
  int loadBackpackIntoShip() {
    if (!_nearLandedShip) {
      feedbackMessage.value = 'Dafür musst du am Schiff stehen.';
      return 0;
    }
    var moved = 0;
    for (final resource in Resource.values) {
      if (resource == Resource.credits || resource == Resource.sample || resource == Resource.fuel) continue;
      final amount = math.min(inventory.count(resource), ship.freeCargoSpace);
      if (amount <= 0) continue;
      inventory.remove(resource, amount);
      ship.cargo.add(resource, amount);
      moved += amount;
    }
    feedbackMessage.value = moved > 0 ? '$moved Einheiten in den Frachtraum geladen.' : 'Nichts zu verladen (oder Laderaum voll).';
    return moved;
  }

  /// Hebt von der Landezone ab, zurück in den Orbit.
  bool takeOffFromExpedition() {
    final state = expedition;
    if (state == null) return false;
    _enterSpaceNear(state.body, faceAway: true);
    feedbackMessage.value = 'Abgehoben von ${state.body.name}.';
    return true;
  }

  /// Hinweise, die es nur in Landezonen gibt (Schiff, Fundstück).
  String? get _expeditionHint {
    if (!onExpedition) return null;
    if (_nearLandedShip) return '[E] Abheben · [L] Rucksack in den Frachtraum';
    if (_nearCache && !_cacheLooted) return '[E] Fundstück durchsuchen';
    return null;
  }

  /// Hinweis fürs HUD in der Landezone.
  String? get expeditionHint => currentInteractionHint();

  /// Änderungen an den Landezonen für den Spielstand (alte Form: nur
  /// Kacheln; Bauten speichert [SaveGame] je Siedlung).
  Map<String, Object?> expeditionsToJson() => {
    for (final entry in _expeditions.entries)
      entry.key: [
        for (final change in entry.value.world.tileTypeChanges.entries)
          if (change.key.z == vt_world.ZLevel.surface) [change.key.x, change.key.y, change.value.name],
      ],
  };

  void restoreExpeditionsFromJson(Map<String, dynamic> json) {
    for (final entry in json.entries) {
      final body = space.system.body(entry.key);
      if (body == null) continue;
      final state = _ensureExpedition(body);
      for (final raw in (entry.value as List? ?? const [])) {
        final change = raw as List;
        final type = vt_world.TileType.values.where((t) => t.name == change[2]).firstOrNull;
        if (type == null) continue;
        state.world.setTileAt(change[0] as int, change[1] as int, vt_world.ZLevel.surface, vt_world.Tile(type));
      }
    }
  }

  /// Siedlung zu einer gespeicherten ID (Heimatwelt oder Landezone).
  Settlement? settlementForId(String id) {
    if (id == Settlement.homeId) return home;
    final body = galaxyBody(id);
    if (body == null || (body.type != CelestialBodyType.planet && body.type != CelestialBodyType.moon)) return null;
    return _ensureExpedition(body).settlement;
  }
}
