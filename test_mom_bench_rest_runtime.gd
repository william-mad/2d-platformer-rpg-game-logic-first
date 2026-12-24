extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	var yard := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	root.add_child(yard)
	current_scene = yard
	await process_frame
	await process_frame

	var bench := yard.get_node_or_null("OutsideRestSpot") as NpcBenchRestSpot
	var mom := yard.get_node_or_null("MomNpc") as CharacterBody2D
	if mom == null:
		var mom_scene := load("res://scenes/creatures/mom_npc.tscn") as PackedScene
		mom = mom_scene.instantiate() as CharacterBody2D
		mom.position = Vector2(bench.global_position.x, 384.0) if bench != null else Vector2(110.0, 384.0)
		yard.add_child(mom)
		await process_frame
		await process_frame

	_expect(bench != null and mom != null, "OutsideRestSpot and MomNpc exist in realtest1")
	if bench == null or mom == null:
		_finish(yard)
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
		_finish(yard)
		return

	# 1. Verify normal map file dimensions, non-empty frames 14..23, and runtime CanvasTexture binding.
	var diff_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/mom/mom_actions_1.png"))
	var norm_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/mom/mom_actions_1_n.png"))
	_expect(diff_img != null and norm_img != null, "mom_actions_1.png and mom_actions_1_n.png load")
	if diff_img != null and norm_img != null:
		_expect(diff_img.get_size() == norm_img.get_size(), "mom_actions_1_n.png matches diffuse size")
		for idx in range(14, 24):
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
			_expect(diff_px > 0 and norm_px == diff_px, "frame %d normal mask matches diffuse pixels (%d vs %d)" % [idx, norm_px, diff_px])

	_expect(anim_player.has_animation(&"rest_sit"), "Mom has rest_sit animation")
	_expect(anim_player.has_animation(&"rest_sit_page_flip"), "Mom has rest_sit_page_flip animation")
	if anim_player.has_animation(&"rest_sit"):
		var sit_anim := anim_player.get_animation(&"rest_sit")
		_expect(sit_anim.loop_mode == Animation.LOOP_LINEAR, "rest_sit loops linearly")
		_expect(_extract_frame_values(sit_anim) == [14, 15, 16, 17, 18], "rest_sit plays first 5 new frames (14..18)")
		_expect(_animation_has_bound_normal_map(sit_anim), "rest_sit texture track binds mom_actions_1_n.png CanvasTexture")
	if anim_player.has_animation(&"rest_sit_page_flip"):
		var flip_anim := anim_player.get_animation(&"rest_sit_page_flip")
		_expect(flip_anim.loop_mode == Animation.LOOP_NONE, "rest_sit_page_flip is one-shot (non-looping)")
		_expect(_extract_frame_values(flip_anim) == [19, 20, 21, 22, 23], "rest_sit_page_flip plays next 5 new frames (19..23)")
		_expect(_animation_has_bound_normal_map(flip_anim), "rest_sit_page_flip texture track binds mom_actions_1_n.png CanvasTexture")

	# 2. Test Mom seated Rest alignment & behavior on all 3 bench seats.
	var seats := bench.get_seats()
	_expect(seats.size() == 3, "OutsideRestSpot has 3 seats")
	var bench_center_y := bench._get_bench_sprite_center_y()
	rest_state.occasional_animation_min_interval = 0.25
	rest_state.occasional_animation_max_interval = 0.25

	for seat in seats:
		machine.set_value(&"tired", 85.0)
		mom.global_position = Vector2(seat.global_position.x + 4.0, 384.0)
		mom.velocity = Vector2.ZERO
		await physics_frame

		var assigned := machine.assign_rest_target(seat, 60)
		_expect(assigned, "Mom accepts Rest assignment for %s" % seat.name)
		await physics_frame
		await process_frame

		_expect(machine.current_state == rest_state, "Mom enters Rest state at %s" % seat.name)
		_expect(rest_state.is_bench_sitting(), "Mom activates bench sitting at %s" % seat.name)
		_expect(anim_player.current_animation == &"rest_sit", "Mom plays rest_sit loop on %s (got %s)" % [seat.name, anim_player.current_animation])
		_expect(absf(mom.global_position.x - roundf(seat.global_position.x)) < 0.5, "Mom snaps X to %s (%.1f vs %.1f)" % [seat.name, mom.global_position.x, roundf(seat.global_position.x)])

		var visual_center := sprite.global_position + Vector2(sprite.offset.x * sprite.global_scale.x, sprite.offset.y * sprite.global_scale.y)
		var expected_center := Vector2(roundf(seat.global_position.x), roundf(bench_center_y + 2.0))
		_expect(
			visual_center.distance_to(expected_center) <= 0.5,
			"Mom sprite visual center aligns to %s with dy=+2 (got %s, expected %s)" % [seat.name, visual_center, expected_center]
		)

		# Facing left while seated must not flip the front-facing sitting sprite.
		anim_ctrl.face_x_direction(-1.0)
		_expect(not sprite.flip_h, "Mom stays unflipped while seated on %s" % seat.name)

		# Test occasional page-flip trigger and automatic return to rest_sit loop on center seat.
		if seat.seat_index == 1:
			var saw_page_flip := false
			for _step in range(30):
				rest_state.physics_process(0.05)
				if rest_state.is_playing_occasional_bench_animation() and anim_player.current_animation == &"rest_sit_page_flip":
					saw_page_flip = true
					break
			_expect(saw_page_flip, "Mom occasionally triggers rest_sit_page_flip while seated")

			var returned_to_loop := false
			for _step in range(30):
				rest_state.physics_process(0.05)
				if not rest_state.is_playing_occasional_bench_animation() and anim_player.current_animation == &"rest_sit":
					returned_to_loop = true
					break
			_expect(returned_to_loop, "Mom returns to rest_sit loop after rest_sit_page_flip finishes")

			# Talk overlay should preserve seated presentation.
			_expect(rest_state.can_continue_during_talk(), "Seated Rest can continue during Talk overlay")
			var overlay_result := rest_state.process_talk_overlay(0.05)
			_expect(overlay_result == &"Rest" and rest_state.is_bench_sitting(), "process_talk_overlay keeps Mom seated")
			rest_state.resume_presentation_after_talk_overlay()
			_expect(anim_player.current_animation == &"rest_sit", "resume_presentation_after_talk_overlay keeps rest_sit")

		# Leave Rest and verify clean restoration of Sprite2D.offset and standing animation.
		machine.set_value(&"tired", 10.0)
		await physics_frame
		await process_frame
		_expect(machine.current_state != rest_state, "Mom exits Rest when rested after %s" % seat.name)
		_expect(not rest_state.is_bench_sitting(), "bench sitting flag clears after leaving %s" % seat.name)
		_expect(sprite.offset == Vector2.ZERO, "Sprite2D.offset resets to (0,0) after leaving %s (got %s)" % [seat.name, sprite.offset])

	# 3. Verify standing in-place Rest does NOT activate bench sitting.
	rest_state.rest_in_place_chance = 1.0
	machine.set_value(&"tired", 85.0)
	mom.global_position = Vector2(500.0, 384.0)
	machine.set_action_target(&"Rest", null, machine.get_active_action_session_id())
	machine.request_state(&"Rest", null, "test_in_place_rest", 60)
	await physics_frame
	await process_frame
	_expect(machine.current_state == rest_state and rest_state.is_resting_in_place(), "Mom can rest in place when no bench seat is targeted")
	_expect(not rest_state.is_bench_sitting(), "In-place Rest does not activate bench sitting")
	_expect(anim_player.current_animation == &"rest", "In-place Rest plays standing rest clip (got %s)" % anim_player.current_animation)
	_expect(sprite.offset == Vector2.ZERO, "In-place Rest keeps Sprite2D.offset at (0,0)")

	_finish(yard)


func _extract_frame_values(animation: Animation) -> Array[int]:
	var frames: Array[int] = []
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:frame":
			for key_idx in animation.track_get_key_count(track_idx):
				frames.append(int(animation.track_get_key_value(track_idx, key_idx)))
	return frames


func _animation_has_bound_normal_map(animation: Animation) -> bool:
	for track_idx in animation.get_track_count():
		if String(animation.track_get_path(track_idx)) == "Sprite2D:texture":
			var tex := animation.track_get_key_value(track_idx, 0) as CanvasTexture
			if tex != null and tex.normal_texture != null:
				return tex.normal_texture.resource_path.ends_with("mom_actions_1_n.png")
	return false


func _finish(yard: Node) -> void:
	if is_instance_valid(yard):
		yard.queue_free()
	await process_frame
	if failures.is_empty():
		print("MOM_BENCH_REST_RUNTIME_OK")
		quit(0)
	else:
		quit(1)
