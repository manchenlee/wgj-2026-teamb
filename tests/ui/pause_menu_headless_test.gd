extends SceneTree

const MAIN_SCENE := preload("res://scenes/Main.tscn")

var _failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	var menu: PauseMenu = main.pause_menu
	_assert(not menu.visible, "Pause menu should start hidden.")
	_assert(menu.get_parent() is CanvasLayer and menu.get_parent().layer > main.debug_overlay.layer,
		"Pause menu layer must draw above the debug overlay.")
	main._show_game()
	await process_frame
	var first_game: Control = main.current_screen
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await process_frame
	_assert(menu.visible and paused, "Escape did not pause gameplay and show the menu.")
	_assert(main.active_bgm_player.stream_paused, "Gameplay music continued while paused.")
	Input.parse_input_event(escape)
	await process_frame
	_assert(not menu.visible and not paused, "Escape did not resume gameplay.")
	_assert(not main.active_bgm_player.stream_paused, "Gameplay music stayed paused after resume.")
	menu.open()
	menu._title_button.pressed.emit()
	await process_frame
	_assert(not paused and not menu.visible, "Returning to title left the game paused.")
	_assert(main.current_screen != first_game, "Returning to title kept the gameplay screen.")
	_assert(main.current_screen_id == "title", "Title button did not return to the title screen.")
	_assert(main.current_bgm_key == "default", "Title music did not play after gameplay.")
	_assert(main.bgm_playback_positions["gameplay"] == 0.0,
		"Returning to title kept the previous gameplay music position.")
	main._show_opening()
	await process_frame
	var previous_bgm: AudioStreamPlayer = main.active_bgm_player
	_assert(main.current_bgm_key == "default", "Expected title music during opening.")
	previous_bgm.seek(5.0)
	menu.open()
	menu._title_button.pressed.emit()
	await process_frame
	_assert(main.current_screen_id == "title" and not paused, "Opening did not return to the unpaused title.")
	_assert(main.active_bgm_player != previous_bgm, "Title music did not restart.")
	_assert(main.active_bgm_player.playing and main.active_bgm_player.get_playback_position() < 1.0,
		"Title music did not start from the beginning.")
	main._show_credits()
	await process_frame
	previous_bgm = main.active_bgm_player
	previous_bgm.seek(5.0)
	main.current_screen.back_pressed.emit()
	await process_frame
	_assert(main.current_screen_id == "title" and main.active_bgm_player == previous_bgm,
		"Credits unexpectedly restarted title music.")
	_assert(main.active_bgm_player.playing and main.active_bgm_player.get_playback_position() >= 4.0,
		"Credits did not preserve title music playback.")
	main._show_ending("success")
	await create_timer(0.6).timeout
	main.current_screen.back_to_title_button.pressed.emit()
	await create_timer(0.65).timeout
	_assert(main.current_screen_id == "title" and main.current_bgm_key == "default",
		"Ending did not return to the title music.")
	_assert(main.active_bgm_player.playing and main.active_bgm_player.get_playback_position() < 2.0,
		"Ending did not start title music from the beginning.")
	main.queue_free()
	await process_frame
	if _failures.is_empty():
		print("Pause menu headless tests passed.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)

func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
