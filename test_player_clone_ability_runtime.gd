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
const SLIME_SCENE: PackedScene = preload("res://scenes/monsters/slime.tscn")
const INTERIOR_DOOR_SCENE: PackedScene = preload("res://scenes/things/interior_door.tscn")
const CURFEW_DOOR_CONTROLLER_SCRIPT: Script = preload("res://scripts/instances/bedroom_curfew_door_controller.gd")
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
	await _test_clone_swap_upgrade_mana_slots_and_same_scene_swap(progression, clone_sys, hud)
	await _test_clone_swap_different_scene_and_curfew_anti_bypass(progression, clone_sys, mother_care, hud, world_time)
	await _test_mom_relax_radius_and_offscreen_anxiety_cover(progression, clone_sys, mother_care, hud, world_time)
	await _test_work_spot_onscreen_and_offscreen_chores(progression, clone_sys, world_time)
	await _test_clone_melee_combat_fragile_hp_and_learned_moves(progression, clone_sys, hud, world_time)
	await _test_save_and_load_round_trip(progression, clone_sys, mother_care, hud, saves, world_time)

	saves.delete_save(TEST_SAVE_SLOT)
	var dialogue := root.get_node_or_null("DialogueController")
	if dialogue != null and dialogue.has_method("cancel_dialogue"):
		dialogue.call("cancel_dialogue", "test_cleanup")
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

	var swap_def := progression.get_ability_definition(ProgressionIds.ABILITY_CLONE_SWAP)
	_expect(swap_def != null, "Clone Swap ability definition is loaded in ProgressionSystem")
	if swap_def != null:
		_expect(swap_def.icon != null, "Clone Swap has a loaded icon texture")
		if swap_def.icon != null:
			_expect(swap_def.icon.get_width() == 32 and swap_def.icon.get_height() == 32, "Clone Swap icon is crisp 32x32")
		_expect(swap_def.prerequisite_ability_ids.has(ProgressionIds.ABILITY_MANA_CLONE), "Clone Swap requires Mana Clone")
		_expect(swap_def.prerequisite_ability_ids.has(ProgressionIds.ABILITY_MANA_UNLOCK_2), "Clone Swap requires Mana Unlock II")
		_expect(swap_def.tree_position == Vector2i(0, 3), "Clone Swap is positioned below Mana Clone at (0, 3)")
		_expect(swap_def.action_id == &"swap_mana_clone", "Clone Swap declares swap_mana_clone action")
		_expect("200" in swap_def.description and "same" in swap_def.description.to_lower(), "Clone Swap description explains 2-slot cost and same-scene rule")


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
	_expect(clone_sys.get_active_mana_reserve_slots() == 1 and is_equal_approx(clone_sys.get_active_mana_reserve_cost(), 100.0), "base Mana Clone reserves exactly 1 mana slot (100 MP)")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana - 100.0), "summoning base clone deducts exactly 100 max mana")
	var hud_reserved: Dictionary = hud.call("get_mana_bar_reserved_state")
	_expect(int(hud_reserved.get("slots", 0)) == 1 and is_equal_approx(float(hud_reserved.get("amount", 0.0)), 100.0), "PlayerHud mana bar tracks 1 reserved clone slot (100 MP)")
	_expect((hud_reserved.get("rect", Rect2()) as Rect2).size.x > 0.0, "PlayerHud mana bar renders visible reserved clone segment")
	var hud_state: Dictionary = hud.call("get_mana_clone_hud_state")
	_expect(bool(hud_state.get("visible", false)) and bool(hud_state.get("active", false)), "PlayerHud displays active Mana Clone status pill")
	_expect(int(hud_state.get("mana_reserve_slots", 0)) == 1, "clone HUD widget reports 1 reserved slot")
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
	_expect(clone_sys.get_active_mana_reserve_slots() == 0, "dismissing clone clears active reserved slots")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana), "dismissing clone refunds reserved max mana")
	var cleared_reserved: Dictionary = hud.call("get_mana_bar_reserved_state")
	_expect(int(cleared_reserved.get("slots", -1)) == 0 and is_zero_approx(float(cleared_reserved.get("amount", 1.0))), "dismissing clone clears HUD reserved mana bar segment")
	_expect(not bool(hud.call("get_mana_clone_hud_state").get("visible", true)), "HUD clone status pill hides on dismiss")

	# 5. Insufficient max mana check blocks summon cleanly with feedback.
	var original_max_mana := player.max_mana
	player.max_mana = 150.0 # 150 - 100 < 100 free slot minimum
	_expect(not player.can_cast_mana_clone(), "cannot summon clone when base max mana cannot leave 1 free combat slot")
	_expect(not clone_sys.summon_clone(player), "summon_clone rejects when max mana is too low")
	var low_mana_label := player.get_node_or_null("FloatingPlayerFeedback") as Label
	_expect(low_mana_label != null and "max mana" in low_mana_label.text.to_lower(), "insufficient max mana summon rejection displays floating feedback")
	_expect(String(hud.call("get_last_progression_notice").get("heading", "")) == "NOT ENOUGH MAX MANA", "insufficient max mana shows HUD notice")
	player.max_mana = original_max_mana

	_free_test_world(world)
	await process_frame


func _test_clone_swap_upgrade_mana_slots_and_same_scene_swap(
	progression: GameProgressionSystem,
	clone_sys: PlayerCloneManager,
	hud: Node
) -> void:
	progression.reset_progression(false)
	clone_sys.reset_state(false)

	var world := _make_test_world(REALHOMETEST_SCENE)
	var work_spot := WORK_SPOT_SCENE.instantiate() as NpcWorkSpot
	work_spot.name = "SwapChoreSpot"
	work_spot.spot_id = &"swap_chore_spot"
	work_spot.allow_player_work = true
	work_spot.allow_clone_work = true
	work_spot.work_needed = 100.0
	work_spot.work_phase_label = "Laundry Fold"
	work_spot.position = Vector2(280.0, 320.0)
	world.add_child(work_spot)

	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(90.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	# Unlock Mana Awakening + Mana Unlock II + Mana Clone, leaving Clone Swap LOCKED.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0) # +1 AP
	progression.add_ability_points(3, &"test.swap_ap")
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 160)
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_CLONE), "Mana Clone unlocks before Clone Swap")
	_expect(not progression.unlock_ability(ProgressionIds.ABILITY_CLONE_SWAP), "Clone Swap cannot unlock before Mana Unlock II")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_UNLOCK_2), "Mana Unlock II unlocks")

	var unreserved_max := player.get_effective_max_mana() # 300 + 60 = 360
	_expect(clone_sys.summon_clone(player, {
		"scene_path": REALHOMETEST_SCENE,
		"spawn_position": Vector2(276.0, 320.0),
		"duration_game_hours": 4.0,
	}), "summon base clone before unlocking Clone Swap")
	await physics_frame
	await process_frame

	_expect(clone_sys.get_active_mana_reserve_slots() == 1, "active clone holds 1 mana slot before Clone Swap unlock")
	_expect(is_equal_approx(player.get_effective_max_mana(), unreserved_max - 100.0), "base clone deducts 100 MP")
	var one_slot_hud: Dictionary = hud.call("get_mana_bar_reserved_state")
	var one_slot_w: float = (one_slot_hud.get("rect", Rect2()) as Rect2).size.x
	_expect(int(one_slot_hud.get("slots", 0)) == 1 and one_slot_w > 0.0, "HUD mana bar shows 1-slot reserved width (%.1fpx)" % one_slot_w)

	# Pressing swap hotkey F while Clone Swap is locked does nothing and never dismisses clone.
	var swap_event := InputEventAction.new()
	swap_event.action = &"swap_mana_clone"
	swap_event.pressed = true
	_expect(not player._handle_mana_clone_input(swap_event), "swap_mana_clone (F) ignores input before Clone Swap is unlocked")
	_expect(clone_sys.is_active(), "pressing swap while locked never dismisses active clone")

	# LIVE UPGRADE: Unlock Clone Swap while clone is already active -> immediately upgrades to 2 slots (200 MP)!
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_CLONE_SWAP), "Clone Swap unlocks once prerequisites & Mana XP are met")
	await process_frame

	_expect(clone_sys.is_active(), "active clone remains active after upgrading to Clone Swap when player has enough max mana")
	_expect(clone_sys.get_active_mana_reserve_slots() == 2 and is_equal_approx(clone_sys.get_active_mana_reserve_cost(), 200.0), "unlocking Clone Swap immediately increases active clone reservation to 2 slots (200 MP)")
	_expect(is_equal_approx(player.get_effective_max_mana(), unreserved_max - 200.0), "player effective max mana recalculates immediately to -200 MP (got %.1f vs %.1f)" % [player.get_effective_max_mana(), unreserved_max - 200.0])
	var two_slot_hud: Dictionary = hud.call("get_mana_bar_reserved_state")
	var two_slot_w: float = (two_slot_hud.get("rect", Rect2()) as Rect2).size.x
	_expect(int(two_slot_hud.get("slots", 0)) == 2 and is_equal_approx(float(two_slot_hud.get("amount", 0.0)), 200.0), "PlayerHud mana bar immediately updates to 2 reserved slots (200 MP)")
	_expect(two_slot_w > one_slot_w, "2-slot reserved HUD bar segment (%.1fpx) is visibly wider than 1-slot segment (%.1fpx)" % [two_slot_w, one_slot_w])
	var widget_state: Dictionary = hud.call("get_mana_clone_hud_state")
	_expect(int(widget_state.get("mana_reserve_slots", 0)) == 2 and bool(widget_state.get("swap_unlocked", false)), "ManaCloneHudWidget displays 2-slot upgraded state and swap prompt")

	# Assign chore so live clone is performing a task when swapped.
	var live_clone := clone_sys.get_live_clone()
	_expect(live_clone != null, "live clone exists before swap")
	clone_sys.assign_task_node(work_spot)
	for _step in range(30):
		live_clone._physics_process(1.0 / 60.0)
	_expect(live_clone.get_ai_state() == PlayerClone.State.PERFORM_TASK, "clone enters PERFORM_TASK at chore before swap")

	# Prepare player mid-fall with unsafe downward speed and trigger real swap_mana_clone (F) input!
	player.global_position = Vector2(90.0, 290.0)
	player.velocity = Vector2(320.0, 540.0)
	var player_pos_before := player.global_position
	var clone_pos_before := live_clone.global_position

	var swapped_events := [0]
	var on_swapped := func(_p_old: Vector2, _c_old: Vector2, _snap: Dictionary) -> void: swapped_events[0] = int(swapped_events[0]) + 1
	clone_sys.clone_swapped.connect(on_swapped)

	_expect(player._handle_mana_clone_input(swap_event), "pressing swap_mana_clone (F) executes same-scene transposition")
	var clone_pos_immediately_after := live_clone.global_position
	await process_frame

	_expect(int(swapped_events[0]) == 1, "clone_swapped signal fired once")
	_expect(player.global_position.distance_to(clone_pos_before) <= 18.0, "player swapped cleanly to clone's position (got %s vs %s)" % [str(player.global_position), str(clone_pos_before)])
	_expect(absf(clone_pos_immediately_after.x - player_pos_before.x) <= 16.0, "clone swapped cleanly to player's X position (got %s vs %s)" % [str(clone_pos_immediately_after), str(player_pos_before)])
	_expect(is_zero_approx(player.velocity.y) and absf(player.velocity.x) <= 180.01, "swap zeroes unsafe fall velocity and clamps horizontal momentum")
	_expect(player.damage_invulnerability_timer >= 0.2, "swap grants brief grace/i-frame window (got %.2fs)" % player.damage_invulnerability_timer)
	_expect(clone_sys.is_swap_on_cooldown() and clone_sys.get_swap_cooldown_remaining() >= 1.4, "swap starts 1.5s cooldown")
	_expect(world.get_node_or_null("CloneSwapTetherVfx") != null, "swap spawns diegetic CloneSwapTetherVfx")
	_expect(clone_sys.is_active() and clone_sys.get_live_clone() == live_clone, "clone remains alive and valid after swap")
	_expect(clone_sys.assigned_task_id == &"swap_chore_spot", "clone keeps its assigned chore after swap")
	_expect(live_clone.get_ai_state() == PlayerClone.State.MOVE_TO_TASK, "swapped clone smoothly transitions to MOVE_TO_TASK to walk back to its chore")

	# Immediate second swap is blocked by cooldown and leaves positions unchanged.
	var player_pos_after := player.global_position
	var clone_pos_after := live_clone.global_position
	var rejected_reasons: Array[StringName] = []
	var on_rejected := func(reason: StringName, _msg: String, _snap: Dictionary) -> void: rejected_reasons.append(reason)
	clone_sys.clone_swap_rejected.connect(on_rejected)

	var cd_result := clone_sys.try_swap_with_clone(player)
	_expect(not bool(cd_result.get("swapped", true)) and StringName(cd_result.get("reason", &"")) == &"cooldown", "immediate second swap rejected by cooldown")
	_expect(player.global_position == player_pos_after and live_clone.global_position == clone_pos_after, "cooldown rejection preserves player and clone positions")
	_expect(rejected_reasons.has(&"cooldown"), "clone_swap_rejected emits &'cooldown'")

	# Advance cooldown timer past 1.5s and confirm swap becomes ready again.
	for _tick in range(40):
		clone_sys._process(0.05)
	_expect(not clone_sys.is_swap_on_cooldown(), "swap cooldown clears cleanly after 1.5s")

	clone_sys.clone_swapped.disconnect(on_swapped)
	clone_sys.clone_swap_rejected.disconnect(on_rejected)
	_free_test_world(world)
	await process_frame


func _test_clone_swap_different_scene_and_curfew_anti_bypass(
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

	# Unlock Mana Awakening + Mana Unlock II + Mana Clone + Clone Swap.
	progression.add_time_xp(ProgressionIds.REWARD_MAGIC_CLASS_TIME, 60.0)
	progression.add_ability_points(4, &"test.cross_scene_swap")
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 160)
	progression.unlock_ability(ProgressionIds.ABILITY_MANA_UNLOCK_2)
	progression.unlock_ability(ProgressionIds.ABILITY_MANA_CLONE)
	progression.unlock_ability(ProgressionIds.ABILITY_CLONE_SWAP)

	# Part A: Different-scene swap is cleanly rejected with unmistakable feedback and NO dismissal/cooldown burn.
	var home_world := _make_test_world(REALHOMETEST_SCENE)
	var home_player := PLAYER_SCENE.instantiate() as Player
	home_player.position = Vector2(140.0, 320.0)
	home_world.add_child(home_player)
	home_player.set_process(false)
	home_player.set_physics_process(false)
	home_player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	_expect(clone_sys.summon_clone(home_player, {
		"scene_path": REALHOMETEST_SCENE,
		"spawn_position": Vector2(210.0, 320.0),
		"duration_game_hours": 4.0,
	}), "summon 2-slot clone at home before leaving")
	_expect(clone_sys.get_active_mana_reserve_slots() == 2, "fresh summon with Clone Swap unlocked starts at 2 reserved slots (200 MP)")
	var clone_home_pos := clone_sys.spawn_position

	# Leave home for Village (realtest1.tscn).
	_free_test_world(home_world)
	await process_frame

	var village_world := _make_test_world(REALTEST1_SCENE)
	var village_player := PLAYER_SCENE.instantiate() as Player
	village_player.position = Vector2(360.0, 320.0)
	village_world.add_child(village_player)
	village_player.set_process(false)
	village_player.set_physics_process(false)
	village_player.set_process_unhandled_input(false)
	await process_frame

	var village_pos_before := village_player.global_position
	var reject_log: Array[Dictionary] = []
	var on_reject := func(reason: StringName, message: String, _snap: Dictionary) -> void:
		reject_log.append({"reason": reason, "message": message})
	clone_sys.clone_swap_rejected.connect(on_reject)

	var swap_event := InputEventAction.new()
	swap_event.action = &"swap_mana_clone"
	swap_event.pressed = true
	_expect(village_player._handle_mana_clone_input(swap_event), "swap input is handled cleanly even when rejected across scenes")
	await process_frame

	_expect(not reject_log.is_empty() and StringName(reject_log[-1]["reason"]) == &"different_scene", "cross-scene swap emits &'different_scene' rejection")
	_expect("another area" in String(reject_log[-1]["message"]).to_lower(), "cross-scene rejection message clearly tells player clone is in another area")
	_expect(clone_sys.is_active(), "cross-scene rejection does NOT dismiss the active clone")
	_expect(not clone_sys.is_swap_on_cooldown(), "cross-scene rejection does NOT consume swap cooldown")
	_expect(village_player.global_position == village_pos_before, "cross-scene rejection preserves player position")
	_expect(clone_sys.spawn_position == clone_home_pos, "cross-scene rejection preserves off-screen clone position")
	var fb_label := village_player.get_node_or_null("FloatingPlayerFeedback") as Label
	_expect(fb_label != null and "another area" in fb_label.text.to_lower(), "cross-scene rejection displays FloatingPlayerFeedback on player")
	_expect(String(hud.call("get_last_progression_notice").get("heading", "")) == "CLONE SWAP BLOCKED", "cross-scene rejection shows HUD feedback notice")
	_expect(village_world.get_node_or_null("CloneSwapFizzleVfx") != null, "cross-scene rejection spawns fizzle VFX on player")

	_free_test_world(village_world)
	await process_frame

	# Part B: Curfew-locked bedroom boundary CANNOT be bypassed via Clone Swap!
	clone_sys.reset_state(false)
	var curfew_world := _make_test_world(REALHOMETEST_SCENE)
	var bedroom_door := INTERIOR_DOOR_SCENE.instantiate() as InteriorDoor
	bedroom_door.name = "BedroomClassroomInteriorDoor"
	bedroom_door.door_id = &"bedroom_curfew_swap_door"
	bedroom_door.position = Vector2(180.0, 320.0)
	curfew_world.add_child(bedroom_door)

	var curfew_ctrl := CURFEW_DOOR_CONTROLLER_SCRIPT.new() as BedroomCurfewDoorController
	curfew_ctrl.name = "BedroomCurfewDoorController"
	curfew_ctrl.bedroom_door_path = NodePath("../BedroomClassroomInteriorDoor")
	curfew_ctrl.bedroom_is_negative_x = true
	curfew_world.add_child(curfew_ctrl)

	var bed_player := PLAYER_SCENE.instantiate() as Player
	bed_player.position = Vector2(80.0, 320.0) # Inside bedroom (x < 180)
	curfew_world.add_child(bed_player)
	bed_player.set_process(false)
	bed_player.set_physics_process(false)
	bed_player.set_process_unhandled_input(false)
	await physics_frame
	await process_frame

	_expect(clone_sys.summon_clone(bed_player, {
		"scene_path": REALHOMETEST_SCENE,
		"spawn_position": Vector2(280.0, 320.0), # Outside bedroom (x > 180)
		"duration_game_hours": 4.0,
	}), "summon clone outside bedroom door")
	await physics_frame
	await process_frame

	# Activate bedtime curfew (22:30).
	world_time.call("set_time", 0, 22.5)
	mother_care.step_simulation(0.05, 0.0, REALHOMETEST_SCENE, 22.5, true)
	curfew_ctrl.reconcile_lock_state()
	_expect(mother_care.is_curfew_active(), "curfew is active at 22:30")
	_expect(not bedroom_door.allow_player, "bedroom door is locked for player inside during curfew")

	# Verify active modal dialogue blocks swap cleanly, then dismiss the bedtime reminder dialogue.
	var dialogue := root.get_node_or_null("DialogueController")
	if dialogue != null and dialogue.has_method("is_dialogue_active") and bool(dialogue.call("is_dialogue_active")):
		var dlg_swap_res := clone_sys.try_swap_with_clone(bed_player)
		_expect(not bool(dlg_swap_res.get("swapped", true)) and StringName(dlg_swap_res.get("reason", &"")) == &"dialogue_active", "active dialogue blocks clone swap cleanly")
		dialogue.call("cancel_dialogue", "test_cleanup")
		await process_frame

	var live_outside_clone := clone_sys.get_live_clone()
	_expect(live_outside_clone != null, "live clone positioned outside bedroom")
	var curfew_swap_res := clone_sys.try_swap_with_clone(bed_player)
	_expect(not bool(curfew_swap_res.get("swapped", true)) and StringName(curfew_swap_res.get("reason", &"")) == &"curfew_bedroom_lock", "curfew bedroom lock blocks swapping out of locked bedroom")
	_expect(bed_player.global_position.x < bedroom_door.global_position.x, "blocked curfew swap keeps player inside bedroom")
	_expect(live_outside_clone.global_position.x > bedroom_door.global_position.x, "blocked curfew swap keeps clone outside bedroom")
	_expect(not clone_sys.is_swap_on_cooldown(), "blocked curfew swap does not consume cooldown")
	var curfew_fb := bed_player.get_node_or_null("FloatingPlayerFeedback") as Label
	_expect(curfew_fb != null and "curfew" in curfew_fb.text.to_lower(), "blocked curfew swap shows clear curfew feedback")

	# Clear curfew (morning 10:00) -> same swap across the bedroom door now succeeds!
	world_time.call("set_time", 0, 10.0)
	mother_care.step_simulation(0.05, 0.0, REALHOMETEST_SCENE, 10.0, true)
	curfew_ctrl.reconcile_lock_state()
	_expect(not mother_care.is_curfew_active(), "curfew clears at 10:00")
	var morning_swap_res := clone_sys.try_swap_with_clone(bed_player)
	_expect(bool(morning_swap_res.get("swapped", false)), "clone swap across bedroom boundary succeeds once curfew ends")
	_expect(bed_player.global_position.x > bedroom_door.global_position.x, "player swapped cleanly outside bedroom after curfew ended")
	_expect(live_outside_clone.global_position.x < bedroom_door.global_position.x, "clone swapped cleanly inside bedroom after curfew ended")

	clone_sys.clone_swap_rejected.disconnect(on_reject)
	_free_test_world(curfew_world)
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
	_expect(is_equal_approx(clone_sys.get_active_mana_reserve_cost(), 100.0), "load restores 1-slot mana reserve cost")
	_expect(clone_sys.get_active_mana_reserve_slots() == 1, "load restores 1 reserved clone slot")
	_expect(is_equal_approx(player.get_effective_max_mana(), expected_max_mana), "load reapplies mana reserve deduction on Player")
	_expect(clone_sys.get_live_clone() != null, "load respawns live PlayerClone when in its scene")
	_expect(bool(hud.call("get_mana_clone_hud_state").get("visible", false)), "load restores active clone HUD widget")

	# Also verify 2-slot Clone Swap + learned battle moves + remaining HP persistence across Save/Load!
	progression.add_ability_points(3, &"test.save_swap")
	progression.add_skill_xp(ProgressionIds.DOMAIN_MANA, 160)
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_MANA_UNLOCK_2), "unlock Mana Unlock II before 2-slot save")
	_expect(progression.unlock_ability(ProgressionIds.ABILITY_CLONE_SWAP), "unlock Clone Swap before 2-slot save")
	_expect(clone_sys.teach_battle_move(&"sword_combo", false), "teach sword_combo prior to save")
	var live_before_save := clone_sys.get_live_clone()
	if live_before_save != null:
		live_before_save.take_damage(1.0, Vector2(999.0, 320.0), null)
	var expected_two_slot_max := player.get_effective_max_mana()
	_expect(clone_sys.get_active_mana_reserve_slots() == 2, "2 slots reserved prior to upgraded save")
	_expect(saves.save_game(TEST_SAVE_SLOT), "SaveSystem saves 2-slot upgraded clone state")

	clone_sys.reset_state(false)
	progression.reset_progression(false)
	_expect(saves.load_game(TEST_SAVE_SLOT), "SaveSystem loads 2-slot upgraded clone state")
	await process_frame
	await process_frame
	await process_frame

	_expect(progression.is_ability_unlocked(ProgressionIds.ABILITY_CLONE_SWAP), "load restores Clone Swap ability unlock")
	_expect(clone_sys.is_active() and clone_sys.get_active_mana_reserve_slots() == 2, "load restores active 2-slot Mana Clone")
	_expect(is_equal_approx(clone_sys.get_active_mana_reserve_cost(), 200.0), "load restores 200 MP reservation")
	_expect(is_equal_approx(player.get_effective_max_mana(), expected_two_slot_max), "load reapplies 2-slot max mana deduction")
	_expect(int(hud.call("get_mana_bar_reserved_state").get("slots", 0)) == 2, "load restores 2-slot reserved HUD mana bar state")
	_expect(clone_sys.has_learned_battle_move(&"sword_combo"), "load restores learned battle moves")
	_expect(is_equal_approx(clone_sys.clone_hp, 2.0), "load restores clone remaining HP (got %.1f)" % clone_sys.clone_hp)

	_free_test_world(world)
	await process_frame


func _test_clone_melee_combat_fragile_hp_and_learned_moves(
	progression: GameProgressionSystem,
	clone_sys: PlayerCloneManager,
	hud: Node,
	world_time: Node
) -> void:
	progression.reset_progression(false)
	clone_sys.reset_state(false)
	world_time.call("set_time", 0, 13.0)
	_unlock_clone_ability(progression)

	var world := _make_test_world(PATH_TO_JUNGLE_SCENE)
	var player := PLAYER_SCENE.instantiate() as Player
	player.position = Vector2(40.0, 320.0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	var mom := MOM_SCENE.instantiate() as Node2D
	mom.position = Vector2(-240.0, 320.0)
	world.add_child(mom)

	var slime := SLIME_SCENE.instantiate() as Slime
	slime.position = Vector2(240.0, 320.0)
	slime.max_hp = 5.0
	world.add_child(slime)
	slime.set_physics_process(false) # Keep slime stationary during deterministic melee combo verification.
	await physics_frame
	await process_frame

	var base_max_mana := player.get_effective_max_mana()
	_expect(clone_sys.summon_clone(player, {
		"scene_path": PATH_TO_JUNGLE_SCENE,
		"spawn_position": Vector2(120.0, 320.0),
		"duration_game_hours": 4.0,
	}), "clone summons in outskirts with nearby monster")
	await physics_frame
	await process_frame

	var live_clone := clone_sys.get_live_clone()
	_expect(live_clone != null, "live clone exists for melee combat test")
	if live_clone == null:
		_free_test_world(world)
		await process_frame
		return

	# 1. Verify default learned move, fragile HP, monster targeting, and friendly-fire immunity.
	_expect(clone_sys.has_learned_battle_move(&"unarmed_combo"), "base Mana Clone starts knowing unarmed_combo")
	_expect(not clone_sys.has_learned_battle_move(&"sword_combo"), "sword_combo starts untaught until taught")
	_expect(is_equal_approx(live_clone.get_max_health(), 3.0) and is_equal_approx(live_clone.get_current_health(), 3.0), "clone spawns with fragile 3 HP (a couple hits)")
	_expect(slime.target_groups.has(&"player_clone") and slime.is_valid_target(live_clone), "Slime natively targets PlayerClone as a valid combat actor")
	_expect(CombatLayers.is_combat_immune_pair(player, live_clone) and CombatLayers.is_combat_immune_pair(live_clone, player), "Player and PlayerClone cannot damage each other")
	_expect(CombatLayers.is_combat_immune_pair(live_clone, mom), "PlayerClone cannot damage friendly NPCs")
	_expect(not CombatLayers.is_combat_immune_pair(live_clone, slime) and not CombatLayers.is_combat_immune_pair(slime, live_clone), "PlayerClone and Monster can damage each other")

	# Player hitting clone deals 0 damage (friendly fire immune).
	live_clone.take_damage(2.0, player.global_position, player)
	_expect(is_equal_approx(live_clone.get_current_health(), 3.0), "friendly Player damage does not hurt PlayerClone")

	# 2. Step physics: clone spots slime, runs in, executes multi-hit unarmed melee combo, and defeats slime!
	var saw_fight_state := false
	var saw_attack_anims: Dictionary = {}
	var landed_hits := [0]
	var on_landed := func(_t: Node2D, _mid: StringName, _aid: StringName, _dmg: float) -> void:
		landed_hits[0] = int(landed_hits[0]) + 1
	live_clone.combat_attack_landed.connect(on_landed)

	for _step in range(360):
		live_clone._physics_process(1.0 / 60.0)
		if live_clone.get_ai_state() == PlayerClone.State.FIGHT_MONSTER:
			saw_fight_state = true
		var anim := live_clone.get_current_animation()
		if anim in [&"attack_1", &"attack_2", &"attack_3"]:
			saw_attack_anims[String(anim)] = true
		if slime.dead and live_clone.get_ai_state() != PlayerClone.State.FIGHT_MONSTER:
			break

	_expect(saw_fight_state, "clone spots nearby monster and transitions to FIGHT_MONSTER")
	_expect(saw_attack_anims.has("attack_1") and saw_attack_anims.has("attack_2"), "clone executes multi-hit player melee combo animations (%s)" % str(saw_attack_anims.keys()))
	_expect(int(landed_hits[0]) >= 2, "clone lands multiple melee hits on monster (got %d)" % int(landed_hits[0]))
	_expect(slime.dead, "clone defeats nearby monster in full melee combat")
	_expect(live_clone.get_ai_state() == PlayerClone.State.FOLLOW_OR_ASSIST_MOM, "clone exits FIGHT_MONSTER cleanly after defeating monster")
	live_clone.combat_attack_landed.disconnect(on_landed)

	# 3. Teach a new battle move (sword_combo) + equip wooden_sword -> clone uses sword_slash / sword_overhead!
	var learned_signals: Array[StringName] = []
	var on_learned := func(mid: StringName, _mv: CloneBattleMove) -> void: learned_signals.append(mid)
	clone_sys.clone_battle_move_learned.connect(on_learned)
	_expect(clone_sys.teach_battle_move(&"sword_combo", true), "PlayerCloneSystem.teach_battle_move teaches sword_combo")
	_expect(learned_signals == [&"sword_combo"], "clone_battle_move_learned signal fires once")
	_expect(not clone_sys.teach_battle_move(&"sword_combo", false), "teaching the same move twice is idempotent")

	player.get_inventory().add(&"wooden_sword", 1)
	player.player_equipment.equip(&"wooden_sword")
	var slime2 := SLIME_SCENE.instantiate() as Slime
	slime2.position = live_clone.global_position + Vector2(95.0, 0.0)
	slime2.max_hp = 8.0
	world.add_child(slime2)
	slime2.set_physics_process(false)
	await physics_frame

	var saw_sword_anim := false
	for _step in range(180):
		live_clone._physics_process(1.0 / 60.0)
		if live_clone.get_current_animation() in [&"sword_slash", &"sword_overhead", &"sword_thrust"]:
			saw_sword_anim = true
			break
	_expect(saw_sword_anim and live_clone.get_last_executed_move_id() == &"sword_combo", "clone immediately uses newly taught sword_combo move when player equips sword")

	# 4. Fragile HP ("a couple hits"): survives 2 monster hits with brief i-frames, shatters on 3rd hit and refunds mana!
	var defeated_signals := [0]
	var dismissed_reasons: Array[StringName] = []
	var on_def := func(_s: Dictionary) -> void: defeated_signals[0] = int(defeated_signals[0]) + 1
	var on_dis := func(r: StringName, _s: Dictionary) -> void: dismissed_reasons.append(r)
	clone_sys.clone_defeated.connect(on_def)
	clone_sys.clone_dismissed.connect(on_dis)

	live_clone.take_damage(1.0, slime2.global_position, slime2)
	_expect(is_equal_approx(live_clone.get_current_health(), 2.0) and clone_sys.is_active(), "first monster hit drops clone HP from 3 to 2")
	# Immediate second hit during hurt i-frames is ignored so single overlap doesn't insta-delete all HP.
	live_clone.take_damage(1.0, slime2.global_position, slime2)
	_expect(is_equal_approx(live_clone.get_current_health(), 2.0), "brief hurt i-frames prevent same-tick multi-hit deletion")

	# Wait out 0.45s i-frames -> 2nd real hit drops HP to 1 (still alive!).
	for _t in range(30):
		live_clone._physics_process(1.0 / 60.0)
	live_clone.take_damage(1.0, slime2.global_position, slime2)
	_expect(is_equal_approx(live_clone.get_current_health(), 1.0) and clone_sys.is_active(), "second monster hit drops clone HP to 1 (survives a couple hits)")

	# Wait out i-frames -> 3rd hit shatters clone cleanly and refunds reserved mana!
	for _t in range(30):
		live_clone._physics_process(1.0 / 60.0)
	live_clone.take_damage(1.0, slime2.global_position, slime2)
	await process_frame

	_expect(not clone_sys.is_active(), "3rd monster hit shatters fragile clone cleanly")
	_expect(int(defeated_signals[0]) == 1 and dismissed_reasons.has(&"defeated"), "defeating clone emits clone_defeated and clone_dismissed(&'defeated')")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana), "shattered clone immediately refunds reserved max mana on Player")
	_expect(String(hud.call("get_last_progression_notice").get("heading", "")) == "MANA CLONE SHATTERED", "HUD displays shattered notice when clone is defeated")
	_expect(not bool(hud.call("get_mana_clone_hud_state").get("visible", true)), "clone HUD pill hides after defeat")

	clone_sys.clone_battle_move_learned.disconnect(on_learned)
	clone_sys.clone_defeated.disconnect(on_def)
	clone_sys.clone_dismissed.disconnect(on_dis)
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
