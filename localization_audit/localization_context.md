# Localization context for the exhibition build

Source: current `res://scenes/Main.tscn` route and the JSON it loads. The game uses Godot 4.6 with GL Compatibility, a 1440 × 1024 base viewport, and adult/BDSM themes. Keep the age warning direct and unambiguous.

## Premise and voices

The player character (`主角`) has bought an old “resonance violin” ahead of a music recital. The violin becomes a silver haired young man, called `小提琴` in speaker labels and initially `小提琴？` in the opening. He calls the player his new owner and expects coercive “tuning” after mistreatment by a previous owner. The player has tentacles. `調音` functions as both literal tuning and an erotic metaphor; `演奏`, `琴弦`, and `合音` continue the musical imagery. The opening moves from surprise and misunderstanding to explicit safety word negotiation, tutorial, and gameplay. The violin is guarded, blunt, and reluctant to state his needs. The player is often flustered but can either respect or disregard boundaries. Unattributed lines are narration, not a third named character.

## Mechanics and terminology

- Q switches between `調音` (physical rhythm interaction) and `對話` (dialogue choices). The tutorial names click, slide, and rubbing notes; preserve those input distinctions.
- The HUD uses `快感度` for the physical score and `親密度` for the emotional score in image art and tutorial text. Legacy hidden labels call these `生理` and `心理`; use one consistent English pair in the active build. Both scores decay. Correct note input raises physical score, poor/missed input lowers it. Positive choices raise emotional score, negative choices lower it.
- The `好感度` reference meter art is hidden in the active HUD. It should not drive terminology for the current build.
- `安全詞` is a player entered safety word, default `紅色`, limited to ten Unicode codepoints. Dialogue uses `{safe_word}` interpolation. Reaching physical score 50 queues the safety word dialogue. Ignoring it causes ending V immediately. Respecting it is the positive choice. Do not translate or remove the placeholder token.
- Dialogue entries 01–10 are shared across the session; their conditions are in `feedback.json`. The game has one logical `phase_1` config, while character art moves through five presentation bands as the physical score rises. There are no separate active phase dialogue files. The configured physiological dialogue file is missing, so that stream currently falls back to `……`.
- Ending I (`peak_depletion_failure`): both physical and emotional scores reach zero. Ending II (`physical_imbalance_failure`): physical reaches 100 while emotional trails by over 30. Ending III (`emotional_imbalance_failure`): emotional reaches 100 while physical trails by over 30. Ending IV (`success`): a score reaches 100 with the other within 10. Ending V (`safeword_ignored_failure`): the player ignores the safety word. The score predicates are in `ending_evaluator.gd`; their descriptions here are context only.

## Translation and layout notes

Keep ellipses and hesitations where they convey the violin's reluctance. `【...】` denotes action or choice styling; translate its contents while preserving the role. Dialogue line breaks were hand authored for Chinese and may need reflow in English. Rich text tutorial color tags must remain balanced. Choices must preserve their ID and `effect` mapping. Some authored dialogue is sexually explicit and includes coercion; the distinction between consent and ignored boundaries matters to the story and ending logic. Source text includes occasional spelling inconsistencies; query intent before changing narrative meaning.
