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
	_expect(player.air_sprite.frame == 0 and player.air_sprite.visible, "jump entry immediately applies its single windup frame")
	_expect(player.air_sprite.flip_h and player.get_active_visual_sprite() == player.air_sprite, "air poses mirror and participate in visual effects")
	var launch_speed := jump.active_jump_velocity
	for sample in [[-1.0, 0], [-0.8, 1], [-0.45, 2], [-0.1, 3], [0.0, 4]]:
		player.velocity.y = launch_speed * float(sample[0])
		jump.set_jump_frame()
		_expect(player.air_sprite.frame == int(sample[1]), "rising pose follows the existing velocity mapping: %s" % sample[0])
	player.velocity.y = -launch_speed * 0.8
	jump.set_jump_frame()
	var held_position := player.animation_player.current_animation_position
	for sample in range(20):
		player.velocity.y += 0.1
		jump.set_jump_frame()
	_expect(player.animation_player.current_animation_position == held_position and player.air_sprite.frame == 1, "unchanged poses skip repeated AnimationPlayer evaluations")
	player.velocity.y = -launch_speed
	jump.handle_input(_event(&"jump", false))
	_expect(is_equal_approx(player.velocity.y, -launch_speed * 0.5), "releasing jump still cuts vertical velocity in half")
	player.change_state(fall)
	_expect(player.air_sprite.frame in [1, 2, 3], "entering Fall while still rising retains an upward pose")
	for sample in [[0.0, 4], [200.0, 4], [400.0, 5], [700.0, 6], [1000.0, 6], [2000.0, 6]]:
		player.velocity.y = float(sample[0])
		fall.set_jump_frame()
		_expect(player.air_sprite.frame == int(sample[1]), "falling pose follows velocity without an airborne landing: %s" % sample[0])
	fall.handle_input(_event(&"crouch", true))
	_expect(player.gravity_multiplier > fall.fall_gravity_multiplier, "fast-fall input keeps accelerated gravity")
	fall.handle_input(_event(&"crouch", false))
	_expect(is_equal_approx(player.gravity_multiplier, fall.fall_gravity_multiplier), "releasing fast-fall restores the authored multiplier")
	player.change_state(run)
	player.change_state(fall)
	_expect(fall.handle_input(_event(&"jump", true)) == jump, "running off an edge still permits a coyote jump")
	player.change_state(player.get_node("States/LedgeGrab") as PlayerState)
	player.change_state(jump)
	_expect(is_equal_approx(player.velocity.y, -jump.ledge_jump_velocity), "ledge jumps keep their original PC launch strength")
	player._play_damage_feedback()
	_expect(player.air_sprite.material is ShaderMaterial, "damage flashes reach airborne poses")
	player._stop_damage_flash()
	_expect(player.colider_stand.shape == stand_shape and player.colider_stand.position == stand_position, "pose compression leaves the collision body unchanged")

	# Real floor contact triggers landing; a mere velocity threshold never does.
	player.position = Vector2(0, -65)
	player.velocity = Vector2(0, 200)
	player.change_state(fall)
	player.set_process(true)
	player.set_physics_process(true)
	await _wait_for_floor()
	_expect(player.air_sprite.is_landing() and player.air_sprite.frame == 7, "actual floor contact shows the landing pose")
	_expect(player.air_sprite.visible and not player.idle_sprite.visible, "landing has one visible player sprite")
	player.set_process(false)
	player.set_physics_process(false)
	player.direction = Vector2.RIGHT
	player.change_state(run)
	run.physics_update_before_move(1.0 / 60.0)
	_expect(is_equal_approx(player.velocity.x, player.get_run_speed()) and player.air_sprite.is_landing(), "horizontal movement stays available during the landing pose")
	player.change_state(player.current_state.handle_input(_event(&"jump", true)))
	_expect(player.current_state == jump and player.velocity.y < 0.0, "another jump starts immediately during landing")
	_expect(not player.air_sprite.is_landing() and player.air_sprite.frame == 0, "the new jump replaces the landing pose immediately")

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
		saw_rising = saw_rising or (player.velocity.y < 0.0 and player.air_sprite.frame in [1, 2, 3])
		saw_falling = saw_falling or (player.velocity.y >= 0.0 and player.air_sprite.frame in [4, 5, 6])
		_expect(player.air_sprite.frame != 7, "landing never appears during a real flight")
	_expect(player.is_on_floor() and saw_rising and saw_falling, "normal jump traverses rising, falling and floor contact")
	_expect(player.air_sprite.is_landing(), "real jump landing shows the contact pose")
	await create_timer(0.12).timeout
	_expect(not player.air_sprite.is_landing() and player.idle_sprite.visible and not player.air_sprite.visible, "landing expires back to the current locomotion animation")
	_expect(not player.air_sprite.is_processing(), "the landing helper has no idle per-frame work")

	player.set_process(false)
	player.set_physics_process(false)
	player.air_sprite.show_landing()
	player._sync_player_animation_visual(player.animation_player.current_animation)
	player.change_state(player.get_node("States/Attack1") as PlayerState)
	_expect(not player.air_sprite.is_landing() and not player.air_sprite.visible and player.combat_sprite.visible, "a punch immediately replaces landing")
	player.change_state(idle)
	player.air_sprite.show_landing()
	player.change_state(player.get_node("States/SpecialAttack1") as PlayerState)
	_expect(not player.air_sprite.visible and player.cast_sprite.visible, "spell casting keeps its separate pose")
	player.change_state(player.get_node("States/Hidden") as PlayerState)
	_expect(not player.air_sprite.visible and not player.cast_sprite.visible, "hiding also hides the air sprite")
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
