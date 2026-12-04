extends SceneTree

const OPENING_SCENE := preload("res://scenes/screens/OpeningScreen.tscn")
const ENDING_SCENE := preload("res://scenes/screens/EndingScreen.tscn")

var _failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var opening := OPENING_SCENE.instantiate()
	opening.set_dialogue_steps([
		{"id": "first", "speaker": "", "text": "first"},
		{"id": "second", "speaker": "", "text": "second"},
	], "")
	root.add_child(opening)
	await process_frame
	var initial_bubble_visibility: bool = opening.dialogue_bubble.visible
	opening._input(_key(KEY_H))
	_check(opening._ui_hidden and not opening._dialogue_ui.visible and not opening._skip_button_root.visible,
		"Opening UI did not hide.")
	_check(opening._ui_hint.text == "H: Show UI", "Opening hint did not update.")
	var entry_index: int = opening._current_entry_index
	opening.advance_input_handled()
	opening._unhandled_input(_key(KEY_ENTER))
	opening._input(_mouse_click())
	opening._on_skip_pressed()
	_check(opening._current_entry_index == entry_index and not opening._transition_requested,
		"Opening advanced or navigated while its UI was hidden.")
	opening._input(_key(KEY_H))
	_check(not opening._ui_hidden and opening._dialogue_ui.visible and opening._skip_button_root.visible,
		"Opening UI did not restore.")
	_check(opening.dialogue_bubble.visible == initial_bubble_visibility,
		"Opening dialogue visibility changed during the toggle.")
	opening.queue_free()
	await process_frame

	var ending := ENDING_SCENE.instantiate()
	root.add_child(ending)
	await process_frame
	var restarts := [0]
	ending.restart_pressed.connect(func() -> void: restarts[0] += 1)
	ending._input(_key(KEY_H))
	_check(ending._ui_hidden and not ending._outer_margin.visible and not ending._chapter_title.visible
		and not ending._feedback_survey.visible and ending._background.visible,
		"Ending UI did not hide while preserving the CG.")
	ending.restart_button.pressed.emit()
	_check(restarts[0] == 0, "Ending navigated while its UI was hidden.")
	ending._input(_key(KEY_H))
	_check(not ending._ui_hidden and ending._outer_margin.visible and ending._chapter_title.visible
		and ending._feedback_survey.visible, "Ending UI did not restore.")
	ending.restart_button.pressed.emit()
	_check(restarts[0] == 1, "Ending navigation did not restore.")
	await create_timer(2.4).timeout
	_check(ending._ui_hint.modulate.a < 0.01, "UI hint did not fade out.")
	ending._input(_key(KEY_H))
	ending.queue_free()
	await process_frame
	var new_ending := ENDING_SCENE.instantiate()
	root.add_child(new_ending)
	await process_frame
	_check(not new_ending._ui_hidden and new_ending._chapter_title.visible,
		"UI visibility did not reset on a new scene.")
	new_ending.queue_free()
	await process_frame

	if _failures.is_empty():
		print("UI visibility toggle headless tests passed.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)

func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event

func _mouse_click() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
