"""Weltraum-Sprites für Void Trader (Weltraum-Roadmap 29.11.2026).

Wird von build_pixel_art.py aufgerufen und nutzt dessen Palette, save(),
new() und outline(), damit Weltraum und Planetenoberfläche denselben Stil
haben: 16-px-Raster, Kenney-Palette, dunkle Konturlinie.

Planeten werden pro Himmelskörper gezeichnet: Größe und Lichtrichtung
(zur Sonne hin) folgen der Tabelle BODIES, die zu `starterSystem` in
packages/vt_system/lib/src/star_system.dart passen muss. Eine Weltraum-
Einheit ist ein halber Bildschirm-Pixel der Spielwelt — ein Sprite-Pixel
deckt also zwei Einheiten ab; ein Körper mit Radius r ist r Pixel breit.
"""

from __future__ import annotations

import math
import random

from PIL import Image, ImageDraw

# (id, Art, x, y, Radius) — wie starterSystem in vt_system.
BODIES = [
    ("ignis", "volcanic", -1350, -520, 38),
    ("home-planet", "terran", 2600, 420, 56),
    ("ferrum", "rocky", -1500, 3300, 44),
    ("sandor", "desert", 4300, -3000, 50),
    ("titanor", "gas", 8800, 3000, 150),
    ("lyra", "rocky", 9200, 2700, 22),
    ("mira", "ice", 8470, 3430, 18),
    ("glacis", "ice", -9600, 4600, 46),
]

BAYER4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def dither(x: int, y: int) -> float:
    """Schwelle 0..1 aus einer 4×4-Bayer-Matrix."""
    return (BAYER4[y % 4][x % 4] + 0.5) / 16


def shade(color, factor: float):
    r, g, b, a = color
    return (
        max(0, min(255, round(r * factor))),
        max(0, min(255, round(g * factor))),
        max(0, min(255, round(b * factor))),
        a,
    )


def mix(a, b, t: float):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


class ValueNoise:
    """Einfaches, reproduzierbares Wert-Rauschen für Planetenoberflächen."""

    def __init__(self, seed: int, cell: int):
        self.seed = seed
        self.cell = cell

    def _hash(self, x: int, y: int) -> float:
        h = (x * 374761393 + y * 668265263 + self.seed * 2147483647) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
        return (h & 0xFFFF) / 0xFFFF

    def __call__(self, x: float, y: float) -> float:
        gx, gy = x / self.cell, y / self.cell
        x0, y0 = math.floor(gx), math.floor(gy)
        tx, ty = gx - x0, gy - y0
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = self._hash(x0, y0)
        b = self._hash(x0 + 1, y0)
        c = self._hash(x0, y0 + 1)
        d = self._hash(x0 + 1, y0 + 1)
        return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty


def fbm(noise_a: ValueNoise, noise_b: ValueNoise, x: float, y: float) -> float:
    return noise_a(x, y) * 0.65 + noise_b(x, y) * 0.35


def build(ctx) -> None:
    """Zeichnet alle Weltraum-Sprites nach space/."""
    build_ship(ctx)
    build_freighter(ctx)
    build_planets(ctx)
    build_sun(ctx)
    build_stations(ctx)
    build_gate(ctx)
    build_asteroids(ctx)
    build_nebulae(ctx)
    build_lane_ring(ctx)
    build_sites(ctx)
    build_combat(ctx)


# --------------------------------------------------------------------------
# Schiff: Rumpf „Pionier“ in 32 Drehrichtungen
# --------------------------------------------------------------------------

SHIP_SIZE = 24
SHIP_FRAMES = 32


def pionier_base(ctx) -> Image.Image:
    """Das Schiff zeigt nach oben, ohne Kontur (die kommt nach dem Drehen)."""
    img = ctx.new(SHIP_SIZE, SHIP_SIZE)
    dr = ImageDraw.Draw(img)
    # Flügel
    dr.polygon([(11, 9), (3, 17), (3, 20), (11, 17)], fill=ctx.RED_DARK)
    dr.polygon([(12, 9), (20, 17), (20, 20), (12, 17)], fill=ctx.RED_DARK)
    dr.line((4, 18, 8, 15), fill=ctx.RED)
    dr.line((19, 18, 15, 15), fill=ctx.RED)
    # Rumpf
    dr.polygon([(11, 2), (12, 2), (15, 9), (15, 19), (8, 19), (8, 9)], fill=ctx.STONE_LIGHT)
    dr.line((8, 10, 8, 19), fill=ctx.STONE)
    dr.line((15, 10, 15, 19), fill=ctx.STONE)
    dr.line((11, 12, 11, 18), fill=ctx.STONE)
    # Cockpit
    dr.rectangle((10, 6, 13, 9), fill=ctx.NAVY)
    dr.point((11, 7), fill=ctx.BLUE_LIGHT)
    dr.point((12, 7), fill=ctx.BLUE)
    # Triebwerke
    dr.rectangle((8, 19, 10, 21), fill=ctx.STONE_DARK)
    dr.rectangle((13, 19, 15, 21), fill=ctx.STONE_DARK)
    dr.point((9, 21), fill=ctx.ORANGE)
    dr.point((14, 21), fill=ctx.ORANGE)
    return img


def rot_sprite(img: Image.Image, degrees: float, scale: int = 8) -> Image.Image:
    """Pixelgenaues Drehen: vergrößern, mit Nearest drehen, mittig
    zurückrechnen (RotSprite-Prinzip, vereinfacht)."""
    w, h = img.size
    big = img.resize((w * scale, h * scale), Image.NEAREST)
    big = big.rotate(-degrees, resample=Image.NEAREST, center=(w * scale / 2, h * scale / 2))
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    src, dst = big.load(), out.load()
    for y in range(h):
        for x in range(w):
            dst[x, y] = src[x * scale + scale // 2, y * scale + scale // 2]
    return out


def build_ship(ctx) -> None:
    base = pionier_base(ctx)
    strip = ctx.new(SHIP_SIZE * SHIP_FRAMES, SHIP_SIZE)
    for i in range(SHIP_FRAMES):
        frame = ctx.outline(rot_sprite(base, i * 360 / SHIP_FRAMES))
        strip.alpha_composite(frame, (i * SHIP_SIZE, 0))
    ctx.save(strip, "space/ship_pionier.png", "eigen (32 Drehrichtungen, 11,25° je Bild)")


def freighter_base(ctx) -> Image.Image:
    """Transporter (Kays Wunsch 29.11.2026): kantiger Frachter mit zwei
    Containern, zeigt nach oben."""
    img = ctx.new(SHIP_SIZE, SHIP_SIZE)
    dr = ImageDraw.Draw(img)
    # Container links und rechts am Rückgrat
    dr.rectangle((5, 8, 9, 18), fill=ctx.ORANGE)
    dr.rectangle((14, 8, 18, 18), fill=ctx.ORANGE)
    for y in (10, 13, 16):
        dr.line((5, y, 9, y), fill=ctx.RED_DARK)
        dr.line((14, y, 18, y), fill=ctx.RED_DARK)
    dr.line((5, 8, 9, 8), fill=ctx.YELLOW)
    dr.line((14, 8, 18, 8), fill=ctx.YELLOW)
    # Rückgrat und Bug
    dr.rectangle((10, 5, 13, 20), fill=ctx.STONE_LIGHT)
    dr.polygon([(10, 5), (11, 3), (12, 3), (13, 5)], fill=ctx.STONE_LIGHT)
    dr.line((10, 6, 10, 20), fill=ctx.STONE)
    # Brücke
    dr.rectangle((11, 5, 12, 6), fill=ctx.NAVY)
    dr.point((11, 5), fill=ctx.BLUE_LIGHT)
    # Triebwerk
    dr.rectangle((10, 20, 13, 21), fill=ctx.STONE_DARK)
    dr.point((11, 21), fill=ctx.ORANGE)
    dr.point((12, 21), fill=ctx.ORANGE)
    return img


def build_freighter(ctx) -> None:
    base = freighter_base(ctx)
    strip = ctx.new(SHIP_SIZE * SHIP_FRAMES, SHIP_SIZE)
    for i in range(SHIP_FRAMES):
        frame = ctx.outline(rot_sprite(base, i * 360 / SHIP_FRAMES))
        strip.alpha_composite(frame, (i * SHIP_SIZE, 0))
    ctx.save(strip, "space/freighter.png", "eigen (Transporter, 32 Drehrichtungen)")


# --------------------------------------------------------------------------
# Planeten und Monde
# --------------------------------------------------------------------------

def surface_color(ctx, kind: str, x: float, y: float, nx: float, ny: float, seed: int):
    """Grundfarbe der Oberfläche an einem Punkt; zweiter Wert = leuchtet
    selbst (Lava), wird also auf der Nachtseite nicht verdunkelt."""
    n1 = ValueNoise(seed, 9)
    n2 = ValueNoise(seed + 1, 4)
    v = fbm(n1, n2, x, y)
    if kind == "terran":
        if abs(ny) > 0.82 + v * 0.1:
            return ctx.WHITE, False
        if v > 0.57:
            land = ctx.GRASS if v < 0.68 else (ctx.GRASS_DARK if v < 0.76 else ctx.DIRT_MID)
            return land, False
        cloud = ValueNoise(seed + 5, 6)(x * 1.3, y)
        if cloud > 0.72:
            return ctx.WHITE, False
        return (ctx.BLUE if v > 0.4 else ctx.BLUE_DEEP), False
    if kind == "rocky":
        base = ctx.STONE if v > 0.45 else ctx.STONE_DARK
        if v > 0.7:
            base = ctx.STONE_LIGHT
        if v < 0.3:
            base = ctx.BROWN
        return base, False
    if kind == "desert":
        band = math.sin((y + v * 14) * 0.45)
        if band > 0.55:
            return ctx.CREAM, False
        return (ctx.DIRT if v > 0.45 else ctx.DIRT_MID), False
    if kind == "ice":
        if v < 0.32:
            return ctx.BLUE_LIGHT, False
        if 0.47 < v < 0.5:
            return ctx.STONE, False
        return (ctx.WHITE if v > 0.55 else ctx.STONE_LIGHT), False
    if kind == "volcanic":
        crack = ValueNoise(seed + 3, 5)(x, y)
        if 0.48 < crack < 0.53:
            return (ctx.YELLOW if crack > 0.505 else ctx.ORANGE), True
        return (ctx.BROWN if v > 0.5 else ctx.NAVY), False
    if kind == "gas":
        turbulence = ValueNoise(seed + 7, 12)(x, y) * 10
        band = math.sin((y + turbulence) * 0.16)
        palette = [ctx.BROWN, ctx.DIRT_MID, ctx.DIRT, ctx.CREAM, ctx.DIRT, ctx.ORANGE]
        idx = int((band + 1) / 2 * (len(palette) - 0.001))
        # Großer Sturmfleck
        sx, sy = x - 0.62 * 150, y - 0.38 * 150
        if (sx / 1.7) ** 2 + sy ** 2 < 64:
            return ctx.RED_DARK, False
        return palette[idx], False
    return ctx.STONE, False


def light_direction(x: float, y: float):
    """Einheitsvektor vom Körper zur Sonne (Bildschirmkoordinaten) mit
    etwas Höhe, damit die Mitte nicht schlagartig hell/dunkel wechselt."""
    length = math.hypot(x, y) or 1
    lx, ly, lz = -x / length, -y / length, 0.3
    norm = math.sqrt(lx * lx + ly * ly + lz * lz)
    return lx / norm, ly / norm, lz / norm


# (Schwelle, Helligkeit) von hell nach dunkel.
LIGHT_STEPS = [(0.82, 1.12), (0.3, 1.0), (-0.08, 0.74), (-0.38, 0.5), (-2.0, 0.32)]
DITHER_BAND = 0.07


def light_factor(lit: float, x: int, y: int) -> float:
    for i, (threshold, factor) in enumerate(LIGHT_STEPS):
        if lit >= threshold + DITHER_BAND:
            return factor
        if lit >= threshold - DITHER_BAND and i + 1 < len(LIGHT_STEPS):
            t = (lit - (threshold - DITHER_BAND)) / (2 * DITHER_BAND)
            return factor if t > dither(x, y) else LIGHT_STEPS[i + 1][1]
    return LIGHT_STEPS[-1][1]


def render_sphere(ctx, kind: str, radius_px: int, light, seed: int, atmosphere=None) -> Image.Image:
    d = radius_px
    r = d / 2
    img = ctx.new(d, d)
    px = img.load()
    lx, ly, lz = light
    for y in range(d):
        for x in range(d):
            nx = (x + 0.5 - r) / r
            ny = (y + 0.5 - r) / r
            rr = nx * nx + ny * ny
            if rr > 1:
                continue
            nz = math.sqrt(1 - rr)
            lit = nx * lx + ny * ly + nz * lz
            color, glows = surface_color(ctx, kind, x, y, nx, ny, seed)
            # Beleuchtung in wenigen Stufen, nur an den Übergängen gedithert.
            factor = light_factor(lit, x, y)
            if glows:
                factor = max(factor, 1.0)
            px[x, y] = shade(color, factor)
    img = ctx.outline(img, ctx.NAVY)
    if atmosphere is not None:
        # Heller Saum auf der Tagseite.
        out = img.load()
        for y in range(d):
            for x in range(d):
                if out[x, y][3] == 0:
                    continue
                nx = (x + 0.5 - r) / r
                ny = (y + 0.5 - r) / r
                if nx * nx + ny * ny > 0.86 and nx * lx + ny * ly > 0.35:
                    out[x, y] = atmosphere
    return img


def build_planets(ctx) -> None:
    for i, (body_id, kind, bx, by, radius) in enumerate(BODIES):
        light = light_direction(bx, by)
        atmosphere = ctx.BLUE_LIGHT if kind == "terran" else None
        sphere = render_sphere(ctx, kind, radius, light, seed=31 + i * 17, atmosphere=atmosphere)
        if kind == "gas":
            sphere = with_ring(ctx, sphere, light)
        ctx.save(sphere, f"space/planet_{body_id}.png", f"eigen ({kind}, Licht zur Sonne)")


def with_ring(ctx, sphere: Image.Image, light) -> Image.Image:
    """Ring um den Gasriesen: hintere Hälfte hinter, vordere vor der Kugel."""
    d = sphere.width
    pad = int(d * 0.38)
    w = d + pad * 2
    img = ctx.new(w, w)
    cx = cy = w / 2
    outer_a, outer_b = w / 2 - 1, (w / 2 - 1) * 0.32
    inner_a, inner_b = d / 2 + 6, (d / 2 + 6) * 0.32

    def ring_pixel(x, y):
        dx, dy = x + 0.5 - cx, y + 0.5 - cy
        # leicht geneigter Ring
        ang = -0.35
        rx = dx * math.cos(ang) - dy * math.sin(ang)
        ry = dx * math.sin(ang) + dy * math.cos(ang)
        outer = (rx / outer_a) ** 2 + (ry / outer_b) ** 2 <= 1
        inner = (rx / inner_a) ** 2 + (ry / inner_b) ** 2 <= 1
        if not outer or inner:
            return None
        band = math.hypot(rx / outer_a, ry / outer_b)
        color = ctx.CREAM if band > 0.9 else (ctx.STONE_LIGHT if band > 0.8 else ctx.DIRT)
        if 0.84 < band < 0.86:
            return None
        return color, ry < 0

    back = ctx.new(w, w)
    front = ctx.new(w, w)
    bp, fp = back.load(), front.load()
    for y in range(w):
        for x in range(w):
            hit = ring_pixel(x, y)
            if hit is None:
                continue
            color, behind = hit
            (bp if behind else fp)[x, y] = shade(color, 0.85)
    img.alpha_composite(ctx.outline(back, ctx.NAVY))
    img.alpha_composite(sphere, (pad, pad))
    img.alpha_composite(ctx.outline(front, ctx.NAVY))
    return img


# --------------------------------------------------------------------------
# Sonne
# --------------------------------------------------------------------------

def build_sun(ctx) -> None:
    core = 170
    corona = 44
    d = core + corona * 2
    img = ctx.new(d, d)
    px = img.load()
    c = d / 2
    noise = ValueNoise(77, 7)
    for y in range(d):
        for x in range(d):
            dist = math.hypot(x + 0.5 - c, y + 0.5 - c)
            if dist <= core / 2:
                t = dist / (core / 2)
                v = noise(x, y)
                if t < 0.55:
                    color = ctx.WHITE if v > 0.6 else (253, 236, 160, 255)
                elif t < 0.82:
                    color = ctx.YELLOW if v > 0.35 else (253, 236, 160, 255)
                else:
                    color = ctx.ORANGE if v > 0.4 else ctx.YELLOW
                px[x, y] = color
            else:
                t = (dist - core / 2) / corona
                if t >= 1:
                    continue
                # Korona: gestuftes, gedithertes Ausblenden
                strength = (1 - t) ** 1.5
                if strength > dither(x, y) * 1.1:
                    alpha = 150 if t < 0.35 else (95 if t < 0.7 else 55)
                    px[x, y] = (253, 190, 83, alpha)
    ctx.save(img, "space/sun.png", "eigen")


# --------------------------------------------------------------------------
# Stationen und Sternentor
# --------------------------------------------------------------------------

def station(ctx, accent, panel) -> Image.Image:
    s = 48
    img = ctx.new(s, s)
    dr = ImageDraw.Draw(img)
    c = s // 2
    # Ausleger
    dr.rectangle((c - 2, 3, c + 1, s - 4), fill=ctx.STONE_DARK)
    dr.rectangle((3, c - 2, s - 4, c + 1), fill=ctx.STONE_DARK)
    # Solarflügel
    for x0 in (1, s - 12):
        dr.rectangle((x0, c - 9, x0 + 10, c - 4), fill=panel)
        dr.rectangle((x0, c + 3, x0 + 10, c + 8), fill=panel)
        for gx in range(x0 + 2, x0 + 10, 3):
            dr.line((gx, c - 9, gx, c - 4), fill=ctx.BLUE_DEEP)
            dr.line((gx, c + 3, gx, c + 8), fill=ctx.BLUE_DEEP)
    # Ring
    dr.ellipse((c - 15, c - 15, c + 14, c + 14), outline=ctx.STONE_LIGHT, width=3)
    dr.ellipse((c - 13, c - 13, c + 12, c + 12), outline=ctx.STONE, width=1)
    # Kern
    dr.ellipse((c - 8, c - 8, c + 7, c + 7), fill=ctx.STONE_LIGHT)
    dr.ellipse((c - 5, c - 5, c + 4, c + 4), fill=accent)
    dr.rectangle((c - 2, c - 2, c + 1, c + 1), fill=ctx.WHITE)
    # Andockarme oben/unten
    dr.rectangle((c - 4, 1, c + 3, 5), fill=ctx.STONE)
    dr.rectangle((c - 4, s - 6, c + 3, s - 2), fill=ctx.STONE)
    dr.point((c - 3, 2), fill=accent)
    dr.point((c + 2, s - 3), fill=accent)
    return ctx.outline(img)


def build_stations(ctx) -> None:
    ctx.save(station(ctx, ctx.TEAL, ctx.BLUE), "space/station_trade.png", "eigen")
    ctx.save(station(ctx, ctx.ORANGE, ctx.STONE_DARK), "space/station_outpost.png", "eigen")


def build_gate(ctx) -> None:
    s = 70
    c = s / 2
    ring = ctx.new(s, s)
    core = ctx.new(s, s)
    rp, cp = ring.load(), core.load()
    for y in range(s):
        for x in range(s):
            dx, dy = x + 0.5 - c, y + 0.5 - c
            dist = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)
            if 26 <= dist <= 34:
                seg = int((ang + math.pi) / (2 * math.pi) * 12)
                gap = abs(((ang + math.pi) / (2 * math.pi) * 12) - seg - 0.5) > 0.42
                if gap:
                    continue
                color = ctx.STONE_LIGHT if dist < 29 else (ctx.STONE if dist < 32 else ctx.STONE_DARK)
                rp[x, y] = color
            elif dist < 26:
                swirl = math.sin(ang * 3 + dist * 0.35)
                t = dist / 26
                if swirl > 0.2 and t > 0.15:
                    color = ctx.PURPLE
                elif swirl > -0.4:
                    color = ctx.BLUE
                else:
                    color = ctx.BLUE_DEEP
                if t < 0.25:
                    color = ctx.BLUE_LIGHT
                if (1 - t) * 0.6 + 0.4 > dither(x, y):
                    cp[x, y] = color[:3] + (200,)
    # Leuchtpunkte an den Segmenten (rot = gesperrt; Laufzeit tönt sie)
    for k in range(12):
        ang = (k + 0.5) / 12 * 2 * math.pi - math.pi
        lx, ly = int(c + math.cos(ang) * 30), int(c + math.sin(ang) * 30)
        rp[lx, ly] = ctx.RED
    ctx.save(ctx.outline(ring), "space/gate_ring.png", "eigen")
    ctx.save(core, "space/gate_core.png", "eigen")


# --------------------------------------------------------------------------
# Asteroiden
# --------------------------------------------------------------------------

ASTEROID_SIZES = (16, 24, 32)


def asteroid(ctx, size: int, kind: str, variant: int) -> Image.Image:
    rnd = random.Random(size * 100 + variant * 7 + {"rock": 0, "ore": 1, "crystal": 2}[kind])
    img = ctx.new(size, size)
    px = img.load()
    c = size / 2
    # unregelmäßiger Umriss: Radius je Winkel
    bumps = [0.62 + rnd.random() * 0.38 for _ in range(9)]
    noise = ValueNoise(size + variant * 13, 3)
    light = (-0.6, -0.6)
    for y in range(size):
        for x in range(size):
            dx, dy = (x + 0.5 - c) / c, (y + 0.5 - c) / c
            ang = (math.atan2(dy, dx) + math.pi) / (2 * math.pi) * 9
            i0 = int(ang) % 9
            t = ang - int(ang)
            limit = bumps[i0] * (1 - t) + bumps[(i0 + 1) % 9] * t
            dist = math.hypot(dx, dy)
            if dist > limit * 0.96:
                continue
            lit = -(dx * light[0] + dy * light[1])
            v = noise(x, y)
            base = ctx.STONE if v > 0.5 else ctx.STONE_DARK
            if lit < -0.25:
                base = ctx.STONE_DEEP if v > 0.4 else ctx.NAVY
            elif lit > 0.3 and v > 0.45:
                base = ctx.STONE_LIGHT
            if 0.25 < v < 0.3:
                base = shade(base, 0.75)  # Krater
            px[x, y] = base
    # Einschlüsse
    specks = {"rock": 0, "ore": max(2, size // 6), "crystal": max(2, size // 7)}[kind]
    tries = 0
    while specks > 0 and tries < 200:
        tries += 1
        x, y = rnd.randrange(size), rnd.randrange(size)
        if px[x, y][3] == 0:
            continue
        if kind == "ore":
            px[x, y] = ctx.ORANGE
            if x + 1 < size and px[x + 1, y][3]:
                px[x + 1, y] = ctx.YELLOW
        else:
            px[x, y] = ctx.TEAL
            if y + 1 < size and px[x, y + 1][3]:
                px[x, y + 1] = ctx.BLUE_LIGHT
            if y - 1 >= 0 and px[x, y - 1][3]:
                px[x, y - 1] = ctx.PURPLE
        specks -= 1
    return ctx.outline(img, ctx.NAVY)


def build_asteroids(ctx) -> None:
    kinds = ("rock", "ore", "crystal")
    for size in ASTEROID_SIZES:
        sheet = ctx.new(size * 4, size * len(kinds))
        for row, kind in enumerate(kinds):
            for variant in range(4):
                sheet.alpha_composite(asteroid(ctx, size, kind, variant), (variant * size, row * size))
        ctx.save(sheet, f"space/asteroids_{size}.png", "eigen (Zeilen: Gestein, Erz, Kristall; Spalten: Varianten)")


# --------------------------------------------------------------------------
# Nebel
# --------------------------------------------------------------------------

def build_nebulae(ctx) -> None:
    colors = [
        (ctx.PURPLE, ctx.BLUE_DEEP),
        (ctx.BLUE_DEEP, ctx.TEAL_DARK),
        (ctx.RED_DARK, ctx.PURPLE),
    ]
    for i, (a, b) in enumerate(colors):
        s = 128
        img = ctx.new(s, s)
        px = img.load()
        n1 = ValueNoise(200 + i, 22)
        n2 = ValueNoise(300 + i, 9)
        for y in range(s):
            for x in range(s):
                dx, dy = (x - s / 2) / (s / 2), (y - s / 2) / (s / 2)
                falloff = max(0.0, 1 - math.hypot(dx, dy))
                v = fbm(n1, n2, x, y) * falloff * 1.6
                if v > 0.25 + dither(x, y) * 0.5:
                    color = mix(a, b, n2(x * 2, y * 2))
                    alpha = 70 if v < 0.55 else 110
                    px[x, y] = color[:3] + (alpha,)
        ctx.save(img, f"space/nebula_{i}.png", "eigen")


# --------------------------------------------------------------------------
# Ring einer Reiseroute (32 Drehrichtungen, quer zur Flugrichtung)
# --------------------------------------------------------------------------

RING_SIZE = 32


def lane_ring_base(ctx) -> Image.Image:
    img = ctx.new(RING_SIZE, RING_SIZE)
    dr = ImageDraw.Draw(img)
    # Ring von oben gesehen: flache Ellipse quer zur Route
    # Energiefeld im Ring (halbtransparent, damit die Kontur außen bleibt)
    dr.ellipse((2, 11, 29, 20), fill=ctx.TEAL_DARK[:3] + (110,))
    dr.ellipse((2, 11, 29, 20), outline=ctx.STONE, width=2)
    # Energieband in der Mitte
    for x in range(6, 26):
        dr.point((x, 15), fill=ctx.TEAL if x % 2 else ctx.BLUE_LIGHT)
        dr.point((x, 16), fill=ctx.BLUE_LIGHT if x % 2 else ctx.TEAL)
    # Pylonen links und rechts
    for x0 in (1, 25):
        dr.rectangle((x0, 12, x0 + 5, 19), fill=ctx.STONE_LIGHT)
        dr.line((x0, 19, x0 + 5, 19), fill=ctx.STONE_DARK)
        dr.rectangle((x0 + 2, 13, x0 + 3, 14), fill=ctx.YELLOW)
    return img


def build_lane_ring(ctx) -> None:
    base = lane_ring_base(ctx)
    strip = ctx.new(RING_SIZE * SHIP_FRAMES, RING_SIZE)
    for i in range(SHIP_FRAMES):
        frame = ctx.outline(rot_sprite(base, i * 360 / SHIP_FRAMES))
        strip.alpha_composite(frame, (i * RING_SIZE, 0))
    ctx.save(strip, "space/lane_ring.png", "eigen (32 Drehrichtungen)")


# --------------------------------------------------------------------------
# Fundorte: Wrack und Anomalie
# --------------------------------------------------------------------------

def build_sites(ctx) -> None:
    w = ctx.new(32, 32)
    dr = ImageDraw.Draw(w)
    # Rumpfhälfte, schräg
    dr.polygon([(6, 10), (16, 5), (20, 9), (12, 20), (7, 17)], fill=ctx.STONE)
    dr.line((8, 12, 15, 8), fill=ctx.STONE_LIGHT)
    dr.polygon([(9, 15), (12, 13), (13, 16)], fill=ctx.NAVY)
    # abgerissener Flügel
    dr.polygon([(19, 17), (28, 21), (26, 24), (18, 21)], fill=ctx.RED_DARK)
    dr.line((20, 18, 27, 21), fill=ctx.RED)
    # Trümmer
    for (x, y) in ((24, 8), (27, 11), (4, 24), (14, 26), (22, 27)):
        dr.rectangle((x, y, x + 1, y + 1), fill=ctx.STONE_DARK)
    dr.point((15, 12), fill=ctx.ORANGE)
    ctx.save(ctx.outline(w), "space/wreck.png", "eigen")

    a = ctx.new(40, 40)
    px = a.load()
    for y in range(40):
        for x in range(40):
            dx, dy = x + 0.5 - 20, y + 0.5 - 20
            dist = math.hypot(dx, dy)
            if dist > 19:
                continue
            ang = math.atan2(dy, dx)
            swirl = math.sin(ang * 2 + dist * 0.5)
            t = dist / 19
            if swirl > 0.35 and (1 - t) > dither(x, y) * 0.9:
                color = ctx.PURPLE if t > 0.4 else ctx.BLUE_LIGHT
                px[x, y] = color[:3] + (210,)
            elif swirl < -0.6 and (1 - t) * 0.6 > dither(x, y):
                px[x, y] = ctx.TEAL[:3] + (160,)
    ctx.save(a, "space/anomaly.png", "eigen")


# --------------------------------------------------------------------------
# Kampf: Übungsziele, Raketen, Explosionen (Etappe 4)
# --------------------------------------------------------------------------

def shmup_tile(ctx, index: int) -> Image.Image:
    sheet = Image.open(ctx.VENDOR / "kenney_pixel_shmup" / "tilemap_packed.png").convert("RGBA")
    col, row = index % 12, index // 12
    return sheet.crop((col * 16, row * 16, col * 16 + 16, row * 16 + 16))


def build_combat(ctx) -> None:
    # Zielscheibe: Ringe in Orange/Weiß mit Ständer-Lichtern
    buoy = ctx.new(16, 16)
    dr = ImageDraw.Draw(buoy)
    dr.ellipse((1, 1, 14, 14), fill=ctx.ORANGE)
    dr.ellipse((3, 3, 12, 12), fill=ctx.WHITE)
    dr.ellipse((5, 5, 10, 10), fill=ctx.RED)
    dr.rectangle((7, 7, 8, 8), fill=ctx.WHITE)
    ctx.save(ctx.outline(buoy), "space/target_buoy.png", "eigen")

    # Übungsdrohne: kleine Scheibe mit roter Optik und zwei Stummelflügeln
    drone = ctx.new(16, 16)
    dr = ImageDraw.Draw(drone)
    dr.rectangle((1, 6, 14, 9), fill=ctx.STONE_DARK)
    dr.ellipse((4, 3, 11, 12), fill=ctx.STONE_LIGHT)
    dr.ellipse((6, 5, 9, 9), fill=ctx.NAVY)
    dr.point((7, 6), fill=ctx.RED)
    dr.point((8, 7), fill=ctx.RED)
    dr.point((1, 7), fill=ctx.YELLOW)
    dr.point((14, 7), fill=ctx.YELLOW)
    ctx.save(ctx.outline(drone), "space/target_drone.png", "eigen")

    # Eigene Arbeitsdrohne im All: kompakt, Teal-Akzent
    worker = ctx.new(12, 12)
    dr = ImageDraw.Draw(worker)
    dr.rectangle((1, 4, 10, 7), fill=ctx.STONE)
    dr.ellipse((3, 2, 8, 9), fill=ctx.STONE_LIGHT)
    dr.rectangle((5, 4, 6, 6), fill=ctx.TEAL)
    ctx.save(ctx.outline(worker), "space/space_drone.png", "eigen")

    # Rakete: schlanker Körper, rote Spitze, Leitwerk — 32 Drehrichtungen
    missile = ctx.new(12, 12)
    dr = ImageDraw.Draw(missile)
    dr.rectangle((5, 2, 6, 9), fill=ctx.STONE_LIGHT)
    dr.rectangle((5, 1, 6, 2), fill=ctx.RED)
    dr.point((4, 8), fill=ctx.STONE_DARK)
    dr.point((7, 8), fill=ctx.STONE_DARK)
    dr.point((4, 9), fill=ctx.STONE_DARK)
    dr.point((7, 9), fill=ctx.STONE_DARK)
    strip = ctx.new(12 * SHIP_FRAMES, 12)
    for i in range(SHIP_FRAMES):
        strip.alpha_composite(ctx.outline(rot_sprite(missile, i * 360 / SHIP_FRAMES)), (i * 12, 0))
    ctx.save(strip, "space/missile.png", "eigen (32 Drehrichtungen)")

    # Explosion: Funken, drei Feuerbälle, Rauch (Kenney Pixel Shmup)
    frames = [7, 4, 5, 6, 8]
    boom = ctx.new(16 * len(frames), 16)
    for i, idx in enumerate(frames):
        boom.alpha_composite(shmup_tile(ctx, idx), (i * 16, 0))
    ctx.save(boom, "space/explosion.png", "kenney_pixel_shmup#7,4,5,6,8")


# --------------------------------------------------------------------------
# Biome der Landezonen (Etappe 5): Farbtausch der Oberflächen-Kacheln
# --------------------------------------------------------------------------

# Rampen von dunkel nach hell: Boden, Bewuchs, Wasser.
BIOMES = {
    "desert": {
        "ground": [(170, 98, 66), (207, 130, 84), (234, 165, 108), (252, 188, 143)],
        "plants": [(52, 84, 50), (78, 122, 62), (118, 158, 80), (160, 190, 100)],
        "water": [(28, 104, 170), (0, 154, 220), (118, 228, 255), (228, 237, 249)],
        "crystal": True,
    },
    "ice": {
        "ground": [(139, 155, 180), (192, 203, 220), (215, 226, 240), (240, 246, 252)],
        "plants": [(26, 70, 76), (37, 110, 106), (90, 160, 150), (228, 237, 249)],
        "water": [(118, 176, 220), (160, 210, 238), (200, 232, 248), (240, 248, 255)],
        "crystal": True,
    },
    "volcanic": {
        "ground": [(40, 38, 46), (58, 54, 62), (76, 70, 78), (96, 88, 94)],
        "plants": [(36, 28, 32), (62, 44, 44), (90, 62, 54), (120, 84, 66)],
        "water": [(170, 52, 40), (228, 69, 55), (227, 134, 40), (253, 190, 83)],
        "crystal": False,
    },
    "rocky": {
        "ground": [(70, 82, 108), (96, 108, 134), (124, 138, 162), (156, 170, 192)],
        "plants": [(82, 96, 124), (110, 124, 150), (139, 155, 180), (192, 203, 220)],
        "water": [(30, 34, 56), (42, 48, 74), (56, 64, 94), (74, 84, 118)],
        "crystal": True,
    },
}

CRYSTAL_RAMP = [(37, 149, 106), (67, 225, 179), (118, 228, 255), (228, 237, 249)]


def _lum(c) -> float:
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def _recolor(img: Image.Image, select, ramp) -> Image.Image:
    """Ersetzt ausgewählte Pixel je nach Helligkeit durch eine Farbrampe."""
    out = img.copy()
    px = out.load()
    chosen = [(x, y) for y in range(img.height) for x in range(img.width) if px[x, y][3] and select(px[x, y])]
    if not chosen:
        return out
    lums = [_lum(px[x, y]) for x, y in chosen]
    lo, hi = min(lums), max(lums)
    for (x, y), lum in zip(chosen, lums):
        t = 0.5 if hi - lo < 1 else (lum - lo) / (hi - lo)
        r, g, b = ramp[min(len(ramp) - 1, int(t * len(ramp)))]
        px[x, y] = (r, g, b, px[x, y][3])
    return out


def _greenish(c) -> bool:
    return c[1] > c[0] + 8 and c[1] >= c[2]


def _bluish(c) -> bool:
    return c[2] > c[0] + 20 and c[2] > c[1] - 10


def _earthy(c) -> bool:
    # Erde/Sand der Kenney-Palette: rötlich-orange, deutlich gesättigt.
    return c[0] > c[1] + 25 and c[1] > c[2] and c[:3] != (63, 38, 49)


def _dark_neutral(c) -> bool:
    # Kohlebrocken: dunkel und kaum gesättigt, aber nicht die Konturfarbe.
    return _lum(c) < 95 and max(c[:3]) - min(c[:3]) < 40 and c[:3] != (63, 38, 49)


def build_biomes(ctx) -> None:
    for biome, ramps in BIOMES.items():
        for folder in ("tiles", "overlays", "objects"):
            for path in sorted((ctx.OUT / folder).glob("*.png")):
                name = path.stem
                # Blumenwiese gibt es nur daheim: auf fremden Welten werden
                # die Blumen-Varianten zu schlichtem Boden.
                source = {"grass_2": "grass_1", "grass_3": "grass_0"}.get(name, name) if folder == "tiles" else name
                img = Image.open(path.with_name(f"{source}.png")).convert("RGBA")
                if folder == "objects" and (name.startswith("tree") or name == "bush"):
                    img = _recolor(img, _greenish, ramps["plants"])
                elif folder == "objects" and name == "coal" and ramps["crystal"]:
                    img = _recolor(img, _dark_neutral, CRYSTAL_RAMP)
                else:
                    img = _recolor(img, _greenish, ramps["ground"])
                    if biome != "desert" and folder == "tiles" and name in ("dirt", "farmland", "slope"):
                        # Erde in Bodenfarbe, eine Stufe dunkler.
                        img = _recolor(img, _earthy, ramps["ground"][:3])
                    if name.startswith("water") or name.startswith("foam"):
                        img = _recolor(img, _bluish, ramps["water"])
                ctx.save(img, f"biomes/{biome}/{folder}/{path.name}", f"Farbtausch von {folder}/{path.name} ({biome})")
