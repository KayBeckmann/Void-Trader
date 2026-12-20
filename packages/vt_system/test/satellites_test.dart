import 'dart:convert';

import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final galaxy = Galaxy.standard();
  final systems = <String, StarSystem>{};
  StarSystem systemOf(String id) => systems.putIfAbsent(id, () => galaxy.build(id));
  bool scannable(CelestialBody b) => b.type == CelestialBodyType.planet || b.type == CelestialBodyType.moon;
  GalaxySystem sys(String id) => galaxy.system(id)!;
  final unexplored = galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored);

  List<SatelliteEvent> day(SatelliteNetwork network, int d) => network.advanceDay(d, galaxy: galaxy, systemOf: systemOf, scannable: scannable);

  group('SatelliteNetwork', () {
    test('Reisezeit wächst mit der Entfernung, mindestens ein Tag', () {
      expect(SatelliteNetwork.travelDays(3), 1);
      expect(SatelliteNetwork.travelDays(30), 3);
    });

    test('kommt an und deckt das System nach und nach auf', () {
      final network = SatelliteNetwork();
      final sat = network.launch(sys('vesta'), sys('aurelia'), 10);
      expect(day(network, sat.arrivalDay - 1), isEmpty);
      expect(network.intel['aurelia'], isNull);
      final events = day(network, sat.arrivalDay);
      expect(events.single.kind, SatelliteEventKind.arrived);
      final intel = network.intel['aurelia']!;
      expect(intel.seen, hasLength(SatelliteNetwork.observationsPerDay));
      final bodies = systemOf('aurelia').bodies.length;
      var d = sat.arrivalDay;
      while (intel.seen.length < bodies) {
        d++;
        day(network, d);
      }
      // Nicht alles auf dem gleichen Stand.
      expect(intel.seen.values.toSet().length, greaterThan(1));
      expect(intel.scanned.keys.every((id) => scannable(systemOf('aurelia').body(id)!)), isTrue);
      expect(intel.scanned, isNotEmpty);
      expect(intel.lastReport, d);
    });

    test('meldet, wenn das System vollständig kartiert ist', () {
      final network = SatelliteNetwork();
      final sat = network.launch(sys('vesta'), sys('aurelia'), 0);
      final kinds = <SatelliteEventKind>[];
      for (var d = 0; d < sat.arrivalDay + 20; d++) {
        kinds.addAll(day(network, d).map((e) => e.kind));
      }
      expect(kinds.where((k) => k == SatelliteEventKind.mapped), hasLength(1));
    });

    test('im Allianz-Raum sicher, im unerkundeten Raum geht er irgendwann verloren', () {
      final network = SatelliteNetwork();
      final safe = network.launch(sys('vesta'), sys('aurelia'), 0);
      final risky = network.launch(sys('vesta'), unexplored, 0);
      for (var d = 0; d < 400; d++) {
        day(network, d);
      }
      expect(safe.status, SatelliteStatus.active);
      expect(risky.status, SatelliteStatus.lost);
      // Der Stand friert ein.
      final frozen = network.intel[unexplored.id]!.lastReport!;
      expect(frozen, lessThanOrEqualTo(risky.lostDay!));
    });

    test('Verstecke liegen im unerkundeten Raum und sind gefährlicher', () {
      final hideouts = SatelliteNetwork.hideouts(galaxy);
      expect(hideouts, isNotEmpty);
      final hideout = sys(hideouts.first);
      expect(hideout.zone, SystemZone.unexplored);
      expect(SatelliteNetwork.lossChance(hideout, hideout: true), greaterThan(SatelliteNetwork.lossChance(hideout)));
      expect(SatelliteNetwork.lossChance(sys('vesta')), 0);
    });

    test('Spielstand: toJson und fromJson', () {
      final network = SatelliteNetwork();
      final sat = network.launch(sys('vesta'), sys('aurelia'), 0);
      for (var d = 0; d <= sat.arrivalDay + 2; d++) {
        day(network, d);
      }
      final copy = SatelliteNetwork.fromJson(jsonDecode(jsonEncode(network.toJson())) as Map<String, dynamic>);
      expect(copy.satellites.single.status, SatelliteStatus.active);
      expect(copy.satellites.single.cursor, sat.cursor);
      expect(copy.intel['aurelia']!.seen, network.intel['aurelia']!.seen);
      expect(copy.intel['aurelia']!.scanned, network.intel['aurelia']!.scanned);
      expect(copy.launch(sys('vesta'), sys('helion'), 5).id, isNot(sat.id));
    });
  });
}
