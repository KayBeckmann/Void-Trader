import 'package:test/test.dart';
import 'package:vt_content/vt_content.dart';

void main() {
  test('alte Spielstände: keine freien Skills, Wissen liefert getrennte Punkte', () {
    final old = {'researched': TechId.values.take(8).map((t) => t.name).toList(), 'points': 7};
    final state = ResearchState.fromJson({
      ...old,
      'skills': ['unknown', 'survey', 'analysis', 'analysis'],
    });
    expect(state.toJson()['skills'], ['analysis']);
    expect(state.toJson()['points'], 7);
    expect(ResearchState.fromJson(old).toJson()['skills'], isEmpty);
  });
  test('Folgeskills, verfügbare Punkte und kein doppelter Abzug', () {
    final state = ResearchState()..unlockAll();
    expect(state.learn(SkillId.pilot), isFalse);
    final before = state.skillPoints;
    for (final skill in SkillId.values) {
      expect(state.learn(skill), isTrue, reason: skill.name);
      expect(state.learn(skill), isFalse);
    }
    final loaded = ResearchState.fromJson(state.toJson());
    expect(loaded.skillPoints, before - SkillId.values.length);
    expect(SkillId.values.every(loaded.knows), isTrue);
    final fresh = ResearchState();
    expect(fresh.learn(SkillId.negotiation), isFalse);
    expect(fresh.skillPoints, 0);
  });
}
