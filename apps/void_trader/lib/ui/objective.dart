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

/// Aktueller Akt = Ausbaustufe des Forschungsterminals (Feedback
/// 28.11.2026: Forschung hängt an der Infrastruktur).
int currentAct(int labLevel) => labLevel.clamp(1, 3);

/// Baut die Ziele des aktuellen Akts aus dem Spielstand. Reine Funktion
/// ohne Abhängigkeit vom Spiel — testbar mit Beispielwerten.
JourneyObjectives buildJourneyObjectives({
  required Set<TechId> researched,
  required int labLevel,
  required int questsCompleted,
  required bool foodEverHarvested,
  required bool storedInStorage,
  required Set<BuildingType> built,
  required int droneCount,
  required int droneDeliveries,
  required bool shipAssembled,
  required bool launched,
  required List<TechId> readyToResearch,
  int colonies = 0,
}) {
  if (launched) {
    return JourneyObjectives(
      title: 'Void Trader',
      objectives: [
        const ObjectiveStatus(description: 'Abgehoben — dein Schiff startet vom eigenen Landepad', isComplete: true),
        // Roadmap Kolonie 19.12.2026: Kit an einer Allianz-Werft, Planet
        // per Scan [P] wählen, dort gründen.
        ObjectiveStatus(
          description: colonies > 0 ? 'Eigene Kolonie gegründet' : 'Gründe eine Kolonie: Kit an einer Allianz-Werft, Planet scannen [P]',
          isComplete: colonies > 0,
        ),
      ],
    );
  }

  final act = currentAct(labLevel);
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
          description: 'Bau eine Werkbank und bring Material ins Lager',
          isComplete: built.contains(BuildingType.workbench) && storedInStorage,
        ),
        ObjectiveStatus(description: 'Ernte auf dem Dorfacker', isComplete: foodEverHarvested),
        ObjectiveStatus(
          description: 'Schmelzofen und Generator bauen',
          isComplete: built.contains(BuildingType.smelter) && built.contains(BuildingType.generator),
        ),
        ObjectiveStatus(description: 'Terminal zum Labor ausbauen (Strom + Material)', isComplete: labLevel >= 2),
      ];
    case 2:
      title = 'Akt 2 · Aufbauen';
      objectives = [
        ObjectiveStatus(
          description: 'Baue Schaltkreise (Tech: Elektronik)',
          isComplete: researched.contains(TechId.electronics),
        ),
        ObjectiveStatus(description: 'Drohnenhub bauen und eine Drohne starten', isComplete: droneCount > 0),
        ObjectiveStatus(
          description: 'Drohnen liefern ins Lager: ${droneDeliveries.clamp(0, 20)}/20',
          isComplete: droneDeliveries >= 20,
        ),
        ObjectiveStatus(
          description: 'Techs aus Akt 2: $doneInAct/${actTechs.length}',
          isComplete: doneInAct == actTechs.length,
        ),
        ObjectiveStatus(description: 'Labor zum Forschungszentrum ausbauen', isComplete: labLevel >= 3),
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
