# Void Trader — Pixel-Art-Assets

Kanonischer Ablageort für Spiel-Grafiken. Seit dem Konzept-Neustart
(28.11.2026) werden alle Sprites **reproduzierbar erzeugt**:

```bash
python3 tools/art/build_pixel_art.py
```

Das Skript

- schneidet Wiese, Wege, Bäume, Häuser, Zäune, Brunnen, Truhen und Figuren
  aus Kenney „Tiny Town“ und „Tiny Dungeon“ aus (CC0, Lizenzen unter
  `tools/art/vendor/`),
- zeichnet alles Fehlende (Wasser, Fels, Erz, Acker, Pflanzen und die
  Sci-Fi-Gebäude) in derselben Palette mit automatischer Konturlinie,
- schreibt `manifest.json` mit Größe und Quelle je Sprite,
- spiegelt den Ordner nach `apps/void_trader/assets/pixel-art/`, denn Flutter
  bündelt nur Assets innerhalb des Package-Verzeichnisses (echte Kopie, kein
  Symlink),
- legt eine Kontaktübersicht unter `tools/art/out/contact_sheet.png` ab.

Grafiken nicht von Hand in den App-Ordner kopieren — Änderungen gehören ins
Skript.

Raster: 16 × 16 px je Kachel; das Spiel skaliert ganzzahlig und ohne
Glättung.
