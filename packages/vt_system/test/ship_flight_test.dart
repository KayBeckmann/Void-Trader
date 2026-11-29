import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void run(ShipFlight ship, FlightInput input, double seconds, {FlightStats stats = const FlightStats()}) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    ship.step(1 / 60, input, stats);
  }
}

void main() {
  group('ShipFlight (Arcade-Flugmodell)', () {
    test('Schub beschleunigt in Blickrichtung bis zur Höchstgeschwindigkeit', () {
      final ship = ShipFlight();
      final input = FlightInput()..thrust = 1;
      run(ship, input, 3);
      expect(ship.y, lessThan(-200), reason: 'Winkel 0 zeigt nach oben');
      expect(ship.x.abs(), lessThan(1));
      expect(ship.speed, closeTo(const FlightStats().maxSpeed, 1));
    });

    test('ohne Schub bremst das Schiff von selbst bis zum Stillstand', () {
      final ship = ShipFlight();
      final input = FlightInput()..thrust = 1;
      run(ship, input, 2);
      input.thrust = 0;
      run(ship, input, 6);
      expect(ship.speed, 0);
    });

    test('Drehen ändert die Richtung, Rückwärtsschub ist schwächer', () {
      final ship = ShipFlight();
      final input = FlightInput()..turn = 1;
      run(ship, input, 0.5);
      expect(ship.angle, closeTo(const FlightStats().turnRate * 0.5, 0.1));

      final reverse = ShipFlight();
      run(reverse, FlightInput()..thrust = -1, 0.5);
      final forward = ShipFlight();
      run(forward, FlightInput()..thrust = 1, 0.5);
      expect(reverse.speed, lessThan(forward.speed));
      expect(reverse.y, greaterThan(0));
    });

    test('seitliches Rutschen klingt nach einer Wende ab', () {
      final ship = ShipFlight();
      final input = FlightInput()..thrust = 1;
      run(ship, input, 2);
      ship.angle = math.pi / 2; // schlagartig nach rechts drehen
      input.thrust = 0;
      run(ship, input, 1.5);
      expect(ship.vy.abs(), lessThan(10));
    });

    test('der Stick dreht das Schiff zur Stickrichtung und gibt dann Schub', () {
      final ship = ShipFlight();
      final input = FlightInput()
        ..stickX = 1
        ..stickY = 0;
      run(ship, input, 2);
      expect(ship.angle, closeTo(math.pi / 2, 0.05));
      expect(ship.x, greaterThan(100));
    });

    test('Notantrieb ist langsamer', () {
      final ship = ShipFlight();
      run(ship, FlightInput()..thrust = 1, 4, stats: const FlightStats().scaled(0.3));
      expect(ship.speed, closeTo(const FlightStats().maxSpeed * 0.3, 1));
    });

    test('Kollision schiebt aus dem Kreis und lässt abprallen', () {
      final ship = ShipFlight(x: 0, y: 50)..vy = -100;
      expect(ship.collideCircle(0, 0, 40), isTrue);
      expect(ship.y, closeTo(56, 0.01));
      expect(ship.vy, greaterThan(0));
      expect(ship.collideCircle(500, 500, 40), isFalse);
    });

    test('die Systemgrenze hält das Schiff im System', () {
      final ship = ShipFlight(x: 2000, y: 0)..vx = 300;
      expect(ship.keepInside(1000), isTrue);
      expect(ship.x, closeTo(1000, 0.01));
      expect(ship.vx, lessThanOrEqualTo(0));
    });

    test('normalizeAngle', () {
      expect(normalizeAngle(math.pi * 3), closeTo(math.pi, 1e-9));
      expect(normalizeAngle(-math.pi * 1.5), closeTo(math.pi / 2, 1e-9));
    });
  });
}
