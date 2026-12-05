extends Control

signal continue_pressed
signal skip_pressed
signal safe_word_requested
signal game_requested
signal tutorial_requested

const OPENING_DATA_PATH := "res://assets/dialogue/opening.json"
const SAFE_WORD_SCREEN_PATH := "res://scenes/screens/SafeWordScreen.tscn"
const DEFAULT_BACKGROUND_PATH := "res://assets/art/background/curtain.jpg"
const DEFAULT_OPENING_EXPRESSION := "neutral"
const CHOICE_BUTTON_SCENE := preload("res://scenes/components/DialogueChoiceButton.tscn")
const CHOICE_BUTTON_WIDTH := 720.0
const CHOICE_HORIZONTAL_INSETS := 144.0
const POSE_FADE_DURATION := 1.1

enum TutorialReturn { FIRST_BRANCH, SECOND_BRANCH }

@onready var background: TextureRect = $Background
@onready var backdrop_tint: ColorRect = $BackdropTint
@onready var character_stage: Control = $CharacterStage
@onready var character_glow_root: Control = $CharacterStage/CharacterPivot/GlowRoot
@onready var character_root: Control = $CharacterStage/CharacterPivot/CharacterRoot
@onready var opening_tentacles: TextureRect = $OpeningTentacles
@onready var clothes_rustle: AudioStreamPlayer = $ClothesRustle
@onready var dialogue_bubble: CurrentSpeechBubble = $DialogueUi/CurrentSpeechBubble
@onready var speaker_label: Label = $DialogueUi/CurrentSpeechBubble/SpeakerLabel
@onready var dialogue_label: Label = $DialogueUi/CurrentSpeechBubble/MarginContainer/TextLabel
@onready var _dialogue_ui: Control = $DialogueUi
@onready var _skip_button_root: Control = $SkipButtonRoot
@onready var _skip_button: Button = $SkipButtonRoot/SkipButton
@onready var _ui_hint: Control = $UiHint
@onready var _ui_hint_label: Label = $UiHint/ActionLabel

var _entries: Array = []
var _current_entry_index := -1
var start_step_id: String = ""
var safe_word_completed := false
var safe_word: String = ""
var _active_branch: TutorialReturn = TutorialReturn.FIRST_BRANCH
var _tutorial_return_branch: TutorialReturn = TutorialReturn.FIRST_BRANCH
var _transition_requested := false
var _choice_generation := 0
var _choice_buttons: VBoxContainer
var _injected_steps: Array = []
var _base_sprite: TextureRect
var _base_glow_sprite: TextureRect
var _layer_sprites: Dictionary = {}
var _layer_glow_sprites: Dictionary = {}
var _background_texture_cache: Dictionary = {}
var _character_texture_cache: Dictionary = {}
var _shake_tween: Tween
var _glow_tween: Tween
var _fade_tween: Tween
var _tentacles_tween: Tween
var _interlude_tween: Tween
var _interlude_running := false
var _skip_hover_tween: Tween
var _pivot_rest_position := Vector2.ZERO
var _current_character_offset := Vector2.ZERO
var _current_character_scale := Vector2.ONE
var _current_expression: String = DEFAULT_OPENING_EXPRESSION
var _background_faded := false
var _pose_transition_complete := false
var _skip_button_base_scale := Vector2.ONE
var _ui_hidden := false
var _ui_hint_tween: Tween
var _default_bubble_minimum_size: Vector2

func _ready() -> void:
	_default_bubble_minimum_size = dialogue_bubble.minimum_bubble_size
	_ui_hidden = false
	_dialogue_ui.show()
	_skip_button_root.show()
	_show_ui_hint()
	_base_sprite = _create_stage_sprite("base")
	_base_glow_sprite = _create_stage_sprite("base_glow", true)
	_skip_button.mouse_entered.connect(_on_skip_mouse_entered)
	_skip_button.mouse_exited.connect(_on_skip_mouse_exited)
	_skip_button.pressed.connect(_on_skip_pressed)
	_skip_button_base_scale = _skip_button_root.scale
	_skip_button_root.pivot_offset = _skip_button_root.size * 0.5
	resized.connect(_layout_character_stage)
	background.resized.connect(_layout_background)
	_load_opening_script()
	_active_branch = TutorialReturn.SECOND_BRANCH if safe_word_completed else TutorialReturn.FIRST_BRANCH
	_choice_buttons = $DialogueUi/ChoiceButtons
	resized.connect(_layout_dialogue_ui)
	_layout_character_stage()
	_layout_background()
	_layout_dialogue_ui()
	if not start_step_id.is_empty():
		_current_entry_index = _find_step_index(start_step_id)
		if _current_entry_index < _entries.size():
			_apply_entry(_entries[_current_entry_index] as Dictionary)
	else:
		_advance_script()

func _unhandled_input(event: InputEvent) -> void:
	if _ui_hidden:
		return
	if event.is_echo():
		return
	if event.is_action_pressed("ui_accept"):
		advance_input_handled()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_ui") and not event.is_echo():
		_toggle_ui()
		get_viewport().set_input_as_handled()
		return
	if _ui_hidden:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton):
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _skip_button.get_global_rect().has_point(event.position):
		return
	for button in _choice_buttons.get_children():
		if button is BaseButton and button.get_global_rect().has_point(event.position):
			return
	advance_input_handled()

func advance_input_handled() -> void:
	get_viewport().set_input_as_handled()
	if _ui_hidden:
		return
	if _interlude_running:
		return
	if dialogue_bubble.visible and dialogue_bubble.is_streaming():
		dialogue_bubble.finish_dialogue_stream()
		return
	_advance_script()

func _on_skip_pressed() -> void:
	get_viewport().set_input_as_handled()
	if _ui_hidden or _transition_requested:
		return
	if safe_word_completed:
		_request_game_transition()
		return
	_transition_requested = true
	if skip_pressed.get_connections().is_empty():
		get_tree().change_scene_to_file(SAFE_WORD_SCREEN_PATH)
		return
	skip_pressed.emit()

func _toggle_ui() -> void:
	_ui_hidden = not _ui_hidden
	_dialogue_ui.visible = not _ui_hidden
	_skip_button_root.visible = not _ui_hidden
	_show_ui_hint()

func _show_ui_hint() -> void:
	if _ui_hint_tween != null:
		_ui_hint_tween.kill()
	_ui_hint_label.text = LocaleService.ui("code.opening_show_ui_hint" if _ui_hidden else "code.opening_hide_ui_hint")
	_ui_hint.modulate.a = 0.8
	_ui_hint_tween = create_tween()
	_ui_hint_tween.tween_interval(2.0)
	_ui_hint_tween.tween_property(_ui_hint, "modulate:a", 0.0, 0.3)

func _on_skip_mouse_entered() -> void:
	if _skip_hover_tween != null:
		_skip_hover_tween.kill()
	_skip_hover_tween = create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
	_skip_hover_tween.tween_property(_skip_button_root, "scale", _skip_button_base_scale * 1.04, 0.15)
	_skip_hover_tween.tween_property(_skip_button_root, "modulate", Color(1.08, 1.08, 1.08, 1.0), 0.15)

func _on_skip_mouse_exited() -> void:
	if _skip_hover_tween != null:
		_skip_hover_tween.kill()
	_skip_hover_tween = create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
	_skip_hover_tween.tween_property(_skip_button_root, "scale", _skip_button_base_scale, 0.15)
	_skip_hover_tween.tween_property(_skip_button_root, "modulate", Color.WHITE, 0.15)

func _advance_script() -> void:
	if _transition_requested:
		return
	if _entries.is_empty():
		_transition_requested = true
		continue_pressed.emit()
		return

	if _current_entry_index >= 0:
		var current_entry: Dictionary = _entries[_current_entry_index]
		if current_entry.has("choices"):
			return
		match str(current_entry.get("action", "")):
			"safe_word":
				_transition_requested = true
				safe_word_requested.emit()
				return
			"pose_transition":
				if not _pose_transition_complete:
					_play_pose_interlude(str(current_entry.get("id", "")))
					return
			"game":
				_request_game_transition()
				return
		if str(current_entry.get("id", "")) == "r42":
			_active_branch = _tutorial_return_branch
	var next_index := _current_entry_index + 1
	if _current_entry_index >= 0:
		var next_id := str((_entries[_current_entry_index] as Dictionary).get("next", ""))
		if not next_id.is_empty():
			next_index = _find_step_index(next_id)
	if next_index >= _entries.size():
		_transition_requested = true
		continue_pressed.emit()
		return

	_current_entry_index = next_index
	var entry_variant: Variant = _entries[_current_entry_index]
	if entry_variant is Dictionary:
		var entry: Dictionary = entry_variant
		_apply_entry(entry)

func _request_game_transition() -> void:
	if _transition_requested:
		return
	_transition_requested = true
	game_requested.emit()

func _load_opening_script() -> void:
	_entries.clear()
	if not _injected_steps.is_empty():
		_entries = _injected_steps.duplicate(true)
		return
	var opening_path := LocaleService.dialogue_path("opening")
	if not FileAccess.file_exists(opening_path):
		push_warning("Opening dialogue file not found: %s" % OPENING_DATA_PATH)
		return

	var raw_text := FileAccess.get_file_as_string(opening_path)
	if raw_text.is_empty():
		push_warning("Opening dialogue file is empty: %s" % OPENING_DATA_PATH)
		return

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("Opening dialogue file has invalid JSON structure: %s" % OPENING_DATA_PATH)
		return

	var root: Dictionary = parsed
	var steps: Variant = root.get("steps", [])
	if not (steps is Array):
		push_warning("Opening dialogue steps field is not an array: %s" % OPENING_DATA_PATH)
		return

	_entries = (steps as Array).duplicate(true)

func set_dialogue_steps(steps: Array, _chapter: String) -> void:
	_injected_steps = steps.duplicate(true)

func _apply_entry(entry: Dictionary) -> void:
	if bool(entry.get("non_dialogue", false)):
		_advance_script()
		return
	if _interlude_running and not bool(entry.get("auto_interlude", false)) and _interlude_tween != null:
		_interlude_tween.kill()
	_reset_effect_state()
	_apply_background(str(entry.get("background", DEFAULT_BACKGROUND_PATH)))
	_apply_backdrop_tint(entry.get("backdrop_tint", null))
	_apply_character(entry.get("character", {}))
	if bool(entry.get("fade_background", false)):
		_background_faded = true
		var background_tween := create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
		background_tween.tween_property(background, "modulate:a", 0.0, 0.7)
		background_tween.tween_property(backdrop_tint, "modulate:a", 0.0, 0.7)
	if bool(entry.get("auto_interlude", false)):
		_show_entry_choices(entry)
		_play_tentacle_interlude(str(entry.get("id", "")))
		return
	_interlude_running = false
	dialogue_bubble.modulate.a = 1.0
	dialogue_bubble.visible = not bool(entry.get("hide_dialogue", false))
	if dialogue_bubble.visible:
		_apply_dialogue(entry)
	_apply_tentacles(str(entry.get("tentacles", "")))
	_apply_effects(entry.get("effects", []))
	_show_entry_choices(entry)

func _play_pose_interlude(step_id: String) -> void:
	_interlude_running = true
	dialogue_bubble.finish_dialogue_stream()
	clothes_rustle.play()
	var old_texture := _base_sprite.texture
	var old_sprite := _make_transition_sprite(old_texture)
	_apply_base_character("res://assets/art/character/sitting/surprised_no_highlight.png")
	_apply_layers([{"id": "tail", "path": "res://assets/art/character/sitting/tail_2.tres"}])
	_base_sprite.modulate.a = 0.0
	var tail_sprite := _layer_sprites["tail"] as TextureRect
	tail_sprite.modulate.a = 0.0
	_apply_tentacles("fade_out")
	var transition := create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
	transition.tween_property(dialogue_bubble, "modulate:a", 0.0, 0.25)
	transition.tween_property(_base_sprite, "modulate:a", 1.0, POSE_FADE_DURATION)
	transition.tween_property(tail_sprite, "modulate:a", 1.0, POSE_FADE_DURATION)
	transition.tween_property(old_sprite, "modulate:a", 0.0, POSE_FADE_DURATION)
	transition.chain().tween_callback(func() -> void:
		old_sprite.queue_free()
		if _current_step_id() == step_id and not _transition_requested:
			_pose_transition_complete = true
			_interlude_running = false
			_advance_script()
	)

func _make_transition_sprite(texture: Texture2D) -> TextureRect:
	var sprite := _create_stage_sprite("transition_pose")
	sprite.texture = texture
	sprite.z_index = 1
	return sprite

func _play_tentacle_interlude(step_id: String) -> void:
	if _interlude_tween != null and _interlude_tween.is_running():
		_interlude_tween.kill()
	_interlude_running = true
	dialogue_bubble.visible = true
	dialogue_bubble.finish_dialogue_stream()
	_interlude_tween = create_tween()
	_interlude_tween.tween_property(dialogue_bubble, "modulate:a", 0.0, 0.2)
	_interlude_tween.tween_callback(func() -> void:
		if _current_step_id() != step_id:
			return
		dialogue_bubble.visible = false
		dialogue_bubble.modulate.a = 1.0
		_apply_tentacles("show")
	)
	_interlude_tween.tween_interval(1.0)
	_interlude_tween.tween_callback(func() -> void:
		if _transition_requested or _current_step_id() != step_id:
			return
		_interlude_running = false
		_advance_script()
	)

func _current_step_id() -> String:
	if _current_entry_index < 0 or _current_entry_index >= _entries.size():
		return ""
	return str((_entries[_current_entry_index] as Dictionary).get("id", ""))

func _find_step_index(step_id: String) -> int:
	for index in range(_entries.size()):
		if str((_entries[index] as Dictionary).get("id", "")) == step_id:
			return index
	push_error("Opening step not found: %s" % step_id)
	return _entries.size()

func _show_entry_choices(entry: Dictionary) -> void:
	_choice_generation += 1
	var generation := _choice_generation
	for button in _choice_buttons.get_children():
		(button as BaseButton).disabled = true
		button.queue_free()
	var choices := entry.get("choices", []) as Array
	if str(entry.get("id", "")) == "r37" and _active_branch == TutorialReturn.SECOND_BRANCH:
		choices = entry.get("choices_after_safe_word", []) as Array
	for choice_variant in choices:
		var choice := choice_variant as Dictionary
		var entry_id := str(entry.get("id", ""))
		var button := CHOICE_BUTTON_SCENE.instantiate() as TextureButton
		(button.get_node("Label") as Label).text = str(choice.get("text", ""))
		_choice_buttons.add_child(button)
		button.custom_minimum_size.x = minf(CHOICE_BUTTON_WIDTH, maxf(120.0, size.x - CHOICE_HORIZONTAL_INSETS))
		var target_id := str(choice.get("next", ""))
		var choice_id := str(choice.get("id", ""))
		button.pressed.connect(func() -> void:
			if _ui_hidden or _transition_requested or generation != _choice_generation or str((_entries[_current_entry_index] as Dictionary).get("id", "")) != entry_id:
				return
			if dialogue_bubble.is_streaming():
				dialogue_bubble.finish_dialogue_stream()
				return
			if choice_id == "tutorial":
				_tutorial_return_branch = _active_branch
				tutorial_requested.emit()
				return
			_current_entry_index = _find_step_index(target_id)
			_apply_entry(_entries[_current_entry_index] as Dictionary)
		)

func _layout_dialogue_ui() -> void:
	if not is_node_ready():
		return
	dialogue_bubble.max_width = minf(1000.0, maxf(120.0, size.x - 56.0))
	dialogue_bubble.resolve_size()
	dialogue_bubble.position = Vector2(
		(size.x - dialogue_bubble.size.x) * 0.5,
		maxf(88.0, size.y - dialogue_bubble.size.y - 28.0)
	)
	var choice_width := minf(CHOICE_BUTTON_WIDTH, maxf(120.0, size.x - CHOICE_HORIZONTAL_INSETS))
	for button in _choice_buttons.get_children():
		if button is TextureButton:
			button.custom_minimum_size.x = choice_width
			button.size.x = choice_width
	_choice_buttons.custom_minimum_size.x = choice_width
	_choice_buttons.size.x = choice_width
	_choice_buttons.position = Vector2(
		dialogue_bubble.position.x + dialogue_bubble.size.x - choice_width,
		dialogue_bubble.position.y - 210.0
	)

func _apply_background(path: String) -> void:
	var texture := _load_texture(path, _background_texture_cache)
	if texture != null:
		background.texture = texture

func _apply_backdrop_tint(tint_value: Variant) -> void:
	if tint_value == null:
		backdrop_tint.color = Color(0.05, 0.03, 0.05, 0.36)
		return
	backdrop_tint.color = _parse_color(tint_value, Color(0.05, 0.03, 0.05, 0.36))

func _apply_dialogue(entry: Dictionary) -> void:
	var speaker_value: Variant = entry.get("speaker", null)
	var speaker_text := "" if speaker_value == null else str(speaker_value)
	dialogue_bubble.set_speaker_text(LocaleService.display_speaker(speaker_text))
	dialogue_bubble.set_dialogue_text(str(entry.get("text", "")).replace("{safe_word}", safe_word))
	call_deferred("_fit_dialogue_bubble_to_text")

func _fit_dialogue_bubble_to_text() -> void:
	if not is_node_ready():
		return
	var bubble_height := _default_bubble_minimum_size.y
	if LocaleService.current_locale() == LocaleService.ENGLISH:
		bubble_height = maxf(bubble_height, ceilf(
			dialogue_label.get_combined_minimum_size().y
			+ dialogue_bubble.text_margins.y + dialogue_bubble.text_margins.w
		))
	if not is_equal_approx(dialogue_bubble.minimum_bubble_size.y, bubble_height):
		dialogue_bubble.minimum_bubble_size = Vector2(_default_bubble_minimum_size.x, bubble_height)
		_layout_dialogue_ui()

func _apply_tentacles(cue: String) -> void:
	if _tentacles_tween != null and _tentacles_tween.is_running():
		_tentacles_tween.kill()
	match cue:
		"hold":
			if opening_tentacles.visible:
				opening_tentacles.modulate.a = 1.0
				opening_tentacles.position = Vector2.ZERO
		"show", "fade_in":
			opening_tentacles.visible = true
			opening_tentacles.modulate.a = 0.0
			opening_tentacles.position = Vector2(0.0, 36.0) if cue == "show" else Vector2.ZERO
			_tentacles_tween = create_tween().set_parallel(true)
			_tentacles_tween.tween_property(opening_tentacles, "modulate:a", 1.0, 0.45)
			_tentacles_tween.tween_property(opening_tentacles, "position", Vector2.ZERO, 0.45)
		"fade_out":
			if opening_tentacles.visible:
				_tentacles_tween = create_tween()
				_tentacles_tween.tween_property(opening_tentacles, "modulate:a", 0.0, 0.45)
				_tentacles_tween.tween_callback(func() -> void: opening_tentacles.visible = false)
		_:
			opening_tentacles.visible = false
			opening_tentacles.modulate.a = 0.0
			opening_tentacles.position = Vector2.ZERO

func _apply_character(character_data_variant: Variant) -> void:
	if not (character_data_variant is Dictionary):
		return

	var character_data: Dictionary = character_data_variant
	var is_character_visible := bool(character_data.get("visible", true))
	character_stage.visible = is_character_visible
	if not is_character_visible:
		return

	var base_path := str(character_data.get("base", ""))
	if base_path.contains("{expression}"):
		var expression := str(character_data.get("expression", _current_expression))
		if expression.is_empty():
			expression = _current_expression
		base_path = base_path.replace("{expression}", expression)
		_current_expression = expression
	_apply_base_character(base_path)
	if bool(character_data.get("clear_layers", false)):
		_clear_all_layers()
	_current_character_offset = _parse_vector2(character_data.get("offset", Vector2.ZERO), Vector2.ZERO)
	_current_character_scale = _parse_vector2(character_data.get("scale", Vector2.ONE), Vector2.ONE)
	character_root.position = _pivot_rest_position + _current_character_offset
	character_root.scale = _current_character_scale
	character_glow_root.position = _pivot_rest_position + _current_character_offset
	character_glow_root.scale = _current_character_scale
	_apply_layers(character_data.get("layers", []))

func _apply_base_character(path: String) -> void:
	if path.is_empty():
		return
	var texture := _load_texture(path, _character_texture_cache)
	if texture == null:
		return
	_configure_sprite(_base_sprite, texture, Vector2.ZERO, Vector2.ONE, Color.WHITE, 0)
	_configure_sprite(_base_glow_sprite, texture, Vector2.ZERO, Vector2.ONE, Color.WHITE, 0)

func _apply_layers(layers_variant: Variant) -> void:
	if not (layers_variant is Array):
		return

	for layer_variant in layers_variant:
		if not (layer_variant is Dictionary):
			continue
		var layer: Dictionary = layer_variant
		var layer_id := str(layer.get("id", "layer_%s" % _layer_sprites.size()))
		var action := str(layer.get("action", "set"))
		if action == "remove":
			_remove_layer(layer_id)
			continue
		if action == "clear":
			_clear_all_layers()
			continue
		var path := str(layer.get("path", ""))
		if path.is_empty():
			continue
		var texture := _load_texture(path, _character_texture_cache)
		if texture == null:
			continue
		var sprite := _ensure_layer_sprite(layer_id, false)
		var glow_sprite := _ensure_layer_sprite(layer_id, true)
		var offset := _parse_vector2(layer.get("offset", Vector2.ZERO), Vector2.ZERO)
		var scale_value := _parse_vector2(layer.get("scale", Vector2.ONE), Vector2.ONE)
		var layer_modulate := _parse_color(layer.get("modulate", Color.WHITE), Color.WHITE)
		var layer_z_index := int(layer.get("z_index", 0))
		_configure_sprite(sprite, texture, offset, scale_value, layer_modulate, layer_z_index)
		_configure_sprite(glow_sprite, texture, offset, scale_value, layer_modulate, layer_z_index)

func _apply_effects(effects_variant: Variant) -> void:
	if not (effects_variant is Array):
		return
	for effect_variant in effects_variant:
		if effect_variant is String:
			_apply_effect({"type": effect_variant})
		elif effect_variant is Dictionary:
			_apply_effect(effect_variant)

func _apply_effect(effect_data: Dictionary) -> void:
	var effect_type := str(effect_data.get("type", "")).to_lower()
	match effect_type:
		"fade_in":
			_play_fade_in_effect(
				float(effect_data.get("duration", 0.45)),
				float(effect_data.get("from", 0.0)),
				float(effect_data.get("to", 1.0))
			)
		"shake":
			_play_shake_effect(
				float(effect_data.get("duration", 0.4)),
				float(effect_data.get("strength", 18.0)),
				int(effect_data.get("loops", 4))
			)
		"glow":
			_play_glow_effect(
				float(effect_data.get("duration", 0.8)),
				float(effect_data.get("strength", 0.75)),
				_parse_color(effect_data.get("color", "#fff1c9"), Color(1.0, 0.95, 0.79, 1.0))
			)
		"flash":
			_play_flash_effect(
				float(effect_data.get("duration", 0.18)),
				_parse_color(effect_data.get("color", "#fff8ea"), Color(1.0, 0.97, 0.92, 1.0))
			)

func _play_shake_effect(duration: float, strength: float, loops: int) -> void:
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()
	background.position = Vector2.ZERO
	background.scale = Vector2.ONE * (1.005 + 2.0 * absf(strength) / maxf(background.size.x, 1.0))
	_shake_tween = create_tween()
	_shake_tween.set_parallel(false)
	var segment_duration := maxf(duration / max(loops * 2, 1), 0.03)
	for loop_index in range(max(loops, 1)):
		var offset := Vector2(strength if loop_index % 2 == 0 else -strength, 0.0)
		_shake_tween.tween_property(background, "position", offset, segment_duration)
		_shake_tween.tween_property(background, "position", Vector2.ZERO, segment_duration)
	_shake_tween.tween_callback(func() -> void: background.scale = Vector2.ONE)

func _play_glow_effect(duration: float, strength: float, glow_color: Color) -> void:
	if _glow_tween != null and _glow_tween.is_running():
		_glow_tween.kill()
	for node in _layer_glow_sprites.values():
		if node is TextureRect:
			node.modulate = glow_color
	_base_glow_sprite.modulate = glow_color
	character_glow_root.modulate.a = 0.0
	character_glow_root.scale = _current_character_scale
	_glow_tween = create_tween()
	_glow_tween.set_parallel(true)
	_glow_tween.tween_property(character_glow_root, "modulate:a", clampf(strength, 0.0, 1.0), duration * 0.4)
	_glow_tween.tween_property(character_glow_root, "scale", _current_character_scale * 1.04, duration * 0.4)
	_glow_tween.chain().tween_property(character_glow_root, "modulate:a", 0.0, duration * 0.6)
	_glow_tween.parallel().tween_property(character_glow_root, "scale", _current_character_scale, duration * 0.6)

func _play_flash_effect(duration: float, flash_color: Color) -> void:
	var flash_rect := ColorRect.new()
	flash_rect.color = flash_color
	flash_rect.modulate.a = 0.0
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(flash_rect)
	move_child(flash_rect, get_child_count() - 1)
	var tween := create_tween()
	tween.tween_property(flash_rect, "modulate:a", 0.82, duration * 0.35)
	tween.tween_property(flash_rect, "modulate:a", 0.0, duration * 0.65)
	tween.tween_callback(flash_rect.queue_free)

func _play_fade_in_effect(duration: float, from_alpha: float, to_alpha: float) -> void:
	if _fade_tween != null and _fade_tween.is_running():
		_fade_tween.kill()
	character_root.modulate.a = clampf(from_alpha, 0.0, 1.0)
	_fade_tween = create_tween()
	_fade_tween.tween_property(character_root, "modulate:a", clampf(to_alpha, 0.0, 1.0), maxf(duration, 0.01))

func _reset_effect_state() -> void:
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()
	if _glow_tween != null and _glow_tween.is_running():
		_glow_tween.kill()
	if _fade_tween != null and _fade_tween.is_running():
		_fade_tween.kill()
	background.position = Vector2.ZERO
	background.scale = Vector2.ONE
	character_root.position = _pivot_rest_position + _current_character_offset
	character_root.modulate.a = 1.0
	character_glow_root.position = _pivot_rest_position + _current_character_offset
	character_glow_root.modulate.a = 0.0
	character_glow_root.scale = _current_character_scale

func _layout_character_stage() -> void:
	if not is_node_ready():
		return
	_pivot_rest_position = Vector2.ZERO
	character_root.position = _pivot_rest_position + _current_character_offset
	character_glow_root.position = _pivot_rest_position + _current_character_offset

func _layout_background() -> void:
	background.pivot_offset = background.size * 0.5

func _create_stage_sprite(node_name: String, is_glow: bool = false) -> TextureRect:
	var sprite := TextureRect.new()
	sprite.name = node_name
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_SCALE
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.anchor_left = 0.0
	sprite.anchor_top = 0.0
	sprite.anchor_right = 1.0
	sprite.anchor_bottom = 1.0
	sprite.offset_left = 0.0
	sprite.offset_top = 0.0
	sprite.offset_right = 0.0
	sprite.offset_bottom = 0.0
	sprite.visible = not is_glow
	var parent := character_glow_root if is_glow else character_root
	parent.add_child(sprite)
	if is_glow:
		sprite.visible = true
		sprite.modulate.a = 0.0
	return sprite

func _ensure_layer_sprite(layer_id: String, is_glow: bool) -> TextureRect:
	var source := _layer_glow_sprites if is_glow else _layer_sprites
	if source.has(layer_id):
		return source[layer_id]
	var sprite := _create_stage_sprite(layer_id, is_glow)
	source[layer_id] = sprite
	return sprite

func _remove_layer(layer_id: String) -> void:
	if _layer_sprites.has(layer_id):
		(_layer_sprites[layer_id] as TextureRect).queue_free()
		_layer_sprites.erase(layer_id)
	if _layer_glow_sprites.has(layer_id):
		(_layer_glow_sprites[layer_id] as TextureRect).queue_free()
		_layer_glow_sprites.erase(layer_id)

func _clear_all_layers() -> void:
	for node in _layer_sprites.values():
		if node is TextureRect:
			node.queue_free()
	for node in _layer_glow_sprites.values():
		if node is TextureRect:
			node.queue_free()
	_layer_sprites.clear()
	_layer_glow_sprites.clear()

func _configure_sprite(
	sprite: TextureRect,
	texture: Texture2D,
	offset: Vector2,
	scale_value: Vector2,
	sprite_modulate: Color,
	sprite_z_index: int
) -> void:
	sprite.texture = texture
	sprite.position = offset
	sprite.scale = scale_value
	sprite.modulate = sprite_modulate
	sprite.z_index = sprite_z_index

func _load_texture(path: String, cache: Dictionary) -> Texture2D:
	if path.is_empty():
		return null
	if cache.has(path):
		return cache[path]
	if not ResourceLoader.exists(path):
		push_warning("Texture resource not found: %s" % path)
		return null
	var texture := load(path) as Texture2D
	if texture != null:
		cache[path] = texture
	return texture

func _parse_vector2(value: Variant, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	if value is Dictionary:
		return Vector2(float(value.get("x", fallback.x)), float(value.get("y", fallback.y)))
	return fallback

func _parse_color(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value
	if value is String:
		var color_string := String(value)
		if color_string.is_valid_html_color():
			return Color.from_string(color_string, fallback)
	if value is Array and value.size() >= 3:
		var alpha := float(value[3]) if value.size() >= 4 else 1.0
		return Color(float(value[0]), float(value[1]), float(value[2]), alpha)
	if value is Dictionary:
		return Color(
			float(value.get("r", fallback.r)),
			float(value.get("g", fallback.g)),
			float(value.get("b", fallback.b)),
			float(value.get("a", fallback.a))
		)
	return fallback
