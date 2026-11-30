extends SceneTree

const PROFILE := preload("res://data/character_profiles/pose_character_profile.gd")

var _textures: Array[Texture2D] = []
const ADDITIONAL_PATHS := [
	"res://assets/art/character/normal_violin",
	"res://assets/art/character/opening/look_away",
	"res://assets/art/character/opening/neutral",
	"res://assets/art/character/opening/neutral_talking",
	"res://assets/art/character/opening/surprised_highlight",
	"res://assets/art/character/opening/surprised_no_highlight",
	"res://assets/art/ui/gameplay/img_dialogue",
	"res://assets/art/ui/screens/btn",
	"res://assets/art/ui/screens/btn_skip",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var before := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	if "--additional" in OS.get_cmdline_user_args():
		for base_path in ADDITIONAL_PATHS:
			var atlas_path: String = base_path + ".tres"
			_load_one(atlas_path if ResourceLoader.exists(atlas_path) else base_path + ".png")
		await create_timer(1.2).timeout
		var after_additional := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
		print("TEXTURE_MEMORY count=%d before=%d after=%d delta=%d" % [_textures.size(), before, after_additional, after_additional - before])
		quit(0 if _textures.size() == ADDITIONAL_PATHS.size() else 1)
		return
	for phase in range(1, 5):
		var profile = PROFILE.new(phase)
		for path in profile.get_tail_frame_paths():
			_load_one(path)
		for track in profile.get_tentacle_part_paths() + profile.get_tail_tentacle_paths():
			for path in track:
				_load_one(path)
		var shooting_path: String = profile.get_shooting_tail_path()
		if not shooting_path.is_empty():
			_load_one(shooting_path)
	var opening_path := "res://assets/art/tentacles/opening_tentacles.tres"
	if not ResourceLoader.exists(opening_path):
		opening_path = "res://assets/art/tentacles/opening_tentacles.png"
	_load_one(opening_path)
	await create_timer(1.2).timeout
	var after := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	print("TEXTURE_MEMORY count=%d before=%d after=%d delta=%d" % [_textures.size(), before, after, after - before])
	quit(0 if _textures.size() == 83 else 1)


func _load_one(path: String) -> void:
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("Missing texture: %s" % path)
		return
	texture.get_rid()
	_textures.append(texture)
