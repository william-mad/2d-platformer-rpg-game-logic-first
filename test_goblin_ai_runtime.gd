extends SceneTree

const GOBLIN_SCENE := preload("res://scenes/monsters/goblin.tscn")
const GOBLIN_MAGE_SCENE := preload("res://scenes/monsters/goblin_mage.tscn")
const GOBLIN_ROCK_SCENE := preload("res://scenes/monsters/goblin_rock.tscn")
const SUMMON_STATION_SCRIPT := preload("res://scripts/monsters/monster_summon_station.gd")


class MockFighter extends CharacterBody2D:
	var hp: float = 30.0
	var dead: bool = false
	var is_hidden_flag: bool = false
	var attacking_flag: bool = false
	var facing_dir: float = 1.0
	var damage_log: Array[Dictionary] = []

	func is_hidden_from_monsters() -> bool:
		return is_hidden_flag

	func is_attacking() -> bool:
		return attacking_flag

	func take_damage(amount: float, source_pos: Vector2 = Vector2.ZERO, source: Node = null, ko: float = 0.0) -> void:
		hp = maxf(hp - amount, 0.0)
		damage_log.append({
			"amount": amount,
			"source_pos": source_pos,
			"source": source,
			"ko": ko,
		})


var _failed: bool = false


func _initialize() -> void:
	call_deferred("_run_all_tests")


func _fail(message: String) -> void:
	_failed = true
	push_error("TEST_GOBLIN_AI_FAIL: " + message)
	quit(1)


func _expect(condition: bool, message: String) -> bool:
	if _failed:
		return false
	if not condition:
		_fail(message)
		return false
	return true


func _build_platform(parent: Node2D, center: Vector2, size: Vector2, one_way: bool = false) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	if one_way:
		body.add_to_group(&"one_way_platform")
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	col.shape = rect
	col.position = center
	col.one_way_collision = one_way
	body.add_child(col)
	parent.add_child(body)
	return body


func _build_mock_player(parent: Node2D, pos: Vector2) -> MockFighter:
	var player := MockFighter.new()
	player.add_to_group(&"player")
	player.collision_layer = 2
	player.collision_mask = 1
	player.position = pos
	var col := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 12.0
	cap.height = 62.0
	col.shape = cap
	col.position = Vector2(0.0, -31.0)
	player.add_child(col)
	parent.add_child(player)
	return player


func _run_all_tests() -> void:
	# 0. Verify catalog registration for Dev Totem & Summon Station (Goblin + Goblin Mage).
	var found_goblin := false
	var found_mage := false
	for entry in SUMMON_STATION_SCRIPT.MONSTER_CATALOG:
		if entry["id"] == &"goblin":
			found_goblin = true
			_expect(entry["scene_path"] == "res://scenes/monsters/goblin.tscn", "Goblin catalog scene path matches")
			_expect(entry["category"] == &"core", "Goblin catalog category is core")
		elif entry["id"] == &"goblin_mage":
			found_mage = true
			_expect(entry["scene_path"] == "res://scenes/monsters/goblin_mage.tscn", "Goblin Mage catalog scene path matches")
			_expect(entry["category"] == &"core", "Goblin Mage catalog category is core")
	_expect(found_goblin, "Goblin registered in MonsterSummonStation.MONSTER_CATALOG")
	_expect(found_mage, "Goblin Mage registered in MonsterSummonStation.MONSTER_CATALOG")

	var arena := Node2D.new()
	root.add_child(arena)
	_build_platform(arena, Vector2(0.0, 20.0), Vector2(1800.0, 40.0))

	# 1. Attention beat (PATROL -> ALERT -> SKIRMISH) + Hidden stealth -> INVESTIGATE -> PATROL.
	var player := _build_mock_player(arena, Vector2(210.0, 0.0))
	player.facing_dir = -1.0
	var goblin := GOBLIN_SCENE.instantiate() as Goblin
	goblin.position = Vector2(0.0, 0.0)
	arena.add_child(goblin)
	await physics_frame
	await physics_frame

	_expect(goblin.is_in_group("goblin"), "Goblin is in goblin group")
	_expect(goblin.is_in_group("rope_attachable"), "Goblin is rope_attachable")
	_expect(goblin.collision_layer == 4, "Goblin uses monster collision_layer 4 (never wall-slideable)")
	_expect(goblin.progression_kill_reward_id == &"enemy_kill.goblin", "Goblin uses enemy_kill.goblin XP reward")

	var saw_alert_state := false
	for _i in range(30):
		goblin._physics_process(0.016)
		if goblin.state == Goblin.State.ALERT:
			saw_alert_state = true
		if saw_alert_state and goblin.state == Goblin.State.SKIRMISH:
			break
	_expect(saw_alert_state, "Goblin passes through ALERT attention beat when spotting facing player")
	_expect(goblin.state == Goblin.State.SKIRMISH and goblin.focus_target == player, "Goblin transitions ALERT -> SKIRMISH cleanly")

	# Player hides (Smoke Bomb / bush): goblin should INVESTIGATE last-known position, not cheat!
	player.is_hidden_flag = true
	goblin._set_state(Goblin.State.SKIRMISH, true)
	goblin._decision_timer = 0.0
	goblin.last_known_target_pos = Vector2(60.0, 0.0)
	goblin.has_last_known_pos = true
	goblin._memory_timer = 4.0
	goblin._physics_process(0.016)
	_expect(goblin.state == Goblin.State.INVESTIGATE, "Goblin enters INVESTIGATE when player hides")
	_expect(goblin.focus_target == null, "Goblin drops target lock on hidden player")

	# Let goblin walk to last-known pos, pause searching, and return to PATROL.
	goblin.search_pause_seconds = 0.35
	for _i in range(120):
		goblin._physics_process(0.016)
		if goblin.state == Goblin.State.PATROL:
			break
	_expect(goblin.state == Goblin.State.PATROL, "Goblin returns cleanly to PATROL after searching last-known spot")

	# 2. Threat Reading: Reactive EVADE backstep on close player melee swing + whiff-punish window.
	player.is_hidden_flag = false
	player.position = Vector2(85.0, 0.0)
	player.facing_dir = -1.0
	player.attacking_flag = true
	goblin.position = Vector2(0.0, 0.0)
	goblin.velocity = Vector2.ZERO
	goblin.focus_target = player
	goblin._evade_cooldown = 0.0
	goblin._guard_cooldown = 0.0
	goblin._set_state(Goblin.State.SKIRMISH, true)
	await physics_frame
	goblin._physics_process(0.016)
	_expect(goblin.state == Goblin.State.EVADE, "Goblin reactively backstep-evades an incoming close melee swing")
	_expect(goblin.velocity.x < -100.0, "Evade backstep moves away from attacker")
	_expect(goblin._whiff_punish_window > 0.3, "Evade arms whiff-punish counter window")

	# 3. Directional Scrap Buckler GUARD: blocks frontal light hit, bypassed from behind, broken by heavy KO hit!
	player.attacking_flag = false
	goblin.position = Vector2(0.0, 0.0)
	goblin.velocity = Vector2.ZERO
	goblin.facing_dir = 1.0
	goblin.hp = goblin.max_hp
	goblin._guard_poise = goblin.guard_max_poise
	goblin._start_guard()
	_expect(goblin.is_guarding(), "Goblin enters GUARD state")

	var hp_before_block := goblin.hp
	goblin.take_damage(2.0, Vector2(60.0, 0.0), player, 6.0)
	_expect(goblin.hp == hp_before_block, "Frontal light attack blocked cleanly by Goblin buckler")
	_expect(goblin.is_guarding(), "Goblin stays guarding after blocking a light hit")

	# Heavy knockout strike breaks guard into STAGGERED!
	goblin.take_damage(2.0, Vector2(60.0, 0.0), player, 22.0)
	_expect(goblin.is_staggered(), "Heavy knockout strike breaks Goblin guard into STAGGERED")
	var hp_after_break := goblin.hp
	goblin.take_damage(2.0, Vector2(60.0, 0.0), player, 0.0)
	var stagger_dmg_taken := hp_after_break - goblin.hp
	_expect(stagger_dmg_taken > 2.4, "STAGGERED Goblin takes bonus punish damage (got %.2f)" % stagger_dmg_taken)

	# Backstab bypasses guard completely for full damage!
	goblin.hp = goblin.max_hp
	goblin._guard_poise = goblin.guard_max_poise
	goblin.facing_dir = 1.0
	goblin._start_guard()
	var hp_before_flank := goblin.hp
	goblin.take_damage(3.0, Vector2(-50.0, 0.0), player, 5.0)
	_expect(is_equal_approx(hp_before_flank - goblin.hp, 3.0), "Attacking guarding Goblin from behind bypasses shield for full damage")
	_expect(not goblin.is_guarding(), "Flank backstab breaks Goblin out of GUARD")

	# 4. Predictive Ballistic ROCK_THROW at ranged/elevated target.
	goblin.position = Vector2(0.0, 0.0)
	goblin.velocity = Vector2.ZERO
	goblin._set_state(Goblin.State.SKIRMISH, true)
	goblin._rock_cooldown = 0.0
	goblin._melee_cooldown = 5.0
	goblin._lunge_cooldown = 5.0
	player.position = Vector2(280.0, -70.0)
	player.velocity = Vector2(90.0, 0.0)
	goblin.focus_target = player
	await physics_frame
	for _i in range(6):
		goblin._physics_process(0.016)
		if goblin.state == Goblin.State.ROCK_THROW:
			break
	_expect(goblin.state == Goblin.State.ROCK_THROW, "Goblin selects ROCK_THROW against ranged/elevated player")
	var throw_vel := goblin._compute_rock_throw_velocity(goblin._get_throw_origin_world(), player, 880.0)
	_expect(throw_vel.x > 200.0 and throw_vel.y < -150.0, "Ballistic solver leads moving elevated target (%s)" % [str(throw_vel)])

	# 5. Pack Tactics: war-cry alert propagation + pincer flank + attacker slot cap!
	var pack_target := _build_mock_player(arena, Vector2(600.0, 0.0))
	var g1 := GOBLIN_SCENE.instantiate() as Goblin
	var g2 := GOBLIN_SCENE.instantiate() as Goblin
	var g3 := GOBLIN_SCENE.instantiate() as Goblin
	g1.position = Vector2(540.0, 0.0)
	g2.position = Vector2(500.0, 0.0)
	g3.position = Vector2(440.0, 0.0)
	arena.add_child(g1)
	arena.add_child(g2)
	arena.add_child(g3)
	await physics_frame

	# Keep g2 and g3 unaware in PATROL right before g1 triggers its war-cry!
	g2._set_state(Goblin.State.PATROL, true)
	g2.focus_target = null
	g3._set_state(Goblin.State.PATROL, true)
	g3.focus_target = null
	g1._alert_nearby_allies(pack_target)
	_expect(g2.state == Goblin.State.ALERT and g2.focus_target == pack_target, "War-cry alerts nearby ally g2 into ALERT")
	_expect(g3.state == Goblin.State.ALERT and g3.focus_target == pack_target, "War-cry alerts nearby ally g3 into ALERT")
	for _i in range(22):
		g2._physics_process(0.016)
		g3._physics_process(0.016)
	_expect(g2.state != Goblin.State.PATROL and g3.state != Goblin.State.PATROL, "Alerted allies advance into combat")

	# 5b. Sneak Attack: approaching behind player's back stalks quietly -> warning glint -> close-range leap!
	var sneak_target := _build_mock_player(arena, Vector2(-340.0, 0.0))
	sneak_target.facing_dir = -1.0 # Looking left, back turned to goblin on the right!
	var sneaker := GOBLIN_SCENE.instantiate() as Goblin
	sneaker.position = Vector2(-175.0, 0.0)
	arena.add_child(sneaker)
	await physics_frame
	await physics_frame
	var warning_signals := [0]
	sneaker.sneak_ambush_warning.connect(func(_g: Goblin, _t: Node2D) -> void: warning_signals[0] += 1)
	var entered_stalk := false
	var saw_warning_glint := false
	var performed_ambush_leap := false
	for _i in range(110):
		sneaker._physics_process(0.016)
		if sneaker.state == Goblin.State.SNEAK_STALK:
			entered_stalk = true
		if sneaker.state == Goblin.State.SNEAK_AMBUSH and sneaker.attack_sub_phase == Goblin.AttackSubPhase.WINDUP:
			if sneaker.warning_glint != null and sneaker.warning_glint.visible:
				saw_warning_glint = true
		if sneaker.state == Goblin.State.SNEAK_AMBUSH and sneaker.attack_sub_phase == Goblin.AttackSubPhase.ACTIVE and sneaker.velocity.y < -140.0:
			performed_ambush_leap = true
			break
	_expect(entered_stalk, "Goblin creeps in SNEAK_STALK when player's back is turned")
	_expect(warning_signals[0] >= 1 and saw_warning_glint, "Goblin shows unmistakable warning glint before close-range sneak jump")
	_expect(performed_ambush_leap, "Goblin leaps aggressively at player from close range after sneak warning")

	# Catching a stalking goblin by turning around breaks its stealth into SKIRMISH!
	sneaker.position = Vector2(-140.0, 0.0)
	sneaker._sneak_cooldown = 0.0
	sneaker._start_sneak_stalk(sneak_target)
	sneak_target.facing_dir = 1.0 # Player turns around to face the stalker!
	sneaker._physics_process(0.016)
	_expect(sneaker.state == Goblin.State.SKIRMISH, "Turning around catches stalking goblin and breaks SNEAK_STALK")
	sneaker.queue_free()
	sneak_target.queue_free()
	await process_frame

	# 5c. Goblin Mage Variant: attention, pack buff/heal, guided bolt, rune trap, blink escape, loot & XP!
	var mage_target := _build_mock_player(arena, Vector2(-460.0, 0.0))
	var mage := GOBLIN_MAGE_SCENE.instantiate() as GoblinMage
	mage.position = Vector2(-210.0, 0.0)
	arena.add_child(mage)
	var injured_ally := GOBLIN_SCENE.instantiate() as Goblin
	injured_ally.position = Vector2(-280.0, 0.0)
	arena.add_child(injured_ally)
	await physics_frame
	await physics_frame
	injured_ally.hp = 5.0

	_expect(mage.is_in_group("goblin") and mage.is_in_group("goblin_mage"), "Goblin Mage belongs to goblin and goblin_mage groups")
	_expect(mage.progression_kill_reward_id == &"enemy_kill.goblin_mage", "Goblin Mage uses enemy_kill.goblin_mage XP reward")
	var mage_inv := mage.get_inventory()
	_expect(mage_inv != null and mage_inv.get_quantity(&"goblin_focus_shard") >= 1, "Goblin Mage drops goblin_focus_shard")

	# Mage spots target -> ALERT -> POSITION -> prioritizes CAST_BUFF on injured ally!
	var mage_saw_alert := false
	var mage_cast_buff := false
	for _i in range(90):
		mage._physics_process(0.016)
		if mage.state == GoblinMage.State.ALERT:
			mage_saw_alert = true
		if mage.state == GoblinMage.State.CAST_BUFF:
			mage_cast_buff = true
		if injured_ally.is_mage_buffed():
			break
	_expect(mage_saw_alert, "Goblin Mage has idle -> ALERT attention transition")
	_expect(mage_cast_buff and injured_ally.is_mage_buffed() and injured_ally.hp > 5.0, "Goblin Mage heals and buffs nearby injured Goblin ally")

	# Mage casts Ground Rune Trap & Guided Magic Bolt!
	mage._buff_cooldown = 10.0
	mage._rune_cooldown = 0.0
	mage._bolt_cooldown = 0.0
	mage._cast_recover_timer = 0.0
	var cast_spells: Array[StringName] = []
	mage.spell_cast.connect(func(spell_id: StringName) -> void: cast_spells.append(spell_id))
	for _i in range(90):
		mage._physics_process(0.016)
		if cast_spells.has(&"rune_trap") and cast_spells.has(&"bolt"):
			break
	_expect(cast_spells.has(&"rune_trap"), "Goblin Mage casts predictive Ground Rune Trap")
	_expect(cast_spells.has(&"bolt"), "Goblin Mage casts guided Magic Bolt")

	# Mage Blink Escape when rushed at close range!
	mage_target.position = mage.position + Vector2(-60.0, 0.0)
	mage._blink_cooldown = 0.0
	mage._set_state(GoblinMage.State.POSITION, true)
	var pre_blink_pos := mage.global_position
	var blink_count := [0]
	mage.blinked.connect(func(_from: Vector2, _to: Vector2) -> void: blink_count[0] += 1)
	for _i in range(30):
		mage._physics_process(0.016)
		if blink_count[0] > 0:
			break
	_expect(blink_count[0] > 0 and mage.global_position.distance_to(pre_blink_pos) > 75.0, "Goblin Mage blinks safely away when rushed in melee (blinks=%d, dist=%.1f)" % [blink_count[0], mage.global_position.distance_to(pre_blink_pos)])

	# Verify GoblinRuneTrap charges, erupts, and damages a target standing inside!
	var rune_victim := _build_mock_player(arena, Vector2(100.0, 0.0))
	var test_trap := mage.rune_trap_scene.instantiate() as GoblinRuneTrap
	test_trap.charge_seconds = 0.25
	test_trap.setup(mage)
	arena.add_child(test_trap)
	test_trap.global_position = Vector2(100.0, 0.0)
	await physics_frame
	for _i in range(25):
		if is_instance_valid(test_trap):
			test_trap._physics_process(0.016)
	_expect(rune_victim.damage_log.size() == 1, "GoblinRuneTrap charges, erupts, and deals damage cleanly once (hits=%d)" % rune_victim.damage_log.size())
	if is_instance_valid(test_trap):
		test_trap.queue_free()
	rune_victim.queue_free()

	mage.queue_free()
	injured_ally.queue_free()
	mage_target.queue_free()
	await process_frame

	g1.focus_target = pack_target
	g2.focus_target = pack_target
	g3.focus_target = pack_target
	g1._evaluate_pack_tactics()
	g2._evaluate_pack_tactics()
	g3._evaluate_pack_tactics()
	_expect(g1.is_melee_vanguard() and g2.is_melee_vanguard(), "Closest 2 goblins take melee vanguard slots")
	_expect(not g3.is_melee_vanguard(), "3rd goblin smoothly rotates to ranged support instead of clumping")
	_expect(g2._pack_flank_side > 0.0, "Crowded left-side goblin chooses open right flank for pincer")

	# 6. Low-HP Solo Self-Preservation RETREAT (vs Pack Courage when allies are near).
	g2.queue_free()
	g3.queue_free()
	goblin.queue_free()
	await process_frame
	g1.hp = g1.max_hp * 0.2
	g1.position = Vector2(520.0, 0.0)
	g1._set_state(Goblin.State.SKIRMISH, true)
	g1._decision_timer = 0.0
	g1._physics_process(0.016)
	_expect(g1.state == Goblin.State.RETREAT, "Lone low-HP goblin retreats to kite instead of suiciding")

	# Free the first wide-floor arena completely before building the real cliff arena!
	arena.queue_free()
	await process_frame
	await physics_frame

	# 7. Lethal Ledge Safety: goblin refuses to walk off a real steep cliff (empty void past x = 110).
	var cliff_arena := Node2D.new()
	root.add_child(cliff_arena)
	_build_platform(cliff_arena, Vector2(0.0, 20.0), Vector2(220.0, 40.0))
	var cliff_goblin := GOBLIN_SCENE.instantiate() as Goblin
	cliff_goblin.position = Vector2(55.0, 0.0)
	cliff_arena.add_child(cliff_goblin)
	await physics_frame
	await physics_frame
	var cliff_target := _build_mock_player(cliff_arena, Vector2(260.0, 0.0))
	cliff_goblin.focus_target = cliff_target
	cliff_goblin._set_state(Goblin.State.SKIRMISH, true)
	cliff_goblin._rock_cooldown = 10.0
	cliff_goblin._lunge_cooldown = 10.0
	for _i in range(45):
		cliff_goblin._physics_process(0.016)
	_expect(
		cliff_goblin.global_position.y < 25.0 and cliff_goblin.global_position.x < 120.0,
		"Goblin refuses to run off lethal cliff (pos=%s)" % [str(cliff_goblin.global_position)]
	)

	# 8. Terrain Intelligence: Goblin vaults over a low 28px obstacle in its path.
	var vault_arena := Node2D.new()
	root.add_child(vault_arena)
	_build_platform(vault_arena, Vector2(0.0, -380.0), Vector2(900.0, 40.0))
	_build_platform(vault_arena, Vector2(55.0, -414.0), Vector2(24.0, 28.0))
	var vault_goblin := GOBLIN_SCENE.instantiate() as Goblin
	vault_goblin.position = Vector2(0.0, -400.0)
	vault_arena.add_child(vault_goblin)
	await physics_frame
	await physics_frame
	var vault_target := _build_mock_player(vault_arena, Vector2(180.0, -400.0))
	vault_goblin.focus_target = vault_target
	vault_goblin._set_state(Goblin.State.SKIRMISH, true)
	vault_goblin._rock_cooldown = 10.0
	vault_goblin._lunge_cooldown = 10.0
	var jumped_over_obstacle := false
	for _i in range(55):
		vault_goblin._physics_process(0.016)
		if vault_goblin.velocity.y < -200.0:
			jumped_over_obstacle = true
		if vault_goblin.global_position.x > 75.0:
			break
	_expect(jumped_over_obstacle and vault_goblin.global_position.x > 75.0, "Goblin vaults cleanly over low obstacle (jumped=%s, x=%.1f)" % [str(jumped_over_obstacle), vault_goblin.global_position.x])

	# 9. Death + Loot Table check.
	var inv := cliff_goblin.get_inventory()
	_expect(inv != null and inv.get_quantity(&"goblin_tooth") >= 1, "Goblin initializes goblin_tooth loot via MonsterLoot")
	cliff_goblin.take_damage(999.0, Vector2(0.0, 0.0), cliff_target, 0.0)
	_expect(cliff_goblin.dead and cliff_goblin.state == Goblin.State.DEAD, "Goblin dies cleanly on lethal damage")

	cliff_arena.queue_free()
	vault_arena.queue_free()
	await process_frame
	if _failed:
		quit(1)
		return
	print("GOBLIN_AI_RUNTIME_OK")
	quit(0)
