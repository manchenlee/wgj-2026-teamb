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
	var toggle_rect: Rect2 = overlay._local_rect(game.interaction_mode_toggle)
	assert(toggle_rect.size.x > 0.0)
	assert(not game.run_active)
	assert(game.interaction_mode == game.InteractionMode.PHYSIOLOGICAL)
	for step in range(1, 4):
		overlay._advance()
		await process_frame
		assert(overlay._step == step)
		if step == 2:
			assert(overlay._sample_notes.size() == 3)
			for note in overlay._sample_notes:
				assert(note.scale == Vector2.ONE)
				assert(note.lifetime_timer.is_stopped())
	assert(game.interaction_mode == game.InteractionMode.PSYCHOLOGICAL)
	assert(game.dialogue_panel.visible)
	assert(game.dialogue_panel.current_speech_bubble.visible)
	var bubble_rect: Rect2 = overlay._local_rect(game.dialogue_panel.current_speech_bubble)
	assert(bubble_rect.size.x > 0.0)
	var completed := [false]
	game.tutorial_finished.connect(func() -> void: completed[0] = true)
	overlay._advance()
	assert(completed[0])
	game.queue_free()
	await process_frame
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	main._show_opening()
	main._show_tutorial()
	await create_timer(0.75).timeout
	assert(main.current_screen_id == "tutorial")
	assert(main.current_screen.tutorial_mode)
	main._return_from_tutorial()
	await create_timer(0.75).timeout
	assert(main.current_screen_id == "opening")
	assert(main.current_screen._current_step_id() == "r37")
	assert(main.current_screen._choice_buttons.get_child_count() == 2)
	main.queue_free()
	quit(0)
