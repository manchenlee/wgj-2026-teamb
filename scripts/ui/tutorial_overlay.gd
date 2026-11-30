class_name TutorialOverlay
extends Control

signal finished()

const FONT := preload("res://assets/fonts/GenRyuMin2TW-B.otf")
const Config := preload("res://scripts/gameplay/GameConfig.gd")
const BUTTON_TEXTURE := preload("res://assets/art/ui/screens/btn_skip.png")
const CLICK_SCENE := preload("res://scenes/components/ClickNote.tscn")
const SLIDE_SCENE := preload("res://scenes/components/SlideNote.tscn")
const RUB_SCENE := preload("res://scenes/components/RubNote.tscn")
const STEP_COUNT := 4
const MASK_COLOR := Color(0.04, 0.025, 0.04, 0.74)
const CARD_HOLE_MARGIN := 28.0
const SCREEN_MARGIN := 18.0
const STEP_MOVE_DURATION := 0.24
const FEEDBACK_DATA_PATH := "res://assets/dialogue/feedback.json"
const TUTORIAL_DATA_PATH := "res://assets/dialogue/tutorial.json"
const SAMPLE_FEEDBACK_ID := "psychological_dialogue_05"

var _step := 0
var _game: Control
var _card: PanelContainer
var _heading: Label
var _body: RichTextLabel
var _next_button: TextureButton
var _button_label: Label
var _sample_notes: Array[InteractionNote] = []
var _tutorial_steps: Array = []
var _display_hole := Rect2():
	set(value):
		_display_hole = value
		queue_redraw()
var _step_tween: Tween
var _transitioning := false

func _ready() -> void:
	_game = get_parent()
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 120
	z_as_relative = false
	_build_card()
	_load_tutorial_steps()
	resized.connect(_layout)
	_show_step()
	_display_hole = _spotlight_rect()

func _load_tutorial_steps() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TUTORIAL_DATA_PATH))
	if parsed is Dictionary and (parsed as Dictionary).get("steps", []) is Array:
		_tutorial_steps = (parsed as Dictionary)["steps"]
	if _tutorial_steps.size() != STEP_COUNT:
		push_error("Tutorial data must contain %d steps: %s" % [STEP_COUNT, TUTORIAL_DATA_PATH])

func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "TutorialCard"
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color.WHITE
	card_style.set_corner_radius_all(12)
	card_style.shadow_color = Color(0, 0, 0, 0.55)
	card_style.shadow_size = 12
	_card.add_theme_stylebox_override("panel", card_style)
	add_child(_card)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_%s" % side, 28)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 22)
	_card.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	margin.add_child(stack)
	_heading = Label.new()
	_heading.add_theme_font_override("font", FONT)
	_heading.add_theme_font_size_override("font_size", 26)
	_heading.add_theme_color_override("font_color", Color.BLACK)
	stack.add_child(_heading)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = false
	_body.fit_content = true
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_font_override("normal_font", FONT)
	_body.add_theme_font_size_override("normal_font_size", 22)
	_body.add_theme_color_override("default_color", Color.BLACK)
	stack.add_child(_body)
	_next_button = TextureButton.new()
	_next_button.custom_minimum_size = Vector2(220, 100)
	_next_button.texture_normal = BUTTON_TEXTURE
	_next_button.texture_hover = BUTTON_TEXTURE
	_next_button.texture_pressed = BUTTON_TEXTURE
	_next_button.ignore_texture_size = true
	_next_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_next_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_next_button.focus_mode = Control.FOCUS_NONE
	add_child(_next_button)
	_button_label = Label.new()
	_button_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_button_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_button_label.add_theme_font_override("font", FONT)
	_button_label.add_theme_font_size_override("font_size", 25)
	_button_label.add_theme_color_override("font_color", Color(0.62, 0.02, 0.08))
	_next_button.add_child(_button_label)
	_next_button.pressed.connect(_advance)

func _layout() -> void:
	if _card == null:
		return
	var preferred_width := [530.0, 655.0, 610.0, 715.0][_step] as float
	var card_width := minf(preferred_width, size.x - 36.0)
	_body.custom_minimum_size.x = card_width - 56.0
	_card.custom_minimum_size = Vector2(card_width, 0.0)
	_card.reset_size()
	if not _sample_notes.is_empty():
		_position_notes()
	if _transitioning:
		return
	_card.position = _card_position_for_hole(_spotlight_rect(), _card.size.x, _card.size.y + _next_button.custom_minimum_size.y)
	_next_button.position = Vector2(_card.position.x + _card.size.x - _next_button.custom_minimum_size.x - 8.0, _card.position.y + _card.size.y)
	_next_button.size = _next_button.custom_minimum_size
	queue_redraw()

func _card_position_for_hole(hole: Rect2, card_width: float, total_height: float) -> Vector2:
	var aligned_x := hole.end.x - card_width if _step > 0 else hole.position.x + minf(120.0, card_width * 0.2) - card_width
	var centered_y := hole.get_center().y - total_height * 0.5
	var sides: Array[String] = ["right", "above", "below", "left"]
	match _step:
		3:
			sides = ["below", "left", "right", "above"]
		1, 2:
			sides = ["above", "left", "right", "below"]
	for side in sides:
		match side:
			"right":
				var x := hole.end.x + CARD_HOLE_MARGIN
				if x + card_width <= size.x - SCREEN_MARGIN:
					return Vector2(x, clampf(centered_y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, size.y - total_height - SCREEN_MARGIN)))
			"left":
				var x := hole.position.x - CARD_HOLE_MARGIN - card_width
				if x >= SCREEN_MARGIN:
					return Vector2(x, clampf(centered_y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, size.y - total_height - SCREEN_MARGIN)))
			"above":
				var y := hole.position.y - CARD_HOLE_MARGIN - total_height
				if y >= SCREEN_MARGIN:
					return Vector2(clampf(aligned_x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, size.x - card_width - SCREEN_MARGIN)), y)
			"below":
				var y := hole.end.y + CARD_HOLE_MARGIN
				if y + total_height <= size.y - SCREEN_MARGIN:
					return Vector2(clampf(aligned_x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, size.x - card_width - SCREEN_MARGIN)), y)
	return Vector2(SCREEN_MARGIN, SCREEN_MARGIN)

func _advance() -> void:
	if _transitioning:
		return
	var old_card_position := _card.position
	var old_button_position := _next_button.position
	var old_hole := _display_hole
	_step += 1
	if _step >= STEP_COUNT:
		finished.emit()
		return
	_show_step()
	_animate_step_change(old_card_position, old_button_position, old_hole)

func _animate_step_change(card_from: Vector2, button_from: Vector2, hole_from: Rect2) -> void:
	if _step_tween != null:
		_step_tween.kill()
	var card_to := _card.position
	var button_to := _next_button.position
	var hole_to := _spotlight_rect()
	_card.position = card_from
	_next_button.position = button_from
	_display_hole = hole_from
	_card.modulate.a = 0.65
	_next_button.modulate.a = 0.65
	_transitioning = true
	_step_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_step_tween.tween_property(_card, "position", card_to, STEP_MOVE_DURATION)
	_step_tween.tween_property(_next_button, "position", button_to, STEP_MOVE_DURATION)
	_step_tween.tween_property(self, "_display_hole", hole_to, STEP_MOVE_DURATION)
	_step_tween.tween_property(_card, "modulate:a", 1.0, STEP_MOVE_DURATION)
	_step_tween.tween_property(_next_button, "modulate:a", 1.0, STEP_MOVE_DURATION)
	_step_tween.chain().tween_callback(func() -> void:
		_transitioning = false
		_step_tween = null
		_layout()
	)

func _show_step() -> void:
	_clear_samples()
	var psychological := _step == 2
	_game._set_interaction_mode(0 if psychological else 1)
	_game.psychological_dialogue_timer.stop()
	_game.choice_timeout_timer.stop()
	_game.dialogue_panel.visible = psychological
	_game.choice_panel.visible = psychological
	if psychological:
		_show_feedback_sample()
		_layout_after_choices()
	else:
		_game.dialogue_panel.clear_history()
		_game.choice_panel.clear_choices()
	if _step < _tutorial_steps.size() and _tutorial_steps[_step] is Dictionary:
		var step_data := _tutorial_steps[_step] as Dictionary
		_heading.text = str(step_data.get("heading", ""))
		_body.text = str(step_data.get("body", ""))
		_button_label.text = str(step_data.get("button", ""))
	if _step == 1:
		_make_samples()
	_layout()
	if not get_tree().process_frame.is_connected(_layout):
		get_tree().process_frame.connect(_layout, CONNECT_ONE_SHOT)

func _layout_after_choices() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree() and _step == 2:
		if _transitioning:
			var card_from := _card.position
			var button_from := _next_button.position
			var hole_from := _display_hole
			_transitioning = false
			_layout()
			_animate_step_change(card_from, button_from, hole_from)
		else:
			_layout()

func _show_feedback_sample() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK_DATA_PATH))
	if not parsed is Dictionary:
		push_error("Tutorial feedback data is missing or invalid.")
		return
	for entry_variant in (parsed as Dictionary).get("entries", []):
		if not entry_variant is Dictionary:
			continue
		var entry := entry_variant as Dictionary
		if str(entry.get("id", "")) != SAMPLE_FEEDBACK_ID:
			continue
		var lines := entry.get("feedback", []) as Array
		var choices := entry.get("choice", []) as Array
		var speakers := entry.get("feedback_speakers", []) as Array
		if lines.is_empty() or choices.size() < 2:
			push_error("Tutorial feedback sample has no dialogue or choices.")
			return
		var speaker := str(speakers[lines.size() - 1]) if speakers.size() >= lines.size() else ""
		_game.dialogue_panel.clear_history()
		_game.dialogue_panel.append_history(str(lines.back()), _game._dialogue_speaker_type(speaker))
		_game.dialogue_panel.current_speech_bubble.finish_dialogue_stream()
		var choice_texts := {"good": "", "bad": ""}
		for choice_variant in choices:
			var choice := choice_variant as Dictionary
			choice_texts["good" if str(choice.get("effect", "")) == "positive" else "bad"] = str(choice.get("text", ""))
		_game.choice_panel.show_choices(choice_texts)
		return
	push_error("Tutorial feedback sample was not found.")

func _make_samples() -> void:
	for scene in [CLICK_SCENE, SLIDE_SCENE, RUB_SCENE]:
		var note := scene.instantiate() as InteractionNote
		note.spot_lifetime = 120.0
		if note is SlideNote:
			note.setup({"spot_lifetime": 120.0, "checkpoints": PackedVector2Array([Vector2(54, 54), Vector2(174, 114), Vector2(294, 174)]), "checkpoint_radius": Config.SPOT_CHECKPOINT_RADIUS})
		elif note is ClickNote:
			note.setup({"spot_lifetime": 120.0, "target_center": Vector2(108, 108), "target_radius": Config.SPOT_CHECKPOINT_RADIUS})
		else:
			note.setup({"spot_lifetime": 120.0, "target_center": Vector2(164, 164), "target_radius": Config.RUB_TARGET_RADIUS})
		add_child(note)
		note.lifetime_timer.stop()
		note.set_input_enabled(false)
		_sample_notes.append(note)
	_position_notes()

func _position_notes() -> void:
	if _sample_notes.size() != 3:
		return
	var positions := [
		Vector2(size.x * 0.55, size.y * 0.34),
		Vector2(size.x * 0.50, size.y * 0.50),
		Vector2(size.x * 0.44, size.y * 0.62),
	]
	for index in range(3):
		var note := _sample_notes[index]
		note.size = Vector2(328, 328) if note is RubNote else Vector2(348, 228) if note is SlideNote else Vector2(216, 216)
		note.scale = Vector2.ONE
		note.position = positions[index]

func _clear_samples() -> void:
	for note in _sample_notes:
		note.queue_free()
	_sample_notes.clear()

func _draw() -> void:
	var hole := _display_hole
	draw_rect(Rect2(0, 0, size.x, hole.position.y), MASK_COLOR)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), MASK_COLOR)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), MASK_COLOR)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), MASK_COLOR)

func _spotlight_rect() -> Rect2:
	var hole := Rect2()
	match _step:
		0:
			hole = _local_rect(_game.interaction_mode_toggle).grow(10.0)
		1:
			for note in _sample_notes:
				var note_rect := _note_visual_rect(note)
				hole = note_rect if hole.size == Vector2.ZERO else hole.merge(note_rect)
			hole = hole.grow(12.0)
		2:
			hole = _local_rect(_game.dialogue_panel.current_speech_bubble)
			for button in [_game.choice_panel.choice_button_1, _game.choice_panel.choice_button_2]:
				if button != null and button.visible:
					hole = hole.merge(_local_rect(button))
			hole = hole.grow(12.0)
		3:
			hole = _local_rect(_game.status_hud).grow(8.0)
	hole = hole.intersection(Rect2(Vector2.ZERO, size))
	return hole

func _local_rect(control: Control) -> Rect2:
	return Rect2(control.global_position - global_position, control.size * control.get_global_transform().get_scale())

func _note_visual_rect(note: InteractionNote) -> Rect2:
	if note is SlideNote:
		var slide := note as SlideNote
		var rect := Rect2()
		for checkpoint in slide.checkpoints:
			var circle_rect := Rect2(note.position + checkpoint - Vector2.ONE * slide.checkpoint_radius, Vector2.ONE * slide.checkpoint_radius * 2.0)
			rect = circle_rect if rect.size == Vector2.ZERO else rect.merge(circle_rect)
		return rect
	if note is ClickNote:
		var click := note as ClickNote
		return Rect2(note.position + click.target_center - Vector2.ONE * click.target_radius, Vector2.ONE * click.target_radius * 2.0)
	var rub := note as RubNote
	return Rect2(note.position + rub.target_center - Vector2.ONE * rub.target_radius, Vector2.ONE * rub.target_radius * 2.0)
