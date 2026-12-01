import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';

void main() {
  group('Modulkatalog', () {
    test('IDs sind eindeutig, Preise und Werte passen zur Art', () {
      final ids = shipModules.map((m) => m.id).toSet();
      expect(ids.length, shipModules.length);
      for (final module in shipModules) {
        expect(module.price, greaterThan(0), reason: module.id);
        switch (module.kind) {
          case ModuleKind.energyCore:
            expect(module.power, greaterThan(0), reason: module.id);
          case ModuleKind.engine:
            expect(module.maxSpeed, greaterThan(0), reason: module.id);
          case ModuleKind.cargoHold:
            expect(module.cargo, greaterThan(0), reason: module.id);
          case ModuleKind.radar:
            expect(module.radarRange, greaterThan(baseRadarRange), reason: module.id);
          case ModuleKind.miningLaser:
          case ModuleKind.gasCollector:
            expect(module.toolInterval, greaterThan(0), reason: module.id);
          case ModuleKind.jumpDrive:
            expect(module.jumpRange, greaterThan(0), reason: module.id);
            expect(module.jumpFuel, greaterThan(0), reason: module.id);
          default:
            break;
        }
        if (module.kind != ModuleKind.energyCore) expect(module.power, lessThanOrEqualTo(0), reason: module.id);
      }
    });

    test('höhere Stufen sind besser und teurer', () {
      final s1 = moduleById('mining_s1')!, s2 = moduleById('mining_s2')!;
      expect(s2.toolInterval, lessThan(s1.toolInterval));
      expect(s2.price, greaterThan(s1.price));
      expect(moduleById('radar_s2')!.radarDetail, greaterThan(moduleById('radar_s1')!.radarDetail));
    });

    test('es gibt kaufbare, herstellbare und nur auffindbare Module', () {
      expect(shipModules.any((m) => m.soldAt.isNotEmpty), isTrue);
      expect(shipModules.any((m) => m.craftable), isTrue);
      expect(shipModules.any((m) => m.soldAt.isEmpty && !m.craftable), isTrue);
    });

    test('label und summary sind lesbar', () {
      expect(moduleById('mining_s2')!.label, 'Bergbau-Laser S Mk II');
      expect(moduleById('cargo_s1')!.summary, '25 Fracht');
      expect(moduleById('radar_s1')!.summary, contains('1 Energie'));
    });
  });

  group('ShipLoadout', () {
    test('das Startschiff fliegt, hat Fracht, Radar, Laser, Schild, Bergbau-Laser und Energie übrig', () {
      final loadout = ShipLoadout.starter();
      final stats = loadout.stats;
      expect(loadout.hull.name, 'Pionier');
      expect(stats.powerFree, greaterThan(0));
      expect(stats.maxSpeed, 260);
      expect(stats.cargoCapacity, 50);
      expect(stats.radarRange, 1800);
      expect(stats.miningLaser?.id, 'mining_s1');
      expect(stats.gasCollector, isNull);
      expect(stats.weapons.single.id, 'laser_s1');
      expect(stats.shieldCapacity, 40);
    });

    test('Module passen nur in Slots gleichen Typs und gleicher oder größerer Größe', () {
      final loadout = ShipLoadout.starter();
      expect(loadout.installBlocker(moduleById('cargo_m1')!, 6), contains('Zu groß'));
      expect(loadout.installBlocker(moduleById('radar_s2')!, 6), contains('Passt nicht'));
      expect(loadout.installBlocker(moduleById('cargo_s2')!, 6), isNull);
      expect(loadout.slotFor(moduleById('gas_s1')!), 4, reason: 'einziger Werkzeug-Slot, belegt → tauschen');
      expect(loadout.slotFor(moduleById('cargo_m1')!), isNull);
    });

    test('einbauen ersetzt, ausbauen gibt zurück; Kern und Antrieb lassen sich nur tauschen', () {
      final loadout = ShipLoadout.starter();
      final replaced = loadout.install(moduleById('mining_s2')!, 4);
      expect(replaced?.id, 'mining_s1');
      expect(loadout.stats.miningLaser?.id, 'mining_s2');
      expect(loadout.remove(4)?.id, 'mining_s2');
      expect(loadout.stats.miningLaser, isNull);
      expect(loadout.removeBlocker(0), contains('Energiekern'));
      expect(loadout.removeBlocker(1), contains('Antrieb'));
      expect(() => loadout.remove(0), throwsStateError);
    });

    test('zu viel Verbrauch für den Energiekern wird abgelehnt', () {
      final loadout = ShipLoadout(hullId: 'pionier', slots: ['core_s1', 'engine_s2', null, null, 'mining_s2', null, 'cargo_s1', null, 'radar_s3']);
      // 3 + 3 + 3 = 9 von 14 Leistung.
      expect(loadout.stats.powerFree, 5);
      expect(loadout.installBlocker(moduleById('engine_m1')!, 1), isNotNull);
      final big = ShipLoadout(hullId: 'prospektor', slots: List.filled(hullById('prospektor')!.slots.length, null))
        ..slots[0] = 'core_s1'
        ..slots[1] = 'engine_m2'
        ..slots[9] = 'radar_s3'
        ..slots[2] = 'laser_s1';
      expect(big.installBlocker(moduleById('mining_m1')!, 3), contains('Energiekern zu schwach'));
    });

    test('Rumpfwechsel nimmt passende Module mit, der Rest bleibt übrig', () {
      final loadout = ShipLoadout.starter();
      final leftovers = loadout.changeHull(hullById('prospektor')!);
      expect(loadout.hull.id, 'prospektor');
      expect(loadout.stats.cargoCapacity, 50);
      expect(loadout.stats.miningLaser?.id, 'mining_s1');
      expect(leftovers, isEmpty);
      expect(loadout.hull.agility, lessThan(1));
      expect(loadout.stats.turnRate, lessThan(ShipLoadout.starter().stats.turnRate));

      final falke = ShipLoadout.starter();
      final rest = falke.changeHull(hullById('falke')!);
      expect(rest.map((m) => m.id), contains('cargo_s1'), reason: 'der Falke hat nur einen Frachtslot');
    });

    test('übersteht toJson/fromJson; unbekannte oder unpassende Module fallen weg', () {
      final loadout = ShipLoadout.starter()..install(moduleById('cargo_s2')!, 7);
      final restored = ShipLoadout.fromJson(loadout.toJson());
      expect(restored.slots, loadout.slots);
      final broken = ShipLoadout.fromJson({'hull': 'pionier', 'slots': ['gibt-es-nicht', 'cargo_s1']});
      expect(broken.slots[0], isNull);
      expect(broken.slots[1], isNull, reason: 'Frachtraum passt nicht in den Antriebsslot');
    });
  });

  group('Beute', () {
    test('jedes Beute-Modul gibt es; nur auffindbare Module stecken irgendwo in der Beute', () {
      for (final loot in siteLoot.values) {
        if (loot.moduleId != null) expect(moduleById(loot.moduleId!), isNotNull, reason: loot.moduleId);
      }
      final lootModules = siteLoot.values.map((l) => l.moduleId).toSet();
      // Stationen der Galaxie verkaufen nach Rolle (Roadmap Galaxie, Etappe 2).
      bool soldInGalaxy(ShipModule m) => StationRole.values.any((r) => stationProfileFor('x', role: r.name).sellsModule(m));
      for (final module in shipModules.where((m) => m.soldAt.isEmpty && !m.craftable && !soldInGalaxy(m))) {
        expect(lootModules, contains(module.id), reason: '${module.id} ist sonst nirgends zu bekommen');
      }
    });
  });

  group('Sprungantrieb (Galaxie, Etappe 4)', () {
    test('passt in den Werkzeugslot, Stufe II springt weiter und lädt schneller', () {
      final s1 = moduleById('jumpdrive_s1')!, m1 = moduleById('jumpdrive_m1')!;
      expect(s1.slot, SlotType.tool);
      expect(m1.jumpRange, greaterThan(s1.jumpRange));
      expect(m1.jumpCharge, lessThan(s1.jumpCharge));
      final loadout = ShipLoadout.starter();
      expect(loadout.stats.jumpDrive, isNull);
      loadout.slots[loadout.slots.indexOf('mining_s1')] = 'jumpdrive_s1';
      expect(loadout.stats.jumpDrive?.id, 'jumpdrive_s1');
    });

    test('Werften und Forschungsstationen verkaufen Sprungantriebe, Handelsstationen nicht', () {
      final drive = moduleById('jumpdrive_s1')!;
      expect(stationProfileFor('a', role: 'shipyard').sellsModule(drive), isTrue);
      expect(stationProfileFor('b', role: 'research').sellsModule(drive), isTrue);
      expect(stationProfileFor('c', role: 'trade').sellsModule(drive), isFalse);
      expect(stationProfileFor('d', role: 'research').sellsHull(hullById('kundschafter')!), isTrue);
    });
  });
}
