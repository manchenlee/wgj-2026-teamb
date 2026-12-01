extends SceneTree

const MODE_TOGGLE_SCENE := preload("res://scenes/components/InteractionModeToggle.tscn")
const PSYCHOLOGICAL_MODE := 0
const PHYSIOLOGICAL_MODE := 1

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var mode_toggle: InteractionModeToggle = MODE_TOGGLE_SCENE.instantiate()
	root.add_child(mode_toggle)
	await process_frame
	var talk_button := mode_toggle.talk_button
	var music_button := mode_toggle.music_button

	_check(mode_toggle.get_interaction_mode() == PHYSIOLOGICAL_MODE, "Initial mode must be physiological.")
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_NORMAL, "Current music mode must show the new normal art.")
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_BADGE, "Other talk mode must show no-text art.")
	_check(is_equal_approx(talk_button.self_modulate.a, InteractionModeToggle.OTHER_ALPHA_IDLE), "Other talk mode must start semi-transparent.")
	_check(is_equal_approx(music_button.self_modulate.a, 1.0), "Current music mode must remain opaque.")
	_check(not mode_toggle.talk_warning_overlay.visible and not mode_toggle.music_warning_overlay.visible, "Warning overlays must start hidden.")
	_check_geometry(mode_toggle, PHYSIOLOGICAL_MODE)

	mode_toggle.set_imbalance_warning(true, PHYSIOLOGICAL_MODE)
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_NORMAL, "Lower current music mode must retain normal art.")
	_check(not mode_toggle.music_warning_overlay.visible and not mode_toggle.is_processing(), "Lower current music mode must not show a warning or pulse.")
	_check(is_equal_approx(talk_button.self_modulate.a, InteractionModeToggle.OTHER_ALPHA_IDLE), "Other talk mode must stay semi-transparent when the current mode is lower.")

	mode_toggle.set_imbalance_warning(true, PSYCHOLOGICAL_MODE)
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_NORMAL, "Higher current music mode must retain normal art.")
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_BADGE, "Lower other talk mode must keep no-text art.")
	_check(mode_toggle.talk_warning_overlay.visible and mode_toggle.is_processing(), "Lower other talk mode must show a pulsing warning overlay.")
	await create_timer(0.2).timeout
	_check(talk_button.scale == Vector2.ONE and talk_button.modulate == Color.WHITE, "Warning pulse must not animate the talk button.")
	_check(talk_button.self_modulate.a > InteractionModeToggle.OTHER_ALPHA_IDLE and talk_button.self_modulate.a < 1.0, "Other talk mode must pulse toward opaque without scaling.")
	_check(mode_toggle.talk_warning_overlay.modulate.a < 1.0, "Warning overlay must pulse its opacity.")
	var talk_pulse_ratio := (mode_toggle.talk_warning_overlay.modulate.a - InteractionModeToggle.WARNING_ALPHA_MIN) / (InteractionModeToggle.WARNING_ALPHA_MAX - InteractionModeToggle.WARNING_ALPHA_MIN)
	_check(is_equal_approx(talk_button.self_modulate.a, lerpf(InteractionModeToggle.OTHER_ALPHA_IDLE, 1.0, talk_pulse_ratio)), "Other talk mode and warning must pulse in sync.")
	_check(mode_toggle.talk_warning_overlay.scale != Vector2.ONE, "Warning overlay must pulse its size.")
	_check(mode_toggle.talk_warning_overlay.texture.get_size() == Vector2(144, 144), "Warning overlay must load the warning image.")
	_check(InteractionModeToggle.MUSIC_NORMAL.get_size() == Vector2(240, 230), "Music mode must load the new normal image.")
	_check(InteractionModeToggle.TALK_NORMAL.get_size() == Vector2(240, 230), "Talk mode must load the new normal image.")
	_check(is_equal_approx(talk_button.size.x, 100.8), "Other mode button must be 1.2 times its former size.")
	_check(is_equal_approx(mode_toggle.talk_warning_overlay.size.x, 60.48), "Other mode warning must scale with the enlarged button.")

	mode_toggle.set_interaction_mode(PSYCHOLOGICAL_MODE)
	await create_timer(InteractionModeToggle.SWITCH_DURATION + 0.1).timeout
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_NORMAL, "Lower current talk mode must show normal art after switching.")
	_check(not mode_toggle.talk_warning_overlay.visible and not mode_toggle.is_processing(), "Warning must disappear when talk becomes the current mode.")
	_check(is_equal_approx(talk_button.self_modulate.a, 1.0), "Current talk mode must become opaque.")
	_check(is_equal_approx(music_button.self_modulate.a, InteractionModeToggle.OTHER_ALPHA_IDLE), "Other music mode must become semi-transparent.")
	_check(is_equal_approx(mode_toggle.talk_warning_overlay.size.x, 88.8), "Talk warning must resize with the large button.")
	_check(talk_button.scale == Vector2.ONE and talk_button.modulate == Color.WHITE, "Warning pulse must not animate the talk button.")
	_check_geometry(mode_toggle, PSYCHOLOGICAL_MODE)

	mode_toggle.set_imbalance_warning(true, PHYSIOLOGICAL_MODE)
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_NORMAL, "Higher current talk mode must retain normal art.")
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_BADGE, "Lower other music mode must keep no-text art.")
	_check(mode_toggle.music_warning_overlay.visible and mode_toggle.is_processing(), "Lower other music mode must show a pulsing warning overlay.")
	await create_timer(0.2).timeout
	_check(music_button.scale == Vector2.ONE and music_button.self_modulate.a > InteractionModeToggle.OTHER_ALPHA_IDLE, "Other music mode must pulse opacity without scaling.")
	var music_pulse_ratio := (mode_toggle.music_warning_overlay.modulate.a - InteractionModeToggle.WARNING_ALPHA_MIN) / (InteractionModeToggle.WARNING_ALPHA_MAX - InteractionModeToggle.WARNING_ALPHA_MIN)
	_check(is_equal_approx(music_button.self_modulate.a, lerpf(InteractionModeToggle.OTHER_ALPHA_IDLE, 1.0, music_pulse_ratio)), "Other music mode and warning must pulse in sync.")
	_check(is_equal_approx(music_button.size.x, 100.8), "Other music mode button must use the enlarged size.")
	_check(is_equal_approx(mode_toggle.music_warning_overlay.size.x, 60.48), "Other music mode warning must scale with its button.")

	mode_toggle.set_imbalance_warning(false, -1)
	_check(not mode_toggle.music_warning_overlay.visible and not mode_toggle.is_processing(), "Clearing imbalance must hide the warning and stop the pulse.")
	_check(is_equal_approx(music_button.self_modulate.a, InteractionModeToggle.OTHER_ALPHA_IDLE), "Clearing imbalance must restore the other mode's fixed transparency.")
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_NORMAL and music_button.texture_normal == InteractionModeToggle.MUSIC_BADGE, "Clearing imbalance must restore normal art.")

	mode_toggle.queue_free()
	await process_frame
	if _failures.is_empty():
		print("Interaction mode toggle headless test passed.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _check_geometry(mode_toggle: InteractionModeToggle, current_mode: int) -> void:
	var current_button := mode_toggle.music_button if current_mode == PHYSIOLOGICAL_MODE else mode_toggle.talk_button
	var other_button := mode_toggle.talk_button if current_mode == PHYSIOLOGICAL_MODE else mode_toggle.music_button
	var current_center_ratio := InteractionModeToggle.MUSIC_ART_CENTER_X_RATIO if current_mode == PHYSIOLOGICAL_MODE else InteractionModeToggle.TALK_ART_CENTER_X_RATIO
	var current_top_ratio := InteractionModeToggle.MUSIC_ART_TOP_Y_RATIO if current_mode == PHYSIOLOGICAL_MODE else InteractionModeToggle.TALK_ART_TOP_Y_RATIO
	var other_bottom_ratio := InteractionModeToggle.TALK_BADGE_BOTTOM_Y_RATIO if current_mode == PHYSIOLOGICAL_MODE else InteractionModeToggle.MUSIC_BADGE_BOTTOM_Y_RATIO
	var current_center_x := current_button.position.x + current_button.size.x * current_center_ratio
	var other_center_x := other_button.position.x + other_button.size.x * InteractionModeToggle.BADGE_ART_CENTER_X_RATIO
	_check(is_equal_approx(current_center_x, other_center_x), "Visible mode diamonds must share a vertical centerline.")
	var current_top_y := current_button.position.y + current_button.size.y * current_top_ratio
	var other_bottom_y := other_button.position.y + other_button.size.y * other_bottom_ratio
	var q_center: Vector2 = mode_toggle.switch_hint_group.position + InteractionModeToggle.Q_CENTER_IN_HINT
	_check(is_equal_approx(q_center.y, (current_top_y + other_bottom_y) * 0.5), "Q must sit midway between the visible diamond corners.")
	var upper_edge_distance := (q_center.x + q_center.y - other_center_x - other_bottom_y) / sqrt(2.0)
	var lower_edge_distance := (current_top_y - current_center_x - q_center.y + q_center.x) / sqrt(2.0)
	_check(is_equal_approx(upper_edge_distance, lower_edge_distance), "Q must have equal perpendicular distance to both diamond edges.")
