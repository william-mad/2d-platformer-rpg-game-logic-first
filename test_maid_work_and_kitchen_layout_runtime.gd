extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	# 1. Verify maid_actions_1.png and maid_actions_1_n.png parity across all 16 frames (0..15).
	var diff_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/maid/maid_actions_1.png"))
	var norm_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/maid/maid_actions_1_n.png"))
	_expect(diff_img != null and norm_img != null, "maid_actions_1.png and maid_actions_1_n.png load")
	if diff_img != null and norm_img != null:
		_expect(diff_img.get_size() == Vector2i(1024, 1024) and norm_img.get_size() == Vector2i(1024, 1024), "maid_actions_1 diffuse and normal are 1024x1024")
		for idx in range(16):
			@warning_ignore("integer_division")
			var r := idx / 8
			var c := idx % 8
			var diff_px := 0
			var norm_px := 0
			var alpha_mismatch := 0
			for y in range(r * 128, (r + 1) * 128):
				for x in range(c * 128, (c + 1) * 128):
					var da := diff_img.get_pixel(x, y).a
					var na := norm_img.get_pixel(x, y).a
					if da > 0.0:
						diff_px += 1
					if na > 0.0:
						norm_px += 1
					if da != na:
						alpha_mismatch += 1
			_expect(diff_px > 0 and norm_px == diff_px and alpha_mismatch == 0, "maid action frame %d normal matches diffuse alpha (diff=%d norm=%d mismatch=%d)" % [idx, diff_px, norm_px, alpha_mismatch])

	# 2. Load realhometest with Mom, Maid, and Player.
	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await process_frame
	await process_frame

	var kitchen_spot := home.get_node_or_null("MomMealCycleSpot") as NpcWorkSpot
	var cleanup_spot := home.get_node_or_null("MealTableCleanupSpot") as NpcMealPhaseSpot
	var player := home.get_node_or_null("Player") as CharacterBody2D
	var mom := home.get_node_or_null("MomNpc") as CharacterBody2D
	if mom == null:
		var mom_scene := load("res://scenes/creatures/mom_npc.tscn") as PackedScene
		mom = mom_scene.instantiate() as CharacterBody2D
		mom.position = Vector2(327.0, 373.0)
		home.add_child(mom)
	var maid := home.get_node_or_null("MaidNpc") as CharacterBody2D
	if maid == null:
		var maid_scene := load("res://scenes/creatures/maid_npc.tscn") as PackedScene
		maid = maid_scene.instantiate() as CharacterBody2D
		maid.position = Vector2(327.0, 373.0)
		home.add_child(maid)
	await process_frame
	await process_frame

	_expect(
		kitchen_spot != null and cleanup_spot != null and player != null and mom != null and maid != null,
		"Kitchen spot, cleanup spot, Player, MomNpc, and MaidNpc exist in realhometest"
	)
	if kitchen_spot == null or cleanup_spot == null or player == null or mom == null or maid == null:
		_finish(home)
		return

	var maid_anim := maid.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var maid_sprite := maid.get_node_or_null("Sprite2D") as Sprite2D
	var maid_ctrl := maid.get_node_or_null("NpcAnimationController") as NpcAnimationController
	var maid_machine := maid.get_node_or_null("NpcStateMachine") as NpcStateMachine
	var maid_work := maid_machine.get_state(&"Work") as NpcStateWork if maid_machine != null else null
	var mom_machine := mom.get_node_or_null("NpcStateMachine") as NpcStateMachine
	var mom_work := mom_machine.get_state(&"Work") as NpcStateWork if mom_machine != null else null

	_expect(
		maid_anim != null and maid_sprite != null and maid_ctrl != null and maid_work != null and mom_work != null,
		"Maid and Mom animation/work components exist"
	)
	if maid_anim == null or maid_sprite == null or maid_ctrl == null or maid_work == null or mom_work == null:
		_finish(home)
		return

	# 3. Verify authored Maid clips, frames, loop modes, unflipped protection, and bound normal map indoors.
	var expected_clips := {
		&"work_stand": {"frames": [12], "loop": Animation.LOOP_LINEAR},
		&"work_stand_cycle": {"frames": [12, 13, 14, 15], "loop": Animation.LOOP_NONE},
		&"work_kneel_down": {"frames": [0, 1, 2, 3, 4, 5, 6, 7], "loop": Animation.LOOP_NONE},
		&"work_kneel": {"frames": [8], "loop": Animation.LOOP_LINEAR},
		&"work_kneel_cycle": {"frames": [8, 9, 10, 11], "loop": Animation.LOOP_NONE},
		&"work_stand_up": {"frames": [7, 6, 5, 4, 3, 2, 1, 0], "loop": Animation.LOOP_NONE},
	}
	for clip_name in expected_clips.keys():
		var spec: Dictionary = expected_clips[clip_name]
		_expect(maid_anim.has_animation(clip_name), "Maid has %s animation" % clip_name)
		_expect(maid_ctrl.force_unflipped_animation_names.has(String(clip_name)), "%s is protected from horizontal flip" % clip_name)
		if maid_anim.has_animation(clip_name):
			var clip := maid_anim.get_animation(clip_name)
			_expect(clip.loop_mode == int(spec["loop"]), "%s has expected loop mode" % clip_name)
			_expect(_extract_frame_values(clip) == spec["frames"], "%s has expected frames %s (got %s)" % [clip_name, spec["frames"], _extract_frame_values(clip)])
			_expect(_animation_has_bound_normal_map(clip), "%s binds maid_actions_1_n.png CanvasTexture indoors" % clip_name)

	# Prepare WorldTime at lunch prep (11:00, where prep_owner_ids = [mom, maid, player])
	# then pause background schedule re-assignment so we can deterministically step 1 -> 2 -> 3 -> 2 -> 1 -> 0 workers.
	var world_time := root.get_node_or_null("WorldTime")
	if world_time != null and world_time.has_method("set_time_of_day_hours"):
		world_time.call("set_time_of_day_hours", 11.0)
	var sim := root.get_node_or_null("NpcWorldSimulation")
	if sim != null and sim.has_method("simulate_now"):
		sim.call("simulate_now")
	if sim != null:
		sim.set_process(false)
	mom.global_position = Vector2(200.0, 373.0)
	mom_machine.request_state(&"Idle", null, "test_prep_solo_maid", 95)
	await physics_frame
	await process_frame

	kitchen_spot.meal_cycle_enabled = true
	kitchen_spot.meal_cycle_stage = NpcWorkSpot.MEAL_STAGE_PREP_WORK
	kitchen_spot.meal_cycle_work_call_active = true
	kitchen_spot.meal_cycle_prep_owner_ids = [&"mom", &"maid", &"player"]
	kitchen_spot.work_needed = 100.0
	kitchen_spot.work_needed_max = 100.0
	kitchen_spot.refresh_active_workers_layout()

	# 4. Verify Maid phased work cycle: standing (13 + sparse 13-16) -> kneel_down (1-8 once) -> kneeling (9 + sparse 9-12) -> stand_up -> standing.
	maid_work.work_stand_phase_min_seconds = 1.6
	maid_work.work_stand_phase_max_seconds = 1.6
	maid_work.work_kneel_phase_min_seconds = 1.6
	maid_work.work_kneel_phase_max_seconds = 1.6
	maid_work.work_stand_cycle_min_interval = 0.25
	maid_work.work_stand_cycle_max_interval = 0.25
	maid_work.work_kneel_cycle_min_interval = 0.25
	maid_work.work_kneel_cycle_max_interval = 0.25
	maid.global_position = Vector2(kitchen_spot.global_position.x + 6.0, 373.0)
	maid.velocity = Vector2.ZERO
	await physics_frame

	_expect(maid_machine.assign_work_target(kitchen_spot, 60), "Maid accepts kitchen prep Work assignment")
	await physics_frame
	await process_frame

	_expect(maid_machine.current_state == maid_work, "Maid enters Work state at kitchen spot")
	_expect(maid_work.get_work_pose_phase_name() == &"standing", "Maid begins kitchen work in standing phase (got %s)" % maid_work.get_work_pose_phase_name())
	_expect(maid_anim.current_animation == &"work_stand" and maid_sprite.frame == 12, "Maid holds sprite 13 (frame 12) at start of standing work (anim=%s frame=%d)" % [maid_anim.current_animation, maid_sprite.frame])
	maid_ctrl.face_x_direction(-1.0)
	_expect(not maid_sprite.flip_h, "Maid work stays unflipped when facing left")

	# Solo worker must be centered in middle.
	_expect(kitchen_spot.get_active_worker_count() == 1, "Kitchen spot tracks 1 active worker (Maid solo)")
	_expect(kitchen_spot.get_worker_slot_name(maid) == &"middle", "Solo Maid takes middle slot")
	_expect(is_equal_approx(maid.global_position.x, roundf(kitchen_spot.global_position.x)), "Solo Maid centers on x=327 (got %.1f)" % maid.global_position.x)

	# Step through standing sparse cycle -> hold -> kneel_down (frames 0..7) -> kneeling (frame 8) -> kneeling sparse cycle -> stand_up -> standing.
	var saw_stand_cycle := false
	var saw_stand_hold_after_cycle := false
	var saw_kneel_down := false
	var kneel_down_happened_before_kneel := false
	var saw_kneel_hold := false
	var saw_kneel_cycle := false
	var saw_stand_up := false
	var saw_return_to_stand := false

	for _step in range(220):
		kitchen_spot.meal_cycle_stage = NpcWorkSpot.MEAL_STAGE_PREP_WORK
		kitchen_spot.meal_cycle_work_call_active = true
		kitchen_spot.meal_cycle_prep_owner_ids = [&"mom", &"maid", &"player"]
		kitchen_spot.work_needed = 100.0
		maid_work.physics_process(0.05)
		maid_anim.advance(0.05)
		var phase := maid_work.get_work_pose_phase_name()
		var cur_anim := maid_anim.current_animation
		if phase == &"standing" and cur_anim == &"work_stand_cycle":
			saw_stand_cycle = true
		elif saw_stand_cycle and not saw_kneel_down and phase == &"standing" and cur_anim == &"work_stand":
			saw_stand_hold_after_cycle = true
		elif phase == &"kneeling_down" and cur_anim == &"work_kneel_down":
			saw_kneel_down = true
		elif phase == &"kneeling":
			if not saw_kneel_hold:
				kneel_down_happened_before_kneel = saw_kneel_down
			if cur_anim == &"work_kneel":
				saw_kneel_hold = true
			elif cur_anim == &"work_kneel_cycle":
				saw_kneel_cycle = true
		elif phase == &"standing_up" and cur_anim == &"work_stand_up":
			saw_stand_up = true
		elif saw_stand_up and phase == &"standing" and cur_anim == &"work_stand":
			saw_return_to_stand = true
			break

	_expect(saw_stand_cycle, "Standing work plays sparse slow cycle (sprites 13-16)")
	_expect(saw_stand_hold_after_cycle, "Standing work returns to holding sprite 13 after cycle")
	_expect(saw_kneel_down, "Maid plays kneeling transition (sprites 1-8)")
	_expect(kneel_down_happened_before_kneel, "Kneeling transition (1-8) happens before kneeling work (9)")
	_expect(saw_kneel_hold, "Maid enters kneeling work hold (sprite 9)")
	_expect(saw_kneel_cycle, "Kneeling work plays sparse slow cycle (sprites 9-12)")
	_expect(saw_stand_up and saw_return_to_stand, "Maid stands back up smoothly to resume standing work")

	# Verify Talk overlay preserves Maid's active work phase & slot.
	_expect(maid_work.can_continue_during_talk(), "Maid work can continue during Talk overlay")
	_expect(maid_work.process_talk_overlay(0.05) == &"Work", "process_talk_overlay keeps Maid in Work")
	maid_work.resume_presentation_after_talk_overlay()
	_expect(maid_anim.current_animation == &"work_stand", "resume_presentation_after_talk_overlay preserves work animation")

	# 5. Verify 2-worker disposition: Mom (Zenith) + Maid -> Mom LEFT, Maid RIGHT, slightly overlapping.
	var mom_initial_z := mom.z_index
	var maid_initial_z := 0
	var player_initial_z := player.z_index
	mom.global_position = Vector2(kitchen_spot.global_position.x - 4.0, 373.0)
	mom.velocity = Vector2.ZERO
	_expect(mom_machine.assign_work_target(kitchen_spot, 60), "Mom joins kitchen prep Work")
	await physics_frame
	await process_frame

	_expect(mom_machine.current_state == mom_work and maid_machine.current_state == maid_work, "Both Mom and Maid are actively working together")
	_expect(kitchen_spot.get_active_worker_count() == 2, "Kitchen spot tracks 2 active workers (Mom + Maid)")
	var dx_pair := roundf(kitchen_spot.pair_worker_offset_x)
	var center_x := roundf(kitchen_spot.global_position.x)
	_expect(
		kitchen_spot.get_worker_slot_name(mom) == &"left"
		and is_equal_approx(mom.global_position.x, center_x - dx_pair),
		"2 workers: Mom shifts LEFT to %.1f (got %.1f, slot=%s)" % [center_x - dx_pair, mom.global_position.x, kitchen_spot.get_worker_slot_name(mom)]
	)
	_expect(
		kitchen_spot.get_worker_slot_name(maid) == &"right"
		and is_equal_approx(maid.global_position.x, center_x + dx_pair),
		"2 workers: Maid shifts RIGHT to %.1f (got %.1f, slot=%s)" % [center_x + dx_pair, maid.global_position.x, kitchen_spot.get_worker_slot_name(maid)]
	)
	_expect(mom.z_index == kitchen_spot.left_worker_z_index and maid.z_index == kitchen_spot.right_worker_z_index, "2 workers: Mom z=%d Maid z=%d" % [mom.z_index, maid.z_index])

	# Ensure neither Mom nor Maid gets kicked to MoveToTarget by stop_distance after dislocation.
	for _i in range(5):
		kitchen_spot.work_needed = 100.0
		await physics_frame
	_expect(mom_machine.current_state == mom_work and maid_machine.current_state == maid_work, "Dislocated Mom and Maid stay in Work across physics frames")

	# 6. Verify 3-worker Venn diagram disposition: Player joins -> Mom LEFT, Maid RIGHT, Player MIDDLE OVER BOTH.
	player.global_position = Vector2(center_x + 16.0, 373.0)
	if not kitchen_spot.nearby_players.has(player):
		kitchen_spot.nearby_players.append(player)
	kitchen_spot._start_player_action(player, &"work", 0.0)
	kitchen_spot.refresh_active_workers_layout()

	_expect(kitchen_spot.get_active_worker_count() == 3, "Kitchen spot tracks 3 active workers (Mom + Player + Maid)")
	var dx_triple := roundf(kitchen_spot.triple_worker_side_offset_x)
	_expect(
		kitchen_spot.get_worker_slot_name(mom) == &"left"
		and is_equal_approx(mom.global_position.x, center_x - dx_triple),
		"3 Venn: Mom stays LEFT at %.1f (got %.1f)" % [center_x - dx_triple, mom.global_position.x]
	)
	_expect(
		kitchen_spot.get_worker_slot_name(maid) == &"right"
		and is_equal_approx(maid.global_position.x, center_x + dx_triple),
		"3 Venn: Maid stays RIGHT at %.1f (got %.1f)" % [center_x + dx_triple, maid.global_position.x]
	)
	_expect(
		kitchen_spot.get_worker_slot_name(player) == &"middle"
		and is_equal_approx(player.global_position.x, center_x),
		"3 Venn: Player centers in MIDDLE at %.1f (got %.1f)" % [center_x, player.global_position.x]
	)
	_expect(
		player.z_index > mom.z_index and player.z_index > maid.z_index,
		"3 Venn: Player renders OVER both Mom and Maid (player=%d mom=%d maid=%d)" % [player.z_index, mom.z_index, maid.z_index]
	)

	# 7. Verify dynamic transitions when workers leave:
	# 7a. Player stops working -> restores player z_index, Mom & Maid stay left/right.
	kitchen_spot._cancel_player_action()
	_expect(kitchen_spot.get_active_worker_count() == 2, "After Player leaves, 2 workers remain")
	_expect(player.z_index == player_initial_z, "Player restores original z_index=%d (got %d)" % [player_initial_z, player.z_index])
	_expect(is_equal_approx(mom.global_position.x, center_x - dx_pair) and is_equal_approx(maid.global_position.x, center_x + dx_pair), "Mom and Maid remain left/right when Player leaves")

	# 7b. Mom leaves Work -> Maid returns to MIDDLE, Mom restores z_index.
	mom_machine.request_state(&"Idle", null, "test_leave_kitchen", 90)
	await physics_frame
	await process_frame
	_expect(kitchen_spot.get_active_worker_count() == 1, "After Mom leaves, 1 worker remains (Maid)")
	_expect(mom.z_index == mom_initial_z, "Mom restores original z_index=%d (got %d)" % [mom_initial_z, mom.z_index])
	_expect(
		kitchen_spot.get_worker_slot_name(maid) == &"middle"
		and is_equal_approx(maid.global_position.x, center_x),
		"Solo remaining Maid returns to MIDDLE %.1f (got %.1f)" % [center_x, maid.global_position.x]
	)

	# 7c. Player joins Maid alone -> 2-worker disposition: Player LEFT (over Maid), Maid RIGHT.
	kitchen_spot._start_player_action(player, &"work", 0.0)
	kitchen_spot.refresh_active_workers_layout()
	_expect(kitchen_spot.get_active_worker_count() == 2, "Player + Maid tracked as 2 workers")
	_expect(
		kitchen_spot.get_worker_slot_name(player) == &"left"
		and is_equal_approx(player.global_position.x, center_x - dx_pair)
		and kitchen_spot.get_worker_slot_name(maid) == &"right"
		and is_equal_approx(maid.global_position.x, center_x + dx_pair)
		and player.z_index > maid.z_index,
		"Player + Maid pair places Player LEFT over Maid RIGHT"
	)
	kitchen_spot._cancel_player_action()

	# 7d. Maid leaves Work -> 0 active workers, Maid restores z_index.
	maid_machine.request_state(&"Idle", null, "test_maid_leave_kitchen", 90)
	await physics_frame
	await process_frame
	_expect(kitchen_spot.get_active_worker_count() == 0, "Kitchen spot clears all active workers")
	_expect(maid.z_index == maid_initial_z, "Maid restores original z_index=%d (got %d)" % [maid_initial_z, maid.z_index])

	# 7e. Mom + Player pair -> Mom LEFT, Player RIGHT (over Mom).
	mom.global_position = Vector2(center_x, 373.0)
	_expect(mom_machine.assign_work_target(kitchen_spot, 60), "Mom re-enters kitchen Work")
	await physics_frame
	await process_frame
	kitchen_spot._start_player_action(player, &"work", 0.0)
	kitchen_spot.refresh_active_workers_layout()
	_expect(
		kitchen_spot.get_worker_slot_name(mom) == &"left"
		and is_equal_approx(mom.global_position.x, center_x - dx_pair)
		and kitchen_spot.get_worker_slot_name(player) == &"right"
		and is_equal_approx(player.global_position.x, center_x + dx_pair)
		and player.z_index > mom.z_index,
		"Mom + Player pair places Mom LEFT and Player RIGHT over Mom"
	)
	kitchen_spot._cancel_player_action()
	mom_machine.request_state(&"Idle", null, "test_mom_done", 90)
	await physics_frame
	await process_frame

	# 8. Verify Maid uses the same sprites and 1-2 worker layout during table cleanup (MealTableCleanupSpot).
	cleanup_spot.meal_cycle_enabled = true
	cleanup_spot.meal_cycle_stage = NpcWorkSpot.MEAL_STAGE_CLEANUP_WORK
	cleanup_spot.meal_cycle_work_call_active = true
	cleanup_spot.meal_cycle_cleanup_owner_ids = [&"player", &"maid"]
	cleanup_spot.work_needed = 50.0
	cleanup_spot.work_needed_max = 50.0

	var cleanup_x := roundf(cleanup_spot.global_position.x)
	maid.global_position = Vector2(cleanup_x, 373.0)
	_expect(maid_machine.assign_work_target(cleanup_spot, 60), "Maid accepts table cleanup Work assignment")
	await physics_frame
	await process_frame

	_expect(maid_machine.current_state == maid_work, "Maid enters Work state for cleanup")
	_expect(maid_work.get_work_pose_phase_name() == &"standing" and maid_anim.current_animation == &"work_stand", "Maid uses same maid_actions_1 standing/kneeling work sprites for cleanup")
	_expect(is_equal_approx(maid.global_position.x, cleanup_x), "Solo Maid cleaning table centers at x=%.1f (got %.1f)" % [cleanup_x, maid.global_position.x])

	# Player joins Maid on cleanup -> Player LEFT over Maid RIGHT.
	player.global_position = Vector2(cleanup_x, 373.0)
	if not cleanup_spot.nearby_players.has(player):
		cleanup_spot.nearby_players.append(player)
	cleanup_spot._start_player_action(player, &"work", 0.0)
	cleanup_spot.refresh_active_workers_layout()
	var cleanup_dx := roundf(cleanup_spot.pair_worker_offset_x)
	_expect(
		cleanup_spot.get_active_worker_count() == 2
		and is_equal_approx(player.global_position.x, cleanup_x - cleanup_dx)
		and is_equal_approx(maid.global_position.x, cleanup_x + cleanup_dx)
		and player.z_index > maid.z_index,
		"Cleanup with Player + Maid shifts Player LEFT (over Maid) and Maid RIGHT"
	)
	cleanup_spot._cancel_player_action()
	maid_machine.request_state(&"Idle", null, "test_cleanup_done", 90)
	await physics_frame
	await process_frame
	_expect(cleanup_spot.get_active_worker_count() == 0 and maid.z_index == maid_initial_z and player.z_index == player_initial_z, "Cleanup exits cleanly and restores z_index")

	_finish(home)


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
				return tex.normal_texture.resource_path.ends_with("maid_actions_1_n.png")
	return false


func _finish(home: Node) -> void:
	if is_instance_valid(home):
		home.queue_free()
	var sim := root.get_node_or_null("NpcWorldSimulation")
	if sim != null:
		sim.set_process(true)
	await process_frame
	if failures.is_empty():
		print("MAID_WORK_AND_KITCHEN_LAYOUT_RUNTIME_OK")
		quit(0)
	else:
		quit(1)
