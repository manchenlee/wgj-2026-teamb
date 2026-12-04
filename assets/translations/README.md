# Production localization inventory

Run `python tools/generate_localization.py` from the repository root to regenerate
`ui.csv` and the four `assets/dialogue/*_en.json` files. Run
`python tools/generate_localization.py --check` to validate without writing.
The generator reads the reviewed and original CSVs under `localization_audit/`;
the game must never load those editorial files at runtime.

When Godot imports `ui.csv`, it writes `ui.csv.import`, `ui.en.translation`,
and `ui.zh_TW.translation` beside it. These are legitimate production import
artifacts; `localization_audit/` must remain free of import artifacts.

Coverage is 385 occurrences: 335 JSON dialogue fields (opening 61, tutorial 12,
feedback 188, endings 74), 49 UI translation keys in `ui.csv`, and one
locale-specific configuration value, `code.SAFE_WORD_DEFAULT`. The UI catalog
uses only `keys,zh_TW,en`, which is suitable for Godot 4.6's CSV translation
importer. Stage 5C registers the imported resources with `TranslationServer`
through `LocaleService` and starts every launch in `zh_TW`.

The stable IDs are the catalog keys. The Chinese and English columns retain the
reviewed source and translation exactly. `LocaleService.localize_tree()` applies
scene keys when screens enter the router; runtime strings use
`LocaleService.ui()`. The title toggle changes the locale for the current
process only.

## Ownership and overrides

- `code.SAFE_WORD_DEFAULT` is a locale-specific configuration value (`紅色` /
  `red`) and is intentionally not in the UI catalog. It is selected only
  for default or empty input, without translating a player-entered safe word.
- `project.display_name` supplies the window title after the title toggle.
  The `project.godot` application name remains the Chinese launch default.
- `ui.EndingScreen.ChapterTitle/HeadingLabel.text` is a scene default. During
  normal ending flow, `ending_screen.gd` overwrites it with the authoritative
  `entries.<ending_id>.title` from `endings.json` or `endings_en.json`.
- The four mode tooltips, two speaker labels, two safe word validation warnings,
  and four opening/ending UI visibility hints use catalog lookups in their
  owning scripts.
- The scene tooltip in `InteractionModeToggle.tscn` is a default; the script's
  mode-specific tooltip assignments override it at runtime.
- `ui.WarningScreen.BodyLabel.text` retains its inventory ID. Its explicit
  source mapping alias is
  `ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/BodyLabel.text`.
  No other fuzzy or abbreviated scene paths are accepted.
- The contributor handles `阿青`, `曼成MCH`, `小M` and sound credit
  `On-Jin ～音人～` remain unchanged in both locale columns.

Five UI visibility hint occurrences were added after the earlier 380-row
inventory. They remain as reviewed pending separate language review:

| Stable ID | Chinese source | Current English |
| --- | --- | --- |
| `ui.UiToggleHint.ActionLabel.text` | 隱藏介面 | Hide UI |
| `code.opening_hide_ui_hint` | 隱藏介面 | Hide UI |
| `code.opening_show_ui_hint` | 顯示介面 | Show UI |
| `code.ending_hide_ui_hint` | 隱藏介面 | Hide UI |
| `code.ending_show_ui_hint` | 顯示介面 | Show UI |
