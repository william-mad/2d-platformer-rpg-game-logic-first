extends SceneTree

## Headless runtime verification for the standalone "Nurturing Mother" Anxiety
## & Curfew system, thin NPC bridge, bedroom curfew door, PlayerHud widget,
## and SaveSystem round-trip persistence.

const MotherCareManagerScript = preload("res://scripts/systems/mother_care_system.gd")
const MotherCareNpcBridgeScript = preload("res://scripts/systems/mother_care_npc_bridge.gd")
const BedroomCurfewDoorScript = preload("res://scripts/instances/bedroom_curfew_door_controller.gd")
const MotherCareHudWidgetScript = preload("res://scripts/ui/mother_care_hud_widget.gd")

const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"
const REALTEST1_SCENE := "res://scenes/testscenes/realtest1.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"
const TEST_SAVE_SLOT := "test_mother_care_curfew_slot"

var _failures: Array[String] = []

var _anxiety_changed_events: Array[Dictionary] = []
var _tier_changed_events: Array[Dictionary] = []
var _search_requested_events: Array[Dictionary] = []
var _search_resolved_events: Array[Dictionary] = []
var _curfew_changed_events: Array[Dictionary] = []
var _curfew_warning_events: Array[Dictionary] = []
var _sleep_required_events: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var mother_care := root.get_node_or_null("MotherCareSystem") as MotherCareManagerScript
	var world_time := root.get_node_or_null("WorldTime")
	var dialogue := root.get_node_or_null("DialogueController")
	var player_hud := root.get_node_or_null("PlayerHud")
	var save_system := root.get_node_or_null("SaveSystem")
	var npc_locations := root.get_node_or_null("NpcLocations")

	_expect(mother_care != null, "MotherCareSystem autoload is registered")
	_expect(world_time != null, "WorldTime autoload is registered")
	_expect(dialogue != null, "DialogueController autoload is registered")
	_expect(player_hud != null, "PlayerHud autoload is registered")
	_expect(save_system != null, "SaveSystem autoload is registered")
	_expect(npc_locations != null, "NpcLocations autoload is registered")
	if mother_care == null or world_time == null or dialogue == null or player_hud == null or save_system == null or npc_locations == null:
		_finish()
		return

	_connect_test_spies(mother_care)
	_test_decoupling_and_authored_resources(mother_care)
	_test_zone_rates_and_time_multipliers(mother_care, world_time)
	await _test_searching_bridge_and_reunion(mother_care, world_time, dialogue, npc_locations)
	await _test_mom_relax_radius(mother_care, world_time, npc_locations)
	await _test_curfew_two_strike_escalation_and_teleport(mother_care, world_time, dialogue, player_hud, npc_locations)
	await _test_curfew_bedroom_door_and_drowsiness(mother_care, world_time, dialogue, player_hud)
	await _test_hud_widget_states(mother_care, world_time, player_hud)
	await _test_save_load_round_trip(mother_care, world_time, save_system)

	save_system.call("delete_save", TEST_SAVE_SLOT)
	_finish()


func _connect_test_spies(mother_care: MotherCareManagerScript) -> void:
	mother_care.anxiety_changed.connect(func(val: float, prev: float, zone_id: StringName) -> void:
		_anxiety_changed_events.append({"anxiety": val, "previous": prev, "zone_id": zone_id})
	)
	mother_care.anxiety_tier_changed.connect(func(tier: StringName, prev: StringName, val: float) -> void:
		_tier_changed_events.append({"tier": tier, "previous": prev, "anxiety": val})
	)
	mother_care.mom_search_requested.connect(func(target: String, val: float) -> void:
		_search_requested_events.append({"target": target, "anxiety": val})
	)
	mother_care.mom_search_resolved.connect(func(reason: StringName, val: float) -> void:
		_search_resolved_events.append({"reason": reason, "anxiety": val})
	)
	mother_care.curfew_state_changed.connect(func(active: bool, snap: Dictionary) -> void:
		_curfew_changed_events.append({"active": active, "snapshot": snap})
	)
	mother_care.curfew_warning_triggered.connect(func(strikes: int, snap: Dictionary) -> void:
		_curfew_warning_events.append({"strikes": strikes, "snapshot": snap})
	)
	mother_care.sleep_required_triggered.connect(func(reason: StringName, snap: Dictionary) -> void:
		_sleep_required_events.append({"reason": reason, "snapshot": snap})
	)


func _clear_spies() -> void:
	_anxiety_changed_events.clear()
	_tier_changed_events.clear()
	_search_requested_events.clear()
	_search_resolved_events.clear()
	_curfew_changed_events.clear()
	_curfew_warning_events.clear()
	_sleep_required_events.clear()


func _test_decoupling_and_authored_resources(mother_care: MotherCareManagerScript) -> void:
	var cfg := mother_care.get_config()
	_expect(cfg != null, "MotherCareConfig resource loads")
	_expect(mother_care.get_npc_bridge() != null, "MotherCareNpcBridge child adapter is attached")

	for forbidden_file in [
		"res://scripts/systems/npc_social_planner.gd",
		"res://scripts/systems/npc_social_state_schema.gd",
		"res://scripts/systems/npc_world_simulation.gd",
	]:
		if FileAccess.file_exists(forbidden_file):
			var text := FileAccess.get_file_as_string(forbidden_file).to_lower()
			_expect(
				text.find("mother_care") == -1 and text.find("mothercare") == -1 and text.find("curfew") == -1 and text.find("anxiety") == -1,
				"%s stays decoupled from MotherCare/anxiety/curfew state" % forbidden_file
			)

	var interior_door_text := FileAccess.get_file_as_string("res://scripts/instances/interior_door.gd")
	_expect(
		interior_door_text.find("MotherCare") == -1 and interior_door_text.find("DialogueController") == -1,
		"interior_door.gd stays cleanly decoupled from MotherCare and DialogueController"
	)

	for pair in [
		["search_checkin_dialogue", cfg.search_checkin_dialogue, "Don't you dare disappear like that!"],
		["bedtime_reminder_dialogue", cfg.bedtime_reminder_dialogue, ""],
		["curfew_door_blocked_dialogue", cfg.curfew_door_blocked_dialogue, "I need some sleep."],
		["late_night_drowsy_dialogue", cfg.late_night_drowsy_dialogue, "I need some sleep."],
		["curfew_first_warning_dialogue", cfg.curfew_first_warning_dialogue, "Go to sleep!"],
		["curfew_second_catch_dialogue", cfg.curfew_second_catch_dialogue, "What did I tell you?"],
	]:
		var label: String = pair[0]
		var def := pair[1] as DialogueDefinition
		var required_text: String = pair[2]
		_expect(def != null, "%s is assigned on MotherCareConfig" % label)
		if def != null:
			_expect(def.get_validation_error().is_empty(), "%s passes DialogueDefinition validation" % label)
			if not required_text.is_empty():
				var entry := def.get_node(def.entry_node_id)
				_expect(
					entry != null and entry.speaker_text == required_text,
					"%s entry text equals '%s'" % [label, required_text]
				)
	if cfg.curfew_second_catch_dialogue != null:
		var sorry_node := cfg.curfew_second_catch_dialogue.get_node(&"curfew_catch_2_sorry") as DialogueNode
		_expect(
			sorry_node != null and sorry_node.speaker_id == &"player" and sorry_node.speaker_text == "Sorry.",
			"curfew_second_catch_dialogue second line is Player: 'Sorry.'"
		)


func _test_zone_rates_and_time_multipliers(mother_care: MotherCareManagerScript, world_time: Node) -> void:
	world_time.call("set_time", 0, 10.0)
	mother_care.reset_state(false)
	_clear_spies()

	var cfg := mother_care.get_config()
	_expect(cfg.resolve_zone_for_scene(REALHOMETEST_SCENE) == &"home", "realhometest maps to home zone")
	_expect(cfg.resolve_zone_for_scene(REALTEST1_SCENE) == &"village_safe", "realtest1 maps to village_safe zone")
	_expect(cfg.resolve_zone_for_scene(PATH_TO_JUNGLE_SCENE) == &"outskirts", "path_to_jungle maps to outskirts zone")
	_expect(cfg.resolve_zone_for_scene("res://scenes/unknown/custom_field.tscn") == &"village_safe", "unknown scene falls back cleanly to village_safe")
	_expect(cfg.is_scene_excluded("res://scenes/levels/title_screen.tscn"), "title screen is excluded")

	var home_rate := mother_care.compute_anxiety_rate_per_game_hour(&"home", 12.0, false)
	var village_day := mother_care.compute_anxiety_rate_per_game_hour(&"village_safe", 12.0, false)
	var outskirts_day := mother_care.compute_anxiety_rate_per_game_hour(&"outskirts", 12.0, false)
	var danger_day := mother_care.compute_anxiety_rate_per_game_hour(&"danger", 12.0, false)
	var outskirts_evening := mother_care.compute_anxiety_rate_per_game_hour(&"outskirts", 19.0, false)
	var outskirts_late := mother_care.compute_anxiety_rate_per_game_hour(&"outskirts", 21.0, false)
	var outskirts_curfew := mother_care.compute_anxiety_rate_per_game_hour(&"outskirts", 22.5, false)
	var near_mom_rate := mother_care.compute_anxiety_rate_per_game_hour(&"outskirts", 21.0, true)

	_expect(home_rate < 0.0, "home zone calms anxiety down (rate < 0)")
	_expect(village_day >= 15.0 and village_day < outskirts_day, "village_safe rises briskly and slower than outskirts")
	_expect(outskirts_day >= 35.0 and outskirts_day < danger_day, "outskirts rises quickly and slower than danger zone")
	_expect(danger_day >= 65.0, "danger zone spikes anxiety rapidly")
	_expect(outskirts_evening > outskirts_day, "evening multiplier increases anxiety rise")
	_expect(outskirts_late > outskirts_evening, "late evening multiplier increases anxiety rise further")
	_expect(outskirts_curfew > outskirts_late, "curfew night multiplier accelerates anxiety rise outside")
	_expect(near_mom_rate < 0.0, "being near Mom calms anxiety even in outskirts")

	# Step simulation in outskirts to climb CALM -> CONCERNED -> WORRIED briskly.
	mother_care.step_simulation(0.1, 0.9, PATH_TO_JUNGLE_SCENE, 12.0, false)
	_expect(mother_care.get_anxiety() > 30.0 and mother_care.get_anxiety_tier() == &"CONCERNED", "0.9 game hours in outskirts moves tier to CONCERNED")

	# Combat danger spikes effective zone to danger and climbs into WORRIED/SEARCHING rapidly.
	mother_care.notify_combat_danger(10.0)
	_expect(mother_care.resolve_effective_zone(REALTEST1_SCENE) == &"danger", "combat danger escalates village_safe to danger")
	mother_care.step_simulation(0.1, 0.45, REALTEST1_SCENE, 12.0, false)
	_expect(mother_care.get_anxiety_tier() == &"WORRIED", "combat danger accelerates climb into WORRIED")

	# Returning home calms anxiety down quickly.
	var before_home := mother_care.get_anxiety()
	mother_care.step_simulation(0.1, 1.0, REALHOMETEST_SCENE, 12.0, false)
	_expect(mother_care.get_anxiety() < before_home - 20.0, "spending 1 game hour at home calms anxiety down substantially")

	# Talking with Mom calms anxiety further.
	mother_care.set_anxiety(50.0, &"village_safe")
	mother_care.notify_talked_with_mom()
	_expect(mother_care.get_anxiety() <= 25.0, "talking with Mom reduces anxiety")

	# Sleeping resets anxiety to 0.
	mother_care.set_anxiety(75.0, &"outskirts")
	mother_care.notify_player_slept()
	_expect(is_equal_approx(mother_care.get_anxiety(), 0.0) and mother_care.get_anxiety_tier() == &"CALM", "sleeping resets anxiety cleanly to CALM (0.0)")


func _test_searching_bridge_and_reunion(
	mother_care: MotherCareManagerScript,
	world_time: Node,
	dialogue: Node,
	npc_locations: Node
) -> void:
	world_time.call("set_time", 0, 14.0)
	mother_care.reset_state(false)
	_clear_spies()

	# Seed Mom offscreen in realhometest so the bridge must plan a multi-hop route to path_to_jungle.
	npc_locations.call("apply_save_data", {})
	var seeded_mom_record := {
		"npc_id": "mom",
		"node_name": "Mom",
		"character_profile": {},
		"npc_scene_path": "res://scenes/creatures/mom_npc.tscn",
		"home_scene_path": REALHOMETEST_SCENE,
		"home_position": Vector2(0.0, 374.0),
		"scene_path": REALHOMETEST_SCENE,
		"previous_scene_path": "",
		"last_position": Vector2(0.0, 374.0),
		"node_state": {},
		"activity": {},
		"action": {},
		"pending_travel": {},
		"inventory": InventoryModel.get_empty_save_data(),
		"spawn_random": false,
		"last_travel_msec": 0,
	}
	npc_locations.call("apply_simulated_record", "mom", seeded_mom_record, false)

	var err := change_scene_to_file(PATH_TO_JUNGLE_SCENE)
	_expect(err == OK, "path_to_jungle scene loads for search test")
	await _step_frames(4)

	# Move player away from the entrance arrival point so Mom spawns and must approach first.
	var player := _find_player()
	_expect(player != null, "Player is present in path_to_jungle")
	if player != null:
		await _move_player(player, Vector2(-360.0, player.global_position.y))

	# Push anxiety across SEARCHING threshold in path_to_jungle.
	mother_care.step_simulation(0.1, 5.0, PATH_TO_JUNGLE_SCENE, 19.0, true)
	await _step_frames(4)

	_expect(mother_care.get_anxiety_tier() == &"SEARCHING", "anxiety reaches SEARCHING tier")
	_expect(mother_care.is_searching, "MotherCareSystem enters searching state")
	_expect(
		not _search_requested_events.is_empty() and String(_search_requested_events.back().get("target", "")) == PATH_TO_JUNGLE_SCENE,
		"mom_search_requested emitted with target scene path_to_jungle"
	)

	var bridge := mother_care.get_npc_bridge() as MotherCareNpcBridgeScript
	var bridge_status: Dictionary = bridge.get_bridge_status()
	var route_plan: Dictionary = bridge_status.get("last_route_plan", {})
	_expect(bool(route_plan.get("accepted", false)), "MotherCareNpcBridge planned a valid route via NpcSceneRoutes")
	_expect(String(bridge_status.get("mom_scene_path", "")) == PATH_TO_JUNGLE_SCENE, "Bridge moved Mom into path_to_jungle via NpcLocations")

	var live_mom: Node2D = bridge.find_live_mom()
	_expect(live_mom != null, "Mom spawned live in path_to_jungle to find the player")

	if live_mom != null and player != null:
		# Place Mom well away from player and push anxiety to 100.0 -> Mom sprints after player.
		live_mom.global_position = player.global_position + Vector2(360.0, 0.0)
		mother_care.set_anxiety(100.0, &"outskirts")
		await _step_frames(6)

		var sprint_bridge_status: Dictionary = bridge.get_bridge_status()
		_expect(mother_care.is_sprint_chase_active(), "anxiety 100 while searching activates sprint chase")
		_expect(bool(sprint_bridge_status.get("sprint_chase_active", false)), "MotherCareNpcBridge enters sprint_chase_active at 100 anxiety")
		var player_hud := root.get_node_or_null("PlayerHud")
		if player_hud != null:
			var live_sprint_hud: Dictionary = player_hud.call("get_mother_care_hud_state")
			_expect(
				String(live_sprint_hud.get("substatus_text", "")) == "She's running right after you!",
				"HUD substatus warns that Mom is running right after you at 100 anxiety"
			)
		var move_state := live_mom.get_node_or_null("NpcStateMachine/MoveToTarget")
		var sprint_override := float(move_state.get("speed_override")) if move_state != null else 0.0
		_expect(sprint_override >= 220.0, "Mom MoveToTarget.speed_override boosts to sprint speed (got %.1f)" % sprint_override)

		var peak_run_speed := 0.0
		for _i in range(18):
			await physics_frame
			if live_mom is CharacterBody2D:
				peak_run_speed = maxf(peak_run_speed, absf((live_mom as CharacterBody2D).velocity.x))
		_expect(peak_run_speed >= 200.0, "Mom reaches running horizontal speed >= 200 px/s while chasing at 100 anxiety (got %.1f)" % peak_run_speed)

		live_mom.global_position = player.global_position + Vector2(40.0, 0.0)
		await _step_frames(2)
		mother_care.step_simulation(0.1, 0.0, PATH_TO_JUNGLE_SCENE, 19.0, true)
		await _step_frames(2)

		_expect(bool(dialogue.call("is_dialogue_active")), "meeting searching Mom triggers check-in dialogue")
		var active_report: Dictionary = dialogue.call("dump_active_dialogue")
		_expect(
			StringName(active_report.get("dialogue_id", &"")) == &"mother_care_search_checkin",
			"check-in dialogue uses mother_care_search_checkin definition"
		)
		var found_node := dialogue.get("current_node") as DialogueNode
		_expect(
			found_node != null and found_node.speaker_text == "Don't you dare disappear like that!",
			"search-found dialogue opens with \"Don't you dare disappear like that!\""
		)
		_expect(not mother_care.is_searching, "meeting Mom resolves searching state")
		_expect(not mother_care.is_sprint_chase_active(), "meeting Mom clears sprint_chase_active")
		var restored_override := float(move_state.get("speed_override")) if move_state != null else -1.0
		_expect(is_equal_approx(restored_override, 0.0), "Mom MoveToTarget.speed_override restores to 0.0 after reunion (got %.1f)" % restored_override)
		_expect(not _search_resolved_events.is_empty(), "mom_search_resolved signal emitted")
		_expect(
			mother_care.get_anxiety() <= mother_care.get_config().search_reunion_target_anxiety + 0.01,
			"reunion calms Mom's anxiety down cleanly"
		)
		dialogue.call("choose", &"reassure_mom")
		dialogue.call("advance")
		await _step_frames(2)
		_expect(not bool(dialogue.call("is_dialogue_active")), "check-in dialogue completes cleanly")


func _test_mom_relax_radius(
	mother_care: MotherCareManagerScript,
	world_time: Node,
	npc_locations: Node
) -> void:
	world_time.call("set_time", 0, 12.0)
	mother_care.reset_state(false)
	_clear_spies()

	npc_locations.call("apply_save_data", {})
	var seeded_mom_record := {
		"npc_id": "mom",
		"node_name": "Mom",
		"character_profile": {},
		"npc_scene_path": "res://scenes/creatures/mom_npc.tscn",
		"home_scene_path": REALHOMETEST_SCENE,
		"home_position": Vector2(0.0, 374.0),
		"scene_path": REALTEST1_SCENE,
		"previous_scene_path": REALHOMETEST_SCENE,
		"last_position": Vector2(180.0, 320.0),
		"node_state": {},
		"activity": {},
		"action": {},
		"pending_travel": {},
		"inventory": InventoryModel.get_empty_save_data(),
		"spawn_random": false,
		"last_travel_msec": 0,
	}
	npc_locations.call("apply_simulated_record", "mom", seeded_mom_record, false)

	var err := change_scene_to_file(REALTEST1_SCENE)
	_expect(err == OK, "realtest1 scene loads for Mom relax-radius test")
	await _step_frames(4)

	var player := _find_player()
	var bridge := mother_care.get_npc_bridge() as MotherCareNpcBridgeScript
	var live_mom: Node2D = bridge.find_live_mom()
	_expect(player != null and live_mom != null, "Player and live Mom are present for relax-radius test")
	if player == null or live_mom == null:
		return

	var radius_area := live_mom.get_node_or_null("MomRelaxRadius") as Area2D
	_expect(radius_area != null, "MomNpc includes MomRelaxRadius Area2D")
	if radius_area == null:
		return

	_expect(radius_area.collision_layer == 0, "MomRelaxRadius collision_layer is 0 (non-colliding sensor)")
	_expect(
		radius_area.collision_mask == (MomRelaxRadius.PLAYER_COLLISION_LAYER_MASK | MomRelaxRadius.PLAYER_CLONE_COLLISION_LAYER_MASK),
		"MomRelaxRadius collision_mask detects Layer 2 player and Layer 13 player_clone"
	)
	_expect(not radius_area.monitorable, "MomRelaxRadius monitorable is false")
	_expect(radius_area.monitoring, "MomRelaxRadius monitoring is true")

	# Start outside Mom's relax radius with elevated anxiety.
	await _move_player(player, live_mom.global_position + Vector2(360.0, 0.0))
	mother_care.set_anxiety(55.0, &"village_safe")
	await _step_frames(3)
	_expect(not bool(radius_area.call("has_player_inside")), "player outside 220px is not inside MomRelaxRadius")
	_expect(not mother_care.is_player_in_mom_relax_radius(), "MotherCareSystem reports player outside relax radius")

	# Step into Mom's relax radius -> immediate calm drop + continuous relaxation down to CALM.
	await _move_player(player, live_mom.global_position + Vector2(80.0, 0.0))
	await _step_frames(3)
	_expect(bool(radius_area.call("has_player_inside")), "stepping within 220px triggers MomRelaxRadius")
	_expect(mother_care.is_player_in_mom_relax_radius(), "MotherCareSystem tracks player inside MomRelaxRadius")
	_expect(mother_care.get_anxiety() <= 40.0, "entering MomRelaxRadius immediately eases Mom's anxiety (got %.1f)" % mother_care.get_anxiety())

	mother_care.step_simulation(1.5, 0.0, REALTEST1_SCENE, 12.0, false)
	_expect(
		mother_care.get_anxiety() < 25.0 and mother_care.get_anxiety_tier() == &"CALM",
		"standing inside MomRelaxRadius relaxes Mom down to CALM (got %.1f / %s)" % [mother_care.get_anxiety(), String(mother_care.get_anxiety_tier())]
	)

	# Step back out of Mom's relax radius.
	await _move_player(player, live_mom.global_position + Vector2(360.0, 0.0))
	await _step_frames(3)
	_expect(not bool(radius_area.call("has_player_inside")), "stepping outside clears MomRelaxRadius")
	_expect(not mother_care.is_player_in_mom_relax_radius(), "MotherCareSystem clears relax radius flag on exit")


func _test_curfew_two_strike_escalation_and_teleport(
	mother_care: MotherCareManagerScript,
	world_time: Node,
	dialogue: Node,
	player_hud: Node,
	npc_locations: Node
) -> void:
	world_time.call("set_time", 0, 23.0)
	mother_care.reset_state(false)
	_clear_spies()

	npc_locations.call("apply_save_data", {})
	var seeded_mom_record := {
		"npc_id": "mom",
		"node_name": "Mom",
		"character_profile": {},
		"npc_scene_path": "res://scenes/creatures/mom_npc.tscn",
		"home_scene_path": REALHOMETEST_SCENE,
		"home_position": Vector2(0.0, 374.0),
		"scene_path": REALHOMETEST_SCENE,
		"previous_scene_path": "",
		"last_position": Vector2(0.0, 374.0),
		"node_state": {},
		"activity": {},
		"action": {},
		"pending_travel": {},
		"inventory": InventoryModel.get_empty_save_data(),
		"spawn_random": false,
		"last_travel_msec": 0,
	}
	npc_locations.call("apply_simulated_record", "mom", seeded_mom_record, false)

	var err := change_scene_to_file(REALTEST1_SCENE)
	_expect(err == OK, "realtest1 scene loads for 23:00/23:30 two-strike curfew test")
	await _step_frames(4)

	var player := _find_player()
	_expect(player != null, "Player present in realtest1 for two-strike curfew test")
	if player == null:
		return
	await _move_player(player, Vector2(420.0, player.global_position.y))

	# 1st catch around 23:00: Mom dispatches and finds the player.
	mother_care.step_simulation(0.1, 0.2, REALTEST1_SCENE, 23.0, true)
	await _step_frames(4)
	_expect(mother_care.is_searching, "Mom sets out to find player at 23:00 curfew")

	var bridge := mother_care.get_npc_bridge() as MotherCareNpcBridgeScript
	var live_mom: Node2D = bridge.find_live_mom()
	_expect(live_mom != null, "Mom is live in realtest1 for 23:00 1st catch")
	if live_mom == null:
		return

	live_mom.global_position = player.global_position + Vector2(36.0, 0.0)
	await _step_frames(2)
	mother_care.step_simulation(0.1, 0.0, REALTEST1_SCENE, 23.05, true)
	await _step_frames(2)

	_expect(mother_care.curfew_catch_count == 1, "1st catch at 23:00 sets curfew_catch_count = 1")
	_expect(
		not _curfew_warning_events.is_empty() and int(_curfew_warning_events.back().get("strikes", 0)) == 1,
		"curfew_warning_triggered emitted for strike 1"
	)
	_expect(bool(dialogue.call("is_dialogue_active")), "1st catch at 23:00 opens warning dialogue")
	var warn_node_1 := dialogue.get("current_node") as DialogueNode
	_expect(
		warn_node_1 != null and warn_node_1.speaker_id == &"mom" and warn_node_1.speaker_text == "Go to sleep!",
		"23:00 warning line 1 is Mom: 'Go to sleep!'"
	)
	dialogue.call("advance")
	await _step_frames(1)
	var warn_node_2 := dialogue.get("current_node") as DialogueNode
	_expect(
		warn_node_2 != null and warn_node_2.speaker_id == &"mom" and warn_node_2.speaker_text == "And I won't tell you again.",
		"23:00 warning line 2 is Mom: \"And I won't tell you again.\""
	)
	dialogue.call("advance")
	await _step_frames(2)
	_expect(not bool(dialogue.call("is_dialogue_active")), "23:00 warning dialogue completes cleanly")

	var warning_hud: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(
		String(warning_hud.get("status_text", "")).to_lower().find("final warning") != -1
		and StringName(warning_hud.get("portrait_expression", &"")) == &"stern",
		"HUD shows stern final-warning status after 23:00 strike 1"
	)

	# 2nd catch around 23:30: player ignores warning -> Mom catches again -> "What did I tell you?" / "Sorry." -> teleport to room -> fade out sleep!
	_clear_spies()
	world_time.call("set_time", 0, 23.5)
	await _step_frames(2)
	live_mom = bridge.find_live_mom()
	if live_mom != null:
		live_mom.global_position = player.global_position + Vector2(260.0, 0.0)
	mother_care.step_simulation(0.1, 0.1, REALTEST1_SCENE, 23.5, true)
	await _step_frames(2)
	_expect(mother_care.is_searching, "Mom searches again at 23:30 after short warning cooldown")

	live_mom = bridge.find_live_mom()
	if live_mom != null:
		live_mom.global_position = player.global_position + Vector2(36.0, 0.0)
	await _step_frames(2)
	mother_care.step_simulation(0.1, 0.0, REALTEST1_SCENE, 23.55, true)
	await _step_frames(2)

	_expect(mother_care.curfew_catch_count == 2, "2nd catch at 23:30 increments curfew_catch_count = 2")
	_expect(bool(dialogue.call("is_dialogue_active")), "2nd catch at 23:30 opens catch dialogue")
	var catch_2_node_1 := dialogue.get("current_node") as DialogueNode
	_expect(
		catch_2_node_1 != null and catch_2_node_1.speaker_id == &"mom" and catch_2_node_1.speaker_text == "What did I tell you?",
		"23:30 2nd catch line 1 is Mom: 'What did I tell you?'"
	)
	dialogue.call("advance")
	await _step_frames(1)
	var catch_2_node_2 := dialogue.get("current_node") as DialogueNode
	_expect(
		catch_2_node_2 != null and catch_2_node_2.speaker_id == &"player" and catch_2_node_2.speaker_text == "Sorry.",
		"23:30 2nd catch line 2 is Player: 'Sorry.'"
	)

	# Give Mom and another NPC high sleep_need before forced teleport sleep to verify overnight NPC simulation matches bed sleep.
	if live_mom != null:
		var mom_machine := live_mom.get_node_or_null("NpcStateMachine")
		if mom_machine != null and mom_machine.has_method("set_value"):
			mom_machine.call("set_value", &"sleep_need", 88.0, null, false)
			mom_machine.call("set_value", &"tired", 72.0, null, false)
	for live_other in get_nodes_in_group("npc"):
		if live_other is Node and is_instance_valid(live_other):
			var other_machine := (live_other as Node).get_node_or_null("NpcStateMachine")
			if other_machine != null and other_machine.has_method("set_value"):
				other_machine.call("set_value", &"sleep_need", 86.0, null, false)

	# Advance "Sorry." -> Mom carries player piggyback for a moment, fades out, then wakes in bedroom at 06:00.
	var prev_curfew_walk := mother_care.get_config().piggyback_curfew_walk_seconds
	mother_care.get_config().piggyback_curfew_walk_seconds = 0.25
	dialogue.call("advance")
	await _step_frames(3)
	_expect(mother_care.is_piggyback_active(), "2nd curfew catch starts piggyback carry before fade-out to morning")
	_expect(mother_care.get_piggyback_mode() == &"curfew_sleep", "2nd curfew catch uses curfew_sleep piggyback mode")
	for _wait in range(90):
		await _step_frames(1)
		if not mother_care.is_piggyback_active() and current_scene != null and current_scene.scene_file_path == REALHOMETEST_SCENE and mother_care.last_curfew_teleport_completed:
			break
	await _step_frames(2)
	mother_care.get_config().piggyback_curfew_walk_seconds = prev_curfew_walk

	_expect(
		current_scene != null and current_scene.scene_file_path == REALHOMETEST_SCENE,
		"2nd catch teleports player from realtest1 back to realhometest"
	)
	_expect(mother_care.last_curfew_teleport_completed, "teleport-to-bedroom phase executed before fade-out sleep")
	var teleported_player := _find_player()
	_expect(
		teleported_player != null and teleported_player.global_position.x < -561.5,
		"player is inside their bedroom after 23:30 teleport-to-room sleep"
	)
	var after_teleport_hour := float(world_time.call("get_snapshot").get("time_of_day_hours", 0.0))
	_expect(
		after_teleport_hour >= 6.0 and after_teleport_hour < 6.1,
		"23:30 teleport + fade-out sleep advances clock to 06:00 morning (got %.4f)" % after_teleport_hour
	)
	_expect(not mother_care.is_curfew_active(), "curfew clears after 23:30 teleport sleep")
	_expect(mother_care.curfew_catch_count == 0, "curfew_catch_count resets to 0 after sleeping")
	_expect(is_equal_approx(mother_care.get_anxiety(), 0.0), "anxiety resets to 0.0 after sleeping")

	# Verify NPCs were simulated sleeping overnight (sleep_need refreshed just like bed sleep).
	var mom_after_record: Dictionary = npc_locations.call("get_record_snapshot", "mom")
	var mom_after_stats: Dictionary = (mom_after_record.get("node_state", {}) as Dictionary).get("social_stats", {})
	var mom_sleep_after := float(mom_after_stats.get("sleep_need", 99.0))
	_expect(
		mom_sleep_after <= 2.0,
		"forced curfew teleport sleep simulates Mom sleeping overnight (sleep_need=%.1f, expected <= 2.0)" % mom_sleep_after
	)
	var checked_other_npc := false
	for npc_id in npc_locations.call("get_record_ids_snapshot"):
		var id_str := String(npc_id)
		if id_str == "mom":
			continue
		var rec: Dictionary = npc_locations.call("get_record_snapshot", id_str)
		var stats: Dictionary = (rec.get("node_state", {}) as Dictionary).get("social_stats", {})
		if stats.has("sleep_need"):
			checked_other_npc = true
			var other_sleep := float(stats.get("sleep_need", 99.0))
			_expect(
				other_sleep <= 2.0,
				"forced curfew teleport sleep simulates NPC '%s' sleeping overnight (sleep_need=%.1f)" % [id_str, other_sleep]
			)
	_expect(checked_other_npc, "at least one other tracked NPC was checked for overnight sleep simulation")


func _test_curfew_bedroom_door_and_drowsiness(
	mother_care: MotherCareManagerScript,
	world_time: Node,
	dialogue: Node,
	player_hud: Node
) -> void:
	world_time.call("set_time", 0, 21.5)
	mother_care.reset_state(false)
	_clear_spies()

	var err := change_scene_to_file(REALHOMETEST_SCENE)
	_expect(err == OK, "realhometest scene loads for curfew test")
	await _step_frames(4)

	var home := current_scene
	var player := _find_player()
	var bedroom_door := home.get_node_or_null("BedroomClassroomInteriorDoor") as InteriorDoor
	var curfew_ctrl := home.get_node_or_null("BedroomCurfewDoorController") as BedroomCurfewDoorScript
	_expect(player != null and bedroom_door != null and curfew_ctrl != null, "realhometest has Player, BedroomClassroomInteriorDoor, and BedroomCurfewDoorController")
	if player == null or bedroom_door == null or curfew_ctrl == null:
		return

	# Before 22:00: curfew is off, bedroom door allows player.
	_expect(not mother_care.is_curfew_active(), "curfew is inactive at 21:30")
	_expect(bedroom_door.allow_player, "bedroom door allows player at 21:30")
	_expect(not curfew_ctrl.is_curfew_cue_visible(), "curfew door visual cue is hidden before 22:00")

	# Place player OUTSIDE bedroom (classroom side) and cross 22:00.
	await _move_player(player, Vector2(-470.0, 374.0))
	world_time.call("set_time", 0, 22.0)
	await _step_frames(3)

	_expect(mother_care.is_curfew_active(), "curfew activates at 22:00")
	_expect(
		not _curfew_changed_events.is_empty() and bool(_curfew_changed_events.back().get("active", false)),
		"curfew_state_changed(true) emitted at 22:00"
	)
	_expect(mother_care.bedtime_notice_shown_day == 0, "bedtime notice day recorded at 22:00")
	_expect(bedroom_door.allow_player, "bedroom door stays openable from outside so player can enter bedroom during curfew")

	# Regression: max-anxiety reunion during curfew (22:15) must prioritize bedtime reminder over daytime search_checkin.
	mother_care.set_anxiety(100.0, &"village_safe", REALHOMETEST_SCENE, 22.25)
	mother_care.request_mom_search(REALHOMETEST_SCENE)
	var reminder_res: Dictionary = mother_care.handle_mom_search_reunion(player, null, 22.25)
	_expect(bool(reminder_res.get("accepted", false)), "22:15 max-anxiety reunion opens bedtime reminder dialogue cleanly")
	var bedtime_def := dialogue.get("current_definition") as DialogueDefinition
	_expect(
		bedtime_def != null and bedtime_def.dialogue_id == &"mother_care_bedtime_reminder",
		"22:15 max-anxiety reunion prioritizes mother_care_bedtime_reminder over mother_care_search_checkin"
	)
	dialogue.call("advance")
	await _step_frames(2)
	_expect(not bool(dialogue.call("is_dialogue_active")), "bedtime reminder dialogue closes cleanly")

	# Move player INSIDE bedroom right next to the bedroom door.
	await _move_player(player, Vector2(-605.0, 374.0))
	curfew_ctrl.reconcile_lock_state()
	await _step_frames(3)

	_expect(not bedroom_door.allow_player, "bedroom door locks for player once inside bedroom during curfew")
	_expect(curfew_ctrl.is_curfew_cue_visible(), "bedroom door curfew visual cue is visible while locked")

	var denied_passage: Dictionary = bedroom_door.request_passage(player)
	_expect(not bool(denied_passage.get("accepted", true)), "InteriorDoor denies bedroom exit passage during curfew")

	# Attempt to interact with the locked bedroom door -> triggers "I need some sleep." dialogue.
	_expect(curfew_ctrl.can_interact(player), "BedroomCurfewDoorController accepts interaction from inside bedroom")
	var interacted := curfew_ctrl.interact(player)
	_expect(interacted, "interacting with curfew-locked bedroom door succeeds")
	_expect(bool(dialogue.call("is_dialogue_active")), "curfew door attempt opens modal dialogue")
	var door_node := dialogue.get("current_node") as DialogueNode
	_expect(
		door_node != null and door_node.speaker_text == "I need some sleep.",
		"curfew door blocked dialogue says exactly 'I need some sleep.'"
	)
	dialogue.call("advance")
	await _step_frames(2)
	_expect(not bool(dialogue.call("is_dialogue_active")), "curfew door blocked dialogue finishes cleanly")

	# Staying awake past late-night drowsiness threshold (23:30) triggers drowsiness scene and transitions to sleep.
	_clear_spies()
	world_time.call("set_time", 0, 23.6)
	await _step_frames(2)
	mother_care.step_simulation(2.5, 0.0, REALHOMETEST_SCENE, 23.6, true)
	await _step_frames(2)

	_expect(not _sleep_required_events.is_empty(), "staying awake past 23:30 emits sleep_required_triggered")
	_expect(bool(dialogue.call("is_dialogue_active")), "late-night drowsiness opens 'I need some sleep.' dialogue")
	var drowsy_node := dialogue.get("current_node") as DialogueNode
	_expect(
		drowsy_node != null and drowsy_node.speaker_text == "I need some sleep.",
		"late-night drowsiness dialogue says exactly 'I need some sleep.'"
	)

	# Elevate live NPC sleep_need before late-night drowsiness forced sleep to verify overnight simulation runs here too.
	for live_home_npc in get_nodes_in_group("npc"):
		if live_home_npc is Node and is_instance_valid(live_home_npc):
			var home_machine := (live_home_npc as Node).get_node_or_null("NpcStateMachine")
			if home_machine != null and home_machine.has_method("set_value"):
				home_machine.call("set_value", &"sleep_need", 84.0, null, false)

	# Complete the drowsiness dialogue -> transitions player to sleep until 06:00 morning.
	dialogue.call("advance")
	await _step_frames(6)

	var morning_hour := float(world_time.call("get_snapshot").get("time_of_day_hours", 0.0))
	_expect(morning_hour >= 6.0 and morning_hour < 6.1, "late-night sleep transition advances clock to 06:00 morning (got %.4f)" % morning_hour)
	_expect(not mother_care.is_curfew_active(), "curfew clears after sleeping until 06:00")
	_expect(bedroom_door.allow_player, "bedroom door unlocks after sleeping until 06:00")
	_expect(not curfew_ctrl.is_curfew_cue_visible(), "curfew door visual cue hides after morning unlock")
	for live_home_npc in get_nodes_in_group("npc"):
		if live_home_npc is Node and is_instance_valid(live_home_npc):
			var home_machine := (live_home_npc as Node).get_node_or_null("NpcStateMachine")
			if home_machine != null and home_machine.has_method("get_value"):
				var home_sleep_after := float(home_machine.call("get_value", &"sleep_need"))
				_expect(
					home_sleep_after <= 2.0,
					"drowsiness forced sleep simulates live NPC '%s' sleeping overnight (sleep_need=%.1f)" % [(live_home_npc as Node).name, home_sleep_after]
				)

	# Explicit 05:30 -> 06:00 clock unlock check without sleep transition.
	world_time.call("set_time", 1, 5.5)
	await _step_frames(3)
	_expect(mother_care.is_curfew_active() and not bedroom_door.allow_player, "curfew re-locks bedroom door at 05:30")
	_clear_spies()
	world_time.call("set_time", 1, 6.0)
	await _step_frames(3)
	_expect(not mother_care.is_curfew_active(), "curfew clears automatically at 06:00")
	_expect(
		not _curfew_changed_events.is_empty() and not bool(_curfew_changed_events.back().get("active", true)),
		"curfew_state_changed(false) emitted at 06:00"
	)
	_expect(bedroom_door.allow_player, "bedroom door unlocks automatically at 06:00")
	var morning_passage: Dictionary = bedroom_door.request_passage(player)
	_expect(bool(morning_passage.get("accepted", false)), "player can exit bedroom door freely at 06:00")

	var hud_state: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(not bool(hud_state.get("curfew_badge_visible", true)), "HUD curfew badge hides at 06:00")


func _test_hud_widget_states(
	mother_care: MotherCareManagerScript,
	world_time: Node,
	player_hud: Node
) -> void:
	world_time.call("set_time", 1, 12.0)
	mother_care.reset_state(true)
	var widget := player_hud.call("get_mother_care_widget") as MotherCareHudWidgetScript
	_expect(widget != null, "PlayerHud exposes MotherCareHudWidget")
	if widget == null:
		return

	widget.clear_care_notice()
	widget.refresh_now()
	await _step_frames(2)

	var calm_state: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(not bool(calm_state.get("visible", true)), "MotherCareHudWidget is hidden when Mom is CALM and no curfew/notice is active")
	_expect(not bool(calm_state.get("card_visible", true)), "MotherCare anxiety bar/card is hidden when Mom is CALM")
	_expect(bool(calm_state.get("portrait_loaded", false)), "Mom portrait texture is loaded in HUD widget")
	_expect(StringName(calm_state.get("tier", &"")) == &"CALM", "HUD reflects CALM tier")
	_expect(StringName(calm_state.get("portrait_expression", &"")) == &"warm", "HUD shows warm portrait when CALM")
	_expect(not bool(calm_state.get("curfew_badge_visible", true)), "curfew badge hidden during daytime")

	mother_care.set_anxiety(38.0, &"outskirts")
	await _step_frames(2)
	var concerned_state: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(bool(concerned_state.get("visible", false)), "MotherCareHudWidget becomes visible once Mom becomes CONCERNED")
	_expect(bool(concerned_state.get("card_visible", false)), "MotherCare anxiety bar/card appears when Mom is CONCERNED")
	_expect(StringName(concerned_state.get("tier", &"")) == &"CONCERNED", "HUD updates to CONCERNED")
	_expect(StringName(concerned_state.get("portrait_expression", &"")) == &"worried", "HUD switches to worried portrait when CONCERNED")
	_expect(bool(concerned_state.get("notice_visible", false)), "diegetic escalation notice appears on tier climb")

	var card_rect: Rect2 = concerned_state.get("card_rect", Rect2())
	_expect(
		card_rect.position.x >= 0.0
		and card_rect.position.y >= 0.0
		and card_rect.end.x <= 754.0
		and card_rect.end.y <= 496.0,
		"MotherCareHudWidget sits cleanly inside the 754x496 viewport (got %s)" % str(card_rect)
	)

	mother_care.set_anxiety(68.0, &"outskirts")
	await _step_frames(2)
	var worried_state: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(String(worried_state.get("status_text", "")) == "Mom is worried", "HUD status pill says 'Mom is worried'")

	mother_care.set_anxiety(92.0, &"outskirts")
	await _step_frames(2)
	var searching_state: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(String(searching_state.get("status_text", "")) == "Mom is looking for you", "HUD status pill says 'Mom is looking for you'")
	_expect(StringName(searching_state.get("portrait_expression", &"")) == &"anxious", "HUD uses anxious portrait when SEARCHING")

	# Calming back down during daytime hides the bar again cleanly.
	mother_care.reset_state(true)
	widget.clear_care_notice()
	widget.refresh_now()
	await _step_frames(2)
	var recalm_state: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(
		not bool(recalm_state.get("card_visible", true)) and not bool(recalm_state.get("visible", true)),
		"MotherCare HUD bar hides cleanly again when Mom returns to CALM"
	)

	world_time.call("set_time", 1, 22.25)
	await _step_frames(2)
	var dialogue := root.get_node_or_null("DialogueController")
	if dialogue != null and bool(dialogue.call("is_dialogue_active")):
		dialogue.call("cancel_dialogue", "test_cleanup")
		await _step_frames(2)
	var curfew_hud: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(bool(curfew_hud.get("visible", false)) and bool(curfew_hud.get("card_visible", false)), "HUD reappears during curfew even at 0 anxiety")
	_expect(bool(curfew_hud.get("curfew_badge_visible", false)), "HUD curfew badge appears after 22:00")


func _test_save_load_round_trip(
	mother_care: MotherCareManagerScript,
	world_time: Node,
	save_system: Node
) -> void:
	var prev_auto_advance := bool(world_time.get("auto_advance"))
	world_time.set("auto_advance", false)
	world_time.call("set_time", 2, 22.75)
	mother_care.reset_state(false)
	mother_care.set_anxiety(72.5, &"outskirts")
	mother_care.is_searching = true
	mother_care.search_target_scene = PATH_TO_JUNGLE_SCENE
	mother_care.curfew_active = true
	mother_care.curfew_catch_count = 1
	mother_care.curfew_catch_night_key = 2
	mother_care.bedtime_notice_shown_day = 2
	mother_care.bedtime_reminder_pending = true
	mother_care.bedtime_reminder_spoken_day = 1
	mother_care.sleep_required_triggered_night_key = 1

	var saved := bool(save_system.call("save_game", TEST_SAVE_SLOT))
	_expect(saved, "SaveSystem saves MotherCare state cleanly")

	# Wipe runtime state completely.
	save_system.call("clear_runtime_values")
	await _step_frames(2)
	_expect(is_equal_approx(mother_care.get_anxiety(), 0.0), "clear_runtime_values resets anxiety to 0.0")
	_expect(not mother_care.is_searching, "clear_runtime_values resets searching flag")
	_expect(not mother_care.is_curfew_active(), "clear_runtime_values resets curfew flag")

	# Load back and verify round-trip fidelity.
	var loaded := bool(save_system.call("load_game", TEST_SAVE_SLOT))
	_expect(loaded, "SaveSystem loads saved MotherCare slot cleanly")
	await _step_frames(6)

	_expect(is_equal_approx(mother_care.get_anxiety(), 72.5), "save/load restores exact anxiety value (72.5)")
	_expect(mother_care.get_anxiety_tier() == &"WORRIED", "save/load restores exact tier (WORRIED)")
	_expect(mother_care.is_searching, "save/load restores searching flag")
	_expect(mother_care.search_target_scene == PATH_TO_JUNGLE_SCENE, "save/load restores search_target_scene")
	_expect(mother_care.is_curfew_active(), "save/load restores curfew_active state")
	_expect(mother_care.curfew_catch_count == 1, "save/load restores curfew_catch_count")
	_expect(mother_care.curfew_catch_night_key == 2, "save/load restores curfew_catch_night_key")
	_expect(mother_care.bedtime_notice_shown_day == 2, "save/load restores bedtime_notice_shown_day")
	_expect(mother_care.bedtime_reminder_pending, "save/load restores bedtime_reminder_pending")
	_expect(mother_care.bedtime_reminder_spoken_day == 1, "save/load restores bedtime_reminder_spoken_day")
	_expect(mother_care.sleep_required_triggered_night_key == 1, "save/load restores sleep_required_triggered_night_key")
	world_time.set("auto_advance", prev_auto_advance)


func _find_player() -> CharacterBody2D:
	for candidate in get_nodes_in_group("player"):
		if candidate is CharacterBody2D and is_instance_valid(candidate):
			return candidate as CharacterBody2D
	return null


func _move_player(player: CharacterBody2D, target_pos: Vector2) -> void:
	player.global_position = target_pos
	player.velocity = Vector2.ZERO
	for _i in range(6):
		await physics_frame
	await process_frame


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	var lingering := current_scene
	current_scene = null
	if lingering != null and is_instance_valid(lingering):
		lingering.free()
	if _failures.is_empty():
		print("MOTHER_CARE_CURFEW_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error("FAIL: " + failure)
	quit(1)
