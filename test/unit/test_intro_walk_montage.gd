extends "res://test/native_scene_tree_test.gd"

const INTRO_WALK_SCENE := preload("res://scenes/levels/intro_walk_interlude.tscn")
const PHONE_DIALOGUE := preload("res://data/dialogue/intro_phone_call.tres")
const MONTAGE_DIALOGUE := preload("res://data/dialogue/intro_memory_montage.tres")
const HOME_EPILOGUE := preload("res://data/dialogue/intro_memory_home_epilogue.tres")
const OPENING_DIALOGUE := preload("res://data/dialogue/intro_phone_opening.tres")
const STREET_DIALOGUE := preload("res://data/dialogue/intro_street.tres")
const ACCIDENT_WARNING := preload("res://data/dialogue/intro_accident_warning.tres")
const ACCIDENT_DIALOGUE := preload("res://data/dialogue/intro_accident.tres")


func test_sequence_dialogue_handoffs_and_final_line_remain_in_order() -> void:
	var intro := INTRO_WALK_SCENE.instantiate() as IntroWalkInterlude
	intro.next_scene_path = ""
	add_child_autofree(intro)
	var dialogue := root.get_node("DialogueController")
	intro.set("_door_sequence_started", true)
	intro.player.direction = Vector2.RIGHT
	intro.call("_on_exit_trigger_body_entered", intro.player)
	assert_eq(dialogue.current_definition, STREET_DIALOGUE)
	_finish_dialogue(dialogue, STREET_DIALOGUE)
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.SCRIPTED_APPROACH)

	intro.current_phase = IntroWalkInterlude.Phase.HEADLIGHTS
	intro.call("_start_accident_warning")
	assert_eq(dialogue.current_definition, ACCIDENT_WARNING)
	_finish_dialogue(dialogue, ACCIDENT_WARNING)
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.IMPACT_ILLUSTRATION)
	intro.call("_on_impact_crossfade_finished")
	assert_eq(dialogue.current_definition, ACCIDENT_DIALOGUE)
	_finish_dialogue(dialogue, ACCIDENT_DIALOGUE)
	assert_false(intro.impact_hold_timer.is_stopped(), "the accident waits for all thoughts")

	intro.current_phase = IntroWalkInterlude.Phase.MONTAGE
	intro.call("_set_memory_image_immediate", 0)
	intro.call("_start_montage_dialogue")
	for index in range(MONTAGE_DIALOGUE.nodes.size() - 1):
		assert_true(dialogue.advance(), "every goddess line should advance")
	assert_eq(dialogue.current_node.speaker_text, "This is worse than Hell.")
	assert_true(dialogue.is_dialogue_active(), "the last joke needs a player advance")
	assert_false(bool(intro.get("_dialogue_finished_waiting_for_final_view")))
	assert_true(dialogue.advance())
	assert_true(bool(intro.get("_dialogue_finished_waiting_for_final_view")))
	assert_false(bool(intro.get("_final_image_view_complete")))
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.MONTAGE)
	intro.call("_on_final_image_view_finished")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.EXIT)


func _finish_dialogue(dialogue: Node, definition: DialogueDefinition) -> void:
	for index in range(definition.nodes.size()):
		assert_true(dialogue.advance(), "all authored lines should be reachable")
	assert_false(dialogue.is_dialogue_active())


func test_intro_dialogue_is_complete_and_connects_the_call_to_the_new_morning() -> void:
	for definition in [OPENING_DIALOGUE, PHONE_DIALOGUE, STREET_DIALOGUE, ACCIDENT_WARNING,
		ACCIDENT_DIALOGUE, MONTAGE_DIALOGUE, HOME_EPILOGUE]:
		assert_eq(
			definition.get_validation_error(),
			"",
			"every authored intro dialogue route should be complete"
		)
		for dialogue_node in definition.nodes:
			assert_false(
				dialogue_node.speaker_text.to_lower().contains("placeholder"),
				"the playable intro should contain no placeholder dialogue"
			)

	assert_eq(
		PHONE_DIALOGUE.nodes.back().speaker_text,
		"Okay, byeee!",
		"the real-world call should end explicitly before the street sequence"
	)
	assert_eq(
		MONTAGE_DIALOGUE.nodes.back().speaker_text,
		"This is worse than Hell.",
		"the final joke must be readable before the alternative-world transition"
	)
	assert_eq(
		HOME_EPILOGUE.get_node(&"home_memory_03").speaker_text,
		"Who... are you?",
		"the alternative Mom should preserve the first-contact mystery beat"
	)


func test_montage_keeps_only_the_three_goddess_frames_and_final_memory() -> void:
	var image_paths: Array[String] = []
	for texture in IntroWalkInterlude.MEMORY_IMAGES:
		image_paths.append(texture.resource_path)

	assert_eq(
		image_paths,
		[
			"res://images/backgrounds/intro/fullscreen ilustration 3 (1).png",
			"res://images/backgrounds/intro/fullscreen ilustration 3 (2).png",
			"res://images/backgrounds/intro/fullscreen ilustration 3 (3).png",
			"res://images/backgrounds/intro/fullscreen ilustration 3 (8).png",
		],
		"the unwanted illustration 3 (4-7) frames should no longer enter the montage"
	)
	assert_eq(
		IntroWalkInterlude.MEMORY_IMAGE_FIRST_BEATS,
		[1, 28, 55],
		"the longer dialogue uses three goddess frames; the final memory follows completion"
	)


func test_goddess_frames_have_a_white_blue_backdrop_and_slow_final_dissolve() -> void:
	var intro := INTRO_WALK_SCENE.instantiate() as IntroWalkInterlude
	var illustration_layer := intro.get_node("IllustrationLayer")
	var goddess_backdrop := illustration_layer.get_node("GoddessBackdrop") as TextureRect
	var memory_image := illustration_layer.get_node("MemoryImage") as TextureRect
	var gradient_texture := goddess_backdrop.texture as GradientTexture2D

	assert_not_null(gradient_texture, "goddess memories should have a dedicated gradient backdrop")
	assert_not_null(gradient_texture.gradient, "goddess backdrop should define white/blue color stops")
	assert_true(
		goddess_backdrop.get_index() < memory_image.get_index(),
		"the goddess art should render above its backdrop"
	)
	assert_true(
		intro.final_image_appearance_fade_seconds >= 8.0,
		"illustration 3 (8) should dissolve into view very slowly"
	)
	assert_true(
		is_equal_approx(intro.final_image_zoom_amount, 1.55),
		"illustration 3 (8) should use the reduced zoom without changing its focus path"
	)
	assert_true(
		is_equal_approx(intro.final_image_bottom_focus_y, 0.88)
		and is_equal_approx(intro.final_image_eye_focus_y, 0.14),
		"the final illustration position and pan targets should remain unchanged"
	)
	intro.free()


func test_goddess_art_fits_without_clipping_while_final_memory_keeps_cover_mode() -> void:
	var intro := INTRO_WALK_SCENE.instantiate() as IntroWalkInterlude
	var memory_image := intro.get_node("IllustrationLayer/MemoryImage") as TextureRect

	intro.call("_apply_memory_image_framing", memory_image, 0)
	assert_eq(
		memory_image.stretch_mode,
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"goddess art should fit inside the full screen instead of exposing a cropped rectangle"
	)
	assert_true(
		is_equal_approx(memory_image.offset_top, 12.0)
		and is_equal_approx(memory_image.offset_bottom, 12.0),
		"goddess art should be lowered slightly without cutting off its head"
	)

	intro.call("_apply_memory_image_framing", memory_image, 3)
	assert_eq(
		memory_image.stretch_mode,
		TextureRect.STRETCH_KEEP_ASPECT_COVERED,
		"illustration 3 (8) should retain its full-screen cover presentation"
	)
	assert_true(
		is_zero_approx(memory_image.offset_top) and is_zero_approx(memory_image.offset_bottom),
		"illustration 3 (8) should retain its original position"
	)
	intro.free()
