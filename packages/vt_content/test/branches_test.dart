import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';

void main() {
  test('Hof und Werkstatt liefern echte Vorleistungen, keine neue Startpflicht', () {
    final names = TechId.values.map((t) => t.name);
    expect(names, containsAll(['gripper', 'conveyor', 'spectrum', 'orbitalFarming', 'shieldGrid', 'compositeArmor', 'fireControl']));
    TechId id(String name) => TechId.values.byName(name);
    final state = ResearchState()..labLevel = maxLabLevel;
    for (final stat in StatId.values) {
      state.record(stat, 200);
    }
    state.points = 1000;
    for (final tech in TechId.values.take(TechId.launchClearance.index + 1)) {
      expect(state.research(tech), isTrue, reason: tech.name);
    }
    expect(state.isResearched(TechId.launchClearance), isTrue);
    final balance = state.points;
    expect(state.research(id('conveyor')), isFalse);
    expect(state.points, balance);
    expect(state.research(id('gripper')), isTrue);
    expect(state.research(id('conveyor')), isFalse, reason: 'Werkhöfe fehlen');
    expect(state.research(id('workYard')), isTrue);
    expect(state.research(id('conveyor')), isTrue);
    expect(state.status(id('orbitalFarming')), TechStatus.locked);
    for (final tech in TechId.values) {
      if (!state.isResearched(tech)) expect(state.research(tech), isTrue, reason: tech.name);
    }
    expect(ResearchState.fromJson(state.toJson()).researched, TechId.values.toSet());
  });
  test('Jede Voraussetzung sperrt einzeln, jeder Zweig hat Querpfade', () {
    final targets = <TechBranch>{};
    for (final t in techTree.values) {
      for (final missing in t.prerequisites) {
        final state = ResearchState.fromJson({
          'researched': [
            for (final p in t.prerequisites)
              if (p != missing) p.name,
          ],
        });
        expect(state.status(t.id), TechStatus.locked, reason: '${t.id} ohne $missing');
        if (techFor(missing).branch != t.branch) targets.add(t.branch);
      }
    }
    expect(targets, TechBranch.values.toSet());
  });
}
