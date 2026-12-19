part of '../void_trader_game.dart';

/// Ruine der Kolonie eines anderen Spielers (Mehrspieler-Grundlage): über
/// [VoidTraderColonyRuins.exportColonyRuins] und
/// [VoidTraderColonyRuins.importColonyRuins] abgeglichen.
class ForeignRuin {
  final String ownerId;
  final String bodyId;
  final String systemId;
  final String name;

  /// Was in den Lagern der Ruine noch liegt.
  final Map<Resource, int> loot;

  /// Schon geplündert (von diesem Spieler).
  bool plundered;

  /// Standort auf dem Planeten (wie [ColonyRecord.site]).
  final ({int x, int y}) site;

  ForeignRuin({
    required this.ownerId,
    required this.bodyId,
    required this.systemId,
    required this.name,
    required this.loot,
    this.plundered = false,
    this.site = (x: 0, y: 0),
  });

  Map<String, Object?> toJson() => {
    'owner': ownerId,
    'body': bodyId,
    'system': systemId,
    'name': name,
    'loot': {for (final e in loot.entries) e.key.name: e.value},
    'plundered': plundered,
    'site': [site.x, site.y],
  };

  static ForeignRuin fromJson(Map<String, dynamic> json) => ForeignRuin(
    ownerId: json['owner'] as String,
    bodyId: json['body'] as String,
    systemId: json['system'] as String,
    name: json['name'] as String? ?? json['body'] as String,
    loot: {
      for (final e in (json['loot'] as Map? ?? const {}).entries)
        ?Resource.values.where((r) => r.name == e.key).firstOrNull: (e.value as num).toInt(),
    },
    plundered: json['plundered'] == true,
    site: switch (json['site']) {
      [final num x, final num y] => (x: x.toInt(), y: y.toInt()),
      _ => (x: 0, y: 0),
    },
  );
}

/// Ruinen (Roadmap Kolonie 19.12.2026, Etappe 9): alte, generierte Ruinen
/// mit Fragmenten alter Forschung und Ruinen anderer Spieler zum Plündern
/// oder Übernehmen.
extension VoidTraderColonyRuins on VoidTraderGame {
  /// Ob auf [body] eine alte Ruine steht: ein fester Teil der Planeten und
  /// Monde in freien und unerkundeten Systemen.
  bool hasAncientRuin(CelestialBody body) {
    if (!VoidTraderColony.colonizable(body)) return false;
    final zone = zoneOf(body);
    if (zone != SystemZone.free && zone != SystemZone.unexplored) return false;
    return _bodyHash(body.id, 0xa9c1) % 100 < AncientRuins.chancePercent;
  }

  /// Stellt die alte Ruine in eine frisch erzeugte Welt (Landezone oder
  /// Kolonie) — nicht als eigenes Gebäude.
  void _placeAncientRuin(vt_world.World world, CelestialBody body) {
    if (!hasAncientRuin(body)) return;
    const anchor = AncientRuins.anchor;
    const z = vt_world.ZLevel.surface;
    for (var y = anchor.y - 1; y <= anchor.y + 3; y++) {
      for (var x = anchor.x - 1; x <= anchor.x + 3; x++) {
        world.setTileAt(x, y, z, const vt_world.Tile(vt_world.TileType.grass));
      }
    }
    world.placeBuildingAt(anchor.x, anchor.y, z, BuildingType.ancientRuin);
  }

  /// Erforscht die alte Ruine der Welt, in der man steht: Fundstücke und
  /// ein Fragment alter Forschung (einmal je Ruine).
  bool exploreAncientRuin() {
    final zone = expedition;
    if (zone == null || simulationWorld.buildingAt(AncientRuins.anchor.x, AncientRuins.anchor.y, vt_world.ZLevel.surface) != BuildingType.ancientRuin) {
      feedbackMessage.value = 'Hier steht keine alte Ruine.';
      return false;
    }
    if (!exploredRuins.add(zone.body.id)) {
      feedbackMessage.value = 'Diese Ruine hast du schon erforscht.';
      return false;
    }
    for (final entry in AncientRuins.loot.entries) {
      inventory.add(entry.key, entry.value);
    }
    recordStat(StatId.ancientFragments);
    final fragments = research.stat(StatId.ancientFragments);
    feedbackMessage.value = 'Die Ruine gibt ein Fragment alter Forschung preis ($fragments gefunden) — '
        'am Terminal im Zweig „Altertum“ adaptieren. Dazu: ${AncientRuins.loot.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', ')}.';
    return true;
  }

  // --- Ruinen anderer Spieler ---------------------------------------------

  /// Eigene Ruinen (verlorene, nicht übernommene Kolonien) für den Abgleich.
  List<Map<String, Object?>> exportColonyRuins() => [
    for (final record in colonies.values)
      if (record.lost && record.occupiedBy == null)
        ForeignRuin(
          ownerId: playerId,
          bodyId: record.bodyId,
          systemId: record.systemId,
          name: record.name,
          loot: _ruinLoot(record),
          site: record.site,
        ).toJson(),
  ];

  Map<Resource, int> _ruinLoot(ColonyRecord record) {
    final totals = <Resource, int>{};
    for (final storage in settlements[record.bodyId]?.storages.values ?? const <StorageState>[]) {
      for (final entry in storage.items.snapshot.entries) {
        if (entry.key == Resource.credits) continue;
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    return {
      for (final entry in totals.entries)
        if ((entry.value * AncientRuins.plunderShare).floor() > 0) entry.key: (entry.value * AncientRuins.plunderShare).floor(),
    };
  }

  /// Übernimmt Ruinen anderer Spieler; eigene und solche auf eigenen
  /// Kolonien werden übergangen. Liefert die Zahl neuer Ruinen.
  int importColonyRuins(List<dynamic> raw) {
    var added = 0;
    for (final entry in raw) {
      final ruin = ForeignRuin.fromJson((entry as Map).cast<String, dynamic>());
      if (ruin.ownerId == playerId || colonies.containsKey(ruin.bodyId)) continue;
      final known = foreignRuins[ruin.bodyId];
      if (known != null) {
        ruin.plundered = known.plundered;
      } else {
        added++;
      }
      foreignRuins[ruin.bodyId] = ruin;
    }
    return added;
  }

  /// Plündert die fremde Ruine auf [body] aus dem Orbit (in Landeweite):
  /// was in den Frachtraum passt.
  int plunderForeignRuin(CelestialBody body) {
    final ruin = foreignRuins[body.id];
    if (ruin == null || ruin.plundered) {
      feedbackMessage.value = 'Hier gibt es nichts zu plündern.';
      return 0;
    }
    if (!inSpace || space.nearbyBody?.id != body.id) {
      feedbackMessage.value = 'Flieg in Landeweite an ${body.name} heran.';
      return 0;
    }
    var moved = 0;
    for (final entry in ruin.loot.entries) {
      final amount = math.min(entry.value, ship.freeCargoSpace);
      if (amount <= 0) continue;
      ship.cargo.add(entry.key, amount);
      moved += amount;
    }
    ruin.plundered = true;
    feedbackMessage.value = moved > 0 ? 'Ruine von ${ruin.name} geplündert: $moved Einheiten an Bord.' : 'Kein Platz im Frachtraum — die Ruine ist trotzdem leer geräumt.';
    return moved;
  }

  // --- Spielstand ----------------------------------------------------------

  Map<String, Object?> ruinsToJson() => {
    'exploredRuins': exploredRuins.toList(),
    'foreignRuins': [for (final ruin in foreignRuins.values) ruin.toJson()],
  };

  void restoreRuinsFromJson(Map<String, dynamic> json) {
    exploredRuins
      ..clear()
      ..addAll((json['exploredRuins'] as List? ?? const []).cast<String>());
    foreignRuins.clear();
    for (final raw in (json['foreignRuins'] as List? ?? const [])) {
      final ruin = ForeignRuin.fromJson((raw as Map).cast<String, dynamic>());
      foreignRuins[ruin.bodyId] = ruin;
    }
  }
}
