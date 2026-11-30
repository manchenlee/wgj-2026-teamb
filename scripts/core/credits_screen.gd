extends Control

signal back_pressed

@onready var _back_button: TextureButton = $BackButton

var _hover_tween: Tween
var _back_button_base_scale := Vector2.ONE

func _ready() -> void:
	_back_button_base_scale = _back_button.scale
	_back_button.pivot_offset = _back_button.size * 0.5
	_back_button.mouse_entered.connect(_on_back_mouse_entered)
	_back_button.mouse_exited.connect(_on_back_mouse_exited)
	_back_button.pressed.connect(func() -> void: back_pressed.emit())

func _on_back_mouse_entered() -> void:
	_animate_back_button(_back_button_base_scale * 1.04, Color(1.08, 1.08, 1.08, 1.0))

func _on_back_mouse_exited() -> void:
	_animate_back_button(_back_button_base_scale, Color.WHITE)

func _animate_back_button(target_scale: Vector2, target_modulate: Color) -> void:
	if _hover_tween != null:
		_hover_tween.kill()
	_hover_tween = create_tween().set_trans(Tween.TRANS_SINE).set_parallel(true)
	_hover_tween.tween_property(_back_button, "scale", target_scale, 0.15)
	_hover_tween.tween_property(_back_button, "modulate", target_modulate, 0.15)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_pressed.emit()

