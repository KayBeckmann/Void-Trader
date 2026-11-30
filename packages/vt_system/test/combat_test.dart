import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  CombatField field() => CombatField.trainingRange(0, 0);

  group('Schießstand', () {
    test('hat Zielscheiben und Übungsdrohnen; Drohnen bewegen sich', () {
      final range = field();
      expect(range.targets.where((t) => t.kind == TargetKind.buoy).length, 4);
      final drone = range.targets.firstWhere((t) => t.kind == TargetKind.drone);
      final before = (drone.x, drone.y);
      range.step(1);
      expect((drone.x, drone.y), isNot(before));
    });

    test('liegt im Startsystem frei von Körpern und Routen', () {
      final center = starterSystem.trainingRange!;
      for (final body in starterSystem.bodies) {
        expect(body.distanceTo(center.x, center.y), greaterThan(body.radius + 600), reason: body.id);
      }
      for (final lane in starterSystem.buildLanes().lanes) {
        expect(lane.distanceTo(center.x, center.y), greaterThan(550), reason: lane.id);
      }
    });
  });

  group('Treffer', () {
    test('Raycast trifft das erste Ziel auf dem Strahl', () {
      final range = field();
      final buoy = range.targets.first;
      final angle = math.atan2(buoy.x, -buoy.y);
      final hit = range.raycast(0, 0, angle, 600);
      expect(hit?.target, same(buoy));
      expect(hit!.distance, closeTo(220 - buoy.radius, 1));
      expect(range.raycast(0, 0, angle + math.pi, 100), isNull);
    });

    test('Schaden zerstört, das Ziel kommt nach einer Weile wieder', () {
      final range = field();
      final buoy = range.targets.first;
      expect(range.damage(buoy, 20, 0, 0).destroyed, isFalse);
      final hit = range.damage(buoy, 25, 0, 0);
      expect(hit.destroyed, isTrue);
      expect(buoy.alive, isFalse);
      range.step(CombatField.respawnSeconds + 0.1);
      expect(buoy.alive, isTrue);
      expect(buoy.hp, buoy.maxHp);
    });

    test('ein schnelles Projektil tunnelt nicht durch das Ziel', () {
      final range = field();
      final buoy = range.targets.first;
      final angle = math.atan2(buoy.x, -buoy.y);
      range.projectiles.add(Projectile(kind: ProjectileKind.slug, x: 0, y: 0, vx: math.sin(angle) * 2800, vy: -math.cos(angle) * 2800, damage: 28, life: 1));
      final hits = range.step(0.2);
      expect(hits.single.target, same(buoy));
      expect(range.projectiles, isEmpty);
    });

    test('eine Suchkopfrakete lenkt ins Ziel, eine gerade fliegt vorbei', () {
      final straight = field();
      straight.projectiles.add(Projectile(kind: ProjectileKind.missile, x: 0, y: 0, vx: 0, vy: -500, damage: 20, life: 3));
      var hits = <CombatHit>[];
      for (var i = 0; i < 90; i++) {
        hits.addAll(straight.step(1 / 30));
      }
      expect(hits.where((h) => h.target.kind == TargetKind.buoy), isEmpty);

      final seeking = field();
      seeking.projectiles.add(Projectile(kind: ProjectileKind.missile, x: 0, y: 0, vx: 0, vy: -480, damage: 20, life: 3, homing: 3.2));
      hits = [];
      for (var i = 0; i < 90; i++) {
        hits.addAll(seeking.step(1 / 30));
      }
      expect(hits, isNotEmpty);
    });

    test('eine Streurakete zerfällt in Splitter', () {
      final range = field();
      range.projectiles.add(Projectile(kind: ProjectileKind.missile, x: 0, y: 0, vx: 0, vy: -500, damage: 10, life: 3, fragments: 5, splitIn: 0.3));
      for (var i = 0; i < 10; i++) {
        range.step(1 / 30);
      }
      expect(range.projectiles.where((p) => p.kind == ProjectileKind.fragment).length, 5);
    });
  });
}
