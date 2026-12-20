import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:vt_npc/vt_npc.dart';
import 'package:vt_world/vt_world.dart' show Villager;

import 'player_component.dart';

/// Darstellung eines Dorfbewohners (Konzept-Neustart 28.11.2026): eigene
/// Figur, Laufanimation entlang [path] und unsichtbar, solange er im Haus
/// schläft ([hidden]).
///
/// Der innere Zustand (Bedürfnisse) lebt weiter in vt_npc, Tagesablauf und
/// Ziele in vt_world ([Villager]); die Bewegung steuert VoidTraderGame.
class NpcComponent extends PositionComponent {
  final Npc npc;

  /// Steckbrief (Name, Beruf, Figur); `null` nur in alten Tests ohne Dorf.
  final Villager? villager;

  /// Noch abzulaufende Kacheln, die nächste zuerst.
  List<({int x, int y})> path = [];

  /// Ziel, für das [path] berechnet wurde.
  Object? pathTarget;

  /// Im Haus und deshalb nicht zu sehen.
  bool hidden = false;

  bool moving = false;
  bool facingLeft = false;
  double _walkTime = 0;

  NpcComponent({required this.npc, required Vector2 position, this.villager})
    : super(position: position, size: Vector2.all(32), anchor: Anchor.center);

  Image? _image;
  final Paint _paint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;
  final Paint _fallbackPaint = Paint();

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    final villager = this.villager;
    if (villager != null) {
      _image = await Flame.images.load('characters/${villager.sprite}.png');
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (moving) _walkTime += dt;
  }

  @override
  void render(Canvas canvas) {
    if (hidden) return;
    final image = _image;
    if (image == null) {
      _fallbackPaint.color = colorForActivity(npc.activity);
      canvas.drawRect(Rect.fromLTWH(11, 11, 10, 10), _fallbackPaint);
      return;
    }
    renderCharacter(
      canvas,
      image,
      size,
      moving: moving,
      facingLeft: facingLeft,
      walkTime: _walkTime,
      paint: _paint,
    );
  }

  /// Ersatzfarbe je Aktivität, falls kein Sprite geladen ist.
  static Color colorForActivity(NpcActivity activity) {
    switch (activity) {
      case NpcActivity.idle:
        return const Color(0xFFBDBDBD);
      case NpcActivity.working:
        return const Color(0xFF03A9F4);
      case NpcActivity.eating:
        return const Color(0xFFFF7043);
      case NpcActivity.drinking:
        return const Color(0xFF29B6F6);
      case NpcActivity.sleeping:
        return const Color(0xFF7E57C2);
    }
  }
}
