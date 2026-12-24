extends "res://test/native_scene_tree_test.gd"

const INTRO_WALK_SCENE := preload("res://scenes/levels/intro_walk_interlude.tscn")
const START_INTRO_SCENE := preload("res://scenes/levels/start_game_intro.tscn")
const PHONE_DIALOGUE := preload("res://data/dialogue/intro_phone_call.tres")
const MONTAGE_DIALOGUE := preload("res://data/dialogue/intro_memory_montage.tres")
const MOM_WAKEUP_DIALOGUE := preload("res://data/dialogue/intro_mom_wakeup.tres")


func test_sequence_dialogue_handoffs_and_final_line_remain_in_order() -> void:
	var intro := INTRO_WALK_SCENE.instantiate() as IntroWalkInterlude
	intro.next_scene_path = ""
	add_child_autofree(intro)
	var dialogue := root.get_node("DialogueController")
	intro.set("_door_sequence_started", true)
	intro.player.direction = Vector2.RIGHT
	intro.call("_on_exit_trigger_body_entered", intro.player)
	assert_false(dialogue.is_dialogue_active(), "the street needs no dialogue input")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.SCRIPTED_APPROACH)

	intro.current_phase = IntroWalkInterlude.Phase.HEADLIGHTS
	intro.call("_begin_impact_blackout")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.IMPACT)
	intro.call("_on_impact_blackout_finished")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.BLACK_HUM)
	assert_false(intro.world.visible, "world should hide behind black after impact")
	assert_false(intro.headlight_stage.visible, "headlights should hide after impact")
	assert_false(dialogue.is_dialogue_active(), "blackout hum needs no dialogue input")
	assert_false(intro.black_hum_hold_timer.is_stopped(), "black hum continues on its cinematic timer")

	intro.call("_start_montage")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.MONTAGE)
	assert_true(dialogue.is_dialogue_active(), "goddess dialogue should begin in all black")
	for index in range(MONTAGE_DIALOGUE.nodes.size() - 1):
		if index + 1 == IntroWalkInterlude.BIRDS_FADE_IN_BEAT:
			assert_true(bool(intro.get("_birds_started")), "birds should fade in at the late montage beat")
		assert_true(dialogue.advance(), "every goddess line should advance")
	assert_true(bool(intro.get("_birds_started")), "birds should be playing before the dialogue finishes")
	assert_eq(dialogue.current_node.speaker_text, "Wallowing in your—")
	assert_true(dialogue.is_dialogue_active(), "the last joke needs a player advance")
	assert_true(dialogue.advance())
	assert_false(dialogue.is_dialogue_active(), "completing the final line should close the dialogue")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.EXIT, "dialogue completion transitions directly to exit")


func test_intro_dialogue_is_complete_and_connects_the_call_to_the_new_morning() -> void:
	for definition in [PHONE_DIALOGUE, MONTAGE_DIALOGUE, MOM_WAKEUP_DIALOGUE]:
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
		"Wallowing in your—",
		"the final joke must be readable before the alternative-world transition"
	)
	assert_eq(
		MOM_WAKEUP_DIALOGUE.get_node(&"thought_in_red_01").presentation_style,
		DialogueNode.PresentationStyle.RED_THOUGHT,
		"the wakeup intrusive thought should use red thought styling"
	)


func test_interlude_plays_dialogue_in_all_black_without_fullscreen_illustrations() -> void:
	var intro := INTRO_WALK_SCENE.instantiate() as IntroWalkInterlude
	var black := intro.get_node_or_null("BlackBackground/Black") as ColorRect

	assert_not_null(black, "all-black backdrop must remain present behind dialogue")
	assert_eq(black.color, Color(0, 0, 0, 1), "backdrop must remain solid black")
	assert_null(intro.get_node_or_null("IllustrationLayer"), "fullscreen illustration layer should be removed")
	assert_null(intro.get_node_or_null("ImpactHoldTimer"), "impact illustration timer should be removed")
	intro.free()

	var scene_text := FileAccess.get_file_as_string("res://scenes/levels/intro_walk_interlude.tscn")
	var script_text := FileAccess.get_file_as_string("res://scripts/instances/intro_walk_interlude.gd")
	for removed_asset in [
		"fullscreen ilustration 2..png",
		"fullscreen ilustration 3 (1).png",
		"fullscreen ilustration 3 (2).png",
		"fullscreen ilustration 3 (3).png",
		"fullscreen ilustration 3 (8).png",
	]:
		assert_false(scene_text.contains(removed_asset), "scene must not reference %s" % removed_asset)
		assert_false(script_text.contains(removed_asset), "script must not reference %s" % removed_asset)


func test_waking_up_intro_keeps_establishing_illustrations() -> void:
	var start_scene := START_INTRO_SCENE.instantiate()
	var controller := start_scene.get_node("IntroSequenceController") as IntroSequenceController
	assert_eq(controller.establishing_frames.size(), 5, "waking-up scene keeps all five establishing frames")
	start_scene.free()


func test_horn_starts_with_headlights_phone_stays_until_impact_and_dialogue_waits() -> void:
	var intro := INTRO_WALK_SCENE.instantiate() as IntroWalkInterlude
	intro.next_scene_path = ""
	add_child_autofree(intro)
	intro.phone_feed.activate()
	intro.phone_feed.modulate.a = 1.0
	intro.set("_door_sequence_started", true)
	intro.player.direction = Vector2.RIGHT

	intro.call("_on_exit_trigger_body_entered", intro.player)
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.SCRIPTED_APPROACH)
	assert_true(intro.phone_feed.visible and is_equal_approx(intro.phone_feed.modulate.a, 1.0), "phone remains visible during approach instead of fading as a prelude")
	assert_false(bool(intro.get("_horn_started_for_crash")), "horn waits for headlights to appear")

	intro.call("_start_headlights")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.HEADLIGHTS)
	assert_true(bool(intro.get("_horn_started_for_crash")), "car horn starts as soon as headlights appear")
	assert_true(intro.phone_feed.visible, "phone stays on screen while headlights rush in")

	intro.call("_begin_impact_blackout")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.IMPACT)
	assert_true(intro._player_launch_sprite.visible, "player launch silhouette activates on impact")
	assert_true(intro.phone_feed._crack_overlay.visible and intro.phone_feed._crack_overlay.crack_alpha > 0.5, "phone glass cracks on impact")

	intro.call("_on_impact_blackout_finished")
	assert_eq(intro.current_phase, IntroWalkInterlude.Phase.BLACK_HUM)
	assert_false(intro.phone_feed.visible, "phone finishes spinning out and hides once blackout begins")
	assert_false(intro._impact_fx_layer.visible, "impact FX layer hides cleanly in blackout")
	assert_true(intro.black_hum_hold_timer.wait_time >= intro.black_hum_hold_seconds, "dialogue waits after blackout and horn")
