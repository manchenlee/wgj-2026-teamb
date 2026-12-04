extends Control

const Config := preload("res://scripts/gameplay/GameConfig.gd")
const ENDING_TEXTS_PATH := "res://assets/dialogue/endings.json"
const VISUAL_NOVEL_SCENE := preload("res://scenes/screens/OpeningScreen.tscn")
const CG_GALLERY_SCENE := preload("res://scenes/screens/CgGalleryScreen.tscn")
const TextLayout := preload("res://scripts/ui/chinese_text_layout.gd")
const ENDING_IMAGE_FADE_DURATION := 0.4
const ROMAN_NUMERALS_BY_TYPE := {
	Config.PEAK_DEPLETION_FAILURE_ENDING: "I",
	Config.PHYSICAL_IMBALANCE_FAILURE_ENDING: "II",
	Config.EMOTIONAL_IMBALANCE_FAILURE_ENDING: "III",
	Config.SUCCESS_ENDING: "IV",
	Config.SAFEWORD_IGNORED_FAILURE_ENDING: "V",
}
const DEFAULT_ENDING_TEXTS := {
	Config.SUCCESS_ENDING: {
		"title": "整體興奮值滿",
		"body": "隨著一聲悠揚的嗚鳴，\n你的觸手撥動琴弦，\n在四弦上掃出漂亮的弧度。"
	},
	Config.PEAK_DEPLETION_FAILURE_ENDING: {
		"title": "整體興奮度歸零",
		"body": "糟糕的手法、不稱職的愛撫與言語，\n讓你與小提琴的氣氛降到了冰點。"
	},
	Config.PHYSICAL_IMBALANCE_FAILURE_ENDING: {
		"title": "生理滿但心理未到 threshold",
		"body": "激烈的愛撫一路失控，\n最後只剩下失衡後的空虛弦鳴。"
	},
	Config.EMOTIONAL_IMBALANCE_FAILURE_ENDING: {
		"title": "心理滿但生理未到 threshold",
		"body": "你們在尷尬與遺憾裡暫時停下，\n等待下一次更好的調音。"
	}
}

const _BG_BY_TYPE := {
	"peak_depletion_failure": preload("res://assets/art/screens/ending/end01.png"),
	"physical_imbalance_failure": preload("res://assets/art/screens/ending/end02.png"),
	"emotional_imbalance_failure": preload("res://assets/art/screens/ending/end03.png"),
	"success": preload("res://assets/art/screens/ending/end04.png"),
}

signal restart_pressed
signal back_to_title_pressed

@onready var _background: TextureRect = $Background
@onready var _outer_margin: MarginContainer = $OuterMargin
@onready var _chapter_title: VBoxContainer = $ChapterTitle
@onready var _feedback_survey: VBoxContainer = $FeedbackSurvey
@onready var _ui_hint: Control = $UiHint
@onready var _ui_hint_label: Label = $UiHint/ActionLabel
@onready var chapter_number_label: Label = get_node_or_null("ChapterTitle/ChapterNumber")
@onready var heading_label: Label = get_node_or_null("ChapterTitle/HeadingLabel")
@onready var result_label: Label = get_node_or_null("OuterMargin/Layout/ResultSubtypeLabel")
@onready var body_label: Label = get_node_or_null("OuterMargin/Layout/EndingBody")
@onready var restart_button: Button = get_node_or_null("ChapterTitle/RestartButtons/RestartButton/Button")
@onready var back_to_title_button: Button = get_node_or_null("ChapterTitle/RestartButtons/BackToTitleButton/Button")
@onready var gallery_button: Button = $ChapterTitle/RestartButtons/GalleryButton/Button

var pending_result_type: String = ""
var safe_word: String = Config.SAFE_WORD_DEFAULT
var ending_texts_by_type: Dictionary = {}
var _novel_screen: Control
var _novel_transitioning: bool = false
var _ui_hidden := false
var _ui_hint_tween: Tween
var _gallery_screen: Control

func is_ending_novel_active() -> bool:
	return _novel_screen != null and is_instance_valid(_novel_screen)

func _ready() -> void:
	_ui_hidden = false
	_outer_margin.show()
	_chapter_title.show()
	_feedback_survey.show()
	_show_ui_hint()
	ending_texts_by_type = _load_ending_texts()
	TextLayout.configure_label(body_label)
	if LocaleService.current_locale() == LocaleService.ENGLISH:
		$ChapterTitle/RestartButtons/GalleryButton.button_text = "CG Gallery"

	if restart_button == null:
		push_error("EndingScreen: RestartButton node not found.")
	else:
		restart_button.pressed.connect(
			func() -> void:
				if not _ui_hidden:
					restart_pressed.emit()
		)

	if back_to_title_button == null:
		push_error("EndingScreen: BackToTitleButton node not found.")
	else:
		back_to_title_button.pressed.connect(
			func() -> void:
				if not _ui_hidden:
					back_to_title_pressed.emit()
		)

	gallery_button.pressed.connect(_open_gallery)

	if not pending_result_type.is_empty():
		_apply_result(pending_result_type)

func _input(event: InputEvent) -> void:
	if is_ending_novel_active() or is_instance_valid(_gallery_screen):
		return
	if event.is_action_pressed("toggle_ui") and not event.is_echo():
		_ui_hidden = not _ui_hidden
		_outer_margin.visible = not _ui_hidden
		_chapter_title.visible = not _ui_hidden
		_feedback_survey.visible = not _ui_hidden
		_show_ui_hint()
		get_viewport().set_input_as_handled()
	elif _ui_hidden:
		get_viewport().set_input_as_handled()

func _show_ui_hint() -> void:
	if _ui_hint_tween != null:
		_ui_hint_tween.kill()
	_ui_hint_label.text = LocaleService.ui("code.ending_show_ui_hint" if _ui_hidden else "code.ending_hide_ui_hint")
	_ui_hint.modulate.a = 0.8
	_ui_hint_tween = create_tween()
	_ui_hint_tween.tween_interval(2.0)
	_ui_hint_tween.tween_property(_ui_hint, "modulate:a", 0.0, 0.3)

func set_result(result_type: String) -> void:
	pending_result_type = result_type

	# If this screen is already ready, update immediately.
	if is_node_ready():
		_apply_result(result_type)

func _apply_result(result_type: String) -> void:
	if chapter_number_label == null or heading_label == null or result_label == null or body_label == null:
		push_error("EndingScreen: one or more label nodes not found.")
		return

	chapter_number_label.text = "— %s —" % ROMAN_NUMERALS_BY_TYPE.get(result_type, "?")

	_background.texture = _BG_BY_TYPE.get(result_type)

	result_label.visible = false
	var ending_entry_variant: Variant = ending_texts_by_type.get(result_type, {})
	if ending_entry_variant is Dictionary:
		var ending_entry: Dictionary = ending_entry_variant
		var ending_title: String = str(ending_entry.get("title", ""))
		var ending_body: String = str(ending_entry.get("body", ""))
		var steps := (ending_entry.get("steps", []) as Array).duplicate(true)
		if not steps.is_empty():
			for step_variant in steps:
				var step := step_variant as Dictionary
				step["text"] = str(step.get("text", "")).replace("{safe_word}", safe_word)
			heading_label.text = ending_title
			body_label.visible = false
			$ChapterTitle/RestartButtons.visible = false
			# The opening scene supplies the white hint throughout the ending story.
			_ui_hint.visible = false
			_novel_screen = VISUAL_NOVEL_SCENE.instantiate()
			_novel_screen.set_dialogue_steps(steps, ending_title)
			_novel_screen.continue_pressed.connect(_finish_novel)
			_novel_screen.skip_pressed.connect(_finish_novel)
			add_child(_novel_screen)
			return
		if not ending_title.is_empty() and not ending_body.is_empty():
			heading_label.text = ending_title
			body_label.text = ending_body
			return

	heading_label.text = "結局"
	body_label.text = "未知結局。\n\n尚未找到對應的 ending 文案。"

func _finish_novel() -> void:
	if _novel_screen == null or _novel_transitioning:
		return
	_novel_transitioning = true
	var fade_overlay := ColorRect.new()
	fade_overlay.color = Color(0, 0, 0, 0)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fade_overlay)
	fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var fade_tween := create_tween()
	fade_tween.tween_property(fade_overlay, "color:a", 1.0, ENDING_IMAGE_FADE_DURATION)
	fade_tween.tween_callback(_show_ending_image)
	fade_tween.tween_property(fade_overlay, "color:a", 0.0, ENDING_IMAGE_FADE_DURATION)
	fade_tween.tween_callback(fade_overlay.queue_free)

func _show_ending_image() -> void:
	_novel_screen.queue_free()
	_novel_screen = null
	$ChapterTitle/RestartButtons.visible = true
	_ui_hint.visible = true
	_show_ui_hint()

func _open_gallery() -> void:
	if _ui_hidden or is_ending_novel_active() or is_instance_valid(_gallery_screen):
		return
	_gallery_screen = CG_GALLERY_SCENE.instantiate()
	_gallery_screen.back_pressed.connect(_close_gallery)
	add_child(_gallery_screen)
	LocaleService.localize_tree(_gallery_screen)

func _close_gallery() -> void:
	if is_instance_valid(_gallery_screen):
		_gallery_screen.queue_free()
	_gallery_screen = null

func _load_ending_texts() -> Dictionary:
	var file: FileAccess = FileAccess.open(LocaleService.dialogue_path("endings"), FileAccess.READ)
	if file == null:
		push_warning("EndingScreen: ending text file not found: %s" % ENDING_TEXTS_PATH)
		return DEFAULT_ENDING_TEXTS.duplicate(true)

	var parsed_variant: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed_variant is Dictionary):
		push_warning("EndingScreen: ending text JSON is invalid: %s" % ENDING_TEXTS_PATH)
		return DEFAULT_ENDING_TEXTS.duplicate(true)

	var parsed: Dictionary = parsed_variant
	var entries_variant: Variant = parsed.get("entries", {})
	if not (entries_variant is Dictionary):
		push_warning("EndingScreen: ending text entries must be a dictionary.")
		return DEFAULT_ENDING_TEXTS.duplicate(true)

	var merged_entries: Dictionary = DEFAULT_ENDING_TEXTS.duplicate(true)
	var loaded_entries: Dictionary = entries_variant
	merged_entries.merge(loaded_entries, true)
	return merged_entries
