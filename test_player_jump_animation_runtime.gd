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
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 10)
	floor_body.collision_layer = 1
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(2000, 20)
	collision.shape = rectangle
	floor_body.add_child(collision)
	world.add_child(floor_body)
	player = PlayerScene.instantiate()
	# PC integration: exercise animation sampling with the desktop movement profile.
	player.position = Vector2(0, -30)
	world.add_child(player)
	await _wait_for_floor()
	await create_timer(0.12).timeout
	player.set_process(false)
	player.set_physics_process(false)
	var idle := player.get_node("States/Idle") as PlayerStateIdle
	var run := player.get_node("States/Run") as PlayerStateRun
	var jump := player.get_node("States/Jump") as PlayerStateJump
	var fall := player.get_node("States/Fall") as PlayerStateFall
	var stand_shape := player.colider_stand.shape
	var stand_position := player.colider_stand.position
	player.change_state(idle)
	player.apply_facing_left(true)
	player.change_state(jump)
	_expect(is_equal_approx(player.velocity.y, -jump.active_jump_velocity), "windup does not delay the existing jump impulse")
	_expect(player.movement_sprite.frame == 12 and player.movement_sprite.visible, "jump entry immediately applies its single windup frame")
	_expect(player.movement_sprite.flip_h and player.get_active_visual_sprite() == player.movement_sprite, "air poses mirror and participate in visual effects")
	var launch_speed := jump.active_jump_velocity
	for sample in [[-1.0, 12], [-0.8, 12], [-0.45, 13], [-0.1, 13], [0.0, 14]]:
		player.velocity.y = launch_speed * float(sample[0])
		jump.set_jump_frame()
		_expect(player.movement_sprite.frame == int(sample[1]), "rising pose follows the existing velocity mapping: %s" % sample[0])
	player.velocity.y = -launch_speed * 0.8
	jump.set_jump_frame()
	var held_position := player.animation_player.current_animation_position
	for sample in range(20):
		player.velocity.y += 0.1
		jump.set_jump_frame()
	_expect(player.animation_player.current_animation_position == held_position and player.movement_sprite.frame == 12, "unchanged poses skip repeated AnimationPlayer evaluations")
	player.velocity.y = -launch_speed
	jump.handle_input(_event(&"jump", false))
	_expect(is_equal_approx(player.velocity.y, -launch_speed * 0.5), "releasing jump still cuts vertical velocity in half")
	player.change_state(fall)
	_expect(player.movement_sprite.frame == 13, "entering Fall while still rising retains an upward pose")
	for sample in [[0.0, 15], [200.0, 15], [400.0, 16], [700.0, 17], [1000.0, 17], [2000.0, 17]]:
		player.velocity.y = float(sample[0])
		fall.set_jump_frame()
		_expect(player.movement_sprite.frame == int(sample[1]), "falling pose follows velocity without an airborne landing: %s" % sample[0])
	fall.handle_input(_event(&"crouch", true))
	_expect(is_equal_approx(player.gravity_multiplier, fall.fall_gravity_multiplier), "pressing down while falling does not accelerate gravity")
	fall.handle_input(_event(&"crouch", false))
	_expect(is_equal_approx(player.gravity_multiplier, fall.fall_gravity_multiplier), "releasing down keeps the authored fall gravity multiplier")
	player.change_state(run)
	player.change_state(fall)
	_expect(fall.handle_input(_event(&"jump", true)) == jump, "running off an edge still permits a coyote jump")
	player.change_state(player.get_node("States/LedgeGrab") as PlayerState)
	player.change_state(jump)
	_expect(is_equal_approx(player.velocity.y, -jump.ledge_jump_velocity), "ledge jumps keep their original PC launch strength")
	player._play_damage_feedback()
	_expect(player.movement_sprite.material is ShaderMaterial, "damage flashes reach airborne poses")
	player._stop_damage_flash()
	_expect(player.colider_stand.shape == stand_shape and player.colider_stand.position == stand_position, "pose compression leaves the collision body unchanged")

	# Real floor contact returns directly to grounded locomotion.
	player.position = Vector2(0, -65)
	player.velocity = Vector2(0, 200)
	player.change_state(fall)
	player.set_process(true)
	player.set_physics_process(true)
	await _wait_for_floor()
	_expect(not (player.animation_player.current_animation in [&"jump", &"fall"]), "floor contact immediately leaves air animations")
	_expect(player.movement_sprite.visible or player.idle_sprite.visible, "floor contact immediately shows grounded locomotion")
	player.set_process(false)
	player.set_physics_process(false)
	player.direction = Vector2.RIGHT
	player.change_state(run)
	run.physics_update_before_move(1.0 / 60.0)
	_expect(is_equal_approx(player.velocity.x, player.get_run_speed()) and player.movement_sprite.frame in [6, 7, 8, 9, 10, 11], "horizontal movement resumes immediately after landing")
	player.change_state(player.current_state.handle_input(_event(&"jump", true)))
	_expect(player.current_state == jump and player.velocity.y < 0.0, "another jump starts immediately after landing")
	_expect(player.movement_sprite.frame == 12, "the new jump immediately starts at its first pose")

	# Complete a real jump with the normal player process/physics loop.
	player.set_process(true)
	player.set_physics_process(true)
	await physics_frame
	await process_frame
	_expect(not player.is_on_floor(), "jump leaves the floor on the first movement step")
	var saw_rising := false
	var saw_falling := false
	for step in range(180):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			break
		saw_rising = saw_rising or (player.velocity.y < 0.0 and player.movement_sprite.frame in [12, 13, 14])
		saw_falling = saw_falling or (player.velocity.y >= 0.0 and player.movement_sprite.frame in [15, 16, 17])
		_expect(player.movement_sprite.frame >= 12 and player.movement_sprite.frame <= 17, "air poses remain within row 2 jump frames (12..17)")
	_expect(player.is_on_floor() and saw_rising and saw_falling, "normal jump traverses rising, falling and floor contact")
	_expect(player.idle_sprite.visible or (player.movement_sprite.visible and player.movement_sprite.frame <= 11), "real jump lands directly into grounded locomotion")

	player.set_process(false)
	player.set_physics_process(false)
	player.change_state(player.get_node("States/Attack1") as PlayerState)
	_expect(not player.movement_sprite.visible and player.combat_sprite.visible, "a punch uses the combat pose")
	player.change_state(idle)
	player.change_state(player.get_node("States/SpecialAttack1") as PlayerState)
	_expect(not player.movement_sprite.visible and player.special1_sprite.visible, "spell casting keeps its separate pose")
	player.change_state(player.get_node("States/Hidden") as PlayerState)
	_expect(not player.movement_sprite.visible and not player.special1_sprite.visible, "hiding also hides the movement and cast sprites")
	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("PLAYER_JUMP_ANIMATION_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _wait_for_floor() -> void:
	# Wait at least one movement step, even when move_and_slide's old floor flag
	# still refers to the position before a test teleport.
	for step in range(180):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			return
	_expect(false, "player reached the fixture floor")


func _event(action: StringName, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
