extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
const ImpactScript := preload("res://player/scripts/punch_impact.gd")

var failures: Array[String] = []
var contacts: int = 0
var player: Player


class DamageProbe:
	extends StaticBody2D
	var hits: int = 0
	var total_damage: float = 0.0
	var last_source: Node
	var last_knockout: float

	func take_damage(amount: float, _position: Vector2, source: Node, knockout: float) -> void:
		hits += 1
		total_damage += amount
		last_source = source
		last_knockout = knockout


func _initialize() -> void:
	await process_frame
	# This suite advances the attack clock by hand. Real-time pause/input behavior
	# is exercised separately in test_player_hit_stop_runtime.gd.
	var pause_system := root.get_node("PauseSystem")
	var previous_hit_stop_enabled: bool = pause_system.hit_stop_enabled
	pause_system.hit_stop_enabled = false
	player = PlayerScene.instantiate() as Player
	root.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.attack_hitbox.contact_registered.connect(func(_victim: Node, _point: Vector2) -> void: contacts += 1)
	var target := DamageProbe.new()
	target.position = Vector2(35, -35)
	target.collision_layer = 128
	target.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(14, 52)
	shape.shape = rectangle
	target.add_child(shape)
	# A second hurtbox on the same actor must not double its damage.
	var hurtbox := Damage_Area.new()
	hurtbox.collision_layer = 128
	hurtbox.collision_mask = 0
	hurtbox.hit_sound_enabled = false
	var hurt_shape := CollisionShape2D.new()
	hurt_shape.shape = rectangle
	hurtbox.add_child(hurt_shape)
	target.add_child(hurtbox)
	root.add_child(target)
	await physics_frame
	await process_frame

	var jab := _start("Attack1")
	_expect(target.hits == 0 and contacts == 0, "startup has no damage or contact effect")
	jab.process(0.08)
	_expect(target.hits == 0 and player.combat_sprite.frame == 1, "windup stays harmless while the fist travels")
	jab.process(0.02)
	_expect(target.hits == 1 and contacts == 1, "contact catches a pre-existing overlap exactly once")
	_expect(player.combat_sprite.frame == 2, "damage starts on the extended-fist frame")
	_expect(target.last_source == player and is_equal_approx(target.last_knockout, 25.0), "source and knockout survive the timing change")
	_expect(_impact_count() == 1, "one contact produces one separate spark")
	player.attack_hitbox._try_hit(hurtbox)
	_expect(target.hits == 1, "body and hurtbox cannot double-hit the same victim")
	jab.process(0.07)
	player.attack_hitbox._try_hit(hurtbox)
	_expect(target.hits == 1 and player.attack_hitbox.active_definition == null, "recovery and stale overlap callbacks cannot deal damage")
	var release := InputEventAction.new()
	release.action = &"attack"
	release.pressed = false
	jab.handle_input(release)
	var next := jab.process(0.06)
	_expect(next == player.get_node("States/Attack2") and jab.attack_timer > 0.0, "buffered tap chains during recovery before full expiry")
	player.change_state(next)
	var cross := player.current_state as PlayerComboAttackState
	cross.handle_input(release)
	_expect(cross.process(0.05) == null, "a buffered tap cannot skip the next windup")
	_expect(cross.process(0.22) == player.get_node("States/Attack3"), "a tap during windup is kept until the next valid combo window")
	_expect(target.hits == 2, "a slow frame spanning the cross contact still hits once")

	var before_cancel := target.hits
	_start("Attack1")
	player.change_state(player.get_node("States/Idle") as PlayerState)
	await create_timer(0.12).timeout
	_expect(target.hits == before_cancel and player.attack_hitbox.active_definition == null, "interrupting windup cannot leave a delayed strike")

	# Reverse movement during a punch must not flip the sprite away from its hitbox.
	jab = _start("Attack1")
	Input.action_press(&"left")
	player.update_direction()
	_expect(not player.combat_sprite.flip_h and player.direction.x < 0.0, "facing stays committed while reverse input is retained")
	jab.physics_process(0.016)
	_expect(is_zero_approx(player.velocity.x), "reverse input plants the feet instead of sliding backward")
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.update_direction()
	_expect(player.idle_sprite.flip_h, "held reverse input turns the player after recovery")
	Input.action_release(&"left")
	player.direction = Vector2.ZERO

	# A left-facing miss produces no impact; a moved target can then be struck left.
	var before_miss := contacts
	jab = _start("Attack1", true)
	jab.process(0.1)
	_expect(contacts == before_miss, "swinging away from a target has no contact effect")
	player.change_state(player.get_node("States/Idle") as PlayerState)
	target.position.x = -35
	await physics_frame
	await process_frame
	jab = _start("Attack1", true)
	jab.process(0.1)
	_expect(contacts == before_miss + 1 and player.combat_sprite.flip_h, "left punch mirrors its hitbox with the art")
	player.get_inventory().add(&"wooden_sword", 1)
	var equipped: Dictionary = player.player_equipment.equip(&"wooden_sword")
	_expect(bool(equipped.get("success", false)), "existing melee equipment can be equipped")
	var before_equipped := target.total_damage
	jab = _start("Attack1", true)
	jab.process(jab.current_attack.startup_seconds + 0.001)
	_expect(jab.current_attack.attack_id == &"sword_slash", "equipped sword now selects its authored moveset")
	_expect(is_equal_approx(target.total_damage - before_equipped, 2.25), "timed sword contact preserves the equipped melee multiplier")
	_expect(is_equal_approx(target.last_knockout, 20.0), "equipment does not change the sword's authored knockout damage")
	player.player_equipment.unequip(&"weapon")

	# Unequipped hand attacks still retain all original timings and six poses.
	for state_name in ["Attack1", "Attack2", "Attack3", "CrouchAttack"]:
		var state := _start(state_name, true)
		var definition := state.current_attack
		var animation := player.animation_player.get_animation(definition.animation_name)
		_expect(animation.track_get_key_count(0) >= 6, state_name + " has six poses")
		_expect(is_equal_approx(animation.track_get_key_time(0, 2), definition.startup_seconds), state_name + " contact matches startup")
		_expect(is_equal_approx(animation.track_get_key_time(0, 4), definition.startup_seconds + definition.active_seconds), state_name + " recovery closes damage")
		_expect(is_equal_approx(animation.length, definition.state_duration), state_name + " animation and state finish together")
	_expect(player.colider_stand.disabled and not player.colider_crouch.disabled, "low punch retains the crouched collision stance")
	player._play_damage_feedback()
	_expect(player.combat_sprite.material is ShaderMaterial, "being hit while punching still flashes the active sprite")
	player._stop_damage_flash()
	player.change_state(player.get_node("States/Idle") as PlayerState)
	_expect(not player.colider_stand.disabled and player.colider_crouch.disabled, "leaving a low punch restores standing collision")

	player.queue_free()
	target.queue_free()
	await create_timer(0.15).timeout
	_expect(_impact_count() == 0, "contact effects clean up after their four frames")
	pause_system.hit_stop_enabled = previous_hit_stop_enabled
	if failures.is_empty():
		print("PLAYER_HAND_ATTACKS_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _start(state_name: String, left: bool = false) -> PlayerComboAttackState:
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.direction = Vector2.ZERO
	player.apply_facing_left(left)
	var state := player.get_node("States/" + state_name) as PlayerComboAttackState
	player.change_state(state)
	return state


func _impact_count() -> int:
	var count := 0
	for child in root.get_children():
		if child.get_script() == ImpactScript:
			count += 1
	return count


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
