@tool
extends EditorPlugin

const SoundFontExportPlugin := preload("res://addons/soundfont_export/soundfont_export.gd")

var _export_plugin: EditorExportPlugin


func _enter_tree() -> void:
	_export_plugin = SoundFontExportPlugin.new()
	add_export_plugin(_export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(_export_plugin)
	_export_plugin = null
