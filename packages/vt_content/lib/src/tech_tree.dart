import 'building.dart';

/// Technologien der Planetenoberfläche (Konzept-Neustart 28.11.2026,
/// Vault: Konzept_Neustart_Kolonie_2026-11-28). Reihenfolge = Anzeige im
/// Tech-Tree.
enum TechId {
  workbench,
  stonework,
  carpentry,
  farming,
  hardenedTools,
  smelting,
  metalwork,
  caving,
  energy,
  electronics,
  automation,
  irrigation,
  bioRefinery,
  landingPlatform,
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
}

/// Dauerhafte Spielwirkungen, die keine eigenen Gebäude/Rezepte sind.
enum TechEffect {
  /// Grasflächen lassen sich zu Acker umgraben.
  tillSoil,

  /// Abbauen und Fällen kosten nur noch die halbe Ausdauer.
  halfStaminaMining,

  /// Unter Tage fallen doppelt so viele Proben an, die Sicht ist weiter.
  caveExpertise,

  /// Pflanzen wachsen doppelt so schnell.
  fastCrops,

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

  /// Akt 1 „Ankommen“, 2 „Aufbauen“, 3 „Abheben“.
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
}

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
    description: 'Mauern und Lagerkisten aus behauenem Stein.',
    act: 1,
    researchCost: 3,
    milestone: Milestone(StatId.stoneMined, 10, 'Stein abgebaut'),
    unlocksBuildings: [BuildingType.wall, BuildingType.storage],
  ),
  TechId.carpentry: TechDefinition(
    id: TechId.carpentry,
    name: 'Zimmerei',
    description: 'Hütten, Zäune und Leitern aus Holz.',
    act: 1,
    researchCost: 3,
    prerequisites: [TechId.workbench],
    milestone: Milestone(StatId.woodGathered, 15, 'Holz gesammelt'),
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
    researchCost: 4,
    prerequisites: [TechId.workbench],
    milestone: Milestone(StatId.tilesMined, 25, 'Felder abgebaut'),
    effects: [TechEffect.halfStaminaMining],
  ),
  TechId.smelting: TechDefinition(
    id: TechId.smelting,
    name: 'Schmelzofen',
    description: 'Erz und Holz werden zu Metallbarren.',
    act: 2,
    researchCost: 6,
    prerequisites: [TechId.workbench, TechId.stonework],
    milestone: Milestone(StatId.oreMined, 8, 'Erz abgebaut'),
    unlocksBuildings: [BuildingType.smelter],
    unlocksRecipes: ['ingot'],
  ),
  TechId.metalwork: TechDefinition(
    id: TechId.metalwork,
    name: 'Metallbau',
    description: 'Pumpen und Bauteile in Serie aus Metallbarren.',
    act: 2,
    researchCost: 6,
    prerequisites: [TechId.smelting],
    milestone: Milestone(StatId.ingotsMade, 5, 'Barren hergestellt'),
    unlocksBuildings: [BuildingType.pump],
    unlocksRecipes: ['componentBatch'],
  ),
  TechId.caving: TechDefinition(
    id: TechId.caving,
    name: 'Höhlenkunde',
    description: 'Unter Tage doppelt so viele Proben und weitere Sicht.',
    act: 2,
    researchCost: 4,
    milestone: Milestone(StatId.cavesEntered, 1, 'Höhle betreten'),
    effects: [TechEffect.caveExpertise],
  ),
  TechId.energy: TechDefinition(
    id: TechId.energy,
    name: 'Energietechnik',
    description: 'Ein Generator versorgt Werkstätten in der Nähe.',
    act: 2,
    researchCost: 8,
    prerequisites: [TechId.metalwork],
    milestone: Milestone(StatId.componentsMade, 10, 'Bauteile hergestellt'),
    unlocksBuildings: [BuildingType.generator],
  ),
  TechId.electronics: TechDefinition(
    id: TechId.electronics,
    name: 'Elektronik',
    description: 'Schaltkreise aus Barren und Erz.',
    act: 2,
    researchCost: 10,
    prerequisites: [TechId.energy],
    milestone: Milestone(StatId.questsCompleted, 2, 'Aufträge erledigt'),
    unlocksRecipes: ['circuit'],
  ),
  TechId.automation: TechDefinition(
    id: TechId.automation,
    name: 'Automatisierung',
    description: 'Minendrohnen bauen selbstständig ab.',
    act: 2,
    researchCost: 10,
    prerequisites: [TechId.electronics],
    milestone: Milestone(StatId.oreMined, 20, 'Erz abgebaut'),
    unlocksBuildings: [BuildingType.miningDrone],
  ),
  TechId.irrigation: TechDefinition(
    id: TechId.irrigation,
    name: 'Bewässerung',
    description: 'Pflanzen wachsen doppelt so schnell.',
    act: 2,
    researchCost: 5,
    prerequisites: [TechId.farming, TechId.metalwork],
    milestone: Milestone(StatId.foodHarvested, 10, 'Nahrung geerntet'),
    effects: [TechEffect.fastCrops],
  ),
  TechId.bioRefinery: TechDefinition(
    id: TechId.bioRefinery,
    name: 'Bio-Raffinerie',
    description: 'Nahrung und Holz werden zu Treibstoff.',
    act: 3,
    researchCost: 10,
    prerequisites: [TechId.energy, TechId.farming],
    milestone: Milestone(StatId.foodHarvested, 15, 'Nahrung geerntet'),
    unlocksBuildings: [BuildingType.refinery],
    unlocksRecipes: ['fuel'],
  ),
  TechId.landingPlatform: TechDefinition(
    id: TechId.landingPlatform,
    name: 'Landeplattform',
    description: 'Ein eigenes Landepad für Fracht und das künftige Schiff.',
    act: 3,
    researchCost: 8,
    prerequisites: [TechId.metalwork],
    milestone: Milestone(StatId.questsCompleted, 3, 'Aufträge erledigt'),
    unlocksBuildings: [BuildingType.landingPad],
  ),
  TechId.shipyard: TechDefinition(
    id: TechId.shipyard,
    name: 'Werft',
    description: 'Eine Werft, in der Schiffsteile entstehen.',
    act: 3,
    researchCost: 15,
    prerequisites: [TechId.landingPlatform, TechId.electronics],
    milestone: Milestone(StatId.questsCompleted, 5, 'Aufträge erledigt'),
    unlocksBuildings: [BuildingType.shipyard],
  ),
  TechId.shipbuilding: TechDefinition(
    id: TechId.shipbuilding,
    name: 'Schiffbau',
    description: 'Rumpfplatten, Triebwerke und Navigationskern.',
    act: 3,
    researchCost: 15,
    prerequisites: [TechId.shipyard],
    milestone: Milestone(StatId.circuitsMade, 5, 'Schaltkreise hergestellt'),
    unlocksRecipes: ['hullPlate', 'thruster', 'navCore'],
  ),
  TechId.launchClearance: TechDefinition(
    id: TechId.launchClearance,
    name: 'Startfreigabe',
    description: 'Das eigene Schiff montieren, betanken und starten.',
    act: 3,
    researchCost: 20,
    prerequisites: [TechId.shipbuilding, TechId.bioRefinery],
    milestone: Milestone(StatId.daysPassed, 7, 'Tage überlebt'),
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
