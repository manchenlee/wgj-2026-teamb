@tool
extends EditorExportPlugin

const SOUND_FONT_PATH := "res://assets/audio/soundfonts/generaluser_gs/GeneralUser-GS.sf2"


func _get_name() -> String:
	return "BundledGeneralUserSoundFont"


func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	var file := FileAccess.open(SOUND_FONT_PATH, FileAccess.READ)
	if file == null:
		push_error("Cannot export without GeneralUser GS: %s (error %d)" % [SOUND_FONT_PATH, FileAccess.get_open_error()])
		return
	var bytes := file.get_buffer(file.get_length())
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "sfbk":
		push_error("GeneralUser GS is not a valid SF2 file: %s" % SOUND_FONT_PATH)
		return
	add_file(SOUND_FONT_PATH, bytes, false)


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	# The explicit include filter is a backup for builds where this plugin is disabled.
	# While enabled, keep the packed SF2 at exactly one copy.
	if path == SOUND_FONT_PATH:
		skip()
