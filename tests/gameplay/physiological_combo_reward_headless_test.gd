extends SceneTree

const GAME_SCENE := preload("res://scenes/screens/GameScreen.tscn")
const CLICK_NOTE_SCENE := preload("res://scenes/components/ClickNote.tscn")
const SLIDE_NOTE_SCENE := preload("res://scenes/components/SlideNote.tscn")
const SPOT_MANAGER_SCRIPT := preload("res://scripts/gameplay/interaction_spot_manager.gd")
const AROUSAL_MODEL_SCRIPT := preload("res://scripts/gameplay/arousal_model.gd")
const PHASE_CONFIG_SCRIPT := preload("res://data/phases/phase_config.gd")
const CONFIG := preload("res://scripts/gameplay/GameConfig.gd")

const EPSILON: float = 0.0001

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_config_defaults_and_adaptive_decay_preserved()
	await _test_nonlinear_reward_sequence_and_bounds()
	await _test_penalties_and_partial_progress_unscaled()
	await _test_combo_break_and_preserve_rules()
	await _test_exact_once_resolution()
	await _test_disabled_toggle_and_custom_parameters()
	await _test_session_lifecycle_mode_switch_skips_and_reset()
	await _test_manager_reset_or_lower_combo_syncs_controller_and_hud()
	if _failures.is_empty():
		print("Physiological combo reward headless tests passed.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _test_config_defaults_and_adaptive_decay_preserved() -> void:
	_assert(CONFIG.COMBO_REWARD_ENABLED == true, "COMBO_REWARD_ENABLED should default to true.")
	_assert_approx(CONFIG.COMBO_REWARD_ALPHA, 1.0, EPSILON, "COMBO_REWARD_ALPHA default")
	_assert_approx(CONFIG.COMBO_REWARD_TAU, 10.0, EPSILON, "COMBO_REWARD_TAU default")
	_assert_approx(CONFIG.COMBO_REWARD_MAX_MULTIPLIER, 2.0, EPSILON, "COMBO_REWARD_MAX_MULTIPLIER default")

	var phase = PHASE_CONFIG_SCRIPT.new()
	_assert(phase.combo_reward_enabled == true, "PhaseConfig.combo_reward_enabled should default to true.")
	_assert_approx(phase.combo_reward_alpha, 1.0, EPSILON, "PhaseConfig alpha default")
	_assert_approx(phase.combo_reward_tau, 10.0, EPSILON, "PhaseConfig tau default")
	_assert_approx(phase.combo_reward_max_multiplier, 2.0, EPSILON, "PhaseConfig max multiplier default")
	_assert(phase.adaptive_decay_enabled == true, "Adaptive decay toggle state should remain enabled by default.")

	var model = AROUSAL_MODEL_SCRIPT.new()
	model.set_phase_config(phase)
	model.reset()
	model.record_physical_outcome(100.0)
	_assert_approx(model.physical_outcome_counter, 24.0, EPSILON, "Physical adaptive counter saturation")
	_assert_approx(model.get_physical_decay_rate(), 0.05, EPSILON, "Adaptive decay rate preserved")


func _test_nonlinear_reward_sequence_and_bounds() -> void:
	var harness := await _create_manager_harness()
	var manager = harness.manager
	var model = harness.model
	model.physical = 0.0

	var expected_total := 0.0
	for expected_combo in range(1, 26):
		var physical_before: float = model.physical
		var note := _spawn_dummy_click(harness.prompt_layer)
		manager._on_spot_progressed(1.0, note)
		manager._on_spot_completed(note)
		note.queue_free()

		var expected_mult := 1.0 + 1.0 * (1.0 - exp(-float(expected_combo) / 10.0))
		var expected_bonus := CONFIG.SPOT_COMPLETION_BONUS * expected_mult
		var note_reward: float = model.physical - physical_before
		expected_total += CONFIG.SPOT_PROGRESS_GAIN_TOTAL + expected_bonus

		_assert(manager.get_combo() == expected_combo, "Combo did not increment to %d before bonus." % expected_combo)
		_assert_approx(note_reward, CONFIG.SPOT_PROGRESS_GAIN_TOTAL + expected_bonus, EPSILON, "Total note reward at combo %d" % expected_combo)
		_assert(note_reward > 2.0 and note_reward <= 3.0 + EPSILON, "Total note reward %.4f out of (2.0, 3.0] bounds at combo %d." % [note_reward, expected_combo])
		_assert_approx(model.physical, expected_total, 0.001, "Cumulative physical score at combo %d" % expected_combo)

	# Verify asymptotic upper bound of 2.0x completion multiplier (3.0 total reward).
	manager.set_combo(10000)
	_assert_approx(manager.get_combo_multiplier(10000), 2.0, EPSILON, "Multiplier upper bound at huge combo")
	model.physical = 40.0
	var high_note := _spawn_dummy_click(harness.prompt_layer)
	manager._on_spot_progressed(1.0, high_note)
	manager._on_spot_completed(high_note)
	high_note.queue_free()
	_assert_approx(model.physical - 40.0, 3.0, EPSILON, "Max total note reward bounded to +3.0")

	await _free_manager_harness(harness)


func _test_penalties_and_partial_progress_unscaled() -> void:
	var harness := await _create_manager_harness()
	var manager = harness.manager
	var model = harness.model

	manager.set_combo(12)
	var before_progress: float = model.physical
	var note := _spawn_dummy_click(harness.prompt_layer)
	manager._on_spot_progressed(0.4, note)
	_assert_approx(model.physical - before_progress, 0.4 * CONFIG.SPOT_PROGRESS_GAIN_TOTAL, EPSILON, "Partial progress should not receive combo multiplier")

	# Expiry < 0.5 resets combo and applies exact unmultiplied partial penalty.
	var before_partial_expiry: float = model.physical
	manager._on_spot_expired(0.4, note)
	_assert_approx(before_partial_expiry - model.physical, CONFIG.SPOT_EXPIRY_PENALTY_PARTIAL, EPSILON, "Partial expiry penalty should not be scaled by combo")
	_assert(manager.get_combo() == 0, "Expiry below 50% should reset combo to 0.")
	note.queue_free()

	# Ignored expiry at high combo applies exact unmultiplied ignored penalty.
	manager.set_combo(15)
	var ignored_note := _spawn_dummy_click(harness.prompt_layer)
	var before_ignored: float = model.physical
	manager._on_spot_expired(0.0, ignored_note)
	_assert_approx(before_ignored - model.physical, CONFIG.SPOT_EXPIRY_PENALTY_IGNORED, EPSILON, "Ignored expiry penalty should not be scaled by combo")
	_assert(manager.get_combo() == 0, "Ignored expiry should reset combo to 0.")
	ignored_note.queue_free()

	await _free_manager_harness(harness)


func _test_combo_break_and_preserve_rules() -> void:
	var harness := await _create_manager_harness()
	var manager = harness.manager
	var model = harness.model

	manager.set_combo(4)
	# Expiry at exact 50% preserves combo.
	var half_note := _spawn_dummy_click(harness.prompt_layer)
	var before_half: float = model.physical
	manager._on_spot_expired(0.5, half_note)
	_assert(manager.get_combo() == 4, "Expiry at exactly 50% progress should preserve combo.")
	_assert_approx(model.physical, before_half, EPSILON, "Expiry at 50% should apply zero penalty.")
	half_note.queue_free()

	# Expiry above 50% (e.g. 75%) preserves combo.
	var high_partial_note := _spawn_dummy_click(harness.prompt_layer)
	manager._on_spot_expired(0.75, high_partial_note)
	_assert(manager.get_combo() == 4, "Expiry above 50% progress should preserve combo.")
	high_partial_note.queue_free()

	# Next completion increments preserved combo 4 -> 5 and uses multiplier(5).
	var next_note := _spawn_dummy_click(harness.prompt_layer)
	var before_next: float = model.physical
	manager._on_spot_completed(next_note)
	_assert(manager.get_combo() == 5, "Completion after >=50% expiry did not continue from combo 4 to 5.")
	var expected_bonus_5 := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 1.0 * (1.0 - exp(-5.0 / 10.0)))
	_assert_approx(model.physical - before_next, expected_bonus_5, EPSILON, "Completion bonus after >=50% expiry did not use combo 5")
	next_note.queue_free()

	# Mode-switch cancellation (is_timeout_failure = false) preserves combo even at 0% progress.
	var cancelled_note := _spawn_dummy_click(harness.prompt_layer)
	manager._on_spot_expired(0.0, cancelled_note, false)
	_assert(manager.get_combo() == 5, "Mode-switch cancellation should preserve combo.")
	cancelled_note.queue_free()

	# Expiry just below 50% (0.499) resets combo.
	var below_half_note := _spawn_dummy_click(harness.prompt_layer)
	manager._on_spot_expired(0.499, below_half_note)
	_assert(manager.get_combo() == 0, "Expiry below 50% (0.499) should reset combo to 0.")
	below_half_note.queue_free()

	await _free_manager_harness(harness)


func _test_exact_once_resolution() -> void:
	var harness := await _create_manager_harness()
	var manager = harness.manager
	var model = harness.model

	var completed_note := _spawn_dummy_click(harness.prompt_layer)
	var before_complete: float = model.physical
	manager._on_spot_completed(completed_note)
	manager._on_spot_completed(completed_note)
	manager._on_spot_expired(0.0, completed_note)
	var expected_bonus_1 := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 1.0 * (1.0 - exp(-1.0 / 10.0)))
	_assert(manager.get_combo() == 1, "Duplicate completion on same spot incremented combo more than once.")
	_assert_approx(model.physical - before_complete, expected_bonus_1, EPSILON, "Duplicate completion applied bonus more than once")
	completed_note.queue_free()

	manager.set_combo(3)
	var expired_note := _spawn_dummy_click(harness.prompt_layer)
	var before_expire: float = model.physical
	manager._on_spot_expired(0.0, expired_note)
	manager._on_spot_expired(0.0, expired_note)
	manager._on_spot_completed(expired_note)
	_assert(manager.get_combo() == 0, "Duplicate expiry or late completion corrupted combo.")
	_assert_approx(before_expire - model.physical, CONFIG.SPOT_EXPIRY_PENALTY_IGNORED, EPSILON, "Duplicate expiry applied penalty more than once")
	expired_note.queue_free()

	await _free_manager_harness(harness)


func _test_disabled_toggle_and_custom_parameters() -> void:
	var disabled_config = PHASE_CONFIG_SCRIPT.new({"combo_reward_enabled": false})
	var harness := await _create_manager_harness(disabled_config)
	var manager = harness.manager
	var model = harness.model

	for expected_combo in range(1, 6):
		var before: float = model.physical
		var note := _spawn_dummy_click(harness.prompt_layer)
		manager._on_spot_progressed(1.0, note)
		manager._on_spot_completed(note)
		note.queue_free()
		_assert(manager.get_combo() == expected_combo, "Disabled combo reward should still track combo count.")
		_assert_approx(model.physical - before, CONFIG.SPOT_PROGRESS_GAIN_TOTAL + CONFIG.SPOT_COMPLETION_BONUS, EPSILON, "Disabled combo reward should grant flat base completion bonus at combo %d" % expected_combo)
	_assert_approx(manager.get_combo_multiplier(5), 1.0, EPSILON, "Disabled multiplier should be 1.0")
	await _free_manager_harness(harness)

	var custom_config = PHASE_CONFIG_SCRIPT.new({
		"combo_reward_enabled": true,
		"combo_reward_alpha": 0.5,
		"combo_reward_tau": 5.0,
		"combo_reward_max_multiplier": 2.0,
	})
	var custom_harness := await _create_manager_harness(custom_config)
	var custom_manager = custom_harness.manager
	var custom_model = custom_harness.model
	var custom_note := _spawn_dummy_click(custom_harness.prompt_layer)
	var before_custom: float = custom_model.physical
	custom_manager.set_combo(4)
	custom_manager._on_spot_completed(custom_note)
	custom_note.queue_free()
	var expected_custom := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 0.5 * (1.0 - exp(-5.0 / 5.0)))
	_assert_approx(custom_model.physical - before_custom, expected_custom, EPSILON, "Custom alpha/tau combo bonus")

	# Alpha > 1.0 still respects max_multiplier = 2.0.
	var capped_config = PHASE_CONFIG_SCRIPT.new({
		"combo_reward_enabled": true,
		"combo_reward_alpha": 3.0,
		"combo_reward_tau": 2.0,
		"combo_reward_max_multiplier": 2.0,
	})
	custom_manager.set_phase_config(capped_config)
	_assert_approx(custom_manager.get_combo_multiplier(100), 2.0, EPSILON, "Custom high alpha must still cap at max_multiplier 2.0")

	await _free_manager_harness(custom_harness)


func _test_session_lifecycle_mode_switch_skips_and_reset() -> void:
	var game = GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_interaction_mode(1) # PHYSIOLOGICAL
	game.arousal_model.physical = 10.0

	# Complete 3 notes -> combo 3 and nonlinear bonuses applied.
	for step in range(1, 4):
		var before_step: float = game.arousal_model.physical
		game.spot_manager.force_spawn_click_note()
		var click := game.spot_manager._active_spots.back() as ClickNote
		click.progressed.emit(1.0)
		click._resolve_completed()
		var expected_bonus := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 1.0 * (1.0 - exp(-float(step) / 10.0)))
		_assert(game.current_combo == step and game.spot_manager.get_combo() == step, "GameSessionController combo mismatch at step %d." % step)
		_assert_approx(game.arousal_model.physical - before_step, CONFIG.SPOT_PROGRESS_GAIN_TOTAL + expected_bonus, EPSILON, "Full session note reward at step %d" % step)

	# Mode switching preserves combo.
	game.set_interaction_mode(0) # PSYCHOLOGICAL
	game.set_interaction_mode(1) # PHYSIOLOGICAL
	_assert(game.current_combo == 3 and game.spot_manager.get_combo() == 3, "Mode switching did not preserve combo.")

	# Chart skips preserve combo.
	game.spot_manager._record_chart_skip({"id": "test_skip", "type": "click"}, "missed_time")
	_assert(game.current_combo == 3 and game.spot_manager.get_combo() == 3, "Chart skip did not preserve combo.")

	# Presentation transition preserves combo.
	game.arousal_model.physical = 35.0
	game._sync_physiological_visual_band()
	_assert(game.current_combo == 3 and game.spot_manager.get_combo() == 3, "Presentation transition did not preserve combo.")

	# Expiry >= 50% in GameSessionController preserves combo (and HUD stays active).
	game.spot_manager.force_spawn_spot()
	var slide := game.spot_manager._active_spots.back() as SlideNote
	var required_count := maxi(slide.checkpoints.size() - 1, 1)
	var completed_count := clampi(ceili(float(required_count) * 0.5), 1, required_count - 1)
	slide._armed = true
	slide._next_checkpoint_index = completed_count + 1
	game.spot_manager.force_expire_spot()
	_assert(game.current_combo == 3 and game.spot_manager.get_combo() == 3, "Session >=50% expiry did not preserve combo.")

	# Next completion continues to combo 4.
	var before_four: float = game.arousal_model.physical
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_complete_spot()
	var expected_bonus_4 := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 1.0 * (1.0 - exp(-4.0 / 10.0)))
	_assert(game.current_combo == 4 and game.spot_manager.get_combo() == 4, "Combo did not advance to 4 after >=50% expiry.")
	_assert_approx(game.arousal_model.physical - before_four, expected_bonus_4, EPSILON, "Combo 4 completion bonus mismatch")

	# Ignored expiry resets combo to 0.
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_expire_spot()
	_assert(game.current_combo == 0 and game.spot_manager.get_combo() == 0, "Session ignored expiry did not reset combo to 0.")

	# Build combo again, then reset_run resets to 0.
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_complete_spot()
	_assert(game.current_combo == 1 and game.spot_manager.get_combo() == 1, "Combo did not rebuild to 1.")
	game.reset_run()
	_assert(game.current_combo == 0 and game.max_combo == 0 and game.spot_manager.get_combo() == 0, "New gameplay session reset did not clear combo to 0.")

	game._stop_runtime_timers()
	game.queue_free()
	await process_frame


func _test_manager_reset_or_lower_combo_syncs_controller_and_hud() -> void:
	var game = GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_interaction_mode(1) # PHYSIOLOGICAL
	var combo_label: Label = game.get_node("%StatusHUD/ComboLabel")

	# Build combo to 4 via authoritative manager completions.
	for _i in range(4):
		game.spot_manager.force_spawn_click_note()
		game.spot_manager.force_complete_spot()
	_assert(game.current_combo == 4 and game.spot_manager.get_combo() == 4, "Setup failed to reach combo 4.")
	_assert(combo_label.visible and combo_label.text == "4 COMBO", "HUD did not display 4 COMBO.")

	# Manager lowers combo while controller previously held a higher value (4 -> 1).
	game.spot_manager.set_combo(1)
	_assert(game.current_combo == 1 and game.spot_manager.get_combo() == 1, "Controller did not sync down when manager lowered combo to 1.")
	_assert(not combo_label.visible and combo_label.text == "1 COMBO", "HUD did not hide and sync when manager lowered combo to 1.")

	# Next completion must compute reward at combo 2 and sync controller & HUD to 2.
	var before_lowered_next: float = game.arousal_model.physical
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_complete_spot()
	var expected_bonus_2 := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 1.0 * (1.0 - exp(-2.0 / 10.0)))
	_assert(game.current_combo == 2 and game.spot_manager.get_combo() == 2, "Post-lower completion did not advance combo from 1 to 2.")
	_assert(combo_label.visible and combo_label.text == "2 COMBO", "HUD did not sync to 2 COMBO after lowered combo completion.")
	_assert_approx(game.arousal_model.physical - before_lowered_next, expected_bonus_2, EPSILON, "Post-lower completion reward did not use authoritative combo 2")

	# Build higher again, then reset manager directly via start() while controller holds 3.
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_complete_spot()
	_assert(game.current_combo == 3 and game.spot_manager.get_combo() == 3, "Failed to reach combo 3 before manager reset.")
	game.spot_manager.stop()
	game.spot_manager.start()
	_assert(game.current_combo == 0 and game.spot_manager.get_combo() == 0, "Manager start() reset did not clear controller combo.")
	_assert(not combo_label.visible and combo_label.text == "0 COMBO", "Manager start() reset did not clear HUD combo.")

	# Next completion after manager reset must use combo 1.
	var before_reset_next: float = game.arousal_model.physical
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_complete_spot()
	var expected_bonus_1 := CONFIG.SPOT_COMPLETION_BONUS * (1.0 + 1.0 * (1.0 - exp(-1.0 / 10.0)))
	_assert(game.current_combo == 1 and game.spot_manager.get_combo() == 1, "Completion after manager reset did not start from combo 1.")
	_assert_approx(game.arousal_model.physical - before_reset_next, expected_bonus_1, EPSILON, "Completion reward after manager reset did not use authoritative combo 1")

	game._stop_runtime_timers()
	game.queue_free()
	await process_frame


func _create_manager_harness(phase_config = null) -> Dictionary:
	var manager = SPOT_MANAGER_SCRIPT.new()
	var model = AROUSAL_MODEL_SCRIPT.new()
	var config = phase_config if phase_config != null else PHASE_CONFIG_SCRIPT.new()
	model.set_phase_config(config)
	model.reset()
	model.physical = 40.0
	var prompt_layer := Control.new()
	var anchor_region := Control.new()
	var spawn_timer := Timer.new()
	root.add_child(prompt_layer)
	root.add_child(anchor_region)
	root.add_child(spawn_timer)
	manager.setup(model, null, prompt_layer, anchor_region, spawn_timer)
	manager.set_phase_config(config)
	manager.start()
	return {
		"manager": manager,
		"model": model,
		"config": config,
		"prompt_layer": prompt_layer,
		"anchor_region": anchor_region,
		"spawn_timer": spawn_timer,
	}


func _free_manager_harness(harness: Dictionary) -> void:
	harness.manager.stop()
	harness.prompt_layer.queue_free()
	harness.anchor_region.queue_free()
	harness.spawn_timer.queue_free()
	await process_frame


func _spawn_dummy_click(parent: Control) -> ClickNote:
	var note := CLICK_NOTE_SCENE.instantiate() as ClickNote
	note.setup({"spot_lifetime": 30.0})
	parent.add_child(note)
	return note


func _assert_approx(actual: float, expected: float, tolerance: float, label: String) -> void:
	_assert(
		absf(actual - expected) <= tolerance,
		"%s was %.6f instead of %.6f." % [label, actual, expected]
	)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
