import 'package:test/test.dart';
import 'package:vt_system/vt_system.dart';

void main() {
  final galaxy = Galaxy.standard();

  test('Bau-Datensatz übersteht JSON; Baustellen wirken erst fertig', () {
    final site = SpaceConstruction(id: 'p1-1', kind: ConstructionKind.station, systemId: 'vesta', ownerId: 'p1', createdAt: 5, x: 100, y: -200, missing: {'ingot': 3});
    final copy = SpaceConstruction.fromJson(site.toJson())!;
    expect(copy.toJson(), site.toJson());
    expect(copy.complete, isFalse);
    final before = galaxy.build('vesta').stations.length;
    expect(applyConstructions(galaxy.build('vesta'), [copy], galaxy).stations.length, before);
    copy.missing.clear();
    expect(applyConstructions(galaxy.build('vesta'), [copy], galaxy).stations.length, before + 1);
  });

  test('Tor wirkt in beiden Systemen, Reparatur entfernt den Schaden', () {
    final free = galaxy.systems.firstWhere((s) => s.zone == SystemZone.free && galaxy.build(s.id).brokenExits.isNotEmpty);
    final ux = galaxy.systems.firstWhere((s) => s.zone == SystemZone.unexplored);
    final key = galaxy.build(free.id).brokenExits.first;
    final built = [
      SpaceConstruction(id: 'p1-1', kind: ConstructionKind.gate, systemId: free.id, ownerId: 'p1', createdAt: 1, target: ux.id),
      SpaceConstruction(id: 'p1-2', kind: ConstructionKind.repair, systemId: free.id, ownerId: 'p1', createdAt: 2, key: key),
    ];
    final here = applyConstructions(galaxy.build(free.id), built, galaxy);
    final there = applyConstructions(galaxy.build(ux.id), built, galaxy);
    expect(here.bodies.where((b) => b.leadsTo == ux.id), hasLength(1));
    expect(there.bodies.where((b) => b.leadsTo == free.id), hasLength(1));
    expect(here.brokenExits, isNot(contains(key)));
    expect(here.buildLanes().lanes.any((l) => l.id == 'gate-route-${free.id}-gate-${ux.id}'), isTrue);
  });

  group('Abgleich zwischen Spielern (Etappe 6)', () {
    SpaceConstruction station(String owner, int n, {int at = 1, int? upd, Map<String, int>? missing}) =>
        SpaceConstruction(id: '$owner-$n', kind: ConstructionKind.station, systemId: 'vesta', ownerId: owner, createdAt: at, updatedAt: upd, x: n * 1000.0, y: 9000, missing: missing);

    test('gleiches Ergebnis, egal in welcher Reihenfolge Datensätze ankommen; zweimal ist wie einmal', () {
      final early = station('a', 1, at: 1, missing: {'ingot': 10});
      final late = station('a', 1, at: 1, upd: 5);
      final other = station('b', 1, at: 2);
      final one = ConstructionLog()..merge([early, other, late]);
      final two = ConstructionLog()..merge([late, other, early]);
      expect(one.toJson(), two.toJson());
      expect(one.byId('a-1')!.complete, isTrue);
      expect(one.merge([early, other, late]), isEmpty);
    });

    test('nur eigene Änderungen werden hochgeladen', () {
      final log = ConstructionLog()..merge([station('a', 1, at: 1), station('b', 1, at: 2), station('a', 2, at: 9)]);
      expect(log.changesSince(5, ownerId: 'a').map((c) => c.id), ['a-2']);
    });

    test('fremde Bauten tragen den Namen ihres Besitzers', () {
      final built = applyConstructions(galaxy.build('vesta'), [station('abcdef123456', 1)], galaxy, localOwner: 'me');
      expect(built.stations.map((s) => s.name), contains('Handelsposten von abcdef'));
    });
  });
}
