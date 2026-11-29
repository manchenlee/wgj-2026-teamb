class_name InteractionModeToggle
extends Control

signal toggle_requested()

const PSYCHOLOGICAL_MODE := 0
const PHYSIOLOGICAL_MODE := 1
const TALK_CLICKED := preload("res://assets/art/ui/gameplay/btn_talk_clicked.png")
const TALK_BADGE := preload("res://assets/art/ui/gameplay/dialogue_badge_no_text.png")
const MUSIC_CLICKED := preload("res://assets/art/ui/gameplay/btn_music_clicked.png")
const MUSIC_BADGE := preload("res://assets/art/ui/gameplay/tuning_badge_no_text.png")
const CURRENT_POSITION := Vector2(46.0, 29.0)
const CURRENT_SIZE := Vector2(148.0, 148.0)
const OTHER_SIZE := Vector2(84.0, 84.0)
const ACTIVE_TEXTURE_SIZE := 200.0
const ACTIVE_EDGE_TOP := Vector2(99.0, 26.0)
const ACTIVE_EDGE_LEFT := Vector2(31.0, 94.0)
const INACTIVE_TEXTURE_SIZE := 256.0
const INACTIVE_VISIBLE_DIAMETER := 174.0
const Q_DIAMOND_SIDE := 22.0
const EDGE_OUTLINE_GAP := 3.0
const DIAMOND_GAP := 4.0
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
	_calculate_edge_layout()
	_setup_q_switch_overlay()
	toggle_button.pressed.connect(_on_toggle_button_pressed)
	talk_button.pressed.connect(_on_toggle_button_pressed)
	music_button.pressed.connect(_on_toggle_button_pressed)
	_sync_presentation()


func _process(delta: float) -> void:
	_warning_pulse_time += delta
	var pulse_ratio := (cos(_warning_pulse_time * WARNING_PULSE_SPEED) + 1.0) * 0.5
	var warning_button := talk_button if _lower_score_mode == PSYCHOLOGICAL_MODE else music_button
	warning_button.modulate.a = lerpf(WARNING_ALPHA_MIN, WARNING_ALPHA_MAX, pulse_ratio)
	warning_button.scale = Vector2.ONE * lerpf(WARNING_SCALE_MIN, WARNING_SCALE_MAX, pulse_ratio)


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
	talk_button.modulate = Color.WHITE
	music_button.modulate = Color.WHITE
	talk_button.scale = Vector2.ONE
	music_button.scale = Vector2.ONE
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
		button.modulate = Color.WHITE
		button.scale = Vector2.ONE
		button.pivot_offset = button.size * 0.5
	_apply_textures(_interaction_mode)
	set_process(_imbalance_warning_active and _lower_score_mode != _interaction_mode)


func _calculate_edge_layout() -> void:
	# The source pixels mark the visible upper-left outline of both active badges.
	var texture_scale := CURRENT_SIZE.x / ACTIVE_TEXTURE_SIZE
	var edge_top := CURRENT_POSITION + ACTIVE_EDGE_TOP * texture_scale
	var edge_left := CURRENT_POSITION + ACTIVE_EDGE_LEFT * texture_scale
	var edge_length := edge_top.distance_to(edge_left)
	var edge_direction := (edge_left - edge_top) / edge_length
	var outward_normal := Vector2(-edge_direction.y, edge_direction.x)
	var other_side := OTHER_SIZE.x * INACTIVE_VISIBLE_DIAMETER / INACTIVE_TEXTURE_SIZE / sqrt(2.0)
	var end_gap := (edge_length - other_side - Q_DIAMOND_SIDE - DIAMOND_GAP) * 0.5
	var other_edge_center := edge_top + edge_direction * (end_gap + other_side * 0.5)
	var q_edge_center := edge_top + edge_direction * (end_gap + other_side + DIAMOND_GAP + Q_DIAMOND_SIDE * 0.5)
	var other_center := other_edge_center + outward_normal * (other_side * 0.5 + EDGE_OUTLINE_GAP)
	var q_center := q_edge_center + outward_normal * (Q_DIAMOND_SIDE * 0.5 + EDGE_OUTLINE_GAP)
	_other_position = other_center - OTHER_SIZE * 0.5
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
	talk_button.texture_normal = TALK_CLICKED if talk_is_current else TALK_BADGE
	talk_button.texture_hover = TALK_CLICKED if talk_is_current else TALK_BADGE
	talk_button.texture_pressed = TALK_CLICKED if talk_is_current else TALK_BADGE
	music_button.texture_normal = MUSIC_BADGE if talk_is_current else MUSIC_CLICKED
	music_button.texture_hover = MUSIC_BADGE if talk_is_current else MUSIC_CLICKED
	music_button.texture_pressed = MUSIC_BADGE if talk_is_current else MUSIC_CLICKED
	talk_button.tooltip_text = "目前：對話模式（Q 切換）" if talk_is_current else "切換至對話模式（Q）"
	music_button.tooltip_text = "切換至調音模式（Q）" if talk_is_current else "目前：調音模式（Q 切換）"
