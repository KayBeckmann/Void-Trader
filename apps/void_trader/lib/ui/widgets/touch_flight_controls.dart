import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_tokens.dart';

/// Virtueller Stick für die Flugsteuerung per Touch (Weltraum-Roadmap
/// 29.11.2026): die Auslenkung (Länge 0–1) zeigt, wohin das Schiff fliegen
/// soll — es dreht sich dorthin und gibt Schub.
class VirtualStick extends StatefulWidget {
  final void Function(double x, double y) onChanged;
  final double size;

  const VirtualStick({super.key, required this.onChanged, this.size = 140});

  @override
  State<VirtualStick> createState() => _VirtualStickState();
}

class _VirtualStickState extends State<VirtualStick> {
  Offset _knob = Offset.zero;

  void _update(Offset local) {
    final radius = widget.size / 2;
    var delta = local - Offset(radius, radius);
    if (delta.distance > radius) delta = delta / delta.distance * radius;
    setState(() => _knob = delta);
    widget.onChanged(delta.dx / radius, delta.dy / radius);
  }

  void _release() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2;
    return GestureDetector(
      onPanStart: (d) => _update(d.localPosition),
      onPanUpdate: (d) => _update(d.localPosition),
      onPanEnd: (_) => _release(),
      onPanCancel: _release,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x550B1220),
          border: Border.all(color: VtColors.panelBorder, width: 2),
        ),
        child: Stack(
          children: [
            Positioned(
              left: radius + _knob.dx - 26,
              top: radius + _knob.dy - 26,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xAA5FD1FF),
                  boxShadow: VtGlow.soft(VtColors.accentCyan),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Runder Knopf, der wirkt, solange er gedrückt ist (Werkzeug).
class HoldActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final ValueChanged<bool> onChanged;
  final double size;

  const HoldActionButton({super.key, required this.icon, required this.label, required this.onChanged, this.size = 60});

  @override
  State<HoldActionButton> createState() => _HoldActionButtonState();
}

class _HoldActionButtonState extends State<HoldActionButton> {
  bool _held = false;

  void _set(bool held) {
    if (_held == held) return;
    setState(() => _held = held);
    widget.onChanged(held);
  }

  @override
  Widget build(BuildContext context) {
    final color = _held ? VtColors.accentGreen : VtColors.accentCyan;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Listener(
          onPointerDown: (_) => _set(true),
          onPointerUp: (_) => _set(false),
          onPointerCancel: (_) => _set(false),
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _held ? const Color(0x5543E1B3) : const Color(0x880B1220),
              border: Border.all(color: color, width: 2),
            ),
            child: Icon(widget.icon, color: color, size: widget.size * 0.45),
          ),
        ),
        const SizedBox(height: 2),
        Text(widget.label, style: const TextStyle(color: VtColors.textSecondary, fontSize: 11)),
      ],
    );
  }
}

/// Runder Aktionsknopf für Touch.
class TouchActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool highlighted;
  final double size;

  const TouchActionButton({super.key, required this.icon, required this.label, required this.onPressed, this.highlighted = false, this.size = 64});

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? VtColors.accentAmber : VtColors.accentCyan;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: const Color(0x880B1220),
          shape: CircleBorder(side: BorderSide(color: color, width: 2)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(width: size, height: size, child: Icon(icon, color: color, size: math.min(32, size * 0.5))),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: VtColors.textSecondary, fontSize: 11)),
      ],
    );
  }
}
