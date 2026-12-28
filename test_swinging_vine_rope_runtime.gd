extends SceneTree

const VineScene: PackedScene = preload("res://scenes/things/swinging_vine.tscn")
const RottenVineScene: PackedScene = preload("res://scenes/things/swinging_vine_rotten.tscn")
const PreBentVineScene: PackedScene = preload("res://scenes/things/swinging_vine_prebent.tscn")
const RottenPreBentVineScene: PackedScene = preload("res://scenes/things/swinging_vine_rotten_prebent.tscn")
const HibiscusVineScene: PackedScene = preload("res://scenes/things/swinging_vine_hibiscus.tscn")
const OrchidVineScene: PackedScene = preload("res://scenes/things/swinging_vine_orchid.tscn")
const GoldenVineScene: PackedScene = preload("res://scenes/things/swinging_vine_golden.tscn")
const PlayerScene: PackedScene = preload("res://player/player.tscn")
const TreeScene: PackedScene = preload("res://scenes/art/props/tree.tscn")
const MomNpcScene: PackedScene = preload("res://scenes/creatures/mom_npc.tscn")
const MovableBoxScene: PackedScene = preload("res://scenes/things/movable_big_box_hidden_spot.tscn")
const PathToJungleScene: PackedScene = preload("res://scenes/testscenes/path_to_jungle.tscn")
const STEP: float = 1.0 / 60.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var progression := root.get_node_or_null("ProgressionSystem")
	if progression != null and progression.has_method("unlock_field_abilities_for_testing"):
		progression.call("unlock_field_abilities_for_testing")

	await _test_verlet_chain_init_pin_sway_and_custom_lengths()
	await _test_chunky_pixel_art_visuals_and_leaf_tracking()
	await _test_layer9_collision_live_colliders_and_strict_no_expand_reach()
	await _test_instant_grab_and_buffer_within_fair_reach()
	await _test_direct_x_vine_as_rope_swing_climb_chain_and_release()
	await _test_tip_grab_has_zero_bounce_and_zero_downward_expansion()
	await _test_rigid_climb_up_down_and_low_stretch()
	await _test_rotten_one_swing_vine_snaps_and_regrows()
	await _test_prebent_momentum_vine_and_colorful_variants()
	await _test_direct_s_vine_transfer_to_box_and_tree_tie()
	await _test_path_to_jungle_vines_and_clean_exit()

	if _failures.is_empty():
		print("SWINGING_VINE_ROPE_RUNTIME_OK (11 tests)")
		quit(0)
	else:
		for msg in _failures:
			push_error(msg)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_verlet_chain_init_pin_sway_and_custom_lengths() -> void:
	var default_vine := VineScene.instantiate() as SwingingVine
	default_vine.position = Vector2(0.0, 0.0)
	root.add_child(default_vine)
	await physics_frame
	_expect(
		default_vine.vine_length <= 150.0,
		"Default normal vine is shorter and punchier for natural swinging (got %.1f)" % default_vine.vine_length
	)
	default_vine.free()

	# Verify vines are freely configurable from short (64px) to long (300px).
	var short_vine := VineScene.instantiate() as SwingingVine
	short_vine.vine_length = 64.0
	short_vine.segment_count = 5
	root.add_child(short_vine)
	await physics_frame
	_expect(
		absf(short_vine.global_position.distance_to(short_vine.get_tip_world_position()) - 64.0) < 2.0,
		"Short custom vine (64 px) initializes accurately"
	)
	short_vine.free()

	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(120.0, -40.0)
	vine.vine_length = 260.0
	vine.segment_count = 13
	vine.wind_strength = 1.2
	root.add_child(vine)
	await physics_frame

	_expect(vine.get_point_count() == 14, "Long custom vine initializes with segment_count + 1 points")
	var initial_points := vine.get_points_world()
	_expect(
		initial_points[0].distance_to(vine.global_position) < 0.01,
		"points[0] is pinned at the top anchor"
	)
	var initial_span := initial_points[0].distance_to(initial_points[initial_points.size() - 1])
	_expect(
		absf(initial_span - 260.0) < 2.0,
		"Long custom vine (260 px) initializes accurately (got %.2f)" % initial_span
	)

	var max_tip_sway_x := 0.0
	var max_seg_err := 0.0
	var all_finite := true
	var seg_len := vine.get_segment_length()
	for _i in range(180):
		vine.step_physics(STEP)
		var pts := vine.get_points_world()
		_expect(
			pts[0].distance_to(vine.global_position) < 0.001,
			"points[0] remains pinned on every tick"
		)
		for p in pts:
			if not p.is_finite():
				all_finite = false
		for s in range(pts.size() - 1):
			var err := absf(pts[s].distance_to(pts[s + 1]) - seg_len)
			max_seg_err = maxf(max_seg_err, err)
		max_tip_sway_x = maxf(max_tip_sway_x, absf(pts[pts.size() - 1].x - vine.global_position.x))

	_expect(all_finite, "All Verlet positions remain finite (no NaN/INF)")
	_expect(
		max_seg_err < 3.0,
		"Verlet distance constraints hold segment lengths tightly (max_err=%.2f)" % max_seg_err
	)
	_expect(
		max_tip_sway_x > 1.5 and max_tip_sway_x < 140.0,
		"Ambient wind sway bends the hanging vine smoothly (max_tip_sway_x=%.2f)" % max_tip_sway_x
	)

	vine.free()


func _test_chunky_pixel_art_visuals_and_leaf_tracking() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(0.0, 0.0)
	vine.vine_length = 140.0
	vine.segment_count = 8
	vine.vine_width = 7.0
	vine.leaf_count = 6
	root.add_child(vine)
	await physics_frame

	var vine_line := vine.get_vine_line()
	var outline_line := vine.get_outline_line()
	var anchor_vis := vine.get_node_or_null("AnchorVisual") as Sprite2D
	var tip_vis := vine.get_node_or_null("TipVisual") as Sprite2D
	_expect(vine_line != null and outline_line != null, "Vine creates VineLine and OutlineLine")
	_expect(vine_line.width >= 4.0, "VineLine width is chunky (>= 4.0 px), never a 1px string")
	_expect(
		outline_line.width >= vine_line.width + 1.5,
		"OutlineLine sits wider than VineLine for crisp silhouette"
	)
	_expect(
		vine_line.texture != null and vine_line.texture_mode == Line2D.LINE_TEXTURE_TILE,
		"VineLine uses a tiled pixel-art vine texture"
	)
	_expect(
		vine_line.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"VineLine enforces TEXTURE_FILTER_NEAREST"
	)
	_expect(vine_line.width_curve != null, "VineLine uses a subtle tapering width_curve")
	_expect(
		anchor_vis != null and anchor_vis.visible and anchor_vis.texture != null,
		"Top anchor knot visual is mounted with a pixel-art texture"
	)
	_expect(
		tip_vis != null and tip_vis.visible and tip_vis.texture != null,
		"Hanging tip leaf bud visual is mounted with a pixel-art texture"
	)

	var leaves := vine.get_leaf_sprites()
	var leaf_segs := vine.get_leaf_segment_indices()
	_expect(leaves.size() == 6, "Vine spawns the configured leaf_count (6) sprites")
	for leaf in leaves:
		_expect(
			leaf.texture != null and leaf.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"Each leaf sprite has a crisp NEAREST pixel-art texture"
		)

	vine.apply_segment_impulse(5, Vector2(360.0, 0.0))
	for _i in range(18):
		vine.step_physics(STEP)

	var pts := vine.get_points_world()
	var max_leaf_pos_err := 0.0
	var max_leaf_rot_err := 0.0
	for idx in range(leaves.size()):
		var leaf := leaves[idx]
		var seg_idx := leaf_segs[idx]
		var pos_err := leaf.global_position.distance_to(pts[seg_idx])
		max_leaf_pos_err = maxf(max_leaf_pos_err, pos_err)
		var tangent := pts[mini(seg_idx + 1, pts.size() - 1)] - pts[maxi(seg_idx - 1, 0)]
		var expected_angle := tangent.angle()
		var rot_err := absf(angle_difference(leaf.rotation, expected_angle))
		max_leaf_rot_err = maxf(max_leaf_rot_err, rot_err)

	_expect(
		max_leaf_pos_err < 0.5,
		"Leaf sprites track their assigned Verlet segments cleanly (err=%.3f)" % max_leaf_pos_err
	)
	_expect(
		max_leaf_rot_err < 0.55,
		"Leaf sprites align to segment tangents plus subtle flutter (err=%.3f rad)" % max_leaf_rot_err
	)

	vine.vine_length = 110.0
	vine.segment_count = 7
	vine.vine_width = 6.0
	vine.leaf_count = 4
	vine.tint_color = Color(0.85, 1.0, 0.82, 1.0)
	_expect(vine.get_point_count() == 8, "Changing segment_count rebuilds Verlet chain")
	_expect(vine.get_leaf_sprites().size() == 4, "Changing leaf_count rebuilds leaves")
	_expect(is_equal_approx(vine_line.width, 6.0), "Changing vine_width updates Line2D")

	vine.free()


func _test_layer9_collision_live_colliders_and_strict_no_expand_reach() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -100.0)
	vine.vine_length = 128.0
	vine.segment_count = 8
	vine.wind_strength = 0.0
	root.add_child(vine)

	var player := PlayerScene.instantiate() as Player
	player.position = Vector2(0.0, 0.0)
	root.add_child(player)
	await physics_frame

	var handle := vine.get_rope_handle()
	_expect(handle != null, "SwingingVine exposes VineRopeHandle")
	_expect(handle.collision_layer == 256, "VineRopeHandle is strictly on Layer 9 (256)")
	_expect(handle.collision_mask == 0, "VineRopeHandle collision_mask is 0")
	_expect(handle.is_in_group(&"rope_attachable"), "VineRopeHandle is in rope_attachable group")
	_expect(handle.is_in_group(&"rope_anchor_only"), "VineRopeHandle is marked rope_anchor_only")
	_expect(Rope._is_rope_immovable(handle), "Vine ceiling anchor is immovable for swinging")
	_expect(bool(handle.call("replaces_rope_visual")), "VineRopeHandle replaces Rope Line2D")
	_expect(
		(player.collision_mask & handle.collision_layer) == 0,
		"Player body never collides with or gets blocked by VineRopeHandle"
	)
	var detector := player.get_node("RopeDetector") as Area2D
	_expect(
		(detector.collision_mask & handle.collision_layer) != 0,
		"Player RopeDetector scans VineRopeHandle Layer 9"
	)

	var npc := MomNpcScene.instantiate() as CharacterBody2D
	_expect(
		npc != null and (npc.collision_mask & handle.collision_layer) == 0,
		"NPC movement never collides with or gets blocked by VineRopeHandle"
	)
	if npc != null:
		npc.free()

	# Standing 40px BELOW the vine tip (anchor_dist = 168 > vine_length = 128) must NOT grab/expand!
	player.global_position = Vector2(200.0, 101.0) # RopeOrigin y = 68 -> 168 px below anchor y=-100
	await physics_frame
	player.rope.track_attachable(handle)
	_expect(
		not vine.can_rope_attach_from(player.rope_origin.global_position),
		"Vine refuses grabs far below its tip so it NEVER expands downward to reach the player"
	)
	_expect(
		not player.rope.toggle_closest_endpoint(Rope.END_X),
		"Quick-attach X does not expand a short vine downward to grab player below tip"
	)

	# Standing 60px horizontally away from the stem also refuses grab (no overly huge magnet).
	player.global_position = Vector2(260.0, 10.0) # 60 px away > grab_reach 36 px
	await physics_frame
	_expect(
		not vine.can_rope_attach_from(player.rope_origin.global_position),
		"Vine refuses overly distant sideways grabs (60 px > 36 px grab_reach)"
	)

	# Bend the vine sharply to the right and verify segment CollisionShape2Ds follow the live chain.
	for _i in range(25):
		vine.apply_segment_impulse(6, Vector2(180.0, -30.0))
		vine.step_physics(STEP)
	await physics_frame

	var tip_world := vine.get_tip_world_position()
	var lowest_col := handle.get_node_or_null("VineSegmentShape_7") as CollisionShape2D
	_expect(lowest_col != null, "Live segment CollisionShape2D exists on VineRopeHandle")
	if lowest_col != null:
		var pts := vine.get_points_world()
		var expected_mid := (pts[7] + pts[8]) * 0.5
		_expect(
			lowest_col.global_position.distance_to(expected_mid) < 1.5,
			"Segment collider tracks live bent Verlet segment"
		)
		_expect(
			absf(lowest_col.global_position.x - vine.global_position.x) > 15.0,
			"Bent vine collider moved off the resting straight-down line"
		)

	# Out-of-reach throw (> vine_length + tip_reach_tolerance) must NOT tie a rope onto the vine.
	var far_actor := CharacterBody2D.new()
	far_actor.position = Vector2(vine.global_position.x - 240.0, 20.0)
	root.add_child(far_actor)
	var far_rope := _make_test_rope(far_actor)
	_expect(
		not far_rope.is_valid_throw_target(Rope.END_X, handle),
		"Out-of-reach X throw does NOT attach to a vine past its real length"
	)
	_expect(
		not far_rope.is_valid_throw_target(Rope.END_S, handle),
		"Out-of-reach S throw passes past a vine"
	)
	far_rope.free()
	far_actor.free()

	# In-reach throw (hands within vine_length) catches the live bent vine cleanly.
	var near_actor := CharacterBody2D.new()
	near_actor.position = Vector2(tip_world.x - 60.0, tip_world.y - 12.0)
	root.add_child(near_actor)
	var near_rope := _make_test_rope(near_actor)
	near_rope.throw_angle_degrees = 15.0
	near_rope.minimum_throw_speed = 460.0
	near_rope.maximum_throw_speed = 460.0
	await physics_frame

	_expect(near_rope.begin_endpoint_gesture(Rope.END_X, 1.0), "In-reach X throw begins")
	near_rope._throw_controller._charge_elapsed = near_rope.full_charge_seconds
	near_rope._throw_controller._charge_started_msec = Time.get_ticks_msec() - int(near_rope.full_charge_seconds * 1000.0)
	_expect(near_rope.release_endpoint_gesture(Rope.END_X), "In-reach X throw launches")
	for _f in range(60):
		near_rope._physics_process(0.03)
		if near_rope.active:
			break
	_expect(
		near_rope.active and near_rope.end_body == handle,
		"In-reach X grab catches the live bent vine directly"
	)
	_expect(
		not near_rope.line.visible and near_rope.line.get_point_count() == 0,
		"Separate Rope Line2D stays hidden because the vine itself IS the rope"
	)
	near_rope.detach()

	near_rope.free()
	near_actor.free()
	player.free()
	vine.free()


func _test_instant_grab_and_buffer_within_fair_reach() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -160.0)
	vine.vine_length = 128.0
	vine.segment_count = 8
	vine.wind_strength = 0.0
	root.add_child(vine)

	var player := PlayerScene.instantiate() as Player
	# Hands at (229, -58): 28 px beside stem, 106 px from anchor (<= 128 px).
	player.position = Vector2(228.0, -25.0)
	root.add_child(player)
	await physics_frame
	await physics_frame

	var handle := vine.get_rope_handle()
	var rope := player.rope

	_expect(
		rope.begin_endpoint_gesture(Rope.END_X, -1.0, true),
		"Pressing X inside fair 28 px grab zone catches vine"
	)
	_expect(
		rope.active and rope.end_body == handle and not rope.has_pending_throw(),
		"Pressing X near a vine grabs it INSTANTLY on key-press"
	)
	rope.detach()

	# Pressing X slightly early (55 px away -> outside grab_reach 36 px) buffers and catches on entry!
	player.global_position = Vector2(255.0, -25.0)
	await physics_frame
	await physics_frame
	_expect(
		rope.begin_endpoint_gesture(Rope.END_X, -1.0, true) and rope.has_pending_throw(),
		"Pressing X outside 36 px reach starts tap-pending buffer instead of expanding vine"
	)
	player.global_position = Vector2(226.0, -25.0)
	await physics_frame
	rope._physics_process(STEP)
	_expect(
		rope.active and rope.end_body == handle,
		"Moving into fair grab reach during tap-pending catches the vine cleanly"
	)
	rope.detach()

	player.free()
	vine.free()


func _test_direct_x_vine_as_rope_swing_climb_chain_and_release() -> void:
	var vine_a := VineScene.instantiate() as SwingingVine
	vine_a.position = Vector2(200.0, -160.0)
	vine_a.vine_length = 140.0
	vine_a.segment_count = 8
	vine_a.wind_strength = 0.0
	vine_a.grab_snap_seconds = 0.035
	root.add_child(vine_a)

	var vine_b := VineScene.instantiate() as SwingingVine
	vine_b.position = Vector2(-40.0, -160.0)
	vine_b.vine_length = 140.0
	vine_b.segment_count = 8
	vine_b.wind_strength = 0.0
	root.add_child(vine_b)

	var player := PlayerScene.instantiate() as Player
	# Hands at (225, -53) -> 25 px beside stem, 110 px from ceiling (leaving tail below!).
	player.position = Vector2(224.0, -20.0)
	root.add_child(player)
	await physics_frame

	var handle_a := vine_a.get_rope_handle()
	var handle_b := vine_b.get_rope_handle()
	var rope := player.rope
	rope.track_attachable(handle_a)

	var hands_before := player.rope_origin.global_position
	var expected_grab_dist := vine_a.global_position.distance_to(hands_before)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Quick-attach X grabs Vine A directly")
	_expect(
		not rope.line.visible and rope.line.get_point_count() == 0,
		"Player Rope Line2D is hidden while swinging on the vine"
	)
	_expect(
		absf(rope.get_rest_length() - expected_grab_dist) < 2.0,
		"Direct vine grab uses exact hand distance without adding +60px slack"
	)

	var min_player_x := player.global_position.x
	var max_hand_gap := 0.0
	player.velocity = Vector2(-170.0, 20.0)
	for frame_idx in range(100):
		player.velocity.y += player.gravity * STEP
		var vel_after_gravity := player.velocity
		player.velocity = rope.apply_anchored_swing_control(
			player,
			Vector2(-240.0, player.velocity.y),
			vel_after_gravity,
			-1.0,
			STEP
		)
		player.velocity = Rope.constrain_attached_velocity(player, player.velocity, STEP)
		player.global_position += player.velocity * STEP
		vine_a.step_physics(STEP)
		rope._physics_process(STEP)
		if not rope.active:
			break
		min_player_x = minf(min_player_x, player.global_position.x)
		if frame_idx >= 4:
			var hand_gap := vine_a.get_grab_world_position().distance_to(player.rope_origin.global_position)
			max_hand_gap = maxf(max_hand_gap, hand_gap)

	_expect(rope.active, "Player swings smoothly across on the shorter vine without snapping")
	_expect(not rope.line.visible, "Rope Line2D stays hidden for the entire vine swing")
	_expect(
		min_player_x < vine_a.global_position.x - 45.0,
		"Player swings cleanly across past Vine A's center (min_x=%.1f)" % min_player_x
	)
	_expect(
		max_hand_gap < 1.5,
		"Vine gripped point stays locked in player's hands (max_gap=%.2f)" % max_hand_gap
	)

	# Release Vine A and chain onto Vine B!
	var release_tip_x := vine_a.get_tip_world_position().x
	_expect(rope.detach_endpoint(Rope.END_X), "Detaching X releases Vine A")
	_expect(vine_a.get_attached_segment_index() == -1, "Vine A clears grip on release")
	var moved_after_release := false
	for _frame in range(50):
		vine_a.step_physics(STEP)
		if absf(vine_a.get_tip_world_position().x - release_tip_x) > 8.0:
			moved_after_release = true
	_expect(moved_after_release, "Released vine swings back naturally with momentum")

	player.global_position = Vector2(-24.0, -20.0)
	rope.track_attachable(handle_b)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Chaining X grabs Vine B directly")
	_expect(rope.end_body == handle_b and not rope.line.visible, "Vine B acts directly as rope")
	rope.detach()

	# Normal tree attachment restores visible Rope Line2D.
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(player.global_position.x + 20.0, 120.0)
	root.add_child(tree)
	await physics_frame
	var tree_anchor := tree.get_node("RopeAnchorBody") as TreeRopeAnchor
	rope.track_attachable(tree_anchor)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Attaching X to a normal tree still works")
	rope._physics_process(STEP)
	_expect(rope.line.visible, "Normal tree rope restores visible Rope Line2D")
	rope.detach()

	tree.free()
	player.free()
	vine_a.free()
	vine_b.free()


func _test_tip_grab_has_zero_bounce_and_zero_downward_expansion() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -160.0)
	vine.vine_length = 128.0
	vine.segment_count = 8
	vine.wind_strength = 0.0
	root.add_child(vine)

	var player := PlayerScene.instantiate() as Player
	# Place player so hands (position + rope_origin) sit at 132 px below anchor (tip + 4 px).
	player.position = Vector2(200.0, 22.0)
	root.add_child(player)
	await physics_frame
	player.global_position = Vector2(200.0, 22.0)
	player.velocity = Vector2(0.0, 320.0)

	var handle := vine.get_rope_handle()
	var rope := player.rope
	rope.track_attachable(handle)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Tip-edge X grab attaches cleanly")
	_expect(
		rope.get_rest_length() <= vine.vine_length + 0.01,
		"Rest length stays strictly <= vine_length (got %.1f vs %.1f)" % [rope.get_rest_length(), vine.vine_length]
	)

	var start_y := player.global_position.y
	var min_vy := 0.0
	var max_upward_travel := 0.0
	var max_tip_dist := 0.0
	for _frame in range(55):
		player.velocity.y += player.gravity * STEP
		player.velocity = Rope.constrain_attached_velocity(player, player.velocity, STEP)
		player.global_position += player.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
		min_vy = minf(min_vy, player.velocity.y)
		max_upward_travel = maxf(max_upward_travel, start_y - player.global_position.y)
		max_tip_dist = maxf(max_tip_dist, vine.global_position.distance_to(vine.get_tip_world_position()))

	_expect(rope.active, "Tip-edge fast-fall grab stays attached without snapping")
	_expect(min_vy > -30.0, "Tip-edge vine grab never bounces player upward (min_vy=%.1f)" % min_vy)
	_expect(max_upward_travel < 4.0, "Tip-edge grab settles calmly without bouncing up")
	_expect(
		max_tip_dist <= vine.vine_length + 10.0,
		"Vine does not weirdly expand past vine_length (max_dist=%.1f vs %.1f)" % [max_tip_dist, vine.vine_length]
	)

	rope.detach()
	player.free()
	vine.free()


func _test_rigid_climb_up_down_and_low_stretch() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -160.0)
	vine.vine_length = 140.0
	vine.segment_count = 8
	vine.wind_strength = 0.0
	vine.grab_snap_seconds = 0.0
	root.add_child(vine)

	var player := PlayerScene.instantiate() as Player
	# Hands at y = -28 -> 132 px below anchor.
	player.position = Vector2(200.0, 22.0)
	root.add_child(player)
	await physics_frame

	var handle := vine.get_rope_handle()
	var rope := player.rope
	rope.track_attachable(handle)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Grab vine for rigid climb & stretch test")

	player.velocity = Vector2(0.0, 260.0)
	var max_stretch := 0.0
	for _f in range(30):
		player.velocity.y += player.gravity * STEP
		player.velocity = Rope.constrain_attached_velocity(player, player.velocity, STEP)
		player.global_position += player.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
		var dist := vine.global_position.distance_to(player.rope_origin.global_position)
		max_stretch = maxf(max_stretch, dist - rope.get_rest_length())
	_expect(rope.active, "Stiff vine catches fall without snapping")
	_expect(
		max_stretch <= 5.5,
		"Vine stays firm and non-stretchy under load (max_stretch=%.2f px)" % max_stretch
	)

	var max_tail_sway_x := 0.0
	for _f in range(60):
		rope.adjust_length(true, false, STEP)
		player.velocity.y += player.gravity * STEP
		player.velocity = Rope.constrain_attached_velocity(player, player.velocity, STEP)
		player.global_position += player.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
		max_tail_sway_x = maxf(max_tail_sway_x, absf(vine.get_tip_world_position().x - vine.global_position.x))
	for _f in range(60):
		rope.adjust_length(false, true, STEP)
		player.velocity.y += player.gravity * STEP
		player.velocity = Rope.constrain_attached_velocity(player, player.velocity, STEP)
		player.global_position += player.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
		max_tail_sway_x = maxf(max_tail_sway_x, absf(vine.get_tip_world_position().x - vine.global_position.x))

	_expect(
		max_tail_sway_x < 10.0,
		"Climbing up and sliding down keeps bottom tail calm and rigid (max_sway_x=%.2f px)" % max_tail_sway_x
	)

	rope.detach()
	player.free()
	vine.free()


func _test_rotten_one_swing_vine_snaps_and_regrows() -> void:
	var vine := RottenVineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -160.0)
	vine.rotten_snap_seconds = 0.45
	vine.rotten_regrow_seconds = 0.8
	vine.wind_strength = 0.0
	root.add_child(vine)

	var player := PlayerScene.instantiate() as Player
	root.add_child(player)
	await physics_frame
	var rotten_grab_pt := vine.get_points_world()[6]
	player.global_position = rotten_grab_pt - player.rope_origin.position

	var snapped_count := [0]
	var regrown_count := [0]
	vine.vine_snapped.connect(func(_v: SwingingVine) -> void: snapped_count[0] += 1)
	vine.vine_regrown.connect(func(_v: SwingingVine) -> void: regrown_count[0] += 1)

	_expect(vine.rotten_enabled, "Rotten vine scene enables rotten_enabled")
	_expect(vine.vine_style == SwingingVine.VineStyle.ROTTEN_DRY, "Rotten vine uses ROTTEN_DRY style")
	_expect(
		vine.pre_bend_angle_degrees <= -20.0,
		"Rotten vine defaults to leaning toward a left start for forward swing (got %.1f)" % vine.pre_bend_angle_degrees
	)
	_expect(vine.get_rotten_state() == SwingingVine.RottenState.INTACT, "Rotten vine starts INTACT")

	var handle := vine.get_rope_handle()
	var rope := player.rope
	rope.track_attachable(handle)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Player grabs rotten vine for one swing")
	_expect(
		vine.get_rotten_state() == SwingingVine.RottenState.CREAKING,
		"Grabbing rotten vine immediately arms CREAKING countdown"
	)

	# Step until the snap timer expires -> must cleanly detach rope, disable grab, and emit signal!
	for _f in range(40):
		vine.step_physics(STEP)
		rope._physics_process(STEP)
	_expect(
		vine.get_rotten_state() == SwingingVine.RottenState.SNAPPED and vine.is_snapped(),
		"Rotten vine snaps cleanly after rotten_snap_seconds"
	)
	_expect(not rope.active, "Snapping rotten vine detaches active rope cleanly")
	_expect(snapped_count[0] == 1, "Rotten vine emits vine_snapped once")
	_expect(
		not vine.can_rope_attach_from(player.rope_origin.global_position),
		"Snapped rotten vine cannot be re-grabbed while broken"
	)

	# Step past regrow timer -> vine regrows and becomes grabbable again!
	for _f in range(95):
		vine.step_physics(STEP)
	_expect(
		vine.get_rotten_state() == SwingingVine.RottenState.INTACT and not vine.is_snapped(),
		"Rotten vine regrows cleanly back to INTACT after rotten_regrow_seconds"
	)
	_expect(regrown_count[0] == 1, "Rotten vine emits vine_regrown once")
	_expect(
		vine.can_rope_attach_from(player.rope_origin.global_position),
		"Regrown rotten vine can be grabbed again"
	)

	# Verify releasing EARLY still finishes snapping (true one-swing vine!).
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Grab regrown rotten vine")
	_expect(rope.detach_endpoint(Rope.END_X), "Release rotten vine early")
	for _f in range(40):
		vine.step_physics(STEP)
	_expect(
		vine.is_snapped(),
		"Even if player releases early, armed rotten vine still snaps behind them (one swing only)"
	)

	player.free()
	vine.free()


func _test_prebent_momentum_vine_and_colorful_variants() -> void:
	# 1. Pre-bent vine leans left (-32 deg, toward a left start) at rest and boosts forward rightward swing momentum on grab!
	var prebent := PreBentVineScene.instantiate() as SwingingVine
	prebent.position = Vector2(200.0, -160.0)
	prebent.wind_strength = 0.0
	root.add_child(prebent)
	await physics_frame

	_expect(
		prebent.pre_bend_angle_degrees < -20.0,
		"Pre-bent vine scene configures negative pre_bend_angle_degrees toward left start"
	)
	for _f in range(30):
		prebent.step_physics(STEP)
	var prebent_tip := prebent.get_tip_world_position()
	_expect(
		prebent_tip.x < prebent.global_position.x - 35.0,
		"Idle pre-bent vine holds its arched lean toward the left start (dx=%.1f)" % (prebent_tip.x - prebent.global_position.x)
	)

	var player := PlayerScene.instantiate() as Player
	root.add_child(player)
	await physics_frame
	# Position airborne player's hands right on the arched pre-bent vine!
	var grab_pt := prebent.get_points_world()[6]
	player.global_position = grab_pt - player.rope_origin.position
	player.velocity = Vector2(180.0, -20.0)

	var speed_before := player.velocity.x
	var handle := prebent.get_rope_handle()
	player.rope.track_attachable(handle)
	_expect(player.rope.toggle_closest_endpoint(Rope.END_X), "Airborne player grabs pre-bent vine")
	_expect(
		player.velocity.x > speed_before + 35.0,
		"Pre-bent vine preserves & boosts forward rightward swing momentum on grab (vx %.1f -> %.1f)" % [
			speed_before, player.velocity.x
		]
	)
	player.rope.detach()
	player.free()
	prebent.free()

	# 2. Verify Pre-bent Rotten combo + all 3 colorful blossom variants instantiate & texture cleanly!
	var variant_scenes := [
		[RottenPreBentVineScene, SwingingVine.VineStyle.ROTTEN_DRY, true, true],
		[HibiscusVineScene, SwingingVine.VineStyle.BLOOMING_HIBISCUS, false, false],
		[OrchidVineScene, SwingingVine.VineStyle.ORCHID_VIOLET, false, false],
		[GoldenVineScene, SwingingVine.VineStyle.SUNBURST_GOLDEN, false, false],
	]
	for entry in variant_scenes:
		var packed: PackedScene = entry[0]
		var expected_style: int = entry[1]
		var expect_rotten: bool = entry[2]
		var expect_prebent: bool = entry[3]
		var v := packed.instantiate() as SwingingVine
		root.add_child(v)
		await physics_frame
		_expect(v.vine_style == expected_style, "%s loads with expected VineStyle" % v.name)
		_expect(v.rotten_enabled == expect_rotten, "%s sets expected rotten_enabled" % v.name)
		if expect_prebent:
			_expect(v.pre_bend_angle_degrees <= -20.0, "%s is pre-bent toward left start" % v.name)
		_expect(v.get_vine_line().texture != null and v.get_leaf_sprites().size() >= 4, "%s renders textured stem & leaves" % v.name)
		v.step_physics(STEP)
		v.free()


func _test_direct_s_vine_transfer_to_box_and_tree_tie() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(180.0, -160.0)
	vine.vine_length = 160.0
	vine.segment_count = 8
	vine.wind_strength = 0.0
	vine.grab_snap_seconds = 0.0
	root.add_child(vine)

	var actor := CharacterBody2D.new()
	actor.position = Vector2(175.0, -25.0) # 135 px below anchor, 5 px from stem
	root.add_child(actor)
	var rope := _make_test_rope(actor)

	var box := MovableBoxScene.instantiate() as CharacterBody2D
	box.position = Vector2(140.0, -5.0)
	root.add_child(box)
	await physics_frame

	var handle := vine.get_rope_handle()
	rope.track_attachable(handle)
	rope.track_attachable(box)

	_expect(rope.toggle_closest_endpoint(Rope.END_X), "X grabs vine directly")
	_expect(not rope.line.visible, "Rope Line2D hidden while player holds vine")
	_expect(rope.toggle_closest_endpoint(Rope.END_S), "S transfers vine directly onto movable box")
	_expect(
		not rope.is_player_endpoint() and rope.start_body == box and rope.end_body == handle,
		"Box hangs directly from the vine while player is free"
	)
	_expect(not rope.line.visible, "Rope Line2D stays hidden while vine hangs box")

	var box_start_y := box.global_position.y
	for _f in range(50):
		rope.adjust_length(true, false, STEP)
		box.velocity = Rope.constrain_attached_velocity(box, Vector2.ZERO, STEP)
		box.global_position += box.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
	_expect(
		box.global_position.y < box_start_y - 10.0,
		"Reeling the vine up hoists the attached box upward (dy=%.1f)" % (box.global_position.y - box_start_y)
	)
	var box_attach_node := box.call("get_rope_attach_point") as Node2D
	var box_attach_pos: Vector2 = box_attach_node.global_position
	_expect(
		vine.get_grab_world_position().distance_to(box_attach_pos) < 1.5,
		"Vine gripped point stays wrapped right on the hoisted box"
	)
	rope.detach()
	box.free()
	await physics_frame

	# Grab vine with S first, pull toward a tree within vine_length, and tie directly onto the tree!
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(95.0, 40.0)
	root.add_child(tree)
	await physics_frame
	var tree_anchor := tree.get_node("RopeAnchorBody") as TreeRopeAnchor

	actor.global_position = Vector2(175.0, -35.0)
	rope.track_attachable(handle)
	_expect(rope.toggle_closest_endpoint(Rope.END_S), "Quick S grabs vine directly into hands")
	_expect(not rope.line.visible, "Rope Line2D hidden while holding vine with S")

	for _f in range(25):
		actor.velocity = Rope.constrain_attached_velocity(actor, Vector2(-180.0, 0.0), STEP)
		actor.global_position += actor.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)

	rope.track_attachable(tree_anchor)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "X ties the held vine directly onto the tree")
	_expect(
		not rope.is_player_endpoint() and rope.start_body == handle and rope.end_body == tree_anchor,
		"Vine stays tied directly from its ceiling anchor to the tree"
	)
	_expect(not rope.line.visible, "Rope Line2D stays hidden while vine is tied to tree")

	for _f in range(15):
		vine.step_physics(STEP)
		rope._physics_process(STEP)
	var tied_tip_x := vine.get_tip_world_position().x
	_expect(tied_tip_x < vine.global_position.x - 35.0, "Tied vine stays stretched over to the tree")

	rope.detach()
	_expect(vine.get_attached_segment_index() == -1, "Untying releases vine cleanly")
	for _f in range(45):
		vine.step_physics(STEP)
	_expect(
		vine.get_tip_world_position().x > tied_tip_x + 15.0,
		"Untied vine swings back freely under gravity"
	)

	rope.free()
	actor.free()
	tree.free()
	vine.free()


func _test_path_to_jungle_vines_and_clean_exit() -> void:
	var scene := PathToJungleScene.instantiate()
	root.add_child(scene)
	await physics_frame
	await process_frame

	var vines: Array[SwingingVine] = []
	for child in scene.get_children():
		if child is SwingingVine:
			vines.append(child as SwingingVine)

	_expect(vines.size() >= 6, "path_to_jungle.tscn showcases vine variations (found %d)" % vines.size())
	var has_rotten := false
	var has_prebent := false
	var has_colorful := false
	for v in vines:
		_expect(v.get_point_count() >= 5, "Placed vine %s initialized Verlet points" % v.name)
		_expect(v.get_vine_line().width >= 4.0, "Placed vine %s has chunky visual width" % v.name)
		_expect(v.get_rope_handle().collision_layer == 256, "Placed vine %s handle stays on Layer 9" % v.name)
		if v.rotten_enabled:
			has_rotten = true
			_expect(
				v.pre_bend_angle_degrees >= 24.0,
				"path_to_jungle rotten vine %s leans toward east start (+X) so player swings forward west (got %.1f)" % [v.name, v.pre_bend_angle_degrees]
			)
		_expect(
			v.pre_bend_angle_degrees > 0.0,
			"path_to_jungle vine %s leans toward east start (+X) so player swings forward west (got %.1f)" % [v.name, v.pre_bend_angle_degrees]
		)
		if absf(v.pre_bend_angle_degrees) >= 15.0:
			has_prebent = true
		if (
			v.vine_style == SwingingVine.VineStyle.BLOOMING_HIBISCUS
			or v.vine_style == SwingingVine.VineStyle.ORCHID_VIOLET
			or v.vine_style == SwingingVine.VineStyle.SUNBURST_GOLDEN
		):
			has_colorful = true
	_expect(has_rotten and has_prebent and has_colorful, "path_to_jungle includes rotten, pre-bent, and colorful vines")

	for _i in range(10):
		await physics_frame

	scene.queue_free()
	await process_frame


func _make_test_rope(actor: Node2D) -> Rope:
	var rope := Rope.new()
	var line := Line2D.new()
	line.name = "Line2D"
	rope.add_child(line)
	var preview := Line2D.new()
	preview.name = "ThrowPreview"
	rope.add_child(preview)
	var throw_end := Polygon2D.new()
	throw_end.name = "ThrowEnd"
	rope.add_child(throw_end)
	root.add_child(rope)
	rope.configure(actor, actor, null)
	return rope
