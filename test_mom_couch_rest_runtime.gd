extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await process_frame
	await process_frame

	var couch_spot := home.get_node_or_null("HomeRestSpot") as NpcCasualSpot
	var player := home.get_node_or_null("Player") as Node2D
	var sofa_layer := home.get_node_or_null("HouseInteractable2") as Sprite2D
	var mom := home.get_node_or_null("MomNpc") as CharacterBody2D
	if mom == null:
		var mom_scene := load("res://scenes/creatures/mom_npc.tscn") as PackedScene
		mom = mom_scene.instantiate() as CharacterBody2D
		mom.position = Vector2(-383.0, 373.0)
		home.add_child(mom)
		await process_frame
		await process_frame

	_expect(couch_spot != null and mom != null and player != null and sofa_layer != null, "HomeRestSpot, Player, HouseInteractable2, and MomNpc exist in realhometest")
	if couch_spot == null or mom == null or player == null or sofa_layer == null:
		_finish(home)
		return

	var anim_player := mom.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var sprite := mom.get_node_or_null("Sprite2D") as Sprite2D
	var anim_ctrl := mom.get_node_or_null("NpcAnimationController") as NpcAnimationController
	var machine := mom.get_node_or_null("NpcStateMachine") as NpcStateMachine
	var rest_state := machine.get_state(&"Rest") as NpcStateRest if machine != null else null

	_expect(
		anim_player != null and sprite != null and anim_ctrl != null and machine != null and rest_state != null,
		"Mom has AnimationPlayer, Sprite2D, NpcAnimationController, NpcStateMachine, and Rest state"
	)
	if anim_player == null or sprite == null or anim_ctrl == null or machine == null or rest_state == null:
		_finish(home)
		return

	# 1. Verify sofa spot placement & couch presentation metadata.
	_expect(couch_spot.position.distance_to(Vector2(-383.0, 368.0)) < 0.5, "HomeRestSpot sits centered on the sofa (-383, 368)")
	_expect(couch_spot.get_rest_pose_kind() == &"couch", "HomeRestSpot declares couch rest pose kind")
	_expect(is_equal_approx(rest_state.rest_in_place_chance, 0.0), "Rest defaults to 100% resting spot preference (rest_in_place_chance == 0.0)")

	# 2. Verify normal map parity across all 18 new couch frames (24..41) & indoor CanvasTexture binding.
	var diff_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/mom/mom_actions_1.png"))
	var norm_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/mom/mom_actions_1_n.png"))
	_expect(diff_img != null and norm_img != null, "mom_actions_1.png and mom_actions_1_n.png load")
	if diff_img != null and norm_img != null:
		_expect(diff_img.get_size() == norm_img.get_size(), "mom_actions_1_n.png matches diffuse size")
		for idx in range(24, 42):
			@warning_ignore("integer_division")
			var r := idx / 8
			var c := idx % 8
			var diff_px := 0
			var norm_px := 0
			for y in range(r * 128, (r + 1) * 128):
				for x in range(c * 128, (c + 1) * 128):
					if diff_img.get_pixel(x, y).a > 0.0:
						diff_px += 1
					if norm_img.get_pixel(x, y).a > 0.0:
						norm_px += 1
			_expect(diff_px > 0 and norm_px == diff_px, "couch frame %d normal mask matches diffuse (%d vs %d)" % [idx, norm_px, diff_px])

	# 3. Verify authored couch animation clips, timings, loop modes, unflipped flags, and bound normal maps.
	for clip_name in [&"rest_couch_1", &"rest_couch_2", &"rest_couch_2_occasional", &"rest_couch_3"]:
		_expect(anim_player.has_animation(clip_name), "Mom has %s animation" % clip_name)
		_expect(anim_ctrl.force_unflipped_animation_names.has(String(clip_name)), "%s is protected from horizontal flipping" % clip_name)
		if anim_player.has_animation(clip_name):
			_expect(_animation_has_bound_normal_map(anim_player.get_animation(clip_name)), "%s binds mom_actions_1_n.png CanvasTexture indoors" % clip_name)

	if anim_player.has_animation(&"rest_couch_1"):
		var a1 := anim_player.get_animation(&"rest_couch_1")
		_expect(a1.loop_mode == Animation.LOOP_LINEAR, "rest_couch_1 loops")
		_expect(_extract_frame_values(a1) == [24, 25, 26, 27], "rest_couch_1 plays sprites 1-4 (frames 24..27)")
		var durations1 := _extract_frame_durations(a1)
		_expect(
			durations1.size() == 4
			and durations1[1] > durations1[0] * 1.5
			and durations1[1] > durations1[2] * 1.5
			and durations1[1] > durations1[3] * 1.5,
			"rest_couch_1 lags noticeably longer on the 2nd frame (%s)" % [durations1]
		)

	if anim_player.has_animation(&"rest_couch_2"):
		var a2 := anim_player.get_animation(&"rest_couch_2")
		_expect(a2.loop_mode == Animation.LOOP_LINEAR, "rest_couch_2 loops")
		_expect(_extract_frame_values(a2) == [28, 29, 30], "rest_couch_2 loops sprites 5-7 (frames 28..30)")

	if anim_player.has_animation(&"rest_couch_2_occasional"):
		var a2o := anim_player.get_animation(&"rest_couch_2_occasional")
		_expect(a2o.loop_mode == Animation.LOOP_NONE, "rest_couch_2_occasional is non-looping")
		_expect(_extract_frame_values(a2o) == [31, 32, 33, 34], "rest_couch_2_occasional plays sprites 8-11 (frames 31..34)")

	if anim_player.has_animation(&"rest_couch_3"):
		var a3 := anim_player.get_animation(&"rest_couch_3")
		_expect(a3.loop_mode == Animation.LOOP_LINEAR, "rest_couch_3 loops")
		_expect(_extract_frame_values(a3) == [35, 36, 37, 38, 39, 40, 41], "rest_couch_3 loops sprites 12-18 (frames 35..41)")
		var avg_frame := a3.length / 7.0
		_expect(avg_frame >= 0.35, "rest_couch_3 plays somewhat slowly (%.2fs/frame)" % avg_frame)

	# 4. Verify 100% resting spot preference (never rolls standing in-place rest when a spot is available).
	for trial in range(25):
		machine.set_action_target(&"Rest", null, machine.get_active_action_session_id())
		var resolved: Node2D = rest_state._resolve_rest_target()
		_expect(resolved == couch_spot, "trial %d selects HomeRestSpot instead of standing rest" % trial)

	# 5. Verify Mom enters couch Rest, renders behind the walking player (above sofa), aligns to the sofa for all 3 poses, and triggers 8-11 sometimes on pose 2.
	var initial_mom_z := mom.z_index
	var initial_player_z := player.z_index
	_expect(initial_mom_z == 0 and initial_player_z >= 1, "Mom starts at z_index 0 and Player starts above Mom (got mom=%d, player=%d)" % [initial_mom_z, player.z_index])
	machine.set_value(&"tired", 85.0)
	mom.global_position = Vector2(couch_spot.global_position.x + 5.0, 373.0)
	mom.velocity = Vector2.ZERO
	rest_state.couch_occasional_min_interval = 0.25
	rest_state.couch_occasional_max_interval = 0.25
	await physics_frame

	var assigned := machine.assign_rest_target(couch_spot, 60)
	_expect(assigned, "Mom accepts Rest assignment for HomeRestSpot")
	await physics_frame
	await process_frame

	_expect(machine.current_state == rest_state, "Mom enters Rest state on the sofa")
	_expect(rest_state.is_couch_resting(), "Mom activates couch resting mode")
	_expect(not rest_state.is_bench_sitting(), "Couch resting does not report bench sitting")
	_expect(
		mom.z_index == rest_state.couch_rest_z_index
		and mom.z_index > sofa_layer.z_index
		and mom.z_index < player.z_index,
		"Mom renders behind Player and in front of sofa while couch resting (sofa=%d, mom=%d, player=%d)" % [sofa_layer.z_index, mom.z_index, player.z_index]
	)
	_expect(
		rest_state.get_active_rest_pose_animation() in [&"rest_couch_1", &"rest_couch_2", &"rest_couch_3"],
		"Mom picks one of the 3 couch resting pose loops (got %s)" % rest_state.get_active_rest_pose_animation()
	)
	_expect(absf(mom.global_position.x - (-383.0)) < 0.5, "Mom snaps X to sofa center -383 (got %.1f)" % mom.global_position.x)

	var expected_centers := {
		&"rest_couch_1": Vector2(-383.0, 316.0),
		&"rest_couch_2": Vector2(-383.0, 320.0),
		&"rest_couch_3": Vector2(-383.0, 319.0),
	}
	for pose_name in [&"rest_couch_1", &"rest_couch_2", &"rest_couch_3"]:
		_expect(rest_state.select_couch_pose(pose_name), "Can activate couch pose %s" % pose_name)
		rest_state.physics_process(0.016)
		_expect(anim_player.current_animation == pose_name, "AnimationPlayer plays %s (got %s)" % [pose_name, anim_player.current_animation])
		var visual_center := sprite.global_position + Vector2(sprite.offset.x * sprite.global_scale.x, sprite.offset.y * sprite.global_scale.y)
		var expected: Vector2 = expected_centers[pose_name]
		_expect(
			visual_center.distance_to(expected) <= 0.5,
			"%s visual center aligns to %s (got %s)" % [pose_name, expected, visual_center]
		)
		_expect(
			mom.z_index == rest_state.couch_rest_z_index and mom.z_index < player.z_index,
			"%s keeps Mom behind Player (mom=%d, player=%d)" % [pose_name, mom.z_index, player.z_index]
		)
		anim_ctrl.face_x_direction(-1.0)
		_expect(not sprite.flip_h, "%s stays unflipped even when facing left" % pose_name)

		if pose_name == &"rest_couch_2":
			var saw_occasional := false
			for _step in range(30):
				rest_state.physics_process(0.05)
				if rest_state.is_playing_occasional_rest_animation() and anim_player.current_animation == &"rest_couch_2_occasional":
					saw_occasional = true
					break
			_expect(saw_occasional, "rest_couch_2 occasionally plays rest_couch_2_occasional (frames 31..34)")

			var returned := false
			for _step in range(30):
				rest_state.physics_process(0.05)
				if not rest_state.is_playing_occasional_rest_animation() and anim_player.current_animation == &"rest_couch_2":
					returned = true
					break
			_expect(returned, "rest_couch_2 returns to loop (frames 28..30) after occasional finishes")

			# Talk overlay preserves couch resting presentation and behind-player layering.
			_expect(rest_state.can_continue_during_talk(), "Couch Rest can continue during Talk overlay")
			_expect(rest_state.process_talk_overlay(0.05) == &"Rest" and rest_state.is_couch_resting(), "process_talk_overlay keeps Mom couch resting")
			_expect(mom.z_index == rest_state.couch_rest_z_index and mom.z_index < player.z_index, "Talk overlay keeps Mom behind Player on the sofa (mom=%d, player=%d)" % [mom.z_index, player.z_index])
			rest_state.resume_presentation_after_talk_overlay()
			_expect(anim_player.current_animation == &"rest_couch_2", "resume_presentation_after_talk_overlay preserves rest_couch_2")
			_expect(mom.z_index == rest_state.couch_rest_z_index, "resume_presentation_after_talk_overlay keeps couch z_index (%d)" % mom.z_index)
		else:
			# Poses 1 and 3 stay on their own loop without switching to an occasional clip.
			for _step in range(12):
				rest_state.physics_process(0.05)
			_expect(
				not rest_state.is_playing_occasional_rest_animation() and anim_player.current_animation == pose_name,
				"%s stays cleanly in its own loop" % pose_name
			)

	# 6. Leaving Rest cleans up couch state and restores Sprite2D.offset and z_index.
	machine.set_value(&"tired", 10.0)
	await physics_frame
	await process_frame
	_expect(machine.current_state != rest_state, "Mom leaves couch Rest when rested")
	_expect(not rest_state.is_couch_resting(), "Couch resting flag clears on exit")
	_expect(sprite.offset == Vector2.ZERO, "Sprite2D.offset resets to (0,0) after leaving sofa (got %s)" % sprite.offset)
	_expect(mom.z_index == initial_mom_z, "Mom z_index restores to %d after leaving sofa (got %d)" % [initial_mom_z, mom.z_index])

	_finish(home)


func _extract_frame_values(animation: Animation) -> Array[int]:
	var frames: Array[int] = []
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:frame":
			for key_idx in animation.track_get_key_count(track_idx):
				frames.append(int(animation.track_get_key_value(track_idx, key_idx)))
	return frames


func _extract_frame_durations(animation: Animation) -> Array[float]:
	var durations: Array[float] = []
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:frame":
			var key_count := animation.track_get_key_count(track_idx)
			for key_idx in key_count:
				var t0 := animation.track_get_key_time(track_idx, key_idx)
				var t1 := (
					animation.track_get_key_time(track_idx, key_idx + 1)
					if key_idx + 1 < key_count
					else animation.length
				)
				durations.append(t1 - t0)
	return durations


func _animation_has_bound_normal_map(animation: Animation) -> bool:
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:texture":
			var tex := animation.track_get_key_value(track_idx, 0) as CanvasTexture
			if tex != null and tex.normal_texture != null:
				return tex.normal_texture.resource_path.ends_with("mom_actions_1_n.png")
	return false


func _finish(home: Node) -> void:
	if current_scene == home:
		current_scene = null
	if is_instance_valid(home):
		home.free()
	await process_frame
	if failures.is_empty():
		print("MOM_COUCH_REST_RUNTIME_OK")
		quit(0)
	else:
		quit(1)
