extends Control

const THUMBNAIL_SCENE := preload("res://scenes/components/CgGalleryThumbnail.tscn")
const PoseProfile := preload("res://data/character_profiles/pose_character_profile.gd")
const THUMBNAIL_SIZE := Vector2(320, 228)
const CHARACTER_STATES := [
	"default", "neutral", "neutral_talking", "positive", "psychological_positive",
	"negative", "look_away", "smile", "surprised_highlight", "surprised_no_highlight",
]
const OPENING_STATES := [
	"neutral", "neutral_talking", "look_away", "surprised_highlight", "surprised_no_highlight",
]
const POSE_NAMES := {
	"opening": ["前導", "Opening"],
	"sitting": ["坐姿", "Sitting"],
	"standing": ["站姿", "Standing"],
	"prone": ["俯臥", "Prone"],
	"lying": ["仰臥", "Lying"],
}
const EXPRESSION_NAMES := {
	"default": ["初始", "Default"],
	"neutral": ["無表情", "Neutral"],
	"neutral_talking": ["說話", "Talking"],
	"positive": ["生理開心", "Physical joy"],
	"psychological_positive": ["心理開心", "Emotional joy"],
	"negative": ["生氣", "Angry"],
	"look_away": ["別開眼", "Looking away"],
	"smile": ["微笑", "Smile"],
	"surprised_highlight": ["驚訝（有高光）", "Surprised (bright)"],
	"surprised_no_highlight": ["驚訝（無高光）", "Surprised (dim)"],
}

signal back_pressed

@onready var _endings_button: Button = $Frame/Layout/Categories/EndingsButton
@onready var _characters_button: Button = $Frame/Layout/Categories/CharactersButton
@onready var _back_button: Button = $Frame/Layout/Header/BackButton
@onready var _count_label: Label = $Frame/Layout/Categories/CountLabel
@onready var _scroll: ScrollContainer = $Frame/Layout/GridPanel/Scroll
@onready var _grid: GridContainer = $Frame/Layout/GridPanel/Scroll/GridMargin/ThumbnailGrid
@onready var _viewer: Control = $Viewer
@onready var _full_image: TextureRect = $Viewer/FullImage
@onready var _full_tail: TextureRect = $Viewer/FullTail
@onready var _image_click_button: Button = $Viewer/ImageClickButton
@onready var _cycle_hint: Label = $Viewer/CycleHint
@onready var _viewer_caption: Label = $Viewer/ViewerCaption
@onready var _close_viewer_button: Button = $Viewer/CloseViewerButton

var _ending_entries: Array[Dictionary] = []
var _character_entries: Array[Dictionary] = []
var _current_entry: Dictionary = {}
var _expression_index := 0
var _thumbnail_cache: Dictionary = {}

func _ready() -> void:
	if _is_english():
		$Frame/Layout/Header/Title.text = "CG Gallery"
		_back_button.text = "Back to Ending"
		_endings_button.text = "Ending CGs"
		_characters_button.text = "Character Variants"
		_close_viewer_button.text = "Back to Thumbnails"
		_cycle_hint.text = "Click image to change expression"
	_build_catalog()
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	_endings_button.pressed.connect(func() -> void: _show_category("endings"))
	_characters_button.pressed.connect(func() -> void: _show_category("characters"))
	_close_viewer_button.pressed.connect(_close_viewer)
	_image_click_button.pressed.connect(_advance_expression)
	_show_category("endings")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _viewer.visible:
			_close_viewer()
		else:
			back_pressed.emit()
		get_viewport().set_input_as_handled()

func _build_catalog() -> void:
	for index in range(1, 5):
		var number := "%02d" % index
		_ending_entries.append({
			"path": "res://assets/art/screens/ending/end%s.png" % number,
			"caption": "結局 %d" % index if not _is_english() else "Ending %d" % index,
		})
	_add_character_pose("opening", OPENING_STATES, "")
	for phase in range(1, 5):
		var profile: PhaseCharacterProfile = PoseProfile.new(phase)
		var tail_path := ""
		for path in profile.get_tail_frame_paths():
			if path.ends_with("/tail_1.tres"):
				tail_path = path
				break
		_add_character_pose(profile.pose_name, CHARACTER_STATES, tail_path)

func _add_character_pose(pose: String, states: Array, tail_path: String) -> void:
	var expressions: Array[Dictionary] = []
	var language_index := 1 if _is_english() else 0
	for state_variant in states:
		var state := String(state_variant)
		var path := "res://assets/art/character/%s/%s.png" % [pose, state]
		if not ResourceLoader.exists(path):
			continue
		var expression_label: Array = EXPRESSION_NAMES[state]
		expressions.append({
			"path": path,
			"name": expression_label[language_index],
		})
	if expressions.is_empty():
		return
	var pose_label: Array = POSE_NAMES[pose]
	_character_entries.append({
		"pose": pose,
		"tail_path": tail_path,
		"expressions": expressions,
		"caption": pose_label[language_index],
	})

func _show_category(category: String) -> void:
	_close_viewer()
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var entries := _ending_entries if category == "endings" else _character_entries
	for entry in entries:
		var card := THUMBNAIL_SCENE.instantiate()
		_grid.add_child(card)
		card.get_node("Content/Caption").text = String(entry["caption"])
		card.get_node("Content/PreviewArea/Preview").texture = _get_thumbnail(entry)
		card.get_node("OpenButton").pressed.connect(_open_entry.bind(entry))
	_count_label.text = "%d %s" % [entries.size(), "張" if not _is_english() else "images"]
	_endings_button.disabled = category == "endings"
	_characters_button.disabled = category == "characters"
	_scroll.scroll_vertical = 0

func _get_thumbnail(entry: Dictionary) -> Texture2D:
	var key := String(entry["pose"]) if entry.has("expressions") else String(entry["path"])
	if _thumbnail_cache.has(key):
		return _thumbnail_cache[key] as Texture2D
	var source_path := String((entry["expressions"] as Array)[0]["path"]) if entry.has("expressions") else String(entry["path"])
	var source_texture := ResourceLoader.load(source_path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if source_texture == null:
		push_error("CG gallery: failed to load thumbnail source %s" % source_path)
		return null
	var image := source_texture.get_image()
	image.convert(Image.FORMAT_RGBA8)
	if entry.has("tail_path") and not String(entry["tail_path"]).is_empty():
		var tail := ResourceLoader.load(String(entry["tail_path"]), "AtlasTexture", ResourceLoader.CACHE_MODE_IGNORE) as AtlasTexture
		if tail != null:
			var tail_image := tail.atlas.get_image()
			tail_image.convert(Image.FORMAT_RGBA8)
			image.blend_rect(
				tail_image,
				Rect2i(Vector2i(tail.region.position), Vector2i(tail.region.size)),
				Vector2i(tail.margin.position)
			)
	var source_size := Vector2(image.get_size())
	var scale_factor := minf(THUMBNAIL_SIZE.x / source_size.x, THUMBNAIL_SIZE.y / source_size.y)
	image.resize(maxi(1, roundi(source_size.x * scale_factor)), maxi(1, roundi(source_size.y * scale_factor)), Image.INTERPOLATE_LANCZOS)
	var thumbnail := ImageTexture.create_from_image(image)
	_thumbnail_cache[key] = thumbnail
	return thumbnail

func _open_entry(entry: Dictionary) -> void:
	_current_entry = entry
	_expression_index = 0
	if entry.has("expressions"):
		var tail_path := String(entry["tail_path"])
		_full_tail.texture = ResourceLoader.load(tail_path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D if not tail_path.is_empty() else null
		_full_tail.visible = _full_tail.texture != null
		_image_click_button.show()
		_cycle_hint.show()
		_show_character_expression()
		_viewer.show()
		return
	var texture := ResourceLoader.load(String(entry["path"]), "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if texture == null:
		push_error("CG gallery: failed to load %s" % entry["path"])
		return
	_full_image.texture = texture
	_full_tail.hide()
	_image_click_button.hide()
	_cycle_hint.hide()
	_viewer_caption.text = String(entry["caption"])
	_viewer.show()

func _advance_expression() -> void:
	if not _current_entry.has("expressions"):
		return
	var expressions: Array = _current_entry["expressions"]
	_expression_index = (_expression_index + 1) % expressions.size()
	_show_character_expression()

func _show_character_expression() -> void:
	var expressions: Array = _current_entry["expressions"]
	var expression: Dictionary = expressions[_expression_index]
	_full_image.texture = ResourceLoader.load(String(expression["path"]), "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if _full_image.texture == null:
		push_error("CG gallery: failed to load %s" % expression["path"])
		return
	_viewer_caption.text = "%s · %s  (%d/%d)" % [
		_current_entry["caption"], expression["name"], _expression_index + 1, expressions.size()
	]

func _close_viewer() -> void:
	_viewer.hide()
	_full_image.texture = null
	_full_tail.texture = null
	_current_entry = {}

func _is_english() -> bool:
	return LocaleService.current_locale() == LocaleService.ENGLISH
