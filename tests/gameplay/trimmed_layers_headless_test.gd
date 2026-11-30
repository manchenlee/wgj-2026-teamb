extends SceneTree

const MANIFEST_PATH := "res://assets/art/trimmed_manifest.json"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var manifest := JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH)) as Dictionary
	_check(manifest.size() == 92, "Expected 92 migrated textures.")
	for cropped_path in manifest:
		var record: Dictionary = manifest[cropped_path]
		var atlas := load(String(record["atlas"])) as AtlasTexture
		_check(atlas != null, "Missing AtlasTexture: %s" % record["atlas"])
		if atlas == null:
			continue
		var original_size := Vector2i(record["original_size"][0], record["original_size"][1])
		var offset := Vector2i(record["offset"][0], record["offset"][1])
		var crop_size := Vector2i(record["crop_size"][0], record["crop_size"][1])
		_check(Vector2i(atlas.get_size()) == original_size, "Logical size changed: %s" % cropped_path)
		_check(Vector2i(atlas.atlas.get_size()) == crop_size, "Crop size changed: %s" % cropped_path)
		_check(atlas.region == Rect2(Vector2.ZERO, crop_size), "Region changed: %s" % cropped_path)
		_check(atlas.margin == Rect2(offset, original_size - crop_size), "Margin changed: %s" % cropped_path)
		_check(FileAccess.file_exists(String(record["source"])), "Archived original missing: %s" % cropped_path)
	if _failures.is_empty():
		print("Trimmed texture resources passed: 92 atlases.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
