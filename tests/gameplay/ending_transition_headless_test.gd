extends SceneTree

const GAME_SCENE := preload("res://scenes/screens/GameScreen.tscn")
const GAME_SCRIPT := preload("res://scripts/core/game_session_controller.gd")
const ENDING_SCENE := preload("res://scenes/screens/EndingScreen.tscn")
const CONFIG := preload("res://scripts/gameplay/GameConfig.gd")

var _failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for mode in [GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL, GAME_SCRIPT.InteractionMode.PHYSIOLOGICAL]:
		await _check_ending(mode, CONFIG.SUCCESS_ENDING, 100.0, 95.0)
		await _check_ending(mode, CONFIG.PHYSICAL_IMBALANCE_FAILURE_ENDING, 100.0, 50.0)
		await _check_ending(mode, CONFIG.EMOTIONAL_IMBALANCE_FAILURE_ENDING, 50.0, 100.0)
		await _check_ending(mode, CONFIG.PEAK_DEPLETION_FAILURE_ENDING, 0.0, 0.0)
		await _check_ending(mode, CONFIG.SAFEWORD_IGNORED_FAILURE_ENDING, -1.0, -1.0)
	await _check_choice_trigger()
	await _check_score_ending_from_choice()
	await _check_score_ending_from_spot_gain()
	await _check_score_ending_from_decay()
	await _check_score_ending_from_choice_timeout()
	await _check_safe_word_ending_presentation()
	if _failures.is_empty():
		print("Ending transition headless tests passed.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)

func _check_ending(mode: int, ending_type: String, physical: float, emotional: float) -> void:
	var game = GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_interaction_mode(mode)
	if physical >= 0.0:
		game.arousal_model.physical = physical
		game.arousal_model.emotional = emotional
		game._sync_physiological_visual_band(false)
	if mode == GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL:
		game.dialogue_panel.append_history("A currently streaming dialogue line that needs to finish.", "companion")
	var endings: Array[String] = []
	game.ending_requested.connect(func(result: String) -> void: endings.append(result))
	if physical >= 0.0:
		game._check_ending()
	else:
		game.force_ending(ending_type)
	var label := "%s in mode %d" % [ending_type, mode]
	_assert(game.pending_ending_type == ending_type, "%s did not lock its result." % label)
	_assert(not game.run_active and game.ending_transition_started, "%s kept gameplay running." % label)
	_assert(game.spot_spawn_timer.is_stopped() and game.choice_timeout_timer.is_stopped(), "%s left timers running." % label)
	var physical_at_lock: float = game.arousal_model.physical
	game.force_ending(CONFIG.SAFEWORD_IGNORED_FAILURE_ENDING)
	game._check_ending()
	game.apply_debug_values(17.0)
	game.toggle_interaction_mode()
	_assert(game.pending_ending_type == ending_type and game.arousal_model.physical == physical_at_lock,
		"%s allowed a duplicate trigger or score change." % label)
	var dialogue_ending: bool = ending_type != CONFIG.PHYSICAL_IMBALANCE_FAILURE_ENDING \
			and not (ending_type == CONFIG.SUCCESS_ENDING and mode == GAME_SCRIPT.InteractionMode.PHYSIOLOGICAL)
	if dialogue_ending:
		await create_timer(0.9).timeout
		_assert(game.interaction_mode == GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL,
			"%s did not reach psychological mode." % label)
		var history: Array = game.dialogue_panel.get_dialogue_history()
		var expected_line := "啊！……" if ending_type == CONFIG.SUCCESS_ENDING else "唔……"
		_assert(not history.is_empty() and history.back().get("line", "") == expected_line,
			"%s did not show its final dialogue." % label)
	else:
		await create_timer(0.5).timeout
		if ending_type == CONFIG.PHYSICAL_IMBALANCE_FAILURE_ENDING:
			_assert(game.resolve_character_visual_state().get("base_state_key", "") == "negative",
				"%s did not switch to negative art." % label)
		elif ending_type == CONFIG.SUCCESS_ENDING:
			_assert(game.shooting_tail_active, "%s did not show shooting tail." % label)
	await create_timer(0.9).timeout
	_assert(game.phase_transition_overlay.visible, "%s did not fade." % label)
	var fade_color: Color = game.phase_transition_overlay.color
	var expected_white := ending_type == CONFIG.SUCCESS_ENDING
	_assert((fade_color.r > 0.9) == expected_white and (fade_color.g > 0.9) == expected_white,
		"%s faded to the wrong color." % label)
	await create_timer(0.7).timeout
	_assert(endings == [ending_type], "%s emitted duplicate or wrong ending: %s" % [label, str(endings)])
	game.queue_free()
	await process_frame

func _check_choice_trigger() -> void:
	var game = GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_interaction_mode(GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL)
	var endings: Array[String] = []
	game.ending_requested.connect(func(result: String) -> void: endings.append(result))
	var feedback: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://assets/dialogue/feedback.json"))
	for entry_variant in feedback.get("entries", []):
		var entry: Dictionary = entry_variant
		if str(entry.get("condition", {}).get("event", "")) == "safe_word":
			game.psychological_dialogue_controller.current_entry = entry.duplicate(true)
			break
	_assert(not game.psychological_dialogue_controller.current_entry.is_empty(),
		"Safe-word dialogue entry was not found.")
	game.psychological_dialogue_controller.choice_prompt_pending = true
	game._on_choice_selected("option_1", "【繼續調教。】")
	_assert(game._has_failed_safe_word_choice, "Wrong safe-word choice was not recorded.")
	var history: Array = game.dialogue_panel.get_dialogue_history()
	_assert(not history.is_empty() and history.back().get("line", "") == "唔……",
		"Wrong safe-word choice did not show its transition line immediately.")
	for history_entry in history:
		_assert(history_entry.get("line", "") != "【繼續調教。】",
			"Wrong safe-word choice briefly showed the selected choice.")
	_assert(game.pending_ending_type == CONFIG.SAFEWORD_IGNORED_FAILURE_ENDING,
		"Psychological incorrect choice did not lock its ending immediately.")
	await create_timer(1.4).timeout
	_assert(endings == [CONFIG.SAFEWORD_IGNORED_FAILURE_ENDING],
		"Wrong safe-word choice did not enter ending five.")
	game.queue_free()
	await process_frame

func _check_score_ending_from_choice() -> void:
	var cases := [
		{"physical": 95.0, "emotional": 89.0, "choice": "good", "ending": CONFIG.SUCCESS_ENDING},
		{"physical": 50.0, "emotional": 85.0, "choice": "good", "ending": CONFIG.EMOTIONAL_IMBALANCE_FAILURE_ENDING},
		{"physical": 100.0, "emotional": 70.0, "choice": "bad", "ending": CONFIG.PHYSICAL_IMBALANCE_FAILURE_ENDING},
		{"physical": 0.0, "emotional": 4.0, "choice": "bad", "ending": CONFIG.PEAK_DEPLETION_FAILURE_ENDING},
	]
	for case in cases:
		var game = GAME_SCENE.instantiate()
		root.add_child(game)
		await process_frame
		game.set_process(false)
		game.set_interaction_mode(GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL)
		game.arousal_model.physical = case.physical
		game.arousal_model.emotional = case.emotional
		game.status_hud.update_values(case.physical, case.emotional, game.arousal_model.peak)
		game.psychological_dialogue_controller.current_entry = {
			"feedback": ["選擇前台詞"],
			"choice": [
				{"id": "good", "text": "選擇", "effect": "positive"},
				{"id": "bad", "text": "選擇", "effect": "negative"},
			],
			"response": {"good": ["後續台詞"], "bad": ["後續台詞"]},
		}
		game.psychological_dialogue_controller.choice_prompt_pending = true
		game._on_choice_selected(case.choice, "選擇內容")
		_assert_immediate_transition(game, case.ending, "心理選擇")
		game.queue_free()
		await process_frame

func _check_score_ending_from_spot_gain() -> void:
	var game = GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.arousal_model.physical = 98.6
	game.arousal_model.emotional = 95.0
	game._safe_word_threshold_reached = true
	game._safe_word_pending = false
	game.status_hud.update_values(98.6, 95.0, game.arousal_model.peak)
	game.spot_manager._on_spot_progressed(1.0, null)
	game.spot_manager._on_spot_progressed(0.4, null)
	_assert(is_equal_approx(game.arousal_model.physical, 100.0),
		"Physiological spot progress did not reach 100.")
	game._check_ending()
	_assert(game.pending_ending_type == CONFIG.SUCCESS_ENDING,
		"Physiological spot gain did not trigger the success ending.")
	_assert(game.status_hud.physical_bar_value.text == "100/100"
			and is_equal_approx(game.status_hud.physical_fill.size.x, game.status_hud.physical_track.size.x),
		"Physiological score bar stayed at the previous value during the ending transition.")
	game.queue_free()
	await process_frame

func _check_score_ending_from_decay() -> void:
	var cases := [
		{"physical": 100.0, "emotional": 70.4, "physical_grace": 5.0, "emotional_grace": 0.0,
			"mode": GAME_SCRIPT.InteractionMode.PHYSIOLOGICAL, "safe_word_pending": true,
			"ending": CONFIG.PHYSICAL_IMBALANCE_FAILURE_ENDING},
		{"physical": 70.4, "emotional": 100.0, "physical_grace": 0.0, "emotional_grace": 5.0,
			"mode": GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL,
			"ending": CONFIG.EMOTIONAL_IMBALANCE_FAILURE_ENDING},
		{"physical": 0.6, "emotional": 0.6, "physical_grace": 0.0, "emotional_grace": 0.0,
			"mode": GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL,
			"ending": CONFIG.PEAK_DEPLETION_FAILURE_ENDING},
	]
	for case in cases:
		var game = GAME_SCENE.instantiate()
		root.add_child(game)
		await process_frame
		game.set_process(false)
		game.set_interaction_mode(case.mode)
		game.arousal_model.physical = case.physical
		game.arousal_model.emotional = case.emotional
		game.arousal_model.physical_activity_grace_remaining = case.physical_grace
		game.arousal_model.emotional_activity_grace_remaining = case.emotional_grace
		game._safe_word_pending = case.get("safe_word_pending", false)
		game.active_phase_config.adaptive_decay_enabled = false
		game.active_phase_config.physical_decay_rate = 1.0
		game.active_phase_config.emotional_decay_rate = 1.0
		game.dialogue_panel.append_history("衰減前台詞", "companion")
		game._process(1.0)
		_assert_immediate_transition(game, case.ending, "時間衰減")
		game.queue_free()
		await process_frame

func _check_score_ending_from_choice_timeout() -> void:
	var game = GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_interaction_mode(GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL)
	game.arousal_model.physical = 0.0
	game.arousal_model.emotional = 1.0
	game.psychological_dialogue_controller.current_entry = {"feedback": ["逾時前台詞"]}
	game.psychological_dialogue_controller.choice_prompt_pending = true
	game._on_choice_timeout()
	_assert_immediate_transition(game, CONFIG.PEAK_DEPLETION_FAILURE_ENDING, "選項逾時")
	game.queue_free()
	await process_frame

func _assert_immediate_transition(game, ending_type: String, source: String) -> void:
	_assert(game.pending_ending_type == ending_type and game.ending_transition_started and not game.run_active,
		"%s did not lock %s immediately." % [source, ending_type])
	_assert(game.status_hud.physical_bar_value.text == "%d/100" % roundi(game.arousal_model.physical)
			and game.status_hud.emotional_bar_value.text == "%d/100" % roundi(game.arousal_model.emotional),
		"%s did not show the final scores before the ending transition." % source)
	_assert(is_equal_approx(game.status_hud.physical_fill.size.x,
			game.status_hud.physical_track.size.x * game.arousal_model.physical / CONFIG.MAX_VALUE)
			and is_equal_approx(game.status_hud.emotional_fill.size.x,
			game.status_hud.emotional_track.size.x * game.arousal_model.emotional / CONFIG.MAX_VALUE),
		"%s did not fill the score bars to the final values." % source)
	_assert(game.interaction_mode == GAME_SCRIPT.InteractionMode.PSYCHOLOGICAL,
		"%s did not switch to the transition dialogue immediately." % source)
	_assert(game.psychological_dialogue_timer.is_stopped() and game.choice_timeout_timer.is_stopped(),
		"%s left dialogue timers running after the ending." % source)
	var history: Array = game.dialogue_panel.get_dialogue_history()
	var expected_line := "啊！……" if ending_type == CONFIG.SUCCESS_ENDING else "唔……"
	_assert(not history.is_empty() and history.back().get("line", "") == expected_line,
		"%s showed another line before %s transition." % [source, ending_type])
	for entry in history:
		_assert(entry.get("line", "") != "選擇內容" and entry.get("line", "") != "後續台詞",
			"%s showed choice or response text after reaching an ending." % source)

func _check_safe_word_ending_presentation() -> void:
	var ending = ENDING_SCENE.instantiate()
	ending.safe_word = "測試詞"
	ending.set_result(CONFIG.SAFEWORD_IGNORED_FAILURE_ENDING)
	root.add_child(ending)
	_assert(ending.chapter_number_label.text.contains("V"), "Safe-word ending did not show number five.")
	_assert(ending.chapter_number_label.get_theme_color("font_color") == Color(0.37, 0.19, 0.18),
		"Safe-word ending changed the Roman numeral color.")
	_assert(ending.heading_label.get_theme_color("font_color") == Color(0.29, 0.1, 0.11),
		"Safe-word ending changed the title color.")
	_assert(ending.get_node("ChapterTitle/ChapterDiamond").get_theme_color("font_color") == Color(0.37, 0.19, 0.18),
		"Safe-word ending changed the diamond color.")
	_assert(ending._background.texture == null,
		"Safe-word ending still shows an image.")
	_assert(ending.get_node("BlackBackground").color == Color.BLACK,
		"Safe-word ending does not have a black background.")
	_assert(ending._novel_screen != null and ending._novel_screen._entries.size() == 9,
		"Safe-word ending did not load all workbook dialogue lines.")
	if ending._novel_screen != null and not ending._novel_screen._entries.is_empty():
		_assert(str(ending._novel_screen._entries[0].get("text", "")).contains("測試詞、測試詞"),
			"Safe-word ending did not insert the chosen safe word.")
	ending.queue_free()
	await process_frame

func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
