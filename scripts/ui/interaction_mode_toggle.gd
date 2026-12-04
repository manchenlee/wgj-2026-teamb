class_name InteractionModeToggle
extends Control

signal toggle_requested()

const PSYCHOLOGICAL_MODE := 0
const PHYSIOLOGICAL_MODE := 1
const TALK_NORMAL := preload("res://assets/art/ui/gameplay/btn_talk_normal.png")
const TALK_BADGE := preload("res://assets/art/ui/gameplay/dialogue_badge_no_text.png")
const MUSIC_NORMAL := preload("res://assets/art/ui/gameplay/btn_music_normal.png")
const MUSIC_BADGE := preload("res://assets/art/ui/gameplay/tuning_badge_no_text.png")
const CURRENT_POSITION := Vector2(26.0, 67.0)
const CURRENT_SIZE := Vector2(148.0, 148.0)
const OTHER_SIZE := Vector2(100.8, 100.8)
const MUSIC_ART_CENTER_X_RATIO := 110.5 / 240.0
const TALK_ART_CENTER_X_RATIO := 110.0 / 240.0
const BADGE_ART_CENTER_X_RATIO := 127.0 / 256.0
const MUSIC_ART_TOP_Y_RATIO := 36.0 / 230.0
const TALK_ART_TOP_Y_RATIO := 39.0 / 230.0
const TALK_BADGE_BOTTOM_Y_RATIO := 209.0 / 256.0
const MUSIC_BADGE_BOTTOM_Y_RATIO := 208.0 / 256.0
const Q_RIGHT_OFFSET_RATIO := 0.15
const Q_CENTER_IN_HINT := Vector2(39.0, 11.0)
const Q_PRESSED_SHADER := """
shader_type canvas_item;
uniform sampler2D letter_mask : filter_linear;
void fragment() {
	vec2 pixel = (UV - vec2(0.5)) * 32.0;
	float diamond_alpha = 1.0 - smoothstep(15.0, 16.0, abs(pixel.x) + abs(pixel.y));
	float letter_alpha = texture(letter_mask, UV).a;
	COLOR = vec4(1.0, 1.0, 1.0, diamond_alpha * (1.0 - letter_alpha));
}
"""
const SWITCH_DURATION := 0.32
const OTHER_ALPHA_IDLE := 0.5
const WARNING_PULSE_SPEED := 6.0
const WARNING_ALPHA_MIN := 0.25
const WARNING_ALPHA_MAX := 1.0
const WARNING_SCALE_MIN := 0.96
const WARNING_SCALE_MAX := 1.08

@onready var switch_hint_group: Control = $SwitchHintGroup
@onready var toggle_button: Button = $SwitchHintGroup/ToggleButton
@onready var key_diamond: Panel = $SwitchHintGroup/ToggleButton/KeyDiamond
@onready var key_letter: Label = $SwitchHintGroup/ToggleButton/KeyLetter
@onready var talk_button: TextureButton = $TalkButton
@onready var music_button: TextureButton = $MusicButton
@onready var talk_warning_overlay: TextureRect = $TalkButton/WarningOverlay
@onready var music_warning_overlay: TextureRect = $MusicButton/WarningOverlay

var _interaction_mode: int = PHYSIOLOGICAL_MODE
var _imbalance_warning_active: bool = false
var _lower_score_mode: int = -1
var _warning_pulse_time: float = 0.0
var _transition_tween: Tween
var _texture_swap_tween: Tween
var _other_position: Vector2
var _switch_hint_position: Vector2
var _q_switch_overlay: ColorRect


func _ready() -> void:
	_setup_q_switch_overlay()
	toggle_button.pressed.connect(_on_toggle_button_pressed)
	talk_button.pressed.connect(_on_toggle_button_pressed)
	music_button.pressed.connect(_on_toggle_button_pressed)
	_sync_presentation()


func _process(delta: float) -> void:
	_warning_pulse_time += delta
	var pulse_ratio := (cos(_warning_pulse_time * WARNING_PULSE_SPEED) + 1.0) * 0.5
	var other_button := talk_button if _interaction_mode == PHYSIOLOGICAL_MODE else music_button
	var warning_overlay := talk_warning_overlay if _lower_score_mode == PSYCHOLOGICAL_MODE else music_warning_overlay
	other_button.self_modulate.a = lerpf(OTHER_ALPHA_IDLE, 1.0, pulse_ratio)
	warning_overlay.modulate.a = lerpf(WARNING_ALPHA_MIN, WARNING_ALPHA_MAX, pulse_ratio)
	warning_overlay.scale = Vector2.ONE * lerpf(WARNING_SCALE_MIN, WARNING_SCALE_MAX, pulse_ratio)


func set_interaction_mode(mode: int) -> void:
	if mode != PSYCHOLOGICAL_MODE and mode != PHYSIOLOGICAL_MODE:
		push_warning("InteractionModeToggle received unsupported mode: %d" % mode)
		return
	if mode == _interaction_mode:
		return
	if _transition_tween and _transition_tween.is_running():
		_transition_tween.kill()
		_texture_swap_tween.kill()
		_sync_presentation()
	var previous_mode := _interaction_mode
	_interaction_mode = mode
	_animate_switch(previous_mode)


func get_interaction_mode() -> int:
	return _interaction_mode


func set_imbalance_warning(active: bool, lower_mode: int) -> void:
	if active and lower_mode != PSYCHOLOGICAL_MODE and lower_mode != PHYSIOLOGICAL_MODE:
		push_warning("InteractionModeToggle received unsupported lower mode: %d" % lower_mode)
		return
	var normalized_lower_mode := lower_mode if active else -1
	if _imbalance_warning_active == active and _lower_score_mode == normalized_lower_mode:
		return
	_imbalance_warning_active = active
	_lower_score_mode = normalized_lower_mode
	_warning_pulse_time = 0.0
	if not _transition_tween or not _transition_tween.is_running():
		_sync_presentation()


func is_imbalance_warning_active() -> bool:
	return _imbalance_warning_active


func get_lower_score_mode() -> int:
	return _lower_score_mode


func _on_toggle_button_pressed() -> void:
	toggle_requested.emit()


func _animate_switch(previous_mode: int) -> void:
	set_process(false)
	_set_q_switching(true)
	_reset_warning_overlays()
	_apply_textures(previous_mode)
	var current_button := music_button if previous_mode == PHYSIOLOGICAL_MODE else talk_button
	var other_button := talk_button if previous_mode == PHYSIOLOGICAL_MODE else music_button
	current_button.disabled = true
	other_button.disabled = true
	_transition_tween = create_tween().set_parallel(true)
	_transition_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_transition_tween.tween_property(current_button, "position", _other_position, SWITCH_DURATION)
	_transition_tween.tween_property(current_button, "size", OTHER_SIZE, SWITCH_DURATION)
	_transition_tween.tween_property(other_button, "position", CURRENT_POSITION, SWITCH_DURATION)
	_transition_tween.tween_property(other_button, "size", CURRENT_SIZE, SWITCH_DURATION)
	_transition_tween.set_parallel(false)
	_transition_tween.tween_callback(_sync_presentation)
	_texture_swap_tween = create_tween()
	_texture_swap_tween.tween_interval(SWITCH_DURATION * 0.5)
	_texture_swap_tween.tween_callback(_apply_textures.bind(_interaction_mode))


func _sync_presentation() -> void:
	_set_q_switching(false)
	_calculate_vertical_layout()
	var current_button := music_button if _interaction_mode == PHYSIOLOGICAL_MODE else talk_button
	var other_button := talk_button if _interaction_mode == PHYSIOLOGICAL_MODE else music_button
	current_button.z_index = 1
	other_button.z_index = 0
	switch_hint_group.z_index = 2
	current_button.position = CURRENT_POSITION
	current_button.size = CURRENT_SIZE
	other_button.position = _other_position
	other_button.size = OTHER_SIZE
	switch_hint_group.position = _switch_hint_position
	for button: TextureButton in [talk_button, music_button]:
		button.disabled = false
	_reset_warning_overlays()
	_apply_textures(_interaction_mode)
	set_process(_imbalance_warning_active and _lower_score_mode != _interaction_mode)


func _reset_warning_overlays() -> void:
	for overlay: TextureRect in [talk_warning_overlay, music_warning_overlay]:
		overlay.modulate = Color.WHITE
		overlay.scale = Vector2.ONE
		overlay.pivot_offset = overlay.size * 0.5


func _calculate_vertical_layout() -> void:
	# The visible diamonds are offset within their texture canvases.
	var current_center_ratio := MUSIC_ART_CENTER_X_RATIO if _interaction_mode == PHYSIOLOGICAL_MODE else TALK_ART_CENTER_X_RATIO
	var current_art_center_x := CURRENT_POSITION.x + CURRENT_SIZE.x * current_center_ratio
	_other_position = Vector2(current_art_center_x - OTHER_SIZE.x * BADGE_ART_CENTER_X_RATIO, 0.0)
	var current_top_ratio := MUSIC_ART_TOP_Y_RATIO if _interaction_mode == PHYSIOLOGICAL_MODE else TALK_ART_TOP_Y_RATIO
	var other_bottom_ratio := TALK_BADGE_BOTTOM_Y_RATIO if _interaction_mode == PHYSIOLOGICAL_MODE else MUSIC_BADGE_BOTTOM_Y_RATIO
	var current_art_top_y := CURRENT_POSITION.y + CURRENT_SIZE.y * current_top_ratio
	var other_art_bottom_y := _other_position.y + OTHER_SIZE.y * other_bottom_ratio
	var q_center := Vector2(
		CURRENT_POSITION.x + CURRENT_SIZE.x * (0.5 + Q_RIGHT_OFFSET_RATIO),
		(other_art_bottom_y + current_art_top_y) * 0.5
	)
	_switch_hint_position = q_center - Q_CENTER_IN_HINT


func _setup_q_switch_overlay() -> void:
	var mask_viewport := SubViewport.new()
	mask_viewport.size = Vector2i(32, 32)
	mask_viewport.transparent_bg = true
	mask_viewport.disable_3d = true
	mask_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(mask_viewport)
	var mask_letter := key_letter.duplicate() as Label
	mask_letter.position = Vector2.ZERO
	mask_viewport.add_child(mask_letter)
	var shader := Shader.new()
	shader.code = Q_PRESSED_SHADER
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	shader_material.set_shader_parameter("letter_mask", mask_viewport.get_texture())
	_q_switch_overlay = ColorRect.new()
	_q_switch_overlay.size = Vector2(32.0, 32.0)
	_q_switch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_q_switch_overlay.material = shader_material
	_q_switch_overlay.visible = false
	toggle_button.add_child(_q_switch_overlay)


func _set_q_switching(switching: bool) -> void:
	key_diamond.visible = not switching
	key_letter.visible = not switching
	_q_switch_overlay.visible = switching


func _apply_textures(current_mode: int) -> void:
	var talk_is_current := current_mode == PSYCHOLOGICAL_MODE
	var talk_is_lower := _imbalance_warning_active and _lower_score_mode == PSYCHOLOGICAL_MODE
	var music_is_lower := _imbalance_warning_active and _lower_score_mode == PHYSIOLOGICAL_MODE
	var talk_texture: Texture2D = TALK_NORMAL if talk_is_current else TALK_BADGE
	var music_texture: Texture2D = MUSIC_BADGE if talk_is_current else MUSIC_NORMAL
	talk_button.texture_normal = talk_texture
	talk_button.texture_hover = talk_texture
	talk_button.texture_pressed = talk_texture
	music_button.texture_normal = music_texture
	music_button.texture_hover = music_texture
	music_button.texture_pressed = music_texture
	talk_button.self_modulate = Color.WHITE if talk_is_current else Color(1.0, 1.0, 1.0, OTHER_ALPHA_IDLE)
	music_button.self_modulate = Color(1.0, 1.0, 1.0, OTHER_ALPHA_IDLE) if talk_is_current else Color.WHITE
	talk_warning_overlay.visible = talk_is_lower and not talk_is_current
	music_warning_overlay.visible = music_is_lower and talk_is_current
	talk_button.tooltip_text = LocaleService.ui("code.talk_current_tooltip" if talk_is_current else "code.talk_switch_tooltip")
	music_button.tooltip_text = LocaleService.ui("code.music_switch_tooltip" if talk_is_current else "code.music_current_tooltip")
