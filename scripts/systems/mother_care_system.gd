class_name MotherCareManager
extends Node

## Standalone "Nurturing Mother" Anxiety & Curfew system.
## Strictly decoupled from the generic social NPC planner; all Mom travel
## coordination flows outward through signals to MotherCareNpcBridge.

signal anxiety_changed(anxiety: float, previous_anxiety: float, zone_id: StringName)
signal anxiety_tier_changed(tier: StringName, previous_tier: StringName, anxiety: float)
signal mom_search_requested(target_scene_path: String, anxiety: float)
signal mom_search_resolved(reason: StringName, anxiety: float)
signal curfew_state_changed(active: bool, snapshot: Dictionary)
signal curfew_warning_triggered(strike_count: int, snapshot: Dictionary)
signal sleep_required_triggered(reason: StringName, snapshot: Dictionary)
signal care_notice_requested(notice: Dictionary)
signal player_hide_state_changed(hidden_from_mom: bool, spotted: bool, last_seen_position: Vector2)
signal mom_lost_track_of_player(last_seen_position: Vector2)
signal overnight_sleep_skip_requested(start_total_hours: float, end_total_hours: float, skipped_game_hours: float)
signal piggyback_home_started(from_scene_path: String)
signal piggyback_home_finished(home_scene_path: String)

const MotherCareConfigScript = preload("res://scripts/resources/mother_care_config.gd")
const MotherCareNpcBridgeScript = preload("res://scripts/systems/mother_care_npc_bridge.gd")
const DEFAULT_CONFIG = preload("res://data/mother_care_config.tres")

const WORLD_TIME_PATH: String = "/root/WorldTime"
const SCENE_LOADER_PATH: String = "/root/SceneLoader"
const DIALOGUE_CONTROLLER_PATH: String = "/root/DialogueController"
const DAMAGE_EVENTS_PATH: String = "/root/DamageEvents"
const PLAYER_CLONE_PATH: String = "/root/PlayerCloneSystem"
const GAMEPLAY_FLOW_PATH: String = "/root/GameplayFlow"
const NPC_LOCATIONS_PATH: String = "/root/NpcLocations"
const NPC_SCENE_ROUTES_PATH: String = "/root/NpcSceneRoutes"
const PIGGYBACK_ANIMATION_NAME: StringName = &"piggyback_walk"
const PIGGYBACK_CLAIM_REASON: StringName = &"mother_care_piggyback"
const PIGGYBACK_MODE_NON_CURFEW: StringName = &"non_curfew_home"
const PIGGYBACK_MODE_CURFEW: StringName = &"curfew_sleep"

const DIALOGUE_ID_SEARCH_CHECKIN: StringName = &"mother_care_search_checkin"
const DIALOGUE_ID_BEDTIME_REMINDER: StringName = &"mother_care_bedtime_reminder"
const DIALOGUE_ID_CURFEW_DOOR_BLOCKED: StringName = &"mother_care_curfew_door_blocked"
const DIALOGUE_ID_LATE_NIGHT_SLEEP: StringName = &"mother_care_late_night_sleep"
const DIALOGUE_ID_CURFEW_WARNING_1: StringName = &"mother_care_curfew_warning_1"
const DIALOGUE_ID_CURFEW_CATCH_2: StringName = &"mother_care_curfew_catch_2"

const SCENE_SETTLE_SECONDS: float = 0.75
const SCENE_SETTLE_MIN_FRAMES: int = 18
const MAX_FRAME_DELTA_SECONDS: float = 0.05
const SLEEP_FADE_CANVAS_LAYER: int = 142

@export var config: Resource = DEFAULT_CONFIG

var anxiety: float = 0.0
var current_tier: StringName = MotherCareConfigScript.TIER_CALM
var current_zone_id: StringName = MotherCareConfigScript.ZONE_HOME
var is_searching: bool = false
var search_target_scene: String = ""
var search_cooldown_until_total_hours: float = -1.0

var curfew_active: bool = false
var curfew_catch_count: int = 0
var curfew_catch_night_key: int = -1
var last_curfew_teleport_completed: bool = false
var bedtime_notice_shown_day: int = -1
var bedtime_reminder_pending: bool = false
var bedtime_reminder_spoken_day: int = -1
var sleep_required_triggered_night_key: int = -1
var drowsiness_elapsed_seconds: float = 0.0
var combat_danger_remaining_seconds: float = 0.0
var last_scene_path: String = ""

var _npc_bridge: Node
var _relax_radius_moms: Array[WeakRef] = []
var _player_hiding_raw: bool = false
var _hide_spotted: bool = false
var _last_seen_player_position: Vector2 = Vector2.ZERO
var _has_last_seen_position: bool = false
var _lost_track_elapsed: float = 0.0
var _hidden_search_elapsed: float = 0.0
var _lost_track_cooldown_until_total_hours: float = -1.0
var _scene_settle_elapsed: float = 0.0
var _scene_settle_frames: int = 0
var _is_applying_save_data: bool = false
var _active_dialogue_involves_mom: bool = false
var _pending_sleep_transition_after_dialogue: bool = false
var _pending_teleport_to_room_sleep: bool = false
var _pending_bedroom_sleep_on_scene_load: bool = false
var _auto_sleep_in_progress: bool = false
var _sleep_fade_layer: CanvasLayer
var _sleep_fade_rect: ColorRect

var piggyback_active: bool = false
var _search_reached_max_anxiety: bool = false
var _piggyback_mode: StringName = &""
var _piggyback_phase: StringName = &""
var _pending_piggyback_after_dialogue: bool = false
var _pending_piggyback_home_arrival: bool = false
var _pending_piggyback_arrival_scene: String = ""
var _piggyback_transition_in_progress: bool = false
var _piggyback_elapsed: float = 0.0
var _piggyback_walk_direction: float = -1.0
var _piggyback_target_x: float = 0.0
var _piggyback_has_target_x: bool = false
var _piggyback_player_ref: WeakRef
var _piggyback_mom_ref: WeakRef
var _piggyback_player_claim_token: int = 0
var _piggyback_mom_claim_token: int = 0
var _piggyback_saved_player_state: Dictionary = {}
var _piggyback_saved_mom_airborne_enabled: bool = true
var _piggyback_has_saved_mom_airborne: bool = false


func _ready() -> void:
	if config == null:
		config = MotherCareConfigScript.new()
	_ensure_npc_bridge()
	_connect_external_systems()
	_sync_scene_context(false)
	_sync_curfew_from_world_time(false, false)


func _exit_tree() -> void:
	cancel_piggyback_home()
	_disconnect_external_systems()
	_remove_sleep_fade_overlay()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var safe_delta := clampf(delta, 0.0, MAX_FRAME_DELTA_SECONDS)
	var observed_scene := get_current_scene_path()
	if observed_scene != last_scene_path:
		_on_active_scene_changed(observed_scene)

	if combat_danger_remaining_seconds > 0.0:
		combat_danger_remaining_seconds = maxf(0.0, combat_danger_remaining_seconds - safe_delta)

	if piggyback_active:
		_process_piggyback(safe_delta)
		return

	if _is_excluded_scene(observed_scene):
		return

	_scene_settle_elapsed += safe_delta
	_scene_settle_frames += 1

	if not _is_world_clock_advancing():
		return

	var game_hours := _real_seconds_to_game_hours(safe_delta)
	var allow_auto_interrupts := (
		get_tree().current_scene != null
		and _scene_settle_frames >= SCENE_SETTLE_MIN_FRAMES
		and _scene_settle_elapsed >= SCENE_SETTLE_SECONDS
		and not _is_first_breakfast_active()
	)
	step_simulation(safe_delta, game_hours, "", -1.0, allow_auto_interrupts)


func get_npc_bridge() -> Node:
	_ensure_npc_bridge()
	return _npc_bridge


func set_npc_bridge(next_bridge: Node) -> void:
	if _npc_bridge != null and is_instance_valid(_npc_bridge) and _npc_bridge != next_bridge:
		_npc_bridge.queue_free()
	_npc_bridge = next_bridge
	if _npc_bridge != null:
		if _npc_bridge.get_parent() == null:
			add_child(_npc_bridge)
		if _npc_bridge.has_method("bind_to_system"):
			_npc_bridge.call("bind_to_system", self)


func get_config() -> MotherCareConfigScript:
	if config == null or not (config is MotherCareConfigScript):
		config = MotherCareConfigScript.new()
	return config as MotherCareConfigScript


func is_curfew_active() -> bool:
	return curfew_active


func is_curfew_hour(hour: float) -> bool:
	return get_config().is_curfew_hour(hour)


func is_late_night_drowsy_hour(hour: float) -> bool:
	return get_config().is_late_night_drowsy_hour(hour)


func is_player_in_bedroom(player: Node2D = null, door_x_override: float = NAN) -> bool:
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	if resolved_player == null:
		return false
	var cfg := get_config()
	var scene_path := get_current_scene_path()
	if not scene_path.is_empty() and scene_path != cfg.home_scene_path:
		return false
	var door_x := cfg.bedroom_door_x if is_nan(door_x_override) else door_x_override
	if cfg.bedroom_is_negative_x:
		return resolved_player.global_position.x < door_x
	return resolved_player.global_position.x > door_x


func should_lock_bedroom_door(player_inside_bedroom: bool) -> bool:
	return curfew_active and player_inside_bedroom


func is_sprint_chase_active() -> bool:
	return (
		is_searching
		and (_search_reached_max_anxiety or anxiety >= get_config().chase_run_anxiety_threshold - 0.01)
		and not is_player_hidden_from_mom()
	)


func is_piggyback_active() -> bool:
	return piggyback_active


func get_piggyback_phase() -> StringName:
	return _piggyback_phase


func get_piggyback_mode() -> StringName:
	return _piggyback_mode


## True while the player is inside a hiding spot (bush, box, canopy) and Mom did not see them dive in.
func is_player_hidden_from_mom() -> bool:
	return _player_hiding_raw and not _hide_spotted


## True when Mom watched the player dive into the current hiding spot.
func was_hide_spotted() -> bool:
	return _player_hiding_raw and _hide_spotted


func get_last_seen_player_position() -> Vector2:
	if _has_last_seen_position:
		return _last_seen_player_position
	var player := _find_live_player()
	return player.global_position if player != null else Vector2.ZERO


## Raw check: is the player currently in a hiding spot (regardless of whether Mom saw it)?
func is_player_hiding(player: Node2D = null) -> bool:
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	if resolved_player == null:
		return false
	if resolved_player.has_method("is_hidden_from_monsters"):
		return bool(resolved_player.call("is_hidden_from_monsters"))
	return bool(resolved_player.get_meta(&"hidden_from_monsters", false))


## Tracks the player diving into / leaving hiding spots and whether Mom saw it.
func update_hide_tracking(player: Node2D = null, live_mom: Node2D = null) -> void:
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var hiding := is_player_hiding(resolved_player)
	if hiding and not _player_hiding_raw:
		_player_hiding_raw = true
		_lost_track_elapsed = 0.0
		_hidden_search_elapsed = 0.0
		_last_seen_player_position = resolved_player.global_position
		_has_last_seen_position = true
		_hide_spotted = _did_mom_see_player_hide(resolved_player, live_mom)
		player_hide_state_changed.emit(is_player_hidden_from_mom(), _hide_spotted, _last_seen_player_position)
		if is_searching and not _is_applying_save_data:
			if _hide_spotted:
				_emit_care_notice(
					&"hide_spotted",
					"Mom saw you duck in!",
					"No use hiding — she's coming over.",
					Color(0.84, 0.30, 0.30, 1.0)
				)
			else:
				_emit_care_notice(
					&"hide_unseen",
					"Out of sight",
					"Mom lost sight of you. Stay still...",
					Color(0.45, 0.64, 0.45, 1.0)
				)
	elif not hiding and _player_hiding_raw:
		_player_hiding_raw = false
		_hide_spotted = false
		_lost_track_elapsed = 0.0
		_hidden_search_elapsed = 0.0
		if resolved_player != null:
			_last_seen_player_position = resolved_player.global_position
		_has_last_seen_position = resolved_player != null
		player_hide_state_changed.emit(false, false, _last_seen_player_position)


func is_clone_covering_home(hour_override: float = -1.0) -> bool:
	var clone_sys := get_node_or_null(PLAYER_CLONE_PATH)
	if clone_sys == null or not clone_sys.has_method("is_clone_covering_home"):
		return false
	return bool(clone_sys.call("is_clone_covering_home", "", hour_override))


func is_player_in_mom_relax_radius() -> bool:
	var cfg := get_config()
	var clone_allowed := not curfew_active or cfg.clone_fools_mom_past_curfew
	var valid_refs: Array[WeakRef] = []
	var inside := false
	for ref in _relax_radius_moms:
		if ref == null:
			continue
		var mom := ref.get_ref() as Node2D
		if mom != null and is_instance_valid(mom) and mom.is_inside_tree() and not mom.is_queued_for_deletion():
			valid_refs.append(ref)
			var area := mom.get_node_or_null("MomRelaxRadius")
			if area == null:
				inside = true
			elif area.has_method("has_real_player_inside") and bool(area.call("has_real_player_inside")):
				inside = true
			elif clone_allowed and area.has_method("has_clone_inside") and bool(area.call("has_clone_inside")):
				inside = true
	_relax_radius_moms = valid_refs
	if inside:
		return true
	var live_mom: Node2D = _npc_bridge.call("find_live_mom") as Node2D if _npc_bridge != null and _npc_bridge.has_method("find_live_mom") else null
	if live_mom != null:
		var radius_area := live_mom.get_node_or_null("MomRelaxRadius")
		if radius_area != null:
			if radius_area.has_method("has_real_player_inside") and bool(radius_area.call("has_real_player_inside")):
				return true
			if clone_allowed and radius_area.has_method("has_clone_inside") and bool(radius_area.call("has_clone_inside")):
				return true
	return false


func notify_player_entered_mom_relax_radius(mom: Node2D, _player: Node2D = null) -> void:
	if mom != null and is_instance_valid(mom):
		var already_tracked := false
		for ref in _relax_radius_moms:
			if ref != null and ref.get_ref() == mom:
				already_tracked = true
				break
		if not already_tracked:
			_relax_radius_moms.append(weakref(mom))

	var cfg := get_config()
	var is_clone_actor := _player != null and is_instance_valid(_player) and _player.is_in_group("player_clone")
	if is_clone_actor and curfew_active and not cfg.clone_fools_mom_past_curfew:
		return
	var wt := _get_world_time_snapshot()
	var hour := float(wt.get("time_of_day_hours", 6.0))
	var past_first_warning := curfew_active and cfg.is_curfew_first_warning_hour(hour) and not is_player_in_bedroom(_player)
	if not is_searching and not past_first_warning and anxiety > cfg.min_anxiety:
		set_anxiety(anxiety - maxf(cfg.relax_radius_enter_calm_amount, 0.0), current_zone_id)


func notify_player_exited_mom_relax_radius(mom: Node2D, _player: Node2D = null) -> void:
	var remaining: Array[WeakRef] = []
	for ref in _relax_radius_moms:
		if ref == null:
			continue
		var tracked := ref.get_ref() as Node2D
		if tracked != null and is_instance_valid(tracked) and tracked != mom:
			remaining.append(ref)
	_relax_radius_moms = remaining


func get_anxiety() -> float:
	return anxiety


func get_anxiety_tier() -> StringName:
	return current_tier


func get_current_zone_id() -> StringName:
	return current_zone_id


func get_current_scene_path() -> String:
	if not is_inside_tree():
		return ""
	var current_scene := get_tree().current_scene
	if current_scene != null and not current_scene.scene_file_path.is_empty():
		return current_scene.scene_file_path
	var locations := get_node_or_null("/root/NpcLocations")
	if locations != null and locations.has_method("get_current_scene_path"):
		var loc_path := String(locations.call("get_current_scene_path")).strip_edges()
		if not loc_path.is_empty():
			return loc_path
	return ""


func get_curfew_night_key(day: int = -1, hour: float = -1.0) -> int:
	var resolved_day := day
	var resolved_hour := hour
	if resolved_day < 0 or resolved_hour < 0.0:
		var wt_snapshot := _get_world_time_snapshot()
		if resolved_day < 0:
			resolved_day = int(wt_snapshot.get("day", 0))
		if resolved_hour < 0.0:
			resolved_hour = float(wt_snapshot.get("time_of_day_hours", 6.0))
	var cfg := get_config()
	var normalized := fposmod(resolved_hour, 24.0)
	if cfg.curfew_start_hour > cfg.curfew_end_hour and normalized < fposmod(cfg.curfew_end_hour, 24.0):
		return maxi(resolved_day - 1, 0)
	return maxi(resolved_day, 0)


func resolve_effective_zone(
	scene_path: String = "",
	scene_node: Node = null,
	player: Node2D = null
) -> StringName:
	var cfg := get_config()
	var resolved_path := scene_path if not scene_path.is_empty() else get_current_scene_path()
	var resolved_scene := scene_node if scene_node != null else (get_tree().current_scene if is_inside_tree() else null)
	var base_zone := cfg.resolve_zone_for_scene(resolved_path, resolved_scene)
	if base_zone == MotherCareConfigScript.ZONE_HOME:
		return base_zone
	if combat_danger_remaining_seconds > 0.0:
		return MotherCareConfigScript.ZONE_DANGER
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	if resolved_player != null and _has_nearby_hostile_enemy(resolved_player):
		return MotherCareConfigScript.ZONE_DANGER
	return base_zone


func compute_anxiety_rate_per_game_hour(
	zone_id: StringName,
	hour: float,
	near_mom: bool = false
) -> float:
	var cfg := get_config()
	if near_mom:
		return cfg.near_mom_calm_rate_per_game_hour
	var base_rate := cfg.get_zone_base_rate(zone_id)
	if base_rate > 0.0:
		return base_rate * cfg.get_time_multiplier(hour, zone_id)
	return base_rate


func step_simulation(
	delta_seconds: float,
	game_hours_override: float = -1.0,
	scene_path_override: String = "",
	hour_override: float = -1.0,
	allow_auto_interrupts: bool = true
) -> Dictionary:
	var cfg := get_config()
	var safe_delta := maxf(delta_seconds, 0.0)
	var scene_path := scene_path_override.strip_edges() if not scene_path_override.strip_edges().is_empty() else get_current_scene_path()
	if _is_excluded_scene(scene_path):
		return get_snapshot()

	var wt_snapshot := _get_world_time_snapshot()
	var hour := fposmod(hour_override, 24.0) if hour_override >= 0.0 else float(wt_snapshot.get("time_of_day_hours", 6.0))
	var day := int(wt_snapshot.get("day", 0))
	var total_hours := float(wt_snapshot.get("total_hours", float(day) * 24.0 + hour))
	var game_hours := game_hours_override if game_hours_override >= 0.0 else _real_seconds_to_game_hours(safe_delta)

	_evaluate_curfew_state(day, hour, true, allow_auto_interrupts)

	var night_key := get_curfew_night_key(day, hour)
	_sync_curfew_catch_night(night_key)

	var player := _find_live_player()
	var scene_node := get_tree().current_scene if is_inside_tree() and scene_path_override.is_empty() else null
	var effective_zone := resolve_effective_zone(scene_path, scene_node, player)
	current_zone_id = effective_zone

	var live_mom: Node2D = _npc_bridge.call("find_live_mom") as Node2D if _npc_bridge != null and _npc_bridge.has_method("find_live_mom") else null
	update_hide_tracking(player, live_mom)
	var hidden_from_mom := is_player_hidden_from_mom()
	var in_relax_radius := is_player_in_mom_relax_radius() and not hidden_from_mom
	var near_mom := in_relax_radius or (not hidden_from_mom and _is_player_near_mom(player, live_mom, cfg.near_mom_distance))
	var in_bedroom := is_player_in_bedroom(player)
	var past_first_warning_hour := curfew_active and cfg.is_curfew_first_warning_hour(hour)
	var past_second_catch_hour := curfew_active and cfg.is_late_night_drowsy_hour(hour)
	var clone_covering_home := is_clone_covering_home(hour)

	# During late-night curfew sweeps (23:00+) or an active search chase, Mom does not
	# passively calm down just from crossing near_mom_distance (220px) before catching the player.
	var rate := compute_anxiety_rate_per_game_hour(effective_zone, hour, near_mom and not is_searching and not past_first_warning_hour)
	if clone_covering_home and not past_first_warning_hour:
		rate = minf(rate, cfg.clone_cover_calm_rate_per_game_hour)
	if past_first_warning_hour and not in_bedroom and rate < 0.0:
		rate = cfg.get_zone_base_rate(MotherCareConfigScript.ZONE_VILLAGE_SAFE) * cfg.get_time_multiplier(hour, MotherCareConfigScript.ZONE_VILLAGE_SAFE)

	var anxiety_delta := rate * game_hours if not is_zero_approx(game_hours) else 0.0
	if in_relax_radius and not is_searching and not past_first_warning_hour:
		anxiety_delta -= maxf(cfg.relax_radius_calm_per_real_second, 0.0) * safe_delta
	if not is_zero_approx(anxiety_delta):
		set_anxiety(anxiety + anxiety_delta, effective_zone, scene_path, total_hours)
	if is_searching and anxiety >= cfg.chase_run_anxiety_threshold - 0.01:
		_search_reached_max_anxiety = true

	# Around 23:00 (1st catch) and 23:30 (2nd catch), Mom actively comes looking if player is still out of bed.
	if (
		allow_auto_interrupts
		and curfew_active
		and not in_bedroom
		and not _is_player_sleeping()
		and not _is_dialogue_active()
		and not _auto_sleep_in_progress
		and not is_searching
		and (search_cooldown_until_total_hours < 0.0 or total_hours >= search_cooldown_until_total_hours)
	):
		if past_second_catch_hour and curfew_catch_count >= 1 and sleep_required_triggered_night_key != night_key:
			set_anxiety(cfg.max_anxiety, effective_zone, scene_path, total_hours)
			if not is_searching:
				request_mom_search(scene_path)
		elif past_first_warning_hour and curfew_catch_count == 0:
			if anxiety < cfg.searching_threshold:
				set_anxiety(cfg.searching_threshold, effective_zone, scene_path, total_hours)
			if not is_searching:
				request_mom_search(scene_path)

	if allow_auto_interrupts and bedtime_reminder_pending:
		if (
			bedtime_reminder_spoken_day != night_key
			and not _is_dialogue_active()
			and not _is_player_sleeping()
			and (effective_zone == MotherCareConfigScript.ZONE_HOME or near_mom)
		):
			if is_searching:
				resolve_mom_search(&"curfew_bedtime_reminder", true, false)
			trigger_bedtime_reminder_dialogue(player)

	if is_searching and hidden_from_mom:
		_tick_hidden_search(safe_delta, live_mom)
	elif is_searching:
		if live_mom != null and player != null and _is_player_near_mom(player, live_mom, cfg.search_reunion_distance):
			if not _is_player_sleeping() and not _is_dialogue_active():
				handle_mom_search_reunion(player, live_mom, hour)
		elif (effective_zone == MotherCareConfigScript.ZONE_HOME or clone_covering_home) and (in_bedroom or not past_first_warning_hour) and anxiety < cfg.worried_threshold:
			resolve_mom_search(&"clone_covered_home" if clone_covering_home and effective_zone != MotherCareConfigScript.ZONE_HOME else &"returned_home", false)
		elif (
			not scene_path.is_empty()
			and scene_path != search_target_scene
			and (effective_zone != MotherCareConfigScript.ZONE_HOME or (past_first_warning_hour and not in_bedroom))
		):
			request_mom_search(scene_path)

	_evaluate_drowsiness(safe_delta, day, hour, player, allow_auto_interrupts)
	return get_snapshot()


func set_anxiety(
	next_value: float,
	zone_id: StringName = &"",
	target_scene_override: String = "",
	total_hours_override: float = -1.0
) -> void:
	var cfg := get_config()
	var previous_anxiety := anxiety
	var clamped := clampf(next_value, cfg.min_anxiety, cfg.max_anxiety)
	if zone_id != &"":
		current_zone_id = zone_id
	anxiety = clamped

	var changed := not is_equal_approx(anxiety, previous_anxiety)
	if changed:
		anxiety_changed.emit(anxiety, previous_anxiety, current_zone_id)

	var previous_tier := current_tier
	var next_tier := cfg.compute_tier(anxiety, previous_tier)
	if next_tier != previous_tier:
		current_tier = next_tier
		anxiety_tier_changed.emit(current_tier, previous_tier, anxiety)
		if not _is_applying_save_data:
			_emit_tier_transition_notice(current_tier, previous_tier)

	if not _is_applying_save_data and is_searching and anxiety >= cfg.chase_run_anxiety_threshold - 0.01:
		_search_reached_max_anxiety = true

	if not _is_applying_save_data and current_tier == MotherCareConfigScript.TIER_SEARCHING and not is_searching:
		var total_hours := total_hours_override if total_hours_override >= 0.0 else float(_get_world_time_snapshot().get("total_hours", 0.0))
		var at_max_chase := anxiety >= cfg.chase_run_anxiety_threshold - 0.01 and current_zone_id != MotherCareConfigScript.ZONE_HOME
		var in_lost_track_cooldown := _lost_track_cooldown_until_total_hours >= 0.0 and total_hours < _lost_track_cooldown_until_total_hours
		if not in_lost_track_cooldown and (at_max_chase or search_cooldown_until_total_hours < 0.0 or total_hours >= search_cooldown_until_total_hours):
			var target_scene := target_scene_override.strip_edges() if not target_scene_override.strip_edges().is_empty() else get_current_scene_path()
			request_mom_search(target_scene)


func request_mom_search(target_scene_path: String = "") -> bool:
	var resolved_target := target_scene_path.strip_edges() if not target_scene_path.strip_edges().is_empty() else get_current_scene_path()
	if _is_excluded_scene(resolved_target):
		return false
	is_searching = true
	if anxiety >= get_config().chase_run_anxiety_threshold - 0.01:
		_search_reached_max_anxiety = true
	search_target_scene = resolved_target
	mom_search_requested.emit(search_target_scene, anxiety)
	return true


func resolve_mom_search(
	reason: StringName = &"calmed",
	apply_calm_target: bool = true,
	emit_relief_notice: bool = true,
	cooldown_override_hours: float = -1.0
) -> bool:
	var was_searching := is_searching
	var cfg := get_config()
	is_searching = false
	_search_reached_max_anxiety = false
	search_target_scene = ""
	var total_hours := float(_get_world_time_snapshot().get("total_hours", 0.0))
	var cooldown_hours := cooldown_override_hours if cooldown_override_hours >= 0.0 else cfg.search_cooldown_game_hours
	search_cooldown_until_total_hours = total_hours + maxf(cooldown_hours, 0.0)
	if apply_calm_target and anxiety > cfg.search_reunion_target_anxiety:
		set_anxiety(cfg.search_reunion_target_anxiety, current_zone_id)
	if was_searching:
		mom_search_resolved.emit(reason, anxiety)
		if emit_relief_notice and not _is_applying_save_data:
			_emit_care_notice(
				&"search_resolved",
				"Mom is relieved",
				"Seeing you safe puts her mind at ease.",
				Color(0.42, 0.68, 0.44, 1.0)
			)
	return was_searching


func handle_mom_search_reunion(
	player: Node2D = null,
	_mom: Node2D = null,
	hour_override: float = -1.0
) -> Dictionary:
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var cfg := get_config()
	var wt := _get_world_time_snapshot()
	var hour := fposmod(hour_override, 24.0) if hour_override >= 0.0 else float(wt.get("time_of_day_hours", 6.0))
	var night_key := get_curfew_night_key(int(wt.get("day", 0)), hour)
	_sync_curfew_catch_night(night_key)

	var hit_max_anxiety := _search_reached_max_anxiety or anxiety >= cfg.chase_run_anxiety_threshold - 0.01
	var hit_piggyback_anxiety := (
		hit_max_anxiety
		or anxiety >= cfg.piggyback_anxiety_threshold - 0.01
	)

	if curfew_active and curfew_catch_count >= 1 and (cfg.is_late_night_drowsy_hour(hour) or hit_max_anxiety or anxiety >= cfg.max_anxiety - 0.01):
		return trigger_curfew_second_catch(resolved_player)

	if curfew_active and cfg.is_curfew_first_warning_hour(hour) and curfew_catch_count == 0:
		return trigger_curfew_first_warning(resolved_player)

	if curfew_active:
		if bedtime_reminder_spoken_day != night_key or bedtime_reminder_pending:
			var bedtime_result := trigger_bedtime_reminder_dialogue(resolved_player)
			resolve_mom_search(&"curfew_bedtime_reminder", true, false)
			return bedtime_result
		if curfew_catch_count == 0:
			return trigger_curfew_first_warning(resolved_player)

	var scene_now := get_current_scene_path()
	var outside_home := (
		not scene_now.is_empty()
		and scene_now != cfg.home_scene_path
		and resolve_effective_zone(scene_now, null, resolved_player) != MotherCareConfigScript.ZONE_HOME
	)
	var should_piggyback_home := (
		cfg.piggyback_on_max_anxiety_enabled
		and outside_home
		and hit_piggyback_anxiety
		and not piggyback_active
		and not _auto_sleep_in_progress
	)

	var dialogue_result: Dictionary = {"accepted": false, "reason": "no_dialogue"}
	var checkin_def := cfg.search_checkin_dialogue as DialogueDefinition
	if checkin_def != null and not _is_dialogue_active():
		if should_piggyback_home:
			_pending_piggyback_after_dialogue = true
			_cancel_mom_pending_scheduled_travel("mother_care_piggyback_pending")
		dialogue_result = _open_modal_dialogue(checkin_def, resolved_player)
		if should_piggyback_home and not bool(dialogue_result.get("accepted", false)):
			_pending_piggyback_after_dialogue = false
			call_deferred("start_piggyback_home", resolved_player, _mom, PIGGYBACK_MODE_NON_CURFEW)
	elif should_piggyback_home:
		call_deferred("start_piggyback_home", resolved_player, _mom, PIGGYBACK_MODE_NON_CURFEW)
	resolve_mom_search(&"reunion_checkin", true)
	return dialogue_result


func trigger_curfew_first_warning(player: Node2D = null) -> Dictionary:
	var cfg := get_config()
	var wt := _get_world_time_snapshot()
	var hour := float(wt.get("time_of_day_hours", 23.0))
	var night_key := get_curfew_night_key(int(wt.get("day", 0)), hour)
	curfew_catch_night_key = night_key
	curfew_catch_count = 1
	drowsiness_elapsed_seconds = 0.0

	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var dialogue_result: Dictionary = {"accepted": false, "reason": "warning_dialogue_missing"}
	var warning_def := cfg.curfew_first_warning_dialogue as DialogueDefinition
	if warning_def != null and not _is_dialogue_active():
		dialogue_result = _open_modal_dialogue(warning_def, resolved_player)

	resolve_mom_search(
		&"curfew_first_warning",
		false,
		false,
		cfg.curfew_warning_cooldown_game_hours
	)
	set_anxiety(cfg.curfew_warning_post_anxiety, current_zone_id)
	curfew_warning_triggered.emit(curfew_catch_count, get_snapshot())
	_emit_care_notice(
		&"curfew_warning_1",
		"Mom's Final Warning",
		"Go to sleep! She won't tell you again.",
		Color(0.92, 0.42, 0.24, 1.0)
	)
	return dialogue_result


func trigger_curfew_second_catch(player: Node2D = null) -> Dictionary:
	var cfg := get_config()
	var wt := _get_world_time_snapshot()
	var hour := float(wt.get("time_of_day_hours", 23.5))
	var night_key := get_curfew_night_key(int(wt.get("day", 0)), hour)
	curfew_catch_night_key = night_key
	curfew_catch_count = maxi(curfew_catch_count, 1) + 1
	sleep_required_triggered_night_key = night_key
	drowsiness_elapsed_seconds = 0.0
	last_curfew_teleport_completed = false

	resolve_mom_search(&"curfew_second_catch", false, false, cfg.search_cooldown_game_hours)
	var snapshot := get_snapshot()
	curfew_warning_triggered.emit(curfew_catch_count, snapshot)
	sleep_required_triggered.emit(&"curfew_second_catch", snapshot)
	_emit_care_notice(
		&"curfew_catch_2",
		"Caught Past Curfew!",
		"Mom sends you straight to your room to sleep.",
		Color(0.86, 0.26, 0.28, 1.0)
	)

	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var catch_def := cfg.curfew_second_catch_dialogue as DialogueDefinition
	if catch_def != null and not _is_dialogue_active():
		_pending_sleep_transition_after_dialogue = true
		_pending_teleport_to_room_sleep = true
		var result := _open_modal_dialogue(catch_def, resolved_player)
		if not bool(result.get("accepted", false)):
			_pending_sleep_transition_after_dialogue = false
			call_deferred("_guide_or_transition_player_to_sleep", true)
		return result

	_pending_teleport_to_room_sleep = true
	call_deferred("_guide_or_transition_player_to_sleep", true)
	return {"accepted": true, "reason": "teleport_sleep_queued"}


func notify_talked_with_mom() -> void:
	var cfg := get_config()
	if is_searching:
		resolve_mom_search(&"talked_with_mom", true)
		return
	set_anxiety(anxiety - maxf(cfg.talk_with_mom_calm_amount, 0.0), current_zone_id)


func notify_player_slept() -> void:
	var cfg := get_config()
	drowsiness_elapsed_seconds = 0.0
	combat_danger_remaining_seconds = 0.0
	curfew_catch_count = 0
	bedtime_reminder_pending = false
	_pending_sleep_transition_after_dialogue = false
	_pending_teleport_to_room_sleep = false
	_pending_bedroom_sleep_on_scene_load = false
	if is_searching:
		resolve_mom_search(&"player_slept", false)
	set_anxiety(cfg.sleep_reset_anxiety, MotherCareConfigScript.ZONE_HOME)
	_sync_curfew_from_world_time(true, false)


func notify_combat_danger(duration_override: float = -1.0) -> void:
	var cfg := get_config()
	var duration := duration_override if duration_override >= 0.0 else cfg.combat_danger_duration_seconds
	combat_danger_remaining_seconds = maxf(combat_danger_remaining_seconds, duration)


func trigger_bedtime_reminder_dialogue(player: Node2D = null) -> Dictionary:
	var cfg := get_config()
	var wt := _get_world_time_snapshot()
	var night_key := get_curfew_night_key(int(wt.get("day", 0)), float(wt.get("time_of_day_hours", 22.0)))
	bedtime_reminder_pending = false
	bedtime_reminder_spoken_day = night_key
	var reminder_def := cfg.bedtime_reminder_dialogue as DialogueDefinition
	if reminder_def == null:
		return {"accepted": false, "reason": "bedtime_dialogue_missing"}
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	return _open_modal_dialogue(reminder_def, resolved_player)


func trigger_curfew_door_blocked_dialogue(player: Node2D = null) -> Dictionary:
	var cfg := get_config()
	var blocked_def := cfg.curfew_door_blocked_dialogue as DialogueDefinition
	if blocked_def == null:
		return {"accepted": false, "reason": "curfew_door_dialogue_missing"}
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	return _open_modal_dialogue(blocked_def, resolved_player)


func trigger_sleep_required(reason: StringName = &"late_night_drowsiness", player: Node2D = null) -> Dictionary:
	var wt := _get_world_time_snapshot()
	var night_key := get_curfew_night_key(int(wt.get("day", 0)), float(wt.get("time_of_day_hours", 23.5)))
	sleep_required_triggered_night_key = night_key
	drowsiness_elapsed_seconds = 0.0

	var snapshot := get_snapshot()
	sleep_required_triggered.emit(reason, snapshot)
	_emit_care_notice(
		&"sleep_required",
		"Getting drowsy",
		"It's late—head to bed and sleep until morning.",
		Color(0.56, 0.64, 0.94, 1.0)
	)

	var cfg := get_config()
	var drowsy_def := cfg.late_night_drowsy_dialogue as DialogueDefinition
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	if drowsy_def != null and not _is_dialogue_active():
		_pending_sleep_transition_after_dialogue = true
		var result := _open_modal_dialogue(drowsy_def, resolved_player)
		if not bool(result.get("accepted", false)):
			_pending_sleep_transition_after_dialogue = false
			call_deferred("_guide_or_transition_player_to_sleep")
		return result

	call_deferred("_guide_or_transition_player_to_sleep")
	return {"accepted": true, "reason": "transition_queued"}


func get_snapshot() -> Dictionary:
	var cfg := get_config()
	var wt := _get_world_time_snapshot()
	var hour := float(wt.get("time_of_day_hours", 6.0))
	return {
		"anxiety": anxiety,
		"anxiety_ratio": clampf(
			(anxiety - cfg.min_anxiety) / maxf(cfg.max_anxiety - cfg.min_anxiety, 0.001),
			0.0,
			1.0
		),
		"tier": current_tier,
		"tier_rank": MotherCareConfigScript.get_tier_rank(current_tier),
		"zone_id": current_zone_id,
		"zone_label": cfg.get_zone_label(current_zone_id),
		"is_searching": is_searching,
		"sprint_chase_active": is_sprint_chase_active(),
		"piggyback_active": piggyback_active,
		"piggyback_mode": String(_piggyback_mode),
		"piggyback_phase": String(_piggyback_phase),
		"player_in_mom_relax_radius": is_player_in_mom_relax_radius(),
		"player_hidden_from_mom": is_player_hidden_from_mom(),
		"hide_spotted": was_hide_spotted(),
		"search_target_scene": search_target_scene,
		"curfew_active": curfew_active,
		"curfew_catch_count": curfew_catch_count,
		"curfew_catch_night_key": curfew_catch_night_key,
		"last_curfew_teleport_completed": last_curfew_teleport_completed,
		"bedtime_notice_shown_day": bedtime_notice_shown_day,
		"bedtime_reminder_pending": bedtime_reminder_pending,
		"bedtime_reminder_spoken_day": bedtime_reminder_spoken_day,
		"sleep_required_triggered_night_key": sleep_required_triggered_night_key,
		"drowsiness_elapsed_seconds": drowsiness_elapsed_seconds,
		"combat_danger_active": combat_danger_remaining_seconds > 0.0,
		"clone_covering_home": is_clone_covering_home(hour),
		"hour": hour,
		"day": int(wt.get("day", 0)),
		"scene_path": get_current_scene_path(),
		"excluded_scene": _is_excluded_scene(get_current_scene_path()),
	}


func reset_state(emit_signals: bool = true) -> void:
	var previous_anxiety := anxiety
	var previous_tier := current_tier
	var previous_curfew := curfew_active

	anxiety = get_config().sleep_reset_anxiety
	current_tier = MotherCareConfigScript.TIER_CALM
	current_zone_id = MotherCareConfigScript.ZONE_HOME
	is_searching = false
	_search_reached_max_anxiety = false
	search_target_scene = ""
	search_cooldown_until_total_hours = -1.0
	curfew_active = false
	curfew_catch_count = 0
	curfew_catch_night_key = -1
	last_curfew_teleport_completed = false
	bedtime_notice_shown_day = -1
	bedtime_reminder_pending = false
	bedtime_reminder_spoken_day = -1
	sleep_required_triggered_night_key = -1
	drowsiness_elapsed_seconds = 0.0
	combat_danger_remaining_seconds = 0.0
	_active_dialogue_involves_mom = false
	_relax_radius_moms.clear()
	_reset_hide_tracking()
	_pending_sleep_transition_after_dialogue = false
	_pending_teleport_to_room_sleep = false
	_pending_bedroom_sleep_on_scene_load = false
	_auto_sleep_in_progress = false
	cancel_piggyback_home()
	_remove_sleep_fade_overlay()
	if _npc_bridge != null and _npc_bridge.has_method("reset_bridge_state"):
		_npc_bridge.call("reset_bridge_state")

	_sync_scene_context(false)
	var wt := _get_world_time_snapshot()
	curfew_active = get_config().is_curfew_hour(float(wt.get("time_of_day_hours", 6.0)))

	if emit_signals:
		if not is_equal_approx(anxiety, previous_anxiety):
			anxiety_changed.emit(anxiety, previous_anxiety, current_zone_id)
		if current_tier != previous_tier:
			anxiety_tier_changed.emit(current_tier, previous_tier, anxiety)
		if curfew_active != previous_curfew:
			curfew_state_changed.emit(curfew_active, get_snapshot())


func get_save_data() -> Dictionary:
	return {
		"anxiety": anxiety,
		"current_tier": String(current_tier),
		"current_zone_id": String(current_zone_id),
		"is_searching": is_searching,
		"sprint_chase_active": is_sprint_chase_active(),
		"piggyback_active": piggyback_active,
		"piggyback_mode": String(_piggyback_mode),
		"piggyback_phase": String(_piggyback_phase),
		"player_in_mom_relax_radius": is_player_in_mom_relax_radius(),
		"search_target_scene": search_target_scene,
		"search_cooldown_until_total_hours": search_cooldown_until_total_hours,
		"curfew_active": curfew_active,
		"curfew_catch_count": curfew_catch_count,
		"curfew_catch_night_key": curfew_catch_night_key,
		"bedtime_notice_shown_day": bedtime_notice_shown_day,
		"bedtime_reminder_pending": bedtime_reminder_pending,
		"bedtime_reminder_spoken_day": bedtime_reminder_spoken_day,
		"sleep_required_triggered_night_key": sleep_required_triggered_night_key,
		"drowsiness_elapsed_seconds": drowsiness_elapsed_seconds,
	}


func apply_save_data(data: Dictionary) -> void:
	if data.is_empty():
		reset_state(true)
		return

	_is_applying_save_data = true
	var previous_anxiety := anxiety
	var previous_tier := current_tier
	var previous_curfew := curfew_active
	var cfg := get_config()

	anxiety = clampf(float(data.get("anxiety", 0.0)), cfg.min_anxiety, cfg.max_anxiety)
	var saved_tier_text := String(data.get("current_tier", "")).strip_edges()
	var saved_tier := StringName(saved_tier_text)
	if saved_tier in [
		MotherCareConfigScript.TIER_CALM,
		MotherCareConfigScript.TIER_CONCERNED,
		MotherCareConfigScript.TIER_WORRIED,
		MotherCareConfigScript.TIER_SEARCHING,
	]:
		current_tier = saved_tier
	else:
		current_tier = cfg.compute_tier(anxiety)

	var saved_zone := StringName(String(data.get("current_zone_id", "")).strip_edges())
	if saved_zone != &"":
		current_zone_id = saved_zone
	is_searching = bool(data.get("is_searching", false))
	_search_reached_max_anxiety = is_searching and anxiety >= cfg.chase_run_anxiety_threshold - 0.01
	search_target_scene = String(data.get("search_target_scene", "")).strip_edges()
	search_cooldown_until_total_hours = float(data.get("search_cooldown_until_total_hours", -1.0))

	if data.has("curfew_active"):
		curfew_active = bool(data.get("curfew_active", false))
	else:
		var wt := _get_world_time_snapshot()
		curfew_active = cfg.is_curfew_hour(float(wt.get("time_of_day_hours", 6.0)))

	bedtime_notice_shown_day = int(data.get("bedtime_notice_shown_day", -1))
	curfew_catch_count = maxi(int(data.get("curfew_catch_count", 0)), 0)
	curfew_catch_night_key = int(data.get("curfew_catch_night_key", -1))
	bedtime_reminder_pending = bool(data.get("bedtime_reminder_pending", false))
	bedtime_reminder_spoken_day = int(data.get("bedtime_reminder_spoken_day", -1))
	sleep_required_triggered_night_key = int(data.get("sleep_required_triggered_night_key", -1))
	drowsiness_elapsed_seconds = maxf(float(data.get("drowsiness_elapsed_seconds", 0.0)), 0.0)
	combat_danger_remaining_seconds = 0.0
	_reset_hide_tracking()
	_pending_sleep_transition_after_dialogue = false
	_pending_teleport_to_room_sleep = false
	_pending_bedroom_sleep_on_scene_load = false
	_auto_sleep_in_progress = false
	cancel_piggyback_home()
	_is_applying_save_data = false

	if not is_equal_approx(anxiety, previous_anxiety):
		anxiety_changed.emit(anxiety, previous_anxiety, current_zone_id)
	if current_tier != previous_tier:
		anxiety_tier_changed.emit(current_tier, previous_tier, anxiety)
	if curfew_active != previous_curfew:
		curfew_state_changed.emit(curfew_active, get_snapshot())


func _ensure_npc_bridge() -> void:
	if _npc_bridge != null and is_instance_valid(_npc_bridge):
		return
	var existing := get_node_or_null("MotherCareNpcBridge")
	if existing != null:
		_npc_bridge = existing
	else:
		_npc_bridge = MotherCareNpcBridgeScript.new()
		_npc_bridge.name = "MotherCareNpcBridge"
		add_child(_npc_bridge)
	if _npc_bridge.has_method("bind_to_system"):
		_npc_bridge.call("bind_to_system", self)


func _connect_external_systems() -> void:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	if world_time != null:
		var hour_cb := Callable(self, "_on_world_time_hour_changed")
		if world_time.has_signal(&"hour_changed") and not world_time.is_connected(&"hour_changed", hour_cb):
			world_time.connect(&"hour_changed", hour_cb)
		var time_cb := Callable(self, "_on_world_time_changed")
		if world_time.has_signal(&"time_changed") and not world_time.is_connected(&"time_changed", time_cb):
			world_time.connect(&"time_changed", time_cb)
		var day_cb := Callable(self, "_on_world_time_day_changed")
		if world_time.has_signal(&"day_changed") and not world_time.is_connected(&"day_changed", day_cb):
			world_time.connect(&"day_changed", day_cb)

	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader != null:
		var load_cb := Callable(self, "_on_scene_load_finished")
		if scene_loader.has_signal(&"scene_load_finished") and not scene_loader.is_connected(&"scene_load_finished", load_cb):
			scene_loader.connect(&"scene_load_finished", load_cb)

	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	if dialogue != null:
		var start_cb := Callable(self, "_on_dialogue_session_started")
		if dialogue.has_signal(&"dialogue_session_started") and not dialogue.is_connected(&"dialogue_session_started", start_cb):
			dialogue.connect(&"dialogue_session_started", start_cb)
		var node_cb := Callable(self, "_on_dialogue_node_started")
		if dialogue.has_signal(&"dialogue_node_started") and not dialogue.is_connected(&"dialogue_node_started", node_cb):
			dialogue.connect(&"dialogue_node_started", node_cb)
		var finish_cb := Callable(self, "_on_dialogue_session_finished")
		if dialogue.has_signal(&"dialogue_session_finished") and not dialogue.is_connected(&"dialogue_session_finished", finish_cb):
			dialogue.connect(&"dialogue_session_finished", finish_cb)

	var damage_events := get_node_or_null(DAMAGE_EVENTS_PATH)
	if damage_events != null:
		var dmg_cb := Callable(self, "_on_damage_dealt")
		if damage_events.has_signal(&"damage_dealt") and not damage_events.is_connected(&"damage_dealt", dmg_cb):
			damage_events.connect(&"damage_dealt", dmg_cb)

	var clone_sys := get_node_or_null(PLAYER_CLONE_PATH)
	if clone_sys != null:
		var clone_cb := Callable(self, "_on_clone_dismissed")
		if clone_sys.has_signal(&"clone_dismissed") and not clone_sys.is_connected(&"clone_dismissed", clone_cb):
			clone_sys.connect(&"clone_dismissed", clone_cb)


func _disconnect_external_systems() -> void:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	if world_time != null:
		for pair in [
			[&"hour_changed", "_on_world_time_hour_changed"],
			[&"time_changed", "_on_world_time_changed"],
			[&"day_changed", "_on_world_time_day_changed"],
		]:
			var cb := Callable(self, pair[1])
			if world_time.has_signal(pair[0]) and world_time.is_connected(pair[0], cb):
				world_time.disconnect(pair[0], cb)

	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader != null:
		var load_cb := Callable(self, "_on_scene_load_finished")
		if scene_loader.has_signal(&"scene_load_finished") and scene_loader.is_connected(&"scene_load_finished", load_cb):
			scene_loader.disconnect(&"scene_load_finished", load_cb)

	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	if dialogue != null:
		for pair in [
			[&"dialogue_session_started", "_on_dialogue_session_started"],
			[&"dialogue_node_started", "_on_dialogue_node_started"],
			[&"dialogue_session_finished", "_on_dialogue_session_finished"],
		]:
			var cb := Callable(self, pair[1])
			if dialogue.has_signal(pair[0]) and dialogue.is_connected(pair[0], cb):
				dialogue.disconnect(pair[0], cb)

	var damage_events := get_node_or_null(DAMAGE_EVENTS_PATH)
	if damage_events != null:
		var dmg_cb := Callable(self, "_on_damage_dealt")
		if damage_events.has_signal(&"damage_dealt") and damage_events.is_connected(&"damage_dealt", dmg_cb):
			damage_events.disconnect(&"damage_dealt", dmg_cb)

	var clone_sys := get_node_or_null(PLAYER_CLONE_PATH)
	if clone_sys != null:
		var clone_cb := Callable(self, "_on_clone_dismissed")
		if clone_sys.has_signal(&"clone_dismissed") and clone_sys.is_connected(&"clone_dismissed", clone_cb):
			clone_sys.disconnect(&"clone_dismissed", clone_cb)


func _on_clone_dismissed(reason: StringName, _snapshot: Dictionary) -> void:
	if _is_applying_save_data or reason == &"reset" or reason == &"repositioned":
		return
	if reason == &"defeated" and not bool(_snapshot.get("was_covering_home", false)):
		return
	var scene_path := get_current_scene_path()
	if _is_excluded_scene(scene_path):
		return
	var zone_now := resolve_effective_zone(scene_path)
	if zone_now == MotherCareConfigScript.ZONE_HOME:
		return
	var cfg := get_config()
	var bump := maxf(cfg.clone_expired_outside_worry_bump, 0.0)
	if bump > 0.0:
		set_anxiety(anxiety + bump, zone_now, scene_path)
	var heading := (
		"Your clone shattered!"
		if reason == &"defeated"
		else ("Your clone dispersed!" if reason == &"expired" else "Clone dismissed!")
	)
	var detail := "Mom noticed you're not at home—her worry is rising."
	_emit_care_notice(
		&"clone_dispersed",
		heading,
		detail,
		Color(0.90, 0.50, 0.24, 1.0)
	)


func _on_world_time_hour_changed(_hour: int, snapshot: Dictionary) -> void:
	var day := int(snapshot.get("day", 0))
	var hour_value := float(snapshot.get("time_of_day_hours", float(_hour)))
	_evaluate_curfew_state(day, hour_value, true, false)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	var day := int(snapshot.get("day", 0))
	var hour_value := float(snapshot.get("time_of_day_hours", 6.0))
	_evaluate_curfew_state(day, hour_value, true, false)


func _on_world_time_day_changed(day: int, snapshot: Dictionary) -> void:
	var hour_value := float(snapshot.get("time_of_day_hours", 6.0))
	_evaluate_curfew_state(day, hour_value, true, false)


func _on_scene_load_finished(success: bool, scene_path: String) -> void:
	if not success:
		_pending_bedroom_sleep_on_scene_load = false
		_pending_teleport_to_room_sleep = false
		if _pending_piggyback_home_arrival or piggyback_active:
			cancel_piggyback_home()
		return
	_on_active_scene_changed(scene_path)
	if _pending_piggyback_home_arrival and (
		_pending_piggyback_arrival_scene.is_empty()
		or scene_path == _pending_piggyback_arrival_scene
	):
		_pending_piggyback_home_arrival = false
		_pending_piggyback_arrival_scene = ""
		call_deferred("_complete_piggyback_arrival_after_scene_load")
		return
	if _pending_bedroom_sleep_on_scene_load and scene_path == get_config().home_scene_path:
		var use_teleport_beat := _pending_teleport_to_room_sleep
		_pending_bedroom_sleep_on_scene_load = false
		_pending_teleport_to_room_sleep = false
		call_deferred("_complete_forced_overnight_sleep", use_teleport_beat)


func _on_active_scene_changed(next_scene_path: String) -> void:
	last_scene_path = next_scene_path
	_scene_settle_elapsed = 0.0
	_scene_settle_frames = 0
	_sync_scene_context(true)


func _sync_scene_context(update_search_route: bool) -> void:
	var scene_path := get_current_scene_path()
	last_scene_path = scene_path
	if _is_excluded_scene(scene_path):
		return
	current_zone_id = resolve_effective_zone(scene_path)
	if (
		update_search_route
		and is_searching
		and not scene_path.is_empty()
		and scene_path != search_target_scene
		and current_zone_id != MotherCareConfigScript.ZONE_HOME
	):
		request_mom_search(scene_path)


func _sync_curfew_from_world_time(emit_changes: bool, allow_modal_reminder: bool) -> void:
	var wt := _get_world_time_snapshot()
	_evaluate_curfew_state(
		int(wt.get("day", 0)),
		float(wt.get("time_of_day_hours", 6.0)),
		emit_changes,
		allow_modal_reminder
	)


func _evaluate_curfew_state(
	day: int,
	hour: float,
	emit_changes: bool,
	allow_modal_reminder: bool
) -> void:
	var cfg := get_config()
	var should_be_active := cfg.is_curfew_hour(hour)
	var night_key := get_curfew_night_key(day, hour)

	if should_be_active != curfew_active:
		curfew_active = should_be_active
		if curfew_active:
			if bedtime_notice_shown_day != night_key:
				bedtime_notice_shown_day = night_key
				bedtime_reminder_pending = true
				if emit_changes and not _is_applying_save_data and not _is_excluded_scene(get_current_scene_path()):
					var at_home := current_zone_id == MotherCareConfigScript.ZONE_HOME
					var detail := (
						"Mom turned in for the night. Head to your bedroom and sleep until 06:00."
						if at_home
						else "It's 22:00—Mom is turning in. Head home to your bedroom before you get too tired."
					)
					_emit_care_notice(
						&"curfew_started",
						"Bedtime Curfew · 22:00",
						detail,
						Color(0.58, 0.66, 0.94, 1.0)
					)
		else:
			bedtime_reminder_pending = false
			drowsiness_elapsed_seconds = 0.0
			curfew_catch_count = 0
		if emit_changes:
			curfew_state_changed.emit(curfew_active, get_snapshot())

	if (
		curfew_active
		and allow_modal_reminder
		and bedtime_reminder_pending
		and bedtime_reminder_spoken_day != night_key
		and not _is_excluded_scene(get_current_scene_path())
		and not _is_dialogue_active()
		and not _is_player_sleeping()
	):
		var player := _find_live_player()
		var live_mom: Node2D = _npc_bridge.call("find_live_mom") as Node2D if _npc_bridge != null and _npc_bridge.has_method("find_live_mom") else null
		var near_mom := _is_player_near_mom(player, live_mom, cfg.near_mom_distance)
		if current_zone_id == MotherCareConfigScript.ZONE_HOME or near_mom:
			trigger_bedtime_reminder_dialogue(player)


func _evaluate_drowsiness(
	delta_seconds: float,
	day: int,
	hour: float,
	player: Node2D,
	allow_trigger: bool
) -> void:
	var cfg := get_config()
	if not curfew_active or not cfg.is_late_night_drowsy_hour(hour):
		drowsiness_elapsed_seconds = 0.0
		return
	if _auto_sleep_in_progress or _is_player_sleeping() or _is_dialogue_active():
		return

	var night_key := get_curfew_night_key(day, hour)
	if sleep_required_triggered_night_key == night_key:
		return

	if not allow_trigger:
		return

	drowsiness_elapsed_seconds += maxf(delta_seconds, 0.0)
	if drowsiness_elapsed_seconds >= maxf(cfg.drowsiness_grace_seconds, 0.0):
		if curfew_catch_count >= 1:
			trigger_curfew_second_catch(player)
		else:
			trigger_sleep_required(&"late_night_drowsiness", player)


func _sync_curfew_catch_night(night_key: int) -> void:
	if curfew_catch_night_key != night_key:
		curfew_catch_night_key = night_key
		curfew_catch_count = 0


func _on_dialogue_session_started(_session_id: StringName, dialogue_id: StringName) -> void:
	_active_dialogue_involves_mom = false
	if dialogue_id in [
		DIALOGUE_ID_SEARCH_CHECKIN,
		DIALOGUE_ID_BEDTIME_REMINDER,
		DIALOGUE_ID_CURFEW_DOOR_BLOCKED,
		DIALOGUE_ID_LATE_NIGHT_SLEEP,
		DIALOGUE_ID_CURFEW_WARNING_1,
		DIALOGUE_ID_CURFEW_CATCH_2,
	]:
		return
	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	if dialogue != null:
		var npc = dialogue.get("current_npc")
		if npc != null and _is_mom_node(npc):
			_active_dialogue_involves_mom = true


func _on_dialogue_node_started(
	_session_id: StringName,
	dialogue_id: StringName,
	_node_id: StringName,
	speaker_id: StringName
) -> void:
	if dialogue_id in [
		DIALOGUE_ID_SEARCH_CHECKIN,
		DIALOGUE_ID_BEDTIME_REMINDER,
		DIALOGUE_ID_CURFEW_DOOR_BLOCKED,
		DIALOGUE_ID_LATE_NIGHT_SLEEP,
		DIALOGUE_ID_CURFEW_WARNING_1,
		DIALOGUE_ID_CURFEW_CATCH_2,
	]:
		return
	if speaker_id == get_config().mom_npc_id:
		_active_dialogue_involves_mom = true


func _on_dialogue_session_finished(result: Dictionary) -> void:
	var dialogue_id := StringName(String(result.get("dialogue_id", "")))
	var involved_mom := _active_dialogue_involves_mom
	_active_dialogue_involves_mom = false

	if dialogue_id == DIALOGUE_ID_CURFEW_CATCH_2 and _pending_sleep_transition_after_dialogue:
		_pending_sleep_transition_after_dialogue = false
		call_deferred("_guide_or_transition_player_to_sleep", true)
		return

	if dialogue_id == DIALOGUE_ID_LATE_NIGHT_SLEEP and _pending_sleep_transition_after_dialogue:
		_pending_sleep_transition_after_dialogue = false
		call_deferred("_guide_or_transition_player_to_sleep", false)
		return

	if dialogue_id == DIALOGUE_ID_SEARCH_CHECKIN:
		if is_searching:
			resolve_mom_search(&"reunion_checkin", true)
		if _pending_piggyback_after_dialogue:
			_pending_piggyback_after_dialogue = false
			call_deferred("start_piggyback_home")
		return

	if involved_mom and bool(result.get("completed", false)):
		notify_talked_with_mom()


func _on_damage_dealt(_amount: float, attacker: Node, target: Node) -> void:
	if _is_excluded_scene(get_current_scene_path()):
		return
	var involves_player := (
		(attacker != null and is_instance_valid(attacker) and attacker.is_in_group("player"))
		or (target != null and is_instance_valid(target) and target.is_in_group("player"))
	)
	if involves_player:
		notify_combat_danger()


func _guide_or_transition_player_to_sleep(teleport_before_fade: bool = false) -> void:
	if _auto_sleep_in_progress:
		return
	var cfg := get_config()
	if teleport_before_fade and cfg.piggyback_on_curfew_enabled and not piggyback_active:
		if start_piggyback_home(null, null, PIGGYBACK_MODE_CURFEW):
			_pending_teleport_to_room_sleep = false
			return
	var current_path := get_current_scene_path()
	if current_path == cfg.home_scene_path or current_path.is_empty():
		_pending_teleport_to_room_sleep = false
		_complete_forced_overnight_sleep(teleport_before_fade)
		return

	_pending_bedroom_sleep_on_scene_load = true
	_pending_teleport_to_room_sleep = teleport_before_fade
	var player := _find_live_player()
	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader != null:
		var transition_reason := &"mother_care_curfew_teleport" if teleport_before_fade else &"mother_care_sleep"
		if player != null and scene_loader.has_method("request_player_scene_transition"):
			var req = scene_loader.call(
				"request_player_scene_transition",
				player,
				cfg.home_scene_path,
				cfg.bedroom_spawn_id,
				transition_reason
			)
			if req is Dictionary and bool(req.get("accepted", false)):
				return
		if scene_loader.has_method("change_scene") and bool(scene_loader.call("change_scene", cfg.home_scene_path)):
			return

	_pending_bedroom_sleep_on_scene_load = false
	_pending_teleport_to_room_sleep = false
	_complete_forced_overnight_sleep(teleport_before_fade)


func _complete_forced_overnight_sleep(teleport_before_fade: bool = false) -> void:
	if _auto_sleep_in_progress:
		return
	_auto_sleep_in_progress = true
	if is_inside_tree():
		await get_tree().process_frame
	var cfg := get_config()
	var headless := DisplayServer.get_name() == "headless"
	var fade_out_duration := 0.0 if headless else 0.45
	var fade_in_duration := 0.0 if headless else 0.55

	# When Mom catches the player a 2nd time around 23:30:
	# teleport visibly into their bedroom FIRST, hold a brief beat, THEN fade out to sleep.
	if teleport_before_fade:
		_teleport_player_to_bedroom_bed()
		last_curfew_teleport_completed = true
		var beat := 0.0 if headless else maxf(cfg.teleport_sleep_beat_seconds, 0.0)
		if beat > 0.0 and is_inside_tree():
			await get_tree().create_timer(beat).timeout

	if fade_out_duration > 0.0:
		await _fade_sleep_overlay(1.0, fade_out_duration)

	if not teleport_before_fade:
		_teleport_player_to_bedroom_bed()

	_apply_forced_overnight_sleep_skip()

	if fade_in_duration > 0.0:
		await get_tree().process_frame
		await _fade_sleep_overlay(0.0, fade_in_duration)
	_remove_sleep_fade_overlay()
	_auto_sleep_in_progress = false


func _apply_forced_overnight_sleep_skip() -> void:
	var player := _find_live_player()
	var sleep_skip := _compute_morning_sleep_skip()
	var sleep_spot := _find_player_sleep_spot()
	if sleep_spot != null and sleep_spot.has_method("apply_overnight_sleep_skip"):
		sleep_spot.call("apply_overnight_sleep_skip", player, sleep_skip)
	else:
		var skipped_hours := float(sleep_skip.get("skipped_game_hours", 0.0))
		if player != null and is_instance_valid(player):
			if skipped_hours > 0.0 and player.has_method("apply_hunger_delta"):
				var hunger_rate_var = player.get("hunger_growth_per_game_hour")
				if hunger_rate_var != null:
					player.call("apply_hunger_delta", float(hunger_rate_var) * skipped_hours)
			if player.has_method("apply_sleep_need_delta"):
				player.call("apply_sleep_need_delta", -100.0)
			if player.has_method("restore_full_health"):
				player.call("restore_full_health")
		if skipped_hours > 0.0:
			overnight_sleep_skip_requested.emit(
				float(sleep_skip.get("start_total_hours", 0.0)),
				float(sleep_skip.get("end_total_hours", 0.0)),
				skipped_hours
			)
		_advance_world_time_to_morning_unlock(sleep_skip)
	notify_player_slept()


func _teleport_player_to_bedroom_bed() -> void:
	var player := _find_live_player()
	if player == null or not is_instance_valid(player):
		return
	var sleep_spot := _find_player_sleep_spot()
	if sleep_spot != null:
		player.global_position = sleep_spot.global_position
	else:
		player.global_position = Vector2(-916.0, 368.0)
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.reset_smoothing()
	var current_scene := get_tree().current_scene if is_inside_tree() else null
	if current_scene != null:
		var room_anim := current_scene.get_node_or_null("RoomVisibilityAnimation") as AnimationPlayer
		if room_anim != null and room_anim.has_animation(&"bedroom"):
			room_anim.play(&"bedroom")


func _compute_morning_sleep_skip() -> Dictionary:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	if world_time == null or not world_time.has_method("get_total_hours"):
		return {
			"start_total_hours": 0.0,
			"end_total_hours": 0.0,
			"skipped_game_hours": 0.0,
		}
	var cfg := get_config()
	var start_total := float(world_time.call("get_total_hours"))
	var current_day := int(floor(start_total / 24.0))
	var wake_hour := fposmod(cfg.curfew_end_hour, 24.0)
	var candidate_same_day := float(current_day) * 24.0 + wake_hour
	var target_total := candidate_same_day if candidate_same_day > start_total else float(current_day + 1) * 24.0 + wake_hour
	return {
		"start_total_hours": start_total,
		"end_total_hours": target_total,
		"skipped_game_hours": maxf(target_total - start_total, 0.0),
	}


func _advance_world_time_to_morning_unlock(sleep_skip_override: Dictionary = {}) -> void:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	if world_time == null or not world_time.has_method("set_total_hours"):
		return
	var sleep_skip := sleep_skip_override if not sleep_skip_override.is_empty() else _compute_morning_sleep_skip()
	var target_total := float(sleep_skip.get("end_total_hours", 0.0))
	if target_total > 0.0:
		world_time.call("set_total_hours", target_total)


func _open_modal_dialogue(definition: DialogueDefinition, player: Node2D = null) -> Dictionary:
	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	if dialogue == null or not dialogue.has_method("begin_modal_dialogue"):
		return {"accepted": false, "reason": "dialogue_controller_missing"}
	var speaker_names := {
		"mom": _get_mom_display_name(),
		"player": "You",
	}
	var result: Dictionary = dialogue.call(
		"begin_modal_dialogue",
		self,
		definition,
		speaker_names,
		player
	)
	if not bool(result.get("accepted", false)) and player != null:
		# Fallback without player control claim if player is mid-air/locked in a test harness.
		result = dialogue.call(
			"begin_modal_dialogue",
			self,
			definition,
			speaker_names,
			null
		)
	return result


func _emit_tier_transition_notice(next_tier: StringName, previous_tier: StringName) -> void:
	var next_rank := MotherCareConfigScript.get_tier_rank(next_tier)
	var prev_rank := MotherCareConfigScript.get_tier_rank(previous_tier)
	if next_rank <= prev_rank:
		return
	match next_tier:
		MotherCareConfigScript.TIER_CONCERNED:
			_emit_care_notice(
				&"tier_concerned",
				"Mom is checking the time",
				"She'll feel better if you stop by home soon.",
				Color(0.88, 0.68, 0.30, 1.0)
			)
		MotherCareConfigScript.TIER_WORRIED:
			_emit_care_notice(
				&"tier_worried",
				"Mom is worried",
				"You've been away a while—check in with her soon.",
				Color(0.84, 0.44, 0.26, 1.0)
			)
		MotherCareConfigScript.TIER_SEARCHING:
			_emit_care_notice(
				&"tier_searching",
				"Mom is looking for you",
				"She's set out to make sure you're safe.",
				Color(0.78, 0.30, 0.28, 1.0)
			)


func _emit_care_notice(kind: StringName, heading: String, detail: String, accent_color: Color) -> void:
	if _is_applying_save_data or _is_save_load_in_progress():
		return
	care_notice_requested.emit({
		"kind": kind,
		"heading": heading,
		"detail": detail,
		"accent_color": accent_color,
		"tier": current_tier,
		"curfew_active": curfew_active,
	})


func _is_save_load_in_progress() -> bool:
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system == null:
		return false
	var pending = save_system.get("pending_save_data")
	return pending is Dictionary and not pending.is_empty()


func _reset_hide_tracking() -> void:
	_player_hiding_raw = false
	_hide_spotted = false
	_has_last_seen_position = false
	_last_seen_player_position = Vector2.ZERO
	_lost_track_elapsed = 0.0
	_hidden_search_elapsed = 0.0
	_lost_track_cooldown_until_total_hours = -1.0


func _did_mom_see_player_hide(player: Node2D, live_mom: Node2D) -> bool:
	if player == null or live_mom == null or not is_instance_valid(live_mom):
		return false
	var current_state = player.get("current_state")
	if current_state != null and current_state.has_method("get_active_hidden_spot"):
		var active_spot = current_state.call("get_active_hidden_spot")
		if (
			active_spot != null
			and is_instance_valid(active_spot)
			and active_spot.has_method("breaks_line_of_sight_on_enter")
			and bool(active_spot.call("breaks_line_of_sight_on_enter"))
		):
			return false
	var to_player := player.global_position - live_mom.global_position
	if to_player.length() > maxf(get_config().hide_spotted_distance, 0.0):
		return false
	var mom_vx := 0.0
	if live_mom is CharacterBody2D:
		mom_vx = (live_mom as CharacterBody2D).velocity.x
	# Standing still she's looking around; moving, she only sees what's in front of her.
	if absf(mom_vx) < 12.0:
		return true
	return signf(mom_vx) == signf(to_player.x) or is_zero_approx(to_player.x)


func _tick_hidden_search(delta: float, live_mom: Node2D) -> void:
	var cfg := get_config()
	_hidden_search_elapsed += maxf(delta, 0.0)
	if live_mom != null and is_instance_valid(live_mom):
		var last_seen := get_last_seen_player_position()
		if absf(live_mom.global_position.x - last_seen.x) <= maxf(cfg.hide_search_radius, 0.0):
			_lost_track_elapsed += maxf(delta, 0.0)
	var lose_after := maxf(cfg.hide_lose_track_seconds, 0.1)
	# Safety net: if Mom can't reach the spot (blocked, still travelling), she still gives up eventually.
	if _lost_track_elapsed >= lose_after or _hidden_search_elapsed >= lose_after * 3.0:
		_handle_mom_lost_track()


func _handle_mom_lost_track() -> void:
	var cfg := get_config()
	var last_seen := get_last_seen_player_position()
	_lost_track_elapsed = 0.0
	_hidden_search_elapsed = 0.0
	resolve_mom_search(&"lost_track", false, false, cfg.hide_lost_track_cooldown_game_hours)
	_lost_track_cooldown_until_total_hours = search_cooldown_until_total_hours
	mom_lost_track_of_player.emit(last_seen)
	if not _is_applying_save_data:
		_emit_care_notice(
			&"lost_track",
			"Mom lost track of you",
			"She gave up for now... she'll be back, even more worried.",
			Color(0.86, 0.44, 0.25, 1.0)
		)


func _is_player_near_mom(player: Node2D, live_mom: Node2D, max_distance: float) -> bool:
	if player == null or live_mom == null or not is_instance_valid(player) or not is_instance_valid(live_mom):
		return false
	return player.global_position.distance_to(live_mom.global_position) <= maxf(max_distance, 0.0)


func _has_nearby_hostile_enemy(player: Node2D) -> bool:
	if not is_inside_tree() or player == null or not is_instance_valid(player):
		return false
	var radius := get_config().hostile_enemy_proximity_distance
	if radius <= 0.0:
		return false
	for candidate in get_tree().get_nodes_in_group("attack_target"):
		if not (candidate is Node2D) or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if candidate == player or candidate.is_in_group("player") or candidate.is_in_group("npc") or candidate.is_in_group("training_dummy"):
			continue
		var enemy := candidate as Node2D
		if not enemy.visible:
			continue
		var dead_flag = enemy.get("dead")
		if dead_flag is bool and dead_flag:
			continue
		if player.global_position.distance_to(enemy.global_position) <= radius:
			return true
	return false


func _is_excluded_scene(scene_path: String) -> bool:
	return get_config().is_scene_excluded(scene_path)


func _is_world_clock_advancing() -> bool:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	if world_time == null or not world_time.has_method("is_clock_advancing"):
		return true
	return bool(world_time.call("is_clock_advancing"))


func _real_seconds_to_game_hours(real_seconds: float) -> float:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	var seconds_per_day := 1800.0
	if world_time != null:
		var value = world_time.get("real_seconds_per_day")
		if value != null and float(value) > 0.0:
			seconds_per_day = float(value)
	return (maxf(real_seconds, 0.0) / seconds_per_day) * 24.0


func _get_world_time_snapshot() -> Dictionary:
	var world_time := get_node_or_null(WORLD_TIME_PATH)
	if world_time != null and world_time.has_method("get_snapshot"):
		var snapshot = world_time.call("get_snapshot")
		if snapshot is Dictionary:
			return snapshot
	return {
		"day": 0,
		"time_of_day_hours": 6.0,
		"total_hours": 6.0,
	}


func _find_live_player() -> Node2D:
	if not is_inside_tree():
		return null
	for candidate in get_tree().get_nodes_in_group("player"):
		if candidate is Node2D and is_instance_valid(candidate) and not candidate.is_queued_for_deletion():
			return candidate as Node2D
	return null


func _find_player_sleep_spot() -> Node2D:
	if not is_inside_tree():
		return null
	for candidate in get_tree().get_nodes_in_group("player_sleep_spot"):
		if candidate is Node2D and is_instance_valid(candidate):
			return candidate as Node2D
	return null


func _is_player_sleeping() -> bool:
	if not is_inside_tree():
		return false
	for spot in get_tree().get_nodes_in_group("player_sleep_spot"):
		if spot != null and is_instance_valid(spot) and spot.has_method("is_player_sleeping"):
			if bool(spot.call("is_player_sleeping")):
				return true
	return false


func _is_dialogue_active() -> bool:
	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	return dialogue != null and dialogue.has_method("is_dialogue_active") and bool(dialogue.call("is_dialogue_active"))


func _is_first_breakfast_active() -> bool:
	if not is_inside_tree():
		return false
	var current_scene := get_tree().current_scene
	if current_scene == null:
		return false
	var first_breakfast := current_scene.get_node_or_null("FirstBreakfast")
	if first_breakfast != null and first_breakfast.has_method("is_quest_active"):
		return bool(first_breakfast.call("is_quest_active"))
	return false


func _is_mom_node(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var mom_id := String(get_config().mom_npc_id).to_lower()
	if node.has_method("get_npc_location_id"):
		if String(node.call("get_npc_location_id")).to_lower() == mom_id:
			return true
	return node.name.to_lower().find(mom_id) != -1


func _get_mom_display_name() -> String:
	var profile = get_config().mom_profile
	if profile != null:
		var display = profile.get("display_name")
		if display != null and not String(display).strip_edges().is_empty():
			return String(display)
	return "Mom"


func _fade_sleep_overlay(target_alpha: float, duration: float) -> void:
	if not is_inside_tree():
		return
	if _sleep_fade_rect == null or not is_instance_valid(_sleep_fade_rect):
		_sleep_fade_layer = CanvasLayer.new()
		_sleep_fade_layer.name = "MotherCareSleepFadeLayer"
		_sleep_fade_layer.layer = SLEEP_FADE_CANVAS_LAYER
		get_tree().root.add_child(_sleep_fade_layer)

		_sleep_fade_rect = ColorRect.new()
		_sleep_fade_rect.name = "MotherCareSleepFade"
		_sleep_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sleep_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sleep_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
		_sleep_fade_layer.add_child(_sleep_fade_rect)

	var target_color := Color(0.0, 0.0, 0.0, clampf(target_alpha, 0.0, 1.0))
	if duration <= 0.0:
		_sleep_fade_rect.color = target_color
		return
	var tween := create_tween()
	tween.tween_property(_sleep_fade_rect, "color", target_color, duration)
	await tween.finished


func _remove_sleep_fade_overlay() -> void:
	if _sleep_fade_layer != null and is_instance_valid(_sleep_fade_layer):
		_sleep_fade_layer.queue_free()
	_sleep_fade_layer = null
	_sleep_fade_rect = null


func start_piggyback_home(
	explicit_player: Node2D = null,
	explicit_mom: Node2D = null,
	mode: StringName = PIGGYBACK_MODE_NON_CURFEW
) -> bool:
	_pending_piggyback_after_dialogue = false
	if piggyback_active or _auto_sleep_in_progress:
		return false
	var cfg := get_config()
	var resolved_mode := mode if mode in [PIGGYBACK_MODE_NON_CURFEW, PIGGYBACK_MODE_CURFEW] else PIGGYBACK_MODE_NON_CURFEW
	if resolved_mode == PIGGYBACK_MODE_CURFEW:
		if not cfg.piggyback_on_curfew_enabled:
			return false
	else:
		if not cfg.piggyback_on_max_anxiety_enabled:
			return false

	var scene_path := get_current_scene_path()
	if scene_path.is_empty() or _is_excluded_scene(scene_path):
		return false
	if resolved_mode == PIGGYBACK_MODE_NON_CURFEW and scene_path == cfg.home_scene_path:
		return false

	var player := explicit_player if explicit_player != null and is_instance_valid(explicit_player) else _find_live_player()
	if player == null:
		return false
	var mom := explicit_mom if explicit_mom != null and is_instance_valid(explicit_mom) else (
		_npc_bridge.call("find_live_mom") as Node2D if _npc_bridge != null and _npc_bridge.has_method("find_live_mom") else null
	)
	if mom == null:
		# If Mom wasn't already live in this scene (e.g., Totem Curfew Catch 2 or Mom
		# departed during dialogue), place her beside the player so piggyback still plays.
		mom = _ensure_live_mom_at_scene_pos(scene_path, player.global_position + Vector2(36.0, 0.0))
	if mom == null:
		return false

	_cancel_mom_pending_scheduled_travel("mother_care_piggyback")
	if is_searching:
		resolve_mom_search(&"piggyback_home", resolved_mode != PIGGYBACK_MODE_CURFEW, false)

	_exit_player_hiding_if_needed(player)
	Rope.detach_all_from_body(player)
	Rope.detach_all_from_body(mom)

	piggyback_active = true
	_piggyback_mode = resolved_mode
	_piggyback_phase = &"carry_walk"
	_piggyback_transition_in_progress = false
	_pending_piggyback_home_arrival = false
	_pending_piggyback_arrival_scene = ""
	_piggyback_elapsed = 0.0
	_resolve_piggyback_walk_target(scene_path, mom, resolved_mode)
	_bind_piggyback_actors(player, mom, _piggyback_walk_direction)

	piggyback_home_started.emit(scene_path)
	if resolved_mode == PIGGYBACK_MODE_CURFEW:
		_emit_care_notice(
			&"piggyback_curfew",
			"Off to Bed",
			"Mom hoisted you onto her back — straight to bed!",
			Color(0.68, 0.50, 0.88, 1.0)
		)
	else:
		_emit_care_notice(
			&"piggyback_home",
			"Piggyback Home",
			"Mom hoisted you onto her back — she's taking you home!",
			Color(0.86, 0.56, 0.30, 1.0)
		)
	return true


func cancel_piggyback_home() -> void:
	_pending_piggyback_after_dialogue = false
	_pending_piggyback_home_arrival = false
	_pending_piggyback_arrival_scene = ""
	_piggyback_transition_in_progress = false
	if not piggyback_active and _piggyback_player_claim_token == 0 and _piggyback_mom_claim_token == 0 and _piggyback_saved_player_state.is_empty():
		_piggyback_phase = &""
		_piggyback_mode = &""
		return
	_unbind_piggyback_actors(false)
	piggyback_active = false
	_piggyback_phase = &""
	_piggyback_mode = &""
	_piggyback_elapsed = 0.0
	_piggyback_has_target_x = false
	_remove_sleep_fade_overlay()


func finish_piggyback_home() -> void:
	if not piggyback_active:
		return
	if _piggyback_mode == PIGGYBACK_MODE_CURFEW:
		_complete_piggyback_curfew_wakeup(true)
	else:
		_complete_piggyback_non_curfew_dropoff(true)


func _process_piggyback(delta: float) -> void:
	if _piggyback_phase == &"transitioning":
		return
	var cfg := get_config()
	var mom := _get_piggyback_mom()
	var player := _get_piggyback_player()
	if mom == null or player == null:
		cancel_piggyback_home()
		return

	# Keep the hidden player riding at Mom's position so Player/Camera2D follows Mom seamlessly,
	# including while smoothly fading out to black.
	player.global_position = mom.global_position
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO

	_sync_piggyback_mom_motion(mom, _piggyback_walk_direction * maxf(cfg.piggyback_walk_speed, 60.0))

	if _piggyback_phase == &"fading_out" or _piggyback_transition_in_progress:
		return

	_piggyback_elapsed += maxf(delta, 0.0)
	var walk_duration := maxf(
		cfg.piggyback_curfew_walk_seconds if _piggyback_mode == PIGGYBACK_MODE_CURFEW else cfg.piggyback_outside_walk_seconds,
		0.25
	)
	var min_visible_walk := minf(0.8, walk_duration)
	var reached_target := (
		_piggyback_has_target_x
		and _piggyback_elapsed >= min_visible_walk
		and absf(mom.global_position.x - _piggyback_target_x) <= 40.0
	)
	if reached_target or _piggyback_elapsed >= walk_duration:
		_begin_piggyback_fadeout_and_handoff()


func _begin_piggyback_fadeout_and_handoff() -> void:
	if _piggyback_transition_in_progress or not piggyback_active:
		return
	_piggyback_transition_in_progress = true
	_piggyback_phase = &"fading_out"
	var cfg := get_config()
	var headless := DisplayServer.get_name() == "headless"
	var fade_out_duration := 0.0 if headless else 0.45

	if fade_out_duration > 0.0:
		await _fade_sleep_overlay(1.0, fade_out_duration)

	if not piggyback_active:
		_remove_sleep_fade_overlay()
		return

	_piggyback_phase = &"transitioning"
	var player := _get_piggyback_player()
	var mom := _get_piggyback_mom()
	var mom_pos_before := mom.global_position if mom != null else Vector2.ZERO

	# Freeze Mom in place while keeping BOTH Mom and Player claimed behind the black screen.
	if mom != null:
		var mom_machine := mom.get_node_or_null("NpcStateMachine")
		if mom_machine != null:
			var hold_state := mom_machine.get_node_or_null("ScriptedHold")
			if hold_state != null:
				hold_state.set("scripted_velocity_x", 0.0)
		if mom is CharacterBody2D:
			(mom as CharacterBody2D).velocity.x = 0.0

	var is_curfew_mode := _piggyback_mode == PIGGYBACK_MODE_CURFEW
	var dest_scene := _resolve_curfew_wake_scene_path() if is_curfew_mode else _resolve_non_curfew_dropoff_scene_path()
	var dest_spawn_id := cfg.bedroom_spawn_id if is_curfew_mode else cfg.piggyback_dropoff_spawn_id
	var current_scene_path := get_current_scene_path()

	# Fast path: already in the destination scene (e.g. non-curfew catch in realtest1,
	# or curfew catch inside realhometest) — place behind the fade overlay and fade back in.
	if dest_scene.is_empty() or current_scene_path == dest_scene:
		if is_curfew_mode:
			await _complete_piggyback_curfew_wakeup(false)
		else:
			await _complete_piggyback_non_curfew_dropoff(false)
		return

	# Cross-scene transition: settle player onto floor behind the black fade while keeping
	# both Mom and Player claimed so no NPC social_ai can steal the claim before SceneLoader.
	if player != null and is_instance_valid(player):
		_restore_saved_piggyback_player_state(player, true)
		player.global_position = mom_pos_before
		if player is CharacterBody2D:
			(player as CharacterBody2D).velocity = Vector2.ZERO
	if is_inside_tree():
		await get_tree().physics_frame
		await get_tree().physics_frame

	if not piggyback_active:
		_remove_sleep_fade_overlay()
		return

	# On non-curfew return to house front, seed Mom's record into realtest1.
	# On curfew morning wake-up, leave Mom's record intact so unregister_npc preserves her
	# live social stats (sleep_need) for overnight sleep simulation.
	if not is_curfew_mode:
		_seed_mom_record_at_scene(dest_scene, _resolve_non_curfew_dropoff_position(null))

	_pending_piggyback_home_arrival = true
	_pending_piggyback_arrival_scene = dest_scene

	var gameplay_flow := get_node_or_null(GAMEPLAY_FLOW_PATH)
	if _piggyback_player_claim_token != 0 and gameplay_flow != null and gameplay_flow.has_method("release_player_control_claim"):
		gameplay_flow.call("release_player_control_claim", _piggyback_player_claim_token, self)
	_piggyback_player_claim_token = 0

	var transition_reason := &"mother_care_curfew_piggyback" if is_curfew_mode else &"mother_care_piggyback_home"
	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader != null:
		if player != null and is_instance_valid(player) and scene_loader.has_method("request_player_scene_transition"):
			var req = scene_loader.call(
				"request_player_scene_transition",
				player,
				dest_scene,
				dest_spawn_id,
				transition_reason
			)
			if req is Dictionary and bool(req.get("accepted", false)):
				return
		if scene_loader.has_method("change_scene") and bool(scene_loader.call("change_scene", dest_scene)):
			return

	# Fallback when running without SceneLoader:
	var err := get_tree().change_scene_to_file(dest_scene) if is_inside_tree() else ERR_UNAVAILABLE
	if err == OK:
		call_deferred("_complete_piggyback_arrival_after_scene_load")
		return

	cancel_piggyback_home()


func _complete_piggyback_arrival_after_scene_load() -> void:
	if not piggyback_active:
		_remove_sleep_fade_overlay()
		return
	if is_inside_tree():
		await get_tree().physics_frame
	if not piggyback_active:
		_remove_sleep_fade_overlay()
		return
	if _piggyback_mode == PIGGYBACK_MODE_CURFEW:
		await _complete_piggyback_curfew_wakeup(false)
	else:
		await _complete_piggyback_non_curfew_dropoff(false)


func _complete_piggyback_non_curfew_dropoff(skip_fade_in: bool) -> void:
	var cfg := get_config()
	var current_scene := get_tree().current_scene if is_inside_tree() else null
	var dest_scene := get_current_scene_path()
	if dest_scene.is_empty():
		dest_scene = _resolve_non_curfew_dropoff_scene_path()
	var dropoff_pos := _resolve_non_curfew_dropoff_position(current_scene)

	var player := _get_piggyback_player()
	if player == null:
		player = _find_live_player()
	var mom := _get_piggyback_mom()
	if mom == null:
		mom = _ensure_live_mom_at_scene_pos(dest_scene, dropoff_pos)

	_unbind_piggyback_actors(false, false)

	var player_pos := dropoff_pos
	if mom != null and is_instance_valid(mom):
		mom.global_position = dropoff_pos
		if mom is CharacterBody2D:
			(mom as CharacterBody2D).velocity = Vector2.ZERO
		var machine := mom.get_node_or_null("NpcStateMachine")
		var current_state = machine.get("current_state") if machine != null else null
		if machine != null and (current_state == null or String(current_state.name) != "Idle") and machine.has_method("request_state"):
			machine.call("request_state", &"Idle", null, "piggyback_dropoff", 40)
		var drop_offset_x := 30.0
		player_pos = Vector2(dropoff_pos.x + drop_offset_x, dropoff_pos.y)
		var mom_ctrl := mom.get_node_or_null("NpcAnimationController")
		if mom_ctrl != null and mom_ctrl.has_method("face_x_direction"):
			mom_ctrl.call("face_x_direction", signf(drop_offset_x))

	if player != null and is_instance_valid(player):
		player.visible = true
		player.set_physics_process(true)
		player.global_position = player_pos
		if player is CharacterBody2D:
			(player as CharacterBody2D).velocity = Vector2.ZERO
		var camera := player.get_node_or_null("Camera2D") as Camera2D
		if camera != null:
			camera.reset_smoothing()

	piggyback_active = false
	_piggyback_phase = &""
	_piggyback_mode = &""
	_piggyback_transition_in_progress = false
	_pending_piggyback_home_arrival = false
	_pending_piggyback_arrival_scene = ""
	_piggyback_elapsed = 0.0
	_piggyback_has_target_x = false

	set_anxiety(minf(anxiety, cfg.search_reunion_target_anxiety), resolve_effective_zone(dest_scene))
	piggyback_home_finished.emit(dest_scene)
	_emit_care_notice(
		&"piggyback_arrived_home",
		"Back by the House",
		"Mom set you down safely in front of the house.",
		Color(0.42, 0.68, 0.44, 1.0)
	)

	var headless := DisplayServer.get_name() == "headless"
	var fade_in_duration := 0.0 if (headless or skip_fade_in) else 0.4
	if fade_in_duration > 0.0 and is_inside_tree():
		await get_tree().process_frame
		await _fade_sleep_overlay(0.0, fade_in_duration)
	_remove_sleep_fade_overlay()


func _complete_piggyback_curfew_wakeup(skip_fade_in: bool) -> void:
	var cfg := get_config()
	_auto_sleep_in_progress = true
	var dest_scene := get_current_scene_path()
	if dest_scene.is_empty():
		dest_scene = _resolve_curfew_wake_scene_path()

	_unbind_piggyback_actors(false, false)

	var player := _find_live_player()
	if player != null and is_instance_valid(player):
		player.visible = true
		player.set_physics_process(true)
		if cfg.piggyback_curfew_use_custom_placement:
			player.global_position = cfg.piggyback_curfew_wake_position
			if player is CharacterBody2D:
				(player as CharacterBody2D).velocity = Vector2.ZERO
			var camera := player.get_node_or_null("Camera2D") as Camera2D
			if camera != null:
				camera.reset_smoothing()
			if dest_scene == cfg.home_scene_path and is_player_in_bedroom(player):
				var current_scene := get_tree().current_scene if is_inside_tree() else null
				if current_scene != null:
					var room_anim := current_scene.get_node_or_null("RoomVisibilityAnimation") as AnimationPlayer
					if room_anim != null and room_anim.has_animation(&"bedroom"):
						room_anim.play(&"bedroom")
		else:
			_teleport_player_to_bedroom_bed()

	last_curfew_teleport_completed = true

	piggyback_active = false
	_piggyback_phase = &""
	_piggyback_mode = &""
	_piggyback_transition_in_progress = false
	_pending_piggyback_home_arrival = false
	_pending_piggyback_arrival_scene = ""
	_piggyback_elapsed = 0.0
	_piggyback_has_target_x = false

	_apply_forced_overnight_sleep_skip()
	piggyback_home_finished.emit(dest_scene)

	var headless := DisplayServer.get_name() == "headless"
	var fade_in_duration := 0.0 if (headless or skip_fade_in) else 0.55
	if fade_in_duration > 0.0 and is_inside_tree():
		await get_tree().process_frame
		await _fade_sleep_overlay(0.0, fade_in_duration)
	_remove_sleep_fade_overlay()
	_auto_sleep_in_progress = false


func _bind_piggyback_actors(player: Node2D, mom: Node2D, walk_direction: float) -> void:
	_unbind_piggyback_actors(false)
	var cfg := get_config()
	_piggyback_player_ref = weakref(player)
	_piggyback_mom_ref = weakref(mom)

	var gameplay_flow := get_node_or_null(GAMEPLAY_FLOW_PATH)
	var player_grounded := not (player is CharacterBody2D) or (player as CharacterBody2D).is_on_floor()
	if player_grounded and gameplay_flow != null and gameplay_flow.has_method("acquire_player_control_claim"):
		_piggyback_player_claim_token = int(gameplay_flow.call(
			"acquire_player_control_claim",
			self,
			player,
			PIGGYBACK_CLAIM_REASON,
			&"ui_only"
		))
	if gameplay_flow != null and gameplay_flow.has_method("acquire_npc_control_claim"):
		_piggyback_mom_claim_token = int(gameplay_flow.call(
			"acquire_npc_control_claim",
			self,
			mom,
			PIGGYBACK_CLAIM_REASON,
			false
		))

	var saved: Dictionary = {
		"visible": player.visible,
		"physics_process": player.is_physics_processing(),
	}
	if player is CollisionObject2D:
		var col := player as CollisionObject2D
		saved["collision_layer"] = col.collision_layer
		saved["collision_mask"] = col.collision_mask
		col.collision_layer = 0
		col.collision_mask = 0
	var damage_area := player.get_node_or_null("Damage_Area") as Area2D
	if damage_area != null:
		saved["damage_monitoring"] = damage_area.monitoring
		saved["damage_monitorable"] = damage_area.monitorable
		damage_area.set_deferred("monitoring", false)
		damage_area.set_deferred("monitorable", false)
	_piggyback_saved_player_state = saved

	player.visible = false
	player.set_physics_process(false)
	player.global_position = mom.global_position
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO

	var anim_ctrl := mom.get_node_or_null("NpcAnimationController")
	if anim_ctrl != null and anim_ctrl.get("airborne_animation_enabled") != null:
		_piggyback_saved_mom_airborne_enabled = bool(anim_ctrl.get("airborne_animation_enabled"))
		_piggyback_has_saved_mom_airborne = true
		anim_ctrl.set("airborne_animation_enabled", false)

	var machine := mom.get_node_or_null("NpcStateMachine")
	if machine != null:
		var hold_state := machine.get_node_or_null("ScriptedHold")
		if hold_state != null:
			hold_state.set("use_fixed_animation", true)
			hold_state.set("scripted_velocity_x", walk_direction * maxf(cfg.piggyback_walk_speed, 60.0))
		if _piggyback_mom_claim_token != 0 and machine.has_method("request_scripted_state"):
			machine.call("request_scripted_state", _piggyback_mom_claim_token, &"ScriptedHold")
			if machine.has_method("set_scripted_hold_animation"):
				machine.call("set_scripted_hold_animation", _piggyback_mom_claim_token, PIGGYBACK_ANIMATION_NAME)
		if machine.has_method("play_fixed_animation"):
			machine.call("play_fixed_animation", PIGGYBACK_ANIMATION_NAME)
	_sync_piggyback_mom_motion(mom, walk_direction * maxf(cfg.piggyback_walk_speed, 60.0))


func _unbind_piggyback_actors(place_player_beside_mom: bool, keep_player_hidden: bool = false) -> void:
	var player := _get_piggyback_player()
	var mom := _get_piggyback_mom()
	var gameplay_flow := get_node_or_null(GAMEPLAY_FLOW_PATH)

	if mom != null:
		var machine := mom.get_node_or_null("NpcStateMachine")
		if machine != null:
			var hold_state := machine.get_node_or_null("ScriptedHold")
			if hold_state != null:
				hold_state.set("scripted_velocity_x", 0.0)
				hold_state.set("use_fixed_animation", false)
		if _piggyback_has_saved_mom_airborne:
			var anim_ctrl := mom.get_node_or_null("NpcAnimationController")
			if anim_ctrl != null and anim_ctrl.get("airborne_animation_enabled") != null:
				anim_ctrl.set("airborne_animation_enabled", _piggyback_saved_mom_airborne_enabled)
		if mom is CharacterBody2D:
			(mom as CharacterBody2D).velocity.x = 0.0
	_piggyback_has_saved_mom_airborne = false

	if _piggyback_mom_claim_token != 0 and gameplay_flow != null and gameplay_flow.has_method("release_npc_control_claim"):
		gameplay_flow.call("release_npc_control_claim", _piggyback_mom_claim_token, self)
	_piggyback_mom_claim_token = 0

	if mom != null and place_player_beside_mom:
		var machine := mom.get_node_or_null("NpcStateMachine")
		var current_state = machine.get("current_state") if machine != null else null
		if machine != null and (current_state == null or String(current_state.name) != "Idle") and machine.has_method("request_state"):
			machine.call("request_state", &"Idle", null, "piggyback_dropoff", 40)

	if player != null:
		_restore_saved_piggyback_player_state(player, keep_player_hidden)
		if place_player_beside_mom and mom != null:
			var drop_offset_x := -_piggyback_walk_direction * 26.0
			player.global_position = Vector2(mom.global_position.x + drop_offset_x, mom.global_position.y)
			if player is CharacterBody2D:
				(player as CharacterBody2D).velocity = Vector2.ZERO
			var mom_ctrl := mom.get_node_or_null("NpcAnimationController")
			if mom_ctrl != null and mom_ctrl.has_method("face_x_direction"):
				mom_ctrl.call("face_x_direction", signf(drop_offset_x))
	_piggyback_saved_player_state.clear()

	if _piggyback_player_claim_token != 0 and gameplay_flow != null and gameplay_flow.has_method("release_player_control_claim"):
		gameplay_flow.call("release_player_control_claim", _piggyback_player_claim_token, self)
	_piggyback_player_claim_token = 0

	_piggyback_player_ref = null
	_piggyback_mom_ref = null


func _restore_saved_piggyback_player_state(player: Node2D, keep_player_hidden: bool) -> void:
	if player == null or not is_instance_valid(player) or _piggyback_saved_player_state.is_empty():
		return
	player.visible = false if keep_player_hidden else bool(_piggyback_saved_player_state.get("visible", true))
	player.set_physics_process(bool(_piggyback_saved_player_state.get("physics_process", true)))
	if player is CollisionObject2D:
		var col := player as CollisionObject2D
		col.collision_layer = int(_piggyback_saved_player_state.get("collision_layer", col.collision_layer))
		col.collision_mask = int(_piggyback_saved_player_state.get("collision_mask", col.collision_mask))
	var damage_area := player.get_node_or_null("Damage_Area") as Area2D
	if damage_area != null:
		damage_area.set_deferred("monitoring", bool(_piggyback_saved_player_state.get("damage_monitoring", true)))
		damage_area.set_deferred("monitorable", bool(_piggyback_saved_player_state.get("damage_monitorable", true)))
	_piggyback_saved_player_state.clear()


func _sync_piggyback_mom_motion(mom: Node2D, velocity_x: float) -> void:
	if mom == null or not is_instance_valid(mom):
		return
	var machine := mom.get_node_or_null("NpcStateMachine")
	if machine != null:
		var hold_state := machine.get_node_or_null("ScriptedHold")
		if hold_state != null:
			hold_state.set("use_fixed_animation", true)
			hold_state.set("scripted_velocity_x", velocity_x)
	var anim_player := mom.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if anim_player != null and anim_player.current_animation != PIGGYBACK_ANIMATION_NAME and anim_player.has_animation(PIGGYBACK_ANIMATION_NAME):
		if machine != null and machine.has_method("play_fixed_animation"):
			machine.call("play_fixed_animation", PIGGYBACK_ANIMATION_NAME)
		else:
			anim_player.play(PIGGYBACK_ANIMATION_NAME)
	var anim_ctrl := mom.get_node_or_null("NpcAnimationController")
	if anim_ctrl != null and anim_ctrl.has_method("face_x_direction") and not is_zero_approx(velocity_x):
		anim_ctrl.call("face_x_direction", signf(velocity_x))


func _resolve_non_curfew_dropoff_scene_path() -> String:
	var cfg := get_config()
	var path := cfg.piggyback_dropoff_scene_path.strip_edges()
	return path if not path.is_empty() else "res://scenes/testscenes/realtest1.tscn"


func _resolve_curfew_wake_scene_path() -> String:
	var cfg := get_config()
	if cfg.piggyback_curfew_use_custom_placement:
		var custom_path := cfg.piggyback_curfew_wake_scene_path.strip_edges()
		if not custom_path.is_empty():
			return custom_path
	return cfg.home_scene_path


func _resolve_non_curfew_dropoff_position(scene_node: Node) -> Vector2:
	var cfg := get_config()
	if cfg.piggyback_use_custom_dropoff_placement:
		return cfg.piggyback_custom_dropoff_position
	if scene_node != null and is_instance_valid(scene_node):
		var home_door := scene_node.get_node_or_null("RealHomeDoor") as Node2D
		if home_door != null:
			return home_door.global_position
		var spawn_marker := scene_node.get_node_or_null("PlayerSpawnFromHome") as Node2D
		if spawn_marker != null:
			return Vector2(spawn_marker.global_position.x, 384.0)
	return cfg.piggyback_custom_dropoff_position


func _resolve_piggyback_walk_target(scene_path: String, mom: Node2D, mode: StringName) -> void:
	var cfg := get_config()
	_piggyback_has_target_x = false
	_piggyback_target_x = 0.0
	_piggyback_walk_direction = -1.0
	if not is_inside_tree() or mom == null:
		return

	# Curfew catch inside the house: carry player toward the bedroom door.
	if mode == PIGGYBACK_MODE_CURFEW and scene_path == cfg.home_scene_path:
		var dx_bed := cfg.bedroom_door_x - mom.global_position.x
		_piggyback_walk_direction = signf(dx_bed) if absf(dx_bed) > 8.0 else (-1.0 if cfg.bedroom_is_negative_x else 1.0)
		if absf(dx_bed) > 48.0:
			_piggyback_has_target_x = true
			_piggyback_target_x = cfg.bedroom_door_x
		return

	var next_scene_target := cfg.home_scene_path
	var routes := get_node_or_null(NPC_SCENE_ROUTES_PATH)
	if routes != null and routes.has_method("plan_route"):
		var plan: Dictionary = routes.call("plan_route", scene_path, cfg.home_scene_path, cfg.mom_npc_id)
		var scene_paths = plan.get("scene_paths", [])
		if (scene_paths is Array or scene_paths is PackedStringArray) and scene_paths.size() >= 2:
			next_scene_target = String(scene_paths[1]).strip_edges()

	var best_door: Node2D = null
	var best_dist := INF
	for candidate in get_tree().get_nodes_in_group("npc_travel_door"):
		if not (candidate is Node2D) or not is_instance_valid(candidate):
			continue
		var target_path := String(candidate.get("target_scene_path")).strip_edges()
		if target_path != next_scene_target and target_path != cfg.home_scene_path:
			continue
		var dist := absf((candidate as Node2D).global_position.x - mom.global_position.x)
		if dist < best_dist:
			best_dist = dist
			best_door = candidate as Node2D

	if best_door != null:
		var dx := best_door.global_position.x - mom.global_position.x
		if absf(dx) > 48.0:
			_piggyback_has_target_x = true
			_piggyback_target_x = best_door.global_position.x
			_piggyback_walk_direction = signf(dx)
		else:
			_piggyback_walk_direction = signf(dx) if not is_zero_approx(dx) else -1.0


func _cancel_mom_pending_scheduled_travel(reason: String) -> void:
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations != null and locations.has_method("cancel_pending_scheduled_travel"):
		locations.call("cancel_pending_scheduled_travel", String(get_config().mom_npc_id), reason, true)


func _seed_mom_record_at_scene(scene_path: String, position: Vector2) -> void:
	var cfg := get_config()
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations == null or not locations.has_method("apply_simulated_record"):
		return
	var mom_id := String(cfg.mom_npc_id)
	var existing: Dictionary = locations.call("get_record_snapshot", mom_id) if locations.has_method("get_record_snapshot") else {}
	var record := existing.duplicate(true) if not existing.is_empty() else {
		"npc_id": mom_id,
		"node_name": "MomNpc",
		"character_profile": {},
		"npc_scene_path": cfg.mom_scene_path,
		"home_scene_path": cfg.home_scene_path,
		"home_position": Vector2(-36.0, 373.0),
		"node_state": {},
		"inventory": InventoryModel.get_empty_save_data(),
	}
	if String(record.get("npc_scene_path", "")).strip_edges().is_empty():
		record["npc_scene_path"] = cfg.mom_scene_path
	record["previous_scene_path"] = get_current_scene_path()
	record["scene_path"] = scene_path
	record["last_position"] = position
	record["spawn_random"] = false
	record["activity"] = {}
	record["action"] = {}
	record["pending_travel"] = {}
	record["last_travel_msec"] = Time.get_ticks_msec()
	locations.call("apply_simulated_record", mom_id, record, false)


func _ensure_live_mom_at_scene_pos(scene_path: String, pos: Vector2) -> Node2D:
	var cfg := get_config()
	var mom := _npc_bridge.call("find_live_mom") as Node2D if _npc_bridge != null and _npc_bridge.has_method("find_live_mom") else null
	if mom != null and is_instance_valid(mom):
		return mom
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations != null and locations.has_method("apply_simulated_record"):
		_seed_mom_record_at_scene(scene_path, pos)
		var rec: Dictionary = locations.call("get_record_snapshot", String(cfg.mom_npc_id))
		rec["last_position"] = pos
		locations.call("apply_simulated_record", String(cfg.mom_npc_id), rec, true)
		mom = _npc_bridge.call("find_live_mom") as Node2D if _npc_bridge != null and _npc_bridge.has_method("find_live_mom") else null
		if mom != null and is_instance_valid(mom):
			return mom
	var current_scene := get_tree().current_scene if is_inside_tree() else null
	if current_scene != null and ResourceLoader.exists(cfg.mom_scene_path):
		var packed := load(cfg.mom_scene_path) as PackedScene
		if packed != null:
			var spawned := packed.instantiate() as Node2D
			spawned.global_position = pos
			current_scene.add_child(spawned)
			return spawned
	return null


func _exit_player_hiding_if_needed(player: Node2D) -> void:
	if player == null or not is_instance_valid(player):
		return
	if not is_player_hiding(player):
		return
	var current_state = player.get("current_state")
	if current_state != null and current_state.has_method("exit_hidden_spot"):
		current_state.call("exit_hidden_spot")
	elif player.has_method("exit_hidden_spot"):
		player.call("exit_hidden_spot")


func _get_piggyback_player() -> Node2D:
	if _piggyback_player_ref == null:
		return null
	var node := _piggyback_player_ref.get_ref() as Node2D
	return node if node != null and is_instance_valid(node) and not node.is_queued_for_deletion() else null


func _get_piggyback_mom() -> Node2D:
	if _piggyback_mom_ref == null:
		return null
	var node := _piggyback_mom_ref.get_ref() as Node2D
	return node if node != null and is_instance_valid(node) and not node.is_queued_for_deletion() else null
