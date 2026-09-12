extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
var failures: Array[String] = []
var world: Node2D
var player: Player


func _initialize() -> void:
	await process_frame
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	_add_platform(Vector2(0, 10), Vector2(1000, 20))
	_add_platform(Vector2(1800, -70), Vector2(160, 20))
	player = PlayerScene.instantiate()
	# PC integration: validate poses with desktop physics and the rope enabled.
	player.position = Vector2(0, -20)
	world.add_child(player)
	for step in range(90):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			break
	await create_timer(0.12).timeout
	player.set_process(false)
	player.set_physics_process(false)
	var idle := player.get_node("States/Idle") as PlayerState
	var crouch := player.get_node("States/Crouch") as PlayerState
	var low_attack := player.get_node("States/CrouchAttack") as PlayerState
	var roll := player.get_node("States/Roll") as PlayerStateRoll
	var ledge := player.get_node("States/LedgeGrab") as PlayerState
	var jump := player.get_node("States/Jump") as PlayerStateJump
	var fall := player.get_node("States/Fall") as PlayerState
	player.change_state(idle)
	player.change_state(crouch)
	_expect(player.stance_sprite.visible and player.stance_sprite.frame == 0, "crouch entry applies its first pose immediately")
	_expect(player.colider_stand.disabled and not player.colider_crouch.disabled, "crouch keeps its existing collision switch")
	await create_timer(0.20).timeout
	_expect(player.animation_player.current_animation == &"crouch_hold" and player.stance_sprite.frame == 2, "lowering settles into the breathing loop")
	player.change_state(low_attack)
	player.change_state(crouch)
	_expect(player.stance_sprite.frame == 2, "a low punch returns directly to the held crouch")
	_expect(not player.combat_sprite.visible and not player.sprite_2d.visible, "crouch has no overlapping placeholder or combat sprite")
	player.apply_facing_left(true)
	_expect(player.stance_sprite.flip_h, "crouch mirrors with facing")
	player._play_damage_feedback()
	_expect(player.stance_sprite.material is ShaderMaterial, "stance poses receive damage flashes")
	player._stop_damage_flash()
	var old_layer := player.collision_layer
	player.change_state(roll)
	_expect(player.get_active_visual_sprite() == player.stance_sprite, "roll uses the crouched pose")
	var sprite_origin := player.stance_sprite.position + player.stance_sprite.offset
	_expect(sprite_origin == Vector2(0, -50), "moving the roll pivot preserves the starting pixel position")
	roll.process(roll.roll_duration * 0.5)
	_expect(not is_zero_approx(player.stance_sprite.rotation), "roll rotates the crouched body")
	player.change_state(idle)
	_expect(player.stance_sprite.rotation == 0 and player.stance_sprite.position == Vector2(0, -50) and player.stance_sprite.offset == Vector2.ZERO, "roll restores the shared stance sprite transform")
	_expect(player.collision_layer == old_layer and not player.colider_stand.disabled, "roll and crouch restore normal collision")

	# Catch the same real platform from both sides using the existing detectors.
	for facing_left in [false, true]:
		player.position = Vector2(1897 if facing_left else 1703, -30)
		player.velocity = Vector2(0, 100)
		player.apply_facing_left(facing_left)
		player.direction = Vector2.ZERO
		player.change_state(fall)
		player.set_process(true)
		player.set_physics_process(true)
		for step in range(90):
			await physics_frame
			await process_frame
			if player.current_state == ledge:
				break
		_expect(player.current_state == ledge, "real ledge contact enters grab, facing left: %s" % facing_left)
		if player.current_state != ledge:
			continue
		_expect(player.stance_sprite.visible and not player.air_sprite.visible and not player.air_sprite.is_landing(), "catch replaces the air pose without a ground landing flash")
		var catch_position := player.position
		var away: StringName = &"right" if facing_left else &"left"
		Input.action_press(away)
		await create_timer(0.32).timeout
		Input.action_release(away)
		_expect(player.current_state == ledge and player.position.distance_to(catch_position) < 0.2, "opposite input cannot rotate the detector away from its support")
		_expect(player.stance_sprite.flip_h == facing_left and player.animation_player.current_animation == &"ledge_hold", "hanging settles and keeps facing the ledge")
		# Cell row 36 is local y=-64; hands stay on the platform's y=-80 top.
		_expect(absf(player.position.y - 64.0 + 80.0) < 1.0, "authored grip height matches the actual collision ledge")
		player.set_process(false)
		player.set_physics_process(false)
		player.change_state(ledge.handle_input(_event(&"jump")))
		_expect(player.current_state == jump and player.air_sprite.frame == 0 and not player.stance_sprite.visible, "jumping from a ledge immediately restores windup")
		_expect(is_equal_approx(player.velocity.y, -jump.ledge_jump_velocity), "PC ledge jump strength remains unchanged")
		player.change_state(ledge)
		var before_drop := player.position.y
		player.change_state(ledge.handle_input(_event(&"crouch")))
		_expect(player.current_state == fall and is_equal_approx(player.position.y, before_drop + 4.0), "crouch still releases the ledge with the existing drop offset")
	player.change_state(player.get_node("States/Hidden") as PlayerState)
	_expect(not player.stance_sprite.visible and not player.air_sprite.visible, "hiding suppresses the new poses")
	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("PLAYER_STANCE_ANIMATION_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _add_platform(position: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = position
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	world.add_child(body)


func _event(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
