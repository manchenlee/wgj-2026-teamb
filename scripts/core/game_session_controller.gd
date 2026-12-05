@tool
extends Control

const Config := preload("res://scripts/gameplay/GameConfig.gd")
const PhaseLibraryClass := preload("res://data/phases/phase_library.gd")
const PhaseCharacterProfileClass := preload("res://data/character_profiles/phase_character_profile.gd")
const PoseCharacterProfileClass := preload("res://data/character_profiles/pose_character_profile.gd")
const ArousalModelClass := preload("res://scripts/gameplay/arousal_model.gd")
# LEGACY: DirectionSequenceControllerClass kept for rollback reference — NOT instantiated.
const DirectionSequenceControllerClass := preload("res://scripts/gameplay/direction_sequence_controller.gd")
const DialogueChoiceControllerClass := preload("res://scripts/gameplay/dialogue_choice_controller.gd")
const EndingEvaluatorClass := preload("res://scripts/gameplay/ending_evaluator.gd")
const InteractionSpotManagerClass := preload("res://scripts/gameplay/interaction_spot_manager.gd")
const ViolinSamplePlayerClass := preload("res://scripts/gameplay/violin_sample_player.gd")
const ENDING_SCENE := preload("res://scenes/screens/EndingScreen.tscn")
const ENDING_TEXTS_PATH := "res://assets/dialogue/endings.json"
const GAME_SCENE := preload("res://scenes/screens/GameScreen.tscn")
const TITLE_SCENE := preload("res://scenes/screens/TitleScreen.tscn")

signal ending_requested(ending_type: String)
signal bgm_requested(track_key: String, use_fade: bool)
signal interaction_mode_changed(mode: int)
signal physiological_visual_band_changed(previous_band: int, current_band: int, direction: int)
signal score_warning_changed(physical_low: bool, emotional_low: bool)
signal score_imbalance_changed(active: bool, lower_mode: int)
signal tutorial_finished()
signal tutorial_skipped()

const TUTORIAL_OVERLAY_SCENE := preload("res://scenes/components/TutorialOverlay.tscn")

const PHYSIOLOGICAL_VISUAL_BAND_COUNT: int = 4
const PHYSIOLOGICAL_VISUAL_BAND_MIN: int = 0
const PHYSIOLOGICAL_VISUAL_BAND_MAX: int = PHYSIOLOGICAL_VISUAL_BAND_COUNT - 1
const PRESENTATION_PREFETCH_RESOURCES_PER_FRAME: int = 1

enum InteractionMode {
	PSYCHOLOGICAL,
	PHYSIOLOGICAL,
}

enum CharacterExpressionSource {
	PHYSIOLOGICAL,
	PSYCHOLOGICAL,
	COMPATIBILITY,
	DIALOGUE,
}

@export var show_layout_debug_bounds: bool = false
@export var show_phase2_editor_reference: bool = true
@export var debug_start_phase_id: String = ""
@export var safe_word: String = Config.SAFE_WORD_DEFAULT
var tutorial_mode: bool = false
@export var violin_pizzicato_sample: AudioStream
@export var violin_arco_sample: AudioStream
@export var violin_soundfont_path: String = "res://assets/audio/soundfonts/generaluser_gs/GeneralUser-GS.sf2"
@export_range(0, 127) var violin_pizzicato_preset: int = 45
@export_range(0, 127) var violin_arco_preset: int = 40
@export_range(36, 96) var violin_sample_root_pitch: int = 69
@export_range(0.1, 0.5, 0.01) var violin_rub_inactivity_seconds: float = 0.3
@export_range(-24.0, 18.0, 0.5) var violin_gain_db: float = -6.0
@export var shared_character_alignment_offset: Vector2 = Vector2.ZERO

@onready var character_alignment_root: Control = $CharacterAlignmentRoot
@onready var tutorial_character: TextureRect = $TutorialCharacter
@onready var background_anchor: Control = $CharacterAlignmentRoot/BackgroundAnchor
@onready var interaction_mask_anchor: Control = $CharacterAlignmentRoot/InteractionMaskAnchor
@onready var background_placeholder: TextureRect = $CharacterAlignmentRoot/BackgroundAnchor/BackgroundPlaceholder
@onready var overlay_animator = $CharacterAlignmentRoot/BackgroundAnchor/OverlayAnimator
@onready var breathing_controller = $CharacterAlignmentRoot/BackgroundAnchor/BreathingController
@onready var phase_2_background_layer: TextureRect = $CharacterAlignmentRoot/BackgroundAnchor/Phase2BackgroundLayer
@onready var phase_2_flush_layer: TextureRect = $CharacterAlignmentRoot/BackgroundAnchor/Phase2FlushLayer
@onready var phase_2_face_layer: TextureRect = $CharacterAlignmentRoot/BackgroundAnchor/Phase2FaceLayer
@onready var phase_2_gameover_overlay: TextureRect = $CharacterAlignmentRoot/BackgroundAnchor/Phase2GameoverOverlay
@onready var pose_tail_layer: TextureRect = $CharacterAlignmentRoot/BackgroundAnchor/PoseTailLayer
@onready var tentacle_layer: Control = $CharacterAlignmentRoot/BackgroundAnchor/TentacleLayer
@onready var main_character_area: Control = $CharacterAlignmentRoot/MainCharacterArea
@onready var character_area = $CharacterAlignmentRoot/MainCharacterArea/CharacterArea
@onready var character_prompt_region = %CharacterPromptRegion
@onready var speech_bubble_anchor: Control = $CharacterAlignmentRoot/MainCharacterArea/SpeechBubbleAnchor
@onready var left_choice_anchor_root: Control = $CharacterAlignmentRoot/MainCharacterArea/ChoiceAnchorRegion/LeftChoiceAnchors
@onready var right_choice_anchor_root: Control = $CharacterAlignmentRoot/MainCharacterArea/ChoiceAnchorRegion/RightChoiceAnchors
@onready var dialogue_panel = $ConversationViewport
@onready var choice_panel: ChoicePanel = %ChoicePanel
@onready var status_hud: StatusHUD = %StatusHUD
@onready var interaction_mode_toggle: InteractionModeToggle = %InteractionModeToggle
@onready var psychological_mask = $PsychologicalMask
@onready var phase_debug_label: Label = $PhaseDebugLabel
@onready var phase_skip_button: Button = $Phase2SkipButton
@onready var layout_debug_regions := [
	$CharacterAlignmentRoot/MainCharacterArea/DebugRegionTint,
	$ConversationViewport/DebugRegionTint,
	$HudLayer/TopHudLeft/StatusHUD/DebugRegionTint,
	$ChoiceLayer/ChoicePanel/DebugRegionTint
]
@onready var psychological_dialogue_timer: Timer = $PsychologicalDialogueTimer
@onready var physiological_dialogue_timer: Timer = $PhysiologicalDialogueTimer
@onready var spot_spawn_timer: Timer = $SpotSpawnTimer
@onready var choice_timeout_timer: Timer = $ChoiceTimeoutTimer
@onready var failure_flash: FailureFlash = $FeedbackOverlayLayer/FailureFlash
@onready var phase_transition_overlay: ColorRect = $PhaseTransitionOverlay

var arousal_model = ArousalModelClass.new()
var psychological_dialogue_controller = DialogueChoiceControllerClass.new()
var physiological_dialogue_controller = DialogueChoiceControllerClass.new()
var spot_manager: InteractionSpotManager = null
var violin_audio: ViolinSamplePlayer = null
var midi_pitch_provider: Callable
var bgm_position_provider: Callable
var debug_overlay = null
var run_active: bool = true
var _has_failed_safe_word_choice: bool = false
var _safe_word_threshold_reached: bool = false
var _first_safe_word_shown: bool = false
var _safe_word_pending: bool = false
var _first_safe_word_dialogue_active: bool = false
var character_visual_textures: Dictionary = {}
var character_layer_textures: Dictionary = {}
var character_visual_warnings_printed: Dictionary = {}
var overlay_motion_set: Dictionary = {}
var _prefetched_character_textures: Dictionary = {}
var _presentation_prefetch_pending: Dictionary = {}
var _presentation_prefetch_ready: Dictionary = {}
var _presentation_prefetch_failed_paths: Dictionary = {}
var ending_transition_started: bool = false
var pending_ending_type: String = ""
var _ending_transition_tween: Tween
const ENDING_LINE_HOLD_SECONDS: float = 0.8
const ENDING_FADE_SECONDS: float = 0.55
const ENDING_SAFE_POINT_MAX_SECONDS: float = 0.65
var has_left_overall_init_visual: bool = false
var phase_sequence: Array = []
var active_phase_index: int = 0
var active_phase_config: PhaseConfig = null
var active_character_profile = null
var pose_profiles: Dictionary = {}
var has_switched_to_game_bgm: bool = false
var last_requested_bgm_key: String = ""
var interaction_mode: InteractionMode = InteractionMode.PHYSIOLOGICAL
var current_visual_band: int = -1
var current_presentation_phase: int = 1
var shooting_tail_active: bool = false
var _tail_frames: Array[Texture2D] = []
var _tail_frame_index: int = 0
var _tail_elapsed: float = 0.0
var _tail_frame_duration: float = 0.0
var _tail_rng := RandomNumberGenerator.new()
var _chart_run_rng := RandomNumberGenerator.new()
var _last_chart_run_seed: int = -1
const TAIL_TIME_UNIT: float = 0.35
const ENDING_SHOOTING_TAIL_HOLD_SECONDS: float = 0.35
const EXPRESSION_REACTION_DURATION: float = 0.5
var current_expression_state: int = PhaseCharacterProfileClass.ExpressionState.NEUTRAL
var character_expression_conflict: bool = false
var _character_expression_requests: Dictionary = {}
var _timed_character_expression_requests: Dictionary = {}
var _next_character_expression_token: int = 0
var _dialogue_expression_token: int = 0
var _resolved_character_alignment_offset: Vector2 = Vector2.ZERO
var physical_low_warning_active: bool = false
var emotional_low_warning_active: bool = false
var imbalance_warning_active: bool = false
var lower_score_mode: int = -1
var current_combo: int = 0
var max_combo: int = 0
var _reading_step_active: bool = false
var _group_gap_active: bool = false
var _reading_step_generation: int = 0
var _reading_step_advancing: bool = false
var _last_reading_advance_frame: int = -1
var _reading_timeout_callback: Callable = Callable()

# Telemetry from spot manager for debug readout
var _last_spot_telemetry: Dictionary = {}

func _ready() -> void:
	psychological_dialogue_controller.configure("psychological_dialogue_data_source", true)
	physiological_dialogue_controller.configure("physiological_dialogue_data_source", false)
	_build_phase_sequence()
	_apply_phase_by_index(_get_initial_phase_index())
	_update_character_visual_state()
	_apply_overlay_motion_set()
	_bind_breathing_targets()
	dialogue_panel.set_speech_bubble_anchor(speech_bubble_anchor)
	choice_panel.set_choice_anchor_groups(
		_get_choice_anchor_children(left_choice_anchor_root),
		_get_choice_anchor_children(right_choice_anchor_root)
	)
	_update_layout_debug_regions()

	if Engine.is_editor_hint():
		set_process(false)
		set_process_unhandled_input(false)
		return

	_tail_rng.randomize()
	_chart_run_rng.randomize()
	character_area.set_body_visual_anchor(background_anchor)
	set_process_unhandled_input(true)
	choice_panel.choice_selected.connect(_on_choice_selected)
	dialogue_panel.current_speech_bubble.advance_requested.connect(_on_dialogue_bubble_advance_requested)
	interaction_mode_toggle.toggle_requested.connect(toggle_interaction_mode)
	phase_skip_button.pressed.connect(_on_phase_2_skip_pressed)
	physiological_dialogue_timer.timeout.connect(_on_physiological_dialogue_timer_timeout)
	choice_timeout_timer.timeout.connect(_on_choice_timeout)
	_setup_spot_manager()
	violin_audio = ViolinSamplePlayerClass.new()
	violin_audio.pitch_provider = midi_pitch_provider
	violin_audio.pizzicato_sample = violin_pizzicato_sample
	violin_audio.arco_sample = violin_arco_sample
	violin_audio.soundfont_path = violin_soundfont_path
	violin_audio.pizzicato_preset = violin_pizzicato_preset
	violin_audio.arco_preset = violin_arco_preset
	violin_audio.sample_root_pitch = violin_sample_root_pitch
	violin_audio.rub_inactivity_seconds = violin_rub_inactivity_seconds
	violin_audio.violin_gain_db = violin_gain_db
	add_child(violin_audio)
	spot_manager.click_audio_requested.connect(violin_audio.play_click)
	spot_manager.slide_audio_requested.connect(violin_audio.play_slide_checkpoint)
	spot_manager.rub_audio_motion.connect(violin_audio.rub_motion)
	spot_manager.rub_audio_ended.connect(violin_audio.end_rub)
	spot_manager.audio_cancel_requested.connect(violin_audio.stop_all)
	reset_run()
	if tutorial_mode:
		_start_tutorial()
	if breathing_controller != null and breathing_controller.has_method("is_debug_breathing_enabled") \
			and breathing_controller.is_debug_breathing_enabled():
		_capture_debug_breathing_frames()

@export var character_background: Texture2D:
	set(value):
		character_background = value
		if is_inside_tree():
			_apply_character_background()
			_update_character_visual_state()

# ---------------------------------------------------------------------------
# Spot manager setup
# ---------------------------------------------------------------------------

func _setup_spot_manager() -> void:
	spot_manager = InteractionSpotManagerClass.new()
	var prompt_layer := character_area.get_node_or_null("PromptLayer") as Control
	if prompt_layer == null:
		push_error("GameSessionController: PromptLayer not found in CharacterArea.")
		return
	if character_prompt_region == null:
		push_error("GameSessionController: CharacterPromptRegion not found.")
		return
	spot_manager.setup(arousal_model, character_area, prompt_layer, character_prompt_region, spot_spawn_timer)
	_load_interaction_chart(spot_manager)
	spot_manager.bgm_position_provider = bgm_position_provider
	spot_manager.spot_scrub_started.connect(_on_spot_scrub_started)
	spot_manager.spot_scrub_ended.connect(_on_spot_scrub_ended)
	spot_manager.spot_telemetry_updated.connect(_on_spot_telemetry_updated)
	spot_manager.physiological_spot_completed.connect(_on_physiological_spot_completed)
	spot_manager.physiological_spot_failed.connect(_on_physiological_spot_failed)
	spot_manager.physiological_spot_hit.connect(_on_physiological_spot_hit)
	spot_manager.combo_changed.connect(_on_spot_combo_changed)
	_configure_pose_layers()


func _load_interaction_chart(manager: InteractionSpotManager, gap_fill_bank_path: String = "res://data/violin_interaction_chart_moderate_gap_fill_variants.json") -> void:
	# The original Moderate chart remains the last fallback for shipped builds.
	if not manager.load_chart_file("res://data/violin_interaction_chart_moderate.json", "Moderate"):
		push_error("Original Moderate chart unavailable.")
	var mode := "moderate_gap_fill"
	if OS.is_debug_build():
		var requested_mode := OS.get_environment("VIOLIN_CHART_MODE").strip_edges().to_lower()
		if requested_mode in ["production", "moderate", "moderate_gap_fill", "high"]:
			mode = requested_mode
		elif not requested_mode.is_empty():
			push_warning("Unknown VIOLIN_CHART_MODE '%s'; using Moderate + Gap Fill" % requested_mode)
	if mode == "production":
		if not manager.load_chart_file("res://data/violin_interaction_chart.json"):
			push_warning("Development Production chart unavailable; using original Moderate")
		return
	var seed_text := OS.get_environment("VIOLIN_CHART_SEED").strip_edges() if OS.is_debug_build() else ""
	var run_seed := int(seed_text) if seed_text.is_valid_int() else 2026
	var moderate_bank_path := "res://data/violin_interaction_chart_moderate_variants.json"
	if mode == "moderate_gap_fill":
		if manager.load_chart_variant_bank(gap_fill_bank_path, "Moderate_Gap_Fill", run_seed):
			return
		push_warning("Gap Fill bank unavailable; using original Moderate variants: %s" % gap_fill_bank_path)
		mode = "moderate"
	var bank_path := moderate_bank_path if mode == "moderate" else "res://data/violin_interaction_chart_high_variants.json"
	if not manager.load_chart_variant_bank(bank_path, mode.capitalize(), run_seed):
		push_warning("MIDI chart variant bank unavailable; using original Moderate chart: %s" % bank_path)

# ---------------------------------------------------------------------------
# Phase management
# ---------------------------------------------------------------------------

func _build_phase_sequence() -> void:
	phase_sequence = PhaseLibraryClass.build_default_sequence()
	if phase_sequence.is_empty():
		push_error("GameSessionController: phase sequence is empty.")

func _get_initial_phase_index() -> int:
	if debug_start_phase_id.is_empty() or debug_start_phase_id == "phase_2":
		return 0
	for index in range(phase_sequence.size()):
		if String(phase_sequence[index].phase_id) == debug_start_phase_id:
			return index
	push_warning("Unknown debug_start_phase_id '%s'; falling back to Phase 1." % debug_start_phase_id)
	return 0

func _apply_character_background() -> void:
	if background_placeholder == null:
		return
	background_placeholder.texture = character_background

func _apply_phase_by_index(phase_index: int) -> void:
	if phase_index < 0 or phase_index >= phase_sequence.size():
		push_error("GameSessionController: invalid phase index %d." % phase_index)
		return
	active_phase_index = phase_index
	active_phase_config = phase_sequence[phase_index]
	arousal_model.set_phase_config(active_phase_config)
	psychological_dialogue_controller.set_phase_config(active_phase_config)
	psychological_dialogue_controller.set_safe_word(safe_word)
	physiological_dialogue_controller.set_phase_config(active_phase_config)
	physiological_dialogue_controller.set_safe_word(safe_word)
	_sync_character_presentation_phase_for_visual_band(current_visual_band)
	if dialogue_panel != null:
		dialogue_panel.refresh_active_dialogue_position()
	if choice_panel != null:
		choice_panel.refresh_choice_anchor_positions()
	if spot_manager != null:
		spot_manager.set_phase_config(active_phase_config)
		_sync_spot_anchor_layout()
	_update_phase_debug_label()

func _apply_character_presentation_profile() -> void:
	if active_character_profile == null:
		return
	_apply_character_background()
	_update_prompt_anchor_layout_from_profile()
	_apply_breathing_profile()
	_update_character_visual_state()
	_apply_overlay_motion_set()
	_bind_breathing_targets()

func _configure_pose_layers() -> void:
	_tail_frames.clear()
	_tail_frame_index = 0
	_tail_elapsed = 0.0
	_tail_frame_duration = TAIL_TIME_UNIT * _tail_rng.randi_range(1, 2)
	if active_character_profile == null:
		return
	for path in active_character_profile.get_tail_frame_paths():
		var texture := _load_texture_from_asset_path(path)
		if texture != null:
			_tail_frames.append(texture)
	if tentacle_layer != null and not Engine.is_editor_hint():
		tentacle_layer.configure(active_character_profile, Callable(self, "_load_texture_from_asset_path"))
	if active_character_profile.pose_name == "sitting":
		_tail_frame_index = physical_score_to_sitting_tail_stage(arousal_model.physical)
	if pose_tail_layer != null:
		_apply_phase_layer_texture(pose_tail_layer, _tail_frames[_tail_frame_index] if not _tail_frames.is_empty() else null)
	if spot_manager != null:
		var mask_texture := _load_texture_from_asset_path(active_character_profile.get_interaction_mask_path())
		spot_manager.set_interaction_mask(mask_texture, interaction_mask_anchor)
	_update_shooting_tail_layer()
	if tentacle_layer != null and not Engine.is_editor_hint():
		tentacle_layer.set_tail_index(_tail_frame_index)

static func physical_score_to_sitting_tail_stage(physical_score: float) -> int:
	# Match the integer score shown by StatusHUD at threshold crossings.
	var displayed_score := roundi(clampf(physical_score, 0.0, Config.MAX_VALUE))
	if displayed_score < 15:
		return 0
	if displayed_score < 20:
		return 1
	return 2

func set_shooting_tail_active(active: bool) -> void:
	shooting_tail_active = active
	_tail_elapsed = 0.0
	_update_shooting_tail_layer()

func _update_shooting_tail_layer() -> void:
	if pose_tail_layer == null or active_character_profile == null:
		return
	if shooting_tail_active and active_character_profile.pose_name == "lying":
		var shooting_path: String = active_character_profile.get_shooting_tail_path()
		_apply_phase_layer_texture(pose_tail_layer, _load_texture_from_asset_path(shooting_path))
	elif not _tail_frames.is_empty():
		_apply_phase_layer_texture(pose_tail_layer, _tail_frames[_tail_frame_index])

func _advance_tail_animation(delta: float) -> void:
	if tentacle_layer != null:
		tentacle_layer.advance(delta)
	if active_character_profile != null and active_character_profile.pose_name == "sitting":
		var next_stage := physical_score_to_sitting_tail_stage(arousal_model.physical)
		if next_stage != _tail_frame_index:
			_tail_frame_index = next_stage
			_update_shooting_tail_layer()
			tentacle_layer.set_tail_index(_tail_frame_index)
		return
	if _tail_frames.size() != 3 or (shooting_tail_active and active_character_profile.pose_name == "lying"):
		return
	_tail_elapsed += delta
	if _tail_elapsed < _tail_frame_duration:
		return
	_tail_elapsed = 0.0
	# Choose one of the other two frames so every transition is visible.
	_tail_frame_index = (_tail_frame_index + _tail_rng.randi_range(1, 2)) % _tail_frames.size()
	_tail_frame_duration = TAIL_TIME_UNIT * _tail_rng.randi_range(1, 2)
	_update_shooting_tail_layer()
	if tentacle_layer != null:
		tentacle_layer.set_tail_index(_tail_frame_index)

func _apply_breathing_profile() -> void:
	if breathing_controller == null or active_character_profile == null:
		return
	breathing_controller.set("chest_region_rect", active_character_profile.breathing_region_rect)

func _cache_character_visual_textures() -> void:
	character_visual_textures.clear()
	character_layer_textures.clear()
	if active_character_profile == null:
		return
	var texture_paths: Dictionary = active_character_profile.get_all_texture_paths()
	_cache_texture_paths_into_cache(texture_paths, character_visual_textures, "Character visual")
	_cache_texture_paths_into_cache(active_character_profile.get_layer_texture_paths(), character_layer_textures, "Character layer")
	_cache_texture_paths_into_cache(active_character_profile.get_face_texture_paths(), character_layer_textures, "Character face")
	if not character_visual_textures.has("draft") and character_background != null:
		character_visual_textures["draft"] = character_background

func _cache_texture_paths_into_cache(texture_paths: Dictionary, cache: Dictionary, label: String) -> void:
	for state_name_variant in texture_paths.keys():
		var state_name := String(state_name_variant)
		var asset_path := String(texture_paths[state_name])
		var texture := _load_texture_from_asset_path(asset_path)
		if texture == null:
			_warn_character_visual_once(
				"load_failed:%s" % asset_path,
				"%s asset failed to load: %s" % [label, asset_path]
			)
			continue
		cache[state_name] = texture

func _load_texture_from_asset_path(asset_path: String) -> Texture2D:
	if _prefetched_character_textures.has(asset_path):
		return _prefetched_character_textures[asset_path] as Texture2D
	if _presentation_prefetch_failed_paths.has(asset_path):
		return null
	if ResourceLoader.exists(asset_path):
		var resource_texture := load(asset_path) as Texture2D
		if resource_texture != null:
			# Keep loaded pose textures alive for the whole run.
			_prefetched_character_textures[asset_path] = resource_texture
			return resource_texture
	var absolute_asset_path := ProjectSettings.globalize_path(asset_path)
	if not FileAccess.file_exists(absolute_asset_path):
		return null
	var image := Image.load_from_file(absolute_asset_path)
	if image == null or image.is_empty():
		return null
	var image_texture := ImageTexture.create_from_image(image)
	_prefetched_character_textures[asset_path] = image_texture
	return image_texture


func _begin_character_presentation_prefetch(presentation_phase: int) -> void:
	if _presentation_prefetch_pending.has(presentation_phase) \
			or bool(_presentation_prefetch_ready.get(presentation_phase, false)):
		return
	var profile = _get_pose_profile(presentation_phase)
	if profile == null:
		return
	var path_set: Dictionary = {}
	_collect_texture_resource_paths(profile.get_all_texture_paths(), path_set)
	_collect_texture_resource_paths(profile.get_layer_texture_paths(), path_set)
	_collect_texture_resource_paths(profile.get_face_texture_paths(), path_set)
	_collect_texture_resource_paths(profile.get_tail_frame_paths(), path_set)
	for paths in profile.get_tentacle_part_paths():
		_collect_texture_resource_paths(paths, path_set)
	for paths in profile.get_tail_tentacle_paths():
		_collect_texture_resource_paths(paths, path_set)
	_collect_texture_resource_paths(profile.get_interaction_mask_path(), path_set)
	_collect_texture_resource_paths(profile.get_shooting_tail_path(), path_set)
	_collect_texture_resource_paths(profile.overlay_animation_set, path_set)
	_collect_texture_resource_paths(profile.get_phase2_overlay_profile_config(), path_set)
	var pending_paths: Array[String] = []
	for path_variant in path_set.keys():
		var asset_path := String(path_variant)
		if ResourceLoader.has_cached(asset_path):
			var cached_texture := ResourceLoader.get_cached_ref(asset_path) as Texture2D
			if cached_texture != null:
				_prefetched_character_textures[asset_path] = cached_texture
				continue
		var request_error := ResourceLoader.load_threaded_request(asset_path, "Texture2D", false)
		if request_error == OK or request_error == ERR_BUSY:
			pending_paths.append(asset_path)
		else:
			_presentation_prefetch_failed_paths[asset_path] = true
			_warn_character_visual_once(
				"prefetch_failed:%s" % asset_path,
				"Character texture prefetch could not start: %s" % asset_path
			)
	_presentation_prefetch_pending[presentation_phase] = pending_paths
	_presentation_prefetch_ready[presentation_phase] = pending_paths.is_empty()


func _collect_texture_resource_paths(value: Variant, path_set: Dictionary) -> void:
	match typeof(value):
		TYPE_STRING:
			var asset_path := String(value)
			if asset_path.begins_with("res://") and ResourceLoader.exists(asset_path, "Texture2D"):
				path_set[asset_path] = true
		TYPE_DICTIONARY:
			for child_value in (value as Dictionary).values():
				_collect_texture_resource_paths(child_value, path_set)
		TYPE_ARRAY:
			for child_value in (value as Array):
				_collect_texture_resource_paths(child_value, path_set)


func _poll_character_presentation_prefetch() -> void:
	var finalized_count := 0
	for phase_variant in _presentation_prefetch_pending.keys():
		if finalized_count >= PRESENTATION_PREFETCH_RESOURCES_PER_FRAME:
			return
		var presentation_phase := int(phase_variant)
		var pending_paths: Array = _presentation_prefetch_pending[presentation_phase]
		for path_index in range(pending_paths.size()):
			var asset_path := String(pending_paths[path_index])
			var status := ResourceLoader.load_threaded_get_status(asset_path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				var texture := ResourceLoader.load_threaded_get(asset_path) as Texture2D
				if texture != null:
					_prefetched_character_textures[asset_path] = texture
				else:
					_presentation_prefetch_failed_paths[asset_path] = true
			elif ResourceLoader.has_cached(asset_path):
				var cached_texture := ResourceLoader.get_cached_ref(asset_path) as Texture2D
				if cached_texture != null:
					_prefetched_character_textures[asset_path] = cached_texture
				else:
					_presentation_prefetch_failed_paths[asset_path] = true
			else:
				_presentation_prefetch_failed_paths[asset_path] = true
				_warn_character_visual_once(
					"prefetch_failed:%s" % asset_path,
					"Character texture prefetch failed: %s" % asset_path
				)
			pending_paths.remove_at(path_index)
			finalized_count += 1
			break
		_presentation_prefetch_pending[presentation_phase] = pending_paths
		if pending_paths.is_empty():
			_presentation_prefetch_ready[presentation_phase] = true

func _build_overlay_motion_set() -> Dictionary:
	var motion_set: Dictionary = {}
	if active_character_profile == null:
		return motion_set
	for motion_id_variant in active_character_profile.overlay_animation_set.keys():
		var motion_id := String(motion_id_variant)
		var frame_paths_variant = active_character_profile.overlay_animation_set[motion_id]
		if typeof(frame_paths_variant) != TYPE_ARRAY:
			_warn_character_visual_once(
				"overlay_malformed:%s" % motion_id,
				"Overlay motion '%s' is malformed; expected 2 frame paths." % motion_id
			)
			continue
		var frame_paths: Array = frame_paths_variant
		if frame_paths.size() != 2:
			_warn_character_visual_once(
				"overlay_bad_count:%s" % motion_id,
				"Overlay motion '%s' must contain exactly 2 frame paths." % motion_id
			)
			continue
		var frames: Array[Texture2D] = []
		var missing_frame := false
		for frame_path_variant in frame_paths:
			var frame_path := String(frame_path_variant)
			var frame_texture := _load_texture_from_asset_path(frame_path)
			if frame_texture == null:
				_warn_character_visual_once(
					"overlay_load_failed:%s" % frame_path,
					"Overlay motion asset failed to load: %s" % frame_path
				)
				missing_frame = true
				break
			frames.append(frame_texture)
		if missing_frame:
			continue
		motion_set[motion_id] = frames
	return motion_set

func _apply_overlay_motion_set() -> void:
	if Engine.is_editor_hint():
		return
	if overlay_animator == null:
		return
	overlay_animator.apply_playback_profile(
		active_character_profile.get_overlay_idle_playback_config() if active_character_profile != null else {}
	)
	overlay_animator.set_motion_set(overlay_motion_set)
	_apply_phase2_extended_overlay_profile()
	_bind_breathing_targets()

func _apply_phase2_extended_overlay_profile() -> void:
	if overlay_animator == null or active_character_profile == null:
		return
	var raw_config: Dictionary = active_character_profile.get_phase2_overlay_profile_config()
	if raw_config.is_empty():
		overlay_animator.apply_phase2_overlay_profile({})
		return
	var resolved: Dictionary = {}
	var raw_statics = raw_config.get("static_overlays", [])
	var resolved_statics: Array = []
	for entry_variant in raw_statics:
		var entry: Dictionary = entry_variant
		var tex_path := String(entry.get("texture_path", ""))
		if tex_path.is_empty():
			continue
		var tex := _load_texture_from_asset_path(tex_path)
		if tex == null:
			_warn_character_visual_once("static_overlay_load_failed:%s" % tex_path, "Phase2 static overlay failed to load: %s" % tex_path)
			continue
		resolved_statics.append({"texture": tex, "z_index": int(entry.get("z_index", 0))})
	if not resolved_statics.is_empty():
		resolved["static_overlays"] = resolved_statics
	var raw_companion = raw_config.get("companion", {})
	if not raw_companion.is_empty():
		var rc: Dictionary = {}
		rc["linked_motion_id"] = String(raw_companion.get("linked_motion_id", ""))
		rc["z_index"] = int(raw_companion.get("z_index", 6))
		var f1i = raw_companion.get("frame_1_idle_path", null)
		rc["frame_1_idle"] = _load_texture_from_asset_path(String(f1i)) if f1i != null and not String(f1i).is_empty() else null
		var f2i := String(raw_companion.get("frame_2_idle_path", ""))
		if not f2i.is_empty():
			rc["frame_2_idle"] = _load_texture_from_asset_path(f2i)
		var f1a = raw_companion.get("frame_1_active_path", null)
		rc["frame_1_active"] = _load_texture_from_asset_path(String(f1a)) if f1a != null and not String(f1a).is_empty() else null
		var f2a := String(raw_companion.get("frame_2_active_path", ""))
		if not f2a.is_empty():
			rc["frame_2_active"] = _load_texture_from_asset_path(f2a)
		resolved["companion"] = rc
	overlay_animator.apply_phase2_overlay_profile(resolved)

func _warn_character_visual_once(warning_key: String, message: String) -> void:
	if character_visual_warnings_printed.has(warning_key):
		return
	character_visual_warnings_printed[warning_key] = true
	push_warning(message)

# ---------------------------------------------------------------------------
# Character visual state
# ---------------------------------------------------------------------------

func _update_character_visual_state(forced_ending_type: String = "") -> void:
	if background_placeholder == null:
		return
	var resolved_state := resolve_character_visual_state()
	var visual_state := String(resolved_state.get("base_state_key", "overall_init"))
	# Ending routing is unchanged; the pose artwork remains the active phase image.
	_update_phase_specific_visual_layers(forced_ending_type, resolved_state)
	var next_texture := _get_character_visual_texture(visual_state)
	if next_texture == null:
		return
	if visual_state != "overall_init":
		has_left_overall_init_visual = true
	if background_placeholder.texture == next_texture:
		return
	background_placeholder.texture = next_texture

func _bind_breathing_targets() -> void:
	if Engine.is_editor_hint():
		return
	if breathing_controller == null or background_placeholder == null:
		return
	if breathing_controller.has_method("bind_targets"):
		var base_target := background_placeholder
		var overlay_targets: Array = overlay_animator.get_overlay_layers()
		if active_character_profile != null and active_character_profile.get_breathing_target_layer_id() == "phase_2_background":
			base_target = phase_2_background_layer
			overlay_targets = []
		breathing_controller.bind_targets(base_target, overlay_targets)

func _update_phase_specific_visual_layers(
		forced_ending_type: String = "",
		resolved_state: Dictionary = {}
) -> void:
	_apply_phase_layer_texture(phase_2_background_layer, null)
	_apply_phase_layer_texture(phase_2_flush_layer, null)
	_apply_phase_layer_texture(phase_2_face_layer, _get_phase_2_face_texture(resolved_state))
	_apply_phase_layer_texture(phase_2_gameover_overlay, null)

func _apply_phase_layer_texture(layer: TextureRect, next_texture: Texture2D) -> void:
	if layer == null:
		return
	if layer.texture != next_texture:
		layer.texture = next_texture
	var should_show := next_texture != null
	if layer.visible != should_show:
		layer.visible = should_show

func _get_phase_layer_texture(layer_key: String) -> Texture2D:
	if character_layer_textures.has(layer_key):
		return character_layer_textures[layer_key] as Texture2D
	return null

func _get_phase_2_face_texture(resolved_state: Dictionary) -> Texture2D:
	var face_state := String(resolved_state.get("face_state_key", ""))
	if face_state.is_empty():
		return null
	return _get_phase_layer_texture(face_state)

func resolve_character_visual_state() -> Dictionary:
	if active_character_profile == null:
		return {}
	return active_character_profile.resolve_visual_state(
		current_visual_band,
		current_expression_state
	)

func set_character_expression_state(expression: int) -> void:
	var next_expression := clampi(
		expression,
		PhaseCharacterProfileClass.ExpressionState.NEUTRAL,
		PhaseCharacterProfileClass.ExpressionState.NEUTRAL_FACE
	)
	var compatibility_source := CharacterExpressionSource.COMPATIBILITY
	if next_expression == PhaseCharacterProfileClass.ExpressionState.NEUTRAL:
		var compatibility_request: Dictionary = _character_expression_requests.get(
			compatibility_source,
			{}
		)
		if compatibility_request.is_empty():
			return
		clear_character_expression(
			compatibility_source,
			int(compatibility_request.get("token", -1))
		)
		return
	request_character_expression(compatibility_source, next_expression)

func request_character_expression(source: CharacterExpressionSource, expression: int) -> int:
	_next_character_expression_token += 1
	var token := _next_character_expression_token
	_character_expression_requests[source] = {
		"token": token,
		"expression": clampi(
			expression,
			PhaseCharacterProfileClass.ExpressionState.NEUTRAL,
			PhaseCharacterProfileClass.ExpressionState.NEUTRAL_FACE
		),
	}
	_refresh_requested_character_expression()
	return token

func _show_timed_character_expression(source: CharacterExpressionSource, expression: int) -> void:
	var token := request_character_expression(source, expression)
	_timed_character_expression_requests[source] = {
		"token": token,
		"remaining": EXPRESSION_REACTION_DURATION,
	}

func _advance_character_expression_reactions(delta: float) -> void:
	for source in _timed_character_expression_requests.keys():
		var reaction: Dictionary = _timed_character_expression_requests[source]
		var remaining := float(reaction["remaining"]) - delta
		if remaining > 0.0:
			reaction["remaining"] = remaining
			continue
		_timed_character_expression_requests.erase(source)
		clear_character_expression(source, int(reaction["token"]))

func clear_character_expression(source: CharacterExpressionSource, token: int) -> bool:
	var request: Dictionary = _character_expression_requests.get(source, {})
	if request.is_empty() or int(request.get("token", -1)) != token:
		return false
	_character_expression_requests.erase(source)
	_refresh_requested_character_expression()
	return true

func clear_all_character_expression_requests() -> void:
	_character_expression_requests.clear()
	_timed_character_expression_requests.clear()
	# Advance the generation even when no request exists so every reset creates
	# a token boundary that delayed callbacks from an earlier run cannot cross.
	_next_character_expression_token += 1
	_refresh_requested_character_expression()

func get_character_expression_request_state() -> Dictionary:
	return {
		"requests": _character_expression_requests.duplicate(true),
		"has_conflict": character_expression_conflict,
		"presentation_expression": current_expression_state,
	}

func _refresh_requested_character_expression() -> void:
	var distinct_expressions: Dictionary = {}
	var latest_token: int = -1
	var next_expression := PhaseCharacterProfileClass.ExpressionState.NEUTRAL
	for request_variant in _character_expression_requests.values():
		var request: Dictionary = request_variant
		var expression: int = int(request.get(
			"expression",
			PhaseCharacterProfileClass.ExpressionState.NEUTRAL
		))
		distinct_expressions[expression] = true
		if int(request.get("token", -1)) > latest_token:
			latest_token = int(request.get("token", -1))
			next_expression = expression
	character_expression_conflict = distinct_expressions.size() > 1
	if current_expression_state == next_expression:
		return
	current_expression_state = next_expression
	_update_character_visual_state()

func _get_character_visual_texture(visual_state: String) -> Texture2D:
	if character_visual_textures.has(visual_state):
		return character_visual_textures[visual_state] as Texture2D
	var missing_path := ""
	if active_character_profile != null:
		missing_path = active_character_profile.get_texture_path(visual_state)
	_warn_character_visual_once("fallback:%s" % visual_state,
		"Character visual state '%s' missing, falling back. Expected: %s" % [visual_state, missing_path])
	if visual_state != "overall_init" and character_visual_textures.has("overall_init"):
		return character_visual_textures["overall_init"] as Texture2D
	if character_visual_textures.has("draft"):
		return character_visual_textures["draft"] as Texture2D
	return character_background

# ---------------------------------------------------------------------------
# Notifications, process, input
# ---------------------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_apply_character_alignment()
		if dialogue_panel != null:
			dialogue_panel.refresh_active_dialogue_position()
		if choice_panel != null:
			choice_panel.refresh_choice_anchor_positions()
		if not Engine.is_editor_hint():
			_sync_spot_anchor_layout()
	elif what == NOTIFICATION_PREDELETE:
		if not Engine.is_editor_hint() and overlay_animator != null:
			overlay_animator.stop()
		if not Engine.is_editor_hint() and breathing_controller != null \
				and breathing_controller.has_method("stop_breathing"):
			breathing_controller.stop_breathing()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_poll_character_presentation_prefetch()
	if tutorial_mode:
		return
	_advance_tail_animation(delta)
	_advance_character_expression_reactions(delta)
	if not run_active:
		_update_phase_debug_label()
		return
	if spot_manager != null:
		spot_manager.advance_chart()
	var ending_before_decay := EndingEvaluatorClass.evaluate(arousal_model)
	arousal_model.apply_decay(delta)
	arousal_model.update_peak(delta)
	var ending_after_decay := EndingEvaluatorClass.evaluate(arousal_model)
	if ending_before_decay.is_empty() and not ending_after_decay.is_empty():
		_begin_ending_transition(ending_after_decay, true)
		return
	_update_choice_timer_visual()
	_update_presentation()
	_check_ending()

static func physical_score_to_visual_band(physical_score: float) -> int:
	return clampi(floori(clampf(physical_score, 0.0, Config.MAX_VALUE) / 25.0), 0, PHYSIOLOGICAL_VISUAL_BAND_MAX)


static func visual_band_to_character_presentation_phase(visual_band: int) -> int:
	return clampi(visual_band, PHYSIOLOGICAL_VISUAL_BAND_MIN, PHYSIOLOGICAL_VISUAL_BAND_MAX) + 1


func _sync_character_presentation_phase_for_visual_band(visual_band: int) -> bool:
	var next_phase := visual_band_to_character_presentation_phase(visual_band)
	next_phase = maxi(current_presentation_phase, next_phase)
	if current_presentation_phase == next_phase and active_character_profile != null:
		return false
	var next_profile = _get_pose_profile(next_phase)
	if next_profile == null:
		push_error("GameSessionController: character presentation profile is unavailable for phase %d." % next_phase)
		return false
	var active_note_positions: Dictionary = {}
	if spot_manager != null:
		active_note_positions = spot_manager.capture_active_note_global_positions()
	current_presentation_phase = next_phase
	active_character_profile = next_profile
	_cache_character_visual_textures()
	_configure_pose_layers()
	overlay_motion_set = _build_overlay_motion_set()
	_apply_character_presentation_profile()
	# set_motion_set() rebuilds every overlay track in a stopped and hidden state.
	# A runtime pose switch must restart playback after the new tracks exist.
	if not Engine.is_editor_hint() and overlay_animator != null and run_active:
		overlay_animator.play_idle()
	_apply_character_alignment()
	if not Engine.is_editor_hint() and dialogue_panel != null:
		dialogue_panel.refresh_active_dialogue_position()
	if not Engine.is_editor_hint() and choice_panel != null:
		choice_panel.refresh_choice_anchor_positions()
	_sync_spot_anchor_layout()
	if spot_manager != null:
		spot_manager.restore_active_note_global_positions(active_note_positions)
		spot_manager.remove_notes_outside_interaction_mask()
	# Load only the next pose ahead of time. Requesting every later pose here
	# starts dozens of texture loads while the first notes are appearing.
	if next_phase < PHYSIOLOGICAL_VISUAL_BAND_COUNT:
		_begin_character_presentation_prefetch(next_phase + 1)
	return true


func _get_pose_profile(presentation_phase: int):
	if pose_profiles.has(presentation_phase):
		return pose_profiles[presentation_phase]
	var profile = PoseCharacterProfileClass.new(presentation_phase)
	if profile != null:
		pose_profiles[presentation_phase] = profile
	return profile


func _sync_physiological_visual_band(emit_crossing: bool = true) -> void:
	var next_visual_band := physical_score_to_visual_band(arousal_model.physical)
	var previous_visual_band := current_visual_band
	current_visual_band = maxi(current_visual_band, next_visual_band)
	_sync_character_presentation_phase_for_visual_band(current_visual_band)
	if previous_visual_band < PHYSIOLOGICAL_VISUAL_BAND_MIN:
		return
	if current_visual_band == previous_visual_band:
		return
	if not emit_crossing:
		return
	var direction := 1
	physiological_visual_band_changed.emit(
		previous_visual_band,
		current_visual_band,
		direction
	)


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not run_active or not pending_ending_type.is_empty() \
			or interaction_mode != InteractionMode.PSYCHOLOGICAL:
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed):
		return
	var bubble: CurrentSpeechBubble = dialogue_panel.current_speech_bubble
	if not _group_gap_active and (not bubble.is_visible_in_tree() \
			or (not bubble.is_streaming() \
			and (not _reading_step_active or _has_pending_psychological_choice()))):
		return
	var click_position: Vector2 = event.position
	for button: BaseButton in [interaction_mode_toggle.talk_button,
			interaction_mode_toggle.music_button, interaction_mode_toggle.toggle_button,
			phase_skip_button]:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(click_position):
			return
	get_viewport().set_input_as_handled()
	_on_dialogue_bubble_advance_requested()


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not run_active or not pending_ending_type.is_empty():
		return
	if event.is_action_pressed("toggle_interaction_mode"):
		get_viewport().set_input_as_handled()
		toggle_interaction_mode()
		return
	if interaction_mode != InteractionMode.PSYCHOLOGICAL:
		return
	if event.is_action_pressed("dialogue_left"):
		get_viewport().set_input_as_handled()
		_on_dialogue_choice_input(0)
	elif event.is_action_pressed("dialogue_right"):
		get_viewport().set_input_as_handled()
		_on_dialogue_choice_input(1)

func _on_dialogue_choice_input(index: int) -> void:
	if interaction_mode != InteractionMode.PSYCHOLOGICAL or not _has_pending_psychological_choice():
		return
	choice_panel.emit_choice_by_index(index)

func toggle_interaction_mode() -> void:
	if not pending_ending_type.is_empty():
		return
	if tutorial_mode:
		var overlay := get_node_or_null("TutorialOverlay") as TutorialOverlay
		if overlay != null:
			overlay.toggle_demo_mode()
		return
	var next_mode := InteractionMode.PHYSIOLOGICAL
	if interaction_mode == InteractionMode.PHYSIOLOGICAL:
		next_mode = InteractionMode.PSYCHOLOGICAL
	_set_interaction_mode(next_mode)


func set_interaction_mode(next_mode: InteractionMode) -> void:
	if not pending_ending_type.is_empty():
		return
	_set_interaction_mode(next_mode)


func _set_interaction_mode(next_mode: InteractionMode, force_sync: bool = false, preserve_note_audio: bool = false) -> void:
	if interaction_mode == next_mode and not force_sync:
		return
	if _first_safe_word_dialogue_active and next_mode == InteractionMode.PHYSIOLOGICAL:
		_first_safe_word_dialogue_active = false
		_first_safe_word_shown = false
		_safe_word_pending = true
	if interaction_mode != next_mode:
		_invalidate_reading_step()
		if next_mode == InteractionMode.PHYSIOLOGICAL:
			_clear_dialogue_expression()
	var entering_psychological_mode := interaction_mode != next_mode \
			and next_mode == InteractionMode.PSYCHOLOGICAL
	interaction_mode = next_mode
	if entering_psychological_mode and pending_ending_type.is_empty() and not tutorial_mode:
		_start_new_psychological_dialogue()
	_sync_interaction_mode_state(preserve_note_audio)
	interaction_mode_changed.emit(interaction_mode)

func _sync_interaction_mode_state(preserve_note_audio: bool = false) -> void:
	var psychological_active := interaction_mode == InteractionMode.PSYCHOLOGICAL
	psychological_mask.set_psychological_active(psychological_active)
	status_hud.set_physical_mode_active(not psychological_active)
	if interaction_mode_toggle != null:
		interaction_mode_toggle.set_interaction_mode(interaction_mode)
	if dialogue_panel != null:
		dialogue_panel.visible = psychological_active
	if choice_panel != null:
		choice_panel.visible = psychological_active
	psychological_dialogue_timer.set_paused(not psychological_active)
	# Physiological mode is interaction-only and no longer presents dialogue.
	physiological_dialogue_timer.stop()
	if _has_pending_psychological_choice() and not choice_timeout_timer.is_stopped():
		choice_timeout_timer.set_paused(not psychological_active)
	elif psychological_active:
		choice_timeout_timer.set_paused(false)
	if spot_manager != null:
		if psychological_active:
			spot_manager.suspend(not preserve_note_audio)
		else:
			spot_manager.resume()
	if psychological_active and pending_ending_type.is_empty() and not tutorial_mode:
		_restore_or_initialize_active_dialogue()

func _start_tutorial() -> void:
	run_active = false
	_stop_runtime_timers()
	background_anchor.hide()
	tutorial_character.show()
	var overlay := TUTORIAL_OVERLAY_SCENE.instantiate() as TutorialOverlay
	add_child(overlay)
	overlay.finished.connect(func() -> void: tutorial_finished.emit())
	overlay.skipped.connect(func() -> void: tutorial_skipped.emit())

# ---------------------------------------------------------------------------
# Run lifecycle
# ---------------------------------------------------------------------------

func reset_run() -> void:
	clear_all_character_expression_requests()
	if debug_start_phase_id == "phase_2":
		_reset_run_at_phase_2_threshold()
		return
	_reset_run_for_phase_index(_get_initial_phase_index())

func start_direct_in_phase_2() -> void:
	clear_all_character_expression_requests()
	_reset_run_at_phase_2_threshold()

func start_in_phase_for_debug(phase_id: String) -> void:
	clear_all_character_expression_requests()
	_reset_run_for_phase_id(phase_id)

func _reset_run_for_phase_id(phase_id: String) -> void:
	if phase_id == "phase_2":
		_reset_run_at_phase_2_threshold()
		return
	for index in range(phase_sequence.size()):
		if String(phase_sequence[index].phase_id) == phase_id:
			_reset_run_for_phase_index(index)
			return
	push_warning("Unknown phase id '%s' for debug start." % phase_id)
	_reset_run_for_phase_index(0)


func _reset_run_at_phase_2_threshold() -> void:
	_reset_run_for_phase_index(0)
	arousal_model.physical = Config.PHASE_2_PHYSICAL_THRESHOLD
	_sync_physiological_visual_band(false)
	_update_presentation()

func _reset_run_for_phase_index(phase_index: int) -> void:
	current_visual_band = -1
	_has_failed_safe_word_choice = false
	_safe_word_threshold_reached = false
	_first_safe_word_shown = false
	_safe_word_pending = false
	_first_safe_word_dialogue_active = false
	current_presentation_phase = 1
	active_character_profile = null
	shooting_tail_active = false
	current_combo = 0
	max_combo = 0
	run_active = true
	ending_transition_started = false
	pending_ending_type = ""
	if _ending_transition_tween != null:
		_ending_transition_tween.kill()
		_ending_transition_tween = null
	phase_transition_overlay.visible = false
	has_left_overall_init_visual = false
	has_switched_to_game_bgm = false
	last_requested_bgm_key = ""
	interaction_mode = InteractionMode.PHYSIOLOGICAL
	_last_spot_telemetry = {}
	_stop_runtime_timers()
	if spot_manager != null:
		spot_manager.restart_chart_run(_next_chart_run_seed())
	dialogue_panel.clear_history()
	_apply_phase_by_index(phase_index)
	arousal_model.reset()
	_sync_physiological_visual_band(false)
	psychological_dialogue_controller.reset(true)
	physiological_dialogue_controller.reset(true)
	if overlay_animator != null:
		overlay_animator.play_idle()
	if breathing_controller != null and breathing_controller.has_method("start_breathing"):
		breathing_controller.start_breathing()
	if spot_manager != null:
		spot_manager.start()
	_set_interaction_mode(interaction_mode, true)
	status_hud.update_combo(current_combo)
	_update_presentation()


func _next_chart_run_seed() -> int:
	var seed_text := OS.get_environment("VIOLIN_CHART_SEED").strip_edges() if OS.is_debug_build() else ""
	if seed_text.is_valid_int():
		return int(seed_text)
	var seed := _chart_run_rng.randi()
	while seed == _last_chart_run_seed:
		seed = _chart_run_rng.randi()
	_last_chart_run_seed = seed
	return seed

# ---------------------------------------------------------------------------
# Debug helpers
# ---------------------------------------------------------------------------

func apply_debug_values(value: float) -> void:
	if not pending_ending_type.is_empty():
		return
	arousal_model.physical = value
	arousal_model.emotional = value
	arousal_model.peak = value
	_update_presentation()

func force_ending(ending_type: String) -> void:
	_begin_ending_transition(ending_type)

func force_spawn_spot() -> void:
	if spot_manager != null and pending_ending_type.is_empty():
		spot_manager.force_spawn_spot()

func force_complete_spot() -> void:
	if spot_manager != null and pending_ending_type.is_empty():
		spot_manager.force_complete_spot()

func force_expire_spot() -> void:
	if spot_manager != null and pending_ending_type.is_empty():
		spot_manager.force_expire_spot()

func get_debug_state() -> Dictionary:
	var spot_state := spot_manager.get_debug_spot_state() if spot_manager != null else "no_manager"
	var telemetry := _last_spot_telemetry
	return {
		"screen": Config.SCREEN_GAME,
		"phase": _get_active_phase_id(),
		"physical": int(round(arousal_model.physical)),
		"emotional": int(round(arousal_model.emotional)),
		"peak": int(round(arousal_model.peak)),
		"spot": spot_state,
		"chart": spot_manager.get_chart_debug_state() if spot_manager != null else {},
		"spot_incr": "%.1f" % float(telemetry.get("incremental_gain", 0.0)),
		"spot_bonus": "%.1f" % float(telemetry.get("completion_bonus", 0.0)),
		"spot_penalty": "%.1f" % float(telemetry.get("penalty", 0.0)),
		"spot_net": "%.1f" % float(telemetry.get("net_physical_change", 0.0)),
		"alignment_x": "%.1f" % _resolved_character_alignment_offset.x
	}

# ---------------------------------------------------------------------------
# Spot manager signal handlers
# ---------------------------------------------------------------------------

func _on_spot_scrub_started() -> void:
	# Pause dialogue choice timer while player is actively scrubbing a spot.
	if _has_pending_psychological_choice() and not choice_timeout_timer.is_stopped():
		choice_timeout_timer.set_paused(true)

func _on_spot_scrub_ended() -> void:
	# Resume dialogue choice timer when scrub ends.
	if _has_pending_psychological_choice():
		choice_timeout_timer.set_paused(interaction_mode != InteractionMode.PSYCHOLOGICAL)

func _on_spot_telemetry_updated(telemetry: Dictionary) -> void:
	if not pending_ending_type.is_empty():
		return
	_last_spot_telemetry = telemetry
	_track_safe_word_threshold()
	if debug_overlay != null and debug_overlay.visible:
		debug_overlay.sync_live_readout(get_debug_state())


func _on_physiological_spot_hit() -> void:
	if not pending_ending_type.is_empty():
		return
	_show_timed_character_expression(CharacterExpressionSource.PHYSIOLOGICAL, PhaseCharacterProfileClass.ExpressionState.POSITIVE)


func _on_spot_combo_changed(next_combo: int) -> void:
	if not pending_ending_type.is_empty():
		return
	var previous_combo := current_combo
	current_combo = maxi(next_combo, 0)
	max_combo = maxi(max_combo, current_combo)
	if status_hud != null:
		status_hud.update_combo(current_combo, current_combo > previous_combo)


func _on_physiological_spot_completed() -> void:
	if not pending_ending_type.is_empty():
		return
	_on_physiological_spot_hit()
	_show_pending_safe_word_after_spot(true)


func _on_physiological_spot_failed(_progress_ratio: float, _penalty: float) -> void:
	if not pending_ending_type.is_empty():
		return
	_show_timed_character_expression(CharacterExpressionSource.PHYSIOLOGICAL, PhaseCharacterProfileClass.ExpressionState.NEGATIVE)
	_play_failure_flash()
	_show_pending_safe_word_after_spot()


func _track_safe_word_threshold() -> bool:
	if not run_active or _safe_word_threshold_reached \
			or arousal_model.physical < Config.SAFE_WORD_PHYSICAL_THRESHOLD:
		return false
	_safe_word_threshold_reached = true
	_safe_word_pending = psychological_dialogue_controller.has_safe_word_event()
	return _safe_word_pending


func _show_pending_safe_word_after_spot(preserve_note_audio: bool = false) -> void:
	_track_safe_word_threshold()
	if _safe_word_pending and interaction_mode == InteractionMode.PHYSIOLOGICAL:
		_set_interaction_mode(InteractionMode.PSYCHOLOGICAL, false, preserve_note_audio)

# ---------------------------------------------------------------------------
# Dialogue
# ---------------------------------------------------------------------------

func _on_psychological_dialogue_timer_timeout(generation: int) -> void:
	if _group_gap_active:
		_advance_psychological_dialogue(generation)

func _on_dialogue_bubble_advance_requested() -> void:
	if not pending_ending_type.is_empty():
		return
	if _group_gap_active:
		_advance_psychological_dialogue(_reading_step_generation)
		return
	if dialogue_panel.current_speech_bubble.is_streaming():
		dialogue_panel.current_speech_bubble.finish_dialogue_stream()
		return
	_advance_psychological_dialogue(_reading_step_generation)

func _advance_psychological_dialogue(generation: int) -> void:
	if not run_active or ending_transition_started \
			or interaction_mode != InteractionMode.PSYCHOLOGICAL \
			or _has_pending_psychological_choice() \
			or not _reading_step_active or generation != _reading_step_generation \
			or _reading_step_advancing:
		return
	var frame := Engine.get_process_frames()
	if frame == _last_reading_advance_frame:
		return
	_last_reading_advance_frame = frame
	_reading_step_advancing = true
	var was_group_gap := _group_gap_active
	_invalidate_reading_step()
	if was_group_gap:
		_push_next_dialogue_event(InteractionMode.PSYCHOLOGICAL)
	elif psychological_dialogue_controller.is_group_complete():
		dialogue_panel.hide_current_line()
		_clear_dialogue_expression()
		_start_psychological_dialogue_timer(
			Config.PSYCHOLOGICAL_GROUP_GAP_SECONDS, true
		)
	else:
		_push_next_dialogue_event(InteractionMode.PSYCHOLOGICAL)
	_reading_step_advancing = false

func _on_physiological_dialogue_timer_timeout() -> void:
	# Kept as a connected no-op so older scenes remain load-compatible.
	physiological_dialogue_timer.stop()

func _on_choice_selected(choice_quality: String, choice_text: String) -> void:
	if not run_active or not pending_ending_type.is_empty() \
			or interaction_mode != InteractionMode.PSYCHOLOGICAL or not _has_pending_psychological_choice():
		return
	choice_timeout_timer.stop()
	dialogue_panel.hide_prompt()
	choice_panel.clear_choices()
	var is_safe_word_choice := psychological_dialogue_controller.is_safe_word_choice_pending()
	var outcome := psychological_dialogue_controller.apply_choice(choice_quality, arousal_model)
	if not is_safe_word_choice:
		var effect := str(outcome.get("choice_effect", ""))
		var adaptive_outcome := 0.0
		if effect == "positive" or (effect.is_empty() and choice_quality == "good"):
			adaptive_outcome = 1.0
		elif effect == "negative" or effect == "bad_ending" or (effect.is_empty() and choice_quality == "bad"):
			adaptive_outcome = -1.0
		arousal_model.record_emotional_outcome(adaptive_outcome)
	if is_safe_word_choice:
		_first_safe_word_dialogue_active = false
	if is_safe_word_choice and bool(outcome.get("is_wrong_choice", false)):
		_has_failed_safe_word_choice = true
	var ending_type := str(outcome.get("ending_type", ""))
	if ending_type.is_empty():
		ending_type = EndingEvaluatorClass.evaluate(arousal_model)
	if not ending_type.is_empty():
		_begin_ending_transition(ending_type, true)
		return
	dialogue_panel.append_history(choice_text, "player")
	var is_wrong_choice := bool(outcome.get("is_wrong_choice", false))
	_show_timed_character_expression(
		CharacterExpressionSource.PSYCHOLOGICAL,
		PhaseCharacterProfileClass.ExpressionState.NEGATIVE if is_wrong_choice \
		else PhaseCharacterProfileClass.ExpressionState.PSYCHOLOGICAL_POSITIVE
	)
	_apply_dialogue_expression(str(outcome.get("reply_expression", "")))
	if is_wrong_choice:
		_play_failure_flash()
	else:
		character_area.show_success_heart_burst()
	arousal_model.refresh_emotional_activity()
	var reply_text := str(outcome.get("reply", ""))
	if not reply_text.is_empty():
		dialogue_panel.append_history(reply_text, _dialogue_speaker_type(str(outcome.get("reply_speaker", ""))))
	character_area.show_choice_reaction(choice_quality)
	_schedule_next_dialogue_message(InteractionMode.PSYCHOLOGICAL, reply_text)
	_update_presentation()

func _on_choice_timeout() -> void:
	if not run_active or not pending_ending_type.is_empty() or interaction_mode != InteractionMode.PSYCHOLOGICAL \
			or not _has_pending_psychological_choice():
		return
	var ordinary_choice := not psychological_dialogue_controller.is_safe_word_choice_pending()
	if not ordinary_choice:
		_first_safe_word_dialogue_active = false
	choice_timeout_timer.stop()
	dialogue_panel.hide_prompt()
	choice_panel.clear_choices()
	dialogue_panel.hide_current_line()
	character_area.show_ignored_reaction()
	psychological_dialogue_controller.reset()
	if ordinary_choice:
		var penalty := maxf(0.0, active_phase_config.choice_timeout_emotional_penalty)
		arousal_model.apply_emotional(-penalty)
		arousal_model.record_emotional_outcome(-0.5)
		var ending_type := EndingEvaluatorClass.evaluate(arousal_model)
		if not ending_type.is_empty():
			_begin_ending_transition(ending_type, true)
			return
	_start_psychological_dialogue_timer(
		Config.PSYCHOLOGICAL_GROUP_GAP_SECONDS, true
	)
	_update_presentation()

func _push_next_dialogue_event(mode: InteractionMode) -> void:
	if not pending_ending_type.is_empty() or interaction_mode != mode or mode == InteractionMode.PHYSIOLOGICAL:
		return
	_invalidate_reading_step()
	var controller: DialogueChoiceController = _get_dialogue_controller(mode)
	var should_force_safe_word: bool = not _has_failed_safe_word_choice \
			and controller.has_safe_word_event() and _safe_word_pending
	var include_safe_word: bool = not _has_failed_safe_word_choice \
			and _first_safe_word_shown and controller.has_safe_word_event()
	var prompt: Dictionary = controller.next_event(
		arousal_model.physical,
		arousal_model.emotional,
		should_force_safe_word,
		include_safe_word
	)
	if prompt.is_empty():
		return
	if _safe_word_pending and controller.current_feedback_index == 0:
		var condition := controller.current_entry.get("condition", {}) as Dictionary
		if str(condition.get("event", "")) == "safe_word":
			_safe_word_pending = false
			_first_safe_word_shown = true
			_first_safe_word_dialogue_active = true
	if mode == InteractionMode.PHYSIOLOGICAL and prompt.has("choices"):
		push_warning("Physiological dialogue attempted to expose choices; choices were ignored.")
		prompt.erase("choices")
	var prompt_text := str(prompt.get("text", Config.FEEDBACK_MESSAGE_TEXT))
	_apply_dialogue_expression(str(prompt.get("expression", "")))
	var speaker_type := _dialogue_speaker_type(str(prompt.get("speaker", "")))
	if mode == InteractionMode.PSYCHOLOGICAL and prompt.has("choices"):
		dialogue_panel.hide_prompt()
		dialogue_panel.append_history(prompt_text, speaker_type)
		choice_panel.show_choices(prompt.get("choices", {}))
		psychological_dialogue_timer.stop()
		choice_timeout_timer.start(float(active_phase_config.choice_timeout_seconds))
		_update_choice_timer_visual()
	else:
		dialogue_panel.hide_prompt()
		dialogue_panel.append_history(prompt_text, speaker_type)
		if mode == InteractionMode.PSYCHOLOGICAL:
			choice_panel.clear_choices()
			choice_timeout_timer.stop()
		_schedule_next_dialogue_message(mode, prompt_text)

func _apply_dialogue_expression(authored_expression: String) -> void:
	if authored_expression.is_empty():
		return
	var expression: int = PhaseCharacterProfileClass.expression_from_dialogue_label(authored_expression)
	if expression < 0:
		push_warning("Unknown dialogue expression: %s" % authored_expression)
		return
	_dialogue_expression_token = request_character_expression(CharacterExpressionSource.DIALOGUE, expression)

func _clear_dialogue_expression() -> void:
	if _dialogue_expression_token == 0:
		return
	clear_character_expression(CharacterExpressionSource.DIALOGUE, _dialogue_expression_token)
	_dialogue_expression_token = 0

func _dialogue_speaker_type(authored_speaker: String) -> String:
	match authored_speaker:
		"小提琴":
			return "companion"
		"主角":
			return "player"
		_:
			return "unassigned"

func _schedule_next_dialogue_message(mode: InteractionMode, displayed_text: String = "") -> void:
	if mode == InteractionMode.PSYCHOLOGICAL:
		_wait_for_psychological_dialogue_click()
		return
	var wait_time := active_phase_config.reading_duration_for_text(displayed_text)
	var timer := _get_dialogue_timer(mode)
	timer.start(wait_time)
	timer.set_paused(interaction_mode != mode)

func _wait_for_psychological_dialogue_click() -> void:
	_invalidate_reading_step()
	_reading_step_active = true

func _start_psychological_dialogue_timer(wait_time: float, group_gap: bool) -> void:
	_invalidate_reading_step()
	_reading_step_active = true
	_group_gap_active = group_gap
	_reading_timeout_callback = _on_psychological_dialogue_timer_timeout.bind(_reading_step_generation)
	psychological_dialogue_timer.timeout.connect(_reading_timeout_callback, CONNECT_ONE_SHOT)
	psychological_dialogue_timer.start(wait_time)
	psychological_dialogue_timer.set_paused(interaction_mode != InteractionMode.PSYCHOLOGICAL)

func _invalidate_reading_step() -> void:
	_reading_step_active = false
	_group_gap_active = false
	_reading_step_generation += 1
	psychological_dialogue_timer.stop()
	if _reading_timeout_callback.is_valid() \
			and psychological_dialogue_timer.timeout.is_connected(_reading_timeout_callback):
		psychological_dialogue_timer.timeout.disconnect(_reading_timeout_callback)
	_reading_timeout_callback = Callable()

func _start_new_psychological_dialogue() -> void:
	psychological_dialogue_timer.stop()
	_clear_dialogue_expression()
	choice_timeout_timer.stop()
	psychological_dialogue_controller.reset()
	if dialogue_panel != null:
		dialogue_panel.clear_history()
		dialogue_panel.hide_prompt()
	if choice_panel != null:
		choice_panel.clear_choices()
	_push_next_dialogue_event(InteractionMode.PSYCHOLOGICAL)

func _restore_or_initialize_active_dialogue() -> void:
	if interaction_mode == InteractionMode.PHYSIOLOGICAL:
		if dialogue_panel != null:
			dialogue_panel.visible = false
		return
	if _group_gap_active:
		return
	var controller: DialogueChoiceController = _get_dialogue_controller(interaction_mode)
	var current_line: String = controller.get_current_line()
	if current_line.is_empty():
		_push_next_dialogue_event(interaction_mode)
		return
	dialogue_panel.restore_current_character_line(current_line)

func _get_dialogue_controller(mode: InteractionMode) -> DialogueChoiceController:
	if mode == InteractionMode.PHYSIOLOGICAL:
		return physiological_dialogue_controller
	return psychological_dialogue_controller

func _get_dialogue_timer(mode: InteractionMode) -> Timer:
	if mode == InteractionMode.PHYSIOLOGICAL:
		return physiological_dialogue_timer
	return psychological_dialogue_timer

func _has_pending_psychological_choice() -> bool:
	return psychological_dialogue_controller.choice_prompt_pending

# ---------------------------------------------------------------------------
# Ending transition
# ---------------------------------------------------------------------------

func _check_ending() -> void:
	if ending_transition_started or not pending_ending_type.is_empty():
		return
	var ending_type := EndingEvaluatorClass.evaluate(arousal_model)
	if ending_type.is_empty():
		return
	# Keep the existing safeword priority for score peaks. Depletion must still
	# resolve immediately, including while its dialogue is on screen.
	if ending_type != Config.PEAK_DEPLETION_FAILURE_ENDING \
			and (_safe_word_pending or _first_safe_word_dialogue_active):
		if _safe_word_pending and interaction_mode == InteractionMode.PHYSIOLOGICAL:
			_set_interaction_mode(InteractionMode.PSYCHOLOGICAL)
		return
	_begin_ending_transition(ending_type)

func _begin_ending_transition(ending_type: String, immediate_line: bool = false) -> void:
	if ending_transition_started or not pending_ending_type.is_empty() or ending_type.is_empty():
		return
	# Lock the evaluated result before any timer, input, or visual callback can run.
	pending_ending_type = ending_type
	ending_transition_started = true
	run_active = false
	_stop_runtime_timers(true)
	# A score-changing input can end the run before the next presentation update.
	status_hud.update_values(arousal_model.physical, arousal_model.emotional, arousal_model.peak)
	if immediate_line or ending_type == Config.SAFEWORD_IGNORED_FAILURE_ENDING:
		_show_pending_ending_line()
		return
	var dialogue_ending := ending_type != Config.PHYSICAL_IMBALANCE_FAILURE_ENDING \
			and not (ending_type == Config.SUCCESS_ENDING \
			and interaction_mode == InteractionMode.PHYSIOLOGICAL)
	if dialogue_ending:
		var safe_point_delay := 0.0
		if interaction_mode == InteractionMode.PSYCHOLOGICAL and dialogue_panel.visible \
				and dialogue_panel.current_speech_bubble.visible:
			safe_point_delay = minf(
				dialogue_panel.current_speech_bubble.get_remaining_stream_duration(),
				ENDING_SAFE_POINT_MAX_SECONDS
			)
		_ending_transition_tween = create_tween()
		_ending_transition_tween.tween_interval(safe_point_delay + 0.1)
		_ending_transition_tween.tween_callback(_show_pending_ending_line)
		return
	if ending_type == Config.PHYSICAL_IMBALANCE_FAILURE_ENDING:
		# Keep the existing expression mapping and its negative artwork.
		request_character_expression(CharacterExpressionSource.COMPATIBILITY,
			PhaseCharacterProfileClass.ExpressionState.NEGATIVE)
		_ending_transition_tween = create_tween()
		_ending_transition_tween.tween_interval(0.45)
		_ending_transition_tween.tween_callback(_play_ending_transition_fade.bind(ending_type))
		return
	if current_presentation_phase == 4 and roundi(Config.clamp_value(arousal_model.physical)) == 100:
		set_shooting_tail_active(true)
		_ending_transition_tween = create_tween()
		_ending_transition_tween.tween_interval(ENDING_SHOOTING_TAIL_HOLD_SECONDS)
		_ending_transition_tween.tween_callback(_play_ending_transition_fade.bind(ending_type))
		return
	_play_ending_transition_fade(ending_type)

func _show_pending_ending_line() -> void:
	if pending_ending_type.is_empty():
		return
	if interaction_mode == InteractionMode.PHYSIOLOGICAL:
		# This is the same forced switch used by the physiological-50 safeword.
		_set_interaction_mode(InteractionMode.PSYCHOLOGICAL)
	var bubble: CurrentSpeechBubble = dialogue_panel.current_speech_bubble
	if bubble.is_streaming():
		bubble.finish_dialogue_stream()
	choice_panel.clear_choices()
	var line := _get_ending_transition_line(pending_ending_type)
	dialogue_panel.append_history(line, "companion")
	bubble.finish_dialogue_stream()
	_ending_transition_tween = create_tween()
	_ending_transition_tween.tween_interval(ENDING_LINE_HOLD_SECONDS)
	_ending_transition_tween.tween_callback(_play_ending_transition_fade.bind(pending_ending_type))

func _get_ending_transition_line(ending_type: String) -> String:
	var file := FileAccess.open(LocaleService.dialogue_path("endings"), FileAccess.READ)
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			var entries: Dictionary = parsed.get("entries", {})
			var entry: Dictionary = entries.get(ending_type, {})
			var line := String(entry.get("transition_line", ""))
			if not line.is_empty():
				return line
	return "啊！……" if ending_type == Config.SUCCESS_ENDING else "唔……"

func _play_ending_transition_fade(ending_type: String) -> void:
	if pending_ending_type != ending_type:
		return
	if phase_transition_overlay == null:
		_request_ending_transition(ending_type)
		return
	var fade_color := Color.WHITE if ending_type == Config.SUCCESS_ENDING else Color.BLACK
	var overlay_start_color := Color(fade_color.r, fade_color.g, fade_color.b, 0.0)
	var opaque_color := Color(fade_color.r, fade_color.g, fade_color.b, 1.0)
	phase_transition_overlay.color = overlay_start_color
	phase_transition_overlay.visible = true
	_ending_transition_tween = create_tween()
	_ending_transition_tween.tween_property(phase_transition_overlay, "color", opaque_color, ENDING_FADE_SECONDS)
	_ending_transition_tween.tween_callback(_request_ending_transition.bind(ending_type))

func _request_ending_transition(ending_type: String) -> void:
	if pending_ending_type != ending_type:
		return
	pending_ending_type = ""
	if ending_requested.get_connections().size() > 0:
		ending_requested.emit(ending_type)
		return
	call_deferred("_show_standalone_ending", ending_type)

func _show_standalone_ending(ending_type: String) -> void:
	if not is_inside_tree():
		return
	var parent := get_parent()
	if parent == null:
		return
	var ending_screen := ENDING_SCENE.instantiate()
	ending_screen.safe_word = safe_word
	ending_screen.set_result(ending_type)
	ending_screen.restart_pressed.connect(_restart_standalone_run)
	ending_screen.back_to_title_pressed.connect(_return_to_title_standalone)
	var sibling_index := get_index()
	parent.add_child(ending_screen)
	parent.move_child(ending_screen, sibling_index)
	queue_free()

func _restart_standalone_run() -> void:
	var current_screen := get_tree().current_scene
	if current_screen != null and current_screen.scene_file_path == GAME_SCENE.resource_path:
		get_tree().reload_current_scene()
		return
	get_tree().change_scene_to_packed(GAME_SCENE)

func _return_to_title_standalone() -> void:
	get_tree().change_scene_to_packed(TITLE_SCENE)

# ---------------------------------------------------------------------------
# Presentation
# ---------------------------------------------------------------------------

func _update_presentation() -> void:
	if Engine.is_editor_hint():
		return
	if _track_safe_word_threshold() and interaction_mode == InteractionMode.PSYCHOLOGICAL \
			and not _has_pending_psychological_choice():
		_start_new_psychological_dialogue()
	_sync_physiological_visual_band()
	_update_character_visual_state()
	_update_bgm_state()
	character_area.update_emotion_state(arousal_model.get_emotion_state())
	status_hud.update_values(
		arousal_model.physical,
		arousal_model.emotional,
		arousal_model.peak
	)
	_update_score_warning_state()
	_update_phase_debug_label()
	if debug_overlay != null and debug_overlay.visible:
		debug_overlay.sync_live_readout(get_debug_state())


func _update_score_warning_state() -> void:
	var next_physical_low: bool = arousal_model.physical <= Config.LOW_SCORE_WARNING_THRESHOLD
	var next_emotional_low: bool = arousal_model.emotional <= Config.LOW_SCORE_WARNING_THRESHOLD
	var low_warning_changed: bool = (
		physical_low_warning_active != next_physical_low
		or emotional_low_warning_active != next_emotional_low
	)
	if low_warning_changed:
		physical_low_warning_active = next_physical_low
		emotional_low_warning_active = next_emotional_low
		if status_hud != null:
			status_hud.set_score_warnings(
				physical_low_warning_active,
				emotional_low_warning_active
			)
		score_warning_changed.emit(
			physical_low_warning_active,
			emotional_low_warning_active
		)

	var difference: float = absf(arousal_model.physical - arousal_model.emotional)
	var next_imbalance_active: bool = (
		difference > Config.SCORE_IMBALANCE_WARNING_THRESHOLD
		and not is_equal_approx(arousal_model.physical, arousal_model.emotional)
	)
	var next_lower_mode: int = -1
	if next_imbalance_active:
		next_lower_mode = InteractionMode.PHYSIOLOGICAL \
				if arousal_model.physical < arousal_model.emotional \
				else InteractionMode.PSYCHOLOGICAL
	var imbalance_changed: bool = (
		imbalance_warning_active != next_imbalance_active
		or lower_score_mode != next_lower_mode
	)
	if imbalance_changed:
		imbalance_warning_active = next_imbalance_active
		lower_score_mode = next_lower_mode
		if interaction_mode_toggle != null:
			interaction_mode_toggle.set_imbalance_warning(
				imbalance_warning_active,
				lower_score_mode
			)
		score_imbalance_changed.emit(imbalance_warning_active, lower_score_mode)

func _update_choice_timer_visual() -> void:
	if _has_pending_psychological_choice() and not choice_timeout_timer.is_stopped():
		var seconds_left := choice_timeout_timer.time_left
		var progress := seconds_left / maxf(choice_timeout_timer.wait_time, 0.001)
		choice_panel.set_timeout_progress(progress)
		return
	choice_panel.set_timeout_progress(0.0)

func _update_bgm_state() -> void:
	if has_switched_to_game_bgm:
		return
	has_switched_to_game_bgm = true
	last_requested_bgm_key = "gameplay"
	bgm_requested.emit("gameplay", true)

func _update_phase_debug_label() -> void:
	if phase_debug_label == null:
		return
	phase_debug_label.text = "Phase: %s" % _get_active_phase_id()
	phase_debug_label.visible = debug_overlay != null and debug_overlay.visible
	if phase_skip_button != null:
		var can_skip: bool = arousal_model.physical < Config.PHASE_2_PHYSICAL_THRESHOLD
		phase_skip_button.visible = debug_overlay != null and debug_overlay.visible and can_skip
		phase_skip_button.disabled = not can_skip

func _update_layout_debug_regions() -> void:
	var debug_visible := show_layout_debug_bounds
	for region in layout_debug_regions:
		region.visible = debug_visible
	if character_prompt_region != null:
		character_prompt_region.set_debug_bounds_visible(debug_visible)
	if speech_bubble_anchor != null:
		speech_bubble_anchor.visible = debug_visible
	_set_choice_anchor_debug_visible(left_choice_anchor_root, debug_visible)
	_set_choice_anchor_debug_visible(right_choice_anchor_root, debug_visible)

func _apply_character_alignment() -> void:
	if character_alignment_root == null:
		return
	var phase_alignment_offset := _resolve_active_phase_alignment_offset()
	# The art can be trembling during a score-driven pose change. Keep its
	# temporary visual offset out of the persistent character alignment.
	phase_alignment_offset += background_anchor.position
	_resolved_character_alignment_offset = Vector2(
		shared_character_alignment_offset.x + phase_alignment_offset.x,
		phase_alignment_offset.y
	)
	character_alignment_root.position = _resolved_character_alignment_offset

func _resolve_active_phase_alignment_offset() -> Vector2:
	if active_character_profile == null or character_alignment_root == null:
		return Vector2.ZERO
	var focus_layer := _get_character_alignment_focus_layer()
	if focus_layer == null or focus_layer.texture == null:
		return Vector2.ZERO
	var focus_position := _get_texture_normalized_position_in_alignment_root(
		focus_layer,
		active_character_profile.character_visual_focus_normalized
	)
	var texture_size: Vector2 = focus_layer.texture.get_size()
	var bottom_position := _get_texture_visible_normalized_position_in_alignment_root(
		focus_layer,
		Vector2(
			active_character_profile.character_visual_focus_normalized.x,
			active_character_profile.get_character_visual_bottom_normalized(texture_size)
		)
	)
	var target_x := character_alignment_root.size.x * 0.5
	var target_y := character_alignment_root.size.y
	return Vector2(target_x - focus_position.x, target_y - bottom_position.y)

func _get_character_alignment_focus_layer() -> TextureRect:
	return background_placeholder

func _get_texture_normalized_position_in_alignment_root(texture_rect: TextureRect, normalized_position: Vector2) -> Vector2:
	var texture := texture_rect.texture
	if texture == null:
		return Vector2.ZERO
	var texture_size: Vector2 = texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return Vector2.ZERO
	var root_transform: Transform2D = character_alignment_root.get_global_transform_with_canvas()
	var texture_transform: Transform2D = texture_rect.get_global_transform_with_canvas()
	var root_to_texture: Transform2D = root_transform.affine_inverse() * texture_transform
	var content_rect: Rect2 = _get_texture_content_rect(texture_rect, texture_size)
	return root_to_texture.origin + content_rect.position + content_rect.size * normalized_position

func _get_texture_visible_normalized_position_in_alignment_root(texture_rect: TextureRect, normalized_position: Vector2) -> Vector2:
	var texture := texture_rect.texture
	if texture == null:
		return Vector2.ZERO
	var texture_size: Vector2 = texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return Vector2.ZERO
	var root_transform: Transform2D = character_alignment_root.get_global_transform_with_canvas()
	var texture_transform: Transform2D = texture_rect.get_global_transform_with_canvas()
	var root_to_texture: Transform2D = root_transform.affine_inverse() * texture_transform
	var content_rect: Rect2 = _get_texture_content_rect(texture_rect, texture_size)
	var unclipped_position := content_rect.position + content_rect.size * normalized_position
	var clipped_position := unclipped_position.clamp(Vector2.ZERO, texture_rect.size)
	return root_to_texture.origin + clipped_position

func _get_texture_content_rect(texture_rect: TextureRect, texture_size: Vector2) -> Rect2:
	var rect_size: Vector2 = texture_rect.size
	if rect_size.x <= 0.0 or rect_size.y <= 0.0:
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	match texture_rect.stretch_mode:
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			var centered_scale: float = min(rect_size.x / texture_size.x, rect_size.y / texture_size.y)
			var centered_size: Vector2 = texture_size * centered_scale
			return Rect2((rect_size - centered_size) * 0.5, centered_size)
		TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			var covered_scale: float = max(rect_size.x / texture_size.x, rect_size.y / texture_size.y)
			var covered_size: Vector2 = texture_size * covered_scale
			return Rect2((rect_size - covered_size) * 0.5, covered_size)
		TextureRect.STRETCH_KEEP_CENTERED:
			return Rect2((rect_size - texture_size) * 0.5, texture_size)
		TextureRect.STRETCH_KEEP_ASPECT:
			var aspect_scale: float = min(rect_size.x / texture_size.x, rect_size.y / texture_size.y)
			return Rect2(Vector2.ZERO, texture_size * aspect_scale)
		TextureRect.STRETCH_KEEP:
			return Rect2(Vector2.ZERO, texture_size)
		_:
			return Rect2(Vector2.ZERO, rect_size)

# ---------------------------------------------------------------------------
# Timer helpers
# ---------------------------------------------------------------------------

func _stop_runtime_timers(preserve_violin_audio: bool = false) -> void:
	if violin_audio != null and not preserve_violin_audio:
		violin_audio.stop_all()
	_invalidate_reading_step()
	physiological_dialogue_timer.stop()
	spot_spawn_timer.stop()
	choice_timeout_timer.stop()
	if spot_manager != null:
		spot_manager.stop(not preserve_violin_audio)
	if failure_flash != null:
		failure_flash.clear_flash()
	if overlay_animator != null:
		overlay_animator.stop()
	if breathing_controller != null and breathing_controller.has_method("stop_breathing"):
		breathing_controller.stop_breathing()
	if choice_panel != null:
		choice_panel.clear_choices()

# ---------------------------------------------------------------------------
# Misc helpers
# ---------------------------------------------------------------------------

func _sync_spot_anchor_layout() -> void:
	if Engine.is_editor_hint() or spot_manager == null or character_prompt_region == null:
		return
	spot_manager.set_available_anchor_ids(character_prompt_region.get_interaction_spot_anchor_ids())
	var prompt_layer := character_area.get_node_or_null("PromptLayer") as Control
	spot_manager.set_bounds_rect(Rect2(Vector2.ZERO, prompt_layer.size) if prompt_layer != null else _get_prompt_region_rect_in_prompt_layer())

func _play_failure_flash() -> void:
	if failure_flash != null:
		failure_flash.play_flash()

func _get_choice_anchor_children(anchor_root: Control) -> Array[Control]:
	var anchors: Array[Control] = []
	if anchor_root == null:
		return anchors
	for child in anchor_root.get_children():
		if child is Control:
			anchors.append(child as Control)
	return anchors

func _set_choice_anchor_debug_visible(anchor_root: Control, debug_visible: bool) -> void:
	if anchor_root == null:
		return
	for child in anchor_root.get_children():
		if child is Control:
			(child as Control).visible = debug_visible

func _get_prompt_region_rect_in_prompt_layer() -> Rect2:
	var prompt_layer := character_area.get_node_or_null("PromptLayer") as Control
	if prompt_layer == null or character_prompt_region == null:
		return Rect2()
	var global_rect: Rect2 = character_prompt_region.get_region_global_rect()
	var local_position: Vector2 = prompt_layer.get_global_transform_with_canvas().affine_inverse() * global_rect.position
	return Rect2(local_position, global_rect.size)

func _update_prompt_anchor_layout_from_profile() -> void:
	if active_character_profile == null or character_prompt_region == null:
		return
	character_prompt_region.apply_profile(active_character_profile)
	character_prompt_region.set_debug_bounds_visible(show_layout_debug_bounds)

func _capture_debug_breathing_frames() -> void:
	call_deferred("_capture_debug_breathing_frames_async")

func _capture_debug_breathing_frames_async() -> void:
	await get_tree().process_frame
	var capture_delays := [0.15, 0.55, 0.95]
	for index in range(capture_delays.size()):
		await get_tree().create_timer(capture_delays[index]).timeout
		var image := get_viewport().get_texture().get_image()
		if image == null:
			continue
		var save_path := "C:/tmp/godot_breathing_debug_%d.png" % [index + 1]
		var save_result := image.save_png(save_path)
		if save_result != OK:
			push_warning("Failed to save breathing debug capture: %s (%s)" % [save_path, error_string(save_result)])

func _get_phase_value(property_name: String, fallback: Variant) -> Variant:
	if active_phase_config != null:
		return active_phase_config.get(property_name)
	return fallback

func _get_active_phase_id() -> String:
	return "phase_%d" % visual_band_to_character_presentation_phase(physical_score_to_visual_band(arousal_model.physical))


func _on_phase_2_skip_pressed() -> void:
	if arousal_model.physical >= Config.PHASE_2_PHYSICAL_THRESHOLD:
		return
	_reset_run_at_phase_2_threshold()
