import 'package:flutter/material.dart';
import 'package:vt_core/vt_core.dart';

import '../../game/void_trader_game.dart';
import '../design_tokens.dart';
import 'hud_panel.dart';
import 'resource_bar.dart';

/// Menü einer angedockten Station (Weltraum-Roadmap 29.11.2026, Etappe 2):
/// Reiter „Markt“ (je Ware kaufen/verkaufen) und „Dienste“ (Tanken, alles
/// verkaufen, abdocken). Weitere Reiter (Ausrüster) hängt [extraTabs] an.
class StationMenuPanel extends StatefulWidget {
  final StationMenuState menu;
  final void Function(Resource resource, int amount) onBuy;
  final void Function(Resource resource, int amount) onSell;
  final VoidCallback onSellAll;
  final VoidCallback onRefuel;
  final VoidCallback onUndock;

  /// Zusätzliche Reiter (Titel → Inhalt).
  final Map<String, Widget> extraTabs;

  const StationMenuPanel({
    super.key,
    required this.menu,
    required this.onBuy,
    required this.onSell,
    required this.onSellAll,
    required this.onRefuel,
    required this.onUndock,
    this.extraTabs = const {},
  });

  @override
  State<StationMenuPanel> createState() => _StationMenuPanelState();
}

class _StationMenuPanelState extends State<StationMenuPanel> {
  String _tab = 'Markt';

  @override
  Widget build(BuildContext context) {
    final menu = widget.menu;
    final tabs = ['Markt', 'Dienste', ...widget.extraTabs.keys];
    if (!tabs.contains(_tab)) _tab = tabs.first;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: HudPanel(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.hub_outlined, color: VtColors.accentCyan, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(menu.title, style: const TextStyle(color: VtColors.textPrimary, fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    onPressed: widget.onUndock,
                    tooltip: 'Abdocken',
                    icon: const Icon(Icons.logout, color: VtColors.textSecondary, size: 18),
                  ),
                ],
              ),
              Text(menu.description, style: const TextStyle(color: VtColors.textMuted, fontSize: 12)),
              const SizedBox(height: 4),
              Text(
                '${menu.credits} Credits · Fracht ${menu.cargoUsed}/${menu.cargoCapacity} · Treibstoff ${menu.fuel}/${menu.fuelCapacity}',
                style: const TextStyle(color: VtColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final tab in tabs)
                    ChoiceChip(
                      label: Text(tab),
                      selected: tab == _tab,
                      onSelected: (_) => setState(() => _tab = tab),
                      labelStyle: TextStyle(color: tab == _tab ? Colors.black : VtColors.textPrimary, fontSize: 12),
                      selectedColor: VtColors.accentAmber,
                      backgroundColor: const Color(0x33FFFFFF),
                      showCheckmark: false,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (_tab == 'Markt') _market(menu),
              if (_tab == 'Dienste') _services(menu),
              ?widget.extraTabs[_tab],
            ],
          ),
        ),
      ),
    );
  }

  Widget _market(StationMenuState menu) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 2),
          child: Row(
            children: [
              Expanded(child: Text('Ware', style: _headerStyle)),
              SizedBox(width: 56, child: Text('an Bord', style: _headerStyle)),
              SizedBox(width: 118, child: Text('Kaufen', style: _headerStyle)),
              SizedBox(width: 118, child: Text('Verkaufen', style: _headerStyle)),
            ],
          ),
        ),
        for (final row in menu.goods)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Icon(resourceIcon(row.resource), size: 15, color: resourceColor(row.resource)),
                const SizedBox(width: 4),
                Expanded(child: Text(VoidTraderGame.resourceLabel(row.resource), style: const TextStyle(color: VtColors.textPrimary, fontSize: 13))),
                SizedBox(width: 56, child: Text('${row.inCargo}', style: const TextStyle(color: VtColors.textSecondary, fontSize: 13))),
                SizedBox(
                  width: 118,
                  child: row.buyPrice == null
                      ? const Text('—', style: TextStyle(color: VtColors.textMuted))
                      : _PriceCell(
                          children: [
                            Text('${row.buyPrice}', style: const TextStyle(color: VtColors.accentAmber, fontSize: 12)),
                            const SizedBox(width: 4),
                            _TradeButton(label: '+1', onTap: () => widget.onBuy(row.resource, 1)),
                            _TradeButton(label: '+5', onTap: () => widget.onBuy(row.resource, 5)),
                          ],
                        ),
                ),
                SizedBox(
                  width: 118,
                  child: row.sellPrice == null
                      ? const Text('—', style: TextStyle(color: VtColors.textMuted))
                      : _PriceCell(
                          children: [
                            Text('${row.sellPrice}', style: const TextStyle(color: VtColors.accentGreen, fontSize: 12)),
                            const SizedBox(width: 4),
                            _TradeButton(label: '−1', enabled: row.inCargo > 0, onTap: () => widget.onSell(row.resource, 1)),
                            _TradeButton(label: 'Alle', enabled: row.inCargo > 0, onTap: () => widget.onSell(row.resource, row.inCargo)),
                          ],
                        ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _services(StationMenuState menu) {
    final full = menu.fuel >= menu.fuelCapacity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ServiceButton(
          icon: Icons.local_gas_station_outlined,
          label: full ? 'Tank ist voll' : 'Volltanken (${menu.fuelPrice} Credits je Einheit)',
          onTap: full ? null : widget.onRefuel,
        ),
        _ServiceButton(icon: Icons.sell_outlined, label: 'Alles verkaufen, was hier angekauft wird', onTap: widget.onSellAll),
        _ServiceButton(icon: Icons.logout, label: 'Abdocken', onTap: widget.onUndock),
      ],
    );
  }

  static const _headerStyle = TextStyle(color: VtColors.textMuted, fontSize: 11);
}

/// Preis und Handelsknöpfe einer Marktspalte; bei dreistelligen Preisen
/// oder schmalem Bildschirm verkleinert statt überzulaufen.
class _PriceCell extends StatelessWidget {
  final List<Widget> children;

  const _PriceCell({required this.children});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(mainAxisSize: MainAxisSize.min, children: children),
  );
}

class _TradeButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  const _TradeButton({required this.label, required this.onTap, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(VtRadii.chip),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: enabled ? const Color(0x335FD1FF) : const Color(0x11FFFFFF),
            borderRadius: BorderRadius.circular(VtRadii.chip),
          ),
          child: Text(label, style: TextStyle(color: enabled ? VtColors.textPrimary : VtColors.textMuted, fontSize: 12)),
        ),
      ),
    );
  }
}

class _ServiceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ServiceButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(VtRadii.button),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: onTap == null ? const Color(0x11FFFFFF) : const Color(0x33E0A030),
            borderRadius: BorderRadius.circular(VtRadii.button),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: onTap == null ? VtColors.textMuted : VtColors.accentAmber),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: TextStyle(color: onTap == null ? VtColors.textMuted : VtColors.textPrimary, fontSize: 13))),
            ],
          ),
        ),
      ),
    );
  }
}
