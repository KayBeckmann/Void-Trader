import 'dart:math' as math;

/// Art eines Himmelskörpers im System (Weltraum-Roadmap 29.11.2026).
enum CelestialBodyType {
  /// Die Sonne in der Systemmitte — man kann nicht hineinfliegen.
  star,

  /// Der Heimatplanet mit dem Startdorf; Landen führt zurück aufs Dorf.
  homePlanet,

  /// Ein weiterer Gesteinsplanet (Landezonen folgen in Etappe 5).
  planet,

  /// Gasriese — mit einem Gas-Sammler lässt sich am Rand Gas schöpfen.
  gasGiant,

  /// Mond eines Planeten oder Gasriesen.
  moon,

  /// Handelsstation zum Andocken (Markt, Tanken, später Ausrüster).
  station,

  /// Sternentor am Systemrand — Reise in andere Systeme.
  stargate,
}

/// Wie ein Planet aussieht (Sprite) und welches Biom eine spätere Landezone
/// hat.
enum PlanetKind {
  /// Grün-blau, wie die Heimatwelt.
  terran,

  /// Grau-braunes Gestein mit Kratern.
  rocky,

  /// Sand und Dünen.
  desert,

  /// Eis und Schnee.
  ice,

  /// Dunkles Gestein mit Lavaadern.
  volcanic,

  /// Gebänderter Gasriese.
  gas,
}

/// Etwas, das auf einer Kreisbahn läuft (Kays Wunsch 30.11.2026: Planeten
/// kreisen um die Sonne, Monde um ihren Planeten).
///
/// Die Bahn ergibt sich aus der Startposition ([startX], [startY]) zur
/// Zeit 0: Abstand und Winkel zum Mittelpunkt ([orbitsAround], ohne Angabe
/// die Sonne im Ursprung) drehen sich in [orbitPeriod] Sekunden einmal im
/// Uhrzeigersinn herum. Ohne [orbitPeriod] steht das Objekt fest.
abstract interface class Orbiting {
  double get startX;
  double get startY;
  String? get orbitsAround;
  double? get orbitPeriod;
}

/// Ein Himmelskörper im System. Positionen und Radien sind in
/// Weltraum-Einheiten (eine Einheit = ein Welt-Pixel der Flugszene; das
/// Schiff ist rund 48 Einheiten groß). Der Ursprung (0, 0) ist die Sonne.
/// [x] und [y] sind die aktuelle Position; [StarSystem.advanceTo] bewegt
/// den Körper auf seiner Bahn.
class CelestialBody implements Orbiting {
  final String id;
  final String name;
  final CelestialBodyType type;

  @override
  final double startX;
  @override
  final double startY;

  /// Aktuelle Position.
  double x;
  double y;

  @override
  final String? orbitsAround;
  @override
  final double? orbitPeriod;

  /// Radius der Kugel bzw. Station (Kollision und Darstellung).
  final double radius;

  /// Aussehen eines Planeten oder Mondes; `null` bei Sonne, Station, Tor.
  final PlanetKind? kind;

  /// Sprite-Variante (Stationen: 0 Handelsstation, 1 Bergbau-Außenposten).
  final int variant;

  /// Kurzbeschreibung für Karte und Radar.
  final String description;

  /// Bei Sternentoren: ID des Systems, in das das Tor führt; `null` beim
  /// Tor des Tutorial-Systems (Systemfehler, Roadmap Galaxie 01.12.2026).
  final String? leadsTo;

  /// Bei Stationen in der Galaxie: Rolle (`trade`, `mining`, `shipyard`,
  /// `military`, `research`, `agri`, `derelict`) — Markt und Sortiment
  /// legt vt_content fest. `null` bei den Stationen des Startsystems.
  final String? role;

  CelestialBody({
    required this.id,
    required this.name,
    required this.type,
    required this.x,
    required this.y,
    this.radius = 40,
    this.kind,
    this.variant = 0,
    this.description = '',
    this.orbitsAround,
    this.orbitPeriod,
    this.leadsTo,
    this.role,
  }) : startX = x,
       startY = y;

  /// Abstand zum Punkt ([px], [py]) von der Mitte aus.
  double distanceTo(double px, double py) {
    final dx = px - x;
    final dy = py - y;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Bis zu diesem Abstand von der Mitte kann man andocken bzw. landen.
  double get interactionRadius => switch (type) {
    CelestialBodyType.star => 0,
    CelestialBodyType.station => radius + 90,
    CelestialBodyType.stargate => radius + 110,
    CelestialBodyType.gasGiant => radius + 140,
    _ => radius + 100,
  };

  /// Innerhalb dieses Abstands fliegt ein Schiff im Bezugssystem des
  /// Körpers mit — so bleibt man beim Andocken und Landen dran, obwohl der
  /// Körper auf seiner Bahn weiterzieht.
  double get influenceRadius => type == CelestialBodyType.star ? 0 : interactionRadius + 220;

  /// Ob das Schiff an diesem Körper landen kann.
  bool get isLandable => type == CelestialBodyType.homePlanet || type == CelestialBodyType.planet || type == CelestialBodyType.moon;
}
