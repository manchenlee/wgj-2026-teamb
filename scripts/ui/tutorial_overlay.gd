class_name TutorialOverlay
extends Control

signal finished()
signal skipped()

const Config := preload("res://scripts/gameplay/GameConfig.gd")
const CLICK_SCENE := preload("res://scenes/components/ClickNote.tscn")
const SLIDE_SCENE := preload("res://scenes/components/SlideNote.tscn")
const RUB_SCENE := preload("res://scenes/components/RubNote.tscn")
const STEP_COUNT := 4
const MASK_COLOR := Color(0.04, 0.025, 0.04, 0.74)
const CARD_HOLE_MARGIN := 28.0
const SCREEN_MARGIN := 18.0
const STEP_MOVE_DURATION := 0.24
const TUTORIAL_DATA_PATH := "res://assets/dialogue/tutorial.json"
const SAMPLE_RESPAWN_DELAY := 1.0
const TextLayout := preload("res://scripts/ui/chinese_text_layout.gd")

@export var card_widths := PackedFloat32Array([640.0, 765.0, 720.0, 825.0])
@export var navigation_right_inset := 8.0
@export var navigation_top_gap := 16.0

var _step := 0
var _game: Control
@onready var _card: PanelContainer = $TutorialCard
@onready var _heading: Label = $TutorialCard/Margin/Content/Heading
@onready var _body: RichTextLabel = $TutorialCard/Margin/Content/Body
@onready var _navigation: Control = $Navigation
@onready var _previous_button: Button = $Navigation/PreviousButton
@onready var _next_button: Button = $Navigation/NextButton
@onready var _skip_button: Control = $SkipButton
var _sample_notes: Array[InteractionNote] = []
var _sample_generation := 0
var _tutorial_steps: Array = []
var _display_hole := Rect2():
	set(value):
		_display_hole = value
		queue_redraw()
var _step_tween: Tween
var _transitioning := false

func _ready() -> void:
	_game = get_parent()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 120
	z_as_relative = false
	_previous_button.pressed.connect(_previous)
	_next_button.pressed.connect(_advance)
	_skip_button.get_node("Button").pressed.connect(_skip)
	TextLayout.configure_rich_text(_body)
	_load_tutorial_steps()
	resized.connect(_layout)
	_show_step()
	_display_hole = _spotlight_rect()

func _load_tutorial_steps() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LocaleService.dialogue_path("tutorial")))
	if parsed is Dictionary and (parsed as Dictionary).get("steps", []) is Array:
		_tutorial_steps = (parsed as Dictionary)["steps"]
	if _tutorial_steps.size() != STEP_COUNT:
		push_error("Tutorial data must contain %d steps: %s" % [STEP_COUNT, TUTORIAL_DATA_PATH])

func _layout() -> void:
	if _card == null:
		return
	var next_width := 220.0 if LocaleService.current_locale() == LocaleService.ENGLISH and _step == 3 else 160.0
	_next_button.custom_minimum_size.x = next_width
	_next_button.size.x = next_width
	_navigation.custom_minimum_size.x = 172.0 + next_width
	_navigation.size.x = 172.0 + next_width
	var preferred_width := card_widths[_step]
	var card_width := minf(preferred_width, size.x - 36.0)
	_body.custom_minimum_size.x = card_width - 56.0
	_card.custom_minimum_size = Vector2(card_width, 0.0)
	_card.reset_size()
	if not _sample_notes.is_empty():
		_position_notes()
	if _transitioning:
		return
	_card.position = _card_position_for_hole(_spotlight_rect(), _card.size.x, _card.size.y + navigation_top_gap + _navigation.size.y)
	_sync_navigation_position(0.0)
	queue_redraw()

func _sync_navigation_position(_progress: float) -> void:
	_navigation.position = Vector2(_card.position.x + _card.size.x - _navigation.size.x - navigation_right_inset, _card.position.y + _card.size.y + navigation_top_gap)

func _card_position_for_hole(hole: Rect2, card_width: float, total_height: float) -> Vector2:
	var aligned_x := hole.end.x - card_width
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
					return Vector2(x, clampf(hole.position.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, size.y - total_height - SCREEN_MARGIN)))
			"left":
				var x := hole.position.x - CARD_HOLE_MARGIN - card_width
				if x >= SCREEN_MARGIN:
					return Vector2(x, clampf(hole.position.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, size.y - total_height - SCREEN_MARGIN)))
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
	_change_step(1)

func _previous() -> void:
	if _transitioning or _step == 0:
		return
	_change_step(-1)

func _skip() -> void:
	if _step_tween != null:
		_step_tween.kill()
	skipped.emit()

func _unhandled_input(event: InputEvent) -> void:
	if _step != 0 or _transitioning or not event.is_action_pressed("toggle_interaction_mode"):
		return
	get_viewport().set_input_as_handled()
	toggle_demo_mode()

func toggle_demo_mode() -> void:
	if _step != 0 or _transitioning:
		return
	var toggle := _game.interaction_mode_toggle as InteractionModeToggle
	var next_mode := 1 - toggle.get_interaction_mode()
	toggle.set_interaction_mode(next_mode)

func _change_step(direction: int) -> void:
	var old_card_position := _card.position
	var old_hole := _display_hole
	_step += direction
	if _step >= STEP_COUNT:
		finished.emit()
		return
	_transitioning = true
	_show_step()
	# RichTextLabel and the dialogue choices update their minimum sizes during
	# container layout. Wait until both have settled before choosing the target.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_layout()
	if _fit_card_to_available_space():
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_layout()
	_animate_step_change(old_card_position, old_hole)

func _fit_card_to_available_space() -> bool:
	var hole := _spotlight_rect()
	var card_width := _card.size.x
	var available_height := maxf(
		hole.position.y - CARD_HOLE_MARGIN - SCREEN_MARGIN,
		size.y - hole.end.y - CARD_HOLE_MARGIN - SCREEN_MARGIN
	)
	if hole.position.x - CARD_HOLE_MARGIN - card_width >= SCREEN_MARGIN \
			or hole.end.x + CARD_HOLE_MARGIN + card_width <= size.x - SCREEN_MARGIN:
		available_height = maxf(available_height, size.y - SCREEN_MARGIN * 2.0)
	var total_height := _card.size.y + navigation_top_gap + _navigation.size.y
	if total_height <= available_height:
		return false
	var body_height := _body.size.y - (total_height - available_height)
	if body_height <= 0.0:
		return false
	_body.fit_content = false
	_body.scroll_active = true
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.custom_minimum_size.y = body_height
	return true

func _animate_step_change(card_from: Vector2, hole_from: Rect2) -> void:
	if _step_tween != null:
		_step_tween.kill()
	var hole_to := _spotlight_rect()
	var card_to := _card_position_for_hole(hole_to, _card.size.x, _card.size.y + navigation_top_gap + _navigation.size.y)
	_card.position = card_from
	_sync_navigation_position(0.0)
	_display_hole = hole_from
	_card.modulate.a = 0.65
	_navigation.modulate.a = 0.65
	_transitioning = true
	_step_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_step_tween.tween_property(_card, "position", card_to, STEP_MOVE_DURATION)
	_step_tween.tween_method(_sync_navigation_position, 0.0, 1.0, STEP_MOVE_DURATION)
	_step_tween.tween_property(self, "_display_hole", hole_to, STEP_MOVE_DURATION)
	_step_tween.tween_property(_card, "modulate:a", 1.0, STEP_MOVE_DURATION)
	_step_tween.tween_property(_navigation, "modulate:a", 1.0, STEP_MOVE_DURATION)
	_step_tween.chain().tween_callback(func() -> void:
		_transitioning = false
		_step_tween = null
	)

func _show_step() -> void:
	_clear_samples()
	_body.fit_content = true
	_body.scroll_active = false
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.custom_minimum_size.y = 0.0
	_previous_button.visible = _step > 0
	var psychological := _step >= 2
	_game._set_interaction_mode(0 if psychological else 1)
	_game.psychological_dialogue_timer.stop()
	_game.choice_timeout_timer.stop()
	_game.dialogue_panel.visible = _step == 2
	_game.choice_panel.visible = _step == 2
	if _step == 2:
		_show_feedback_sample()
	else:
		_game.dialogue_panel.clear_history()
		_game.choice_panel.clear_choices()
	if _step < _tutorial_steps.size() and _tutorial_steps[_step] is Dictionary:
		var step_data := _tutorial_steps[_step] as Dictionary
		_heading.text = str(step_data.get("heading", ""))
		_body.text = str(step_data.get("body", ""))
		if OS.has_feature("web"):
			_body.text = _body.text.replace("👆", "rub")
		_next_button.text = str(step_data.get("button", ""))
	if _step == 1:
		_make_samples()
	_layout()
	if not _transitioning and not get_tree().process_frame.is_connected(_layout):
		get_tree().process_frame.connect(_layout, CONNECT_ONE_SHOT)

func _show_feedback_sample() -> void:
	if _tutorial_steps.size() <= 2 or not _tutorial_steps[2] is Dictionary:
		return
	var step_data := _tutorial_steps[2] as Dictionary
	var choices := step_data.get("sample_choices", {}) as Dictionary
	_game.dialogue_panel.clear_history()
	_game.dialogue_panel.append_history(str(step_data.get("sample_dialogue", "")), "companion")
	_game.dialogue_panel.current_speech_bubble.finish_dialogue_stream()
	_game.choice_panel.show_choices(choices)
	if not _game.choice_panel.choice_selected.is_connected(_on_sample_choice_selected):
		_game.choice_panel.choice_selected.connect(_on_sample_choice_selected)

func _on_sample_choice_selected(choice_quality: String, _choice_text: String) -> void:
	if _step != 2 or not _game.choice_panel.visible or _game.choice_panel._choice_data.is_empty():
		return
	var generation := _sample_generation
	_game.choice_panel.clear_choices()
	_game.choice_panel.hide()
	_game.dialogue_panel.hide()
	if choice_quality == "good":
		_game.character_area.show_success_heart_burst()
	else:
		_game.failure_flash.play_flash()
	await get_tree().create_timer(SAMPLE_RESPAWN_DELAY).timeout
	if not is_inside_tree() or _step != 2 or generation != _sample_generation:
		return
	_game.dialogue_panel.show()
	_game.choice_panel.show()
	_show_feedback_sample()

func _make_samples() -> void:
	for index in range(3):
		_spawn_sample(index)
	_position_notes()

func _spawn_sample(index: int) -> void:
	var scenes := [CLICK_SCENE, SLIDE_SCENE, RUB_SCENE]
	var note := scenes[index].instantiate() as InteractionNote
	var phase: PhaseConfig = _game.active_phase_config
	var note_size := Vector2.ZERO
	if note is SlideNote:
		var radius := phase.spot_checkpoint_radius
		var padding := radius * 2.0 + 4.0
		var checkpoints := PackedVector2Array()
		for point_index in range(phase.spot_required_checkpoint_count + 1):
			checkpoints.append(Vector2(padding + phase.spot_checkpoint_spacing * point_index, padding))
		note_size = Vector2(padding * 2.0 + phase.spot_checkpoint_spacing * phase.spot_required_checkpoint_count, padding * 2.0)
		note.setup({"spot_lifetime": phase.slide_checkpoint_time_limit, "checkpoints": checkpoints, "checkpoint_radius": radius})
	elif note is ClickNote:
		var radius := phase.spot_checkpoint_radius
		var extent := radius * 2.0 + 4.0
		note_size = Vector2.ONE * extent * 2.0
		note.setup({"spot_lifetime": phase.click_note_lifetime, "target_center": note_size * 0.5, "target_radius": radius})
	else:
		var radius := Config.RUB_TARGET_RADIUS
		var extent := radius * 2.0 + 4.0
		note_size = Vector2.ONE * extent * 2.0
		note.setup({
			"spot_lifetime": phase.rub_note_lifetime,
			"required_scrub_distance": Config.RUB_REQUIRED_SCRUB_DISTANCE,
			"valid_motion_threshold": Config.RUB_VALID_MOTION_THRESHOLD,
			"max_delta_per_event": Config.RUB_MAX_DELTA_PER_EVENT,
			"target_center": note_size * 0.5,
			"target_radius": radius,
		})
	note.custom_minimum_size = note_size
	add_child(note)
	note.size = note_size
	note.pivot_offset = note_size * 0.5
	if index < _sample_notes.size():
		_sample_notes[index] = note
	else:
		_sample_notes.append(note)
	var generation := _sample_generation
	note.completed.connect(_respawn_sample.bind(note, index, generation))
	note.expired.connect(func(_progress_ratio: float) -> void: _respawn_sample(note, index, generation))
	_position_sample(index)

func _respawn_sample(note: InteractionNote, index: int, generation: int) -> void:
	await note.tree_exited
	if not is_inside_tree():
		return
	await get_tree().create_timer(SAMPLE_RESPAWN_DELAY).timeout
	if not is_inside_tree() or _step != 1 or generation != _sample_generation:
		return
	_spawn_sample(index)

func _position_notes() -> void:
	if _sample_notes.size() != 3:
		return
	for index in range(3):
		_position_sample(index)

func _position_sample(index: int) -> void:
	if index >= _sample_notes.size():
		return
	var note := _sample_notes[index]
	if not is_instance_valid(note):
		return
	var positions := [
		Vector2(size.x * 0.55, size.y * 0.34),
		Vector2(size.x * 0.40, size.y * 0.50),
		Vector2(size.x * 0.44, size.y * 0.62),
	]
	note.position = positions[index]

func _clear_samples() -> void:
	_sample_generation += 1
	for child in get_children():
		if child is InteractionNote:
			child.queue_free()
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
				if not is_instance_valid(note):
					continue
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
