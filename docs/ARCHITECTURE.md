# Void Trader — Architektur (Reboot)

Stack: Flutter + Flame + Dart-Core. Entwicklung ausschließlich containerisiert
(siehe docker/, compose.yml) — kein Flutter/Dart auf dem Host.

## Struktur

```
apps/
  void_trader/        Flutter-App + Flame-Szenen
    lib/game/         VoidTraderGame + Komponenten (Karte, Figuren, Nebel)
    lib/game/parts/   Spielsysteme als part-Dateien: Forschung/Aufträge,
                      Tagesablauf, Produktion/Schiff, Gebäudemenüs
    lib/ui/           HUD-Widgets (Statusleiste, Tech-Tree, Gebäudemenü, …)
packages/
  vt_core/             reine Dart-Simulation (Inventar, Ausdauer, Pflanzen)
  vt_world/            Weltgeneration, Tiles, Ebenen, Biome, Gebäude-
                       Grundflächen, Wegfindung, Startdorf und Bewohner
  vt_physics/          Oberfläche: Fluid/Druck/Temperatur/Solid-State
  vt_npc/              NPC-Zustände, Bedürfnisse
  vt_drones/           Drohnenlogik
  vt_system/           Weltraum: Startsystem, Himmelskörper, Asteroiden-
                       gürtel, Arcade-Flugphysik (ShipFlight)
  vt_content/          Startdaten/Balancing: Gebäude, Rezepte, Markt,
                       Tech-Tree, Forschungsstand, Aufträge
assets/
  pixel-art/           kanonische Sprites (erzeugt, siehe unten)
tools/
  art/                 modern_art.py, layout.json + alte Kenney-Referenzen (CC0)
docs/
  design/              Stitch-Mockups als UI-Vorlage (siehe DESIGN.md)
```

## Spielablauf (Konzept-Neustart 28.11.2026)

„Vom gestrandeten Siedler zum Void Trader“: Startdorf mit acht Bewohnern und
Aufträgen, Tech-Tree mit 42 Techs in drei Akten, seit Etappe 5 mit Kolonie-Zweig (Forschungspunkte aus Proben
plus Meilensteine), Harvest-Moon-Tage mit Ausdauer und Schlaf, Produktion
(Schmelzofen, Generator, Raffinerie, Werft). Akt 3 endet mit dem Start des
eigenen Schiffs vom eigenen Landepad; erst danach ist die Systemkarte frei.

Seit dem ersten Durchspielen (Feedback 28.11.2026) ist das Startdorf die
Lernphase (Ziel: unter einer Stunde); die eigentliche Kolonie entsteht
später auf einem anderen Planeten.

- **Lager** (`parts/logistics.dart`): Rucksack mit 40 Plätzen, jedes Lager
  hat eigenen Inhalt. Stationen, Baustellen und Labor nehmen Material aus
  Rucksack plus Lagern in Reichweite (`MaterialSupply`); Öfen liefern ins
  nächste Lager, optional im Dauerbetrieb.
- **Drohnen** (`vt_drones` + `parts/drones.dart`): Zustandsautomat je Drohne
  (Hub → Ziel → Lager → Laden), die Spielschicht liefert Ziele und Wirkung
  über `DroneWorld`. Aufträge: Abbau, Holz, Feldarbeit, Transport ins
  Hauptlager. `DroneLayerComponent` zeichnet sie jeden Frame.
- **Labor**: Das Forschungsterminal hat drei Stufen (`labStages`); eine Tech
  braucht die Stufe ihres Akts. Ausbau kostet Material und Strom.
- **Wahlzweige** (`vt_content/tech_tree.dart`): Die 21 Grundtechnologien
  bleiben auf dem bisherigen Startpfad. Weitere 21 sind optional (5 davon im Kolonie-Zweig). Ein Akt
  ist eine Laborstufe, ein Zweig eine Fachrichtung. `prerequisites` ist ein
  UND über die Zweiggrenzen hinweg. Im K-Menü zeigen ✓ und ○ den Stand.
  Beispiel: Greifer + Werkhöfe → Förderbänder; zusammen mit Logistik →
  Drohnenleitstand. Mit Gewächshauskultur folgt der Ernteschwarm. Werft →
  Weitbereichsscanner; mit Höhlenkunde → Spektralscanner. Dieser führt mit
  Gewächshauskultur zur orbitalen Bodenkartierung zurück auf den Hof.
- **Skills** (`skills.dart`, `ResearchState`): Vier verschiedene Forschungen
  ergeben einen persönlichen Punkt, jede Fähigkeit kostet einen. Keine
  Bindung an Baupläne. Erlernte Namen und Rest der Probenserie werden im
  bisherigen Forschungsblock gespeichert. Alte Saves starten mit ungenutzten
  Punkten. Ein skillfreier Spielstand mit Grundtechnik bleibt Testreferenz.
- **Materialfluss** (`supplyRange`): Werkhöfe erweitern den Lagerradius für
  Werkbank, Terminal und Werft auf 16. Automatische Stationen mit Förderband
  nutzen 18. Greifer versuchen blockierte Ausgaben wieder einzulagern;
  das Lager muss die gesamte Charge aufnehmen können. Beides sind passive
  Stationsausbauten und keine frei verlegbaren Transportkacheln.
  Der Förderbonus gilt nur an der automatisierten Station, nicht beim Neubau.
- **Produktion je Ebene**: Aufträge und Dauerbetrieb gehören zur jeweiligen
  Siedlung und Ebene. Strombedarf, Material, Zeitboni und Ausgabe richten sich
  nach der Station, nicht nach der Position des Spielers. Der Startdialog liest
  Spielstände der Versionen 3 und 4. In neuen Spielständen (Version 4) steht
  die Ebene am Ende der Einträge in `jobs` und `autoProduction`. Fehlt sie
  beim Laden, zählt die einzige zum Rezept passende Station am exakten Anker.
  Bei mehreren oder keinen Treffern gilt wie bisher die Oberfläche.
- **Reichweiten** (`rangeOf`): Lager 12, Generator 10, Pumpe 4, Drohnenhub
  12 — als blaues Feld beim Bauen und bei offenem Menü.
- **Strom** (`parts/power.dart`, `vt_content/power.dart`): getrennte Netze,
  jedes mit eigener Bilanz und eigenen Akkus. Ein Netz bilden Gebäude im
  Umkreis 10 eines Kraftwerks oder Akkus, Stromkabel (begehbar, verbinden
  direkte Nachbarn) und der Schacht eines Förderaufzugs (`_rebuildPowerNetworks`,
  Union-Find je Netzschritt). Kraftwerke liefern Leistung (Generator mit Holz/Kohle/
  Treibstoff, Solarzelle bei Tag, Windrad je Wetter, Wasserkraftwerk am
  Wasser), Verbraucher brauchen sie (Öfen, Werft, Hub, Labor, Aufzug) und
  arbeiten anteilig zur Deckung ihres Netzes (`PowerBalance`). Die
  Statusleiste zeigt das Netz am Standort und warnt vor Mangel anderswo.
- **Förderaufzug**: steht neben einem Höhleneingang, hebt Material aus Lagern
  der unteren Ebenen am Schacht ins nächste Lager oben und schließt Gebäude
  unten im Umkreis des Schachts ans Netz an. Kohle kommt aus Höhlenflözen
  oder dem Kohlenmeiler.

## Weltraum (Weltraum-Roadmap 29.11.2026)

Nach dem ersten Start vom eigenen Landepad gibt es zwei Szenen: zu Fuß im
Dorf und im Schiff. `VoidTraderGame.mode` schaltet die Kamera zwischen der
Planetenwelt (`world`) und der `SpaceWorld` (`lib/game/space/`) um; beide
bleiben eingehängt, das Dorf (Drohnen, Strom, Produktion, Tageszeit) läuft
also weiter, während man fliegt.

- **Startsystem** (`vt_system`, `buildStarterSystem()`): Sonne, Heimatwelt
  mit Handelsstation, Ignis, Ferrum, Sandor, Gasriese Titanor mit zwei
  Monden, Glacis, Asteroidengürtel mit Außenposten, Sternentor am Rand. Der
  Gürtel wird aus einem Seed erzeugt.
- **Umlaufbahnen** (Kays Wunsch 30.11.2026, `Orbiting`,
  `StarSystem.advanceTo`): Planeten kreisen im Uhrzeigersinn um die Sonne
  (Ignis 8 min, Heimatwelt 20 min, Glacis 60 min), Monde um Titanor, Wracks
  um ihren Planeten oder die Sonne. Die Handelsstation hat die Umlaufzeit
  der Heimatwelt und bleibt so neben ihr; Gürtel, Außenposten und
  Gürtelfundorte drehen sich gemeinsam. Sonne, Sternentor und Schießstand
  stehen fest. Die Bahn folgt aus der Startposition (Zeit 0) und der
  Umlaufzeit; `positionAt` rechnet jede Zeit aus. Die Systemzeit läuft
  immer, auch zu Fuß, und steht im Spielstand (`orbitTime`). Nahe an einem
  Körper (`influenceRadius`), angedockt und im Gürtel fliegt das Schiff im
  mitbewegten Bezugssystem mit — sonst flöge einem der Planet beim Landen
  davon und der Asteroid beim Abbau unter der Nase weg.
- **Flug** (`ShipFlight`, `FlightInput`): Arcade-Modell — Schub entlang der
  Nase, Drehen, selbsttätiges Abbremsen, gedämpftes Seitwärtsrutschen.
  Tastatur (W/S/A/D) oder Touch-Stick (Schiff dreht zur Stickrichtung).
  Kollisionen prallen ab, Schaden gibt es im Startsystem nicht. Schub
  verbraucht Treibstoff, leer bleibt ein Notantrieb.
- **Reiserouten** (`LaneNetwork`, `RingLane`, `SpokeLane`, `LaneTravel`):
  Ketten aus Ringen wie bei Freelancer. Neben jeder Umlaufbahn liegt eine
  feste Ringbahn um die Sonne mit 8–16 Ausstiegen (große Ringe mehr); der
  Planet zieht an den Ausstiegen vorbei. Vier Speichen (Nord, Ost, Süd,
  West) verbinden benachbarte Ringe, eine Tor-Route führt vom Glacis-Ring
  zum Sternentor. E am Ausstieg steigt ein; an Kreuzungen wählt die Nase
  Ring oder Speiche und die Richtung. Mit 1800 m/s geht es weiter, auf
  Ringen im Kreis, bis E den Halt am nächsten erreichbaren Ausstieg
  anfordert (zweites E: sofort aussteigen). Mit Navigationsziel übernimmt
  der Autopilot (`LaneNetwork.plan`, Dijkstra über die Ausstiege, freier
  Restflug zählt sechsfach, Umstieg kostet 400): er wählt Route und
  Richtung selbst, steigt an Kreuzungen ohne Abbremsen um und plant an
  jedem Umstieg neu, weil das Ziel weiterzieht. A/D bzw. der Stick quer
  zur Fahrt merken einen Abzweig an der nächsten Kreuzung vor (links/rechts
  aus Sicht der Fahrt) und schalten den Autopiloten ab. Kein
  Treibstoffverbrauch; die Ringbahnen sind Kreise, deshalb bleibt ihre
  Lücke im Gürtel frei, obwohl er sich dreht.
- **Stationsmärkte** (`vt_content/station_market.dart`): jede Station kauft
  und verkauft eigene Waren zu eigenen Preisen; zwischen Stationen lohnt sich
  Handel, innerhalb einer Station nie.
- **Spielschicht** (`parts/space.dart`): Starten/Landen, Andocken mit
  Stationsmenü (Markt, Dienste), Reiserouten, Navigationsziel, Radar,
  Flugtutorial (`spaceTutorialSteps`), Spielstand (`spaceToJson`).
- **Sternentor**: steht am Rand, ist vorerst gesperrt (Gate-Lizenz).
- **Modulares Schiff** (`vt_content/ship_modules.dart`, `ship_loadout.dart`,
  `parts/outfitting.dart`): Rümpfe (Pionier, Prospektor, Falke) mit
  Slot-Typen (Kern, Antrieb, Waffe, Werkzeug, Verteidigung, Fracht, Sensor,
  Drohnen) und Größen S/M/L; Module mit Stufen Mk I–III. Der Energiekern
  liefert Leistung, Module verbrauchen sie. `ShipLoadout.stats` berechnet
  Flugwerte, Laderaum, Radar, Werkzeuge. Module gibt es am Ausrüster der
  Stationen, in der Werft im Dorf (aus Material) und in Wracks; nicht
  eingebaute liegen im Modullager.
- **Werkzeuge und Fundorte** (`parts/space_tools.dart`): Leertaste hält den
  Bergbau-Laser auf den Asteroiden vor der Nase (Erz, Gestein, Kristall;
  Asteroiden wachsen nach), am Gasriesen sammelt der Gas-Sammler Gas (die
  Raffinerie macht Treibstoff daraus). Wracks liefern feste Beute samt
  Modul, Anomalien sieht und scannt nur ein Tiefenradar. Das Radar zeigt je
  Detailgrad Punkte, Art (Erz/Kristall, Wracks) oder Anomalien.
- **Kampf** (`vt_system/combat.dart`, `parts/space_combat.dart`): Laser
  (sofortiger Strahl), Railgun (schnelles Projektil), Raketenwerfer mit
  Standard-, Suchkopf- und Streurakete (Magazin, Kauf an Stationen, Bau in
  der Werft). Im Startsystem gibt es nur den Schießstand mit Zielscheiben
  und Übungsdrohnen; das eigene Schiff nimmt keinen Schaden, der Schild fängt
  Zusammenstöße ab und lädt nach. Drohnenbuchten (Prospektor, Falke) setzen
  Drohnen für Bergbau oder Kampf aus.
- **Landezonen** (`parts/expedition.dart`, `expedition_world.dart`): Auf den
  anderen Planeten und Monden landet man mit E in einer 64×64-Kacheln-Zone
  (dritte Szene, `GameMode.expedition`). Die Welt kommt aus `vt_world` mit
  eigenem Seed, ohne Hänge und Höhlen, plus Erz- und Kristall-/Kohleadern und
  einem Fundstück (Beute samt Modul). Biome Wüste, Eis, Vulkan und Gestein
  nutzen eigene Materialpaletten (`assets/pixel-art/biomes/`). Abgebautes
  geht in den Rucksack, L am Schiff lädt es in den Frachtraum, E am Schiff
  hebt ab. Abgebaute Kacheln bleiben im Spielstand.
- **HUD** (`lib/ui/space_hud.dart`): Statusleiste, Radar, Systemkarte (M,
  zoombar), Stationsmenü, Tutorial, bei Touch Stick und Aktionsknöpfe.
- **Grafik**: `tools/art/modern_art.py` rendert Schiffe (32 Drehrichtungen),
  Planeten (Licht zur Sonne), Sonne, Stationen, Sternentor, Asteroiden und
  Nebel in vierfacher Texturauflösung mit Materialdetails und kontinuierlicher
  Beleuchtung. `space_sprites.dart` übersetzt logische Atlas-Ausschnitte in
  Texturpixel; Weltgrößen bleiben gleich. Sternenhimmel und Triebwerksfunken
  entstehen zur Laufzeit. `space_art.py` hält die alten Referenzmodelle und
  die gemeinsamen Himmelskörperdaten.

## Galaxie (Roadmap Galaxie 01.12.2026)

- **Modell** (`vt_system/galaxy.dart`): `Galaxy.standard()` aus festem
  Seed, für alle Spieler gleich. Zonen (`SystemZone`): das Tutorial-System
  Kepler-9 (weit ab, ohne Torverbindung), 5 Allianz-Systeme im Kern
  (Fünfeck, untereinander verbunden), 8 freie Systeme im Ring darum (je mit
  Nachbarn und dem nächsten Allianz-System verbunden), unerkundete Systeme
  in zwei Ringen außen (ohne Tore).
- **Systemgenerator** (`generateSystem`): Sonne, Planeten mit Bahnen nach
  Kepler, Gasriesen mit Monden, Gürtel, Wracks und Anomalien. Allianz:
  Ringbahn an jeder Bahn, Stationen an jedem zweiten Planeten. Frei:
  Ringbahnen an einem Teil der Bahnen, ein bis zwei verfallene Stationen.
  Unerkundet: nichts davon. Je Torverbindung ein Sternentor am Rand in
  Richtung des Nachbarn (`CelestialBody.leadsTo`), mit eigener Tor-Route
  `gate-route-<id>`. Alle IDs beginnen mit der System-ID.
- **Sprünge** (`parts/galaxy.dart`): E am Tor wechselt das System; das
  Schiff steht am Gegen-Tor. `SpaceState` und `SpaceWorld` werden je
  System neu gebaut, der Zustand verlassener Systeme (Umlaufzeit,
  Fundorte, Asteroiden) liegt in `systemStates` und im Spielstand.
- **Systemfehler**: Das Tor in Kepler-9 warnt beim ersten E, das zweite E
  startet eine 4-Sekunden-Sequenz (rote Einblendung, Schiff trudelt).
  Danach: Ankunft am Rand von Vesta, fester Neustart (`GalaxyStart`):
  Pionier-Grundausstattung, voller Tank, leerer Laderaum, 600 Credits,
  kein Modullager. Dorf, Außenposten und Transporter bleiben in Kepler-9
  stehen.
- **Planetengrafik** generierter Systeme: Sprites des Startsystems je
  Planetenart, auf den Radius skaliert.
- **Galaxiekarte**: Knopf „Galaxie“ in der Systemkarte.
- **Stationsrollen** (Etappe 2, `vt_content/station_profile.dart`): Stationen
  generierter Systeme tragen eine Rolle (`CelestialBody.role`): Handel,
  Bergbau, Werft, Garnison, Forschung, Agrar, Verfallen. Die Rolle legt
  Markt (Grundpreise je Rolle, je Station ±15 %), Treibstoffpreis und
  Sortiment des Ausrüsters fest (`StationProfile.sellsModule/sellsHull`).
  Die Stationen des Startsystems behalten ihre festen Tabellen.
- **Allianz-Entwürfe**: Die fünf Allianz-Systeme haben feste Beschreibung und
  Stationsrollen (Vesta: Handel, Werft, Agrar; Aurelia: Handel, Forschung,
  Handel, Agrar; Helion: Werft, Handel, Werft; Castor: Garnison, Handel,
  Garnison; Meridian: Forschung, Agrar, Handel). Freie Systeme haben
  verfallene Stationen.
- **Brüchige Infrastruktur** (Etappe 3): In freien Systemen sind 20–40 %
  der Ring-Ausstiege ausgefallen, manche Abschnitte unterbrochen
  (`StarSystem.brokenExits/brokenSegments`, Schlüssel `<Route>@<Index>`,
  vom Generator gesetzt; Tor-Routen und ihre Knoten bleiben heil). An
  ausgefallenen Ausstiegen kann man weder ein-, aus- noch umsteigen; eine
  Fahrt endet am Ausstieg vor einer Unterbrechung (`breakAhead`), der
  Autopilot plant um Schäden herum. Reparatur mit E in der Nähe
  (`parts/lane_repair.dart`): Ausstieg 3 Barren + 2 Bauteile, Abschnitt
  6 Barren + 4 Bauteile + 1 Schaltkreis aus dem Frachtraum. Reparaturen
  werden je System gespeichert. Schäden sind in Flugszene und Systemkarte
  rot.
- **Sprungantrieb** (Etappe 4, `parts/jump_drive.dart`): Modulart
  `jumpDrive` im Werkzeugslot (S Mk I: 16 Lj, 8 s, 15 Treibstoff; M Mk II:
  26 Lj, 6 s, 12 Treibstoff), verkauft an Werften und Forschungsstationen;
  neuer Rumpf Kundschafter mit zwei Werkzeugslots. Ziel auf der
  Galaxiekarte antippen (grüner Kreis = Reichweite); außerhalb des
  Schwerefelds (äußerster Planet + 600) lädt der Antrieb, sonst J
  draußen. Ankunft am Rand des Schwerefelds auf der Seite des
  Herkunftssystems. Jedes unerkundete System liegt höchstens 15 Lj von
  einem erreichbaren (`Galaxy.maxExplorationStep`).
- **Antriebsforschung** (20.12.2026): Sprungantriebe arbeiten erst mit
  Forschung im Zweig Raumfahrt (`TechDefinition.unlocksModules`,
  `ResearchState.isModuleUnlocked`): Sprungantrieb (Mk I, Meilenstein
  3 besuchte Systeme) → Sprungkalibrierung (Mk II, 5 Hyperraumsprünge) →
  Hyperraumantrieb (`hyperdrive_m1`: 34 Lj, 5 s, 10 Treibstoff, springt ab
  8 % Dichte; 20 Sprünge). Kaufen geht vorher, der Ausrüster nennt die
  fehlende Forschung. Ältere Spielstände bekommen die Forschung zu einem
  schon gekauften Antrieb gutgeschrieben (`grantModuleTech`).
- **Hyperraum** (20.12.2026, `vt_system/hyperspace.dart`,
  `parts/jump_drive.dart`): Feld aus 28 × 28 Zellen zu 4 Lj über der
  Galaxie, anfangs fast gleichmäßig (Dichte 1 ± Rauschen). Jeder Sprung
  zählt als Verkehr auf seiner Strecke; einmal am Tag ziehen genutzte
  Zellen Dichte aus weniger genutzten Nachbarn (Radius 2 Zellen), dazu
  ein schwacher Ausgleich. Die Gesamtmenge bleibt erhalten, höchstens 3
  je Zelle. NPC-Händler (Torverbindungen, im Allianz-Raum dichter) und
  Piraten (freies System → nächstes unerkundetes) springen im Hintergrund;
  60 Tage davon laufen vor Spielbeginn. Das eigene Schiff zieht im
  aktuellen System täglich etwas Hyperraum an, so bleibt man nie in einem
  Loch gefangen. Wirkung: Unter 25 % Dichte (Antrieb: `hyperThreshold`)
  kein Sprung, weder hinaus noch hinein; Ladezeit × 1/Dichte am Start
  (0,4–2,5), Treibstoff × 1/mittlere Streckendichte (0,5–2), Reichweite ×
  Streckendichte (1–1,5). Die Galaxiekarte zeigt das Feld (rot = Loch)
  und markiert erreichbare Systeme grün. Gespeichert unter
  `space.hyperspace`.
- **Erkundung**: In unerkundeten Systemen zeigt die Systemkarte nur Körper,
  die das Radar gesehen hat (doppelte Radarreichweite, `seenBodies`, je
  System gespeichert).
- **Erkundungssatelliten** (20.12.2026, `vt_system/satellites.dart`,
  `parts/satellites.dart`): Forschung „Erkundungssatelliten“ (Raumfahrt,
  nach Sprungantrieb und Scanner, 1 Hyperraumsprung) schaltet Start und
  Werft-Rezept frei; Forschungsstationen verkaufen sie (380 Cr). Ein
  Satellit springt von der Galaxiekarte aus selbst in genau ein System
  (30 Lj × Streckendichte 1–1,5, Hyperraum ≥ 25 % an Start und Ziel,
  1 Tag je 12 Lj). Dort beobachtet er täglich 3 Körper reihum, von außen
  nach innen; Planeten und Monde werden dabei gescannt. Jeder Körper hat
  seinen eigenen Stand (`SystemIntel.seen`/`scanned`, Tag der
  Beobachtung); ab 5 Tagen gilt er als veraltet (blass). Der Satellit
  bleibt als Relais (0,1 Hyperraum-Verkehr je Tag) und verstummt mit
  festem Zufall je Tag: freie Systeme 1 %, unerkundete 3 %,
  Piratenverstecke 8 %; dann friert der Stand ein. Galaxiekarte: Tipp
  wählt ein System (Detailzeile: Sprungziel, Satellit senden,
  Aufklärung), zweiter Tipp auf ein erreichbares System setzt das
  Sprungziel. Die Aufklärung zeigt die beobachteten Körper mit Stand,
  ein Tipp auf einen gescannten öffnet dessen Planetenscan (gründen nur
  vor Ort). Bei der Ankunft im System sind bekannte Körper schon auf der
  Karte. Gespeichert unter `space.satellites`.
- **Bauen im All** (Etappe 5, `vt_system/construction.dart`,
  `parts/space_build.dart`): B öffnet das Baumenü (Touch: Knopf „Bauen“).
  Handelsposten (eigene Station, Rolle `frontier`: kauft Rohstoffe,
  Treibstoff 5), Ringbahn auf Höhe des Schiffs (Speichen entstehen zu den
  Nachbarringen), Sternentor in ein besuchtes System bis 18 Lj ohne
  Torverbindung (Baustelle am Systemrand, Gegenstück im Zielsystem,
  `Galaxy.addLink`). Jede Wahl legt eine Baustelle an (`SpaceConstruction`
  mit `missing`), die man mit E aus dem Frachtraum beliefert, auch in
  mehreren Flügen. Fertige Bauten setzt `applyConstructions` beim Aufbau
  jedes Systems ein; das aktuelle System wird danach neu gebaut, Zustand
  und Schiffsposition bleiben. Im Kepler-9-System wird im All nicht
  gebaut.
- **Mehrspieler-Grundlage** (Etappe 6, siehe `docs/MULTIPLAYER.md`):
  zufällige Spieler-ID im Spielstand, alle Bauten und Reparaturen als
  Datensätze mit Besitzer und Zeitstempeln im `ConstructionLog`;
  `exportConstructions`/`importConstructions` gleichen sie
  reihenfolgeunabhängig ab. Fremde Bauten tragen die Kennung ihres
  Besitzers im Namen.

## Kolonien (Roadmap Kolonie 19.12.2026)

Konzept und Entscheidungen: Vault-Notizen Konzept_Kolonie_2026-12-18 und
Roadmap_Kolonie_2026-12-19.

- **Planetenklima** (`vt_world/biome.dart`, `PlanetClimate`): Wasserlinie,
  Felslinie und Feuchte-Verschiebung je Planetenart (gemäßigt wie die
  Heimatwelt, Wüste, Eis, Vulkan, Gestein). `World.planet(seed, climate:)`;
  Oberfläche, Höhleneingänge und Hügel nutzen dieselbe Biom-Regel.
  `surfaceTypeAt` liefert den erzeugten Oberflächentyp ohne Chunk.
- **Planetenscan** (`parts/colony.dart`, `PlanetSurvey`,
  `ui/widgets/planet_scan_panel.dart`): P bzw. Knopf „Scan“, wenn ein
  Planet oder Mond in Radarreichweite ist (Navigationsziel zuerst). Karte
  über den ganzen Umfang (jede 10. Kachel, mit Polen), Biom, Raum, Gefahr
  (nach Zone, Vulkan +1), Reichtum (fest je Körper, unerkundet reicher,
  Allianz ärmer), Wasser/Wald/Fels und Status (`ColonySiteStatus`).
- **Kolonie-Kit** (`Resource.colonyKit`, `vt_content/colony.dart`,
  `ColonyBalance`): an Allianz-Werften (Rolle `shipyard` im Allianz-Raum)
  im Reiter „Kolonie“ des Stationsmenüs.
- **Allianz-Zuweisung** (`AllianceContract`): einmal je Spieler, an jeder
  Allianz-Station; der Planet hängt von der Spieler-ID ab (gemäßigte
  zuerst). Auflagen: Pacht je Spieltag ab Gründung (fehlt Geld, wächst
  die Schuld; bezahlt wird an Allianz-Stationen), Bauradius ums Landepad
  (`colonyBuildRestriction`). Lieferquoten und Kernkraft-Genehmigung
  folgen mit Etappe 5/6.
- **Gründung** (`foundColony`): aus dem Scan, Kit an Bord, in Landeweite.
  Erlaubt in freien und unerkundeten Systemen und auf dem zugewiesenen
  Allianz-Planeten; nicht in Kepler-9, nicht auf Gasriesen, nicht auf
  Körpern mit eigenem Außenposten (eine unbebaute Landezone weicht).
  Die Kolonie ist eine `ExpeditionState` mit `colony: true` und eine
  `Settlement` auf einem ganzen Planeten (`colonyWorldFor`, ohne
  `boundsRadius`); Landeplatz und Schiff stehen wie in Landezonen bei
  `ExpeditionState.shipAnchor`, deshalb gelten Abheben, Laden und Bauen
  unverändert. Das Kit setzt Hütte (Wohnmodul), Generator, Hauptlager mit
  Startvorrat und Forschungsterminal als eigene Gebäude; Erz- und
  Kohle-/Kristalladern liegen je nach Reichtum 16–60 Felder ums Lager.
  Gemäßigte Kolonien (`terran`) sehen aus wie die Heimatwelt und liefern
  Kohle statt Kristall.
- **Siedler** (Etappe 2, `parts/colony_settlers.dart`, `SettlerRole`):
  Passagiermodule (`ModuleKind.passengerCabin`, Frachtslot, `berths`).
  Anwerben im Reiter „Kolonie“ an Allianz-Stationen gegen Handgeld; das
  Angebot hängt von der Stationsrolle ab und ist je Station und Tag
  begrenzt (`ColonyBalance.recruitPool`, `recruited`). Beim Landen in der
  Kolonie steigen sie aus, so weit Hütten Wohnraum bieten (4 je Hütte).
  `ColonyRecord.population` zählt Siedler je Beruf. Arbeitsplätze
  (`colonyJobs`): Agrar 1 je 6 Felder, Bergbau 3 je Lager, Technik je
  Ofen/Raffinerie/Kohlenmeiler (Werft 2), Forschung 4 je Terminal, Handel
  2 je Landepad. Der Arbeitstag (`_colonyWorkday`) läuft beim
  Tageswechsel in allen Kolonien: Felder bestellen und ernten, Stein/Erz
  (+ Kohle bzw. Kristall) fördern, FP und Credits. Besetzte Stationen
  arbeiten 50 % schneller (`_staffFactor`).
- **Verwaltung**: kommt mit den ersten Siedlern, steht als Figur neben dem
  Wohnmodul (`colonyFigures`, nur in ihrer Kolonie sichtbar), meldet sich
  per Funk und vergibt Aufträge (`colonyTasks`: Wohnraum, Felder,
  Vorräte, zehn Siedler) mit Credits und FP als Belohnung.
- **Bedürfnisse und Stufen** (Etappe 3, `parts/colony_needs.dart`,
  `ColonyNeed`, `colonyStages`, `ColonyHardship`): Beim Tageswechsel
  arbeiten die Siedler, dann wird je Kolonie abgerechnet. Waren
  (Nahrung, ab Siedlung Medizin und Stein, ab Kolonie Bauteile und
  Luxusgüter) kommen aus allen Lagern der Kolonie. Wasser: Landekapsel 4
  plus Brunnen je Biom (nahe Wasser doppelt). Wohnraum: Hütten. Strom:
  In Kolonien hängen Hütten als Verbraucher (1) am Netz
  (`_isPowerNodeHere`); `_sampleColonyPower` misst je Netzschritt, wie
  lange sie versorgt sind (mindestens 75 % des Tages).
  Fehlt etwas: Funkmeldung mit Frist (3 Tage, `shortages`), Zufriedenheit
  −12 je fehlendem Bedürfnis (sonst +8), Arbeitsleistung anteilig unter
  50 %, Abwanderung unter 40 %, Krankheit ohne Medizin oder Wasser. Nach
  der Frist Streik (`unrest`, niemand arbeitet), nach 4 Tagen Streik oder
  wenn alle fort sind, ist die Kolonie verloren (`lost`). Bei hoher
  Zufriedenheit und freiem Wohnraum wächst sie (1 Siedler je 2 Tage).
  Aufstieg nach Siedlerzahl und Tagen am Stück ohne Mangel (Siedlung 11
  Siedler und 7 Tage, Kolonie 51 und 14, Stadt 200 und 10 plus Export).
  Weil sich Siedler schnell anwerben lassen, tragen die Tage das Tempo:
  bis zur Stufe Kolonie mindestens 21 Spieltage zu 15 Minuten, also mehr
  als die von Kay gewünschten fünf Stunden (Test „Tempo“).
- **Kolonie-Übersicht** (O bzw. Knopf links oben, `ColonyStatusPanel`):
  Stufe, Zufriedenheit, Berufe mit Arbeitsplätzen, Bedürfnisse mit
  Bedarf, Vorrat und Frist, Weg zur nächsten Stufe.
- **Mehrere Kolonien** (Etappe 4, `parts/colony_balance.dart`): Nur die
  Kolonie, in der der Spieler steht (Planetenszene), tickt jeden Frame.
  Abwesende sammeln ihre Spielzeit in `pendingSeconds` und rechnen sie
  beim Tageswechsel (vor Ernte und Abrechnung) und beim Landen in
  1-s-Schritten nach (`_catchUpColony`): Produktion, Strom (ohne
  Netz-Neuaufbau je Schritt, Solar nach `_virtualTimeOfDay`), Stromstatistik
  und Drohnen. Ein Vergleichstest hält voll simulierte und nachgerechnete
  Tage gleich. Kolonie-Kits entstehen auch in der Werft einer Kolonie;
  Markt ab Siedlung, Werft ab Kolonie (`ColonyBalance.buildingStage`).
  Übersicht aller Kolonien (`coloniesOverview`, `ColoniesOverviewPanel`).
- **Kolonie-Forschung** (Etappe 5): Zweig „Kolonie“ (`TechBranch.frontier`)
  mit Lebenserhaltung (Meilenstein erste Gründung), Hydroponik, Medizin,
  Kernkraft (Stufe Kolonie) und Schachtdrohnen. Neue Gebäude: Heizung und
  Luftfilter (Bedürfnis `lifeSupport` ab Siedlung auf Eis- bzw.
  Vulkanwelten, je 8 Siedler), Wasseraufbereitung (+10 Wasser), Hydroponik
  (+5 Nahrung je Tag), Krankenstation (15 Siedler: halbiert neue Fälle,
  heilt bei voller Betreuung alle) — alle nur mit Strom. Das
  Kernkraftwerk ist wie der Generator ein Kraftwerk mit Brennstoff
  (`fueledPlants`, `fuelsFor`: Kristall, 600 s); in der Allianz-Kolonie
  nur mit Genehmigung. Schachtdrohnen (`TechEffect.crossLevelDrones`):
  findet eine Drohne auf ihrer Ebene nichts, sucht sie über einen
  Förderaufzug in Hub-Reichweite in den Ebenen unter dem Schacht
  (`droneWorkLevel`) und liefert ins Lager ihres Hubs. Medizin entsteht an
  der Werkbank aus Nahrung und Kristall.
- **Wirtschaft** (Etappe 6, `parts/colony_economy.dart`): Spezialität je
  Biom (`ColonyBalance.specialtyFor`): Bergbau bzw. auf gemäßigten Welten
  die Agrar liefert täglich eine Einheit mehr je Siedler. Kolonie-Markt am
  Marktkiosk einer Kolonie (ab Siedlung): Export- und Importliste je Ware;
  die Siedler im Handel setzen 8 Einheiten je Tag um — erst Importe bis
  zum Bedarf für 3 Tage, dann Exporte über der Reserve von 20; Preise aus
  den Grundpreisen einer Handelsstation, Spezialität mit Aufschlag.
  Lieferquote der Allianz-Kolonie (`AllianceContract.quotaDay`): alle 7
  Tage die Spezialität aus den Lagern zu 60 % des Preises, Fehlmengen als
  Strafe auf die Pacht. Orbitaldepot (ab Stufe Kolonie, Tech
  Orbitallogistik): im Orbit Fracht in die Kolonie abladen oder
  Exportware laden (`depotColony`). Kolonie-Transporter
  (`ColonyRecord.freighters`) entstehen in der Werft einer Kolonie und
  fahren eine Handelsroute zu einer Station im System
  (`_tickColonyRoutes`, Fahrzeit nach Entfernung): verkaufen Exporte zu
  deren Ankaufspreisen, kaufen Importe. Im System der Kolonie fliegen sie
  sichtbar im Verband (`colonyFreighterShips`, bis zu vier, mit
  Radar-Kontakt): bis zur halben Rundfahrt zur Station, dann zurück. Die
  Transporter aus Kepler-9 bleiben unverändert.
- **Verlust** (Etappe 7, `parts/colony_loss.dart`, `ColonyLoss`): Geht
  eine Kolonie verloren, entscheiden Bedrohung (bis zur Gegner-Linie nach
  Zone: Allianz 0, frei 1 = Fraktionen, unerkundet 2 = Piraten) und
  Attraktivität (Stufe, Gebäude, Lager). Ab Bedrohung × Attraktivität ≥ 4
  wird sie übernommen (`occupiedBy`, `ransom`): kein Landen, Rückkauf im
  Planetenscan. Sonst Ruine: Lager behalten 40 %, 30 % der Gebäude
  stürzen ein, Drohnen und Produktion enden; mit einem Kit neu gründen
  (`_reviveColony`, gleicher Eintrag, Gebäude bleiben).
- **Ausbau** (Etappe 8): Fusionskraftwerk (Tech Fusionskraft, ab Stufe
  Stadt, 120 Leistung, Gas 900 s; auf Allianz-Land mit derselben
  Genehmigung wie Kernkraft). Zur Stadt gehört laufender Export
  (`lastExportDay` höchstens 2 Tage alt). Ausbauziele ab Stufe Kolonie
  (`CityGoal`, `cityGoalReached`): eigene Station im System (+50 %
  Händlerumsatz), Tor-Anbindung des Systems (Kolonie-Transporter laden
  doppelt), Fusionskraftwerk. Hauptfiguren (`ColonyFigureRole`):
  Verwaltung, ab Siedlung Medizin, ab Kolonie Technik; jede hat jeden Tag
  einen Wunsch (`colonyWishes`), erfüllt +6 % Zufriedenheit und 40 Credits
  (`wishDays`). Die Verwaltung wünscht sich etwas, sobald ihre Aufträge
  erledigt sind. Figuren liegen in `colonyFigures` unter der Körper-ID
  (Verwaltung) bzw. `<Körper>/<Rolle>`.
- **Ruinen** (Etappe 9, `parts/colony_ruins.dart`, `AncientRuins`): Etwa
  30 % der Planeten und Monde in freien und unerkundeten Systemen tragen
  eine alte Ruine (`hasAncientRuin`, fest je Körper), die beim Erzeugen
  von Landezone bzw. Kolonie-Welt an `AncientRuins.anchor` steht. Einmal
  erforschen (`exploredRuins`) bringt Fundstücke und ein Fragment
  (`StatId.ancientFragments`); Fragmente sind die Meilensteine des Zweigs
  Altertum (Alte Baukunst, Alte Heilkunst, Alte Bergbautechnik). Ruinen
  anderer Spieler (`ForeignRuin`, siehe `docs/MULTIPLAYER.md`) lassen sich
  im Scan plündern oder mit einem Kit übernehmen.
- **Standortwahl** (nach der Roadmap, `ColonyRecord.site`): Der Scan zeigt
  den gewählten Standort samt Umgebung (`ColonySiteReport`: Wasser, Wald,
  Fels im Umkreis `siteReportRadius`) und bis zu drei Vorschläge
  (`suggestColonySites`). Tipp auf die Karte oder N wählt um; `clampSite`
  rastet auf die Kartenzellen ein und hält `sitePolarMargin` zum Polareis.
  Die Kolonie-Welt ist `World.planet(…, origin: site)`: Gelände und Pole
  sind verschoben, Startzone, Landepad und alle Kolonie-Anker bleiben bei
  (0, 0). Eigene Kolonien, ihre Ruinen und fremde Ruinen haben einen
  festen Standort.
- **Spielstand v5**: `colonies` (Kolonien und Zuweisung) wird vor den
  Siedlungen geladen, damit Kolonie-Körper ihren ganzen Planeten statt
  einer Landezone bekommen; v3/v4 laden weiter.

## Planetenform und Zoom (29.11.2026)

- **Umlaufende Welten** (`World.planet`, Kays Entscheidung „Variante 2 für
  alle Welten“): Die Heimatwelt läuft in Ost-West-Richtung um
  (`planetCircumference` = 1680 Kacheln, ein gemeinsames Vielfaches aller
  Rauschskalen — das Rauschen ist in x periodisch, die Naht unsichtbar).
  Nord und Süd enden ab |y| = 300 im Polareis (unbegehbar, davor ein
  Schneegürtel). x-Koordinaten werden auf den Grundbereich zurückgerechnet
  (`wrapX`); die Spielfigur wird an der Naht versetzt. Weil Reichweiten von
  Lagern, Strom und Drohnen nicht über die Naht rechnen, wird in 24 Kacheln
  Abstand zur Naht nicht gebaut. Spätere Kolonie-Welten nutzen dieselbe
  Form; die Landezonen im Startsystem bleiben kleine Quadrate.
- **Zoom**: drei Stufen auf dem Planeten und in Landezonen (Mausrad, +/−,
  Knöpfe neben der Minikarte), möglichst mit ganzzahliger Pixelgröße.

## Siedlungen, Außenposten, Transporter (29.11.2026)

- **`Settlement`** (`parts/settlement.dart`) bündelt alles, was zu einer
  bebauten Welt gehört: Welt, Lager, Generatoren, Akkus, Netze, Pumpen,
  Felder, Produktion, eigene Gebäude, Drohnen, Erkundung. Die Heimatwelt ist
  `home`, jede Landezone eine weitere Siedlung (`settlements[bodyId]`).
- Die bekannten Felder der Spielklasse (`storages`, `drones`,
  `simulationWorld` …) sind Getter auf die **aktive** Siedlung (`site`).
  `_inSite(s, …)` schaltet vorübergehend um; so tickt `update` Produktion,
  Strom, Drohnen und Pumpen **aller** Siedlungen mit demselben Code.
- **Landezonen** sind seit Kays Wunsch „Volles Bauen“ normale
  Planetenszenen (`GameMode.planet`, kein eigener Modus mehr): Beim Landen
  zeigt die eine `TileSpriteMapComponent` per `show()` die Zonenwelt mit
  Biom-Bildern und Rand; der Nebel bekommt den Tracker der Zone. Das Schiff
  steht auf einem fest platzierten Landepad (nicht „eigen“), dazu ein
  Fundstück. Bewohner und Dorf-Tutorial gibt es nur auf der Heimatwelt.
- **Transporter** (`parts/freight.dart`, Routen in
  `vt_system/freight_route.dart`): in der Werft gebaut, am eigenen Landepad
  eines Außenpostens angefordert. Sie laden aus Lagern in Reichweite dieses
  Pads, fliegen sichtbar (Flugszene, Radar, Systemkarte) zur Heimatwelt und
  entladen in Lager in Reichweite des eigenen Heimat-Landepads. Die Route
  nutzt Ringbahnen und Speichen, wo sie schneller sind, und meidet die
  Sonne. Sie wird bei jedem Abflug neu geplant und endet dort, wo das Ziel
  beim Eintreffen steht.
- Seit Spielstand v3: Heimat-Daten wie bisher auf oberster Ebene, Landezonen
  unter `outposts`, Transporter unter `freighters`.

Spielstand: `lib/game/save_game.dart` sichert Änderungen gegenüber der aus
dem Seed erzeugten Welt plus Spielerzustand (Autosave alle zwei Minuten und
nach dem Schlafen, `shared_preferences`, im Web LocalStorage).

## Grafik

Alle 314 Sprites erzeugt `python3 tools/art/build_pixel_art.py` aus den
Vektor- und Materialmodellen in `tools/art/modern_art.py` (Pillow + librsvg).
64 Texturpixel je Kachel entsprechen weiterhin 16 logischen Grafikeinheiten
bzw. 32 Welteinheiten. Die Darstellung verwendet Texturfilterung; Positionen
im All werden nicht mehr auf grobe Sprite-Pixel gerundet. Das Manifest enthält
`textureScale: 4`, physische und logische Größen sowie Atlaslayouts.
Das Skript spiegelt `assets/pixel-art/` nach
`apps/void_trader/assets/pixel-art/`. Details und Rebuild-Prüfungen:
[`assets/pixel-art/README.md`](../assets/pixel-art/README.md).

Die ursprünglichen Kenney-Packs (CC0) bleiben als Stilreferenz erhalten;
`--legacy-preview` rendert die alte Grafik ausschließlich unter `tools/art/out/`.
Vergleich und Spielansichten: [`docs/art/`](art/README.md).

Das App-Icon (32×32 Pixel, Pionier über der Heimatwelt) erzeugt
`python3 tools/art/app_icon.py` und schreibt es in alle Zielgrößen: Android
(`ic_launcher` + adaptives Icon), Web (Favicon, PWA-Icons inkl. maskierbar),
Linux-Fenster und `assets/app_icon.png` für den Startdialog.

## Tasten

WASD laufen · E/Klick benutzen und reden · Leertaste abbauen · N Acker ·
Q essen · Z schlafen (an der Hütte) · K Tech-Tree · O Kolonie-Übersicht · H Tutorial · Esc schließen ·
+/−/Mausrad Zoom · F1 Debug-Karte · F2 drei Stunden vorspulen ·
F3 Entwicklermodus (alles freigeschaltet).

Im Schiff: W/S Schub und Bremse · A/D drehen · Leertaste Werkzeug · F Feuer ·
R Rakete · T Raketentyp · G Drohnen ·
E andocken, abdocken, landen, Reiseroute einsteigen bzw. am nächsten Ausstieg
halten (zweimal: sofort aussteigen), Wrack durchsuchen ·
M Systemkarte (Knopf Galaxie: Galaxiekarte, Tipp im Kreis = Sprungziel) · J Sprungantrieb laden · P Planetenscan (N: nächster Standortvorschlag) · O Kolonien · Klick/Tipp auf einen Ort setzt das Ziel · H Tutorial ·
Esc schließen.

In einer Landezone: WASD laufen · Leertaste abbauen · E Fundstück durchsuchen
bzw. am Schiff abheben · L Rucksack in den Frachtraum.

Details zur Rollenverteilung: siehe Vault-Notizen
Framework_Vermerk_Dart_Flutter_Flame_2026-08-04,
Roadmap_Reboot_Planetenoberflaeche_2026-08-04 und
Konzept_Neustart_Kolonie_2026-11-28.
