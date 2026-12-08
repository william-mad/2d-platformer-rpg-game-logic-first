extends SceneTree

## Desktop-specific integration coverage: story state plus original input/layout.
var failures: Array[String] = []
var capture := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	capture = OS.get_cmdline_user_args().has("--pc-capture")
	if capture:
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var dialogue := root.get_node("DialogueController")
	var intro_scene: Node = load("res://scenes/levels/start_game_intro.tscn").instantiate()
	var intro := intro_scene.get_node("IntroSequenceController") as IntroSequenceController
	intro.next_scene_path = ""
	root.add_child(intro_scene)
	current_scene = intro_scene
	await process_frame
	await process_frame
	intro.current_phase = IntroSequenceController.Phase.WAIT_FOR_PHONE
	intro._on_establishing_timer_timeout()
	for ring in range(2):
		intro._on_phone_ringing_finished()
		_expect(intro.current_phase == IntroSequenceController.Phase.WAIT_FOR_PHONE, "the shared story waits for three rings")
	intro._on_phone_ringing_finished()
	_expect(intro.current_phase == IntroSequenceController.Phase.PHONE_INTERACTION, "third ring enables the PC minigame")
	var phone := intro.phone_minigame_host as IntroPhoneMinigame
	_expect(phone.phone_panel.size.is_equal_approx(Vector2(248, 248)), "phone art keeps its PC dimensions")
	_expect(phone.phone_panel.scale == Vector2.ONE and is_zero_approx(phone.phone_panel.rotation), "PC phone is neither enlarged nor rotated")
	_expect(phone.grab_action == &"attack" and phone.right_action == &"right", "PC hand keeps its original keyboard bindings")
	phone.set_process(false)
	phone._hand_input_enabled = true
	phone._hand_position = phone.answer_handle.position
	phone.hand_sprite.position = phone._hand_position
	phone._begin_grab()
	Input.action_press(&"attack")
	Input.action_press(&"right")
	phone._process(2.0)
	Input.action_release(&"attack")
	Input.action_release(&"right")
	_expect(intro.current_phase == IntroSequenceController.Phase.ANSWER_TRANSITION, "desktop hand movement completes the shared answer gate")
	intro._enter_dialogue_phase()
	_expect(dialogue.is_dialogue_active(), "revised call starts on the desktop scene")
	intro.fade_overlay.modulate.a = 0.0
	intro.opening_blur_overlay.visible = false
	await create_timer(0.65).timeout
	_expect(intro.portrait_presentation == null and intro_scene.get_node_or_null("DialoguePortraitLayer") == null, "real Mom's legacy full-height portrait layer is removed")
	var intro_ui: ModalDialogueUI = root.get_node("DialogueController/ModalDialogueUI")
	_expect(intro_ui.box_portrait.visible and intro_ui.box_portrait.image.texture != null, "real Mom keeps her small square dialogue box portrait")
	await _capture("pc-intro-call")
	for line in range(intro.dialogue_definition.nodes.size()):
		if not dialogue.is_dialogue_active():
			break
		dialogue.advance()
	_expect(not dialogue.is_dialogue_active() and not intro_ui.box_portrait.visible, "call finishes and clears its box portrait")
	intro_scene.queue_free()
	await process_frame
	await process_frame
	var walk: IntroWalkInterlude = load("res://scenes/levels/intro_walk_interlude.tscn").instantiate()
	walk.next_scene_path = ""
	root.add_child(walk)
	current_scene = walk
	await process_frame
	_expect(walk.player.idle_sprite.material is ShaderMaterial, "new idle art receives the PC intro grayscale")
	_expect(walk.player.stance_sprite.material is ShaderMaterial, "new stance art participates in cinematic effects")
	_expect(not root.get_node("PlayerHud").visible, "desktop intro retains its HUD-free presentation")
	walk.queue_free()
	await process_frame
	await process_frame
	# Measure new authored choices using the actual desktop theme and panel width.
	var ui: ModalDialogueUI = root.get_node("DialogueController/ModalDialogueUI")
	var profile: NpcPlayerTalkDialogueProfile = load("res://data/dialogue/mom_player_talk_dialogue_profile.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for category in [&"flirt", &"insult"]:
		for level in [0.0, 25.0, 55.0, 85.0, 100.0]:
			var definition := profile.instantiate_response(category, rng, &"", {}, level, level)
			_expect(definition != null, "each imported dialogue gate is available")
			if definition == null:
				continue
			for line in definition.nodes:
				if line.choices.is_empty():
					continue
				ui.display_node(&"pc_layout_probe", "Mom", line)
				ui._revealed_characters = ui._text_character_count
				ui.dialogue_label.visible_characters = -1
				ui._reveal_choices_if_text_finished()
				await process_frame
				await process_frame
				var rect := ui.panel.get_global_rect()
				_expect(root.get_visible_rect().encloses(rect), "new dialogue choices fit the desktop viewport: %s" % line.node_id)
	await _capture("pc-dialogue-choices")
	ui.hide_and_clear()
	var home: Node = load("res://scenes/testscenes/realhometest.tscn").instantiate()
	home.get_node("Player").set_meta(&"arrival_spawn_id", &"intro_bed")
	var arrival := home.get_node("IntroBedArrival")
	arrival.room_fade_seconds = 0.01
	arrival.player_fade_delay_seconds = 0.0
	arrival.player_fade_seconds = 0.01
	arrival.wakeup_lead_in_seconds = 0.0
	arrival.wakeup_chars_per_second = 2000.0
	arrival.wakeup_line_hold_seconds = 0.01
	arrival.wakeup_line_fade_seconds = 0.01
	arrival.wakeup_line_gap_seconds = 0.0
	arrival.mom_wakeup_visit_enabled = false
	root.add_child(home)
	current_scene = home
	await create_timer(0.4).timeout
	var opening := home.get_node("FirstBreakfast")
	_expect(opening._label.get_theme_font_size("font_size") == opening.PC_THEME.default_font_size, "new story text uses the existing desktop font sizing")
	_expect(root.get_visible_rect().encloses(opening._banner.get_global_rect()), "breakfast objective fits the desktop viewport")
	# HP and mana are now independent editable scenes; retain the original PC
	# story-overlap check against their real bounds, not the removed containers.
	for hud_path in ["Control/Vitals/HealthBar", "Control/Vitals/ManaBar", "Control/NeedIcons"]:
		var hud_control := root.get_node("PlayerHud").get_node(hud_path) as Control
		_expect(root.get_visible_rect().encloses(hud_control.get_global_rect()), "desktop HUD remains inside the viewport: %s" % hud_path)
		_expect(not opening._banner.get_global_rect().intersects(hud_control.get_global_rect()), "new objective does not cover desktop HUD: %s" % hud_path)
	await _capture("pc-breakfast")
	var rel := root.get_node("Relationships")
	rel.set_opinion_metric_by_id("mom", "__player__", &"favor", 45.0, "damaged_by_player")
	var pause_system := root.get_node("PauseSystem")
	pause_system.open_pause_menu()
	var menu: PauseMenu = pause_system.get_pause_menu()
	menu.show_characters_page()
	menu.select_owner("mom")
	menu.recent_changes_toggle.button_pressed = true
	await process_frame
	await process_frame
	_expect(menu.recent_changes_panel.visible, "relationship history is accessible in the PC menu")
	_expect(menu.recent_changes_list.get_child_count() > 0, "PC history displays relationship events")
	_expect(menu.recent_changes_toggle.custom_minimum_size.y == 34.0, "history uses desktop-sized navigation")
	var shell := menu.get_node("PauseRoot/Center/MenuShell") as Control
	_expect(root.get_visible_rect().encloses(shell.get_global_rect()), "expanded history preserves the desktop menu bounds")
	menu.recent_changes_toggle.grab_focus()
	var social_scroll := menu.recent_changes_panel.get_parent().get_parent() as ScrollContainer
	social_scroll.ensure_control_visible(menu.recent_changes_panel)
	await process_frame
	await process_frame
	_expect(social_scroll.get_global_rect().intersects(menu.recent_changes_panel.get_global_rect()), "history scrolls into the existing PC column")
	await _capture("pc-relationship-history")
	pause_system.close_pause_menu()
	home.queue_free()
	await process_frame
	if failures.is_empty():
		print("PC_STORY_PRESENTATION_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _capture(label: String) -> void:
	if not capture:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/%s.png" % label)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
