import 'dart:math' as math;

import 'package:vt_core/vt_core.dart';

/// Eine Kachel der Welt (ohne Ebene — eine Drohne arbeitet immer auf der
/// Ebene ihres Hubs).
typedef DroneTile = ({int x, int y});

/// Wofür eine Drohne eingeteilt ist (Feedback 28.11.2026: „Drohnen sollen
/// Nahrung anbauen und ernten können, sowie Rohstoffe abbauen können“ und
/// „Material von einem Lager zum anderen umlagern“).
enum DroneJob {
  /// Stein und Erz abbauen.
  mine,

  /// Bäume fällen.
  lumber,

  /// Leere Äcker bepflanzen, reife Pflanzen ernten.
  farm,

  /// Aus Nebenlagern ins Hauptlager umlagern.
  haul,
}

/// Was die Drohne gerade tut.
enum DroneState {
  /// Steht am Hub und sucht Arbeit.
  idle,

  /// Fliegt zu ihrem Arbeitsziel.
  toTarget,

  /// Arbeitet am Ziel (abbauen, fällen, pflanzen, ernten, aufladen).
  working,

  /// Fliegt mit Ladung zu einem Lager.
  toStorage,

  /// Fliegt zurück zum Hub.
  toHub,

  /// Lädt am Hub ihre Energie auf.
  charging,
}

/// Warum eine Drohne gerade nicht arbeitet — für die Anzeige im Hub.
enum DroneProblem {
  none,

  /// Der Hub hat keinen Strom.
  noPower,

  /// Im Umkreis des Hubs gibt es nichts zu tun.
  noTarget,

  /// Kein Lager im Umkreis oder alle sind voll.
  noStorage,
}

/// Was eine Drohne von der Welt wissen und in ihr tun darf. Die
/// Spielschicht implementiert das (Kacheln, Lager, Pflanzen, Strom); die
/// Drohne selbst bleibt reine Logik ohne Welt- oder Flame-Bezug.
abstract interface class DroneWorld {
  /// Wie gut der Hub der Drohne mit Strom versorgt ist: 0 = kein Strom,
  /// 1 = voll. Weniger Strom lädt langsamer.
  double hubPower(Drone drone);

  /// Nächstes freies Arbeitsziel für den Auftrag der Drohne (bei
  /// [DroneJob.haul] ein Nebenlager mit Inhalt), oder `null`.
  DroneTile? findTarget(Drone drone);

  /// Erledigt die Arbeit an [target] und liefert, was die Drohne dabei
  /// einlädt (leer, wenn das Ziel inzwischen weg ist oder nichts abwirft).
  Map<Resource, int> work(Drone drone, DroneTile target);

  /// Lager, in das die Drohne ihre Ladung bringen soll, oder `null`.
  DroneTile? findDropOff(Drone drone);

  /// Lädt [amount] Einheiten [resource] in das Lager an [storage] und
  /// liefert, wie viel davon angenommen wurde.
  int deposit(Drone drone, DroneTile storage, Resource resource, int amount);
}

/// Eine Arbeitsdrohne mit Position, Energie und Ladung (Feedback
/// 28.11.2026: „Die Drohnen sollen sich bewegen und die Rohstoffe ins
/// Lager bringen“). [tick] fliegt sie per Zustandsautomat zwischen Hub,
/// Arbeitsziel und Lager hin und her; was ein Ziel ist und was die Arbeit
/// bewirkt, entscheidet die [DroneWorld].
///
/// Positionen sind Kachelkoordinaten als Kommazahl: (3.5, 4.5) ist die
/// Mitte der Kachel (3, 4). Drohnen fliegen gerade Linien und ignorieren
/// Hindernisse.
class Drone {
  /// Laufende Nummer innerhalb des Spiels (für Anzeige und Spielstand).
  final int id;

  /// Anker des Hubs, zu dem die Drohne gehört, samt Ebene.
  final ({int x, int y, int z}) hub;

  /// Landeplatz am Hub (Kachelkoordinaten).
  final double homeX;
  final double homeY;

  DroneJob job;
  DroneState state = DroneState.idle;
  DroneProblem problem = DroneProblem.none;

  double x;
  double y;

  /// Energie in `[0, 1]`.
  double energy;

  /// Was die Drohne gerade trägt.
  final Inventory cargo = Inventory();

  /// Aktuelles Ziel: Arbeitskachel ([DroneState.toTarget]/[DroneState.
  /// working]) oder Lager ([DroneState.toStorage]).
  DroneTile? target;

  /// Restliche Arbeitszeit bzw. Wartezeit bis zum nächsten Suchversuch.
  double _timer = 0;

  Drone({
    required this.id,
    required this.hub,
    required this.homeX,
    required this.homeY,
    this.job = DroneJob.mine,
    double? x,
    double? y,
    this.energy = 1.0,
  }) : x = x ?? homeX,
       y = y ?? homeY;

  /// Fluggeschwindigkeit in Kacheln pro Sekunde.
  static const double speed = 3;

  /// Ladung je Flug; Transportdrohnen tragen mehr.
  static const int capacity = 5;
  static const int haulCapacity = 10;

  /// Eine volle Ladung reicht für gut zwei Minuten Arbeit.
  static const double energyPerSecond = 1 / 140;

  /// Volles Aufladen dauert sechs Sekunden.
  static const double chargePerSecond = 1 / 6;

  /// Ab hier kehrt die Drohne nach dem nächsten Abliefern zum Hub zurück.
  static const double lowEnergy = 0.25;

  /// Wartezeit, bevor eine Drohne ohne Arbeit oder Lager erneut sucht.
  static const double retrySeconds = 2;

  int get cargoCapacity => job == DroneJob.haul ? haulCapacity : capacity;

  bool get isCarrying => cargo.bulkUnits > 0;

  bool get atHome => (x - homeX).abs() < 0.01 && (y - homeY).abs() < 0.01;

  /// Arbeitsdauer am Ziel je Auftrag.
  static double workSecondsFor(DroneJob job) => switch (job) {
    DroneJob.mine => 2.5,
    DroneJob.lumber => 2.5,
    DroneJob.farm => 1.0,
    DroneJob.haul => 0.8,
  };

  /// Wechselt den Auftrag. Eine laufende Arbeit wird abgebrochen; was die
  /// Drohne schon trägt, bringt sie trotzdem ins Lager.
  void assignJob(DroneJob newJob) {
    if (newJob == job) return;
    job = newJob;
    target = null;
    problem = DroneProblem.none;
    _timer = 0;
    if (state == DroneState.toTarget || state == DroneState.working) {
      state = DroneState.toHub;
    }
  }

  /// Ein Simulationsschritt über [dt] Sekunden.
  void tick(double dt, DroneWorld world) {
    if (dt <= 0) return;
    if (state != DroneState.idle && state != DroneState.charging) {
      energy = math.max(0, energy - energyPerSecond * dt);
    }

    switch (state) {
      case DroneState.idle:
        _tickIdle(dt, world);
      case DroneState.toTarget:
        if (target == null) {
          state = DroneState.toHub;
        } else if (_moveTo(target!.x + 0.5, target!.y + 0.5, dt)) {
          state = DroneState.working;
          _timer = workSecondsFor(job) * (energy > 0 ? 1 : 2);
        }
      case DroneState.working:
        _tickWorking(dt, world);
      case DroneState.toStorage:
        _tickToStorage(dt, world);
      case DroneState.toHub:
        if (_moveTo(homeX, homeY, dt)) {
          state = world.hubPower(this) > 0 ? DroneState.charging : DroneState.idle;
        }
      case DroneState.charging:
        final power = world.hubPower(this);
        if (power <= 0) {
          state = DroneState.idle;
          problem = DroneProblem.noPower;
          return;
        }
        energy = math.min(1, energy + chargePerSecond * power * dt);
        if (energy >= 1) state = DroneState.idle;
    }
  }

  void _tickIdle(double dt, DroneWorld world) {
    if (!atHome) {
      state = DroneState.toHub;
      return;
    }
    if (world.hubPower(this) <= 0) {
      problem = DroneProblem.noPower;
      return;
    }
    if (energy < 1) {
      state = DroneState.charging;
      return;
    }
    if (isCarrying) {
      _goUnload(world);
      return;
    }
    _timer -= dt;
    if (_timer > 0) return;
    _seekWork(world, orElse: () {
      problem = DroneProblem.noTarget;
      _timer = retrySeconds;
    });
  }

  void _tickWorking(double dt, DroneWorld world) {
    _timer -= dt;
    if (_timer > 0) return;
    final spot = target;
    target = null;
    if (spot != null) {
      for (final entry in world.work(this, spot).entries) {
        cargo.add(entry.key, entry.value);
      }
    }
    if (job == DroneJob.haul || cargo.bulkUnits >= cargoCapacity) {
      _goUnload(world);
    } else if (energy < lowEnergy) {
      isCarrying ? _goUnload(world) : state = DroneState.toHub;
    } else {
      _seekWork(world, orElse: () => isCarrying ? _goUnload(world) : state = DroneState.toHub);
    }
  }

  void _tickToStorage(double dt, DroneWorld world) {
    if (target == null) {
      _timer -= dt;
      if (_timer <= 0) _goUnload(world);
      return;
    }
    if (!_moveTo(target!.x + 0.5, target!.y + 0.5, dt)) return;

    final storage = target!;
    for (final entry in cargo.snapshot.entries.toList()) {
      if (entry.value <= 0) continue;
      final accepted = world.deposit(this, storage, entry.key, entry.value);
      if (accepted > 0) cargo.remove(entry.key, math.min(accepted, entry.value));
    }
    target = null;
    if (isCarrying) {
      // Lager voll — gleich ein anderes suchen.
      _goUnload(world);
      return;
    }
    problem = DroneProblem.none;
    if (energy < lowEnergy) {
      state = DroneState.toHub;
    } else {
      _seekWork(world, orElse: () => state = DroneState.toHub);
    }
  }

  void _seekWork(DroneWorld world, {required void Function() orElse}) {
    final next = world.findTarget(this);
    if (next == null) {
      orElse();
      return;
    }
    target = next;
    problem = DroneProblem.none;
    state = DroneState.toTarget;
  }

  void _goUnload(DroneWorld world) {
    state = DroneState.toStorage;
    target = world.findDropOff(this);
    if (target == null) {
      problem = DroneProblem.noStorage;
      _timer = retrySeconds;
    }
  }

  /// Fliegt Richtung ([toX], [toY]); `true`, sobald angekommen. Ohne
  /// Energie nur noch mit halber Geschwindigkeit.
  bool _moveTo(double toX, double toY, double dt) {
    final dx = toX - x;
    final dy = toY - y;
    final distance = math.sqrt(dx * dx + dy * dy);
    final step = speed * dt * (energy > 0 ? 1 : 0.5);
    if (distance <= step) {
      x = toX;
      y = toY;
      return true;
    }
    x += dx / distance * step;
    y += dy / distance * step;
    return false;
  }

  /// Spielstand. Ziel und Zustand werden nicht gesichert: nach dem Laden
  /// sucht die Drohne neu (oder bringt erst ihre Ladung weg).
  Map<String, Object> toJson() => {
    'id': id,
    'hub': [hub.x, hub.y, hub.z],
    'home': [homeX, homeY],
    'job': job.name,
    'pos': [x, y],
    'energy': energy,
    'cargo': cargo.toJson(),
  };

  static Drone fromJson(Map<String, dynamic> json) {
    final hub = (json['hub'] as List).cast<num>();
    final home = (json['home'] as List).cast<num>();
    final pos = (json['pos'] as List).cast<num>();
    final drone = Drone(
      id: (json['id'] as num).toInt(),
      hub: (x: hub[0].toInt(), y: hub[1].toInt(), z: hub[2].toInt()),
      homeX: home[0].toDouble(),
      homeY: home[1].toDouble(),
      job: DroneJob.values.where((j) => j.name == json['job']).firstOrNull ?? DroneJob.mine,
      x: pos[0].toDouble(),
      y: pos[1].toDouble(),
      energy: ((json['energy'] as num?)?.toDouble() ?? 1).clamp(0.0, 1.0),
    );
    drone.cargo.restoreFromJson((json['cargo'] as Map? ?? const {}).cast<String, dynamic>());
    return drone;
  }
}
