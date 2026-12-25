extends SceneTree

const VineScene: PackedScene = preload("res://scenes/things/swinging_vine.tscn")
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

	await _test_verlet_chain_init_pin_sway_and_stability()
	await _test_chunky_pixel_art_visuals_and_leaf_tracking()
	await _test_layer9_collision_live_colliders_and_reach_gating()
	await _test_direct_x_vine_as_rope_swing_climb_chain_and_release()
	await _test_max_range_grab_has_zero_bounce()
	await _test_direct_s_vine_transfer_to_box_and_tree_tie()
	await _test_path_to_jungle_vines_and_clean_exit()

	if _failures.is_empty():
		print("SWINGING_VINE_ROPE_RUNTIME_OK (7 tests)")
		quit(0)
	else:
		for msg in _failures:
			push_error(msg)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_verlet_chain_init_pin_sway_and_stability() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(120.0, -40.0)
	vine.vine_length = 220.0
	vine.segment_count = 11
	vine.wind_strength = 1.2
	root.add_child(vine)
	await physics_frame

	_expect(vine.get_point_count() == 12, "Verlet chain initializes with segment_count + 1 points")
	var initial_points := vine.get_points_world()
	_expect(
		initial_points[0].distance_to(vine.global_position) < 0.01,
		"points[0] is pinned at the top anchor"
	)
	var initial_span := initial_points[0].distance_to(initial_points[initial_points.size() - 1])
	_expect(
		absf(initial_span - 220.0) < 2.0,
		"Verlet chain initializes at expected vine_length (got %.2f)" % initial_span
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
		max_tip_sway_x > 1.5 and max_tip_sway_x < 120.0,
		"Ambient wind sway bends the hanging vine smoothly (max_tip_sway_x=%.2f)" % max_tip_sway_x
	)

	vine.free()


func _test_chunky_pixel_art_visuals_and_leaf_tracking() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(0.0, 0.0)
	vine.vine_length = 200.0
	vine.segment_count = 10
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
	_expect(
		vine_line.width_curve != null,
		"VineLine uses a subtle tapering width_curve"
	)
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

	vine.apply_segment_impulse(6, Vector2(360.0, 0.0))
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

	vine.vine_length = 160.0
	vine.segment_count = 8
	vine.vine_width = 6.0
	vine.leaf_count = 4
	vine.tint_color = Color(0.85, 1.0, 0.82, 1.0)
	_expect(vine.get_point_count() == 9, "Changing segment_count rebuilds Verlet chain")
	_expect(vine.get_leaf_sprites().size() == 4, "Changing leaf_count rebuilds leaves")
	_expect(is_equal_approx(vine_line.width, 6.0), "Changing vine_width updates Line2D")

	vine.free()


func _test_layer9_collision_live_colliders_and_reach_gating() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -100.0)
	vine.vine_length = 200.0
	vine.segment_count = 10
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
	_expect(
		bool(handle.call("replaces_rope_visual")),
		"VineRopeHandle replaces Rope's own Line2D so the vine itself is the rope"
	)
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

	var resolved_direct := vine.resolve_rope_attach_world_position(vine.get_tip_world_position())
	_expect(
		resolved_direct.distance_to(vine.get_tip_world_position()) < 2.0,
		"SwingingVine.resolve_rope_attach_world_position resolves to closest Verlet segment"
	)
	_expect(
		vine.get_rope_attach_point() == handle.get_rope_attach_point(),
		"SwingingVine.get_rope_attach_point returns ceiling RopeAttachPoint marker"
	)

	# Bend the vine sharply to the right and verify segment CollisionShape2Ds follow the live chain.
	for _i in range(25):
		vine.apply_segment_impulse(8, Vector2(180.0, -30.0))
		vine.step_physics(STEP)
	await physics_frame

	var tip_world := vine.get_tip_world_position()
	var lowest_col := handle.get_node_or_null("VineSegmentShape_9") as CollisionShape2D
	_expect(lowest_col != null, "Live segment CollisionShape2D exists on VineRopeHandle")
	if lowest_col != null:
		var pts := vine.get_points_world()
		var expected_mid := (pts[9] + pts[10]) * 0.5
		_expect(
			lowest_col.global_position.distance_to(expected_mid) < 1.5,
			"Segment collider tracks live bent Verlet segment"
		)
		_expect(
			absf(lowest_col.global_position.x - vine.global_position.x) > 25.0,
			"Bent vine collider moved off the resting straight-down line"
		)

	# Out-of-reach throw (> vine_length + throw_grab_margin) must NOT attach a separate rope string to the vine!
	var far_actor := CharacterBody2D.new()
	far_actor.position = Vector2(vine.global_position.x - 360.0, 20.0)
	root.add_child(far_actor)
	var far_rope := _make_test_rope(far_actor)
	_expect(
		not far_rope.is_valid_throw_target(Rope.END_X, handle),
		"Out-of-reach X throw does NOT tie a separate rope onto a faraway vine"
	)
	_expect(
		not far_rope.is_valid_throw_target(Rope.END_S, handle),
		"Out-of-reach S throw passes past a faraway vine"
	)
	far_rope.free()
	far_actor.free()

	# In-reach throw (within vine_length + throw_grab_margin) grabs the vine directly AS the rope!
	var near_actor := CharacterBody2D.new()
	near_actor.position = Vector2(tip_world.x - 95.0, tip_world.y - 10.0)
	root.add_child(near_actor)
	var near_rope := _make_test_rope(near_actor)
	near_rope.throw_angle_degrees = 20.0
	near_rope.minimum_throw_speed = 500.0
	near_rope.maximum_throw_speed = 500.0
	await physics_frame

	_expect(near_rope.begin_endpoint_gesture(Rope.END_X, 1.0), "In-reach X grab throw begins")
	near_rope._throw_controller._charge_elapsed = near_rope.full_charge_seconds
	near_rope._throw_controller._charge_started_msec = Time.get_ticks_msec() - int(near_rope.full_charge_seconds * 1000.0)
	_expect(near_rope.release_endpoint_gesture(Rope.END_X), "In-reach X grab throw launches")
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


func _test_direct_x_vine_as_rope_swing_climb_chain_and_release() -> void:
	var vine_a := VineScene.instantiate() as SwingingVine
	vine_a.position = Vector2(200.0, -160.0)
	vine_a.vine_length = 200.0
	vine_a.segment_count = 10
	vine_a.wind_strength = 0.0
	vine_a.grab_snap_seconds = 0.04
	root.add_child(vine_a)

	var vine_b := VineScene.instantiate() as SwingingVine
	vine_b.position = Vector2(-120.0, -160.0)
	vine_b.vine_length = 200.0
	vine_b.segment_count = 10
	vine_b.wind_strength = 0.0
	root.add_child(vine_b)

	var player := PlayerScene.instantiate() as Player
	# Player hands (RopeOrigin = position + (1, -33)) sit ~145 px from Vine A's ceiling anchor
	player.position = Vector2(280.0, -8.0)
	root.add_child(player)
	await physics_frame

	var handle_a := vine_a.get_rope_handle()
	var handle_b := vine_b.get_rope_handle()
	var rope := player.rope
	rope.track_attachable(handle_a)

	# 1. Quick-attach X grabs the vine directly AS the rope!
	var hands_before := player.rope_origin.global_position
	var expected_grab_dist := vine_a.global_position.distance_to(hands_before)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Quick-attach X grabs Vine A directly")
	_expect(
		rope.end_body == handle_a and rope.end_visual_point == handle_a.get_rope_attach_point(),
		"Rope anchors directly on Vine A's ceiling pivot points[0]"
	)
	_expect(
		not rope.line.visible and rope.line.get_point_count() == 0,
		"Player Rope Line2D is hidden while swinging on the vine (no rope-to-vine string!)"
	)
	_expect(
		absf(rope.get_rest_length() - expected_grab_dist) < 2.0,
		"Direct vine grab uses exact hand distance (%.1f vs %.1f), no +60px rope slack" % [
			rope.get_rest_length(), expected_grab_dist
		]
	)
	var k := vine_a.get_attached_segment_index()
	_expect(k >= 6 and k <= 9, "Gripped segment k=%d leaves a hanging leafy tail below hands" % k)

	# 2. Simulate swinging left across the gap with active left swing input.
	var min_player_x := player.global_position.x
	var max_hand_gap := 0.0
	var tail_trailed := false
	player.velocity = Vector2(-150.0, 20.0)
	for frame_idx in range(110):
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
		var pts := vine_a.get_points_world()
		var live_k := vine_a.get_attached_segment_index()
		if frame_idx >= 5:
			var hand_gap := pts[live_k].distance_to(player.rope_origin.global_position)
			max_hand_gap = maxf(max_hand_gap, hand_gap)
		if live_k < pts.size() - 1:
			if pts[pts.size() - 1].distance_to(pts[live_k]) > 15.0:
				tail_trailed = true

	_expect(rope.active, "Player swings smoothly across on the vine without snapping")
	_expect(not rope.line.visible, "Rope Line2D stays hidden for the entire vine swing")
	_expect(
		min_player_x < vine_a.global_position.x - 60.0,
		"Player swings cleanly across past Vine A's center (min_x=%.1f vs anchor_x=%.1f)" % [
			min_player_x, vine_a.global_position.x
		]
	)
	_expect(
		max_hand_gap < 1.5,
		"Vine gripped segment stays locked straight in the player's hands (max_gap=%.2f)" % max_hand_gap
	)
	_expect(tail_trailed, "Vine tail k+1..N-1 trails freely below the player's hands")

	# 3. Climbing UP shifts grip segment k upward; sliding DOWN clamps cleanly to vine_length!
	var k_before_climb := vine_a.get_attached_segment_index()
	rope.adjust_length(true, false, 0.9)
	vine_a.step_physics(STEP)
	var k_after_climb := vine_a.get_attached_segment_index()
	_expect(
		k_after_climb < k_before_climb,
		"Holding Up climbs up the vine (segment %d -> %d)" % [k_before_climb, k_after_climb]
	)

	rope.adjust_length(false, true, 5.0)
	vine_a.step_physics(STEP)
	_expect(
		rope.get_rest_length() <= vine_a.vine_length + 0.01,
		"Holding Down slides down the vine and stops at vine_length (got %.1f vs %.1f)" % [
			rope.get_rest_length(), vine_a.vine_length
		]
	)
	_expect(
		vine_a.get_attached_segment_index() == vine_a.segment_count,
		"Sliding all the way down moves grip cleanly to the vine tip"
	)

	# 4. Release Vine A -> vine keeps swing momentum and clears grip cleanly.
	var release_tip_x := vine_a.get_tip_world_position().x
	_expect(rope.detach_endpoint(Rope.END_X), "Detaching X releases Vine A")
	_expect(vine_a.get_attached_segment_index() == -1, "Vine A clears attached segment on release")
	var moved_after_release := false
	var release_finite := true
	for _frame in range(60):
		vine_a.step_physics(STEP)
		var pts := vine_a.get_points_world()
		for p in pts:
			if not p.is_finite():
				release_finite = false
		if absf(pts[pts.size() - 1].x - release_tip_x) > 10.0:
			moved_after_release = true
	_expect(release_finite, "Released vine swings with finite positions")
	_expect(moved_after_release, "Released vine swings back naturally with momentum")

	# 5. Chain from Vine A to Vine B directly as the rope!
	player.global_position = Vector2(-95.0, -10.0)
	rope.track_attachable(handle_b)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Chaining X grabs Vine B directly")
	_expect(
		rope.end_body == handle_b and not rope.line.visible,
		"Vine B acts directly as the rope after chaining from Vine A"
	)
	rope.detach()

	# 6. Verify normal tree attachment afterward restores visible Rope Line2D!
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


func _test_max_range_grab_has_zero_bounce() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(200.0, -160.0)
	vine.vine_length = 200.0
	vine.segment_count = 10
	vine.wind_strength = 0.0
	root.add_child(vine)

	var player := PlayerScene.instantiate() as Player
	# Grab at max reach while falling fast: hands sit 232 px below anchor (32 px past vine_length!).
	player.position = Vector2(200.0, 105.0)
	player.velocity = Vector2(0.0, 420.0)
	root.add_child(player)
	await physics_frame

	var handle := vine.get_rope_handle()
	var rope := player.rope
	rope.track_attachable(handle)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Max-range X grab attaches cleanly")

	var start_y := player.global_position.y
	var min_vy := 0.0
	var max_upward_travel := 0.0
	for _frame in range(60):
		player.velocity.y += player.gravity * STEP
		player.velocity = Rope.constrain_attached_velocity(player, player.velocity, STEP)
		player.global_position += player.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
		min_vy = minf(min_vy, player.velocity.y)
		max_upward_travel = maxf(max_upward_travel, start_y - player.global_position.y)

	_expect(rope.active, "Max-range fast-fall grab stays attached without snapping")
	_expect(
		min_vy > -30.0,
		"Max-range vine grab never slingshots/bounces player upward (min_vy=%.1f)" % min_vy
	)
	_expect(
		max_upward_travel < 3.0,
		"Max-range vine grab settles calmly without bouncing up (upward_travel=%.2f px)" % max_upward_travel
	)

	rope.detach()
	player.free()
	vine.free()


func _test_direct_s_vine_transfer_to_box_and_tree_tie() -> void:
	var vine := VineScene.instantiate() as SwingingVine
	vine.position = Vector2(180.0, -160.0)
	vine.vine_length = 220.0
	vine.segment_count = 11
	vine.wind_strength = 0.0
	vine.grab_snap_seconds = 0.0
	root.add_child(vine)

	var actor := CharacterBody2D.new()
	actor.position = Vector2(170.0, 20.0)
	root.add_child(actor)
	var rope := _make_test_rope(actor)

	var box := MovableBoxScene.instantiate() as CharacterBody2D
	box.position = Vector2(120.0, 40.0)
	root.add_child(box)
	await physics_frame

	var handle := vine.get_rope_handle()
	rope.track_attachable(handle)
	rope.track_attachable(box)

	# 1. Grab vine (X) then tap S on movable box -> vine transfers directly onto the box!
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "X grabs vine directly")
	_expect(not rope.line.visible, "Rope Line2D hidden while player holds vine")
	_expect(rope.toggle_closest_endpoint(Rope.END_S), "S transfers the vine directly onto the movable box")
	_expect(
		not rope.is_player_endpoint() and rope.start_body == box and rope.end_body == handle,
		"Box hangs directly from the vine while player is free"
	)
	_expect(not rope.line.visible, "Rope Line2D stays hidden while the vine itself hangs the box")

	var box_start_y := box.global_position.y
	for _f in range(60):
		rope.adjust_length(true, false, STEP)
		box.velocity = Rope.constrain_attached_velocity(box, Vector2.ZERO, STEP)
		box.global_position += box.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
	_expect(
		box.global_position.y < box_start_y - 10.0,
		"Reeling the vine up hoists the attached box upward (dy=%.1f)" % (box.global_position.y - box_start_y)
	)
	var box_k := vine.get_attached_segment_index()
	var box_attach_node := box.call("get_rope_attach_point") as Node2D
	var box_attach_pos: Vector2 = box_attach_node.global_position
	_expect(
		vine.get_points_world()[box_k].distance_to(box_attach_pos) < 1.5,
		"Vine gripped segment stays wrapped right on the hoisted box"
	)
	rope.detach()

	# 2. Grab vine with S first, pull toward a tree, and tie directly onto the tree with X!
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(60.0, 100.0)
	root.add_child(tree)
	await physics_frame
	var tree_anchor := tree.get_node("RopeAnchorBody") as TreeRopeAnchor

	actor.global_position = Vector2(165.0, 10.0)
	rope.track_attachable(handle)
	_expect(rope.toggle_closest_endpoint(Rope.END_S), "Quick S grabs vine directly into player's hands")
	_expect(not rope.line.visible, "Rope Line2D hidden while holding vine with S")

	# Walk left toward the tree within vine_length.
	for _f in range(30):
		actor.velocity = Rope.constrain_attached_velocity(actor, Vector2(-180.0, 0.0), STEP)
		actor.global_position += actor.velocity * STEP
		vine.step_physics(STEP)
		rope._physics_process(STEP)
	var held_k := vine.get_attached_segment_index()
	_expect(
		vine.get_points_world()[held_k].x < vine.global_position.x - 40.0,
		"Walking away while holding vine with S bends the vine directly with the player"
	)

	rope.track_attachable(tree_anchor)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "X ties the held vine directly onto the tree")
	_expect(
		not rope.is_player_endpoint() and rope.start_body == handle and rope.end_body == tree_anchor,
		"Vine stays tied directly from its ceiling anchor to the tree"
	)
	_expect(not rope.line.visible, "Rope Line2D stays hidden while the vine is tied to the tree")

	for _f in range(20):
		vine.step_physics(STEP)
		rope._physics_process(STEP)
	var tied_k := vine.get_attached_segment_index()
	var tied_x := vine.get_points_world()[tied_k].x
	_expect(
		tied_x < vine.global_position.x - 40.0,
		"Tied vine stays stretched over to the tree anchor"
	)

	var rope_children_before := rope.get_child_count()
	rope.detach()
	_expect(vine.get_attached_segment_index() == -1, "Untying releases vine cleanly")
	_expect(
		rope.get_child_count() <= rope_children_before,
		"Attaching/detaching vine ropes leaks zero temporary markers"
	)
	for _f in range(45):
		vine.step_physics(STEP)
	_expect(
		vine.get_points_world()[tied_k].x > tied_x + 15.0,
		"Untied vine swings back freely under gravity"
	)

	box.free()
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

	_expect(vines.size() >= 3, "path_to_jungle.tscn includes example SwingingVine instances (found %d)" % vines.size())
	for v in vines:
		_expect(v.get_point_count() >= 5, "Placed vine %s initialized Verlet points" % v.name)
		_expect(v.get_vine_line().width >= 4.0, "Placed vine %s has chunky visual width" % v.name)
		_expect(v.get_rope_handle().collision_layer == 256, "Placed vine %s handle stays on Layer 9" % v.name)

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
