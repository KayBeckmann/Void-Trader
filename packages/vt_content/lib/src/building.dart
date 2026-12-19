import 'package:vt_core/vt_core.dart';

/// Baubare Objekte (Roadmap Phase 4: Baublöcke). Startet schmal mit zwei
/// Bausteinen, die zusammen "Sammeln → Verarbeiten → Ausbauen" zeigen —
/// weitere Baublöcke (Zäune, Lagerkisten, Pumpe, …) folgen später.
enum BuildingType {
  wall,
  workbench,
  market,
  landingPad,
  storage,

  /// Wohn-/Schutzgebäude aus Holz (Roadmap: "Holz als Baumaterial für
  /// Hütten ...", Kays Feedback 2026-09-27). Funktional wie [wall]/
  /// [storage] bisher ohne eigenes Innenleben — reiner Baustein/
  /// Meilenstein für die Kolonie, keine Bewohner-/Komfortsimulation in V1.
  hut,

  /// Leichte Wald-Umzäunung (Roadmap: "... Zäune ...", Kays Feedback
  /// 2026-09-27) — günstiger als [wall] (Stein/Mauer), dafür aus Holz statt
  /// Stein. Gleiche Funktion (Bewegungshindernis/Grundstücksgrenze), andere
  /// Ressourcenbasis.
  fence,

  /// Klettermechanik von den Hügeln zu den Bergen (Roadmap: "... Leitern,
  /// um auf Berge zu klettern", Kays Feedback 2026-09-27) — nur auf der
  /// Hügel-Ebene baubar, siehe VoidTraderGame.buildAt. Anders als jedes
  /// andere Gebäude bewusst NICHT bewegungsblockierend (siehe
  /// [BuildingMovement]): man muss auf ihr stehen können, damit
  /// VoidTraderGame den automatischen Ebenenwechsel Hügel↔Berge auslösen
  /// kann (analog zur begehbaren Rampen-Tile für Oberfläche↔Hügel in
  /// vt_world).
  ladder,

  /// Drohnenhub (2×2, Tech „Automatisierung“): Heimat, Ladestation und
  /// Werkstatt für Arbeitsdrohnen. Die Drohnen fliegen im Umkreis
  /// ([droneHubRange]) zu ihren Aufträgen und bringen den Ertrag ins Lager
  /// (Feedback 28.11.2026: „Die Drohnen sollen sich bewegen und die
  /// Rohstoffe ins Lager bringen“). Braucht Strom.
  droneHub,

  /// Pumpt automatisch Wasser im Umkreis ([pumpRange]) ab (Roadmap
  /// MVP-Definition Punkt 5: "Spieler kann mit Graben/Pumpe/Abdichten
  /// reagieren") — nur eine Weltposition, siehe VoidTraderGame.pumps in
  /// `apps/void_trader`.
  pump,

  /// Lohnarbeit für Credits, ohne Rohstoffeinsatz (Kays Feedback: "eine
  /// Werkstatt, in der man für Credits arbeiten kann") — ergänzt
  /// [workbench]/[market] um einen dritten Weg an Credits zu kommen, der
  /// weder Rohstoffe verbraucht (wie Craften) noch vorhandene Fracht
  /// voraussetzt (wie Verkaufen). Siehe VoidTraderGame.workAt.
  workshop,

  /// Dorfhaus (3×3), Zuhause der Dorfbewohner — nur Teil des Startdorfs,
  /// nicht vom Spieler baubar (Konzept-Neustart 28.11.2026).
  house,

  /// Dorfbrunnen auf der Plaza.
  well,

  /// Auftragsbrett: zeigt die offenen Aufträge der Dorfbewohner.
  noticeBoard,

  /// Forschungsterminal (2×2): wandelt Proben in Forschungspunkte um und
  /// öffnet den Tech-Tree.
  terminal,

  /// Schmelzofen (2×2): Erz + Holz → Metallbarren (Akt 2).
  smelter,

  /// Generator (2×2): versorgt Gebäude in der Nähe mit Energie (Akt 2).
  generator,

  /// Bio-Raffinerie (2×2): Nahrung + Holz → Treibstoff (Akt 3).
  refinery,

  /// Kohlenmeiler (2×2): verschwelt Holz zu Holzkohle (Feedback 28.11.2026:
  /// „Holz kann zu Kohle veredelt werden“).
  charcoalKiln,

  /// Solarzelle (1×1): Strom nur bei Tag.
  solarPanel,

  /// Windrad (1×1): Strom je nach Wetter, bei Sturm am meisten.
  windTurbine,

  /// Wasserkraftwerk (2×2): gleichmäßiger Strom, muss am Wasser stehen.
  waterWheel,

  /// Akku (1×1): speichert überschüssigen Strom für die Nacht.
  battery,

  /// Förderaufzug (1×1) neben einem Höhleneingang: holt Material aus Lagern
  /// der unteren Ebenen am Schacht nach oben und führt Strom hinunter
  /// (Feedback 28.11.2026: „Wie kommen die Rohstoffe … nach oben?“).
  elevator,

  /// Stromkabel (1×1, begehbar): verbindet entfernte Gebäude mit einem
  /// Stromnetz (Feedback 28.11.2026: „Stromkabel wären noch gut, damit man
  /// entfernte Punkte in bestehende Infrastruktur einbinden kann“).
  cable,

  /// Werft (3×3): fertigt Schiffsteile und montiert das eigene Schiff (Akt 3).
  shipyard,

  /// Wrack des abgestürzten Shuttles (3×3) — Kulisse am Dorfrand und
  /// erzählerischer Startpunkt („gestrandet“).
  wreck,

  // --- Kolonie-Forschung (Roadmap Kolonie 19.12.2026, Etappe 5) ---

  /// Heizung (1×1): Lebenserhaltung auf Eiswelten, braucht Strom.
  heater,

  /// Luftfilter (1×1): Lebenserhaltung auf Vulkanwelten, braucht Strom.
  airFilter,

  /// Wasseraufbereitung (2×2): Wasser für weitere Siedler, braucht Strom.
  waterPurifier,

  /// Hydroponik (2×2): Nahrung ohne Felder, braucht Strom.
  hydroponics,

  /// Krankenstation (2×2): weniger Krankheit, schnellere Genesung.
  infirmary,

  /// Kernkraftwerk (3×3): viel Strom aus Kristall; ab Stufe Kolonie, in
  /// der Allianz-Kolonie nur mit Genehmigung.
  reactor,

  /// Orbitaldepot (2×2, Kolonie Etappe 6): Fracht zwischen Schiff und
  /// Kolonie tauschen, ohne zu landen.
  orbitalDepot,

  /// Fusionskraftwerk (3×3, Kolonie Etappe 8): sehr viel Strom aus Gas; ab
  /// Stufe Stadt, auf Allianz-Land nur mit Genehmigung.
  fusionReactor,

  /// Alte Ruine (3×3, Kolonie Etappe 9): auf manchen Planeten erzeugt; wer
  /// sie erforscht, findet ein Fragment alter Forschung.
  ancientRuin,
}

/// Balancing-Daten für einen [BuildingType]: Name + Baukosten in
/// Rohstoffen.
class BuildingDefinition {
  final BuildingType type;
  final String name;
  final Map<Resource, int> buildCost;

  /// Ob der Spieler dieses Gebäude selbst bauen kann. Dorfgebäude (Haus,
  /// Brunnen, Auftragsbrett, Terminal, Wrack) stehen nur im Startdorf.
  final bool playerBuildable;

  const BuildingDefinition({
    required this.type,
    required this.name,
    required this.buildCost,
    this.playerBuildable = true,
  });
}

/// Balancing-Tabelle aller Gebäude-Definitionen.
const Map<BuildingType, BuildingDefinition> buildingDefinitions = {
  BuildingType.wall: BuildingDefinition(
    type: BuildingType.wall,
    name: 'Mauer',
    buildCost: {Resource.stone: 3},
  ),
  BuildingType.workbench: BuildingDefinition(
    type: BuildingType.workbench,
    name: 'Werkbank',
    buildCost: {Resource.stone: 2, Resource.ore: 1, Resource.wood: 2},
  ),
  BuildingType.hut: BuildingDefinition(
    type: BuildingType.hut,
    name: 'Hütte',
    buildCost: {Resource.wood: 6, Resource.stone: 2},
  ),
  BuildingType.fence: BuildingDefinition(
    type: BuildingType.fence,
    name: 'Zaun',
    buildCost: {Resource.wood: 2},
  ),
  BuildingType.ladder: BuildingDefinition(
    type: BuildingType.ladder,
    name: 'Leiter',
    buildCost: {Resource.wood: 4},
  ),
  BuildingType.market: BuildingDefinition(
    type: BuildingType.market,
    name: 'Marktkiosk',
    buildCost: {Resource.stone: 5, Resource.ore: 2},
  ),
  BuildingType.landingPad: BuildingDefinition(
    type: BuildingType.landingPad,
    name: 'Landepad',
    buildCost: {Resource.stone: 8, Resource.ore: 4, Resource.component: 2},
  ),
  BuildingType.storage: BuildingDefinition(
    type: BuildingType.storage,
    name: 'Lager',
    buildCost: {Resource.stone: 4},
  ),
  BuildingType.droneHub: BuildingDefinition(
    type: BuildingType.droneHub,
    name: 'Drohnenhub',
    buildCost: {Resource.stone: 6, Resource.ingot: 3, Resource.component: 2, Resource.circuit: 1},
  ),
  BuildingType.pump: BuildingDefinition(
    type: BuildingType.pump,
    name: 'Pumpe',
    buildCost: {Resource.stone: 3, Resource.component: 2},
  ),
  BuildingType.workshop: BuildingDefinition(
    type: BuildingType.workshop,
    name: 'Werkstatt',
    buildCost: {Resource.stone: 3, Resource.wood: 3, Resource.component: 1},
    playerBuildable: false,
  ),
  BuildingType.house: BuildingDefinition(
    type: BuildingType.house,
    name: 'Dorfhaus',
    buildCost: {},
    playerBuildable: false,
  ),
  // Seit Kolonie Etappe 3 baubar: Wasser für die Siedler einer Kolonie.
  BuildingType.well: BuildingDefinition(
    type: BuildingType.well,
    name: 'Brunnen',
    buildCost: {Resource.stone: 4, Resource.wood: 2},
  ),
  BuildingType.noticeBoard: BuildingDefinition(
    type: BuildingType.noticeBoard,
    name: 'Auftragsbrett',
    buildCost: {},
    playerBuildable: false,
  ),
  BuildingType.terminal: BuildingDefinition(
    type: BuildingType.terminal,
    name: 'Forschungsterminal',
    buildCost: {},
    playerBuildable: false,
  ),
  BuildingType.wreck: BuildingDefinition(
    type: BuildingType.wreck,
    name: 'Shuttle-Wrack',
    buildCost: {},
    playerBuildable: false,
  ),
  BuildingType.smelter: BuildingDefinition(
    type: BuildingType.smelter,
    name: 'Schmelzofen',
    buildCost: {Resource.stone: 10, Resource.wood: 4},
  ),
  BuildingType.generator: BuildingDefinition(
    type: BuildingType.generator,
    name: 'Generator',
    buildCost: {Resource.stone: 4, Resource.ingot: 3, Resource.component: 2},
  ),
  BuildingType.refinery: BuildingDefinition(
    type: BuildingType.refinery,
    name: 'Bio-Raffinerie',
    buildCost: {Resource.stone: 6, Resource.ingot: 3, Resource.component: 2},
  ),
  BuildingType.charcoalKiln: BuildingDefinition(
    type: BuildingType.charcoalKiln,
    name: 'Kohlenmeiler',
    buildCost: {Resource.stone: 6, Resource.wood: 4},
  ),
  BuildingType.solarPanel: BuildingDefinition(
    type: BuildingType.solarPanel,
    name: 'Solarzelle',
    buildCost: {Resource.ingot: 1, Resource.circuit: 1, Resource.stone: 1},
  ),
  BuildingType.windTurbine: BuildingDefinition(
    type: BuildingType.windTurbine,
    name: 'Windrad',
    buildCost: {Resource.ingot: 2, Resource.component: 2, Resource.wood: 2},
  ),
  BuildingType.waterWheel: BuildingDefinition(
    type: BuildingType.waterWheel,
    name: 'Wasserkraftwerk',
    buildCost: {Resource.stone: 6, Resource.wood: 4, Resource.ingot: 2, Resource.component: 2},
  ),
  BuildingType.battery: BuildingDefinition(
    type: BuildingType.battery,
    name: 'Akku',
    buildCost: {Resource.ingot: 2, Resource.circuit: 2},
  ),
  BuildingType.elevator: BuildingDefinition(
    type: BuildingType.elevator,
    name: 'Förderaufzug',
    buildCost: {Resource.stone: 6, Resource.ingot: 3, Resource.component: 3},
  ),
  BuildingType.cable: BuildingDefinition(
    type: BuildingType.cable,
    name: 'Stromkabel',
    buildCost: {Resource.ore: 1},
  ),
  BuildingType.heater: BuildingDefinition(
    type: BuildingType.heater,
    name: 'Heizung',
    buildCost: {Resource.ingot: 2, Resource.component: 1},
  ),
  BuildingType.airFilter: BuildingDefinition(
    type: BuildingType.airFilter,
    name: 'Luftfilter',
    buildCost: {Resource.ingot: 2, Resource.component: 1, Resource.circuit: 1},
  ),
  BuildingType.waterPurifier: BuildingDefinition(
    type: BuildingType.waterPurifier,
    name: 'Wasseraufbereitung',
    buildCost: {Resource.stone: 4, Resource.ingot: 4, Resource.component: 3, Resource.circuit: 1},
  ),
  BuildingType.hydroponics: BuildingDefinition(
    type: BuildingType.hydroponics,
    name: 'Hydroponik',
    buildCost: {Resource.stone: 4, Resource.ingot: 3, Resource.component: 2, Resource.crystal: 1},
  ),
  BuildingType.infirmary: BuildingDefinition(
    type: BuildingType.infirmary,
    name: 'Krankenstation',
    buildCost: {Resource.stone: 8, Resource.wood: 4, Resource.ingot: 2, Resource.component: 2},
  ),
  BuildingType.reactor: BuildingDefinition(
    type: BuildingType.reactor,
    name: 'Kernkraftwerk',
    buildCost: {Resource.stone: 20, Resource.ingot: 12, Resource.component: 8, Resource.circuit: 6, Resource.crystal: 6},
  ),
  BuildingType.orbitalDepot: BuildingDefinition(
    type: BuildingType.orbitalDepot,
    name: 'Orbitaldepot',
    buildCost: {Resource.stone: 12, Resource.ingot: 8, Resource.component: 6, Resource.circuit: 3},
  ),
  BuildingType.fusionReactor: BuildingDefinition(
    type: BuildingType.fusionReactor,
    name: 'Fusionskraftwerk',
    buildCost: {Resource.stone: 30, Resource.ingot: 20, Resource.component: 12, Resource.circuit: 10, Resource.crystal: 10},
  ),
  BuildingType.ancientRuin: BuildingDefinition(
    type: BuildingType.ancientRuin,
    name: 'Alte Ruine',
    buildCost: {},
    playerBuildable: false,
  ),
  BuildingType.shipyard: BuildingDefinition(
    type: BuildingType.shipyard,
    name: 'Werft',
    buildCost: {
      Resource.stone: 12,
      Resource.ingot: 5,
      Resource.component: 4,
      Resource.circuit: 2,
    },
  ),
};

/// Wie viele Einheiten (ohne Credits) ein Lager fasst.
const int storageCapacity = 150;

/// Wie viele Einheiten (ohne Credits) der Spieler im Rucksack tragen kann.
const int backpackCapacity = 40;

/// Reichweiten in Kacheln, gemessen von der Grundfläche des Gebäudes
/// (Feedback 28.11.2026: „Pumpen und Generator haben Reichweite in einem
/// Umkreis“). Stationen und Baustellen nehmen Material aus Lagern in
/// [storageRange]; ein Generator versorgt alles in [generatorRange].
const int storageRange = 12;
const int generatorRange = 10;
const int pumpRange = 4;
const int droneHubRange = 12;

/// Reichweite eines Gebäudes, falls es eine hat (für die Anzeige). Alle
/// Kraftwerke und Akkus verbinden Verbraucher im Umkreis [generatorRange]
/// mit dem Stromnetz; der Förderaufzug holt aus Lagern im Umkreis
/// [storageRange] um den Schacht.
int? rangeOf(BuildingType type) => switch (type) {
  BuildingType.storage || BuildingType.elevator => storageRange,
  BuildingType.reactor ||
  BuildingType.fusionReactor ||
  BuildingType.generator ||
  BuildingType.solarPanel ||
  BuildingType.windTurbine ||
  BuildingType.waterWheel ||
  BuildingType.battery => generatorRange,
  BuildingType.pump => pumpRange,
  BuildingType.droneHub => droneHubRange,
  _ => null,
};

/// Alle Gebäude, die der Spieler grundsätzlich bauen kann (ob schon
/// erforscht, entscheidet der Tech-Tree).
List<BuildingType> get playerBuildableTypes => [
  for (final type in BuildingType.values)
    if (buildingDefinitionFor(type).playerBuildable) type,
];

/// Grundfläche eines Gebäudes in Kacheln (Konzept-Neustart 28.11.2026:
/// "Gebäude bekommen echte Größen"). Der Ankerpunkt ist die obere linke
/// Kachel; alle Kacheln der Grundfläche gehören zum Gebäude.
extension BuildingFootprint on BuildingType {
  ({int width, int height}) get footprint {
    switch (this) {
      case BuildingType.house:
      case BuildingType.landingPad:
      case BuildingType.shipyard:
      case BuildingType.wreck:
      case BuildingType.workshop:
      case BuildingType.reactor:
      case BuildingType.fusionReactor:
      case BuildingType.ancientRuin:
        return (width: 3, height: 3);
      case BuildingType.hut:
      case BuildingType.market:
      case BuildingType.terminal:
      case BuildingType.smelter:
      case BuildingType.generator:
      case BuildingType.refinery:
      case BuildingType.droneHub:
      case BuildingType.charcoalKiln:
      case BuildingType.waterWheel:
      case BuildingType.waterPurifier:
      case BuildingType.hydroponics:
      case BuildingType.infirmary:
      case BuildingType.orbitalDepot:
        return (width: 2, height: 2);
      case BuildingType.wall:
      case BuildingType.workbench:
      case BuildingType.storage:
      case BuildingType.fence:
      case BuildingType.ladder:
      case BuildingType.pump:
      case BuildingType.solarPanel:
      case BuildingType.windTurbine:
      case BuildingType.battery:
      case BuildingType.elevator:
      case BuildingType.cable:
      case BuildingType.well:
      case BuildingType.noticeBoard:
      case BuildingType.heater:
      case BuildingType.airFilter:
        return (width: 1, height: 1);
    }
  }
}

/// Bequemlichkeitszugriff auf [buildingDefinitions].
BuildingDefinition buildingDefinitionFor(BuildingType type) {
  final definition = buildingDefinitions[type];
  if (definition == null) {
    throw StateError('Keine BuildingDefinition für $type hinterlegt');
  }
  return definition;
}

/// Bewegungs-Eigenschaft je Gebäudetyp (Roadmap MOV-01: "Gebäude ... sind
/// Hindernisse"). Jedes platzierte Gebäude blockiert die Bewegung — man
/// steht neben seiner Werkbank, nicht in ihr. Als Erweiterung statt
/// festem `true` in [World.placeBuildingAt] modelliert, damit ein
/// zukünftiger begehbarer Gebäudetyp (z.B. ein Bodenpanel) die Regel
/// gezielt überschreiben kann, ohne die Aufrufer anzufassen — [ladder] ist
/// seit der Höhen-Klettermechanik (Kays Feedback 2026-09-27) genau dieser
/// Fall: man muss auf ihr stehen können, damit der automatische
/// Ebenenwechsel Hügel↔Berge sie überhaupt erreicht.
extension BuildingMovement on BuildingType {
  bool get blocksMovement => this != BuildingType.ladder && this != BuildingType.cable;
}
