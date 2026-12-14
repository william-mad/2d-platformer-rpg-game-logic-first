extends SceneTree

const PREP_SPOT_ID := &"mom_eat_prep"
const FOOD_SPOT_ID := &"mom_eat"
const DAD_FOOD_SPOT_ID := &"dad_meal_eat"
const MAID_FOOD_SPOT_ID := &"maid_meal_eat"
const PLAYER_FOOD_SPOT_ID := &"player_meal_eat"
const TABLE_CLEANUP_SPOT_ID := &"mom_meal_table_cleanup"
const STAGE_PREP := "prep_work"
const STAGE_FOOD := "food"
const STAGE_CLEANUP := "cleanup_work"

var _failures: Array[String] = []


class MockLocations:
	extends Node

	var finished: bool = false
	var updated_records: Dictionary = {}
	var current_scene_path: String = "res://scenes/testscenes/realtest1.tscn"

	func is_npc_live(_npc_id: String) -> bool:
		return false

	func get_live_npc(_npc_id: String) -> Node:
		return null

	func get_current_scene_path() -> String:
		return current_scene_path

	func update_simulated_record(npc_id: String, record: Dictionary) -> void:
		updated_records[npc_id] = record.duplicate(true)

	func finish_scheduled_activity(
		_npc_id: String,
		_return_scene_path: String,
		_return_position: Vector2
	) -> bool:
		finished = true
		return true


class MockLiveMachine:
	extends Node

	var values := {
		"hunger": 50.0,
	}
	var current_state: Node
	var assigned_invitation_spot: Node2D
	var assigned_priority: int = -1
	var assigned_descriptor: Dictionary = {}
	var assignment_request_count: int = 0

	func get_value(value_name: StringName) -> float:
		return float(values.get(String(value_name), 0.0))

	func assign_invitation_spot(new_target: Node2D, request_priority: int = 75) -> bool:
		assigned_invitation_spot = new_target
		assigned_priority = request_priority
		if current_state == null:
			current_state = Node.new()
			add_child(current_state)
		current_state.name = "InvitePlayer"
		return true

	func request_action_from_descriptor(descriptor: Dictionary, live_target: Node2D) -> bool:
		assignment_request_count += 1
		assigned_descriptor = descriptor.duplicate(true)
		assigned_invitation_spot = live_target
		assigned_priority = int(descriptor.get("priority", -1))
		if current_state == null:
			current_state = Node.new()
			add_child(current_state)
		current_state.name = "InvitePlayer"
		return true


class MockLiveEatSpot:
	extends Node2D

	var accepts_eat: bool = true

	func can_serve_npc_need(
		_npc_node: Node2D,
		_requested_state_name: StringName,
		_requested_value_name: StringName = &""
	) -> bool:
		return accepts_eat


class MockMealSyncSpot:
	extends Node2D

	var value_update_count: int = 0
	var meal_state_update_count: int = 0

	func apply_world_spot_value(_spot_id: StringName, _value: float) -> void:
		value_update_count += 1

	func apply_world_meal_cycle_state(
		_controller_spot_id: StringName,
		_state: Dictionary
	) -> void:
		meal_state_update_count += 1


class MockMealPlayer:
	extends Node2D

	var hunger: float = 50.0
	var inventory := InventoryModel.new()

	func _init() -> void:
		add_to_group("player")

	func can_eat() -> bool:
		return hunger > 0.0

	func get_inventory() -> InventoryModel:
		return inventory


class MockMagicLessonSpot:
	extends Node2D

	var active: bool = false
	var started_count: int = 0
	var active_session_id: String = ""

	func is_lesson_spot_enabled() -> bool:
		return true

	func can_start_lesson(_inviter: Node2D, _player: Node2D) -> bool:
		return true

	func is_lesson_active_for(_inviter: Node2D, _player: Node2D) -> bool:
		return active

	func get_active_lesson_session_id() -> String:
		return active_session_id

	func start_lesson(
		_inviter: Node2D,
		_player: Node2D,
		expected_session_id: String = ""
	) -> Dictionary:
		started_count += 1
		active = true
		active_session_id = expected_session_id
		return {"accepted": true, "reason": "started"}


func _initialize() -> void:
	await process_frame
	_run_tests()
	if _failures.is_empty():
		print("NPC world simulation runtime tests passed.")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	quit(1)


func _run_tests() -> void:
	var simulator := root.get_node_or_null("NpcWorldSimulation")
	var world_time := root.get_node_or_null("WorldTime")
	var locations := root.get_node_or_null("NpcLocations")
	if simulator == null:
		_fail("NpcWorldSimulation autoload is missing.")
		return
	if world_time == null:
		_fail("WorldTime autoload is missing.")
		return
	if locations == null:
		_fail("NpcLocations autoload is missing.")
		return

	world_time.set("auto_advance", false)
	_test_atomic_multi_item_transfer()
	var prep_definition := simulator.call(
		"get_spot_definition",
		PREP_SPOT_ID
	) as NpcSpotDefinition
	if prep_definition == null:
		_fail("Mom's meal-cycle controller definition is missing.")
		return
	var original_infinite_storage := prep_definition.meal_cycle_infinite_ingredient_storage
	var original_storage_batches := prep_definition.meal_cycle_storage_batches_per_prep
	var original_next_spot_value := prep_definition.next_spot_value_when_done
	_test_infinite_storage_supplies_and_spends(simulator, world_time)
	prep_definition.meal_cycle_infinite_ingredient_storage = false
	prep_definition.next_spot_value_when_done = 0.0
	_test_no_ingredients_create_no_food(simulator, world_time)
	_test_breakfast_stage_order(simulator, world_time)
	_test_meal_specific_prep_owners(simulator, world_time)
	_test_meal_specific_food_owners(simulator, world_time)
	_test_late_food_calls_eaters(simulator, world_time)
	_test_early_cleanup_is_not_scheduled_twice(simulator, world_time)
	_test_completion_after_cleanup_does_not_reopen_meal(simulator, world_time)
	_test_recipe_quantity_above_100_is_not_clamped(simulator, world_time)
	_test_supply_and_reservation_safety(simulator, world_time)
	_test_meal_save_load_and_legacy_migration(simulator, world_time)
	_test_skipped_time_forces_cleanup(simulator, world_time)
	_test_cleanup_owner_filter(simulator, world_time)
	_test_cleanup_work_is_faster_than_prep(simulator, world_time)
	_test_shared_food_seats_and_split_cleanup(simulator, world_time)
	_test_live_meal_food_batches_shared_seat_sync(simulator, world_time)
	_test_split_cleanup_save_load_and_legacy_restore(simulator, world_time)
	_test_sated_meal_owner_is_not_called_again(simulator, world_time)
	_test_offscreen_eating_consumes_food_one_to_one(simulator, world_time)
	_test_live_eat_resume_revalidates_spot_and_hunger(simulator)
	prep_definition.meal_cycle_infinite_ingredient_storage = original_infinite_storage
	prep_definition.meal_cycle_storage_batches_per_prep = original_storage_batches
	prep_definition.next_spot_value_when_done = original_next_spot_value
	_test_activity_selector_delegate_matches_helper(simulator)
	_test_sleep_wake_delegate_routes_home(simulator)
	_test_sleep_window_skip_routes_to_bed(simulator)
	_test_mom_bedtime_outprioritizes_midnight_social_need(simulator)
	_test_dad_bedtime_selects_his_side(simulator)
	_test_magic_lesson_can_interrupt_afternoon_work(simulator)
	_test_magic_lesson_invite_targets_live_player_scene(simulator)
	_test_accepted_magic_lesson_resume_assigns_invite_state(simulator, world_time, locations)
	_test_magic_lesson_invite_waits_for_acceptance(simulator)
	_test_loaded_afternoon_save_tick_is_stable(simulator, world_time, locations)
	_test_offscreen_starvation_damages_at_hunger_cap(simulator)
	_test_needs_simulator_determinism_and_clamping()


func _reset_meal_cycle(simulator: Node, world_time: Node, total_hours: float) -> Dictionary:
	world_time.call("set_total_hours", total_hours)
	simulator.spot_runtime_states.clear()
	simulator.call("_initialize_definition_runtime_states")
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	return simulator.call("get_meal_cycle_state", PREP_SPOT_ID)


func _supply_meal_batches(simulator: Node, batch_count: int) -> InventoryModel:
	var source := InventoryModel.new()
	var add_result := source.add(&"raw_slime_meat", batch_count)
	_expect_true(add_result.success, "meal test source ingredients can be created")
	var result = simulator.call(
		"supply_meal_cycle_recipe_batches",
		PREP_SPOT_ID,
		source,
		batch_count
	) as InventoryResult
	_expect_true(result != null and result.success, "meal recipe batches can be supplied")
	return source


func _complete_split_cleanup(simulator: Node) -> void:
	simulator.call("set_meal_cycle_cleanup_spot_value", PREP_SPOT_ID, 0.0)
	simulator.call("set_meal_cycle_cleanup_spot_value", TABLE_CLEANUP_SPOT_ID, 0.0)


func _test_infinite_storage_supplies_and_spends(
	simulator: Node,
	world_time: Node
) -> void:
	var state := _reset_meal_cycle(simulator, world_time, 6.0)
	_expect_true(bool(state.get("ingredient_storage_infinite", false)), "Mom meal prep uses infinite storage")
	_expect_equal(int(state.get("ingredient_storage_batches_per_prep", 0)), 4, "storage restocks four batches per prep")
	_expect_true(bool(state.get("work_call_active", false)), "storage stock starts scheduled preparation")
	_expect_false(bool(state.get("waiting_for_ingredients", true)), "infinite storage never waits for character ingredients")
	_expect_equal(int(state.get("reserved_recipe_batches", 0)), 4, "storage recipe stock is reserved through the existing pantry")

	var pantry := InventoryModel.new()
	var pantry_load := pantry.apply_save_data(state.get("ingredient_inventory", {}))
	_expect_true(pantry_load.success, "infinite storage uses persistent InventoryModel data")
	_expect_equal(pantry.get_quantity(&"raw_slime_meat"), 4, "storage contains exactly four prep batches")
	_expect_equal(pantry.get_reserved_quantity(&"raw_slime_meat"), 4, "all restocked ingredients belong to active prep")

	var character_inventory := InventoryModel.new()
	character_inventory.add(&"raw_slime_meat", 1)
	var supply_result = simulator.call(
		"supply_meal_cycle_recipe_batches",
		PREP_SPOT_ID,
		character_inventory,
		1
	) as InventoryResult
	_expect_false(supply_result != null and supply_result.success, "character inventory cannot supply configured infinite storage")
	_expect_equal(character_inventory.get_quantity(&"raw_slime_meat"), 1, "rejected character supply transfers nothing")

	var player := MockMealPlayer.new()
	player.inventory.add(&"raw_slime_meat", 1)
	var waiting_state := state.duplicate(true)
	waiting_state["work_call_active"] = false
	waiting_state["waiting_for_ingredients"] = true
	var spot := NpcWorkSpot.new()
	spot.world_definition = simulator.call("get_spot_definition", PREP_SPOT_ID)
	spot.eat_world_definition = simulator.call("get_spot_definition", FOOD_SPOT_ID)
	spot.call("_apply_meal_cycle_state", waiting_state)
	_expect_false(bool(spot.call("_player_can_supply_meal_ingredients", player)), "meal spot offers no character-to-storage transfer")
	spot.free()
	player.free()

	var saved: Dictionary = simulator.call("get_save_data")
	simulator.call("apply_save_data", saved)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_true(bool(state.get("work_call_active", false)), "active storage-backed prep survives save/load")
	_expect_equal(int(state.get("reserved_recipe_batches", 0)), 4, "storage reservation survives save/load")

	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_FOOD, "storage-backed prep completes normally")
	_expect_approx(float(state.get("food_value", 0.0)), 2000.0, 0.001, "four storage batches create 2000 meal points")
	pantry = InventoryModel.new()
	pantry_load = pantry.apply_save_data(state.get("ingredient_inventory", {}))
	_expect_true(pantry_load.success, "spent storage remains valid persistent inventory data")
	_expect_equal(pantry.get_quantity(&"raw_slime_meat"), 0, "preparation spends storage food")
	_expect_equal(pantry.get_all_reservations().size(), 0, "preparation clears the storage reservation")

	saved = simulator.call("get_save_data")
	simulator.call("apply_save_data", saved)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_approx(float(state.get("food_value", 0.0)), 2000.0, 0.001, "larger storage-backed meal survives save/load")


func _test_no_ingredients_create_no_food(simulator: Node, world_time: Node) -> void:
	var state := _reset_meal_cycle(simulator, world_time, 6.0)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "06:00 requests preparation")
	_expect_false(bool(state.get("work_call_active", true)), "prep waits without ingredients")
	_expect_true(bool(state.get("waiting_for_ingredients", false)), "missing ingredients are explicit")
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "invalid completion remains preparation")
	_expect_false(bool(state.get("food_available", true)), "invalid completion creates no free food")


func _test_breakfast_stage_order(simulator: Node, world_time: Node) -> void:
	var state := _reset_meal_cycle(simulator, world_time, 6.0)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "06:00 starts breakfast prep")
	_expect_equal(state.get("meal", ""), "breakfast", "06:00 assigns breakfast")
	_expect_false(bool(state.get("work_call_active", true)), "06:00 waits for pantry stock")
	_expect_equal(float(state.get("value", 0.0)), 100.0, "06:00 sets work to 100")

	var source := _supply_meal_batches(simulator, 3)
	_expect_equal(source.get_quantity(&"raw_slime_meat"), 0, "supplied ingredients leave source inventory")
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_true(bool(state.get("work_call_active", false)), "supply activates prep work")
	_expect_equal(int(state.get("reserved_recipe_batches", 0)), 3, "three batches are reserved")
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_FOOD, "prep completion switches to food")
	_expect_true(bool(state.get("food_available", false)), "prep completion makes food available")
	_expect_false(bool(state.get("meal_called", false)), "food ready does not call eaters early")
	_expect_false(bool(state.get("meal_window_open", true)), "food readiness does not open the social window")
	_expect_approx(float(state.get("food_value", 0.0)), 90.0, 0.001, "three batches create 90 points")
	_expect_approx(float(state.get("food_limit", 0.0)), 90.0, 0.001, "dynamic limit matches batch")
	_expect_approx(float(simulator.call("get_spot_value", FOOD_SPOT_ID, 0.0)), 90.0, 0.001, "food mirror has 90 points")
	var food_definition = simulator.call("get_spot_definition", FOOD_SPOT_ID)
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_is_available", food_definition)),
		"NPC food definition remains unavailable before the call"
	)
	var player := MockMealPlayer.new()
	var spot := NpcMealPhaseSpot.new()
	spot.world_definition = simulator.call("get_spot_definition", PLAYER_FOOD_SPOT_ID)
	spot.eat_world_definition = spot.world_definition
	spot.call("_apply_meal_cycle_state", state)
	_expect_true(bool(spot.call("_player_can_eat", player)), "player may eat physical food before call")
	spot.free()
	player.free()

	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_true(bool(state.get("meal_window_open", false)), "07:00 opens breakfast window")
	_expect_true(bool(state.get("meal_called", false)), "07:00 calls breakfast food owners")
	var owner_data = state.get("owner_meal_data", {})
	_expect_true(owner_data is Dictionary and owner_data.has("mom"), "breakfast stores mom meal data")
	_expect_true(owner_data is Dictionary and owner_data.has("dad"), "breakfast stores dad meal data")
	_expect_true(owner_data is Dictionary and owner_data.has("maid"), "breakfast stores maid meal data")
	_expect_true(owner_data is Dictionary and owner_data.has("player"), "breakfast stores player meal data")
	var dad_food_definition = simulator.call("get_spot_definition", DAD_FOOD_SPOT_ID)
	var maid_food_definition = simulator.call("get_spot_definition", MAID_FOOD_SPOT_ID)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", dad_food_definition, &"dad", 7.0)),
		"breakfast calls Dad to eat"
	)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", maid_food_definition, &"maid", 7.0)),
		"breakfast calls the Maid to eat"
	)
	if owner_data is Dictionary and owner_data.has("mom"):
		_expect_false(bool(owner_data["mom"].get("has_had_breakfast", true)), "mom starts as not having breakfast")

	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "08:00 forces cleanup")
	_expect_equal(state.get("meal", ""), "breakfast", "cleanup keeps breakfast as current meal")
	_expect_equal(float(state.get("value", 0.0)), 100.0, "cleanup starts with 100 work")
	_expect_false(bool(state.get("food_available", true)), "cleanup clears food availability")
	_expect_false(bool(state.get("meal_window_open", true)), "cleanup closes the meal window")

	_complete_split_cleanup(simulator)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "cleanup completion returns to prep stage")
	_expect_equal(float(state.get("value", 0.0)), 100.0, "cleanup completion resets prep work")
	_expect_false(bool(state.get("work_call_active", true)), "reset prep waits for next scheduled call")


func _test_late_food_calls_eaters(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	var pending_state: Dictionary = simulator.spot_runtime_states[String(PREP_SPOT_ID)]
	pending_state["pending_work_completion_total_hours"] = 7.5
	simulator.spot_runtime_states[String(PREP_SPOT_ID)] = pending_state
	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_true(bool(state.get("meal_window_open", false)), "call opens window while food is late")
	_expect_false(bool(state.get("meal_called", true)), "NPCs are not called before food exists")
	world_time.call("set_total_hours", 7.5)
	simulator.call("_advance_meal_cycle_work_complete", PREP_SPOT_ID)

	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_FOOD, "late prep completion still creates food")
	_expect_true(bool(state.get("meal_window_open", false)), "late food keeps the existing window open")
	_expect_true(bool(state.get("meal_called", false)), "late food immediately calls NPC eaters")


func _test_meal_specific_food_owners(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 11.0)
	_supply_meal_batches(simulator, 1)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 12.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	var dad_food_definition = simulator.call("get_spot_definition", DAD_FOOD_SPOT_ID)
	var maid_food_definition = simulator.call("get_spot_definition", MAID_FOOD_SPOT_ID)
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_can_start", dad_food_definition, &"dad", 12.0)),
		"lunch does not call Dad while he is working"
	)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", maid_food_definition, &"maid", 12.0)),
		"lunch calls the Maid to eat"
	)

	_reset_meal_cycle(simulator, world_time, 19.0)
	_supply_meal_batches(simulator, 1)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 20.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	dad_food_definition = simulator.call("get_spot_definition", DAD_FOOD_SPOT_ID)
	maid_food_definition = simulator.call("get_spot_definition", MAID_FOOD_SPOT_ID)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", dad_food_definition, &"dad", 20.0)),
		"dinner calls Dad to eat"
	)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", maid_food_definition, &"maid", 20.0)),
		"dinner calls the Maid to eat"
	)


func _test_meal_specific_prep_owners(simulator: Node, world_time: Node) -> void:
	var prep_definition = simulator.call("get_spot_definition", PREP_SPOT_ID)
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_can_start", prep_definition, &"maid", 6.0)),
		"Maid is not assigned breakfast preparation"
	)

	_reset_meal_cycle(simulator, world_time, 11.0)
	_supply_meal_batches(simulator, 1)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", prep_definition, &"maid", 11.0)),
		"Maid helps prepare lunch"
	)

	_reset_meal_cycle(simulator, world_time, 19.0)
	_supply_meal_batches(simulator, 1)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", prep_definition, &"maid", 19.0)),
		"Maid helps prepare dinner"
	)


func _test_early_cleanup_is_not_scheduled_twice(
	simulator: Node,
	world_time: Node
) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	simulator.call("set_spot_value", FOOD_SPOT_ID, 0.0)
	_complete_split_cleanup(simulator)

	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "early breakfast cleanup completes once")
	_expect_true(
		not String(state.get("last_completed_cleanup_occurrence_id", "")).is_empty(),
		"completed cleanup records its meal occurrence"
	)

	# Scene transitions retain the autoload state; save/load exercises the stricter
	# reconstruction path that previously made the duplicate 50/50 reset visible.
	var saved: Dictionary = simulator.call("get_save_data")
	simulator.call("apply_save_data", saved)
	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(
		state.get("stage", ""),
		STAGE_PREP,
		"08:00 does not reopen breakfast cleanup after it already finished"
	)
	_expect_true(
		(state.get("cleanup_remaining_by_spot", {}) as Dictionary).is_empty(),
		"completed cleanup stays empty after reconstruction"
	)


func _test_completion_after_cleanup_does_not_reopen_meal(
	simulator: Node,
	world_time: Node
) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	simulator.call("_advance_meal_cycle_work_complete", PREP_SPOT_ID)
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_false(bool(state.get("food_available", true)), "post-cleanup callback creates no food")
	_expect_false(bool(state.get("meal_window_open", true)), "post-cleanup callback does not reopen window")
	_expect_false(bool(state.get("meal_called", true)), "post-cleanup callback does not call NPCs")


func _test_atomic_multi_item_transfer() -> void:
	var source := InventoryModel.new()
	var destination := InventoryModel.new()
	source.add(&"ingredient_a", 2)
	source.add(&"ingredient_b", 3)
	source.reserve_items(&"equipped_b", {&"ingredient_b": 2})
	var source_before := source.get_save_data()
	var destination_before := destination.get_save_data()
	var failed := InventoryTransactionService.transfer_items(
		source,
		destination,
		{&"ingredient_a": 2, &"ingredient_b": 2}
	)
	_expect_false(failed.success, "multi-item transfer rejects unavailable reserved stock")
	_expect_equal(source.get_save_data(), source_before, "failed transfer preserves source exactly")
	_expect_equal(destination.get_save_data(), destination_before, "failed transfer preserves destination exactly")

	var transferred := InventoryTransactionService.transfer_items(
		source,
		destination,
		{&"ingredient_a": 2, &"ingredient_b": 1}
	)
	_expect_true(transferred.success, "valid multi-item transfer commits atomically")
	_expect_equal(source.get_quantity(&"ingredient_a"), 0, "first transferred item leaves source")
	_expect_equal(source.get_quantity(&"ingredient_b"), 2, "only unreserved second item transfers")
	_expect_equal(destination.get_quantity(&"ingredient_a"), 2, "first item reaches destination")
	_expect_equal(destination.get_quantity(&"ingredient_b"), 1, "second item reaches destination")


func _test_recipe_quantity_above_100_is_not_clamped(
	simulator: Node,
	world_time: Node
) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 4)
	world_time.call("set_total_hours", 6.5)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_approx(float(state.get("meal_batch_total_points", 0.0)), 120.0, 0.001, "four batches total 120 points")
	_expect_approx(float(state.get("meal_batch_remaining_points", 0.0)), 120.0, 0.001, "four batches retain 120 points")
	_expect_approx(float(state.get("food_limit", 0.0)), 120.0, 0.001, "dynamic meal maximum exceeds legacy 100")
	_expect_approx(float(simulator.call("get_spot_value", FOOD_SPOT_ID, 0.0)), 120.0, 0.001, "food mirror does not clamp 120 to 100")


func _test_supply_and_reservation_safety(simulator: Node, world_time: Node) -> void:
	var state := _reset_meal_cycle(simulator, world_time, 6.0)
	var player := MockMealPlayer.new()
	player.inventory.add(&"raw_slime_meat", 3)
	player.inventory.reserve_items(&"equipped_food", {&"raw_slime_meat": 1})
	var spot := NpcWorkSpot.new()
	spot.world_definition = simulator.call("get_spot_definition", PREP_SPOT_ID)
	spot.eat_world_definition = simulator.call("get_spot_definition", FOOD_SPOT_ID)
	spot.call("_apply_meal_cycle_state", state)
	spot.nearby_players.append(player)
	_expect_equal(
		spot.get_interaction_prompt(player),
		"Supply Ingredients",
		"waiting meal spot advertises ingredient supply"
	)
	spot.free()

	var supply_result = simulator.call(
		"supply_meal_cycle_recipe_batches",
		PREP_SPOT_ID,
		player.inventory,
		2
	) as InventoryResult
	_expect_true(supply_result != null and supply_result.success, "available player batches supply successfully")
	_expect_equal(player.inventory.get_quantity(&"raw_slime_meat"), 1, "reserved player item remains")
	_expect_equal(player.inventory.get_reserved_quantity(&"raw_slime_meat"), 1, "equipped reservation is untouched")
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_true(bool(state.get("work_call_active", false)), "supply activates waiting preparation")
	_expect_equal(int(state.get("reserved_recipe_batches", 0)), 2, "pantry reserves two recipe batches")

	var pantry := InventoryModel.new()
	var pantry_load := pantry.apply_save_data(state.get("ingredient_inventory", {}))
	_expect_true(pantry_load.success, "persistent pantry uses InventoryModel save data")
	var elsewhere := InventoryModel.new()
	var steal_result := InventoryTransactionService.transfer_item(
		pantry,
		elsewhere,
		&"raw_slime_meat",
		1
	)
	_expect_false(steal_result.success, "reserved prep ingredients cannot transfer elsewhere")

	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	pantry = InventoryModel.new()
	pantry_load = pantry.apply_save_data(state.get("ingredient_inventory", {}))
	_expect_true(pantry_load.success, "cleanup keeps pantry serialization valid")
	_expect_equal(pantry.get_quantity(&"raw_slime_meat"), 2, "cleanup preserves pantry ingredients")
	_expect_equal(pantry.get_available_quantity(&"raw_slime_meat"), 2, "cleanup releases prep reservation")
	_expect_equal(pantry.get_all_reservations().size(), 0, "cleanup leaves no stale reservation")
	player.free()


func _test_meal_save_load_and_legacy_migration(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 2)
	var saved: Dictionary = simulator.call("get_save_data")
	simulator.call("apply_save_data", saved)
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	var pantry := InventoryModel.new()
	var pantry_load := pantry.apply_save_data(state.get("ingredient_inventory", {}))
	_expect_true(pantry_load.success, "saved pantry restores")
	_expect_equal(pantry.get_quantity(&"raw_slime_meat"), 2, "stored ingredients persist")
	_expect_equal(pantry.get_all_reservations().size(), 1, "active prep reservation persists")
	_expect_true(bool(state.get("work_call_active", false)), "valid restored reservation keeps prep active")

	world_time.call("set_total_hours", 6.5)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	simulator.call("set_spot_value", FOOD_SPOT_ID, 50.0)
	saved = simulator.call("get_save_data")
	simulator.call("apply_save_data", saved)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_approx(float(state.get("food_value", 0.0)), 50.0, 0.001, "remaining prepared food survives save/load")
	_expect_approx(float(state.get("food_limit", 0.0)), 60.0, 0.001, "restored food keeps original batch total")

	var legacy_states: Dictionary = (saved.get("spot_runtime_states", {}) as Dictionary).duplicate(true)
	var legacy_controller: Dictionary = (legacy_states[String(PREP_SPOT_ID)] as Dictionary).duplicate(true)
	for field_name in [
		"meal_schema_version",
		"ingredient_inventory",
		"ingredient_reservation_id",
		"reserved_recipe_batches",
		"waiting_for_ingredients",
		"meal_batch_total_points",
		"meal_batch_remaining_points",
		"meal_window_open",
	]:
		legacy_controller.erase(field_name)
	legacy_controller["stage"] = STAGE_FOOD
	legacy_controller["meal"] = "breakfast"
	legacy_controller["food_available"] = true
	legacy_controller["meal_called"] = true
	legacy_controller["last_food_call_meal"] = "breakfast"
	legacy_controller["work_call_active"] = false
	legacy_controller["food_value"] = 42.0
	legacy_controller["food_limit"] = 100.0
	legacy_states[String(PREP_SPOT_ID)] = legacy_controller
	var legacy_food: Dictionary = (legacy_states[String(FOOD_SPOT_ID)] as Dictionary).duplicate(true)
	legacy_food["value"] = 42.0
	legacy_food["maximum"] = 100.0
	legacy_food["meal_cycle_food_active"] = true
	legacy_states[String(FOOD_SPOT_ID)] = legacy_food
	simulator.call("apply_save_data", {"spot_runtime_states": legacy_states})
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(int(state.get("meal_schema_version", 0)), 1, "legacy state migrates schema")
	_expect_true(state.get("ingredient_inventory", {}) is Dictionary, "legacy state gets empty pantry")
	_expect_true(bool(state.get("meal_window_open", false)), "legacy call state derives open window")
	_expect_approx(float(state.get("food_value", 0.0)), 42.0, 0.001, "legacy active food value is preserved")


func _test_skipped_time_forces_cleanup(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	world_time.call("set_total_hours", 6.5)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 9.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "skipping past 08:00 still forces cleanup")
	_expect_false(bool(state.get("food_available", true)), "skipped cleanup clears old food")


func _test_cleanup_owner_filter(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	var prep_definition = simulator.call("get_spot_definition", PREP_SPOT_ID)
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_can_start", prep_definition, &"mom", 8.0)),
		"mom is not a cleanup owner"
	)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", prep_definition, &"player", 8.0)),
		"player is a cleanup owner"
	)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", prep_definition, &"maid", 8.0)),
		"maid is a cleanup owner"
	)
	var maid_record := {
		"node_state": {
			"social_stats": {
				"boredom": 0.0,
			},
		},
	}
	var maid_definition := simulator.call(
		"_find_best_definition",
		&"maid",
		maid_record,
		8.0
	) as NpcSpotDefinition
	_expect_true(
		maid_definition != null and maid_definition.spot_id == PREP_SPOT_ID,
		"cleanup duty calls the maid to the meal-cycle spot"
	)


func _test_cleanup_work_is_faster_than_prep(simulator: Node, world_time: Node) -> void:
	var prep_definition = simulator.call("get_spot_definition", PREP_SPOT_ID)
	_expect_true(prep_definition != null, "meal prep definition loads for cleanup speed test")
	if prep_definition == null:
		return

	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	simulator.call("_apply_meal_cycle_work_progress", prep_definition, 0.125, 6.125)
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_approx(float(state.get("value", 0.0)), 75.0, 0.001, "prep keeps the base work rate")

	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "cleanup speed test enters cleanup")
	_expect_approx(
		float(state.get("cleanup_work_multiplier", 1.0)),
		2.0,
		0.001,
		"cleanup exposes the configured work multiplier"
	)

	simulator.call("_apply_meal_cycle_work_progress", prep_definition, 0.125, 8.125)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_approx(float(state.get("value", 0.0)), 50.0, 0.001, "cleanup work clears twice as fast")


func _test_shared_food_seats_and_split_cleanup(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 4)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))

	var seat_ids := [FOOD_SPOT_ID, DAD_FOOD_SPOT_ID, MAID_FOOD_SPOT_ID, PLAYER_FOOD_SPOT_ID]
	var seat_positions: Array[Vector2] = []
	for seat_id in seat_ids:
		var seat_definition = simulator.call("get_spot_definition", seat_id) as NpcSpotDefinition
		_expect_true(seat_definition != null, "%s table seat definition loads" % String(seat_id))
		if seat_definition == null:
			continue
		_expect_equal(seat_definition.capacity, 1, "%s has one-seat capacity" % String(seat_id))
		_expect_equal(
			String(seat_definition.meal_cycle_controller_spot_id),
			String(PREP_SPOT_ID),
			"%s links to the meal controller" % String(seat_id)
		)
		_expect_false(seat_positions.has(seat_definition.position), "%s has a distinct table position" % String(seat_id))
		seat_positions.append(seat_definition.position)
		_expect_approx(
			float(simulator.call("get_spot_value", seat_id, 0.0)),
			120.0,
			0.001,
			"%s mirrors the shared prepared food" % String(seat_id)
		)

	simulator.call("set_spot_value", DAD_FOOD_SPOT_ID, 105.0)
	for seat_id in seat_ids:
		_expect_approx(
			float(simulator.call("get_spot_value", seat_id, 0.0)),
			105.0,
			0.001,
			"food consumed at one seat updates %s" % String(seat_id)
		)
	var dad_seat = simulator.call("get_spot_definition", DAD_FOOD_SPOT_ID)
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_can_start", dad_seat, &"mom", 7.0)),
		"Mom cannot claim Dad's table seat"
	)

	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	var remaining = state.get("cleanup_remaining_by_spot", {})
	_expect_approx(float(remaining.get(String(PREP_SPOT_ID), 0.0)), 50.0, 0.001, "counter cleanup starts at 50")
	_expect_approx(float(remaining.get(String(TABLE_CLEANUP_SPOT_ID), 0.0)), 50.0, 0.001, "table cleanup starts at 50")

	var table_cleanup = simulator.call("get_spot_definition", TABLE_CLEANUP_SPOT_ID)
	simulator.call("_apply_meal_cycle_work_progress", table_cleanup, 0.125, 8.125)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "finishing table cleanup alone keeps cleanup active")
	_expect_approx(float(state.get("value", 0.0)), 50.0, 0.001, "counter half remains after table cleanup")
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_is_available", table_cleanup)),
		"completed table cleanup is no longer offered"
	)
	_expect_true(
		bool(simulator.call(
			"_meal_cycle_definition_is_available",
			simulator.call("get_spot_definition", PREP_SPOT_ID)
		)),
		"counter cleanup remains available"
	)
	simulator.call("set_meal_cycle_cleanup_spot_value", PREP_SPOT_ID, 0.0)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "finishing the second cleanup half resets the cycle")

	_reset_meal_cycle(simulator, world_time, 6.0)
	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	simulator.call("set_meal_cycle_cleanup_spot_value", PREP_SPOT_ID, 0.0)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "counter-first cleanup waits for the table")
	simulator.call("set_meal_cycle_cleanup_spot_value", TABLE_CLEANUP_SPOT_ID, 0.0)
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_PREP, "table can finish a counter-first cleanup")


func _test_live_meal_food_batches_shared_seat_sync(
	simulator: Node,
	world_time: Node
) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 4)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))

	var controller_definition = simulator.call(
		"get_spot_definition",
		PREP_SPOT_ID
	) as NpcSpotDefinition
	var probe := MockMealSyncSpot.new()
	if controller_definition != null:
		probe.position = controller_definition.position
	root.add_child(probe)
	simulator.call("register_live_spot", PREP_SPOT_ID, probe)

	var supplied_total := 0.0
	for food_spot_id in [FOOD_SPOT_ID, DAD_FOOD_SPOT_ID, MAID_FOOD_SPOT_ID]:
		supplied_total += float(simulator.call(
			"consume_live_spot_food_amount",
			food_spot_id,
			7.0
		))
	_expect_approx(supplied_total, 21.0, 0.001, "three live eaters reserve exact shared food")
	_expect_approx(
		float(simulator.call("get_spot_value", PLAYER_FOOD_SPOT_ID, 0.0)),
		99.0,
		0.001,
		"all seats expose reserved food immediately"
	)
	var stored_food: Dictionary = simulator.spot_runtime_states[String(FOOD_SPOT_ID)]
	_expect_approx(
		float(stored_food.get("value", 0.0)),
		120.0,
		0.001,
		"live bites wait in one short controller batch"
	)
	_expect_equal(probe.meal_state_update_count, 0, "live bites do not fan out full meal state")

	simulator.call("_process_pending_live_meal_food", 0.05)
	_expect_equal(probe.meal_state_update_count, 0, "meal batch remains quiet before 0.1 seconds")
	simulator.call("_process_pending_live_meal_food", 0.06)
	_expect_equal(probe.meal_state_update_count, 1, "one batch publishes one full meal state")
	_expect_equal(probe.value_update_count, 1, "one batch publishes one controller value update")
	for food_spot_id in [FOOD_SPOT_ID, DAD_FOOD_SPOT_ID, MAID_FOOD_SPOT_ID, PLAYER_FOOD_SPOT_ID]:
		_expect_approx(
			float(simulator.call("get_spot_value", food_spot_id, 0.0)),
			99.0,
			0.001,
			"batched consumption synchronizes %s exactly" % String(food_spot_id)
		)

	_expect_approx(
		float(simulator.call("consume_live_spot_food_amount", FOOD_SPOT_ID, 9.0)),
		9.0,
		0.001,
		"a new live batch reserves food before saving"
	)
	var saved_during_batch: Dictionary = simulator.call("get_save_data")
	var saved_states: Dictionary = saved_during_batch.get("spot_runtime_states", {})
	var saved_food: Dictionary = saved_states.get(String(FOOD_SPOT_ID), {})
	_expect_approx(
		float(saved_food.get("value", 0.0)),
		90.0,
		0.001,
		"saving commits reserved food instead of duplicating it after load"
	)

	var final_supply := float(simulator.call(
		"consume_live_spot_food_amount",
		PLAYER_FOOD_SPOT_ID,
		200.0
	))
	_expect_approx(final_supply, 90.0, 0.001, "final eater is capped by shared remaining food")
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "food depletion still starts cleanup immediately")
	var pending_batches = simulator.get("_pending_live_meal_food_by_controller")
	_expect_true(
		pending_batches is Dictionary and pending_batches.is_empty(),
		"depletion leaves no delayed food transaction"
	)

	simulator.call("unregister_live_spot", PREP_SPOT_ID, probe)
	probe.free()


func _test_split_cleanup_save_load_and_legacy_restore(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	world_time.call("set_total_hours", 8.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	simulator.call("set_meal_cycle_cleanup_spot_value", PREP_SPOT_ID, 35.0)
	simulator.call("set_meal_cycle_cleanup_spot_value", TABLE_CLEANUP_SPOT_ID, 20.0)
	var saved: Dictionary = simulator.call("get_save_data")
	simulator.call("apply_save_data", saved)
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	var remaining = state.get("cleanup_remaining_by_spot", {})
	_expect_approx(float(state.get("value", 0.0)), 55.0, 0.001, "split cleanup aggregate survives save/load")
	_expect_approx(float(remaining.get(String(PREP_SPOT_ID), 0.0)), 35.0, 0.001, "counter cleanup survives save/load")
	_expect_approx(float(remaining.get(String(TABLE_CLEANUP_SPOT_ID), 0.0)), 20.0, 0.001, "table cleanup survives save/load")

	var legacy_states: Dictionary = (saved.get("spot_runtime_states", {}) as Dictionary).duplicate(true)
	var legacy_controller: Dictionary = (legacy_states[String(PREP_SPOT_ID)] as Dictionary).duplicate(true)
	legacy_controller.erase("cleanup_remaining_by_spot")
	legacy_controller["stage"] = STAGE_CLEANUP
	legacy_controller["value"] = 70.0
	legacy_states[String(PREP_SPOT_ID)] = legacy_controller
	legacy_states.erase(String(TABLE_CLEANUP_SPOT_ID))
	simulator.call("apply_save_data", {"spot_runtime_states": legacy_states})
	state = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	remaining = state.get("cleanup_remaining_by_spot", {})
	_expect_approx(float(state.get("value", 0.0)), 70.0, 0.001, "legacy atomic cleanup total is preserved")
	_expect_approx(float(remaining.get(String(PREP_SPOT_ID), 0.0)), 35.0, 0.001, "legacy cleanup distributes half to counter")
	_expect_approx(float(remaining.get(String(TABLE_CLEANUP_SPOT_ID), 0.0)), 35.0, 0.001, "legacy cleanup distributes half to table")


func _test_sated_meal_owner_is_not_called_again(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 3)
	world_time.call("set_total_hours", 6.5)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))

	var food_definition = simulator.call("get_spot_definition", FOOD_SPOT_ID)
	_expect_true(
		bool(simulator.call("_meal_cycle_definition_can_start", food_definition, &"mom", 7.0)),
		"mom can answer breakfast call before eating"
	)

	var activity := {
		"spot_id": String(FOOD_SPOT_ID),
		"state_name": "Eat",
		"value_name": "hunger",
		"target_scene_path": food_definition.scene_path,
		"target_position": food_definition.position,
		"last_total_hours": 7.0,
		"return_scene_path": "res://yard.tscn",
		"return_position": Vector2(3.0, 4.0),
	}
	var record := {
		"scene_path": food_definition.scene_path,
		"last_position": food_definition.position,
		"node_state": {
			"social_stats": {
				"hunger": 10.0,
			},
		},
		"activity": activity.duplicate(true),
		"pending_travel": {},
	}
	var locations := MockLocations.new()
	simulator.call("_update_activity", &"mom", record, activity, 7.1, 7.1, locations)
	var offscreen_activity_finished := locations.finished
	locations.free()

	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	var owner_data = state.get("owner_meal_data", {})
	_expect_true(offscreen_activity_finished, "offscreen eating finishes when hunger reaches zero")
	_expect_approx(
		float(simulator.call("get_spot_value", FOOD_SPOT_ID, 0.0)),
		80.0,
		0.001,
		"offscreen eating consumes only the hunger it sates"
	)
	_expect_true(
		owner_data is Dictionary
		and owner_data.has("mom")
		and bool(owner_data["mom"].get("has_had_breakfast", false)),
		"offscreen eating marks mom as having breakfast"
	)
	_expect_false(
		bool(simulator.call("_meal_cycle_definition_can_start", food_definition, &"mom", 7.2)),
		"mom is not called again after reaching hunger zero"
	)
	_expect_true(
		bool(simulator.call(
			"_meal_cycle_definition_can_start",
			simulator.call("get_spot_definition", PLAYER_FOOD_SPOT_ID),
			&"player",
			7.2
		)),
		"another food owner can still answer the meal call"
	)


func _test_offscreen_eating_consumes_food_one_to_one(simulator: Node, world_time: Node) -> void:
	_reset_meal_cycle(simulator, world_time, 6.0)
	_supply_meal_batches(simulator, 1)
	world_time.call("set_total_hours", 6.5)
	simulator.call("set_spot_value", PREP_SPOT_ID, 0.0)
	world_time.call("set_total_hours", 7.0)
	simulator.call("_process_meal_cycle_schedule_until_snapshot", world_time.call("get_snapshot"))
	simulator.call("set_spot_value", FOOD_SPOT_ID, 15.0)
	var food_definition = simulator.call("get_spot_definition", FOOD_SPOT_ID)

	var activity := {
		"spot_id": String(FOOD_SPOT_ID),
		"state_name": "Eat",
		"value_name": "hunger",
		"target_scene_path": food_definition.scene_path,
		"target_position": food_definition.position,
		"last_total_hours": 7.0,
		"return_scene_path": "res://yard.tscn",
		"return_position": Vector2(3.0, 4.0),
	}
	var record := {
		"scene_path": food_definition.scene_path,
		"last_position": food_definition.position,
		"node_state": {
			"social_stats": {
				"hunger": 30.0,
			},
		},
		"activity": activity.duplicate(true),
		"pending_travel": {},
	}
	var locations := MockLocations.new()
	simulator.call("_update_activity", &"mom", record, activity, 7.1, 7.1, locations)
	var state: Dictionary = simulator.call("get_meal_cycle_state", PREP_SPOT_ID)
	var owner_data = state.get("owner_meal_data", {})

	_expect_approx(float(record["node_state"]["social_stats"]["hunger"]), 15.0, 0.001, "offscreen eating is limited by food")
	_expect_approx(float(simulator.call("get_spot_value", FOOD_SPOT_ID, 0.0)), 0.0, 0.001, "offscreen eating can empty food")
	_expect_equal(state.get("stage", ""), STAGE_CLEANUP, "empty offscreen food starts cleanup")
	_expect_true(locations.finished, "offscreen eater leaves when food is empty")
	if owner_data is Dictionary and owner_data.has("mom"):
		_expect_false(
			bool(owner_data["mom"].get("has_had_breakfast", false)),
			"partially fed mom is not marked as having eaten"
		)
	locations.free()


func _test_live_eat_resume_revalidates_spot_and_hunger(simulator: Node) -> void:
	var definition := _make_live_resume_food_definition()
	var npc := CharacterBody2D.new()
	npc.name = "Mom"
	root.add_child(npc)

	var machine := MockLiveMachine.new()
	machine.name = "NpcStateMachine"
	npc.add_child(machine)

	var spot := MockLiveEatSpot.new()
	spot.name = "FoodSpot"
	root.add_child(spot)

	spot.accepts_eat = false
	_expect_false(
		bool(simulator.call("_live_activity_can_continue", &"mom", npc, machine, definition, spot)),
		"live Eat resume stops when the spot rejects the eater"
	)

	spot.accepts_eat = true
	_expect_true(
		bool(simulator.call("_live_activity_can_continue", &"mom", npc, machine, definition, spot)),
		"live Eat resume continues when hunger and spot are valid"
	)

	machine.values["hunger"] = 0.0
	_expect_false(
		bool(simulator.call("_live_activity_can_continue", &"mom", npc, machine, definition, spot)),
		"live Eat resume stops when the NPC is already sated"
	)

	spot.free()
	npc.free()


func _test_activity_selector_delegate_matches_helper(simulator: Node) -> void:
	var original_definitions: Dictionary = simulator.spot_definitions
	var original_claims: Dictionary = simulator.spot_claim_counts
	var original_runtime_states: Dictionary = simulator.spot_runtime_states

	var definitions := {
		&"selector_b": _make_selector_definition(&"selector_b"),
		&"selector_a": _make_selector_definition(&"selector_a"),
	}
	var record := {
		"node_state": {
			"social_stats": {
				"boredom": 80.0,
			},
		},
	}

	simulator.spot_definitions = definitions
	simulator.spot_claim_counts = {}
	simulator.spot_runtime_states = {}

	var public_result = simulator.call("_find_best_definition", &"mom", record, 12.0)
	var helper_result = NpcActivitySelector.find_best_definition(
		definitions,
		&"mom",
		record,
		12.0,
		simulator
	)

	simulator.spot_definitions = original_definitions
	simulator.spot_claim_counts = original_claims
	simulator.spot_runtime_states = original_runtime_states

	_expect_true(public_result is NpcSpotDefinition, "selector delegate returns a definition")
	_expect_true(helper_result is NpcSpotDefinition, "selector helper returns a definition")
	if public_result is NpcSpotDefinition and helper_result is NpcSpotDefinition:
		_expect_equal(
			String((public_result as NpcSpotDefinition).spot_id),
			String((helper_result as NpcSpotDefinition).spot_id),
			"selector delegate matches helper"
		)
		_expect_equal(
			String((public_result as NpcSpotDefinition).spot_id),
			"selector_a",
			"selector keeps deterministic spot id tie-break"
		)


func _make_selector_definition(spot_id: StringName) -> NpcSpotDefinition:
	var definition := NpcSpotDefinition.new()
	definition.spot_id = spot_id
	definition.scene_path = "res://scenes/testscenes/realtest1.tscn"
	definition.position = Vector2.ZERO
	definition.state_name = &"Work"
	definition.value_name = &"boredom"
	definition.need_threshold = 20.0
	definition.priority = 30
	definition.require_npc_value_threshold = true
	return definition


func _make_live_resume_food_definition() -> NpcSpotDefinition:
	var definition := NpcSpotDefinition.new()
	definition.spot_id = &"test_food"
	definition.scene_path = "res://scenes/testscenes/realtest1.tscn"
	definition.position = Vector2.ZERO
	definition.state_name = &"Eat"
	definition.value_name = &"hunger"
	definition.finish_when_npc_value_sated = true
	return definition


func _test_sleep_wake_delegate_routes_home(simulator: Node) -> void:
	var original_definitions: Dictionary = simulator.spot_definitions
	var bed := _make_sleep_definition(&"sleep_test_bed")
	simulator.spot_definitions = {bed.spot_id: bed}

	var record := {
		"home_scene_path": "res://yard.tscn",
		"home_position": Vector2(5.0, 6.0),
		"scene_path": "res://bedroom.tscn",
		"last_position": Vector2(20.0, 30.0),
		"activity": {
			"state_name": "Sleep",
			"spot_id": String(bed.spot_id),
			"return_scene_path": "res://old_return.tscn",
			"return_position": Vector2(1.0, 2.0),
		},
		"pending_travel": {},
		"previous_scene_path": "res://somewhere_else.tscn",
	}

	var slept := bool(simulator.call("_clear_sleep_activity_after_skip", record))
	simulator.spot_definitions = original_definitions

	_expect_true(slept, "sleep wake delegate reports sleep route")
	_expect_equal(record["scene_path"], "res://yard.tscn", "sleep wake route uses saved home scene")
	_expect_equal(record["last_position"], Vector2(5.0, 6.0), "sleep wake route uses saved home position")
	_expect_true(record["activity"].is_empty(), "sleep wake route clears activity")
	_expect_equal(record["previous_scene_path"], "", "sleep wake route clears previous travel")


func _test_sleep_window_skip_routes_to_bed(simulator: Node) -> void:
	var original_definitions: Dictionary = simulator.spot_definitions
	var bed := _make_sleep_definition(&"sleep_window_bed")
	bed.owner_npc_ids = [&"mom"]
	bed.active_time_windows = [{"start_hour": 22.0, "end_hour": 6.0}]
	simulator.spot_definitions = {bed.spot_id: bed}

	var record := {
		"npc_id": "mom",
		"home_scene_path": "res://yard.tscn",
		"home_position": Vector2(5.0, 6.0),
		"scene_path": "res://yard.tscn",
		"last_position": Vector2(5.0, 6.0),
		"node_state": {
			"social_stats": {
				"hp": 100.0,
				"disabled": 0.0,
				"sleep_need": 80.0,
			},
		},
		"activity": {},
		"pending_travel": {},
	}

	var slept := bool(simulator.call(
		"_apply_sleep_skip_body_values",
		"mom",
		record,
		20.0,
		10.0,
		30.0,
		{}
	))
	simulator.spot_definitions = original_definitions

	_expect_true(slept, "skipped sleep window still counts as sleep")
	_expect_equal(record["scene_path"], "res://bedroom.tscn", "skipped sleep routes to bed scene")
	_expect_equal(record["last_position"], Vector2(20.0, 30.0), "skipped sleep routes to bed position")
	_expect_true(record["activity"].is_empty(), "skipped sleep leaves NPC awake")
	_expect_true(
		bool(record["skip_next_activity_start_after_sleep"]),
		"skipped sleep pauses immediate routine dispatch"
	)


func _test_magic_lesson_can_interrupt_afternoon_work(simulator: Node) -> void:
	simulator.call("_initialize_definition_runtime_states")
	if simulator.has_method("set_spot_value"):
		simulator.call("set_spot_value", &"mom_magic_lesson", 1.0, false)

	var lesson_definition = simulator.call("get_spot_definition", &"mom_magic_lesson")
	var work_definition = simulator.call("get_spot_definition", &"mom_work")
	_expect_true(lesson_definition != null, "magic lesson definition is loaded")
	_expect_true(work_definition != null, "mom work definition is loaded")
	if lesson_definition == null or work_definition == null:
		return

	var record := {
		"scene_path": work_definition.scene_path,
		"last_position": work_definition.position,
		"node_state": {
			"social_stats": {
				"hp": 100.0,
				"disabled": 0.0,
				"boredom": 100.0,
			},
		},
		"activity": {
			"spot_id": "mom_work",
			"state_name": "Work",
		},
		"pending_travel": {},
	}

	var best_definition = simulator.call("_find_best_definition", &"mom", record, 15.25)
	_expect_true(best_definition != null, "15:15 finds an eligible Mom activity")
	if best_definition != null:
		_expect_equal(
			String(best_definition.spot_id),
			"mom_magic_lesson",
			"15:15 chooses magic lesson over work"
		)

	var interrupt_definition = simulator.call(
		"_find_invitation_interrupt_definition",
		&"mom",
		record,
		15.25,
		work_definition
	)
	_expect_true(interrupt_definition != null, "magic lesson can interrupt afternoon work")
	if interrupt_definition != null:
		_expect_equal(
			String(interrupt_definition.spot_id),
			"mom_magic_lesson",
			"work interruption targets magic lesson"
		)


func _test_magic_lesson_invite_targets_live_player_scene(simulator: Node) -> void:
	var definition = simulator.call("get_spot_definition", &"mom_magic_lesson")
	_expect_true(definition != null, "magic lesson definition is available for invite target test")
	if definition == null:
		return

	var player := CharacterBody2D.new()
	player.name = "Player"
	player.add_to_group("player")
	player.global_position = Vector2(321.0, 44.0)
	root.add_child(player)

	var locations := MockLocations.new()
	locations.current_scene_path = "res://scenes/testscenes/realtest1.tscn"
	var record := {
		"scene_path": definition.scene_path,
		"last_position": definition.position,
	}
	var destination: Dictionary = simulator.call(
		"_get_invitation_activity_start_destination",
		record,
		definition,
		locations
	)

	_expect_equal(
		String(destination.get("scene_path", "")),
		"res://scenes/testscenes/realtest1.tscn",
		"magic lesson invite targets the live player scene first"
	)
	_expect_equal(
		destination.get("position", Vector2.ZERO),
		player.global_position,
		"magic lesson invite starts at the live player position"
	)

	player.free()
	locations.free()


func _test_accepted_magic_lesson_resume_assigns_invite_state(
	simulator: Node,
	world_time: Node,
	locations: Node
) -> void:
	var original_time := float(world_time.call("get_total_hours"))
	var original_locations: Dictionary = locations.call("get_save_data")
	var original_runtime_states: Dictionary = simulator.spot_runtime_states.duplicate(true)
	var original_live_spots: Dictionary = simulator.live_spots.duplicate()
	var original_reservations: Dictionary = simulator.spot_reservations.duplicate(true)

	var definition = simulator.call("get_spot_definition", &"mom_magic_lesson")
	_expect_true(definition != null, "magic lesson definition is available for accepted resume test")
	if definition == null:
		return

	world_time.call("set_total_hours", 15.5)
	simulator.call("_initialize_definition_runtime_states")
	simulator.call("set_spot_value", &"mom_magic_lesson", 1.0, false)

	var npc := CharacterBody2D.new()
	npc.name = "Mom"
	root.add_child(npc)

	var machine := MockLiveMachine.new()
	machine.name = "NpcStateMachine"
	npc.add_child(machine)

	var player := CharacterBody2D.new()
	player.name = "Player"
	player.add_to_group("player")
	root.add_child(player)

	var spot := MockMagicLessonSpot.new()
	spot.name = "MagicLessonSpot"
	root.add_child(spot)
	simulator.live_spots[&"mom_magic_lesson"] = spot

	var activity := {
		"session_id": "accepted-lesson-session",
		"action_session_id": "accepted-lesson-session",
		"activity_id": "accepted-lesson-session",
		"spot_id": "mom_magic_lesson",
		"state_name": "InvitePlayer",
		"value_name": "",
		"target_scene_path": definition.scene_path,
		"target_position": definition.position,
		"lesson_phase": "handoff",
		"lesson_scene_path": definition.scene_path,
		"lesson_position": definition.position,
		"last_total_hours": 15.25,
		"return_scene_path": definition.scene_path,
		"return_position": definition.position,
	}
	locations.npc_records["mom"] = {
		"npc_id": "mom",
		"node_name": "Mom",
		"npc_scene_path": "",
		"home_scene_path": definition.scene_path,
		"home_position": definition.position,
		"scene_path": definition.scene_path,
		"previous_scene_path": "",
		"last_position": definition.position,
		"node_state": {
			"social_stats": {
				"disabled": 0.0,
				"hp": 100.0,
				"tired": 85.0,
			},
		},
		"activity": activity,
		"pending_travel": {},
		"last_simulated_total_hours": 15.25,
		"spawn_random": false,
		"last_travel_msec": 0,
	}
	locations.live_npcs["mom"] = npc

	simulator.call("resume_live_activity", &"mom", npc)

	_expect_equal(
		spot.started_count,
		1,
		"accepted magic lesson resume starts the live class spot"
	)
	_expect_equal(
		machine.assignment_request_count,
		1,
		"accepted lesson startup still requests the live activity assignment"
	)
	_expect_equal(
		machine.assigned_invitation_spot,
		spot,
		"accepted lesson assignment targets the local lesson spot"
	)
	_expect_equal(
		String(machine.assigned_descriptor.get("session_id", "")),
		"accepted-lesson-session",
		"accepted lesson assignment preserves the existing session ID"
	)
	_expect_equal(
		machine.assigned_priority,
		definition.priority,
		"accepted lesson assignment keeps the lesson priority"
	)
	_expect_true(
		machine.current_state != null and String(machine.current_state.name) == "InvitePlayer",
		"accepted lesson resume does not leave Mom idle while the lesson runs"
	)

	locations.call("apply_save_data", original_locations)
	simulator.spot_runtime_states = original_runtime_states
	simulator.live_spots = original_live_spots
	simulator.spot_reservations = original_reservations
	simulator.call("_sync_spot_claim_count_cache")
	world_time.call("set_total_hours", original_time)
	spot.free()
	player.free()
	npc.free()


func _test_magic_lesson_invite_waits_for_acceptance(simulator: Node) -> void:
	var original_runtime_states: Dictionary = simulator.spot_runtime_states.duplicate(true)
	simulator.call("_initialize_definition_runtime_states")
	simulator.call("set_spot_value", &"mom_magic_lesson", 1.0, false)

	var definition = simulator.call("get_spot_definition", &"mom_magic_lesson")
	_expect_true(definition != null, "magic lesson definition is available for progress test")
	if definition == null:
		simulator.spot_runtime_states = original_runtime_states
		return

	var activity := {
		"spot_id": "mom_magic_lesson",
		"state_name": "InvitePlayer",
		"value_name": "",
		"target_scene_path": definition.scene_path,
		"target_position": Vector2(10.0, 20.0),
		"lesson_phase": "inviting",
		"lesson_scene_path": definition.scene_path,
		"lesson_position": definition.position,
		"last_total_hours": 15.0,
		"return_scene_path": "res://yard.tscn",
		"return_position": Vector2(3.0, 4.0),
	}
	var record := {
		"scene_path": definition.scene_path,
		"last_position": Vector2(10.0, 20.0),
		"node_state": {
			"social_stats": {
				"hp": 100.0,
				"disabled": 0.0,
			},
		},
		"activity": activity.duplicate(true),
		"pending_travel": {},
	}
	var locations := MockLocations.new()
	simulator.call("_update_activity", &"mom", record, activity, 15.25, 15.25, locations)
	_expect_approx(
		float(simulator.call("get_spot_value", &"mom_magic_lesson", 0.0)),
		1.0,
		0.001,
		"magic lesson invite phase does not spend today's availability"
	)
	_expect_equal(
		record.get("last_position", Vector2.ZERO),
		Vector2(10.0, 20.0),
		"magic lesson invite keeps Mom at her invitation position"
	)

	var running_activity: Dictionary = record.get("activity", {}).duplicate(true)
	running_activity["lesson_phase"] = "running"
	running_activity["last_total_hours"] = 15.25
	record["activity"] = running_activity
	locations.updated_records.clear()
	simulator.call("_update_activity", &"mom", record, running_activity, 15.75, 15.75, locations)
	_expect_approx(
		float(simulator.call("get_spot_value", &"mom_magic_lesson", 0.0)),
		1.0,
		0.001,
		"magic lesson running phase leaves today's availability until class ends"
	)
	_expect_equal(
		record.get("last_position", Vector2.ZERO),
		definition.position,
		"magic lesson running phase simulates Mom at the class spot while active"
	)
	_expect_false(locations.finished, "magic lesson running phase stays active before schedule end")

	running_activity = record.get("activity", {}).duplicate(true)
	locations.updated_records.clear()
	simulator.call("_update_activity", &"mom", record, running_activity, 16.25, 16.25, locations)
	_expect_approx(
		float(simulator.call("get_spot_value", &"mom_magic_lesson", 0.0)),
		0.0,
		0.001,
		"magic lesson schedule end consumes today's lesson availability"
	)
	_expect_equal(
		record.get("last_position", Vector2.ZERO),
		definition.position,
		"magic lesson schedule end leaves Mom at the last simulated class position"
	)
	_expect_true(locations.finished, "magic lesson running phase finishes at schedule end")

	locations.free()
	simulator.spot_runtime_states = original_runtime_states
	simulator.call("_initialize_definition_runtime_states")


func _test_loaded_afternoon_save_tick_is_stable(
	simulator: Node,
	world_time: Node,
	locations: Node
) -> void:
	var original_time := float(world_time.call("get_total_hours"))
	var original_auto_advance := bool(world_time.get("auto_advance"))
	var original_locations: Dictionary = locations.call("get_save_data")
	var original_runtime_states: Dictionary = simulator.spot_runtime_states.duplicate(true)

	world_time.set("auto_advance", false)
	world_time.call("set_total_hours", 13.955)
	simulator.call("apply_save_data", {
		"spot_runtime_states": _make_loaded_afternoon_spot_states(13.906),
	})
	locations.call("apply_save_data", {
		"records": {
			"mom": _make_loaded_afternoon_mom_record(13.955, {}),
		},
	})

	simulator.call("simulate_now")
	var record: Dictionary = locations.call("get_npc_location", "mom")
	_expect_true(
		(record.get("activity", {}) as Dictionary).is_empty(),
		"13:57 loaded save does not start afternoon work early"
	)

	world_time.call("set_total_hours", 14.09)
	simulator.call("simulate_now")
	record = locations.call("get_npc_location", "mom")
	var activity: Dictionary = record.get("activity", {})
	_expect_true(
		activity.is_empty(),
		"14:05 loaded save does not start the moved afternoon work"
	)

	world_time.call("set_total_hours", 14.22)
	simulator.call("simulate_now")
	record = locations.call("get_npc_location", "mom")
	activity = record.get("activity", {})
	_expect_true(
		activity.is_empty(),
		"14:13 loaded save remains idle before the current afternoon window"
	)

	world_time.call("set_total_hours", 15.05)
	simulator.call("simulate_now")
	simulator.call("simulate_now")
	record = locations.call("get_npc_location", "mom")
	activity = record.get("activity", {})
	_expect_equal(
		String(activity.get("spot_id", "")),
		"mom_magic_lesson",
		"loaded afternoon work can hand off to the magic lesson"
	)

	locations.call("apply_save_data", original_locations)
	simulator.spot_runtime_states = original_runtime_states
	simulator.call("_initialize_definition_runtime_states")
	world_time.call("set_total_hours", original_time)
	world_time.set("auto_advance", original_auto_advance)


func _test_offscreen_starvation_damages_at_hunger_cap(simulator: Node) -> void:
	var record := {
		"last_simulated_total_hours": 10.0,
		"node_state": {
			"social_stats": {
				"hp": 100.0,
				"disabled": 0.0,
				"hunger": 100.0,
			},
			"world_simulation_profile": {
				"passive_needs_enabled": true,
				"passive_healing_per_game_day": 100.0,
				"starvation_damage_per_game_day": 24.0,
				"rates_per_game_hour": {
					"hunger": 7.0,
				},
			},
		},
	}

	simulator.call("_simulate_offscreen_passive_values", record, 11.0, &"Idle")
	var social_stats: Dictionary = record["node_state"]["social_stats"]
	_expect_approx(float(social_stats["hp"]), 99.0, 0.001, "offscreen hunger 100 drains HP")
	_expect_equal(float(social_stats["hunger"]), 100.0, "offscreen hunger stays capped")


func _test_needs_simulator_determinism_and_clamping() -> void:
	var simulator := NpcNeedsSimulator.new()
	var original := {
		"node_state": {
			"social_stats": {
				"hp": 90.0,
				"hunger": 98.0,
				"sleep_need": 20.0,
			},
			"world_simulation_profile": {
				"rates_per_game_hour": {
					"hunger": 7.0,
					"sleep_need": 5.1,
				},
			},
		},
	}
	var unchanged := original.duplicate(true)
	simulator.advance_needs(unchanged, 0.0, &"Idle")
	_expect_equal(unchanged, original, "zero elapsed needs simulation changes nothing")

	var first := original.duplicate(true)
	var second := original.duplicate(true)
	simulator.advance_needs(first, 1.0, &"Idle")
	simulator.advance_needs(second, 1.0, &"Idle")
	_expect_equal(first, second, "identical needs inputs produce identical outputs")
	var stats: Dictionary = first["node_state"]["social_stats"]
	_expect_equal(float(stats["hunger"]), 100.0, "passive hunger remains clamped")
	_expect_approx(float(stats["sleep_need"]), 25.1, 0.001, "passive need rate is preserved")


func _make_loaded_afternoon_spot_states(last_schedule_total_hours: float) -> Dictionary:
	return {
		"mom_eat": {
			"daily_growth": 0.0,
			"done_threshold": 0.0,
			"kind": "food_available",
			"maximum": 100.0,
			"meal_cycle_controller_id": "mom_eat_prep",
			"meal_cycle_id": "mom_meal_cycle",
			"minimum": 0.0,
			"value": 0.0,
		},
		"mom_eat_prep": {
			"cleanup_owner_ids": ["player"],
			"daily_growth": 0.0,
			"done_threshold": 0.0,
			"food_available": false,
			"food_owner_ids": ["mom", "maid", "player"],
			"food_ready_total_hours": -1.0,
			"food_spot_id": "mom_eat",
			"kind": "meal_cycle",
			"last_food_call_meal": "lunch",
			"last_food_call_total_hours": 12.0,
			"last_schedule_total_hours": last_schedule_total_hours,
			"maximum": 100.0,
			"meal": "lunch",
			"meal_called": false,
			"meal_cycle_enabled": true,
			"meal_cycle_id": "mom_meal_cycle",
			"minimum": 0.0,
			"owner_meal_data": {
				"mom": {
					"has_had_breakfast": false,
					"needs_breakfast": true,
				},
				"player": {
					"has_had_breakfast": false,
					"needs_breakfast": true,
				},
			},
			"prep_owner_ids": ["mom", "player"],
			"stage": STAGE_CLEANUP,
			"stage_started_total_hours": 13.0,
			"value": 19.892094,
			"work_call_active": true,
		},
		"mom_magic_lesson": {
			"daily_growth": 1.0,
			"done_threshold": 0.0,
			"kind": "lesson_available",
			"maximum": 1.0,
			"minimum": 0.0,
			"value": 1.0,
		},
		"mom_work": {
			"daily_growth": 50.0,
			"done_threshold": 0.0,
			"kind": "work",
			"maximum": 100.0,
			"minimum": 0.0,
			"value": 65.811111,
		},
	}


func _make_loaded_afternoon_mom_record(total_hours: float, activity: Dictionary) -> Dictionary:
	return {
		"activity": activity.duplicate(true),
		"home_position": Vector2(520.0, 368.0),
		"home_scene_path": "res://scenes/testscenes/realtest1.tscn",
		"last_position": Vector2(1068.499, 367.924),
		"last_simulated_total_hours": total_hours,
		"last_travel_msec": 0,
		"node_name": "MomNpc",
		"node_state": {
			"location_id": "mom",
			"relationship_id": "mom",
			"social_stats": {
				"anger": 0.0,
				"boredom": 51.935763,
				"disabled": 0.0,
				"hp": 100.0,
				"hunger": 41.136205,
				"lonely": 0.0,
				"sleep_need": 48.811344,
				"talk_need": 32.004267,
				"tired": 56.666667,
			},
		},
		"npc_id": "mom",
		"npc_scene_path": "res://scenes/creatures/mom_npc.tscn",
		"pending_travel": {},
		"previous_scene_path": "",
		"scene_path": "res://scenes/testscenes/realtest1.tscn",
		"social_visit_target_id": "",
		"spawn_random": false,
	}


func _make_sleep_definition(spot_id: StringName) -> NpcSpotDefinition:
	var definition := NpcSpotDefinition.new()
	definition.spot_id = spot_id
	definition.scene_path = "res://bedroom.tscn"
	definition.position = Vector2(20.0, 30.0)
	definition.state_name = &"Sleep"
	definition.value_name = &"sleep_need"
	definition.need_threshold = 71.0
	definition.priority = 70
	return definition


func _test_mom_bedtime_outprioritizes_midnight_social_need(simulator: Node) -> void:
	var record := {
		"scene_path": "res://scenes/testscenes/realtest1.tscn",
		"node_state": {
			"social_stats": {
				"sleep_need": 55.0,
				"talk_need": 90.0,
			},
		},
	}
	var definition := simulator.call("_find_best_definition", &"mom", record, 0.0) as NpcSpotDefinition
	_expect_true(definition != null, "Mom has a scheduled activity at midnight")
	if definition == null:
		return
	_expect_equal(definition.spot_id, &"mom_bed", "Mom's bed wins at midnight with sleep_need 55")
	var social_settings: Dictionary = simulator.call("_get_social_seek_settings", record)
	_expect_true(
		definition.priority > int(social_settings.get("priority", 60)),
		"bedtime priority blocks midnight social seeking"
	)


func _test_dad_bedtime_selects_his_side(simulator: Node) -> void:
	var record := {
		"scene_path": "res://scenes/testscenes/realtest1.tscn",
		"node_state": {
			"social_stats": {
				"sleep_need": 55.0,
				"talk_need": 90.0,
			},
		},
	}
	var definition := simulator.call("_find_best_definition", &"dad", record, 0.0) as NpcSpotDefinition
	_expect_true(definition != null, "Dad has a scheduled activity at midnight")
	if definition == null:
		return
	_expect_equal(definition.spot_id, &"dad_bed", "Dad selects his side of the shared bed at midnight")
	_expect_equal(definition.position, Vector2(292.0, 420.0), "Dad's simulated sleep target uses his authored bed side")
	_expect_true(definition.allows_owner_id(&"dad"), "Dad's simulated sleep target recognizes Dad's ownership")
	_expect_false(definition.allows_owner_id(&"mom"), "Dad's simulated sleep target keeps a separate reservation from Mom")


func _expect_equal(actual, expected, message: String) -> void:
	if actual != expected:
		_fail("%s: expected %s, got %s" % [message, str(expected), str(actual)])


func _expect_approx(actual: float, expected: float, tolerance: float, message: String) -> void:
	if absf(actual - expected) > tolerance:
		_fail("%s: expected %.4f, got %.4f" % [message, expected, actual])


func _expect_true(value: bool, message: String) -> void:
	if not value:
		_fail(message)


func _expect_false(value: bool, message: String) -> void:
	if value:
		_fail(message)


func _fail(message: String) -> void:
	_failures.append(message)
