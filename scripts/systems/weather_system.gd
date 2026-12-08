class_name WorldWeatherSystem extends Node

## World-wide weather state controller (autoloaded as `WeatherSystem`).
##
## Manages persistent weather across outdoor scenes and time progression:
## - Rolls one random nightly weather from the configured pool once per night
##   cycle (nothing/clear, snow, aurora-1to1, fireflies-1to1, storm-1to1,
##   rain-1to1) and keeps it stable for the entire night (including across
##   midnight from sunset through sunrise).
## - Preserves the same active weather across outdoor scene crossings and
##   resumes it cleanly after visiting indoor scenes during the same night.
## - Integrates with SaveSystem for persistence and supports transient manual
##   overrides (e.g. PixelFxPreviewStation) without corrupting nightly rolls.

signal weather_changed(snapshot: Dictionary)
signal night_weather_selected(night_index: int, weather_id: StringName, snapshot: Dictionary)

const SAVE_VERSION: int = 1
const MAX_STORED_NIGHTS: int = 64
const NO_NIGHT_INDEX: int = -999999

const EVENT_WEATHER_CHANGED: StringName = &"weather_changed"

const WEATHER_NONE: StringName = &""
const WEATHER_SNOW: StringName = &"weather/snow"
const WEATHER_AURORA: StringName = &"weather/aurora-1to1"
const WEATHER_FIREFLIES: StringName = &"weather/fireflies-1to1"
const WEATHER_STORM: StringName = &"weather/storm-1to1"
const WEATHER_RAIN: StringName = &"weather/rain-1to1"

const DEFAULT_NIGHT_WEATHER_POOL: Array[StringName] = [
	WEATHER_NONE,
	WEATHER_SNOW,
	WEATHER_AURORA,
	WEATHER_FIREFLIES,
	WEATHER_STORM,
	WEATHER_RAIN,
]

const DEFAULT_OUTDOOR_SCENE_PATHS: PackedStringArray = [
	"res://scenes/testscenes/realtest1.tscn",
	"res://scenes/testscenes/path_to_jungle.tscn",
	"res://scenes/testscenes/realtest2.tscn",
]

const WEATHER_DISPLAY_NAMES: Dictionary = {
	&"": "Clear",
	&"weather/snow": "Snow",
	&"weather/aurora-1to1": "Aurora",
	&"weather/fireflies-1to1": "Fireflies",
	&"weather/storm-1to1": "Storm",
	&"weather/rain-1to1": "Rain",
	&"weather/aurora": "Aurora",
	&"weather/fireflies": "Fireflies",
	&"weather/storm": "Storm",
	&"weather/rain": "Rain",
	&"weather/blizzard": "Blizzard",
	&"weather/fog": "Fog",
	&"weather/clouds": "Clouds",
	&"weather/god-rays": "God Rays",
	&"weather/shooting-stars": "Shooting Stars",
	&"weather/shooting-stars-1to1": "Shooting Stars",
	&"weather/falling-leaves": "Falling Leaves",
	&"weather/cherry-blossoms": "Cherry Blossoms",
}

@export_group("Night Weather")
@export var enabled: bool = true
@export var night_weather_pool: Array[StringName] = DEFAULT_NIGHT_WEATHER_POOL.duplicate()
## Optional positive per-weather weight overrides keyed by StringName. Empty -> uniform random.
@export var night_weather_weights: Dictionary = {}
@export_range(0.1, 2.5, 0.05) var default_intensity: float = 1.0

@export_group("Scene Routing")
@export var outdoor_scene_paths: PackedStringArray = DEFAULT_OUTDOOR_SCENE_PATHS
@export var outdoor_scene_group: StringName = &"outdoor_weather_scene"

@export_group("Events")
@export var emit_event_bus_events: bool = true

var world_weather_seed: int = 0
var _night_weather_by_index: Dictionary = {}
var _is_night: bool = false
var _active_night_index: int = NO_NIGHT_INDEX
var _active_night_weather: StringName = WEATHER_NONE
var _weather_clock: float = 0.0

var _manual_override_active: bool = false
var _manual_override_weather: StringName = WEATHER_NONE
var _manual_override_intensity: float = 1.0

var _last_emitted_weather: StringName = &"__uninitialized__"
var _last_emitted_night_index: int = -999999
var _last_emitted_is_night: bool = false
var _last_emitted_manual: bool = false
var _last_emitted_intensity: float = -1.0

var _synced_scene_id: int = 0
var _synced_weather_id: StringName = WEATHER_NONE
var _synced_intensity: float = 1.0
var _scene_sync_dirty: bool = true
var _deferred_sync_pending: bool = false

var _world_time: Node
var _scene_loader: Node


func _ready() -> void:
	_generate_random_world_seed()
	_connect_world_time()
	_connect_scene_loader()
	_refresh_from_world_time(false)
	_schedule_scene_sync()


func _exit_tree() -> void:
	_disconnect_world_time()
	_disconnect_scene_loader()
	if is_inside_tree() and get_tree().current_scene != null:
		SceneWeatherOverlay.clear_weather_on_host(get_tree().current_scene)
	SceneWeatherOverlay.release_shared_resources()


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	if not get_tree().paused:
		_weather_clock += clampf(delta, 0.0, 0.05)

	var current_scene := get_tree().current_scene
	if current_scene != null and is_instance_valid(current_scene):
		if current_scene.get_instance_id() != _synced_scene_id or _scene_sync_dirty:
			if current_scene.is_node_ready():
				sync_scene(current_scene)
	elif _synced_scene_id != 0:
		_synced_scene_id = 0
		_synced_weather_id = WEATHER_NONE
		_scene_sync_dirty = true


# Public Query API ------------------------------------------------------------

func get_active_weather() -> StringName:
	if not enabled:
		return WEATHER_NONE
	if _manual_override_active:
		return _manual_override_weather
	if _is_night:
		return _active_night_weather
	return WEATHER_NONE


func get_active_intensity() -> float:
	if _manual_override_active:
		return clampf(_manual_override_intensity, 0.1, 2.5)
	return clampf(default_intensity, 0.1, 2.5)


func is_night_active() -> bool:
	return _is_night


func get_active_night_index() -> int:
	return _active_night_index if _is_night else -1


func get_active_night_weather() -> StringName:
	return _active_night_weather if _is_night else WEATHER_NONE


func get_weather_clock() -> float:
	return _weather_clock


func get_weather_for_night(night_index: int) -> StringName:
	if _night_weather_by_index.has(night_index):
		return StringName(_night_weather_by_index[night_index])
	var rolled := _roll_weather_for_night(night_index)
	_night_weather_by_index[night_index] = rolled
	_prune_stored_nights(night_index)
	return rolled


func has_rolled_night(night_index: int) -> bool:
	return _night_weather_by_index.has(night_index)


static func get_weather_display_name(weather_id: StringName) -> String:
	if WEATHER_DISPLAY_NAMES.has(weather_id):
		return String(WEATHER_DISPLAY_NAMES[weather_id])
	var text := String(weather_id).strip_edges()
	if text.is_empty():
		return "Clear"
	return text.replace("weather/", "").replace("-1to1", "").replace("-", " ").capitalize()


func get_snapshot() -> Dictionary:
	var active := get_active_weather()
	return {
		"weather_id": active,
		"weather_label": get_weather_display_name(active),
		"intensity": get_active_intensity(),
		"is_night": _is_night,
		"night_index": get_active_night_index(),
		"night_weather_id": get_active_night_weather(),
		"is_manual_override": _manual_override_active,
		"world_seed": world_weather_seed,
		"weather_clock": _weather_clock,
	}


static func is_night_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.has("period"):
		return StringName(snapshot["period"]) == WorldTimeSystem.PERIOD_NIGHT
	return not bool(snapshot.get("is_daylight", true))


static func compute_night_index(snapshot: Dictionary) -> int:
	var day_value := int(snapshot.get("day", 0))
	var hour_value := float(snapshot.get("time_of_day_hours", 0.0))
	var total_hours := float(snapshot.get("total_hours", float(day_value * 24) + hour_value))
	var sunrise_hour := float(snapshot.get("sunrise_hour", 6.0))
	var sunset_hour := float(snapshot.get("sunset_hour", 18.0))

	if is_night_snapshot(snapshot):
		var elapsed_into_night := fposmod(hour_value - sunset_hour, 24.0)
		var night_start_total := total_hours - elapsed_into_night
		return int(round((night_start_total - sunset_hour) / 24.0))

	return int(floor((total_hours - sunrise_hour) / 24.0))


func is_outdoor_weather_scene(scene: Node) -> bool:
	if scene == null or not is_instance_valid(scene):
		return false
	if scene.has_method("supports_world_weather"):
		return bool(scene.call("supports_world_weather"))
	if not outdoor_scene_group.is_empty() and scene.is_in_group(outdoor_scene_group):
		return true
	if scene is RealTest1TimeView:
		return true
	var scene_path := scene.scene_file_path.strip_edges()
	if not scene_path.is_empty() and outdoor_scene_paths.has(scene_path):
		return true
	return false


# Control & Override API ------------------------------------------------------

func set_manual_override(weather_id: StringName, weather_intensity: float = 1.0) -> void:
	var normalized := _normalize_weather_id(weather_id)
	_manual_override_active = true
	_manual_override_weather = normalized
	_manual_override_intensity = clampf(weather_intensity, 0.1, 2.5)
	_scene_sync_dirty = true
	_emit_weather_change_if_needed(false)
	sync_current_scene_now()


func clear_manual_override() -> void:
	if not _manual_override_active:
		return
	_manual_override_active = false
	_manual_override_weather = WEATHER_NONE
	_manual_override_intensity = default_intensity
	_scene_sync_dirty = true
	_emit_weather_change_if_needed(false)
	sync_current_scene_now()


func has_manual_override() -> bool:
	return _manual_override_active


func set_night_weather(night_index: int, weather_id: StringName) -> void:
	var normalized := _normalize_weather_id(weather_id)
	_night_weather_by_index[night_index] = normalized
	_prune_stored_nights(night_index)
	if _is_night and _active_night_index == night_index:
		_active_night_weather = normalized
		_scene_sync_dirty = true
		_emit_weather_change_if_needed(false)
		sync_current_scene_now()


func set_world_seed(new_seed: int, clear_history: bool = true) -> void:
	world_weather_seed = new_seed
	if clear_history:
		_night_weather_by_index.clear()
		_active_night_index = NO_NIGHT_INDEX
		_active_night_weather = WEATHER_NONE
	_refresh_from_world_time(true)
	_scene_sync_dirty = true
	sync_current_scene_now()


func reset_weather(emit_changes: bool = true) -> void:
	_generate_random_world_seed()
	_night_weather_by_index.clear()
	_manual_override_active = false
	_manual_override_weather = WEATHER_NONE
	_manual_override_intensity = default_intensity
	_is_night = false
	_active_night_index = NO_NIGHT_INDEX
	_active_night_weather = WEATHER_NONE
	_weather_clock = 0.0
	_scene_sync_dirty = true
	_refresh_from_world_time(emit_changes)
	sync_current_scene_now()


# Scene Synchronization -------------------------------------------------------

func sync_current_scene_now() -> void:
	if not is_inside_tree():
		return
	var current_scene := get_tree().current_scene
	if current_scene != null and is_instance_valid(current_scene) and current_scene.is_node_ready():
		sync_scene(current_scene)
	else:
		_scene_sync_dirty = true


func sync_scene(scene: Node) -> void:
	if scene == null or not is_instance_valid(scene) or not scene.is_inside_tree():
		return
	if not scene.is_node_ready():
		_scene_sync_dirty = true
		_schedule_scene_sync()
		return

	var scene_id := scene.get_instance_id()
	if not is_outdoor_weather_scene(scene):
		SceneWeatherOverlay.clear_weather_on_host(scene)
		_synced_scene_id = scene_id
		_synced_weather_id = WEATHER_NONE
		_synced_intensity = default_intensity
		_scene_sync_dirty = false
		return

	var target_weather := get_active_weather()
	var target_intensity := get_active_intensity()
	if target_weather == WEATHER_NONE:
		if _synced_scene_id != scene_id or _synced_weather_id != WEATHER_NONE:
			SceneWeatherOverlay.clear_weather_on_host(scene)
		elif SceneWeatherOverlay.get_active_weather_on_host(scene) != WEATHER_NONE:
			SceneWeatherOverlay.clear_weather_on_host(scene)
	else:
		SceneWeatherOverlay.set_weather_on_host(scene, target_weather, target_intensity, _weather_clock)

	_synced_scene_id = scene_id
	_synced_weather_id = target_weather
	_synced_intensity = target_intensity
	_scene_sync_dirty = false


# SaveSystem Integration ------------------------------------------------------

func get_save_data() -> Dictionary:
	var serialized_nights: Dictionary = {}
	for key in _night_weather_by_index.keys():
		serialized_nights[str(int(key))] = String(_night_weather_by_index[key])
	return {
		"version": SAVE_VERSION,
		"world_seed": world_weather_seed,
		"night_weather_by_index": serialized_nights,
		"weather_clock": _weather_clock,
	}


func apply_save_data(data: Dictionary) -> void:
	if data.is_empty():
		reset_weather(true)
		return

	_manual_override_active = false
	_manual_override_weather = WEATHER_NONE
	_manual_override_intensity = default_intensity
	_night_weather_by_index.clear()

	if data.has("world_seed"):
		world_weather_seed = int(data["world_seed"])
	else:
		_generate_random_world_seed()

	var saved_nights = data.get("night_weather_by_index", {})
	if saved_nights is Dictionary:
		for raw_key in saved_nights.keys():
			var key_text := String(raw_key).strip_edges()
			if key_text.is_valid_int():
				var night_idx := int(key_text)
				_night_weather_by_index[night_idx] = _normalize_weather_id(StringName(String(saved_nights[raw_key])))

	_weather_clock = maxf(float(data.get("weather_clock", 0.0)), 0.0)
	_active_night_index = NO_NIGHT_INDEX
	_active_night_weather = WEATHER_NONE
	_scene_sync_dirty = true
	_refresh_from_world_time(true)
	_schedule_scene_sync()


# Internal Wiring -------------------------------------------------------------

func _connect_world_time() -> void:
	_world_time = get_node_or_null("/root/WorldTime")
	if _world_time == null:
		return
	var time_cb := Callable(self, "_on_world_time_changed")
	var hour_cb := Callable(self, "_on_world_time_hour_changed")
	var day_cb := Callable(self, "_on_world_time_day_changed")
	var period_cb := Callable(self, "_on_world_time_period_changed")
	if _world_time.has_signal(&"time_changed") and not _world_time.is_connected(&"time_changed", time_cb):
		_world_time.connect(&"time_changed", time_cb)
	if _world_time.has_signal(&"hour_changed") and not _world_time.is_connected(&"hour_changed", hour_cb):
		_world_time.connect(&"hour_changed", hour_cb)
	if _world_time.has_signal(&"day_changed") and not _world_time.is_connected(&"day_changed", day_cb):
		_world_time.connect(&"day_changed", day_cb)
	if _world_time.has_signal(&"period_changed") and not _world_time.is_connected(&"period_changed", period_cb):
		_world_time.connect(&"period_changed", period_cb)


func _disconnect_world_time() -> void:
	if _world_time == null or not is_instance_valid(_world_time):
		return
	var time_cb := Callable(self, "_on_world_time_changed")
	var hour_cb := Callable(self, "_on_world_time_hour_changed")
	var day_cb := Callable(self, "_on_world_time_day_changed")
	var period_cb := Callable(self, "_on_world_time_period_changed")
	if _world_time.has_signal(&"time_changed") and _world_time.is_connected(&"time_changed", time_cb):
		_world_time.disconnect(&"time_changed", time_cb)
	if _world_time.has_signal(&"hour_changed") and _world_time.is_connected(&"hour_changed", hour_cb):
		_world_time.disconnect(&"hour_changed", hour_cb)
	if _world_time.has_signal(&"day_changed") and _world_time.is_connected(&"day_changed", day_cb):
		_world_time.disconnect(&"day_changed", day_cb)
	if _world_time.has_signal(&"period_changed") and _world_time.is_connected(&"period_changed", period_cb):
		_world_time.disconnect(&"period_changed", period_cb)
	_world_time = null


func _connect_scene_loader() -> void:
	_scene_loader = get_node_or_null("/root/SceneLoader")
	if _scene_loader == null:
		return
	var cb := Callable(self, "_on_scene_load_finished")
	if _scene_loader.has_signal(&"scene_load_finished") and not _scene_loader.is_connected(&"scene_load_finished", cb):
		_scene_loader.connect(&"scene_load_finished", cb)


func _disconnect_scene_loader() -> void:
	if _scene_loader == null or not is_instance_valid(_scene_loader):
		return
	var cb := Callable(self, "_on_scene_load_finished")
	if _scene_loader.has_signal(&"scene_load_finished") and _scene_loader.is_connected(&"scene_load_finished", cb):
		_scene_loader.disconnect(&"scene_load_finished", cb)
	_scene_loader = null


func _on_world_time_changed(snapshot: Dictionary) -> void:
	_apply_time_snapshot(snapshot, true)


func _on_world_time_hour_changed(_hour: int, snapshot: Dictionary) -> void:
	_apply_time_snapshot(snapshot, true)


func _on_world_time_day_changed(_day: int, snapshot: Dictionary) -> void:
	_apply_time_snapshot(snapshot, true)


func _on_world_time_period_changed(_period: StringName, snapshot: Dictionary) -> void:
	_apply_time_snapshot(snapshot, true)


func _on_scene_load_finished(success: bool, _scene_path: String) -> void:
	if not success:
		return
	_scene_sync_dirty = true
	_schedule_scene_sync()


func _schedule_scene_sync() -> void:
	if _deferred_sync_pending:
		return
	_deferred_sync_pending = true
	call_deferred("_run_deferred_scene_sync")


func _run_deferred_scene_sync() -> void:
	_deferred_sync_pending = false
	sync_current_scene_now()


func _refresh_from_world_time(emit_changes: bool) -> void:
	if _world_time == null or not is_instance_valid(_world_time):
		_world_time = get_node_or_null("/root/WorldTime")
	if _world_time != null and _world_time.has_method("get_snapshot"):
		_apply_time_snapshot(_world_time.call("get_snapshot"), emit_changes)
	else:
		_is_night = false
		_active_night_index = NO_NIGHT_INDEX
		_active_night_weather = WEATHER_NONE
		if emit_changes:
			_emit_weather_change_if_needed(false)


func _apply_time_snapshot(snapshot: Dictionary, emit_changes: bool) -> void:
	var next_is_night := is_night_snapshot(snapshot)
	var prev_is_night := _is_night
	var prev_night_index := _active_night_index
	var prev_night_weather := _active_night_weather
	var newly_entered_night := false

	_is_night = next_is_night
	if _is_night:
		var night_idx := compute_night_index(snapshot)
		var already_rolled := _night_weather_by_index.has(night_idx)
		var rolled_weather := get_weather_for_night(night_idx)
		if (not prev_is_night) or night_idx != prev_night_index or not already_rolled:
			newly_entered_night = (not prev_is_night) or night_idx != prev_night_index
		_active_night_index = night_idx
		_active_night_weather = rolled_weather
	else:
		_active_night_index = NO_NIGHT_INDEX
		_active_night_weather = WEATHER_NONE

	var state_changed := (
		_is_night != prev_is_night
		or _active_night_index != prev_night_index
		or _active_night_weather != prev_night_weather
	)
	if state_changed:
		_scene_sync_dirty = true
		if emit_changes:
			if newly_entered_night:
				night_weather_selected.emit(_active_night_index, _active_night_weather, get_snapshot())
			_emit_weather_change_if_needed(false)
		else:
			_record_emitted_state()
		_schedule_scene_sync()


func _emit_weather_change_if_needed(force: bool) -> void:
	var active := get_active_weather()
	var intensity_now := get_active_intensity()
	var night_idx_now := get_active_night_index()
	if (
		not force
		and active == _last_emitted_weather
		and night_idx_now == _last_emitted_night_index
		and _is_night == _last_emitted_is_night
		and _manual_override_active == _last_emitted_manual
		and is_equal_approx(intensity_now, _last_emitted_intensity)
	):
		return

	_record_emitted_state()
	var snapshot := get_snapshot()
	weather_changed.emit(snapshot)
	_emit_event_bus(snapshot)


func _record_emitted_state() -> void:
	_last_emitted_weather = get_active_weather()
	_last_emitted_night_index = get_active_night_index()
	_last_emitted_is_night = _is_night
	_last_emitted_manual = _manual_override_active
	_last_emitted_intensity = get_active_intensity()


func _emit_event_bus(snapshot: Dictionary) -> void:
	if not emit_event_bus_events:
		return
	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus == null or not event_bus.has_method("emit_global_event"):
		return
	event_bus.call("emit_global_event", EVENT_WEATHER_CHANGED, snapshot)


# Deterministic-per-night Random Roll -----------------------------------------

func _generate_random_world_seed() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	world_weather_seed = rng.randi()


func _roll_weather_for_night(night_index: int) -> StringName:
	var pool: Array[StringName] = night_weather_pool
	if pool.is_empty():
		pool = DEFAULT_NIGHT_WEATHER_POOL

	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash("weather_night:%d:%d" % [world_weather_seed, night_index]))
	# Advance PCG state a few times so consecutive night indices never correlate.
	rng.randi()
	rng.randi()
	rng.randi()

	if not night_weather_weights.is_empty():
		var total_weight := 0.0
		var weights: PackedFloat32Array = PackedFloat32Array()
		for entry in pool:
			var w := maxf(float(night_weather_weights.get(entry, night_weather_weights.get(String(entry), 1.0))), 0.0)
			weights.append(w)
			total_weight += w
		if total_weight > 0.0:
			var roll := rng.randf() * total_weight
			var accum := 0.0
			for i in range(pool.size()):
				accum += weights[i]
				if roll <= accum or i == pool.size() - 1:
					return _normalize_weather_id(pool[i])

	var pick_idx := rng.randi_range(0, pool.size() - 1)
	return _normalize_weather_id(pool[pick_idx])


func _normalize_weather_id(weather_id: StringName) -> StringName:
	if weather_id == WEATHER_NONE:
		return WEATHER_NONE
	if SceneWeatherOverlay.is_weather_id(weather_id):
		return weather_id
	return WEATHER_NONE


func _prune_stored_nights(anchor_night_index: int) -> void:
	if _night_weather_by_index.size() <= MAX_STORED_NIGHTS:
		return
	var keys: Array = _night_weather_by_index.keys()
	keys.sort_custom(func(a, b) -> bool:
		return abs(int(a) - anchor_night_index) > abs(int(b) - anchor_night_index)
	)
	while _night_weather_by_index.size() > MAX_STORED_NIGHTS and not keys.is_empty():
		_night_weather_by_index.erase(keys.pop_front())
