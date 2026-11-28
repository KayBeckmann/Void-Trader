import 'package:vt_content/vt_content.dart';

/// Ein Ziel mit sichtbarem Erfüllungsstatus (Roadmap UI-07).
class ObjectiveStatus {
  final String description;
  final bool isComplete;

  const ObjectiveStatus({required this.description, required this.isComplete});
}

/// Die Zielkarte für den aktuellen Akt (Konzept-Neustart 28.11.2026:
/// „Vom gestrandeten Siedler zum Void Trader“).
class JourneyObjectives {
  final String title;
  final List<ObjectiveStatus> objectives;

  const JourneyObjectives({required this.title, required this.objectives});
}

/// Aktueller Akt: der erste mit noch nicht erforschten Techs; nach allen
/// Techs bleibt Akt 3, bis das Schiff gestartet ist.
int currentAct(Set<TechId> researched) {
  for (final act in [1, 2, 3]) {
    final techs = techTree.values.where((t) => t.act == act);
    if (!techs.every((t) => researched.contains(t.id))) return act;
  }
  return 3;
}

/// Baut die Ziele des aktuellen Akts aus dem Spielstand. Reine Funktion
/// ohne Abhängigkeit vom Spiel — testbar mit Beispielwerten.
JourneyObjectives buildJourneyObjectives({
  required Set<TechId> researched,
  required int questsCompleted,
  required bool foodEverHarvested,
  required bool shipAssembled,
  required bool launched,
  required List<TechId> readyToResearch,
}) {
  if (launched) {
    return const JourneyObjectives(
      title: 'Void Trader',
      objectives: [
        ObjectiveStatus(description: 'Abgehoben — das All wartet (M: Systemkarte)', isComplete: true),
      ],
    );
  }

  final act = currentAct(researched);
  final actTechs = techTree.values.where((t) => t.act == act).toList();
  final doneInAct = actTechs.where((t) => researched.contains(t.id)).length;
  final ready = readyToResearch.isEmpty
      ? null
      : ObjectiveStatus(
          description: 'Am Terminal erforschbar: ${techFor(readyToResearch.first).name}',
          isComplete: false,
        );

  final List<ObjectiveStatus> objectives;
  final String title;
  switch (act) {
    case 1:
      title = 'Akt 1 · Ankommen';
      objectives = [
        ObjectiveStatus(
          description: 'Erledige einen Auftrag (Auftragsbrett an der Plaza)',
          isComplete: questsCompleted >= 1,
        ),
        ObjectiveStatus(
          description: 'Erforsche die Werkbank am Terminal',
          isComplete: researched.contains(TechId.workbench),
        ),
        ObjectiveStatus(description: 'Ernte auf dem Dorfacker', isComplete: foodEverHarvested),
        ObjectiveStatus(
          description: 'Techs aus Akt 1: $doneInAct/${actTechs.length}',
          isComplete: doneInAct == actTechs.length,
        ),
      ];
    case 2:
      title = 'Akt 2 · Aufbauen';
      objectives = [
        ObjectiveStatus(
          description: 'Schmelze Metall (Tech: Schmelzofen)',
          isComplete: researched.contains(TechId.smelting),
        ),
        ObjectiveStatus(
          description: 'Bring Strom ins Dorf (Tech: Energietechnik)',
          isComplete: researched.contains(TechId.energy),
        ),
        ObjectiveStatus(
          description: 'Baue Schaltkreise (Tech: Elektronik)',
          isComplete: researched.contains(TechId.electronics),
        ),
        ObjectiveStatus(
          description: 'Techs aus Akt 2: $doneInAct/${actTechs.length}',
          isComplete: doneInAct == actTechs.length,
        ),
      ];
    default:
      title = 'Akt 3 · Abheben';
      objectives = [
        ObjectiveStatus(
          description: 'Errichte eine Werft (Tech: Werft)',
          isComplete: researched.contains(TechId.shipyard),
        ),
        ObjectiveStatus(
          description: 'Erforsche die Startfreigabe',
          isComplete: researched.contains(TechId.launchClearance),
        ),
        ObjectiveStatus(description: 'Montiere dein Schiff in der Werft', isComplete: shipAssembled),
        const ObjectiveStatus(description: 'Starte vom eigenen Landepad', isComplete: false),
      ];
  }
  return JourneyObjectives(title: title, objectives: [...objectives, ?ready]);
}
