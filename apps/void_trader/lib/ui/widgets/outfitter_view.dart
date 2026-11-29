import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';

/// Ausrüster (Weltraum-Roadmap 29.11.2026, Etappe 3): Slots des Rumpfs,
/// Modullager und Angebot — an Stationen zum Kaufen, in der Werft im Dorf
/// zum Bauen.
class OutfitterView extends StatelessWidget {
  final OutfitterState state;
  final ValueChanged<int> onUnequip;
  final ValueChanged<int> onEquip;
  final ValueChanged<int> onSellStored;
  final ValueChanged<String> onOffer;
  final ValueChanged<String> onBuyHull;

  const OutfitterView({
    super.key,
    required this.state,
    required this.onUnequip,
    required this.onEquip,
    required this.onSellStored,
    required this.onOffer,
    required this.onBuyHull,
  });

  @override
  Widget build(BuildContext context) {
    final stats = state.stats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Rumpf ${state.hullName}', style: const TextStyle(color: VtColors.textPrimary, fontSize: 14, fontWeight: FontWeight.bold)),
        Text(state.hullDescription, style: const TextStyle(color: VtColors.textMuted, fontSize: 11)),
        const SizedBox(height: 4),
        _PowerBar(supply: stats.powerSupply, draw: stats.powerDraw),
        const SizedBox(height: 2),
        Text(
          '${stats.maxSpeed.round()} m/s · Fracht ${stats.cargoCapacity} · Radar ${(stats.radarRange / 1000).toStringAsFixed(1).replaceAll('.', ',')} km '
          '(${radarDetailLabel(stats.radarDetail)}) · Rumpf ${stats.hullPoints.round()}'
          '${stats.shieldCapacity > 0 ? ' · Schild ${stats.shieldCapacity.round()}' : ''}',
          style: const TextStyle(color: VtColors.textSecondary, fontSize: 11),
        ),
        const _Section('Slots'),
        for (final slot in state.slots)
          _Row(
            leading: '${slotTypeLabel(slot.type)} ${sizeLabel(slot.size)}',
            title: slot.module?.label ?? 'leer',
            subtitle: slot.module?.summary,
            muted: slot.module == null,
            actions: [
              if (slot.module != null) _SmallButton(label: 'Ausbauen', enabled: slot.removeBlocker == null, tooltip: slot.removeBlocker, onTap: () => onUnequip(slot.index)),
            ],
          ),
        const _Section('Modullager'),
        if (state.storage.isEmpty) const Text('leer', style: TextStyle(color: VtColors.textMuted, fontSize: 12)),
        for (final stored in state.storage)
          _Row(
            leading: slotTypeLabel(stored.module.slot),
            title: stored.module.label,
            subtitle: stored.installBlocker ?? stored.module.summary,
            warn: stored.installBlocker != null,
            actions: [
              _SmallButton(label: 'Einbauen', enabled: stored.installBlocker == null, onTap: () => onEquip(stored.index)),
              if (stored.sellable) _SmallButton(label: '${stored.module.resalePrice} Cr', tooltip: 'Verkaufen', onTap: () => onSellStored(stored.index)),
            ],
          ),
        _Section(state.workshop ? 'In der Werft bauen' : 'Angebot'),
        if (state.modules.isEmpty) const Text('nichts im Angebot', style: TextStyle(color: VtColors.textMuted, fontSize: 12)),
        for (final offer in state.modules)
          _Row(
            leading: offer.cost,
            leadingWidth: 130,
            title: offer.label,
            subtitle: offer.summary,
            actions: [_SmallButton(label: state.workshop ? 'Bauen' : 'Kaufen', enabled: offer.affordable, onTap: () => onOffer(offer.id))],
          ),
        if (state.hullsForSale.isNotEmpty) ...[
          const _Section('Rümpfe'),
          for (final offer in state.hullsForSale)
            _Row(
              leading: offer.cost,
              leadingWidth: 130,
              title: offer.label,
              subtitle: offer.summary,
              actions: [_SmallButton(label: 'Kaufen', enabled: offer.affordable, onTap: () => onBuyHull(offer.id))],
            ),
        ],
      ],
    );
  }
}

class _PowerBar extends StatelessWidget {
  final int supply;
  final int draw;

  const _PowerBar({required this.supply, required this.draw});

  @override
  Widget build(BuildContext context) {
    final fraction = supply == 0 ? 1.0 : (draw / supply).clamp(0.0, 1.0);
    final color = draw > supply ? VtColors.accentRed : (fraction > 0.85 ? VtColors.accentAmber : VtColors.accentGreen);
    return Row(
      children: [
        const Icon(Icons.bolt, size: 14, color: VtColors.accentAmber),
        const SizedBox(width: 4),
        Text('Energie $draw/$supply', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: fraction, minHeight: 6, color: color, backgroundColor: const Color(0x33FFFFFF)),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title;

  const _Section(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 2),
      child: Text(title.toUpperCase(), style: const TextStyle(color: VtColors.accentCyan, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
    );
  }
}

class _Row extends StatelessWidget {
  final String leading;
  final double leadingWidth;
  final String title;
  final String? subtitle;
  final bool muted;
  final bool warn;
  final List<Widget> actions;

  const _Row({
    required this.leading,
    this.leadingWidth = 92,
    required this.title,
    this.subtitle,
    this.muted = false,
    this.warn = false,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(width: leadingWidth, child: Text(leading, style: const TextStyle(color: VtColors.textMuted, fontSize: 11))),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: muted ? VtColors.textMuted : VtColors.textPrimary, fontSize: 13)),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(color: warn ? VtColors.accentRed : VtColors.textMuted, fontSize: 11)),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final String? tooltip;

  const _SmallButton({required this.label, required this.onTap, this.enabled = true, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final button = Padding(
      padding: const EdgeInsets.only(left: 4),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(VtRadii.chip),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: enabled ? const Color(0x33E0A030) : const Color(0x11FFFFFF),
            borderRadius: BorderRadius.circular(VtRadii.chip),
          ),
          child: Text(label, style: TextStyle(color: enabled ? VtColors.textPrimary : VtColors.textMuted, fontSize: 12)),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
