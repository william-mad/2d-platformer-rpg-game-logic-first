extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _extract_frame_values(anim: Animation) -> Array[int]:
	var frames: Array[int] = []
	for t in anim.get_track_count():
		if String(anim.track_get_path(t)) == "Sprite2D:frame":
			for k in anim.track_get_key_count(t):
				frames.append(int(anim.track_get_key_value(t, k)))
	return frames


func _animation_has_bound_normal_map(anim: Animation) -> bool:
	if anim == null:
		return false
	for t in anim.get_track_count():
		if String(anim.track_get_path(t)) == "Sprite2D:texture" and anim.track_get_key_count(t) > 0:
			var tex := anim.track_get_key_value(t, 0) as CanvasTexture
			if tex != null and tex.normal_texture != null:
				return tex.normal_texture.resource_path.ends_with("maid_actions_1_n.png")
	return false


func _sprite_visual_center(sprite: Sprite2D) -> Vector2:
	return sprite.global_position + Vector2(
		sprite.offset.x * sprite.global_scale.x,
		sprite.offset.y * sprite.global_scale.y
	)


func _run() -> void:
	# 1. Verify alpha parity across all 21 frames (0..20) of maid_actions_1_n.png vs maid_actions_1.png.
	var diff_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/maid/maid_actions_1.png"))
	var norm_img := Image.load_from_file(ProjectSettings.globalize_path("res://images/sprites/characters/maid/maid_actions_1_n.png"))
	_expect(diff_img != null and norm_img != null, "maid_actions_1.png and maid_actions_1_n.png load")
	if diff_img != null and norm_img != null:
		_expect(diff_img.get_size() == norm_img.get_size(), "maid_actions_1_n.png matches diffuse size")
		for idx in range(21):
			@warning_ignore("integer_division")
			var r := idx / 8
			var c := idx % 8
			var diff_px := 0
			var norm_px := 0
			var mismatch := 0
			for y in range(r * 128, (r + 1) * 128):
				for x in range(c * 128, (c + 1) * 128):
					var da := diff_img.get_pixel(x, y).a
					var na := norm_img.get_pixel(x, y).a
					if da > 0.0:
						diff_px += 1
					if na > 0.0:
						norm_px += 1
					if da != na:
						mismatch += 1
			_expect(diff_px > 0 and norm_px == diff_px and mismatch == 0, "maid_actions frame %d normal alpha matches diffuse 100%% (diff=%d norm=%d mismatch=%d)" % [idx, diff_px, norm_px, mismatch])

	# 2. Load realhometest and verify Maid chair eating (NpcStateEat + ScriptedHold) and sofa resting.
	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await physics_frame
	await process_frame
	await process_frame

	var world_time := root.get_node_or_null("WorldTime")
	var sim := root.get_node_or_null("NpcWorldSimulation")
	if sim != null:
		sim.set_process(false)
	if world_time != null and world_time.has_method("set_time_of_day_hours"):
		world_time.call("set_time_of_day_hours", 7.25)
	if sim != null and sim.has_method("prepare_first_breakfast"):
		sim.call("prepare_first_breakfast")
	await physics_frame
	await process_frame

	var locations := root.get_node_or_null("NpcLocations")
	var maid: CharacterBody2D = null
	if locations != null and locations.has_method("apply_simulated_record"):
		locations.call("apply_simulated_record", "maid", {
			"npc_id": "maid",
			"node_name": "MaidNpc",
			"npc_scene_path": "res://scenes/creatures/maid_npc.tscn",
			"scene_path": "res://scenes/testscenes/realhometest.tscn",
			"home_scene_path": "res://scenes/testscenes/realhometest.tscn",
			"last_position": Vector2(169.0, 373.0),
			"home_position": Vector2(169.0, 373.0),
			"spawn_random": false,
		})
		for _step in range(3):
			await physics_frame
			await process_frame
		maid = locations.call("get_live_npc", "maid") as CharacterBody2D
	if maid == null or not is_instance_valid(maid):
		maid = home.get_node_or_null("MaidNpc") as CharacterBody2D
	if maid == null or not is_instance_valid(maid):
		maid = load("res://scenes/creatures/maid_npc.tscn").instantiate() as CharacterBody2D
		maid.position = Vector2(169.0, 373.0)
		home.add_child(maid)
	for _step in range(3):
		await physics_frame
		await process_frame

	var anim_player := maid.get_node("AnimationPlayer") as AnimationPlayer
	var sprite := maid.get_node("Sprite2D") as Sprite2D
	var anim_ctrl := maid.get_node("NpcAnimationController") as NpcAnimationController
	var machine := maid.get_node("NpcStateMachine") as NpcStateMachine
	var rest_state := machine.get_state(&"Rest") as NpcStateRest
	var maid_seat := home.get_node("MaidMealSeat") as NpcMealPhaseSpot
	var couch_spot := home.get_node("HomeRestSpot") as NpcCasualSpot
	var oc1 := home.get_node("HouseInteractableOC1") as Sprite2D
	var sofa_layer := home.get_node("HouseInteractable2") as Sprite2D
	var player := home.get_node("Player") as Node2D
	var layers := home.get_node_or_null("HouseLayerController") as RealHomeHouseLayers
	_expect(layers != null, "HouseLayerController exists in realhometest")

	_expect(anim_player.has_animation(&"sit") and anim_player.has_animation(&"sit_occasional") and anim_player.has_animation(&"eat"), "Maid has authored sit, sit_occasional, and eat animations")
	if anim_player.has_animation(&"sit"):
		var sit_clip := anim_player.get_animation(&"sit")
		_expect(sit_clip.loop_mode == Animation.LOOP_LINEAR and _extract_frame_values(sit_clip) == [20], "Maid sit clip holds new static frame 20")
		_expect(_animation_has_bound_normal_map(sit_clip), "Maid sit clip binds maid_actions_1_n.png CanvasTexture")
	if anim_player.has_animation(&"sit_occasional"):
		var occ_clip := anim_player.get_animation(&"sit_occasional")
		_expect(occ_clip.loop_mode == Animation.LOOP_NONE and _extract_frame_values(occ_clip) == [16, 17, 18, 19], "Maid sit_occasional clip plays frames 16..19 one-shot")
		_expect(_animation_has_bound_normal_map(occ_clip), "Maid sit_occasional clip binds maid_actions_1_n.png CanvasTexture")
	if anim_player.has_animation(&"eat"):
		var eat_clip := anim_player.get_animation(&"eat")
		_expect(eat_clip.loop_mode == Animation.LOOP_LINEAR and _extract_frame_values(eat_clip) == [20, 16, 17, 18, 19, 20], "Maid eat clip holds frame 20 and occasionally plays 16..19")
		_expect(_animation_has_bound_normal_map(eat_clip), "Maid eat clip binds maid_actions_1_n.png CanvasTexture")
	for protected in ["sit", "sit_occasional", "eat", "rest_sit", "rest_couch_1"]:
		_expect(anim_ctrl.force_unflipped_animation_names.has(protected), "%s is unflipped-protected" % protected)

	# Verify clock-held scene load alignment (e.g. FirstCombatTutorial holding WorldTime while NPCs spawn at y=347 and fall to floor y=373).
	if world_time != null and world_time.has_method("acquire_clock_hold"):
		var hold_token_clock: int = int(world_time.call("acquire_clock_hold", home))
		machine.set_value(&"hunger", 80.0, null, false)
		maid.global_position = Vector2(169.0, 347.0)
		maid.velocity = Vector2.ZERO
		_expect(machine.assign_eat_target(maid_seat, 60), "Maid accepts Eat assignment at elevated seat spawn while clock is held")
		for _step in range(25):
			await physics_frame
			await process_frame
		layers.refresh_oc1_now()
		var held_chair_center := _sprite_visual_center(sprite)
		_expect(
			maid.global_position.y >= 372.0 and held_chair_center.distance_to(Vector2(169.0, 300.0)) <= 0.5,
			"Clock-held Maid stays aligned at (169, 300) after falling from y=347 to floor (pos=%s center=%s off=%s)" % [maid.global_position, held_chair_center, sprite.offset]
		)
		_expect(maid.z_index == -7, "Clock-held eating Maid layers behind table oc1 at z=-7")
		world_time.call("release_clock_hold", hold_token_clock, home)
		await physics_frame
		await process_frame

	# Verify dining chair alignment (-47 -> (169, 300)) during normal advancing-clock NpcStateEat.
	machine.set_value(&"hunger", 80.0, null, false)
	maid.global_position = Vector2(169.0, 373.0)
	maid.velocity = Vector2.ZERO
	if machine.current_state == null or machine.current_state.name != &"Eat":
		_expect(machine.assign_eat_target(maid_seat, 60), "Maid accepts Eat assignment on MaidMealSeat")
	for _step in range(4):
		await physics_frame
		await process_frame
	layers.refresh_oc1_now()

	var chair_center := _sprite_visual_center(sprite)
	_expect(machine.current_state != null and machine.current_state.name == &"Eat", "Maid enters Eat state at MaidMealSeat")
	_expect(anim_player.current_animation == &"eat" and sprite.frame in [16, 17, 18, 19, 20], "Maid plays eat sitting animation on chair (anim=%s frame=%d)" % [anim_player.current_animation, sprite.frame])
	anim_ctrl.face_x_direction(-1.0)
	_expect(not sprite.flip_h, "Maid stays unflipped on dining chair")
	_expect(chair_center.distance_to(Vector2(169.0, 300.0)) <= 0.5, "Maid aligns -47px on dining chair (169, 300) (got %s)" % chair_center)
	_expect(maid.z_index == -7 and maid.z_index < oc1.z_index, "Eating Maid layers behind table oc1 (-6) at z=-7 (got z=%d)" % maid.z_index)

	machine.set_value(&"hunger", 0.0, null, false)
	for _step in range(3):
		await physics_frame
		await process_frame
	layers.refresh_oc1_now()
	_expect(maid.z_index == 0 and sprite.offset == Vector2.ZERO, "Maid restores z_index and offset after leaving dining chair")

	# Verify FirstBreakfast ScriptedHold("eat") also aligns identically to (169, 300).
	var flow := root.get_node_or_null("GameplayFlow")
	var hold_token: int = int(flow.call("acquire_npc_control_claim", home, maid, &"test_maid_breakfast_seat", false)) if flow != null else 0
	if hold_token != 0:
		maid.global_position = Vector2(169.0, 376.0)
		machine.request_scripted_state(hold_token, &"ScriptedHold")
		machine.set_scripted_hold_animation(hold_token, &"eat")
		for _step in range(4):
			await physics_frame
			await process_frame
		layers.refresh_oc1_now()
		var scripted_center := _sprite_visual_center(sprite)
		_expect(anim_player.current_animation == &"eat" and sprite.frame in [16, 17, 18, 19, 20], "FirstBreakfast ScriptedHold plays Maid eat animation")
		_expect(scripted_center.distance_to(Vector2(169.0, 300.0)) <= 0.5, "FirstBreakfast ScriptedHold aligns Maid to (169, 300) (got %s)" % scripted_center)
		_expect(maid.z_index == -7, "FirstBreakfast ScriptedHold layers Maid behind table oc1 at z=-7")
		flow.call("release_npc_control_claim", hold_token, home)
		await process_frame

	# Verify sofa Rest at HomeRestSpot (-383, 368) with -14 offset -> visual center (-383, 302).
	_expect(couch_spot.owner_npc_ids.has(&"maid"), "HomeRestSpot allows Maid alongside Mom")
	machine.set_value(&"tired", 85.0, null, false)
	for trial in range(10):
		machine.set_action_target(&"Rest", null, machine.get_active_action_session_id())
		var resolved: Node2D = rest_state._resolve_rest_target()
		_expect(resolved == couch_spot, "Trial %d resolves HomeRestSpot for Maid" % trial)

	maid.global_position = Vector2(-383.0, 373.0)
	maid.velocity = Vector2.ZERO
	_expect(machine.assign_rest_target(couch_spot, 60), "Maid accepts Rest assignment on HomeRestSpot")
	for _step in range(4):
		await physics_frame
		await process_frame

	var sofa_center := _sprite_visual_center(sprite)
	_expect(machine.current_state == rest_state and rest_state.is_couch_resting(), "Maid enters couch Rest mode on HomeRestSpot")
	_expect(anim_player.current_animation == &"sit" and sprite.frame == 20, "Maid plays static sitting frame 20 on sofa (anim=%s frame=%d)" % [anim_player.current_animation, sprite.frame])
	# Verify occasional sitting animation triggers on sofa and returns to static frame 20.
	rest_state.couch_occasional_min_interval = 0.2
	rest_state.couch_occasional_max_interval = 0.2
	rest_state._occasional_timer = 0.1
	var saw_sofa_occasional := false
	var returned_to_sofa_static := false
	for _occ_step in range(80):
		rest_state.physics_process(0.05)
		anim_player.advance(0.05)
		if anim_player.current_animation == &"sit_occasional":
			saw_sofa_occasional = true
		elif saw_sofa_occasional and anim_player.current_animation == &"sit" and sprite.frame == 20:
			returned_to_sofa_static = true
			break
	_expect(saw_sofa_occasional and returned_to_sofa_static, "Sofa sitting occasionally plays sit_occasional (16..19) and returns to static frame 20")
	anim_ctrl.face_x_direction(-1.0)
	_expect(not sprite.flip_h, "Maid stays unflipped on sofa")
	_expect(sofa_center.distance_to(Vector2(-383.0, 302.0)) <= 0.5, "Maid aligns sofa -14 at (-383, 302) (got %s)" % sofa_center)
	_expect(
		maid.z_index == rest_state.couch_rest_z_index and maid.z_index > sofa_layer.z_index and maid.z_index < player.z_index,
		"Maid on sofa layers ahead of sofa (-8) and behind Player (1) (maid=%d)" % maid.z_index
	)
	_expect(rest_state.can_continue_during_talk() and rest_state.process_talk_overlay(0.05) == &"Rest", "Maid couch Rest continues cleanly during Talk overlay")

	machine.set_value(&"tired", 10.0, null, false)
	for _step in range(3):
		await physics_frame
		await process_frame
	_expect(not rest_state.is_couch_resting() and sprite.offset == Vector2.ZERO and maid.z_index == 0, "Maid cleans up offset and z_index when leaving sofa")

	# Also verify sofa Rest alignment when spawning elevated while clock is held.
	if world_time != null and world_time.has_method("acquire_clock_hold"):
		var hold_token_sofa: int = int(world_time.call("acquire_clock_hold", home))
		machine.set_value(&"tired", 85.0, null, false)
		maid.global_position = Vector2(-383.0, 347.0)
		maid.velocity = Vector2.ZERO
		_expect(machine.assign_rest_target(couch_spot, 60), "Maid accepts couch Rest at elevated spawn while clock is held")
		for _step in range(25):
			await physics_frame
			await process_frame
		var held_sofa_center := _sprite_visual_center(sprite)
		_expect(
			maid.global_position.y >= 372.0 and held_sofa_center.distance_to(Vector2(-383.0, 302.0)) <= 0.5,
			"Clock-held Maid stays aligned at (-383, 302) on sofa after falling to floor (pos=%s center=%s off=%s)" % [maid.global_position, held_sofa_center, sprite.offset]
		)
		machine.set_value(&"tired", 10.0, null, false)
		world_time.call("release_clock_hold", hold_token_sofa, home)
		for _step in range(3):
			await physics_frame
			await process_frame

	home.queue_free()
	await process_frame

	# 3. Verify outdoor village bench sitting in realtest1.tscn.
	var yard := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	root.add_child(yard)
	current_scene = yard
	await physics_frame
	await process_frame
	await process_frame

	var bench := yard.get_node_or_null("OutsideRestSpot") as NpcBenchRestSpot
	var yard_maid := yard.get_node_or_null("MaidNpc") as CharacterBody2D
	if bench != null and yard_maid != null:
		var seat := bench.get_seat(2)
		var y_anim := yard_maid.get_node("AnimationPlayer") as AnimationPlayer
		var y_sprite := yard_maid.get_node("Sprite2D") as Sprite2D
		var y_machine := yard_maid.get_node("NpcStateMachine") as NpcStateMachine
		var y_rest := y_machine.get_state(&"Rest") as NpcStateRest
		y_machine.set_value(&"tired", 85.0, null, false)
		yard_maid.global_position = Vector2(seat.global_position.x, 384.0)
		yard_maid.velocity = Vector2.ZERO
		_expect(y_machine.assign_rest_target(seat, 60), "Maid accepts bench seat Rest assignment")
		for _step in range(4):
			await physics_frame
			await process_frame
		var expected_bench_center := Vector2(roundf(seat.global_position.x), roundf(seat.get_bench_sprite_center_y() - 10.0))
		var bench_center := _sprite_visual_center(y_sprite)
		_expect(y_machine.current_state == y_rest and y_rest.is_bench_sitting(), "Maid enters bench sitting mode")
		_expect(y_anim.current_animation == &"sit" and y_sprite.frame == 20, "Maid plays static sitting frame 20 on bench")
		_expect(bench_center.distance_to(expected_bench_center) <= 0.5, "Maid aligns cleanly on bench seat %s (got %s)" % [expected_bench_center, bench_center])
		_expect(yard_maid.z_index == -7 and yard_maid.z_index > bench.z_index, "Bench-sitting Maid layers behind walking characters at z=-7")
		y_machine.set_value(&"tired", 10.0, null, false)
		for _step in range(3):
			await physics_frame
			await process_frame
		_expect(yard_maid.z_index == 0 and y_sprite.offset == Vector2.ZERO, "Bench-sitting Maid restores z_index and offset cleanly")

	yard.queue_free()
	await process_frame

	if failures.is_empty():
		print("MAID_SITTING_CHAIR_AND_SOFA_RUNTIME_OK")
		quit(0)
	else:
		print("MAID_SITTING_CHAIR_AND_SOFA_RUNTIME_FAILED count=%d" % failures.size())
		quit(1)
