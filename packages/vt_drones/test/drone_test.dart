import 'package:test/test.dart';
import 'package:vt_core/vt_core.dart';
import 'package:vt_drones/vt_drones.dart';

/// Kleine Testwelt: eine Reihe Erzkacheln, ein Lager, schaltbarer Strom.
class FakeWorld implements DroneWorld {
  bool powered = true;
  final Set<DroneTile> ore;
  DroneTile? storage;
  int storageSpace;
  final Inventory stored = Inventory();

  FakeWorld({required this.ore, this.storage = (x: 0, y: 3), this.storageSpace = 100});

  @override
  double hubPower(Drone drone) => powered ? 1 : 0;

  @override
  DroneTile? findTarget(Drone drone) => ore.isEmpty ? null : ore.first;

  @override
  Map<Resource, int> work(Drone drone, DroneTile target) =>
      ore.remove(target) ? {Resource.ore: 1} : const {};

  @override
  DroneTile? findDropOff(Drone drone) => storageSpace > 0 ? storage : null;

  @override
  int deposit(Drone drone, DroneTile at, Resource resource, int amount) {
    final accepted = amount.clamp(0, storageSpace);
    storageSpace -= accepted;
    stored.add(resource, accepted);
    return accepted;
  }
}

Drone newDrone() => Drone(id: 1, hub: (x: 0, y: 0, z: 0), homeX: 1, homeY: 1);

void run(Drone drone, DroneWorld world, double seconds, {double step = 0.1}) {
  for (var t = 0.0; t < seconds; t += step) {
    drone.tick(step, world);
  }
}

void main() {
  group('Drone', () {
    test('startet am Hub, voll geladen und ohne Ladung', () {
      final drone = newDrone();
      expect(drone.atHome, isTrue);
      expect(drone.energy, 1.0);
      expect(drone.isCarrying, isFalse);
      expect(drone.state, DroneState.idle);
    });

    test('fliegt zum Erz, baut ab und bringt den Ertrag ins Lager', () {
      final world = FakeWorld(ore: {(x: 6, y: 1), (x: 7, y: 1)});
      final drone = newDrone();
      drone.tick(0.1, world);
      expect(drone.state, DroneState.toTarget);
      expect(drone.target, (x: 6, y: 1));

      run(drone, world, 30);
      expect(world.ore, isEmpty);
      expect(world.stored.count(Resource.ore), 2);
      expect(drone.isCarrying, isFalse);
    });

    test('bewegt sich sichtbar statt zu springen', () {
      final world = FakeWorld(ore: {(x: 11, y: 1)});
      final drone = newDrone();
      drone.tick(0.1, world);
      drone.tick(1, world);
      expect(drone.x, greaterThan(1));
      expect(drone.x, lessThan(11.5));
    });

    test('ohne Strom bleibt die Drohne am Hub und meldet das', () {
      final world = FakeWorld(ore: {(x: 3, y: 1)})..powered = false;
      final drone = newDrone();
      run(drone, world, 5);
      expect(drone.atHome, isTrue);
      expect(drone.problem, DroneProblem.noPower);
      expect(world.ore, hasLength(1));
    });

    test('ohne Arbeit wartet sie mit Hinweis', () {
      final world = FakeWorld(ore: {});
      final drone = newDrone();
      run(drone, world, 1);
      expect(drone.problem, DroneProblem.noTarget);
      expect(drone.state, DroneState.idle);
    });

    test('ohne Lager behält sie die Ladung und meldet das', () {
      final world = FakeWorld(ore: {(x: 3, y: 1)}, storage: null);
      final drone = newDrone();
      run(drone, world, 10);
      expect(drone.cargo.count(Resource.ore), 1);
      expect(drone.problem, DroneProblem.noStorage);

      world.storage = (x: 0, y: 3);
      run(drone, world, 10);
      expect(world.stored.count(Resource.ore), 1);
      expect(drone.isCarrying, isFalse);
    });

    test('mit wenig Energie fliegt sie zum Laden heim', () {
      final world = FakeWorld(ore: {for (var i = 0; i < 20; i++) (x: 4 + i, y: 1)});
      final drone = newDrone()..energy = Drone.lowEnergy - 0.01;
      run(drone, world, 40);
      expect(drone.energy, greaterThan(Drone.lowEnergy));
      expect(world.stored.count(Resource.ore), greaterThan(0));
    });

    test('Auftragswechsel bricht die Arbeit ab und schickt sie heim', () {
      final world = FakeWorld(ore: {(x: 10, y: 1)});
      final drone = newDrone();
      run(drone, world, 1);
      drone.assignJob(DroneJob.lumber);
      expect(drone.job, DroneJob.lumber);
      expect(drone.state, DroneState.toHub);
      expect(drone.target, isNull);
    });

    test('übersteht toJson/fromJson mit Ladung und Auftrag', () {
      final drone = newDrone()
        ..job = DroneJob.farm
        ..x = 4.5
        ..energy = 0.6
        ..cargo.add(Resource.food, 3);
      final restored = Drone.fromJson(drone.toJson());
      expect(restored.id, 1);
      expect(restored.hub, (x: 0, y: 0, z: 0));
      expect(restored.job, DroneJob.farm);
      expect(restored.x, 4.5);
      expect(restored.energy, closeTo(0.6, 1e-9));
      expect(restored.cargo.count(Resource.food), 3);
    });
  });
}
