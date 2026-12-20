import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart' show backpackCapacity;
import 'package:vt_core/vt_core.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';

/// Inventar-Übersicht als kompakte Chip-Reihe statt Textliste (Roadmap
/// HUD-12: "ResourceBar V2") — jede Ressource ein eigenes Badge mit Icon,
/// Wert und Kürzel. Credits gehören bewusst nicht hierher — die zeigt
/// [TopStatusBar] prominent an (Roadmap HUD-11), diese Leiste bleibt auf
/// Rohstoffe/Bauteile fokussiert (siehe Roadmap-Gruppierung).
class ResourceBar extends StatelessWidget {
  final Map<Resource, int> inventory;

  /// Belegte Rucksackplätze; der erste Chip zeigt „belegt/Kapazität“.
  final int? backpackUsed;

  const ResourceBar({super.key, required this.inventory, this.backpackUsed});

  /// Immer sichtbar, auch bei 0.
  static const _baseResources = [
    Resource.stone,
    Resource.ore,
    Resource.wood,
    Resource.component,
  ];

  /// Nur sichtbar, sobald man welche hat (Konzept-Neustart 28.11.2026).
  static const _optionalResources = [
    Resource.food,
    Resource.coal,
    Resource.sample,
    Resource.ingot,
    Resource.circuit,
    Resource.fuel,
    Resource.hullPlate,
    Resource.thruster,
    Resource.navCore,
    Resource.crystal,
    Resource.gas,
  ];

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Wrap(
        spacing: VtSpacing.sm,
        runSpacing: VtSpacing.sm,
        children: [
          if (backpackUsed != null) _BackpackChip(used: backpackUsed!),
          for (final resource in _baseResources)
            _ResourceChip(resource: resource, amount: inventory[resource] ?? 0),
          for (final resource in _optionalResources)
            if ((inventory[resource] ?? 0) > 0)
              _ResourceChip(resource: resource, amount: inventory[resource]!),
        ],
      ),
    );
  }
}

/// Rucksack-Füllstand (Feedback 28.11.2026: begrenzter Rucksack, der Rest
/// gehört ins Lager). Wird rot, wenn er voll ist.
class _BackpackChip extends StatelessWidget {
  final int used;

  const _BackpackChip({required this.used});

  @override
  Widget build(BuildContext context) {
    final full = used >= backpackCapacity;
    return Container(
      key: const Key('backpack-chip'),
      padding: const EdgeInsets.symmetric(horizontal: VtSpacing.md, vertical: VtSpacing.xs),
      decoration: BoxDecoration(
        color: VtColors.panelBackground,
        borderRadius: BorderRadius.circular(VtRadii.chip),
        border: Border.all(color: full ? VtColors.accentRed : VtColors.panelBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.backpack_outlined, color: full ? VtColors.accentRed : VtColors.textSecondary, size: 15),
          const SizedBox(width: VtSpacing.xs),
          Text(
            '$used/$backpackCapacity',
            style: TextStyle(
              color: full ? VtColors.accentRed : VtColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResourceChip extends StatelessWidget {
  final Resource resource;
  final int amount;

  const _ResourceChip({required this.resource, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VtSpacing.md,
        vertical: VtSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: VtColors.panelBackground,
        borderRadius: BorderRadius.circular(VtRadii.chip),
        border: Border.all(color: VtColors.panelBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(resourceIcon(resource), color: resourceColor(resource), size: 15),
          const SizedBox(width: VtSpacing.xs),
          Text(
            '$amount',
            style: const TextStyle(
              color: VtColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: VtSpacing.xs),
          Text(
            VoidTraderGame.resourceLabel(resource),
            style: const TextStyle(color: VtColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Symbol einer Ressource (Ressourcenleiste, Stationsmarkt).
IconData resourceIcon(Resource resource) {
  switch (resource) {
    case Resource.stone:
      return Icons.terrain;
    case Resource.ore:
      return Icons.diamond_outlined;
    case Resource.wood:
      return Icons.park_outlined;
    case Resource.component:
      return Icons.settings_outlined;
    case Resource.credits:
      return Icons.paid_outlined;
    case Resource.fuel:
      return Icons.local_gas_station_outlined;
    case Resource.food:
      return Icons.restaurant_outlined;
    case Resource.sample:
      return Icons.science_outlined;
    case Resource.ingot:
      return Icons.view_agenda_outlined;
    case Resource.circuit:
      return Icons.memory_outlined;
    case Resource.hullPlate:
      return Icons.shield_outlined;
    case Resource.thruster:
      return Icons.rocket_launch_outlined;
    case Resource.navCore:
      return Icons.explore_outlined;
    case Resource.coal:
      return Icons.local_fire_department_outlined;
    case Resource.crystal:
      return Icons.auto_awesome_outlined;
    case Resource.gas:
      return Icons.cloud_outlined;
    case Resource.colonyKit:
      return Icons.holiday_village_outlined;
    case Resource.medicine:
      return Icons.medical_services_outlined;
    case Resource.luxury:
      return Icons.diamond_outlined;
    case Resource.satellite:
      return Icons.satellite_alt_outlined;
  }
}

/// Farbe einer Ressource (Ressourcenleiste, Stationsmarkt).
Color resourceColor(Resource resource) {
  switch (resource) {
    case Resource.stone:
      return VtColors.textSecondary;
    case Resource.ore:
      return VtColors.accentAmber;
    case Resource.wood:
      return VtColors.accentGreen;
    case Resource.component:
      return VtColors.accentCyan;
    case Resource.credits:
      return VtColors.accentGreen;
    case Resource.fuel:
      return VtColors.accentRed;
    case Resource.food:
      return VtColors.accentAmber;
    case Resource.sample:
      return VtColors.accentCyan;
    case Resource.ingot:
      return VtColors.textPrimary;
    case Resource.circuit:
      return VtColors.accentGreen;
    case Resource.hullPlate:
    case Resource.thruster:
    case Resource.navCore:
      return VtColors.accentAmber;
    case Resource.coal:
      return VtColors.textSecondary;
    case Resource.crystal:
      return VtColors.accentCyan;
    case Resource.gas:
      return VtColors.accentAmber;
    case Resource.colonyKit:
      return VtColors.accentGreen;
    case Resource.medicine:
      return VtColors.accentRed;
    case Resource.luxury:
      return VtColors.accentAmber;
    case Resource.satellite:
      return VtColors.accentCyan;
  }
}
