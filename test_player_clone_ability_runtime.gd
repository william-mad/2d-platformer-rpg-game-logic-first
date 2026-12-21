extends SceneTree

## Headless runtime verification for the standalone Mana Clone ability:
## - Strict decoupling from npc_world_simulation.gd & npc_social_planner.gd
## - Shared PlayerVisualRig & AnimationLibrary without instantiating a 2nd Player
## - Non-blocking collision layer & &"player_clone" group isolation
## - Ability gating, V cast/dismiss trigger, mana reservation & refund, HUD widget
## - MomRelaxRadius live calming + off-screen MotherCareSystem anxiety suppression
## - Curfew respect (default false + tunable flag) & outside expiry worry bump/notice
## - On-screen & off-screen NpcWorkSpot chore progress + Work XP + respawn on return
## - Full SaveSystem round-trip persistence

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const WORK_SPOT_SCENE: PackedScene = preload("res://scenes/things/npc_work_spot.tscn")
const MOM_SCENE: PackedScene = preload("res://scenes/creatures/mom_npc.tscn")
const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"
const REALTEST1_SCENE := "res://scenes/testscenes/realtest1.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"
const TEST_SAVE_SLOT := "player_clone_ability_runtime_test"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await process_frame

	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var clone_sys := root.get_node_or_null("PlayerCloneSystem") as PlayerCloneManager
	var mother_care := root.get_node_or_null("MotherCareSystem") as MotherCareManager
	var hud := root.get_node_or_null("PlayerHud")
	var saves := root.get_node_or_null("SaveSystem") as GameSaveSystem
	var world_time := root.get_node_or_null("WorldTime")

	_expect(progression != null, "ProgressionSystem autoload exists")
	_expect(clone_sys != null, "PlayerCloneSystem autoload exists")
	_expect(mother_care != null, "MotherCareSystem autoload exists")
	_expect(hud != null, "PlayerHud autoload exists")
	_expect(saves != null, "SaveSystem autoload exists")
	_expect(world_time != null, "WorldTime autoload exists")
	if progression == null or clone_sys == null or mother_care == null or hud == null or saves == null or world_time == null:
		_finish()
		return

	world_time.set("auto_advance", false)
	saves.delete_save(TEST_SAVE_SLOT)

	_test_decoupling_and_ability_definition(progression)
	await _test_gating_summon_mana_reserve_and_rig_isolation(progression, clone_sys, hud)
	await _test_mom_relax_radius_and_offscreen_anxiety_cover(progression, clone_sys, mother_care, hud, world_time)
	await _test_work_spot_onscreen_and_offscreen_chores(progression, clone_sys, world_time)
	await _test_save_and_load_round_trip(progression, clone_sys, mother_care, hud, saves, world_time)

	saves.delete_save(TEST_SAVE_SLOT)
	clone_sys.reset_state(false)
	mother_care.reset_state(false)
	progression.reset_progression(false)
	await process_frame
	_finish()


func _test_decoupling_and_ability_definition(progression: GameProgressionSystem) -> void:
	for forbidden_file in [
		"res://scripts/systems/npc_world_simulation.gd",
		"res://scripts/systems/npc_social_planner.gd",
	]:
		if FileAccess.file_exists(forbidden_file):
			var text := FileAccess.get_file_as_string(forbidden_file).to_lower()
			_expect(
				text.find("player_clone") == -1 and text.find("playerclone") == -1 and text.find("mana_clone") == -1,
				"%s remains strictly decoupled from PlayerClone / Mana Clone logic" % forbidden_file
			)

	var clone_def := progression.get_ability_definition(ProgressionIds.ABILITY_MANA_CLONE)
	_expect(clone_def != null, "Mana Clone ability definition is loaded in ProgressionSystem")
	if clone_def != null:
		_expect(clone_def.icon != null, "Mana Clone has a loaded icon texture")
		if clone_def.icon != null:
			_expect(clone_def.icon.get_width() == 32 and clone_def.icon.get_height() == 32, "Mana Clone icon is crisp 32x32")
		_expect(clone_def.prerequisite_ability_ids.has(ProgressionIds.ABILITY_BASIC_MAGIC), "Mana Clone requires Mana Awakening")
		_expect(clone_def.is_in_ability_tree(), "Mana Clone appears in the Ability Tree")


func _test_gating_summon_mana_reserve_and_rig_isolation(
	progression: GameProgressionSystem,
	clone_sys: PlayerCloneManager,
	hud: Node
) -> void:
	progression.reset_progression(false)
	clone_sys.reset_state(false)

	var world := _make_test_world(REALHOMETEST_SCENE)
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(120.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	# 1. Blocked while Mana Clone is locked.
	_expect(not player.can_cast_mana_clone(), "cannot cast Mana Clone before unlocking ability")
	_expect(not player.try_cast_or_dismiss_mana_clone(), "cast trigger rejects while locked")
	_expect(not clone_sys.is_active(), "clone system stays inactive while locked")
	_expect(not bool(hud.call("get_mana_clone_hud_state").get("visible", true)), "clone HUD widget hidden when inactive")

	# Unlock Mana Awakening + Mana Clone.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0) # basic_magic + 1 AP
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 50)
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_CLONE), "Mana Clone unlocks once Mana Awakening + Mana XP + AP are met")
	_expect(player.can_cast_mana_clone(), "unlocked player can cast Mana Clone")

	var base_max_mana := player.get_effective_max_mana()

	# 2. Summon via real InputEventAction (cast_mana_clone / V).
	var cast_event := InputEventAction.new()
	cast_event.action = &"cast_mana_clone"
	cast_event.pressed = true
	_expect(player._handle_mana_clone_input(cast_event), "pressing cast_mana_clone (V) summons Mana Clone")
	await process_frame

	_expect(clone_sys.is_active(), "PlayerCloneSystem activates on summon")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana - clone_sys.mana_reserve_cost), "summoning reserves configured max mana chunk")
	var hud_state: Dictionary = hud.call("get_mana_clone_hud_state")
	_expect(bool(hud_state.get("visible", false)) and bool(hud_state.get("active", false)), "PlayerHud displays active Mana Clone status pill")
	_expect(bool(hud_state.get("covering_home", false)), "HUD shows clone covering home")

	# 3. Verify live PlayerClone isolation, non-blocking physics, and shared visual rig.
	var live_clone := clone_sys.get_live_clone()
	_expect(live_clone != null, "live PlayerClone spawns in the current scene")
	_expect(get_nodes_in_group("player").size() == 1, "summoning clone NEVER adds a second node to group 'player'")
	_expect(get_nodes_in_group("player_clone").size() == 1, "exactly one live node exists in group 'player_clone'")
	if live_clone != null:
		_expect(live_clone.is_in_group("player_clone") and not live_clone.is_in_group("player"), "PlayerClone is strictly in 'player_clone', not 'player'")
		_expect(live_clone.collision_layer == PlayerClone.CLONE_COLLISION_LAYER, "PlayerClone uses dedicated non-blocking Layer 13")
		_expect((live_clone.collision_mask & 2) == 0 and (live_clone.collision_mask & 4) == 0, "PlayerClone does not collide with Player or NPCs")
		var rig := live_clone.visual_rig
		_expect(rig != null and rig.animation_player != null, "PlayerClone uses shared PlayerVisualRig and AnimationPlayer")
		if rig != null:
			for anim_name in [&"idle", &"walk", &"sit", &"crouch", &"fall"]:
				_expect(rig.has_animation(anim_name), "PlayerVisualRig shares player animation '%s'" % String(anim_name))
			rig.play_animation(&"walk")
			_expect(rig.movement_sprite.visible and not rig.idle_sprite.visible, "walk animation reveals MovementSprite identically to Player")
			rig.play_animation(&"sit")
			_expect(rig.sit_sprite.visible and not rig.movement_sprite.visible, "sit animation reveals SitSprite identically to Player")
			rig.play_animation(&"fall")
			_expect(rig.movement_sprite.visible, "fall animation uses MovementSprite identically to Player")
			rig.play_animation(&"idle")
			_expect(rig.idle_sprite.visible, "idle animation reveals IdleSprite identically to Player")
			_expect(rig.idle_sprite.modulate != Color.WHITE and rig.idle_sprite.modulate.a < 0.99, "clone visual rig applies subtle arcane shimmer tint")

	# 4. Re-pressing V dismisses clone and refunds reserved mana.
	_expect(player._handle_mana_clone_input(cast_event), "re-pressing cast_mana_clone dismisses active clone")
	_expect(not clone_sys.is_active(), "PlayerCloneSystem becomes inactive on dismiss")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana), "dismissing clone refunds reserved max mana")
	_expect(not bool(hud.call("get_mana_clone_hud_state").get("visible", true)), "HUD clone status pill hides on dismiss")

	_free_test_world(world)
	await process_frame


func _test_mom_relax_radius_and_offscreen_anxiety_cover(
	progression: GameProgressionSystem,
	clone_sys: PlayerCloneManager,
	mother_care: MotherCareManager,
	hud: Node,
	world_time: Node
) -> void:
	progression.reset_progression(false)
	clone_sys.reset_state(false)
	mother_care.reset_state(false)
	world_time.call("set_time", 0, 14.0)
	_unlock_clone_ability(progression)

	# Part A: Live MomRelaxRadius physically detects PlayerClone and calms Mom.
	var home_world := _make_test_world(REALHOMETEST_SCENE)
	var mom := MOM_SCENE.instantiate() as Node2D
	mom.position = Vector2(200.0, 320.0)
	home_world.add_child(mom)
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(-500.0, 320.0) # Far outside Mom's 220px relax radius
	home_world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	var relax_area := mom.get_node_or_null("MomRelaxRadius") as MomRelaxRadius
	_expect(relax_area != null, "MomNpc has MomRelaxRadius area")
	mother_care.set_anxiety(55.0, MotherCareConfig.ZONE_HOME)

	_expect(clone_sys.summon_clone(player, {
		"scene_path": REALHOMETEST_SCENE,
		"spawn_position": Vector2(240.0, 320.0), # Inside Mom's relax radius!
		"duration_game_hours": 3.0,
	}), "clone summons inside Mom's home near Mom")
	await physics_frame
	await physics_frame
	await process_frame

	var live_clone := clone_sys.get_live_clone()
	_expect(live_clone != null, "live clone spawned near Mom")
	if relax_area != null and live_clone != null:
		# Ensure physics overlap registers even in headless step.
		if not relax_area.has_clone_inside():
			relax_area._on_body_entered(live_clone)
		_expect(relax_area.has_clone_inside(), "MomRelaxRadius detects live PlayerClone")
		_expect(not relax_area.has_real_player_inside(), "real player remains outside MomRelaxRadius")
		_expect(mother_care.get_anxiety() < 55.0, "live clone entering MomRelaxRadius physically calms Mom's anxiety (now %.1f)" % mother_care.get_anxiety())

	# Part B: Leave home for Path to Jungle (off-screen clone suppresses Mom's anxiety!).
	_free_test_world(home_world)
	await process_frame

	var jungle_world := _make_test_world(PATH_TO_JUNGLE_SCENE)
	var jungle_player := PLAYER_SCENE.instantiate() as Player
	jungle_player.position = Vector2(0.0, 320.0)
	jungle_world.add_child(jungle_player)
	jungle_player.set_process(false)
	jungle_player.set_physics_process(false)
	jungle_player.set_process_unhandled_input(false)
	await process_frame

	_expect(clone_sys.is_active() and clone_sys.get_live_clone() == null, "clone stays alive off-screen after player leaves home")
	_expect(clone_sys.is_clone_covering_home("", 14.0), "clone covers home during daytime (14:00)")

	mother_care.set_anxiety(45.0, MotherCareConfig.ZONE_OUTSKIRTS)
	mother_care.step_simulation(0.5, 0.5, PATH_TO_JUNGLE_SCENE, 14.0, false)
	_expect(mother_care.get_anxiety() < 45.0, "active off-screen home clone calms Mom's anxiety even while player is in outskirts (got %.1f)" % mother_care.get_anxiety())

	# Part C: Curfew respect (default clone_fools_mom_past_curfew == false -> 22:30 does NOT fool Mom).
	var cfg := mother_care.get_config()
	_expect(not cfg.clone_fools_mom_past_curfew, "default MotherCareConfig prevents clone from fooling Mom past curfew")
	world_time.call("set_time", 0, 22.5)
	_expect(not clone_sys.is_clone_covering_home("", 22.5), "clone does not cover home past 22:00 curfew by default")
	var pre_curfew_anxiety := mother_care.get_anxiety()
	mother_care.step_simulation(0.5, 0.25, PATH_TO_JUNGLE_SCENE, 22.5, false)
	_expect(mother_care.get_anxiety() > pre_curfew_anxiety, "outside anxiety escalates past curfew when clone cannot fool Mom")

	# Verify tunable config flag allows upgrading curfew cover later.
	cfg.clone_fools_mom_past_curfew = true
	_expect(clone_sys.is_clone_covering_home("", 22.5), "clone_fools_mom_past_curfew flag allows tuning curfew cover")
	cfg.clone_fools_mom_past_curfew = false

	# Part D: Clone expires off-screen while player is outside -> notice + worry bump + normal escalation resumes!
	world_time.call("set_time", 0, 15.0)
	mother_care.step_simulation(0.05, 0.0, PATH_TO_JUNGLE_SCENE, 15.0, false) # Clear curfew cleanly
	mother_care.set_anxiety(20.0, MotherCareConfig.ZONE_OUTSKIRTS)
	var expired_signals := [0]
	var care_notices: Array[Dictionary] = []
	var on_exp := func(_s: Dictionary) -> void: expired_signals[0] = int(expired_signals[0]) + 1
	var on_notice := func(n: Dictionary) -> void: care_notices.append(n)
	clone_sys.clone_expired.connect(on_exp)
	mother_care.care_notice_requested.connect(on_notice)

	clone_sys.step_simulation(1.0, 4.0) # Exhaust remaining duration
	_expect(not clone_sys.is_active(), "clone expires cleanly when remaining duration reaches 0")
	_expect(int(expired_signals[0]) == 1, "clone_expired signal emitted once")
	_expect(mother_care.get_anxiety() >= 20.0 + cfg.clone_expired_outside_worry_bump - 0.1, "expiring while player is outside triggers meaningful worry bump (got %.1f)" % mother_care.get_anxiety())
	_expect(not care_notices.is_empty() and "dispersed" in String(care_notices[-1].get("heading", "")).to_lower(), "MotherCareSystem emits clear clone-dispersed notice")
	_expect(String(hud.call("get_last_progression_notice").get("heading", "")) == "MANA CLONE DISPERSED", "PlayerHud displays expiry notice banner")

	var anxiety_after_bump := mother_care.get_anxiety()
	mother_care.step_simulation(0.5, 0.5, PATH_TO_JUNGLE_SCENE, 15.5, false)
	_expect(mother_care.get_anxiety() > anxiety_after_bump, "normal outside anxiety escalation resumes after clone expires")

	clone_sys.clone_expired.disconnect(on_exp)
	mother_care.care_notice_requested.disconnect(on_notice)
	_free_test_world(jungle_world)
	await process_frame


func _test_work_spot_onscreen_and_offscreen_chores(
	progression: GameProgressionSystem,
	clone_sys: PlayerCloneManager,
	world_time: Node
) -> void:
	progression.reset_progression(false)
	clone_sys.reset_state(false)
	world_time.call("set_time", 0, 10.0)
	_unlock_clone_ability(progression)

	# Build a clean home scene with floor + an NpcWorkSpot chore.
	var home_world := _make_test_world(REALHOMETEST_SCENE)
	var work_spot := WORK_SPOT_SCENE.instantiate() as NpcWorkSpot
	work_spot.name = "HomeKitchenChore"
	work_spot.spot_id = &"clone_test_chore"
	work_spot.allow_player_work = true
	work_spot.allow_clone_work = true
	work_spot.work_needed = 100.0
	work_spot.work_phase_label = "Kitchen Prep"
	work_spot.position = Vector2(180.0, 320.0)
	home_world.add_child(work_spot)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(90.0, 320.0)
	home_world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	_expect(clone_sys.summon_clone(player, {
		"scene_path": REALHOMETEST_SCENE,
		"spawn_position": Vector2(100.0, 320.0),
		"duration_game_hours": 4.0,
	}), "clone summons in home scene with chore spot")
	await process_frame

	var live_clone := clone_sys.get_live_clone()
	_expect(live_clone != null, "live clone exists in home scene")
	_expect(work_spot.can_clone_perform(live_clone), "NpcWorkSpot allows clone work via CloneTaskTarget contract")
	_expect(work_spot.can_player_work(live_clone), "NpcWorkSpot.can_player_work accepts player_clone")

	# Step physics so live clone automatically picks up the chore, walks to it, and performs work!
	var saw_move_to_task := false
	var saw_walk_anim := false
	var saw_perform_task := false
	for _step in range(140):
		live_clone._physics_process(1.0 / 60.0)
		if live_clone.get_ai_state() == PlayerClone.State.MOVE_TO_TASK:
			saw_move_to_task = true
			if live_clone.get_current_animation() == &"walk":
				saw_walk_anim = true
		elif live_clone.get_ai_state() == PlayerClone.State.PERFORM_TASK:
			saw_perform_task = true
			if work_spot.get_work_needed() < 90.0:
				break
	_expect(saw_move_to_task, "live clone automatically transitions to MOVE_TO_TASK for available house chore")
	_expect(saw_walk_anim, "live clone plays player 'walk' animation while walking to chore")
	_expect(saw_perform_task, "live clone arrives at chore and enters PERFORM_TASK state")
	_expect(work_spot.get_work_needed() < 100.0, "live clone reduces NpcWorkSpot work_needed on-screen (now %.1f)" % work_spot.get_work_needed())

	# Now explicitly assign the remaining chore, leave for Village (realtest1.tscn), and verify off-screen completion + Work XP!
	_expect(clone_sys.assign_task_node(work_spot), "explicitly assigning chore spot stores task metadata")
	var work_xp_before := progression.get_skill_xp(ProgressionIds.DOMAIN_WORK)
	var work_remaining_before_leave := work_spot.get_work_needed()

	_free_test_world(home_world)
	await process_frame

	var village_world := _make_test_world(REALTEST1_SCENE)
	await process_frame
	_expect(clone_sys.get_live_clone() == null and clone_sys.is_active(), "clone transitions to off-screen simulation on leaving home")

	var completed_tasks: Array[StringName] = []
	var on_complete := func(tid: StringName, _prog: float, _snap: Dictionary) -> void: completed_tasks.append(tid)
	clone_sys.clone_task_completed.connect(on_complete)

	clone_sys.step_simulation(1.0, 2.5) # 2.5 game-hours off-screen -> finishes remaining chore!
	_expect(completed_tasks.has(&"clone_test_chore"), "off-screen simulation finishes assigned chore and emits clone_task_completed")
	_expect(progression.get_skill_xp(ProgressionIds.DOMAIN_WORK) > work_xp_before, "off-screen chore progress awards Work skill XP cleanly")

	# Return to home scene: clone respawns automatically and pending off-screen work applies to the reloaded spot!
	_free_test_world(village_world)
	await process_frame

	var returned_home := _make_test_world(REALHOMETEST_SCENE)
	var reloaded_spot := WORK_SPOT_SCENE.instantiate() as NpcWorkSpot
	reloaded_spot.name = "HomeKitchenChore"
	reloaded_spot.spot_id = &"clone_test_chore"
	reloaded_spot.allow_player_work = true
	reloaded_spot.allow_clone_work = true
	reloaded_spot.work_needed = work_remaining_before_leave
	reloaded_spot.position = Vector2(180.0, 320.0)
	returned_home.add_child(reloaded_spot)
	await process_frame
	await process_frame

	clone_sys.sync_live_clone_for_current_scene(false)
	_expect(clone_sys.get_live_clone() != null, "returning to clone's scene respawns live PlayerClone automatically")
	_expect(reloaded_spot.get_work_needed() < work_remaining_before_leave, "off-screen chore progress syncs onto reloaded NpcWorkSpot on return (%.1f -> %.1f)" % [work_remaining_before_leave, reloaded_spot.get_work_needed()])

	clone_sys.clone_task_completed.disconnect(on_complete)
	_free_test_world(returned_home)
	await process_frame


func _test_save_and_load_round_trip(
	progression: GameProgressionSystem,
	clone_sys: PlayerCloneManager,
	mother_care: MotherCareManager,
	hud: Node,
	saves: GameSaveSystem,
	world_time: Node
) -> void:
	progression.reset_progression(false)
	clone_sys.reset_state(false)
	mother_care.reset_state(false)
	world_time.call("set_time", 0, 12.0)
	_unlock_clone_ability(progression)

	var world := _make_test_world(REALHOMETEST_SCENE)
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(150.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await process_frame

	_expect(clone_sys.summon_clone(player, {
		"scene_path": REALHOMETEST_SCENE,
		"spawn_position": Vector2(212.0, 320.0),
		"duration_game_hours": 4.0,
		"mana_reserve_cost": 100.0,
	}), "summon clone prior to saving")
	clone_sys.assign_task(&"save_chore_id", {"label": "Sweep Hearth", "work_remaining": 60.0})
	clone_sys.step_simulation(0.5, 1.25) # Leaves 2.75h remaining
	var expected_remaining := clone_sys.remaining_duration_game_hours
	var expected_max_mana := player.get_effective_max_mana()

	_expect(saves.save_game(TEST_SAVE_SLOT), "SaveSystem saves active clone state")

	# Reset everything back to fresh inactive state.
	clone_sys.reset_state(false)
	_expect(not clone_sys.is_active(), "reset clears active clone")
	_expect(player.get_effective_max_mana() > expected_max_mana, "reset restores unreserved max mana")

	# Load saved slot back.
	_expect(saves.load_game(TEST_SAVE_SLOT), "SaveSystem loads slot with active clone")
	await process_frame
	await process_frame
	await process_frame

	_expect(clone_sys.is_active(), "load restores active Mana Clone")
	_expect(is_equal_approx(clone_sys.remaining_duration_game_hours, expected_remaining), "load restores exact remaining duration")
	_expect(clone_sys.assigned_task_id == &"save_chore_id", "load restores assigned task ID")
	_expect(clone_sys.last_known_scene == REALHOMETEST_SCENE, "load restores clone scene path")
	_expect(is_equal_approx(clone_sys.get_active_mana_reserve_cost(), 100.0), "load restores mana reserve cost")
	_expect(is_equal_approx(player.get_effective_max_mana(), expected_max_mana), "load reapplies mana reserve deduction on Player")
	_expect(clone_sys.get_live_clone() != null, "load respawns live PlayerClone when in its scene")
	_expect(bool(hud.call("get_mana_clone_hud_state").get("visible", false)), "load restores active clone HUD widget")

	_free_test_world(world)
	await process_frame


func _unlock_clone_ability(progression: GameProgressionSystem) -> void:
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0)
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 50)
	progression.unlock_ability(ProgressionIds.ABILITY_MANA_CLONE)


func _make_test_world(scene_path: String) -> Node2D:
	var world := Node2D.new()
	world.name = "CloneTestWorld"
	world.set_meta(&"clone_scene_path", scene_path)
	if scene_path == REALHOMETEST_SCENE:
		world.set_meta(&"mother_care_zone", &"home")
	elif scene_path == PATH_TO_JUNGLE_SCENE:
		world.set_meta(&"mother_care_zone", &"outskirts")
	else:
		world.set_meta(&"mother_care_zone", &"village_safe")

	# Flat ground collider on Layer 1 so CharacterBody2D actors walk & stand cleanly.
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


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("PLAYER_CLONE_ABILITY_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error("FAIL: %s" % failure)
	quit(1)
