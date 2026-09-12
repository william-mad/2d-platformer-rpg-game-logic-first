extends "res://test/native_scene_tree_test.gd"

const Utility = preload("res://scripts/systems/npc_behavior/npc_goal_utility_policy.gd")
var machine: EligibleMachine
var world: Node


class EligibleMachine:
	extends NpcStateMachine
	var food_available := true
	func _has_available_need_source(_state: StringName, _value: StringName = &"") -> bool:
		return food_available
	func _has_available_autonomous_talk_target(_rule: Dictionary) -> bool:
		return true
	func _can_start_look_for_talk_target() -> bool:
		return true


func before_each() -> void:
	world = root.get_node("NpcWorldSimulation")
	world.set_process(false)
	root.get_node("WorldTime").set_process(false)
	var actor := CharacterBody2D.new()
	machine = EligibleMachine.new()
	machine.active = false
	machine.name = "NpcStateMachine"
	var controller := NpcBehaviorController.new()
	controller.name = "NpcBehaviorController"
	machine.add_child(controller)
	for action in ["Idle", "Eat", "Recreation", "LookForTalkTarget", "DisabledDead", "Work", "Talk"]:
		var state := NpcState.new()
		state.name = action
		machine.add_child(state)
	var rest := NpcStateRest.new()
	rest.name = "Rest"
	machine.add_child(rest)
	actor.add_child(machine)
	add_child_autofree(actor)
	machine.bind_npc(actor)
	machine.initialize_states()
	machine.state_history = [machine.get_state(&"Idle")]
	machine.goal_utility_mode = Utility.Mode.ENABLED
	machine.values["hunger"] = 96.0
	machine.values["tired"] = 55.0
	machine.values["talk_need"] = 100.0


func test_physical_urgency_and_stable_ties_are_pure() -> void:
	var candidates: Array[Dictionary] = [
		Utility.candidate("chat", "LookForTalkTarget", 100, 70, 60),
		Utility.candidate("food", "Eat", 95, 75, 50),
	]
	var original := candidates.duplicate(true)
	assert_eq(Utility.rank(candidates)[0].id, "food", "urgent hunger outranks chat")
	assert_eq(candidates, original, "policy never mutates candidates")
	var tied: Array[Dictionary] = [Utility.candidate("b", "Rest", 80, 50, 15), Utility.candidate("a", "Rest", 80, 50, 15)]
	assert_eq(Utility.rank(tied)[0].id, "a", "stable ID breaks exact ties")
	tied.reverse()
	assert_eq(Utility.rank(tied)[0].id, "a", "input ordering cannot change ties")
	assert_eq(Utility.mode({"mode": 2.0}), Utility.Mode.ENABLED, "JSON numeric modes survive load")
	assert_eq(Utility.mode({"mode": 2.5}), Utility.Mode.OFF, "invalid mode fails closed")


func test_shadow_preserves_legacy_choice_rng_and_sessions() -> void:
	machine.goal_utility_mode = Utility.Mode.SHADOW
	var rest := machine.get_state(&"Rest") as NpcStateRest
	var rng_state := rest.choice_rng.state
	var session := machine.get_active_action_descriptor()
	var selected: Dictionary = machine.call("_find_best_matching_rule", {})
	assert_eq(selected.state, "LookForTalkTarget", "shadow keeps priority-based social choice")
	assert_eq(machine.get_goal_utility_debug_descriptor().utility_id, "hungry", "shadow reports alternative hunger goal")
	assert_eq(rest.choice_rng.state, rng_state, "shadow does not enumerate randomized targets")
	assert_eq(machine.get_active_action_descriptor(), session, "comparison creates no action")


func test_live_selection_filters_unavailable_and_preserves_emergencies() -> void:
	assert_eq(machine.call("_find_best_matching_rule", {}).state, "Eat", "eligible urgent hunger beats optional social need")
	machine.food_available = false
	assert_eq(machine.call("_find_best_matching_rule", {}).state, "LookForTalkTarget", "unavailable food is not a utility candidate")
	machine.food_available = true
	machine.values["hp"] = 0.0
	assert_eq(machine.call("_find_best_matching_rule", {}).state, "DisabledDead", "emergency keeps priority authority")


func test_busy_actions_and_talk_overlay_do_not_enter_utility_lane() -> void:
	machine.state_history = [machine.get_state(&"Work")]
	assert_true(machine.call("_find_best_matching_rule", {}).is_empty(), "idle utility cannot reconsider committed work")
	machine.state_history = [machine.get_state(&"Idle")]
	machine.value_state_rules["explicit_talk"] = {"value": "talk_need", "state": "Talk", "at_least": 50, "priority": 80, "behavior_source": "social_ai"}
	assert_eq(machine.call("_find_best_matching_rule", {}).state, "Talk", "Talk overlay retains existing lane")


func _record(mode: int = Utility.Mode.ENABLED) -> Dictionary:
	return {"node_state": {"social_stats": {"hunger": 96.0, "tired": 85.0, "talk_need": 100.0}, "world_simulation_profile": {"goal_utility": {"mode": mode}}}}


func _spot(id: String, action: String, value: String, threshold: float, priority: int) -> NpcSpotDefinition:
	var definition := NpcSpotDefinition.new()
	definition.spot_id = StringName(id)
	definition.state_name = StringName(action)
	definition.value_name = StringName(value)
	definition.need_threshold = threshold
	definition.priority = priority
	return definition


func test_coarse_utility_keeps_authored_schedule_and_capacity_rules() -> void:
	var eat := _spot("utility_food", "Eat", "hunger", 75, 10)
	var rest := _spot("utility_rest", "Rest", "tired", 50, 15)
	var definitions := {eat.spot_id: eat, rest.spot_id: rest}
	var selected := NpcActivitySelector.find_best_candidate(definitions, &"utility_npc", _record(), 9.0, world)
	assert_eq(selected.definition, eat, "coarse needs use the same physical-urgency policy")
	assert_eq(NpcActivitySelector.find_best_candidate(definitions, &"utility_npc", _record(Utility.Mode.SHADOW), 9.0, world).definition, rest, "coarse shadow preserves legacy selection")
	world.spot_claim_counts[eat.spot_id] = 1
	assert_eq(NpcActivitySelector.find_best_candidate(definitions, &"utility_npc", _record(), 9.0, world).definition, rest, "full spot remains unavailable")
	world.spot_claim_counts.erase(eat.spot_id)
	rest.active_time_windows = [{"start_hour": 8.0, "end_hour": 12.0}]
	assert_eq(NpcActivitySelector.find_best_candidate(definitions, &"utility_npc", _record(), 9.0, world).definition, rest, "authored schedule is not rescored as an ordinary need")


func test_social_admission_changes_only_for_enabled_ordinary_needs() -> void:
	var eat := _spot("utility_food", "Eat", "hunger", 75, 50)
	var candidate := {"definition": eat}
	assert_true(world.call("_idle_goal_social_blocker", &"utility_npc", _record(), candidate, 50) > 60, "urgent hunger blocks optional social start")
	assert_eq(world.call("_idle_goal_social_blocker", &"utility_npc", _record(Utility.Mode.SHADOW), candidate, 50), 50, "shadow keeps social admission unchanged")
	eat.active_time_windows = [{"start_hour": 8.0, "end_hour": 12.0}]
	assert_eq(world.call("_idle_goal_social_blocker", &"utility_npc", _record(), candidate, 50), 50, "authored meal schedule keeps its own admission priority")


func test_rescoring_a_need_cannot_jump_a_pending_event() -> void:
	machine.values["hunger"] = 80.0
	machine.values["tired"] = 99.0
	machine.values["talk_need"] = 0.0
	machine.value_state_rules["pending_event"] = {"value": "hunger", "state": "Work", "at_least": 0, "priority": 35, "behavior_source": "event_reaction"}
	assert_eq(machine.call("_find_best_matching_rule", {}).state, "Work", "utility Rest priority 15 cannot jump pending event priority 35")
