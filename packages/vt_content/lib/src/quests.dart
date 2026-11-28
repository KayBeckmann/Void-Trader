import 'package:vt_core/vt_core.dart';

/// Ein Auftrag eines Dorfbewohners (Konzept-Neustart 28.11.2026): bring
/// mir [wants], dafür gibt es Credits, Proben und/oder Forschungspunkte.
/// [giverId] ist die id eines Bewohners aus vt_world (`villagers`).
class QuestDefinition {
  final String id;
  final String giverId;
  final String title;
  final String request;
  final String thanks;
  final Map<Resource, int> wants;
  final int rewardCredits;
  final int rewardSamples;
  final int rewardPoints;

  const QuestDefinition({
    required this.id,
    required this.giverId,
    required this.title,
    required this.request,
    required this.thanks,
    required this.wants,
    this.rewardCredits = 0,
    this.rewardSamples = 0,
    this.rewardPoints = 0,
  });
}

/// Aufträge je Bewohner in fester Reihenfolge. Der nächste erscheint erst
/// am Tag nach dem vorherigen.
const Map<String, List<QuestDefinition>> questChains = {
  'mara': [
    QuestDefinition(
      id: 'mara_1',
      giverId: 'mara',
      title: 'Feuerholz',
      request: 'Die Nächte sind kalt. Bringst du mir 3 Holz?',
      thanks: 'Danke! So fängt man hier an.',
      wants: {Resource.wood: 3},
      rewardCredits: 15,
      rewardSamples: 1,
    ),
    QuestDefinition(
      id: 'mara_2',
      giverId: 'mara',
      title: 'Steine für den Brunnen',
      request: 'Der Brunnenrand bröckelt. 6 Stein würden helfen.',
      thanks: 'Der Brunnen hält wieder ein paar Jahre.',
      wants: {Resource.stone: 6},
      rewardCredits: 20,
    ),
    QuestDefinition(
      id: 'mara_3',
      giverId: 'mara',
      title: 'Vorrat für schlechte Zeiten',
      request: 'Wir müssen Vorräte anlegen. Bring 6 Nahrung.',
      thanks: 'Jetzt können wir ruhiger schlafen.',
      wants: {Resource.food: 6},
      rewardCredits: 40,
      rewardSamples: 2,
    ),
    QuestDefinition(
      id: 'mara_4',
      giverId: 'mara',
      title: 'Ein Zeichen setzen',
      request: 'Ein neues Dorftor aus 4 Bauteilen — zeigen wir, dass wir bleiben.',
      thanks: 'Hollow Meadow wächst. Dank dir.',
      wants: {Resource.component: 4},
      rewardCredits: 60,
    ),
  ],
  'ingrid': [
    QuestDefinition(
      id: 'ingrid_1',
      giverId: 'ingrid',
      title: 'Erste Proben',
      request: 'Bring mir 2 Proben, dann kalibriere ich das Terminal für dich.',
      thanks: 'Faszinierend. Das Terminal kennt dich jetzt.',
      wants: {Resource.sample: 2},
      rewardPoints: 3,
    ),
    QuestDefinition(
      id: 'ingrid_2',
      giverId: 'ingrid',
      title: 'Erzanalyse',
      request: 'Ich brauche 4 Erz für eine Spektralanalyse.',
      thanks: 'Kupfer und Eisen — gut zu wissen.',
      wants: {Resource.ore: 4},
      rewardCredits: 20,
      rewardPoints: 2,
    ),
    QuestDefinition(
      id: 'ingrid_3',
      giverId: 'ingrid',
      title: 'Reines Metall',
      request: 'Für meine Versuche brauche ich 2 Metallbarren.',
      thanks: 'Sauber geschmolzen. Hier, ein paar Erkenntnisse für dich.',
      wants: {Resource.ingot: 2},
      rewardPoints: 4,
    ),
    QuestDefinition(
      id: 'ingrid_4',
      giverId: 'ingrid',
      title: 'Rechenkraft',
      request: '2 Schaltkreise, und ich baue das Terminal aus.',
      thanks: 'Das Terminal rechnet jetzt doppelt so schnell.',
      wants: {Resource.circuit: 2},
      rewardPoints: 6,
    ),
  ],
  'okan': [
    QuestDefinition(
      id: 'okan_1',
      giverId: 'okan',
      title: 'Amboss-Sockel',
      request: 'Mein Amboss wackelt. 4 Stein, dann steht er wieder.',
      thanks: 'Na also. Komm vorbei, wenn du Arbeit suchst.',
      wants: {Resource.stone: 4},
      rewardCredits: 15,
    ),
    QuestDefinition(
      id: 'okan_2',
      giverId: 'okan',
      title: 'Ersatzteile',
      request: 'Ich brauche 2 Bauteile für die Pumpe am Brunnen.',
      thanks: 'Saubere Arbeit, die Teile.',
      wants: {Resource.component: 2},
      rewardCredits: 30,
    ),
    QuestDefinition(
      id: 'okan_3',
      giverId: 'okan',
      title: 'Schmiedeeisen',
      request: '4 Metallbarren — dann schmiede ich neue Werkzeuge fürs Dorf.',
      thanks: 'Damit kommen wir durch den Winter.',
      wants: {Resource.ingot: 4},
      rewardCredits: 50,
    ),
    QuestDefinition(
      id: 'okan_4',
      giverId: 'okan',
      title: 'Großauftrag',
      request: 'Die Händler vom Außenposten wollen 6 Bauteile.',
      thanks: 'Der Auftrag ist gerettet. Deine Hälfte.',
      wants: {Resource.component: 6},
      rewardCredits: 80,
    ),
  ],
  'lio': [
    QuestDefinition(
      id: 'lio_1',
      giverId: 'lio',
      title: 'Zaunlatten',
      request: 'Die Rehe fressen mir die Felder leer. 5 Holz für den Zaun?',
      thanks: 'Jetzt bleibt die Ernte, wo sie hingehört.',
      wants: {Resource.wood: 5},
      rewardCredits: 15,
      rewardSamples: 1,
    ),
    QuestDefinition(
      id: 'lio_2',
      giverId: 'lio',
      title: 'Saatgutreserve',
      request: 'Gib mir 4 Nahrung zurück — ich ziehe daraus neues Saatgut.',
      thanks: 'Nächstes Jahr wird es mehr.',
      wants: {Resource.food: 4},
      rewardCredits: 25,
      rewardSamples: 1,
    ),
    QuestDefinition(
      id: 'lio_3',
      giverId: 'lio',
      title: 'Erntefest',
      request: 'Für das Erntefest brauchen wir 8 Nahrung.',
      thanks: 'Das ganze Dorf feiert — und redet über dich.',
      wants: {Resource.food: 8},
      rewardCredits: 40,
    ),
  ],
  'tamsin': [
    QuestDefinition(
      id: 'tamsin_1',
      giverId: 'tamsin',
      title: 'Kisten bauen',
      request: 'Ich brauche 6 Holz für neue Transportkisten.',
      thanks: 'Gutes Holz. Ich merke mir das.',
      wants: {Resource.wood: 6},
      rewardCredits: 20,
    ),
    QuestDefinition(
      id: 'tamsin_2',
      giverId: 'tamsin',
      title: 'Erz für die Karawane',
      request: '5 Erz, und die Karawane fährt pünktlich.',
      thanks: 'Pünktlich wie nie.',
      wants: {Resource.ore: 5},
      rewardCredits: 35,
    ),
    QuestDefinition(
      id: 'tamsin_3',
      giverId: 'tamsin',
      title: 'Barren gegen Bares',
      request: '3 Metallbarren bringen auf dem Außenposten gutes Geld.',
      thanks: 'Wir sollten öfter Geschäfte machen.',
      wants: {Resource.ingot: 3},
      rewardCredits: 50,
    ),
  ],
  'bram': [
    QuestDefinition(
      id: 'bram_1',
      giverId: 'bram',
      title: 'Grubenholz',
      request: 'Ohne Stützbalken grabe ich nicht tiefer. 4 Holz?',
      thanks: 'Hier, das lag im Geröll — vielleicht kann Ingrid was damit.',
      wants: {Resource.wood: 4},
      rewardCredits: 15,
      rewardSamples: 2,
    ),
    QuestDefinition(
      id: 'bram_2',
      giverId: 'bram',
      title: 'Werkzeugbruch',
      request: 'Meine Spitzhacke ist hin. 2 Bauteile für eine neue?',
      thanks: 'Die hält. Ein paar Gesteinsproben für dich.',
      wants: {Resource.component: 2},
      rewardCredits: 25,
      rewardSamples: 2,
    ),
    QuestDefinition(
      id: 'bram_3',
      giverId: 'bram',
      title: 'Proviant',
      request: 'Lange Schichten machen hungrig. 4 Nahrung?',
      thanks: 'Unten habe ich was Seltsames gefunden. Nimm.',
      wants: {Resource.food: 4},
      rewardCredits: 20,
      rewardSamples: 3,
    ),
  ],
  'jun': [
    QuestDefinition(
      id: 'jun_1',
      giverId: 'jun',
      title: 'Bordcomputer bergen',
      request: 'Mit 3 Bauteilen öffne ich die Avionik deines Wracks.',
      thanks: 'Die Datenkerne leben noch. Das Terminal wird sich freuen.',
      wants: {Resource.component: 3},
      rewardCredits: 30,
      rewardPoints: 3,
    ),
    QuestDefinition(
      id: 'jun_2',
      giverId: 'jun',
      title: 'Neue Schaltkreise',
      request: '3 Schaltkreise — dann rekonstruiere ich die Sternkarten.',
      thanks: 'Die Route zum Außenposten ist gesichert.',
      wants: {Resource.circuit: 3},
      rewardCredits: 60,
    ),
    QuestDefinition(
      id: 'jun_3',
      giverId: 'jun',
      title: 'Probelauf',
      request: 'Für einen Triebwerkstest brauche ich 10 Treibstoff.',
      thanks: 'Hörst du das? So klingt Freiheit.',
      wants: {Resource.fuel: 10},
      rewardCredits: 50,
    ),
  ],
  'ruben': [
    QuestDefinition(
      id: 'ruben_1',
      giverId: 'ruben',
      title: 'Wachturm',
      request: '6 Stein für den Wachposten am Nordweg.',
      thanks: 'Jetzt sehe ich, wer kommt.',
      wants: {Resource.stone: 6},
      rewardCredits: 20,
    ),
    QuestDefinition(
      id: 'ruben_2',
      giverId: 'ruben',
      title: 'Nachtwache',
      request: 'Wer Wache schiebt, braucht Proviant. 4 Nahrung?',
      thanks: 'Ruhige Nacht. Dank dir.',
      wants: {Resource.food: 4},
      rewardCredits: 20,
    ),
  ],
};

/// Ergebnis eines Abgabeversuchs.
enum QuestTurnIn { completed, missingItems, noQuest }

/// Fortschritt in allen Auftragsketten.
class QuestLog {
  final Map<String, int> _nextIndex = {};
  final Map<String, int> _availableFromDay = {};
  int completedCount = 0;

  /// Ansehen im Dorf: steigt mit jedem erledigten Auftrag.
  int reputation = 0;

  /// Der aktuell offene Auftrag von [giverId] am Tag [day], oder `null`
  /// (Kette fertig oder nächster Auftrag erst morgen).
  QuestDefinition? currentFor(String giverId, int day) {
    final chain = questChains[giverId];
    if (chain == null) return null;
    final index = _nextIndex[giverId] ?? 0;
    if (index >= chain.length) return null;
    if (day < (_availableFromDay[giverId] ?? 0)) return null;
    return chain[index];
  }

  /// Alle gerade offenen Aufträge (für das Auftragsbrett).
  List<QuestDefinition> openQuests(int day) => [
    for (final giver in questChains.keys) ?currentFor(giver, day),
  ];

  /// Gibt den offenen Auftrag von [giverId] ab, falls [inventory] alles
  /// Gewünschte enthält: zieht es ab und zahlt Credits und Proben aus.
  /// Forschungspunkte ([QuestDefinition.rewardPoints]) bucht die
  /// Spielschicht, weil sie im Forschungsstand liegen.
  QuestTurnIn turnIn(String giverId, int day, Inventory inventory) {
    final quest = currentFor(giverId, day);
    if (quest == null) return QuestTurnIn.noQuest;
    if (!inventory.hasAll(quest.wants)) return QuestTurnIn.missingItems;
    inventory.removeAll(quest.wants);
    inventory.add(Resource.credits, quest.rewardCredits);
    inventory.add(Resource.sample, quest.rewardSamples);
    _nextIndex[giverId] = (_nextIndex[giverId] ?? 0) + 1;
    _availableFromDay[giverId] = day + 1;
    completedCount++;
    reputation++;
    return QuestTurnIn.completed;
  }

  int completedFor(String giverId) => _nextIndex[giverId] ?? 0;

  /// Spielstand.
  Map<String, Object> toJson() => {
    'next': Map<String, int>.of(_nextIndex),
    'availableFrom': Map<String, int>.of(_availableFromDay),
    'completed': completedCount,
    'reputation': reputation,
  };

  static QuestLog fromJson(Map<String, dynamic> json) {
    final log = QuestLog()
      ..completedCount = (json['completed'] as num?)?.toInt() ?? 0
      ..reputation = (json['reputation'] as num?)?.toInt() ?? 0;
    (json['next'] as Map? ?? const {}).forEach((key, value) => log._nextIndex[key as String] = (value as num).toInt());
    (json['availableFrom'] as Map? ?? const {})
        .forEach((key, value) => log._availableFromDay[key as String] = (value as num).toInt());
    return log;
  }
}
