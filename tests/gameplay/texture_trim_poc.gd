extends Control

const MANIFEST_PATH := "res://assets/art/trimmed_manifest.json"
const SOURCES := [
	"res://assets/art/character/sitting/tail_1.png",
	"res://assets/art/tentacles/sitting/part_1_1.png",
	"res://assets/art/tentacles/sitting/part_1_2.png",
	"res://assets/art/tentacles/sitting/part_1_3.png",
	"res://assets/art/character/normal_violin.png",
	"res://assets/art/character/opening/look_away.png",
	"res://assets/art/character/opening/neutral.png",
	"res://assets/art/character/opening/neutral_talking.png",
	"res://assets/art/character/opening/surprised_highlight.png",
	"res://assets/art/character/opening/surprised_no_highlight.png",
	"res://assets/art/ui/gameplay/img_dialogue.png",
	"res://assets/art/ui/screens/btn.png",
	"res://assets/art/ui/screens/btn_skip.png",
]

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var manifest := JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH)) as Dictionary
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 720)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var layer := TextureRect.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_SCALE
	viewport.add_child(layer)

	for source_path in SOURCES:
		var record: Dictionary = manifest.get(source_path, {})
		_check(not record.is_empty(), "Missing metadata: %s" % source_path)
		if record.is_empty():
			continue
		var source_image := Image.load_from_file(ProjectSettings.globalize_path(String(record["source"])))
		var source := ImageTexture.create_from_image(source_image)
		var crop_image := Image.load_from_file(ProjectSettings.globalize_path(String(record["cropped"])))
		var crop_for_comparison := ImageTexture.create_from_image(crop_image)
		var atlas := load(String(record["atlas"])) as AtlasTexture
		_check(source != null and atlas != null, "Missing texture: %s" % source_path)
		if source == null or atlas == null:
			continue
		var original_size := Vector2i(record["original_size"][0], record["original_size"][1])
		var offset := Vector2i(record["offset"][0], record["offset"][1])
		var crop_size := Vector2i(record["crop_size"][0], record["crop_size"][1])
		_check(Vector2i(atlas.get_size()) == original_size, "Wrong logical size: %s" % source_path)
		_check(Vector2i(atlas.atlas.get_size()) == crop_size, "Wrong crop size: %s" % source_path)
		_check(atlas.region == Rect2(Vector2.ZERO, crop_size), "Wrong region: %s" % source_path)
		_check(atlas.margin == Rect2(offset, original_size - crop_size), "Wrong margin: %s" % source_path)
		var comparison_atlas := AtlasTexture.new()
		comparison_atlas.atlas = crop_for_comparison
		comparison_atlas.region = atlas.region
		comparison_atlas.margin = atlas.margin

		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if source_path.contains("/tentacles/") else TextureRect.STRETCH_SCALE
		for filter_mode in [CanvasItem.TEXTURE_FILTER_NEAREST, CanvasItem.TEXTURE_FILTER_LINEAR]:
			layer.texture_filter = filter_mode
			layer.texture = source
			await RenderingServer.frame_post_draw
			var expected := viewport.get_texture().get_image()
			layer.texture = comparison_atlas
			await RenderingServer.frame_post_draw
			var actual := viewport.get_texture().get_image()
			var difference := _difference_summary(expected, actual)
			var allowed_channels := 0 if filter_mode == CanvasItem.TEXTURE_FILTER_NEAREST else 12000
			var allowed_delta := 0 if filter_mode == CanvasItem.TEXTURE_FILTER_NEAREST else 3
			_check(difference["channels"] <= allowed_channels and difference["max_delta"] <= allowed_delta,
				"Rendered pixels/alignment differ: %s, filter %d, %s" % [source_path, filter_mode, difference])
			if difference["channels"] > 0:
				print("Linear filter variance: %s, %s" % [source_path, difference])
		print("Atlas PoC frame validated: %s" % source_path)

	viewport.queue_free()
	if _failures.is_empty():
		print("Texture trim render check passed: 9 additional textures, 1 tail layer, 3 animation frames.")
		get_tree().quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)


func _difference_summary(first: Image, second: Image) -> Dictionary:
	if first == null or second == null or first.get_size() != second.get_size():
		return {"channels": 2147483647, "max_delta": 255}
	first.convert(Image.FORMAT_RGBA8)
	second.convert(Image.FORMAT_RGBA8)
	var a := first.get_data()
	var b := second.get_data()
	var count := 0
	var maximum := 0
	for index in range(a.size()):
		var delta := absi(int(a[index]) - int(b[index]))
		if delta > 0:
			count += 1
			maximum = maxi(maximum, delta)
	return {"channels": count, "max_delta": maximum}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
