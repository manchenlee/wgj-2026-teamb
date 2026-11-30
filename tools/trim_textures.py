"""Trim explicit PNG inputs without changing their originals.

Example:
  python tools/trim_textures.py --output assets/art/trim_poc \
    assets/art/character/sitting/tail_1.png \
    assets/art/tentacles/sitting/part_1_1.png

The manifest records pixel offsets in the original canvas. Run with --check to
validate an existing output without writing files.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image


PROJECT_ROOT = Path(__file__).resolve().parents[1]
SHADER_POSES = {"sitting", "standing", "prone", "lying"}


def _project_path(path: Path) -> str:
    return path.resolve().relative_to(PROJECT_ROOT).as_posix()


def _check_source(source: Path, output: Path) -> str:
    relative = _project_path(source)
    if source.suffix.lower() != ".png":
        raise ValueError(f"PNG required: {relative}")
    if source.resolve() == output.resolve() or output.resolve().is_relative_to(source.resolve()):
        raise ValueError("Output must differ from source")
    parts = Path(relative).parts
    if source.name == "interaction_mask.png":
        raise ValueError(f"Interaction mask excluded: {relative}")
    if len(parts) >= 5 and parts[:3] == ("assets", "art", "character"):
        if parts[3] in SHADER_POSES and not source.name.startswith("tail_"):
            raise ValueError(f"Breathing-shader character texture excluded: {relative}")
    if relative.startswith("assets/art/background/"):
        raise ValueError(f"Background/shader texture excluded: {relative}")
    return relative


def _visible_equal(original: Image.Image, reconstructed: Image.Image) -> bool:
    if original.getchannel("A").tobytes() != reconstructed.getchannel("A").tobytes():
        return False
    for color in ((0, 0, 0, 255), (255, 255, 255, 255)):
        background = Image.new("RGBA", original.size, color)
        if Image.alpha_composite(background, original).tobytes() != Image.alpha_composite(
            background, reconstructed
        ).tobytes():
            return False
    return True


def _validate(original: Image.Image, cropped: Image.Image, offset: tuple[int, int]) -> None:
    reconstructed = Image.new("RGBA", original.size)
    reconstructed.paste(cropped, offset)
    if not _visible_equal(original, reconstructed):
        raise ValueError("Alpha or composited pixels differ from source")


def trim_one(source: Path, output_root: Path, padding: int = 0, check: bool = False) -> dict:
    relative = _check_source(source, output_root)
    target = output_root / relative
    with Image.open(source) as image:
        original = image.convert("RGBA")
        bounds = original.getchannel("A").getbbox()
        if bounds is None:
            raise ValueError(f"Fully transparent image has no crop: {relative}")
        crop_bounds = (
            max(0, bounds[0] - padding),
            max(0, bounds[1] - padding),
            min(original.width, bounds[2] + padding),
            min(original.height, bounds[3] + padding),
        )
        cropped = original.crop(crop_bounds)
        offset = (crop_bounds[0], crop_bounds[1])
        if check:
            with Image.open(target) as existing:
                saved = existing.convert("RGBA")
                if saved.size != cropped.size or saved.tobytes() != cropped.tobytes():
                    raise ValueError(f"Saved crop differs from source: {relative}")
                _validate(original, saved, offset)
        else:
            _validate(original, cropped, offset)
            target.parent.mkdir(parents=True, exist_ok=True)
            cropped.save(target)
        return {
            "source": "res://" + relative,
            "cropped": "res://" + _project_path(target),
            "original_size": list(original.size),
            "offset": list(offset),
            "crop_size": list(cropped.size),
            "alpha_bounds": list(bounds),
            "crop_bounds": list(crop_bounds),
        }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sources", nargs="+", type=Path, help="Explicit source PNG paths")
    parser.add_argument("--output", required=True, type=Path, help="Separate crop directory")
    parser.add_argument("--padding", type=int, default=0, help="Transparent pixel padding for filtering")
    parser.add_argument("--check", action="store_true", help="Validate existing crops and manifest")
    args = parser.parse_args()
    if args.padding < 0:
        parser.error("--padding must be nonnegative")
    output = args.output.resolve()
    _project_path(output)  # Keep generated Godot paths inside this project.
    records = [trim_one(source.resolve(), output, args.padding, args.check) for source in args.sources]
    manifest = {record["source"]: record for record in records}
    manifest_path = output / "manifest.json"
    if args.check:
        if json.loads(manifest_path.read_text(encoding="utf-8")) != manifest:
            raise ValueError("Manifest differs from source-derived metadata")
    else:
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Validated {len(records)} crops: {manifest_path}")


if __name__ == "__main__":
    main()
