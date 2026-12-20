# Void Trader — Spielgrafik

314 reproduzierbar gerenderte 2D-Sprites: Gelände und vier fremde Biome,
Gebäude, Figuren, Pflanzen, Schiffe, Stationen, Himmelskörper und Effekte.
Der Verzeichnisname `pixel-art` bleibt für bestehende Asset-Referenzen erhalten.

## Neu rendern

Benötigt Python 3, **Pillow ≥ 10.1** und **librsvg** (`rsvg-convert`).
Unter Arch: `sudo pacman -S python-pillow librsvg`.

```bash
python3 tools/art/build_pixel_art.py
python3 -m unittest discover -s tools/art -v
```

`tools/art/modern_art.py` beschreibt die Modelle als Vektorgeometrie mit
Materialverläufen, Paneelen, Nieten, Glas, Vegetation und Kontaktverschattung.
Planeten, Asteroiden und atmosphärische Effekte werden mit kontinuierlicher
Beleuchtung und deterministischen Oberflächendetails gerendert. Die Grafiken
werden neu berechnet, nicht aus alten Bitmaps hochskaliert. Kein KI-Dienst,
Netzwerkzugriff oder API-Schlüssel ist zum Rendern erforderlich.

Die ursprünglichen Formen, Rollen und Farbfamilien bleiben die Grundlage:
helle Metallrümpfe mit roten Flügeln, orange Frachter, kühle Solarflächen,
warme Dorfhäuser und grüne Vegetation. Einige Farben sind etwas gedämpfter,
damit zusätzliche Materialdetails in der Spielansicht lesbar bleiben.

## Auflösung und Integration

- `layout.json` definiert die **logischen** Bildgrößen und Dateinamen.
- `manifest.json`: `tileSize: 16`, `textureScale: 4`; pro Sprite stehen die
  physische `size`, die bisherige `logicalSize` und gegebenenfalls Atlasdaten.
- Eine Geländekachel ist jetzt **64 × 64 px**, ein Schiffsframe **96 × 96 px**.
  Das Spiel zeichnet weiterhin 32 Welteinheiten je Geländekachel bzw.
  48 Welteinheiten je Schiff. Kollisionen und Gebäudeflächen bleiben gleich.
- Schiffe, Frachter, Raketen und Reiseroutenringe behalten 32 Richtungen;
  Asteroiden behalten 4 Varianten × 3 Materialien; Explosionen 5 Frames.
- `space_sprites.dart` wandelt logische Quellrechtecke zentral in Texturpixel
  um. Direkte Atlas-Ausschnitte müssen diese Umrechnung ebenfalls beachten.
- Boden, Figuren und Drohnen zeichnen das gesamte Bild auf ihre vorhandene
  Zielfläche. Die Sprite-Paints verwenden gefilterte Darstellung. Weltraum-
  Sprites werden nicht mehr auf das alte grobe Pixelraster gerundet.

Der Build schreibt hierher und spiegelt ausschließlich die erzeugten Dateien
nach `apps/void_trader/assets/pixel-art/`. **Beide Ordner gehören in denselben
Commit.** Keine Einzeländerungen in der App-Kopie vornehmen.

Neue Modelle brauchen einen Eintrag in `tools/art/layout.json` und eine
Renderfunktion in `modern_art.py`; unbekannte Modelle brechen den Build ab.
Tests prüfen Vollständigkeit, gleiche Kopien, Größen, Transparenz, Atlasränder,
Reproduzierbarkeit und ein Budget von 32 MiB unkomprimierten RGBA-Texturen.

## Vorschauen und alte Referenz

Der normale Build erzeugt lesbare Übersichten pro Kategorie unter
`tools/art/out/{buildings,space,objects,characters,tiles}.png`.
Ein Vorher/Nachher-Vergleich liegt unter
[`docs/art/modern-art-comparison.png`](../../docs/art/modern-art-comparison.png).

```bash
python3 tools/art/build_pixel_art.py --legacy-preview
python3 tools/art/compare_art.py
```

Dieser optionale Referenzlauf schreibt die frühere 16-px-Grafik nach
`tools/art/out/legacy/`, **nicht** in die Spiel-Assets. Die ursprünglichen
Kenney-Quellen (CC0) und Lizenzen bleiben unter `tools/art/vendor/` erhalten.
