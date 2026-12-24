extends SceneTree

## Headless runtime verification for hiding in bushes from a searching Mom:
## unseen hide breaks her pursuit, she paces the last-seen spot, then loses track;
## a spotted hide does not fool her; hiding drops a 100-anxiety sprint to a walk.

const MotherCareManagerScript = preload("res://scripts/systems/mother_care_system.gd")
const MotherCareNpcBridgeScript = preload("res://scripts/systems/mother_care_npc_bridge.gd")

const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"

var _failures: Array[String] = []
var _resolved_reasons: Array[StringName] = []
var _lost_track_events: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var mother_care := root.get_node_or_null("MotherCareSystem") as MotherCareManagerScript
	var world_time := root.get_node_or_null("WorldTime")
	var dialogue := root.get_node_or_null("DialogueController")
	var npc_locations := root.get_node_or_null("NpcLocations")
	var player_hud := root.get_node_or_null("PlayerHud")
	if mother_care == null or world_time == null or dialogue == null or npc_locations == null or player_hud == null:
		_expect(false, "required autoloads are registered")
		_finish()
		return

	mother_care.mom_search_resolved.connect(func(reason: StringName, _a: float) -> void:
		_resolved_reasons.append(reason)
	)
	mother_care.mom_lost_track_of_player.connect(func(_pos: Vector2) -> void:
		_lost_track_events += 1
	)

	var cfg := mother_care.get_config()
	_expect(cfg.hide_spotted_distance > cfg.search_reunion_distance, "spotted distance exceeds reunion distance so diving in close is noticed")
	_expect(cfg.hide_lose_track_seconds > 0.0, "hide_lose_track_seconds is configured")

	world_time.set("auto_advance", false)
	world_time.call("set_time", 0, 14.0)
	mother_care.reset_state(false)
	var progression := root.get_node_or_null("ProgressionSystem")
	if progression != null and progression.has_method("unlock_field_abilities_for_testing"):
		progression.call("unlock_field_abilities_for_testing")
	_seed_mom(npc_locations)

	var err := change_scene_to_file(PATH_TO_JUNGLE_SCENE)
	_expect(err == OK, "path_to_jungle loads")
	await _step_frames(4)

	# 1. Bushes are placed and wired as hidden spots on the right layers.
	var bush := current_scene.get_node_or_null("JungleHideBushEast") as Area2D
	var bush_west := current_scene.get_node_or_null("JungleHideBushWest") as Area2D
	_expect(bush != null and bush_west != null, "path_to_jungle has east and west hide bushes")
	if bush == null:
		_finish()
		return
	_expect(bush.is_in_group(&"hidden_spot"), "hide bush is in hidden_spot group")
	_expect(bush.get_collision_mask_value(2), "hide bush detects player layer 2")
	_expect(bush.get_collision_mask_value(4), "hide bush keeps detecting the hidden layer 4 while occupied")
	_expect(bush.collision_layer == 0 and not bush.monitorable, "hide bush is a non-colliding sensor")

	var player := _find_player()
	_expect(player != null, "Player present")
	if player == null:
		_finish()
		return
	await _move_player(player, Vector2(bush.global_position.x, 375.0))

	# 2. Mom comes searching.
	mother_care.step_simulation(0.1, 5.0, PATH_TO_JUNGLE_SCENE, 19.0, true)
	await _step_frames(4)
	_expect(mother_care.is_searching, "Mom is searching in path_to_jungle")
	var bridge := mother_care.get_npc_bridge() as MotherCareNpcBridgeScript
	var mom: Node2D = bridge.find_live_mom()
	_expect(mom != null, "Mom is live in path_to_jungle")
	if mom == null:
		_finish()
		return

	# 3. Unseen dive: Mom far away -> hidden from her.
	_place_mom(mom, player.global_position + Vector2(600.0, 0.0))
	var hid := await _set_player_hidden(player, true)
	_expect(hid, "pressing charm next to the bush enters the Hidden state")
	mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
	await _step_frames(3)
	_expect(mother_care.is_player_hiding(player), "MotherCare sees the player is in a hiding spot")
	_expect(mother_care.is_player_hidden_from_mom(), "unseen dive hides the player from Mom")
	_expect(not mother_care.was_hide_spotted(), "Mom did not spot the dive from 600px")
	_expect(bool(mother_care.get_snapshot().get("player_hidden_from_mom", false)), "snapshot exposes player_hidden_from_mom")

	var status: Dictionary = bridge.get_bridge_status()
	_expect(bool(status.get("searching_hide_area", false)), "bridge switches Mom to searching the hide area")
	var probe_pos: Vector2 = status.get("search_probe_position", Vector2.ZERO)
	_expect(absf(probe_pos.x - bush.global_position.x) <= 8.0, "Mom heads for the last-seen spot first (probe %.1f vs bush %.1f)" % [probe_pos.x, bush.global_position.x])

	var hud: Dictionary = player_hud.call("get_mother_care_hud_state")
	_expect(String(hud.get("substatus_text", "")) == "She can't see you · stay hidden", "HUD tells the player Mom can't see them")

	# 4. Mom standing right on top of the bush still can't find the hidden player.
	_place_mom(mom, player.global_position + Vector2(40.0, 0.0))
	mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
	await _step_frames(2)
	_expect(not bool(dialogue.call("is_dialogue_active")), "Mom next to the bush does not find the hidden player")
	_expect(mother_care.is_searching, "Mom keeps searching while the player stays hidden")

	# Pacing: once she reaches the probe, it flips to one side of the last-seen spot.
	_place_mom(mom, Vector2(probe_pos.x, mom.global_position.y))
	bridge.call("_direct_live_mom_toward_player", mom)
	var paced_pos: Vector2 = bridge.get_bridge_status().get("search_probe_position", Vector2.ZERO)
	_expect(absf(absf(paced_pos.x - bush.global_position.x) - cfg.hide_search_pace_distance) <= 1.0, "Mom paces to one side of the last-seen spot")

	# 5. After searching the area long enough, she loses track.
	_resolved_reasons.clear()
	for _i in range(int(ceil(cfg.hide_lose_track_seconds)) + 1):
		_place_mom(mom, player.global_position + Vector2(60.0, 0.0))
		mother_care.step_simulation(1.0, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
		if not mother_care.is_searching:
			break
	await _step_frames(2)
	_expect(not mother_care.is_searching, "Mom gives up searching after losing track")
	_expect(_resolved_reasons.has(&"lost_track"), "mom_search_resolved emits reason lost_track")
	_expect(_lost_track_events == 1, "mom_lost_track_of_player emitted once")
	_expect(not bool(bridge.get_bridge_status().get("searching_hide_area", true)), "bridge stops pacing after she gives up")

	# She does not instantly restart the search, even at max anxiety.
	mother_care.set_anxiety(100.0, &"outskirts")
	await _step_frames(1)
	_expect(not mother_care.is_searching, "lost-track cooldown stops an immediate re-search at 100 anxiety")

	var left_hide := await _set_player_hidden(player, false)
	_expect(left_hide, "pressing charm again leaves the bush")
	mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
	_expect(not mother_care.is_player_hiding(player) and not mother_care.is_player_hidden_from_mom(), "leaving the bush clears hidden state")

	# 6. Spotted dive: Mom close and standing still sees you duck in.
	mother_care.reset_state(false)
	mother_care.set_anxiety(90.0, &"outskirts")
	if not mother_care.is_searching:
		mother_care.request_mom_search(PATH_TO_JUNGLE_SCENE)
	await _step_frames(2)
	mom = bridge.find_live_mom()
	if mom != null:
		_place_mom(mom, player.global_position + Vector2(200.0, 0.0))
		await _set_player_hidden(player, true)
		mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
		_expect(mother_care.was_hide_spotted(), "Mom 200px away spots the player diving in")
		_expect(not mother_care.is_player_hidden_from_mom(), "a spotted hide does not hide the player from Mom")
		_place_mom(mom, player.global_position + Vector2(40.0, 0.0))
		mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
		await _step_frames(2)
		_expect(bool(dialogue.call("is_dialogue_active")), "Mom finds the player in the bush she saw them enter")
		if bool(dialogue.call("is_dialogue_active")):
			dialogue.call("cancel_dialogue", "test_cleanup")
			await _step_frames(2)
		await _set_player_hidden(player, false)
		mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)

	# 7. Hiding during a 100-anxiety sprint drops Mom back to a searching walk.
	mother_care.reset_state(false)
	mother_care.request_mom_search(PATH_TO_JUNGLE_SCENE)
	mom = bridge.find_live_mom()
	if mom != null:
		_place_mom(mom, player.global_position + Vector2(600.0, 0.0))
		mother_care.set_anxiety(100.0, &"outskirts")
		await _step_frames(2)
		_expect(mother_care.is_sprint_chase_active(), "Mom sprints at 100 anxiety before the player hides")
		await _set_player_hidden(player, true)
		mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
		await _step_frames(2)
		_expect(not mother_care.is_sprint_chase_active(), "hiding unseen ends the sprint chase")
		var move_state := mom.get_node_or_null("NpcStateMachine/MoveToTarget")
		var override_speed := float(move_state.get("speed_override")) if move_state != null else -1.0
		_expect(is_equal_approx(override_speed, 0.0), "Mom's speed_override returns to walk speed while searching the bushes (got %.1f)" % override_speed)
		await _set_player_hidden(player, false)

	mother_care.reset_state(false)
	_finish()


func _seed_mom(npc_locations: Node) -> void:
	npc_locations.call("apply_save_data", {})
	npc_locations.call("apply_simulated_record", "mom", {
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
	}, false)


func _place_mom(mom: Node2D, pos: Vector2) -> void:
	mom.global_position = Vector2(pos.x, mom.global_position.y)
	if mom is CharacterBody2D:
		(mom as CharacterBody2D).velocity = Vector2.ZERO


func _set_player_hidden(player: CharacterBody2D, want_hidden: bool) -> bool:
	var press := InputEventAction.new()
	press.action = &"charm"
	press.pressed = true
	for _attempt in range(3):
		var is_hidden := player.current_state is PlayerStateHidden
		if is_hidden == want_hidden:
			return true
		var next_state = player.current_state.handle_input(press)
		if next_state != null:
			player.change_state(next_state)
		await _step_frames(2)
	return (player.current_state is PlayerStateHidden) == want_hidden


func _find_player() -> CharacterBody2D:
	for candidate in get_nodes_in_group("player"):
		if candidate is CharacterBody2D and is_instance_valid(candidate):
			return candidate as CharacterBody2D
	return null


func _move_player(player: CharacterBody2D, target_pos: Vector2) -> void:
	player.global_position = target_pos
	player.velocity = Vector2.ZERO
	for _i in range(8):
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
		print("MOTHER_CARE_HIDE_IN_BUSH_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error("FAIL: " + failure)
	quit(1)
