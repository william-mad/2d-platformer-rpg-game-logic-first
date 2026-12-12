extends SceneTree

## Runtime verification for RealHomeTest realhouse1 layout, normal maps,
## proper layer ordering, per-door knob-turn animation (`interactable1(1)`),
## adapted Maid/Mom bedroom door positions, and dynamic `oc1` table depth.

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	await _run_tests()
	_finish()


func _run_tests() -> void:
	var packed := load("res://scenes/testscenes/realhometest.tscn") as PackedScene
	_expect(packed != null, "realhometest.tscn loads cleanly")
	if packed == null:
		return

	var home := packed.instantiate()
	home.name = "RealHouse1LayersTest"
	root.add_child(home)
	await _step_frames(3)

	var layout := home.get_node_or_null("HouseLayout") as Sprite2D
	var interactable1 := home.get_node_or_null("HouseInteractable1") as Sprite2D
	var mom_overlay := home.get_node_or_null("HouseInteractable1/MomDoorKnobOverlay") as Sprite2D
	var maid_overlay := home.get_node_or_null("HouseInteractable1/MaidDoorKnobOverlay") as Sprite2D
	var window_overlay := home.get_node_or_null("HouseInteractable1/BedroomWindowOverlay") as Sprite2D
	var interactable2 := home.get_node_or_null("HouseInteractable2") as Sprite2D
	var bed_overlay := home.get_node_or_null("HouseInteractable2/PlayerBedOverlay") as Sprite2D
	var oc1 := home.get_node_or_null("HouseInteractableOC1") as Sprite2D
	var zaxis_doors := home.get_node_or_null("HouseZAxisDoors") as Node2D
	var bedroom_zaxis := home.get_node_or_null("HouseZAxisDoors/BedroomDoorZAxisOverlay") as Sprite2D
	var bathroom_zaxis := home.get_node_or_null("HouseZAxisDoors/BathroomDoorZAxisOverlay") as Sprite2D
	var overplayer := home.get_node_or_null("HouseOverPlayerColliders") as Sprite2D
	var controller := home.get_node_or_null("HouseLayerController") as RealHomeHouseLayers
	var player := home.get_node_or_null("Player") as CharacterBody2D
	var sleep_spot := home.get_node_or_null("PlayerSleepSpot") as PlayerSleepSpot
	var bedroom_interior_door := home.get_node_or_null("BedroomClassroomInteriorDoor") as InteriorDoor
	var bathroom_interior_door := home.get_node_or_null("HallBathroomInteriorDoor") as InteriorDoor
	var maid_door := home.get_node_or_null("LockedSideRoomDoor") as Area2D
	var mom_door := home.get_node_or_null("MomBedroomDoor") as Area2D
	var mom_locked := home.get_node_or_null("MomBedroomLockedDoorFeedback")

	_expect(
		layout != null and interactable1 != null and mom_overlay != null and maid_overlay != null
		and window_overlay != null and interactable2 != null and bed_overlay != null
		and oc1 != null and zaxis_doors != null and bedroom_zaxis != null and bathroom_zaxis != null
		and overplayer != null and controller != null
		and player != null and sleep_spot != null and bedroom_interior_door != null and bathroom_interior_door != null
		and maid_door != null and mom_door != null and mom_locked != null,
		"All realhouse1 layers, overlays, z-axis doors, controller, sleep spot, and doors exist in realhometest.tscn"
	)
	if controller == null or player == null:
		home.queue_free()
		return

	# 1) Verify every layer binds its realhouse1 diffuse + matching _n.png normal map and aligns at (0, 55).
	_check_canvas_layer(layout, "realhouse1/layout_house.png", "realhouse1/layout_house_n.png", -10, Vector2(0, 55))
	_check_canvas_layer(interactable1, "realhouse1/layout_house_interactable1.png", "realhouse1/layout_house_interactable1_n.png", -9, Vector2(0, 55))
	_check_canvas_layer(interactable2, "realhouse1/layout_house_interactable2.png", "realhouse1/layout_house_interactable2_n.png", -8, Vector2(0, 55))
	_check_canvas_layer(oc1, "realhouse1/layout_house_interactable_oc1.png", "realhouse1/layout_house_interactable_oc1_n.png", -6, Vector2(0, 55))
	_check_canvas_layer(overplayer, "realhouse1/layout_house_overplayercolliders.png", "realhouse1/layout_house_overplayercolliders_n.png", 15, Vector2(0, 55))
	_check_canvas_layer(mom_overlay, "realhouse1/layout_house_interactable1(1).png", "realhouse1/layout_house_interactable1(1)_n.png", 0, Vector2(-248, 229))
	_check_canvas_layer(maid_overlay, "realhouse1/layout_house_interactable1(1).png", "realhouse1/layout_house_interactable1(1)_n.png", 0, Vector2(546, 229))
	_check_canvas_layer(window_overlay, "realhouse1/layout_house2_interactable_window.png", "realhouse1/layout_house2_interactable_window_n.png", 0, Vector2(-896, 176))
	_check_canvas_layer(bed_overlay, "realhouse1/layout_house2_interactable_player_bed.png", "realhouse1/layout_house2_interactable_player_bed_n.png", 0, Vector2(-872, 264))
	_check_canvas_layer(bedroom_zaxis, "realhouse1/layout_house2_door_zaxis.png", "realhouse1/layout_house2_door_zaxis_n.png", 0, Vector2(-607, 245))
	_check_canvas_layer(bathroom_zaxis, "realhouse1/layout_house2_door_zaxis.png", "realhouse1/layout_house2_door_zaxis_n.png", 0, Vector2(641, 246))
	_expect(
		zaxis_doors.position == Vector2(0, 55)
		and zaxis_doors.z_index == 8
		and zaxis_doors.z_index > player.z_index
		and zaxis_doors.z_index < overplayer.z_index,
		"HouseZAxisDoors layers ahead of characters (0 < 8) and behind HouseOverPlayerColliders (8 < 15)"
	)
	_expect(
		bedroom_zaxis.hframes == 3 and bathroom_zaxis.hframes == 3
		and not bedroom_zaxis.visible and not bathroom_zaxis.visible
		and not bedroom_zaxis.flip_h and not bathroom_zaxis.flip_h,
		"Bedroom and bathroom z-axis doors use 3 frames, start closed/hidden, and keep native direction (flip_h=false)"
	)
	_expect(window_overlay.hframes == 4 and bed_overlay.hframes == 4, "Bedroom window and player bed overlays both use 4 horizontal frames")
	_expect(bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_EMPTY, "Player bed starts empty during normal house entry")
	_expect(not mom_overlay.visible and not maid_overlay.visible, "Door knob overlays start hidden")

	# 2) Verify Maid's bedroom door and Mom's bedroom door align to the painted doors.
	_expect(maid_door.position == Vector2(545.0, 368.0), "Maid bedroom door sits centered on painted door (545, 368)")
	_expect(mom_door.position == Vector2(-248.0, 367.0), "Mom bedroom door sits centered on painted door (-248, 367)")

	# 3) Test Maid door knob turn on interaction (only Maid door turns, then returns to idle).
	var dialogue_ctrl := root.get_node_or_null("DialogueController")
	maid_door.call("_on_body_entered", player)
	var router := player.get_node_or_null("InteractionRouter") as InteractionRouter
	_expect(router != null and _press_up(router), "Up interacts with Maid bedroom door")
	if router != null:
		_release_up(router)
	_expect(controller.is_door_knob_turned(&"maid") and maid_overlay.visible, "Maid door knob turns on interaction")
	_expect(not controller.is_door_knob_turned(&"mom") and not mom_overlay.visible, "Mom door knob stays idle when Maid door is tried")
	if dialogue_ctrl != null and bool(dialogue_ctrl.call("is_dialogue_active")):
		dialogue_ctrl.call("cancel_dialogue", "realhouse1_test")
	# Advance past full rattle duration (0.42s)
	controller._process(0.16) # gap between turns -> idle
	_expect(not maid_overlay.visible, "Maid door knob briefly relaxes mid-rattle")
	controller._process(0.10) # second turn -> turned
	_expect(maid_overlay.visible, "Maid door knob turns a second time during rattle")
	controller._process(0.25) # finished -> idle
	_expect(not maid_overlay.visible, "Maid door knob returns to idle after rattle completes")
	maid_door.call("_on_body_exited", player)
	LockedDoorCue.clear(player)

	# 4) Test Mom door knob turn on locked door interaction (only Mom door turns).
	mom_locked.call("_on_interaction_area_body_entered", player)
	_expect(router != null and _press_up(router), "Up interacts with locked Mom bedroom door")
	if router != null:
		_release_up(router)
	_expect(controller.is_door_knob_turned(&"mom") and mom_overlay.visible, "Mom door knob turns on locked attempt")
	_expect(not controller.is_door_knob_turned(&"maid") and not maid_overlay.visible, "Maid door knob stays idle when Mom door is tried")
	controller._process(0.50)
	_expect(not mom_overlay.visible, "Mom door knob returns to idle after rattle")
	mom_locked.call("_on_interaction_area_body_exited", player)
	LockedDoorCue.clear(player)

	# 5) Test dynamic OC1 table layering:
	#    - Walking/standing Player at dining table stays IN FRONT of OC1 (default_player_z > oc1=-6)
	var default_player_z := player.z_index
	player.global_position = Vector2(110.0, 374.0)
	controller.refresh_oc1_now()
	_expect(player.z_index == default_player_z and player.z_index > oc1.z_index, "Walking player at table draws in front of OC1 table")
	_expect(not controller.is_character_under_oc1(player), "Walking player is not flagged under OC1")

	#    - Player performing a seated/eating action at the table goes BEHIND OC1 (-7) and IN FRONT OF chairs (-8)
	player.set("active_spot_action", &"eat")
	controller.refresh_oc1_now()
	_expect(
		controller.is_character_under_oc1(player)
		and player.z_index == -7
		and player.z_index > interactable2.z_index
		and player.z_index < oc1.z_index,
		"Player acting at dining table renders between chairs (-8) and OC1 table (-6)"
	)
	player.set("active_spot_action", &"")
	controller.refresh_oc1_now()
	_expect(player.z_index == default_player_z and not controller.is_character_under_oc1(player), "Player restores original z_index after leaving table action")

	#    - Seated/eating NPC at table goes under OC1 while walking Player right beside them stays in front of OC1!
	var mom_scene := load("res://scenes/creatures/mom_npc.tscn") as PackedScene
	if mom_scene != null:
		var mom := mom_scene.instantiate() as Node2D
		mom.position = Vector2(60.0, 374.0)
		home.add_child(mom)
		await _step_frames(2)
		var machine := mom.get_node_or_null("NpcStateMachine")
		var flow := root.get_node_or_null("GameplayFlow")
		if machine != null and flow != null:
			var token: int = int(flow.call("acquire_npc_control_claim", home, mom, &"oc1_test", false))
			if token != 0:
				machine.call("request_scripted_state", token, &"ScriptedHold")
				machine.call("set_scripted_hold_animation", token, &"eat")
				await _step_frames(2)
				controller.refresh_oc1_now()
				_expect(
					controller.is_character_under_oc1(mom)
					and mom.z_index == -7
					and mom.z_index < oc1.z_index
					and mom.z_index > interactable2.z_index,
					"Eating NPC at table sits behind OC1 table (-6) and in front of chairs (-8)"
				)
				_expect(
					player.z_index == default_player_z and player.z_index > oc1.z_index,
					"Walking Player remains in front of OC1 table while NPC is seated behind it"
				)
				machine.call("set_scripted_hold_animation", token, &"idle")
				controller.refresh_oc1_now()
				_expect(
					mom.z_index == 0 and not controller.is_character_under_oc1(mom),
					"NPC restores z_index=0 when no longer performing table action"
				)

				# 6) Test bathroom shower off-when-idle, procedural water/steam FX, and translucent bather in front of curtain:
				var shower_spot := home.get_node_or_null("MomShowerRoutineSpot") as NpcShowerSpot
				_expect(
					shower_spot != null and shower_spot.position == Vector2(856.0, 343.0),
					"MomShowerRoutineSpot centers behind the painted shower curtain (856, 343)"
				)
				if shower_spot != null:
					shower_spot.refresh_shower_state_now()
					_expect(
						not shower_spot.is_shower_running()
						and not shower_spot.water_particles.emitting
						and not shower_spot.splash_particles.emitting
						and not shower_spot.steam_particles.emitting
						and not shower_spot.top_steam_particles.emitting,
						"Shower stays off when nobody is using it"
					)
					_expect(
						shower_spot.water_particles.texture != null
						and shower_spot.splash_particles.texture != null
						and shower_spot.steam_particles.texture != null
						and shower_spot.top_steam_particles.texture != null,
						"Shower water, splash, and steam use custom procedural textures"
					)

				var mom_sprite := mom.get_node_or_null("Sprite2D") as Sprite2D
				var mom_top_overlay := mom.get_node_or_null("Sprite2D/TopOverlaySprite2D") as Sprite2D
				var orig_sprite_offset := mom_sprite.offset if mom_sprite != null else Vector2.ZERO
				var orig_overlay_offset := mom_top_overlay.offset if mom_top_overlay != null else Vector2.ZERO
				mom.position = Vector2(856.0, 374.0)
				controller.refresh_oc1_now()
				if shower_spot != null:
					shower_spot.refresh_shower_state_now()
				_expect(
					mom.z_index == 0
					and not controller.is_character_showering_in_curtain(mom)
					and (shower_spot == null or not shower_spot.is_shower_running()),
					"Standing in bathroom without showering leaves shower off and character opaque at z=0"
				)

				machine.call("set_scripted_hold_animation", token, &"shower")
				controller.refresh_oc1_now()
				if shower_spot != null:
					shower_spot.refresh_shower_state_now()
				await _step_frames(3)
				var expected_lift_y := -(9.0 / (mom_sprite.global_scale.y if mom_sprite != null and absf(mom_sprite.global_scale.y) > 0.001 else 1.0))
				var expected_overlay_lift_y := -(9.0 / (mom_top_overlay.global_scale.y if mom_top_overlay != null and absf(mom_top_overlay.global_scale.y) > 0.001 else 1.0))
				_expect(
					shower_spot != null
					and shower_spot.is_shower_running()
					and shower_spot.water_particles.emitting
					and shower_spot.splash_particles.emitting
					and shower_spot.steam_particles.emitting
					and shower_spot.top_steam_particles.emitting,
					"Shower water, splash, and steam turn on while someone is actively showering"
				)
				_expect(
					controller.is_character_showering_in_curtain(mom)
					and mom.visible
					and mom.z_index == -5
					and mom.z_index > oc1.z_index
					and mom.z_index < player.z_index,
					"Showering NPC stays visible in front of shower curtain (-5 > -6) and behind walking characters (0)"
				)
				_expect(
					mom_sprite != null
					and mom_sprite.modulate.a > 0.15
					and mom_sprite.modulate.a < 0.5,
					"Showering NPC body sprite alpha lowers to translucent frosted curtain level (got %s)" % [str(mom_sprite.modulate.a if mom_sprite != null else -1.0)]
				)
				_expect(
					mom_sprite != null
					and is_equal_approx(mom_sprite.offset.y, orig_sprite_offset.y + expected_lift_y)
					and (mom_top_overlay == null or is_equal_approx(mom_top_overlay.offset.y, orig_overlay_offset.y + expected_overlay_lift_y)),
					"Showering NPC visual sprites lift upward by 9 px for second depth plane (sprite offset=%s, overlay offset=%s)" % [
						str(mom_sprite.offset if mom_sprite != null else Vector2.ZERO),
						str(mom_top_overlay.offset if mom_top_overlay != null else Vector2.ZERO),
					]
				)

				machine.call("set_scripted_hold_animation", token, &"idle")
				controller.refresh_oc1_now()
				if shower_spot != null:
					shower_spot.refresh_shower_state_now()
				_expect(
					mom.z_index == 0
					and not controller.is_character_showering_in_curtain(mom)
					and (mom_sprite == null or (is_equal_approx(mom_sprite.modulate.a, 1.0) and mom_sprite.offset.is_equal_approx(orig_sprite_offset)))
					and (mom_top_overlay == null or mom_top_overlay.offset.is_equal_approx(orig_overlay_offset))
					and (shower_spot == null or (not shower_spot.is_shower_running() and not shower_spot.water_particles.emitting and not shower_spot.steam_particles.emitting)),
					"Finishing shower restores z_index=0, full sprite alpha=1.0, original sprite offsets, and turns off shower particles"
				)
				flow.call("release_npc_control_claim", token, home)

	# 7) Test bedroom window day/twilight/night/deep-night progression synced to WorldTime:
	var world_time := root.get_node_or_null("WorldTime")
	_expect(world_time != null, "WorldTime autoload exists for bedroom window checks")
	if world_time != null:
		var window_cases: Array = [
			[13.0, RealHomeHouseLayers.WINDOW_FRAME_DAY, "midday"],
			[7.0, RealHomeHouseLayers.WINDOW_FRAME_DAY, "morning 07:00"],
			[18.75, RealHomeHouseLayers.WINDOW_FRAME_TWILIGHT, "dusk 18:45"],
			[6.0, RealHomeHouseLayers.WINDOW_FRAME_TWILIGHT, "dawn 06:00"],
			[19.75, RealHomeHouseLayers.WINDOW_FRAME_NIGHT, "evening 19:45"],
			[22.0, RealHomeHouseLayers.WINDOW_FRAME_DEEP_NIGHT, "deep night 22:00"],
			[3.0, RealHomeHouseLayers.WINDOW_FRAME_DEEP_NIGHT, "late night 03:00"],
		]
		for case_item in window_cases:
			var test_hour := float(case_item[0])
			var expected_frame := int(case_item[1])
			var case_label := String(case_item[2])
			world_time.call("set_time", 0, test_hour)
			controller.refresh_window_now()
			_expect(
				window_overlay.frame == expected_frame and controller.get_bedroom_window_frame() == expected_frame,
				"Bedroom window uses frame %d at %s (got %d)" % [expected_frame, case_label, window_overlay.frame]
			)

	# 8) Test sleeping player bed overlay during PlayerSleepSpot sleep, cancel, and overnight completion:
	if sleep_spot != null and world_time != null:
		world_time.call("set_time", 0, 22.0)
		controller.refresh_window_now()
		player.global_position = sleep_spot.global_position
		player.set("sleep_need", 100.0)
		sleep_spot.call("_on_body_entered", player)
		sleep_spot.sleep_duration_seconds = 1.2
		sleep_spot.fade_out_seconds = 0.0
		sleep_spot.black_hold_seconds = 0.0
		sleep_spot.fade_in_seconds = 0.0
		var idle_sprite := player.get_node_or_null("IdleSprite") as Sprite2D
		var move_sprite := player.get_node_or_null("MovementSprite") as Sprite2D
		_expect(sleep_spot.interact(player), "Player starts sleeping at PlayerSleepSpot")
		controller.refresh_bed_now()
		_expect(
			bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_AWAKE
			and controller.is_player_in_bed()
			and idle_sprite != null and is_zero_approx(idle_sprite.modulate.a)
			and move_sprite != null and is_zero_approx(move_sprite.modulate.a),
			"Getting into bed shows awake-in-bed frame 1 and hides standing player body sprites"
		)
		sleep_spot._update_sleep_action(0.30)
		controller.refresh_bed_now()
		_expect(
			bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_DROWSY,
			"Drifting off in bed advances to drowsy half-open frame 2 (got %d)" % bed_overlay.frame
		)
		sleep_spot._update_sleep_action(0.30)
		controller.refresh_bed_now()
		_expect(
			bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_ASLEEP,
			"Falling asleep switches to eyes-closed frame 3 (got %d)" % bed_overlay.frame
		)
		# Cancel sleep -> immediately clears bed back to empty and restores standing player sprites.
		sleep_spot.call("_cancel_sleep")
		controller.refresh_bed_now()
		_expect(
			bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_EMPTY
			and not controller.is_player_in_bed()
			and idle_sprite != null and is_equal_approx(idle_sprite.modulate.a, 1.0)
			and move_sprite != null and is_equal_approx(move_sprite.modulate.a, 1.0),
			"Cancelling sleep restores empty bed frame 0 and full standing player sprite alpha"
		)

		# Complete full overnight sleep -> window updates from deep night (3) to dawn (1) and player exits bed.
		sleep_spot.sleep_duration_seconds = 0.05
		player.set("sleep_need", 100.0)
		_expect(sleep_spot.interact(player), "Player starts overnight sleep transition")
		for _tick in range(40):
			if not sleep_spot.is_player_sleeping():
				break
			await _step_frames(1)
		controller.refresh_bed_now()
		controller.refresh_window_now()
		_expect(
			not sleep_spot.is_player_sleeping()
			and bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_EMPTY
			and idle_sprite != null and is_equal_approx(idle_sprite.modulate.a, 1.0),
			"Completing overnight sleep returns bed to empty frame 0 and restores player visuals"
		)
		_expect(
			window_overlay.frame == RealHomeHouseLayers.WINDOW_FRAME_TWILIGHT,
			"Overnight sleep to 06:00 shifts bedroom window from deep night to dawn twilight frame 1 (got %d)" % window_overlay.frame
		)
		sleep_spot.call("_on_body_exited", player)

	# 9) Test z-axis door open/close progression for bedroom and bathroom (never flipping, independent doors):
	await _verify_zaxis_door_cycle(controller, bedroom_interior_door, &"bedroom", &"bathroom", bedroom_zaxis, bathroom_zaxis, player)
	await _verify_zaxis_door_cycle(controller, bathroom_interior_door, &"bathroom", &"bedroom", bathroom_zaxis, bedroom_zaxis, player)

	home.queue_free()
	await _step_frames(2)


func _verify_zaxis_door_cycle(
	controller: RealHomeHouseLayers,
	door: InteriorDoor,
	door_key: StringName,
	other_key: StringName,
	overlay: Sprite2D,
	other_overlay: Sprite2D,
	player: CharacterBody2D
) -> void:
	door.close_delay_seconds = 0.01
	var anim := door.get_node("AnimationPlayer") as AnimationPlayer
	# Approach from LEFT side first, then RIGHT side, verifying flip_h stays false both ways.
	for side_dir in [-1.0, 1.0]:
		player.global_position = Vector2(door.global_position.x + side_dir * 42.0, 374.0)
		var res: Dictionary = door.request_passage(player)
		_expect(bool(res.get("accepted", false)), "%s door grants passage from side %s" % [String(door_key), str(side_dir)])
		controller.refresh_zaxis_doors_now()
		_expect(
			overlay.visible and not overlay.flip_h and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_AJAR,
			"%s z-axis door opens on frame 0 without flipping (vis=%s, frame=%d, flip=%s)" % [
				String(door_key), str(overlay.visible), overlay.frame, str(overlay.flip_h)
			]
		)
		_expect(
			not other_overlay.visible and not controller.is_zaxis_door_visible(other_key),
			"%s z-axis door stays hidden while %s door opens" % [String(other_key), String(door_key)]
		)
		anim.seek(0.09, true)
		controller.refresh_zaxis_doors_now()
		_expect(
			overlay.visible and not overlay.flip_h and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_HALF,
			"%s z-axis door passes through half-open frame 1 mid-open (got %d)" % [String(door_key), overlay.frame]
		)
		anim.seek(0.16, true)
		controller.refresh_zaxis_doors_now()
		_expect(
			overlay.visible and not overlay.flip_h and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_OPEN,
			"%s z-axis door reaches wide-open frame 2 (got %d)" % [String(door_key), overlay.frame]
		)
		# Finish open animation -> stays held at wide-open frame 2 while passage is active.
		await create_timer(0.05).timeout
		controller.refresh_zaxis_doors_now()
		_expect(
			overlay.visible and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_OPEN and not overlay.flip_h,
			"%s z-axis door stays wide open on frame 2 while actor is crossing" % String(door_key)
		)
		# Clear doorway to opposite side -> close animation plays 2 -> 1 -> 0 -> hidden.
		player.global_position.x = door.global_position.x - side_dir * (door.clearance_distance + 8.0)
		door.call("_physics_process", 0.0)
		await create_timer(0.03).timeout
		if anim.is_playing() and anim.current_animation == &"close":
			anim.seek(0.02, true)
			controller.refresh_zaxis_doors_now()
			_expect(
				overlay.visible and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_OPEN,
				"%s z-axis door starts closing from frame 2 (got %d)" % [String(door_key), overlay.frame]
			)
			anim.seek(0.09, true)
			controller.refresh_zaxis_doors_now()
			_expect(
				overlay.visible and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_HALF,
				"%s z-axis door closes through frame 1 (got %d)" % [String(door_key), overlay.frame]
			)
			anim.seek(0.15, true)
			controller.refresh_zaxis_doors_now()
			_expect(
				overlay.visible and overlay.frame == RealHomeHouseLayers.ZAXIS_DOOR_FRAME_AJAR,
				"%s z-axis door finishes closing through frame 0 (got %d)" % [String(door_key), overlay.frame]
			)
		await create_timer(0.24).timeout
		controller.refresh_zaxis_doors_now()
		_expect(
			not overlay.visible and not overlay.flip_h and not controller.is_zaxis_door_visible(door_key),
			"%s z-axis door hides cleanly once closed (vis=%s)" % [String(door_key), str(overlay.visible)]
		)


func _check_canvas_layer(
	sprite: Sprite2D,
	diffuse_suffix: String,
	normal_suffix: String,
	expected_z: int,
	expected_pos: Vector2
) -> void:
	if sprite == null:
		failures.append("Missing sprite for %s" % diffuse_suffix)
		return
	var ct := sprite.texture as CanvasTexture
	_expect(
		ct != null and ct.diffuse_texture != null and ct.diffuse_texture.resource_path.ends_with(diffuse_suffix),
		"%s binds diffuse %s" % [sprite.name, diffuse_suffix]
	)
	_expect(
		ct != null and ct.normal_texture != null and ct.normal_texture.resource_path.ends_with(normal_suffix),
		"%s binds normal %s" % [sprite.name, normal_suffix]
	)
	_expect(sprite.z_index == expected_z, "%s has z_index=%d (got %d)" % [sprite.name, expected_z, sprite.z_index])
	_expect(sprite.position == expected_pos, "%s has position=%s (got %s)" % [sprite.name, str(expected_pos), str(sprite.position)])


func _press_up(router: InteractionRouter) -> bool:
	var ev := InputEventAction.new()
	ev.action = &"up"
	ev.pressed = true
	return router.route_input(ev)


func _release_up(router: InteractionRouter) -> void:
	var ev := InputEventAction.new()
	ev.action = &"up"
	ev.pressed = false
	router.route_input(ev)


func _step_frames(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("REALHOUSE1_LAYERS_RUNTIME_OK")
		quit(0)
		return
	for f in failures:
		push_error("REALHOUSE1 TEST FAILURE: " + f)
	quit(1)
