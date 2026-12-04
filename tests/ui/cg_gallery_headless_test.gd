extends SceneTree

const ENDING_SCENE := preload("res://scenes/screens/EndingScreen.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ending := ENDING_SCENE.instantiate()
	root.add_child(ending)
	await process_frame
	var gallery_button: Button = ending.get_node("ChapterTitle/RestartButtons/GalleryButton/Button")
	_check(gallery_button.visible, "Gallery button is visible on ending screen")
	gallery_button.pressed.emit()
	await process_frame
	var gallery: Control = ending.get_node("CgGalleryScreen")
	var grid: GridContainer = gallery.get_node("Frame/Layout/GridPanel/Scroll/GridMargin/ThumbnailGrid")
	_check(grid.get_child_count() == 4, "Four ending CG thumbnails")
	for card in grid.get_children():
		_check((card.get_node("Content/PreviewArea/Preview") as TextureRect).texture != null, "Ending thumbnail rendered")
		(card.get_node("OpenButton") as Button).pressed.emit()
		_check((gallery.get_node("Viewer/FullImage") as TextureRect).texture.get_size() == Vector2(1440, 1024), "Full ending CG loaded")
		var list_back: Button = gallery.get_node("Frame/Layout/Header/BackButton")
		var viewer_back: Button = gallery.get_node("Viewer/CloseViewerButton")
		_check(list_back.get_global_rect() == viewer_back.get_global_rect(), "Return buttons share position and size")
		(gallery.get_node("Viewer/CloseViewerButton") as Button).pressed.emit()
		_check((gallery.get_node("Viewer/FullImage") as TextureRect).texture == null, "Full image released")
	(gallery.get_node("Frame/Layout/Categories/CharactersButton") as Button).pressed.emit()
	_check(grid.get_child_count() == 5, "One entry per character pose")
	var entries: Array = gallery.get("_character_entries")
	var expression_count := 0
	for card in grid.get_children():
		_check((card.get_node("Content/PreviewArea/Preview") as TextureRect).texture != null, "Character thumbnail rendered")
		(card.get_node("OpenButton") as Button).pressed.emit()
		_check((gallery.get_node("Viewer/FullImage") as TextureRect).texture.get_size().x > 0, "Full character image loaded")
		var entry: Dictionary = entries[card.get_index()]
		var expressions: Array = entry["expressions"]
		expression_count += expressions.size()
		var tail: TextureRect = gallery.get_node("Viewer/FullTail")
		_check(tail.visible == (entry["pose"] != "opening"), "Tail layer matches pose")
		if tail.visible:
			_check(String(entry["tail_path"]).ends_with("/tail_1.tres"), "Always uses tail_1")
			_check(tail.texture.get_size() == Vector2(1440, 1024), "tail_1 aligned with base canvas")
		var cycle_button: Button = gallery.get_node("Viewer/ImageClickButton")
		_check(cycle_button.visible, "Character image can be clicked")
		for index in range(expressions.size()):
			cycle_button.pressed.emit()
			_check((gallery.get_node("Viewer/FullImage") as TextureRect).texture != null, "Expression loaded")
		_check((gallery.get_node("Viewer/ViewerCaption") as Label).text.ends_with("(1/%d)" % expressions.size()), "Expression cycle loops")
		(gallery.get_node("Viewer/CloseViewerButton") as Button).pressed.emit()
	_check(expression_count == 44, "All 44 facial expression assets are reachable")
	(grid.get_child(0).get_node("OpenButton") as Button).pressed.emit()
	_check((gallery.get_node("Viewer/ViewerCaption") as Label).text.ends_with("(1/5)"), "Pose can be reopened")
	(gallery.get_node("Viewer/CloseViewerButton") as Button).pressed.emit()
	(gallery.get_node("Frame/Layout/Header/BackButton") as Button).pressed.emit()
	await process_frame
	_check(not is_instance_valid(ending.get_node_or_null("CgGalleryScreen")), "Returned to original ending")
	ending.queue_free()
	print("CG gallery integration passed")
	quit()

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	push_error(message)
	quit(1)
