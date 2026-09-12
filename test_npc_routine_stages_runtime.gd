extends "res://test/native_scene_tree_test.gd"

const Stages = preload("res://scripts/systems/npc_routine_stage_policy.gd")
const NPC_ID := "staged_actor"
const SCENE := "res://staged_routine_test.tscn"
var locations: Node
var world: Node
var clock: Node
var actor: Actor
var machine: NpcStateMachine
var routine: NpcStateRoutineTask
var definition: NpcSpotDefinition
var original: Dictionary


class Actor:
	extends CharacterBody2D
	func get_npc_location_id() -> StringName:
		return &"staged_actor"
	func get_npc_location_save_data() -> Dictionary:
		return {"social_stats": get_node("NpcStateMachine").values.duplicate(true)}


class Spot:
	extends Node2D
	var definition: NpcSpotDefinition
	func get_world_spot_id() -> StringName:
		return definition.spot_id
	func get_routine_task_definition() -> NpcSpotDefinition:
		return definition
	func can_serve_npc_need(_actor: Node, action: StringName, _value: StringName) -> bool:
		return action == &"RoutineTask"


func before_each() -> void:
	locations = root.get_node("NpcLocations")
	world = root.get_node("NpcWorldSimulation")
	clock = root.get_node("WorldTime")
	original = {"records": locations.npc_records.duplicate(true), "live": locations.live_npcs.duplicate(),
		"spots": world.live_spots.duplicate(), "definitions": world.spot_definitions.duplicate(),
		"reservations": world.spot_reservations.duplicate(true), "scene": current_scene,
		"scene_path": locations.active_scene_path, "day_seconds": clock.real_seconds_per_day}
	world.set_process(false)
	clock.set_process(false)
	clock.real_seconds_per_day = 1440.0 # One second represents one game minute.
	clock.set_total_hours(9.0)
	var scene := add_child_autofree(Node2D.new())
	scene.scene_file_path = SCENE
	current_scene = scene
	locations.active_scene_path = SCENE
	locations.npc_records.clear()
	locations.live_npcs.clear()
	world.spot_definitions.clear()
	world.live_spots.clear()
	world.spot_reservations.clear()
	world.call("_sync_spot_claim_count_cache")
	actor = Actor.new()
	machine = NpcStateMachine.new()
	machine.name = "NpcStateMachine"
	machine.active = false
	machine.value_reactions_enabled = false
	machine.values["tired"] = 60.0
	var controller := NpcBehaviorController.new()
	controller.name = "NpcBehaviorController"
	machine.add_child(controller)
	for state_name in ["Idle", "MoveToTarget", "Fight"]:
		var state := NpcState.new()
		state.name = state_name
		machine.add_child(state)
	routine = NpcStateRoutineTask.new()
	routine.name = "RoutineTask"
	machine.add_child(routine)
	actor.add_child(machine)
	scene.add_child(actor)
	machine.bind_npc(actor)
	machine.initialize_states()
	machine.state_history = [machine.get_state(&"Idle")]
	definition = NpcSpotDefinition.new()
	definition.spot_id = &"staged_routine"
	definition.scene_path = SCENE
	definition.state_name = &"RoutineTask"
	definition.priority = 85
	definition.require_npc_value_threshold = false
	definition.routine_template_id = &"test_v1"
	definition.active_time_windows = [{"start_hour": 8.0, "end_hour": 12.0}]
	var first := NpcActivityStage.new()
	first.stage_id = &"prepare"
	first.game_minutes = 10.0
	first.value_deltas_per_game_hour = {"tired": -12.0}
	var second := NpcActivityStage.new()
	second.stage_id = &"finish"
	second.game_minutes = 20.0
	second.value_deltas_per_game_hour = {"tired": -6.0}
	definition.routine_stages = [first, second]
	var spot := Spot.new()
	spot.definition = definition
	scene.add_child(spot)
	world.spot_definitions[definition.spot_id] = definition
	world.live_spots[definition.spot_id] = spot
	locations.npc_records[NPC_ID] = {"npc_id": NPC_ID, "scene_path": SCENE, "last_position": Vector2.ZERO,
		"activity": {}, "pending_travel": {}, "action": {}, "node_state": actor.get_npc_location_save_data(), "inventory": {}}
	locations.live_npcs[NPC_ID] = actor
	_start()
	assert_eq(machine.current_state, routine, "fixture starts actual RoutineTask through schedule transaction")


func after_each() -> void:
	locations.npc_records = original.records
	locations.live_npcs = original.live
	world.spot_definitions = original.definitions
	world.live_spots = original.spots
	world.spot_reservations = original.reservations
	world.call("_sync_spot_claim_count_cache")
	locations.active_scene_path = original.scene_path
	clock.real_seconds_per_day = original.day_seconds
	current_scene = original.scene


func _start() -> void:
	var now: float = clock.get_total_hours()
	world.call("_try_start_activity", StringName(NPC_ID), locations.get_record_snapshot(NPC_ID), now, fposmod(now, 24.0), locations, locations.get_records_snapshot())


func _advance_live(minutes: float) -> NpcState:
	clock.set_total_hours(clock.get_total_hours() + minutes / 60.0)
	return routine.physics_process(minutes)


func _progress(record: Dictionary) -> float:
	return float((record.get(Stages.RECORD_KEY, {}) as Dictionary).get(String(definition.spot_id), {}).get("elapsed_game_minutes", 0.0))


func test_stage_boundary_and_completion_apply_only_actual_intervals() -> void:
	var next := _advance_live(15.0)
	assert_null(next, "middle of routine stays active")
	assert_true(is_equal_approx(machine.get_value(&"tired"), 57.5), "ten minutes at -12/h and five at -6/h")
	assert_eq(routine.get_stage_debug_descriptor().stage_id, "finish", "second stage selected")
	assert_eq(_progress(locations.get_record_snapshot(NPC_ID)), 15.0, "live progress is persistent")
	next = _advance_live(100.0)
	assert_eq(next, machine.get_state(&"Idle"), "large tick completes once")
	assert_true(is_equal_approx(machine.get_value(&"tired"), 56.0), "effects stop at the authored 30-minute total")
	assert_eq(_progress(locations.get_record_snapshot(NPC_ID)), 30.0, "checkpoint is clamped")
	var repeated := Stages.advance(definition, routine.stage_checkpoint, 10.0)
	assert_true(is_zero_approx(float(repeated.value_deltas.get("tired", 0.0))), "completed checkpoint cannot replay effects")


func test_interruption_releases_claim_and_restarts_with_fresh_session_at_checkpoint() -> void:
	_advance_live(5.0)
	var old_session := machine.get_active_action_session_id()
	assert_true(machine.request_state(&"Fight", null, "monster_seen", 100), "threat interrupts routine")
	assert_eq(world.get_spot_reservations(definition.spot_id).size(), 0, "interrupted routine retains no lease")
	assert_eq(_progress(locations.get_record_snapshot(NPC_ID)), 5.0, "semantic progress survives cancellation")
	assert_true(machine.request_state(&"Idle", null, "threat_finished", 100), "threat finishes")
	_start()
	assert_false(machine.get_active_action_session_id() == old_session, "resume gets a new action session")
	assert_eq(float(routine.stage_checkpoint.elapsed_game_minutes), 5.0, "new session resumes only committed work")
	assert_eq(world.get_spot_reservations(definition.spot_id).size(), 1, "resume reacquires exactly one claim")
	assert_false(machine.update_active_action_metadata(old_session, {Stages.CHECKPOINT_KEY: {}}), "old session callback rejected")
	_advance_live(5.0)
	assert_true(is_equal_approx(machine.get_value(&"tired"), 58.0), "first interval was not replayed")


func test_live_to_offscreen_save_restore_keeps_elapsed_and_effects_in_sync() -> void:
	_advance_live(5.0)
	var record: Dictionary = locations.get_npc_location(NPC_ID)
	locations.live_npcs.erase(NPC_ID)
	var activity: Dictionary = record.activity
	world.call("_apply_offscreen_activity_progress", StringName(NPC_ID), record, activity, definition, clock.get_total_hours() + 10.0 / 60.0, locations)
	assert_true(is_equal_approx(_progress(record), 15.0), "offscreen counts only time after live snapshot")
	assert_true(is_equal_approx(float(record.node_state.social_stats.tired), 57.5), "offscreen uses the same per-stage integral")
	var restored: Dictionary = locations.call("_normalize_loaded_record", NPC_ID, record)
	var checkpoint := Stages.for_activity(definition, restored.action)
	assert_true(is_equal_approx(float(checkpoint.elapsed_game_minutes), 15.0), "action metadata survives record normalization")
	var json_checkpoint = JSON.parse_string(JSON.stringify(checkpoint))
	var normalized := Stages.normalize(definition, String(checkpoint.occurrence_key), json_checkpoint)
	assert_true(is_equal_approx(float(normalized.elapsed_game_minutes), 15.0), "JSON checkpoint survives numeric conversion")
	locations.npc_records[NPC_ID] = restored
	# Reconstruct the executing body as on a scene reload, with the same authority.
	machine.active_action = null
	machine.state_history = [machine.get_state(&"Idle")]
	machine.behavior_controller.current_intent = null
	machine.values["tired"] = float(restored.node_state.social_stats.tired)
	locations.live_npcs[NPC_ID] = actor
	world.resume_live_activity(StringName(NPC_ID), actor)
	assert_true(is_equal_approx(float(routine.stage_checkpoint.elapsed_game_minutes), 15.0), "live restore uses coarse checkpoint")


func test_completed_occurrence_does_not_restart_but_next_day_can() -> void:
	_advance_live(30.0)
	machine.change_state(machine.get_state(&"Idle"), "routine_done")
	var record: Dictionary = locations.get_record_snapshot(NPC_ID)
	world.call("_update_activity", StringName(NPC_ID), record, record.activity, clock.get_total_hours(), fposmod(clock.get_total_hours(), 24.0), locations)
	assert_true((locations.get_record_snapshot(NPC_ID).activity as Dictionary).is_empty(), "completed routine releases authoritative activity")
	assert_eq(world.get_spot_reservations(definition.spot_id).size(), 0, "completion releases claim")
	_start()
	assert_true((locations.get_record_snapshot(NPC_ID).activity as Dictionary).is_empty(), "same schedule occurrence stays completed")
	clock.set_total_hours(33.0)
	_start()
	assert_eq(float(routine.stage_checkpoint.elapsed_game_minutes), 0.0, "next occurrence starts fresh")


func test_consumptive_and_shared_activity_families_reject_generic_stages() -> void:
	assert_true(Stages.supports(definition), "ordinary timed routine is supported")
	definition.state_name = &"Eat"
	assert_false(Stages.supports(definition), "Eat cannot replay food through generic stages")
	definition.state_name = &"RoutineTask"
	definition.meal_cycle_id = &"meal"
	assert_false(Stages.supports(definition), "meal controller retains its own checkpoints")
	definition.meal_cycle_id = &""
	definition.spot_value_name = &"work_needed"
	assert_false(Stages.supports(definition), "shared work cannot be copied into individual stage progress")
	definition.spot_value_name = &""
	definition.routine_stages[0].value_deltas_per_game_hour = {"hunger": -100.0}
	assert_false(Stages.supports(definition), "routine stage cannot grant free food")


func test_authored_shower_keeps_duration_and_invalid_checkpoints_are_bounded() -> void:
	var shower := load("res://data/npc_spots/mom_shower.tres") as NpcSpotDefinition
	assert_true(shower.get_validation_errors().is_empty(), "first authored template is valid")
	assert_eq(Stages.total_minutes(shower), 30.0, "shower retains existing total duration")
	var checkpoint := Stages.normalize(definition, "today", {"schema": 1, "template_id": "test_v1", "occurrence_key": "today", "elapsed_game_minutes": INF, "lease": "must_not_survive"})
	assert_eq(float(checkpoint.elapsed_game_minutes), 0.0, "nonfinite progress rejected")
	assert_false(checkpoint.has("lease"), "only semantic checkpoint fields survive")
	checkpoint.elapsed_game_minutes = 20.0
	assert_eq(Stages.normalize(definition, "tomorrow", checkpoint).elapsed_game_minutes, 0.0, "different occurrence cannot inherit progress")


func test_coarse_tick_after_window_closes_accounts_only_valid_time() -> void:
	var record: Dictionary = locations.get_npc_location(NPC_ID)
	locations.live_npcs.erase(NPC_ID)
	clock.set_total_hours(13.0)
	world.call("_update_activity", StringName(NPC_ID), record, record.activity, 13.0, 13.0, locations)
	var completed_record: Dictionary = locations.get_record_snapshot(NPC_ID)
	assert_eq(_progress(completed_record), 30.0, "large coarse tick accounts for stages before the deadline")
	assert_true(is_equal_approx(float(completed_record.node_state.social_stats.tired), 56.0), "large tick cannot apply effects past completion")
	assert_true((completed_record.activity as Dictionary).is_empty(), "expired occurrence is finished")
