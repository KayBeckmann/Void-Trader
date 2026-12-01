import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final network = starterSystem.buildLanes();

  group('Ringbahnen und Speichen im Startsystem', () {
    test('jede Umlaufbahn hat eine Ringbahn mit mindestens acht Ausstiegen', () {
      expect(network.rings.length, starterSystem.laneRings.length);
      for (final ring in network.rings) {
        expect(ring.exits.length, greaterThanOrEqualTo(LaneNetwork.minExitsPerRing), reason: ring.id);
        for (final exit in ring.exits) {
          expect(math.sqrt(exit.x * exit.x + exit.y * exit.y), closeTo(ring.radius, 0.01));
        }
      }
      // Große Ringe haben mehr Ausstiege als kleine.
      expect(network.lane('glacis-ring')!.exits.length, greaterThan(network.lane('home-ring')!.exits.length));
    });

    test('Ringbahnen bleiben neben allen Umlaufbahnen', () {
      for (final ring in network.rings) {
        for (final body in starterSystem.bodies) {
          if (body.type == CelestialBodyType.star || body.type == CelestialBodyType.stargate) continue;
          // Kleinster und größter Abstand zur Sonne, den der Körper auf seiner Bahn erreicht.
          final parent = body.orbitsAround == null ? null : starterSystem.body(body.orbitsAround!);
          final own = math.sqrt(body.startX * body.startX + body.startY * body.startY);
          var lo = own, hi = own;
          if (parent != null && body.orbitPeriod != parent.orbitPeriod) {
            final p = math.sqrt(parent.startX * parent.startX + parent.startY * parent.startY);
            final arm = math.sqrt(math.pow(body.startX - parent.startX, 2) + math.pow(body.startY - parent.startY, 2));
            lo = p - arm;
            hi = p + arm;
          }
          final gap = ring.radius < lo ? lo - ring.radius : (ring.radius > hi ? ring.radius - hi : 0.0);
          expect(gap, greaterThan(body.radius + 150), reason: '${ring.id} / ${body.id}');
        }
      }
    });

    test('Speichen verbinden benachbarte Ringe über gemeinsame Ausstiege', () {
      final spokes = network.lanes.whereType<SpokeLane>().toList();
      expect(spokes.length, (network.rings.length - 1) * LaneNetwork.spokes.length + 1);
      for (final spoke in spokes) {
        expect(spoke.exits.length, 2);
        for (final exit in spoke.exits) {
          final shared = network.lanes.where((l) => l != spoke && l.exits.any((e) => e.node == exit.node));
          if (spoke.id == 'gate-route-stargate' && exit == spoke.exits.last) continue;
          expect(shared, isNotEmpty, reason: '${spoke.id} ${exit.node}');
        }
      }
    });

    test('alle Ausstiege hängen zusammen; das Sternentor ist erreichbar', () {
      final reachable = <int>{network.rings.first.exits.first.node};
      var grew = true;
      while (grew) {
        grew = false;
        for (final lane in network.lanes) {
          if (lane.exits.any((e) => reachable.contains(e.node))) {
            for (final e in lane.exits) {
              if (reachable.add(e.node)) grew = true;
            }
          }
        }
      }
      expect(reachable.length, network.nodes.length);
      final gateRoute = network.lane('gate-route-stargate')!;
      final gate = starterSystem.body('stargate')!;
      final end = gateRoute.exits.last;
      expect(gate.distanceTo(end.x, end.y), closeTo(gate.radius + TradeLane.endClearance, 0.01));
    });

    test('Ringbahnen: s und Punkt passen zusammen, Richtung +1 im Uhrzeigersinn', () {
      final ring = network.lane('home-ring')! as RingLane;
      final top = ring.pointAt(0);
      expect(top.x, closeTo(0, 1e-9));
      expect(top.y, closeTo(-ring.radius, 1e-9));
      final right = ring.pointAt(ring.length / 4);
      expect(right.x, closeTo(ring.radius, 1e-6));
      expect(ring.project(right.x + 40, right.y), closeTo(ring.length / 4, 1e-6));
      expect(ring.angleAt(0), closeTo(math.pi / 2, 1e-9), reason: 'oben fliegt man nach rechts');
      expect(ring.travelDistance(ring.length - 100, 100, 1), closeTo(200, 1e-9));
      expect(ring.travelDistance(100, ring.length - 100, -1), closeTo(200, 1e-9));
    });

    test('auf den Ringbahnen liegen keine Asteroiden — auch nicht, wenn sich der Gürtel dreht', () {
      final asteroids = starterSystem.generateAsteroids();
      for (final t in [0.0, 600.0, 1700.0]) {
        advanceAsteroids(asteroids, t);
        for (final asteroid in asteroids) {
          for (final ring in network.rings) {
            expect(ring.distanceTo(asteroid.x, asteroid.y), greaterThan(150));
          }
        }
      }
    });
  });

  group('LaneTravel', () {
    test('Speiche: beschleunigt auf Reisegeschwindigkeit und kommt am Ende an', () {
      final lane = network.lane('glacis-ring')!;
      final spoke = network.lanes.whereType<SpokeLane>().firstWhere((l) => l.id == 'titanor-ring-glacis-ring-nord');
      expect(lane, isNotNull);
      final travel = LaneTravel(lane: spoke, direction: 1, position: 0);
      var maxSpeed = 0.0;
      var seconds = 0.0;
      while (!travel.arrived && seconds < 60) {
        travel.step(1 / 30);
        maxSpeed = math.max(maxSpeed, travel.speed);
        seconds += 1 / 30;
      }
      expect(travel.arrived, isTrue);
      expect(maxSpeed, TradeLane.cruiseSpeed);
      expect(seconds, lessThan(spoke.length / 300), reason: 'viel schneller als freier Flug');
      expect(travel.speed, lessThanOrEqualTo(LaneTravel.arrivalSpeed + 60));
    });

    test('Ringbahn: ohne Halt kreist man weiter, mit Halt endet die Fahrt am Ausstieg', () {
      final ring = network.lane('ferrum-ring')!;
      final travel = LaneTravel(lane: ring, direction: -1, position: ring.exits[1].s);
      for (var i = 0; i < 30 * 20; i++) {
        travel.step(1 / 30);
      }
      expect(travel.arrived, isFalse, reason: 'ohne Halt geht es immer weiter im Kreis');
      expect(travel.position, inInclusiveRange(0, ring.length));
      final exit = travel.nextExit();
      expect(ring.travelDistance(travel.position, exit.s, -1), greaterThanOrEqualTo(travel.brakingDistance));
      travel.stopAt = exit.s;
      for (var i = 0; i < 30 * 30 && !travel.arrived; i++) {
        travel.step(1 / 30);
      }
      expect(travel.arrived, isTrue);
      expect(travel.position, exit.s);
      expect(normalizeAngle(travel.heading - ring.angleAt(exit.s)).abs(), closeTo(math.pi, 1e-9), reason: 'rückwärts gegen den Uhrzeigersinn');
    });

    test('exitNear findet Ausstiege in Einstiegsweite', () {
      final ring = network.lane('home-ring')!;
      final exit = ring.exits[2];
      expect(ring.exitNear(exit.x + 30, exit.y - 30), same(exit));
      expect(ring.exitNear(exit.x + 300, exit.y), isNull);
      expect(network.exitsNear(exit.x, exit.y).map((e) => e.lane.id), contains('home-ring'));
    });
  });

  group('Autopilot durchs Netz (30.11.2026)', () {
    final gate = starterSystem.body('stargate')!;

    test('vom Heimat-Ring bis zum Sternentor: Ring, Speichen, Tor-Route', () {
      final home = network.lane('home-ring')!;
      final legs = network.plan(node: home.exits[3].node, targetX: gate.x, targetY: gate.y, targetRadius: gate.interactionRadius);
      expect(legs, isNotEmpty);
      expect(legs.first.from.node, home.exits[3].node);
      for (var i = 1; i < legs.length; i++) {
        expect(legs[i].from.node, legs[i - 1].to.node, reason: 'lückenlos');
        expect(legs[i].lane, isNot(legs[i - 1].lane), reason: 'gleiche Route ist verschmolzen');
      }
      expect(legs.last.lane.id, 'gate-route-stargate');
      expect(legs.last.direction, 1);
      final end = network.nodes[legs.last.to.node];
      expect(math.sqrt((end.x - gate.x) * (end.x - gate.x) + (end.y - gate.y) * (end.y - gate.y)), lessThan(gate.radius + 300));
    });

    test('kein Zurück auf der Route, auf der man ankommt', () {
      final ring = network.lane('ferrum-ring')!;
      final behind = ring.exits[2];
      // Ziel liegt hinter einem: trotzdem nicht umdrehen.
      final legs = network.plan(node: ring.exits[3].node, lane: ring, direction: 1, targetX: behind.x, targetY: behind.y);
      expect(legs, isNotEmpty);
      expect(legs.first.lane == ring && legs.first.direction == -1, isFalse);
    });

    test('steht man schon am besten Ausstieg, ist der Plan leer', () {
      final exit = network.lane('sandor-ring')!.exits[5];
      expect(network.plan(node: exit.node, targetX: exit.x + 10, targetY: exit.y), isEmpty);
    });
  });
}
