extends Control

signal back_pressed

@onready var _back_button: TextureButton = $BackButton

func _ready() -> void:
	_back_button.pressed.connect(func() -> void: back_pressed.emit())

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_pressed.emit()

