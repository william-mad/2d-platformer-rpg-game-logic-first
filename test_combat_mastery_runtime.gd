extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
const Projectile := preload("res://player/scripts/special_attack_projectile.gd")

var failures: Array[String] = []
var player: Player
var progression: GameProgressionSystem
var world: Node2D


class DamageProbe:
	extends Node2D
	var accepts_damage := true
	var tags: Array[StringName] = []

	func set_last_damage_tags(value: Array[StringName]) -> void:
		tags = value.duplicate()

	func take_damage(amount: float, _position: Vector2, source: Node, _knockout: float) -> void:
		if not accepts_damage or amount <= 0.0:
			return
		var events := get_node("/root/DamageEvents")
		events.emit_damage_dealt(amount, source, self)
		# Deliberately noisy receiver: XP still only pays once per delivered strike.
		events.emit_damage_dealt(amount, source, self)


func _initialize() -> void:
	await process_frame
	root.get_node("PauseSystem").hit_stop_enabled = false
	progression = root.get_node("ProgressionSystem") as GameProgressionSystem
	progression.reset_progression()
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.position.y = 10.0
	floor_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(2000, 20)
	shape.shape = rectangle
	floor_body.add_child(shape)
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
	_test_confirmed_xp()
	_test_real_rewards()
	_test_timing_and_buffers()
	_test_notice()
	player.change_state(player.get_node("States/Idle") as PlayerState)
	world.queue_free()
	await create_timer(0.2).timeout
	if failures.is_empty():
		print("COMBAT_MASTERY_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_confirmed_xp() -> void:
	var dummy := PracticeDummy.new()
	dummy.invulnerable = true
	dummy.swing_enabled = false
	dummy.position.x = 600.0
	world.add_child(dummy)
	var jab := load("res://player/combat/attacks/light_1.tres") as AttackDefinition
	_strike(jab, dummy)
	_expect(progression.get_skill_xp(&"unarmed") == 1, "accepted dummy punch earns one mastery XP")
	player.attack_hitbox._try_hit(dummy)
	_expect(progression.get_skill_xp(&"unarmed") == 1, "repeated overlap does not pay twice")
	player.attack_hitbox.cancel()
	dummy.take_damage(1.0, Vector2.ZERO, player)
	_expect(progression.get_skill_xp(&"unarmed") == 1, "unattributed legacy damage cannot impersonate a punch")
	var tags_reader := Damage_Area.new()
	world.add_child(tags_reader)
	player.attack_hitbox.activate(jab, player, 1.0, false)
	var tags := tags_reader.get_attack_tags(player.attack_hitbox)
	_expect(tags.has(&"melee") and not tags.has(&"magic"), "shared detection layer no longer labels fists magic")
	player.attack_hitbox.cancel()
	var spell := Projectile.new()
	world.add_child(spell)
	spell.launch(Vector2(2000, -40), Vector2.RIGHT, player)
	_expect(tags_reader.get_attack_tags(spell) == [&"magic"], "actual spell retains explicit magic tag")
	spell._try_hit(dummy)
	_expect(progression.get_skill_xp(&"unarmed") == 1, "spell on dummy grants no hand-to-hand XP")
	_expect(progression.get_global_xp() == 0, "per-hit mastery never pays global XP again")
	var probe := DamageProbe.new()
	world.add_child(probe)
	_strike(jab, probe)
	_expect(progression.get_skill_xp(&"unarmed") == 2, "confirmed enemy damage pays once even with duplicate signals")
	probe.accepts_damage = false
	_strike(jab, probe)
	_expect(progression.get_skill_xp(&"unarmed") == 2, "rejected damage earns nothing")
	probe.accepts_damage = true
	var hurtbox := Damage_Area.new()
	hurtbox.hit_sound_enabled = false
	probe.add_child(hurtbox)
	_strike(jab, hurtbox)
	player.attack_hitbox._try_hit(probe)
	_expect(progression.get_skill_xp(&"unarmed") == 3, "hurtbox and body resolve to one accepted victim")
	_expect(not probe.tags.has(&"magic"), "hurtbox delivery does not contaminate kill tags")
	player.attack_hitbox.cancel()
	root.get_node("DamageEvents").emit_damage_dealt(1.0, player, probe)
	_expect(progression.get_skill_xp(&"unarmed") == 3, "later environmental damage inherits no attack context")
	var sword := CombatDisciplineDefinition.new()
	sword.id = &"sword"
	sword.rank_xp_thresholds = [0, 2, 5]
	sword.combat_xp_per_hit = 2
	progression.skill_domain_definitions["sword"] = sword
	var sword_attack := jab.duplicate() as AttackDefinition
	sword_attack.discipline_id = &"sword"
	_strike(sword_attack, probe)
	_expect(progression.get_skill_xp(&"sword") == 2 and progression.get_skill_xp(&"unarmed") == 3, "new discipline needs only its resource/id, not combat code edits")
	var lock: int = root.get_node("GameplayFlow").acquire_world_progression_lock(self, &"mastery_test")
	_strike(jab, dummy)
	_strike(jab, probe)
	_expect(progression.get_skill_xp(&"unarmed") == 3, "world lock blocks mastery even for a receiver that accepts damage")
	root.get_node("GameplayFlow").release_world_progression_lock(lock, self)
	var saved := progression.get_save_data()
	progression.reset_progression()
	progression.apply_save_data(saved)
	_expect(progression.get_skill_xp(&"unarmed") == 3 and progression.get_skill_xp(&"sword") == 2, "typed XP survives save/restore without extra rewards")
	player.attack_hitbox.cancel()
	dummy.queue_free()
	probe.queue_free()
	tags_reader.queue_free()


func _test_timing_and_buffers() -> void:
	progression.reset_progression()
	var state := _start("Attack1")
	var definition := state.current_attack
	progression.set_skill_xp(&"unarmed", 500)
	state.process(0.08)
	_expect(is_equal_approx(state.attack_rate, 1.0) and player.combat_sprite.frame == 1, "mid-strike rank change does not retime the current attack")
	state = _start("Attack1")
	_expect(is_equal_approx(state.attack_rate, 1.15), "next strike snapshots rank-five tempo")
	state.process(0.075)
	_expect(player.attack_hitbox.active_definition == null, "fast windup is still harmless before contact")
	state.process(0.005)
	_expect(player.combat_sprite.frame == 2 and player.attack_hitbox.active_definition == definition, "fast pose and hitbox open on the same clock")
	state.process(0.06)
	_expect(player.attack_hitbox.active_definition == null, "fast recovery closes contact")
	_expect(is_equal_approx(definition.state_duration, 0.36) and is_equal_approx(definition.startup_seconds, 0.09), "shared authored resources remain unchanged")
	state.process(0.08)
	state.handle_input(_event(&"attack", false))
	_expect(state.process(0.001) == player.get_node("States/Attack2"), "existing one-followup combo buffer works at increased speed")
	progression.reset_progression()
	state = _start("Attack3")
	state.process(0.39)
	state.handle_input(_event(&"attack", false))
	_expect(state.process(0.095) == player.get_node("States/Attack1"), "late finisher tap begins the next jab after full recovery")
	state = _start("Attack3")
	state.handle_input(_event(&"attack", false))
	_expect(state.process(0.49) == player.get_node("States/Idle"), "old finisher tap expires instead of queuing indefinitely")
	state = _start("Attack3")
	state.process(0.39)
	state.handle_input(_event(&"attack", false))
	state.handle_input(_event(&"attack", true))
	_expect(state.process(0.095) == player.get_node("States/Idle"), "fresh charge hold cancels a stale restart, never auto-punches")
	state = _start("Attack2")
	state.process(0.15)
	_expect(state.handle_input(_event(&"jump", true)) == null, "jump buffers without cancelling active cross")
	_expect(state.process(0.05) == player.get_node("States/Jump"), "jump executes at the cross's permitted recovery boundary")
	state = _start("Attack2")
	state.current_attack = state.current_attack.duplicate() as AttackDefinition
	state.current_attack.recovery_input_buffer_seconds = 0.0
	state.process(0.20)
	_expect(state.handle_input(_event(&"jump", true)) == player.get_node("States/Jump"), "disabling input buffering does not disable an immediate legal cancel")
	state = _start("Attack3")
	state.process(0.39)
	state.handle_input(_event(&"jump", true))
	_expect(state.process(0.095) == player.get_node("States/Jump"), "non-cancellable finisher retains late jump until full recovery")
	progression.add_global_xp(350)
	state = _start("Attack1")
	var dash := player.get_node("States/Dash") as PlayerStateDash
	dash.last_tap_time_msec = -100000
	dash.cooldown_end_msec = 0
	state.process(0.1)
	state.handle_input(_event(&"left", true))
	_expect(state.handle_input(_event(&"left", true)) == null and not player.combat_sprite.flip_h, "buffered reverse dash cannot turn an extended fist")
	_expect(state.process(0.07) == dash and player.combat_sprite.flip_h, "reverse dash executes when the damage window closes")
	state = _start("Attack1")
	player.direction = Vector2.RIGHT
	_expect(state.process(0.31) == player.get_node("States/Run"), "held movement exits only the last 60ms of harmless recovery")
	state = _start("Attack3")
	state.process(0.39)
	state.handle_input(_event(&"attack", false))
	progression.apply_save_data(progression.get_save_data())
	_expect(not state.combo_requested and state._restart_buffer == 0.0, "load clears pending inputs without replay")
	state = _start("Attack3")
	state.process(0.39)
	state.handle_input(_event(&"attack", false))
	player.change_state(player.get_node("States/Downed") as PlayerState)
	_expect(not state.combo_requested and state._restart_buffer == 0.0, "knockdown discards recovery input")
	player.is_downed = false
	# No mastery code modifies Z thresholds, reserve cost or spell selection.
	progression.unlock_magic_for_testing(true)
	for tier in [1, 2, 3]:
		state = _start("Attack1")
		player.mana_amount = player.max_mana * float(tier) / 3.0
		player.mana_2_amount = player.max_mana
		var next := state.handle_input(_event(&"attack", false))
		_expect(next == player.get_node("States/SpecialAttack%d" % tier), "charged Z still selects spell tier %d" % tier)
		_expect(is_zero_approx(player.mana_amount), "spell release still clears charged mana")
		_expect(is_equal_approx(player.mana_2_amount, player.max_mana * (1.0 - float(tier) / 3.0)), "spell reserve cost remains unchanged")


func _test_notice() -> void:
	progression.reset_progression()
	var notice := root.get_node("PlayerHud/Control/CombatMasteryNotice")
	progression.add_skill_xp(&"unarmed", 10, &"combat.confirmed_hit")
	notice._process(0.01)
	_expect(notice.visible and notice.detail.text.contains("10/50 XP"), "compact notice exposes mastery progress")
	progression.add_skill_xp(&"unarmed", 40, &"combat.confirmed_hit")
	notice._process(0.01)
	_expect(notice.heading.text.contains("rank up") and notice.detail.text.contains("attack speed"), "rank notice highlights the actual benefit")
	_expect(notice.get_combined_minimum_size().x <= 258.0, "PC notice text fits its authored width")
	progression.apply_save_data(progression.get_save_data())
	_expect(not notice.visible, "loading never replays rank-up notices")


func _test_real_rewards() -> void:
	progression.reset_progression()
	var saves := root.get_node("SaveSystem")
	saves.set_value(&"dummy_practice_total_hits", 0)
	saves.set_value(&"first_combat_tutorial_phase", &"complete")
	var dummy := PracticeDummy.new()
	dummy.invulnerable = true
	dummy.swing_enabled = false
	world.add_child(dummy)
	var practice := load("res://scenes/instances/dummy_practice_progression.tscn").instantiate() as DummyPracticeProgression
	world.add_child(practice)
	dummy.player_struck.connect(practice._on_dummy_struck)
	var jab := load("res://player/combat/attacks/light_1.tres") as AttackDefinition
	for index in range(20):
		_strike(jab, dummy)
	_expect(progression.get_skill_xp(&"unarmed") == 20 and progression.get_global_xp() == 3, "20 actual punches pay 20 mastery XP alongside unchanged +1/+2 global milestones")
	_expect(practice.get_total_hits() == 20, "legacy counter still records each actual punch once")
	player.attack_hitbox.cancel()
	var monster := Monster.new()
	monster.max_hp = 1.0
	monster.progression_kill_reward_id = &"enemy_kill.slime"
	world.add_child(monster)
	var hurtbox := Damage_Area.new()
	hurtbox.hit_sound_enabled = false
	monster.add_child(hurtbox)
	_strike(jab, hurtbox)
	_expect(monster.dead and progression.get_skill_xp(&"unarmed") == 21, "real monster confirms the killing punch")
	_expect(progression.get_global_xp() == 6 and progression.get_skill_xp(&"combat") == 5, "existing monster kill rewards still apply exactly once")
	_expect(progression.get_skill_xp(&"magic") == 0, "punch kill no longer earns the false magic bonus")
	player.attack_hitbox.cancel()
	monster.queue_free()
	practice.queue_free()
	dummy.queue_free()


func _strike(definition: AttackDefinition, target: Node) -> void:
	player.attack_hitbox.activate(definition, player, 1.0, false)
	player.attack_hitbox._try_hit(target)


func _start(state_name: String) -> PlayerComboAttackState:
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.direction = Vector2.ZERO
	player.apply_facing_left(false)
	player.mana_amount = 0.0
	var state := player.get_node("States/" + state_name) as PlayerComboAttackState
	player.change_state(state)
	return state


func _event(action: StringName, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
