extends "res://test/native_scene_tree_test.gd"

const Definition: NpcSpotDefinition = preload("res://data/npc_spots/dad_training.tres")
const Workplace: NpcSpotDefinition = preload("res://data/npc_spots/dad_workplace_work.tres")
const Policy = preload("res://scripts/systems/npc_schedule_window_policy.gd")
const Stages = preload("res://scripts/systems/npc_routine_stage_policy.gd")
const Selector = preload("res://scripts/systems/npc_activity_selector.gd")
const Spot = preload("res://scripts/instances/dad_training_spot.gd")


func test_daily_window_starts_at_0740_and_stops_at_0930() -> void:
	assert_true(Definition.get_validation_errors().is_empty(), "daily training is valid authored data")
	assert_false(Definition.is_active_at(7.0 + 39.0 / 60.0), "07:20 departure does not extend the daily training window")
	assert_true(Definition.is_active_at(7.0 + 40.0 / 60.0), "Dad starts at exactly 07:40")
	assert_true(Definition.is_active_at(9.0 + 29.0 / 60.0), "Dad remains available through 09:29")
	assert_false(Definition.is_active_at(9.5), "Dad finishes at exactly 09:30")
	var decision := Policy.evaluate_definition(Definition, 7.0 + 40.0 / 60.0)
	assert_eq(decision.start_policy, &"hard", "training is a scheduled obligation")
	assert_eq(decision.completion_policy, &"stop_at_window_end", "no training overtime delays later plans")
	var activity := {"metadata": {
		"schedule_occurrence_key": decision.occurrence_key,
		"schedule_window_start_total_hours": decision.window_start_total_hours,
		"schedule_window_end_total_hours": decision.window_end_total_hours,
		"schedule_completion_policy": "stop_at_window_end",
	}}
	assert_false(bool(Policy.evaluate_active_activity(Definition, activity, 9.5).may_continue), "active coaching is released at window end")


func test_coaching_is_dad_only_and_not_a_hunger_action() -> void:
	assert_true(Definition.allows_npc_id(&"dad"), "Dad owns coaching")
	for actor_id in [&"mom", &"maid", &"bob", &"player"]:
		assert_false(Definition.allows_npc_id(actor_id), "other household members cannot claim Dad's spot")
	assert_eq(Definition.state_name, &"RoutineTask", "uses the existing daily routine engine")
	assert_false(Definition.require_npc_value_threshold, "Dad still teaches after breakfast satiates hunger")
	assert_false(Definition.finish_when_npc_value_sated, "sated needs do not end the appointment")
	assert_true(Stages.supports(Definition), "game-time stage progress respects frozen tutorial time")
	assert_eq(Stages.total_minutes(Definition), 110.0, "coaching covers the complete 110-minute window")


func test_daily_training_returns_after_previous_day_finished() -> void:
	var first := Policy.evaluate_definition(Definition, 8.0)
	var second := Policy.evaluate_definition(Definition, 32.0)
	assert_true(bool(second.eligible), "the appointment repeats next day, independent of tutorial completion")
	assert_false(first.occurrence_key == second.occurrence_key, "each day owns a separate routine occurrence")
	var completed := Stages.advance(Definition, Stages.normalize(Definition, first.occurrence_key), 110.0)
	var record := {}
	Stages.store_in_record(record, Definition, completed.checkpoint)
	assert_true(Stages.completed(Definition, Stages.for_record(Definition, first.occurrence_key, record)), "same-day stage progress is preserved")
	assert_false(Stages.completed(Definition, Stages.for_record(Definition, second.occurrence_key, record)), "previous completion never consumes tomorrow's appointment")


func test_training_beats_meal_and_does_not_replace_dads_workplace() -> void:
	var simulator := root.get_node("NpcWorldSimulation")
	assert_not_null(simulator.get_spot_definition(&"dad_training"), "normal world data discovery loads training without tutorial code")
	var record := {
		"scene_path": Definition.scene_path,
		"last_position": Definition.position,
		"node_state": {"social_stats": {"hp": 100.0, "hunger": 80.0, "sleep_need": 0.0, "boredom": 0.0}},
	}
	var candidate := Selector.find_best_definition(simulator.spot_definitions, &"dad", record, 8.0, simulator)
	assert_eq(candidate, Definition, "ordinary breakfast/idle choices cannot steal the appointment")
	candidate = Selector.find_best_definition(simulator.spot_definitions, &"dad", record, 10.0, simulator)
	assert_eq(candidate, Workplace, "Dad's unchanged 10:00 workplace duty remains authoritative")
	assert_true(Definition.priority < Workplace.priority, "the later work obligation keeps its original higher priority")


func test_spot_and_dummy_keep_desktop_positions() -> void:
	var yard := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	assert_eq(yard.get_node("PracticeDummy").position, Vector2(-760, 384), "existing dummy was moved left clear of the house")
	var spot := yard.get_node("DadTrainingSpot")
	assert_eq(spot.position, Definition.position, "offscreen and live coaching use the same position")
	assert_eq(spot.world_definition, Definition, "one resource is authoritative across loaded/unloaded scenes")
	assert_eq(spot.get_node(spot.practice_dummy_path), yard.get_node("PracticeDummy"), "facing follows the actual authored dummy")
	assert_false(Spot.complete_breakfast_departure(null, null), "departure helper rejects missing actors instead of fabricating travel")
	yard.free()
