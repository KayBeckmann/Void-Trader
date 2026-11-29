import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:vt_content/vt_content.dart' show backpackCapacity;
import 'package:vt_core/vt_core.dart';

import '../game/void_trader_game.dart';
import 'design_tokens.dart';
import 'space_hud.dart' show touchInputSeen;
import 'widgets/feedback_toast.dart';
import 'widgets/hud_panel.dart';
import 'widgets/resource_bar.dart';
import 'widgets/touch_flight_controls.dart';
import 'widgets/zoom_control.dart';

/// HUD einer Landezone (Weltraum-Roadmap 29.11.2026, Etappe 5): wo man ist,
/// Rucksack, Hinweis, Meldungen; bei Touch Stick und Knöpfe.
class ExpeditionHud extends StatelessWidget {
  final VoidTraderGame game;

  const ExpeditionHud({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    final state = game.expedition;
    if (state == null) return const SizedBox.shrink();
    final hint = game.expeditionHint;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.touch) touchInputSeen.value = true;
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: touchInputSeen,
        builder: (context, touch, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: HudPanel(
                        child: Wrap(
                          spacing: 14,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Segment(icon: Icons.public, label: '${state.body.name} · ${state.biomeLabel}', color: VtColors.accentCyan),
                            _Segment(icon: Icons.backpack_outlined, label: 'Rucksack ${game.inventory.bulkUnits}/$backpackCapacity', color: VtColors.textPrimary),
                            _Segment(icon: Icons.inventory_2_outlined, label: 'Schiff ${game.ship.cargoUsed}/${game.ship.cargoCapacity}', color: VtColors.textSecondary),
                            _Segment(icon: Icons.toll_outlined, label: '${game.inventory.count(Resource.credits)} Cr', color: VtColors.accentAmber),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 52,
                  right: 0,
                  child: ZoomControl(level: game.zoomLevel.value, labels: VoidTraderGame.zoomLabels, onChange: game.changeZoom),
                ),
                Positioned(
                  top: 52,
                  left: 0,
                  child: IgnorePointer(child: ResourceBar(inventory: game.inventory.snapshot, backpackUsed: game.inventory.bulkUnits)),
                ),
                if (hint != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: touch ? 150 : 70,
                    child: IgnorePointer(
                      child: Center(
                        child: HudPanel(child: Text(hint, style: const TextStyle(color: VtColors.accentAmber, fontSize: 14, fontWeight: FontWeight.bold))),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: touch ? 196 : 112,
                  child: IgnorePointer(child: Center(child: FeedbackToast(message: game.feedbackMessage.value))),
                ),
                if (touch) ...[
                  Positioned(left: 8, bottom: 8, child: VirtualStick(onChanged: game.expeditionPlayer.setStick)),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Row(
                      children: [
                        TouchActionButton(icon: Icons.hardware, label: 'Abbauen', onPressed: game.expeditionDig, size: 56),
                        const SizedBox(width: 12),
                        TouchActionButton(icon: Icons.touch_app, label: 'Aktion', onPressed: game.expeditionInteract, highlighted: hint != null, size: 72),
                      ],
                    ),
                  ),
                ] else
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: HudPanel(
                          color: VtColors.panelBackgroundSubtle,
                          bordered: false,
                          child: Text(
                            'WASD Laufen · Leertaste Abbauen · E Fundstück/Abheben (am Schiff) · L Rucksack ins Schiff · +/− Zoom',
                            style: TextStyle(color: VtColors.textSecondary, fontSize: 11),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _Segment({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
