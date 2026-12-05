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
	var interactable2 := home.get_node_or_null("HouseInteractable2") as Sprite2D
	var oc1 := home.get_node_or_null("HouseInteractableOC1") as Sprite2D
	var overplayer := home.get_node_or_null("HouseOverPlayerColliders") as Sprite2D
	var controller := home.get_node_or_null("HouseLayerController") as RealHomeHouseLayers
	var player := home.get_node_or_null("Player") as CharacterBody2D
	var maid_door := home.get_node_or_null("LockedSideRoomDoor") as Area2D
	var mom_door := home.get_node_or_null("MomBedroomDoor") as Area2D
	var mom_locked := home.get_node_or_null("MomBedroomLockedDoorFeedback")

	_expect(
		layout != null and interactable1 != null and mom_overlay != null and maid_overlay != null
		and interactable2 != null and oc1 != null and overplayer != null and controller != null
		and player != null and maid_door != null and mom_door != null and mom_locked != null,
		"All realhouse1 layers, overlays, controller, and doors exist in realhometest.tscn"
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
	#    - Walking/standing Player at dining table stays IN FRONT of OC1 (z=0 > oc1=-6)
	player.global_position = Vector2(110.0, 374.0)
	controller.refresh_oc1_now()
	_expect(player.z_index == 0 and player.z_index > oc1.z_index, "Walking player at table draws in front of OC1 table")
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
	_expect(player.z_index == 0 and not controller.is_character_under_oc1(player), "Player restores z_index=0 after leaving table action")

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
					player.z_index == 0 and player.z_index > oc1.z_index,
					"Walking Player remains in front of OC1 table while NPC is seated behind it"
				)
				machine.call("set_scripted_hold_animation", token, &"idle")
				controller.refresh_oc1_now()
				_expect(
					mom.z_index == 0 and not controller.is_character_under_oc1(mom),
					"NPC restores z_index=0 when no longer performing table action"
				)
				flow.call("release_npc_control_claim", token, home)

	home.queue_free()
	await _step_frames(2)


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
