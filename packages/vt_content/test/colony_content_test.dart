import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';

/// Kolonie-Inhalte (Roadmap Kolonie 19.12.2026).
void main() {
  test('Passagiermodule sitzen im Frachtslot und geben Kojen', () {
    for (final id in ['cabin_s1', 'cabin_m1']) {
      final module = moduleById(id)!;
      expect(module.slot, SlotType.cargo);
      expect(module.berths, greaterThan(0));
      expect(module.cargo, 0);
    }
    final loadout = ShipLoadout.starter();
    final index = loadout.slots.indexOf('cargo_s1');
    loadout.slots[index] = 'cabin_s1';
    expect(loadout.stats.berths, 6);
    expect(loadout.stats.cargoCapacity, ShipLoadout.starter().stats.cargoCapacity - 25);
  });

  test('Handelsstationen, Agrarringe und Werften führen Passagiermodule', () {
    final cabin = moduleById('cabin_s1')!;
    for (final role in [StationRole.trade, StationRole.agri, StationRole.shipyard]) {
      expect(StationProfile(stationId: 'x', role: role, market: const StationMarket(sells: {}, buys: {}), fuelPrice: 1).sellsModule(cabin), isTrue, reason: role.name);
    }
    expect(StationProfile(stationId: 'x', role: StationRole.military, market: const StationMarket(sells: {}, buys: {}), fuelPrice: 1).sellsModule(cabin), isFalse);
  });

  test('Kolonie-Aufträge: jeder hat Menge, Text und Belohnung', () {
    expect(colonyTasks.map((t) => t.id).toSet(), hasLength(colonyTasks.length));
    for (final task in colonyTasks) {
      expect(task.amount, greaterThan(0));
      expect(task.request, isNotEmpty);
      expect(task.rewardCredits + task.rewardPoints, greaterThan(0));
      if (task.kind == ColonyTaskKind.build) expect(task.building, isNotNull);
      if (task.kind == ColonyTaskKind.deliver) expect(task.resource, isNotNull);
    }
  });

  test('Grundmodule des Kits überlappen sich nicht und lassen den Landeplatz frei', () {
    final tiles = <(int, int)>{};
    for (var dy = 0; dy < 3; dy++) {
      for (var dx = 0; dx < 3; dx++) {
        tiles.add((dx, dy));
      }
    }
    for (final module in ColonyBalance.modules) {
      final footprint = module.type.footprint;
      for (var dy = 0; dy < footprint.height; dy++) {
        for (var dx = 0; dx < footprint.width; dx++) {
          expect(tiles.add((module.dx + dx, module.dy + dy)), isTrue, reason: module.type.name);
        }
      }
    }
  });
}
