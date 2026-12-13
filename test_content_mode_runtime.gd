extends SceneTree

const SETTINGS_SCRIPT := preload("res://scripts/systems/game_settings.gd")
const TEST_SETTINGS_PATH := "user://codex_content_mode_runtime_test.cfg"

const OMITTED_GIRL_FILES := [
	"insta_post_02.png",
	"insta_post_04.png",
	"insta_post_06.png",
	"insta_post_07.png",
	"insta_post_09.png",
	"insta_post_10.png",
	"insta_post_12.png",
	"insta_post_14.png",
	"insta_post_15.png",
	"insta_post_17.png",
	"insta_post_18.png",
	"insta_post_21.png",
]

const EXPECTED_SFW_REPLACEMENTS := [
	"insta_post_02_sfw.png",
	"insta_post_06_sfw.png",
	"insta_post_07_sfw.png",
	"insta_post_09_sfw.png",
	"insta_post_12_sfw.png",
	"insta_post_14_sfw.png",
	"insta_post_15_sfw.png",
	"insta_post_17_sfw.png",
	"insta_post_18_sfw.png",
	"insta_post_21_sfw.png",
]

var failures: Array[String] = []
var capture_dir := ""
var completed_sections := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty():
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	var content_mode := root.get_node_or_null("ContentMode")
	var game_settings := root.get_node_or_null("GameSettings")
	_expect(content_mode != null, "ContentMode autoload is registered")
	if content_mode == null:
		_finish()
		return

	var original_sfw: bool = bool(content_mode.call("is_sfw"))
	content_mode.call("reset_build_lock")
	content_mode.call("set_sfw_mode", false, false)

	_test_defaults_and_persistence(content_mode)
	await _test_title_and_pause_menus(content_mode)
	await _test_intro_phone_and_dialogue(content_mode)
	await _test_inline_dialogue_gating(content_mode)
	await _test_intro_walk_insta_feed(content_mode)
	await _test_live_gameplay_flirt_gate(content_mode)
	_expect(completed_sections == 6, "All 6 verification sections executed (got %d)" % completed_sections)

	# Restore clean state without polluting user settings
	content_mode.call("reset_build_lock")
	content_mode.call("set_sfw_mode", original_sfw, false)
	if game_settings != null and game_settings.has_method("set_sfw_mode"):
		game_settings.call("set_sfw_mode", original_sfw, false)
	_remove_test_file()
	_finish()


func _test_defaults_and_persistence(content_mode: Node) -> void:
	_expect(not bool(content_mode.call("is_sfw")), "standard default mode is NSFW")
	_expect(bool(content_mode.call("is_nsfw")), "is_nsfw mirrors default NSFW state")
	_expect(bool(content_mode.call("is_toggle_visible")), "toggle is visible when LOCK_SFW_BUILD is false")
	_expect(bool(content_mode.call("allows_feature", &"flirt")), "flirt feature is enabled in NSFW")

	content_mode.call("set_sfw_mode", true, false)
	_expect(bool(content_mode.call("is_sfw")), "set_sfw_mode(true) switches to SFW")
	_expect(not bool(content_mode.call("allows_feature", &"flirt")), "flirt feature is disabled in SFW")
	content_mode.call("set_sfw_mode", false, false)
	_expect(bool(content_mode.call("is_nsfw")), "set_sfw_mode(false) cleanly reverts to NSFW")

	_remove_test_file()
	var first := SETTINGS_SCRIPT.new()
	first.settings_path = TEST_SETTINGS_PATH
	root.add_child(first)
	_expect(not first.is_sfw_mode(), "fresh GameSettings defaults to NSFW (sfw_mode=false)")
	first.set_sfw_mode(true)
	first.free()

	var restored := SETTINGS_SCRIPT.new()
	restored.settings_path = TEST_SETTINGS_PATH
	root.add_child(restored)
	_expect(restored.is_sfw_mode(), "GameSettings persists sfw_mode=true across reload")
	restored.set_sfw_mode(false)
	restored.free()

	var reverted := SETTINGS_SCRIPT.new()
	reverted.settings_path = TEST_SETTINGS_PATH
	root.add_child(reverted)
	_expect(not reverted.is_sfw_mode(), "GameSettings persists reverting sfw_mode=false")
	reverted.free()
	completed_sections += 1


func _test_title_and_pause_menus(content_mode: Node) -> void:
	content_mode.call("reset_build_lock")
	content_mode.call("set_sfw_mode", false, false)

	var title_scene: PackedScene = load("res://scenes/levels/title_screen.tscn")
	var title := title_scene.instantiate() as Control
	root.add_child(title)
	current_scene = title
	await process_frame
	await process_frame

	var start_btn := title.get_node("%StartButton") as Button
	var content_mode_btn := title.get_node("%ContentModeButton") as Button
	var fullscreen_tgl := title.get_node("%FullscreenToggle") as CheckButton
	var sfw_tgl := title.get_node("%SfwModeToggle") as CheckButton
	var back_opts_btn := title.get_node("%BackOptionsButton") as Button
	var options_menu := title.get_node("%OptionsMenu") as Control

	_expect(content_mode_btn != null and content_mode_btn.visible, "Title Screen shows removable content mode toggle")
	_expect(content_mode_btn.text == "MODE: NSFW", "Title button reflects default NSFW mode")
	_expect(sfw_tgl != null and sfw_tgl.visible, "Title Options shows SFW toggle")
	_expect(not sfw_tgl.button_pressed, "Title Options SFW toggle starts unchecked")
	_expect(root.get_visible_rect().encloses(content_mode_btn.get_global_rect()), "Title mode button fits inside viewport")

	# Verify arrow focus loop reaches ContentModeButton
	var reached_mode_btn := false
	var cur: Control = start_btn
	for _step in range(6):
		var next_path := cur.focus_neighbor_bottom
		cur = cur.get_node_or_null(next_path) as Control
		if cur == content_mode_btn:
			reached_mode_btn = true
			break
	_expect(reached_mode_btn, "Down arrow reaches ContentModeButton on Title Screen")

	# Press Title Screen button -> flips to SFW and syncs Options toggle
	content_mode_btn.emit_signal(&"pressed")
	await process_frame
	_expect(bool(content_mode.call("is_sfw")), "Title Screen mode button toggles SFW on")
	_expect(content_mode_btn.text == "MODE: SFW", "Title button updates label to MODE: SFW")
	_expect(sfw_tgl.button_pressed, "Title Options SFW toggle stays synced")
	await _capture("title_sfw")

	# Open Title Options and verify panel fits + arrow navigation reaches SfwModeToggle
	title.call("_show_options_menu")
	await process_frame
	await process_frame
	var options_panel := options_menu.get_node("OptionsCenter/OptionsPanel") as Control
	_expect(root.get_visible_rect().encloses(options_panel.get_global_rect()), "Title Options panel with SFW toggle fits viewport")
	_expect(
		fullscreen_tgl.get_node_or_null(fullscreen_tgl.focus_neighbor_bottom) == sfw_tgl,
		"Title Options Down from Fullscreen reaches SfwModeToggle"
	)
	var clean_tgl := title.get_node_or_null("%CleanModeToggle") as CheckButton
	var expected_after_sfw: Control = clean_tgl if (clean_tgl != null and clean_tgl.visible) else back_opts_btn
	_expect(
		sfw_tgl.get_node_or_null(sfw_tgl.focus_neighbor_bottom) == expected_after_sfw,
		"Title Options Down from SfwModeToggle reaches next visible option"
	)
	await _capture("title_options_sfw")

	# Flip back to NSFW via Options toggle
	sfw_tgl.button_pressed = false
	await process_frame
	_expect(bool(content_mode.call("is_nsfw")), "Title Options toggle cleanly reverts to NSFW")
	_expect(content_mode_btn.text == "MODE: NSFW", "Title button label reverts to MODE: NSFW")

	# Verify SFW build lock hides toggles and keeps focus loops intact
	content_mode.call("set_build_lock_sfw", true)
	await process_frame
	_expect(bool(content_mode.call("is_sfw")), "LOCK_SFW_BUILD forces SFW mode ON")
	_expect(not content_mode_btn.visible, "LOCK_SFW_BUILD hides Title Screen mode button")
	_expect(content_mode_btn.disabled and content_mode_btn.focus_mode == Control.FOCUS_NONE, "LOCK_SFW_BUILD disables and unfocuses Title Screen mode button")
	_expect(not sfw_tgl.visible, "LOCK_SFW_BUILD hides Title Options SFW toggle")
	_expect(sfw_tgl.disabled and sfw_tgl.focus_mode == Control.FOCUS_NONE, "LOCK_SFW_BUILD disables and unfocuses Title Options SFW toggle")
	_expect(
		fullscreen_tgl.get_node_or_null(fullscreen_tgl.focus_neighbor_bottom) == expected_after_sfw,
		"LOCK_SFW_BUILD bypasses hidden SFW toggle in Title Options focus chain"
	)
	content_mode.call("reset_build_lock")
	content_mode.call("set_sfw_mode", false, false)

	title.queue_free()
	await process_frame
	await process_frame

	# Verify Pause Menu Options SFW toggle & arrow navigation
	var pause_system := root.get_node("PauseSystem")
	pause_system.set_paused(true, true)
	var pause_menu: PauseMenu = pause_system.get_pause_menu()
	pause_menu.show_options_page()
	await process_frame
	await process_frame
	_expect(pause_menu.sfw_mode_toggle != null and pause_menu.sfw_mode_toggle.visible, "Pause Menu Options shows SFW Mode toggle")
	_expect(
		pause_menu.fullscreen_toggle.get_node_or_null(pause_menu.fullscreen_toggle.focus_neighbor_bottom) == pause_menu.sfw_mode_toggle,
		"Pause Options Down from Fullscreen reaches SFW Mode toggle"
	)
	_expect(
		pause_menu.sfw_mode_toggle.get_node_or_null(pause_menu.sfw_mode_toggle.focus_neighbor_left) == pause_menu.options_button,
		"Pause Options Left from SFW Mode toggle returns to Options nav button"
	)
	pause_menu.sfw_mode_toggle.button_pressed = true
	await process_frame
	_expect(bool(content_mode.call("is_sfw")), "Pause Options toggle activates SFW mode")
	var pause_shell := pause_menu.get_node("PauseRoot/Center/MenuShell") as Control
	_expect(root.get_visible_rect().encloses(pause_shell.get_global_rect()), "Pause Options shell fits viewport with SFW toggle")
	_expect(
		pause_shell.get_global_rect().encloses(pause_menu.sfw_mode_toggle.get_global_rect()),
		"Pause SFW toggle stays cleanly inside Pause Menu shell"
	)
	await _capture("pause_options_sfw")
	pause_menu.sfw_mode_toggle.button_pressed = false
	await process_frame
	_expect(bool(content_mode.call("is_nsfw")), "Pause Options toggle reverts to NSFW mode")

	content_mode.call("set_build_lock_sfw", true)
	await process_frame
	_expect(not pause_menu.sfw_mode_toggle.visible, "LOCK_SFW_BUILD hides Pause Menu SFW toggle")
	_expect(pause_menu.sfw_mode_toggle.disabled and pause_menu.sfw_mode_toggle.focus_mode == Control.FOCUS_NONE, "LOCK_SFW_BUILD disables and unfocuses Pause Menu SFW toggle")
	var expected_pause_after_fullscreen: Control = (
		pause_menu.clean_mode_toggle
		if (pause_menu.clean_mode_toggle != null and pause_menu.clean_mode_toggle.visible)
		else pause_menu.options_button
	)
	_expect(
		pause_menu.fullscreen_toggle.get_node_or_null(pause_menu.fullscreen_toggle.focus_neighbor_bottom) == expected_pause_after_fullscreen,
		"LOCK_SFW_BUILD closes Pause Options focus chain without hidden SFW toggle"
	)
	content_mode.call("reset_build_lock")
	content_mode.call("set_sfw_mode", false, false)
	pause_system.close_pause_menu()
	await process_frame
	completed_sections += 1


func _test_intro_phone_and_dialogue(content_mode: Node) -> void:
	content_mode.call("set_sfw_mode", false, false)
	var intro_packed: PackedScene = load("res://scenes/levels/start_game_intro.tscn")
	var intro_scene: Node = intro_packed.instantiate()
	var intro := intro_scene.get_node("IntroSequenceController") as IntroSequenceController
	intro.next_scene_path = ""
	root.add_child(intro_scene)
	current_scene = intro_scene
	await process_frame
	await process_frame

	var phone := intro.phone_minigame_host as IntroPhoneMinigame
	_expect(
		phone.phone_background_frame_a.texture.resource_path.ends_with("story_ilustrations_1phone 1.png"),
		"NSFW intro uses original phone frame A"
	)
	_expect(
		phone.phone_background_frame_b.texture.resource_path.ends_with("story_ilustrations_1phone 2.png"),
		"NSFW intro uses original phone frame B"
	)

	# Switch to SFW mode -> phone images swap immediately
	content_mode.call("set_sfw_mode", true, false)
	await process_frame
	_expect(
		phone.phone_background_frame_a.texture.resource_path.ends_with("story_ilustrations_1phone 1 sfw.png"),
		"SFW intro swaps to SFW phone frame A"
	)
	_expect(
		phone.phone_background_frame_b.texture.resource_path.ends_with("story_ilustrations_1phone 2 sfw.png"),
		"SFW intro swaps to SFW phone frame B"
	)

	# Show phone panel cleanly for screenshot capture in SFW mode
	intro.fade_overlay.modulate.a = 0.0
	intro.opening_blur_overlay.visible = false
	intro.current_phase = IntroSequenceController.Phase.WAIT_FOR_PHONE
	intro._enable_phone_interaction()
	await process_frame
	await _capture("intro_phone_sfw")

	# Enter dialogue phase in SFW mode and verify separate SFW dialogue resource loads with original text
	var dialogue := root.get_node("DialogueController")
	var dialogue_ui: ModalDialogueUI = dialogue.get_node("ModalDialogueUI")
	var active_sfw_def := intro.get_active_dialogue_definition()
	_expect(
		active_sfw_def != null and active_sfw_def != intro.dialogue_definition,
		"SFW mode resolves separate intro_phone_call_sfw.tres resource"
	)
	_expect(
		active_sfw_def.resource_path.ends_with("intro_phone_call_sfw.tres"),
		"SFW phone call uses dedicated intro_phone_call_sfw.tres file"
	)
	intro.current_phase = IntroSequenceController.Phase.ANSWER_TRANSITION
	intro._enter_dialogue_phase()
	await process_frame
	_expect(dialogue.is_dialogue_active(), "SFW phone-call dialogue starts cleanly")
	var sfw_lines: Array[String] = []
	for _i in range(25):
		if not dialogue.is_dialogue_active():
			break
		sfw_lines.append(dialogue_ui.dialogue_label.text)
		dialogue.advance()
	var sfw_joined := "\n".join(sfw_lines)
	_expect(sfw_lines.size() == 17, "SFW phone dialogue preserves 17-beat pacing")
	_expect("HEY, MOM?!" in sfw_joined and "Grandma's hotel" in sfw_joined and "Donald" in sfw_joined, "SFW phone dialogue preserves original dialog text in its own file")

	# Switch back to NSFW -> phone art and dialogue revert cleanly
	content_mode.call("set_sfw_mode", false, false)
	await process_frame
	_expect(
		phone.phone_background_frame_a.texture.resource_path.ends_with("story_ilustrations_1phone 1.png"),
		"Reverting to NSFW restores original phone frame A"
	)
	var active_nsfw_def := intro.get_active_dialogue_definition()
	_expect(
		active_nsfw_def == intro.dialogue_definition,
		"Reverting to NSFW restores original phone dialogue resource"
	)

	intro_scene.queue_free()
	await process_frame
	await process_frame
	completed_sections += 1


func _test_inline_dialogue_gating(content_mode: Node) -> void:
	var def := DialogueDefinition.new()
	def.dialogue_id = &"inline_sfw_test"
	def.entry_node_id = &"start"
	var n1 := DialogueNode.new()
	n1.node_id = &"start"
	n1.speaker_id = &"npc"
	n1.speaker_text = "NSFW line"
	n1.sfw_speaker_text = "SFW line"
	var c_nsfw := DialogueChoice.new()
	c_nsfw.choice_id = &"risky"
	c_nsfw.text = "NSFW choice"
	c_nsfw.nsfw_only = true
	c_nsfw.terminal = true
	var c_safe := DialogueChoice.new()
	c_safe.choice_id = &"safe"
	c_safe.text = "NSFW safe text"
	c_safe.sfw_text = "SFW safe text"
	c_safe.terminal = true
	n1.choices = [c_nsfw, c_safe]
	def.nodes = [n1]

	var dialogue := root.get_node("DialogueController")
	var ui: ModalDialogueUI = dialogue.get_node("ModalDialogueUI")

	content_mode.call("set_sfw_mode", true, false)
	var owner := Node.new()
	root.add_child(owner)
	dialogue.begin_modal_dialogue(owner, def, {&"npc": "Tester"})
	await process_frame
	_expect(ui.dialogue_label.text == "SFW line", "Inline sfw_speaker_text overrides dialogue text in SFW mode")
	_expect(ui.choice_container.get_child_count() == 1, "nsfw_only dialogue choices are hidden in SFW mode")
	var btn := ui.choice_container.get_child(0) as Button
	_expect(btn != null and btn.text == "SFW safe text", "Inline sfw_text overrides choice text in SFW mode")
	_expect(not bool(dialogue.choose(&"risky")), "DialogueController rejects choosing nsfw_only choice in SFW mode")
	dialogue.cancel_dialogue("test_cleanup")

	content_mode.call("set_sfw_mode", false, false)
	dialogue.begin_modal_dialogue(owner, def, {&"npc": "Tester"})
	await process_frame
	_expect(ui.dialogue_label.text == "NSFW line", "Reverting to NSFW restores original speaker_text")
	_expect(ui.choice_container.get_child_count() == 2, "Reverting to NSFW restores nsfw_only dialogue choice")
	dialogue.cancel_dialogue("test_cleanup")
	owner.queue_free()
	await process_frame
	completed_sections += 1


func _test_intro_walk_insta_feed(content_mode: Node) -> void:
	content_mode.call("set_sfw_mode", false, false)
	var walk_packed: PackedScene = load("res://scenes/levels/intro_walk_interlude.tscn")
	var walk := walk_packed.instantiate() as IntroWalkInterlude
	walk.next_scene_path = ""
	root.add_child(walk)
	current_scene = walk
	walk.set_process(false)
	walk.player.set_process(false)
	walk.player.set_physics_process(false)
	await process_frame

	_expect(walk.phone_feed.images.size() == 22, "NSFW insta feed keeps all 22 posts")
	_expect(walk._get_active_post_call_thought_lines()[1] == "Might as well go.", "NSFW post-call thought keeps original wording")

	# Flip to SFW mode -> uses 20-post SFW feed (10 scenic + 10 SFW replacements, omitting #04 and #10)
	content_mode.call("set_sfw_mode", true, false)
	await process_frame
	_expect(walk.phone_feed.images.size() == 20, "SFW insta feed has 20 posts (10 scenic + 10 SFW replacements)")
	var sfw_filenames: Array[String] = []
	for tex in walk.phone_feed.images:
		var filename := tex.resource_path.get_file()
		sfw_filenames.append(filename)
		_expect(
			not OMITTED_GIRL_FILES.has(filename),
			"SFW insta feed excludes NSFW girl post: %s" % filename
		)
	for expected_sfw in EXPECTED_SFW_REPLACEMENTS:
		_expect(
			sfw_filenames.has(expected_sfw),
			"SFW insta feed includes SFW replacement: %s" % expected_sfw
		)
	_expect(walk._get_active_post_call_thought_lines()[1] == "Might as well go.", "SFW post-call thought preserves non-sexual wording in its own export")

	# Activate feed and verify all 4 SFW reactions trigger on the exact matching Amber/last posts
	walk._phone_feed_started = true
	walk.phone_feed.activate()
	walk._on_phone_feed_post_changed(1)
	_expect(
		walk.feed_reaction_caption.get_current_line_text() == "I wonder why donald broke up with her...",
		"SFW reaction 1 triggers on first SFW Amber post (idx 1)"
	)
	walk.phone_feed.scroll_by(248.0)
	walk.phone_feed.like_current_post()
	await _capture("insta_sfw_amber_liked")
	walk._on_phone_feed_post_changed(4)
	_expect(
		walk.feed_reaction_caption.get_current_line_text() == "It's not like she ruined his life or anything.",
		"SFW reaction 2 triggers on second SFW Amber post (idx 4)"
	)
	walk._on_phone_feed_post_changed(16)
	_expect(
		walk.feed_reaction_caption.get_current_line_text() == "Life is going to get hard again.",
		"SFW reaction 3 triggers on last SFW Amber post (idx 16)"
	)
	walk._on_phone_feed_post_changed(19)
	_expect(
		walk.feed_reaction_caption.get_current_line_text() == "The internets failing...",
		"SFW final post reaction triggers on last post overall (idx 19)"
	)

	# Revert to NSFW -> restores all 22 posts
	content_mode.call("set_sfw_mode", false, false)
	await process_frame
	_expect(walk.phone_feed.images.size() == 22, "Reverting to NSFW restores all 22 insta posts")

	walk.queue_free()
	await process_frame
	await process_frame
	completed_sections += 1


func _test_live_gameplay_flirt_gate(content_mode: Node) -> void:
	content_mode.call("set_sfw_mode", false, false)
	var world := Node2D.new()
	world.name = "ContentModeFlirtTestWorld"
	root.add_child(world)
	current_scene = world
	var player_scene: PackedScene = load("res://player/player.tscn")
	var player := player_scene.instantiate() as CharacterBody2D
	player.position = Vector2(0.0, 0.0)
	world.add_child(player)
	var mom_scene: PackedScene = load("res://scenes/creatures/mom_npc.tscn")
	var mom := mom_scene.instantiate() as SocialNpc
	mom.position = Vector2(24.0, 0.0)
	mom.use_npc_location_tracking = false
	mom.listen_to_event_bus = false
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	machine.value_reactions_enabled = false
	world.add_child(mom)
	await process_frame
	await process_frame

	var interactor := player.get_node_or_null("NpcTalkInteractor") as PlayerNpcTalkInteractor
	_expect(interactor != null and mom != null, "Live gameplay test has PlayerNpcTalkInteractor and Mom")
	if interactor != null and mom != null:
		interactor.direct_casual_talk_enabled = false
		interactor.nearby_npcs.append(mom)
		interactor.call("_try_open_interaction_menu")
		interactor.call("_handle_interaction_option", 0)
		await process_frame
		_expect(interactor.active_menu == PlayerNpcTalkInteractor.MENU_TALK, "Talk submenu opens in live gameplay")
		var nsfw_labels := _collect_visible_talk_labels(interactor)
		_expect(_has_label_containing(nsfw_labels, "Flirt"), "NSFW Talk menu includes Flirt option: %s" % [nsfw_labels])

		# Toggle to SFW live while Talk menu is open -> Flirt disappears immediately
		content_mode.call("set_sfw_mode", true, false)
		await process_frame
		var sfw_labels := _collect_visible_talk_labels(interactor)
		_expect(not _has_label_containing(sfw_labels, "Flirt"), "SFW Talk menu omits Flirt option: %s" % [sfw_labels])
		_expect(sfw_labels.size() == nsfw_labels.size() - 1, "SFW Talk menu shrinks cleanly by 1 option")
		_expect(_has_label_containing(sfw_labels, "Casual") and _has_label_containing(sfw_labels, "Gossip"), "SFW Talk menu keeps non-flirt options intact")

		# Toggle back to NSFW -> Flirt returns cleanly
		content_mode.call("set_sfw_mode", false, false)
		await process_frame
		var restored_labels := _collect_visible_talk_labels(interactor)
		_expect(_has_label_containing(restored_labels, "Flirt"), "Reverting to NSFW restores Flirt option")
		interactor._close_menu()

	world.queue_free()
	await process_frame
	await process_frame
	completed_sections += 1


func _collect_visible_talk_labels(interactor: PlayerNpcTalkInteractor) -> Array[String]:
	var result: Array[String] = []
	for label in interactor.menu_option_labels:
		if label != null and label.visible:
			result.append(label.text)
	return result


func _has_label_containing(labels: Array[String], needle: String) -> bool:
	for text in labels:
		if needle in text:
			return true
	return false


func _capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image != null:
		image.save_png(capture_dir.path_join("%s.png" % label))


func _remove_test_file() -> void:
	var absolute_path := ProjectSettings.globalize_path(TEST_SETTINGS_PATH)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(absolute_path)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _finish() -> void:
	if failures.is_empty():
		print("CONTENT_MODE_RUNTIME_OK")
		quit(0)
	else:
		print("CONTENT_MODE_RUNTIME_FAILED (%d)" % failures.size())
		quit(1)
