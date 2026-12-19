part of '../void_trader_game.dart';

/// Eine eigene Kolonie (Roadmap Kolonie 19.12.2026, Etappe 1): eine
/// Siedlung auf einem ganzen Planeten, gegründet mit einem Kolonie-Kit.
class ColonyRecord {
  final String bodyId;
  final String systemId;
  final String name;

  /// Spieltag der Gründung (Anzeige, Pacht).
  final int foundedDay;

  /// Die eine Kolonie per Allianz-Zuweisung (mit Auflagen).
  final bool alliance;

  /// Siedler je Beruf (Etappe 2).
  final Map<SettlerRole, int> population;

  /// Name der Verwaltung, sobald die ersten Siedler da sind.
  String? adminName;

  /// Nächster Auftrag der Verwaltung (Index in [colonyTasks]).
  int taskIndex;

  // --- Bedürfnisse und Stufen (Etappe 3) ---

  /// Erreichte Stufe (Index in [colonyStages]).
  int stage;

  /// Zufriedenheit 0 … 100.
  double satisfaction;

  /// Tage am Stück, an denen alle Bedürfnisse erfüllt waren.
  int satisfiedStreak;

  /// Laufender Mangel: Bedürfnis → Tag der ersten Funkmeldung.
  final Map<ColonyNeed, int> shortages;

  /// Ergebnis des letzten Tages je Bedürfnis (für die Anzeige).
  final Map<ColonyNeed, bool> lastNeeds;

  /// Kranke Siedler (arbeiten nicht).
  int sick;

  /// Tage mit Unruhen (Streik) seit Ablauf der Frist.
  int unrest;

  /// Tage seit dem letzten natürlichen Zuwachs.
  int growthDays;

  /// Die Kolonie ist aufgegeben worden (Etappe 7: Ruine oder Übernahme).
  bool lost;

  /// Tag, an dem der Wunsch einer Hauptfigur zuletzt erfüllt wurde
  /// (Etappe 8).
  final Map<ColonyFigureRole, int> wishDays = {};

  /// Letzter Tag mit Export (Markt oder Handelsroute) — die Stufe Stadt
  /// braucht laufenden Export (Etappe 8).
  int lastExportDay = -100;

  /// Wer die verlorene Kolonie übernommen hat, sonst `null` (dann Ruine),
  /// und was der Rückkauf kostet (Etappe 7).
  String? occupiedBy;
  int ransom = 0;

  /// Stromstatistik des laufenden Tages: versorgte und gemessene Sekunden.
  double poweredSeconds = 0;
  double sampledSeconds = 0;

  /// Spielzeit (Sekunden), die die abwesende Kolonie noch nachrechnen muss
  /// (Etappe 4: Bilanz-Simulation).
  double pendingSeconds = 0;

  // --- Wirtschaft (Etappe 6) ---

  /// Waren, die der Kolonie-Markt verkauft bzw. einkauft.
  final Set<Resource> exports = {};
  final Set<Resource> imports = {};

  /// Umsatz des letzten Handelstags am Markt.
  int lastIncome = 0;
  int lastCost = 0;

  /// Kolonie-Transporter und ihre Handelsroute (Station im System).
  int freighters = 0;
  String? routeStationId;
  double routeProgress = 0;
  String? lastTrip;

  /// Standort auf dem Planeten (Kachel, auf der die Siedlung ihren
  /// Ursprung hat; Standortwahl 19.12.2026).
  final ({int x, int y}) site;

  ColonyRecord({
    required this.bodyId,
    required this.systemId,
    required this.name,
    required this.foundedDay,
    this.alliance = false,
    Map<SettlerRole, int>? population,
    this.adminName,
    this.taskIndex = 0,
    this.stage = 0,
    this.satisfaction = 70,
    this.satisfiedStreak = 0,
    Map<ColonyNeed, int>? shortages,
    Map<ColonyNeed, bool>? lastNeeds,
    this.sick = 0,
    this.unrest = 0,
    this.growthDays = 0,
    this.lost = false,
    this.site = (x: 0, y: 0),
  }) : population = population ?? {},
       shortages = shortages ?? {},
       lastNeeds = lastNeeds ?? {};

  ColonyStage get stageInfo => colonyStages[stage.clamp(0, colonyStages.length - 1)];

  int get totalPopulation => population.values.fold(0, (sum, n) => sum + n);

  Map<String, Object?> toJson() => {
    'body': bodyId,
    'system': systemId,
    'name': name,
    'founded': foundedDay,
    'alliance': alliance,
    'population': {for (final e in population.entries) e.key.name: e.value},
    'admin': adminName,
    'task': taskIndex,
    'stage': stage,
    'satisfaction': satisfaction,
    'streak': satisfiedStreak,
    'shortages': {for (final e in shortages.entries) e.key.name: e.value},
    'needs': {for (final e in lastNeeds.entries) e.key.name: e.value},
    'sick': sick,
    'unrest': unrest,
    'growth': growthDays,
    'lost': lost,
    'pending': pendingSeconds,
    'power': [poweredSeconds, sampledSeconds],
    'exports': [for (final r in exports) r.name],
    'imports': [for (final r in imports) r.name],
    'trade': [lastIncome, lastCost],
    'freighters': freighters,
    'route': routeStationId,
    'routeProgress': routeProgress,
    'lastTrip': lastTrip,
    'occupiedBy': occupiedBy,
    'ransom': ransom,
    'wishes': {for (final e in wishDays.entries) e.key.name: e.value},
    'exportDay': lastExportDay,
    'site': [site.x, site.y],
  };

  static ColonyRecord fromJson(Map<String, dynamic> json) => ColonyRecord(
    bodyId: json['body'] as String,
    systemId: json['system'] as String,
    name: json['name'] as String? ?? json['body'] as String,
    foundedDay: (json['founded'] as num?)?.toInt() ?? 1,
    alliance: json['alliance'] == true,
    population: {
      for (final e in (json['population'] as Map? ?? const {}).entries)
        ?SettlerRole.values.where((r) => r.name == e.key).firstOrNull: (e.value as num).toInt(),
    },
    adminName: json['admin'] as String?,
    taskIndex: (json['task'] as num?)?.toInt() ?? 0,
    stage: (json['stage'] as num?)?.toInt() ?? 0,
    satisfaction: (json['satisfaction'] as num?)?.toDouble() ?? 70,
    satisfiedStreak: (json['streak'] as num?)?.toInt() ?? 0,
    shortages: {
      for (final e in (json['shortages'] as Map? ?? const {}).entries)
        ?ColonyNeed.values.where((n) => n.name == e.key).firstOrNull: (e.value as num).toInt(),
    },
    lastNeeds: {
      for (final e in (json['needs'] as Map? ?? const {}).entries) ?ColonyNeed.values.where((n) => n.name == e.key).firstOrNull: e.value == true,
    },
    sick: (json['sick'] as num?)?.toInt() ?? 0,
    unrest: (json['unrest'] as num?)?.toInt() ?? 0,
    growthDays: (json['growth'] as num?)?.toInt() ?? 0,
    lost: json['lost'] == true,
    site: switch (json['site']) {
      [final num x, final num y] => (x: x.toInt(), y: y.toInt()),
      _ => (x: 0, y: 0),
    },
  )
    ..pendingSeconds = (json['pending'] as num?)?.toDouble() ?? 0
    ..poweredSeconds = ((json['power'] as List?)?.first as num?)?.toDouble() ?? 0
    ..sampledSeconds = ((json['power'] as List?)?.last as num?)?.toDouble() ?? 0
    ..exports.addAll(_resources(json['exports']))
    ..imports.addAll(_resources(json['imports']))
    ..lastIncome = ((json['trade'] as List?)?.first as num?)?.toInt() ?? 0
    ..lastCost = ((json['trade'] as List?)?.last as num?)?.toInt() ?? 0
    ..freighters = (json['freighters'] as num?)?.toInt() ?? 0
    ..routeStationId = json['route'] as String?
    ..routeProgress = (json['routeProgress'] as num?)?.toDouble() ?? 0
    ..lastTrip = json['lastTrip'] as String?
    ..occupiedBy = json['occupiedBy'] as String?
    ..ransom = (json['ransom'] as num?)?.toInt() ?? 0
    ..lastExportDay = (json['exportDay'] as num?)?.toInt() ?? -100
    ..wishDays.addAll({
      for (final e in (json['wishes'] as Map? ?? const {}).entries)
        ?ColonyFigureRole.values.where((r) => r.name == e.key).firstOrNull: (e.value as num).toInt(),
    });

  static Iterable<Resource> _resources(Object? raw) => [
    for (final name in (raw as List? ?? const []))
      ?Resource.values.where((r) => r.name == name).firstOrNull,
  ];
}

/// Zuweisung eines Planeten im Allianz-Raum (Kay 19.12.2026: genau eine
/// je Spieler). Auflagen: Pacht je Spieltag ab der Gründung, Bauradius um
/// das Landepad; Lieferquoten folgen mit dem Kolonie-Markt (Etappe 6),
/// Kernkraft nur mit Genehmigung mit der Kolonie-Forschung (Etappe 5).
class AllianceContract {
  final String systemId;
  final String bodyId;

  /// Offene Pacht in Credits.
  int debt;

  /// Letzter Spieltag, für den die Pacht verbucht ist (`null`: noch nicht
  /// gegründet).
  int? leaseDay;

  /// Genehmigung für Kernkraft auf dem Allianz-Planeten (Etappe 5).
  bool nuclearPermit;

  /// Spieltag der nächsten Lieferquote und Ergebnis der letzten (Etappe 6).
  int? quotaDay;
  String? lastQuota;

  AllianceContract({required this.systemId, required this.bodyId, this.debt = 0, this.leaseDay, this.nuclearPermit = false, this.quotaDay, this.lastQuota});

  Map<String, Object?> toJson() => {
    'system': systemId,
    'body': bodyId,
    'debt': debt,
    'leaseDay': leaseDay,
    'nuclear': nuclearPermit,
    'quotaDay': quotaDay,
    'lastQuota': lastQuota,
  };

  static AllianceContract fromJson(Map<String, dynamic> json) => AllianceContract(
    systemId: json['system'] as String,
    bodyId: json['body'] as String,
    debt: (json['debt'] as num?)?.toInt() ?? 0,
    leaseDay: (json['leaseDay'] as num?)?.toInt(),
    nuclearPermit: json['nuclear'] == true,
    quotaDay: (json['quotaDay'] as num?)?.toInt(),
    lastQuota: json['lastQuota'] as String?,
  );
}

/// Ob und warum auf einem Körper eine Kolonie entstehen kann.
enum ColonySiteStatus {
  /// Freies oder unerkundetes System, nichts im Weg.
  free,

  /// Der zugewiesene Planet im Allianz-Raum.
  allianceAssigned,

  /// Allianz-Raum ohne Zuweisung für diesen Planeten.
  allianceRestricted,

  /// Hier steht schon die eigene Kolonie.
  ownColony,

  /// Die eigene, verfallene Kolonie: mit einem Kit neu gründen (Etappe 7).
  ruin,

  /// Die eigene Kolonie ist übernommen worden: Rückkauf (Etappe 7).
  occupied,

  /// Ruine eines anderen Spielers: plündern oder mit einem Kit übernehmen
  /// (Etappe 9).
  foreignRuin,

  /// Hier steht ein eigener Außenposten (Landezone mit Bauten).
  outpost,

  /// Im Tutorial-System gibt es keine Kolonien.
  tutorial,

  /// Heimatwelt, Gasriese, Station, Sonne, Tor.
  unsuitable,
}

/// Was der Scanner über einen Planeten weiß (Etappe 1: Planetenkarte vor
/// der Landung).
class PlanetSurvey {
  final CelestialBody body;
  final String biome;
  final SystemZone zone;

  /// Gefahrenstufe 1 (gering) bis 4 (sehr hoch).
  final int danger;

  /// Faktor für Rohstoffadern (etwa 0.5 bis 2).
  final double richness;

  /// Anteile der Oberfläche (ohne Pole).
  final double water;
  final double forest;
  final double rock;

  /// Auf dem Körper steht eine alte Ruine (Etappe 9).
  final bool ancientRuin;

  /// Planetenkarte: [mapWidth] × [mapHeight] Kacheltypen, zeilenweise von
  /// Nord nach Süd, x von West nach Ost; die Kolonie entsteht in der Mitte.
  final List<vt_world.TileType> map;
  final int mapWidth;
  final int mapHeight;

  final ColonySiteStatus status;

  /// Gewählter Standort der Kolonie (Kachel auf dem Planeten) und ob er
  /// feststeht — bei der eigenen Kolonie, ihrer Ruine und fremden Ruinen.
  final ({int x, int y}) site;
  final bool siteFixed;

  /// Was rund um [site] liegt.
  final ColonySiteReport siteReport;

  /// Vorgeschlagene Standorte, die besten zuerst.
  final List<({int x, int y})> suggestions;

  const PlanetSurvey({
    required this.body,
    required this.biome,
    required this.zone,
    required this.danger,
    required this.richness,
    required this.water,
    required this.forest,
    required this.rock,
    required this.map,
    required this.mapWidth,
    required this.mapHeight,
    required this.status,
    this.ancientRuin = false,
    this.site = (x: 0, y: 0),
    this.siteFixed = false,
    this.siteReport = const ColonySiteReport(water: 0, forest: 0, rock: 0),
    this.suggestions = const [],
  });

  /// Derselbe Scan mit einem anderen Standort.
  PlanetSurvey withSite(({int x, int y}) site, ColonySiteReport report) => PlanetSurvey(
    body: body,
    biome: biome,
    zone: zone,
    danger: danger,
    richness: richness,
    water: water,
    forest: forest,
    rock: rock,
    map: map,
    mapWidth: mapWidth,
    mapHeight: mapHeight,
    status: status,
    ancientRuin: ancientRuin,
    site: site,
    siteFixed: siteFixed,
    siteReport: report,
    suggestions: suggestions,
  );

  /// y der obersten Kartenzeile (Kacheln).
  static const int mapTop = -vt_world.World.planetPolarLatitude - 2 * VoidTraderColony.surveyStep;

  /// Kartenzelle eines Standorts.
  ({int col, int row}) cellOf(({int x, int y}) site) {
    const half = vt_world.World.planetCircumference ~/ 2;
    const step = VoidTraderColony.surveyStep;
    final col = ((site.x + half) % vt_world.World.planetCircumference) ~/ step;
    return (col: col, row: (site.y - mapTop) ~/ step);
  }

  /// Standort zur Kartenzelle ([col], [row]).
  static ({int x, int y}) siteAt(int col, int row) => (
    x: -vt_world.World.planetCircumference ~/ 2 + col * VoidTraderColony.surveyStep,
    y: mapTop + row * VoidTraderColony.surveyStep,
  );

  /// Lage als Breite/Länge in Grad, z. B. „12° N · 40° O“.
  static String coordinatesLabel(({int x, int y}) site) {
    final lat = (site.y / vt_world.World.planetPolarLatitude * 90).round();
    final lon = (site.x / vt_world.World.planetCircumference * 360).round();
    final ns = lat == 0 ? '' : (lat < 0 ? ' N' : ' S');
    final ew = lon == 0 || lon.abs() == 180 ? '' : (lon < 0 ? ' W' : ' O');
    return '${lat.abs()}°$ns · ${lon.abs()}°$ew';
  }

  String get biomeLabel => VoidTraderExpedition.biomeLabelFor(biome);

  static const List<String> dangerLabels = ['gering', 'mittel', 'hoch', 'sehr hoch'];
  String get dangerLabel => dangerLabels[(danger - 1).clamp(0, 3)];

  static String richnessLabel(double value) => value < 0.85 ? 'gering' : (value < 1.3 ? 'mittel' : 'reich');

  /// Zweiter Rohstoff neben Erz: Kohle auf Vulkan- und gemäßigten Welten,
  /// sonst Kristall.
  Resource get secondary => biome == 'volcanic' || biome == 'terran' ? Resource.coal : Resource.crystal;

  bool get canFound => VoidTraderColony.canFoundStatus(status);
}

/// Umgebung eines Kolonie-Standorts: Anteile im Umkreis
/// [VoidTraderColony.siteReportRadius] — wie die Kolonie sie vorfindet.
class ColonySiteReport {
  final double water;
  final double forest;
  final double rock;

  const ColonySiteReport({required this.water, required this.forest, required this.rock});

  /// Wasser in Reichweite: Brunnen daneben geben doppelt.
  bool get waterNear => water >= 0.02;

  /// Bewertung für Vorschläge: begehbares Land, etwas Wasser, Wald und Fels.
  double get score => (1 - water) + (waterNear ? 1 : 0) + math.min(forest, 0.2) * 5 + math.min(rock, 0.1) * 10;

  /// Kurzbeschreibung, z. B. „Wasser nah, Wald, Fels“.
  String label(String biome) {
    final parts = [
      waterNear ? 'Wasser nah' : 'kein Wasser in der Nähe',
      if (forest >= 0.08) biome == 'terran' ? 'Wald' : 'Bewuchs',
      if (rock >= 0.04) 'Fels',
      if (water >= 0.35) 'viel Wasser',
    ];
    return parts.join(', ');
  }
}

/// Kolonien: Planetenscan, Allianz-Zuweisung, Kolonie-Kit, Gründung und
/// Pacht (Roadmap Kolonie 19.12.2026, Etappe 1).
extension VoidTraderColony on VoidTraderGame {
  /// Abtastschritt der Planetenkarte in Kacheln.
  static const int surveyStep = 10;

  /// Biom einer Kolonie-Welt: wie die Landezonen, gemäßigte Welten aber
  /// im Look der Heimatwelt.
  static String colonyBiomeFor(PlanetKind? kind) => kind == PlanetKind.terran ? 'terran' : VoidTraderExpedition.biomeFor(kind);

  bool isColony(String bodyId) => colonies.containsKey(bodyId);

  static bool canFoundStatus(ColonySiteStatus status) =>
      status == ColonySiteStatus.free ||
      status == ColonySiteStatus.allianceAssigned ||
      status == ColonySiteStatus.ruin ||
      status == ColonySiteStatus.foreignRuin;

  /// Ob [body] eine Kolonie tragen könnte (Planet oder Mond).
  static bool colonizable(CelestialBody body) =>
      (body.type == CelestialBodyType.planet || body.type == CelestialBodyType.moon) && body.kind != PlanetKind.gas;

  /// Zone des Systems, zu dem [body] gehört.
  SystemZone zoneOf(CelestialBody body) {
    for (final info in galaxy.systems) {
      if (body.id.startsWith('${info.id}-')) return info.zone;
    }
    return SystemZone.tutorial;
  }

  String systemIdOf(CelestialBody body) {
    for (final info in galaxy.systems) {
      if (body.id.startsWith('${info.id}-')) return info.id;
    }
    return Galaxy.tutorialId;
  }

  ColonySiteStatus colonySiteStatus(CelestialBody body) {
    if (!colonizable(body)) return ColonySiteStatus.unsuitable;
    if (colonies[body.id] case final record?) {
      if (!record.lost) return ColonySiteStatus.ownColony;
      return record.occupiedBy == null ? ColonySiteStatus.ruin : ColonySiteStatus.occupied;
    }
    final zone = zoneOf(body);
    if (zone == SystemZone.tutorial) return ColonySiteStatus.tutorial;
    final outpost = settlements[body.id];
    if (outpost != null && outpost.ownedBuildings.isNotEmpty) return ColonySiteStatus.outpost;
    if (foreignRuins.containsKey(body.id) && zone != SystemZone.alliance) return ColonySiteStatus.foreignRuin;
    if (zone == SystemZone.alliance) {
      return allianceContract?.bodyId == body.id ? ColonySiteStatus.allianceAssigned : ColonySiteStatus.allianceRestricted;
    }
    return ColonySiteStatus.free;
  }

  static String statusLabel(ColonySiteStatus status) => switch (status) {
    ColonySiteStatus.free => 'Frei — hier kann eine Kolonie entstehen.',
    ColonySiteStatus.allianceAssigned => 'Dir von der Allianz zugewiesen — Gründung mit Auflagen.',
    ColonySiteStatus.allianceRestricted => 'Allianz-Raum: Kolonien nur auf dem zugewiesenen Planeten (Zuweisung an einer Allianz-Station).',
    ColonySiteStatus.ownColony => 'Deine Kolonie.',
    ColonySiteStatus.ruin => 'Ruine deiner Kolonie — mit einem Kolonie-Kit neu gründen; die übrigen Gebäude bleiben.',
    ColonySiteStatus.occupied => 'Besetzt — Rückkauf über den Planetenscan.',
    ColonySiteStatus.foreignRuin => 'Ruine eines anderen Spielers — plündern oder mit einem Kolonie-Kit übernehmen.',
    ColonySiteStatus.outpost => 'Hier steht dein Außenposten — keine Kolonie auf demselben Körper.',
    ColonySiteStatus.tutorial => 'Im Kepler-9-System gibt es keine Kolonien.',
    ColonySiteStatus.unsuitable => 'Hier kann keine Kolonie entstehen.',
  };

  /// Gefahrenstufe eines Körpers: nach Zone, Vulkanwelten eine Stufe mehr.
  int dangerOf(CelestialBody body) {
    final base = switch (zoneOf(body)) {
      SystemZone.tutorial || SystemZone.alliance => 1,
      SystemZone.free => 2,
      SystemZone.unexplored => 3,
    };
    return math.min(4, base + (body.kind == PlanetKind.volcanic ? 1 : 0));
  }

  /// Rohstoffreichtum: fest je Körper, im unerkundeten Raum reicher, im
  /// Allianz-Raum ärmer.
  double richnessOf(CelestialBody body) {
    final hash = _bodyHash(body.id, 0x51ed);
    final base = 0.6 + (hash % 1000) / 1000;
    final bonus = switch (zoneOf(body)) {
      SystemZone.unexplored => 0.4,
      SystemZone.alliance => -0.15,
      _ => 0.0,
    };
    return base + bonus;
  }

  int _bodyHash(String id, int salt) => id.codeUnits.fold<int>(seed * 31 ^ salt, (h, c) => (h * 131 + c) & 0x7fffffff);

  /// Welt einer Kolonie: ganzer Planet mit dem Klima der Planetenart, die
  /// Siedlung am Standort [site].
  vt_world.World colonyWorldFor(CelestialBody body, {({int x, int y}) site = (x: 0, y: 0)}) => vt_world.World.planet(
    _bodyHash(body.id, 0xc0107),
    climate: vt_world.PlanetClimate.forBiome(colonyBiomeFor(body.kind)),
    origin: site,
  );

  /// Umkreis (Kacheln) für die Bewertung eines Standorts.
  static const int siteReportRadius = 40;

  /// So weit muss ein Standort vom Polareis wegbleiben.
  static const int sitePolarMargin = 80;

  /// Rastet [site] auf die Kartenzellen ein, x umlaufend, y fern der Pole.
  static ({int x, int y}) clampSite(({int x, int y}) site) {
    const step = surveyStep;
    const half = vt_world.World.planetCircumference ~/ 2;
    const limit = vt_world.World.planetPolarLatitude - sitePolarMargin;
    final x = ((site.x + half) % vt_world.World.planetCircumference) - half;
    return (x: (x / step).floor() * step, y: ((site.y.clamp(-limit, limit)) / step).round() * step);
  }

  /// Was die Kolonie am Standort [site] vorfindet (samt begehbarer
  /// Startzone).
  ColonySiteReport siteReportFor(CelestialBody body, ({int x, int y}) site) {
    final world = colonyWorldFor(body, site: site);
    const radius = siteReportRadius;
    var total = 0, water = 0, forest = 0, rock = 0;
    for (var y = -radius; y <= radius; y += 4) {
      for (var x = -radius; x <= radius; x += 4) {
        if (world.isPolar(y)) continue;
        total++;
        switch (world.surfaceTypeAt(x, y)) {
          case vt_world.TileType.water:
            water++;
          case vt_world.TileType.forest:
            forest++;
          case vt_world.TileType.stone || vt_world.TileType.ore || vt_world.TileType.coal:
            rock++;
          default:
        }
      }
    }
    return ColonySiteReport(water: water / total, forest: forest / total, rock: rock / total);
  }

  /// Bis zu drei gute, weit auseinanderliegende Standorte auf [body].
  List<({int x, int y})> suggestColonySites(CelestialBody body) {
    const limit = vt_world.World.planetPolarLatitude - sitePolarMargin;
    final scored = <(({int x, int y}), double)>[
      for (var y = -limit + 20; y <= limit - 20; y += 80)
        for (var x = -vt_world.World.planetCircumference ~/ 2; x < vt_world.World.planetCircumference ~/ 2; x += 120)
          ((x: x, y: y), siteReportFor(body, (x: x, y: y)).score),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final picked = <({int x, int y})>[];
    for (final (site, _) in scored) {
      final apart = picked.every((p) {
        final dx = ((site.x - p.x).abs()) % vt_world.World.planetCircumference;
        return math.min(dx, vt_world.World.planetCircumference - dx) >= 240;
      });
      if (apart) picked.add(site);
      if (picked.length == 3) break;
    }
    return picked;
  }

  /// Standort, den der Scan für [body] zeigt: feststehend bei eigener
  /// Kolonie oder Ruine, sonst Äquator, Länge 0.
  ({({int x, int y}) site, bool fixed}) _scanSite(CelestialBody body) {
    if (colonies[body.id] case final record?) return (site: record.site, fixed: true);
    if (foreignRuins[body.id] case final ruin?) return (site: ruin.site, fixed: true);
    return (site: (x: 0, y: 0), fixed: false);
  }

  /// Wählt im offenen Planetenscan den Standort [site] (eingerastet).
  bool selectColonySite(({int x, int y}) site) {
    final scan = planetScan.value;
    if (scan == null || scan.siteFixed || !scan.canFound) return false;
    final clamped = clampSite(site);
    planetScan.value = scan.withSite(clamped, siteReportFor(scan.body, clamped));
    return true;
  }

  /// Taste N im Scan: der nächste vorgeschlagene Standort.
  bool nextColonySite() {
    final scan = planetScan.value;
    if (scan == null || scan.suggestions.isEmpty) return false;
    final index = scan.suggestions.indexOf(scan.site);
    return selectColonySite(scan.suggestions[(index + 1) % scan.suggestions.length]);
  }

  /// Scannt [body]: Planetenkarte über den ganzen Umfang samt Polen.
  PlanetSurvey surveyPlanet(CelestialBody body) {
    final world = colonyWorldFor(body);
    final scanSite = _scanSite(body);
    const step = surveyStep;
    final width = vt_world.World.planetCircumference ~/ step;
    const latitude = vt_world.World.planetPolarLatitude;
    final rows = <int>[for (var y = -latitude - 2 * step; y <= latitude + 2 * step; y += step) y];
    final map = <vt_world.TileType>[];
    var land = 0, water = 0, forest = 0, rock = 0;
    for (final y in rows) {
      for (var i = 0; i < width; i++) {
        final type = world.surfaceTypeAt(-vt_world.World.planetCircumference ~/ 2 + i * step, y);
        map.add(type);
        if (world.isPolar(y)) continue;
        land++;
        if (type == vt_world.TileType.water) water++;
        if (type == vt_world.TileType.forest) forest++;
        if (type == vt_world.TileType.stone) rock++;
      }
    }
    return PlanetSurvey(
      body: body,
      biome: colonyBiomeFor(body.kind),
      zone: zoneOf(body),
      danger: dangerOf(body),
      richness: richnessOf(body),
      water: water / land,
      forest: forest / land,
      rock: rock / land,
      map: map,
      mapWidth: width,
      mapHeight: rows.length,
      status: colonySiteStatus(body),
      ancientRuin: hasAncientRuin(body),
      site: scanSite.site,
      siteFixed: scanSite.fixed,
      siteReport: siteReportFor(body, scanSite.site),
      suggestions: scanSite.fixed || !VoidTraderColony.canFoundStatus(colonySiteStatus(body)) ? const [] : suggestColonySites(body),
    );
  }

  /// Körper, den der Scanner gerade erfassen kann: das Navigationsziel oder
  /// der nächste Planet/Mond in Radarreichweite.
  CelestialBody? get scannableBody {
    if (!inSpace) return null;
    final flight = space.flight;
    bool inRange(CelestialBody body) => body.distanceTo(flight.x, flight.y) - body.radius <= radarRange;
    final target = space.navTarget;
    if (target != null && colonizable(target) && inRange(target)) return target;
    CelestialBody? best;
    var bestDistance = double.infinity;
    for (final body in space.system.bodies) {
      if (!colonizable(body) || !inRange(body)) continue;
      final d = body.distanceTo(flight.x, flight.y);
      if (d < bestDistance) {
        bestDistance = d;
        best = body;
      }
    }
    return best;
  }

  /// Taste P bzw. Knopf „Scan“: Planetenscan öffnen oder schließen.
  void togglePlanetScan() {
    if (planetScan.value != null) {
      planetScan.value = null;
      return;
    }
    final body = scannableBody;
    if (body == null) {
      feedbackMessage.value = inSpace ? 'Kein Planet in Radarreichweite — flieg näher heran oder wähle ein Ziel.' : 'Scannen kann man nur im All.';
      return;
    }
    planetScan.value = surveyPlanet(body);
  }

  /// Kolonie-Kits an Bord.
  int get colonyKitsAboard => ship.cargo.count(Resource.colonyKit);

  /// Warum auf [body] gerade keine Kolonie gegründet werden kann, oder
  /// `null`, wenn es geht.
  String? foundingBlocker(CelestialBody body) {
    final status = colonySiteStatus(body);
    if (status != ColonySiteStatus.free &&
        status != ColonySiteStatus.allianceAssigned &&
        status != ColonySiteStatus.ruin &&
        status != ColonySiteStatus.foreignRuin) {
      return statusLabel(status);
    }
    if (colonyKitsAboard <= 0) return 'Kein Kolonie-Kit an Bord — es gibt sie an Allianz-Werften.';
    if (!inSpace || space.nearbyBody?.id != body.id) return 'Flieg in Landeweite an ${body.name} heran.';
    return null;
  }

  /// Gründet auf [body] eine Kolonie: Kit aus dem Frachtraum, ganzer
  /// Planet, Grundmodule ums Landepad, dann Landung.
  bool foundColony(CelestialBody body) {
    final blocker = foundingBlocker(body);
    if (blocker != null) {
      feedbackMessage.value = blocker;
      return false;
    }
    final ruin = colonies[body.id];
    final alliance = ruin?.alliance ?? colonySiteStatus(body) == ColonySiteStatus.allianceAssigned;
    // Standort: wie im Scan gewählt; fremde Ruinen stehen, wo sie stehen.
    final scan = planetScan.value;
    final site = foreignRuins[body.id]?.site ?? (scan != null && scan.body.id == body.id ? scan.site : (x: 0, y: 0));
    final day = currentDay;
    if (ruin != null) {
      // Neugründung auf der Ruine (Etappe 7): was steht, bleibt stehen.
      _reviveColony(ruin);
    } else {
      // Eine besuchte, unbebaute Landezone weicht der Kolonie.
      _expeditions.remove(body.id);
      settlements.remove(body.id);
      colonies[body.id] = ColonyRecord(bodyId: body.id, systemId: systemIdOf(body), name: body.name, foundedDay: day, alliance: alliance, site: site);
    }
    if (alliance) {
      allianceContract!
        ..leaseDay = day
        ..quotaDay = day + ColonyBalance.quotaIntervalDays;
    }
    ship.cargo.remove(Resource.colonyKit, 1);
    recordStat(StatId.coloniesFounded);
    final state = _ensureExpedition(body);
    _inSite(state.settlement, () => _placeColonyModules(state));
    // Übernahme einer fremden Ruine (Etappe 9): was dort noch lag, kommt dazu.
    final foreign = foreignRuins.remove(body.id);
    if (foreign != null && !foreign.plundered) {
      _inSite(state.settlement, () => _storeAnywhere(foreign.loot));
    }
    planetScan.value = null;
    landOnPlanet(body);
    feedbackMessage.value = alliance
        ? 'Kolonie ${body.name} gegründet — auf dem Allianz-Planeten gelten die Auflagen (Pacht ${ColonyBalance.allianceLeasePerDay} Credits je Tag, Bauradius ${ColonyBalance.allianceBuildRadius}).'
        : 'Kolonie ${body.name} gegründet! Das Kit hat Wohnmodul, Generator, Lager und Forschungsterminal aufgebaut.';
    return true;
  }

  /// Packt das Kit aus: Grundmodule als eigene Gebäude, Startvorrat ins
  /// Hauptlager.
  void _placeColonyModules(ExpeditionState state) {
    const pad = ExpeditionState.shipAnchor;
    const z = vt_world.ZLevel.surface;
    for (final module in ColonyBalance.modules) {
      final x = pad.x + module.dx, y = pad.y + module.dy;
      // Auf einer Ruine steht das Modul womöglich noch.
      if (simulationWorld.buildingAt(x, y, z) == module.type) continue;
      if (!simulationWorld.placeBuildingAt(x, y, z, module.type)) continue;
      ownedBuildings.add((x: x, y: y, z: z));
      builtBuildingTypes.add(module.type);
      registerBuilding(module.type, x, y, z, central: module.type == BuildingType.storage);
    }
    // Der Startvorrat kommt ins Hauptlager (bei einer Neugründung auch, wenn
    // das Lager die Ruine überstanden hat).
    final central = storages.values.where((s) => s.central).firstOrNull ?? storages.values.firstOrNull;
    for (final entry in ColonyBalance.starterSupplies.entries) {
      central?.items.add(entry.key, entry.value);
    }
    _rebuildPowerNetworks();
  }

  /// Erzeugt die Siedlung einer Kolonie: ganzer Planet, Landepad am
  /// Landeplatz, Rohstoffadern je nach Reichtum ums Lager.
  ExpeditionState _createColonySite(CelestialBody body) {
    final biome = colonyBiomeFor(body.kind);
    final world = colonyWorldFor(body, site: colonies[body.id]?.site ?? (x: 0, y: 0));
    const z = vt_world.ZLevel.surface;
    final random = math.Random(_bodyHash(body.id, 0x7e1));
    final richness = richnessOf(body);
    void vein(vt_world.TileType type, int count) {
      for (var i = 0; i < count; i++) {
        final angle = random.nextDouble() * math.pi * 2;
        final distance = 16 + random.nextDouble() * 44;
        final cx = (math.cos(angle) * distance).round();
        final cy = (math.sin(angle) * distance).round();
        for (var j = 0; j < 5 + random.nextInt(5); j++) {
          final x = cx + random.nextInt(3) - 1;
          final y = cy + random.nextInt(3) - 1;
          final here = world.tileAt(x, y, z).type;
          if (here == vt_world.TileType.water || here == vt_world.TileType.slope || here == vt_world.TileType.caveEntrance) continue;
          world.setTileAt(x, y, z, vt_world.Tile(type));
        }
      }
    }

    vein(vt_world.TileType.ore, (8 * richness).round());
    vein(vt_world.TileType.coal, ((biome == 'volcanic' ? 8 : 5) * richness).round());
    vein(vt_world.TileType.stone, 4);
    const ship = ExpeditionState.shipAnchor;
    world.placeBuildingAt(ship.x, ship.y, z, BuildingType.landingPad);
    _placeAncientRuin(world, body);
    final settlement = Settlement(id: body.id, world: world, biome: biome);
    settlement.explorationTracker.reveal([
      for (var y = -12; y <= 10; y++)
        for (var x = -12; x <= 12; x++) (x: x, y: y),
    ]);
    settlements[body.id] = settlement;
    return ExpeditionState(body: body, settlement: settlement, cache: null, colony: true);
  }

  // --- Allianz-Zuweisung ---------------------------------------------------

  /// Ob die angedockte Station im Allianz-Raum liegt.
  bool get dockedAtAlliance {
    final station = space.dockedStation;
    return station != null && zoneOf(station) == SystemZone.alliance;
  }

  /// Planet, den die Allianz in diesem System zuweisen würde: unter den
  /// kolonisierbaren Planeten je Spieler verschieden (Mehrspieler), bevorzugt
  /// gemäßigte Welten.
  CelestialBody? allianceOffer() {
    if (!dockedAtAlliance) return null;
    final candidates = [
      for (final body in space.system.bodies)
        if (body.type == CelestialBodyType.planet && colonizable(body)) body,
    ];
    if (candidates.isEmpty) return null;
    final terran = candidates.where((b) => b.kind == PlanetKind.terran).toList();
    final pool = terran.isNotEmpty ? terran : candidates;
    final hash = playerId.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7fffffff);
    return pool[hash % pool.length];
  }

  /// Nimmt die Zuweisung der angedockten Allianz-Station an (einmal je
  /// Spieler).
  bool acceptAllianceAssignment() {
    if (allianceContract != null) {
      feedbackMessage.value = 'Die Allianz weist jedem Siedler nur einen Planeten zu — deiner ist ${galaxyBody(allianceContract!.bodyId)?.name ?? allianceContract!.bodyId}.';
      return false;
    }
    final body = allianceOffer();
    if (body == null) {
      feedbackMessage.value = 'Hier vergibt die Allianz keine Planeten.';
      return false;
    }
    allianceContract = AllianceContract(systemId: space.system.id, bodyId: body.id);
    space.navTargetId = body.id;
    feedbackMessage.value = 'Zuweisung angenommen: ${body.name}. Kurs ist gesetzt — dort mit einem Kolonie-Kit die Kolonie gründen.';
    return true;
  }

  /// Zahlt offene Pacht, soweit die Credits reichen.
  int payAllianceDebt() {
    final contract = allianceContract;
    if (contract == null || contract.debt <= 0) {
      feedbackMessage.value = 'Keine offene Pacht.';
      return 0;
    }
    final paid = math.min(contract.debt, inventory.count(Resource.credits));
    if (paid <= 0) {
      feedbackMessage.value = 'Nicht genug Credits.';
      return 0;
    }
    inventory.remove(Resource.credits, paid);
    contract.debt -= paid;
    feedbackMessage.value = '$paid Credits Pacht bezahlt${contract.debt > 0 ? ' — noch ${contract.debt} offen' : ''}.';
    return paid;
  }

  /// Verbucht die Pacht der Allianz-Kolonie für jeden neuen Spieltag; was
  /// die Credits nicht decken, wird Schuld.
  void _chargeAllianceLease(int day) {
    final contract = allianceContract;
    final last = contract?.leaseDay;
    if (contract == null || last == null || day <= last) return;
    final due = (day - last) * ColonyBalance.allianceLeasePerDay;
    contract.leaseDay = day;
    final paid = math.min(due, inventory.count(Resource.credits));
    inventory.remove(Resource.credits, paid);
    contract.debt += due - paid;
    if (paid < due) {
      feedbackMessage.value = 'Allianz-Pacht: ${due - paid} Credits konnten nicht bezahlt werden — offen ${contract.debt}.';
    }
  }

  /// Bauauflage der Allianz-Kolonie, oder `null`, wenn hier gebaut werden
  /// darf.
  String? colonyBuildRestriction(({int x, int y}) tile, BuildingType type) {
    final record = colonies[_site.id];
    if (record == null || !record.alliance) return null;
    const pad = ExpeditionState.shipAnchor;
    const radius = ColonyBalance.allianceBuildRadius;
    final footprint = type.footprint;
    final corners = [tile, (x: tile.x + footprint.width - 1, y: tile.y + footprint.height - 1)];
    for (final corner in corners) {
      final dx = simulationWorld.deltaX(pad.x + 1, corner.x).abs();
      final dy = (corner.y - pad.y - 1).abs();
      if (math.max(dx, dy) > radius) return 'Bauauflage der Allianz: gebaut wird nur im Umkreis von $radius Feldern um das Landepad.';
    }
    return null;
  }

  /// Gebäude, die eine Kolonie erst ab einer Stufe bauen darf (Etappe 4),
  /// oder `null`, wenn es geht.
  String? colonyStageRestriction(BuildingType type) {
    final record = colonies[_site.id];
    final needed = ColonyBalance.buildingStage[type];
    if (record == null || needed == null) return null;
    if (record.stage < needed) return '${buildingDefinitionFor(type).name} baut die Kolonie erst ab der Stufe ${colonyStages[needed].name}.';
    // Bauauflage der Allianz: Kern- und Fusionskraft nur mit Genehmigung.
    if ((type == BuildingType.reactor || type == BuildingType.fusionReactor) && record.alliance && !(allianceContract?.nuclearPermit ?? false)) {
      return 'Bauauflage der Allianz: Kernkraft nur mit Genehmigung — zu kaufen an einer Allianz-Station.';
    }
    return null;
  }

  /// Kauft die Kernkraft-Genehmigung für den Allianz-Planeten.
  bool buyNuclearPermit() {
    final contract = allianceContract;
    if (!dockedAtAlliance || contract == null) {
      feedbackMessage.value = 'Genehmigungen gibt es an Allianz-Stationen für den zugewiesenen Planeten.';
      return false;
    }
    if (contract.nuclearPermit) {
      feedbackMessage.value = 'Die Genehmigung liegt schon vor.';
      return false;
    }
    if (!inventory.has(Resource.credits, ColonyBalance.nuclearPermitPrice)) {
      feedbackMessage.value = 'Die Genehmigung kostet ${ColonyBalance.nuclearPermitPrice} Credits.';
      return false;
    }
    inventory.remove(Resource.credits, ColonyBalance.nuclearPermitPrice);
    contract.nuclearPermit = true;
    feedbackMessage.value = 'Kernkraft-Genehmigung erteilt.';
    return true;
  }

  // --- Kolonie-Kit ---------------------------------------------------------

  /// Ob die angedockte Station Kolonie-Kits verkauft (Allianz-Werften).
  bool get dockedSellsColonyKit => dockedAtAlliance && ColonyBalance.sellsKit(dockedProfile?.role);

  /// Kauft ein Kolonie-Kit in den Frachtraum.
  bool buyColonyKit() {
    if (!dockedSellsColonyKit) {
      feedbackMessage.value = 'Kolonie-Kits gibt es nur an Allianz-Werften.';
      return false;
    }
    if (!inventory.has(Resource.credits, ColonyBalance.kitPrice)) {
      feedbackMessage.value = 'Ein Kolonie-Kit kostet ${ColonyBalance.kitPrice} Credits.';
      return false;
    }
    if (ship.freeCargoSpace < 1) {
      feedbackMessage.value = 'Kein Platz im Frachtraum.';
      return false;
    }
    inventory.remove(Resource.credits, ColonyBalance.kitPrice);
    ship.cargo.add(Resource.colonyKit, 1);
    feedbackMessage.value = 'Kolonie-Kit gekauft — such dir mit dem Scanner [P] einen Planeten.';
    return true;
  }

  /// Inhalt des Reiters „Kolonie“ im Stationsmenü, oder `null`, wenn die
  /// Station nichts dazu anbietet.
  ColonyServiceState? get colonyService {
    if (!dockedAtAlliance) return null;
    final contract = allianceContract;
    final offer = contract == null ? allianceOffer() : null;
    return ColonyServiceState(
      credits: inventory.count(Resource.credits),
      kitPrice: dockedSellsColonyKit ? ColonyBalance.kitPrice : null,
      kitsAboard: colonyKitsAboard,
      offerName: offer?.name,
      offerDescription: offer?.description,
      assignedName: contract == null ? null : (galaxyBody(contract.bodyId)?.name ?? contract.bodyId),
      assignedSystem: contract == null ? null : galaxy.system(contract.systemId)?.name,
      founded: contract != null && isColony(contract.bodyId),
      debt: contract?.debt ?? 0,
      nuclearPermit: contract?.nuclearPermit ?? false,
      quota: contract != null && colonies[contract.bodyId] != null ? quotaLabel(colonies[contract.bodyId]!, contract) : null,
      colonies: [for (final record in colonies.values) '${record.name} (${galaxy.system(record.systemId)?.name ?? record.systemId}, ${record.totalPopulation} Siedler)'],
      recruitOffer: recruitOffer,
      berths: berths,
      passengers: Map.of(passengers),
    );
  }

  // --- Spielstand ----------------------------------------------------------

  Map<String, Object?> coloniesToJson() => {
    'colonies': [for (final record in colonies.values) record.toJson()],
    'alliance': allianceContract?.toJson(),
    ...settlersToJson(),
    ...ruinsToJson(),
  };

  /// Muss vor den Siedlungen geladen werden: Kolonie-Körper bekommen dann
  /// ihren ganzen Planeten statt einer Landezone.
  void restoreColoniesFromJson(Map<String, dynamic>? json) {
    colonies.clear();
    allianceContract = null;
    for (final figure in colonyFigures.values) {
      figure.removeFromParent();
    }
    colonyFigures.clear();
    passengers.clear();
    recruited.clear();
    exploredRuins.clear();
    foreignRuins.clear();
    if (json == null) return;
    for (final raw in (json['colonies'] as List? ?? const [])) {
      final record = ColonyRecord.fromJson((raw as Map).cast<String, dynamic>());
      colonies[record.bodyId] = record;
    }
    final alliance = json['alliance'];
    if (alliance is Map) allianceContract = AllianceContract.fromJson(alliance.cast<String, dynamic>());
    restoreSettlersFromJson(json);
    restoreRuinsFromJson(json);
  }
}

/// Reiter „Kolonie“ an Allianz-Stationen.
class ColonyServiceState {
  final int credits;

  /// Preis eines Kits, `null`, wenn diese Station keine verkauft.
  final int? kitPrice;
  final int kitsAboard;

  /// Planet, den die Allianz hier zuweisen würde (nur ohne Vertrag).
  final String? offerName;
  final String? offerDescription;

  /// Zugewiesener Planet und sein System (mit Vertrag).
  final String? assignedName;
  final String? assignedSystem;
  final bool founded;
  final int debt;

  /// Kernkraft-Genehmigung für den Allianz-Planeten (Etappe 5).
  final bool nuclearPermit;

  /// Nächste Lieferquote der Allianz-Kolonie (Etappe 6).
  final String? quota;

  /// Alle eigenen Kolonien (Name und System).
  final List<String> colonies;

  /// Wer hier heute anheuern würde (Etappe 2).
  final Map<SettlerRole, int> recruitOffer;

  /// Kojen aus Passagiermodulen und Siedler an Bord.
  final int berths;
  final Map<SettlerRole, int> passengers;

  int get passengersAboard => passengers.values.fold(0, (sum, n) => sum + n);

  const ColonyServiceState({
    required this.credits,
    required this.kitPrice,
    required this.kitsAboard,
    required this.offerName,
    required this.offerDescription,
    required this.assignedName,
    required this.assignedSystem,
    required this.founded,
    required this.debt,
    this.nuclearPermit = false,
    this.quota,
    required this.colonies,
    this.recruitOffer = const {},
    this.berths = 0,
    this.passengers = const {},
  });
}
