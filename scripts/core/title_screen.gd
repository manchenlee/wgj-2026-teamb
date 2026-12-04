extends Control

signal start_pressed
signal credits_pressed
signal skip_pressed
signal debug_requested

@onready var _start_button_root: Control = $StartButtonRoot
@onready var _start_button: Button = $StartButtonRoot/StartButton
@onready var _start_label: Label = $StartButtonRoot/ButtonLabel
@onready var _credits_button_root: Control = $CreditsButtonRoot
@onready var _credits_button: Button = $CreditsButtonRoot/CreditsButton
@onready var _logo: TextureRect = $Logo
@onready var _debug_hotspot: Button = $BottomBar/DebugHotspot
@onready var _background: TextureRect = $Background
@onready var _hover_cover: TextureRect = $HoverCover
@onready var _skip_button: TextureButton = $SkipButton
@onready var _language_button_background: Control = $LanguageButtonBackground
@onready var _language_button: Button = $LanguageButton

const COVER_FRAME_SECONDS: float = 1.0 / 6.0
const START_LABEL_FONT_SIZE := 42
const ENGLISH_START_LABEL_FONT_SIZE := 36
const LANGUAGE_BUTTON_OUTLINE_WIDTH := 4.0
const _COVER_1 := preload("res://assets/art/screens/title/cover_1.png")
const _COVER_2 := preload("res://assets/art/screens/title/cover_2.png")
const _COVER_3 := preload("res://assets/art/screens/title/cover_3.png")

var _hover_tween: Tween
var _hover_cover_tween: Tween
var _transitioning := false
var _start_button_base_scale := Vector2.ONE
var _credits_button_base_scale := Vector2.ONE

func _reset_button_visual(button_root: Control, base_scale: Vector2) -> void:
	if _hover_tween:
		_hover_tween.kill()
		_hover_tween = null

	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
	tween.tween_property(button_root, "scale", base_scale, 0.15)
	tween.tween_property(button_root, "modulate", Color.WHITE, 0.15)

func _ready() -> void:
	_language_button.pressed.connect(_toggle_language)
	_language_button_background.draw.connect(_draw_language_button)
	_language_button.mouse_entered.connect(_refresh_language_button)
	_language_button.mouse_exited.connect(_refresh_language_button)
	_language_button.button_down.connect(_refresh_language_button)
	_language_button.button_up.connect(_refresh_language_button)
	_refresh_language_button()
	_debug_hotspot.pressed.connect(func() -> void: debug_requested.emit())
	_start_button.mouse_entered.connect(func() -> void: _on_button_mouse_entered(_start_button_root, _start_button_base_scale))
	_start_button.mouse_exited.connect(func() -> void: _on_button_mouse_exited(_start_button_root, _start_button_base_scale))
	_start_button.pressed.connect(_play_cover_transition)
	_credits_button.mouse_entered.connect(func() -> void: _on_button_mouse_entered(_credits_button_root, _credits_button_base_scale))
	_credits_button.mouse_exited.connect(func() -> void: _on_button_mouse_exited(_credits_button_root, _credits_button_base_scale))
	_credits_button.pressed.connect(func() -> void: credits_pressed.emit())
	_skip_button.pressed.connect(func() -> void: skip_pressed.emit())
	_start_button_base_scale = _start_button_root.scale
	_credits_button_base_scale = _credits_button_root.scale
	_start_button_root.pivot_offset = _start_button_root.size * 0.5
	_credits_button_root.pivot_offset = _credits_button_root.size * 0.5

	_background.visible = true
	_background.modulate.a = 1.0
	_hover_cover.visible = false
	_hover_cover.modulate.a = 0.0
	_skip_button.visible = false
	_skip_button.modulate.a = 0.0
	_animate_in()

func _toggle_language() -> void:
	LocaleService.set_locale(LocaleService.ENGLISH if LocaleService.current_locale() == LocaleService.CHINESE else LocaleService.CHINESE)
	LocaleService.localize_tree(get_tree().root)
	_refresh_language_button()

func _refresh_language_button() -> void:
	_language_button.text = "ENG" if LocaleService.current_locale() == LocaleService.ENGLISH else "繁中"
	_start_label.add_theme_font_size_override(
		"font_size",
		ENGLISH_START_LABEL_FONT_SIZE if LocaleService.current_locale() == LocaleService.ENGLISH else START_LABEL_FONT_SIZE
	)
	_language_button_background.queue_redraw()

func _draw_language_button() -> void:
	var button_size := _language_button_background.size
	var center := button_size * 0.5
	var inset := LANGUAGE_BUTTON_OUTLINE_WIDTH * 0.5
	var points := PackedVector2Array([
		Vector2(center.x, inset),
		Vector2(button_size.x - inset, center.y),
		Vector2(center.x, button_size.y - inset),
		Vector2(inset, center.y),
		Vector2(center.x, inset)
	])
	var outline_colors := PackedColorArray([
		Color8(255, 151, 156),
		Color8(237, 93, 100),
		Color8(145, 0, 12),
		Color8(255, 130, 136),
		Color8(255, 151, 156)
	])
	var fill_color := Color.WHITE
	if _language_button.button_pressed:
		fill_color = Color(0.9, 0.9, 0.9)
	elif _language_button.is_hovered():
		fill_color = Color(0.96, 0.96, 0.96)
	_language_button_background.draw_colored_polygon(points, fill_color)
	_language_button_background.draw_polyline_colors(points, outline_colors, LANGUAGE_BUTTON_OUTLINE_WIDTH, true)

func _animate_in() -> void:
	_logo.modulate.a = 0.0
	_start_button_root.modulate.a = 0.0
	_credits_button_root.modulate.a = 0.0
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_logo, "modulate:a", 1.0, 0.8)
	tween.parallel().tween_property(_start_button_root, "modulate:a", 1.0, 0.8)
	tween.parallel().tween_property(_credits_button_root, "modulate:a", 1.0, 0.8)

func _on_button_mouse_entered(button_root: Control, base_scale: Vector2) -> void:
	if _transitioning:
		return
	if _hover_tween:
		_hover_tween.kill()
	_hover_tween = create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
	_hover_tween.tween_property(button_root, "scale", base_scale * 1.04, 0.15)
	_hover_tween.tween_property(button_root, "modulate", Color(1.08, 1.08, 1.08, 1.0), 0.15)
	_fade_hover_cover(1.0)

func _on_button_mouse_exited(button_root: Control, base_scale: Vector2) -> void:
	if _transitioning:
		return
	_reset_button_visual(button_root, base_scale)
	_fade_hover_cover(0.0)

func _fade_hover_cover(target_alpha: float) -> void:
	if _hover_cover_tween:
		_hover_cover_tween.kill()
	_hover_cover.visible = true
	_hover_cover_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_hover_cover_tween.tween_property(_hover_cover, "modulate:a", target_alpha, 0.25)
	if is_zero_approx(target_alpha):
		_hover_cover_tween.tween_callback(func() -> void: _hover_cover.visible = false)

func _play_cover_transition() -> void:
	if _transitioning:
		return
	_transitioning = true
	_start_button.disabled = true
	_credits_button.disabled = true
	if _hover_tween:
		_hover_tween.kill()
		_hover_tween = null
	if _hover_cover_tween:
		_hover_cover_tween.kill()
		_hover_cover_tween = null
	_hover_cover.visible = false
	_start_button_root.visible = false
	_credits_button_root.visible = false
	_start_button_root.modulate.a = 0.0
	_start_button_root.scale = _start_button_base_scale
	_logo.visible = false
	_background.texture = _hover_cover.texture

	var tween := create_tween()
	tween.tween_interval(COVER_FRAME_SECONDS)
	tween.tween_callback(func() -> void: _background.texture = _COVER_1)
	tween.tween_interval(COVER_FRAME_SECONDS)
	tween.tween_callback(func() -> void: _background.texture = _COVER_2)
	tween.tween_interval(COVER_FRAME_SECONDS)
	tween.tween_callback(func() -> void: _background.texture = _COVER_3)
	tween.tween_interval(COVER_FRAME_SECONDS)
	tween.tween_callback(func() -> void: start_pressed.emit())
