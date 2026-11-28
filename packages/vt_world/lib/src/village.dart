import 'package:vt_content/vt_content.dart';

import 'tile.dart';
import 'world.dart';
import 'z_level.dart';

/// Benannte Orte im Startdorf, an denen Bewohner wohnen, arbeiten oder sich
/// treffen. Koordinaten sind begehbare Welt-Kacheln (meist vor einer Tür).
enum VillageSpot {
  playerSpawn,
  playerHomeDoor,
  plaza,
  noticeBoard,
  market,
  workshop,
  terminal,
  fields,
  quarry,
  wreck,
  landingPad,
  guardPost,
  houseA,
  houseB,
  houseC,
  houseD,
}

/// Grundriss des Startdorfs (Konzept-Neustart 28.11.2026). Die Karte ist
/// 27 × 27 Kacheln groß und deckt die sichere Startzone ab
/// (x und y von −13 bis 13, Zeile 0 = y −13).
///
/// Legende: `.` Wiese (unverändert), `=` Erdweg, `#` Acker, `T` Baum,
/// `R` Fels, `O` Erzader. Gebäude stehen getrennt in [villageBuildings].
const List<String> villageTerrain = [
  'T.TTT.TTTTTT.T...TTRRRTOTT.', // -13
  'TTTTT.TTTTT..TTTT..TRORRTTT', // -12
  'TTT...TT.....TT.T...TRRRRTT', // -11
  'TT.......................TT', // -10
  'TT.......................TT', // -9
  'TT......................TTT', // -8
  'TT.......................TT', // -7
  'TTT.....................TTT', // -6
  'TT..==================..TT.', // -5
  'TT...........=..........TTT', // -4
  'T............=...........T.', // -3
  'T.#######.=======........TT', // -2
  'T.#######.================.', // -1
  '..#######=================T', // 0
  'T.#######.=======..........', // 1
  'T.#######.=======.........T', // 2
  'T............=..........TTT', // 3
  '.T...........=...........TT', // 4
  'TT...........=...........T.', // 5
  'TT...........=..........T.T', // 6
  '....==========...........TT', // 7
  'TTT..........=...........TT', // 8
  '.T...........=...........TT', // 9
  'T........T............T...T', // 10
  'TTTT..TT...T..............T', // 11
  'TTTTTTTTTTT.T.T...T.TTT.TTT', // 12
  'T.TTTTTTTTT.T...T.TT.TT.TTT', // 13
];

/// Gebäude des Startdorfs mit ihrer oberen linken Kachel.
const List<({BuildingType type, int x, int y})> villageBuildings = [
  (type: BuildingType.house, x: -10, y: -9),
  (type: BuildingType.house, x: -5, y: -9),
  (type: BuildingType.terminal, x: 3, y: -8),
  (type: BuildingType.house, x: 7, y: -9),
  (type: BuildingType.well, x: 0, y: -1),
  (type: BuildingType.noticeBoard, x: 2, y: -2),
  (type: BuildingType.market, x: 5, y: -3),
  (type: BuildingType.workshop, x: 8, y: -4),
  (type: BuildingType.storage, x: 11, y: -3),
  (type: BuildingType.hut, x: -5, y: 4),
  (type: BuildingType.house, x: -10, y: 4),
  (type: BuildingType.landingPad, x: -1, y: 9),
  (type: BuildingType.wreck, x: 4, y: 9),
];

/// Erzfeld knapp östlich des Steinbruchs, außerhalb des Dorfs (Feedback
/// 28.11.2026: das Startdorf soll in unter einer Stunde zu schaffen sein —
/// genug Erz an der Oberfläche, damit ein Drohnenhub sich lohnt). Zeile 0 =
/// y −12, Spalte 0 = x 14. `O` Erz, `R` Fels, `.` Wiese.
const List<String> villageOreField = [
  '.RROORR.',
  'ROOOOORR',
  'ROOROOOR',
  '.OOOOROO',
  'ROOROOOR',
  'ROOOOOR.',
  '.RRORR..',
];

/// Obere linke Ecke von [villageOreField].
const ({int x, int y}) villageOreFieldOrigin = (x: 14, y: -12);

/// Zaun rund um die Dorffelder, mit Tor zum Weg auf der Ostseite.
List<({int x, int y})> get villageFence => [
  for (var x = -12; x <= -3; x++) (x: x, y: -3),
  for (var x = -12; x <= -3; x++) (x: x, y: 3),
  for (var y = -2; y <= 2; y++) (x: -12, y: y),
  for (var y = -2; y <= 2; y++)
    if (y != 0) (x: -3, y: y),
];

const Map<VillageSpot, ({int x, int y})> villageSpots = {
  VillageSpot.playerSpawn: (x: -3, y: 7),
  VillageSpot.playerHomeDoor: (x: -4, y: 6),
  VillageSpot.plaza: (x: 0, y: 1),
  VillageSpot.noticeBoard: (x: 2, y: -1),
  VillageSpot.market: (x: 5, y: -1),
  VillageSpot.workshop: (x: 9, y: -1),
  VillageSpot.terminal: (x: 3, y: -6),
  VillageSpot.fields: (x: -7, y: 0),
  VillageSpot.quarry: (x: 9, y: -10),
  VillageSpot.wreck: (x: 5, y: 8),
  VillageSpot.landingPad: (x: 0, y: 8),
  VillageSpot.guardPost: (x: -1, y: -4),
  VillageSpot.houseA: (x: -9, y: -6),
  VillageSpot.houseB: (x: -4, y: -6),
  VillageSpot.houseC: (x: 8, y: -6),
  VillageSpot.houseD: (x: -9, y: 7),
};

/// Spielerhütte im Dorf (2×2): Schlafplatz des Spielers.
const ({int x, int y}) playerHomeAnchor = (x: -5, y: 4);

/// Legt das Startdorf in [world] an: Wege, Felder, Bäume, Felsen, Gebäude
/// und Zaun. Kosten fallen keine an — das Dorf gehört der Siedlung.
/// Gebäude, die (etwa nach einer Änderung des Grundrisses) nicht passen,
/// werden übersprungen statt zu werfen.
void buildStartingVillage(World world) {
  const z = ZLevel.surface;
  final half = villageTerrain.length ~/ 2;
  for (var row = 0; row < villageTerrain.length; row++) {
    final line = villageTerrain[row];
    for (var col = 0; col < line.length; col++) {
      final type = switch (line[col]) {
        '=' => TileType.dirt,
        '#' => TileType.farmland,
        'T' => TileType.forest,
        'R' => TileType.stone,
        'O' => TileType.ore,
        _ => null,
      };
      if (type != null) world.setTileAt(col - half, row - half, z, Tile(type));
    }
  }
  for (var row = 0; row < villageOreField.length; row++) {
    final line = villageOreField[row];
    for (var col = 0; col < line.length; col++) {
      final type = switch (line[col]) {
        'O' => TileType.ore,
        'R' => TileType.stone,
        _ => TileType.grass,
      };
      world.setTileAt(villageOreFieldOrigin.x + col, villageOreFieldOrigin.y + row, z, Tile(type));
    }
  }
  // Ein Durchgang vom Dorf durch den Waldrand zum Erzfeld.
  for (var y = -8; y <= -6; y++) {
    for (var x = 11; x <= 13; x++) {
      world.setTileAt(x, y, z, const Tile(TileType.grass));
    }
  }
  for (final building in villageBuildings) {
    world.placeBuildingAt(building.x, building.y, z, building.type);
  }
  for (final post in villageFence) {
    world.placeBuildingAt(post.x, post.y, z, BuildingType.fence);
  }
}

/// Ein benannter Dorfbewohner (Konzept-Neustart 28.11.2026). [sprite] ist
/// der Dateiname unter `characters/` in der App.
class Villager {
  final String id;
  final String name;
  final String role;
  final String sprite;
  final VillageSpot home;
  final VillageSpot work;
  final String greeting;

  const Villager({
    required this.id,
    required this.name,
    required this.role,
    required this.sprite,
    required this.home,
    required this.work,
    required this.greeting,
  });
}

const List<Villager> villagers = [
  Villager(
    id: 'mara',
    name: 'Mara',
    role: 'Dorfvorsteherin',
    sprite: 'villager_7',
    home: VillageSpot.houseA,
    work: VillageSpot.noticeBoard,
    greeting: 'Willkommen in Hollow Meadow. Wer hier mit anpackt, gehört dazu.',
  ),
  Villager(
    id: 'ingrid',
    name: 'Ingrid',
    role: 'Forscherin',
    sprite: 'scholar',
    home: VillageSpot.houseB,
    work: VillageSpot.terminal,
    greeting: 'Bring mir Proben, dann zeige ich dir, was das Terminal kann.',
  ),
  Villager(
    id: 'okan',
    name: 'Okan',
    role: 'Schmied',
    sprite: 'villager_1',
    home: VillageSpot.houseC,
    work: VillageSpot.workshop,
    greeting: 'In der Werkstatt gibt es immer Arbeit. Und Werkzeug, wenn du Material hast.',
  ),
  Villager(
    id: 'lio',
    name: 'Lio',
    role: 'Bäuerin',
    sprite: 'villager_6',
    home: VillageSpot.houseD,
    work: VillageSpot.fields,
    greeting: 'Ohne Ernte keine Kolonie. Die Felder brauchen jede Hand.',
  ),
  Villager(
    id: 'tamsin',
    name: 'Tamsin',
    role: 'Händler',
    sprite: 'villager_3',
    home: VillageSpot.houseC,
    work: VillageSpot.market,
    greeting: 'Ich kaufe fast alles. Zu fairen Preisen — meistens.',
  ),
  Villager(
    id: 'bram',
    name: 'Bram',
    role: 'Bergmann',
    sprite: 'villager_2',
    home: VillageSpot.houseA,
    work: VillageSpot.quarry,
    greeting: 'Im Nordosten liegt gutes Gestein. Erz auch, wenn man genau hinsieht.',
  ),
  Villager(
    id: 'jun',
    name: 'Jun',
    role: 'Pilotin',
    sprite: 'villager_0',
    home: VillageSpot.houseD,
    work: VillageSpot.wreck,
    greeting: 'Dein Shuttle fliegt nie wieder. Aber ein neues Schiff … das ließe sich bauen.',
  ),
  Villager(
    id: 'ruben',
    name: 'Ruben',
    role: 'Wache',
    sprite: 'guard',
    home: VillageSpot.houseB,
    work: VillageSpot.guardPost,
    greeting: 'Nachts bleibt man besser im Dorf.',
  ),
];

/// Wo sich ein Bewohner zur [timeOfDay] (0 = Mitternacht, 0.5 = Mittag)
/// aufhalten will: nachts zu Hause, tagsüber bei der Arbeit, mittags und
/// abends auf der Plaza.
VillageSpot scheduledSpot(Villager villager, double timeOfDay) {
  final hour = timeOfDay * 24;
  if (hour < 6.5 || hour >= 21.5) return villager.home;
  if (hour >= 12 && hour < 13) return VillageSpot.plaza;
  if (hour >= 18 && hour < 21.5) return VillageSpot.plaza;
  return villager.work;
}

/// Ob ein Bewohner zur [timeOfDay] schläft (dann ist er im Haus und nicht
/// zu sehen).
bool isVillagerAsleep(double timeOfDay) {
  final hour = timeOfDay * 24;
  return hour < 6 || hour >= 22;
}
