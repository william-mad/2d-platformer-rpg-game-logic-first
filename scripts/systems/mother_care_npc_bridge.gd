class_name MotherCareNpcBridge
extends Node

## Thin, isolated adapter connecting MotherCareSystem's search signals to the
## current NpcSceneRoutes / NpcLocations autoloads. Kept standalone so it can
## be swapped out cleanly when the generic social NPC system is rewritten.

const MotherCareConfigScript = preload("res://scripts/resources/mother_care_config.gd")
const NPC_SCENE_ROUTES_PATH: String = "/root/NpcSceneRoutes"
const NPC_LOCATIONS_PATH: String = "/root/NpcLocations"
const NPC_WORLD_SIMULATION_PATH: String = "/root/NpcWorldSimulation"
const APPROACH_REISSUE_INTERVAL_SECONDS: float = 0.65
const SPRINT_REISSUE_INTERVAL_SECONDS: float = 0.25
const DEFAULT_CHASE_RUN_SPEED: float = 235.0
const PROTECTED_NPC_STATES := {
	"Dead": true,
	"Collapse": true,
	"Combat": true,
	"Danger": true,
	"Flee": true,
	"ScriptedHold": true,
}

var _mother_care_system: Node
var _search_active: bool = false
var _sprint_chase_active: bool = false
var _sprint_overridden_mom: WeakRef
var _active_target_scene_path: String = ""
var _last_dispatch_mode: StringName = &"idle"
var _last_dispatch_reason: String = ""
var _last_resolved_reason: StringName = &""
var _last_route_plan: Dictionary = {}
var _approach_timer: float = 0.0
var _connected_locations_node: Node
var _search_probe: Node2D
var _probe_active: bool = false
var _probe_side: float = 1.0
const PROBE_ARRIVAL_TOLERANCE_PX: float = 40.0


func _ready() -> void:
	set_process(false)
	_connect_npc_locations()


func _exit_tree() -> void:
	_clear_sprint_speed_override()
	_disconnect_system()
	_disconnect_npc_locations()


func bind_to_system(system: Node) -> void:
	if _mother_care_system == system:
		return
	_disconnect_system()
	_mother_care_system = system
	if _mother_care_system == null:
		return
	var req_cb := Callable(self, "_on_mom_search_requested")
	if _mother_care_system.has_signal(&"mom_search_requested") and not _mother_care_system.is_connected(&"mom_search_requested", req_cb):
		_mother_care_system.connect(&"mom_search_requested", req_cb)
	var res_cb := Callable(self, "_on_mom_search_resolved")
	if _mother_care_system.has_signal(&"mom_search_resolved") and not _mother_care_system.is_connected(&"mom_search_resolved", res_cb):
		_mother_care_system.connect(&"mom_search_resolved", res_cb)
	var anx_cb := Callable(self, "_on_anxiety_changed")
	if _mother_care_system.has_signal(&"anxiety_changed") and not _mother_care_system.is_connected(&"anxiety_changed", anx_cb):
		_mother_care_system.connect(&"anxiety_changed", anx_cb)
	var hide_cb := Callable(self, "_on_player_hide_state_changed")
	if _mother_care_system.has_signal(&"player_hide_state_changed") and not _mother_care_system.is_connected(&"player_hide_state_changed", hide_cb):
		_mother_care_system.connect(&"player_hide_state_changed", hide_cb)
	var sleep_cb := Callable(self, "_on_overnight_sleep_skip_requested")
	if _mother_care_system.has_signal(&"overnight_sleep_skip_requested") and not _mother_care_system.is_connected(&"overnight_sleep_skip_requested", sleep_cb):
		_mother_care_system.connect(&"overnight_sleep_skip_requested", sleep_cb)


func _disconnect_system() -> void:
	if _mother_care_system == null or not is_instance_valid(_mother_care_system):
		_mother_care_system = null
		return
	var req_cb := Callable(self, "_on_mom_search_requested")
	if _mother_care_system.has_signal(&"mom_search_requested") and _mother_care_system.is_connected(&"mom_search_requested", req_cb):
		_mother_care_system.disconnect(&"mom_search_requested", req_cb)
	var res_cb := Callable(self, "_on_mom_search_resolved")
	if _mother_care_system.has_signal(&"mom_search_resolved") and _mother_care_system.is_connected(&"mom_search_resolved", res_cb):
		_mother_care_system.disconnect(&"mom_search_resolved", res_cb)
	var anx_cb := Callable(self, "_on_anxiety_changed")
	if _mother_care_system.has_signal(&"anxiety_changed") and _mother_care_system.is_connected(&"anxiety_changed", anx_cb):
		_mother_care_system.disconnect(&"anxiety_changed", anx_cb)
	var hide_cb := Callable(self, "_on_player_hide_state_changed")
	if _mother_care_system.has_signal(&"player_hide_state_changed") and _mother_care_system.is_connected(&"player_hide_state_changed", hide_cb):
		_mother_care_system.disconnect(&"player_hide_state_changed", hide_cb)
	var sleep_cb := Callable(self, "_on_overnight_sleep_skip_requested")
	if _mother_care_system.has_signal(&"overnight_sleep_skip_requested") and _mother_care_system.is_connected(&"overnight_sleep_skip_requested", sleep_cb):
		_mother_care_system.disconnect(&"overnight_sleep_skip_requested", sleep_cb)
	_mother_care_system = null


func _connect_npc_locations() -> void:
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations == null or locations == _connected_locations_node:
		return
	_disconnect_npc_locations()
	_connected_locations_node = locations
	var spawned_cb := Callable(self, "_on_npc_spawned")
	if locations.has_signal(&"npc_spawned") and not locations.is_connected(&"npc_spawned", spawned_cb):
		locations.connect(&"npc_spawned", spawned_cb)


func _disconnect_npc_locations() -> void:
	if _connected_locations_node == null or not is_instance_valid(_connected_locations_node):
		_connected_locations_node = null
		return
	var spawned_cb := Callable(self, "_on_npc_spawned")
	if _connected_locations_node.has_signal(&"npc_spawned") and _connected_locations_node.is_connected(&"npc_spawned", spawned_cb):
		_connected_locations_node.disconnect(&"npc_spawned", spawned_cb)
	_connected_locations_node = null


func _process(delta: float) -> void:
	if not _search_active:
		_clear_sprint_speed_override()
		set_process(false)
		return
	if get_tree().paused:
		return
	_approach_timer -= maxf(delta, 0.0)
	if _approach_timer > 0.0:
		return
	var should_sprint := _should_sprint_chase()
	_approach_timer = SPRINT_REISSUE_INTERVAL_SECONDS if should_sprint else APPROACH_REISSUE_INTERVAL_SECONDS
	_direct_live_mom_toward_player()


func find_live_mom() -> Node2D:
	var mom_id := _get_mom_id_string()
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations != null and locations.has_method("get_live_npc"):
		var live_mom = locations.call("get_live_npc", mom_id)
		if live_mom is Node2D and is_instance_valid(live_mom) and not (live_mom as Node).is_queued_for_deletion():
			return live_mom as Node2D

	if not is_inside_tree():
		return null
	for candidate in get_tree().get_nodes_in_group("npc"):
		if not (candidate is Node2D) or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if _matches_mom_node(candidate, mom_id):
			return candidate as Node2D
	return null


func get_mom_current_scene_path() -> String:
	var mom_id := _get_mom_id_string()
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations != null and locations.has_method("get_record_snapshot"):
		var record: Dictionary = locations.call("get_record_snapshot", mom_id)
		var recorded_path := String(record.get("scene_path", "")).strip_edges()
		if not recorded_path.is_empty():
			return recorded_path

	var live_mom := find_live_mom()
	if live_mom != null:
		var current_scene := get_tree().current_scene
		if current_scene != null and not current_scene.scene_file_path.is_empty():
			return current_scene.scene_file_path

	return _get_home_scene_path()


func get_bridge_status() -> Dictionary:
	return {
		"search_active": _search_active,
		"sprint_chase_active": _sprint_chase_active,
		"target_scene_path": _active_target_scene_path,
		"last_dispatch_mode": _last_dispatch_mode,
		"last_dispatch_reason": _last_dispatch_reason,
		"last_resolved_reason": _last_resolved_reason,
		"last_route_plan": _last_route_plan.duplicate(true),
		"mom_scene_path": get_mom_current_scene_path(),
		"mom_is_live": find_live_mom() != null,
		"searching_hide_area": _probe_active,
		"search_probe_position": _search_probe.global_position if _search_probe != null and is_instance_valid(_search_probe) else Vector2.ZERO,
	}


func reset_bridge_state() -> void:
	_clear_sprint_speed_override()
	_probe_active = false
	_search_active = false
	_active_target_scene_path = ""
	_last_dispatch_mode = &"idle"
	_last_dispatch_reason = ""
	_last_resolved_reason = &""
	_last_route_plan.clear()
	_approach_timer = 0.0
	set_process(false)


func _on_mom_search_requested(target_scene_path: String, _anxiety: float) -> void:
	_connect_npc_locations()
	var normalized_target := target_scene_path.strip_edges()
	_search_active = true
	_active_target_scene_path = normalized_target
	_approach_timer = 0.0
	set_process(true)

	if normalized_target.is_empty():
		_last_dispatch_mode = &"skipped_empty_target"
		_last_dispatch_reason = "target_scene_empty"
		return

	var live_mom := find_live_mom()
	var active_scene_path := _get_active_scene_path()
	if live_mom != null and (active_scene_path == normalized_target or active_scene_path.is_empty()):
		var approached := _direct_live_mom_toward_player(live_mom)
		_last_dispatch_mode = &"live_approach"
		_last_dispatch_reason = "assigned_move_target" if approached else "live_mom_present"
		_last_route_plan = {
			"accepted": true,
			"reason": "already_at_destination",
			"edge_ids": [],
			"scene_paths": [normalized_target],
			"hop_count": 0,
		}
		return

	_dispatch_routed_mom_transfer(normalized_target)


func _on_mom_search_resolved(reason: StringName, _anxiety: float) -> void:
	_clear_sprint_speed_override()
	_probe_active = false
	_search_active = false
	_active_target_scene_path = ""
	_last_resolved_reason = reason
	_approach_timer = 0.0
	set_process(false)


func _on_anxiety_changed(_anxiety: float, _previous: float, _zone_id: StringName) -> void:
	if not _search_active:
		if _sprint_chase_active:
			_clear_sprint_speed_override()
		return
	var live_mom := find_live_mom()
	if live_mom != null:
		_sync_sprint_chase_speed(live_mom)
		if _sprint_chase_active:
			_direct_live_mom_toward_player(live_mom)


func _on_player_hide_state_changed(hidden_from_mom: bool, _spotted: bool, _last_seen_position: Vector2) -> void:
	if not hidden_from_mom:
		_probe_active = false
	if not _search_active:
		return
	# React right away instead of waiting for the next approach reissue tick.
	_approach_timer = 0.0
	var live_mom := find_live_mom()
	if live_mom != null:
		_direct_live_mom_toward_player(live_mom)


func _on_overnight_sleep_skip_requested(
	start_total_hours: float,
	end_total_hours: float,
	skipped_game_hours: float
) -> void:
	if skipped_game_hours <= 0.0:
		return
	var simulator := get_node_or_null(NPC_WORLD_SIMULATION_PATH)
	if simulator != null and simulator.has_method("simulate_player_sleep_skip"):
		simulator.call("simulate_player_sleep_skip", start_total_hours, end_total_hours, {})


func _on_npc_spawned(npc_id: String, npc: Node, _scene_path: String) -> void:
	if not _search_active or npc_id != _get_mom_id_string():
		return
	if npc is Node2D and is_instance_valid(npc):
		call_deferred("_direct_live_mom_toward_player", npc as Node2D)


func _dispatch_routed_mom_transfer(target_scene_path: String) -> bool:
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	var routes := get_node_or_null(NPC_SCENE_ROUTES_PATH)
	if locations == null:
		_last_dispatch_mode = &"locations_unavailable"
		_last_dispatch_reason = "npc_locations_missing"
		return false

	var mom_id := _get_mom_id_string()
	var existing_record: Dictionary = {}
	if locations.has_method("get_record_snapshot"):
		existing_record = locations.call("get_record_snapshot", mom_id)

	var source_scene_path := String(existing_record.get("scene_path", "")).strip_edges()
	if source_scene_path.is_empty():
		source_scene_path = _get_home_scene_path()

	var plan: Dictionary = {}
	if routes != null and routes.has_method("plan_route"):
		plan = routes.call("plan_route", source_scene_path, target_scene_path, StringName(mom_id))
	_last_route_plan = plan.duplicate(true)

	if not plan.is_empty() and not bool(plan.get("accepted", false)):
		_last_dispatch_mode = &"route_unavailable"
		_last_dispatch_reason = String(plan.get("reason", "route_not_found"))
		return false

	var arrival_position := _resolve_arrival_position(routes, plan)
	var updated_record := _build_transfer_record(
		mom_id,
		existing_record,
		source_scene_path,
		target_scene_path,
		arrival_position
	)

	if locations.has_method("apply_simulated_record"):
		locations.call("apply_simulated_record", mom_id, updated_record, true)
		_last_dispatch_mode = &"routed_transfer"
		_last_dispatch_reason = String(plan.get("reason", "route_found"))
		return true

	_last_dispatch_mode = &"locations_api_missing"
	_last_dispatch_reason = "apply_simulated_record_missing"
	return false


func _resolve_arrival_position(routes: Node, plan: Dictionary) -> Vector2:
	var raw_edge_ids = plan.get("edge_ids", [])
	var player := _find_live_player()
	if (
		routes != null
		and routes.has_method("get_edge_resource")
		and (raw_edge_ids is Array or raw_edge_ids is PackedStringArray)
		and not raw_edge_ids.is_empty()
	):
		var last_edge_id := StringName(String(raw_edge_ids[raw_edge_ids.size() - 1]))
		var edge = routes.call("get_edge_resource", last_edge_id)
		if edge != null:
			var edge_arrival = edge.get("target_arrival_position")
			if edge_arrival is Vector2:
				var arrival: Vector2 = edge_arrival
				if player != null and absf(player.global_position.x - arrival.x) > 220.0:
					arrival.x += signf(player.global_position.x - arrival.x) * 84.0
				return arrival

	if player != null:
		return player.global_position + Vector2(-180.0, 0.0)
	return Vector2(0.0, 374.0)


func _build_transfer_record(
	mom_id: String,
	existing_record: Dictionary,
	source_scene_path: String,
	target_scene_path: String,
	arrival_position: Vector2
) -> Dictionary:
	var record := existing_record.duplicate(true) if not existing_record.is_empty() else {
		"npc_id": mom_id,
		"node_name": "Mom",
		"character_profile": {},
		"npc_scene_path": _get_mom_scene_path(),
		"home_scene_path": _get_home_scene_path(),
		"home_position": arrival_position,
		"node_state": {},
		"inventory": InventoryModel.get_empty_save_data(),
	}
	if String(record.get("npc_scene_path", "")).strip_edges().is_empty():
		record["npc_scene_path"] = _get_mom_scene_path()
	record["previous_scene_path"] = source_scene_path
	record["scene_path"] = target_scene_path
	record["last_position"] = arrival_position
	record["spawn_random"] = false
	record["activity"] = {}
	record["action"] = {}
	record["pending_travel"] = {}
	record["last_travel_msec"] = Time.get_ticks_msec()
	return record


func _direct_live_mom_toward_player(explicit_mom: Node2D = null) -> bool:
	var mom := explicit_mom if explicit_mom != null and is_instance_valid(explicit_mom) else find_live_mom()
	var player := _find_live_player()
	if mom == null or player == null:
		return false
	if _is_dialogue_active():
		return false

	var machine := mom.get_node_or_null("NpcStateMachine")
	if machine == null or not machine.has_method("assign_move_target"):
		return false

	var current_state = machine.get("current_state")
	if current_state != null and PROTECTED_NPC_STATES.has(String(current_state.name)):
		return false

	# Keep Mom focused on finding the player instead of walking back through a travel door mid-search.
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations != null and locations.has_method("cancel_pending_scheduled_travel"):
		locations.call("cancel_pending_scheduled_travel", _get_mom_id_string(), "mother_care_search", true)

	_sync_sprint_chase_speed(mom)
	if _is_player_hidden_from_mom():
		return _direct_live_mom_to_search_probe(mom, machine)
	_probe_active = false
	return bool(machine.call("assign_move_target", player, &"Idle"))


func _is_player_hidden_from_mom() -> bool:
	return (
		_mother_care_system != null
		and is_instance_valid(_mother_care_system)
		and _mother_care_system.has_method("is_player_hidden_from_mom")
		and bool(_mother_care_system.call("is_player_hidden_from_mom"))
	)


## The player slipped out of sight: Mom walks to where she last saw them, then paces
## left and right around that spot looking for them.
func _direct_live_mom_to_search_probe(mom: Node2D, machine: Node) -> bool:
	var last_seen := mom.global_position
	if _mother_care_system.has_method("get_last_seen_player_position"):
		last_seen = _mother_care_system.call("get_last_seen_player_position")
	var cfg := _get_config()
	var pace := cfg.hide_search_pace_distance if cfg != null else 150.0
	var probe := _ensure_search_probe()
	if not _probe_active:
		_probe_active = true
		_probe_side = 1.0 if mom.global_position.x <= last_seen.x else -1.0
		probe.global_position = last_seen
	elif absf(mom.global_position.x - probe.global_position.x) <= PROBE_ARRIVAL_TOLERANCE_PX:
		probe.global_position = Vector2(last_seen.x + _probe_side * pace, last_seen.y)
		_probe_side = -_probe_side
	return bool(machine.call("assign_move_target", probe, &"Idle"))


func _ensure_search_probe() -> Node2D:
	if _search_probe != null and is_instance_valid(_search_probe):
		return _search_probe
	_search_probe = Node2D.new()
	_search_probe.name = "MotherCareSearchProbe"
	add_child(_search_probe)
	return _search_probe


func _should_sprint_chase() -> bool:
	if not _search_active or _mother_care_system == null or not is_instance_valid(_mother_care_system):
		return false
	if _mother_care_system.has_method("is_sprint_chase_active"):
		return bool(_mother_care_system.call("is_sprint_chase_active"))
	var cfg := _get_config()
	var threshold := cfg.chase_run_anxiety_threshold if cfg != null else 100.0
	return float(_mother_care_system.get("anxiety")) >= threshold - 0.01


func _sync_sprint_chase_speed(mom: Node2D) -> void:
	if mom == null or not is_instance_valid(mom):
		_clear_sprint_speed_override()
		return
	var should_sprint := _should_sprint_chase()
	var move_state := mom.get_node_or_null("NpcStateMachine/MoveToTarget")
	if should_sprint:
		var cfg := _get_config()
		var run_speed := cfg.chase_run_speed if cfg != null else DEFAULT_CHASE_RUN_SPEED
		if move_state != null:
			move_state.set("speed_override", run_speed)
		_sprint_chase_active = true
		_sprint_overridden_mom = weakref(mom)
	else:
		if move_state != null:
			move_state.set("speed_override", 0.0)
		_clear_sprint_speed_override()


func _clear_sprint_speed_override() -> void:
	if _sprint_overridden_mom != null:
		var mom := _sprint_overridden_mom.get_ref() as Node2D
		if mom != null and is_instance_valid(mom):
			var move_state := mom.get_node_or_null("NpcStateMachine/MoveToTarget")
			if move_state != null:
				move_state.set("speed_override", 0.0)
	_sprint_overridden_mom = null
	_sprint_chase_active = false


func _find_live_player() -> Node2D:
	if not is_inside_tree():
		return null
	for candidate in get_tree().get_nodes_in_group("player"):
		if candidate is Node2D and is_instance_valid(candidate) and not candidate.is_queued_for_deletion():
			return candidate as Node2D
	return null


func _is_dialogue_active() -> bool:
	var dialogue := get_node_or_null("/root/DialogueController")
	return dialogue != null and dialogue.has_method("is_dialogue_active") and bool(dialogue.call("is_dialogue_active"))


func _get_active_scene_path() -> String:
	var current_scene := get_tree().current_scene if is_inside_tree() else null
	if current_scene != null and not current_scene.scene_file_path.is_empty():
		return current_scene.scene_file_path
	var locations := get_node_or_null(NPC_LOCATIONS_PATH)
	if locations != null and locations.has_method("get_current_scene_path"):
		return String(locations.call("get_current_scene_path"))
	return ""


func _matches_mom_node(candidate: Node, mom_id: String) -> bool:
	if candidate.has_method("get_npc_location_id"):
		if String(candidate.call("get_npc_location_id")).to_lower() == mom_id.to_lower():
			return true
	var location_id = candidate.get("location_id")
	if location_id != null and String(location_id).to_lower() == mom_id.to_lower():
		return true
	return candidate.name.to_lower().find(mom_id.to_lower()) != -1


func _get_mom_id_string() -> String:
	var cfg := _get_config()
	if cfg != null and cfg.mom_npc_id != &"":
		return String(cfg.mom_npc_id)
	return "mom"


func _get_mom_scene_path() -> String:
	var cfg := _get_config()
	if cfg != null and not cfg.mom_scene_path.strip_edges().is_empty():
		return cfg.mom_scene_path.strip_edges()
	return "res://scenes/creatures/mom_npc.tscn"


func _get_home_scene_path() -> String:
	var cfg := _get_config()
	if cfg != null and not cfg.home_scene_path.strip_edges().is_empty():
		return cfg.home_scene_path.strip_edges()
	return "res://scenes/testscenes/realhometest.tscn"


func _get_config() -> MotherCareConfigScript:
	if _mother_care_system != null and is_instance_valid(_mother_care_system):
		var cfg = _mother_care_system.get("config")
		if cfg is MotherCareConfigScript:
			return cfg as MotherCareConfigScript
	return null
