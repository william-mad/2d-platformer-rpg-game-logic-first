class_name AudioDirectorSystem
extends Node

## Centralized Dynamic Music Director, Smart Mixer, and Pooled SFX/UI Manager.
## Autoloaded as `AudioDirector` with `PROCESS_MODE_ALWAYS`.
##
## Features:
## - Dual-deck equal-power music crossfading (`DeckA` / `DeckB`) with per-track dB trims
## - Priority-layered music stack (`cutscene` > `game_over` > `combat` > `mother_care_chase`
##   > `activity_minigame` > `curfew` > `scene_exploration` > `title`)
## - Smart ducking & low-pass muffling on manual pause / modal dialogue (ignoring hit-stop)
## - Indoor vs. outdoor `Ambience` dampening + `WeatherSystem` ambience blending
## - Celebratory stingers that briefly duck active music decks without ducking themselves
## - Pooled 1D/2D SFX and UI playback with pitch variation and spam-cooldown protection

signal music_track_changed(cue_id: StringName, layer_id: StringName)
signal music_duck_state_changed(duck_db: float, muffled: bool)
signal ambience_environment_changed(is_indoors: bool, weather_cue_id: StringName)

const DEFAULT_CATALOG_PATH := "res://data/audio/audio_catalog.tres"

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"

const LAYER_CUTSCENE: StringName = &"cutscene"
const LAYER_GAME_OVER: StringName = &"game_over"
const LAYER_COMBAT: StringName = &"combat"
const LAYER_MOTHER_CARE_CHASE: StringName = &"mother_care_chase"
const LAYER_ACTIVITY_MINIGAME: StringName = &"activity_minigame"
const LAYER_CURFEW: StringName = &"curfew"
const LAYER_SCENE_EXPLORATION: StringName = &"scene_exploration"
const LAYER_TITLE: StringName = &"title"

const DEFAULT_LAYER_PRIORITIES := {
	LAYER_CUTSCENE: 700,
	LAYER_GAME_OVER: 650,
	LAYER_COMBAT: 600,
	LAYER_MOTHER_CARE_CHASE: 500,
	LAYER_ACTIVITY_MINIGAME: 400,
	LAYER_CURFEW: 300,
	LAYER_SCENE_EXPLORATION: 200,
	LAYER_TITLE: 100,
}

const TITLE_SCENE_PATH := "res://scenes/levels/title_screen.tscn"
const INTRO_WALK_SCENE_PATH := "res://scenes/levels/intro_walk_interlude.tscn"
const CUTSCENE_SILENCE_SCENES := [
	"res://scenes/levels/start_game_intro.tscn",
]
const INDOOR_SCENE_PATHS := [
	"res://scenes/testscenes/realhometest.tscn",
	"res://scenes/testscenes/mom_bedroom.tscn",
	"res://scenes/simulated/dad_workplace.tscn",
	"res://scenes/simulated/maid_room.tscn",
]
const OUTDOOR_SCENE_PATHS := [
	"res://scenes/testscenes/realtest1.tscn",
	"res://scenes/testscenes/realtest2.tscn",
	"res://scenes/testscenes/path_to_jungle.tscn",
	"res://scenes/levels/procedural_expedition.tscn",
]
const OUTSKIRTS_SCENE_PATHS := [
	"res://scenes/testscenes/path_to_jungle.tscn",
]
const EXPEDITION_SCENE_PATHS := [
	"res://scenes/levels/procedural_expedition.tscn",
]
## Safe home & village scenes keep their steady exploration soundtrack rather than
## auto-switching to battle music whenever ambient yard pests spawn or skirmish.
const SAFE_EXPLORATION_SCENES := [
	"res://scenes/testscenes/realhometest.tscn",
	"res://scenes/testscenes/mom_bedroom.tscn",
	"res://scenes/testscenes/realtest1.tscn",
	"res://scenes/testscenes/realtest2.tscn",
	"res://scenes/simulated/dad_workplace.tscn",
	"res://scenes/simulated/maid_room.tscn",
]
const COMBAT_SETPIECE_CATEGORIES := [
	&"combat_arena",
	&"rocket_runway",
]
const COMBAT_SETPIECE_TAGS := [
	&"combat_arena",
	&"ambush",
	&"gauntlet",
	&"barrage",
]

const SILENT_DB: float = -80.0
const MUSIC_DUCK_DB: float = -7.0
const MUSIC_MUFFLE_CUTOFF_HZ: float = 1100.0
const FULL_RANGE_CUTOFF_HZ: float = 20500.0
const INDOOR_AMBIENCE_DUCK_DB: float = -4.5
const INDOOR_AMBIENCE_CUTOFF_HZ: float = 3200.0
const DEFAULT_STINGER_DUCK_DB: float = -8.0

const SFX_POOL_SIZE: int = 12
const SFX_2D_POOL_SIZE: int = 8
const UI_POOL_SIZE: int = 6
const DEFAULT_MIN_COOLDOWN_SECONDS: float = 0.03
const COMBAT_MUSIC_HOLD_SECONDS: float = 10.0
const COMBAT_CLEAR_BREATHER_SECONDS: float = 3.5
const COMBAT_MUSIC_RETRIGGER_COOLDOWN_SECONDS: float = 12.0
const COMBAT_ENGAGEMENT_WINDOW_MSEC: int = 6000
const COMBAT_SUSTAINED_HIT_THRESHOLD: int = 3
const COMBAT_NEARBY_PACK_RADIUS: float = 460.0
const COMBAT_ACTIVE_THREAT_RADIUS: float = 360.0
const COMBAT_HEAVY_PLAYER_DAMAGE_THRESHOLD: float = 15.0
const COMBAT_PROXIMITY_POLL_INTERVAL: float = 0.35

@export var catalog: AudioCatalog = preload("res://data/audio/audio_catalog.tres")

var _music_decks: Array[AudioStreamPlayer] = []
var _active_deck_index: int = 0
var _deck_cues: Array[StringName] = [&"", &""]
var _deck_base_gain_db: Array[float] = [0.0, 0.0]
var _deck_fade_linear: Array[float] = [0.0, 0.0]
var _deck_loop: Array[bool] = [false, false]
var _crossfade_tween: Tween

var _stinger_player: AudioStreamPlayer
var _stinger_duck_db: float = 0.0
var _stinger_duck_tween: Tween
var _stinger_stop_tween: Tween
var _stinger_active: bool = false
var _stinger_generation: int = 0

var _weather_ambience_player: AudioStreamPlayer
var _weather_ambience_cue_id: StringName = &""
var _weather_ambience_tween: Tween

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_started_msec: Array[int] = []
var _sfx_2d_pool: Array[AudioStreamPlayer2D] = []
var _sfx_2d_pool_started_msec: Array[int] = []
var _ui_pool: Array[AudioStreamPlayer] = []
var _ui_pool_started_msec: Array[int] = []
var _timed_stops: Array[Dictionary] = []
var _cue_last_played_msec: Dictionary = {}

var _music_layers: Dictionary = {}
var _layer_order_counter: int = 0
var _current_music_layer_id: StringName = &""
var _current_music_cue_id: StringName = &""

var _pause_duck_active: bool = false
var _dialogue_duck_active: bool = false
var _game_over_active: bool = false
var _music_duck_db: float = 0.0
var _music_lpf_cutoff_hz: float = FULL_RANGE_CUTOFF_HZ
var _music_duck_tween: Tween

var _is_indoors: bool = false
var _ambience_duck_db: float = 0.0
var _ambience_lpf_cutoff_hz: float = FULL_RANGE_CUTOFF_HZ
var _ambience_duck_tween: Tween

var _last_scene_path: String = ""
var _expedition_depth: int = 1
var _expedition_profile_id: StringName = &""
var _combat_music_remaining: float = 0.0
var _combat_music_cooldown_remaining: float = 0.0
var _combat_music_auto_triggered: bool = false
var _combat_proximity_poll_elapsed: float = 0.0
var _recent_combat_exchange_msec: Array[int] = []
var _track_resume_positions: Dictionary = {}
var _dialogue_session_first_node: bool = false
var _connected_signals: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	if catalog == null and ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		catalog = load(DEFAULT_CATALOG_PATH) as AudioCatalog
	_build_audio_nodes()
	_connect_system_signals()
	_sync_bus_volumes_from_settings()
	call_deferred("_sync_initial_world_state")


func _process(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	_poll_current_scene()
	_sync_pause_duck_from_tree()
	_process_combat_music_window(dt)
	_process_timed_pool_stops()


func _exit_tree() -> void:
	_disconnect_all_system_signals()
	_kill_all_tweens()
	for deck in _music_decks:
		if is_instance_valid(deck):
			if deck.playing:
				deck.stop()
			deck.stream = null
	if is_instance_valid(_stinger_player):
		if _stinger_player.playing:
			_stinger_player.stop()
		_stinger_player.stream = null
	if is_instance_valid(_weather_ambience_player):
		if _weather_ambience_player.playing:
			_weather_ambience_player.stop()
		_weather_ambience_player.stream = null
	for player in _sfx_pool:
		if is_instance_valid(player):
			if player.playing:
				player.stop()
			player.stream = null
	for player2d in _sfx_2d_pool:
		if is_instance_valid(player2d):
			if player2d.playing:
				player2d.stop()
			player2d.stream = null
	for ui_player in _ui_pool:
		if is_instance_valid(ui_player):
			if ui_player.playing:
				ui_player.stop()
			ui_player.stream = null
	_music_layers.clear()
	_timed_stops.clear()
	_cue_last_played_msec.clear()
	_recent_combat_exchange_msec.clear()
	_track_resume_positions.clear()
	_music_duck_db = 0.0
	_music_lpf_cutoff_hz = FULL_RANGE_CUTOFF_HZ
	_ambience_duck_db = 0.0
	_ambience_lpf_cutoff_hz = FULL_RANGE_CUTOFF_HZ
	_stinger_duck_db = 0.0


# ==============================================================================
# Public API — Priority Music Stack & Stingers
# ==============================================================================

func push_music_layer(
	layer_id: StringName,
	cue_id: StringName,
	priority: int = -1,
	fade_override: float = -1.0
) -> void:
	if layer_id == &"":
		return
	var resolved_priority: int = (
		priority
		if priority >= 0
		else int(DEFAULT_LAYER_PRIORITIES.get(layer_id, 200))
	)
	_layer_order_counter += 1
	_music_layers[layer_id] = {
		"layer_id": layer_id,
		"cue_id": cue_id,
		"priority": resolved_priority,
		"order": _layer_order_counter,
	}
	_reevaluate_music_stack(fade_override)


func pop_music_layer(layer_id: StringName, fade_override: float = -1.0) -> bool:
	if layer_id == &"" or not _music_layers.has(layer_id):
		return false
	_music_layers.erase(layer_id)
	_reevaluate_music_stack(fade_override)
	return true


func clear_music_layers(fade_override: float = 0.0) -> void:
	_music_layers.clear()
	_reevaluate_music_stack(fade_override)


func has_music_layer(layer_id: StringName) -> bool:
	return _music_layers.has(layer_id)


func get_active_music_layer() -> StringName:
	return _current_music_layer_id


func get_active_music_cue() -> StringName:
	return _current_music_cue_id


func get_music_stack_snapshot() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for layer_data in _music_layers.values():
		if layer_data is Dictionary:
			entries.append((layer_data as Dictionary).duplicate(true))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(a.get("priority", 0))
		var pb := int(b.get("priority", 0))
		if pa != pb:
			return pa > pb
		return int(a.get("order", 0)) > int(b.get("order", 0))
	)
	return entries


func get_deck_state() -> Dictionary:
	var deck_a := _music_decks[0] if _music_decks.size() > 0 else null
	var deck_b := _music_decks[1] if _music_decks.size() > 1 else null
	return {
		"active_deck_index": _active_deck_index,
		"active_layer": _current_music_layer_id,
		"active_cue": _current_music_cue_id,
		"deck_a_cue": _deck_cues[0] if _deck_cues.size() > 0 else &"",
		"deck_b_cue": _deck_cues[1] if _deck_cues.size() > 1 else &"",
		"deck_a_playing": deck_a != null and deck_a.playing,
		"deck_b_playing": deck_b != null and deck_b.playing,
		"deck_a_fade": _deck_fade_linear[0] if _deck_fade_linear.size() > 0 else 0.0,
		"deck_b_fade": _deck_fade_linear[1] if _deck_fade_linear.size() > 1 else 0.0,
		"crossfade_active": _crossfade_tween != null and _crossfade_tween.is_valid(),
		"stinger_active": _stinger_active,
		"stinger_duck_db": _stinger_duck_db,
	}


func play_stinger(
	cue_id: StringName,
	duck_db: float = DEFAULT_STINGER_DUCK_DB
) -> bool:
	var cue := get_cue(cue_id)
	if cue == null or not cue.has_playable_stream():
		return false
	if _is_cue_on_cooldown(cue_id, cue.cooldown_seconds):
		return false
	if not is_instance_valid(_stinger_player):
		return false

	_record_cue_played(cue_id)
	_kill_tween(_stinger_stop_tween)
	_stinger_stop_tween = null
	_stinger_generation += 1
	var generation := _stinger_generation

	_configure_stream_loop(cue.stream, false)
	_stinger_player.stop()
	_stinger_player.bus = _resolve_bus(cue.bus if cue.bus != &"" else BUS_MUSIC)
	_stinger_player.stream = cue.stream
	_stinger_player.volume_db = cue.volume_db
	_stinger_player.pitch_scale = clampf(cue.pitch_scale, 0.25, 2.5)
	_stinger_player.play()
	_stinger_active = true
	_set_stinger_duck(clampf(duck_db, -24.0, 0.0), 0.12)

	if cue.max_play_seconds > 0.0 and is_inside_tree():
		var fade_out := clampf(cue.fade_out_seconds, 0.1, cue.max_play_seconds)
		var hold_seconds := maxf(cue.max_play_seconds - fade_out, 0.0)
		_stinger_stop_tween = create_tween()
		_stinger_stop_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		if hold_seconds > 0.0:
			_stinger_stop_tween.tween_interval(hold_seconds)
		_stinger_stop_tween.tween_property(_stinger_player, "volume_db", SILENT_DB, fade_out)
		_stinger_stop_tween.tween_callback(_finish_stinger.bind(generation))
	return true


# ==============================================================================
# Public API — Pooled SFX & UI Playback
# ==============================================================================

func play_sfx(
	cue_id: StringName,
	pitch_jitter: float = 0.06,
	volume_db: float = 0.0
) -> AudioStreamPlayer:
	var cue := get_cue(cue_id)
	if cue == null or not cue.has_playable_stream():
		return null
	if _is_cue_on_cooldown(cue_id, cue.cooldown_seconds):
		return null
	var player := _acquire_pooled_player(_sfx_pool, _sfx_pool_started_msec)
	if player == null:
		return null

	_record_cue_played(cue_id)
	_configure_stream_loop(cue.stream, cue.loop)
	player.stop()
	player.bus = _resolve_bus(cue.bus if cue.bus != &"" else BUS_SFX)
	player.stream = cue.stream
	player.volume_db = clampf(cue.volume_db + volume_db, SILENT_DB, 12.0)
	player.pitch_scale = _compute_pitched_scale(cue.pitch_scale, pitch_jitter)
	player.play()
	_schedule_optional_pool_stop(player, cue.max_play_seconds)
	return player


func play_sfx_2d(
	cue_id: StringName,
	world_pos: Vector2,
	pitch_jitter: float = 0.06,
	volume_db: float = 0.0,
	max_distance: float = 1200.0
) -> AudioStreamPlayer2D:
	var cue := get_cue(cue_id)
	if cue == null or not cue.has_playable_stream():
		return null
	if _is_cue_on_cooldown(cue_id, cue.cooldown_seconds):
		return null
	var player := _acquire_pooled_player_2d(_sfx_2d_pool, _sfx_2d_pool_started_msec)
	if player == null:
		return null

	_record_cue_played(cue_id)
	_configure_stream_loop(cue.stream, cue.loop)
	player.stop()
	player.bus = _resolve_bus(cue.bus if cue.bus != &"" else BUS_SFX)
	player.stream = cue.stream
	player.global_position = world_pos
	player.max_distance = maxf(max_distance, 64.0)
	player.volume_db = clampf(cue.volume_db + volume_db, SILENT_DB, 12.0)
	player.pitch_scale = _compute_pitched_scale(cue.pitch_scale, pitch_jitter)
	player.play()
	_schedule_optional_pool_stop(player, cue.max_play_seconds)
	return player


func play_ui(
	cue_id: StringName,
	pitch_jitter: float = 0.02,
	volume_db: float = 0.0
) -> AudioStreamPlayer:
	var cue := get_cue(cue_id)
	if cue == null or not cue.has_playable_stream():
		return null
	if _is_cue_on_cooldown(cue_id, cue.cooldown_seconds):
		return null
	var player := _acquire_pooled_player(_ui_pool, _ui_pool_started_msec)
	if player == null:
		return null

	_record_cue_played(cue_id)
	_configure_stream_loop(cue.stream, false)
	player.stop()
	player.bus = _resolve_bus(cue.bus if cue.bus != &"" else BUS_UI)
	player.stream = cue.stream
	player.volume_db = clampf(cue.volume_db + volume_db, SILENT_DB, 12.0)
	player.pitch_scale = _compute_pitched_scale(cue.pitch_scale, pitch_jitter)
	player.play()
	_schedule_optional_pool_stop(player, cue.max_play_seconds)
	return player


# ==============================================================================
# Public API — Mixing, Ducking & Query Helpers
# ==============================================================================

func get_cue(cue_id: StringName) -> AudioCueEntry:
	if catalog == null or cue_id == &"":
		return null
	return catalog.get_cue(cue_id)


func set_pause_ducked(active: bool, immediate: bool = false) -> void:
	if _pause_duck_active == active and not immediate:
		return
	_pause_duck_active = active
	_refresh_music_duck_mix(immediate)


func set_dialogue_ducked(active: bool, immediate: bool = false) -> void:
	if _dialogue_duck_active == active and not immediate:
		return
	_dialogue_duck_active = active
	_refresh_music_duck_mix(immediate)


func is_music_ducked() -> bool:
	return (_pause_duck_active or _dialogue_duck_active) and not _game_over_active


func get_music_duck_db() -> float:
	return _music_duck_db


func get_music_low_pass_cutoff_hz() -> float:
	return _music_lpf_cutoff_hz


func is_indoors() -> bool:
	return _is_indoors


func get_ambience_duck_db() -> float:
	return _ambience_duck_db


func get_ambience_low_pass_cutoff_hz() -> float:
	return _ambience_lpf_cutoff_hz


func get_active_weather_ambience_cue() -> StringName:
	return _weather_ambience_cue_id


func get_sfx_pool_stats() -> Dictionary:
	var sfx_busy := 0
	for p in _sfx_pool:
		if is_instance_valid(p) and p.playing:
			sfx_busy += 1
	var sfx_2d_busy := 0
	for p2 in _sfx_2d_pool:
		if is_instance_valid(p2) and p2.playing:
			sfx_2d_busy += 1
	var ui_busy := 0
	for pu in _ui_pool:
		if is_instance_valid(pu) and pu.playing:
			ui_busy += 1
	return {
		"sfx_pool_size": _sfx_pool.size(),
		"sfx_busy": sfx_busy,
		"sfx_2d_pool_size": _sfx_2d_pool.size(),
		"sfx_2d_busy": sfx_2d_busy,
		"ui_pool_size": _ui_pool.size(),
		"ui_busy": ui_busy,
	}


func apply_scene_context(scene_path: String, immediate: bool = false) -> void:
	if scene_path.is_empty():
		return
	var scene_changed := scene_path != _last_scene_path
	var was_in_expedition := is_in_expedition()
	_last_scene_path = scene_path
	var now_in_expedition := is_in_expedition()
	if scene_changed:
		_combat_music_remaining = 0.0
		_combat_music_cooldown_remaining = 0.0
		_combat_music_auto_triggered = false
		_recent_combat_exchange_msec.clear()
		pop_music_layer(LAYER_COMBAT, 0.8)
		pop_music_layer(LAYER_ACTIVITY_MINIGAME, 0.8)
		if not now_in_expedition:
			_expedition_depth = 1
			_expedition_profile_id = &""

	var next_indoors := _classify_scene_is_indoors(scene_path)
	if next_indoors != _is_indoors or immediate or scene_changed:
		_set_indoor_ambience_mix(next_indoors, immediate)

	if now_in_expedition:
		# Social NPCs (including Mom) do not enter procedural expeditions; keep
		# expedition music free of Mom search/chase/curfew interruptions.
		pop_music_layer(LAYER_MOTHER_CARE_CHASE, 0.8)
		pop_music_layer(LAYER_CURFEW, 0.8)

	if scene_path == TITLE_SCENE_PATH:
		pop_music_layer(LAYER_CUTSCENE, 0.6)
		pop_music_layer(LAYER_SCENE_EXPLORATION, 0.6)
		pop_music_layer(LAYER_CURFEW, 0.6)
		pop_music_layer(LAYER_MOTHER_CARE_CHASE, 0.6)
		push_music_layer(LAYER_TITLE, &"music.title", -1, 0.0 if immediate else -1.0)
	elif scene_path == INTRO_WALK_SCENE_PATH:
		pop_music_layer(LAYER_TITLE, 1.0)
		pop_music_layer(LAYER_SCENE_EXPLORATION, 1.0)
		push_music_layer(LAYER_CUTSCENE, &"music.intro_walk", -1, 0.0 if immediate else -1.0)
	elif CUTSCENE_SILENCE_SCENES.has(scene_path):
		pop_music_layer(LAYER_TITLE, 1.0)
		pop_music_layer(LAYER_SCENE_EXPLORATION, 1.0)
		push_music_layer(LAYER_CUTSCENE, &"music.cutscene_silence", -1, 0.0 if immediate else 1.0)
	else:
		pop_music_layer(LAYER_TITLE, 1.2)
		pop_music_layer(LAYER_CUTSCENE, 1.0)
		var exploration_cue := resolve_scene_music_cue(scene_path)
		push_music_layer(
			LAYER_SCENE_EXPLORATION,
			exploration_cue,
			-1,
			0.0 if immediate else -1.0
		)
		if was_in_expedition and not now_in_expedition:
			_resync_mother_care_music_layers()

	_refresh_weather_ambience(immediate)


func set_expedition_context(
	depth: int,
	profile_id: StringName = &"",
	immediate: bool = false
) -> void:
	var clamped_depth := maxi(depth, 1)
	var depth_changed := clamped_depth != _expedition_depth
	_expedition_depth = clamped_depth
	_expedition_profile_id = profile_id
	if depth_changed:
		_combat_music_remaining = 0.0
		_combat_music_cooldown_remaining = 0.0
		_combat_music_auto_triggered = false
		_recent_combat_exchange_msec.clear()
		pop_music_layer(LAYER_COMBAT, 0.6)
	if is_in_expedition():
		pop_music_layer(LAYER_MOTHER_CARE_CHASE, 0.6)
		pop_music_layer(LAYER_CURFEW, 0.6)
		var desired := resolve_scene_music_cue(_last_scene_path)
		push_music_layer(
			LAYER_SCENE_EXPLORATION,
			desired,
			-1,
			0.0 if immediate else -1.0
		)


func clear_expedition_context() -> void:
	_expedition_depth = 1
	_expedition_profile_id = &""


func is_in_expedition() -> bool:
	return EXPEDITION_SCENE_PATHS.has(_last_scene_path)


func get_expedition_depth() -> int:
	return _expedition_depth


func resolve_scene_music_cue(
	scene_path: String,
	period_override: StringName = &"",
	weather_override: StringName = &"__from_system__",
	expedition_depth_override: int = -1
) -> StringName:
	if scene_path == TITLE_SCENE_PATH:
		return &"music.title"
	if scene_path == INTRO_WALK_SCENE_PATH:
		return &"music.intro_walk"
	if CUTSCENE_SILENCE_SCENES.has(scene_path):
		return &"music.cutscene_silence"

	var period := period_override if period_override != &"" else _get_world_time_period()
	var weather_id := (
		weather_override
		if weather_override != &"__from_system__"
		else _get_active_weather_id()
	)
	var is_night := period == &"night"

	# Procedural expeditions (beyond path_to_jungle): deliberate per-depth themes
	# that stay steady throughout each floor unless a real combat encounter erupts.
	if EXPEDITION_SCENE_PATHS.has(scene_path):
		var resolved_depth := expedition_depth_override if expedition_depth_override > 0 else _expedition_depth
		if resolved_depth >= 3:
			return &"music.expedition_deep"
		if is_night:
			return &"music.expedition_night"
		if resolved_depth == 2:
			return &"music.expedition_mid_day"
		return &"music.expedition_day"

	# Keep each scene musically consistent (1 steady daytime loop, 1 steady nighttime loop)
	# rather than constantly switching songs across dawn/day/dusk transitions.
	if _classify_scene_is_indoors(scene_path):
		return &"music.home_night" if is_night else &"music.home_day"

	if OUTSKIRTS_SCENE_PATHS.has(scene_path):
		return &"music.outskirts_night" if is_night else &"music.outskirts_day"

	# Outdoor village / yard scenes (realtest1, realtest2).
	if is_night:
		if _is_rain_or_storm_weather(weather_id):
			return &"music.outskirts_night"
		return &"music.village_night"
	return &"music.village_day"


func reset_cooldowns() -> void:
	_cue_last_played_msec.clear()
	_recent_combat_exchange_msec.clear()
	_combat_music_cooldown_remaining = 0.0


func trigger_combat_music(
	cue_id: StringName = &"music.combat",
	hold_seconds: float = COMBAT_MUSIC_HOLD_SECONDS,
	auto_triggered: bool = false
) -> void:
	_combat_music_remaining = maxf(_combat_music_remaining, maxf(hold_seconds, 0.5))
	if not auto_triggered:
		_combat_music_auto_triggered = false
	elif not has_music_layer(LAYER_COMBAT):
		_combat_music_auto_triggered = true
	if not has_music_layer(LAYER_COMBAT) or _get_layer_cue(LAYER_COMBAT) != cue_id:
		push_music_layer(LAYER_COMBAT, cue_id)


func clear_combat_music(fade_override: float = -1.0) -> void:
	_combat_music_remaining = 0.0
	_combat_music_auto_triggered = false
	_recent_combat_exchange_msec.clear()
	pop_music_layer(LAYER_COMBAT, fade_override)


# ==============================================================================
# Internal — Node Construction & Signal Wiring
# ==============================================================================

func _build_audio_nodes() -> void:
	var music_bus := _resolve_bus(BUS_MUSIC)
	var ambience_bus := _resolve_bus(BUS_AMBIENCE)
	var sfx_bus := _resolve_bus(BUS_SFX)
	var ui_bus := _resolve_bus(BUS_UI)

	_music_decks.clear()
	for i in range(2):
		var deck := AudioStreamPlayer.new()
		deck.name = "DeckA" if i == 0 else "DeckB"
		deck.bus = music_bus
		deck.volume_db = SILENT_DB
		deck.process_mode = Node.PROCESS_MODE_ALWAYS
		deck.finished.connect(_on_music_deck_finished.bind(i))
		add_child(deck)
		_music_decks.append(deck)

	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "StingerPlayer"
	_stinger_player.bus = music_bus
	_stinger_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_stinger_player.finished.connect(_on_stinger_finished)
	add_child(_stinger_player)

	_weather_ambience_player = AudioStreamPlayer.new()
	_weather_ambience_player.name = "WeatherAmbiencePlayer"
	_weather_ambience_player.bus = ambience_bus
	_weather_ambience_player.volume_db = SILENT_DB
	_weather_ambience_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_weather_ambience_player.finished.connect(_on_weather_ambience_finished)
	add_child(_weather_ambience_player)

	var sfx_container := Node.new()
	sfx_container.name = "SfxPool"
	add_child(sfx_container)
	_sfx_pool.clear()
	_sfx_pool_started_msec.clear()
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.bus = sfx_bus
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		sfx_container.add_child(player)
		_sfx_pool.append(player)
		_sfx_pool_started_msec.append(0)

	var sfx_2d_container := Node.new()
	sfx_2d_container.name = "Sfx2DPool"
	add_child(sfx_2d_container)
	_sfx_2d_pool.clear()
	_sfx_2d_pool_started_msec.clear()
	for i in range(SFX_2D_POOL_SIZE):
		var player2d := AudioStreamPlayer2D.new()
		player2d.name = "Sfx2DPlayer_%d" % i
		player2d.bus = sfx_bus
		player2d.process_mode = Node.PROCESS_MODE_ALWAYS
		sfx_2d_container.add_child(player2d)
		_sfx_2d_pool.append(player2d)
		_sfx_2d_pool_started_msec.append(0)

	var ui_container := Node.new()
	ui_container.name = "UiPool"
	add_child(ui_container)
	_ui_pool.clear()
	_ui_pool_started_msec.clear()
	for i in range(UI_POOL_SIZE):
		var ui_player := AudioStreamPlayer.new()
		ui_player.name = "UiPlayer_%d" % i
		ui_player.bus = ui_bus
		ui_player.process_mode = Node.PROCESS_MODE_ALWAYS
		ui_container.add_child(ui_player)
		_ui_pool.append(ui_player)
		_ui_pool_started_msec.append(0)


func _connect_system_signals() -> void:
	_connect_safe("/root/GameSettings", &"music_volume_changed", _on_settings_music_volume_changed)
	_connect_safe("/root/GameSettings", &"ambience_volume_changed", _on_settings_ambience_volume_changed)

	_connect_safe("/root/SceneLoader", &"scene_load_finished", _on_scene_load_finished)

	_connect_safe("/root/WorldTime", &"period_changed", _on_world_time_period_changed)
	_connect_safe("/root/WorldTime", &"hour_changed", _on_world_time_hour_changed)

	_connect_safe("/root/WeatherSystem", &"weather_changed", _on_weather_changed)

	_connect_safe("/root/DialogueController", &"dialogue_session_started", _on_dialogue_session_started)
	_connect_safe("/root/DialogueController", &"dialogue_node_started", _on_dialogue_node_started)
	_connect_safe("/root/DialogueController", &"dialogue_choice_committed", _on_dialogue_choice_committed)
	_connect_safe("/root/DialogueController", &"dialogue_session_finished", _on_dialogue_session_finished)

	_connect_safe("/root/PauseSystem", &"pause_state_changed", _on_pause_state_changed)

	_connect_safe("/root/DamageEvents", &"damage_dealt", _on_damage_dealt)

	_connect_safe("/root/ProgressionSystem", &"mana_awakened", _on_mana_awakened)
	_connect_safe("/root/ProgressionSystem", &"global_level_changed", _on_global_level_changed)
	_connect_safe("/root/ProgressionSystem", &"book_discovered", _on_book_discovered)
	_connect_safe("/root/ProgressionSystem", &"ability_unlocked", _on_ability_unlocked)

	_connect_safe("/root/MotherCareSystem", &"curfew_state_changed", _on_curfew_state_changed)
	_connect_safe("/root/MotherCareSystem", &"curfew_warning_triggered", _on_curfew_warning_triggered)
	_connect_safe("/root/MotherCareSystem", &"anxiety_tier_changed", _on_mother_care_tier_changed)
	_connect_safe("/root/MotherCareSystem", &"mom_search_requested", _on_mom_search_requested)
	_connect_safe("/root/MotherCareSystem", &"mom_search_resolved", _on_mom_search_resolved)
	_connect_safe("/root/MotherCareSystem", &"player_hide_state_changed", _on_player_hide_state_changed)

	_connect_safe("/root/GameOverScreen", &"game_over_shown", _on_game_over_shown)
	_connect_safe("/root/GameOverScreen", &"game_over_hidden", _on_game_over_hidden)


func _connect_safe(node_path: String, signal_name: StringName, callback: Callable) -> void:
	var target := get_node_or_null(node_path)
	if target == null or not is_instance_valid(target) or not target.has_signal(signal_name):
		return
	if not target.is_connected(signal_name, callback):
		target.connect(signal_name, callback)
		_connected_signals.append({
			"node": weakref(target),
			"signal": signal_name,
			"callback": callback,
		})


func _disconnect_all_system_signals() -> void:
	for entry in _connected_signals:
		var node_ref := entry.get("node", null) as WeakRef
		var target := node_ref.get_ref() as Node if node_ref != null else null
		if target == null or not is_instance_valid(target):
			continue
		var signal_name := StringName(entry.get("signal", &""))
		var callback: Callable = entry.get("callback", Callable())
		if callback.is_valid() and target.has_signal(signal_name) and target.is_connected(signal_name, callback):
			target.disconnect(signal_name, callback)
	_connected_signals.clear()


func _sync_initial_world_state() -> void:
	if not is_inside_tree():
		return
	var current_scene := get_tree().current_scene
	if current_scene != null and not current_scene.scene_file_path.is_empty():
		apply_scene_context(current_scene.scene_file_path, false)
	var mother_care := get_node_or_null("/root/MotherCareSystem")
	if mother_care != null and bool(mother_care.get("curfew_active")):
		push_music_layer(LAYER_CURFEW, &"music.curfew")


# ==============================================================================
# Internal — Dual-Deck Music Crossfade Engine
# ==============================================================================

func _reevaluate_music_stack(fade_override: float = -1.0) -> void:
	var top_layer_id: StringName = &""
	var top_cue_id: StringName = &""
	var best_priority := -2147483648
	var best_order := -1

	for key in _music_layers.keys():
		var data: Dictionary = _music_layers[key]
		var prio := int(data.get("priority", 0))
		var order := int(data.get("order", 0))
		if prio > best_priority or (prio == best_priority and order > best_order):
			best_priority = prio
			best_order = order
			top_layer_id = StringName(data.get("layer_id", key))
			top_cue_id = StringName(data.get("cue_id", &""))

	var previous_cue := _current_music_cue_id
	var previous_layer := _current_music_layer_id
	_current_music_layer_id = top_layer_id
	_current_music_cue_id = top_cue_id

	if top_cue_id != previous_cue:
		_crossfade_to_cue(top_cue_id, fade_override)
		music_track_changed.emit(top_cue_id, top_layer_id)
	elif top_layer_id != previous_layer:
		music_track_changed.emit(top_cue_id, top_layer_id)


func _crossfade_to_cue(cue_id: StringName, fade_override: float = -1.0) -> void:
	if _music_decks.size() < 2:
		return

	var next_cue := get_cue(cue_id)
	var active_idx := _active_deck_index
	var active_player := _music_decks[active_idx]

	# Silence target (empty cue or null stream, e.g. music.cutscene_silence).
	if next_cue == null or not next_cue.has_playable_stream():
		_fade_out_all_decks(fade_override if fade_override >= 0.0 else (next_cue.fade_out_seconds if next_cue != null else 1.2))
		return

	# If the active deck is already playing this exact stream, smoothly update trim without restarting.
	if active_player.playing and active_player.stream == next_cue.stream:
		_deck_cues[active_idx] = cue_id
		_deck_base_gain_db[active_idx] = next_cue.volume_db
		_deck_loop[active_idx] = next_cue.loop
		_configure_stream_loop(next_cue.stream, next_cue.loop)
		_apply_deck_volume(active_idx)
		return

	var next_idx := 1 - active_idx
	var next_player := _music_decks[next_idx]
	var fade_seconds := fade_override if fade_override >= 0.0 else maxf(next_cue.fade_in_seconds, 0.0)

	_kill_tween(_crossfade_tween)
	_crossfade_tween = null

	# Save playback position of the outgoing looping track so brief interruptions
	# resume naturally instead of restarting from 0:00 every time.
	var outgoing_cue := _deck_cues[active_idx]
	if outgoing_cue != &"" and active_player.playing and _deck_loop[active_idx]:
		_track_resume_positions[outgoing_cue] = maxf(active_player.get_playback_position(), 0.0)

	_configure_stream_loop(next_cue.stream, next_cue.loop)
	next_player.stop()
	next_player.bus = _resolve_bus(next_cue.bus if next_cue.bus != &"" else BUS_MUSIC)
	next_player.stream = next_cue.stream
	next_player.pitch_scale = clampf(next_cue.pitch_scale, 0.25, 2.5)
	_deck_cues[next_idx] = cue_id
	_deck_base_gain_db[next_idx] = next_cue.volume_db
	_deck_loop[next_idx] = next_cue.loop
	_active_deck_index = next_idx

	var resume_pos := 0.0
	if next_cue.loop and _track_resume_positions.has(cue_id):
		var saved_pos := float(_track_resume_positions[cue_id])
		var track_len := next_cue.stream.get_length()
		if track_len > 2.0 and saved_pos > 0.25 and saved_pos < (track_len - 1.5):
			resume_pos = saved_pos

	var old_start_fade := _deck_fade_linear[active_idx] if active_player.playing else 0.0

	if fade_seconds <= 0.001 or not is_inside_tree():
		active_player.stop()
		_deck_fade_linear[active_idx] = 0.0
		_deck_cues[active_idx] = &""
		_apply_deck_volume(active_idx)
		_deck_fade_linear[next_idx] = 1.0
		_apply_deck_volume(next_idx)
		next_player.play(resume_pos)
		return

	_deck_fade_linear[next_idx] = 0.0
	_apply_deck_volume(next_idx)
	next_player.play(resume_pos)

	_crossfade_tween = create_tween()
	_crossfade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_crossfade_tween.tween_method(
		_step_equal_power_crossfade.bind(next_idx, active_idx, old_start_fade),
		0.0,
		1.0,
		fade_seconds
	)
	_crossfade_tween.tween_callback(_finish_crossfade.bind(active_idx))


func _step_equal_power_crossfade(
	t: float,
	in_idx: int,
	out_idx: int,
	out_start_fade: float
) -> void:
	var clamped_t := clampf(t, 0.0, 1.0)
	_deck_fade_linear[in_idx] = sin(clamped_t * PI * 0.5)
	_deck_fade_linear[out_idx] = out_start_fade * cos(clamped_t * PI * 0.5)
	_apply_deck_volume(in_idx)
	_apply_deck_volume(out_idx)


func _finish_crossfade(out_idx: int) -> void:
	if out_idx < 0 or out_idx >= _music_decks.size():
		return
	var out_player := _music_decks[out_idx]
	if is_instance_valid(out_player):
		out_player.stop()
	_deck_fade_linear[out_idx] = 0.0
	_deck_cues[out_idx] = &""
	_apply_deck_volume(out_idx)
	_crossfade_tween = null


func _fade_out_all_decks(fade_seconds: float) -> void:
	_kill_tween(_crossfade_tween)
	_crossfade_tween = null
	var duration := maxf(fade_seconds, 0.0)
	if duration <= 0.001 or not is_inside_tree():
		for i in range(_music_decks.size()):
			_music_decks[i].stop()
			_deck_fade_linear[i] = 0.0
			_deck_cues[i] = &""
			_apply_deck_volume(i)
		return

	var start_a := _deck_fade_linear[0] if _music_decks[0].playing else 0.0
	var start_b := _deck_fade_linear[1] if _music_decks[1].playing else 0.0
	if start_a <= 0.0001 and start_b <= 0.0001:
		for i in range(_music_decks.size()):
			_music_decks[i].stop()
			_deck_fade_linear[i] = 0.0
			_deck_cues[i] = &""
			_apply_deck_volume(i)
		return

	_crossfade_tween = create_tween()
	_crossfade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_crossfade_tween.tween_method(
		func(t: float) -> void:
			var falloff := cos(clampf(t, 0.0, 1.0) * PI * 0.5)
			_deck_fade_linear[0] = start_a * falloff
			_deck_fade_linear[1] = start_b * falloff
			_apply_deck_volume(0)
			_apply_deck_volume(1),
		0.0,
		1.0,
		duration
	)
	_crossfade_tween.tween_callback(func() -> void:
		for i in range(_music_decks.size()):
			if is_instance_valid(_music_decks[i]):
				_music_decks[i].stop()
			_deck_fade_linear[i] = 0.0
			_deck_cues[i] = &""
			_apply_deck_volume(i)
		_crossfade_tween = null
	)


func _apply_deck_volume(deck_idx: int) -> void:
	if deck_idx < 0 or deck_idx >= _music_decks.size():
		return
	var player := _music_decks[deck_idx]
	if not is_instance_valid(player):
		return
	var fade_lin := clampf(_deck_fade_linear[deck_idx], 0.0, 1.0)
	if fade_lin <= 0.0001:
		player.volume_db = SILENT_DB
		return
	var target_db := _deck_base_gain_db[deck_idx] + linear_to_db(fade_lin) + _stinger_duck_db
	player.volume_db = clampf(target_db, SILENT_DB, 6.0)


func _on_music_deck_finished(deck_idx: int) -> void:
	if deck_idx != _active_deck_index:
		return
	if deck_idx < 0 or deck_idx >= _music_decks.size():
		return
	if not _deck_loop[deck_idx]:
		return
	var player := _music_decks[deck_idx]
	if is_instance_valid(player) and player.stream != null and _deck_fade_linear[deck_idx] > 0.001:
		player.play()


# ==============================================================================
# Internal — Stinger Ducking
# ==============================================================================

func _set_stinger_duck(target_db: float, duration: float) -> void:
	_kill_tween(_stinger_duck_tween)
	_stinger_duck_tween = null
	if duration <= 0.001 or not is_inside_tree():
		_stinger_duck_db = target_db
		_apply_deck_volume(0)
		_apply_deck_volume(1)
		return
	_stinger_duck_tween = create_tween()
	_stinger_duck_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_stinger_duck_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_stinger_duck_tween.tween_method(
		func(value: float) -> void:
			_stinger_duck_db = value
			_apply_deck_volume(0)
			_apply_deck_volume(1),
		_stinger_duck_db,
		target_db,
		duration
	)


func _on_stinger_finished() -> void:
	_finish_stinger(_stinger_generation)


func _finish_stinger(generation: int) -> void:
	if generation != _stinger_generation:
		return
	if is_instance_valid(_stinger_player) and _stinger_player.playing:
		_stinger_player.stop()
	_stinger_active = false
	_stinger_stop_tween = null
	_set_stinger_duck(0.0, 0.65)


# ==============================================================================
# Internal — Smart Mixing (Pause/Dialogue Ducking & Indoor/Weather Ambience)
# ==============================================================================

func _refresh_music_duck_mix(immediate: bool = false) -> void:
	var should_duck := is_music_ducked()
	var target_db := MUSIC_DUCK_DB if should_duck else 0.0
	var target_cutoff := MUSIC_MUFFLE_CUTOFF_HZ if should_duck else FULL_RANGE_CUTOFF_HZ

	_kill_tween(_music_duck_tween)
	_music_duck_tween = null

	if immediate or not is_inside_tree():
		_music_duck_db = target_db
		_music_lpf_cutoff_hz = target_cutoff
		_apply_music_bus_volume()
		_apply_music_low_pass(target_cutoff)
		music_duck_state_changed.emit(_music_duck_db, should_duck)
		return

	var duration := 0.22 if should_duck else 0.32
	var start_db := _music_duck_db
	var start_cutoff := _music_lpf_cutoff_hz
	_music_duck_tween = create_tween()
	_music_duck_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_duck_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_music_duck_tween.tween_method(
		func(t: float) -> void:
			_music_duck_db = lerpf(start_db, target_db, t)
			_music_lpf_cutoff_hz = lerpf(start_cutoff, target_cutoff, t)
			_apply_music_bus_volume()
			_apply_music_low_pass(_music_lpf_cutoff_hz),
		0.0,
		1.0,
		duration
	)
	_music_duck_tween.tween_callback(func() -> void:
		_music_duck_db = target_db
		_music_lpf_cutoff_hz = target_cutoff
		_apply_music_bus_volume()
		_apply_music_low_pass(target_cutoff)
		_music_duck_tween = null
		music_duck_state_changed.emit(_music_duck_db, should_duck)
	)


func _set_indoor_ambience_mix(indoors: bool, immediate: bool = false) -> void:
	_is_indoors = indoors
	var target_db := INDOOR_AMBIENCE_DUCK_DB if indoors else 0.0
	var target_cutoff := INDOOR_AMBIENCE_CUTOFF_HZ if indoors else FULL_RANGE_CUTOFF_HZ

	_kill_tween(_ambience_duck_tween)
	_ambience_duck_tween = null

	if immediate or not is_inside_tree():
		_ambience_duck_db = target_db
		_ambience_lpf_cutoff_hz = target_cutoff
		_apply_ambience_bus_volume()
		_apply_ambience_low_pass(target_cutoff)
		ambience_environment_changed.emit(_is_indoors, _weather_ambience_cue_id)
		return

	var start_db := _ambience_duck_db
	var start_cutoff := _ambience_lpf_cutoff_hz
	_ambience_duck_tween = create_tween()
	_ambience_duck_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_ambience_duck_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ambience_duck_tween.tween_method(
		func(t: float) -> void:
			_ambience_duck_db = lerpf(start_db, target_db, t)
			_ambience_lpf_cutoff_hz = lerpf(start_cutoff, target_cutoff, t)
			_apply_ambience_bus_volume()
			_apply_ambience_low_pass(_ambience_lpf_cutoff_hz),
		0.0,
		1.0,
		0.65
	)
	_ambience_duck_tween.tween_callback(func() -> void:
		_ambience_duck_db = target_db
		_ambience_lpf_cutoff_hz = target_cutoff
		_apply_ambience_bus_volume()
		_apply_ambience_low_pass(target_cutoff)
		_ambience_duck_tween = null
		ambience_environment_changed.emit(_is_indoors, _weather_ambience_cue_id)
	)


func _refresh_weather_ambience(immediate: bool = false) -> void:
	var target_cue_id: StringName = &""
	if not _is_indoors and _is_outdoor_scene_path(_last_scene_path):
		target_cue_id = _map_weather_to_ambience_cue(_get_active_weather_id())

	if target_cue_id == _weather_ambience_cue_id and not immediate:
		return
	_weather_ambience_cue_id = target_cue_id

	if not is_instance_valid(_weather_ambience_player):
		return

	var cue := get_cue(target_cue_id)
	_kill_tween(_weather_ambience_tween)
	_weather_ambience_tween = null

	if cue == null or not cue.has_playable_stream():
		if _weather_ambience_player.playing:
			if immediate or not is_inside_tree():
				_weather_ambience_player.stop()
				_weather_ambience_player.volume_db = SILENT_DB
			else:
				_weather_ambience_tween = create_tween()
				_weather_ambience_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
				_weather_ambience_tween.tween_property(_weather_ambience_player, "volume_db", SILENT_DB, 1.5)
				_weather_ambience_tween.tween_callback(_weather_ambience_player.stop)
		ambience_environment_changed.emit(_is_indoors, _weather_ambience_cue_id)
		return

	_configure_stream_loop(cue.stream, cue.loop)
	_weather_ambience_player.bus = _resolve_bus(cue.bus if cue.bus != &"" else BUS_AMBIENCE)
	if _weather_ambience_player.stream != cue.stream or not _weather_ambience_player.playing:
		_weather_ambience_player.stream = cue.stream
		_weather_ambience_player.volume_db = cue.volume_db if immediate else SILENT_DB
		_weather_ambience_player.play()
	if immediate or not is_inside_tree() or cue.fade_in_seconds <= 0.001:
		_weather_ambience_player.volume_db = cue.volume_db
	else:
		_weather_ambience_tween = create_tween()
		_weather_ambience_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_weather_ambience_tween.tween_property(_weather_ambience_player, "volume_db", cue.volume_db, cue.fade_in_seconds)
	ambience_environment_changed.emit(_is_indoors, _weather_ambience_cue_id)


func _on_weather_ambience_finished() -> void:
	if _weather_ambience_cue_id == &"" or not is_instance_valid(_weather_ambience_player):
		return
	var cue := get_cue(_weather_ambience_cue_id)
	if cue != null and cue.loop and _weather_ambience_player.stream != null:
		_weather_ambience_player.play()


func _sync_bus_volumes_from_settings() -> void:
	_apply_music_bus_volume()
	_apply_ambience_bus_volume()


func _apply_music_bus_volume() -> void:
	var bus_idx := AudioServer.get_bus_index(BUS_MUSIC)
	if bus_idx < 0:
		return
	var user_vol := _get_settings_bus_volume(BUS_MUSIC)
	if user_vol <= 0.0:
		AudioServer.set_bus_volume_db(bus_idx, SILENT_DB)
		return
	var target_db := clampf(linear_to_db(user_vol) + _music_duck_db, SILENT_DB, 6.0)
	AudioServer.set_bus_volume_db(bus_idx, target_db)


func _apply_ambience_bus_volume() -> void:
	var bus_idx := AudioServer.get_bus_index(BUS_AMBIENCE)
	if bus_idx < 0:
		return
	var user_vol := _get_settings_bus_volume(BUS_AMBIENCE)
	if user_vol <= 0.0:
		AudioServer.set_bus_volume_db(bus_idx, SILENT_DB)
		return
	var target_db := clampf(linear_to_db(user_vol) + _ambience_duck_db, SILENT_DB, 6.0)
	AudioServer.set_bus_volume_db(bus_idx, target_db)


func _apply_music_low_pass(cutoff_hz: float) -> void:
	_apply_bus_low_pass(BUS_MUSIC, cutoff_hz)


func _apply_ambience_low_pass(cutoff_hz: float) -> void:
	_apply_bus_low_pass(BUS_AMBIENCE, cutoff_hz)


func _apply_bus_low_pass(bus_name: StringName, cutoff_hz: float) -> void:
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var effect_count := AudioServer.get_bus_effect_count(bus_idx)
	for effect_idx in range(effect_count):
		var effect := AudioServer.get_bus_effect(bus_idx, effect_idx) as AudioEffectLowPassFilter
		if effect == null:
			continue
		var clamped := clampf(cutoff_hz, 200.0, FULL_RANGE_CUTOFF_HZ)
		var should_enable := clamped < (FULL_RANGE_CUTOFF_HZ - 500.0)
		if not is_equal_approx(effect.cutoff_hz, clamped):
			effect.cutoff_hz = clamped
		if AudioServer.is_bus_effect_enabled(bus_idx, effect_idx) != should_enable:
			AudioServer.set_bus_effect_enabled(bus_idx, effect_idx, should_enable)
		return


# ==============================================================================
# Internal — System Signal Handlers
# ==============================================================================

func _on_settings_music_volume_changed(_linear_value: float) -> void:
	_apply_music_bus_volume()


func _on_settings_ambience_volume_changed(_linear_value: float) -> void:
	_apply_ambience_bus_volume()


func _on_scene_load_finished(success: bool, scene_path: String) -> void:
	if not success or scene_path.is_empty():
		return
	apply_scene_context(scene_path, false)


func _on_world_time_period_changed(_period: StringName, _snapshot: Dictionary) -> void:
	_refresh_exploration_music_if_active()


func _on_world_time_hour_changed(_hour: int, _snapshot: Dictionary) -> void:
	_refresh_exploration_music_if_active()


func _on_weather_changed(_snapshot: Dictionary) -> void:
	_refresh_weather_ambience(false)
	_refresh_exploration_music_if_active()


func _on_dialogue_session_started(_session_id: StringName, _dialogue_id: StringName) -> void:
	_dialogue_session_first_node = true
	set_dialogue_ducked(true)
	play_ui(&"ui.dialogue_open")


func _on_dialogue_node_started(
	_session_id: StringName,
	_dialogue_id: StringName,
	_node_id: StringName,
	_speaker_id: StringName
) -> void:
	if _dialogue_session_first_node:
		_dialogue_session_first_node = false
		return
	play_ui(&"ui.dialogue_advance")


func _on_dialogue_choice_committed(
	_session_id: StringName,
	_dialogue_id: StringName,
	_choice_id: StringName,
	_choice_data: Variant
) -> void:
	play_ui(&"ui.dialogue_choice")


func _on_dialogue_session_finished(_result: Dictionary) -> void:
	_dialogue_session_first_node = false
	set_dialogue_ducked(false)
	play_ui(&"ui.dialogue_close")


func _on_pause_state_changed(is_paused: bool, is_manual: bool) -> void:
	set_pause_ducked(is_paused and is_manual)


func _on_damage_dealt(amount: float, attacker: Node, target: Node) -> void:
	if amount <= 0.0:
		return
	var target_pos := Vector2.ZERO
	var has_pos := false
	if target != null and is_instance_valid(target) and target is Node2D:
		target_pos = (target as Node2D).global_position
		has_pos = true

	var target_is_player := target != null and is_instance_valid(target) and target.is_in_group(&"player")
	var cue_id: StringName
	if target_is_player:
		cue_id = &"sfx.player_hurt"
	elif amount >= 25.0:
		cue_id = &"sfx.combat_heavy_hit"
	else:
		cue_id = &"sfx.combat_hit"

	if has_pos:
		play_sfx_2d(cue_id, target_pos)
	else:
		play_sfx(cue_id)

	var combat_cue := _resolve_auto_combat_music_cue(amount, attacker, target)
	if combat_cue != &"":
		trigger_combat_music(combat_cue, COMBAT_MUSIC_HOLD_SECONDS, true)


func _on_mana_awakened() -> void:
	play_stinger(&"stinger.mana_awakening", -9.0)


func _on_global_level_changed(current_level: int, previous_level: int) -> void:
	if current_level > previous_level:
		play_stinger(&"stinger.level_up", -8.0)


func _on_book_discovered(_book_id: StringName) -> void:
	play_stinger(&"stinger.spell_book_discovered", -7.5)


func _on_ability_unlocked(_ability_id: StringName, _definition: Variant) -> void:
	play_ui(&"sfx.ability_unlock")


func _on_curfew_state_changed(active: bool, _snapshot: Dictionary) -> void:
	if is_in_expedition():
		pop_music_layer(LAYER_CURFEW)
		return
	if active:
		push_music_layer(LAYER_CURFEW, &"music.curfew")
		play_sfx(&"sfx.curfew_chime", 0.0)
	else:
		pop_music_layer(LAYER_CURFEW)


func _on_curfew_warning_triggered(_strike_count: int, _snapshot: Dictionary) -> void:
	if is_in_expedition():
		return
	play_sfx(&"sfx.curfew_chime", 0.02)


func _on_mother_care_tier_changed(
	tier: StringName,
	previous_tier: StringName,
	_anxiety: float
) -> void:
	if tier == previous_tier:
		return
	if is_in_expedition():
		pop_music_layer(LAYER_MOTHER_CARE_CHASE)
		return
	if tier == &"panic":
		play_sfx(&"sfx.mom_worry_alert", 0.03)
		push_music_layer(LAYER_MOTHER_CARE_CHASE, &"music.mother_care_chase")
	elif tier == &"searching":
		play_sfx(&"sfx.mom_worry_alert", 0.02)
		push_music_layer(LAYER_MOTHER_CARE_CHASE, &"music.mother_care_search")
	elif tier == &"worried" and previous_tier == &"calm":
		play_sfx(&"sfx.mom_worry_alert", 0.02)
	elif tier == &"calm":
		pop_music_layer(LAYER_MOTHER_CARE_CHASE)


func _on_mom_search_requested(_target_scene_path: String, _anxiety: float) -> void:
	if is_in_expedition():
		pop_music_layer(LAYER_MOTHER_CARE_CHASE)
		return
	play_sfx(&"sfx.mom_worry_alert", 0.02)
	if _get_layer_cue(LAYER_MOTHER_CARE_CHASE) != &"music.mother_care_chase":
		push_music_layer(LAYER_MOTHER_CARE_CHASE, &"music.mother_care_search")


func _on_mom_search_resolved(_reason: StringName, _anxiety: float) -> void:
	pop_music_layer(LAYER_MOTHER_CARE_CHASE)


func _on_player_hide_state_changed(
	_hidden_from_mom: bool,
	spotted: bool,
	_last_seen_position: Vector2
) -> void:
	if not spotted or is_in_expedition():
		return
	var mother_care := get_node_or_null("/root/MotherCareSystem")
	var chase_context := (
		has_music_layer(LAYER_MOTHER_CARE_CHASE)
		or (mother_care != null and (bool(mother_care.get("is_searching")) or bool(mother_care.get("curfew_active"))))
	)
	if chase_context:
		push_music_layer(LAYER_MOTHER_CARE_CHASE, &"music.mother_care_chase")


func _resync_mother_care_music_layers() -> void:
	if is_in_expedition():
		return
	var mother_care := get_node_or_null("/root/MotherCareSystem")
	if mother_care == null:
		return
	if bool(mother_care.get("curfew_active")):
		push_music_layer(LAYER_CURFEW, &"music.curfew")
	if bool(mother_care.get("is_searching")):
		var tier := StringName(String(mother_care.get("current_tier")))
		var cue := &"music.mother_care_chase" if tier == &"panic" else &"music.mother_care_search"
		push_music_layer(LAYER_MOTHER_CARE_CHASE, cue)


func _on_game_over_shown() -> void:
	_game_over_active = true
	_refresh_music_duck_mix(false)
	push_music_layer(LAYER_GAME_OVER, &"music.game_over")


func _on_game_over_hidden() -> void:
	_game_over_active = false
	pop_music_layer(LAYER_GAME_OVER)
	_refresh_music_duck_mix(false)


# ==============================================================================
# Internal — Polling, Pooling & Helpers
# ==============================================================================

func _poll_current_scene() -> void:
	if not is_inside_tree():
		return
	var current_scene := get_tree().current_scene
	if current_scene == null or current_scene.scene_file_path.is_empty():
		return
	if current_scene.scene_file_path != _last_scene_path:
		apply_scene_context(current_scene.scene_file_path, false)


func _sync_pause_duck_from_tree() -> void:
	if not is_inside_tree():
		return
	var pause_system := get_node_or_null("/root/PauseSystem")
	var is_hit_stop := (
		pause_system != null
		and pause_system.has_method("is_hit_stop_only")
		and bool(pause_system.call("is_hit_stop_only"))
	)
	var should_pause_duck := get_tree().paused and not is_hit_stop
	if should_pause_duck != _pause_duck_active:
		set_pause_ducked(should_pause_duck)


func _process_combat_music_window(delta: float) -> void:
	if is_inside_tree() and get_tree().paused:
		return
	if _combat_music_cooldown_remaining > 0.0:
		_combat_music_cooldown_remaining = maxf(_combat_music_cooldown_remaining - delta, 0.0)
	if _combat_music_remaining <= 0.0:
		return
	_combat_music_remaining = maxf(_combat_music_remaining - delta, 0.0)
	if _combat_music_auto_triggered and has_music_layer(LAYER_COMBAT):
		_combat_proximity_poll_elapsed += delta
		if _combat_proximity_poll_elapsed >= COMBAT_PROXIMITY_POLL_INTERVAL:
			_combat_proximity_poll_elapsed = 0.0
			var player := _find_live_player()
			if player != null:
				var nearby_any := _count_nearby_live_monsters(player, COMBAT_NEARBY_PACK_RADIUS)
				if nearby_any == 0:
					# Area cleared: resolve smoothly after a crisp victory breather.
					_combat_music_remaining = minf(_combat_music_remaining, COMBAT_CLEAR_BREATHER_SECONDS)
				elif _count_nearby_live_monsters(player, COMBAT_ACTIVE_THREAT_RADIUS) > 0:
					# Active enemy still right next to the player: don't cut out mid-dodge.
					_combat_music_remaining = maxf(_combat_music_remaining, 2.5)
	if _combat_music_remaining <= 0.0:
		_combat_music_auto_triggered = false
		_combat_music_cooldown_remaining = COMBAT_MUSIC_RETRIGGER_COOLDOWN_SECONDS
		_recent_combat_exchange_msec.clear()
		pop_music_layer(LAYER_COMBAT)


func _refresh_exploration_music_if_active() -> void:
	if not has_music_layer(LAYER_SCENE_EXPLORATION) or _last_scene_path.is_empty():
		return
	var desired := resolve_scene_music_cue(_last_scene_path)
	if desired != _get_layer_cue(LAYER_SCENE_EXPLORATION):
		push_music_layer(LAYER_SCENE_EXPLORATION, desired)


func _get_layer_cue(layer_id: StringName) -> StringName:
	if not _music_layers.has(layer_id):
		return &""
	var data: Dictionary = _music_layers[layer_id]
	return StringName(data.get("cue_id", &""))


func _acquire_pooled_player(
	pool: Array[AudioStreamPlayer],
	started_msec: Array[int]
) -> AudioStreamPlayer:
	if pool.is_empty():
		return null
	var now := Time.get_ticks_msec()
	var oldest_idx := 0
	var oldest_time := 2147483647
	for i in range(pool.size()):
		var candidate := pool[i]
		if not is_instance_valid(candidate):
			continue
		if not candidate.playing:
			started_msec[i] = now
			return candidate
		if started_msec[i] < oldest_time:
			oldest_time = started_msec[i]
			oldest_idx = i
	started_msec[oldest_idx] = now
	return pool[oldest_idx]


func _acquire_pooled_player_2d(
	pool: Array[AudioStreamPlayer2D],
	started_msec: Array[int]
) -> AudioStreamPlayer2D:
	if pool.is_empty():
		return null
	var now := Time.get_ticks_msec()
	var oldest_idx := 0
	var oldest_time := 2147483647
	for i in range(pool.size()):
		var candidate := pool[i]
		if not is_instance_valid(candidate):
			continue
		if not candidate.playing:
			started_msec[i] = now
			return candidate
		if started_msec[i] < oldest_time:
			oldest_time = started_msec[i]
			oldest_idx = i
	started_msec[oldest_idx] = now
	return pool[oldest_idx]


func _schedule_optional_pool_stop(player: Node, max_play_seconds: float) -> void:
	if max_play_seconds <= 0.0 or player == null:
		return
	var token := Time.get_ticks_usec()
	player.set_meta(&"_audio_play_token", token)
	_timed_stops.append({
		"player": weakref(player),
		"token": token,
		"stop_at_msec": Time.get_ticks_msec() + int(round(max_play_seconds * 1000.0)),
	})


func _process_timed_pool_stops() -> void:
	if _timed_stops.is_empty():
		return
	var now := Time.get_ticks_msec()
	var i := _timed_stops.size() - 1
	while i >= 0:
		var entry: Dictionary = _timed_stops[i]
		if now >= int(entry.get("stop_at_msec", 0)):
			var player_ref := entry.get("player", null) as WeakRef
			var player := player_ref.get_ref() as Node if player_ref != null else null
			if (
				player != null
				and is_instance_valid(player)
				and int(player.get_meta(&"_audio_play_token", -1)) == int(entry.get("token", -2))
			):
				if player.has_method("stop"):
					player.call("stop")
			_timed_stops.remove_at(i)
		i -= 1


func _is_cue_on_cooldown(cue_id: StringName, cue_cooldown_seconds: float) -> bool:
	var cooldown_sec := (
		cue_cooldown_seconds
		if cue_cooldown_seconds > 0.0
		else DEFAULT_MIN_COOLDOWN_SECONDS
	)
	var cooldown_msec := int(round(cooldown_sec * 1000.0))
	if cooldown_msec <= 0:
		return false
	if not _cue_last_played_msec.has(cue_id):
		return false
	var last_msec := int(_cue_last_played_msec[cue_id])
	return (Time.get_ticks_msec() - last_msec) < cooldown_msec


func _record_cue_played(cue_id: StringName) -> void:
	_cue_last_played_msec[cue_id] = Time.get_ticks_msec()


func _compute_pitched_scale(base_pitch: float, pitch_jitter: float) -> float:
	var jitter := clampf(pitch_jitter, 0.0, 0.5)
	var offset := _rng.randf_range(-jitter, jitter) if jitter > 0.0 else 0.0
	return clampf(base_pitch + offset, 0.25, 2.5)


func _configure_stream_loop(stream: AudioStream, should_loop: bool) -> void:
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = should_loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = should_loop


func _resolve_bus(preferred: StringName) -> StringName:
	if preferred != &"" and AudioServer.get_bus_index(preferred) >= 0:
		return preferred
	return BUS_MASTER


func _get_settings_bus_volume(bus_name: StringName) -> float:
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null:
		return 1.0
	if settings.has_method("get_bus_volume"):
		return clampf(float(settings.call("get_bus_volume", bus_name)), 0.0, 1.0)
	match bus_name:
		BUS_MUSIC:
			if settings.has_method("get_music_volume"):
				return clampf(float(settings.call("get_music_volume")), 0.0, 1.0)
		BUS_AMBIENCE:
			if settings.has_method("get_ambience_volume"):
				return clampf(float(settings.call("get_ambience_volume")), 0.0, 1.0)
	return 1.0


func _get_world_time_period() -> StringName:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("get_snapshot"):
		var snapshot: Variant = world_time.call("get_snapshot")
		if snapshot is Dictionary:
			var period := StringName(String((snapshot as Dictionary).get("period", "day")))
			if period != &"":
				return period
	return &"day"


func _get_active_weather_id() -> StringName:
	var weather := get_node_or_null("/root/WeatherSystem")
	if weather != null and weather.has_method("get_snapshot"):
		var snapshot: Variant = weather.call("get_snapshot")
		if snapshot is Dictionary:
			return StringName(String((snapshot as Dictionary).get("weather_id", "")))
	return &""


func _classify_scene_is_indoors(scene_path: String) -> bool:
	if scene_path.is_empty():
		return false
	if (
		scene_path == TITLE_SCENE_PATH
		or scene_path == INTRO_WALK_SCENE_PATH
		or CUTSCENE_SILENCE_SCENES.has(scene_path)
	):
		return false
	if _is_outdoor_scene_path(scene_path):
		return false
	if INDOOR_SCENE_PATHS.has(scene_path):
		return true
	return false


func _is_outdoor_scene_path(scene_path: String) -> bool:
	if OUTDOOR_SCENE_PATHS.has(scene_path):
		return true
	var weather := get_node_or_null("/root/WeatherSystem")
	var current_scene := get_tree().current_scene if is_inside_tree() else null
	if (
		weather != null
		and current_scene != null
		and current_scene.scene_file_path == scene_path
		and weather.has_method("is_outdoor_weather_scene")
	):
		return bool(weather.call("is_outdoor_weather_scene", current_scene))
	return false


func _is_rain_or_storm_weather(weather_id: StringName) -> bool:
	var text := String(weather_id).to_lower()
	return text.contains("rain") or text.contains("storm")


func _map_weather_to_ambience_cue(weather_id: StringName) -> StringName:
	var text := String(weather_id).to_lower()
	if text.contains("storm"):
		return &"ambience.weather_storm"
	if text.contains("rain"):
		return &"ambience.weather_rain"
	if text.contains("snow") or text.contains("blizzard"):
		return &"ambience.weather_snow"
	return &""


func _resolve_auto_combat_music_cue(
	amount: float,
	attacker: Node,
	target: Node
) -> StringName:
	# Keep home and safe village yard scenes (realtest1/realtest2) musically consistent
	# instead of remixing into battle music whenever ambient pests spawn or fight NPCs.
	if SAFE_EXPLORATION_SCENES.has(_last_scene_path):
		return &""
	if not _involves_player_and_hostile(attacker, target):
		return &""

	var hostile := _extract_hostile_node(attacker, target)
	if hostile != null and hostile.is_in_group(&"boss"):
		return &"music.combat_boss"

	# Keep an active fight's music alive while exchanges continue.
	if has_music_layer(LAYER_COMBAT):
		var current_cue := _get_layer_cue(LAYER_COMBAT)
		return current_cue if current_cue != &"" else &"music.combat"

	if _combat_music_cooldown_remaining > 0.0:
		return &""

	var now := Time.get_ticks_msec()
	_recent_combat_exchange_msec.append(now)
	var cutoff := now - COMBAT_ENGAGEMENT_WINDOW_MSEC
	while not _recent_combat_exchange_msec.is_empty() and _recent_combat_exchange_msec[0] < cutoff:
		_recent_combat_exchange_msec.remove_at(0)

	var player := _extract_player_node(attacker, target)
	if player == null:
		player = _find_live_player()

	# Deliberate fight criteria — swatting a lone stray slime/bat keeps exploration flowing;
	# battle music engages for combat arenas, multi-monster packs, heavy danger, or sustained duels.
	if player != null and _is_player_in_combat_chunk(player):
		return &"music.combat"
	if player != null and _count_nearby_live_monsters(player, COMBAT_NEARBY_PACK_RADIUS) >= 2:
		return &"music.combat"
	var player_hit_hard := (
		target != null
		and is_instance_valid(target)
		and target.is_in_group(&"player")
		and amount >= COMBAT_HEAVY_PLAYER_DAMAGE_THRESHOLD
	)
	if player_hit_hard:
		return &"music.combat"
	if (
		_recent_combat_exchange_msec.size() >= COMBAT_SUSTAINED_HIT_THRESHOLD
		and _is_monster_alive(hostile)
	):
		return &"music.combat"
	return &""


func _involves_player_and_hostile(attacker: Node, target: Node) -> bool:
	for actor in [attacker, target]:
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.is_in_group(&"training_dummy"):
			return false
	return _extract_player_node(attacker, target) != null and _extract_hostile_node(attacker, target) != null


func _extract_player_node(attacker: Node, target: Node) -> Node2D:
	for actor in [attacker, target]:
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.is_in_group(&"player") or actor.is_in_group(&"player_clone"):
			return actor as Node2D
	return null


func _extract_hostile_node(attacker: Node, target: Node) -> Node2D:
	for actor in [attacker, target]:
		if actor == null or not is_instance_valid(actor):
			continue
		if _is_hostile_node(actor):
			return actor as Node2D
	return null


func _is_hostile_node(actor: Node) -> bool:
	if actor == null or not is_instance_valid(actor):
		return false
	if actor.is_in_group(&"training_dummy"):
		return false
	return (
		actor.is_in_group(&"monster")
		or actor.is_in_group(&"monsters")
		or actor.is_in_group(&"enemy")
		or actor.is_in_group(&"enemies")
	)


func _is_monster_alive(monster: Node) -> bool:
	if monster == null or not is_instance_valid(monster) or monster.is_queued_for_deletion():
		return false
	if monster.get("dead") == true:
		return false
	var hp_val = monster.get("hp")
	if typeof(hp_val) in [TYPE_FLOAT, TYPE_INT] and float(hp_val) <= 0.0:
		return false
	if monster.has_method("get_current_health"):
		return float(monster.call("get_current_health")) > 0.0
	return true


func _find_live_player() -> Node2D:
	if not is_inside_tree():
		return null
	var p := get_tree().get_first_node_in_group(&"player") as Node2D
	if p != null and is_instance_valid(p) and not p.is_queued_for_deletion():
		return p
	return null


func _count_nearby_live_monsters(reference: Node2D, max_distance: float) -> int:
	if reference == null or not is_instance_valid(reference) or not is_inside_tree():
		return 0
	var seen_ids: Dictionary = {}
	var count := 0
	var max_dist_sq := max_distance * max_distance
	for group_name in [&"monster", &"monsters", &"enemy", &"enemies"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var monster := node as Node2D
			if monster == null or not is_instance_valid(monster):
				continue
			var id := monster.get_instance_id()
			if seen_ids.has(id):
				continue
			seen_ids[id] = true
			if not _is_monster_alive(monster):
				continue
			if monster.global_position.distance_squared_to(reference.global_position) <= max_dist_sq:
				count += 1
	return count


func _is_player_in_combat_chunk(player: Node2D) -> bool:
	if not is_in_expedition() or player == null or not is_instance_valid(player) or not is_inside_tree():
		return false
	var player_pos := player.global_position
	for node in get_tree().get_nodes_in_group(&"level_chunk"):
		var chunk := node as Node2D
		if chunk == null or not is_instance_valid(chunk):
			continue
		var bounds: Rect2
		if chunk.has_method("get_local_bounds"):
			bounds = chunk.call("get_local_bounds") as Rect2
		else:
			var raw_bounds = chunk.get("local_bounds")
			if raw_bounds is Rect2:
				bounds = raw_bounds as Rect2
			else:
				continue
		var local_pos := chunk.to_local(player_pos)
		if not bounds.has_point(local_pos):
			continue
		if chunk.has_method("get_structure_categories"):
			var categories = chunk.call("get_structure_categories")
			if categories is Array:
				for cat in categories:
					if COMBAT_SETPIECE_CATEGORIES.has(StringName(cat)):
						return true
		if chunk.has_method("get_tags"):
			var chunk_tags = chunk.call("get_tags")
			if chunk_tags is Array:
				for tag in chunk_tags:
					if COMBAT_SETPIECE_TAGS.has(StringName(tag)):
						return true
		return false
	return false


func _kill_tween(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


func _kill_all_tweens() -> void:
	_kill_tween(_crossfade_tween)
	_crossfade_tween = null
	_kill_tween(_stinger_duck_tween)
	_stinger_duck_tween = null
	_kill_tween(_stinger_stop_tween)
	_stinger_stop_tween = null
	_kill_tween(_music_duck_tween)
	_music_duck_tween = null
	_kill_tween(_ambience_duck_tween)
	_ambience_duck_tween = null
	_kill_tween(_weather_ambience_tween)
	_weather_ambience_tween = null
