#!/usr/bin/env python3
"""App-Icon für Void Trader (Kays Wunsch 29.11.2026: „ein Icon … überall
einsetzen“).

Ein 32×32-Pixelbild im Stil des Spiels: die Heimatwelt angeschnitten unten
links, darüber der Pionier im Steigflug mit Triebwerksflamme, Sterne im
Hintergrund. Daraus entstehen ganzzahlig vergrößert (ohne Glättung):

- Android: ic_launcher in allen Dichten plus adaptives Icon (Vordergrund +
  Hintergrundfarbe),
- Web: favicon.png, Icon-192/512 und die maskierbaren Varianten,
- Linux: Fenstersymbol,
- im Spiel: assets/app_icon.png (Startdialog).

Aufruf (aus dem Repo-Wurzelverzeichnis):

    python3 tools/art/app_icon.py
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))

import build_pixel_art as ctx  # noqa: E402
import space_art  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "apps" / "void_trader"
SIZE = 32

# Hintergrund der Flugszene (wie VtColors / Weltraum).
SPACE = (10, 12, 24, 255)
SPACE_LIGHT = (20, 24, 46, 255)
FLAME = (227, 134, 40, 255)
FLAME_HOT = (253, 190, 83, 255)


def icon_art() -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), SPACE)
    dr = ImageDraw.Draw(img)
    # Ferne Sonne oben rechts.
    dr.rectangle((27, 2, 28, 3), fill=ctx.YELLOW)
    for (x, y) in [(26, 2), (26, 3), (29, 2), (29, 3), (27, 1), (28, 1), (27, 4), (28, 4)]:
        dr.point((x, y), fill=FLAME)
    for (x, y, color) in [
        (3, 3, ctx.WHITE), (10, 2, ctx.BLUE_LIGHT), (20, 8, ctx.WHITE), (17, 2, ctx.STONE_LIGHT),
        (2, 11, ctx.BLUE_LIGHT), (29, 13, ctx.WHITE), (27, 24, ctx.BLUE_LIGHT), (22, 29, ctx.WHITE), (6, 7, ctx.STONE_LIGHT),
    ]:
        dr.point((x, y), fill=color)

    # Heimatwelt, zur Sonne hin beleuchtet, unten links angeschnitten.
    light = (0.62, -0.62, 0.48)
    planet = space_art.render_sphere(ctx, "terran", 30, light, seed=48, atmosphere=ctx.BLUE_LIGHT)
    img.alpha_composite(planet, (-12, 17))

    # Triebwerksspur schräg hinter dem Schiff.
    for (x, y, color) in [(13, 19, FLAME_HOT), (12, 20, FLAME), (11, 21, FLAME), (10, 22, ctx.RED_DARK), (9, 23, ctx.RED_DARK)]:
        dr.point((x, y), fill=color)

    # Der Pionier im Steigflug nach oben rechts.
    ship = ctx.outline(space_art.rot_sprite(space_art.pionier_base(ctx), 45))
    img.alpha_composite(ship, (10, 2))
    return img


def scaled(art: Image.Image, size: int, padding: float = 0.0, background=SPACE) -> Image.Image:
    """Ganzzahlig vergrößert; mit [padding] (Anteil je Seite) verkleinert
    und auf [background] zentriert (maskierbare/adaptive Icons)."""
    inner = round(size * (1 - 2 * padding))
    factor = max(1, inner // SIZE)
    big = art.resize((SIZE * factor, SIZE * factor), Image.NEAREST)
    if big.size[0] != inner:
        big = big.resize((inner, inner), Image.NEAREST)
    out = Image.new("RGBA", (size, size), background)
    offset = (size - inner) // 2
    out.alpha_composite(big, (offset, offset))
    return out


def write(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print("  ", path.relative_to(ROOT))


def main() -> None:
    art = icon_art()
    write(art, ROOT / "assets" / "app_icon" / "app_icon_32.png")
    write(scaled(art, 512), ROOT / "assets" / "app_icon" / "app_icon_512.png")

    # Android: klassisches Icon und adaptiver Vordergrund (108 dp, sichtbar
    # sind die inneren 72 dp — das Motiv füllt genau diese).
    res = APP / "android" / "app" / "src" / "main" / "res"
    for density, scale in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
        write(scaled(art, round(48 * scale)), res / f"mipmap-{density}" / "ic_launcher.png")
        write(scaled(art, round(108 * scale), padding=1 / 6), res / f"mipmap-{density}" / "ic_launcher_foreground.png")

    # Web: Favicon, PWA-Icons; maskierbar mit 10 % Rand (sichere Zone).
    web = APP / "web"
    write(scaled(art, 64), web / "favicon.png")
    write(scaled(art, 192), web / "icons" / "Icon-192.png")
    write(scaled(art, 512), web / "icons" / "Icon-512.png")
    write(scaled(art, 192, padding=0.1), web / "icons" / "Icon-maskable-192.png")
    write(scaled(art, 512, padding=0.1), web / "icons" / "Icon-maskable-512.png")

    # Linux-Fenster und Startdialog im Spiel.
    write(scaled(art, 256), APP / "linux" / "runner" / "resources" / "app_icon.png")
    write(scaled(art, 128), APP / "assets" / "app_icon.png")


if __name__ == "__main__":
    main()
