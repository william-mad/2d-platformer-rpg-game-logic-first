extends "res://test/native_scene_tree_test.gd"

const Queue = preload("res://scripts/systems/npc_decision_queue.gd")
const World = preload("res://scripts/systems/npc_world_simulation.gd")


class RecordingWorld:
	extends World
	var advanced: Array[String] = []
	var transaction_usec: int = 0
	var record_social_phase: bool = false
	func simulate_now(ids: PackedStringArray = PackedStringArray()) -> void:
		if record_social_phase:
			for npc_id in ids:
				advanced.append(("social:" if _processing_deferred_social_decision else "schedule:") + npc_id)
				if npc_id == "a" and not _processing_deferred_social_decision:
					_social_decision_queue.request(npc_id)
		else:
			advanced.append_array(Array(ids))
		if transaction_usec > 0:
			OS.delay_usec(transaction_usec)
	func _defer_simulation_while_world_progression_locked(_mark_dirty: bool = true) -> bool:
		return false


class CountingLocations:
	extends Node
	var queried_ids: Array[String] = []
	func get_live_npc(npc_id: String) -> Node:
		queried_ids.append(npc_id)
		return null


func _record(scene_path: String) -> Dictionary:
	return {
		"scene_path": scene_path, "activity": {}, "pending_travel": {},
		"node_state": {"social_stats": {"hp": 100.0, "disabled": 0.0, "talk_need": 100.0}},
	}


func test_queue_coalesces_and_prevents_repeated_actor_starvation() -> void:
	var queue := Queue.new()
	queue.request("b")
	queue.request("a")
	queue.request("a")
	assert_eq(queue.size(), 2, "duplicates coalesce")
	assert_eq(queue.take_next(), "a", "stable order")
	var generation := queue.generation
	queue.request("a")
	assert_eq(queue.take_next(), "b", "existing actor runs before a new repeat")
	assert_eq(queue.generation, generation, "one allocation cycle")
	assert_eq(queue.take_next(), "a", "repeat runs in next cycle")
	assert_true(queue.generation > generation, "new cycle allows new social allocation")
	queue.clear()
	assert_eq(queue.take_next(), "", "save/reset clears stale queued actors")


func test_frame_count_limit_keeps_pending_decisions() -> void:
	var world := RecordingWorld.new()
	world.decision_npcs_per_frame = 2
	world.decision_budget_milliseconds = 10.0
	for npc_id in ["c", "a", "b"]:
		world._decision_queue.request(npc_id)
	world._process_queued_decisions()
	assert_eq(world.advanced, ["a", "b"], "at most two actors in this frame")
	assert_eq(world.get_decision_queue_debug_descriptor().queued_npcs, 1, "remaining actor stays queued")
	world._process_queued_decisions()
	assert_eq(world.advanced, ["a", "b", "c"], "next frame finishes remaining work")
	world.free()


func test_time_budget_stops_between_atomic_transactions() -> void:
	var world := RecordingWorld.new()
	world.decision_npcs_per_frame = 8
	world.decision_budget_milliseconds = 0.1
	world.transaction_usec = 400
	world._decision_queue.request("a")
	world._decision_queue.request("b")
	world._process_queued_decisions()
	assert_eq(world.advanced, ["a"], "one transaction finishes before yielding")
	assert_eq(world.get_decision_queue_debug_descriptor().queued_npcs, 1, "budget does not drop pending work")
	world.free()


func test_schedule_phase_finishes_before_social_allocation() -> void:
	var world := RecordingWorld.new()
	world.record_social_phase = true
	world.decision_npcs_per_frame = 1
	world._decision_queue.request("a")
	world._decision_queue.request("b")
	world._process_queued_decisions()
	world._decision_queue.request("c")
	world._process_queued_decisions()
	world._process_queued_decisions()
	assert_eq(world.advanced, ["schedule:a", "schedule:b", "social:a"], "social waits for existing obligations and precedes new dirty cycle")
	world.free()


func test_scene_index_skips_remote_queries_but_revalidates_local_targets() -> void:
	var planner := NpcSocialPlanner.new()
	var locations := CountingLocations.new()
	var records := {"seeker": _record("res://town.tscn"), "local": _record("res://town.tscn")}
	for index in 100:
		records["remote_%d" % index] = _record("res://forest.tscn")
	planner.begin_simulation_pass(records)
	var rng := RandomNumberGenerator.new()
	var candidate := planner.choose_candidate(&"seeker", records.seeker, records, locations, {}, null, null, rng)
	assert_eq(candidate.get("target_id", ""), "local", "same candidate as ordinary selection")
	for queried_id in locations.queried_ids:
		assert_false(queried_id.begins_with("remote_"), "remote NPC never reaches live availability")
	records.local.activity = {"state_name": "Sleep"}
	candidate = planner.choose_candidate(&"seeker", records.seeker, records, locations, {}, null, null, rng)
	assert_true(candidate.is_empty(), "index does not cache execution availability")
	planner.end_simulation_pass()
	locations.free()


func test_social_pair_cannot_be_reused_in_later_frame_of_cycle() -> void:
	var planner := NpcSocialPlanner.new()
	var locations := CountingLocations.new()
	var records := {"a": _record("res://town.tscn"), "b": _record("res://town.tscn")}
	planner.begin_simulation_pass(records)
	var reservation := planner.reserve_pair("a", records.a, "b", records.b, locations, 60)
	assert_true(reservation.accepted, "pair reservation accepted")
	planner.finish_session(reservation.session_id, true)
	var used := planner.get_used_participants_snapshot()
	planner.end_simulation_pass()
	planner.begin_simulation_pass(records, used)
	assert_false(planner.get_participant_availability("b", records.b, locations, 60, true).accepted, "target cannot become a second seeker next frame")
	planner.end_simulation_pass()
	locations.free()


func test_activity_index_preserves_owner_rules_and_winner() -> void:
	var world := World.new()
	var public_spot := NpcSpotDefinition.new()
	public_spot.spot_id = &"public"
	public_spot.state_name = &"Work"
	public_spot.priority = 10
	var owned_spot := public_spot.duplicate() as NpcSpotDefinition
	owned_spot.spot_id = &"owned"
	owned_spot.owner_ids = [&"worker"]
	owned_spot.priority = 20
	var other_spot := public_spot.duplicate() as NpcSpotDefinition
	other_spot.spot_id = &"other"
	other_spot.called_npc_ids = [&"other_worker"]
	other_spot.priority = 100
	world.spot_definitions = {public_spot.spot_id: public_spot, owned_spot.spot_id: owned_spot, other_spot.spot_id: other_spot}
	world._build_activity_candidate_index()
	var indexed := world._get_indexed_activity_definitions(&"worker")
	assert_eq(indexed.size(), 2, "unrelated private work is excluded")
	assert_true(indexed.has(&"public") and indexed.has(&"owned"), "public and assigned work stay available")
	world.free()


func test_runtime_queue_checks_due_sleep_before_social_commit() -> void:
	var locations := root.get_node("NpcLocations")
	var world := root.get_node("NpcWorldSimulation")
	var saved_records: Dictionary = locations.npc_records.duplicate(true)
	var saved_live: Dictionary = locations.live_npcs.duplicate()
	var saved_definitions: Dictionary = world.spot_definitions.duplicate()
	var saved_reservations: Dictionary = world.spot_reservations.duplicate(true)
	world.set_process(false)
	world._decision_queue.clear()
	world._social_decision_queue.clear()
	locations.live_npcs.clear()
	locations.npc_records = {
		"budget_a": _record("res://budget_room.tscn"),
		"budget_b": _record("res://budget_room.tscn"),
	}
	var now := float(root.get_node("WorldTime").get_snapshot().total_hours)
	for npc_id in locations.npc_records:
		locations.npc_records[npc_id]["npc_id"] = npc_id
		locations.npc_records[npc_id]["last_simulated_total_hours"] = now
	var bed := NpcSpotDefinition.new()
	bed.spot_id = &"budget_bed"
	bed.state_name = &"Sleep"
	bed.scene_path = "res://budget_room.tscn"
	bed.owner_ids = [&"budget_b"]
	bed.priority = 100
	world.spot_definitions = {bed.spot_id: bed}
	world.spot_reservations.clear()
	world.call("_sync_spot_claim_count_cache")
	world.decision_npcs_per_frame = 1
	world.call("_run_queued_simulation")
	world.call("_process_queued_decisions")
	assert_eq(int(world.get_decision_queue_debug_descriptor().queued_social_seekers), 1, "first actor previews but does not commit social")
	world.call("_process_queued_decisions")
	assert_eq(String(locations.npc_records.budget_b.get("activity", {}).get("state_name", "")), "Sleep", "second actor starts due sleep before social allocation")
	world.call("_process_queued_decisions")
	assert_eq(float(locations.npc_records.budget_a.node_state.social_stats.talk_need), 100.0, "no conversation reward with the now-sleeping target")
	locations.npc_records = saved_records
	locations.live_npcs = saved_live
	world.spot_definitions = saved_definitions
	world.spot_reservations = saved_reservations
	world.call("_sync_spot_claim_count_cache")
	world._decision_queue.clear()
	world._social_decision_queue.clear()
