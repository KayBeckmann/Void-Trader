import 'package:vt_core/vt_core.dart';

import 'building.dart';

/// Technologien des Startdorfs (Konzept-Neustart 28.11.2026, Vault:
/// Konzept_Neustart_Kolonie_2026-11-28; überarbeitet nach dem ersten
/// Durchspielen: Forschung hängt an der Laborstufe, siehe [labStages]).
/// Reihenfolge = Anzeige im Tech-Tree.
enum TechId {
  workbench,
  stonework,
  carpentry,
  farming,
  hardenedTools,
  smelting,
  energy,
  metalwork,
  caving,
  electronics,
  automation,
  irrigation,
  logistics,
  renewables,
  batteries,
  hydropower,
  mineShaft,
  bioRefinery,
  shipyard,
  shipbuilding,
  launchClearance,

  // Wahlzweige: kein Knoten hier ist zum ersten Start nötig.
  fieldKitchen,
  workYard,
  gripper,
  conveyor,
  greenhouse,
  dispatcher,
  harvestBots,
  heatRecovery,
  compositeArmor,
  scanner,
  shieldGrid,
  fireControl,
  spectrum,
  cargoGantry,
  orbitalFarming,
  cooledWeapons,

  // Antriebe (Hyperraum, 20.12.2026): Sprungantriebe laufen nur mit
  // Forschung.
  jumpDrive,
  jumpCalibration,
  hyperDrive,

  // Erkundungssatelliten (20.12.2026).
  satellites,

  // Kolonie-Zweig (Roadmap Kolonie 19.12.2026, Etappe 5): freigeschaltet
  // durch die erste eigene Kolonie.
  lifeSupport,
  hydroponics,
  medicine,
  fission,
  shaftDrones,

  // Etappe 6: Anbindung ans All.
  orbitalLogistics,

  // Etappe 8: Ausbau zur Stadt.
  fusion,

  // Etappe 9: alte Forschung aus Ruinen, nur über Fragmente.
  ancientMasonry,
  ancientHealing,
  ancientMining,
}

enum TechBranch {
  colony('Landwirtschaft & Gebäude'),
  industry('Produktion'),
  space('Raumfahrt'),
  frontier('Kolonie'),
  ancient('Altertum');

  const TechBranch(this.label);
  final String label;
}

/// Zählbare Taten des Spielers — Grundlage der Meilensteine.
enum StatId {
  woodGathered,
  stoneMined,
  oreMined,
  tilesMined,
  foodHarvested,
  ingotsMade,
  componentsMade,
  circuitsMade,
  cavesEntered,
  questsCompleted,
  daysPassed,

  /// Rohstoffe, die Drohnen in ein Lager gebracht haben.
  droneDeliveries,

  /// Gegründete Kolonien (Kolonie Etappe 5).
  coloniesFounded,

  /// In Kolonien angekommene Siedler.
  settlersArrived,

  /// Höchste erreichte Kolonie-Stufe (1 Siedlung, 2 Kolonie, 3 Stadt).
  colonyStage,

  /// Fragmente alter Forschung aus erforschten Ruinen (Etappe 9).
  ancientFragments,

  /// Besuchte Sternsysteme.
  systemsVisited,

  /// Sprünge durch den Hyperraum.
  hyperJumps,
}

/// Dauerhafte Spielwirkungen, die keine eigenen Gebäude/Rezepte sind.
enum TechEffect {
  /// Grasflächen lassen sich zu Acker umgraben.
  tillSoil,

  /// Abbauen und Fällen kosten nur noch die halbe Ausdauer.
  halfStaminaMining,

  /// Unter Tage fallen doppelt so viele Proben an, die Sicht ist weiter.
  caveExpertise,

  /// Jede Ernte bringt doppelt so viel Nahrung.
  doubleHarvest,

  /// Drohnen können pflanzen und ernten.
  farmDrones,

  /// Drohnen können zwischen Lagern umlagern.
  haulDrones,

  /// Ein Drohnenhub fasst mehr Drohnen.
  largerHubs,

  /// Das eigene Schiff kann in der Werft montiert werden.
  shipAssembly,

  /// Drohnen arbeiten über einen Förderaufzug auch in den Ebenen darunter.
  crossLevelDrones,

  /// Alte Baukunst: eine Hütte bietet einem Siedler mehr Platz.
  ancientHousing,

  /// Alte Heilkunst: nur halb so viele neue Krankheitsfälle.
  ancientHealing,

  /// Alte Bergbautechnik: Siedler im Bergbau fördern je Tag einen Stein mehr.
  ancientMining,
}

/// Eine Bedingung „Tu X so oft“.
class Milestone {
  final StatId stat;
  final int target;
  final String label;

  const Milestone(this.stat, this.target, this.label);
}

class TechDefinition {
  final TechId id;
  final TechBranch branch;
  final String name;
  final String description;

  /// Akt 1 „Ankommen“, 2 „Aufbauen“, 3 „Abheben“ — zugleich die
  /// Laborstufe, die das Forschungsterminal mindestens haben muss
  /// (siehe [labStages]).
  final int act;
  final int researchCost;
  final List<TechId> prerequisites;
  final Milestone milestone;
  final List<BuildingType> unlocksBuildings;
  final List<String> unlocksRecipes;

  /// Schiffsmodule (Ids), die erst mit dieser Tech arbeiten.
  final List<String> unlocksModules;
  final List<TechEffect> effects;

  const TechDefinition({
    required this.id,
    required this.branch,
    required this.name,
    required this.description,
    required this.act,
    required this.researchCost,
    this.prerequisites = const [],
    required this.milestone,
    this.unlocksBuildings = const [],
    this.unlocksRecipes = const [],
    this.unlocksModules = const [],
    this.effects = const [],
  });

  /// Laborstufe, die diese Tech braucht.
  int get labLevel => act;
}

/// Eine Ausbaustufe des Forschungsterminals (Feedback 28.11.2026: „Die
/// Forschung sollte an die Infrastruktur logisch gekoppelt sein“). Höhere
/// Techs brauchen ein besseres Labor, das Labor braucht Strom und Material
/// aus einem Lager in Reichweite.
class LabStage {
  final int level;
  final String name;

  /// Kosten für den Ausbau AUF diese Stufe.
  final Map<Resource, int> upgradeCost;

  /// Ob das Terminal für diese Stufe Strom von einem Generator braucht.
  final bool needsPower;

  const LabStage({
    required this.level,
    required this.name,
    this.upgradeCost = const {},
    this.needsPower = false,
  });
}

const List<LabStage> labStages = [
  LabStage(level: 1, name: 'Forschungsterminal'),
  LabStage(
    level: 2,
    name: 'Labor',
    upgradeCost: {Resource.ingot: 3, Resource.component: 4, Resource.stone: 6},
    needsPower: true,
  ),
  LabStage(
    level: 3,
    name: 'Forschungszentrum',
    upgradeCost: {Resource.circuit: 3, Resource.ingot: 3, Resource.component: 4},
    needsPower: true,
  ),
];

/// Höchste Laborstufe.
int get maxLabLevel => labStages.last.level;

LabStage labStageFor(int level) => labStages.firstWhere((stage) => stage.level == level);

const Map<TechId, TechDefinition> techTree = {
  TechId.workbench: TechDefinition(
    id: TechId.workbench,
    branch: TechBranch.industry,
    name: 'Werkbank',
    description: 'Eine stabile Arbeitsfläche für die ersten Bauteile.',
    act: 1,
    researchCost: 2,
    milestone: Milestone(StatId.woodGathered, 5, 'Holz gesammelt'),
    unlocksBuildings: [BuildingType.workbench],
    unlocksRecipes: ['component'],
  ),
  TechId.stonework: TechDefinition(
    id: TechId.stonework,
    branch: TechBranch.colony,
    name: 'Steinbearbeitung',
    description: 'Mauern und Lager aus behauenem Stein.',
    act: 1,
    researchCost: 2,
    milestone: Milestone(StatId.stoneMined, 8, 'Stein abgebaut'),
    unlocksBuildings: [BuildingType.wall, BuildingType.storage],
  ),
  TechId.carpentry: TechDefinition(
    id: TechId.carpentry,
    branch: TechBranch.colony,
    name: 'Zimmerei',
    description: 'Hütten, Zäune und Leitern aus Holz.',
    act: 1,
    researchCost: 2,
    prerequisites: [TechId.workbench],
    milestone: Milestone(StatId.woodGathered, 12, 'Holz gesammelt'),
    unlocksBuildings: [BuildingType.hut, BuildingType.fence, BuildingType.ladder],
  ),
  TechId.farming: TechDefinition(
    id: TechId.farming,
    branch: TechBranch.colony,
    name: 'Feldbau',
    description: 'Wiese zu Acker umgraben und eigene Felder anlegen.',
    act: 1,
    researchCost: 2,
    milestone: Milestone(StatId.foodHarvested, 3, 'Nahrung geerntet'),
    effects: [TechEffect.tillSoil],
  ),
  TechId.hardenedTools: TechDefinition(
    id: TechId.hardenedTools,
    branch: TechBranch.industry,
    name: 'Gehärtete Werkzeuge',
    description: 'Abbauen und Fällen kosten nur noch die halbe Ausdauer.',
    act: 1,
    researchCost: 3,
    prerequisites: [TechId.workbench],
    milestone: Milestone(StatId.tilesMined, 20, 'Felder abgebaut'),
    effects: [TechEffect.halfStaminaMining],
  ),
  TechId.smelting: TechDefinition(
    id: TechId.smelting,
    branch: TechBranch.industry,
    name: 'Schmelzofen',
    description: 'Erz und Holz werden zu Metallbarren.',
    act: 1,
    researchCost: 3,
    prerequisites: [TechId.workbench, TechId.stonework],
    milestone: Milestone(StatId.oreMined, 6, 'Erz abgebaut'),
    unlocksBuildings: [BuildingType.smelter],
    unlocksRecipes: ['ingot'],
  ),
  TechId.energy: TechDefinition(
    id: TechId.energy,
    branch: TechBranch.industry,
    name: 'Energietechnik',
    description: 'Ein Generator verbrennt Holz, Kohle oder Treibstoff und liefert Strom — auch fürs Labor. '
        'Im Kohlenmeiler wird Holz zu Kohle.',
    act: 1,
    researchCost: 4,
    prerequisites: [TechId.smelting],
    milestone: Milestone(StatId.ingotsMade, 4, 'Barren hergestellt'),
    unlocksBuildings: [BuildingType.generator, BuildingType.charcoalKiln, BuildingType.cable],
    unlocksRecipes: ['coal'],
  ),
  TechId.metalwork: TechDefinition(
    id: TechId.metalwork,
    branch: TechBranch.industry,
    name: 'Metallbau',
    description: 'Pumpen und Bauteile in Serie aus Metallbarren.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.smelting],
    milestone: Milestone(StatId.componentsMade, 6, 'Bauteile hergestellt'),
    unlocksBuildings: [BuildingType.pump],
    unlocksRecipes: ['componentBatch'],
  ),
  TechId.caving: TechDefinition(
    id: TechId.caving,
    branch: TechBranch.industry,
    name: 'Höhlenkunde',
    description: 'Unter Tage doppelt so viele Proben und weitere Sicht.',
    act: 2,
    researchCost: 3,
    milestone: Milestone(StatId.cavesEntered, 1, 'Höhle betreten'),
    effects: [TechEffect.caveExpertise],
  ),
  TechId.electronics: TechDefinition(
    id: TechId.electronics,
    branch: TechBranch.industry,
    name: 'Elektronik',
    description: 'Schaltkreise aus Barren und Erz.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.energy],
    milestone: Milestone(StatId.questsCompleted, 3, 'Aufträge erledigt'),
    unlocksRecipes: ['circuit'],
  ),
  TechId.automation: TechDefinition(
    id: TechId.automation,
    branch: TechBranch.industry,
    name: 'Automatisierung',
    description: 'Ein Drohnenhub mit Drohnen, die Stein, Erz und Holz abbauen und ins Lager bringen.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.electronics, TechId.metalwork],
    milestone: Milestone(StatId.circuitsMade, 3, 'Schaltkreise hergestellt'),
    unlocksBuildings: [BuildingType.droneHub],
  ),
  TechId.irrigation: TechDefinition(
    id: TechId.irrigation,
    branch: TechBranch.colony,
    name: 'Agrartechnik',
    description: 'Drohnen pflanzen und ernten, jede Ernte bringt doppelt so viel.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.farming, TechId.automation],
    milestone: Milestone(StatId.foodHarvested, 10, 'Nahrung geerntet'),
    effects: [TechEffect.doubleHarvest, TechEffect.farmDrones],
  ),
  TechId.logistics: TechDefinition(
    id: TechId.logistics,
    branch: TechBranch.industry,
    name: 'Logistik',
    description: 'Transportdrohnen lagern zwischen Lagern um, ein Hub fasst mehr Drohnen.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.automation],
    milestone: Milestone(StatId.droneDeliveries, 20, 'Einheiten angeliefert'),
    effects: [TechEffect.haulDrones, TechEffect.largerHubs],
  ),
  TechId.renewables: TechDefinition(
    id: TechId.renewables,
    branch: TechBranch.colony,
    name: 'Erneuerbare Energie',
    description: 'Solarzellen (nur bei Tag) und Windräder (je nach Wetter) — Strom ohne Brennstoff.',
    act: 2,
    researchCost: 3,
    prerequisites: [TechId.energy],
    milestone: Milestone(StatId.ingotsMade, 8, 'Barren hergestellt'),
    unlocksBuildings: [BuildingType.solarPanel, BuildingType.windTurbine],
  ),
  TechId.batteries: TechDefinition(
    id: TechId.batteries,
    branch: TechBranch.colony,
    name: 'Akkutechnik',
    description: 'Akkus speichern überschüssigen Strom für die Nacht.',
    act: 2,
    researchCost: 3,
    prerequisites: [TechId.renewables, TechId.electronics],
    milestone: Milestone(StatId.circuitsMade, 4, 'Schaltkreise hergestellt'),
    unlocksBuildings: [BuildingType.battery],
  ),
  TechId.hydropower: TechDefinition(
    id: TechId.hydropower,
    branch: TechBranch.colony,
    name: 'Wasserkraft',
    description: 'Ein Wasserkraftwerk am Ufer liefert Tag und Nacht gleichmäßig Strom.',
    act: 2,
    researchCost: 3,
    prerequisites: [TechId.metalwork],
    milestone: Milestone(StatId.componentsMade, 10, 'Bauteile hergestellt'),
    unlocksBuildings: [BuildingType.waterWheel],
  ),
  TechId.mineShaft: TechDefinition(
    id: TechId.mineShaft,
    branch: TechBranch.industry,
    name: 'Fördertechnik',
    description: 'Ein Förderaufzug am Höhleneingang holt Material aus der Tiefe und bringt Strom hinunter.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.metalwork, TechId.caving],
    milestone: Milestone(StatId.oreMined, 15, 'Erz abgebaut'),
    unlocksBuildings: [BuildingType.elevator],
  ),
  TechId.bioRefinery: TechDefinition(
    id: TechId.bioRefinery,
    branch: TechBranch.industry,
    name: 'Bio-Raffinerie',
    description: 'Nahrung und Holz werden zu Treibstoff.',
    act: 3,
    researchCost: 5,
    prerequisites: [TechId.energy, TechId.farming],
    milestone: Milestone(StatId.foodHarvested, 15, 'Nahrung geerntet'),
    unlocksBuildings: [BuildingType.refinery],
    unlocksRecipes: ['fuel', 'fuelFromGas'],
  ),
  TechId.shipyard: TechDefinition(
    id: TechId.shipyard,
    branch: TechBranch.space,
    name: 'Werft',
    description: 'Eigenes Landepad und eine Werft, in der Schiffsteile entstehen.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.electronics, TechId.metalwork],
    milestone: Milestone(StatId.questsCompleted, 5, 'Aufträge erledigt'),
    unlocksBuildings: [BuildingType.landingPad, BuildingType.shipyard],
  ),
  TechId.shipbuilding: TechDefinition(
    id: TechId.shipbuilding,
    branch: TechBranch.space,
    name: 'Schiffbau',
    description: 'Rumpfplatten, Triebwerk und Navigationskern.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.shipyard],
    milestone: Milestone(StatId.circuitsMade, 8, 'Schaltkreise hergestellt'),
    unlocksRecipes: ['hullPlate', 'thruster', 'navCore'],
  ),
  TechId.launchClearance: TechDefinition(
    id: TechId.launchClearance,
    branch: TechBranch.space,
    name: 'Startfreigabe',
    description: 'Das eigene Schiff montieren, betanken und starten.',
    act: 3,
    researchCost: 8,
    prerequisites: [TechId.shipbuilding, TechId.bioRefinery],
    milestone: Milestone(StatId.droneDeliveries, 60, 'Einheiten angeliefert'),
    effects: [TechEffect.shipAssembly],
  ),
  TechId.fieldKitchen: TechDefinition(
    id: TechId.fieldKitchen,
    branch: TechBranch.colony,
    name: 'Hofküche',
    description: 'Mit einer Hütte in der Nähe gibt eine Mahlzeit 10 Ausdauer mehr.',
    act: 1,
    researchCost: 3,
    prerequisites: [TechId.farming, TechId.carpentry],
    milestone: Milestone(StatId.foodHarvested, 8, 'Nahrung geerntet'),
  ),
  TechId.workYard: TechDefinition(
    id: TechId.workYard,
    branch: TechBranch.colony,
    name: 'Werkhöfe',
    description: 'Werkbank, Terminal und Werft erreichen Lager vier Kacheln weiter.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.carpentry, TechId.metalwork],
    milestone: Milestone(StatId.componentsMade, 12, 'Bauteile hergestellt'),
  ),
  TechId.gripper: TechDefinition(
    id: TechId.gripper,
    branch: TechBranch.industry,
    name: 'Automatische Greifer',
    description: 'Blockierte Chargen werden automatisch ins Lager gelegt, sobald wieder Platz ist.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.metalwork, TechId.electronics],
    milestone: Milestone(StatId.componentsMade, 14, 'Bauteile hergestellt'),
  ),
  TechId.conveyor: TechDefinition(
    id: TechId.conveyor,
    branch: TechBranch.industry,
    name: 'Förderbänder',
    description: 'Im Dauerbetrieb kommen Material und fertige Ware über Bänder sechs Kacheln weiter.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.gripper, TechId.workYard],
    milestone: Milestone(StatId.ingotsMade, 16, 'Barren hergestellt'),
  ),
  TechId.greenhouse: TechDefinition(
    id: TechId.greenhouse,
    branch: TechBranch.colony,
    name: 'Gewächshauskultur',
    description: 'Vorgezogene Setzlinge bringen eine zusätzliche Nahrung je Ernte, auch mit Drohnen.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.irrigation, TechId.renewables],
    milestone: Milestone(StatId.foodHarvested, 24, 'Nahrung geerntet'),
  ),
  TechId.dispatcher: TechDefinition(
    id: TechId.dispatcher,
    branch: TechBranch.industry,
    name: 'Drohnenleitstand',
    description: 'Abgestimmte Flugpläne: Drohnen arbeiten und fliegen 20 % schneller.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.conveyor, TechId.logistics],
    milestone: Milestone(StatId.droneDeliveries, 40, 'Einheiten angeliefert'),
  ),
  TechId.harvestBots: TechDefinition(
    id: TechId.harvestBots,
    branch: TechBranch.colony,
    name: 'Ernteschwarm',
    description: 'Feldarbeit im Schwarm bringt eine zusätzliche Nahrung je Drohnenernte.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.greenhouse, TechId.dispatcher],
    milestone: Milestone(StatId.foodHarvested, 36, 'Nahrung geerntet'),
  ),
  TechId.heatRecovery: TechDefinition(
    id: TechId.heatRecovery,
    branch: TechBranch.industry,
    name: 'Wärmerückgewinnung',
    description: 'Ofen, Meiler und Raffinerie laufen im Dauerbetrieb 25 % schneller.',
    act: 3,
    researchCost: 5,
    prerequisites: [TechId.conveyor, TechId.bioRefinery],
    milestone: Milestone(StatId.ingotsMade, 20, 'Barren hergestellt'),
  ),
  TechId.compositeArmor: TechDefinition(
    id: TechId.compositeArmor,
    branch: TechBranch.space,
    name: 'Verbundpanzerung',
    description: 'Verstärkte Außenhaut: +20 Rumpf und nur halber Schildverlust bei Kollisionen.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.shipbuilding, TechId.hardenedTools],
    milestone: Milestone(StatId.ingotsMade, 24, 'Barren hergestellt'),
  ),
  TechId.scanner: TechDefinition(
    id: TechId.scanner,
    branch: TechBranch.space,
    name: 'Weitbereichsscanner',
    description: 'Eingebautes Radar erfasst Kontakte und Fundorte 25 % weiter entfernt.',
    act: 3,
    researchCost: 5,
    prerequisites: [TechId.shipyard],
    milestone: Milestone(StatId.circuitsMade, 10, 'Schaltkreise hergestellt'),
  ),
  TechId.shieldGrid: TechDefinition(
    id: TechId.shieldGrid,
    branch: TechBranch.space,
    name: 'Pufferschilde',
    description: 'Ein eingebauter Schild regeneriert sich 25 % schneller.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.shipbuilding, TechId.batteries],
    milestone: Milestone(StatId.circuitsMade, 12, 'Schaltkreise hergestellt'),
  ),
  TechId.fireControl: TechDefinition(
    id: TechId.fireControl,
    branch: TechBranch.space,
    name: 'Waffensteuerung',
    description: 'Präzise Servos verkürzen die Feuerpause von Laser und Railgun um 15 %.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.scanner, TechId.gripper],
    milestone: Milestone(StatId.circuitsMade, 14, 'Schaltkreise hergestellt'),
  ),
  TechId.spectrum: TechDefinition(
    id: TechId.spectrum,
    branch: TechBranch.space,
    name: 'Spektralscanner',
    description: 'Spektralanalyse erhöht die Detailstufe eines Radars um eins, höchstens auf Stufe 3.',
    act: 3,
    researchCost: 7,
    prerequisites: [TechId.scanner, TechId.caving],
    milestone: Milestone(StatId.oreMined, 30, 'Erz abgebaut'),
  ),
  TechId.cargoGantry: TechDefinition(
    id: TechId.cargoGantry,
    branch: TechBranch.industry,
    name: 'Frachtbrücken',
    description: 'Greifer und Bänder beladen und entladen Transporter am Landepad 50 % schneller.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.dispatcher, TechId.shipyard],
    milestone: Milestone(StatId.droneDeliveries, 80, 'Einheiten angeliefert'),
  ),
  TechId.orbitalFarming: TechDefinition(
    id: TechId.orbitalFarming,
    branch: TechBranch.colony,
    name: 'Orbitale Bodenkartierung',
    description: 'Bodenkarten sparen beim Umgraben und Pflanzen jeweils die Hälfte der Ausdauer.',
    act: 3,
    researchCost: 7,
    prerequisites: [TechId.spectrum, TechId.greenhouse],
    milestone: Milestone(StatId.foodHarvested, 48, 'Nahrung geerntet'),
  ),
  TechId.cooledWeapons: TechDefinition(
    id: TechId.cooledWeapons,
    branch: TechBranch.space,
    name: 'Gekühlte Waffen',
    description: 'Abwärme abführen: Laser und Railgun verursachen 15 % mehr Schaden.',
    act: 3,
    researchCost: 7,
    prerequisites: [TechId.fireControl, TechId.heatRecovery],
    milestone: Milestone(StatId.ingotsMade, 32, 'Barren hergestellt'),
  ),
  TechId.jumpDrive: TechDefinition(
    id: TechId.jumpDrive,
    branch: TechBranch.space,
    name: 'Sprungantrieb',
    description: 'Sprungantriebe Mk I betreiben: ohne Tor durch den Hyperraum in Systeme bis 16 Lj.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.launchClearance],
    milestone: Milestone(StatId.systemsVisited, 3, 'Systeme besucht'),
    unlocksModules: ['jumpdrive_s1'],
  ),
  TechId.jumpCalibration: TechDefinition(
    id: TechId.jumpCalibration,
    branch: TechBranch.space,
    name: 'Sprungkalibrierung',
    description: 'Sprungantriebe Mk II betreiben: 26 Lj Reichweite, kürzere Ladezeit.',
    act: 3,
    researchCost: 8,
    prerequisites: [TechId.jumpDrive, TechId.scanner],
    milestone: Milestone(StatId.hyperJumps, 5, 'Sprünge durch den Hyperraum'),
    unlocksModules: ['jumpdrive_m1'],
  ),
  TechId.hyperDrive: TechDefinition(
    id: TechId.hyperDrive,
    branch: TechBranch.space,
    name: 'Hyperraumantrieb',
    description: 'Hyperraumantriebe betreiben: 34 Lj weit und noch aus dünnem Hyperraum (ab 8 %).',
    act: 3,
    researchCost: 10,
    prerequisites: [TechId.jumpCalibration, TechId.spectrum],
    milestone: Milestone(StatId.hyperJumps, 20, 'Sprünge durch den Hyperraum'),
    unlocksModules: ['hyperdrive_m1'],
  ),
  TechId.satellites: TechDefinition(
    id: TechId.satellites,
    branch: TechBranch.space,
    name: 'Erkundungssatelliten',
    description: 'Satelliten springen selbst in ein System bis 30 Lj und decken es nach und nach auf, Planetenscans inklusive. Bau in der Werft.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.jumpDrive, TechId.scanner],
    milestone: Milestone(StatId.hyperJumps, 1, 'Sprung durch den Hyperraum'),
    unlocksRecipes: ['satellite'],
  ),
  TechId.lifeSupport: TechDefinition(
    id: TechId.lifeSupport,
    branch: TechBranch.frontier,
    name: 'Lebenserhaltung',
    description: 'Heizung für Eiswelten, Luftfilter für Vulkanwelten und Wasseraufbereitung für trockene Kolonien.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.renewables],
    milestone: Milestone(StatId.coloniesFounded, 1, 'Kolonie gegründet'),
    unlocksBuildings: [BuildingType.heater, BuildingType.airFilter, BuildingType.waterPurifier],
  ),
  TechId.hydroponics: TechDefinition(
    id: TechId.hydroponics,
    branch: TechBranch.frontier,
    name: 'Hydroponik',
    description: 'Nährlösung statt Acker: eine Hydroponik liefert mit Strom täglich Nahrung.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.lifeSupport, TechId.greenhouse],
    milestone: Milestone(StatId.settlersArrived, 8, 'Siedler angekommen'),
    unlocksBuildings: [BuildingType.hydroponics],
  ),
  TechId.medicine: TechDefinition(
    id: TechId.medicine,
    branch: TechBranch.frontier,
    name: 'Medizin',
    description: 'Krankenstation gegen Krankheit und Medizin aus Nahrung und Kristall an der Werkbank.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.lifeSupport, TechId.bioRefinery],
    milestone: Milestone(StatId.settlersArrived, 10, 'Siedler angekommen'),
    unlocksBuildings: [BuildingType.infirmary],
    unlocksRecipes: ['medicine'],
  ),
  TechId.fission: TechDefinition(
    id: TechId.fission,
    branch: TechBranch.frontier,
    name: 'Kernkraft',
    description: 'Ein Kernkraftwerk liefert viel Strom aus Kristall — ab Stufe Kolonie, auf Allianz-Land nur mit Genehmigung.',
    act: 3,
    researchCost: 9,
    prerequisites: [TechId.lifeSupport, TechId.batteries],
    milestone: Milestone(StatId.colonyStage, 2, 'Stufe Kolonie erreicht'),
    unlocksBuildings: [BuildingType.reactor],
  ),
  TechId.shaftDrones: TechDefinition(
    id: TechId.shaftDrones,
    branch: TechBranch.frontier,
    name: 'Schachtdrohnen',
    description: 'Steht ein Förderaufzug in Reichweite, arbeiten Drohnen auch in den Ebenen unter seinem Schacht.',
    act: 3,
    researchCost: 7,
    prerequisites: [TechId.dispatcher, TechId.mineShaft],
    milestone: Milestone(StatId.droneDeliveries, 120, 'Einheiten angeliefert'),
    effects: [TechEffect.crossLevelDrones],
  ),
  TechId.orbitalLogistics: TechDefinition(
    id: TechId.orbitalLogistics,
    branch: TechBranch.frontier,
    name: 'Orbitallogistik',
    description: 'Ein Orbitaldepot tauscht Fracht zwischen Schiff und Kolonie, ohne dass das Schiff landen muss.',
    act: 3,
    researchCost: 8,
    prerequisites: [TechId.lifeSupport, TechId.cargoGantry],
    milestone: Milestone(StatId.colonyStage, 2, 'Stufe Kolonie erreicht'),
    unlocksBuildings: [BuildingType.orbitalDepot],
  ),
  TechId.fusion: TechDefinition(
    id: TechId.fusion,
    branch: TechBranch.frontier,
    name: 'Fusionskraft',
    description: 'Ein Fusionskraftwerk liefert aus Gas dreimal so viel Strom wie ein Kernkraftwerk — ab Stufe Stadt.',
    act: 3,
    researchCost: 12,
    prerequisites: [TechId.fission, TechId.orbitalLogistics],
    milestone: Milestone(StatId.colonyStage, 3, 'Stufe Stadt erreicht'),
    unlocksBuildings: [BuildingType.fusionReactor],
  ),
  TechId.ancientMasonry: TechDefinition(
    id: TechId.ancientMasonry,
    branch: TechBranch.ancient,
    name: 'Alte Baukunst',
    description: 'Aus den Ruinen adaptiert: Hütten bieten je einem Siedler mehr Platz.',
    act: 3,
    researchCost: 5,
    prerequisites: [TechId.carpentry],
    milestone: Milestone(StatId.ancientFragments, 1, 'Fragment gefunden'),
    effects: [TechEffect.ancientHousing],
  ),
  TechId.ancientHealing: TechDefinition(
    id: TechId.ancientHealing,
    branch: TechBranch.ancient,
    name: 'Alte Heilkunst',
    description: 'Aus den Ruinen adaptiert: Nur halb so viele Siedler erkranken.',
    act: 3,
    researchCost: 6,
    prerequisites: [TechId.medicine],
    milestone: Milestone(StatId.ancientFragments, 2, 'Fragmente gefunden'),
    effects: [TechEffect.ancientHealing],
  ),
  TechId.ancientMining: TechDefinition(
    id: TechId.ancientMining,
    branch: TechBranch.ancient,
    name: 'Alte Bergbautechnik',
    description: 'Aus den Ruinen adaptiert: Siedler im Bergbau fördern je Tag einen Stein mehr.',
    act: 3,
    researchCost: 7,
    prerequisites: [TechId.mineShaft],
    milestone: Milestone(StatId.ancientFragments, 3, 'Fragmente gefunden'),
    effects: [TechEffect.ancientMining],
  ),
};

TechDefinition techFor(TechId id) => techTree[id]!;

/// Die Tech, die [type] freischaltet, oder `null`, wenn das Gebäude
/// ohne Forschung baubar ist.
TechId? techUnlockingBuilding(BuildingType type) {
  for (final tech in techTree.values) {
    if (tech.unlocksBuildings.contains(type)) return tech.id;
  }
  return null;
}

/// Die Tech, die das Schiffsmodul [moduleId] freischaltet, oder `null`,
/// wenn es ohne Forschung arbeitet.
TechId? techUnlockingModule(String moduleId) {
  for (final tech in techTree.values) {
    if (tech.unlocksModules.contains(moduleId)) return tech.id;
  }
  return null;
}

/// Die Tech, die das Rezept [recipeId] freischaltet, oder `null`.
TechId? techUnlockingRecipe(String recipeId) {
  for (final tech in techTree.values) {
    if (tech.unlocksRecipes.contains(recipeId)) return tech.id;
  }
  return null;
}
