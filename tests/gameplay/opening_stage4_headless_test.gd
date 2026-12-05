extends SceneTree

const OPENING_SCENE := preload("res://scenes/screens/OpeningScreen.tscn")
const MAIN_SCENE := preload("res://scenes/Main.tscn")
const Config := preload("res://scripts/gameplay/GameConfig.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _test_expression_inheritance()
	await _test_branches_and_tutorial_returns()
	await _test_skip_and_restart()
	await _test_english_safe_word_echo()
	if failures.is_empty():
		print("Stage 4 opening headless tests passed.")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)

func _test_expression_inheritance() -> void:
	var opening := OPENING_SCENE.instantiate()
	root.add_child(opening)
	await process_frame
	_advance_to(opening, "r18")
	_check(opening._current_expression == "neutral_talking", "Explicit opening expression was not applied.")
	opening._advance_script()
	_check(_step_id(opening) == "r19" and opening._current_expression == "neutral_talking", "Opening expression did not carry to the next dialogue.")
	var texture: Texture2D = opening._base_sprite.texture
	_check(texture != null and texture.resource_path.ends_with("/neutral_talking.tres"), "Inherited opening expression did not display its image.")
	_advance_to(opening, "r20")
	_check(opening._current_expression == "neutral", "Explicit opening expression did not replace the inherited expression.")
	opening.queue_free()
	await process_frame

func _test_branches_and_tutorial_returns() -> void:
	var opening := OPENING_SCENE.instantiate()
	root.add_child(opening)
	await process_frame
	_advance_to(opening, "r37")
	_check(_choice_labels(opening) == ["【進入教學】", "【安全詞設定】"], "First branch choices are incorrect.")
	var tutorial_requests := [0]
	opening.tutorial_requested.connect(func() -> void: tutorial_requests[0] += 1)
	_press_choice(opening, 0)
	_check(tutorial_requests[0] == 1 and _step_id(opening) == "r37", "Tutorial choice did not request the game interface.")
	_press_choice(opening, 1)
	_check(_step_id(opening) == "r45", "Safety-word choice did not begin setup dialogue.")
	opening.queue_free()
	await process_frame

	var resumed := OPENING_SCENE.instantiate()
	resumed.start_step_id = "r37"
	resumed.safe_word_completed = true
	root.add_child(resumed)
	await process_frame
	_check(_choice_labels(resumed) == ["【進入教學】", "【開始調音】"], "Second branch choices are incorrect.")
	var resumed_tutorial_requests := [0]
	resumed.tutorial_requested.connect(func() -> void: resumed_tutorial_requests[0] += 1)
	_press_choice(resumed, 0)
	_check(resumed_tutorial_requests[0] == 1 and _step_id(resumed) == "r37", "Second tutorial choice did not request the game interface.")
	_press_choice(resumed, 1)
	_check(_step_id(resumed) == "r63", "Start Game choice did not begin its dialogue.")
	resumed.queue_free()
	await process_frame
	var completed_dialogue := OPENING_SCENE.instantiate()
	completed_dialogue.start_step_id = "r37"
	completed_dialogue.safe_word_completed = true
	root.add_child(completed_dialogue)
	await process_frame
	completed_dialogue._play_fade_in_effect(1.0, 0.0, 1.0)
	var game_skips := [0]
	completed_dialogue.game_requested.connect(func() -> void: game_skips[0] += 1)
	completed_dialogue._on_skip_pressed()
	completed_dialogue._on_skip_pressed()
	completed_dialogue._advance_script()
	await create_timer(0.5).timeout
	_check(game_skips[0] == 1 and _step_id(completed_dialogue) == "r37", "Skip during completed-setup dialogue did not fade to game once or advanced stale dialogue.")
	completed_dialogue.queue_free()
	await process_frame

func _test_skip_and_restart() -> void:
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	main._show_opening()
	await create_timer(0.65).timeout
	var opening = main.current_screen
	_advance_to(opening, "r37")
	opening._play_fade_in_effect(1.0, 0.0, 1.0)
	opening._on_skip_pressed()
	opening._on_skip_pressed()
	_check(main.current_screen_id == "safe_word", "Skip during first tutorial did not route to setup.")
	await create_timer(0.65).timeout
	_check(main.current_screen_id == "safe_word", "Duplicate Skip caused a second transition.")
	var setup = main.current_screen
	_check(setup.safe_word_input.text == Config.SAFE_WORD_DEFAULT, "Safety-word setup did not show the default word.")
	_check(setup.safe_word_input.get_selected_text() == Config.SAFE_WORD_DEFAULT, "Default safety word was not selected for replacement.")
	setup.safe_word_input.text = "測試安全詞"
	setup._on_continue_pressed()
	setup._on_continue_pressed()
	_check(main.safe_word_completed and main.current_safe_word == "測試安全詞", "Setup did not store completion and the chosen word.")
	await create_timer(0.65).timeout
	_check(main.current_screen_id == "opening" and _step_id(main.current_screen) == "r58", "Setup did not resume its dialogue.")
	_check(main.current_screen.dialogue_label.text == "那「測試安全詞」就是我們的安全詞了。", "Post-setup dialogue did not repeat the chosen safety word.")
	opening = main.current_screen
	opening._play_fade_in_effect(1.0, 0.0, 1.0)
	opening._on_skip_pressed()
	opening._on_skip_pressed()
	await create_timer(0.5).timeout
	_check(main.current_screen_id == "game", "Skip during post-setup dialogue did not enter gameplay.")
	await create_timer(0.65).timeout
	_check(main.current_screen.safe_word == "測試安全詞", "Skip did not preserve the chosen safety word.")
	_check(main.current_screen.psychological_dialogue_controller._format_text("{safe_word}") == "測試安全詞", "Gameplay dialogue did not use the chosen safety word.")
	main._show_ending("success")
	await create_timer(0.65).timeout
	main.current_screen.restart_button.pressed.emit()
	await create_timer(0.65).timeout
	_check(main.current_screen_id == "game" and main.current_screen.safe_word == "測試安全詞", "Restart did not preserve the completed setup.")
	main._show_ending("success")
	await create_timer(0.65).timeout
	main.current_screen.back_to_title_button.pressed.emit()
	await create_timer(0.65).timeout
	_check(not main.safe_word_completed and main.current_safe_word == Config.SAFE_WORD_DEFAULT, "Returning to title did not reset opening state.")
	main._show_opening()
	await create_timer(0.65).timeout
	_check(not main.current_screen.safe_word_completed, "New opening inherited completed setup.")
	main.current_screen._on_skip_pressed()
	await create_timer(0.65).timeout
	_check(main.current_screen_id == "safe_word", "Skip before setup after restart did not open setup.")
	_check(main.current_screen.get_node_or_null("SkipButton") == null, "Safety-word setup still has a Skip button.")
	main.current_screen.continue_button.pressed.emit()
	await create_timer(0.65).timeout
	_check(main.current_safe_word == Config.SAFE_WORD_DEFAULT and main.safe_word_completed, "Default safety-word confirmation lost the default word.")
	main.queue_free()
	await process_frame

func _test_english_safe_word_echo() -> void:
	var previous_locale := LocaleService.current_locale()
	LocaleService.set_locale(LocaleService.ENGLISH)
	var opening := OPENING_SCENE.instantiate()
	opening.start_step_id = "r58"
	opening.safe_word_completed = true
	opening.safe_word = "Blue sky"
	root.add_child(opening)
	await process_frame
	_check(opening.dialogue_label.text == "Then \"Blue sky\" is our safe word.", "English post-setup dialogue did not repeat the chosen safety word.")
	opening.queue_free()
	await process_frame
	LocaleService.set_locale(previous_locale)

func _advance_to(opening: Control, step_id: String) -> void:
	for index in range(60):
		if _step_id(opening) == step_id:
			return
		opening._advance_script()
	_check(false, "Opening did not reach %s." % step_id)

func _step_id(opening: Control) -> String:
	return str(opening._entries[opening._current_entry_index].id)

func _choice_labels(opening: Control) -> Array[String]:
	var labels: Array[String] = []
	for button in opening._choice_buttons.get_children():
		if not button.is_queued_for_deletion():
			labels.append((button.get_node("Label") as Label).text)
	return labels

func _press_choice(opening: Control, index: int) -> void:
	if opening.dialogue_bubble.is_streaming():
		opening.dialogue_bubble.finish_dialogue_stream()
	(opening._choice_buttons.get_child(index) as TextureButton).pressed.emit()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
