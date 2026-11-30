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

var _step := 0
var _game: Control
var _card: PanelContainer
var _heading: Label
var _body: RichTextLabel
var _next_button: TextureButton
var _button_label: Label
var _sample_notes: Array[InteractionNote] = []

func _ready() -> void:
	_game = get_parent()
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 120
	z_as_relative = false
	_build_card()
	resized.connect(_layout)
	_show_step()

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
	var preferred_width := [530.0, 715.0, 655.0, 610.0][_step] as float
	var card_width := minf(preferred_width, size.x - 36.0)
	_body.custom_minimum_size.x = card_width - 56.0
	_card.custom_minimum_size = Vector2(card_width, 0.0)
	_card.reset_size()
	var card_x := maxf(18.0, size.x * (0.16 if _step == 0 else 0.12))
	var card_y := size.y * (0.16 if _step == 2 else 0.29)
	_card.position = Vector2(minf(card_x, size.x - _card.size.x - 18.0), clampf(card_y, 110.0, size.y - _card.size.y - 120.0))
	_next_button.position = Vector2(_card.position.x + (_card.size.x - _next_button.custom_minimum_size.x) * 0.5, _card.position.y + _card.size.y)
	_next_button.size = _next_button.custom_minimum_size
	if not _sample_notes.is_empty():
		_position_notes()
	queue_redraw()

func _advance() -> void:
	_step += 1
	if _step >= STEP_COUNT:
		finished.emit()
		return
	_show_step()

func _show_step() -> void:
	_clear_samples()
	var psychological := _step == 3
	_game._set_interaction_mode(0 if psychological else 1)
	_game.psychological_dialogue_timer.stop()
	_game.choice_timeout_timer.stop()
	_game.dialogue_panel.visible = psychological
	_game.choice_panel.visible = psychological
	if psychological:
		_game.dialogue_panel.clear_history()
		_game.dialogue_panel.append_history("你覺得這段旋律，該怎麼繼續？", "companion")
		_game.dialogue_panel.current_speech_bubble.finish_dialogue_stream()
		_game.choice_panel.show_choices({"good": "先聽聽你的想法。", "bad": "隨便，快點結束。"})
		get_tree().process_frame.connect(queue_redraw, CONNECT_ONE_SHOT)
	else:
		_game.dialogue_panel.clear_history()
		_game.choice_panel.clear_choices()
	match _step:
		0:
			_heading.text = "生心理切換"
			_body.text = "點擊左方按鈕，或按 Q，自由切換遊玩模式。\n[color=#1766b1]調音[/color]：節奏遊戲\n[color=#be2537]對話[/color]：文字選項"
		1:
			_heading.text = "分數條"
			_body.text = "[color=#1766b1]快感度[/color]：調音模式中，正確操作會加分，反之扣分；快感度也會隨時間減少。\n[color=#be2537]親密度[/color]：對話模式中，選擇合適回覆會加分，反之扣分。\n兩者任一過低或過高都會進入不同結局。試著調整分數，解開所有結局吧！"
		2:
			_heading.text = "音遊"
			_body.text = "請在圓圈縮小時操作三種音符：\n[color=#dc313b]紅色「click」[/color]：單次點擊。\n[color=#347db4]藍色「slide」[/color]：按住並沿軌跡滑動。\n[color=#d88a00]黃色「👆」[/color]：在圓形內按住，左右滑動。"
			_make_samples()
		3:
			_heading.text = "對話"
			_body.text = "根據對話內容，選擇最合適的回覆。\n一段對話結束後，親密度會略微減少。避免一味地說話，適時切換模式吧！"
	_button_label.text = "回到故事" if _step == STEP_COUNT - 1 else "下一步"
	_layout()
	get_tree().process_frame.connect(_layout, CONNECT_ONE_SHOT)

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
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sample_notes.append(note)
	_position_notes()

func _position_notes() -> void:
	if _sample_notes.size() != 3:
		return
	var positions := [
		Vector2(size.x * 0.70, size.y * 0.36),
		Vector2(size.x * 0.50, size.y * 0.50),
		Vector2(size.x * 0.43, size.y * 0.59),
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
	var hole := Rect2()
	match _step:
		0:
			hole = _local_rect(_game.interaction_mode_toggle).grow(10.0)
		1:
			hole = _local_rect(_game.status_hud).grow(8.0)
		2:
			for note in _sample_notes:
				var note_rect := Rect2(note.position, note.size * note.scale)
				hole = note_rect if hole.size == Vector2.ZERO else hole.merge(note_rect)
			hole = hole.grow(12.0)
		3:
			hole = _local_rect(_game.dialogue_panel.current_speech_bubble)
			for button in [_game.choice_panel.choice_button_1, _game.choice_panel.choice_button_2]:
				if button != null and button.visible:
					hole = hole.merge(_local_rect(button))
			hole = hole.grow(12.0)
	hole = hole.intersection(Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(0, 0, size.x, hole.position.y), MASK_COLOR)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), MASK_COLOR)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), MASK_COLOR)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), MASK_COLOR)

func _local_rect(control: Control) -> Rect2:
	return Rect2(control.global_position - global_position, control.size * control.get_global_transform().get_scale())
