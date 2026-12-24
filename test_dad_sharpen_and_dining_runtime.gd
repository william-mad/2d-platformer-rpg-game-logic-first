extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _extract_frame_values(anim: Animation) -> Array:
	var values: Array = []
	for t in anim.get_track_count():
		if String(anim.track_get_path(t)).ends_with(":frame"):
			for k in anim.track_get_key_count(t):
				values.append(int(anim.track_get_key_value(t, k)))
	return values


func _extract_frame_times(anim: Animation) -> Array[float]:
	var times: Array[float] = []
	for t in anim.get_track_count():
		if String(anim.track_get_path(t)).ends_with(":frame"):
			for k in anim.track_get_key_count(t):
				times.append(float(anim.track_get_key_time(t, k)))
	return times


func _animation_has_bound_normal_map(anim: Animation, suffix: String) -> bool:
	if anim == null:
		return false
	for t in anim.get_track_count():
		if String(anim.track_get_path(t)).ends_with(":texture") and anim.track_get_key_count(t) > 0:
			var tex := anim.track_get_key_value(t, 0) as CanvasTexture
			if tex != null and tex.normal_texture != null:
				return tex.normal_texture.resource_path.ends_with(suffix)
	return false


func _verify_alpha_parity(diff_path: String, norm_path: String, label: String) -> void:
	var diff_img := Image.load_from_file(ProjectSettings.globalize_path(diff_path))
	var norm_img := Image.load_from_file(ProjectSettings.globalize_path(norm_path))
	_expect(diff_img != null and norm_img != null, "%s diffuse and normal load" % label)
	if diff_img == null or norm_img == null:
		return
	_expect(diff_img.get_size() == norm_img.get_size(), "%s normal size matches diffuse" % label)
	if diff_img.get_size() != norm_img.get_size():
		return
	var mismatches := 0
	var opaque_count := 0
	for y in range(diff_img.get_height()):
		for x in range(diff_img.get_width()):
			var da := diff_img.get_pixel(x, y).a
			var na := norm_img.get_pixel(x, y).a
			if da > 0.0:
				opaque_count += 1
			if da != na:
				mismatches += 1
	_expect(opaque_count > 0 and mismatches == 0, "%s normal alpha matches diffuse 100%% (opaque=%d mismatches=%d)" % [label, opaque_count, mismatches])


func _run() -> void:
	# 1. Verify normal-map alpha parity for dad_sprites_n.png and seat 1_n.png.
	_verify_alpha_parity(
		"res://images/sprites/characters/dad/dad_sprites.png",
		"res://images/sprites/characters/dad/dad_sprites_n.png",
		"dad_sprites"
	)
	_verify_alpha_parity(
		"res://images/sprites/assets/seat 1.png",
		"res://images/sprites/assets/seat 1_n.png",
		"seat 1"
	)

	# 2. Verify outdoor yard scene: DadTrainingSeat + Dad sharpening on top of it behind walking characters.
	var yard := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	root.add_child(yard)
	current_scene = yard
	await physics_frame
	await process_frame
	await process_frame

	var seat_prop := yard.get_node_or_null("DadTrainingSeat") as Node2D
	var dummy := yard.get_node_or_null("PracticeDummy") as Node2D
	var spot := yard.get_node_or_null("DadTrainingSpot") as DadTrainingSpot
	var player := yard.get_node_or_null("Player") as Node2D
	var dad := yard.get_node_or_null("DadNpc") as CharacterBody2D
	if dad == null:
		var yard_locations := root.get_node_or_null("NpcLocations")
		if yard_locations != null and yard_locations.has_method("get_live_npc"):
			dad = yard_locations.call("get_live_npc", "dad") as CharacterBody2D
	if dad == null:
		dad = load("res://scenes/creatures/dad_npc.tscn").instantiate() as CharacterBody2D
		dad.position = Vector2(-650.0, 384.0)
		yard.add_child(dad)
		await process_frame
		await process_frame

	_expect(seat_prop != null and dummy != null and spot != null and player != null and dad != null, "Yard dummy, seat, training spot, player, and Dad exist")
	if seat_prop != null:
		_expect(seat_prop.position == Vector2(-660.0, 389.0), "DadTrainingSeat sits grounded at (-660, 389) beside PracticeDummy (got %s)" % seat_prop.position)
		_expect(seat_prop.z_index == -10, "DadTrainingSeat sits on background prop layer z=-10 (got %d)" % seat_prop.z_index)
		var seat_sprite := seat_prop.get_node_or_null("Sprite2D") as Sprite2D
		var seat_tex := seat_sprite.texture as CanvasTexture if seat_sprite != null else null
		_expect(
			seat_tex != null and seat_tex.diffuse_texture != null and seat_tex.normal_texture != null
			and seat_tex.diffuse_texture.resource_path.ends_with("seat 1.png")
			and seat_tex.normal_texture.resource_path.ends_with("seat 1_n.png"),
			"DadTrainingSeat binds seat 1.png + seat 1_n.png CanvasTexture"
		)

	var anim_player := dad.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var dad_sprite := dad.get_node_or_null("BodyVisual/DadSprite") as Sprite2D
	var anim_ctrl := dad.get_node_or_null("NpcAnimationController") as NpcAnimationController
	var machine := dad.get_node_or_null("NpcStateMachine") as NpcStateMachine
	_expect(anim_player != null and dad_sprite != null and anim_ctrl != null and machine != null, "Dad animation & state components exist")

	if anim_player != null:
		var sharpen := anim_player.get_animation(&"sharpen_blade")
		var eat_anim := anim_player.get_animation(&"eat")
		var idle_anim := anim_player.get_animation(&"idle")
		var walk_anim := anim_player.get_animation(&"walk")
		_expect(sharpen != null and eat_anim != null and idle_anim != null and walk_anim != null, "Dad has sharpen_blade, eat, idle, and walk clips")
		if sharpen != null:
			_expect(_extract_frame_values(sharpen) == [12, 13, 14, 15, 16, 17], "sharpen_blade plays frames 12..17 (got %s)" % [_extract_frame_values(sharpen)])
			var times := _extract_frame_times(sharpen)
			_expect(times.size() == 6, "sharpen_blade has 6 frame keyframes")
			if times.size() == 6:
				var d0 := times[1] - times[0] # f12 hilt hold
				var d1 := times[2] - times[1] # f13 smear
				var d4 := times[5] - times[4] # f16 tip hold
				var d5 := sharpen.length - times[5] # f17 smear
				_expect(d1 < d0 * 0.35 and d5 < d4 * 0.35, "Smear frames f13 (%.3fs) and f17 (%.3fs) play much faster than holds f12 (%.3fs) and f16 (%.3fs)" % [d1, d5, d0, d4])
			_expect(_animation_has_bound_normal_map(sharpen, "dad_sprites_n.png"), "sharpen_blade binds dad_sprites_n.png CanvasTexture outdoors")
		if eat_anim != null:
			_expect(_extract_frame_values(eat_anim) == [1], "Dad eat clip uses sitting frame 1 (got %s)" % [_extract_frame_values(eat_anim)])
			_expect(_animation_has_bound_normal_map(eat_anim, "dad_sprites_n.png"), "eat binds dad_sprites_n.png CanvasTexture")

	# Pause world sim so we can deterministically put Dad into RoutineTask at DadTrainingSpot.
	var sim := root.get_node_or_null("NpcWorldSimulation")
	if sim != null:
		sim.set_process(false)
	var world_time := root.get_node_or_null("WorldTime")
	if world_time != null and world_time.has_method("set_time_of_day_hours"):
		world_time.call("set_time_of_day_hours", 8.0)

	var initial_dad_z := dad.z_index
	dad.global_position = Vector2(-652.0, 384.0)
	dad.velocity = Vector2.ZERO
	await physics_frame
	var accepted := machine.assign_routine_task_target(spot, 88)
	_expect(accepted, "Dad accepts RoutineTask assignment on DadTrainingSpot")
	for _step in range(4):
		await physics_frame
		await process_frame

	spot.refresh_seated_presentation_now()
	print("YARD_DAD_SHARPEN pos=%s sprite_global=%s offset=%s z=%d anim=%s frame=%d flip_h=%s" % [
		dad.global_position, dad_sprite.global_position, dad_sprite.offset, dad.z_index, anim_player.current_animation, dad_sprite.frame, dad_sprite.flip_h
	])
	_expect(machine.current_state != null and machine.current_state.name == &"RoutineTask", "Dad enters RoutineTask at DadTrainingSpot")
	_expect(anim_player.current_animation == &"sharpen_blade", "Dad plays sharpen_blade at dummy (got %s)" % anim_player.current_animation)
	_expect(dad_sprite.frame in [12, 13, 14, 15, 16, 17], "Dad displays sharpening frame (got %d)" % dad_sprite.frame)
	_expect(is_equal_approx(dad.global_position.x, -660.0), "Dad snaps to stone seat center x=-660 (got %.1f)" % dad.global_position.x)
	_expect(dad_sprite.offset == Vector2(3.0, -2.0), "Dad sharpening sprite is centered on seat 1 and raised 2px up (got %s)" % dad_sprite.offset)
	_expect(not dad_sprite.flip_h, "Dad sharpening stays unflipped")
	_expect(
		dad.z_index == -7 and dad.z_index > seat_prop.z_index and dad.z_index < dummy.z_index and dad.z_index < player.z_index,
		"Sharpening Dad renders in front of seat (-10) and behind dummy (0) & Player (1) (dad z=%d)" % dad.z_index
	)

	# Leaving RoutineTask restores z_index and idle offset (feet grounded, not floating 57px!).
	machine.request_state(&"Idle", null, "test_leave_sharpen", 95)
	for _step in range(3):
		await physics_frame
		await process_frame
	spot.refresh_seated_presentation_now()
	_expect(dad.z_index == initial_dad_z, "Dad restores z_index=%d after leaving stone seat (got %d)" % [initial_dad_z, dad.z_index])
	_expect(dad_sprite.offset == Vector2(0.0, 57.0), "Dad idle restores ground-aligned offset (0, 57) (got %s)" % dad_sprite.offset)

	# Verify Player bench sitting layers behind walking NPCs (z=-7 < 0) and restores z=1 on stand-up.
	var bench := yard.get_node_or_null("OutsideRestSpot") as NpcBenchRestSpot
	var player_body := player as Player
	if bench != null and player_body != null:
		var seat0 := bench.get_seat(0)
		var orig_player_z := player_body.z_index
		player_body.global_position = Vector2(seat0.global_position.x, 384.0)
		await physics_frame
		await physics_frame
		if player_body.sit_on_bench_seat(seat0, bench._get_bench_sprite_center_y(), bench):
			await process_frame
			_expect(player_body.z_index == -7 and player_body.z_index < 0, "Bench-sitting Player layers behind walking NPCs at z=-7 (got %d)" % player_body.z_index)
			player_body.stand_up_from_bench()
			await process_frame
			_expect(player_body.z_index == orig_player_z, "Player restores z_index=%d after standing from bench (got %d)" % [orig_player_z, player_body.z_index])

	yard.queue_free()
	await process_frame

	# 3. Verify indoor dining room: DadMealSeat at far-right head chair (214, 347), Dad sits at cx=211 behind table oc1.
	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await physics_frame
	await process_frame
	await process_frame

	var dad_seat := home.get_node_or_null("DadMealSeat") as NpcMealPhaseSpot
	var maid_seat := home.get_node_or_null("MaidMealSeat") as NpcMealPhaseSpot
	var oc1 := home.get_node_or_null("HouseInteractableOC1") as Sprite2D
	var layers := home.get_node_or_null("RealHomeHouseLayers") as RealHomeHouseLayers
	_expect(dad_seat != null and dad_seat.position == Vector2(214.0, 347.0), "DadMealSeat sits on far-right head chair (214, 347)")
	_expect(maid_seat != null and maid_seat.position == Vector2(169.0, 347.0), "MaidMealSeat sits on right behind-table chair (169, 347)")

	if world_time != null and world_time.has_method("set_time_of_day_hours"):
		world_time.call("set_time_of_day_hours", 20.25)
	var kitchen_spot := home.get_node_or_null("MomMealCycleSpot") as NpcWorkSpot
	if sim != null and kitchen_spot != null and kitchen_spot.world_definition != null and world_time != null:
		var base_day_hours := floorf(float(world_time.call("get_total_hours")) / 24.0) * 24.0
		sim._start_meal_cycle_prep(kitchen_spot.world_definition, "dinner", base_day_hours + 19.0)
		sim.set_spot_value(kitchen_spot.world_definition.spot_id, kitchen_spot.world_definition.spot_value_done_threshold)
		sim._call_meal_cycle_food(kitchen_spot.world_definition, "dinner", base_day_hours + 20.0)
	await physics_frame
	await process_frame

	var locations := root.get_node_or_null("NpcLocations")
	var home_dad: CharacterBody2D = null
	if locations != null and locations.has_method("apply_simulated_record"):
		locations.call("apply_simulated_record", "dad", {
			"npc_id": "dad",
			"node_name": "DadNpc",
			"npc_scene_path": "res://scenes/creatures/dad_npc.tscn",
			"scene_path": "res://scenes/testscenes/realhometest.tscn",
			"home_scene_path": "res://scenes/testscenes/realhometest.tscn",
			"last_position": Vector2(214.0, 373.0),
			"home_position": Vector2(214.0, 373.0),
			"spawn_random": false,
		})
		for _step in range(3):
			await physics_frame
			await process_frame
		home_dad = locations.call("get_live_npc", "dad") as CharacterBody2D
	if home_dad == null or not is_instance_valid(home_dad):
		home_dad = home.get_node_or_null("DadNpc") as CharacterBody2D
	if home_dad == null or not is_instance_valid(home_dad):
		home_dad = load("res://scenes/creatures/dad_npc.tscn").instantiate() as CharacterBody2D
		home_dad.position = Vector2(214.0, 373.0)
		home.add_child(home_dad)
	for _step in range(4):
		await physics_frame
		await process_frame

	var home_anim := home_dad.get_node("AnimationPlayer") as AnimationPlayer
	var home_sprite := home_dad.get_node("BodyVisual/DadSprite") as Sprite2D
	var home_machine := home_dad.get_node("NpcStateMachine") as NpcStateMachine
	home_machine.set_value(&"hunger", 80.0, null, false)
	var eat_ok := home_machine.assign_eat_target(dad_seat, 60)
	_expect(eat_ok, "Dad accepts Eat assignment on DadMealSeat")
	for _step in range(4):
		await physics_frame
		await process_frame
	if layers != null:
		layers.refresh_oc1_now()

	var dad_visual_center := home_sprite.global_position + Vector2(home_sprite.offset.x * home_sprite.global_scale.x, home_sprite.offset.y * home_sprite.global_scale.y)
	print("HOME_DAD_EAT pos=%s sprite_global=%s offset=%s visual_center=%s z=%d anim=%s frame=%d flip_h=%s" % [
		home_dad.global_position, home_sprite.global_position, home_sprite.offset, dad_visual_center, home_dad.z_index, home_anim.current_animation, home_sprite.frame, home_sprite.flip_h
	])
	_expect(home_machine.current_state != null and home_machine.current_state.name == &"Eat", "Dad enters Eat state at DadMealSeat")
	_expect(home_anim.current_animation == &"eat" and home_sprite.frame == 1, "Dad plays sitting eat frame 1 (anim=%s frame=%d)" % [home_anim.current_animation, home_sprite.frame])
	_expect(not home_sprite.flip_h, "Dad sitting sprite stays unflipped facing left toward table")
	_expect(is_equal_approx(dad_visual_center.x, 211.0), "Dad dining visual center aligns at cx=211 (got %.1f)" % dad_visual_center.x)
	_expect(absf(dad_visual_center.y - 329.0) <= 1.0, "Dad dining visual center aligns at cy=329 (got %.1f)" % dad_visual_center.y)
	_expect(
		oc1 != null and home_dad.z_index == -7 and home_dad.z_index < oc1.z_index,
		"Eating Dad renders behind table oc1 (z=-6) at z=-7 (got z=%d)" % home_dad.z_index
	)
	_expect(_animation_has_bound_normal_map(home_anim.get_animation(&"eat"), "dad_sprites_n.png"), "Dad eat binds dad_sprites_n.png CanvasTexture indoors")

	# Leaving Eat restores Dad z_index cleanly.
	home_machine.set_value(&"hunger", 0.0, null, false)
	for _step in range(3):
		await physics_frame
		await process_frame
	if layers != null:
		layers.refresh_oc1_now()
	_expect(home_dad.z_index == 0, "Dad restores z_index=0 after leaving dining table (got %d)" % home_dad.z_index)

	# Also verify ScriptedHold("eat") (used by FirstBreakfast opening) seats Dad identically behind table at cx=211.
	var flow := root.get_node_or_null("GameplayFlow")
	var hold_token: int = int(flow.call("acquire_npc_control_claim", home, home_dad, &"test_breakfast_seat", false)) if flow != null else 0
	if hold_token != 0:
		home_dad.global_position = Vector2(214.0, 376.0)
		home_machine.request_scripted_state(hold_token, &"ScriptedHold")
		home_machine.set_scripted_hold_animation(hold_token, &"eat")
		for _step in range(4):
			await physics_frame
			await process_frame
		if layers != null:
			layers.refresh_oc1_now()
		var hold_center := home_sprite.global_position + Vector2(home_sprite.offset.x * home_sprite.global_scale.x, home_sprite.offset.y * home_sprite.global_scale.y)
		_expect(home_anim.current_animation == &"eat" and home_sprite.frame == 1 and not home_sprite.flip_h, "FirstBreakfast ScriptedHold plays Dad sitting frame 1 unflipped")
		_expect(is_equal_approx(hold_center.x, 211.0) and absf(hold_center.y - 329.0) <= 1.0, "FirstBreakfast ScriptedHold aligns Dad at (211, 329) (got %s)" % hold_center)
		_expect(home_dad.z_index == -7, "FirstBreakfast ScriptedHold layers Dad behind table oc1 at z=-7 (got %d)" % home_dad.z_index)
		flow.call("release_npc_control_claim", hold_token, home)

	# 4. Verify kitchen work raises Mom/Maid/Player up 3px and keeps all 3 behind walking NPCs (z<0) with Player over Mom/Maid.
	var home_player := home.get_node_or_null("Player") as Player
	if kitchen_spot != null and home_player != null:
		var player_orig_z := home_player.z_index
		var idle_spr := home_player.get_node_or_null("IdleSprite") as Sprite2D
		var idle_orig_offset := idle_spr.offset if idle_spr != null else Vector2.ZERO
		kitchen_spot.meal_cycle_enabled = true
		kitchen_spot.meal_cycle_stage = NpcWorkSpot.MEAL_STAGE_PREP_WORK
		kitchen_spot.meal_cycle_work_call_active = true
		kitchen_spot.meal_cycle_prep_owner_ids = [&"mom", &"maid", &"player"]
		kitchen_spot.work_needed = 100.0
		home_player.global_position = Vector2(kitchen_spot.global_position.x, 373.0)
		if not kitchen_spot.nearby_players.has(home_player):
			kitchen_spot.nearby_players.append(home_player)
		kitchen_spot._start_player_action(home_player, &"work", 0.0)
		kitchen_spot.refresh_active_workers_layout()
		_expect(home_player.z_index == -1 and home_player.z_index < 0, "Kitchen-working Player renders behind walking NPCs at z=-1 (got %d)" % home_player.z_index)
		if idle_spr != null:
			_expect(is_equal_approx(idle_spr.offset.y, idle_orig_offset.y - 3.0), "Kitchen-working Player lifts 3px up (got %.1f vs orig %.1f)" % [idle_spr.offset.y, idle_orig_offset.y])
		kitchen_spot._cancel_player_action()
		_expect(home_player.z_index == player_orig_z, "Player restores z_index=%d after leaving kitchen work (got %d)" % [player_orig_z, home_player.z_index])
		if idle_spr != null:
			_expect(is_equal_approx(idle_spr.offset.y, idle_orig_offset.y), "Player restores sprite offset after kitchen work")

	home.queue_free()
	await process_frame

	if failures.is_empty():
		print("DAD_SHARPEN_AND_DINING_RUNTIME_OK")
		quit(0)
	else:
		print("DAD_SHARPEN_AND_DINING_RUNTIME_FAILED count=%d" % failures.size())
		quit(1)
