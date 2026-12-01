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
}
