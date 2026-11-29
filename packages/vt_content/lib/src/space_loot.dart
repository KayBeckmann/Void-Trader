import 'package:vt_core/vt_core.dart';

/// Was ein Wrack oder eine Anomalie hergibt (Weltraum-Roadmap 29.11.2026,
/// Etappe 3: „Beute/Fundstücke“ als Modulquelle). Fest je Fundort statt
/// ausgewürfelt — so lohnt sich jeder Ort und lässt sich gezielt anfliegen.
class SiteLoot {
  final Map<Resource, int> resources;

  /// Modul, das man findet (ID aus `shipModules`), oder `null`.
  final String? moduleId;

  const SiteLoot({this.resources = const {}, this.moduleId});
}

/// Beute je Fundort-ID (siehe `starterSystem.sites` in vt_system).
const Map<String, SiteLoot> siteLoot = {
  'wreck-belt': SiteLoot(resources: {Resource.ingot: 4, Resource.component: 3}, moduleId: 'radar_s3'),
  'wreck-ignis': SiteLoot(resources: {Resource.circuit: 3, Resource.crystal: 1}, moduleId: 'core_s2'),
  'wreck-sandor': SiteLoot(resources: {Resource.component: 4, Resource.food: 6}, moduleId: 'cargo_m2'),
  'wreck-titanor': SiteLoot(resources: {Resource.fuel: 20, Resource.gas: 8}, moduleId: 'gas_m1'),
  'wreck-glacis': SiteLoot(resources: {Resource.ingot: 6, Resource.crystal: 2}, moduleId: 'engine_m2'),
  'anomaly-corona': SiteLoot(resources: {Resource.sample: 3, Resource.crystal: 2}),
  'anomaly-belt': SiteLoot(resources: {Resource.sample: 3, Resource.crystal: 3}, moduleId: 'core_m2'),
  'anomaly-edge': SiteLoot(resources: {Resource.sample: 5, Resource.crystal: 4}, moduleId: 'railgun_m1'),
};
