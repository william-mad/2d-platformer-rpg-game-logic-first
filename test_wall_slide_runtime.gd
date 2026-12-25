extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
var failures: Array[String] = []
var world: Node2D
var player: Player
var wall_slide: PlayerStateWallSlide
var jump_state: PlayerStateJump
var fall_state: PlayerStateFall
var ledge_grab_state: PlayerStateLedgeGrab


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
	ledge_grab_state = player.get_node("States/LedgeGrab")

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

	# 3) Wall jump applies compulsory forward acceleration away from the wall even while holding back toward it.
	_expect(await _wait_for_wall_slide(), "falling back onto the wall re-latches the slide")
	var grabbed_wall_side := wall_slide.wall_side
	var expected_launch_dir := -grabbed_wall_side
	var expected_launch_vx := expected_launch_dir * maxf(jump_state.wall_jump_horizontal_speed, player.get_run_speed() * 1.15)
	var wall_jump_start_x := player.position.x
	player.change_state(player.current_state.handle_input(_event(&"jump", true)))
	_expect(player.current_state == jump_state, "jump input from a wall slide performs the wall jump")
	_expect(
		is_equal_approx(player.velocity.y, -jump_state.wall_jump_vertical_velocity),
		"wall jump uses its dedicated vertical launch velocity (%.1f vs %.1f)" % [player.velocity.y, -jump_state.wall_jump_vertical_velocity]
	)
	_expect(
		player.velocity.x * expected_launch_dir > 0.0 and absf(player.velocity.x) >= absf(expected_launch_vx) - 0.5,
		"wall jump immediately pushes away from the wall (vx=%.1f, expected=%.1f)" % [player.velocity.x, expected_launch_vx]
	)
	_expect(
		player.sprite_2d.flip_h == (expected_launch_dir < 0.0),
		"wall jump flips facing away from the grabbed wall"
	)
	_expect(wall_slide.is_relatch_on_cooldown(), "wall jump starts a short wall re-latch cooldown")
	_expect(is_equal_approx(player.gravity_multiplier, 1.0), "wall jump restores normal gravity")

	# Holding right (back toward the right wall) must not cancel or reverse the launch during the lock window.
	var lock_steps := maxi(int(floor((jump_state.wall_jump_control_lock_time - 0.02) * 60.0)), 4)
	var stayed_pushed_away := true
	var kept_away_facing := true
	for step in range(lock_steps):
		await physics_frame
		await process_frame
		if player.velocity.x * expected_launch_dir <= 0.0:
			stayed_pushed_away = false
		if player.sprite_2d.flip_h != (expected_launch_dir < 0.0):
			kept_away_facing = false
	_expect(stayed_pushed_away, "compulsory wall-jump lock keeps velocity moving away from the wall even while holding toward it")
	_expect(kept_away_facing, "compulsory wall-jump lock keeps facing away from the wall while holding toward it")
	_expect(
		(player.position.x - wall_jump_start_x) * expected_launch_dir > 30.0,
		"compulsory wall-jump lock carries the player clearly away from the wall"
	)

	# 3b) Early transition into Fall (e.g. short-hop / apex) hands off remaining wall-jump lock cleanly.
	player.position = Vector2(40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	_expect(await _wait_for_wall_slide(), "re-latching for short-hop wall-jump handoff test")
	var handoff_dir := -wall_slide.wall_side
	player.change_state(player.current_state.handle_input(_event(&"jump", true)))
	await physics_frame
	await process_frame
	player.velocity.y = 20.0
	await physics_frame
	await process_frame
	_expect(player.current_state == fall_state, "early downward velocity after wall jump transitions to Fall")
	_expect(
		player.is_wall_jump_control_locked() and player.velocity.x * handoff_dir > 0.0,
		"early transition from wall jump to Fall preserves compulsory away-from-wall velocity"
	)

	# 3c) Neutral input stays attached to the wall; only steering away lets go.
	player.position = Vector2(40, -600)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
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

	# 10) Falling into a one-way platform edge never latches a wall slide.
	var one_way_body := StaticBody2D.new()
	one_way_body.position = Vector2(20, -340)
	one_way_body.collision_layer = 1
	one_way_body.add_to_group(&"one_way_platform")
	var one_way_shape := CollisionShape2D.new()
	var one_way_rect := RectangleShape2D.new()
	one_way_rect.size = Vector2(40, 240)
	one_way_shape.shape = one_way_rect
	one_way_shape.one_way_collision = true
	one_way_body.add_child(one_way_shape)
	world.add_child(one_way_body)
	await physics_frame

	player.position = Vector2(-40, -520)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	Input.action_press("right")
	var one_way_latched := false
	for step in range(180):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide:
			one_way_latched = true
			break
		if player.is_on_floor():
			break
	Input.action_release("right")
	_expect(not one_way_latched, "falling into a one-way platform never latches WallSlide")
	one_way_body.queue_free()
	await physics_frame

	# 11) Partial corner / short ledge contact never enters WallSlide, and sliding past a wall's bottom detaches.
	await _test_partial_wall_contact_and_bottom_detach()

	# 12) Terrain-only filter blocks monsters/actors/dummies/clones from arming or entering LedgeGrab and WallSlide,
	# while genuine terrain ledges grab normally and exit to Fall when removed.
	await _test_ledge_grab_surface_filter_and_consistency()

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("WALL_SLIDE_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_partial_wall_contact_and_bottom_detach() -> void:
	# 11a) Short platform edge (24px tall < 62px standing capsule) must never latch WallSlide.
	var short_platform := StaticBody2D.new()
	short_platform.position = Vector2(360, -320)
	short_platform.collision_layer = 1
	var short_shape := CollisionShape2D.new()
	var short_rect := RectangleShape2D.new()
	short_rect.size = Vector2(80, 24)
	short_shape.shape = short_rect
	short_platform.add_child(short_shape)
	world.add_child(short_platform)
	await physics_frame

	player.position = Vector2(305, -370)
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	Input.action_press("right")
	var latched_short_platform := false
	for step in range(90):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide:
			latched_short_platform = true
			break
		if player.is_on_floor():
			break
	Input.action_release("right")
	_expect(not latched_short_platform, "grazing a short platform corner never latches WallSlide")
	short_platform.queue_free()
	await physics_frame

	# 11b) Bottom of hitbox grazing a tall wall's top edge while upper hitbox is in open air does NOT enter WallSlide.
	var tall_step := StaticBody2D.new()
	tall_step.position = Vector2(540, -140)
	tall_step.collision_layer = 1
	var tall_step_shape := CollisionShape2D.new()
	var tall_step_rect := RectangleShape2D.new()
	tall_step_rect.size = Vector2(60, 280) # top at y=-280, left face at x=510
	tall_step_shape.shape = tall_step_rect
	tall_step.add_child(tall_step_shape)
	world.add_child(tall_step)
	await physics_frame

	player.position = Vector2(498, -268) # bottom 12px overlaps [-280..0], upper 50px is in open air above -280
	player.velocity = Vector2(60.0, 40.0)
	player.change_state(fall_state)
	Input.action_press("right")
	await physics_frame
	await process_frame
	_expect(
		not wall_slide._has_full_hitbox_wall_contact(1.0) and player.current_state != wall_slide,
		"feet grazing top corner of a wall while upper body is in open air does not enter WallSlide"
	)
	Input.action_release("right")
	tall_step.queue_free()
	await physics_frame

	# 11c) Hanging wall: full hitbox attaches, then immediately detaches into Fall when bottom clears the wall end.
	var hanging_wall := StaticBody2D.new()
	hanging_wall.position = Vector2(660, -340)
	hanging_wall.collision_layer = 1
	var hanging_shape := CollisionShape2D.new()
	var hanging_rect := RectangleShape2D.new()
	hanging_rect.size = Vector2(40, 140) # top at -410, bottom at -270, left face at x=640
	hanging_shape.shape = hanging_rect
	hanging_wall.add_child(hanging_shape)
	world.add_child(hanging_wall)
	await physics_frame

	player.position = Vector2(618, -330) # top=-392, bottom=-330 -> fully inside [-410..-270]
	player.velocity = Vector2.ZERO
	player.change_state(fall_state)
	Input.action_press("right")
	var latched_hanging := false
	for step in range(45):
		await physics_frame
		await process_frame
		if player.current_state == wall_slide:
			latched_hanging = true
			break
	_expect(latched_hanging, "full-height contact on a hanging wall enters WallSlide")

	var detached_after_wall_end := false
	var detach_y := 0.0
	for step in range(180):
		await physics_frame
		await process_frame
		if player.current_state == fall_state:
			detached_after_wall_end = true
			detach_y = player.position.y
			break
		if player.is_on_floor():
			break
	Input.action_release("right")
	_expect(
		detached_after_wall_end and detach_y < -150.0,
		"sliding past the bottom of a hanging wall detaches into Fall immediately (detached=%s, y=%.1f)" % [str(detached_after_wall_end), detach_y]
	)
	hanging_wall.queue_free()
	await physics_frame


func _test_ledge_grab_surface_filter_and_consistency() -> void:
	# 12a) Direct surface filter checks across forbidden types/groups.
	_expect(not player.is_valid_climb_surface_collider(null), "null collider is rejected by climb surface filter")
	var dummy_char := CharacterBody2D.new()
	world.add_child(dummy_char)
	_expect(not player.is_valid_climb_surface_collider(dummy_char), "CharacterBody2D without groups is rejected by climb surface filter")
	dummy_char.queue_free()

	for group_name: StringName in [
		&"monster",
		&"monsters",
		&"enemy",
		&"enemies",
		&"npc",
		&"player",
		&"player_clone",
		&"attack_target",
		&"training_dummy",
	]:
		var forbidden_body := StaticBody2D.new()
		forbidden_body.add_to_group(group_name)
		world.add_child(forbidden_body)
		_expect(
			not player.is_valid_climb_surface_collider(forbidden_body),
			"group '%s' is rejected by climb surface filter" % String(group_name)
		)
		forbidden_body.queue_free()

	var dummy_parent := Node2D.new()
	dummy_parent.add_to_group(&"training_dummy")
	var dummy_child_body := StaticBody2D.new()
	dummy_parent.add_child(dummy_child_body)
	world.add_child(dummy_parent)
	_expect(
		not player.is_valid_climb_surface_collider(dummy_child_body),
		"child body under a training_dummy node is rejected by climb surface filter"
	)
	dummy_parent.queue_free()

	var valid_terrain := StaticBody2D.new()
	world.add_child(valid_terrain)
	_expect(player.is_valid_climb_surface_collider(valid_terrain), "plain terrain StaticBody2D passes climb surface filter")
	valid_terrain.queue_free()
	await physics_frame

	# 12b) CharacterBody2D enemy right under ledgedetec (layer 1 + layer 3) never arms ledgegrabcolider or enters LedgeGrab/WallSlide.
	var enemy_ledge := CharacterBody2D.new()
	enemy_ledge.position = Vector2(360, -296)
	enemy_ledge.collision_layer = 5 # layers 1 and 3 so both ledgedetec and player body can hit it
	enemy_ledge.add_to_group(&"monster")
	enemy_ledge.add_to_group(&"enemy")
	var enemy_shape := CollisionShape2D.new()
	var enemy_rect := RectangleShape2D.new()
	enemy_rect.size = Vector2(60, 8) # top at y=-300, bottom at y=-292, left face at x=330
	enemy_shape.shape = enemy_rect
	enemy_ledge.add_child(enemy_shape)
	world.add_child(enemy_ledge)
	await physics_frame

	player.position = Vector2(323, -231) # ledgedetec casts at x=334 from y=-305 to y=-287, crossing enemy top at y=-300
	player.velocity = Vector2.ZERO
	player.apply_facing_left(false)
	player.change_state(fall_state)
	var saw_enemy_ray_hit := false
	var armed_on_enemy := false
	var entered_ledge_on_enemy := false
	var entered_wall_slide_on_enemy := false
	for step in range(45):
		await physics_frame
		await process_frame
		if player.ledgedetec.is_colliding() and player.ledgedetec.get_collider() == enemy_ledge:
			saw_enemy_ray_hit = true
		if not player.ledgegrabcolider.disabled:
			armed_on_enemy = true
		if player.current_state == ledge_grab_state:
			entered_ledge_on_enemy = true
		if player.current_state == wall_slide:
			entered_wall_slide_on_enemy = true
		if player.is_on_floor():
			break
	_expect(saw_enemy_ray_hit, "ledgedetec raycast actually intersected the enemy during the negative ledge-grab test")
	_expect(not armed_on_enemy, "CharacterBody2D enemy under ledgedetec never enables ledgegrabcolider")
	_expect(not entered_ledge_on_enemy, "CharacterBody2D enemy never triggers LedgeGrab")
	_expect(not entered_wall_slide_on_enemy, "CharacterBody2D enemy never triggers WallSlide")

	# 12c) Landing directly on a monster's head (enemy layer 3 only -> ongrounddetection misses) never enters LedgeGrab.
	enemy_ledge.queue_free()
	await physics_frame
	var enemy_head_body := CharacterBody2D.new()
	enemy_head_body.position = Vector2(360, -230)
	enemy_head_body.collision_layer = 4 # layer 3 only
	enemy_head_body.add_to_group(&"monster")
	enemy_head_body.add_to_group(&"enemy")
	var enemy_head_shape := CollisionShape2D.new()
	var enemy_head_rect := RectangleShape2D.new()
	enemy_head_rect.size = Vector2(60, 60) # top at y=-260
	enemy_head_shape.shape = enemy_head_rect
	enemy_head_body.add_child(enemy_head_shape)
	world.add_child(enemy_head_body)
	await physics_frame

	player.position = Vector2(360, -280)
	player.velocity = Vector2(0.0, 80.0)
	player.change_state(fall_state)
	var grabbed_monster_head := false
	for step in range(30):
		await physics_frame
		await process_frame
		if player.current_state == ledge_grab_state:
			grabbed_monster_head = true
			break
		if player.is_on_floor():
			break
	_expect(not grabbed_monster_head, "landing on a monster's head on enemy layer never enters LedgeGrab")
	enemy_head_body.queue_free()
	await physics_frame

	# 12d) Normal floor contact while in Jump state (ongrounddetection colliding) never enters LedgeGrab.
	player.position = Vector2(0, -10)
	player.velocity = Vector2(0.0, 20.0)
	player.change_state(jump_state)
	player.velocity.y = 5.0
	await physics_frame
	await process_frame
	_expect(player.current_state != ledge_grab_state, "normal floor contact during Jump never enters LedgeGrab")

	# 12e) Valid terrain ledge arms ledgegrabcolider, enters LedgeGrab, holds, and exits to Fall if ledge disappears.
	var terrain_ledge := StaticBody2D.new()
	terrain_ledge.position = Vector2(360, -296)
	terrain_ledge.collision_layer = 1
	var terrain_shape := CollisionShape2D.new()
	var terrain_rect := RectangleShape2D.new()
	terrain_rect.size = Vector2(60, 8) # top at y=-300, bottom at y=-292, left face at x=330
	terrain_shape.shape = terrain_rect
	terrain_ledge.add_child(terrain_shape)
	world.add_child(terrain_ledge)
	await physics_frame

	player.position = Vector2(323, -231)
	player.velocity = Vector2.ZERO
	player.apply_facing_left(false)
	player.change_state(fall_state)
	var entered_terrain_ledge := false
	for step in range(45):
		await physics_frame
		await process_frame
		if player.current_state == ledge_grab_state:
			entered_terrain_ledge = true
			break
	_expect(entered_terrain_ledge, "valid terrain ledge still enters LedgeGrab normally")
	if entered_terrain_ledge:
		var held_ledge := true
		for step in range(10):
			await physics_frame
			await process_frame
			if player.current_state != ledge_grab_state:
				held_ledge = false
				break
		_expect(held_ledge, "LedgeGrab stays attached while supported by valid terrain")
		terrain_ledge.queue_free()
		await physics_frame
		await physics_frame
		await process_frame
		_expect(player.current_state == fall_state, "LedgeGrab exits immediately to Fall when supporting ledge disappears")
	else:
		terrain_ledge.queue_free()
		await physics_frame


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
