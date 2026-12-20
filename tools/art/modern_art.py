"""Deterministic, resolution-independent models for the Void Trader art pack.

SVG geometry is rasterized by librsvg; no upscaling of the legacy bitmaps.
Logical footprints and atlas layouts are kept in layout.json. All materials,
details and lighting are evaluated at four times the original resolution.
Requires Pillow and rsvg-convert (librsvg).
"""

from __future__ import annotations

import io
import json
import math
import random
import shutil
import subprocess
from pathlib import Path

import space_art
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = Path(__file__).resolve().parent
SCALE = 4
BIOMES = (None, "desert", "ice", "rocky", "volcanic")
INK = "#253344"
WHITE = "#e4edf9"
TEAL = "#69dcca"
AMBER = "#efb45e"
RED = "#bc6259"
PALETTES = {
    None: ("#70985a", "#99b879", "#395f49", "#173e64", "#358eaa"),
    "desert": ("#c69a68", "#dec399", "#627f52", "#214b64", "#62a6b0"),
    "ice": ("#c3d6e0", "#edf4f6", "#90bbc2", "#558eae", "#b3dfec"),
    "rocky": ("#727c91", "#a5afba", "#697e94", "#253848", "#596b85"),
    "volcanic": ("#49454f", "#787078", "#664743", "#8f322b", "#e78648"),
}


class Model:
    """A 100-unit square model; material gradients share a top-left key light."""

    def __init__(self):
        self.parts = []
        self.defs = [
            '<linearGradient id="metal" x2="0.85" y2="1"><stop stop-color="#e0e8ed"/><stop offset=".32" stop-color="#a2b3c2"/><stop offset=".64" stop-color="#71859b"/><stop offset="1" stop-color="#3f536b"/></linearGradient>',
            '<linearGradient id="dark" x2=".7" y2="1"><stop stop-color="#60758b"/><stop offset=".5" stop-color="#34495d"/><stop offset="1" stop-color="#1b2b3c"/></linearGradient>',
            '<linearGradient id="glass" x2=".8" y2="1"><stop stop-color="#b8f5f0"/><stop offset=".26" stop-color="#529fae"/><stop offset=".5" stop-color="#235a78"/><stop offset="1" stop-color="#142d49"/></linearGradient>',
            '<linearGradient id="red" x2=".3" y2="1"><stop stop-color="#e29a82"/><stop offset=".45" stop-color="#b95e55"/><stop offset="1" stop-color="#673b47"/></linearGradient>',
            '<linearGradient id="wood" x2=".5" y2="1"><stop stop-color="#d0a57b"/><stop offset=".4" stop-color="#a37553"/><stop offset="1" stop-color="#5e4439"/></linearGradient>',
            '<linearGradient id="wall" x2=".5" y2="1"><stop stop-color="#e7d5b6"/><stop offset="1" stop-color="#aa8c70"/></linearGradient>',
            '<radialGradient id="energy" cx=".4" cy=".35"><stop stop-color="#f3ffef"/><stop offset=".3" stop-color="#8cf1db"/><stop offset=".7" stop-color="#2e9fa8"/><stop offset="1" stop-color="#173752"/></radialGradient>',
            '<radialGradient id="shadow"><stop stop-color="#101c2a" stop-opacity=".42"/><stop offset="1" stop-color="#101c2a" stop-opacity="0"/></radialGradient>',
        ]

    def raw(self, value):
        self.parts.append(value)

    def rect(self, x, y, w, h, fill, r=0, stroke=None, sw=0.7):
        self.raw(
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"'
            + (f' stroke="{stroke}" stroke-width="{sw}"' if stroke else "")
            + "/>"
        )

    def ellipse(self, x, y, rx, ry, fill, stroke=None, sw=0.7):
        self.raw(
            f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{fill}"'
            + (f' stroke="{stroke}" stroke-width="{sw}"' if stroke else "")
            + "/>"
        )

    def path(self, d, fill, stroke=None, sw=0.7):
        self.raw(
            f'<path d="{d}" fill="{fill}" stroke-linejoin="round" stroke-linecap="round"'
            + (f' stroke="{stroke}" stroke-width="{sw}"' if stroke else "")
            + "/>"
        )

    def line(self, x, y, x2, y2, color, width=0.7):
        self.path(f"M{x} {y}L{x2} {y2}", "none", color, width)

    def panel(self, x, y, w, h, fill="url(#metal)"):
        self.rect(x, y, w, h, fill, 1.8, INK, 0.8)
        self.line(x + 2, y + 1.5, x + w - 2, y + 1.5, "#d7e3e7", 0.6)
        for px in (x + 2.5, x + w - 2.5):
            for py in (y + 3, y + h - 3):
                self.ellipse(px, py, 0.55, 0.55, INK)

    def vent(self, x, y, w, h):
        self.rect(x, y, w, h, INK, 0.8)
        for yy in range(2, int(h), 2):
            self.line(x + 1, y + yy, x + w - 1, y + yy, "#758897", 0.6)

    def window(self, x, y, w=8, h=10):
        self.rect(x, y, w, h, "url(#glass)", 1, INK, 1)
        self.line(x + 1, y + 1, x + w - 1, y + 1, "#c8f1ed", 0.7)

    def solar(self, x, y, w, h):
        self.panel(x, y, w, h, "url(#glass)")
        for i in range(1, 5):
            self.line(x + w * i / 5, y + 1, x + w * i / 5, y + h - 1, "#79bac8", 0.45)
        for i in range(1, 4):
            self.line(x + 1, y + h * i / 4, x + w - 1, y + h * i / 4, "#79bac8", 0.45)

    def shadow(self, x=51, y=87, rx=45, ry=11):
        self.ellipse(x, y, rx, ry, "url(#shadow)")

    def svg(self, width, height, rotation=0):
        transform = f' transform="rotate({rotation} 50 50)"' if rotation else ""
        return (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 100 100">'
            "<defs>"
            + "".join(self.defs)
            + "</defs><g"
            + transform
            + ">"
            + "".join(self.parts)
            + "</g></svg>"
        )

    def render(self, width, height, rotation=0):
        result = subprocess.run(
            ["rsvg-convert"],
            input=self.svg(width, height, rotation).encode(),
            capture_output=True,
            check=True,
        )
        return Image.open(io.BytesIO(result.stdout)).convert("RGBA")


def ship(name):
    m = Model()
    if name == "missile":
        m.path("M50 10L56 24V72L66 82H34L44 72V24Z", "url(#metal)", INK)
        m.path("M50 10L56 24H44Z", "url(#red)")
        m.rect(46, 76, 8, 8, "url(#energy)", 2)
        return m
    freight = name == "freighter"
    if freight:
        m.panel(43, 9, 14, 79, "url(#dark)")
        for x in (20, 58):
            m.panel(x, 31, 22, 43, "url(#wood)")
            for y in range(36, 74, 6):
                m.line(x + 2, y, x + 20, y, "#e3b476", 0.8)
                m.line(x + 2, y + 1, x + 20, y + 1, "#715747", 0.6)
            m.rect(x + 4, 34, 3, 5, WHITE)
        m.path("M40 11L50 6L60 11L63 28L37 28Z", "url(#metal)", INK)
        m.window(44, 13, 12, 9)
    else:
        m.path(
            "M42 35L15 63L13 78L36 70L50 57L64 70L87 78L85 63L58 35Z",
            "url(#red)",
            INK,
            1,
        )
        for flip in (False, True):
            m.raw('<g transform="translate(100 0) scale(-1 1)">' if flip else "<g>")
            m.path("M39 44L21 64L20 71L36 64Z", "none", "#ebac8e", 0.7)
            m.line(25, 65, 33, 63, "#442e3b", 1)
            m.panel(29, 59, 9, 24, "url(#dark)")
            for y in (63, 66, 69, 72):
                m.line(30, y, 37, y, "#90a0aa", 0.7)
            m.rect(30, 82, 7, 3, AMBER, 1)
            m.ellipse(20, 70, 1, 1, TEAL)
            m.raw("</g>")
        m.path(
            "M50 8C54 13 61 29 62 40L62 73L56 81H44L38 73V40C39 28 46 13 50 8Z",
            "url(#metal)",
            INK,
            1,
        )
        m.path("M50 10L50 70M40 48H60M41 63H59", "none", "#536c83", 0.6)
        m.path("M50 22Q57 28 56 39Q50 43 44 39Q43 28 50 22Z", "url(#glass)", INK, 1)
        m.path("M48 25Q45 30 46 36", "none", "#c4f2ee", 1)
        m.rect(48.5, 48, 3, 16, "url(#red)", 0.7)
        m.vent(43, 68, 5, 8)
        m.vent(52, 68, 5, 8)
    m.panel(44, 78, 12, 8, "url(#dark)")
    m.rect(46, 85, 8, 3, "url(#energy)", 1)
    return m


def station(outpost=False):
    m = Model()
    accent = AMBER if outpost else TEAL
    m.rect(46, 8, 8, 84, "url(#dark)", 2)
    m.rect(5, 46, 90, 8, "url(#dark)", 2)
    for x in (3, 76):
        for y in (26, 56):
            m.solar(x, y, 21, 18)
    m.ellipse(50, 50, 31, 31, "none", INK, 9)
    m.ellipse(50, 50, 31, 31, "none", "url(#metal)", 6)
    m.ellipse(50, 50, 28, 28, "none", accent, 0.8)
    for a in range(0, 360, 30):
        m.raw(f'<g transform="rotate({a} 50 50)">')
        m.panel(46.5, 17, 7, 6)
        m.rect(48, 18, 4, 1, accent)
        m.raw("</g>")
    m.ellipse(50, 50, 18, 18, "url(#dark)", "#a9becb", 1)
    m.path("M50 33L64 41V59L50 67L36 59V41Z", "url(#metal)", INK)
    m.ellipse(50, 50, 10, 10, "url(#glass)", accent, 1)
    m.ellipse(48, 47, 3, 2, "#c4f2ee")
    for y in (5, 85):
        m.panel(41, y, 18, 10)
        m.rect(45, y + 4, 10, 2, accent)
    return m


def ring(lane=False):
    m = Model()
    if lane:
        m.ellipse(50, 50, 37, 12, "#244958", TEAL, 0.8)
        m.ellipse(50, 50, 37, 12, "none", "url(#metal)", 4)
        m.line(14, 50, 86, 50, "#abeee3", 1.3)
        for x in (8, 76):
            m.panel(x, 38, 16, 24)
            m.vent(x + 3, 48, 10, 9)
            m.rect(x + 5, 41, 6, 3, AMBER, 1)
    else:
        for a in range(0, 360, 30):
            m.raw(f'<g transform="rotate({a} 50 50)">')
            m.path("M40 4Q50 2 60 4L58 15Q50 13 42 15Z", "url(#metal)", INK, 0.7)
            m.path("M42 5Q50 4 58 5", "none", WHITE, 0.6)
            m.line(43, 13, 57, 13, TEAL, 0.9)
            m.panel(47, 5, 6, 7, "url(#dark)")
            m.rect(48.5, 7, 3, 2, RED, 0.5)
            m.raw("</g>")
    return m


def drone(name):
    m = Model()
    accent = RED if name == "target_drone" else TEAL
    if name == "target_buoy":
        m.ellipse(50, 50, 40, 40, "url(#metal)", INK)
        for r, c in ((33, AMBER), (26, INK), (22, WHITE), (14, RED), (5, WHITE)):
            m.ellipse(50, 50, r, r, c)
        for x in (14, 86):
            m.ellipse(x, 50, 2, 2, TEAL)
    else:
        m.path("M14 34L86 34L89 67H11Z", "url(#dark)", INK)
        for x in (11, 72):
            m.panel(x, 34, 17, 32)
            m.vent(x + 3, 41, 11, 18)
        m.ellipse(50, 50, 25, 33, "url(#metal)", INK)
        m.ellipse(50, 46, 15, 16, "url(#glass)", INK)
        m.ellipse(47, 42, 6, 6, accent)
        m.line(42, 69, 58, 69, "#34495d", 2)
        m.ellipse(17, 64, 2, 2, accent)
        m.ellipse(83, 64, 2, 2, accent)
    return m


def terrain(name, biome=None):
    m = Model()
    ground, light, plant, water, foam = PALETTES[biome]
    rnd = random.Random(name)
    if name == "empty":
        m.rect(0, 0, 100, 100, "#0b111c")
        return m
    if name.startswith("water"):
        m.defs.append(
            f'<linearGradient id="water" x2="1" y2="1"><stop stop-color="{water}"/><stop offset="1" stop-color="{foam}"/></linearGradient>'
        )
        m.rect(0, 0, 100, 100, water)
        phase = int(name[-1]) * 9
        for y in range(-20, 120, 20):
            for x in range(-100, 200, 100):
                m.path(f"M{x} {y + phase}q25 -7 50 0t50 0", "none", water, 0.8)
                m.path(f"M{x + 13} {y + phase + 5}q12 -3 25 0", "none", foam, 0.7)
        return m
    is_rock = name.startswith(("cave", "rock_wall"))
    base = "#586573" if is_rock else ground
    if name in ("dirt", "farmland", "slope"):
        base = "#b49776" if biome is None else ground
    m.rect(0, 0, 100, 100, base)
    # Periodic microtexture: each mark is repeated across both tile boundaries.
    for i in range(95):
        x, y = rnd.random() * 100, rnd.random() * 100
        radius = rnd.uniform(0.3, 1.2)
        for dx in (-100, 0, 100):
            for dy in (-100, 0, 100):
                m.ellipse(x + dx, y + dy, radius, 0.45, light if i % 3 else base)
    if name.startswith("grass"):
        for i in range(14):
            x, y = rnd.uniform(3, 95), rnd.uniform(5, 95)
            m.path(f"M{x} {y}l-1 -3m1 3l2 -4", "none", light if i % 2 else plant, 0.6)
        if biome is None and name in ("grass_2", "grass_3"):
            for i in range(4):
                x, y = rnd.uniform(8, 90), rnd.uniform(8, 90)
                m.ellipse(x, y, 1, 1, "#e9d8ae" if name.endswith("2") else "#d3a1a0")
    if name in ("path_stone",) or is_rock:
        if name == "path_stone":
            m.parts.clear()  # Transparent overlay over the underlying grass.
        for row in range(4):
            for col in range(-1, 4):
                x = col * 29 + (row % 2) * 14
                y = row * 26
                m.rect(x + 1, y + 1, 27, 24, "#4b5967", 2)
                m.rect(
                    x + 1, y + 1, 26, 22, "#7b8995" if (row + col) % 2 else "#8995a0", 2
                )
                m.line(x + 4, y + 3, x + 24, y + 3, "#adbac2", 0.6)
                m.path(f"M{x + 7} {y + 12}l4 -2l3 3", "none", "#6b7986", 0.6)
    if name == "farmland":
        for y in range(7, 100, 16):
            m.path(
                f"M0 {y}Q50 {y - 2} 100 {y}",
                "none",
                "#735c4e" if biome is None else plant,
                6,
            )
            m.line(0, y - 3, 100, y - 3, light, 1)
    if name == "slope":
        for i in range(6):
            m.panel(8, 10 + i * 13, 84, 11, "url(#dark)")
    return m


def overlay(name, biome=None):
    m = Model()
    ground, light, _, _, foam = PALETTES[biome]
    if name.startswith("foam"):
        m.path("M0 2Q25 6 50 2T100 2L100 6Q75 10 50 6T0 6Z", foam)
        for x in range(7, 100, 14):
            m.ellipse(x, 9, 1.2, 0.5, light)
    else:
        m.path("M0 0H100V8Q92 5 84 10T68 8T52 10T36 8T20 10T0 8Z", ground)
        for x in range(3, 100, 7):
            m.path(f"M{x} 6l2 5l1 -7", light)
        if name.startswith("nub"):
            m.parts.clear()
            m.path("M0 0H27Q20 9 16 15Q8 20 0 27Z", ground)
            m.path("M1 3L6 10L8 3M5 11L10 17L11 9", "none", light, 1)
    suffix = name.split("_")[-1]
    angle = {
        "n": 0,
        "e": 90,
        "s": 180,
        "w": 270,
        "nw": 0,
        "ne": 90,
        "se": 180,
        "sw": 270,
    }[suffix]
    m.parts = [f'<g transform="rotate({angle} 50 50)">' + "".join(m.parts) + "</g>"]
    return m


def vegetation(name, biome=None):
    m = Model()
    _, light, plant, _, _ = PALETTES[biome]
    rnd = random.Random(name)
    autumn = "autumn" in name
    if autumn:
        plant, light = ("#b57149", "#dfb66a") if biome is None else (plant, light)
    m.defs.append(
        f'<radialGradient id="leaves" cx=".3" cy=".22" r=".8"><stop stop-color="{light}"/><stop offset=".4" stop-color="{plant}"/><stop offset="1" stop-color="#263d39"/></radialGradient>'
    )
    if name.startswith("tree") or name == "bush":
        bush = name == "bush"
        m.shadow(50, 90, 35, 7)
        if not bush:
            m.path("M45 51L55 51L58 91L65 94H36L43 90Z", "url(#wood)", "#4a493c")
            m.path("M49 85L48 59M52 73L60 59", "none", "#d2ab78", 1)
        pine = name in ("tree_0", "tree_3")
        if pine:
            for y, rx in (
                ((53, 30), (34, 23), (15, 16))
                if name == "tree_3"
                else ((50, 36), (34, 29), (19, 21))
            ):
                m.path(
                    f"M50 {y - 15}Q{50 - rx / 2} {y + 2} {50 - rx} {y + 26}Q50 {y + 35} {50 + rx} {y + 26}Q{50 + rx / 2} {y + 2} 50 {y - 15}Z",
                    "url(#leaves)",
                    plant,
                    0.5,
                )
                m.path(
                    f"M50 {y - 10}Q{50 - rx / 3} {y + 8} {52 - rx} {y + 24}",
                    "none",
                    light,
                    0.8,
                )
        else:
            cy = 68 if bush else 41
            for x, y, r in (
                (36, cy + 11, 26),
                (66, cy + 10, 25),
                (50, cy - 9, 28),
                (31, cy - 4, 20),
                (64, cy - 8, 20),
            ):
                m.ellipse(
                    x + rnd.uniform(-3, 3),
                    y + rnd.uniform(-3, 3),
                    r + rnd.uniform(-2, 2),
                    r * 0.8,
                    "url(#leaves)",
                )
            for _ in range(48):
                x, y = rnd.uniform(18, 80), rnd.uniform(cy - 24, cy + 23)
                if ((x - 50) / 33) ** 2 + ((y - cy) / 28) ** 2 < 1:
                    m.path(f"M{x} {y}q2 -2 4 -1", "none", light, 0.65)
    elif name.startswith("crop") or name == "sprout":
        stage = int(name[-1]) if name.startswith("crop") else 1
        for x, y in ((30, 77), (65, 82), (48, 62)):
            height = 10 + stage * 11
            m.path(f"M{x} {y}q-3 -{height / 2} 0 -{height}", "none", plant, 2)
            for j in range(stage + 1):
                yy = y - j * 7
                m.path(
                    f"M{x} {yy}q-15 -13 -14 -5q5 8 14 5q16 -13 14 -5q-5 8 -14 5",
                    "url(#leaves)",
                )
            if stage == 3:
                m.ellipse(x, y - height, 5, 7, AMBER, "#b47c47")
    elif name == "mushroom":
        for x, y, r in ((35, 68, 21), (66, 76, 15)):
            m.rect(x - 4, y, 8, 18, "url(#wall)", 3)
            m.path(
                f"M{x - r} {y}Q{x - r} {y - r * 1.6} {x} {y - r}Q{x + r} {y - r} {x + r} {y}Z",
                "url(#red)",
                INK,
            )
            m.ellipse(x - 4, y - r * 0.6, 3, 2, WHITE)
            m.ellipse(x + 8, y - r * 0.3, 2, 1.5, WHITE)
    return m


def rock(name, biome=None, variant=0):
    m = Model()
    rnd = random.Random(name + str(variant))
    m.shadow(52, 86, 42, 10)
    colors = ("#8f9eaa", "#647688", "#b6c1c6")
    if biome == "ice":
        colors = ("#bdd7e5", "#7fabbf", "#e3f3f5")
    if biome == "volcanic" or name == "coal":
        colors = ("#4d5361", "#293443", "#788491")
    if name == "cave_entrance":
        m.path("M7 88L15 42L34 16L66 14L86 38L95 88Z", "url(#dark)", INK)
        m.path("M13 85L27 45L36 38L30 85Z", "url(#metal)")
        m.path("M35 83V51Q50 25 68 51L78 83Z", "#111c2a")
        m.line(35, 83, 75, 83, "#97a9ad", 2)
        return m
    points = []
    for i in range(9):
        a = i / 9 * math.tau
        r = rnd.uniform(32, 44)
        points.append((50 + math.cos(a) * r, 50 + math.sin(a) * r * 0.85))
    center = (43, 42)
    for i, (x, y) in enumerate(points):
        xx, yy = points[(i + 1) % len(points)]
        m.path(f"M{center[0]} {center[1]}L{x} {y}L{xx} {yy}Z", colors[i % 3])
    for _ in range(9):
        x, y = rnd.uniform(29, 70), rnd.uniform(34, 68)
        m.path(f"M{x} {y}l4 -2l3 3", "none", colors[1], 0.7)
    if name in ("ore", "coal", "crystal"):
        c = (
            TEAL
            if name == "crystal"
            or (name == "coal" and biome in ("ice", "desert", "rocky"))
            else AMBER
            if name == "ore"
            else "#8499b4"
        )
        for x, y in ((32, 50), (56, 36), (62, 65)):
            m.path(f"M{x} {y - 9}l6 8l-3 10l-8 -7Z", c, INK, 0.6)
            m.path(f"M{x} {y - 8}l1 10l-5 -2", "none", WHITE, 0.8)
    return m


def character(name):
    m = Model()
    rnd = random.Random(name)
    clothes = {"player": "#557c87", "guard": "#7b879b", "scholar": "#96729c"}.get(
        name, rnd.choice(["#ac775a", "#6a8d7a", "#6d839b", "#b78d61"])
    )
    skin = rnd.choice(["#d7ad87", "#c39171", "#a77960", "#e0bc99"])
    hair = rnd.choice(["#52403a", "#8e6246", "#b19670", "#38404b"])
    m.shadow(50, 93, 26, 6)
    m.rect(32, 74, 14, 18, "url(#dark)", 4)
    m.rect(54, 74, 14, 18, "url(#dark)", 4)
    m.rect(30, 87, 18, 8, INK, 3)
    m.rect(53, 87, 18, 8, INK, 3)
    m.path("M33 44Q50 35 67 44L73 77Q50 86 27 77Z", clothes, INK, 1)
    m.rect(23, 47, 10, 26, clothes, 4, INK, 0.7)
    m.rect(67, 47, 10, 26, clothes, 4, INK, 0.7)
    m.ellipse(28, 74, 5, 5, skin)
    m.ellipse(72, 74, 5, 5, skin)
    m.line(50, 45, 50, 78, "#bfc9be", 0.8)
    m.rect(30, 70, 40, 4, "#594e4a", 1)
    m.rect(47, 70, 6, 4, AMBER, 1)
    m.rect(35, 54, 10, 9, "#94aaa6", 1)
    m.ellipse(50, 28, 21, 23, hair)
    m.ellipse(50, 32, 17, 18, skin)
    m.path("M31 27Q31 5 52 7Q72 10 70 29L61 21L44 24L39 18Z", hair)
    for x in (43, 57):
        m.ellipse(x, 32, 1.4, 2, INK)
    m.path("M46 41Q50 43 54 41", "none", "#986951", 1)
    if name == "player":
        m.path("M29 27Q24 5 50 4Q75 5 71 27L66 20H34Z", "url(#metal)", INK)
        m.rect(35, 10, 30, 10, "url(#glass)", 3, INK)
        m.rect(60, 49, 7, 5, AMBER, 1)
    if name == "guard":
        m.path("M29 25Q30 4 50 4Q70 4 71 25Z", "url(#metal)", INK)
        m.rect(35, 24, 30, 6, "url(#glass)", 2)
    if name == "scholar":
        for x in (43, 57):
            m.ellipse(x, 32, 5, 4, "none", "#d5dadd", 0.8)
        m.rect(59, 58, 14, 18, "url(#wood)", 1, INK)
    return m


def house(name):
    m = Model()
    m.shadow()
    blue = name == "house_blue"
    roof = "url(#glass)" if blue else "url(#red)"
    if name == "workshop":
        roof = "url(#dark)"
    m.panel(13, 40, 74, 49, "url(#wall)")
    m.path("M13 43H87V51H13Z", "#725b4f")
    m.path("M8 45L18 13H82L93 45Z", roof, INK, 1)
    for y in (21, 29, 37):
        m.line(
            18 - (y - 13) * 0.3,
            y,
            82 + (y - 13) * 0.34,
            y,
            "#b7b2aa" if blue else "#d49478",
            0.7,
        )
        for x in range(24, 85, 12):
            m.line(x, y, x - 1, y + 7, INK, 0.35)
    m.line(18, 13, 82, 13, "#e1c4a4", 1.2)
    m.panel(65, 7, 10, 20, "url(#dark)")
    m.ellipse(70, 7, 5, 1.6, INK)
    m.rect(43, 62, 18, 27, "url(#wood)", 2, INK, 1)
    m.rect(46, 65, 11, 13, "url(#glass)", 1)
    m.ellipse(57, 80, 1, 1, AMBER)
    for x in (21, 68):
        m.window(x, 57, 12, 16)
        m.line(x + 6, 58, x + 6, 72, "#b1b8b0", 0.7)
        m.rect(x - 2, 75, 16, 3, "url(#wood)", 1)
    m.rect(38, 89, 29, 4, "url(#metal)", 1)
    if name == "workshop":
        m.rect(40, 58, 25, 30, INK, 1)
        m.vent(42, 60, 21, 26)
        m.ellipse(79, 48, 5, 5, AMBER, INK)
    if name == "market":
        m.rect(8, 48, 84, 7, "url(#wood)", 1)
        for i in range(7):
            m.rect(
                8 + i * 12, 43, 12, 13, "url(#red)" if i % 2 == 0 else "url(#wall)", 1
            )
        m.panel(12, 75, 76, 16, "url(#wood)")
        for i in range(8):
            m.ellipse(19 + i * 9, 74, 3, 3, TEAL if i < 4 else AMBER)
    return m


def prop(name):
    m = Model()
    m.shadow()
    if name in ("barrel", "beehive"):
        m.rect(24, 22, 52, 61, "url(#wood)", 15, INK, 1)
        m.ellipse(50, 23, 26, 8, "url(#wood)", INK)
        for y in (36, 66):
            m.rect(24, y, 52, 5, "url(#dark)", 1)
        for x in (34, 45, 56, 67):
            m.line(x, 32, x, 80, "#6d4e3e", 1)
        if name == "beehive":
            m.ellipse(50, 70, 9, 5, INK)
    elif name.startswith("fence"):
        if name == "fence_h":
            for y in (45, 67):
                m.panel(0, y, 100, 8, "url(#wood)")
            xs = (12, 82)
        elif name == "fence_v":
            m.panel(47, 0, 8, 100, "url(#wood)")
            xs = (43,)
        else:
            xs = (43,)
        for x in xs:
            m.path(f"M{x} 85V30l7 -8l7 8v55Z", "url(#wood)", INK)
            m.ellipse(x + 7, 48, 1, 1, WHITE)
    elif name.startswith("cable"):
        m.parts.clear()
        if name != "cable_v":
            m.line(0, 50, 100, 50, INK, 10)
            m.line(0, 48, 100, 48, "#d7a35a", 4)
            for x in range(10, 100, 20):
                m.rect(x, 44, 3, 12, "url(#metal)", 1)
        if name != "cable_h":
            m.line(50, 0, 50, 100, INK, 10)
            m.line(48, 0, 48, 100, "#d7a35a", 4)
            for y in range(10, 100, 20):
                m.rect(44, y, 12, 3, "url(#metal)", 1)
    elif name == "ladder":
        for x in (29, 66):
            m.panel(x, 4, 6, 92, "url(#wood)")
        for y in range(13, 95, 13):
            m.panel(30, y, 41, 5, "url(#wood)")
    elif name == "notice_board":
        for x in (28, 66):
            m.panel(x, 27, 6, 64, "url(#wood)")
        m.panel(16, 16, 68, 49, "url(#wood)")
        for x, y in ((24, 25), (48, 30), (62, 24)):
            m.rect(x, y, 13, 23, "#e2d2ab", 1)
            m.line(x + 3, y + 6, x + 10, y + 6, "#a1937a", 1)
            m.ellipse(x + 6, y + 2, 1, 1, RED)
    elif name == "well":
        m.ellipse(50, 76, 30, 14, "url(#metal)", INK)
        m.rect(20, 64, 60, 12, "url(#metal)")
        m.ellipse(50, 64, 30, 13, "url(#metal)", INK)
        m.ellipse(50, 64, 21, 8, "url(#glass)", INK)
        for x in (24, 72):
            m.panel(x, 24, 5, 48, "url(#wood)")
        m.path("M12 30L50 9L88 30Z", "url(#red)", INK)
        m.line(28, 38, 72, 38, "#a1a9ad", 3)
        m.line(50, 38, 50, 65, "#d0bfa0", 1)
    elif name == "workbench":
        for x in (19, 73):
            m.panel(x, 56, 8, 31, "url(#wood)")
        m.panel(12, 43, 77, 18, "url(#wood)")
        m.path("M15 43L25 29H78L89 43Z", "url(#wood)", INK)
        m.panel(25, 31, 16, 10, "url(#dark)")
        m.line(55, 34, 72, 40, WHITE, 2)
    elif name == "wall":
        for y in range(8, 95, 22):
            for x in range(-20, 110, 30):
                m.panel(x + (12 if y % 2 else 0), y, 29, 21)
    elif name == "storage":
        m.panel(14, 25, 72, 61, "url(#wood)")
        m.panel(14, 22, 72, 16, "url(#wood)")
        for x in (24, 68):
            m.panel(x, 25, 7, 61, "url(#dark)")
        m.panel(44, 40, 12, 17)
        m.rect(48, 46, 4, 6, AMBER, 1)
    return m


def building(name):
    if name in ("house_red", "house_blue", "workshop", "hut", "market"):
        return house(name)
    if name in (
        "well",
        "notice_board",
        "ladder",
        "wall",
        "workbench",
        "storage",
    ) or name.startswith(("fence", "cable")):
        return prop(name)
    if name == "drone":
        return drone(name)
    if name in ("ship", "wreck"):
        m = ship(name)
        if name == "wreck":
            m.path("M41 51L53 57L47 63L58 68", "none", INK, 2)
            m.ellipse(57, 71, 5, 4, "#493f39")
        return m
    m = Model()
    m.shadow()
    if name in ("landing_pad", "shipyard"):
        m.panel(5, 15, 90, 77, "url(#dark)")
        m.path("M10 23H90V83H10Z", "none", "#849aa8", 1)
        m.ellipse(50, 53, 28, 25, "none", AMBER, 1.5)
        m.path("M41 40V65M59 40V65M41 53H59", "none", "#cdd9d7", 4)
        for x in (10, 87):
            for y in (23, 81):
                m.rect(x, y, 3, 3, TEAL, 1)
        if name == "shipyard":
            for x in (8, 86):
                m.panel(x, 8, 7, 75, "url(#metal)")
            m.panel(8, 8, 85, 7, "url(#wood)")
            m.line(66, 15, 66, 43, "#a3b4be", 1)
            m.path("M66 43v6q-8 7 -9 -1", "none", AMBER, 2)
        return m
    if name == "wind_turbine":
        m.path("M46 90L48 36H53L57 90Z", "url(#metal)", INK)
        for a in (0, 120, 240):
            m.raw(f'<g transform="rotate({a} 50 36)">')
            m.path("M48 37L43 9L48 2L53 34Z", "url(#metal)", INK, 0.7)
            m.raw("</g>")
        m.ellipse(50, 36, 5, 5, "url(#glass)", INK)
        return m
    if name == "solar_panel":
        m.panel(42, 61, 15, 27, "url(#dark)")
        m.solar(9, 18, 82, 52)
        return m
    if name == "ancient_ruin":
        m.panel(8, 75, 84, 16, "url(#dark)")
        for x, h in ((14, 51), (42, 34), (70, 60)):
            m.path(f"M{x} 83V{83 - h}l5 -3l3 7l7 -4V83Z", "url(#metal)", INK)
            m.line(x + 4, 81, x + 4, 86 - h, "#c7d1cd", 0.9)
        m.ellipse(50, 79, 12, 7, "url(#glass)")
        m.path("M50 73V85M43 79H57", "none", TEAL, 1)
        return m
    if name == "charcoal_kiln":
        m.path("M12 85V65Q15 17 50 17Q85 17 88 65V85Z", "url(#wood)", INK)
        for y in (33, 45, 58, 71):
            m.path(f"M18 {y}Q50 {y - 5} 82 {y}", "none", "#694d40", 1)
        m.path("M36 85V63Q50 42 64 63V85Z", INK)
        m.path("M42 84L45 68L51 75L56 62L60 84Z", AMBER)
        m.panel(43, 8, 14, 14, "url(#dark)")
        return m
    # Industrial modules share a manufactured plinth, not a generic icon.
    m.panel(9, 70, 82, 19, "url(#dark)")
    for x in (15, 81):
        m.rect(x, 83, 4, 2, TEAL, 1)
    if name in ("terminal", "terminal_2", "terminal_3"):
        m.panel(12, 38, 76, 40)
        m.window(18, 43, 64, 26)
        for i in range(8):
            m.rect(23 + i * 7, 62 - i % 4 * 3, 3, 4 + i % 4 * 3, TEAL, 0.5)
        for x, c in ((23, TEAL), (42, AMBER), (61, RED)):
            m.rect(x, 72, 12, 3, c, 0.5)
        level = {"terminal": 1, "terminal_2": 2, "terminal_3": 3}[name]
        for i in range(level):
            x = 30 + i * 18
            m.line(x, 38, x, 16 - i * 3, "#91aabb", 2)
            m.ellipse(x, 15 - i * 3, 3, 3, TEAL if i < 2 else "#b69bce")
    elif name in ("reactor", "fusion_reactor"):
        if name == "fusion_reactor":
            m.ellipse(50, 45, 37, 32, "url(#metal)", INK, 1)
            m.ellipse(50, 45, 26, 21, "url(#dark)", INK, 1)
            m.ellipse(50, 45, 20, 15, "none", TEAL, 3)
            m.ellipse(50, 45, 19, 14, "none", "#d7faf0", 0.7)
            for a in range(0, 360, 45):
                m.raw(f'<g transform="rotate({a} 50 45)">')
                m.panel(47, 14, 6, 10, "url(#dark)")
                m.raw("</g>")
        else:
            m.path("M15 78Q27 40 20 15H45Q38 40 50 78Z", "url(#metal)", INK)
            m.ellipse(32.5, 15, 12.5, 4, "url(#dark)", WHITE)
            for x in (26, 32, 38):
                m.line(x, 27, x, 70, "#6c8194", 0.6)
            m.ellipse(69, 58, 18, 20, "url(#metal)", INK)
            m.ellipse(69, 55, 9, 9, "url(#energy)", INK)
        m.vent(16, 73, 18, 9)
        m.vent(66, 73, 18, 9)
    elif name == "hydroponics":
        m.panel(13, 34, 74, 43, "url(#dark)")
        for x in range(20, 86, 12):
            m.path(
                f"M{x} 70V47m0 14q-10 -10 -7 -12m7 17q10 -10 7 -12",
                "none",
                "#a0c779",
                2,
            )
        m.path("M13 34L27 17H73L87 34Z", "url(#glass)", INK)
        m.rect(13, 34, 74, 40, "#b2dfd4", 2)
        m.parts[-1] = m.parts[-1].replace("/>", ' opacity=".17"/>')
        for x in range(13, 88, 18):
            m.line(x, 34, x, 77, "#cadfdb", 1)
        m.line(13, 34, 87, 34, WHITE, 1)
    elif name == "infirmary":
        m.panel(14, 30, 72, 48, "url(#wall)")
        m.path("M9 31L50 10L91 31Z", "url(#metal)", INK)
        m.path("M46 38H55V48H65V57H55V67H46V57H36V48H46Z", RED)
        m.window(19, 53, 11, 20)
        m.window(71, 53, 9, 20)
    elif name in ("refinery", "water_purifier", "air_filter"):
        for x in (19, 55):
            m.rect(x, 22, 26, 50, "url(#metal)", 8, INK)
            m.ellipse(x + 13, 23, 13, 5, "url(#metal)", INK)
            m.rect(x + 6, 35, 14, 22, "url(#glass)", 2)
            m.line(x + 4, 62, x + 22, 62, "#dbe6e7", 1)
        m.path("M32 22V12H68V22M32 72V79H68V72", "none", "#6d8796", 5)
        m.path("M32 22V12H68V22", "none", "#d1dfe0", 1)
        if name == "air_filter":
            for x in (32, 68):
                m.ellipse(x, 48, 13, 16, "url(#dark)", INK)
                for a in range(0, 360, 120):
                    m.raw(f'<g transform="rotate({a} {x} 48)">')
                    m.path(f"M{x} 48q-15 -13 1 -12q8 6 -1 12", "url(#metal)")
                    m.raw("</g>")
                m.ellipse(x, 48, 3, 3, TEAL)
        elif name == "water_purifier":
            for x in (25, 61):
                m.path(f"M{x + 7} 40q-12 13 0 16q12 -3 0 -16", "url(#energy)")
            m.line(17, 77, 83, 77, TEAL, 2)
        else:
            m.panel(43, 9, 13, 51, "url(#dark)")
            for y in range(15, 57, 7):
                m.line(45, y, 54, y, AMBER, 1)
    elif name in ("smelter", "generator", "heater"):
        m.panel(15, 35, 70, 42)
        m.panel(23, 11, 13, 27, "url(#dark)")
        m.ellipse(29.5, 11, 6.5, 2, INK)
        m.rect(23, 46, 30, 24, INK, 3)
        m.rect(27, 50, 22, 16, "url(#wood)", 2)
        for x in (30, 36, 42):
            m.line(x, 53, x, 64, AMBER, 2)
        m.vent(61, 44, 17, 28)
        m.panel(43, 29, 31, 8, "url(#dark)")
        if name == "generator":
            m.panel(16, 23, 67, 49)
            m.ellipse(39, 47, 18, 19, "url(#dark)", INK)
            for a in range(0, 360, 45):
                rad = math.radians(a)
                m.line(
                    39 + 7 * math.cos(rad),
                    47 + 7 * math.sin(rad),
                    39 + 14 * math.cos(rad),
                    47 + 14 * math.sin(rad),
                    "#91a7b6",
                    2,
                )
            m.ellipse(39, 47, 6, 6, "url(#metal)", INK)
            m.path("M69 31L61 48H68L62 62L77 43H69Z", AMBER)
        elif name == "heater":
            m.panel(20, 21, 60, 55, "url(#dark)")
            for x in (29, 39, 49, 59, 69):
                m.rect(x, 30, 3, 35, AMBER, 1)
                m.line(x + 1, 32, x + 1, 60, "#ffe0a2", 0.8)
            m.line(22, 39, 78, 39, "#9bafba", 1)
            m.line(22, 55, 78, 55, "#9bafba", 1)
    elif name == "water_wheel":
        m.panel(11, 28, 32, 46, "url(#wood)")
        m.ellipse(61, 52, 29, 29, "url(#wood)", INK, 2)
        m.ellipse(61, 52, 21, 21, "url(#glass)", INK, 2)
        for a in range(0, 360, 45):
            rad = math.radians(a)
            m.line(
                61, 52, 61 + 27 * math.cos(rad), 52 + 27 * math.sin(rad), "#c4a47b", 3
            )
        m.ellipse(61, 52, 6, 6, "url(#metal)", INK)
    elif name == "orbital_depot":
        for x, c in ((15, "url(#wood)"), (37, "url(#glass)"), (59, "url(#red)")):
            m.panel(x, 48, 19, 26, c)
            for xx in range(x + 4, x + 18, 5):
                m.line(xx, 52, xx, 70, INK, 0.6)
        m.panel(79, 10, 8, 66, "url(#metal)")
        m.path("M45 16H83V23H45Z", "url(#wood)", INK)
        m.line(52, 23, 52, 39, "#c3d0d5", 1)
    elif name == "drone_hub":
        m.panel(15, 29, 70, 49)
        m.ellipse(50, 51, 24, 21, "url(#dark)", INK)
        m.path("M36 51H64M50 39V63", "none", AMBER, 3)
        m.line(78, 30, 78, 11, "#bacbd3", 2)
        m.ellipse(78, 10, 3, 3, TEAL)
    elif name == "elevator":
        for x in (20, 73):
            m.panel(x, 8, 7, 71, "url(#metal)")
        m.panel(20, 8, 60, 8, "url(#wood)")
        m.panel(30, 31, 40, 41, "url(#dark)")
        m.path("M42 54L50 42L58 54M50 42V64", "none", AMBER, 2)
        m.line(50, 16, 50, 31, "#afc3cf", 1)
    elif name == "battery":
        m.panel(29, 22, 42, 55)
        m.panel(40, 13, 20, 9, "url(#dark)")
        m.rect(36, 30, 28, 39, INK, 2)
        for y in (35, 45, 55):
            m.rect(41, y, 18, 6, TEAL, 1)
    elif name == "pump":
        m.path("M22 78V46Q22 28 42 28H63V15", "none", "#50667b", 12)
        m.path("M22 78V46Q22 28 42 28H63V15", "none", "#b9d1da", 7)
        m.ellipse(50, 54, 20, 20, "url(#metal)", INK)
        m.ellipse(50, 54, 12, 12, "url(#glass)", INK)
        m.line(50, 54, 57, 48, TEAL, 2)
    else:
        raise ValueError(f"No modern building model: {name}")
    return m


def sphere(kind, diameter, light, seed):
    """Continuous normals, layered surface noise, atmosphere and specular water."""
    size = diameter * SCALE
    img = Image.new("RGBA", (size, size))
    px = img.load()
    n1, n2, n3 = (
        space_art.ValueNoise(seed + i, cell) for i, cell in enumerate((13, 5, 1))
    )
    cloud = space_art.ValueNoise(seed + 9, 8)
    lx, ly, lz = light
    for y in range(size):
        ny = (y + 0.5 - size / 2) / (size / 2)
        for x in range(size):
            nx = (x + 0.5 - size / 2) / (size / 2)
            rr = nx * nx + ny * ny
            if rr >= 1:
                continue
            nz = math.sqrt(1 - rr)
            # Spherical projection keeps continents curved at the limb.
            u = math.atan2(nx, nz) * diameter * 0.5
            v = math.asin(ny) * diameter * 0.5
            noise = n1(u, v) * 0.58 + n2(u, v) * 0.29 + n3(u, v) * 0.13
            detail = n3(u * 2, v * 2)
            lit = nx * lx + ny * ly + nz * lz
            glow = False
            spec = 0
            if kind == "terran":
                if abs(ny) > 0.86 + noise * 0.08:
                    color = (212, 228, 228)
                elif noise > 0.52:
                    color = (96, 133, 88) if noise < 0.68 else (145, 143, 108)
                else:
                    color = (27, 77, 107) if noise < 0.46 else (48, 113, 133)
                    half_norm = math.sqrt(lx * lx + ly * ly + (lz + 1) ** 2)
                    spec = (
                        max(0, (nx * lx + ny * ly + nz * (lz + 1)) / half_norm) ** 32
                        * 0.3
                    )
                c = max(0, (cloud(u + noise * 8, v * 0.8) - 0.57) * 3)
                color = tuple(min(255, int(c * 220 + (1 - c) * q)) for q in color)
            elif kind == "gas":
                band = (math.sin(v * 0.24 + n1(u, v) * 6) + 1) * 0.5
                color = tuple(
                    int(a + (b - a) * band)
                    for a, b in zip((127, 92, 77), (228, 197, 156))
                )
                if ((nx - 0.3) / 0.23) ** 2 + ((ny - 0.2) / 0.12) ** 2 < 1:
                    color = (170, 104, 75)
            elif kind == "ice":
                fissure = abs(n2(u, v) - 0.5) < 0.018
                color = (
                    (94, 150, 178)
                    if fissure
                    else (
                        178 + int(noise * 50),
                        207 + int(noise * 30),
                        218 + int(noise * 27),
                    )
                )
            elif kind == "desert":
                band = (math.sin(v * 0.8 + n1(u, v) * 12) + 1) * 0.5
                color = (
                    179 + int(band * 45),
                    133 + int(band * 46),
                    89 + int(band * 47),
                )
            elif kind == "volcanic":
                glow = abs(n2(u, v) - 0.5) < 0.025
                color = (
                    (244, 110 + int(detail * 70), 43)
                    if glow
                    else (
                        65 + int(noise * 28),
                        57 + int(noise * 17),
                        66 + int(noise * 20),
                    )
                )
            else:
                color = (
                    103 + int(noise * 68),
                    111 + int(noise * 67),
                    123 + int(noise * 63),
                )
                crater = max(0, 1 - abs(n2(u, v) - 0.38) * 35)
                color = tuple(int(q * (1 - crater * 0.16)) for q in color)
            shade = 0.19 + 0.81 * max(0, lit) ** 0.65
            shade *= 0.93 + detail * 0.14
            if glow:
                shade = 1
            color = [max(0, min(255, int(q * shade + spec * 190))) for q in color]
            if kind in ("terran", "ice", "gas"):
                rim = (1 - nz) ** 4 * max(0, lit + 0.25) * 0.65
                tint = (95, 191, 222) if kind != "gas" else (215, 185, 149)
                color = [int(q * (1 - rim) + t * rim) for q, t in zip(color, tint)]
            edge = min(1, (1 - math.sqrt(rr)) * size / 2)
            px[x, y] = tuple(color) + (int(edge * 255),)
    return img


def gas_ring(sphere_img):
    diameter = sphere_img.width // SCALE
    pad = int(diameter * 0.38)
    width = (diameter + pad * 2) * SCALE
    back = Image.new("RGBA", (width, width))
    front = back.copy()
    bp, fp = back.load(), front.load()
    a = width / 2 - SCALE
    b = a * 0.32
    inner = (diameter / 2 + 6) * SCALE / a
    for y in range(width):
        for x in range(width):
            dx, dy = x + 0.5 - width / 2, y + 0.5 - width / 2
            rx = dx * math.cos(-0.35) - dy * math.sin(-0.35)
            ry = dx * math.sin(-0.35) + dy * math.cos(-0.35)
            r = math.hypot(rx / a, ry / b)
            if not inner < r < 1 or 0.84 < r < 0.856:
                continue
            band = 0.72 + 0.18 * math.sin(r * 180) + 0.08 * math.sin(r * 430)
            color = tuple(int(c * band) for c in (210, 187, 154))
            alpha = int(210 * min(1, (1 - r) * 100, (r - inner) * 100))
            (bp if ry < 0 else fp)[x, y] = color + (alpha,)
    back.alpha_composite(sphere_img, (pad * SCALE, pad * SCALE))
    back.alpha_composite(front)
    return back


def effect(name, width, height, frame=0):
    img = Image.new("RGBA", (width, height))
    px = img.load()
    noise = space_art.ValueNoise(201 + frame, 11)
    fine = space_art.ValueNoise(302 + frame, 4)
    for y in range(height):
        for x in range(width):
            dx, dy = (
                (x + 0.5 - width / 2) / (width / 2),
                (y + 0.5 - height / 2) / (height / 2),
            )
            r = math.hypot(dx, dy)
            if r >= 1:
                continue
            a = math.atan2(dy, dx)
            n = noise(x / SCALE, y / SCALE) * 0.7 + fine(x / SCALE, y / SCALE) * 0.3
            if name == "sun":
                core = 170 / 258
                if r < core:
                    t = r / core
                    c = (
                        255,
                        int(179 + 60 * (1 - t * t) + n * 16),
                        int(83 + 115 * (1 - t) + n * 25),
                    )
                    alpha = 255
                else:
                    t = (r - core) / (1 - core)
                    c = (244, 161, 75)
                    alpha = int(180 * (1 - t) ** 3 * (0.7 + n * 0.4))
            elif name.startswith("nebula"):
                palettes = [
                    ((109, 91, 148), (56, 100, 139)),
                    ((44, 87, 128), (65, 129, 130)),
                    ((128, 75, 90), (83, 71, 133)),
                ]
                aa, bb = palettes[int(name[-1])]
                c = tuple(int(q + (t - q) * n) for q, t in zip(aa, bb))
                alpha = int(max(0, n - 0.24) * (1 - r * r) ** 2 * 150)
            elif name == "explosion":
                progress = frame / 4
                boundary = 0.2 + progress * 0.65
                plume = max(0, 1 - r / boundary) * (0.6 + n * 0.7)
                c = (
                    (
                        255,
                        int(130 + 100 * (1 - progress)),
                        int(57 + 130 * (1 - progress)),
                    )
                    if frame < 3
                    else (112, 119, 130)
                )
                alpha = int(min(255, plume * 650 * (1 - progress * 0.7)))
            else:
                spiral = (math.sin(a * 3 + r * 16 + n * 2) + 1) * 0.5
                c = (
                    int(71 + spiral * 61),
                    int(127 + spiral * 93),
                    int(174 + spiral * 66),
                )
                alpha = int(min(255, ((1 - r) ** 1.4 * (0.2 + spiral * 0.8)) * 235))
                if name == "gate_core" and r > 0.74:
                    alpha = 0
            px[x, y] = tuple(max(0, min(255, q)) for q in c) + (
                max(0, min(255, alpha)),
            )
    return img


def rock_surface(name, width, biome=None, variant=0, ground=False):
    """An irregular mineral model with continuous normals and recessed craters."""
    rnd = random.Random(name + str(variant))
    harmonics = [rnd.uniform(0, math.tau) for _ in range(3)]
    noise = space_art.ValueNoise(17 + variant * 13, 3)
    fine = space_art.ValueNoise(73 + variant, 1)
    craters = [
        (rnd.uniform(-0.45, 0.45), rnd.uniform(-0.4, 0.4), rnd.uniform(0.07, 0.17))
        for _ in range(6)
    ]
    colors = {
        None: (128, 144, 157),
        "ice": (169, 201, 216),
        "desert": (160, 139, 112),
        "volcanic": (91, 83, 91),
        "rocky": (131, 144, 163),
    }
    base = colors[biome] if name != "coal" else (69, 77, 88)
    img = Image.new("RGBA", (width, width))
    px = img.load()
    for y in range(width):
        for x in range(width):
            dx = (x + 0.5 - width / 2) / (width / 2)
            dy = (y + 0.5 - width / 2) / (width / 2)
            a = math.atan2(dy, dx)
            edge = (
                0.81
                + 0.055 * math.sin(a * 3 + harmonics[0])
                + 0.045 * math.sin(a * 5 + harmonics[1])
                + 0.025 * math.sin(a * 9 + harmonics[2])
            )
            r = math.hypot(dx, dy) / edge
            if r >= 1:
                continue
            z = math.sqrt(1 - r * r)
            u, v = x / SCALE, y / SCALE
            n = noise(u, v)
            detail = fine(u * 2, v * 2)
            light = 0.34 + 0.65 * max(0, (-dx * 0.45 - dy * 0.5 + z * 0.74))
            relief = 1
            for cx, cy, radius in craters:
                cr = math.hypot(dx - cx, dy - cy) / radius
                if cr < 1.3:
                    relief *= (
                        1
                        - 0.32 * math.exp(-cr * cr * 3)
                        + 0.2 * math.exp(-(((cr - 1) / 0.2) ** 2))
                    )
            factor = light * (0.8 + n * 0.3 + detail * 0.12) * relief
            color = tuple(min(255, int(c * factor)) for c in base)
            if name in ("ore", "crystal", "coal"):
                mineral = abs(noise(u * 1.6, v * 1.6) - 0.48) < 0.04 and n > 0.45
                if mineral:
                    accent = (
                        (110, 211, 200)
                        if name == "crystal"
                        or (name == "coal" and biome in ("ice", "desert", "rocky"))
                        else (222, 167, 90)
                        if name == "ore"
                        else (101, 122, 151)
                    )
                    color = tuple(
                        min(255, int(c * (0.6 + detail * 0.4))) for c in accent
                    )
            alpha = int(255 * min(1, (1 - r) * width / 2))
            px[x, y] = color + (alpha,)
    if ground:
        shadow = Model()
        shadow.shadow(52, 86, 42, 10)
        bg = shadow.render(width, width)
        bg.alpha_composite(img)
        return bg
    return img


def render_asset(path, logical_size, biome=None):
    folder, name = path.split("/")
    name = name[:-4]
    w, h = (n * SCALE for n in logical_size)
    if folder == "tiles":
        return terrain(name, biome).render(w, h)
    if folder == "overlays":
        return overlay(name, biome).render(w, h)
    if folder == "characters":
        return character(name).render(w, h)
    if folder == "crops":
        return vegetation(name, biome).render(w, h)
    if folder == "buildings":
        return building(name).render(w, h)
    if folder == "objects":
        if name.startswith(("tree", "bush", "sprout", "mushroom")):
            m = vegetation(name, biome)
        elif name in ("barrel", "beehive"):
            m = prop(name)
        elif name == "cave_entrance":
            m = rock(name, biome)
        else:
            return rock_surface(name, w, biome, ground=True)
        return m.render(w, h)
    if folder != "space":
        raise ValueError(path)
    if name in ("ship_pionier", "freighter", "missile", "lane_ring"):
        m = ring(True) if name == "lane_ring" else ship(name)
        sheet = Image.new("RGBA", (w, h))
        for frame in range(32):
            sheet.alpha_composite(m.render(h, h, frame * 360 / 32), (frame * h, 0))
        return sheet
    if name.startswith("planet_"):
        body = next(b for b in space_art.BODIES if b[0] == name[7:])
        index = space_art.BODIES.index(body)
        _, kind, bx, by, diameter = body
        img = sphere(kind, diameter, space_art.light_direction(bx, by), 31 + index * 17)
        return gas_ring(img) if kind == "gas" else img
    if name.startswith("station"):
        return station(name.endswith("outpost")).render(w, h)
    if name == "gate_ring":
        return ring().render(w, h)
    if name in ("target_buoy", "target_drone", "space_drone"):
        return drone(name).render(w, h)
    if name == "wreck":
        return building("wreck").render(w, h, 32)
    if name.startswith("asteroids"):
        size = int(name.split("_")[-1]) * SCALE
        sheet = Image.new("RGBA", (w, h))
        for row, kind in enumerate(("rock", "ore", "crystal")):
            for col in range(4):
                sheet.alpha_composite(
                    rock_surface(kind, size, variant=col), (col * size, row * size)
                )
        return sheet
    if name == "explosion":
        sheet = Image.new("RGBA", (w, h))
        for frame in range(5):
            sheet.alpha_composite(effect(name, h, h, frame), (frame * h, 0))
        return sheet
    if name in ("sun", "anomaly", "gate_core") or name.startswith("nebula"):
        return effect(name, w, h)
    raise ValueError(f"No modern model for {path}")


def preview(out, manifest, preview_dir):
    """Readable category sheets; atlases show one representative frame."""
    preview_dir.mkdir(parents=True, exist_ok=True)
    font = ImageFont.load_default(size=13)
    for category in ("buildings", "space", "objects", "characters", "tiles"):
        files = [p for p in manifest if p.startswith(category + "/")]
        cols, cell = 6, 180
        sheet = Image.new(
            "RGB", (cols * cell, 48 + math.ceil(len(files) / cols) * cell), "#182432"
        )
        draw = ImageDraw.Draw(sheet)
        draw.text(
            (18, 14),
            f"VOID TRADER / {category.upper()} / MODERN ART",
            font=font,
            fill="#dce7ed",
        )
        for i, path in enumerate(files):
            img = Image.open(out / path).convert("RGBA")
            if img.width > img.height * 3:
                img = img.crop((0, 0, img.height, img.height))
            if "asteroids_" in path:
                img = img.crop((0, 0, img.width // 4, img.height // 3))
            img.thumbnail((152, 140), Image.Resampling.LANCZOS)
            # Preview enlargement only; source PNGs are never upscaled.
            if max(img.size) < 100:
                img = img.resize(
                    (img.width * 2, img.height * 2), Image.Resampling.LANCZOS
                )
            x = (i % cols) * cell + (cell - img.width) // 2
            y = 48 + (i // cols) * cell
            sheet.paste(img, (x, y + 8), img)
            draw.text(
                ((i % cols) * cell + 9, y + 153),
                Path(path).stem,
                font=font,
                fill="#b0c1d0",
            )
        sheet.save(preview_dir / f"{category}.png")


def build(out=None, app_copy=None, preview_dir=None):
    if shutil.which("rsvg-convert") is None:
        raise SystemExit("Install librsvg (rsvg-convert) before building the art pack.")
    out = out or ROOT / "assets/pixel-art"
    app_copy = app_copy or ROOT / "apps/void_trader/assets/pixel-art"
    preview_dir = preview_dir or ART / "out"
    layout = json.loads((ART / "layout.json").read_text())
    manifest = {}
    for biome in BIOMES:
        for path, size in layout.items():
            if biome and path.split("/")[0] not in ("tiles", "overlays", "objects"):
                continue
            dest = f"biomes/{biome}/{path}" if biome else path
            img = render_asset(path, size, biome)
            assert img.size == tuple(n * SCALE for n in size), dest
            target = out / dest
            target.parent.mkdir(parents=True, exist_ok=True)
            img.save(target, optimize=True)
            info = {
                "size": list(img.size),
                "logicalSize": size,
                "source": "modern_art: procedural vector/material model",
            }
            if img.width == img.height * 32:
                info["frames"] = {"columns": 32, "rows": 1}
            elif "asteroids_" in path:
                info["frames"] = {"columns": 4, "rows": 3}
            elif path == "space/explosion.png":
                info["frames"] = {"columns": 5, "rows": 1}
            manifest[dest] = info
        print(f"Rendered {biome or 'base'}: {len(manifest)} assets", flush=True)
    data = {
        "tileSize": 16,
        "textureScale": SCALE,
        "style": "modern-2d-v1",
        "note": "Rendered from tools/art/modern_art.py; logical sizes and atlas order preserved.",
        "sprites": manifest,
    }
    (out / "manifest.json").write_text(
        json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    )
    # Mirror only generated files; do not delete the destination tree mid-build.
    for path in [*manifest, "manifest.json"]:
        dest = app_copy / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(out / path, dest)
    preview(out, manifest, preview_dir)
    print(
        f"{len(manifest)} sprites rendered at {SCALE}×; previews: {preview_dir}",
        flush=True,
    )


if __name__ == "__main__":
    build()
