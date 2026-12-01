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
	_check(not mode_toggle.talk_warning_overlay.visible and not mode_toggle.music_warning_overlay.visible, "Warning overlays must start hidden.")

	mode_toggle.set_imbalance_warning(true, PHYSIOLOGICAL_MODE)
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_NORMAL, "Lower current music mode must retain normal art.")
	_check(mode_toggle.music_warning_overlay.visible and mode_toggle.is_processing(), "Lower current music mode must pulse its warning overlay.")
	await create_timer(0.2).timeout
	_check(music_button.scale == Vector2.ONE and music_button.modulate == Color.WHITE, "Warning pulse must not animate the music button.")
	_check(mode_toggle.music_warning_overlay.modulate.a < 1.0, "Warning overlay must pulse its opacity.")
	_check(mode_toggle.music_warning_overlay.scale != Vector2.ONE, "Warning overlay must pulse its size.")
	_check(is_equal_approx(mode_toggle.music_warning_overlay.size.x, 88.8), "Current mode warning must scale with the large button.")

	mode_toggle.set_imbalance_warning(true, PSYCHOLOGICAL_MODE)
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_NORMAL, "Higher current music mode must retain normal art.")
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_BADGE, "Lower other talk mode must keep no-text art.")
	_check(mode_toggle.talk_warning_overlay.visible and mode_toggle.is_processing(), "Lower other talk mode must show a pulsing warning overlay.")
	_check(mode_toggle.talk_warning_overlay.texture.get_size() == Vector2(144, 144), "Warning overlay must load the warning image.")
	_check(InteractionModeToggle.MUSIC_NORMAL.get_size() == Vector2(240, 230), "Music mode must load the new normal image.")
	_check(InteractionModeToggle.TALK_NORMAL.get_size() == Vector2(240, 230), "Talk mode must load the new normal image.")
	_check(is_equal_approx(mode_toggle.talk_warning_overlay.size.x, 50.4), "Other mode warning must scale with the small button.")

	mode_toggle.set_interaction_mode(PSYCHOLOGICAL_MODE)
	await create_timer(InteractionModeToggle.SWITCH_DURATION + 0.1).timeout
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_NORMAL, "Lower current talk mode must show normal art after switching.")
	_check(mode_toggle.talk_warning_overlay.visible and mode_toggle.is_processing(), "Current talk mode warning must keep pulsing after switching.")
	_check(is_equal_approx(mode_toggle.talk_warning_overlay.size.x, 88.8), "Talk warning must resize with the large button.")
	_check(talk_button.scale == Vector2.ONE and talk_button.modulate == Color.WHITE, "Warning pulse must not animate the talk button.")

	mode_toggle.set_imbalance_warning(true, PHYSIOLOGICAL_MODE)
	_check(talk_button.texture_normal == InteractionModeToggle.TALK_NORMAL, "Higher current talk mode must retain normal art.")
	_check(music_button.texture_normal == InteractionModeToggle.MUSIC_BADGE, "Lower other music mode must keep no-text art.")
	_check(mode_toggle.music_warning_overlay.visible and mode_toggle.is_processing(), "Lower other music mode must show a pulsing warning overlay.")

	mode_toggle.set_imbalance_warning(false, -1)
	_check(not mode_toggle.music_warning_overlay.visible and not mode_toggle.is_processing(), "Clearing imbalance must hide the warning and stop the pulse.")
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
