"""Archive eligible source PNGs and generate cropped runtime PNGs plus AtlasTextures.

Run once with --migrate, then use --check to verify every archived original,
runtime crop, wrapper, and manifest without writing files.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from pathlib import Path

from PIL import Image

from trim_textures import PROJECT_ROOT, _validate


ART_ROOT = PROJECT_ROOT / "assets" / "art"
SOURCE_ROOT = PROJECT_ROOT / "source_assets" / "art"
MANIFEST_PATH = ART_ROOT / "trimmed_manifest.json"
PADDING = 2
ADDITIONAL_SAFE_PATHS = (
    "character/normal_violin.png",
    "character/opening/look_away.png",
    "character/opening/neutral.png",
    "character/opening/neutral_talking.png",
    "character/opening/surprised_highlight.png",
    "character/opening/surprised_no_highlight.png",
    "ui/gameplay/img_dialogue.png",
    "ui/screens/btn.png",
    "ui/screens/btn_skip.png",
)


def eligible_paths() -> list[Path]:
    tentacles = ART_ROOT.glob("tentacles/**/*.png")
    tails = ART_ROOT.glob("character/*/tail_*.png")
    additional = (ART_ROOT / path for path in ADDITIONAL_SAFE_PATHS)
    return sorted({*tentacles, *tails, *additional})


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def wrapper_text(crop_path: Path, offset: tuple[int, int], crop_size: tuple[int, int], original_size: tuple[int, int]) -> str:
    relative = crop_path.relative_to(PROJECT_ROOT).as_posix()
    x, y = offset
    cw, ch = crop_size
    ow, oh = original_size
    return (
        '[gd_resource type="AtlasTexture" load_steps=2 format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://{relative}" id="1_crop"]\n\n'
        '[resource]\n'
        'atlas = ExtResource("1_crop")\n'
        f'region = Rect2(0, 0, {cw}, {ch})\n'
        f'margin = Rect2({x}, {y}, {ow - cw}, {oh - ch})\n'
    )


def process_one(runtime_path: Path, check: bool) -> dict:
    relative = runtime_path.relative_to(ART_ROOT)
    source_path = SOURCE_ROOT / relative
    wrapper_path = runtime_path.with_suffix(".tres")
    if not check:
        source_path.parent.mkdir(parents=True, exist_ok=True)
        if source_path.exists():
            if sha256(source_path) == sha256(runtime_path):
                pass
            else:
                raise ValueError(f"Source archive already differs: {source_path}")
        else:
            shutil.copy2(runtime_path, source_path)
            if sha256(source_path) != sha256(runtime_path):
                raise ValueError(f"Source archive copy failed: {source_path}")
    if not source_path.is_file():
        raise ValueError(f"Missing archived original: {source_path}")

    with Image.open(source_path) as image:
        original = image.convert("RGBA")
        alpha_bounds = original.getchannel("A").getbbox()
        if alpha_bounds is None:
            raise ValueError(f"Fully transparent: {source_path}")
        left, top, right, bottom = alpha_bounds
        crop_bounds = (
            max(0, left - PADDING),
            max(0, top - PADDING),
            min(original.width, right + PADDING),
            min(original.height, bottom + PADDING),
        )
        cropped = original.crop(crop_bounds)
        offset = crop_bounds[:2]
        _validate(original, cropped, offset)
        if check:
            with Image.open(runtime_path) as current:
                if current.convert("RGBA").tobytes() != cropped.tobytes() or current.size != cropped.size:
                    raise ValueError(f"Runtime crop differs: {runtime_path}")
        else:
            cropped.save(runtime_path)

        expected_wrapper = wrapper_text(runtime_path, offset, cropped.size, original.size)
        if check:
            if wrapper_path.read_text(encoding="utf-8") != expected_wrapper:
                raise ValueError(f"AtlasTexture differs: {wrapper_path}")
        else:
            wrapper_path.write_text(expected_wrapper, encoding="utf-8")
        return {
            "source": "res://" + source_path.relative_to(PROJECT_ROOT).as_posix(),
            "cropped": "res://" + runtime_path.relative_to(PROJECT_ROOT).as_posix(),
            "atlas": "res://" + wrapper_path.relative_to(PROJECT_ROOT).as_posix(),
            "original_size": list(original.size),
            "offset": list(offset),
            "crop_size": list(cropped.size),
            "alpha_bounds": list(alpha_bounds),
            "crop_bounds": list(crop_bounds),
            "source_sha256": sha256(source_path),
        }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--migrate", action="store_true")
    mode.add_argument("--check", action="store_true")
    args = parser.parse_args()
    paths = eligible_paths()
    if len(paths) != 92:
        raise ValueError(f"Expected 92 eligible textures, found {len(paths)}")
    if args.migrate:
        SOURCE_ROOT.parent.mkdir(parents=True, exist_ok=True)
        (SOURCE_ROOT.parent / ".gdignore").write_text("", encoding="utf-8")
    records = [process_one(path, args.check or path.with_suffix(".tres").is_file()) for path in paths]
    manifest = {record["cropped"]: record for record in records}
    if args.check:
        if json.loads(MANIFEST_PATH.read_text(encoding="utf-8")) != manifest:
            raise ValueError("Manifest differs from archived sources")
    else:
        MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Validated {len(records)} migrated layers")


if __name__ == "__main__":
    main()
