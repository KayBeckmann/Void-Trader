part of '../void_trader_game.dart';

/// Eine Landezone auf einem fremden Planeten oder Mond (Weltraum-Roadmap
/// 29.11.2026, Etappe 5: „kleine Landezonen mit eigenem Biom, erkunden und
/// abbauen, nicht besiedeln“). Die Welt entsteht aus der vorhandenen
/// Weltgenerierung mit eigenem Seed; dazu kommen Rohstoffadern und ein
/// Fundstück.
class ExpeditionState {
  final CelestialBody body;
  final vt_world.World world;

  /// `desert`, `ice`, `volcanic` oder `rocky` (Sprite-Satz und Ausbeute).
  final String biome;

  /// Linke obere Kachel des gelandeten Schiffs (3×3).
  static const ({int x, int y}) shipAnchor = (x: -1, y: -4);

  /// Startkachel der Spielfigur neben dem Schiff.
  static const ({int x, int y}) spawn = (x: 0, y: -1);

  /// Anker des Fundstücks (Wrack, 3×3), falls es Platz gefunden hat.
  final ({int x, int y})? cache;

  /// Abgebaute Einheiten in dieser Zone (für Anzeige und Tests).
  int mined = 0;

  ExpeditionState({required this.body, required this.world, required this.biome, required this.cache});

  /// Halbe Kantenlänge der Zone: 64×64 Kacheln.
  static const int radius = 32;

  String get siteId => 'zone-${body.id}';

  /// Wie die Zone heißt (für HUD und Meldungen).
  String get biomeLabel => switch (biome) {
    'desert' => 'Wüste',
    'ice' => 'Eis',
    'volcanic' => 'Vulkan',
    _ => 'Gestein',
  };
}

/// Landen, erkunden und abbauen auf fremden Welten.
extension VoidTraderExpedition on VoidTraderGame {
  bool get onExpedition => mode.value == GameMode.expedition;

  /// Biom einer Planetenart (die Heimatwelt hat keins).
  static String biomeFor(PlanetKind? kind) => switch (kind) {
    PlanetKind.desert => 'desert',
    PlanetKind.ice => 'ice',
    PlanetKind.volcanic => 'volcanic',
    _ => 'rocky',
  };

  /// Chance auf eine Probe je abgebauter Kachel.
  static const double sampleChance = 0.2;

  /// Was eine Kachel in einem Biom beim Abbau hergibt.
  static Resource? yieldFor(String biome, vt_world.TileType type) => switch (type) {
    vt_world.TileType.stone || vt_world.TileType.rockWall => Resource.stone,
    vt_world.TileType.ore => Resource.ore,
    // Kohle-Kacheln sind auf Eis-, Wüsten- und Gesteinswelten Kristalladern.
    vt_world.TileType.coal => biome == 'volcanic' ? Resource.coal : Resource.crystal,
    vt_world.TileType.forest => switch (biome) {
      'volcanic' => Resource.coal,
      'rocky' => Resource.stone,
      _ => Resource.wood,
    },
    _ => null,
  };

  /// Landet auf [body] (Planet oder Mond, nicht die Heimatwelt).
  bool landOnPlanet(CelestialBody body) {
    if (body.type != CelestialBodyType.planet && body.type != CelestialBodyType.moon) return false;
    final state = _expeditions.putIfAbsent(body.id, () => _createExpedition(body));
    expedition = state;
    expeditionWorld.show(state);
    expeditionPlayer.position = _pixelForWorldTile(ExpeditionState.spawn.x, ExpeditionState.spawn.y);
    space.input.clear();
    space.toolHeld = false;
    space.firing = false;
    _setMode(GameMode.expedition);
    feedbackMessage.value = 'Gelandet auf ${body.name} (${state.biomeLabel}). Erkunde die Landezone, bau ab, was du tragen kannst — E am Schiff hebt wieder ab.';
    return true;
  }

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
    // Landeplatz frei machen.
    for (var y = -6; y <= 3; y++) {
      for (var x = -4; x <= 4; x++) {
        world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
      }
    }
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
    return ExpeditionState(body: body, world: world, biome: biome, cache: cache);
  }

  /// Darf die Figur in der Landezone dorthin? Grenzen, Gelände und das
  /// gelandete Schiff blockieren.
  bool _canExplorerMoveTo(Vector2 target) {
    final state = expedition;
    if (state == null) return false;
    final tile = _worldTileFor(target);
    if (tile.x.abs() > ExpeditionState.radius || tile.y.abs() > ExpeditionState.radius) {
      feedbackMessage.value = 'Weiter reicht die Landezone nicht — der Anzug braucht die Nähe zum Schiff.';
      return false;
    }
    const ship = ExpeditionState.shipAnchor;
    if (tile.x >= ship.x && tile.x < ship.x + 3 && tile.y >= ship.y && tile.y < ship.y + 3) return false;
    final reason = state.world.movementBlockReasonAt(tile.x, tile.y, vt_world.ZLevel.surface);
    if (reason != null) {
      feedbackMessage.value = reason;
      return false;
    }
    return true;
  }

  /// Kachel, die die Figur ansieht.
  ({int x, int y}) get _explorerFacedTile => _worldTileFor(expeditionPlayer.position + expeditionPlayer.facingDirection * VoidTraderGame.tileSize);

  bool get _nearLandedShip {
    final tile = _worldTileFor(expeditionPlayer.position);
    const ship = ExpeditionState.shipAnchor;
    return tile.x >= ship.x - 1 && tile.x <= ship.x + 3 && tile.y >= ship.y - 1 && tile.y <= ship.y + 3;
  }

  bool get _nearCache {
    final cache = expedition?.cache;
    if (cache == null) return false;
    final tile = _worldTileFor(expeditionPlayer.position);
    return tile.x >= cache.x - 1 && tile.x <= cache.x + 3 && tile.y >= cache.y - 1 && tile.y <= cache.y + 3;
  }

  /// Baut die Kachel vor der Figur ab (Leertaste).
  bool expeditionDig() {
    final state = expedition;
    if (state == null) return false;
    final tile = _explorerFacedTile;
    const z = vt_world.ZLevel.surface;
    final type = state.world.tileAt(tile.x, tile.y, z).type;
    final resource = yieldFor(state.biome, type);
    if (!type.isMinable || resource == null) {
      feedbackMessage.value = 'Hier gibt es nichts abzubauen.';
      return false;
    }
    if (!_canCarry(1)) return false;
    state.world.mineTileAt(tile.x, tile.y, z);
    inventory.add(resource, 1);
    state.mined++;
    final sample = _random.nextDouble() < sampleChance;
    if (sample) inventory.add(Resource.sample, 1);
    feedbackMessage.value = '+1 ${VoidTraderGame.resourceLabel(resource)}${sample ? ' · +1 Probe' : ''} (Rucksack ${inventory.bulkUnits}/$backpackCapacity)';
    return true;
  }

  /// E: am Schiff abheben, am Fundstück suchen, sonst abbauen.
  bool expeditionInteract() {
    if (_nearLandedShip) return takeOffFromExpedition();
    final state = expedition;
    if (state != null && _nearCache) {
      final site = SpaceSite(id: state.siteId, name: 'Fundstück auf ${state.body.name}', kind: SiteKind.wreck, x: 0, y: 0);
      if (space.lootedSites.contains(site.id)) {
        feedbackMessage.value = 'Das Fundstück ist schon durchsucht.';
        return false;
      }
      return _lootExpeditionCache(site);
    }
    return expeditionDig();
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
    expedition = null;
    _enterSpaceNear(state.body, faceAway: true);
    feedbackMessage.value = 'Abgehoben von ${state.body.name}.';
    return true;
  }

  /// Hinweis fürs HUD in der Landezone.
  String? get expeditionHint {
    final state = expedition;
    if (state == null) return null;
    if (_nearLandedShip) return '[E] Abheben · [L] Rucksack in den Frachtraum';
    if (_nearCache && !space.lootedSites.contains(state.siteId)) return '[E] Fundstück durchsuchen';
    final faced = _explorerFacedTile;
    final type = state.world.tileAt(faced.x, faced.y, vt_world.ZLevel.surface).type;
    final resource = yieldFor(state.biome, type);
    if (type.isMinable && resource != null) return '[Leertaste] Abbauen: ${VoidTraderGame.resourceLabel(resource)}';
    return null;
  }

  /// Tasten der Figur in der Landezone.
  void _handleExpeditionAction(LogicalKeyboardKey key, Vector2 position) {
    if (key == LogicalKeyboardKey.space) {
      expeditionDig();
    } else if (key == LogicalKeyboardKey.keyE) {
      expeditionInteract();
    } else if (key == LogicalKeyboardKey.keyL) {
      loadBackpackIntoShip();
    } else if (VoidTraderGame._isZoomKey(key) != 0) {
      changeZoom(VoidTraderGame._isZoomKey(key));
    } else if (key == LogicalKeyboardKey.f3) {
      enableDeveloperMode();
    }
  }

  /// Kamera folgt der Figur in der Landezone.
  void _updateExpeditionCamera() {
    final zoom = camera.viewfinder.zoom;
    camera.viewfinder.position = Vector2(
      (expeditionPlayer.position.x * zoom).roundToDouble() / zoom,
      (expeditionPlayer.position.y * zoom).roundToDouble() / zoom,
    );
  }

  /// Änderungen an den Landezonen für den Spielstand.
  Map<String, Object?> expeditionsToJson() => {
    for (final entry in _expeditions.entries)
      entry.key: [
        for (final change in entry.value.world.tileTypeChanges.entries)
          [change.key.x, change.key.y, change.value.name],
      ],
  };

  void restoreExpeditionsFromJson(Map<String, dynamic> json) {
    for (final entry in json.entries) {
      final body = space.system.body(entry.key);
      if (body == null) continue;
      final state = _expeditions.putIfAbsent(body.id, () => _createExpedition(body));
      for (final raw in (entry.value as List? ?? const [])) {
        final change = raw as List;
        final type = vt_world.TileType.values.where((t) => t.name == change[2]).firstOrNull;
        if (type == null) continue;
        state.world.setTileAt(change[0] as int, change[1] as int, vt_world.ZLevel.surface, vt_world.Tile(type));
      }
    }
  }
}
