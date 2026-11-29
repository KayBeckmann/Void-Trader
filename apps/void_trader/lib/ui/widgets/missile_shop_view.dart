import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';

/// Raketen kaufen (Station) bzw. bauen (Werft im Dorf).
class MissileShopView extends StatelessWidget {
  final Map<String, int> ammo;

  /// `true`: in der Werft bauen (aus Material, je 5), sonst kaufen.
  final bool workshop;
  final ValueChanged<String> onGet;

  const MissileShopView({super.key, required this.ammo, required this.workshop, required this.onGet});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          workshop ? 'RAKETEN BAUEN (je 5)' : 'RAKETEN (Magazin je Typ: $missileMagazine)',
          style: const TextStyle(color: VtColors.accentCyan, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8),
        ),
        for (final type in missileTypes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${type.name} · ${ammo[type.id] ?? 0}/$missileMagazine', style: const TextStyle(color: VtColors.textPrimary, fontSize: 13)),
                      Text(
                        '${type.description} ${type.damage.round()} Schaden${type.fragments > 0 ? ' je Splitter' : ''}. '
                        '${workshop ? type.buildCost.entries.map((e) => '${e.value} ${VoidTraderGame.resourceLabel(e.key)}').join(', ') : '${type.price} Credits je Stück'}',
                        style: const TextStyle(color: VtColors.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => onGet(type.id),
                  borderRadius: BorderRadius.circular(VtRadii.chip),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0x33E0A030), borderRadius: BorderRadius.circular(VtRadii.chip)),
                    child: Text(workshop ? 'Bauen' : '+5 kaufen', style: const TextStyle(color: VtColors.textPrimary, fontSize: 12)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
