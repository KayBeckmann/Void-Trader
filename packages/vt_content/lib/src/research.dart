import 'building.dart';
import 'skills.dart';
import 'tech_tree.dart';

/// Wie weit eine Technologie von der Erforschung entfernt ist.
enum TechStatus {
  /// Mindestens eine Voraussetzung fehlt noch.
  locked,

  /// Voraussetzungen erfüllt, aber das Forschungsterminal ist noch nicht
  /// weit genug ausgebaut (siehe [labStages]).
  needsLab,

  /// Voraussetzungen erfüllt, aber der Meilenstein fehlt.
  needsMilestone,

  /// Meilenstein erfüllt, aber zu wenig Forschungspunkte.
  needsPoints,

  /// Kann jetzt am Terminal erforscht werden.
  ready,

  /// Bereits erforscht.
  researched,
}

/// Forschungsstand des Spielers (Konzept-Neustart 28.11.2026,
/// Mischmodell): Forschungspunkte aus Proben plus Meilensteine aus Taten.
/// Reines Dart ohne Spielbezug — die Spielschicht meldet Taten über
/// [record] und ruft [research] am Terminal auf.
class ResearchState {
  final Set<TechId> _researched = {};
  final Map<StatId, int> _stats = {};

  /// Meilensteine, die schon einmal als erreicht gemeldet wurden (für die
  /// einmalige „Erkenntnis“-Meldung, siehe [record]).
  final Set<TechId> _announcedMilestones = {};

  int points = 0;
  int _analysisRemainder = 0;

  int sampleValue(int count) => count + (knows(SkillId.analysis) ? (_analysisRemainder + count) ~/ 4 : 0);

  int creditSamples(int count) {
    if (count <= 0) return 0;
    final value = sampleValue(count);
    if (knows(SkillId.analysis)) _analysisRemainder = (_analysisRemainder + count) % 4;
    points += value;
    return value;
  }

  int marketBonus(int total) => knows(SkillId.negotiation) ? total ~/ 10 : 0;

  static const technologiesPerSkill = 4;
  final Set<SkillId> _learned = {};
  int get skillPoints => _researched.length ~/ technologiesPerSkill - _learned.length;
  bool knows(SkillId skill) => _learned.contains(skill);
  bool canLearn(SkillId skill) => skillPoints > 0 && !knows(skill) && skill.requires.every(knows);

  bool learn(SkillId skill) => canLearn(skill) && _learned.add(skill);

  /// Ausbaustufe des Forschungsterminals (1 bis [maxLabLevel]).
  int labLevel = 1;

  Set<TechId> get researched => Set.unmodifiable(_researched);

  int stat(StatId id) => _stats[id] ?? 0;

  /// Zählt eine Tat. Liefert die Technologien, deren Meilenstein dadurch
  /// erstmals erreicht wurde — die Spielschicht macht daraus eine Meldung
  /// und schreibt einen Bonus-Forschungspunkt gut ([milestoneBonusPoints]).
  List<TechId> record(StatId id, [int amount = 1]) {
    if (amount <= 0) return const [];
    _stats[id] = stat(id) + amount;
    final reached = <TechId>[];
    for (final tech in techTree.values) {
      if (tech.milestone.stat != id) continue;
      if (_researched.contains(tech.id) || _announcedMilestones.contains(tech.id)) continue;
      if (milestoneMet(tech.id)) {
        _announcedMilestones.add(tech.id);
        reached.add(tech.id);
      }
    }
    points += reached.length * milestoneBonusPoints;
    return reached;
  }

  /// Forschungspunkte, die ein erstmals erreichter Meilenstein einbringt
  /// („Erkenntnis“).
  static const int milestoneBonusPoints = 1;

  bool isResearched(TechId id) => _researched.contains(id);

  bool prerequisitesMet(TechId id) => techFor(id).prerequisites.every(_researched.contains);

  bool milestoneMet(TechId id) {
    final milestone = techFor(id).milestone;
    return stat(milestone.stat) >= milestone.target;
  }

  TechStatus status(TechId id) {
    if (_researched.contains(id)) return TechStatus.researched;
    if (!prerequisitesMet(id)) return TechStatus.locked;
    if (labLevel < techFor(id).labLevel) return TechStatus.needsLab;
    if (!milestoneMet(id)) return TechStatus.needsMilestone;
    if (points < techFor(id).researchCost) return TechStatus.needsPoints;
    return TechStatus.ready;
  }

  /// Erforscht [id], falls [status] `ready` ist, und zieht die Kosten ab.
  bool research(TechId id) {
    if (status(id) != TechStatus.ready) return false;
    points -= techFor(id).researchCost;
    _researched.add(id);
    return true;
  }

  /// Ob [type] gebaut werden darf: entweder ohne Forschung baubar oder
  /// durch eine erforschte Tech freigeschaltet.
  bool isBuildingUnlocked(BuildingType type) {
    final tech = techUnlockingBuilding(type);
    return tech == null || _researched.contains(tech);
  }

  bool isRecipeUnlocked(String recipeId) {
    final tech = techUnlockingRecipe(recipeId);
    return tech == null || _researched.contains(tech);
  }

  /// Ob das Schiffsmodul [moduleId] arbeitet: ohne Forschung oder durch
  /// eine erforschte Tech freigeschaltet.
  bool isModuleUnlocked(String moduleId) {
    final tech = techUnlockingModule(moduleId);
    return tech == null || _researched.contains(tech);
  }

  /// Schreibt [id] samt den Modul-Techs davor ohne Kosten gut — für ältere
  /// Spielstände, deren Sprungantrieb schon vor der Antriebsforschung
  /// gekauft wurde.
  void grantModuleTech(TechId id) {
    if (!_researched.add(id)) return;
    for (final pre in techFor(id).prerequisites) {
      if (techFor(pre).unlocksModules.isNotEmpty) grantModuleTech(pre);
    }
  }

  bool hasEffect(TechEffect effect) =>
      _researched.any((id) => techFor(id).effects.contains(effect));

  /// Spielstand: Punkte, erforschte Techs, Zähler und gemeldete Meilensteine.
  Map<String, Object> toJson() => {
    'points': points,
    'analysisRemainder': _analysisRemainder,
    'skills': [for (final skill in _learned) skill.name],
    'labLevel': labLevel,
    'researched': [for (final id in _researched) id.name],
    'stats': {for (final entry in _stats.entries) entry.key.name: entry.value},
    'announced': [for (final id in _announcedMilestones) id.name],
  };

  /// Gegenstück zu [toJson]; unbekannte Namen (ältere Spielstände) werden
  /// übersprungen.
  static ResearchState fromJson(Map<String, dynamic> json) {
    final state = ResearchState()
      ..points = (json['points'] as num?)?.toInt() ?? 0
      ..labLevel = ((json['labLevel'] as num?)?.toInt() ?? 1).clamp(1, maxLabLevel);
    for (final name in (json['researched'] as List? ?? const [])) {
      final id = TechId.values.where((t) => t.name == name).firstOrNull;
      if (id != null) state._researched.add(id);
    }
    for (final name in (json['announced'] as List? ?? const [])) {
      final id = TechId.values.where((t) => t.name == name).firstOrNull;
      if (id != null) state._announcedMilestones.add(id);
    }
    final skills = json['skills'];
    if (skills is List) {
      for (final skill in SkillId.values) {
        if (skills.contains(skill.name)) state.learn(skill);
      }
    }
    final remainder = json['analysisRemainder'];
    if (state.knows(SkillId.analysis) && remainder is int && remainder >= 0 && remainder < 4) {
      state._analysisRemainder = remainder;
    }
    final stats = json['stats'] as Map? ?? const {};
    for (final entry in stats.entries) {
      final id = StatId.values.where((s) => s.name == entry.key).firstOrNull;
      if (id != null) state._stats[id] = (entry.value as num).toInt();
    }
    return state;
  }

  /// Schaltet alles frei — für Tests und den Entwicklermodus.
  void unlockAll() {
    _researched.addAll(TechId.values);
    labLevel = maxLabLevel;
  }
}
