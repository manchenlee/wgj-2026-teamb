# Texture trimming

Godot 4.6 GL Compatibility. `migrate_trimmed_layers.py` uses a fixed allowlist: 70 tentacle frames, 13 tail layers, 6 opening character images, and 3 UI images. It archives each original in `source_assets/art/`, writes a padded crop at the original PNG path, creates a sibling `AtlasTexture` `.tres`, and records dimensions, offsets, alpha bounds, and SHA-256 in `assets/art/trimmed_manifest.json`. Runtime references use the `.tres` path. The archive is hidden from Godot by `.gdignore` and excluded by all export presets.

## Use

Install Pillow (`python -m pip install Pillow`), then run from the project root:

```text
python tools/migrate_trimmed_layers.py --check
python -m unittest tests.tooling.test_trim_textures -q
```

`--migrate` is for a newly allowlisted, still original PNG after updating the allowlist and expected count. Existing entries are checked against their archive. `--check` reconstructs and compares every crop's alpha and composited pixels, wrapper, metadata, and archived source without writing. For an isolated candidate, use `python tools/trim_textures.py --output <directory> --padding 2 <source.png>` and rerun with `--check`; keep output outside runtime references until validated.

Rendering check: run `Godot --path . res://tests/gameplay/TextureTrimPoc.tscn` with GL Compatibility, then run the headless `trimmed_layers_headless_test.gd`, opening tests, and UI tests. `Godot --path . --script res://tools/texture_memory_probe.gd -- --additional` measures the nine additional textures in GPU memory; the default probe measures the earlier 83 layers. Use a clean HEAD worktree for original texture comparisons. Export with `Godot --headless --path . --export-pack Web <outside-project.pck>` and inspect the export log for `source_assets/`, `assets/art/trim_poc/`, and all `.tres` entries.

## Audit and measured savings

Of the 57 remaining trimmable PNGs, 9 were migrated. The other 48 remain original:

| Reason | Count | Potential RGBA8 saving with 2 px padding |
| --- | ---: | ---: |
| Character bases used by localized breathing shader UVs | 39 | 50,264,000 B |
| Interaction masks | 4 | 5,685,208 B |
| Custom cursor uses `get_image()`, resize, and centered hotspot | 1 | 182,400 B |
| Button image is a source for another AtlasTexture region | 1 | 180,432 B |
| Gameplay button edge-only crops | 2 | 800 B |
| Logo showed nearest-filter render mismatch in PoC | 1 | 494,284 B |

The excluded 48 have a theoretical 56,807,124 B (54.18 MiB) RGBA8 reduction, before import compression and wrapper overhead; this is **not** a measured runtime or export saving.

The 9 additional crops save 15,857,904 B (15.12 MiB) in raw RGBA8 area and 402,096 B in PNG bytes. In GL Compatibility with those textures loaded together, measured texture allocation fell from 53,182,180 to 32,029,264 B (20.17 MiB saved). Across all 92 migrated textures, summing the two separate all-loaded probes gives 551.38 MiB of GPU allocation savings. This is a load-all benchmark, not gameplay peak memory.

The final Web pack is 71,957,728 B versus 72,098,440 B for clean HEAD (140,712 B smaller). The previous 83-texture pack was 71,945,820 B, so this additional round increased pack size by 11,908 B after wrapper and test changes. The pack contains 92 atlas resources and no source archive or PoC art paths. The original baseline pack included PoC assets, so the clean HEAD comparison does not isolate only crop savings.
