import tempfile
import unittest
from pathlib import Path

from PIL import Image

from tools.trim_textures import PROJECT_ROOT, _check_source, trim_one


class TrimTexturesTest(unittest.TestCase):
    def test_crop_metadata_and_check(self):
        with tempfile.TemporaryDirectory(dir=PROJECT_ROOT) as directory:
            root = Path(directory)
            source = root / "source.png"
            output = root / "out"
            image = Image.new("RGBA", (8, 7), (30, 40, 50, 0))
            image.putpixel((3, 2), (200, 100, 10, 128))
            image.putpixel((4, 4), (10, 20, 30, 255))
            image.save(source)

            record = trim_one(source, output, padding=1)
            self.assertEqual(record["original_size"], [8, 7])
            self.assertEqual(record["alpha_bounds"], [3, 2, 5, 5])
            self.assertEqual(record["crop_bounds"], [2, 1, 6, 6])
            self.assertEqual(record["offset"], [2, 1])
            self.assertEqual(record["crop_size"], [4, 5])
            self.assertEqual(trim_one(source, output, padding=1, check=True), record)

    def test_rejects_mask_and_breathing_texture(self):
        output = PROJECT_ROOT / "assets" / "art" / "trim_poc"
        for relative in (
            "assets/art/character/sitting/interaction_mask.png",
            "assets/art/character/sitting/default.png",
        ):
            with self.subTest(relative=relative), self.assertRaises(ValueError):
                _check_source(PROJECT_ROOT / relative, output)


if __name__ == "__main__":
    unittest.main()
