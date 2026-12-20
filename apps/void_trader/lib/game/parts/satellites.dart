part of '../void_trader_game.dart';

/// Werte der Erkundungssatelliten.
abstract final class SatelliteBalance {
  /// Hyperraum-Verkehr beim Start (ein Satellit ist klein).
  static const double launchTraffic = 0.3;

  /// Täglicher Verkehr eines funkenden Satelliten an seinem Ort.
  static const double relayTraffic = 0.1;
}

/// Erkundungssatelliten (Kays Entscheidung 20.12.2026): Mit der Forschung
/// „Erkundungssatelliten“ springt ein Satellit von der Galaxiekarte aus
/// selbst durch den Hyperraum in genau ein System. Dort deckt er Körper
/// für Körper auf, Planetenscans inklusive — nie alles zugleich und nicht
/// in Echtzeit (Fog of War). Er bleibt als Relais und kann abgeschossen
/// werden; dann friert sein Stand ein.
extension VoidTraderSatellites on VoidTraderGame {
  int get satellitesAboard => ship.cargo.count(Resource.satellite);

  bool get satellitesResearched => research.isResearched(TechId.satellites);

  /// Reichweite eines Satelliten von hier nach [target] (Lj): dichter
  /// Hyperraum auf der Strecke trägt weiter.
  double satelliteRangeTo(GalaxySystem target) => SatelliteNetwork.range * hyperspace.meanAlong(currentGalaxySystem, target).clamp(1.0, 1.5);

  /// Warum gerade kein Satellit nach [systemId] starten kann, oder `null`.
  String? satelliteBlocker(String systemId) {
    final target = galaxy.system(systemId);
    if (target == null) return 'Unbekanntes System.';
    if (!satellitesResearched) return 'Erst die Forschung „${techFor(TechId.satellites).name}“ [K].';
    if (!inSpace || inTutorialSystem) return 'Satelliten startet man aus dem All, nicht im Tutorial-System.';
    if (target.id == space.system.id || target.zone == SystemZone.tutorial) return 'Kein Ziel für einen Satelliten.';
    if (satellitesAboard <= 0) return 'Kein Satellit an Bord — es gibt sie an Forschungsstationen oder aus der eigenen Werft.';
    if (satellites.inSystem(target.id).any((s) => s.status != SatelliteStatus.lost)) return 'Dort ist schon ein Satellit.';
    final distance = currentGalaxySystem.distanceTo(target);
    if (distance > satelliteRangeTo(target)) return '${target.name} liegt außerhalb der Satellitenreichweite (${satelliteRangeTo(target).round()} Lj).';
    if (hyperspaceHere < HyperspaceField.holeThreshold) return 'Hier ist kaum Hyperraum ($hyperspacePercentHere %) — der Satellit kommt nicht hinein.';
    if (hyperspace.densityOf(target) < HyperspaceField.holeThreshold) return '${target.name} liegt in einem Hyperraumloch.';
    return null;
  }

  /// Startet einen Satelliten nach [systemId].
  bool launchSatellite(String systemId) {
    final blocker = satelliteBlocker(systemId);
    if (blocker != null) {
      feedbackMessage.value = blocker;
      return false;
    }
    final target = galaxy.system(systemId)!;
    ship.cargo.remove(Resource.satellite, 1);
    final satellite = satellites.launch(currentGalaxySystem, target, currentDay);
    hyperspace.recordJump(currentGalaxySystem, target, SatelliteBalance.launchTraffic);
    final days = satellite.arrivalDay - currentDay;
    feedbackMessage.value = 'Satellit springt nach ${target.name} — Ankunft in $days ${days == 1 ? 'Tag' : 'Tagen'} (Tag ${satellite.arrivalDay}).';
    return true;
  }

  /// Ein System für die Aufklärung (aus dem Zwischenspeicher).
  StarSystem _intelSource(String systemId) =>
      systemId == space.system.id ? space.system : _systemCache.putIfAbsent(systemId, () => buildSystem(systemId));

  /// Vergangene Tage: Satelliten kommen an, beobachten oder verstummen.
  void _satelliteDays(int days) {
    final messages = <String>[];
    for (var day = currentDay - days.clamp(0, 60) + 1; day <= currentDay; day++) {
      final events = satellites.advanceDay(day, galaxy: galaxy, systemOf: _intelSource, scannable: VoidTraderColony.colonizable);
      for (final event in events) {
        final name = galaxy.system(event.satellite.systemId)?.name ?? event.satellite.systemId;
        messages.add(switch (event.kind) {
          SatelliteEventKind.arrived => 'Satellit bei $name angekommen — erste Daten kommen herein.',
          SatelliteEventKind.mapped => 'Satellit: $name vollständig kartiert.',
          SatelliteEventKind.lost => 'Satellit bei $name verstummt — vermutlich abgeschossen.',
        });
      }
    }
    // Ist man selbst im System eines Satelliten, steht das auch auf der Karte.
    space.seenBodies.addAll(satellites.intel[space.system.id]?.seen.keys ?? const <String>[]);
    if (messages.isNotEmpty) feedbackMessage.value = messages.join(' ');
  }

  /// Galaxiekarte: System auswählen; ein zweiter Tipp auf ein erreichbares
  /// System wählt es als Sprungziel.
  void selectGalaxySystem(String systemId) {
    if (galaxySelection.value == systemId && jumpTargetsInRange.any((s) => s.id == systemId)) {
      selectJumpTarget(systemId);
      return;
    }
    galaxySelection.value = systemId;
  }

  /// Wie alt eine Beobachtung vom Tag [day] heute ist, in Worten.
  String intelAge(int day) => switch (currentDay - day) {
    <= 0 => 'Stand heute',
    1 => 'Stand gestern',
    final n => 'Stand vor $n Tagen',
  };

  /// Was über [systemId] bekannt ist, für die Detailzeile der Galaxiekarte.
  String intelSummary(String systemId) {
    final parts = <String>[];
    final own = satellites.inSystem(systemId).lastOrNull;
    if (own != null) {
      parts.add(switch (own.status) {
        SatelliteStatus.travelling => 'Satellit unterwegs, Ankunft Tag ${own.arrivalDay}',
        SatelliteStatus.active => 'Satellit funkt',
        SatelliteStatus.lost => 'Satellit verstummt an Tag ${own.lostDay}',
      });
    }
    final intel = satellites.intel[systemId];
    if (intel != null && intel.seen.isNotEmpty) {
      final total = _intelSource(systemId).bodies.length;
      parts.add('${intel.seen.length}/$total Körper, ${intel.scanned.length} gescannt, ${intelAge(intel.lastReport!)}');
    }
    return parts.join(' · ');
  }

  /// Öffnet das Aufklärungsbild von [systemId].
  void showIntel(String systemId) {
    if (satellites.intel[systemId]?.seen.isEmpty ?? true) {
      feedbackMessage.value = 'Über dieses System liegen noch keine Satellitendaten vor.';
      return;
    }
    intelSystemId.value = systemId;
    showGalaxyMap.value = false;
  }

  /// Das System, wie es die Aufklärung zeigt: nur beobachtete Körper.
  StarSystem intelSystem(String systemId) {
    final system = _intelSource(systemId);
    final seen = satellites.intel[systemId]?.seen ?? const {};
    return StarSystem(
      id: system.id,
      name: system.name,
      bodies: [
        for (final body in system.bodies)
          if (seen.containsKey(body.id)) body,
      ],
      belts: system.belts,
      sites: const [],
      boundaryRadius: system.boundaryRadius,
    )..time = system.time;
  }

  /// Stand je Körper für die Liste der Aufklärung.
  Map<String, String> intelNotes(String systemId) {
    final intel = satellites.intel[systemId];
    if (intel == null) return const {};
    return {
      for (final e in intel.seen.entries)
        e.key: [intelAge(e.value), if (intel.scanned[e.key] != null) 'Scan: tippen'].join(' · '),
    };
  }

  /// Körper, deren Stand älter als [SatelliteNetwork.staleDays] ist.
  Set<String> staleIntel(String systemId) => {
    for (final e in (satellites.intel[systemId]?.seen ?? const <String, int>{}).entries)
      if (currentDay - e.value >= SatelliteNetwork.staleDays) e.key,
  };

  /// Tipp auf einen Körper der Aufklärung: dessen Planetenscan öffnen.
  void openIntelScan(String systemId, String bodyId) {
    final scanned = satellites.intel[systemId]?.scanned[bodyId];
    final body = _intelSource(systemId).body(bodyId);
    if (scanned == null || body == null) {
      feedbackMessage.value = 'Für ${body?.name ?? 'diesen Körper'} gibt es keinen Planetenscan.';
      return;
    }
    intelSystemId.value = null;
    showSystemMap.value = false;
    planetScan.value = surveyPlanet(body);
    feedbackMessage.value = 'Satellitenscan ${body.name} (${intelAge(scanned)}) — gründen kann man nur vor Ort.';
  }
}
