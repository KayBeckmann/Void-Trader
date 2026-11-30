import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final lanes = starterSystem.buildLanes();
  FreightRoute plan(String from, String to) => FreightRoute.plan(system: starterSystem, lanes: lanes, fromId: from, toId: to);

  group('Transporter-Routen', () {
    test('Heimatwelt → Glacis nutzt Reiserouten und ist schneller als frei geflogen', () {
      final route = plan('home-planet', 'glacis');
      expect(route.usesLanes, isTrue);
      final direct = math.sqrt(math.pow(2600 + 9600, 2) + math.pow(420 - 4600, 2)) / FreightRoute.freeSpeed;
      expect(route.duration, lessThan(direct));
    });

    test('Start und Ziel liegen knapp über der Oberfläche', () {
      final route = plan('home-planet', 'glacis');
      final home = starterSystem.body('home-planet')!;
      final glacis = starterSystem.body('glacis')!;
      final start = route.at(0);
      final end = route.at(route.duration);
      expect(home.distanceTo(start.x, start.y), closeTo(home.radius + FreightRoute.surfaceClearance, 1));
      // Glacis ist während des Flugs weitergezogen: das Ziel ist der Treffpunkt.
      final there = starterSystem.positionAt(glacis, route.duration);
      final dx = there.x - end.x, dy = there.y - end.y;
      expect(math.sqrt(dx * dx + dy * dy), closeTo(glacis.radius + FreightRoute.surfaceClearance, 5));
    });

    test('spätere Abflüge starten dort, wo der Planet dann ist', () {
      final system = buildStarterSystem();
      final network = system.buildLanes();
      final ferrum = system.body('ferrum')!;
      final route = FreightRoute.plan(system: system, lanes: network, fromId: 'ferrum', toId: 'home-planet', departure: 700);
      final start = route.at(0);
      final there = system.positionAt(ferrum, 700);
      final dx = there.x - start.x, dy = there.y - start.y;
      expect(math.sqrt(dx * dx + dy * dy), closeTo(ferrum.radius + FreightRoute.surfaceClearance, 1));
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
