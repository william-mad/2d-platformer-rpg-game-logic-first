extends "res://test/native_scene_tree_test.gd"

const MobileControlsClass := preload("res://scripts/ui/mobile_gameplay_controls.gd")

var controls: MobileGameplayControls


func before_each() -> void:
	controls = MobileControlsClass.new()
	controls.force_enabled = true
	controls.set_deferred("size", Vector2(754.0, 496.0))
	add_child_autofree(controls)
	controls.size = Vector2(754.0, 496.0)
	controls.refresh_for_platform()


func after_each() -> void:
	controls.call("_release_all_actions")


func test_force_enabled_exposes_controls_for_headless_verification() -> void:
	assert_true(controls.visible, "forced mobile controls should be visible in headless tests")
	assert_true(controls.get_action_button_center(&"up").x < controls.size.x * 0.5, "door belongs to the opposite thumb from movement")
	assert_eq(controls.get_joystick_center(), Vector2(658.0, 392.0))
	assert_eq(controls.get_menu_button_center(), Vector2(377.0, 34.0))


func test_player_hud_contains_mobile_control_overlay() -> void:
	var hud_scene := load("res://00 _global/player_hud/player hud.tscn") as PackedScene
	assert_not_null(hud_scene, "player HUD scene should load")
	var hud := hud_scene.instantiate()
	add_child_autofree(hud)
	assert_not_null(
		hud.get_node_or_null("MobileGameplayControls"),
		"player HUD should include the mobile controls overlay"
	)


func test_menu_touch_target_is_centered_without_adding_a_panel() -> void:
	assert_true(
		bool(controls.call("_is_menu_touch", controls.get_menu_button_center())),
		"MENU label center should be a valid touch target"
	)
	assert_false(
		bool(controls.call("_is_menu_touch", Vector2(377.0, 150.0))),
		"MENU touch target should stay compact near the top edge"
	)


func test_unowned_touch_is_left_for_other_mobile_ui() -> void:
	assert_false(
		bool(controls.call("_begin_touch", 99, Vector2(377.0, 150.0))),
		"touches away from gameplay controls must remain available to dialogue and menus"
	)
	assert_false(bool(controls.call("_end_touch", 99)))


func test_z_button_presses_and_releases_attack() -> void:
	controls.call("_input", _touch(1, controls.get_action_button_center(&"attack"), true))
	assert_true(Input.is_action_pressed(&"attack"), "Z touch should press attack")
	controls.call("_input", _touch(1, controls.get_action_button_center(&"attack"), false))
	assert_false(Input.is_action_pressed(&"attack"), "lifting Z touch should release attack")


func test_x_and_c_buttons_support_simultaneous_touches() -> void:
	controls.call("_input", _touch(2, controls.get_action_button_center(&"dash"), true))
	controls.call("_input", _touch(3, controls.get_action_button_center(&"charm"), true))
	assert_true(Input.is_action_pressed(&"dash"), "X touch should press dash")
	assert_false(Input.is_action_pressed(&"attach_rope"), "mobile X should not press rope")
	assert_true(Input.is_action_pressed(&"charm"), "C touch should press interaction")
	controls.call("_input", _touch(2, controls.get_action_button_center(&"dash"), false))
	assert_false(Input.is_action_pressed(&"dash"), "X releases independently")
	assert_true(Input.is_action_pressed(&"charm"), "C remains held by its own finger")
	controls.call("_input", _touch(3, controls.get_action_button_center(&"charm"), false))


func test_joystick_translates_horizontal_drag_to_actions() -> void:
	var center := controls.get_joystick_center()
	controls.call("_input", _touch(4, center + Vector2(60.0, 0.0), true))
	assert_true(Input.is_action_pressed(&"right"), "rightward joystick touch should press right")
	controls.call("_input", _drag(4, center + Vector2(-60.0, 0.0)))
	assert_false(Input.is_action_pressed(&"right"), "crossing the joystick should release right")
	assert_true(Input.is_action_pressed(&"left"), "crossing the joystick should press left")
	controls.call("_input", _touch(4, center + Vector2(-60.0, 0.0), false))
	assert_false(Input.is_action_pressed(&"left"), "lifting joystick touch should release movement")


func test_joystick_jump_cannot_also_open_a_door() -> void:
	var center := controls.get_joystick_center()
	controls.call("_input", _touch(5, center + Vector2(0.0, -60.0), true))
	assert_false(Input.is_action_pressed(&"up"), "jumping near a doorway must not activate it")
	assert_true(Input.is_action_pressed(&"jump"), "upward joystick touch should press jump")
	controls.call("_input", _touch(5, center + Vector2(0.0, -60.0), false))
	assert_false(Input.is_action_pressed(&"up"), "lifting joystick touch should release up")
	assert_false(Input.is_action_pressed(&"jump"), "lifting joystick touch should release jump")


func test_door_button_works_independently_of_movement_and_jump() -> void:
	controls._input(_touch(1, controls.get_joystick_center() + Vector2(60, 0), true))
	controls._input(_touch(2, controls.get_action_button_center(&"up"), true))
	assert_true(Input.is_action_pressed(&"right") and Input.is_action_pressed(&"up"), "one thumb can move while the other opens a door")
	assert_false(Input.is_action_pressed(&"jump"), "the door button never jumps")
	controls._input(_touch(2, Vector2.ZERO, false))
	assert_false(Input.is_action_pressed(&"up"))
	assert_true(Input.is_action_pressed(&"right"), "releasing door does not stop movement")


func test_thumb_drift_does_not_chatter_or_accidentally_jump_or_crouch() -> void:
	var center := controls.get_joystick_center()
	controls._input(_touch(1, center + Vector2(16, -24), true))
	assert_true(Input.is_action_pressed(&"right"), "small horizontal motion begins running")
	assert_false(Input.is_action_pressed(&"jump"), "shallow upward drift is not a jump")
	controls._input(_drag(1, center + Vector2(11, 25)))
	assert_true(Input.is_action_pressed(&"right"), "movement survives small threshold jitter")
	assert_false(Input.is_action_pressed(&"crouch"), "shallow downward drift is not crouch")
	controls._input(_drag(1, center + Vector2(5, 0)))
	assert_false(Input.is_action_pressed(&"right"), "returning to center stops promptly")
	controls._input(_drag(1, center + Vector2(-16, 0)))
	assert_true(Input.is_action_pressed(&"left"), "crossing center reverses without lifting")


func test_diagonal_jump_retains_run_even_after_dragging_far_outside_the_pad() -> void:
	var center := controls.get_joystick_center()
	controls._input(_touch(1, center + Vector2(24, -50), true))
	controls._input(_drag(1, center + Vector2(24, -240)))
	assert_true(Input.is_action_pressed(&"right") and Input.is_action_pressed(&"jump"), "long upward swipes retain horizontal movement")
	controls._input(_drag(1, center + Vector2(24, -30)))
	assert_true(Input.is_action_pressed(&"jump"), "jump stays held through modest thumb drift")
	controls._input(_drag(1, center + Vector2(24, -12)))
	assert_false(Input.is_action_pressed(&"jump"), "lowering the thumb cuts the jump")
	assert_true(Input.is_action_pressed(&"right"), "cutting the jump keeps running input")


func test_second_finger_cannot_steal_the_pad_or_leave_a_stuck_direction() -> void:
	var center := controls.get_joystick_center()
	controls._input(_touch(1, center + Vector2(60, 0), true))
	controls._input(_touch(2, center + Vector2(-60, 0), true))
	controls._input(_drag(2, center + Vector2(-60, -60)))
	assert_true(Input.is_action_pressed(&"right"))
	assert_false(Input.is_action_pressed(&"left") or Input.is_action_pressed(&"jump"), "extra fingers do not hijack the pad")
	controls._input(_touch(1, center, false))
	assert_false(Input.is_action_pressed(&"right"), "the original owner can release its direction")
	controls._input(_touch(2, center, false))
	assert_true(controls._action_touch_counts.is_empty(), "both lifts leave no stranded input")


func test_charge_stays_owned_when_the_finger_slides_off_attack() -> void:
	controls._input(_touch(1, controls.get_action_button_center(&"attack"), true))
	controls._input(_drag(1, controls.get_action_button_center(&"dash")))
	assert_true(Input.is_action_pressed(&"attack"), "thumb drift must not fire the charge early")
	assert_false(Input.is_action_pressed(&"dash"), "dragging a held attack onto dash cannot activate it")
	controls._input(_touch(1, Vector2.ZERO, false))
	assert_false(Input.is_action_pressed(&"attack"), "lifting anywhere releases the owned button")


func test_focus_loss_resize_and_scene_handoffs_release_touches() -> void:
	for release_kind in [&"focus", &"resize", &"scene"]:
		controls._input(_touch(1, controls.get_joystick_center() + Vector2(60, -60), true))
		controls._input(_touch(2, controls.get_action_button_center(&"up"), true))
		match release_kind:
			&"focus": controls.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			&"resize": controls._on_surface_changed()
			&"scene": controls._on_scene_load_started("res://next.tscn")
		for action in [&"right", &"jump", &"up"]:
			assert_false(Input.is_action_pressed(action), "%s releases %s" % [release_kind, action])
		assert_false(controls._end_touch(1), "old touch IDs cannot change the next scene")


func test_buttons_remain_separate_and_inside_landscape_surfaces() -> void:
	for surface in [Vector2(754, 496), Vector2(1188, 496), Vector2(640, 360)]:
		controls.size = surface
		var actions := MobileControlsClass.ACTION_LABELS.keys()
		for action in actions:
			var center := controls.get_action_button_center(action)
			var radius := controls.get_action_button_radius(action)
			assert_true(center.x - radius >= 0 and center.y + radius <= surface.y, "button stays inside the surface")
			assert_true(center.x + radius < controls.get_joystick_center().x - MobileControlsClass.JOYSTICK_RADIUS * controls._get_control_scale(), "thumb groups stay separate")
			for other in actions:
				if action != other:
					assert_true(center.distance_to(controls.get_action_button_center(other)) > radius + controls.get_action_button_radius(other), "visible buttons do not overlap")


func test_intro_mode_exposes_horizontal_arrows_without_buttons_or_vertical_actions() -> void:
	controls.set_intro_movement_only(true)
	assert_true(controls.is_intro_movement_only(), "intro movement mode should be active")
	assert_false(
		bool(controls.call("_is_menu_touch", controls.get_menu_button_center())),
		"intro movement mode should remove the menu touch target"
	)
	assert_false(
		bool(controls.call(
			"_begin_touch",
			6,
			controls.get_action_button_center(&"dash")
		)),
		"intro movement mode should not expose action buttons"
	)

	var center := controls.get_joystick_center()
	controls.call("_input", _touch(7, center + Vector2(0.0, -60.0), true))
	assert_false(Input.is_action_pressed(&"up"), "intro arrows should not press up")
	assert_false(Input.is_action_pressed(&"jump"), "intro arrows should not jump")
	controls.call("_input", _drag(7, center + Vector2(60.0, 0.0)))
	assert_true(Input.is_action_pressed(&"right"), "intro arrows should still move horizontally")
	controls.call("_input", _touch(7, center + Vector2(60.0, 0.0), false))


func _touch(index: int, position: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


func _drag(index: int, position: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	return event
