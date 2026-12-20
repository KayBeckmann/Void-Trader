# Grafiküberarbeitung, Dezember 2026

Die 314 Spiel-Sprites wurden aus neuen, reproduzierbaren 2D-Modellen
gerendert. Formen und Farbfamilien orientieren sich an der bisherigen Grafik;
feinere Geometrie, Materialien, Glas, Oberflächendetails und weichere
Beleuchtung ersetzen das grobe 16-Pixel-Raster. Vierfache Kantenauflösung
bedeutet 16-mal so viele Texturpixel, bei gleichen Objektgrößen im Spiel.

![Vorher und nachher](modern-art-comparison.png)

## Im Spiel

Die folgenden Aufnahmen stammen aus dem lokalen Release-Web-Build.

![Planetenoberfläche](modern-art-surface.png)

![Weltraum](modern-art-space.png)

## Prüfung

- Alle Asset-Pfade und logischen Größen bleiben erhalten, ebenso die
  32 Richtungen der Schiffs-, Raketen- und Ringatlanten.
- Vier Python-Prüfungen kontrollieren alle 314 Dateien, die identische
  Flutter-Kopie, Alpha, Größen, Atlasränder und deterministische Neuerzeugung.
- Zwei Flutter-Rendertests prüfen tatsächliche Canvas-Ausgabe: letzter
  Schiffsframe, unveränderte Weltgröße und skalierte generierte Planeten.
- Flutter-Analyse und Release-Web-Build bestanden, ebenso alle **493 App-Tests**
  und **112 Systemtests**. Claudes Hyperraum-Stand wurde vor diesen Prüfungen
  auf dem Grafikbranch integriert.
- Browserprüfung: Oberfläche, Bewegung, Laden eines Weltraum-Spielstands,
  Schiffsdrehung und Flug. Keine JavaScript-Fehler oder fehlenden Ressourcen.
  Der lokale Test bedient CanvasKit aus den mitgebauten Dateien.
- Die Assets wurden auch bei 390 × 844 geprüft. Die vorhandenen HUD-Panels
  überlagern sich dort teilweise; diese UI-Anordnung gehört nicht zur
  Grafiküberarbeitung.

PNG-Paket: rund 3,4 MB; unkomprimierte RGBA-Texturen: rund 25,5 MiB.
Das sind keine gemessenen GPU-Speicherwerte oder FPS-Garantien.
Anleitung zum erneuten Rendern: [Asset-README](../../assets/pixel-art/README.md).
