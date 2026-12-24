extends SceneTree

## Headless runtime verification for the Smoke Bomb stealth ability & optional consumable item:
## - SmokeCloudHiddenSpot matches FixedFloweringBushHiddenSpot's exact hide collision layer/mask
## - Ability Tree registration at (3, 5) in stealth branch + prerequisite gating
## - Instant deploy & auto-hide into PlayerStateHidden via use_smoke_bomb (G)
## - Enemy targeting (Monster._candidate_allows_monster_targeting) treats player as hidden
## - MotherCareSystem breaks close-range Mom sprint pursuit & hides player without spotting
## - Clean expiration restores normal visibility, collision layer, stand collider, and frees cloud
## - Early walk-out / jump-out cleanly releases Hidden and dissipates cloud
## - Cooldown anti-spam, optional configurable mana cost, consumable item fallback, & scene cleanup

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const BUSH_SCENE: PackedScene = preload("res://scenes/things/fixed_flowering_bush_hidden_spot.tscn")
const SMOKE_CLOUD_SCENE: PackedScene = preload("res://scenes/things/smoke_cloud_hidden_spot.tscn")
const SLIME_SCENE: PackedScene = preload("res://scenes/monsters/slime.tscn")
const INTERIOR_DOOR_SCENE: PackedScene = preload("res://scenes/things/interior_door.tscn")
const CURFEW_DOOR_CONTROLLER_SCRIPT: Script = preload("res://scripts/instances/bedroom_curfew_door_controller.gd")
const MotherCareManagerScript = preload("res://scripts/systems/mother_care_system.gd")
const MotherCareNpcBridgeScript = preload("res://scripts/systems/mother_care_npc_bridge.gd")
const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await process_frame

	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var mother_care := root.get_node_or_null("MotherCareSystem") as MotherCareManagerScript
	var world_time := root.get_node_or_null("WorldTime")
	var dialogue := root.get_node_or_null("DialogueController")
	var npc_locations := root.get_node_or_null("NpcLocations")

	_expect(progression != null, "ProgressionSystem autoload exists")
	_expect(mother_care != null, "MotherCareSystem autoload exists")
	_expect(world_time != null, "WorldTime autoload exists")
	_expect(dialogue != null, "DialogueController autoload exists")
	if progression == null or mother_care == null or world_time == null or dialogue == null:
		_finish()
		return

	world_time.set("auto_advance", false)
	world_time.call("set_time", 0, 14.0)

	await _test_collision_layer_parity_and_ability_definition(progression)
	await _test_gating_deploy_auto_hide_enemy_conceal_and_expiry(progression, dialogue)
	await _test_early_exit_cooldown_mana_cost_and_consumable_item(progression)
	await _test_mom_pursuit_break_and_curfew_compatibility(progression, mother_care, dialogue, npc_locations, world_time)
	await _test_scene_cleanup_safety(progression)

	if dialogue.has_method("cancel_dialogue"):
		dialogue.call("cancel_dialogue", "test_cleanup")
	mother_care.reset_state(false)
	progression.reset_progression(false)
	await process_frame
	_finish()


func _test_collision_layer_parity_and_ability_definition(progression: GameProgressionSystem) -> void:
	var world := _make_test_world("res://smoke_parity_test.tscn")
	var bush := BUSH_SCENE.instantiate() as HiddenSpot
	var smoke := SMOKE_CLOUD_SCENE.instantiate() as SmokeCloudHiddenSpot
	world.add_child(bush)
	world.add_child(smoke)
	await process_frame

	_expect(smoke is HiddenSpot, "SmokeCloudHiddenSpot extends HiddenSpot")
	_expect(smoke.is_in_group(&"hidden_spot"), "SmokeCloudHiddenSpot belongs to 'hidden_spot' group")
	_expect(smoke.collision_layer == bush.collision_layer, "SmokeCloudHiddenSpot uses exact same collision_layer as FixedFloweringBushHiddenSpot (%d vs %d)" % [smoke.collision_layer, bush.collision_layer])
	_expect(smoke.collision_mask == bush.collision_mask, "SmokeCloudHiddenSpot uses exact same collision_mask as FixedFloweringBushHiddenSpot (%d vs %d)" % [smoke.collision_mask, bush.collision_mask])
	_expect(smoke.get_collision_mask_value(2) and smoke.get_collision_mask_value(4), "SmokeCloudHiddenSpot detects Layer 2 (player) and Layer 4 (hidden player)")
	_expect(smoke.monitorable == bush.monitorable and not smoke.monitorable, "SmokeCloudHiddenSpot is a non-colliding hide sensor")
	_expect(smoke.get_node_or_null("CollisionShape2D") is CollisionShape2D, "SmokeCloudHiddenSpot includes CollisionShape2D")
	_expect(smoke.get_node_or_null("SmokeVisual") != null, "SmokeCloudHiddenSpot creates pixel-art SmokeVisual child")

	var smoke_def := progression.get_ability_definition(ProgressionIds.ABILITY_SMOKE_BOMB)
	_expect(smoke_def != null, "Smoke Bomb AbilityDefinition is registered in ProgressionSystem")
	if smoke_def != null:
		_expect(smoke_def.branch_id == ProgressionIds.BRANCH_STEALTH, "Smoke Bomb belongs to stealth branch")
		_expect(smoke_def.tree_position == Vector2i(3, 5), "Smoke Bomb is positioned at Vector2i(3, 5)")
		_expect(smoke_def.prerequisite_ability_ids.has(ProgressionIds.ABILITY_SHADOW_STEP), "Smoke Bomb branches from Shadow Step")
		_expect(smoke_def.action_id == &"use_smoke_bomb", "Smoke Bomb declares use_smoke_bomb action")
		_expect(smoke_def.icon != null and smoke_def.icon.get_width() == 32 and smoke_def.icon.get_height() == 32, "Smoke Bomb has a crisp 32x32 icon")

	_free_test_world(world)
	await process_frame


func _test_gating_deploy_auto_hide_enemy_conceal_and_expiry(
	progression: GameProgressionSystem,
	dialogue: Node
) -> void:
	progression.reset_progression(false)
	var world := _make_test_world("res://smoke_deploy_test.tscn")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(180.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	var slime := SLIME_SCENE.instantiate() as Monster
	slime.position = Vector2(240.0, 320.0)
	world.add_child(slime)
	slime.set_process(false)
	slime.set_physics_process(false)
	await physics_frame
	await process_frame

	# 1. Blocked while locked (no ability, no consumable item).
	var use_event := InputEventAction.new()
	use_event.action = &"use_smoke_bomb"
	use_event.pressed = true
	_expect(not player._handle_smoke_bomb_input(use_event), "pressing use_smoke_bomb (G) does nothing while locked")
	_expect(not (player.current_state is PlayerStateHidden), "locked player does not enter Hidden")
	_expect(get_nodes_in_group("smoke_cloud_hidden_spot").is_empty(), "no smoke cloud spawns while locked")

	# 2. Unlock Stealth branch up to Smoke Bomb.
	_unlock_smoke_bomb_ability(progression)
	_expect(progression.is_ability_unlocked(ProgressionIds.ABILITY_SMOKE_BOMB), "Smoke Bomb unlocks via stealth branch progression")

	# Verify blocked states (is_downed).
	player.is_downed = true
	_expect(not bool(player.try_use_smoke_bomb().get("used", true)), "Smoke Bomb is blocked while player is downed")
	player.is_downed = false

	# 3. Deploy via real InputEventAction (G) -> instant cloud spawn + auto-hide!
	_expect(slime._candidate_allows_monster_targeting(player), "monster can target visible player before Smoke Bomb")
	_expect(player._handle_smoke_bomb_input(use_event), "pressing use_smoke_bomb (G) deploys Smoke Bomb")
	await process_frame

	var clouds := get_nodes_in_group("smoke_cloud_hidden_spot")
	_expect(clouds.size() == 1, "exactly one SmokeCloudHiddenSpot spawns on deploy")
	var cloud := clouds[0] as SmokeCloudHiddenSpot if not clouds.is_empty() else null
	_expect(cloud != null, "spawned cloud is SmokeCloudHiddenSpot")
	_expect(player.current_state is PlayerStateHidden, "deploying Smoke Bomb auto-hides grounded player immediately")
	_expect(player.is_hiding_in_smoke_cloud(), "player reports hiding inside smoke cloud")
	_expect(player.is_hidden_from_monsters() and not player.can_be_targeted_by_monster(), "hidden player is untargetable by monsters")
	_expect(not slime._candidate_allows_monster_targeting(player), "Monster._candidate_allows_monster_targeting rejects player inside smoke cloud")
	_expect(not player.get_collision_layer_value(2) and player.get_collision_layer_value(4), "hidden player switches from Layer 2 to Layer 4")
	_expect(not player.get_active_visual_sprite().visible, "player sprite is concealed while inside smoke cloud")
	_expect(player.is_smoke_bomb_on_cooldown(), "deploying Smoke Bomb starts cooldown")

	# Trying to re-cast while already hidden in smoke is rejected cleanly.
	var double_cast := player.try_use_smoke_bomb()
	_expect(not bool(double_cast.get("used", true)) and StringName(double_cast.get("reason", &"")) == &"already_in_smoke", "cannot stack another Smoke Bomb while already hiding in smoke")
	_expect(get_nodes_in_group("smoke_cloud_hidden_spot").size() == 1, "rejected double-cast spawns no extra cloud")

	# 4. Advance to final 1.0s warning phase -> cloud warns while keeping player hidden.
	var expired_signals := [0]
	var warning_signals := [0]
	cloud.cloud_warning_started.connect(func(_c: SmokeCloudHiddenSpot) -> void: warning_signals[0] = int(warning_signals[0]) + 1)
	cloud.cloud_expired.connect(func(_c: SmokeCloudHiddenSpot) -> void: expired_signals[0] = int(expired_signals[0]) + 1)

	cloud.step_lifetime(4.25) # 0.75s remaining -> inside 1.0s fade_out_seconds warning!
	_expect(int(warning_signals[0]) == 1 and cloud.is_in_warning_fade(), "cloud enters final 1.0s warning dissolve phase")
	_expect(cloud.get_fade_alpha() > 0.0 and cloud.get_fade_alpha() < 1.0, "cloud fades alpha during warning phase (got %.2f)" % cloud.get_fade_alpha())
	_expect(player.current_state is PlayerStateHidden, "player remains hidden during warning fade until full expiry")

	# 5. Expire cloud -> player cleanly released, visible, normal collision restored, cloud freed!
	cloud.step_lifetime(1.0)
	await process_frame
	await process_frame

	_expect(int(expired_signals[0]) == 1, "cloud_expired signal fires on expiry")
	_expect(not is_instance_valid(cloud) or cloud.is_queued_for_deletion(), "expired SmokeCloudHiddenSpot frees itself cleanly")
	_expect(not (player.current_state is PlayerStateHidden), "player cleanly exits Hidden state on cloud expiration")
	_expect(not player.is_hidden_from_monsters() and player.can_be_targeted_by_monster(), "player visibility/targeting restores after smoke expires")
	_expect(slime._candidate_allows_monster_targeting(player), "monster can target player again once smoke expires")
	_expect(player.get_collision_layer_value(2) and not player.get_collision_layer_value(4), "player collision layer cleanly restores to Layer 2")
	_expect(not player.colider_stand.disabled and player.colider_crouch.disabled, "player standing collider restores after smoke expires")
	_expect(player.get_active_visual_sprite().visible, "player sprite visibility restores after smoke expires (never stuck invisible)")

	# Unused parameter guard for dialogue
	_expect(dialogue != null, "dialogue system valid")
	_free_test_world(world)
	await process_frame


func _test_early_exit_cooldown_mana_cost_and_consumable_item(progression: GameProgressionSystem) -> void:
	progression.reset_progression(false)
	var world := _make_test_world("res://smoke_cooldown_item_test.tscn")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(200.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	# Part A: Consumable Smoke Bomb item works even WITHOUT unlocking stealth abilities!
	_expect(not progression.is_ability_unlocked(ProgressionIds.ABILITY_HIDE_IN_BUSHES), "fresh player has no Hide in Bushes")
	_expect(not progression.is_ability_unlocked(ProgressionIds.ABILITY_SMOKE_BOMB), "fresh player has no Smoke Bomb ability")
	var add_res := player.get_inventory().add(&"smoke_bomb", 2)
	_expect(add_res.success and player.get_inventory().get_quantity(&"smoke_bomb") == 2, "Smoke Bomb consumable item loads into inventory")

	var item_res := player.try_use_smoke_bomb()
	_expect(bool(item_res.get("used", false)) and StringName(item_res.get("source", &"")) == &"item", "consumable Smoke Bomb deploys without ability unlock")
	_expect(player.get_inventory().get_quantity(&"smoke_bomb") == 1, "using consumable Smoke Bomb decrements inventory count (2 -> 1)")
	_expect(player.current_state is PlayerStateHidden, "consumable Smoke Bomb auto-hides player cleanly")

	# Early exit by walking outside cloud_radius releases Hidden and starts quick cloud dissipation.
	var item_cloud := item_res.get("cloud") as SmokeCloudHiddenSpot
	player.global_position = item_cloud.global_position + Vector2(item_cloud.cloud_radius + 32.0, 0.0)
	var hidden_state := player.current_state as PlayerStateHidden
	var exit_next := hidden_state.process(0.016)
	_expect(exit_next != null, "walking outside smoke cloud radius triggers clean exit from Hidden")
	if exit_next != null:
		player.change_state(exit_next)
	_expect(not (player.current_state is PlayerStateHidden), "player leaves Hidden state on walking out of smoke")
	_expect(item_cloud.is_in_warning_fade(), "smoke cloud enters quick fade-out after player exits early")
	item_cloud.step_lifetime(item_cloud.fade_out_seconds + 0.25)
	await process_frame
	await process_frame
	_expect(not is_instance_valid(item_cloud) or item_cloud.is_queued_for_deletion(), "early-exited smoke cloud frees cleanly")

	# Part B: Cooldown prevents spam and ticks down via player._process().
	var cd_res := player.try_use_smoke_bomb()
	_expect(not bool(cd_res.get("used", true)) and StringName(cd_res.get("reason", &"")) == &"cooldown", "cooldown prevents immediate Smoke Bomb spam")
	var fb := player.get_node_or_null("FloatingPlayerFeedback") as Label
	_expect(fb != null and "recharging" in fb.text.to_lower(), "cooldown rejection displays clear floating feedback")

	# Tick cooldown past 9.0s -> ready again!
	player._process(player.smoke_bomb_cooldown_seconds + 0.2)
	_expect(not player.is_smoke_bomb_on_cooldown(), "cooldown expires cleanly via player._process")

	# Part C: Configurable mana cost check when mana cost > 0.
	_unlock_smoke_bomb_ability(progression)
	player.smoke_bomb_mana_cost = 40.0
	var sealed_res := player.try_use_smoke_bomb({"allow_consumable_item": false})
	_expect(not bool(sealed_res.get("used", true)) and StringName(sealed_res.get("reason", &"")) == &"mana_sealed", "optional mana cost blocks ability cast while mana is sealed")

	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0) # Awaken mana
	player.mana_2_amount = 15.0
	var low_mp_res := player.try_use_smoke_bomb({"allow_consumable_item": false})
	_expect(not bool(low_mp_res.get("used", true)) and StringName(low_mp_res.get("reason", &"")) == &"insufficient_mana", "optional mana cost rejects when reserve mana is below cost")

	player.mana_2_amount = 100.0
	var paid_res := player.try_use_smoke_bomb({"allow_consumable_item": false})
	_expect(bool(paid_res.get("used", false)) and is_equal_approx(player.mana_2_amount, 60.0), "optional mana cost deducts exact reserve mana on deploy")
	var paid_cloud := paid_res.get("cloud") as SmokeCloudHiddenSpot
	if paid_cloud != null:
		paid_cloud.expire_now()
	await process_frame

	_free_test_world(world)
	await process_frame


func _test_mom_pursuit_break_and_curfew_compatibility(
	progression: GameProgressionSystem,
	mother_care: MotherCareManagerScript,
	dialogue: Node,
	npc_locations: Node,
	world_time: Node
) -> void:
	# Part A: Real path_to_jungle chase — popping Smoke Bomb right in front of sprinting Mom breaks pursuit!
	progression.reset_progression(false)
	_unlock_smoke_bomb_ability(progression)
	mother_care.reset_state(false)
	world_time.call("set_time", 0, 14.0)
	if npc_locations != null:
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

	var err := change_scene_to_file(PATH_TO_JUNGLE_SCENE)
	_expect(err == OK, "path_to_jungle loads for Mom pursuit test")
	await _step_frames(4)

	var player := _find_player()
	_expect(player != null, "live Player found in path_to_jungle")
	if player != null:
		# Place player in open ground AWAY from bushes so ONLY the Smoke Bomb provides cover.
		player.global_position = Vector2(220.0, 375.0)
		player.velocity = Vector2.ZERO
		await _step_frames(6)

		mother_care.step_simulation(0.1, 5.0, PATH_TO_JUNGLE_SCENE, 19.0, true)
		mother_care.set_anxiety(100.0, &"outskirts")
		await _step_frames(4)

		var bridge := mother_care.get_npc_bridge() as MotherCareNpcBridgeScript
		var mom: Node2D = bridge.find_live_mom() if bridge != null else null
		_expect(mother_care.is_searching and mom != null, "Mom is actively searching in path_to_jungle")
		if mom != null:
			# Place Mom ONLY 120px away (well inside normal bush spotted distance) while sprinting!
			mom.global_position = Vector2(player.global_position.x + 120.0, mom.global_position.y)
			if mom is CharacterBody2D:
				(mom as CharacterBody2D).velocity = Vector2.ZERO
			_expect(mother_care.is_sprint_chase_active(), "Mom is in full sprint chase before Smoke Bomb")

			var smoke_res := player.try_use_smoke_bomb()
			_expect(bool(smoke_res.get("used", false)) and bool(smoke_res.get("auto_hidden", false)), "Smoke Bomb deploys and auto-hides player in open ground")
			mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
			await _step_frames(3)

			_expect(mother_care.is_player_hiding(player), "MotherCareSystem recognizes SmokeCloudHiddenSpot natively")
			_expect(not mother_care.was_hide_spotted(), "Smoke Bomb breaks close-range Mom sight (not spotted even at 120px!)")
			_expect(mother_care.is_player_hidden_from_mom(), "player is hidden from Mom inside smoke screen")
			_expect(not mother_care.is_sprint_chase_active(), "Smoke Bomb ends Mom's sprint chase")

			# Mom standing right next to the smoke cloud cannot spot/capture the player.
			mom.global_position = Vector2(player.global_position.x + 36.0, mom.global_position.y)
			mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 14.0, true)
			await _step_frames(2)
			_expect(not bool(dialogue.call("is_dialogue_active")), "Mom standing next to active smoke cloud does not catch hidden player")

			var active_cloud := smoke_res.get("cloud") as SmokeCloudHiddenSpot
			if active_cloud != null:
				active_cloud.expire_now()
			await _step_frames(2)
			_expect(not (player.current_state is PlayerStateHidden), "player cleanly exits Hidden after smoke cloud expires in path_to_jungle")

	var old_scene := current_scene
	current_scene = null
	if old_scene != null and is_instance_valid(old_scene):
		old_scene.queue_free()
	await process_frame

	# Part B: Curfew bedroom lock remains intact while popping/exiting Smoke Bomb in bedroom.
	mother_care.reset_state(false)
	var curfew_world := _make_test_world(REALHOMETEST_SCENE)
	var bedroom_door := INTERIOR_DOOR_SCENE.instantiate() as InteriorDoor
	bedroom_door.name = "BedroomClassroomInteriorDoor"
	bedroom_door.door_id = &"smoke_curfew_door"
	bedroom_door.position = Vector2(180.0, 320.0)
	curfew_world.add_child(bedroom_door)
	var curfew_ctrl := CURFEW_DOOR_CONTROLLER_SCRIPT.new() as BedroomCurfewDoorController
	curfew_ctrl.name = "BedroomCurfewDoorController"
	curfew_ctrl.bedroom_door_path = NodePath("../BedroomClassroomInteriorDoor")
	curfew_ctrl.bedroom_is_negative_x = true
	curfew_world.add_child(curfew_ctrl)

	var bed_player := PLAYER_SCENE.instantiate() as Player
	bed_player.position = Vector2(90.0, 320.0)
	curfew_world.add_child(bed_player)
	bed_player.set_process(false)
	bed_player.set_physics_process(false)
	bed_player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	world_time.call("set_time", 0, 22.5)
	mother_care.step_simulation(0.05, 0.0, REALHOMETEST_SCENE, 22.5, true)
	if bool(dialogue.call("is_dialogue_active")):
		dialogue.call("cancel_dialogue", "test_cleanup")
		await process_frame
	curfew_ctrl.reconcile_lock_state()
	_expect(not bedroom_door.allow_player, "bedroom door is curfew-locked before Smoke Bomb")

	var bed_smoke := bed_player.try_use_smoke_bomb()
	_expect(bool(bed_smoke.get("used", false)), "Smoke Bomb can deploy in bedroom")
	curfew_ctrl.reconcile_lock_state()
	_expect(not bedroom_door.allow_player, "bedroom curfew lock remains enforced while hidden in Smoke Bomb")
	var bed_cloud := bed_smoke.get("cloud") as SmokeCloudHiddenSpot
	if bed_cloud != null:
		bed_cloud.expire_now()
	await process_frame
	curfew_ctrl.reconcile_lock_state()
	_expect(not bedroom_door.allow_player, "bedroom curfew lock remains enforced after Smoke Bomb dissipates")

	_free_test_world(curfew_world)
	await process_frame


func _test_scene_cleanup_safety(progression: GameProgressionSystem) -> void:
	progression.reset_progression(false)
	_unlock_smoke_bomb_ability(progression)
	var world := _make_test_world("res://smoke_cleanup_test.tscn")
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(150.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	var res := player.try_use_smoke_bomb()
	var cloud := res.get("cloud") as SmokeCloudHiddenSpot
	_expect(cloud != null and player.current_state is PlayerStateHidden, "smoke cloud active before forced free")

	# Force-freeing the cloud directly (simulating abrupt scene teardown) must NEVER leave player trapped in Hidden!
	cloud.free()
	await process_frame
	_expect(not (player.current_state is PlayerStateHidden), "abruptly freeing SmokeCloudHiddenSpot cleanly releases player from Hidden via _exit_tree fail-safe")
	_expect(player.get_active_visual_sprite().visible, "player sprite stays visible after abrupt cloud free")

	_free_test_world(world)
	await process_frame


func _unlock_smoke_bomb_ability(progression: GameProgressionSystem) -> void:
	progression.add_global_xp(300, &"test.smoke_lvl3") # Level 3+ & AP
	progression.add_ability_points(6, &"test.smoke_ap")
	progression.unlock_ability(ProgressionIds.ABILITY_HIDE_IN_BUSHES)
	progression.unlock_ability(ProgressionIds.ABILITY_BUSH_STALKER)
	progression.unlock_ability(ProgressionIds.ABILITY_SHADOW_STEP)
	progression.unlock_ability(ProgressionIds.ABILITY_SMOKE_BOMB)


func _find_player() -> Player:
	for candidate in get_nodes_in_group("player"):
		if candidate is Player and is_instance_valid(candidate):
			return candidate as Player
	return null


func _make_test_world(scene_path: String) -> Node2D:
	var world := Node2D.new()
	world.name = "SmokeBombTestWorld"
	world.set_meta(&"clone_scene_path", scene_path)
	if scene_path == REALHOMETEST_SCENE:
		world.set_meta(&"mother_care_zone", &"home")
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	floor_body.position = Vector2(0.0, 340.0)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(2400.0, 40.0)
	shape.shape = rect
	floor_body.add_child(shape)
	world.add_child(floor_body)
	root.add_child(world)
	current_scene = world
	return world


func _free_test_world(world: Node) -> void:
	if current_scene == world:
		current_scene = null
	if world != null and is_instance_valid(world):
		world.queue_free()


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("SMOKE_BOMB_HIDDEN_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error("FAIL: %s" % failure)
	quit(1)
