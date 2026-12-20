#!/usr/bin/env python3
"""Baut die Spielgrafik von Void Trader reproduzierbar.

Standard: moderne 2D-Modelle aus modern_art.py, 64 Texturpixel pro
16 logischen Kacheleinheiten. Die ursprünglichen Modelle unten bleiben
als Referenz erhalten: --legacy-preview rendert sie nur nach tools/art/out/,
ohne die ausgelieferten Assets zu verändern.

Quellen der alten Referenzgrafik:
- Kenney "Tiny Town" und "Tiny Dungeon" (CC0, siehe vendor/*/License.txt)
  liefern Wiese, Wege, Bäume, Häuser, Zäune, Brunnen, Truhen und Figuren.
- Alles, was die Packs nicht haben (Wasser, Fels, Erz, Acker, Pflanzen und
  die Sci-Fi-Gebäude), wird hier in derselben Palette gezeichnet. Eine
  automatische Konturlinie in der Kenney-Umrissfarbe hält den Stil einheitlich.

Aufruf (aus dem Repo-Wurzelverzeichnis):

    python3 tools/art/build_pixel_art.py

Schreibt in den kanonischen Ordner assets/pixel-art/ (mit manifest.json),
spiegelt ihn nach apps/void_trader/assets/pixel-art/ (Flutter bündelt nur
Assets im Package-Verzeichnis) und legt eine Kontaktübersicht unter
tools/art/out/ ab (nicht versioniert).
"""

from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw

import space_art

ROOT = Path(__file__).resolve().parents[2]
VENDOR = Path(__file__).resolve().parent / "vendor"
OUT = ROOT / "assets" / "pixel-art"
APP_COPY = ROOT / "apps" / "void_trader" / "assets" / "pixel-art"
PREVIEW = Path(__file__).resolve().parent / "out"

T = 16

# Palette aus den Kenney-Packs (Endesga-artig).
OUTLINE = (63, 38, 49, 255)
NAVY = (38, 43, 68, 255)
GRASS = (132, 198, 105, 255)
GRASS_DARK = (71, 159, 74, 255)
GRASS_MID = (101, 165, 86, 255)
GRASS_LIGHT = (139, 216, 125, 255)
DIRT = (234, 165, 108, 255)
DIRT_MID = (207, 130, 84, 255)
DIRT_DARK = (189, 108, 74, 255)
BROWN = (118, 59, 54, 255)
STONE_LIGHT = (192, 203, 220, 255)
STONE = (139, 155, 180, 255)
STONE_DARK = (90, 105, 136, 255)
STONE_DEEP = (82, 96, 124, 255)
WHITE = (228, 237, 249, 255)
RED = (228, 69, 55, 255)
RED_DARK = (195, 75, 53, 255)
YELLOW = (253, 190, 83, 255)
ORANGE = (227, 134, 40, 255)
BLUE = (0, 154, 220, 255)
BLUE_LIGHT = (118, 228, 255, 255)
BLUE_DEEP = (28, 104, 170, 255)
TEAL = (67, 225, 179, 255)
TEAL_DARK = (37, 149, 106, 255)
CREAM = (252, 188, 143, 255)
PURPLE = (155, 76, 163, 255)
CLEAR = (0, 0, 0, 0)

manifest: dict[str, dict] = {}


def sheet(name: str) -> Image.Image:
    return Image.open(VENDOR / name / "tilemap_packed.png").convert("RGBA")


TOWN = sheet("kenney_tiny_town")
DUNGEON = sheet("kenney_tiny_dungeon")


def cut(src: Image.Image, index: int) -> Image.Image:
    col, row = index % 12, index // 12
    return src.crop((col * T, row * T, col * T + T, row * T + T))


def save(img: Image.Image, rel: str, source: str) -> None:
    path = OUT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    manifest[rel] = {"size": list(img.size), "source": source}


def new(w: int, h: int, fill=CLEAR) -> Image.Image:
    return Image.new("RGBA", (w, h), fill)


def outline(img: Image.Image, color=OUTLINE) -> Image.Image:
    """Färbt jeden sichtbaren Randpixel (Nachbar transparent oder Bildrand)
    in der Umrissfarbe — der typische Kenney-Look."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] == 0:
                continue
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h or src[nx, ny][3] == 0:
                    dst[x, y] = color
                    break
    return out


def diff_overlay(edge: Image.Image, base: Image.Image) -> Image.Image:
    """Nur die Pixel, in denen sich eine Kantenkachel von der Grundkachel
    unterscheidet — ergibt eine Grasfransen-Überlagerung."""
    out = new(T, T)
    e, b, o = edge.load(), base.load(), out.load()
    for y in range(T):
        for x in range(T):
            if e[x, y] != b[x, y]:
                o[x, y] = e[x, y]
    return out


def rng(seed: int):
    state = seed & 0xFFFFFFFF

    def next_int(n: int) -> int:
        nonlocal state
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF
        return state % n

    return next_int


# --------------------------------------------------------------------------
# Gelände
# --------------------------------------------------------------------------

def build_terrain() -> None:
    for i, idx in enumerate((0, 0, 1, 2)):
        save(cut(TOWN, idx), f"tiles/grass_{i}.png", f"kenney_tiny_town#{idx}")
    dirt = cut(TOWN, 25)
    save(dirt, "tiles/dirt.png", "kenney_tiny_town#25")
    save(cut(TOWN, 43), "tiles/path_stone.png", "kenney_tiny_town#43")
    for side, idx in (("n", 13), ("s", 37), ("w", 24), ("e", 26)):
        save(diff_overlay(cut(TOWN, idx), dirt), f"overlays/fringe_{side}.png", f"kenney_tiny_town#{idx} (Differenz)")
    for corner, idx in (("nw", 39), ("ne", 40), ("se", 41), ("sw", 42)):
        save(diff_overlay(cut(TOWN, idx), dirt), f"overlays/nub_{corner}.png", f"kenney_tiny_town#{idx} (Differenz)")

    # Höhlenboden und Treppe aus Tiny Dungeon.
    for i, idx in enumerate((48, 49, 51)):
        save(cut(DUNGEON, idx), f"tiles/cave_floor_{i}.png", f"kenney_tiny_dungeon#{idx}")
    save(cut(DUNGEON, 37), "tiles/slope.png", "kenney_tiny_dungeon#37")

    save(new(T, T, (11, 13, 20, 255)), "tiles/empty.png", "eigen")

    # Wasser, zwei Animationsphasen.
    for frame in range(2):
        img = new(T, T, BLUE)
        d = img.load()
        r = rng(77 + frame * 13)
        for y in range(T):
            for x in range(T):
                if (x + y * 3 + frame * 5) % 11 == 0:
                    d[x, y] = BLUE_DEEP
        for _ in range(4):
            x, y = r(T - 3), r(T)
            for k in range(3):
                d[(x + k) % T, y] = BLUE_LIGHT
        save(img, f"tiles/water_{frame}.png", "eigen")

    # Uferkanten: heller Schaum direkt am Land, darunter dunklere Kante.
    for side in ("n", "s", "w", "e"):
        img = new(T, T)
        d = img.load()
        for i in range(T):
            for depth, color in ((0, WHITE), (1, BLUE_LIGHT)):
                if (i + depth) % 5 == 4 and depth == 0:
                    color = BLUE_LIGHT
                if side == "n":
                    d[i, depth] = color
                elif side == "s":
                    d[i, T - 1 - depth] = color
                elif side == "w":
                    d[depth, i] = color
                else:
                    d[T - 1 - depth, i] = color
        save(img, f"overlays/foam_{side}.png", "eigen")

    # Acker: Furchen in Erdtönen.
    img = new(T, T, DIRT_MID)
    d = img.load()
    for y in range(T):
        for x in range(T):
            if y % 4 == 0:
                d[x, y] = DIRT_DARK
            elif y % 4 == 1:
                d[x, y] = BROWN if x % 5 == 2 else DIRT_DARK
            elif (x * 7 + y * 3) % 13 == 0:
                d[x, y] = DIRT
    save(img, "tiles/farmland.png", "eigen")

    # Felswand unter Tage: dunkles, kantiges Gestein.
    for i in range(2):
        img = new(T, T, STONE_DEEP)
        d = img.load()
        r = rng(400 + i * 17)
        for _ in range(7):
            cx, cy, w = r(T), r(T), 2 + r(4)
            for k in range(w):
                d[(cx + k) % T, cy] = STONE_DARK
                d[(cx + k) % T, (cy + 1) % T] = NAVY
        for _ in range(5):
            d[r(T), r(T)] = STONE
        save(img, f"tiles/rock_wall_{i}.png", "eigen")


# --------------------------------------------------------------------------
# Objekte auf einer Kachel (über die Grundkachel gezeichnet)
# --------------------------------------------------------------------------

def boulder(seed: int, speck=None) -> Image.Image:
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.ellipse((1, 3, 14, 15), fill=STONE)
    dr.ellipse((3, 2, 12, 11), fill=STONE_LIGHT)
    dr.rectangle((2, 12, 13, 14), fill=STONE_DARK)
    d = img.load()
    r = rng(seed)
    for _ in range(3):
        x, y = 3 + r(9), 5 + r(6)
        d[x, y] = STONE_DARK
    if speck:
        for _ in range(6):
            x, y = 3 + r(10), 4 + r(9)
            if d[x, y][3]:
                d[x, y] = speck
                if x + 1 < T and d[x + 1, y][3]:
                    d[x + 1, y] = YELLOW
    return outline(img)


def build_objects() -> None:
    for i, idx in enumerate((4, 16, 28, 4)):
        save(cut(TOWN, idx), f"objects/tree_{i}.png", f"kenney_tiny_town#{idx}")
    for i, idx in enumerate((3, 15, 27)):
        save(cut(TOWN, idx), f"objects/tree_autumn_{i}.png", f"kenney_tiny_town#{idx}")
    save(cut(TOWN, 5), "objects/bush.png", "kenney_tiny_town#5")
    save(cut(TOWN, 17), "objects/sprout.png", "kenney_tiny_town#17")
    save(cut(TOWN, 29), "objects/mushroom.png", "kenney_tiny_town#29")
    save(boulder(11), "objects/rock_0.png", "eigen")
    save(boulder(29), "objects/rock_1.png", "eigen")
    save(boulder(53, speck=ORANGE), "objects/ore.png", "eigen")
    # Kohle: derselbe Brocken, aber dunkel mit schwarzen Flözen.
    coal = boulder(61)
    px = coal.load()
    recolor = {STONE: STONE_DEEP, STONE_LIGHT: STONE_DARK, STONE_DARK: NAVY}
    for y in range(T):
        for x in range(T):
            if px[x, y] in recolor:
                px[x, y] = recolor[px[x, y]]
    r = rng(67)
    for _ in range(7):
        x, y = 3 + r(10), 4 + r(9)
        if px[x, y][3] and px[x, y] != OUTLINE:
            px[x, y] = OUTLINE
    save(coal, "objects/coal.png", "eigen")

    # Höhleneingang: dunkles Loch mit Steinkranz und Leitersprossen.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.ellipse((0, 2, 15, 15), fill=STONE)
    dr.ellipse((2, 4, 13, 13), fill=NAVY)
    dr.ellipse((4, 6, 11, 12), fill=(20, 18, 30, 255))
    for y in (7, 10):
        dr.line((6, y, 9, y), fill=DIRT_DARK)
    save(outline(img), "objects/cave_entrance.png", "eigen")

    # Pflanzenstufen: Saat, Keimling, Staude, reif mit Frucht.
    stages = []
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    for x, y in ((4, 11), (11, 7), (8, 13)):
        dr.rectangle((x - 1, y - 1, x + 1, y), fill=DIRT_DARK)
        dr.point((x, y - 1), fill=GRASS_LIGHT)
    stages.append(img)
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    for x in (4, 11):
        dr.rectangle((x - 2, 9, x - 1, 11), fill=GRASS)
        dr.rectangle((x + 1, 8, x + 2, 10), fill=GRASS_LIGHT)
        dr.rectangle((x, 10, x, 13), fill=GRASS_DARK)
    stages.append(outline(img))
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    for x in (4, 11):
        dr.rectangle((x, 6, x, 14), fill=GRASS_DARK)
        dr.ellipse((x - 4, 5, x, 10), fill=GRASS)
        dr.ellipse((x, 7, x + 4, 12), fill=GRASS_MID)
    stages.append(outline(img))
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    for x in (4, 11):
        dr.rectangle((x, 6, x, 14), fill=GRASS_DARK)
        dr.ellipse((x - 4, 7, x, 12), fill=GRASS)
        dr.ellipse((x - 3, 1, x + 3, 7), fill=RED)
        dr.point((x - 1, 3), fill=CREAM)
    stages.append(outline(img))
    for i, stage in enumerate(stages):
        save(stage, f"crops/crop_{i}.png", "eigen")


# --------------------------------------------------------------------------
# Gebäude (Größe = Grundfläche in Kacheln × 16 px)
# --------------------------------------------------------------------------

def compose(tiles: list[list[int | None]], src=TOWN) -> Image.Image:
    h, w = len(tiles), len(tiles[0])
    img = new(w * T, h * T)
    for y, row in enumerate(tiles):
        for x, idx in enumerate(row):
            if idx is not None:
                img.alpha_composite(cut(src, idx), (x * T, y * T))
    return img


def sci_panel(img: Image.Image, box, fill=STONE, shade=STONE_DARK) -> None:
    dr = ImageDraw.Draw(img)
    x0, y0, x1, y1 = box
    dr.rectangle(box, fill=fill)
    dr.line((x0, y1, x1, y1), fill=shade)
    dr.line((x1, y0, x1, y1), fill=shade)
    dr.line((x0, y0, x1, y0), fill=STONE_LIGHT)


def build_buildings() -> None:
    # Dorfhäuser aus Tiny-Town-Teilen (3×3): zwei Dachreihen, eine Wandreihe.
    save(compose([[52, 53, 54], [64, 67, 66], [84, 86, 84]]), "buildings/house_red.png", "kenney_tiny_town (zusammengesetzt)")
    save(compose([[48, 49, 50], [60, 63, 62], [88, 90, 88]]), "buildings/house_blue.png", "kenney_tiny_town (zusammengesetzt)")
    save(compose([[48, 51, 50], [60, 61, 62], [76, 78, 79]]), "buildings/workshop.png", "kenney_tiny_town (zusammengesetzt)")
    save(compose([[52, 54], [73, 87]]), "buildings/hut.png", "kenney_tiny_town (zusammengesetzt)")

    save(cut(TOWN, 104), "buildings/well.png", "kenney_tiny_town#104")
    save(cut(TOWN, 83), "buildings/notice_board.png", "kenney_tiny_town#83")
    save(cut(TOWN, 103), "buildings/ladder.png", "kenney_tiny_town#103")
    save(cut(TOWN, 94), "objects/beehive.png", "kenney_tiny_town#94")
    save(cut(DUNGEON, 89), "buildings/storage.png", "kenney_tiny_dungeon#89")
    save(cut(DUNGEON, 82), "objects/barrel.png", "kenney_tiny_dungeon#82")
    save(cut(DUNGEON, 57), "buildings/wall.png", "kenney_tiny_dungeon#57")
    for name, idx in (("h", 81), ("v", 58), ("post", 47)):
        save(cut(TOWN, idx), f"buildings/fence_{name}.png", f"kenney_tiny_town#{idx}")

    # Werkbank: Holztisch mit Werkzeug.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((0, 6, 15, 11), fill=DIRT_MID)
    dr.rectangle((0, 6, 15, 7), fill=DIRT)
    dr.rectangle((1, 12, 3, 15), fill=DIRT_DARK)
    dr.rectangle((12, 12, 14, 15), fill=DIRT_DARK)
    dr.rectangle((2, 2, 7, 5), fill=STONE)
    dr.rectangle((4, 1, 5, 5), fill=DIRT_DARK)
    dr.rectangle((9, 3, 13, 5), fill=RED_DARK)
    dr.rectangle((10, 2, 11, 5), fill=STONE_LIGHT)
    save(outline(img), "buildings/workbench.png", "eigen")

    # Marktstand (2×2): gestreiftes Vordach, Theke mit Waren.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((2, 12, 29, 30), fill=DIRT_MID)
    dr.rectangle((2, 12, 29, 15), fill=DIRT_DARK)
    dr.rectangle((4, 4, 5, 22), fill=BROWN)
    dr.rectangle((26, 4, 27, 22), fill=BROWN)
    for i in range(7):
        dr.rectangle((1 + i * 4, 1, 4 + i * 4, 8), fill=RED if i % 2 == 0 else WHITE)
    dr.line((1, 8, 30, 8), fill=RED_DARK)
    for x, color in ((8, YELLOW), (13, GRASS), (18, ORANGE), (23, RED)):
        dr.ellipse((x - 2, 17, x + 2, 21), fill=color)
    dr.rectangle((5, 23, 26, 29), fill=DIRT)
    dr.line((5, 26, 26, 26), fill=DIRT_DARK)
    save(outline(img), "buildings/market.png", "eigen")

    # Forschungsterminal (2×2) in drei Ausbaustufen: Konsole mit Bildschirm
    # und Antenne; das Labor bekommt ein Kabel und Kolben, das
    # Forschungszentrum zusätzlich eine Parabolantenne.
    for level, name in ((1, "terminal"), (2, "terminal_2"), (3, "terminal_3")):
        img = new(2 * T, 2 * T)
        dr = ImageDraw.Draw(img)
        sci_panel(img, (3, 9, 28, 30), fill=STONE if level == 1 else STONE_LIGHT)
        dr.rectangle((6, 12, 25, 22), fill=NAVY)
        dr.rectangle((7, 13, 24, 21), fill=TEAL_DARK if level < 3 else BLUE_DEEP)
        for i, h in enumerate((3, 6, 4, 7, 5, 2)):
            dr.rectangle((9 + i * 3, 20 - h, 10 + i * 3, 20), fill=TEAL if level < 3 else BLUE_LIGHT)
        dr.rectangle((8, 25, 11, 27), fill=RED)
        dr.rectangle((14, 25, 17, 27), fill=YELLOW)
        dr.rectangle((20, 25, 23, 27), fill=TEAL)
        dr.line((24, 9, 24, 2), fill=STONE_DARK)
        dr.ellipse((22, 0, 26, 4), fill=BLUE_LIGHT)
        if level >= 2:
            # Kolben links oben und ein Stromkabel nach unten.
            dr.rectangle((5, 4, 7, 9), fill=STONE_LIGHT)
            dr.ellipse((3, 2, 9, 7), fill=GRASS_MID)
            dr.line((29, 14, 31, 14), fill=YELLOW)
            dr.line((31, 14, 31, 30), fill=YELLOW)
        if level >= 3:
            dr.chord((10, 0, 20, 8), 180, 360, fill=STONE_LIGHT)
            dr.line((15, 4, 15, 9), fill=STONE_DARK)
            dr.point((15, 2), fill=RED)
        save(outline(img), f"buildings/{name}.png", "eigen")

    # Schmelzofen (2×2): Steinofen mit Glut und Schornstein.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((22, 1, 27, 12), fill=STONE_DARK)
    dr.rectangle((2, 8, 29, 30), fill=STONE)
    for y in range(10, 30, 4):
        off = 0 if (y // 4) % 2 else 3
        for x in range(2 + off, 29, 7):
            dr.line((x, y, x + 4, y), fill=STONE_DARK)
    dr.rounded_rectangle((9, 16, 22, 29), radius=5, fill=NAVY)
    dr.rounded_rectangle((11, 20, 20, 29), radius=4, fill=ORANGE)
    dr.rectangle((13, 24, 18, 29), fill=YELLOW)
    save(outline(img), "buildings/smelter.png", "eigen")

    # Generator (2×2): Gehäuse mit Spulen und Kabel.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    sci_panel(img, (2, 8, 29, 29), fill=STONE_DARK, shade=NAVY)
    dr.rectangle((5, 11, 14, 25), fill=STONE)
    for y in range(12, 25, 3):
        dr.line((6, y, 13, y), fill=ORANGE)
    dr.ellipse((17, 12, 26, 21), fill=NAVY)
    dr.polygon([(22, 13), (19, 17), (22, 17), (20, 21), (25, 15), (22, 15)], fill=YELLOW)
    dr.rectangle((17, 23, 26, 26), fill=GRASS)
    dr.rectangle((8, 3, 10, 8), fill=STONE)
    dr.rectangle((20, 4, 23, 8), fill=STONE)
    save(outline(img), "buildings/generator.png", "eigen")

    # Bio-Raffinerie (2×2): zwei Tanks mit Rohr.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rounded_rectangle((2, 4, 13, 30), radius=5, fill=STONE_LIGHT)
    dr.rounded_rectangle((17, 10, 29, 30), radius=5, fill=STONE)
    dr.rectangle((4, 14, 11, 22), fill=GRASS_MID)
    dr.rectangle((19, 18, 27, 25), fill=YELLOW)
    dr.rectangle((12, 8, 20, 10), fill=STONE_DARK)
    dr.line((7, 1, 7, 4), fill=STONE_DARK)
    save(outline(img), "buildings/refinery.png", "eigen")

    # Pumpe (1×1).
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((1, 5, 14, 15), fill=STONE)
    dr.rectangle((1, 5, 14, 6), fill=STONE_LIGHT)
    dr.rectangle((3, 0, 6, 5), fill=STONE_DARK)
    dr.rectangle((6, 1, 14, 3), fill=STONE_DARK)
    dr.rectangle((3, 8, 12, 12), fill=BLUE)
    dr.rectangle((4, 9, 6, 10), fill=BLUE_LIGHT)
    save(outline(img), "buildings/pump.png", "eigen")

    # Arbeitsdrohne (1×1, fliegt frei über der Karte): Schwebekörper mit
    # zwei Rotoren und Greifer.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.line((1, 3, 5, 3), fill=STONE_DARK)
    dr.line((10, 3, 14, 3), fill=STONE_DARK)
    dr.line((3, 3, 5, 6), fill=STONE_DARK)
    dr.line((12, 3, 10, 6), fill=STONE_DARK)
    dr.ellipse((3, 5, 12, 12), fill=YELLOW)
    dr.rectangle((5, 7, 10, 9), fill=NAVY)
    dr.point((7, 8), fill=TEAL)
    dr.point((8, 8), fill=TEAL)
    dr.line((5, 12, 4, 14), fill=STONE)
    dr.line((10, 12, 11, 14), fill=STONE)
    save(outline(img), "buildings/drone.png", "eigen")

    # Drohnenhub (2×2): Landeplattform mit Ladespulen und Antennenmast.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    sci_panel(img, (1, 6, 30, 30), fill=STONE, shade=STONE_DARK)
    dr.ellipse((6, 11, 25, 28), fill=STONE_DARK)
    dr.ellipse((9, 14, 22, 25), fill=NAVY)
    dr.line((11, 19, 20, 19), fill=YELLOW)
    dr.line((15, 16, 15, 23), fill=YELLOW)
    for x, y in ((3, 8), (27, 8), (3, 27), (27, 27)):
        dr.rectangle((x, y, x + 1, y + 1), fill=TEAL)
    dr.rectangle((27, 0, 28, 7), fill=STONE_DARK)
    dr.rectangle((26, 0, 29, 1), fill=RED)
    save(outline(img), "buildings/drone_hub.png", "eigen")

    # Kohlenmeiler (2×2): Erdhügel mit Rauchloch und glimmender Öffnung.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.pieslice((2, 8, 29, 44), 180, 360, fill=DIRT_DARK)
    dr.pieslice((5, 11, 26, 40), 180, 360, fill=BROWN)
    for x in range(6, 26, 5):
        dr.line((x, 18, x + 3, 15), fill=DIRT_DARK)
    dr.rectangle((2, 26, 29, 29), fill=DIRT_DARK)
    dr.rounded_rectangle((12, 20, 19, 27), radius=3, fill=NAVY)
    dr.rectangle((13, 23, 18, 27), fill=ORANGE)
    dr.rectangle((14, 25, 17, 27), fill=YELLOW)
    dr.rectangle((14, 6, 17, 10), fill=STONE_DARK)
    dr.ellipse((12, 0, 18, 5), fill=STONE_LIGHT)
    save(outline(img), "buildings/charcoal_kiln.png", "eigen")

    # Solarzelle (1×1): schräges Paneel auf Ständer.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((7, 10, 8, 15), fill=STONE_DARK)
    dr.polygon([(1, 9), (14, 9), (12, 2), (3, 2)], fill=NAVY)
    for x in (5, 8, 11):
        dr.line((x - 1, 3, x, 8), fill=BLUE_DEEP)
    dr.line((2, 6, 13, 6), fill=BLUE_DEEP)
    dr.point((4, 3), fill=BLUE_LIGHT)
    save(outline(img), "buildings/solar_panel.png", "eigen")

    # Windrad (1×1): Mast mit drei breiten Flügeln.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((7, 7, 8, 15), fill=STONE_LIGHT)
    dr.polygon([(6, 5), (9, 5), (9, 0), (6, 0)], fill=WHITE)
    dr.polygon([(8, 7), (9, 5), (15, 9), (14, 11)], fill=WHITE)
    dr.polygon([(7, 7), (6, 5), (0, 9), (1, 11)], fill=WHITE)
    dr.ellipse((5, 4, 10, 9), fill=STONE_DARK)
    dr.point((7, 6), fill=RED)
    save(outline(img), "buildings/wind_turbine.png", "eigen")

    # Wasserkraftwerk (2×2): Haus mit Wasserrad.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((2, 8, 18, 29), fill=STONE)
    dr.polygon([(1, 9), (10, 2), (19, 9)], fill=RED_DARK)
    dr.rectangle((7, 18, 12, 29), fill=BROWN)
    dr.ellipse((15, 10, 31, 26), fill=BROWN)
    dr.ellipse((18, 13, 28, 23), fill=DIRT_MID)
    for a in range(0, 360, 45):
        import math
        x = 23 + 7 * math.cos(math.radians(a))
        y = 18 + 7 * math.sin(math.radians(a))
        dr.line((23, 18, x, y), fill=BROWN)
    dr.rectangle((14, 26, 31, 30), fill=BLUE)
    dr.line((16, 27, 20, 27), fill=BLUE_LIGHT)
    save(outline(img), "buildings/water_wheel.png", "eigen")

    # Akku (1×1): Batteriezelle mit Ladeanzeige.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((6, 1, 9, 2), fill=STONE_DARK)
    dr.rectangle((3, 3, 12, 15), fill=STONE_DARK)
    dr.rectangle((5, 5, 10, 13), fill=NAVY)
    for y in (6, 9, 12):
        dr.rectangle((6, y, 9, y + 1), fill=TEAL)
    save(outline(img), "buildings/battery.png", "eigen")

    # Förderaufzug (1×1): Fördergerüst mit Seilrad und Lore.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.line((2, 15, 6, 1), fill=STONE_DARK)
    dr.line((13, 15, 9, 1), fill=STONE_DARK)
    dr.line((4, 8, 11, 8), fill=STONE_DARK)
    dr.ellipse((5, 0, 10, 5), fill=STONE_LIGHT)
    dr.point((7, 2), fill=NAVY)
    dr.line((7, 5, 7, 10), fill=NAVY)
    dr.rectangle((4, 10, 11, 14), fill=BROWN)
    dr.rectangle((5, 10, 10, 11), fill=ORANGE)
    save(outline(img), "buildings/elevator.png", "eigen")

    # Stromkabel (1×1, begehbar): Leitung am Boden, waagerecht, senkrecht
    # und als Verteiler.
    for name, horizontal, vertical in (("cable_h", True, False), ("cable_v", False, True), ("cable_x", True, True)):
        img = new(T, T)
        dr = ImageDraw.Draw(img)
        if horizontal:
            dr.rectangle((0, 7, 15, 8), fill=NAVY)
            dr.line((0, 7, 15, 7), fill=ORANGE)
        if vertical:
            dr.rectangle((7, 0, 8, 15), fill=NAVY)
            dr.line((7, 0, 7, 15), fill=ORANGE)
        if horizontal and vertical:
            dr.rectangle((5, 5, 10, 10), fill=STONE_DARK)
            dr.rectangle((6, 6, 9, 9), fill=YELLOW)
        save(img, f"buildings/{name}.png", "eigen")

    # Landepad (3×3): Betonfläche mit H-Markierung und Positionslichtern.
    img = new(3 * T, 3 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((1, 1, 46, 46), fill=STONE)
    dr.rectangle((4, 4, 43, 43), fill=STONE_LIGHT)
    for i in range(4, 44, 6):
        dr.line((i, 4, i, 43), fill=STONE)
    dr.rectangle((14, 13, 17, 34), fill=YELLOW)
    dr.rectangle((30, 13, 33, 34), fill=YELLOW)
    dr.rectangle((17, 22, 30, 25), fill=YELLOW)
    for x, y in ((3, 3), (42, 3), (3, 42), (42, 42)):
        dr.rectangle((x, y, x + 2, y + 2), fill=RED)
    save(outline(img), "buildings/landing_pad.png", "eigen")

    # Werft (3×3): Gerüst, Kran und Werkfläche.
    img = new(3 * T, 3 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((1, 14, 46, 46), fill=STONE_DARK)
    dr.rectangle((4, 18, 43, 43), fill=STONE)
    for x in (4, 43):
        dr.rectangle((x - 1, 2, x + 1, 44), fill=ORANGE)
    dr.rectangle((3, 2, 44, 4), fill=ORANGE)
    for y in range(8, 44, 8):
        dr.line((4, y, 43, y - 6), fill=DIRT_DARK)
    dr.line((26, 4, 26, 14), fill=NAVY)
    dr.rectangle((23, 14, 29, 17), fill=YELLOW)
    dr.rectangle((10, 30, 37, 38), fill=STONE_LIGHT)
    dr.polygon([(37, 30), (42, 34), (37, 38)], fill=STONE_LIGHT)
    save(outline(img), "buildings/shipyard.png", "eigen")

    # Kolonie-Gebäude (Roadmap Kolonie, Etappe 5).
    # Heizung (1×1): Heizkörper mit Rippen und Glut.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((2, 3, 13, 15), fill=STONE_DARK)
    for x in range(3, 13, 2):
        dr.line((x, 4, x, 12), fill=ORANGE)
    dr.rectangle((3, 13, 12, 14), fill=RED)
    dr.rectangle((6, 0, 9, 3), fill=STONE)
    save(outline(img), "buildings/heater.png", "eigen")

    # Luftfilter (1×1): Säule mit Lüftergitter.
    img = new(T, T)
    dr = ImageDraw.Draw(img)
    dr.rounded_rectangle((2, 1, 13, 15), radius=3, fill=STONE)
    dr.ellipse((4, 3, 11, 10), fill=NAVY)
    dr.line((7, 3, 7, 10), fill=TEAL)
    dr.line((4, 6, 11, 6), fill=TEAL)
    dr.rectangle((4, 12, 11, 13), fill=TEAL_DARK)
    save(outline(img), "buildings/air_filter.png", "eigen")

    # Wasseraufbereitung (2×2): Tank mit Wasser, Filterpatronen und Rohr.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rounded_rectangle((2, 6, 19, 30), radius=5, fill=STONE_LIGHT)
    dr.rectangle((5, 14, 16, 26), fill=BLUE)
    dr.line((6, 16, 10, 16), fill=BLUE_LIGHT)
    for x in (22, 26):
        dr.rounded_rectangle((x, 10, x + 3, 28), radius=1, fill=WHITE)
        dr.rectangle((x, 16, x + 3, 18), fill=TEAL)
    dr.rectangle((14, 3, 28, 5), fill=STONE_DARK)
    dr.rectangle((26, 3, 28, 10), fill=STONE_DARK)
    save(outline(img), "buildings/water_purifier.png", "eigen")

    # Hydroponik (2×2): Glashaus mit Pflanzreihen.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((1, 8, 30, 30), fill=BLUE_LIGHT)
    dr.polygon([(1, 8), (15, 1), (30, 8)], fill=WHITE)
    for x in (1, 10, 20, 30):
        dr.line((x, 8, x, 30), fill=STONE_DARK)
    for y in (16, 24):
        dr.rectangle((3, y, 28, y + 3), fill=GRASS_DARK)
        for x in range(4, 28, 4):
            dr.rectangle((x, y - 2, x + 1, y), fill=GRASS_LIGHT)
    save(outline(img), "buildings/hydroponics.png", "eigen")

    # Krankenstation (2×2): helles Haus mit rotem Kreuz.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((2, 9, 29, 30), fill=WHITE)
    dr.polygon([(0, 10), (15, 2), (31, 10)], fill=STONE_DARK)
    dr.rectangle((13, 13, 18, 25), fill=RED)
    dr.rectangle((9, 17, 22, 21), fill=RED)
    dr.rectangle((4, 22, 8, 30), fill=STONE)
    save(outline(img), "buildings/infirmary.png", "eigen")

    # Kernkraftwerk (3×3): Kühlturm mit Dampf und Reaktorkuppel.
    img = new(3 * T, 3 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((1, 30, 46, 46), fill=STONE_DARK)
    dr.polygon([(4, 44), (8, 12), (6, 4), (22, 4), (20, 12), (24, 44)], fill=STONE_LIGHT)
    dr.line((8, 12, 20, 12), fill=STONE)
    dr.ellipse((5, 0, 23, 6), fill=WHITE)
    dr.chord((26, 18, 46, 46), 180, 360, fill=STONE)
    dr.rectangle((26, 32, 46, 44), fill=STONE)
    dr.ellipse((32, 24, 40, 32), fill=TEAL)
    dr.point((36, 28), fill=WHITE)
    for x in (29, 33, 37, 41):
        dr.rectangle((x, 37, x + 2, 41), fill=YELLOW)
    save(outline(img), "buildings/reactor.png", "eigen")

    # Orbitaldepot (2×2, Etappe 6): Plattform mit Containern und
    # Startschiene nach oben.
    img = new(2 * T, 2 * T)
    dr = ImageDraw.Draw(img)
    sci_panel(img, (1, 10, 30, 30), fill=STONE, shade=STONE_DARK)
    for x, color in ((3, ORANGE), (10, BLUE), (17, RED_DARK)):
        dr.rectangle((x, 18, x + 6, 27), fill=color)
        dr.line((x, 22, x + 6, 22), fill=NAVY)
    dr.rectangle((24, 0, 27, 27), fill=STONE_DARK)
    dr.rectangle((25, 1, 26, 26), fill=YELLOW)
    dr.polygon([(20, 4), (25, 0), (25, 8)], fill=STONE_LIGHT)
    save(outline(img), "buildings/orbital_depot.png", "eigen")

    # Fusionskraftwerk (3×3, Etappe 8): Torus mit Plasmaring und
    # Kühlrippen.
    img = new(3 * T, 3 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((1, 26, 46, 46), fill=STONE_DARK)
    dr.ellipse((4, 6, 44, 40), fill=STONE_LIGHT)
    dr.ellipse((10, 12, 38, 34), fill=NAVY)
    dr.ellipse((14, 16, 34, 30), fill=PURPLE)
    dr.ellipse((18, 19, 30, 27), fill=BLUE_LIGHT)
    for x in (4, 40):
        for y in range(28, 44, 3):
            dr.line((x, y, x + 3, y), fill=STONE)
    dr.rectangle((20, 40, 27, 46), fill=YELLOW)
    save(outline(img), "buildings/fusion_reactor.png", "eigen")

    # Alte Ruine (3×3, Etappe 9): eingestürzte Säulen mit leuchtender Glyphe.
    img = new(3 * T, 3 * T)
    dr = ImageDraw.Draw(img)
    dr.rectangle((2, 34, 45, 46), fill=STONE_DEEP)
    for x, h in ((4, 28), (18, 14), (32, 24)):
        dr.rectangle((x, 46 - h, x + 8, 46), fill=STONE)
        dr.line((x, 46 - h, x + 8, 46 - h), fill=STONE_LIGHT)
        dr.line((x + 8, 46 - h, x + 8, 46), fill=STONE_DARK)
    dr.polygon([(12, 30), (20, 26), (22, 30), (14, 34)], fill=STONE_DARK)
    dr.ellipse((20, 36, 28, 44), fill=PURPLE)
    dr.line((24, 37, 24, 43), fill=BLUE_LIGHT)
    dr.line((21, 40, 27, 40), fill=BLUE_LIGHT)
    dr.point((7, 22), fill=GRASS_DARK)
    dr.rectangle((35, 20, 37, 22), fill=GRASS_DARK)
    save(outline(img), "buildings/ancient_ruin.png", "eigen")

    # Raumschiffe (3×3): Wrack beim Dorf und das fertige eigene Schiff.
    for name, damaged in (("wreck", True), ("ship", False)):
        img = new(3 * T, 3 * T)
        dr = ImageDraw.Draw(img)
        hull = STONE if damaged else STONE_LIGHT
        dr.polygon([(24, 2), (34, 16), (36, 40), (12, 40), (14, 16)], fill=hull)
        dr.polygon([(12, 24), (2, 40), (12, 40)], fill=STONE_DARK if damaged else RED_DARK)
        dr.polygon([(36, 24), (46, 40), (36, 40)], fill=STONE_DARK if damaged else RED_DARK)
        dr.ellipse((19, 10, 29, 22), fill=NAVY)
        dr.ellipse((21, 12, 26, 17), fill=BLUE_LIGHT if not damaged else STONE_DARK)
        dr.rectangle((16, 40, 22, 45), fill=STONE_DARK)
        dr.rectangle((26, 40, 32, 45), fill=STONE_DARK)
        if damaged:
            dr.line((15, 26, 30, 34), fill=NAVY)
            dr.line((20, 30, 22, 36), fill=NAVY)
            dr.ellipse((28, 34, 33, 38), fill=BROWN)
        else:
            dr.rectangle((17, 44, 21, 46), fill=ORANGE)
            dr.rectangle((27, 44, 31, 46), fill=ORANGE)
            dr.line((24, 24, 24, 36), fill=RED)
        save(outline(img), f"buildings/{name}.png", "eigen")


# --------------------------------------------------------------------------
# Figuren
# --------------------------------------------------------------------------

CHARACTERS = {
    "player": 112,
    "villager_0": 85,
    "villager_1": 86,
    "villager_2": 87,
    "villager_3": 88,
    "villager_4": 97,
    "villager_5": 98,
    "villager_6": 99,
    "villager_7": 100,
    "scholar": 84,
    "guard": 96,
}


def build_characters() -> None:
    for name, idx in CHARACTERS.items():
        save(cut(DUNGEON, idx), f"characters/{name}.png", f"kenney_tiny_dungeon#{idx}")


def contact_sheet() -> None:
    files = sorted(OUT.rglob("*.png"))
    scale, cell = 3, 52 * 3
    cols = 10
    rows = (len(files) + cols - 1) // cols
    sheet_img = new(cols * cell, rows * cell, (40, 44, 60, 255))
    dr = ImageDraw.Draw(sheet_img)
    for i, f in enumerate(files):
        img = Image.open(f).convert("RGBA")
        img = img.resize((img.width * scale, img.height * scale), Image.NEAREST)
        x, y = (i % cols) * cell, (i // cols) * cell
        sheet_img.alpha_composite(img, (x + 4, y + 14))
        dr.text((x + 4, y + 2), f.relative_to(OUT).as_posix()[:24], fill=(255, 255, 255, 255))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet_img.save(PREVIEW / "contact_sheet.png")


def main() -> None:
    for sub in ("tiles", "overlays", "objects", "crops", "buildings", "characters", "space", "biomes"):
        shutil.rmtree(OUT / sub, ignore_errors=True)
    build_terrain()
    build_objects()
    build_buildings()
    build_characters()
    space_art.build(sys.modules[__name__])
    space_art.build_biomes(sys.modules[__name__])
    (OUT / "manifest.json").write_text(
        json.dumps(
            {
                "tileSize": T,
                "note": "Erzeugt von tools/art/build_pixel_art.py. Kenney-Teile: CC0 (www.kenney.nl).",
                "sprites": manifest,
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n"
    )
    contact_sheet()
    shutil.rmtree(APP_COPY, ignore_errors=True)
    shutil.copytree(OUT, APP_COPY, ignore=shutil.ignore_patterns("README.md"))
    print(f"{len(manifest)} Sprites geschrieben nach {OUT} (Kopie: {APP_COPY})")


if __name__ == "__main__":
    # Keep the original models as an explicit reference/rollback renderer.
    # The normal build always produces the current, high-resolution pack.
    if "--legacy-preview" in sys.argv:
        OUT = PREVIEW / "legacy"
        APP_COPY = PREVIEW / "legacy-app"
        PREVIEW = PREVIEW / "legacy-review"
        main()
    else:
        import modern_art
        modern_art.build()
