import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  group('StarSystem', () {
    test('homePlanet liefert den Körper vom Typ homePlanet', () {
      final system = StarSystem(
        name: 'Test-System',
        bodies: [
          CelestialBody(id: 'station', name: 'Station', type: CelestialBodyType.station, x: 10, y: 10),
          CelestialBody(id: 'home', name: 'Heimatwelt', type: CelestialBodyType.homePlanet, x: 0, y: 0),
        ],
      );
      expect(system.homePlanet.id, 'home');
      expect(system.body('station')!.name, 'Station');
      expect(system.body('gibt-es-nicht'), isNull);
    });

    test('homePlanet wirft, wenn kein Körper vom Typ homePlanet existiert', () {
      final system = StarSystem(
        name: 'Test-System',
        bodies: [CelestialBody(id: 'station', name: 'Station', type: CelestialBodyType.station, x: 10, y: 10)],
      );
      expect(() => system.homePlanet, throwsStateError);
    });

    test('interactableAt findet Körper in Andockweite, die Sonne nie', () {
      final station = starterSystem.body('trading-station')!;
      expect(starterSystem.interactableAt(station.x + station.radius + 20, station.y)!.id, station.id);
      expect(starterSystem.interactableAt(0, 0), isNull);
      expect(starterSystem.interactableAt(0, -1200), isNull);
    });
  });

  group('starterSystem (Weltraum-Roadmap 29.11.2026)', () {
    test('hat Sonne, Heimatwelt, mehrere Planeten, Gasriese, Monde, Stationen und Sternentor', () {
      int count(CelestialBodyType type) => starterSystem.bodies.where((b) => b.type == type).length;
      expect(count(CelestialBodyType.star), 1);
      expect(count(CelestialBodyType.homePlanet), 1);
      expect(count(CelestialBodyType.planet), greaterThanOrEqualTo(3));
      expect(count(CelestialBodyType.gasGiant), 1);
      expect(count(CelestialBodyType.moon), greaterThanOrEqualTo(1));
      expect(count(CelestialBodyType.station), greaterThanOrEqualTo(1));
      expect(count(CelestialBodyType.stargate), 1);
      expect(starterSystem.belts, isNotEmpty);
    });

    test('IDs sind eindeutig und alles liegt innerhalb der Systemgrenze', () {
      final ids = starterSystem.bodies.map((b) => b.id).toSet();
      expect(ids.length, starterSystem.bodies.length);
      for (final body in starterSystem.bodies) {
        expect(body.distanceTo(0, 0) + body.radius, lessThan(starterSystem.boundaryRadius), reason: body.id);
      }
    });

    test('Körper überlappen sich nicht', () {
      final bodies = starterSystem.bodies;
      for (var i = 0; i < bodies.length; i++) {
        for (var j = i + 1; j < bodies.length; j++) {
          final a = bodies[i], b = bodies[j];
          expect(a.distanceTo(b.x, b.y), greaterThan(a.radius + b.radius + 100), reason: '${a.id} / ${b.id}');
        }
      }
    });

    test('die Handelsstation liegt nah an der Heimatwelt', () {
      final home = starterSystem.homePlanet;
      final station = starterSystem.body('trading-station')!;
      expect(home.distanceTo(station.x, station.y), lessThan(800));
    });

    test('das Sternentor liegt am Rand', () {
      final gate = starterSystem.bodies.firstWhere((b) => b.type == CelestialBodyType.stargate);
      expect(gate.distanceTo(0, 0), greaterThan(starterSystem.boundaryRadius * 0.8));
    });

    test('die Handelsstation bleibt beim Umlauf neben der Heimatwelt', () {
      final system = buildStarterSystem();
      final home = system.homePlanet;
      final station = system.body('trading-station')!;
      final before = home.distanceTo(station.x, station.y);
      system.advanceTo(437);
      expect(home.distanceTo(station.x, station.y), closeTo(before, 1e-6));
      expect(home.startX, isNot(closeTo(home.x, 100)), reason: 'die Heimatwelt ist weitergezogen');
    });

    test('die beiden Stationen sehen unterschiedlich aus', () {
      expect(starterSystem.body('trading-station')!.variant, isNot(starterSystem.body('outpost-station')!.variant));
    });
  });

  group('Umlaufbahnen (30.11.2026)', () {
    test('Planeten kreisen im Uhrzeigersinn mit festem Abstand und kommen nach einem Umlauf zurück', () {
      final system = buildStarterSystem();
      final home = system.homePlanet;
      final r = home.distanceTo(0, 0);
      system.advanceTo(home.orbitPeriod! / 4);
      expect(home.distanceTo(0, 0), closeTo(r, 1e-6));
      // Eine Vierteldrehung im Uhrzeigersinn (y nach unten): (x, y) → (−y, x).
      expect(home.x, closeTo(-home.startY, 1e-6));
      expect(home.y, closeTo(home.startX, 1e-6));
      system.advanceTo(home.orbitPeriod!);
      expect(home.x, closeTo(home.startX, 1e-6));
    });

    test('innen schneller als außen, Sonne und Sternentor stehen fest', () {
      final system = buildStarterSystem();
      double period(String id) => system.body(id)!.orbitPeriod!;
      expect(period('ignis'), lessThan(period('home-planet')));
      expect(period('home-planet'), lessThan(period('ferrum')));
      expect(period('titanor'), lessThan(period('glacis')));
      system.advanceTo(999);
      expect(system.body('kepler-9')!.x, 0);
      expect(system.body('stargate')!.x, system.body('stargate')!.startX);
    });

    test('Monde kreisen um Titanor, Wracks treiben mit', () {
      final system = buildStarterSystem();
      final titanor = system.body('titanor')!;
      final lyra = system.body('lyra')!;
      final arm = titanor.distanceTo(lyra.x, lyra.y);
      for (final t in [30.0, 400.0, 2000.0]) {
        system.advanceTo(t);
        expect(titanor.distanceTo(lyra.x, lyra.y), closeTo(arm, 1e-6));
      }
      final wreck = system.sites.firstWhere((s) => s.id == 'wreck-belt');
      expect(wreck.x, isNot(closeTo(wreck.startX, 10)));
    });

    test('Körper überlappen sich zu keiner Zeit', () {
      final system = buildStarterSystem();
      for (var t = 0.0; t < 3600; t += 37) {
        system.advanceTo(t);
        final bodies = system.bodies;
        for (var i = 0; i < bodies.length; i++) {
          for (var j = i + 1; j < bodies.length; j++) {
            final a = bodies[i], b = bodies[j];
            expect(a.distanceTo(b.x, b.y), greaterThan(a.radius + b.radius + 100), reason: '${a.id} / ${b.id} bei $t s');
          }
        }
      }
    });
  });

  group('Asteroidengürtel', () {
    test('Asteroiden liegen im Gürtel, überlappen nicht und sind reproduzierbar', () {
      final first = starterSystem.generateAsteroids();
      final second = starterSystem.generateAsteroids();
      expect(first.length, greaterThan(300));
      expect(first.length, second.length);
      expect(first.first.x, second.first.x);
      final belt = starterSystem.belts.single;
      for (final asteroid in first) {
        expect(belt.contains(asteroid.x, asteroid.y), isTrue);
      }
      for (var i = 0; i < 60; i++) {
        for (var j = i + 1; j < first.length; j++) {
          final a = first[i], b = first[j];
          final dx = a.x - b.x, dy = a.y - b.y;
          expect(dx * dx + dy * dy, greaterThan((a.radius + b.radius) * (a.radius + b.radius)));
        }
      }
    });

    test('lassen die Umgebung des Außenpostens frei', () {
      final outpost = starterSystem.body('outpost-station')!;
      for (final asteroid in starterSystem.generateAsteroids()) {
        expect(outpost.distanceTo(asteroid.x, asteroid.y), greaterThan(outpost.radius + 200));
      }
    });

    test('es gibt Gestein, Erz und Kristall', () {
      final kinds = starterSystem.generateAsteroids().map((a) => a.kind).toSet();
      expect(kinds, containsAll(AsteroidKind.values));
    });
  });

  group('Fundorte', () {
    test('Wracks und Anomalien liegen frei: nicht in Körpern, Asteroiden oder auf Routen', () {
      expect(starterSystem.sites.where((s) => s.kind == SiteKind.wreck).length, greaterThanOrEqualTo(4));
      expect(starterSystem.sites.where((s) => s.kind == SiteKind.anomaly).length, greaterThanOrEqualTo(2));
      final asteroids = starterSystem.generateAsteroids();
      final lanes = starterSystem.buildLanes().rings;
      for (final site in starterSystem.sites) {
        expect(site.distanceTo(0, 0), lessThan(starterSystem.boundaryRadius), reason: site.id);
        for (final body in starterSystem.bodies) {
          expect(body.distanceTo(site.x, site.y), greaterThan(body.radius + 120), reason: '${site.id} / ${body.id}');
        }
        for (final asteroid in asteroids) {
          expect(site.distanceTo(asteroid.x, asteroid.y), greaterThan(150), reason: site.id);
        }
        for (final lane in lanes) {
          expect(lane.distanceTo(site.x, site.y), greaterThan(150), reason: '${site.id} / ${lane.id}');
        }
      }
    });
  });
}
