extends SceneTree

const PlayerScene: PackedScene = preload("res://player/player.tscn")
const VineScene: PackedScene = preload("res://scenes/things/swinging_vine.tscn")

const STEP: float = 1.0 / 60.0

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await _test_rope_origin_height_and_swing_nodes()
	await _test_airborne_swing_activation_vs_grounded_and_slack()
	await _test_vine_swing_visual_activation()
	await _test_full_360_rotation_across_quadrants_and_pi_seam()
	await _test_360_facing_side_switching_and_deadzone()
	await _test_post_release_righting_and_inverted_follow_through()
	await _test_upright_release_immediately_restores_movement_sprite()
	await _test_interrupts_cancel_righting_and_reset_rotation()
	await _test_damage_feedback_and_hidden_state()

	if _failures.is_empty():
		print("PASS test_player_swing_visual_runtime")
		quit(0)
		return

	for failure in _failures:
		printerr("FAIL: ", failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _build_floor(y: float = 120.0) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = Vector2(0.0, y)
	body.collision_layer = 1
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(2000.0, 40.0)
	col.shape = rect
	body.add_child(col)
	root.add_child(body)
	return body


func _build_anchor(pos: Vector2) -> StaticBody2D:
	var anchor := StaticBody2D.new()
	anchor.position = pos
	anchor.collision_layer = 1
	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 8.0
	col.shape = circle
	anchor.add_child(col)
	root.add_child(anchor)
	return anchor


func _spawn_player(pos: Vector2) -> Player:
	var player := PlayerScene.instantiate() as Player
	player.position = pos
	root.add_child(player)
	return player


func _set_player_state(player: Player, state_name: String) -> void:
	var target := player.get_node_or_null("States/" + state_name) as PlayerState
	if target != null:
		player.change_state(target)


func _attach_terrain_rope(player: Player, anchor: StaticBody2D, rest_length: float) -> void:
	var rope := player.rope
	rope.attach(player, anchor, player.rope_origin, anchor, rest_length)


func _test_rope_origin_height_and_swing_nodes() -> void:
	var player := _spawn_player(Vector2.ZERO)
	await physics_frame

	var capsule := player.colider_stand.shape as CapsuleShape2D
	_expect(capsule != null, "Standing collider has a CapsuleShape2D")
	var top_cap_y := player.colider_stand.position.y - capsule.height * 0.5
	var bottom_cap_y := player.colider_stand.position.y + capsule.height * 0.5
	var origin_pos := player.rope_origin.position

	_expect(
		is_equal_approx(origin_pos.y, -50.0),
		"RopeOrigin raised to neck/shoulder height (got y=%.1f, expected -50.0)" % origin_pos.y
	)
	_expect(
		origin_pos.y > top_cap_y + 4.0 and origin_pos.y < bottom_cap_y - 36.0,
		"RopeOrigin stays strictly inside upper standing capsule (origin.y=%.1f, cap=[%.1f..%.1f])" % [origin_pos.y, top_cap_y, bottom_cap_y]
	)
	_expect(player.swing_pivot != null, "Player scene includes SwingPivot")
	_expect(player.swing_sprite != null, "Player scene includes SwingSprite")
	_expect(
		player.swing_pivot.position.is_equal_approx(origin_pos),
		"SwingPivot is synced to RopeOrigin.position"
	)
	_expect(not player.swing_sprite.visible, "SwingSprite starts hidden")
	_expect(
		player.swing_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"SwingSprite uses nearest-neighbor pixel-art filtering"
	)
	_expect(player.swing_sprite.texture != null, "SwingSprite has a default placeholder texture")

	var default_offset := player.swing_sprite.offset
	_expect(default_offset.y > 0.0, "Default SwingSprite offset shifts body below the overhead grip pivot")

	# Exported swing_sprite_texture assignment swaps cleanly and disables atlas region cropping.
	var custom_img := Image.create(32, 48, false, Image.FORMAT_RGBA8)
	custom_img.fill(Color(0.2, 0.8, 0.4, 1.0))
	var custom_tex := ImageTexture.create_from_image(custom_img)
	player.swing_sprite_texture = custom_tex
	_expect(player.swing_sprite.texture == custom_tex, "Assigning swing_sprite_texture updates SwingSprite.texture")
	_expect(not player.swing_sprite.region_enabled, "Assigning custom swing_sprite_texture clears region_enabled")

	player.free()


func _test_airborne_swing_activation_vs_grounded_and_slack() -> void:
	var floor_body := _build_floor(120.0)
	var anchor := _build_anchor(Vector2(0.0, -160.0))
	var player := _spawn_player(Vector2(0.0, 100.0))
	await physics_frame

	# Let player settle on floor.
	for _i in range(10):
		await physics_frame
	_expect(player.is_on_floor(), "Player stands on floor for grounded test")

	# Attach taut rope while grounded: swing visual must remain OFF.
	var grounded_dist := player.rope_origin.global_position.distance_to(anchor.global_position)
	_attach_terrain_rope(player, anchor, grounded_dist)
	player._update_swing_visual(STEP)
	_expect(not player.rope.is_player_swinging(player), "Grounded player is not reported as swinging")
	_expect(not player.swing_sprite.visible, "SwingSprite stays hidden while grounded")
	player.rope.detach()

	# Move airborne in Fall state with a very slack rope (far inside rest_length): still hidden.
	player.global_position = Vector2(0.0, -40.0)
	player.velocity = Vector2.ZERO
	_set_player_state(player, "Fall")
	await physics_frame
	player.global_position = Vector2(0.0, -40.0)
	player.velocity = Vector2.ZERO
	_attach_terrain_rope(player, anchor, 260.0)
	player._update_swing_visual(STEP)
	_expect(not player.rope.is_player_swinging(player), "Slack airborne rope is not reported as swinging")
	_expect(not player.swing_sprite.visible, "SwingSprite stays hidden on slack rope")
	_expect(player.movement_sprite.visible, "MovementSprite remains visible on slack rope")

	# Tighten rope to taut hanging distance: SwingSprite activates and hides MovementSprite.
	var taut_dist := player.rope_origin.global_position.distance_to(anchor.global_position)
	player.rope.detach()
	_attach_terrain_rope(player, anchor, taut_dist)
	player._update_swing_visual(STEP)
	_expect(player.rope.is_player_swinging(player), "Taut airborne rope reports swinging")
	_expect(
		player.rope.get_swing_anchor_global_position(player).is_equal_approx(anchor.global_position),
		"get_swing_anchor_global_position returns active anchor world position"
	)
	_expect(player.swing_sprite.visible, "SwingSprite becomes visible while airborne swinging")
	_expect(not player.movement_sprite.visible, "MovementSprite hides while SwingSprite is active")
	_expect(player.get_active_visual_sprite() == player.swing_sprite, "get_active_visual_sprite returns SwingSprite")

	player.rope.detach()
	player.free()
	anchor.free()
	floor_body.free()


func _test_vine_swing_visual_activation() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(180.0, -180.0)
	vine.vine_length = 128.0
	vine.segment_count = 8
	vine.wind_strength = 0.0
	root.add_child(vine)

	var player := _spawn_player(Vector2(190.0, -30.0))
	await physics_frame
	player.global_position = Vector2(190.0, -30.0)
	player.velocity = Vector2(220.0, 20.0)
	_set_player_state(player, "Fall")

	var handle := vine.get_rope_handle()
	player.rope.track_attachable(handle)
	_expect(player.rope.toggle_closest_endpoint(Rope.END_X), "Player attaches X to SwingingVine")
	player._update_swing_visual(STEP)
	_expect(player.rope.is_player_swinging(player), "Airborne vine attachment reports swinging")
	_expect(
		player.rope.get_swing_anchor_global_position(player).distance_to(vine.global_position) < 1.0,
		"Vine swing anchor world position matches vine ceiling mount"
	)
	_expect(player.swing_sprite.visible, "SwingSprite activates when swinging on a SwingingVine")
	_expect(not player.movement_sprite.visible, "MovementSprite hides while swinging on a vine")

	player.rope.detach()
	player.free()
	vine.free()


func _test_full_360_rotation_across_quadrants_and_pi_seam() -> void:
	var anchor := _build_anchor(Vector2(0.0, 0.0))
	var radius := 120.0
	var player := _spawn_player(Vector2(0.0, radius) - Vector2(1.0, -50.0))
	await physics_frame
	_set_player_state(player, "Fall")
	player.swing_rotation_smooth_speed = 60.0
	player.swing_angle_step_degrees = 0.0
	player.velocity = Vector2(200.0, 0.0)
	player.direction = Vector2.ZERO
	_attach_terrain_rope(player, anchor, radius)

	# Sweep CCW from bottom (theta = PI/2) all the way through right (0),
	# top (-PI/2 -> crossing +/-PI seam), left (PI), back to bottom (PI/2).
	var total_steps := 180
	var prev_angle := 0.0
	var max_step_jump := 0.0
	var saw_bottom := false
	var saw_right := false
	var saw_top_neg := false
	var saw_top_pos := false
	var saw_left := false

	for step_idx in range(total_steps + 1):
		var progress := float(step_idx) / float(total_steps)
		var theta := PI * 0.5 - progress * TAU
		var hand_pos := anchor.global_position + Vector2(cos(theta), sin(theta)) * radius
		player.global_position = hand_pos - player.rope_origin.position
		# Tangent for decreasing theta (CCW): (sin(theta), -cos(theta)).
		player.velocity = Vector2(sin(theta), -cos(theta)) * 220.0
		player._update_swing_visual(STEP)

		var tracked := player.get_swing_tracked_angle()
		if step_idx > 0:
			var step_delta := absf(angle_difference(prev_angle, tracked))
			max_step_jump = maxf(max_step_jump, step_delta)
		prev_angle = tracked

		if absf(tracked) < 0.2:
			saw_bottom = true
		if absf(angle_difference(tracked, -PI * 0.5)) < 0.2:
			saw_right = true
		if tracked < -PI * 0.85:
			saw_top_neg = true
		if tracked > PI * 0.85:
			saw_top_pos = true
		if absf(angle_difference(tracked, PI * 0.5)) < 0.2:
			saw_left = true

	_expect(saw_bottom and saw_right and saw_left, "SwingPivot tracks bottom, right, and left quadrants")
	_expect(saw_top_neg and saw_top_pos, "SwingPivot crosses both sides of the +/-PI top-of-loop seam")
	_expect(
		max_step_jump < 0.25,
		"360-degree loop has zero +/-PI snap (max_step_jump=%.3f rad)" % max_step_jump
	)

	# Verify optional pixel-art quantization steps only SwingPivot.rotation while keeping tracked angle smooth.
	player.swing_angle_step_degrees = 15.0
	var step_rad := deg_to_rad(15.0)
	var hand_pos_test := anchor.global_position + Vector2(cos(-0.2), sin(-0.2)) * radius
	player.global_position = hand_pos_test - player.rope_origin.position
	for _k in range(10):
		player._update_swing_visual(STEP)
	var quantized := player.swing_pivot.rotation
	var expected_quantized := snappedf(player.get_swing_tracked_angle(), step_rad)
	_expect(
		is_equal_approx(quantized, expected_quantized),
		"Quantized swing_angle_step_degrees snaps displayed SwingPivot.rotation cleanly"
	)

	player.rope.detach()
	player.free()
	anchor.free()


func _test_360_facing_side_switching_and_deadzone() -> void:
	var anchor := _build_anchor(Vector2(0.0, 0.0))
	var radius := 120.0
	var player := _spawn_player(Vector2(0.0, radius) - Vector2(1.0, -50.0))
	await physics_frame
	_set_player_state(player, "Fall")
	player.direction = Vector2.ZERO
	player.swing_facing_speed_deadzone = 45.0
	_attach_terrain_rope(player, anchor, radius)

	# 1) CCW at bottom (moving right): facing right (false).
	player.global_position = (anchor.global_position + Vector2(0.0, radius)) - player.rope_origin.position
	player.velocity = Vector2(200.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(not player.get_swing_facing_left(), "CCW swing at bottom faces right")
	_expect(not player.swing_sprite.flip_h, "SwingSprite flip_h matches right facing")
	var right_offset_x := player.swing_sprite.offset.x

	# 2) Same CCW loop at TOP upside-down (moving left in world space):
	# cross product remains positive so facing stays right (no upside-down flip bug!).
	player.global_position = (anchor.global_position + Vector2(0.0, -radius)) - player.rope_origin.position
	player.velocity = Vector2(-200.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(not player.get_swing_facing_left(), "CCW swing upside-down at top keeps consistent facing (no flip bug)")

	# 3) Near apex with slow reversing jitter inside deadzone: must NOT flicker.
	player.velocity = Vector2(25.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(not player.get_swing_facing_left(), "Tangential speed inside deadzone does not flicker facing")
	player.velocity = Vector2(-20.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(not player.get_swing_facing_left(), "Opposite micro-jitter inside deadzone still does not flicker")

	# 4) Strong CW swing at TOP (moving right in world space): switches cleanly to facing left (true).
	player.velocity = Vector2(200.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(player.get_swing_facing_left(), "CW swing upside-down at top faces left consistently")
	_expect(player.swing_sprite.flip_h, "SwingSprite flip_h mirrors when facing left")
	_expect(
		is_equal_approx(player.swing_sprite.offset.x, -right_offset_x),
		"Asymmetric SwingSprite offset.x mirrors so hands stay pinned on RopeOrigin"
	)

	# 5) Same CW swing at bottom (moving left): stays facing left.
	player.global_position = (anchor.global_position + Vector2(0.0, radius)) - player.rope_origin.position
	player.velocity = Vector2(-200.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(player.get_swing_facing_left(), "CW swing at bottom stays facing left")

	# 6) Explicit directional input overrides velocity-derived facing.
	player.direction = Vector2(1.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(not player.get_swing_facing_left(), "Explicit right input overrides velocity facing while swinging")

	player.direction = Vector2(-1.0, 0.0)
	player._update_swing_visual(STEP)
	_expect(player.get_swing_facing_left(), "Explicit left input overrides velocity facing while swinging")

	# 7) Releasing syncs player facing via apply_facing_left.
	player.direction = Vector2.ZERO
	player.rope.detach()
	player._update_swing_visual(STEP)
	_expect(player.sprite_2d.flip_h == true, "Releasing rope syncs player facing to swing_facing_left")

	player.free()
	anchor.free()


func _test_post_release_righting_and_inverted_follow_through() -> void:
	var anchor := _build_anchor(Vector2(0.0, 0.0))
	var radius := 120.0
	var player := _spawn_player(Vector2(radius, 0.0) - Vector2(1.0, -50.0))
	await physics_frame
	_set_player_state(player, "Fall")
	player.swing_rotation_smooth_speed = 60.0
	player.swing_release_righting_speed = 14.0
	player.swing_release_max_duration = 0.25
	player.direction = Vector2.ZERO
	_attach_terrain_rope(player, anchor, radius)

	# Hold horizontal (~-90 deg) for a few frames so SwingPivot tilts fully.
	player.global_position = (anchor.global_position + Vector2(radius, 0.0)) - player.rope_origin.position
	player.velocity = Vector2(0.0, -180.0)
	for _i in range(12):
		player._update_swing_visual(STEP)
	var pre_release_angle := absf(wrapf(player.swing_pivot.rotation, -PI, PI))
	_expect(pre_release_angle > deg_to_rad(70.0), "SwingPivot tilted horizontally before release")

	# Detach mid-swing while airborne: must enter righting recovery.
	player.rope.detach()
	player._update_swing_visual(STEP)
	_expect(player.is_swing_righting_active(), "Mid-swing tilted release enters righting recovery")
	_expect(player.swing_sprite.visible, "SwingSprite stays visible during righting recovery")
	_expect(not player.movement_sprite.visible, "MovementSprite waits until righting completes")

	var angle_after_1 := absf(wrapf(player.swing_pivot.rotation, -PI, PI))
	_expect(angle_after_1 < pre_release_angle, "Righting recovery immediately starts rotating toward upright")

	# Step through righting recovery until finished.
	var steps_taken := 0
	while player.is_swing_righting_active() and steps_taken < 30:
		player._update_swing_visual(STEP)
		steps_taken += 1

	_expect(not player.is_swing_righting_active(), "Righting recovery completes within max duration")
	_expect(is_zero_approx(player.swing_pivot.rotation), "SwingPivot rotation resets to exact 0.0 after righting")
	_expect(not player.swing_sprite.visible, "SwingSprite hides after righting completes")
	_expect(player.movement_sprite.visible, "Normal Fall MovementSprite restores after righting")

	# Now test releasing near upside-down while spinning CCW (carrying follow-through across +/-PI).
	_attach_terrain_rope(player, anchor, radius)
	for step_idx in range(10):
		var theta := -PI * 0.25 - float(step_idx) * 0.075
		var hand_pos := anchor.global_position + Vector2(cos(theta), sin(theta)) * radius
		player.global_position = hand_pos - player.rope_origin.position
		player.velocity = Vector2(sin(theta), -cos(theta)) * 260.0
		player._update_swing_visual(STEP)
	# Angle should be near -PI (e.g. around -0.85*PI to -0.95*PI) with negative angular velocity.
	var inverted_start := wrapf(player.get_swing_tracked_angle(), -PI, PI)
	_expect(inverted_start < -PI * 0.78, "Setup reached near-inverted CCW angle (got %.2f)" % inverted_start)

	player.rope.detach()
	var crossed_pi_forward := false
	for _k in range(25):
		player._update_swing_visual(STEP)
		if player.get_swing_tracked_angle() > 0.0:
			crossed_pi_forward = true
		if not player.is_swing_righting_active():
			break

	_expect(crossed_pi_forward, "Inverted mid-flip release carries follow-through across +/-PI instead of snapping back")
	_expect(not player.is_swing_righting_active(), "Inverted follow-through finishes righting cleanly")
	_expect(is_zero_approx(player.swing_pivot.rotation), "Inverted righting settles at 0.0")
	_expect(player.movement_sprite.visible, "MovementSprite restores after inverted flip righting")

	player.free()
	anchor.free()


func _test_upright_release_immediately_restores_movement_sprite() -> void:
	var anchor := _build_anchor(Vector2(0.0, 0.0))
	var radius := 120.0
	var player := _spawn_player(Vector2(0.0, radius) - Vector2(1.0, -50.0))
	await physics_frame
	_set_player_state(player, "Fall")
	player.swing_rotation_smooth_speed = 60.0
	_attach_terrain_rope(player, anchor, radius)

	# Hang nearly straight down (within 8 deg of upright).
	player.global_position = (anchor.global_position + Vector2(4.0, radius)) - player.rope_origin.position
	player.velocity = Vector2.ZERO
	for _i in range(6):
		player._update_swing_visual(STEP)
	_expect(player.swing_sprite.visible, "SwingSprite active while hanging straight down")

	# Detach while upright: must NOT enter righting recovery AND must restore MovementSprite immediately.
	player.rope.detach()
	player._update_swing_visual(STEP)
	_expect(not player.is_swing_righting_active(), "Upright release skips righting recovery")
	_expect(not player.swing_sprite.visible, "Upright release hides SwingSprite immediately")
	_expect(is_zero_approx(player.swing_pivot.rotation), "Upright release snaps SwingPivot.rotation to 0.0")
	_expect(player.movement_sprite.visible, "Upright release immediately restores MovementSprite")

	player.free()
	anchor.free()


func _test_interrupts_cancel_righting_and_reset_rotation() -> void:
	var anchor := _build_anchor(Vector2(0.0, 0.0))
	var radius := 120.0
	var player := _spawn_player(Vector2(radius, 0.0) - Vector2(1.0, -50.0))
	await physics_frame
	player.swing_rotation_smooth_speed = 60.0

	var interrupt_states: Array[String] = [
		"Idle",
		"WallSlide",
		"LedgeGrab",
		"Dash",
		"Attack1",
		"Crouch",
		"Hidden",
		"Downed",
	]
	for state_name in interrupt_states:
		_set_player_state(player, "Fall")
		player.global_position = (anchor.global_position + Vector2(radius, 0.0)) - player.rope_origin.position
		_attach_terrain_rope(player, anchor, radius)
		for _i in range(8):
			player._update_swing_visual(STEP)
		player.rope.detach()
		player._update_swing_visual(STEP)
		_expect(
			player.is_swing_righting_active(),
			"Righting active before %s interrupt" % state_name
		)

		_set_player_state(player, state_name)
		_expect(
			not player.is_swing_visual_active(),
			"Transitioning to %s immediately cancels righting recovery" % state_name
		)
		_expect(
			is_zero_approx(player.swing_pivot.rotation),
			"Transitioning to %s resets SwingPivot.rotation to 0.0" % state_name
		)
		_expect(
			not player.swing_sprite.visible,
			"Transitioning to %s hides SwingSprite" % state_name
		)

	# Test re-attaching mid-righting seamlessly resumes swinging without resetting to 0.
	_set_player_state(player, "Fall")
	player.global_position = (anchor.global_position + Vector2(radius, 0.0)) - player.rope_origin.position
	_attach_terrain_rope(player, anchor, radius)
	for _i in range(8):
		player._update_swing_visual(STEP)
	player.rope.detach()
	player._update_swing_visual(STEP)
	_expect(player.is_swing_righting_active(), "Righting active before re-attach test")

	_attach_terrain_rope(player, anchor, radius)
	player._update_swing_visual(STEP)
	_expect(not player.is_swing_righting_active(), "Re-attaching cancels righting state")
	_expect(player.is_swing_visual_active(), "Re-attaching keeps swing visual active")
	_expect(player.swing_sprite.visible, "SwingSprite stays visible on mid-righting re-attach")

	player.rope.detach()
	player.free()
	anchor.free()


func _test_damage_feedback_and_hidden_state() -> void:
	var anchor := _build_anchor(Vector2(0.0, 0.0))
	var radius := 120.0
	var player := _spawn_player(Vector2(radius, 0.0) - Vector2(1.0, -50.0))
	await physics_frame
	_set_player_state(player, "Fall")
	_attach_terrain_rope(player, anchor, radius)
	player._update_swing_visual(STEP)
	_expect(player.swing_sprite.visible, "SwingSprite visible before damage flash")

	player._play_damage_feedback()
	_expect(player.swing_sprite.visible, "Damage flash keeps SwingSprite active without error")
	player._stop_damage_flash()

	_set_player_state(player, "Hidden")
	player._update_swing_visual(STEP)
	_expect(not player.swing_sprite.visible, "Hidden state hides SwingSprite")
	_expect(is_zero_approx(player.swing_pivot.rotation), "Hidden state resets SwingPivot.rotation")

	player.rope.detach()
	player.free()
	anchor.free()
