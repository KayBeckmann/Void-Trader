import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final galaxy = Galaxy.standard();

  group('Galaxie (Roadmap 01.12.2026)', () {
    test('fünf Allianz-Systeme, freie Systeme drumherum, unerkundete außen', () {
      final byZone = <SystemZone, List<GalaxySystem>>{};
      for (final s in galaxy.systems) {
        byZone.putIfAbsent(s.zone, () => []).add(s);
      }
      expect(byZone[SystemZone.alliance]!.length, 5);
      expect(byZone[SystemZone.free]!.length, 8);
      expect(byZone[SystemZone.unexplored]!.length, greaterThanOrEqualTo(20));
      double r(GalaxySystem s) => math.sqrt(s.x * s.x + s.y * s.y);
      final allianceMax = byZone[SystemZone.alliance]!.map(r).reduce(math.max);
      final freeMin = byZone[SystemZone.free]!.map(r).reduce(math.min);
      final freeMax = byZone[SystemZone.free]!.map(r).reduce(math.max);
      final unexploredMin = byZone[SystemZone.unexplored]!.map(r).reduce(math.min);
      expect(freeMin, greaterThan(allianceMax));
      expect(unexploredMin, greaterThan(freeMax));
    });

    test('gleicher Seed, gleiche Galaxie — für alle Spieler', () {
      final again = Galaxy.standard();
      expect(again.systems.map((s) => '${s.id}@${s.x},${s.y}'), galaxy.systems.map((s) => '${s.id}@${s.x},${s.y}'));
      final a = galaxy.build('ux-${galaxy.systems.last.id.substring(3)}');
      final b = again.build(galaxy.systems.last.id);
      expect(a.bodies.map((x) => '${x.id}@${x.x}'), b.bodies.map((x) => '${x.id}@${x.x}'));
    });

    test('Tutorial-System ohne Torverbindung, Ankunft im Allianz-Raum', () {
      expect(galaxy.neighbours(Galaxy.tutorialId), isEmpty);
      expect(galaxy.system(Galaxy.arrivalId)!.zone, SystemZone.alliance);
      expect(galaxy.build(Galaxy.tutorialId).id, 'kepler-9');
    });

    test('Allianz- und freie Systeme hängen über Tore zusammen, unerkundete nicht', () {
      final seen = {Galaxy.arrivalId};
      final queue = [Galaxy.arrivalId];
      while (queue.isNotEmpty) {
        for (final n in galaxy.neighbours(queue.removeLast())) {
          if (seen.add(n.id)) queue.add(n.id);
        }
      }
      for (final s in galaxy.systems) {
        final reachable = s.zone == SystemZone.alliance || s.zone == SystemZone.free;
        expect(seen.contains(s.id), reachable, reason: s.id);
      }
    });
  });

  group('Systemgenerator', () {
    for (final info in Galaxy.standard().systems.where((s) => s.zone != SystemZone.tutorial)) {
      test('${info.id} (${info.zone.name})', () {
        final system = galaxy.build(info.id);
        final gates = system.bodies.where((b) => b.type == CelestialBodyType.stargate).toList();
        final stations = system.stations.toList();
        final lanes = system.buildLanes();
        switch (info.zone) {
          case SystemZone.alliance:
            expect(stations.length, greaterThanOrEqualTo(info.stationRoles.length));
            for (final role in info.stationRoles.toSet()) {
              expect(stations.where((s) => s.role == role).length, greaterThanOrEqualTo(info.stationRoles.where((r) => r == role).length), reason: 'Entwurf: $role');
            }
            expect(system.laneRings, isNotEmpty);
            expect(lanes.lanes.whereType<SpokeLane>().where((l) => l.id.startsWith('gate-route-')).length, gates.length);
          case SystemZone.free:
            expect(stations.length, inInclusiveRange(1, 2));
            expect(stations.every((s) => s.role == 'derelict'), isTrue);
          case SystemZone.unexplored:
            expect(stations, isEmpty);
            expect(system.laneRings, isEmpty);
            expect(gates, isEmpty);
          case SystemZone.tutorial:
            break;
        }
        // Jedes Tor führt zu einem verbundenen System, und von dort zurück.
        expect(gates.map((g) => g.leadsTo).toSet(), galaxy.neighbours(info.id).map((n) => n.id).toSet());
        for (final gate in gates) {
          final back = galaxy.build(gate.leadsTo!).bodies.where((b) => b.leadsTo == info.id);
          expect(back, hasLength(1), reason: '${gate.id} hat ein Gegenstück');
          expect(math.sqrt(gate.x * gate.x + gate.y * gate.y), lessThan(system.boundaryRadius));
        }
        // IDs sind galaxieweit eindeutig (Siedlungen, Märkte und Spielstand hängen daran).
        for (final body in system.bodies) {
          expect(body.id.startsWith(info.id), isTrue, reason: body.id);
        }
        // Ringbahnen bleiben neben allen Umlaufbahnen.
        for (final ring in system.laneRings) {
          for (final body in system.bodies) {
            if (body.type == CelestialBodyType.star || body.type == CelestialBodyType.stargate) continue;
            final own = math.sqrt(body.startX * body.startX + body.startY * body.startY);
            var reach = 0.0;
            if (body.orbitsAround case final parentId? when system.body(parentId)!.orbitPeriod != body.orbitPeriod) {
              final parent = system.body(parentId)!;
              reach = math.sqrt(math.pow(body.startX - parent.startX, 2) + math.pow(body.startY - parent.startY, 2).toDouble());
              final p = math.sqrt(parent.startX * parent.startX + parent.startY * parent.startY);
              expect((p - ring.radius).abs(), greaterThan(reach + body.radius + 40), reason: '${ring.id} / ${body.id}');
              continue;
            }
            expect((own - ring.radius).abs(), greaterThan(body.radius + 40), reason: '${ring.id} / ${body.id}');
          }
        }
        // Alle Ausstiege des Netzes hängen zusammen.
        if (lanes.lanes.isNotEmpty) {
          final first = lanes.lanes.first.exits.first.node;
          final seen = {first};
          final queue = [first];
          while (queue.isNotEmpty) {
            for (final b in lanes.branchesAt(queue.removeLast())) {
              final next = lanes.nextExitAfter(b.lane, b.exit, b.direction)!;
              if (seen.add(next.node)) queue.add(next.node);
            }
          }
          expect(seen.length, lanes.nodes.length);
        }
      });
    }
  });

  group('Brüchige Infrastruktur (Etappe 3)', () {
    final free = galaxy.systems.where((s) => s.zone == SystemZone.free).toList();

    test('freie Systeme haben ausgefallene Ausstiege, Allianz-Systeme nicht', () {
      final brokenTotal = free.map((s) => galaxy.build(s.id).brokenExits.length).fold(0, (a, b) => a + b);
      expect(brokenTotal, greaterThan(free.length));
      for (final s in galaxy.systems.where((s) => s.zone == SystemZone.alliance)) {
        final system = galaxy.build(s.id);
        expect(system.brokenExits, isEmpty);
        expect(system.brokenSegments, isEmpty);
      }
    });

    test('der Autopilot meidet Unterbrechungen und steigt nie an ausgefallenen Ausstiegen aus', () {
      for (final info in free) {
        final system = galaxy.build(info.id);
        final network = system.buildLanes();
        for (final lane in network.rings) {
          for (final exit in lane.exits) {
            if (network.nodeBroken(exit.node)) continue;
            for (final target in system.bodies.where((b) => b.type != CelestialBodyType.star)) {
              final legs = network.plan(node: exit.node, targetX: target.x, targetY: target.y, targetRadius: target.interactionRadius);
              for (final leg in legs) {
                var at = leg.from;
                while (at != leg.to) {
                  expect(network.segmentBroken(leg.lane, at, leg.direction), isFalse, reason: '${info.id} ${leg.lane.id}');
                  at = network.nextExitAfter(leg.lane, at, leg.direction)!;
                }
              }
              if (legs.isNotEmpty) expect(network.nodeBroken(legs.last.to.node), isFalse);
            }
          }
        }
      }
    });

    test('breakAhead hält vor der Unterbrechung; Reparatur gibt den Weg frei', () {
      final info = free.firstWhere((s) => galaxy.build(s.id).brokenSegments.any((k) => k.contains('-ring@')));
      final system = galaxy.build(info.id);
      final network = system.buildLanes();
      final key = system.brokenSegments.firstWhere((k) => k.contains('-ring@'));
      final lane = network.lane(key.split('@').first)!;
      final index = int.parse(key.split('@').last);
      final before = lane.exits[index];
      final start = lane.exits[(index - 2) % lane.exits.length];
      expect(network.breakAhead(lane, start.s, 1), before);
      system.brokenSegments.remove(key);
      expect(network.breakAhead(lane, start.s, 1), isNull, reason: 'Netz und System teilen die Menge');
    });
  });

  test('jedes unerkundete System ist mit dem kleinen Sprungantrieb (16 Lj) in Etappen erreichbar', () {
    final reached = {for (final s in galaxy.systems) if (s.zone == SystemZone.alliance || s.zone == SystemZone.free) s.id};
    var grew = true;
    while (grew) {
      grew = false;
      for (final s in galaxy.systems) {
        if (s.zone == SystemZone.tutorial || reached.contains(s.id)) continue;
        if (reached.any((id) => galaxy.system(id)!.distanceTo(s) <= 16)) grew = reached.add(s.id) || grew;
      }
    }
    expect(galaxy.systems.where((s) => s.zone != SystemZone.tutorial && !reached.contains(s.id)).map((s) => s.id), isEmpty);
  });
}
