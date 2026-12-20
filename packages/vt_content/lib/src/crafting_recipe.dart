import 'package:vt_core/vt_core.dart';

import 'building.dart';

/// Ein Umwandlungs-Rezept für die Produktionskette (Roadmap Phase 4:
/// "Holz/Stein/Erz/Wasser → Lager → Werkbank/Schmelzer → Bauteile").
///
/// Seit dem Konzept-Neustart (28.11.2026) gehört jedes Rezept zu einer
/// Station ([station]) und wird über den Tech-Tree freigeschaltet (siehe
/// `TechDefinition.unlocksRecipes`). Rezepte mit [durationSeconds] > 0
/// laufen in ihrer Station über Zeit (Schmelzofen, Raffinerie); die übrigen
/// sind sofort fertig.
class CraftingRecipe {
  final String id;
  final String name;
  final Map<Resource, int> input;
  final Resource output;
  final int outputAmount;
  final BuildingType station;
  final double durationSeconds;

  const CraftingRecipe({
    this.id = 'component',
    required this.name,
    required this.input,
    required this.output,
    this.outputAmount = 1,
    this.station = BuildingType.workbench,
    this.durationSeconds = 0,
  });
}

/// Erstes Rezept der Produktionskette V1: Stein + Erz + Holz (Werkzeuggriff/
/// -stiel, Kays Feedback 2026-09-27: "Holz kann man ... für ... Werkzeuge
/// ... verwenden") an der Werkbank zu einem Bauteil verarbeiten.
const CraftingRecipe basicComponentRecipe = CraftingRecipe(
  id: 'component',
  name: 'Bauteil',
  input: {Resource.stone: 2, Resource.ore: 1, Resource.wood: 1},
  output: Resource.component,
);

/// Alle Rezepte, nach Station sortiert.
const List<CraftingRecipe> craftingRecipes = [
  basicComponentRecipe,
  CraftingRecipe(
    id: 'componentBatch',
    name: 'Bauteile (Serie)',
    input: {Resource.ingot: 1, Resource.stone: 1},
    output: Resource.component,
    outputAmount: 2,
  ),
  CraftingRecipe(
    id: 'circuit',
    name: 'Schaltkreis',
    input: {Resource.ingot: 1, Resource.ore: 1},
    output: Resource.circuit,
    outputAmount: 2,
  ),
  CraftingRecipe(
    id: 'ingot',
    name: 'Metallbarren',
    input: {Resource.ore: 1, Resource.wood: 1},
    output: Resource.ingot,
    outputAmount: 2,
    station: BuildingType.smelter,
    durationSeconds: 10,
  ),
  CraftingRecipe(
    id: 'coal',
    name: 'Holzkohle',
    input: {Resource.wood: 2},
    output: Resource.coal,
    station: BuildingType.charcoalKiln,
    durationSeconds: 8,
  ),
  CraftingRecipe(
    id: 'fuel',
    name: 'Treibstoff',
    input: {Resource.food: 2, Resource.wood: 1},
    output: Resource.fuel,
    outputAmount: 3,
    station: BuildingType.refinery,
    durationSeconds: 12,
  ),
  CraftingRecipe(
    id: 'fuelFromGas',
    name: 'Treibstoff aus Gas',
    input: {Resource.gas: 2},
    output: Resource.fuel,
    outputAmount: 4,
    station: BuildingType.refinery,
    durationSeconds: 8,
  ),
  CraftingRecipe(
    id: 'hullPlate',
    name: 'Rumpfplatte',
    input: {Resource.ingot: 3, Resource.component: 2},
    output: Resource.hullPlate,
    station: BuildingType.shipyard,
  ),
  CraftingRecipe(
    id: 'thruster',
    name: 'Triebwerk',
    input: {Resource.ingot: 2, Resource.circuit: 2, Resource.fuel: 3},
    output: Resource.thruster,
    station: BuildingType.shipyard,
  ),
  CraftingRecipe(
    id: 'navCore',
    name: 'Navigationskern',
    input: {Resource.circuit: 3, Resource.sample: 2},
    output: Resource.navCore,
    station: BuildingType.shipyard,
  ),
  // Kolonie Etappe 5: Medizin an der Werkbank (Tech „Medizin“).
  CraftingRecipe(
    id: 'medicine',
    name: 'Medizin',
    input: {Resource.food: 2, Resource.crystal: 1},
    output: Resource.medicine,
    outputAmount: 2,
  ),
  // Kolonie Etappe 4: weitere Kolonien aus eigener Produktion (Vorschlag).
  CraftingRecipe(
    id: 'colonyKit',
    name: 'Kolonie-Kit',
    input: {Resource.hullPlate: 2, Resource.ingot: 10, Resource.component: 8, Resource.circuit: 4, Resource.stone: 20, Resource.wood: 10},
    output: Resource.colonyKit,
    station: BuildingType.shipyard,
  ),
  // Erkundungssatelliten (20.12.2026, Tech „Erkundungssatelliten“).
  CraftingRecipe(
    id: 'satellite',
    name: 'Erkundungssatellit',
    input: {Resource.circuit: 2, Resource.component: 3, Resource.crystal: 1, Resource.fuel: 4},
    output: Resource.satellite,
    station: BuildingType.shipyard,
  ),
];

/// Rezept nach [id]; wirft bei unbekannter id.
CraftingRecipe recipeById(String id) => craftingRecipes.firstWhere(
  (recipe) => recipe.id == id,
  orElse: () => throw StateError('Unbekanntes Rezept $id'),
);

/// Rezepte, die an [station] hergestellt werden.
List<CraftingRecipe> recipesFor(BuildingType station) => [
  for (final recipe in craftingRecipes)
    if (recipe.station == station) recipe,
];

/// Was für das eigene Schiff gebraucht wird (Akt 3, Tech „Startfreigabe“):
/// in der Werft montiert, Treibstoff kommt in den Tank.
const Map<Resource, int> shipAssemblyCost = {
  Resource.hullPlate: 2,
  Resource.thruster: 1,
  Resource.navCore: 1,
  Resource.fuel: 10,
};
