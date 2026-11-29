import 'dart:math' as math;

/// Art eines Übungsziels.
enum TargetKind {
  /// Feste Zielscheibe.
  buoy,

  /// Übungsdrohne, die Kreise und Achten fliegt.
  drone,
}

/// Ein Übungsziel auf dem Schießstand (Weltraum-Roadmap 29.11.2026: im
/// Startsystem nur Übungsziele, keine echten Gegner).
class CombatTarget {
  final int id;
  final TargetKind kind;
  double x;
  double y;
  final double radius;
  final double maxHp;
  double hp;

  /// Sekunden bis zum Wiedererscheinen nach einem Abschuss.
  double respawn = 0;

  /// Bahnparameter der Drohnen (Mittelpunkt, Radius, Phase, Tempo).
  final double homeX;
  final double homeY;
  final double orbit;
  final double phase;
  final double angularSpeed;

  CombatTarget({
    required this.id,
    required this.kind,
    required this.homeX,
    required this.homeY,
    this.radius = 16,
    this.maxHp = 40,
    this.orbit = 0,
    this.phase = 0,
    this.angularSpeed = 0,
  }) : x = homeX,
       y = homeY,
       hp = maxHp;

  bool get alive => respawn <= 0;
}

/// Ein Schuss in der Luft: Railgun-Projektil, Rakete oder Splitter.
enum ProjectileKind { slug, missile, fragment }

class Projectile {
  final ProjectileKind kind;
  double x;
  double y;
  double vx;
  double vy;
  final double damage;

  /// Restliche Flugzeit in Sekunden.
  double life;

  /// Lenkung (Bogenmaß/s) auf das nächste Ziel; 0 = geradeaus.
  final double homing;

  /// Zerfällt nach [splitIn] Sekunden in [fragments] Splitter (0 = nie).
  final int fragments;
  double splitIn;

  /// Missile-Typ für die Darstellung.
  final String? missileId;
  bool dead = false;

  Projectile({
    required this.kind,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.damage,
    required this.life,
    this.homing = 0,
    this.fragments = 0,
    this.splitIn = 0,
    this.missileId,
  });

  double get angle => math.atan2(vx, -vy);
}

/// Ein Treffer (für Effekte und Zähler).
class CombatHit {
  final CombatTarget target;
  final double damage;
  final double x;
  final double y;
  final bool destroyed;

  const CombatHit({required this.target, required this.damage, required this.x, required this.y, required this.destroyed});
}

/// Schießstand mit Zielscheiben und Übungsdrohnen samt fliegender Schüsse.
class CombatField {
  final double centerX;
  final double centerY;
  final List<CombatTarget> targets;
  final List<Projectile> projectiles = [];

  /// Sekunden bis abgeschossene Ziele wiederkommen.
  static const double respawnSeconds = 8;

  double _time = 0;

  CombatField._(this.centerX, this.centerY, this.targets);

  /// Vier Zielscheiben im Kreis und drei Übungsdrohnen auf Bahnen darum.
  factory CombatField.trainingRange(double x, double y) {
    final targets = <CombatTarget>[
      for (var i = 0; i < 4; i++)
        CombatTarget(
          id: i,
          kind: TargetKind.buoy,
          homeX: x + math.cos(i * math.pi / 2 + math.pi / 4) * 220,
          homeY: y + math.sin(i * math.pi / 2 + math.pi / 4) * 220,
          radius: 16,
          maxHp: 40,
        ),
      for (var i = 0; i < 3; i++)
        CombatTarget(
          id: 4 + i,
          kind: TargetKind.drone,
          homeX: x,
          homeY: y,
          radius: 14,
          maxHp: 30,
          orbit: 340 + i * 90,
          phase: i * 2.1,
          angularSpeed: (i.isEven ? 1 : -1) * (0.35 - i * 0.05),
        ),
    ];
    final field = CombatField._(x, y, targets);
    field._moveDrones();
    return field;
  }

  /// Ein Schritt: Drohnen fliegen, Schüsse fliegen und treffen, Ziele kehren
  /// zurück. Gibt die Treffer dieses Schritts zurück.
  List<CombatHit> step(double dt) {
    _time += dt;
    _moveDrones();
    for (final target in targets) {
      if (target.respawn > 0) {
        target.respawn -= dt;
        if (target.respawn <= 0) target.hp = target.maxHp;
      }
    }
    final hits = <CombatHit>[];
    final spawned = <Projectile>[];
    for (final p in projectiles) {
      if (p.dead) continue;
      if (p.homing > 0) _steer(p, dt);
      // In Teilschritten bewegen, damit schnelle Railgun-Projektile nicht
      // durch Ziele hindurchtunneln.
      final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
      final steps = math.max(1, (speed * dt / 12).ceil());
      for (var i = 0; i < steps && !p.dead; i++) {
        p.x += p.vx * dt / steps;
        p.y += p.vy * dt / steps;
        for (final target in targets) {
          if (!target.alive) continue;
          final dx = target.x - p.x;
          final dy = target.y - p.y;
          if (dx * dx + dy * dy > target.radius * target.radius) continue;
          hits.add(damage(target, p.damage, p.x, p.y));
          p.dead = true;
          break;
        }
      }
      p.life -= dt;
      if (p.life <= 0) p.dead = true;
      if (!p.dead && p.fragments > 0) {
        p.splitIn -= dt;
        if (p.splitIn <= 0) {
          p.dead = true;
          spawned.addAll(_split(p));
        }
      }
    }
    projectiles
      ..removeWhere((p) => p.dead)
      ..addAll(spawned);
    return hits;
  }

  /// Fügt [target] Schaden zu (Laser treffen sofort).
  CombatHit damage(CombatTarget target, double amount, double x, double y) {
    target.hp -= amount;
    final destroyed = target.hp <= 0;
    if (destroyed) {
      target.hp = 0;
      target.respawn = respawnSeconds;
    }
    return CombatHit(target: target, damage: amount, x: x, y: y, destroyed: destroyed);
  }

  /// Erstes Ziel entlang eines Strahls von ([x], [y]) in Richtung [angle]
  /// bis [range] — mit Abstand vom Startpunkt, oder `null`.
  ({CombatTarget target, double distance})? raycast(double x, double y, double angle, double range) {
    final dx = math.sin(angle);
    final dy = -math.cos(angle);
    ({CombatTarget target, double distance})? best;
    for (final target in targets) {
      if (!target.alive) continue;
      final ox = target.x - x;
      final oy = target.y - y;
      final along = ox * dx + oy * dy;
      if (along < 0 || along > range + target.radius) continue;
      final perpendicular = (ox * dy - oy * dx).abs();
      if (perpendicular > target.radius) continue;
      final distance = along - math.sqrt(target.radius * target.radius - perpendicular * perpendicular);
      if (best == null || distance < best.distance) best = (target: target, distance: math.max(0, distance));
    }
    return best;
  }

  /// Nächstes lebendes Ziel im Umkreis [range] von ([x], [y]).
  CombatTarget? nearestTarget(double x, double y, double range) {
    CombatTarget? best;
    var bestDistance = range * range;
    for (final target in targets) {
      if (!target.alive) continue;
      final dx = target.x - x;
      final dy = target.y - y;
      final distance = dx * dx + dy * dy;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = target;
      }
    }
    return best;
  }

  void _moveDrones() {
    for (final target in targets) {
      if (target.kind != TargetKind.drone) continue;
      final a = target.phase + _time * target.angularSpeed;
      // Leicht elliptische Bahn mit Schlenker, damit Zielen Übung braucht.
      target.x = target.homeX + math.cos(a) * target.orbit;
      target.y = target.homeY + math.sin(a) * target.orbit * 0.7 + math.sin(a * 3) * 40;
    }
  }

  void _steer(Projectile p, double dt) {
    final target = nearestTarget(p.x, p.y, 900);
    if (target == null) return;
    final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
    final current = math.atan2(p.vx, -p.vy);
    final wanted = math.atan2(target.x - p.x, -(target.y - p.y));
    var diff = wanted - current;
    while (diff > math.pi) {
      diff -= 2 * math.pi;
    }
    while (diff < -math.pi) {
      diff += 2 * math.pi;
    }
    final turn = diff.clamp(-p.homing * dt, p.homing * dt);
    final next = current + turn;
    p.vx = math.sin(next) * speed;
    p.vy = -math.cos(next) * speed;
  }

  List<Projectile> _split(Projectile p) {
    final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
    final base = p.angle;
    return [
      for (var i = 0; i < p.fragments; i++)
        () {
          final a = base + (i - (p.fragments - 1) / 2) * 0.22;
          return Projectile(
            kind: ProjectileKind.fragment,
            x: p.x,
            y: p.y,
            vx: math.sin(a) * speed * 1.1,
            vy: -math.cos(a) * speed * 1.1,
            damage: p.damage,
            life: 0.9,
          );
        }(),
    ];
  }
}
