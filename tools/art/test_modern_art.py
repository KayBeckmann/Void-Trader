"""Asset delivery contracts: run with python3 -m unittest discover -s tools/art."""

import json
import unittest

import modern_art as art
from PIL import Image


class ArtPackTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.out = art.ROOT / "assets/pixel-art"
        cls.app = art.ROOT / "apps/void_trader/assets/pixel-art"
        cls.manifest = json.loads((cls.out / "manifest.json").read_text())
        cls.layout = json.loads((art.ART / "layout.json").read_text())

    def test_complete_pack_and_flutter_mirror(self):
        expected = set(self.layout)
        for biome in ("desert", "ice", "rocky", "volcanic"):
            expected.update(
                f"biomes/{biome}/{p}"
                for p in self.layout
                if p.split("/")[0] in ("tiles", "overlays", "objects")
            )
        self.assertEqual(len(expected), 314)
        self.assertEqual(set(self.manifest["sprites"]), expected)
        self.assertEqual(
            {p.relative_to(self.out).as_posix() for p in self.out.rglob("*.png")},
            expected,
        )
        self.assertEqual(
            {p.relative_to(self.app).as_posix() for p in self.app.rglob("*.png")},
            expected,
        )
        for path in [*expected, "manifest.json"]:
            with self.subTest(path=path):
                self.assertEqual(
                    (self.out / path).read_bytes(), (self.app / path).read_bytes()
                )

    def test_dimensions_alpha_and_memory_budget(self):
        self.assertEqual(self.manifest["tileSize"], 16)
        self.assertEqual(self.manifest["textureScale"], 4)
        total_bytes = 0
        for path, info in self.manifest["sprites"].items():
            with self.subTest(path=path), Image.open(self.out / path) as img:
                self.assertEqual(img.mode, "RGBA")
                self.assertEqual(list(img.size), info["size"])
                self.assertEqual(list(img.size), [n * 4 for n in info["logicalSize"]])
                self.assertIsNotNone(img.getbbox())
                self.assertLessEqual(max(img.size), 4096)
                total_bytes += img.width * img.height * 4
                if (
                    "/tiles/" in path or path.startswith("tiles/")
                ) and not path.endswith("path_stone.png"):
                    self.assertEqual(img.getchannel("A").getextrema(), (255, 255))
        self.assertLess(total_bytes, 32 * 1024 * 1024)

    def test_rotated_atlases_have_32_unclipped_frames(self):
        for name, logical_size in [
            ("ship_pionier", 24),
            ("freighter", 24),
            ("lane_ring", 32),
            ("missile", 12),
        ]:
            with (
                self.subTest(name=name),
                Image.open(self.out / f"space/{name}.png") as sheet,
            ):
                size = logical_size * 4
                self.assertEqual(sheet.size, (size * 32, size))
                frames = []
                for i in range(32):
                    frame = sheet.crop((i * size, 0, (i + 1) * size, size))
                    alpha = frame.getchannel("A")
                    self.assertIsNotNone(alpha.getbbox())
                    for edge in [
                        (0, 0, size, 1),
                        (0, size - 1, size, size),
                        (0, 0, 1, size),
                        (size - 1, 0, size, size),
                    ]:
                        self.assertEqual(
                            alpha.crop(edge).getextrema(), (0, 0), (name, i, edge)
                        )
                    frames.append(frame.tobytes())
                self.assertGreaterEqual(len(set(frames)), 16)

    def test_rebuild_is_deterministic_for_each_renderer(self):
        for path in (
            "tiles/grass_2.png",
            "buildings/house_red.png",
            "space/planet_home-planet.png",
            "space/asteroids_16.png",
            "space/nebula_1.png",
            "space/ship_pionier.png",
            "space/explosion.png",
        ):
            with self.subTest(path=path), Image.open(self.out / path) as saved:
                regenerated = art.render_asset(path, self.layout[path])
                self.assertEqual(saved.tobytes(), regenerated.tobytes())


if __name__ == "__main__":
    unittest.main()
