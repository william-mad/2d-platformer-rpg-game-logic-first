extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
const SwordIds: Array[StringName] = [&"sword_slash", &"sword_overhead", &"sword_thrust"]

var failures: Array[String] = []
var player: Player
var progression: GameProgressionSystem
var world: Node2D
var targets: Array[RangeProbe] = []


class RangeProbe:
	extends StaticBody2D
	var hits: int = 0

	func take_damage(amount: float, _position: Vector2, source: Node, _knockout: float) -> void:
		if amount <= 0.0:
			return
		hits += 1
		get_node("/root/DamageEvents").emit_damage_dealt(amount, source, self)


func _initialize() -> void:
	await process_frame
	# Authored attack clocks are advanced explicitly; disabling contact hit-stop
	# keeps overlap probes independent of wall-clock rendering and pause timing.
	root.get_node("PauseSystem").hit_stop_enabled = false
	progression = root.get_node("ProgressionSystem") as GameProgressionSystem
	progression.reset_progression()
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.position.y = 10.0
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(2000, 20)
	floor_shape.shape = rectangle
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)
	player = PlayerScene.instantiate() as Player
	player.position.y = -30.0
	world.add_child(player)
	for step in range(120):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			break
	_expect(player.is_on_floor(), "fixture reaches floor")
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	if player.get_inventory().get_quantity(&"wooden_sword") == 0:
		player.get_inventory().add(&"wooden_sword", 1)
	_test_routing_and_art()
	await _test_real_ranges()
	_test_chaining_and_interrupts()
	_test_dummy_xp_and_saves()
	_test_independent_timing_and_mana()
	player.change_state(player.get_node("States/Idle") as PlayerState)
	world.queue_free()
	await create_timer(0.2).timeout
	if failures.is_empty():
		print("PLAYER_SWORD_COMBAT_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_routing_and_art() -> void:
	_equip_sword()
	var sword_sprite := player.get_node_or_null("SwordSprite") as Sprite2D
	_expect(sword_sprite != null, "player has a separate sword animation sprite")
	if sword_sprite == null:
		return
	_expect(sword_sprite.hframes == 6 and sword_sprite.vframes == 3, "sword sheet contains three six-pose moves")
	_expect(sword_sprite.scale == Vector2.ONE, "sword art retains native PC pixel scale")
	_expect(sword_sprite.position == Vector2(0, -72), "sword canvas retains the player's fixed feet anchor")
	var sword_tex: Texture2D = (sword_sprite.texture as CanvasTexture).diffuse_texture if sword_sprite.texture is CanvasTexture else sword_sprite.texture
	var sheet := sword_tex.get_image() if sword_tex != null else null
	_expect(sheet != null, "sword texture imports successfully")
	if sheet != null:
		_expect(sheet.get_size() == Vector2i(1152, 432), "sword texture uses 192x144 cells, not stretched player art")
		for row in range(3):
			for column in range(6):
				var cell := sheet.get_region(Rect2i(column * 192, row * 144, 192, 144))
				_expect(cell.get_used_rect().has_area(), "sword move %d pose %d is not empty" % [row + 1, column + 1])
	for index in range(3):
		var state := _start("Attack%d" % (index + 1))
		var definition := state.current_attack
		_expect(definition != null and definition.attack_id == SwordIds[index], "equipped sword routes attack %d to its own move" % (index + 1))
		if definition == null:
			continue
		_expect(definition.discipline_id == &"sword", "each sword move identifies sword mastery explicitly")
		_expect(definition.animation_name == SwordIds[index], "each sword move uses its corresponding animation")
		_expect(sword_sprite.visible and not player.combat_sprite.visible, "sword art replaces the hand attack visual")
		var animation := player.animation_player.get_animation(definition.animation_name)
		_expect(animation != null, "sword animation is registered")
		if animation == null:
			continue
		_expect(animation.track_get_key_count(0) >= 6, "sword attack has six authored poses")
		_expect(is_equal_approx(animation.track_get_key_time(0, 2), definition.startup_seconds), "sword contact pose matches damage startup")
		_expect(is_equal_approx(animation.track_get_key_time(0, 4), definition.startup_seconds + definition.active_seconds), "sword recovery pose closes damage")
		_expect(is_equal_approx(animation.length, definition.state_duration), "sword animation ends with its attack clock")
		var hand_combo := state.combo_definition
		var hand_attack := hand_combo.get_attack(index)
		_expect(definition.state_duration > hand_attack.state_duration * 1.3, "heavy sword retains a substantially slower base than fists")
		_expect(definition.startup_seconds > hand_attack.startup_seconds, "heavy sword has a deliberate windup")
		state.process(definition.startup_seconds - 0.005)
		_expect(player.attack_hitbox.active_definition == null and sword_sprite.frame % 6 == 1, "sword windup is harmless")
		state.process(0.006)
		_expect(player.attack_hitbox.active_definition == definition and sword_sprite.frame % 6 == 2, "sword hitbox opens on its contact pose")
		state.process(definition.active_seconds)
		_expect(player.attack_hitbox.active_definition == null, "sword recovery leaves no active hitbox")
	var crouching := _start("CrouchAttack")
	_expect(crouching.current_attack.discipline_id == &"unarmed", "missing sword crouch move deliberately falls back to the existing low punch")
	player.change_state(player.get_node("States/Idle") as PlayerState)
	var profile := player.player_equipment.get_equipped_profile(&"weapon")
	var original_moveset := profile.moveset
	var fallback := (player.get_node("States/Attack1") as PlayerComboAttackState).combo_definition
	profile.moveset = null
	_expect(player.get_attack_combo(fallback, &"standing") == fallback, "equipment without a moveset safely keeps hand attacks")
	profile.moveset = original_moveset
	_expect(player.get_attack_combo(fallback, &"unknown_slot") == fallback, "an unsupported moveset slot keeps its explicit fallback")


func _test_real_ranges() -> void:
	# Small real collision bodies prove different effective reach, rather than
	# merely comparing resource numbers. No manual _try_hit bypasses this test.
	for distance in [55.0, 70.0, 85.0]:
		var target := RangeProbe.new()
		target.position = player.position + Vector2(distance, -43)
		target.collision_layer = 128
		target.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = Vector2(2, 2)
		shape.shape = rectangle
		target.add_child(shape)
		world.add_child(target)
		targets.append(target)
	await physics_frame
	await process_frame
	player.player_equipment.unequip(&"weapon")
	for index in range(3):
		var fist := _start("Attack%d" % (index + 1))
		fist.process(fist.current_attack.startup_seconds + 0.001)
	_expect(_hit_counts() == [0, 0, 0], "all three unarmed moves miss targets beyond fist reach")
	_equip_sword()
	var expected: Array = [[1, 0, 0], [1, 1, 0], [1, 1, 1]]
	for index in range(3):
		_reset_hits()
		var state := _start("Attack%d" % (index + 1))
		state.process(state.current_attack.startup_seconds + 0.001)
		_expect(_hit_counts() == expected[index], "sword move %d has distinct actual reach beyond fists" % (index + 1))
		for target in targets:
			player.attack_hitbox._try_hit(target)
		# Manual callbacks on an already hit target must never double its damage.
		_expect(targets[0].hits == 1, "overlap callback cannot duplicate sword contact")
		player.attack_hitbox.cancel()
	_reset_hits()
	for target in targets:
		target.position.x = player.position.x - absf(target.position.x - player.position.x)
	await physics_frame
	await process_frame
	var left := _start("Attack3", true)
	left.process(left.current_attack.startup_seconds + 0.001)
	var sword_sprite := player.get_node("SwordSprite") as Sprite2D
	_expect(_hit_counts() == [1, 1, 1] and sword_sprite.flip_h, "left-facing sword mirrors all three reach probes with the visual")
	Input.action_press(&"right")
	player.update_direction()
	_expect(sword_sprite.flip_h, "opposite movement cannot reverse a committed sword strike")
	Input.action_release(&"right")
	player.direction = Vector2.ZERO
	player._play_damage_feedback()
	_expect(sword_sprite.material is ShaderMaterial, "damage feedback reaches the visible sword sprite")
	player._stop_damage_flash()
	player.change_state(player.get_node("States/Idle") as PlayerState)
	_expect(not sword_sprite.visible, "leaving sword combat hides the sword attack canvas")
	for target in targets:
		target.queue_free()
	targets.clear()
	await process_frame


func _test_chaining_and_interrupts() -> void:
	progression.reset_progression()
	_equip_sword()
	var state := _start("Attack1")
	state.handle_input(_event(&"attack", false))
	_expect(state.process(0.05) == null, "queued sword input cannot skip its startup")
	var next := state.process(state.current_attack.state_duration - state.current_attack.combo_window_seconds - 0.05 + 0.001)
	_expect(next == player.get_node("States/Attack2"), "slash chains into overhead during its recovery window")
	player.change_state(next)
	state = player.current_state as PlayerComboAttackState
	_expect(state.current_attack.attack_id == &"sword_overhead", "chain transition resolves the equipped second sword attack")
	state.handle_input(_event(&"attack", false))
	next = state.process(state.current_attack.state_duration - state.current_attack.combo_window_seconds + 0.001)
	_expect(next == player.get_node("States/Attack3"), "overhead chains into thrust during its recovery window")
	player.change_state(next)
	state = player.current_state as PlayerComboAttackState
	_expect(state.current_attack.attack_id == &"sword_thrust", "third combo state resolves sword thrust")
	state.process(state.current_attack.state_duration - 0.09)
	state.handle_input(_event(&"attack", false))
	_expect(state.process(0.095) == player.get_node("States/Attack1"), "late thrust input restarts the sequence after full recovery")
	state = _start("Attack1")
	state.process(state.current_attack.startup_seconds + 0.001)
	_expect(player.attack_hitbox.active_definition != null, "interrupt fixture starts with an active sword strike")
	player.player_equipment.unequip(&"weapon")
	_expect(player.attack_hitbox.active_definition == null and not (player.current_state is PlayerComboAttackState), "unequipping cancels active sword contact and attack state")
	state = _start("Attack1")
	_expect(state.current_attack.discipline_id == &"unarmed" and state.current_attack.attack_id == &"light_1", "next attack after unequip returns to ordinary melee")


func _test_dummy_xp_and_saves() -> void:
	player.change_state(player.get_node("States/Idle") as PlayerState)
	progression.reset_progression()
	var saves := root.get_node("SaveSystem")
	saves.set_value(&"dummy_practice_total_hits", 0)
	saves.set_value(&"first_combat_tutorial_phase", &"complete")
	var dummy := PracticeDummy.new()
	dummy.invulnerable = true
	dummy.swing_enabled = false
	dummy.position.x = 600.0
	world.add_child(dummy)
	var practice := load("res://scenes/instances/dummy_practice_progression.tscn").instantiate() as DummyPracticeProgression
	world.add_child(practice)
	dummy.player_struck.connect(practice._on_dummy_struck)
	_equip_sword()
	var sword := _start("Attack1").current_attack
	player.change_state(player.get_node("States/Idle") as PlayerState)
	for index in range(20):
		player.attack_hitbox.activate(sword, player, 1.0, false)
		player.attack_hitbox._try_hit(dummy)
		player.attack_hitbox._try_hit(dummy)
	_expect(progression.get_skill_xp(&"sword") == 20 and progression.get_skill_xp(&"unarmed") == 0, "twenty accepted sword strikes grant twenty sword XP and no unarmed XP")
	_expect(progression.get_global_xp() == 3 and practice.get_total_hits() == 20, "sword hits preserve the shared +1/+2 global ladder without double-paying")
	player.attack_hitbox.cancel()
	player.player_equipment.unequip(&"weapon")
	var jab := _start("Attack1").current_attack
	player.change_state(player.get_node("States/Idle") as PlayerState)
	for index in range(10):
		player.attack_hitbox.activate(jab, player, 1.0, false)
		player.attack_hitbox._try_hit(dummy)
	player.attack_hitbox.cancel()
	_expect(progression.get_skill_xp(&"sword") == 20 and progression.get_skill_xp(&"unarmed") == 10, "switching back to fists pays only the unarmed discipline")
	_expect(progression.get_global_xp() == 6 and practice.get_total_hits() == 30, "mixed disciplines share the existing thirty-hit +3 milestone once")
	_equip_sword()
	var equipment_save := player.player_equipment.get_save_data()
	var progress_save := progression.get_save_data()
	player.player_equipment.unequip(&"weapon")
	progression.reset_progression()
	player.player_equipment.apply_save_data(equipment_save)
	progression.apply_save_data(progress_save)
	_expect(_start("Attack1").current_attack.discipline_id == &"sword", "saved equipped item restores its moveset without separately saving resources")
	_expect(progression.get_skill_xp(&"sword") == 20 and progression.get_skill_xp(&"unarmed") == 10 and progression.get_global_xp() == 6, "both mastery ledgers restore without extra global rewards")
	player.player_equipment.apply_save_data({"weapon": "missing_weapon"})
	_expect(_start("Attack1").current_attack.discipline_id == &"unarmed", "missing saved weapon safely restores fallback attacks")
	player.change_state(player.get_node("States/Idle") as PlayerState)
	practice.queue_free()
	dummy.queue_free()


func _test_independent_timing_and_mana() -> void:
	progression.reset_progression()
	progression.set_skill_xp(&"unarmed", 500)
	_equip_sword()
	var state := _start("Attack1")
	_expect(is_equal_approx(state.attack_rate, 1.0), "unarmed mastery does not accelerate an inexperienced sword")
	progression.set_skill_xp(&"sword", 500)
	_expect(is_equal_approx(state.attack_rate, 1.0), "sword rank-up does not retime the active strike")
	state = _start("Attack1")
	_expect(is_equal_approx(state.attack_rate, 1.15), "rank-five sword snapshots its independent fifteen-percent rate bonus")
	var definition := state.current_attack
	state.process((definition.startup_seconds - 0.002) / state.attack_rate)
	_expect(player.attack_hitbox.active_definition == null, "accelerated sword windup remains harmless")
	state.process(0.003 / state.attack_rate)
	var sword_sprite := player.get_node("SwordSprite") as Sprite2D
	_expect(player.attack_hitbox.active_definition == definition and sword_sprite.frame % 6 == 2, "accelerated sword pose and contact retain one clock")
	state.process(definition.active_seconds / state.attack_rate)
	_expect(player.attack_hitbox.active_definition == null, "accelerated sword recovery closes damage")
	progression.unlock_magic_for_testing(true)
	for tier in [1, 2, 3]:
		state = _start("Attack1")
		player.mana_amount = player.max_mana * float(tier) / 3.0
		player.mana_2_amount = player.max_mana
		var next := state.handle_input(_event(&"attack", false))
		_expect(next == player.get_node("States/SpecialAttack%d" % tier), "equipped sword preserves charged-Z spell tier %d" % tier)
		_expect(is_zero_approx(player.mana_amount), "sword does not change release clearing charged mana")
		_expect(is_equal_approx(player.mana_2_amount, player.max_mana * (1.0 - float(tier) / 3.0)), "sword leaves spell reserve costs unchanged")


func _equip_sword() -> void:
	_expect(bool(player.player_equipment.equip(&"wooden_sword").get("success", false)), "fixture equips owned wooden sword")


func _start(state_name: String, left: bool = false) -> PlayerComboAttackState:
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.direction = Vector2.ZERO
	player.apply_facing_left(left)
	player.mana_amount = 0.0
	var state := player.get_node("States/" + state_name) as PlayerComboAttackState
	player.change_state(state)
	return state


func _event(action: StringName, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _hit_counts() -> Array[int]:
	var counts: Array[int] = []
	for target in targets:
		counts.append(target.hits)
	return counts


func _reset_hits() -> void:
	for target in targets:
		target.hits = 0


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
