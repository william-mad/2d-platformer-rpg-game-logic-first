extends SceneTree

const TreeScene: PackedScene = preload("res://scenes/art/props/tree.tscn")
const PlayerScene: PackedScene = preload("res://player/player.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var progression := root.get_node_or_null("ProgressionSystem")
	if progression != null and progression.has_method("unlock_field_abilities_for_testing"):
		progression.call("unlock_field_abilities_for_testing")
	await _test_tree_rope_anchor_is_rope_only_and_triggers_wind()
	await _test_x_press_attaches_at_player_position_not_tree_base()
	await _test_x_throw_latches_tree_and_s_throw_passes_through_tree()
	await _test_tree_top_canopy_hide_anim_and_airborne_player_hide()
	await _test_camera_smoothing_and_chair_sit_settle()
	await _test_fence_trees_disable_trunk_rope_collision()
	await _test_background_stays_locked_during_canopy_hide_and_fast_camera()

	if _failures.is_empty():
		print("TREE_ROPE_AND_CANOPY_HIDE_RUNTIME_OK (7 tests)")
		quit(0)
	else:
		for msg in _failures:
			push_error(msg)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_tree_rope_anchor_is_rope_only_and_triggers_wind() -> void:
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(120.0, 0.0)
	root.add_child(tree)
	await physics_frame

	var anchor := tree.get_node_or_null("RopeAnchorBody") as TreeRopeAnchor
	_expect(anchor != null, "Tree has RopeAnchorBody")
	_expect(anchor.collision_layer == 256, "Tree rope anchor is strictly on Layer 9 (rope attachable)")
	_expect(anchor.collision_mask == 0, "Tree rope anchor collides with nothing")
	_expect(anchor.is_in_group(&"rope_attachable"), "Tree anchor is in rope_attachable group")
	_expect(anchor.is_in_group(&"rope_anchor_only"), "Tree anchor is marked rope_anchor_only")
	_expect(Rope._is_rope_immovable(anchor), "Tree anchor is immovable for rope physics")
	_expect(anchor.get_node_or_null("TrunkRopeShape") != null, "Tree anchor has trunk shape")
	_expect(anchor.get_node_or_null("CanopyRopeShape") == null, "Wide canopy rope box is removed")
	_expect(anchor.get_node_or_null("CenterBranchRopeShape") != null, "Tree anchor has center crown branch shape")
	_expect(anchor.get_node_or_null("LeftBranchRopeShape") != null, "Tree anchor has left upper branch shape")
	_expect(anchor.get_node_or_null("RightBranchRopeShape") != null, "Tree anchor has right upper branch shape")
	_expect(anchor.get_node_or_null("RopeAttachPoint") is Marker2D, "Tree anchor has RopeAttachPoint marker")

	var player := PlayerScene.instantiate() as Player
	player.position = Vector2(0.0, 0.0)
	root.add_child(player)
	await physics_frame

	_expect((player.collision_mask & anchor.collision_layer) == 0, "Player body ignores tree rope layer")
	var rope_detector := player.get_node("RopeDetector") as Area2D
	_expect(
		(rope_detector.collision_mask & anchor.collision_layer) != 0,
		"Player RopeDetector scans tree rope layer"
	)

	_expect(not tree.is_playing_wind(), "Tree starts calm before rope latch")
	var rope := player.rope
	rope.track_attachable(anchor)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Quick-attach X latches onto tree anchor")
	_expect(tree.is_playing_wind(), "Attaching rope triggers wind gust on tree")
	rope.detach()

	player.free()
	tree.free()


func _test_x_press_attaches_at_player_position_not_tree_base() -> void:
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(120.0, 0.0)
	root.add_child(tree)

	var player := PlayerScene.instantiate() as Player
	# Place player mid-trunk (far above tree base y=0)
	player.position = Vector2(120.0, -140.0)
	root.add_child(player)
	await physics_frame

	var anchor := tree.get_node("RopeAnchorBody") as TreeRopeAnchor
	var rope := player.rope
	rope.track_attachable(anchor)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Pressing X near mid-trunk attaches")
	var attached_pos: Vector2 = rope.end_visual_point.global_position
	var expected_origin: Vector2 = rope.get_throw_origin()
	_expect(
		attached_pos.distance_to(expected_origin) < 20.0,
		"Pressing X attaches near player position (%s), not tree base (got %s)" % [str(expected_origin), str(attached_pos)]
	)
	_expect(attached_pos.y < -120.0, "Mid-trunk X attach stays up at player height, not ground base")
	rope.detach()

	# Place player near the right upper branch and tap X again.
	player.position = Vector2(158.0, -172.0)
	await physics_frame
	rope.track_attachable(anchor)
	_expect(rope.toggle_closest_endpoint(Rope.END_X), "Pressing X near upper branch attaches")
	var branch_pos: Vector2 = rope.end_visual_point.global_position
	_expect(
		branch_pos.distance_to(rope.get_throw_origin()) < 20.0,
		"Pressing X near upper branch attaches right onto the branch where the player is"
	)
	rope.detach()

	player.free()
	tree.free()


func _test_camera_smoothing_and_chair_sit_settle() -> void:
	var player := PlayerScene.instantiate() as Player
	var cam := Camera2D.new()
	cam.name = "Camera2D"
	player.add_child(cam)
	root.add_child(player)
	await physics_frame

	_expect(not cam.position_smoothing_enabled, "Raw Godot subpixel smoothing stays off (pixel-snapped lag owns smoothing)")
	_expect(
		is_equal_approx(player.get_active_camera_smoothing_speed(), player.camera_smoothing_speed),
		"Player starts with default camera smoothing speed"
	)

	var sit_state := player.get_node("States/Sit") as PlayerStateSit
	player.change_state(sit_state)
	_expect(
		is_equal_approx(player.get_active_camera_smoothing_speed(), player.camera_settle_smoothing_speed),
		"Sitting in a chair slows camera smoothing so it glides instead of snapping"
	)

	# Simulate sitting snap offset and verify camera eases on exact integer pixels without jitter.
	player.global_position = Vector2(36.3, 0.0)
	player._process(0.05)
	var effective_x := player.global_position.x + cam.position.x + cam.offset.x
	_expect(
		is_equal_approx(effective_x, roundf(effective_x)),
		"Pixel-snapped smooth camera always lands on exact integer pixels while centering"
	)
	_expect(
		effective_x > 0.0 and effective_x < 36.0,
		"Camera glides partway toward the new seat position instead of snapping"
	)

	# Verify camera smoothing never pushes past limit_bottom during jump or past limit_right during dash,
	# checking Godot's real Camera2D screen center and rendered viewport bounds.
	cam.enabled = true
	cam.make_current()
	cam.position = Vector2(0.0, -50.0)
	cam.limit_left = -1000
	cam.limit_right = 1000
	cam.limit_top = -764
	cam.limit_bottom = 442
	player.global_position = Vector2(900.0, 381.0)
	player.reset_camera_smoothing()
	var vp_size := cam.get_viewport().get_visible_rect().size
	var half_view := vp_size * 0.5
	var max_center_x := float(cam.limit_right) - half_view.x
	var max_center_y := float(cam.limit_bottom) - half_view.y

	# 1) Jump upward near bottom limit & dash left near right wall.
	player.global_position = Vector2(520.0, 180.0)
	player._process(0.016)
	cam.force_update_scroll()
	var screen_center_after_jump := cam.get_screen_center_position()
	var vis_br_after_jump := cam.get_viewport().canvas_transform.affine_inverse() * vp_size
	_expect(
		screen_center_after_jump.y <= max_center_y + 0.01 and vis_br_after_jump.y <= float(cam.limit_bottom) + 0.01,
		"Jumping near ground never pushes camera below limit_bottom (center=%s vis_bottom=%s limit=%s)" % [screen_center_after_jump.y, vis_br_after_jump.y, cam.limit_bottom]
	)
	_expect(
		screen_center_after_jump.x <= max_center_x + 0.01 and vis_br_after_jump.x <= float(cam.limit_right) + 0.01,
		"Dashing away from right wall never pushes camera past limit_right (center=%s vis_right=%s limit=%s)" % [screen_center_after_jump.x, vis_br_after_jump.x, cam.limit_right]
	)

	# 2) Fall back down near bottom limit & dash back right into the wall.
	player.global_position = Vector2(900.0, 381.0)
	player._process(0.016)
	cam.force_update_scroll()
	var screen_center_after_return := cam.get_screen_center_position()
	var vis_br_after_return := cam.get_viewport().canvas_transform.affine_inverse() * vp_size
	_expect(
		screen_center_after_return.y <= max_center_y + 0.01 and vis_br_after_return.y <= float(cam.limit_bottom) + 0.01,
		"Landing near bottom limit never pushes camera below limit_bottom (center=%s vis_bottom=%s)" % [screen_center_after_return.y, vis_br_after_return.y]
	)
	_expect(
		screen_center_after_return.x <= max_center_x + 0.01 and vis_br_after_return.x <= float(cam.limit_right) + 0.01,
		"Dashing back into right wall never pushes camera past limit_right (center=%s vis_right=%s)" % [screen_center_after_return.x, vis_br_after_return.x]
	)

	player.change_state(player.current_state.idle)
	_expect(
		is_equal_approx(player.get_active_camera_smoothing_speed(), player.camera_smoothing_speed),
		"Standing up from chair restores default camera smoothing speed"
	)

	player.free()


func _test_x_throw_latches_tree_and_s_throw_passes_through_tree() -> void:
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(120.0, 0.0)
	root.add_child(tree)

	var mover := CharacterBody2D.new()
	mover.name = "MovableBehindTree"
	mover.position = Vector2(210.0, -70.0)
	mover.collision_layer = 256
	mover.collision_mask = 0
	mover.add_to_group(&"rope_attachable")
	var mover_shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(56.0, 140.0)
	mover_shape.shape = rect
	mover.add_child(mover_shape)
	root.add_child(mover)

	var actor := CharacterBody2D.new()
	actor.position = Vector2(0.0, -40.0)
	root.add_child(actor)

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
	rope.throw_angle_degrees = 30.0
	rope.minimum_throw_speed = 460.0
	rope.maximum_throw_speed = 460.0

	await physics_frame
	await physics_frame

	# Charged X throw hits the tree's RopeAnchorBody and triggers wind.
	var anchor := tree.get_node("RopeAnchorBody") as TreeRopeAnchor
	_expect(rope.begin_endpoint_gesture(Rope.END_X, 1.0), "X throw begins")
	rope._throw_controller._charge_elapsed = rope.full_charge_seconds
	rope._throw_controller._charge_started_msec = Time.get_ticks_msec() - int(rope.full_charge_seconds * 1000.0)
	_expect(rope.release_endpoint_gesture(Rope.END_X), "X throw launches")
	for _i in 60:
		rope._physics_process(0.05)
		if rope.active:
			break
	_expect(rope.active, "Thrown X rope attaches to tree")
	_expect(rope.end_body == anchor, "Thrown X rope anchors onto tree RopeAnchorBody")
	_expect(tree.is_playing_wind(), "Thrown X rope triggers tree wind gust")
	rope.detach()

	# Charged S throw passes right through the background tree to latch onto mover behind it.
	_expect(rope.begin_endpoint_gesture(Rope.END_S, 1.0), "S throw begins")
	rope._throw_controller._charge_elapsed = rope.full_charge_seconds
	rope._throw_controller._charge_started_msec = Time.get_ticks_msec() - int(rope.full_charge_seconds * 1000.0)
	_expect(rope.release_endpoint_gesture(Rope.END_S), "S throw launches")
	for _i in 60:
		rope._physics_process(0.05)
		if rope.active:
			break
	_expect(rope.active, "Thrown S rope passes through tree to hit movable target")
	_expect(rope.is_attached_to(mover), "S throw attaches to movable target behind tree")
	rope.detach()

	rope.free()
	actor.free()
	mover.free()
	tree.free()


func _test_tree_top_canopy_hide_anim_and_airborne_player_hide() -> void:
	var tree := TreeScene.instantiate() as WindSwayTree
	tree.position = Vector2(0.0, 0.0)
	root.add_child(tree)

	var player := PlayerScene.instantiate() as Player
	player.position = Vector2(0.0, -280.0)
	root.add_child(player)
	await physics_frame
	await physics_frame

	var spot := tree.get_node_or_null("CanopyHiddenSpot") as HiddenSpot
	_expect(spot != null, "Tree has CanopyHiddenSpot")
	_expect(spot.is_in_group(&"hidden_spot"), "CanopyHiddenSpot is in hidden_spot group")
	_expect(spot.allows_airborne_hide(), "CanopyHiddenSpot allows airborne hide")
	_expect(spot.suspends_gravity_while_hidden(), "CanopyHiddenSpot suspends gravity while hidden")

	# Put player airborne inside canopy and verify the C key prompt appears right at the canopy!
	player.position = Vector2(0.0, -280.0)
	player.velocity = Vector2(40.0, -20.0)
	player.change_state(player.current_state.fall)
	await physics_frame
	await physics_frame
	_expect(player.current_state.can_hide_airborne(), "Airborne player inside canopy can hide")
	var prompt_ctrl := player.get_node_or_null("PlayerInteractionPrompt")
	if prompt_ctrl != null:
		prompt_ctrl.call("refresh_now")
		var prompt_vis: Node2D = prompt_ctrl.call("get_visual_node")
		_expect(
			prompt_vis != null and bool(prompt_vis.call("is_prompt_visible")),
			"Airborne player overlapping treetop canopy sees the C key indicator"
		)
		_expect(
			prompt_ctrl.call("get_active_action") == &"charm",
			"Treetop canopy indicator shows the charm (C) key"
		)
		if prompt_vis != null:
			_expect(
				prompt_vis.global_position.distance_to(spot.global_position + Vector2(0.0, -16.0)) <= 2.0,
				"C key indicator sits directly at the canopy"
			)

	var press_charm := InputEventAction.new()
	press_charm.action = &"charm"
	press_charm.pressed = true
	var next_from_fall := player.current_state.handle_input(press_charm)
	_expect(next_from_fall is PlayerStateHidden, "Pressing charm while airborne in canopy enters Hidden state")
	player.change_state(next_from_fall)

	_expect(player.gravity_multiplier == 0.0, "Player gravity is suspended while perched hidden in treetop")
	_expect(tree.is_player_hidden(), "Tree enters hidden state")
	_expect(tree.sprite.hframes == 6, "Tree switches to 6-frame tree_hide_anim.png")
	_expect(tree.sprite.frame == 0, "Hide starts on frame 0")
	_expect(tree.hide_dive_frame_duration <= 0.05, "First 3 dive frames play very fast")

	tree._process(tree.hide_dive_frame_duration + 0.002)
	_expect(tree.sprite.frame == 1, "Advances rapidly to frame 1")
	tree._process(tree.hide_dive_frame_duration + 0.002)
	_expect(tree.sprite.frame == 2, "Advances rapidly to frame 2")
	tree._process(tree.hide_dive_frame_duration + 0.002)
	_expect(tree.sprite.frame == 3, "Advances to frame 3")
	tree._process(tree.hide_peek_frame_duration + 0.002)
	_expect(tree.sprite.frame == 4, "Advances to peek frame 4")
	tree._process(tree.hide_peek_frame_duration + 0.002)
	_expect(tree.sprite.frame == 5, "Holds peeking eyes on frame 5 while hidden")
	_expect(tree.get_visual_state() == WindSwayTree.VisualState.HIDDEN, "Settles into HIDDEN state")

	# Pressing charm exits treetop hide cleanly into Fall and restores gravity + 15-frame tree sheet.
	var exit_state := player.current_state.handle_input(press_charm)
	_expect(exit_state is PlayerStateFall, "Pressing charm while hidden in treetop exits to Fall")
	var press_jump := InputEventAction.new()
	press_jump.action = &"jump"
	press_jump.pressed = true
	var jump_exit_state := player.current_state.handle_input(press_jump)
	_expect(jump_exit_state is PlayerStateJump, "Pressing jump while hidden exits to Jump")
	player.change_state(exit_state)
	_expect(player.gravity_multiplier >= 1.0, "Gravity restores after exiting treetop hide")

	for _i in 10:
		tree._process(0.05)
	_expect(not tree.is_player_hidden(), "Tree exits hidden state cleanly")
	_expect(tree.sprite.hframes == 15, "Tree restores 15-frame wind sheet on hide exit")
	_expect(tree.is_playing_wind(), "Exiting treetop hide triggers a light breeze rustle")

	player.free()
	tree.free()


func _test_fence_trees_disable_trunk_rope_collision() -> void:
	var props_scene := load("res://scenes/art/realtest1_props.tscn") as PackedScene
	var props := props_scene.instantiate()
	root.add_child(props)
	await physics_frame

	var west_yard := props.get_node("BackTrees/TreeWestYard") as WindSwayTree
	var east_yard := props.get_node("BackTrees/TreeEastYard") as WindSwayTree
	var open_tree := props.get_node("BackTrees/TreeWest1") as WindSwayTree

	_expect(not west_yard.trunk_rope_enabled, "TreeWestYard behind fence disables trunk rope")
	_expect(
		(west_yard.get_node("RopeAnchorBody/TrunkRopeShape") as CollisionShape2D).disabled,
		"TreeWestYard TrunkRopeShape is disabled"
	)
	_expect(
		not (west_yard.get_node("RopeAnchorBody/CenterBranchRopeShape") as CollisionShape2D).disabled
		and not (west_yard.get_node("RopeAnchorBody/LeftBranchRopeShape") as CollisionShape2D).disabled
		and not (west_yard.get_node("RopeAnchorBody/RightBranchRopeShape") as CollisionShape2D).disabled,
		"TreeWestYard upper branch rope shapes stay active above fence"
	)
	_expect(not east_yard.trunk_rope_enabled, "TreeEastYard behind fence disables trunk rope")
	_expect(
		(east_yard.get_node("RopeAnchorBody/TrunkRopeShape") as CollisionShape2D).disabled,
		"TreeEastYard TrunkRopeShape is disabled"
	)
	_expect(open_tree.trunk_rope_enabled, "Open meadow TreeWest1 keeps trunk rope enabled")
	_expect(
		not (open_tree.get_node("RopeAnchorBody/TrunkRopeShape") as CollisionShape2D).disabled,
		"Open meadow TreeWest1 TrunkRopeShape stays enabled"
	)

	props.free()


func _test_background_stays_locked_during_canopy_hide_and_fast_camera() -> void:
	var packed := load("res://scenes/testscenes/realtest1.tscn") as PackedScene
	var yard := packed.instantiate()
	root.add_child(yard)
	await physics_frame
	await process_frame

	var player := yard.get_node("Player") as CharacterBody2D
	var cam := player.get_node("Camera2D") as Camera2D
	var bg := yard.get_node("HandmadeBackground") as RealTest1HandmadeBackground
	var l2 := yard.get_node("RealTest1Layer2") as RealTest1Layer2
	var fh_strip := l2.foothills_parallax.get_node("FoothillsStrip") as Sprite2D
	var mist_strip := l2.mist_parallax.get_node("MistStrip") as Sprite2D
	var canopy := yard.get_node("HandmadeProps/BackTrees/TreeWest4/CanopyHiddenSpot") as Area2D

	_expect(
		bg.process_priority > player.process_priority and l2.process_priority > player.process_priority,
		"Background parallax drivers run after Player._process() updates Camera2D"
	)

	# Enter canopy hide from below/side and let camera settle across 60 frames.
	player.global_position = canopy.global_position + Vector2(60.0, 70.0)
	player.reset_camera_smoothing()
	for _k in 4:
		await physics_frame
	await process_frame
	player.call("change_state", player.get_node("States/Hidden"))

	var max_mtn_err := 0.0
	var max_fh_err := 0.0
	var max_mist_err := 0.0
	for _i in 60:
		await process_frame
		var sc := cam.get_screen_center_position()
		var rise := maxf(0.0, (float(cam.limit_bottom) - 248.0) - sc.y)
		var exp_mtn_y := RealTest1HandmadeBackground.mountain_vertical_offset_for_rise(rise, 0.22, 82.0)
		var exp_fh_y := 338.0 - (rise - RealTest1Layer2.vertical_drop_for_rise(rise, 0.36, 134.0))
		var exp_mist_y := 282.0 - (rise - RealTest1Layer2.vertical_drop_for_rise(rise, 0.32, 118.0))
		max_mtn_err = maxf(max_mtn_err, absf(bg.mountains.position.y - exp_mtn_y))
		max_fh_err = maxf(max_fh_err, absf(fh_strip.global_position.y - exp_fh_y))
		max_mist_err = maxf(max_mist_err, absf(mist_strip.global_position.y - exp_mist_y))

	_expect(
		max_mtn_err < 0.01 and max_fh_err < 0.01 and max_mist_err < 0.01,
		"Canopy hide & settle keeps mountains/foothills/mist locked with zero jump (err=%.3f/%.3f/%.3f)" % [
			max_mtn_err, max_fh_err, max_mist_err
		]
	)

	# Fast diagonal camera motion (dash / swing speed).
	player.call("change_state", player.current_state.fall)
	player.gravity_multiplier = 0.0
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(-1500.0, 260.0)
	player.reset_camera_smoothing()
	await process_frame

	var fast_mtn_err := 0.0
	var fast_fh_err := 0.0
	var fast_mist_err := 0.0
	for i in 30:
		player.global_position += Vector2(55.0, -18.0 if i < 15 else 18.0)
		await process_frame
		var sc := cam.get_screen_center_position()
		var rise := maxf(0.0, (float(cam.limit_bottom) - 248.0) - sc.y)
		var exp_mtn_y := RealTest1HandmadeBackground.mountain_vertical_offset_for_rise(rise, 0.22, 82.0)
		var exp_fh_y := 338.0 - (rise - RealTest1Layer2.vertical_drop_for_rise(rise, 0.36, 134.0))
		var exp_mist_y := 282.0 - (rise - RealTest1Layer2.vertical_drop_for_rise(rise, 0.32, 118.0))
		fast_mtn_err = maxf(fast_mtn_err, absf(bg.mountains.position.y - exp_mtn_y))
		fast_fh_err = maxf(fast_fh_err, absf(fh_strip.global_position.y - exp_fh_y))
		fast_mist_err = maxf(fast_mist_err, absf(mist_strip.global_position.y - exp_mist_y))

	_expect(
		fast_mtn_err < 0.01 and fast_fh_err < 0.01 and fast_mist_err < 0.01,
		"Fast camera movement keeps mountains/foothills/mist synced with zero lag (err=%.3f/%.3f/%.3f)" % [
			fast_mtn_err, fast_fh_err, fast_mist_err
		]
	)

	yard.queue_free()
	await process_frame
