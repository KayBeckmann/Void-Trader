import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final lanes = starterSystem.buildLanes();

  group('Reiserouten im Startsystem', () {
    test('jede Route hat Ringe im festen Abstand, von Körperrand zu Körperrand', () {
      expect(lanes.length, starterSystem.routes.length);
      for (final lane in lanes) {
        expect(lane.rings.length, greaterThanOrEqualTo(2), reason: lane.route.id);
        for (var i = 1; i < lane.rings.length; i++) {
          final a = lane.rings[i - 1], b = lane.rings[i];
          final gap = math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
          expect(gap, inInclusiveRange(TradeLane.ringSpacing * 0.6, TradeLane.ringSpacing * 1.5), reason: lane.route.id);
        }
        final from = starterSystem.body(lane.route.fromId)!;
        expect(from.distanceTo(lane.startX, lane.startY), closeTo(from.radius + TradeLane.endClearance, 0.01));
      }
    });

    test('keine Route führt durch einen fremden Körper', () {
      for (final lane in lanes) {
        for (final body in starterSystem.bodies) {
          if (body.id == lane.route.fromId || body.id == lane.route.toId) continue;
          expect(lane.distanceTo(body.x, body.y), greaterThan(body.radius + 150), reason: '${lane.route.id} / ${body.id}');
        }
      }
    });

    test('von der Handelsstation (neben der Heimat) sind Gürtel, Gasriese, Glacis und Sternentor per Route erreichbar', () {
      final reachable = <String>{'trading-station'};
      var grew = true;
      while (grew) {
        grew = false;
        for (final route in starterSystem.routes) {
          if (reachable.contains(route.fromId) && reachable.add(route.toId)) grew = true;
          if (reachable.contains(route.toId) && reachable.add(route.fromId)) grew = true;
        }
      }
      expect(reachable, containsAll(['outpost-station', 'titanor', 'stargate', 'glacis', 'sandor']));
      expect(starterSystem.routes.any((r) => r.fromId == 'home-planet'), isTrue);
    });

    test('auf den Routen liegen keine Asteroiden', () {
      for (final asteroid in starterSystem.generateAsteroids()) {
        for (final lane in lanes) {
          expect(lane.distanceTo(asteroid.x, asteroid.y), greaterThan(150));
        }
      }
    });
  });

  group('LaneTravel', () {
    test('beschleunigt auf Reisegeschwindigkeit und kommt am Ende an', () {
      final lane = lanes.firstWhere((l) => l.route.id == 'titanor-route');
      final travel = LaneTravel(lane: lane, direction: 1, position: 0);
      var maxSpeed = 0.0;
      var seconds = 0.0;
      while (!travel.arrived && seconds < 60) {
        travel.step(1 / 30);
        maxSpeed = math.max(maxSpeed, travel.speed);
        seconds += 1 / 30;
      }
      expect(travel.arrived, isTrue);
      expect(maxSpeed, TradeLane.cruiseSpeed);
      expect(seconds, lessThan(lane.length / 300), reason: 'viel schneller als freier Flug');
      expect(travel.speed, lessThanOrEqualTo(LaneTravel.arrivalSpeed + 60));
    });

    test('rückwärts fährt Richtung Start', () {
      final lane = lanes.first;
      final travel = LaneTravel(lane: lane, direction: -1, position: lane.length);
      for (var i = 0; i < 2000 && !travel.arrived; i++) {
        travel.step(1 / 30);
      }
      expect(travel.position, 0);
      expect(normalizeAngle(travel.heading - lane.angle).abs(), closeTo(math.pi, 1e-9));
    });

    test('ringNear findet Ringe in Einstiegsweite', () {
      final lane = lanes.first;
      final ring = lane.rings[1];
      expect(lane.ringNear(ring.x + 30, ring.y - 30), same(ring));
      expect(lane.ringNear(ring.x + 300, ring.y), isNull);
      expect(lane.ringPosition(lane.rings.last), closeTo(lane.length, 1e-9));
    });
  });
}
