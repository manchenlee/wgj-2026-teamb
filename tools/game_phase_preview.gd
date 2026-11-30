extends SceneTree

const GAME_SCENE := preload("res://scenes/screens/GameScreen.tscn")

func _initialize() -> void:
	call_deferred("_start_preview")

func _start_preview() -> void:
	DisplayServer.window_set_title("Game Phase Size Review")
	var game := GAME_SCENE.instantiate()
	root.add_child(game)
	game.run_active = false
	game.spot_spawn_timer.stop()
	game.spot_manager.force_spawn_click_note()
	game.spot_manager.force_spawn_spot()
	game.spot_manager.force_spawn_rub_note()
	for note in game.spot_manager._active_spots:
		note.lifetime_timer.stop()
