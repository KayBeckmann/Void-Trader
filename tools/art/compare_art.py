"""Build the review board after build_pixel_art.py --legacy-preview."""

from modern_art import ART, ROOT
from PIL import Image, ImageDraw, ImageFont

PAIRS = [
    ("Pionier", "space/ship_pionier.png"),
    ("Frachter", "space/freighter.png"),
    ("Handelsstation", "space/station_trade.png"),
    ("Heimatplanet", "space/planet_home-planet.png"),
    ("Wohnhaus", "buildings/house_red.png"),
    ("Fusionsreaktor", "buildings/fusion_reactor.png"),
    ("Wald", "objects/tree_1.png"),
    ("Asteroiden", "space/asteroids_24.png"),
]


def build():
    canvas = Image.new("RGB", (1400, 850), "#152330")
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default(size=20)
    small = ImageFont.load_default(size=15)
    title = ImageFont.load_default(size=32)
    draw.text((35, 24), "VOID TRADER / GRAFIK-UPDATE", fill="#e4edf9", font=title)
    draw.text(
        (36, 68),
        "Vertraute Formen. Neue Modelle, Materialien und Beleuchtung.",
        fill="#a8bdca",
        font=small,
    )
    for i, (label, path) in enumerate(PAIRS):
        x, y = 25 + (i % 4) * 345, 118 + (i // 4) * 355
        draw.rounded_rectangle((x, y, x + 330, y + 330), radius=10, fill="#1d2e3c")
        draw.text((x + 15, y + 14), label, fill="#e4edf9", font=font)
        for j, old in enumerate((True, False)):
            source = ART / "out/legacy" if old else ROOT / "assets/pixel-art"
            with Image.open(source / path) as opened:
                img = opened.convert("RGBA")
            if "asteroids_" in path:
                img = img.crop((0, 0, img.width // 4, img.height // 3))
            elif img.width > img.height * 3:
                img = img.crop((0, 0, img.height, img.height))
            img = img.resize(
                (140, 140),
                Image.Resampling.NEAREST if old else Image.Resampling.LANCZOS,
            )
            canvas.paste(img, (x + 15 + j * 160, y + 85), img)
            draw.text(
                (x + 15 + j * 160, y + 247),
                "BISHER" if old else "NEU",
                fill="#809bad" if old else "#89d8c7",
                font=small,
            )
    draw.text(
        (36, 817),
        "314 Sprites / 4x Detailaufloesung / unveraenderte Spielgroessen",
        fill="#a8bdca",
        font=small,
    )
    target = ROOT / "docs/art/modern-art-comparison.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(target)
    print(target)


if __name__ == "__main__":
    build()
