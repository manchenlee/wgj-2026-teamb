extends SceneTree

const GAME_SCENE := preload("res://scenes/screens/GameScreen.tscn")
const MAIN_SCENE := preload("res://scenes/Main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := GAME_SCENE.instantiate()
	game.tutorial_mode = true
	root.add_child(game)
	await process_frame
	var overlay := game.get_node_or_null("TutorialOverlay") as TutorialOverlay
	assert(overlay != null)
	assert(game.tutorial_character.visible)
	assert(not game.background_anchor.visible)
	assert(game.tutorial_character.texture.resource_path == "res://assets/art/character/opening/neutral.tres")
	assert(overlay._tutorial_steps.size() == TutorialOverlay.STEP_COUNT)
	assert(overlay._heading.text == "生心理切換")
	var toggle_rect: Rect2 = overlay._local_rect(game.interaction_mode_toggle)
	assert(toggle_rect.size.x > 0.0)
	_assert_card_clearance(overlay)
	assert(not game.run_active)
	assert(game.interaction_mode == game.InteractionMode.PHYSIOLOGICAL)
	assert(not overlay._previous_button.visible)
	assert(overlay._previous_button.size == Vector2(160, 68))
	assert(overlay._next_button.size == Vector2(160, 68))
	assert(overlay._next_button.position.x - (overlay._previous_button.position.x + overlay._previous_button.size.x) == 12.0)
	assert(absf(overlay._navigation.position.y - (overlay._card.position.y + overlay._card.size.y + overlay.navigation_top_gap)) < 1.0)
	assert(overlay._skip_button.get_node("SkipLabel").text == "Skip")
	var initial_next_position: Vector2 = overlay._next_button.global_position
	var original_mode: int = game.interaction_mode
	var original_dialogue_visible: bool = game.dialogue_panel.visible
	var toggle_click := InputEventMouseButton.new()
	toggle_click.button_index = MOUSE_BUTTON_LEFT
	toggle_click.pressed = true
	toggle_click.position = game.interaction_mode_toggle.toggle_button.get_global_rect().get_center()
	root.get_viewport().push_input(toggle_click, true)
	toggle_click.pressed = false
	root.get_viewport().push_input(toggle_click, true)
	await process_frame
	assert(game.interaction_mode == original_mode)
	assert(game.dialogue_panel.visible == original_dialogue_visible)
	assert(game.interaction_mode_toggle.get_interaction_mode() == game.InteractionMode.PSYCHOLOGICAL)
	var q_event := InputEventKey.new()
	q_event.keycode = KEY_Q
	q_event.pressed = true
	root.get_viewport().push_input(q_event, true)
	await process_frame
	assert(game.interaction_mode_toggle.get_interaction_mode() == game.InteractionMode.PHYSIOLOGICAL)
	assert(game.interaction_mode == original_mode)
	for step in range(1, 4):
		overlay._advance()
		if step == 3:
			await create_timer(TutorialOverlay.STEP_MOVE_DURATION * 0.5).timeout
			assert(absf(overlay._navigation.position.y - (overlay._card.position.y + overlay._card.size.y + overlay.navigation_top_gap)) < 1.0)
			assert(absf(overlay._navigation.position.x + overlay._navigation.size.x + overlay.navigation_right_inset - (overlay._card.position.x + overlay._card.size.x)) < 1.0)
		await _wait_for_transition(overlay)
		assert(overlay._step == step)
		assert(overlay._previous_button.visible)
		assert(not overlay._transitioning)
		_assert_card_clearance(overlay)
		assert(absf(overlay._card.position.x + overlay._card.size.x - overlay._spotlight_rect().end.x) < 1.0)
		if step == 1:
			assert(overlay._heading.text == "調音")
			assert(overlay._sample_notes.size() == 3)
			assert((overlay._sample_notes[1] as SlideNote).checkpoints.size() == game.active_phase_config.spot_required_checkpoint_count + 1)
			for note in overlay._sample_notes:
				assert(note.scale == Vector2.ONE)
				assert(note.pivot_offset.distance_to(note.size * 0.5) < 0.01)
				assert(not note.lifetime_timer.is_stopped())
				assert(note.mouse_filter == Control.MOUSE_FILTER_STOP if note is ClickNote else note.mouse_filter == Control.MOUSE_FILTER_IGNORE)
				if note is SlideNote or note is RubNote:
					assert(note.is_processing_input())
			var click := overlay._sample_notes[0] as ClickNote
			assert(click.spot_lifetime == game.active_phase_config.click_note_lifetime)
			assert(overlay._sample_notes[1].spot_lifetime == game.active_phase_config.slide_checkpoint_time_limit)
			assert(overlay._sample_notes[2].spot_lifetime == game.active_phase_config.rub_note_lifetime)
			assert(click.target_radius == (overlay._sample_notes[1] as SlideNote).checkpoint_radius)
			var visual_rect: Rect2 = overlay._note_visual_rect(click)
			assert(visual_rect.size == Vector2(104, 104))
			var old_click := click
			var click_position := old_click.position
			var click_event := InputEventMouseButton.new()
			click_event.button_index = MOUSE_BUTTON_LEFT
			click_event.pressed = true
			click_event.position = click.global_position + click.target_center
			root.get_viewport().push_input(click_event, true)
			await process_frame
			assert(old_click._resolved)
			await create_timer(0.35).timeout
			assert(not is_instance_valid(overlay._sample_notes[0]))
			await create_timer(TutorialOverlay.SAMPLE_RESPAWN_DELAY).timeout
			assert(is_instance_valid(overlay._sample_notes[0]))
			assert(overlay._sample_notes[0].position == click_position)
			assert(not overlay._sample_notes[0].lifetime_timer.is_stopped())
			var old_slide := overlay._sample_notes[1]
			var slide_position := old_slide.position
			old_slide.lifetime_timer.start(0.05)
			await create_timer(0.4).timeout
			assert(not is_instance_valid(overlay._sample_notes[1]))
			await create_timer(TutorialOverlay.SAMPLE_RESPAWN_DELAY).timeout
			assert(is_instance_valid(overlay._sample_notes[1]))
			assert(overlay._sample_notes[1].position == slide_position)
		if step == 2:
			assert(overlay._heading.text == "對話")
			assert(game.interaction_mode == game.InteractionMode.PSYCHOLOGICAL)
			assert(game.dialogue_panel.visible)
			assert(game.dialogue_panel.current_speech_bubble.visible)
			assert(game.dialogue_panel.get_dialogue_history().back().line == str(overlay._tutorial_steps[2]["sample_dialogue"]))
			assert(game.choice_panel._choice_data.size() == 2)
			assert(game.psychological_dialogue_controller.get_current_line().is_empty())
			var bubble_rect: Rect2 = overlay._local_rect(game.dialogue_panel.current_speech_bubble)
			assert(bubble_rect.size.x > 0.0)
			var bad_index := 0 if game.choice_panel._choice_data[0]["id"] == "bad" else 1
			var bad_button: TextureButton = game.choice_panel.choice_button_1 if bad_index == 0 else game.choice_panel.choice_button_2
			var choice_click := InputEventMouseButton.new()
			choice_click.button_index = MOUSE_BUTTON_LEFT
			choice_click.pressed = true
			choice_click.position = bad_button.get_global_rect().get_center()
			root.get_viewport().push_input(choice_click, true)
			choice_click.pressed = false
			root.get_viewport().push_input(choice_click, true)
			await process_frame
			assert(not game.dialogue_panel.visible)
			assert(not game.choice_panel.visible)
			assert(game.failure_flash.visible)
			await create_timer(TutorialOverlay.SAMPLE_RESPAWN_DELAY * 0.5).timeout
			assert(not game.dialogue_panel.visible)
			assert(not game.choice_panel.visible)
			await create_timer(TutorialOverlay.SAMPLE_RESPAWN_DELAY * 0.6).timeout
			assert(game.dialogue_panel.visible)
			assert(game.choice_panel.visible)
			assert(game.dialogue_panel.get_dialogue_history().back().line == str(overlay._tutorial_steps[2]["sample_dialogue"]))
			assert(game.choice_panel._choice_data.size() == 2)
			game.choice_panel.emit_choice_by_index(bad_index)
			assert(not game.dialogue_panel.visible)
		if step == 3:
			assert(overlay._heading.text == "分數條")
			assert(overlay._next_button.text == "回到故事")
			assert(game.interaction_mode == game.InteractionMode.PSYCHOLOGICAL)
			assert(not game.dialogue_panel.visible)
			assert(game.choice_panel._choice_data.is_empty())
			await create_timer(TutorialOverlay.SAMPLE_RESPAWN_DELAY).timeout
			assert(not game.dialogue_panel.visible)
	for step in [2, 1, 0]:
		overlay._previous_button.pressed.emit()
		await _wait_for_transition(overlay)
		assert(overlay._step == step)
		assert(not overlay._transitioning)
		_assert_card_clearance(overlay)
		if step == 2:
			assert(game.interaction_mode == game.InteractionMode.PSYCHOLOGICAL)
			assert(game.dialogue_panel.visible)
			assert(game.choice_panel._choice_data.size() == 2)
		elif step == 1:
			assert(overlay._sample_notes.size() == 3)
			assert(not game.dialogue_panel.visible)
		else:
			assert(not overlay._previous_button.visible)
			assert(overlay._next_button.global_position.distance_to(initial_next_position) < 1.0)
	for step in range(1, 4):
		overlay._advance()
		await _wait_for_transition(overlay)
	var completed := [false]
	game.tutorial_finished.connect(func() -> void: completed[0] = true)
	overlay._advance()
	assert(completed[0])
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	game.queue_free()
	await process_frame
	main._show_opening()
	var opening_before_tutorial: Control = main.current_screen
	main._show_tutorial()
	assert(not opening_before_tutorial.visible)
	assert(not main.screen_transition_overlay.visible)
	assert(main.current_screen_id == "tutorial")
	assert(main.current_screen.tutorial_mode)
	assert(main.current_screen.get_node("TutorialOverlay") != null)
	var opening_skip_rect: Rect2 = opening_before_tutorial.get_node("SkipButtonRoot").get_global_rect()
	var tutorial_skip_rect: Rect2 = main.current_screen.get_node("TutorialOverlay/SkipButton").get_global_rect()
	assert(opening_skip_rect.position.distance_to(tutorial_skip_rect.position) < 1.0)
	assert(opening_skip_rect.size.distance_to(tutorial_skip_rect.size) < 1.0)
	main._return_from_tutorial()
	assert(not main.screen_transition_overlay.visible)
	assert(main.current_screen_id == "opening")
	assert(main.current_screen._current_step_id() == "r45")
	main.current_screen.dialogue_bubble.finish_dialogue_stream()
	main.safe_word_completed = true
	main._show_tutorial()
	var game_before_story: Control = main.current_screen
	main._return_from_tutorial()
	assert(not game_before_story.visible)
	assert(not main.screen_transition_overlay.visible)
	assert(main.current_screen_id == "opening")
	assert(main.current_screen._current_step_id() == "r63")
	main._show_tutorial()
	var skip_overlay := main.current_screen.get_node("TutorialOverlay") as TutorialOverlay
	skip_overlay._skip_button.get_node("Button").pressed.emit()
	assert(main.current_screen_id == "opening")
	assert(main.current_screen._current_step_id() == "r63")
	main.queue_free()
	await process_frame
	LocaleService.set_locale(LocaleService.ENGLISH)
	var english_game := GAME_SCENE.instantiate()
	english_game.tutorial_mode = true
	root.add_child(english_game)
	await process_frame
	var english_overlay := english_game.get_node("TutorialOverlay") as TutorialOverlay
	for step in range(1, 4):
		english_overlay._advance()
		for frame in range(10):
			if english_overlay._step_tween != null:
				break
			await process_frame
		var tween := english_overlay._step_tween
		assert(tween != null)
		await process_frame
		assert(english_overlay._step_tween == tween)
		await _wait_for_transition(english_overlay)
		assert(english_overlay._step == step)
		_assert_card_clearance(english_overlay)
		if step == 1:
			assert(english_overlay._body.scroll_active)
			assert(english_overlay._body.mouse_filter == Control.MOUSE_FILTER_STOP)
			assert(english_overlay._body.text.contains("The shrinking ring is a time limit"))
		if step == 2:
			assert(english_game.dialogue_panel.get_dialogue_history().back().line == "The resonance in my chest feels muffled... Are my strings too tight?")
			var hearts_before: int = english_game.character_area.prompt_layer.get_child_count()
			var good_index := 0 if english_game.choice_panel._choice_data[0]["id"] == "good" else 1
			english_game.choice_panel.emit_choice_by_index(good_index)
			assert(english_game.character_area.prompt_layer.get_child_count() > hearts_before)
			assert(not english_game.dialogue_panel.visible)
	english_game.queue_free()
	LocaleService.set_locale(LocaleService.CHINESE)
	print("Tutorial flow headless tests passed.")
	quit(0)

func _assert_card_clearance(overlay: TutorialOverlay) -> void:
	var card_rect := Rect2(overlay._card.position, Vector2(overlay._card.size.x, overlay._card.size.y + overlay.navigation_top_gap + overlay._next_button.size.y))
	var target := overlay._card_position_for_hole(overlay._spotlight_rect(), overlay._card.size.x, card_rect.size.y)
	assert(absf(overlay._navigation.position.y - (overlay._card.position.y + overlay._card.size.y + overlay.navigation_top_gap)) < 1.0)
	assert(card_rect.position.distance_to(target) < 1.0)
	assert(not card_rect.intersects(overlay._spotlight_rect().grow(TutorialOverlay.CARD_HOLE_MARGIN - 1.0)))

func _wait_for_transition(overlay: TutorialOverlay) -> void:
	for frame in range(180):
		if not overlay._transitioning:
			return
		await process_frame
	assert(false, "Tutorial step transition did not finish")
