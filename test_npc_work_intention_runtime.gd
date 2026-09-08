extends "res://test/native_scene_tree_test.gd"

const Policy = preload("res://scripts/systems/npc_behavior/npc_work_intention.gd")
const NPC_ID := "resume_worker"
const SCENE := "res://resume_work_test.tscn"
var locations: Node
var simulator: Node
var machine: NpcStateMachine
var npc: CharacterBody2D
var spot: Node2D
var definition: NpcSpotDefinition
var original: Dictionary
var old_session: String


class Actor:
	extends CharacterBody2D
	func get_npc_location_id() -> StringName:
		return &"resume_worker"
	func get_npc_location_save_data() -> Dictionary:
		return {"social_stats": {"hp": 100.0, "disabled": 0.0, "talk_need": 0.0}}


class Spot:
	extends Node2D
	func get_world_spot_id() -> StringName:
		return &"resume_work_spot"


func before_each() -> void:
	locations = root.get_node("NpcLocations")
	simulator = root.get_node("NpcWorldSimulation")
	original = {
		"records": locations.npc_records.duplicate(true),
		"live": locations.live_npcs.duplicate(),
		"spots": simulator.live_spots.duplicate(),
		"definitions": simulator.spot_definitions.duplicate(),
		"reservations": simulator.spot_reservations.duplicate(true),
		"scene": current_scene,
		"scene_path": locations.active_scene_path,
	}
	simulator.set_process(false)
	root.get_node("WorldTime").set_process(false)
	root.get_node("WorldTime").set_total_hours(9.0)
	var scene := add_child_autofree(Node2D.new())
	scene.scene_file_path = SCENE
	current_scene = scene
	locations.active_scene_path = SCENE
	locations.npc_records.clear()
	locations.live_npcs.clear()
	simulator.spot_definitions.clear()
	simulator.live_spots.clear()
	simulator.spot_reservations.clear()
	simulator.call("_sync_spot_claim_count_cache")
	npc = Actor.new()
	machine = NpcStateMachine.new()
	machine.name = "NpcStateMachine"
	machine.active = false
	var controller := NpcBehaviorController.new()
	controller.name = "NpcBehaviorController"
	machine.add_child(controller)
	for state_name in ["Idle", "Work", "MoveToTarget", "Fight", "LookForMonster"]:
		var state := NpcState.new()
		state.name = state_name
		machine.add_child(state)
	npc.add_child(machine)
	scene.add_child(npc)
	machine.bind_npc(npc)
	machine.initialize_states()
	machine.state_history = [machine.get_state(&"Idle")]
	spot = Spot.new()
	scene.add_child(spot)
	definition = NpcSpotDefinition.new()
	definition.spot_id = &"resume_work_spot"
	definition.scene_path = SCENE
	definition.state_name = &"Work"
	definition.priority = 20
	definition.capacity = 1
	definition.active_time_windows = [{"start_hour": 8.0, "end_hour": 12.0}]
	simulator.spot_definitions[definition.spot_id] = definition
	simulator.live_spots[definition.spot_id] = spot
	locations.npc_records[NPC_ID] = {
		"npc_id": NPC_ID, "scene_path": SCENE, "last_position": Vector2.ZERO,
		"activity": {}, "pending_travel": {}, "action": {}, "node_state": npc.get_npc_location_save_data(), "inventory": {},
	}
	locations.live_npcs[NPC_ID] = npc
	simulator.call("_try_start_activity", StringName(NPC_ID), locations.get_record_snapshot(NPC_ID), 9.0, 9.0, locations, locations.get_records_snapshot())
	old_session = machine.get_active_action_session_id()
	assert_false(old_session.is_empty(), "fixture starts real scheduled work")


func after_each() -> void:
	locations.npc_records = original.records
	locations.live_npcs = original.live
	simulator.spot_definitions = original.definitions
	simulator.live_spots = original.spots
	simulator.spot_reservations = original.reservations
	simulator.call("_sync_spot_claim_count_cache")
	locations.active_scene_path = original.scene_path
	current_scene = original.scene


func _interrupt() -> void:
	assert_true(machine.request_state(&"Fight", null, "monster_seen", 100), "threat is accepted")
	assert_false(_goal().is_empty(), "accepted threat retains the work goal")
	assert_true((locations.npc_records[NPC_ID].activity as Dictionary).is_empty(), "old activity is released")
	assert_eq(simulator.get_spot_reservations(definition.spot_id).size(), 0, "suspension holds no spot lease")


func _goal() -> Dictionary:
	return locations.get_record_snapshot(NPC_ID).get(Policy.RECORD_KEY, {})


func _resume(now: float = 9.0) -> void:
	machine.request_state(&"Idle", null, "threat_finished", 100)
	simulator.call("_try_start_activity", StringName(NPC_ID), locations.get_record_snapshot(NPC_ID), now, fposmod(now, 24.0), locations, locations.get_records_snapshot())


func test_work_resumes_with_same_goal_and_new_session() -> void:
	var intention_id := machine.behavior_controller.current_intent.intent_id
	_interrupt()
	assert_eq(_goal().intent_id, intention_id, "goal identity survives")
	_resume()
	assert_true(_goal().is_empty(), "successful resume consumes suspended goal")
	assert_eq(machine.active_action.action_kind, &"Work", "work is active again")
	assert_true(machine.get_active_action_session_id() != old_session, "new execution session")
	assert_eq(machine.behavior_controller.current_intent.intent_id, intention_id, "same durable intention")
	assert_false(machine.complete_active_action(old_session, "stale"), "late old callback cannot complete resumed work")
	assert_eq(simulator.get_spot_reservations(definition.spot_id).size(), 1, "only the resumed session owns the spot")


func test_full_spot_waits_without_stealing_then_resumes() -> void:
	_interrupt()
	var claim: Dictionary = simulator.try_claim_spot(&"other_worker", "other_session", definition.spot_id, &"activity")
	_resume()
	assert_false(_goal().is_empty(), "busy resource retains the goal")
	assert_eq(StringName(machine.current_state.name), &"Idle", "no work without a claim")
	simulator.release_spot_reservation(claim.reservation_id, &"other_worker", "other_session")
	_resume()
	assert_true(_goal().is_empty(), "released resource can be reacquired")


func test_closed_window_never_reopens_as_overtime() -> void:
	_interrupt()
	definition.active_time_windows[0]["completion_policy"] = "finish_current"
	definition.active_time_windows[0]["maximum_overtime_game_minutes"] = 30.0
	_resume(12.1)
	assert_true(_goal().is_empty(), "closed occurrence is abandoned")
	assert_eq(simulator.get_spot_reservations(definition.spot_id).size(), 0, "no overtime lease created")


func test_threat_search_does_not_resume_early() -> void:
	_interrupt()
	machine.request_state(&"LookForMonster", null, "target_lost", 100)
	simulator.call("_try_start_activity", StringName(NPC_ID), locations.get_record_snapshot(NPC_ID), 9.0, 9.0, locations, locations.get_records_snapshot())
	assert_false(_goal().is_empty(), "search still owns the NPC")
	assert_eq(simulator.get_spot_reservations(definition.spot_id).size(), 0, "no premature lease")


func test_save_and_scene_replacement_keep_only_semantic_goal() -> void:
	_interrupt()
	var saved: Dictionary = locations.get_save_data()
	var goal: Dictionary = saved.records[NPC_ID][Policy.RECORD_KEY]
	assert_false(goal.has("reservation_ids"), "no saved leases")
	assert_false(goal.has("created_at_usec"), "no process timer persistence")
	locations.apply_save_data(saved)
	assert_eq(_goal(), goal, "load restores goal")
	# Unloaded simulation uses the same resumption path without the old live body.
	simulator.call("_try_start_activity", StringName(NPC_ID), locations.get_record_snapshot(NPC_ID), 9.0, 9.0, locations, locations.get_records_snapshot())
	assert_true(_goal().is_empty(), "offscreen execution resumes the goal")
	assert_true(String(locations.npc_records[NPC_ID].activity.session_id) != old_session, "load never resurrects the cancelled action")


func test_departure_route_is_discarded_and_goal_is_replanned() -> void:
	var record: Dictionary = locations.npc_records[NPC_ID]
	record.pending_travel = {"mode": "start", "activity": record.activity.duplicate(true), "target_scene_path": SCENE}
	record.activity = {}
	_interrupt()
	assert_eq(_goal().checkpoint, "travelling", "travel checkpoint retained")
	assert_true((locations.npc_records[NPC_ID].pending_travel as Dictionary).is_empty(), "old route cannot execute")
	_resume()
	assert_true(_goal().is_empty(), "destination is planned through fresh execution")


func test_legacy_and_malformed_goal_data_are_ignored() -> void:
	assert_true(Policy.normalize({}, NPC_ID).is_empty(), "old save supported")
	assert_true(Policy.normalize({"schema_version": 88}, NPC_ID).is_empty(), "unknown future schema ignored")
	_interrupt()
	var goal := _goal()
	goal["window_end_total_hours"] = NAN
	assert_true(Policy.normalize(goal, NPC_ID).is_empty(), "invalid deadline rejected")
