"""Validate the reviewed inventory and generate production English resources.

Run from the repository root: python tools/generate_localization.py
Use --check to validate committed outputs without writing files.
"""

from __future__ import annotations

import argparse
import collections
import csv
import io
import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
AUDIT = ROOT / "localization_audit"
CATALOG = ROOT / "assets" / "translations" / "ui.csv"
EXPECTED_COUNTS = {
    "01_opening": 61,
    "02_tutorial_ui": 62,
    "03_gameplay_dialogue": 188,
    "04_endings": 74,
}
JSON_OUTPUTS = {
    "assets/dialogue/opening.json": "assets/dialogue/opening_en.json",
    "assets/dialogue/tutorial.json": "assets/dialogue/tutorial_en.json",
    "assets/dialogue/feedback.json": "assets/dialogue/feedback_en.json",
    "assets/dialogue/endings.json": "assets/dialogue/endings_en.json",
}
WARNING_BODY_ALIAS = {
    "ui.WarningScreen.BodyLabel.text":
        "ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/BodyLabel.text",
}
CONFIG_IDS = {"code.SAFE_WORD_DEFAULT"}
UNCHANGED_CREDITS = {
    "ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor1/Name.text",
    "ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor2/Name.text",
    "ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor3/Name.text",
    "ui.CreditsScreen.Scroll/Content/AssetColumns/Inner/Rows/Sound/Description.text",
}
PLACEHOLDER = re.compile(r"\{[A-Za-z_][A-Za-z_0-9]*\}")
BBCODE = re.compile(r"\[/?[A-Za-z]+(?:=[^\]]+)?\]")
QUOTED = r'"(?:\\.|[^"\\])*"'


class ValidationError(Exception):
    pass


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValidationError(message)


def read_csv(path: Path) -> list[dict[str, str]]:
    with path.open("r", encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        require(reader.fieldnames is not None, f"No CSV header: {path}")
        rows = list(reader)
    require(all(None not in row for row in rows), f"Malformed CSV row: {path}")
    return rows


def inventory() -> list[dict[str, str]]:
    rows: list[dict[str, str]] = []
    for stem, count in EXPECTED_COUNTS.items():
        source = read_csv(AUDIT / f"{stem}.csv")
        english = read_csv(AUDIT / f"{stem}_en.csv")
        require(len(source) == count and len(english) == count,
                f"{stem}: expected {count} rows; got {len(source)} source, {len(english)} English")
        require(set(english[0]) == set(source[0]) | {"en"}, f"{stem}: unexpected columns")
        for index, (original, translated) in enumerate(zip(source, english), 2):
            stable_id = translated["stable_id"]
            require(stable_id, f"{stem}:{index}: missing stable ID")
            for field, value in original.items():
                require(translated[field] == value,
                        f"{stem}:{index} {stable_id}: changed source field {field}")
            require(translated["en"].strip(), f"{stem}:{index} {stable_id}: empty English")
            require(collections.Counter(PLACEHOLDER.findall(original["chinese_source_text"]))
                    == collections.Counter(PLACEHOLDER.findall(translated["en"])),
                    f"{stable_id}: placeholder differs")
            require(BBCODE.findall(original["chinese_source_text"])
                    == BBCODE.findall(translated["en"]),
                    f"{stable_id}: BBCode tag sequence differs")
            if stable_id in UNCHANGED_CREDITS:
                require(translated["en"] == original["chinese_source_text"],
                        f"{stable_id}: intentional credit handle changed")
            rows.append(translated)
    ids = [row["stable_id"] for row in rows]
    require(len(ids) == 385 and len(set(ids)) == 385, "Inventory IDs missing or duplicated")
    require(set(UNCHANGED_CREDITS) <= set(ids), "Intentional credit handle missing")
    return rows


def json_slot(data: dict, source_file: str, field: str):
    """Return (parent, key) for an exact, recognized inventory path."""
    if source_file.endswith("opening.json"):
        match = re.fullmatch(
            r"steps\[id=([^\]]+)\]\.(text|choices\[id=([^\]]+)\]\.text|choices_after_safe_word\[id=([^\]]+)\]\.text)",
            field,
        )
        require(match is not None, f"Invalid opening mapping: {field}")
        step = next(item for item in data["steps"] if item["id"] == match[1])
        if match[2] == "text":
            return step, "text"
        list_name = "choices" if match[3] else "choices_after_safe_word"
        return next(item for item in step[list_name] if item["id"] == (match[3] or match[4])), "text"
    if source_file.endswith("tutorial.json"):
        match = re.fullmatch(r"steps\[(\d+)\]\.(heading|body|button)", field)
        require(match is not None, f"Invalid tutorial mapping: {field}")
        return data["steps"][int(match[1])], match[2]
    if source_file.endswith("feedback.json"):
        match = re.fullmatch(
            r"entries\[id=([^\]]+)\]\.(feedback\[(\d+)\]|choice\[id=([^\]]+)\]\.text|response\.([^.]+)\[(\d+)\])",
            field,
        )
        require(match is not None, f"Invalid feedback mapping: {field}")
        entry = next(item for item in data["entries"] if item["id"] == match[1])
        if match[3] is not None:
            return entry["feedback"], int(match[3])
        if match[4] is not None:
            return next(item for item in entry["choice"] if item["id"] == match[4]), "text"
        return entry["response"][match[5]], int(match[6])
    if source_file.endswith("endings.json"):
        match = re.fullmatch(r"entries\.([^.]+)\.(title|transition_line|steps\[(\d+)\]\.text)", field)
        require(match is not None, f"Invalid ending mapping: {field}")
        entry = data["entries"][match[1]]
        return (entry["steps"][int(match[3])], "text") if match[3] else (entry, match[2])
    raise ValidationError(f"Unrecognized JSON source: {source_file}")


def godot_string(literal: str) -> str:
    return json.loads(literal.replace("\n", "\\n"))


def validate_scene(row: dict[str, str]) -> None:
    field = WARNING_BODY_ALIAS.get(row["stable_id"], row["text_field"])
    node_path, property_name = field.rsplit(".", 1)
    require(property_name in {"text", "button_text", "tooltip_text", "placeholder_text"},
            f"{row['stable_id']}: unsupported scene property")
    contents = (ROOT / row["source_file"]).read_text(encoding="utf-8")
    nodes = []
    for block in re.split(r"(?=^\[node )", contents, flags=re.MULTILINE):
        header = re.match(r'\[node name="([^"]+)"[^\n]*? parent="([^"]+)"', block)
        if not header:
            continue
        path = (header[2] + "/" if header[2] != "." else "") + header[1]
        if path == node_path:
            nodes.append(block)
    require(len(nodes) == 1, f"{row['stable_id']}: scene node mapping missing or ambiguous: {node_path}")
    value = re.search(r"^" + re.escape(property_name) + r" = (" + QUOTED + r")$",
                      nodes[0], flags=re.MULTILINE)
    require(value is not None, f"{row['stable_id']}: scene property not found: {property_name}")
    require(godot_string(value[1]) == row["chinese_source_text"],
            f"{row['stable_id']}: stale scene source text")


# Exact owning expression and quoted-string position for each non-scene source.
# These are deliberately explicit: an unrelated matching literal must not validate a row.
CODE_SLOTS = {
    "code.SAFE_WORD_DEFAULT": ("const SAFE_WORD_DEFAULT:", 0),
    "code.empty_input_warning": ("_show_limit_warning(", 0),
    "code.max_length_warning": ("_show_limit_warning(", 1),
    "code.talk_current_tooltip": ("talk_button.tooltip_text =", 0),
    "code.talk_switch_tooltip": ("talk_button.tooltip_text =", 1),
    "code.music_switch_tooltip": ("music_button.tooltip_text =", 0),
    "code.music_current_tooltip": ("music_button.tooltip_text =", 1),
    "code.companion_speaker": ("current_speech_bubble.set_speaker_text(", 0),
    "code.player_speaker": ("current_speech_bubble.set_speaker_text(", 1),
    "code.opening_hide_ui_hint": ("_ui_hint_label.text =", 1),
    "code.opening_show_ui_hint": ("_ui_hint_label.text =", 0),
    "code.ending_hide_ui_hint": ("_ui_hint_label.text =", 1),
    "code.ending_show_ui_hint": ("_ui_hint_label.text =", 0),
    "project.display_name": ('config/name=', 0),
}


def validate_code(row: dict[str, str]) -> None:
    stable_id = row["stable_id"]
    require(stable_id in CODE_SLOTS, f"{stable_id}: no explicit code mapping")
    marker, index = CODE_SLOTS[stable_id]
    contents = (ROOT / row["source_file"]).read_text(encoding="utf-8")
    lines = [line for line in contents.splitlines() if marker in line]
    if stable_id not in {"code.SAFE_WORD_DEFAULT", "project.display_name"}:
        require(any("LocaleService.ui(" in line and f'"{stable_id}"' in line for line in lines),
                f"{stable_id}: localized lookup missing from owning expression")
        return
    if marker == "_show_limit_warning(":
        lines = [line for line in lines if re.search(r"_show_limit_warning\(" + QUOTED, line)]
        require(len(lines) == 2, f"{stable_id}: safe word warning calls changed")
        values = [godot_string(re.search(QUOTED, line).group()) for line in lines]
    elif marker == "current_speech_bubble.set_speaker_text(":
        lines = [line for line in lines if re.search(r"set_speaker_text\(" + QUOTED, line)]
        require(len(lines) == 3, f"{stable_id}: speaker assignments changed")
        values = [godot_string(re.search(QUOTED, line).group()) for line in lines]
    else:
        require(len(lines) == 1, f"{stable_id}: code expression missing or ambiguous")
        values = [godot_string(value) for value in re.findall(QUOTED, lines[0])]
    require(index < len(values) and values[index] == row["chinese_source_text"],
            f"{stable_id}: stale code source text")


def masked_json(data, allowed_paths: set[tuple]):
    """Compare full structures while ignoring only approved translated leaves."""
    def walk(value, path=()):
        if path in allowed_paths:
            return "<LOCALIZED>"
        if isinstance(value, dict):
            return {key: walk(item, path + (key,)) for key, item in value.items()}
        if isinstance(value, list):
            return [walk(item, path + (index,)) for index, item in enumerate(value)]
        return value
    return walk(data)


def locate_path(data, parent, key) -> tuple:
    def search(value, path=()):
        if value is parent:
            return path + (key,)
        if isinstance(value, dict):
            for child_key, child in value.items():
                found = search(child, path + (child_key,))
                if found is not None:
                    return found
        if isinstance(value, list):
            for index, child in enumerate(value):
                found = search(child, path + (index,))
                if found is not None:
                    return found
        return None
    result = search(data)
    require(result is not None, "Could not locate JSON field")
    return result


def render_json(rows: list[dict[str, str]]) -> dict[Path, bytes]:
    outputs = {}
    for source_file, output_file in JSON_OUTPUTS.items():
        original = json.loads((ROOT / source_file).read_text(encoding="utf-8"))
        translated = json.loads((ROOT / source_file).read_text(encoding="utf-8"))
        allowed = set()
        relevant = [row for row in rows if row["source_file"] == source_file]
        for row in relevant:
            try:
                source_parent, source_key = json_slot(original, source_file, row["text_field"])
                target_parent, target_key = json_slot(translated, source_file, row["text_field"])
                require(source_parent[source_key] == row["chinese_source_text"],
                        f"{row['stable_id']}: stale JSON source text")
                path = locate_path(original, source_parent, source_key)
                require(path not in allowed, f"{row['stable_id']}: duplicate JSON target")
                allowed.add(path)
                target_parent[target_key] = row["en"]
            except (KeyError, IndexError, StopIteration, TypeError) as error:
                raise ValidationError(f"{row['stable_id']}: invalid JSON mapping: {error}") from error
        require(masked_json(original, allowed) == masked_json(translated, allowed),
                f"{source_file}: non-localizable JSON changed")
        require(len(allowed) == len(relevant), f"{source_file}: incomplete mapping")
        outputs[ROOT / output_file] = (json.dumps(translated, ensure_ascii=False, indent=2)
                                       + "\n").encode("utf-8")
        print(f"{output_file}: {len(allowed)} text fields")
    return outputs


def render_catalog(rows: list[dict[str, str]]) -> dict[Path, bytes]:
    other = [row for row in rows if not row["source_file"].endswith(".json")]
    require(len(other) == 50, f"Expected 50 non-JSON entries; found {len(other)}")
    for row in other:
        path = ROOT / row["source_file"]
        require(path.is_file(), f"{row['stable_id']}: missing source file")
        if path.suffix == ".tscn":
            validate_scene(row)
        elif path.suffix == ".gd" or path.name == "project.godot":
            validate_code(row)
        else:
            raise ValidationError(f"{row['stable_id']}: unsupported source file")
    translated = [row for row in other if row["stable_id"] not in CONFIG_IDS]
    require(len(translated) == 49 and len({row["stable_id"] for row in translated}) == 49,
            "UI catalog keys missing or duplicated")
    buffer = io.StringIO(newline="")
    writer = csv.writer(buffer, lineterminator="\n")
    writer.writerow(("keys", "zh_TW", "en"))
    for row in translated:
        writer.writerow((row["stable_id"], row["chinese_source_text"], row["en"]))
    print(f"{CATALOG.relative_to(ROOT)}: {len(translated)} translation keys")
    print("Locale-specific configuration: 1 safe word default")
    return {CATALOG: buffer.getvalue().encode("utf-8")}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare generated bytes without writing")
    args = parser.parse_args()
    try:
        rows = inventory()
        outputs = render_json(rows) | render_catalog(rows)
        require(len(outputs) == 5, "Expected four dialogue files and one catalog")
        for path, generated in outputs.items():
            if args.check:
                require(path.is_file() and path.read_bytes() == generated,
                        f"Generated output missing or stale: {path.relative_to(ROOT)}")
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(generated)
        print(f"Validated {len(rows)} inventory entries; {'outputs match' if args.check else 'outputs written'}")
        return 0
    except (ValidationError, ValueError, UnicodeError) as error:
        print(f"Localization generation failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
