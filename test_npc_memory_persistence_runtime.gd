extends "res://test/native_scene_tree_test.gd"

const Personality = preload("res://scripts/systems/npc_behavior/npc_personality_policy.gd")
const Utility = preload("res://scripts/systems/npc_behavior/npc_goal_utility_policy.gd")
const MomScene = preload("res://scenes/creatures/mom_npc.tscn")
var repository: NpcMemoryRuntimeRepositoryService
var world: Node
var clock: Node

class LocalLocations:
	extends Node
	var allow_commit := true
	var commits := 0
	func get_live_npc(_npc_id: String) -> Node:
		return null
	func get_current_scene_path() -> String:
		return "res://town.tscn"
	func update_simulated_social_pair(_first_id: String, _first: Dictionary, _second_id: String, _second: Dictionary) -> bool:
		if allow_commit:
			commits += 1
		return allow_commit

# This suite includes a real asynchronous SaveSystem load (the base runner is synchronous).
func _initialize() -> void:
	await process_frame
	var count := 0
	for method in get_method_list():
		var test_name := String(method.name)
		if not test_name.begins_with("test_"):
			continue
		_current_test = test_name
		before_each()
		await call(test_name)
		_free_test_nodes()
		count += 1
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("test_npc_memory_persistence_runtime.gd passed (%d tests)." % count)
	quit(0 if _failures.is_empty() else 1)

func before_each() -> void:
	repository = root.get_node("NpcMemoryRuntimeRepository")
	world = root.get_node("NpcWorldSimulation")
	clock = root.get_node("WorldTime")
	world.set_process(false)
	clock.auto_advance = false
	clock.set_total_hours(10.0)
	repository.apply_save_data({})

func _memory(id: String, event_type: StringName, partner: String, now: float = 10.0) -> NpcShortTermMemory:
	var memory := NpcShortTermMemory.new()
	add_child_autofree(memory)
	memory.set_process(false)
	repository.register_live_memory(id, memory, now)
	memory.remember_event(event_type, {"subject_id": partner, "target_id": id,
		"logical_action": "Harm" if event_type == &"harmed_by_actor" else "Talk", "now_game_hours": now})
	return memory

func _unload(id: String, now: float = 10.0) -> void:
	var token := String(repository.get_live_owner_descriptor(id).ownership_token)
	repository.unregister_live_memory(id, token, &"test", now)

func _record() -> Dictionary:
	return {"scene_path": "res://town.tscn", "last_position": Vector2.ZERO, "activity": {}, "action": {},
		"node_state": {"social_stats": {"talk_need": 90.0, "boredom": 50.0}, "world_simulation_profile": {}}}

func test_load_replaces_owners_and_rejects_outgoing_capture() -> void:
	var live := _memory("memory_a", &"harmed_by_actor", "memory_b")
	var old_token := String(repository.get_live_owner_descriptor("memory_a").ownership_token)
	var saved := repository.get_save_data()
	live.remember_event(&"conversation_completed", {"subject_id": "memory_c", "target_id": "memory_a", "logical_action": "Talk", "now_game_hours": 10.1})
	repository.apply_save_data(saved)
	assert_true(live.get_policy_snapshot(10.1).is_empty(), "outgoing observations are cleared")
	live.remember_event(&"conversation_completed", {"subject_id": "memory_stale", "target_id": "memory_a", "logical_action": "Talk", "now_game_hours": 10.1})
	assert_false(repository.unregister_live_memory("memory_a", old_token, &"exit", 10.1), "old exit cannot replace save")
	var replacement := NpcShortTermMemory.new()
	add_child_autofree(replacement)
	repository.register_live_memory("memory_a", replacement, 10.1)
	assert_eq(replacement.get_policy_snapshot(10.1).size(), 1, "only saved observation restores")
	assert_false(NpcSocialMemoryPolicy.new().evaluate_candidate(replacement, &"memory_b", 10.1).allowed, "restored harm still affects policy")

func test_actual_save_load_restores_clock_before_memory_and_clears_legacy_slot() -> void:
	var save: Node = root.get_node("SaveSystem")
	_memory("disk_a", &"harmed_by_actor", "disk_b")
	_unload("disk_a")
	var path: String = save.get_save_path("npc_memory_test")
	assert_true(save.save_game("npc_memory_test"), "save is written through actual SaveSystem")
	var on_disk: Dictionary = save.call("_read_save_file", path)
	assert_eq(int(on_disk.version), int(save.SAVE_VERSION), "save declares memory schema integration")
	clock.set_total_hours(50.0)
	repository.clear_all_runtime_memory()
	assert_true(save.load_game("npc_memory_test"), "saved slot starts loading")
	await save.load_finished
	assert_eq(clock.get_total_hours(), 10.0, "saved world clock restored")
	assert_eq(repository.get_policy_snapshot_for_npc("disk_a", 10.1).size(), 1, "memory is not expired against the outgoing clock")
	on_disk.erase("npc_memory")
	on_disk["version"] = 5
	assert_true(save.call("_write_save_file", path, on_disk), "write a legacy payload")
	assert_true(save.load_game("npc_memory_test"), "legacy save remains readable")
	await save.load_finished
	assert_true(repository.get_policy_snapshot_for_npc("disk_a").is_empty(), "legacy save clears previous slot memories")
	save.delete_save("npc_memory_test")

func test_snapshots_are_detached_and_reads_do_not_emit_or_instantiate_nodes() -> void:
	var memory := _memory("view_a", &"conversation_refused", "view_b")
	var changes := [0]
	memory.memory_changed.connect(func(): changes[0] += 1)
	var before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var snapshot := repository.get_policy_snapshot_for_npc("view_a", 10.1)
	snapshot[0]["subject_id"] = "modified"
	assert_eq(repository.get_policy_snapshot_for_npc("view_a", 10.1)[0].subject_id, "view_b", "caller cannot mutate live repository")
	repository.get_policy_snapshot_for_npc("view_a", 20.0)
	assert_eq(changes[0], 0, "policy reads emit no expiry signals")
	_unload("view_a")
	for i in 8:
		repository.get_policy_snapshot_for_npc("view_a", 10.1)
	assert_eq(Performance.get_monitor(Performance.OBJECT_NODE_COUNT), before, "cached reads create no memory or NPC nodes")

func test_hour_zero_cooldown_survives_import_without_restarting() -> void:
	var event := NpcMemoryEvent.create(&"conversation_refused", {"subject_id": "zero_b", "target_id": "zero_a", "logical_action": "Talk"}, 0.0)
	var snapshot := NpcShortTermMemory.sanitize_snapshot([event.to_dict()], 0.2)
	assert_eq(snapshot[0].last_updated_game_hours, 0.0, "zero is a real timestamp")
	assert_true(NpcSocialMemoryPolicy.new().evaluate_snapshot(snapshot, &"zero_b", 0.26).allowed, "cooldown expires at original quarter hour")

func test_offscreen_requester_memory_selects_an_alternative_without_writes() -> void:
	_memory("seeker", &"conversation_refused", "refuser")
	_unload("seeker")
	var records := {"seeker": _record(), "refuser": _record(), "alternative": _record()}
	var locations := LocalLocations.new()
	add_child_autofree(locations)
	var planner := NpcSocialPlanner.new()
	planner.begin_simulation_pass(records)
	var original := repository.get_save_data()
	var candidate := planner.choose_candidate(&"seeker", records.seeker, records, locations, {}, null, null, RandomNumberGenerator.new(), Callable(), null, 10.1, {
		"remembering_npc_id": "seeker", "memory_snapshot": repository.get_policy_snapshot_for_npc("seeker", 10.1),
		"memory_snapshot_provider": Callable(repository, "get_policy_snapshot_for_npc")})
	assert_eq(candidate.target_id, "alternative", "offscreen requester skips recent refuser")
	assert_eq(planner.get_last_selection_descriptor().suppressed_count, 1, "suppression remains partner specific")
	assert_eq(repository.get_save_data(), original, "candidate preview writes no memories")
	assert_eq(locations.commits, 0, "candidate preview commits no conversation")

func test_offscreen_recipient_harm_and_repeat_keep_distinct_decision_kinds() -> void:
	var harm := NpcMemoryEvent.create(&"harmed_by_actor", {"subject_id": "requester", "target_id": "recipient", "logical_action": "Harm"}, 10.0)
	var chat := NpcMemoryEvent.create(&"conversation_completed", {"subject_id": "requester", "target_id": "recipient", "logical_action": "Talk"}, 10.0)
	var planner := NpcSocialPlanner.new()
	var decline := planner.evaluate_simulated_recipient("requester", "recipient", _record(), {"favor": 100}, [harm.to_dict()], 10.1)
	assert_eq(decline.decision_kind, &"social_decline", "harm remains a decline despite high favor")
	var busy := planner.evaluate_simulated_recipient("requester", "recipient", _record(), {}, [chat.to_dict()], 10.1)
	assert_eq(busy.decision_kind, &"temporarily_unavailable", "recent conversation remains temporary")

func test_atomic_offscreen_completion_records_both_partners_once() -> void:
	var records := {"pair_a": _record(), "pair_b": _record()}
	var locations := LocalLocations.new()
	add_child_autofree(locations)
	locations.allow_commit = false
	assert_false(world.call("_complete_simulated_conversation", &"pair_a", "pair_b", records.pair_a, records, locations, "pair:test"), "failed pair update rejected")
	assert_true(repository.get_policy_snapshot_for_npc("pair_a").is_empty(), "failed commit produces no memory")
	locations.allow_commit = true
	assert_true(world.call("_complete_simulated_conversation", &"pair_a", "pair_b", records.pair_a, records, locations, "pair:test"), "pair commits")
	assert_eq(repository.get_policy_snapshot_for_npc("pair_a").size(), 1, "seeker remembers completion")
	assert_eq(repository.get_policy_snapshot_for_npc("pair_b").size(), 1, "recipient remembers completion")
	assert_true(world.call("_complete_simulated_conversation", &"pair_a", "pair_b", records.pair_a, records, locations, "pair:test"), "duplicate commit remains idempotent")
	assert_eq(locations.commits, 1, "duplicate applies no rewards")
	assert_eq(repository.get_policy_snapshot_for_npc("pair_a")[0].occurrence_count, 1, "duplicate does not inflate memory")
	assert_false(world.call("_complete_simulated_conversation", &"pair_a", "pair_b", records.pair_a, records, locations, "pair:again"), "fresh repeated conversation blocked by cooldown")

func test_target_failure_filters_ordinary_coarse_choices_but_keeps_schedules() -> void:
	var memory := NpcShortTermMemory.new()
	add_child_autofree(memory)
	repository.register_live_memory("target_npc", memory, 10.0)
	memory.remember_event(&"movement_failed", {"subject_id": "target_npc", "target_id": "failed_bench", "place_id": "res://town.tscn", "logical_action": "Rest", "now_game_hours": 10.0})
	_unload("target_npc")
	var definition := NpcSpotDefinition.new()
	definition.spot_id = &"failed_bench"
	definition.scene_path = "res://town.tscn"
	definition.state_name = &"Rest"
	definition.value_name = &"tired"
	definition.require_npc_value_threshold = true
	definition.need_threshold = 50.0
	var record := _record()
	record.node_state.social_stats.tired = 80.0
	assert_true(NpcActivitySelector.find_best_candidate({definition.spot_id: definition}, &"target_npc", record, 10.1, world).is_empty(), "failed ordinary target is skipped")
	definition.active_time_windows = [{"start_hour": 9.0, "end_hour": 12.0}]
	assert_false(NpcActivitySelector.find_best_candidate({definition.spot_id: definition}, &"target_npc", record, 10.1, world).is_empty(), "authoritative schedule bypasses optional memory filtering")

func test_personality_is_bounded_neutral_by_default_and_preserves_urgent_needs() -> void:
	assert_eq(Personality.normalize({"sociability": INF, "diligence": "invalid", "risk_tolerance": 10}), {"sociability": 0.0, "diligence": 0.0, "risk_tolerance": 1.0}, "invalid traits default and numeric traits clamp")
	var candidates: Array[Dictionary] = [Utility.candidate("food", "Eat", 95, 75, 50), Utility.candidate("chat", "LookForTalkTarget", 100, 70, 60)]
	assert_eq(Utility.rank(candidates, {"personality": {"sociability": 1.0}})[0].id, "food", "personality cannot outweigh urgent hunger")
	assert_eq(Utility.rank(candidates), Utility.rank(candidates, {"personality": {"sociability": 0.0, "diligence": 0.0, "risk_tolerance": 0.0}}), "neutral settings preserve ranking exactly")
	assert_true(Personality.goal_multiplier("Recreation", {"diligence": 1.0}) < 1.0, "diligence mildly reduces leisure bias")
	var scorer := NpcSocialCandidateScorer.new()
	var cautious := scorer.score_candidate(&"a", &"b", {"relationship": {"fear": 50}, "personality": {"risk_tolerance": -1.0}})
	var bold := scorer.score_candidate(&"a", &"b", {"relationship": {"fear": 50}, "personality": {"risk_tolerance": 1.0}})
	assert_true(float(bold.total_score) > float(cautious.total_score), "risk tolerance changes bounded fear ranking")
	assert_false(NpcSocialAcceptancePolicy.new().evaluate(&"a", &"b", {"relationship": {"fear": 90}, "personality": {"risk_tolerance": 1.0}}).accepted, "risk tolerance cannot override acceptance thresholds")
	var relaxed: Array[Dictionary] = [Utility.candidate("play", "Recreation", 80, 70, 50), Utility.candidate("chat", "LookForTalkTarget", 80, 70, 50)]
	assert_eq(Utility.rank(relaxed, {"personality": {"sociability": -1.0}})[0].id, "play", "less sociable NPC favors recreation when pressures match")
	assert_eq(Utility.rank(relaxed, {"personality": {"sociability": 1.0}})[0].id, "chat", "more sociable NPC favors company when pressures match")

func test_authored_personality_survives_location_roundtrip_and_matches_coarse_settings() -> void:
	var mom := MomScene.instantiate() as SocialNpc
	mom.npc_state_machine = mom.get_node("NpcStateMachine")
	mom.npc_state_machine.npc = mom
	var saved := mom.get_npc_location_save_data()
	assert_eq(saved.world_simulation_profile.personality.sociability, 0.35, "Mom has the initial authored profile")
	var record := {"node_state": saved}
	assert_eq(Utility.settings_from_record(record).personality, mom.npc_state_machine.get_goal_utility_settings().personality, "live and coarse use identical traits")
	mom.personality_traits = {}
	mom.apply_npc_location_save_data(saved)
	assert_eq(mom.get_personality_traits().sociability, 0.35, "location restore preserves personality")
	mom.free()

func test_live_binding_reconnects_after_loading_in_the_same_scene() -> void:
	var packed := load("res://scenes/creatures/npc/stateful_social_npc.tscn") as PackedScene
	var actor := packed.instantiate() as SocialNpc
	actor.location_id = &"bound_a"
	actor.relationship_id = &"bound_a"
	actor.use_npc_location_tracking = false
	actor.listen_to_event_bus = false
	actor.show_name_tag = false
	add_child_autofree(actor)
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	var memory: NpcShortTermMemory = actor.npc_state_machine.short_term_memory
	memory.remember_event(&"harmed_by_actor", {"subject_id": "bound_b", "target_id": "bound_a", "logical_action": "Harm", "now_game_hours": 10.0})
	var save: Node = root.get_node("SaveSystem")
	assert_true(save.save_game("npc_memory_binding_test"), "live bound actor saves")
	var old_token := String(repository.get_live_owner_descriptor("bound_a").ownership_token)
	assert_true(save.load_game("npc_memory_binding_test"), "same-scene load starts")
	await save.load_finished
	assert_true(repository.has_live_owner("bound_a"), "surviving binding reclaims ownership")
	assert_true(String(repository.get_live_owner_descriptor("bound_a").ownership_token) != old_token, "new ownership token after load")
	assert_eq(memory.get_policy_snapshot(10.0).size(), 1, "surviving live memory restores saved observation")
	var replacement := NpcShortTermMemory.new()
	add_child_autofree(replacement)
	var new_owner := repository.register_live_memory("bound_a", replacement, 10.0)
	actor.npc_state_machine.memory_runtime_binding.restore_after_save_load()
	assert_eq(repository.get_live_owner_descriptor("bound_a").ownership_token, new_owner.ownership_token, "outgoing binding cannot steal a restored owner")
	save.delete_save("npc_memory_binding_test")
