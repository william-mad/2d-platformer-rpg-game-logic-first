extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
var failures: Array[String] = []
var world: Node2D
var player: Player
var wall_slide: PlayerStateWallSlide
var jump_state: PlayerStateJump
var fall_state: PlayerStateFall


func _initialize() -> void:
	await process_frame
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	_build_fixture()
	player = PlayerScene.instantiate()
	player.position = Vector2(40, -600)
	world.add_child(player)
	await process_frame
	wall_slide = player.get_node("States/WallSlide")
	jump_state = player.get_node("States/Jump")
	fall_state = player.get_node("States/Fall")
	var expected_ground_jump := _expected_ground_jump_velocity()

	# 1) Falling into a wall while pressing toward it latches a wall slide.
	Input.action_press("right")
	_expect(await _wait_for_wall_slide(), "falling into a wall while pressing toward it enters WallSlide")
	_expect(player.is_on_wall() and not player.is_on_floor(), "wall slide stays airborne against the wall")
	_expect(
		player.animation_player.assigned_animation == &"wall_slide"
		and player.movement_sprite.visible
		and player.movement_sprite.frame == 23
		and player.movement_sprite.flip_h,
		"wall slide plays its dedicated looping wall pose facing away from a right wall"
	)
	for step in range(20):
		await physics_frame
		await process_frame
		if player.current_state != wall_slide:
			break
		_expect(
			player.velocity.y > 0.0 and player.velocity.y <= wall_slide.max_slide_fall_speed + 1.0,
			"wall slide caps the downward speed at %.0f px/s" % wall_slide.max_slide_fall_speed
		)

	# 2) Moving upward releases the slide back into Fall.
	player.velocity.y = -300.0
	var released := false
	for step in range(6):
		await physics_frame
		await process_frame
		if player.current_state == fall_state:
			released = true
			break
	_expect(released, "rising away from the wall releases the slide into Fall")

	# 3) The wall jump fires with the ledge grab strength and restores gravity.
	_expect(await _wait_for_wall_slide(), "falling back onto the wall re-latches the slide")
	player.change_state(player.current_state.handle_input(_event(&"jump", true)))
	_expect(player.current_state == jump_state, "jump input from a wall slide performs the wall jump")
	_expect(
		is_equal_approx(player.velocity.y, -jump_state.ledge_jump_velocity),
		"wall jump strength matches the ledge grab jump"
	)
	_expect(
		player.velocity.y >= -expected_ground_jump,
		"wall jump is never stronger than a ground jump (%.1f vs %.1f)" % [player.velocity.y, -expected_ground_jump]
	)
	_expect(is_equal_approx(player.gravity_multiplier, 1.0), "wall jump restores normal gravity")

	# 3c) Neutral input stays attached to the wall; only steering away lets go.
	_expect(await _wait_for_wall_slide(), "falling back after the wall jump re-latches")
	Input.action_release("right")
	var stayed := true
	for step in range(60):
		await physics_frame
		await process_frame
		if player.current_state != wall_slide:
			stayed = false
			break
	_expect(stayed, "releasing all input keeps the player attached to the wall")
	_expect(
		player.velocity.y > 0.0 and player.velocity.y <= wall_slide.max_slide_fall_speed + 1.0,
		"attachment keeps the slow slide speed without held input"
	)
	Input.action_press("left")
	var detached := false
	for step in range(12):
		await physics_frame
		await process_frame
		if player.current_state == fall_state:
			detached = true
			break
	_expect(detached, "steering away from the wall detaches into Fall")
	Input.action_release("left")

	# 4) Landing at the wall base returns to grounded movement, not a slide.
	Input.action_release("right")
	var grounded := false
	for step in range(240):
		await physics_frame
		await process_frame
		if player.is_on_floor() and player.current_state is PlayerStateIdle:
			grounded = true
			break
	_expect(grounded and player.current_state != wall_slide, "sliding down to the floor lands normally")
	_expect(player.is_on_floor() and is_equal_approx(player.gravity_multiplier, 1.0), "landing leaves no wall slide gravity behind")

	# 4b) With the wall jump capability off, jump input keeps the slide.
	Input.action_press("right")
	player.position = Vector2(40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	_expect(await _wait_for_wall_slide(), "the slide latches again for the capability check")
	wall_slide.wall_jump_enabled = false
	player.change_state(player.current_state.handle_input(_event(&"jump", true)))
	_expect(player.current_state == wall_slide, "jump input without the wall jump capability keeps sliding")
	wall_slide.wall_jump_enabled = true
	Input.action_release("right")
	await _wait_for_floor()

	# 5) No latch when the player is not pressing toward the wall (wall within reach).
	Input.action_release("right")
	player.position = Vector2(74, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	var false_latch := false
	for step in range(240):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide and player.position.y < -100.0:
			false_latch = true
			break
		if player.position.y >= -1.0:
			break
	_expect(not false_latch, "falling beside a wall without pressing toward it never latches")

	# 6) Disabling the state stops all latching; falling behaviour is untouched.
	wall_slide.enabled = false
	Input.action_press("right")
	player.position = Vector2(40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	false_latch = false
	for step in range(240):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide and player.position.y < -100.0:
			false_latch = true
			break
		if player.position.y >= -1.0:
			break
	_expect(not false_latch, "a disabled wall slide never latches, even against a wall")
	wall_slide.enabled = true

	# 7) Crouch fast-fall still works from the slide, matching Fall's handling.
	player.position = Vector2(40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	_expect(await _wait_for_wall_slide(), "pressing toward the wall re-latches after re-enabling")
	player.change_state(player.current_state.handle_input(_event(&"crouch", true)))
	_expect(player.current_state == fall_state, "crouch lets go of the wall into Fall")
	_expect(
		player.gravity_multiplier > fall_state.fall_gravity_multiplier,
		"crouch from a wall slide keeps Fall's accelerated fast-fall gravity"
	)
	Input.action_release("right")
	await _wait_for_floor()

	# 8) A player scene without the WallSlide node falls and jumps exactly as before.
	var bare_player := PlayerScene.instantiate()
	bare_player.get_node("States/WallSlide").free()
	bare_player.position = Vector2(40, -600)
	world.add_child(bare_player)
	await process_frame
	var bare_fall := bare_player.get_node("States/Fall") as PlayerStateFall
	_expect(
		bare_player.get_node_or_null("States/WallSlide") == null
		and bare_fall.wall_slide == null,
		"scenes without the WallSlide node resolve the optional state to null"
	)
	Input.action_press("right")
	bare_player.change_state(bare_fall)
	var bare_latched := false
	for step in range(240):
		await physics_frame
		await process_frame
		if bare_player.current_state is PlayerStateWallSlide:
			bare_latched = true
			break
		if bare_player.position.y >= -1.0:
			break
	_expect(not bare_latched, "a player without the WallSlide node never latches and never crashes")
	await _wait_for_floor_for(bare_player)
	Input.action_release("right")

	# 1b) Falling into a left wall latches facing right (bracing back/hand on left wall).
	player.position = Vector2(-40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	Input.action_press("left")
	_expect(await _wait_for_wall_slide(), "falling into a left wall while pressing left enters WallSlide")
	_expect(
		player.animation_player.assigned_animation == &"wall_slide"
		and player.movement_sprite.visible
		and player.movement_sprite.frame == 23
		and not player.movement_sprite.flip_h,
		"wall slide against a left wall faces outward to the right"
	)
	Input.action_release("left")
	await _wait_for_floor()

	# 9) Falling into a CharacterBody2D monster/actor never latches a wall slide.
	var monster_body := CharacterBody2D.new()
	monster_body.position = Vector2(20, -340)
	monster_body.collision_layer = 1
	monster_body.add_to_group(&"monster")
	var monster_shape := CollisionShape2D.new()
	var monster_rect := RectangleShape2D.new()
	monster_rect.size = Vector2(40, 720)
	monster_shape.shape = monster_rect
	monster_body.add_child(monster_shape)
	world.add_child(monster_body)
	await physics_frame

	player.position = Vector2(-40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	Input.action_press("right")
	var monster_latched := false
	for step in range(240):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide:
			monster_latched = true
			break
		if player.is_on_floor():
			break
	Input.action_release("right")
	_expect(not monster_latched, "falling into a CharacterBody2D monster never latches WallSlide")
	monster_body.queue_free()

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("WALL_SLIDE_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _wait_for_wall_slide() -> bool:
	for step in range(240):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide:
			return true
		if player.position.y >= -1.0:
			return false
	return false


func _wait_for_floor() -> void:
	await _wait_for_floor_for(player)


func _wait_for_floor_for(target: Player) -> void:
	for step in range(400):
		await physics_frame
		await process_frame
		if target.is_on_floor():
			return
	_expect(false, "player reached the fixture floor")


func _expected_ground_jump_velocity() -> float:
	var maximum_speed := maxf(player.move_speed, 0.001)
	var speed_ratio := clampf(player.get_run_speed() / maximum_speed, 0.0, 1.0)
	return clampf(
		jump_state.maximum_jump_velocity * sqrt(speed_ratio),
		jump_state.minimum_jump_velocity,
		jump_state.maximum_jump_velocity
	)


func _build_fixture() -> void:
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 10)
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape2D.new()
	var floor_rectangle := RectangleShape2D.new()
	floor_rectangle.size = Vector2(2000, 20)
	floor_shape.shape = floor_rectangle
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)

	var wall_body := StaticBody2D.new()
	wall_body.position = Vector2(110, -340)
	wall_body.collision_layer = 1
	var wall_shape := CollisionShape2D.new()
	var wall_rectangle := RectangleShape2D.new()
	wall_rectangle.size = Vector2(40, 720)
	wall_shape.shape = wall_rectangle
	wall_body.add_child(wall_shape)
	world.add_child(wall_body)

	var left_wall_body := StaticBody2D.new()
	left_wall_body.position = Vector2(-110, -340)
	left_wall_body.collision_layer = 1
	var left_wall_shape := CollisionShape2D.new()
	left_wall_shape.shape = wall_rectangle
	left_wall_body.add_child(left_wall_shape)
	world.add_child(left_wall_body)


func _event(action: StringName, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
