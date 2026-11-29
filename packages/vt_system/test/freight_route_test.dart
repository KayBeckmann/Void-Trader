import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final lanes = starterSystem.buildLanes();
  FreightRoute plan(String from, String to) => FreightRoute.plan(system: starterSystem, lanes: lanes, fromId: from, toId: to);

  group('Transporter-Routen', () {
    test('Heimatwelt → Ferrum nutzt die Ferrum-Route', () {
      final route = plan('home-planet', 'ferrum');
      expect(route.segments.map((s) => s.laneId), contains('ferrum-route'));
      final direct = math.sqrt(math.pow(2600 + 1500, 2) + math.pow(420 - 3300, 2)) / FreightRoute.freeSpeed;
      expect(route.duration, lessThan(direct));
    });

    test('Start und Ziel liegen knapp über der Oberfläche', () {
      final route = plan('home-planet', 'glacis');
      final home = starterSystem.body('home-planet')!;
      final glacis = starterSystem.body('glacis')!;
      final start = route.at(0);
      final end = route.at(route.duration);
      expect(home.distanceTo(start.x, start.y), closeTo(home.radius + FreightRoute.surfaceClearance, 1));
      expect(glacis.distanceTo(end.x, end.y), closeTo(glacis.radius + FreightRoute.surfaceClearance, 1));
    });

    test('freie Strecken führen nicht durch die Sonne', () {
      final sun = starterSystem.bodies.firstWhere((b) => b.type == CelestialBodyType.star);
      for (final target in ['ignis', 'ferrum', 'sandor', 'lyra', 'mira', 'glacis']) {
        final route = plan('home-planet', target);
        for (var t = 0.0; t <= route.duration; t += 0.5) {
          final p = route.at(t);
          expect(sun.distanceTo(p.x, p.y), greaterThan(sun.radius + 100), reason: '$target bei $t s');
        }
      }
    });

    test('der Weg ist zusammenhängend, der Winkel zeigt in Flugrichtung', () {
      final route = plan('sandor', 'glacis');
      for (var i = 1; i < route.segments.length; i++) {
        expect(route.segments[i].fromX, closeTo(route.segments[i - 1].toX, 0.001));
        expect(route.segments[i].fromY, closeTo(route.segments[i - 1].toY, 0.001));
      }
      final a = route.at(1), b = route.at(1.1);
      expect(math.atan2(b.x - a.x, -(b.y - a.y)), closeTo(a.angle, 0.001));
    });
  });
}
