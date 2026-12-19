# Mehrspieler-Grundlage (Roadmap Galaxie, Etappe 6)

Stand 01.12.2026: Es gibt noch keinen Server. Das Spiel ist so gebaut, dass
ein späterer Galaxie-Server die gemeinsame Galaxie halten kann, ohne das
Datenmodell umzubauen.

## Was alle gleich haben

- **Galaxie:** `Galaxy.standard(seed: Galaxy.defaultSeed)` erzeugt für alle
  dieselben Systeme, Tore, Stationen und Schäden. Der Server muss das nicht
  speichern, nur den Seed kennen.
- **Start nach dem Tutorial:** fester Neustart (`GalaxyStart`), Ankunft in
  Vesta.

## Was Spieler verändern

Alles, was Spieler im All bauen oder reparieren, ist ein Datensatz
`SpaceConstruction` (`packages/vt_system/lib/src/construction.dart`):

| Feld | Bedeutung |
|---|---|
| `id` | `<Spieler-ID>-<laufende Nummer>`, weltweit eindeutig |
| `kind` | `station`, `ring`, `gate`, `repair` |
| `system` | System-ID, in dem gebaut wird |
| `owner` | Spieler-ID (12 Hex-Zeichen, zufällig beim ersten Start) |
| `at` / `upd` | erstellt / zuletzt geändert, Millisekunden seit 1970 |
| `x`, `y`, `r` | Ort bzw. Ringradius |
| `target` | Tor: Zielsystem |
| `key`, `segment` | Reparatur: Schlüssel des Ausstiegs bzw. Abschnitts |
| `missing` | noch fehlendes Material; fehlt das Feld, ist der Bau fertig |

Fertige Datensätze setzt `applyConstructions` beim Aufbau jedes Systems ein.
Ein Tor wirkt in beiden Systemen (`Galaxy.addLink`).

## Abgleich

`ConstructionLog` hält eigene und fremde Datensätze.

- **Hochladen:** `changesSince(zeitpunkt, ownerId: ich)` liefert eigene neue
  oder geänderte Datensätze. Im Spiel: `exportConstructions(since: …)`.
- **Herunterladen:** `merge(datensätze)` übernimmt fremde Datensätze. Im
  Spiel: `importConstructions(json)`. Es baut das aktuelle System neu, wenn
  es betroffen ist.
- **Regel bei gleicher ID:** Der neuere Stand (`upd`) gewinnt, bei
  Gleichstand der weiter fortgeschrittene (weniger `missing`). Damit ist
  das Ergebnis unabhängig von der Reihenfolge, und zweimal übernehmen
  ändert nichts.

## Vorschlag für den späteren Server

```text
GET  /galaxy/{seed}/constructions?since={ms}   → [SpaceConstruction …]
POST /galaxy/{seed}/constructions              ← [SpaceConstruction …] (nur eigene)
```

Offen, bevor ein Server entsteht:

- Anmeldung und Vertrauen: Der Server muss prüfen, dass `owner` zum
  angemeldeten Spieler passt, und Mengen bzw. Kosten plausibel finden.
- Konflikte am selben Ort: zwei Stationen dicht beieinander, zwei Tore auf
  derselben Verbindung. Heute verhindert das nur die Prüfung im eigenen
  Spiel.
- Geteilte Baustellen: Mehrere Spieler beliefern dieselbe Baustelle. Dafür
  braucht es Lieferungen als eigene Ereignisse statt eines `missing`-Stands.
- Markt und Wirtschaft sind lokal; Preise reagieren nicht auf andere
  Spieler.

## Ruinen verlorener Kolonien (Roadmap Kolonie, Etappe 9)

Verlorene Kolonien, die nicht übernommen wurden, sind Ruinen. Sie werden
als eigener Datensatz abgeglichen (`ForeignRuin`, `parts/colony_ruins.dart`):

| Feld | Bedeutung |
|---|---|
| `owner` | Spieler-ID der verlorenen Kolonie |
| `body`, `system` | Himmelskörper und System |
| `name` | Name der Kolonie |
| `loot` | plünderbarer Rest (halber Lagerbestand beim Export) |
| `plundered` | nur lokal: schon geplündert |

- **Hochladen:** `exportColonyRuins()` liefert die eigenen Ruinen.
- **Herunterladen:** `importColonyRuins(json)` übernimmt fremde Ruinen;
  eigene und solche auf eigenen Kolonien werden übergangen, ein schon
  geplünderter Stand bleibt geplündert.
- Im Spiel: Planetenscan zeigt „Ruine eines anderen Spielers“, plündern
  (einmal, in Landeweite) oder mit einem Kolonie-Kit übernehmen.

Offen für den Server: Wer zuerst übernimmt, gewinnt; die Ruine müsste dann
für alle anderen verschwinden.
