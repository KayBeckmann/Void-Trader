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
  final List<TechEffect> effects;

  const TechDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.act,
    required this.researchCost,
    this.prerequisites = const [],
    required this.milestone,
    this.unlocksBuildings = const [],
    this.unlocksRecipes = const [],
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
    name: 'Steinbearbeitung',
    description: 'Mauern und Lager aus behauenem Stein.',
    act: 1,
    researchCost: 2,
    milestone: Milestone(StatId.stoneMined, 8, 'Stein abgebaut'),
    unlocksBuildings: [BuildingType.wall, BuildingType.storage],
  ),
  TechId.carpentry: TechDefinition(
    id: TechId.carpentry,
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
    name: 'Feldbau',
    description: 'Wiese zu Acker umgraben und eigene Felder anlegen.',
    act: 1,
    researchCost: 2,
    milestone: Milestone(StatId.foodHarvested, 3, 'Nahrung geerntet'),
    effects: [TechEffect.tillSoil],
  ),
  TechId.hardenedTools: TechDefinition(
    id: TechId.hardenedTools,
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
    name: 'Höhlenkunde',
    description: 'Unter Tage doppelt so viele Proben und weitere Sicht.',
    act: 2,
    researchCost: 3,
    milestone: Milestone(StatId.cavesEntered, 1, 'Höhle betreten'),
    effects: [TechEffect.caveExpertise],
  ),
  TechId.electronics: TechDefinition(
    id: TechId.electronics,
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
    name: 'Logistik',
    description: 'Transportdrohnen lagern zwischen Lagern um, ein Hub fasst mehr Drohnen.',
    act: 2,
    researchCost: 4,
    prerequisites: [TechId.automation],
    milestone: Milestone(StatId.droneDeliveries, 20, 'Lieferungen durch Drohnen'),
    effects: [TechEffect.haulDrones, TechEffect.largerHubs],
  ),
  TechId.renewables: TechDefinition(
    id: TechId.renewables,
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
    name: 'Startfreigabe',
    description: 'Das eigene Schiff montieren, betanken und starten.',
    act: 3,
    researchCost: 8,
    prerequisites: [TechId.shipbuilding, TechId.bioRefinery],
    milestone: Milestone(StatId.droneDeliveries, 60, 'Lieferungen durch Drohnen'),
    effects: [TechEffect.shipAssembly],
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

/// Die Tech, die das Rezept [recipeId] freischaltet, oder `null`.
TechId? techUnlockingRecipe(String recipeId) {
  for (final tech in techTree.values) {
    if (tech.unlocksRecipes.contains(recipeId)) return tech.id;
  }
  return null;
}
