extends "res://test/native_scene_tree_test.gd"

const INTRO_SCENE := preload("res://scenes/levels/start_game_intro.tscn")


func test_direct_touch_drag_answers_phone_without_virtual_hand() -> void:
	var intro := INTRO_SCENE.instantiate()
	var controller := intro.get_node("IntroSequenceController")
	intro.remove_child(controller)
	controller.free()
	add_child_autofree(intro)
	var host := intro.get_node("PhoneInteractionLayer/PhoneMinigameHost") as IntroPhoneMinigame
	host._direct_touch_enabled = true
	var answered_flag := [false]
	host.answered.connect(func() -> void: answered_flag[0] = true)
	host.activate()
	host.call("_apply_phone_panel_layout")

	assert_false(host.hand_sprite.visible, "mobile direct touch should keep the virtual hand cursor hidden")
	assert_true(host.phone_panel.scale.x >= 1.0 and is_equal_approx(host.phone_panel.scale.x, host.phone_panel.scale.y), "mobile phone panel should scale uniformly")

	var panel_xform := host.phone_panel.get_global_transform_with_canvas()
	var start_vp := panel_xform * host.answer_handle.position
	var end_vp := panel_xform * (host.answer_handle.position + Vector2(host.slider_travel_pixels, 0.0))

	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 1
	touch_down.pressed = true
	touch_down.position = start_vp
	host._input(touch_down)
	assert_true(host.is_handle_grabbed(), "touching the answer handle should grab it directly")

	var touch_drag := InputEventScreenDrag.new()
	touch_drag.index = 1
	touch_drag.position = end_vp
	host._input(touch_drag)
	assert_true(answered_flag[0], "dragging the handle across the track should answer the phone")


func test_incoming_call_waits_for_three_rings_without_opening_dialogue() -> void:
	var intro := INTRO_SCENE.instantiate()
	var controller := intro.get_node("IntroSequenceController") as IntroSequenceController
	controller.next_scene_path = ""
	controller.visual_start_delay_seconds = 2.0
	controller.ambience_fade_in_seconds = 16.0
	add_child_autofree(intro)
	var host := intro.get_node(
		"PhoneInteractionLayer/PhoneMinigameHost"
	) as IntroPhoneMinigame
	var ringing := intro.get_node("Audio/PhoneRinging") as AudioStreamPlayer

	controller.current_phase = IntroSequenceController.Phase.WAIT_FOR_PHONE
	controller.call("_on_establishing_timer_timeout")

	assert_eq(controller.get_phase_name(), &"WAIT_FOR_PHONE")
	assert_false(host.visible, "the phone screen stays hidden during the rings")
	assert_true(ringing.playing, "ringing begins before showing the call")

	var dialogue := root.get_node("DialogueController")
	assert_false(dialogue.is_dialogue_active(), "ringing needs no monologue advances")
	for index in range(2):
		controller.call("_on_phone_ringing_finished")
		assert_false(host.visible, "one or two completed rings cannot reveal the call")
	controller.call("_on_phone_ringing_finished")
	assert_eq(controller.get_phase_name(), &"PHONE_INTERACTION")
	assert_true(host.visible, "the call appears after three rings")
	assert_true(ringing.playing, "ringing continues until the phone is answered")
