extends SceneTree

const SETTINGS_SCRIPT := preload("res://scripts/systems/game_settings.gd")
const TEST_SETTINGS_PATH := "user://codex_clean_mode_runtime_test.cfg"

var failures: Array[String] = []
var completed_sections := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	var clean_mode := root.get_node_or_null("CleanMode")
	var game_settings := root.get_node_or_null("GameSettings")
	_expect(clean_mode != null, "CleanMode autoload is registered")
	if clean_mode == null:
		_finish()
		return

	var original_clean: bool = bool(clean_mode.call("is_clean"))
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)

	_test_defaults_and_persistence(clean_mode)
	_test_export_presets_config()
	await _test_title_and_pause_menus(clean_mode)
	await _test_home_scene_clean_visuals(clean_mode)
	await _test_yard_scene_clean_visuals(clean_mode)
	_expect(completed_sections == 5, "All 5 verification sections executed (got %d)" % completed_sections)

	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", original_clean, false)
	if game_settings != null and game_settings.has_method("set_clean_mode"):
		game_settings.call("set_clean_mode", original_clean, false)
	_remove_test_file()
	_finish()


func _test_defaults_and_persistence(clean_mode: Node) -> void:
	_expect(not bool(clean_mode.call("is_clean")), "standard default mode has Clean Visuals OFF")
	_expect(bool(clean_mode.call("show_debug_graphics")), "show_debug_graphics mirrors default OFF state")
	_expect(bool(clean_mode.call("is_toggle_visible")), "Clean Visuals toggle is visible when LOCK_CLEAN_BUILD is false")

	clean_mode.call("set_clean_mode", true, false)
	_expect(bool(clean_mode.call("is_clean")), "set_clean_mode(true) switches Clean Visuals ON")
	_expect(not bool(clean_mode.call("show_debug_graphics")), "show_debug_graphics is false in Clean mode")
	clean_mode.call("set_clean_mode", false, false)
	_expect(not bool(clean_mode.call("is_clean")), "set_clean_mode(false) cleanly reverts Clean Visuals OFF")

	clean_mode.call("set_build_lock_clean", true)
	_expect(bool(clean_mode.call("is_clean")), "build lock forces Clean Visuals ON")
	_expect(not bool(clean_mode.call("is_toggle_visible")), "build lock hides Clean Visuals toggle")
	clean_mode.call("set_clean_mode", false, false)
	_expect(bool(clean_mode.call("is_clean")), "set_clean_mode(false) cannot override build lock")
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)

	_remove_test_file()
	var first := SETTINGS_SCRIPT.new()
	first.settings_path = TEST_SETTINGS_PATH
	root.add_child(first)
	_expect(not first.is_clean_mode(), "fresh GameSettings defaults to clean_mode=false")
	first.set_clean_mode(true)
	first.free()

	var restored := SETTINGS_SCRIPT.new()
	restored.settings_path = TEST_SETTINGS_PATH
	root.add_child(restored)
	_expect(restored.is_clean_mode(), "GameSettings persists clean_mode=true across reload")
	restored.set_clean_mode(false)
	restored.free()

	var reverted := SETTINGS_SCRIPT.new()
	reverted.settings_path = TEST_SETTINGS_PATH
	root.add_child(reverted)
	_expect(not reverted.is_clean_mode(), "GameSettings persists reverting clean_mode=false")
	reverted.free()
	completed_sections += 1


func _test_export_presets_config() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://export_presets.cfg")
	_expect(err == OK, "export_presets.cfg loads cleanly")
	if err != OK:
		return
	var found_clean_desktop := false
	var found_clean_web := false
	var found_clean_sfw_web := false
	var has_android_preset := false
	var found_clean_android := false
	var found_clean_sfw_android := false
	for section in cfg.get_sections():
		if not section.begins_with("preset.") or section.ends_with(".options"):
			continue
		var preset_name := String(cfg.get_value(section, "name", ""))
		var features := String(cfg.get_value(section, "custom_features", ""))
		var feature_list := features.split(",", false)
		if preset_name == "Windows Desktop Clean" and feature_list.has("clean_build"):
			found_clean_desktop = true
		elif preset_name == "Web Clean" and feature_list.has("clean_build"):
			found_clean_web = true
		elif preset_name == "Web SFW Clean" and feature_list.has("clean_build") and feature_list.has("sfw_build"):
			found_clean_sfw_web = true
		elif preset_name == "Android":
			has_android_preset = true
		elif preset_name == "Android Clean" and feature_list.has("clean_build"):
			found_clean_android = true
		elif preset_name == "Android SFW Clean" and feature_list.has("clean_build") and feature_list.has("sfw_build"):
			found_clean_sfw_android = true
	_expect(found_clean_desktop, "export_presets.cfg has Windows Desktop Clean preset with clean_build feature")
	_expect(found_clean_web, "export_presets.cfg has Web Clean preset with clean_build feature")
	_expect(found_clean_sfw_web, "export_presets.cfg has Web SFW Clean preset with sfw_build,clean_build features")
	if has_android_preset:
		_expect(found_clean_android, "export_presets.cfg has Android Clean preset with clean_build feature")
		_expect(found_clean_sfw_android, "export_presets.cfg has Android SFW Clean preset with sfw_build,clean_build features")
	completed_sections += 1


func _test_title_and_pause_menus(clean_mode: Node) -> void:
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)

	var title_scene: PackedScene = load("res://scenes/levels/title_screen.tscn")
	var title := title_scene.instantiate() as Control
	root.add_child(title)
	current_scene = title
	await process_frame
	await process_frame

	var sfw_tgl := title.get_node_or_null("%SfwModeToggle") as CheckButton
	var clean_tgl := title.get_node_or_null("%CleanModeToggle") as CheckButton
	var back_opts_btn := title.get_node_or_null("%BackOptionsButton") as Button
	var options_menu := title.get_node_or_null("%OptionsMenu") as Control

	_expect(clean_tgl != null and clean_tgl.visible, "Title Options shows Clean Visuals toggle")
	_expect(not clean_tgl.button_pressed, "Title Options Clean Visuals toggle starts unchecked")

	title.call("_show_options_menu")
	await process_frame
	await process_frame
	var options_panel := options_menu.get_node("OptionsCenter/OptionsPanel") as Control
	_expect(
		root.get_visible_rect().encloses(options_panel.get_global_rect()),
		"Title Options panel with Clean Visuals toggle fits viewport (panel=%s, vp=%s)" % [
			options_panel.get_global_rect(),
			root.get_visible_rect(),
		]
	)
	if sfw_tgl != null and sfw_tgl.visible:
		_expect(
			sfw_tgl.get_node_or_null(sfw_tgl.focus_neighbor_bottom) == clean_tgl,
			"Title Options Down from SFW toggle reaches Clean Visuals toggle"
		)
	_expect(
		clean_tgl.get_node_or_null(clean_tgl.focus_neighbor_bottom) == back_opts_btn,
		"Title Options Down from Clean Visuals toggle reaches Back"
	)

	clean_tgl.button_pressed = true
	await process_frame
	_expect(bool(clean_mode.call("is_clean")), "Title Options toggle activates Clean Visuals mode")
	var title_clock := root.get_node_or_null("DebugClockHud") as CanvasLayer
	_expect(title_clock != null and not title_clock.visible, "Clean mode hides clock on Title Screen while PlayerHud is hidden")
	clean_tgl.button_pressed = false
	await process_frame
	_expect(not bool(clean_mode.call("is_clean")), "Title Options toggle deactivates Clean Visuals mode")

	clean_mode.call("set_build_lock_clean", true)
	await process_frame
	_expect(not clean_tgl.visible, "Build lock hides Title Options Clean Visuals toggle")
	_expect(
		clean_tgl.disabled and clean_tgl.focus_mode == Control.FOCUS_NONE,
		"Build lock disables and unfocuses Title Options Clean Visuals toggle"
	)
	if sfw_tgl != null and sfw_tgl.visible:
		_expect(
			sfw_tgl.get_node_or_null(sfw_tgl.focus_neighbor_bottom) == back_opts_btn,
			"Build lock bypasses hidden Clean Visuals toggle in Title Options focus chain"
		)
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)

	title.queue_free()
	await process_frame
	await process_frame

	var pause_system := root.get_node("PauseSystem")
	pause_system.set_paused(true, true)
	var pause_menu: PauseMenu = pause_system.get_pause_menu()
	pause_menu.show_options_page()
	await process_frame
	await process_frame

	_expect(
		pause_menu.clean_mode_toggle != null and pause_menu.clean_mode_toggle.visible,
		"Pause Menu Options shows Clean Visuals toggle"
	)
	var pause_shell := pause_menu.get_node("PauseRoot/Center/MenuShell") as Control
	_expect(
		root.get_visible_rect().encloses(pause_shell.get_global_rect()),
		"Pause Options shell fits viewport with Clean Visuals toggle"
	)
	_expect(
		pause_shell.get_global_rect().encloses(pause_menu.clean_mode_toggle.get_global_rect()),
		"Pause Clean Visuals toggle stays cleanly inside Pause Menu shell"
	)
	pause_menu.clean_mode_toggle.button_pressed = true
	await process_frame
	_expect(bool(clean_mode.call("is_clean")), "Pause Options toggle activates Clean Visuals mode")
	pause_menu.clean_mode_toggle.button_pressed = false
	await process_frame
	_expect(not bool(clean_mode.call("is_clean")), "Pause Options toggle deactivates Clean Visuals mode")

	clean_mode.call("set_build_lock_clean", true)
	await process_frame
	_expect(not pause_menu.clean_mode_toggle.visible, "Build lock hides Pause Menu Clean Visuals toggle")
	_expect(
		pause_menu.clean_mode_toggle.disabled
		and pause_menu.clean_mode_toggle.focus_mode == Control.FOCUS_NONE,
		"Build lock disables and unfocuses Pause Menu Clean Visuals toggle"
	)
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)
	pause_system.close_pause_menu()
	await process_frame
	completed_sections += 1


func _test_home_scene_clean_visuals(clean_mode: Node) -> void:
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)

	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await physics_frame
	await process_frame
	await process_frame

	var player := home.get_node_or_null("Player") as Node2D
	var player_label := player.get_node_or_null("Label") as CanvasItem if player != null else null
	var debug_clock := root.get_node_or_null("DebugClockHud") as CanvasLayer
	var player_hud := root.get_node_or_null("PlayerHud") as CanvasLayer
	var stats_overlay := home.get_node_or_null("CharacterStatsOverlay") as CharacterStatsOverlay
	var rest_spot := home.get_node_or_null("HomeRestSpot") as Node2D
	var rest_zone := rest_spot.get_node_or_null("ZoneVisual") as CanvasItem if rest_spot != null else null
	var rest_label := rest_spot.get_node_or_null("Label") as CanvasItem if rest_spot != null else null
	var magic_spot := home.get_node_or_null("MomMagicLessonSpot") as Node2D
	var magic_zone := magic_spot.get_node_or_null("ZoneVisual") as CanvasItem if magic_spot != null else null
	var magic_label := magic_spot.get_node_or_null("Label") as CanvasItem if magic_spot != null else null
	var shower_spot := home.get_node_or_null("MomShowerRoutineSpot") as Node2D
	var shower_zone := shower_spot.get_node_or_null("ZoneVisual") as CanvasItem if shower_spot != null else null
	var meal_spot := home.get_node_or_null("MomMealCycleSpot") as Node2D
	var meal_zone := meal_spot.get_node_or_null("ZoneVisual") as CanvasItem if meal_spot != null else null

	_expect(player_label != null and player_label.visible, "Player state Label is visible when Clean mode is OFF")
	_expect(debug_clock != null and debug_clock.visible, "DebugClockHud is visible when Clean mode is OFF")
	_expect(rest_zone != null and rest_zone.visible, "HomeRestSpot ZoneVisual is visible when Clean mode is OFF")
	_expect(rest_label != null and rest_label.visible, "HomeRestSpot Label is visible when Clean mode is OFF")
	_expect(magic_zone != null and magic_zone.visible, "MomMagicLessonSpot ZoneVisual is visible when Clean mode is OFF")
	_expect(magic_label != null and magic_label.visible, "MomMagicLessonSpot Label is visible when Clean mode is OFF")
	_expect(shower_zone != null and not shower_zone.visible, "MomShowerRoutineSpot stays authored-hidden when Clean mode is OFF")
	_expect(meal_zone != null and not meal_zone.visible, "MomMealCycleSpot stays show_debug_visual=false when Clean mode is OFF")

	clean_mode.call("set_clean_mode", true, false)
	await process_frame

	_expect(not player_label.visible, "Clean mode hides Player state Label")
	_expect(debug_clock != null and debug_clock.visible, "Clean mode keeps the gameplay clock visible")
	var clean_clock_label := debug_clock.get("clock_label") as Label
	var clean_event_stack := debug_clock.get("event_stack") as Control
	_expect(
		clean_clock_label != null and clean_clock_label.text.contains("Day ") and clean_clock_label.text.contains(":") and not clean_clock_label.text.contains("HP "),
		"Clean mode clock shows day/time/period without debug HP readout (got: %s)" % [clean_clock_label.text if clean_clock_label != null else "null"]
	)
	_expect(clean_event_stack != null and not clean_event_stack.visible, "Clean mode hides debug EventBus lines under the clock")
	_expect(player_hud != null and player_hud.visible, "Clean mode keeps PlayerHud visible")
	_expect(not rest_zone.visible and not rest_label.visible, "Clean mode hides HomeRestSpot ZoneVisual and Label")
	_expect(not magic_zone.visible and not magic_label.visible, "Clean mode hides MomMagicLessonSpot ZoneVisual and Label")
	if stats_overlay != null:
		stats_overlay.show_pause_overlay()
		_expect(not stats_overlay.visible, "Clean mode prevents CharacterStatsOverlay from opening")

	clean_mode.call("set_clean_mode", false, false)
	await process_frame

	_expect(player_label.visible, "Turning Clean mode OFF restores Player state Label")
	_expect(debug_clock.visible, "Turning Clean mode OFF restores DebugClockHud")
	_expect(
		clean_clock_label != null and clean_clock_label.text.contains("HP "),
		"Turning Clean mode OFF restores debug HP readout on DebugClockHud"
	)
	_expect(clean_event_stack != null and clean_event_stack.visible, "Turning Clean mode OFF restores debug EventBus stack")
	_expect(rest_zone.visible and rest_label.visible, "Turning Clean mode OFF restores HomeRestSpot visuals")
	_expect(magic_zone.visible and magic_label.visible, "Turning Clean mode OFF restores MomMagicLessonSpot visuals")
	_expect(not shower_zone.visible, "Turning Clean mode OFF preserves authored-hidden MomShowerRoutineSpot")
	_expect(not meal_zone.visible, "Turning Clean mode OFF preserves show_debug_visual=false MomMealCycleSpot")

	current_scene = null
	home.free()
	await process_frame
	await process_frame
	completed_sections += 1


func _test_yard_scene_clean_visuals(clean_mode: Node) -> void:
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)

	var world_time := root.get_node_or_null("WorldTime")
	var npc_world_sim := root.get_node_or_null("NpcWorldSimulation")
	var original_auto_advance := bool(world_time.get("auto_advance")) if world_time != null else false
	var original_sim_process := npc_world_sim.is_processing() if npc_world_sim != null else false
	if world_time != null:
		world_time.set("auto_advance", false)
	if npc_world_sim != null:
		npc_world_sim.set_process(false)

	var yard := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	root.add_child(yard)
	current_scene = yard
	await physics_frame
	await process_frame
	await process_frame

	var npc := _find_social_npc(yard)
	_expect(npc != null, "realtest1 has a live SocialNpc for overhead debug checks")
	var work_spot := yard.get_node_or_null("MomWorkNeedSpot") as Node2D
	var garden_spot := yard.get_node_or_null("GardenRecreationSpot") as Node2D
	var summon_station := yard.get_node_or_null("MonsterSummonStation") as Node2D
	var fx_station := yard.get_node_or_null("PixelFxPreviewStation") as Node2D
	var debug_sword := yard.get_node_or_null("DebugWoodenSwordPickup") as Node2D
	var save_spot := yard.get_node_or_null("SaveSpot") as Node2D

	var npc_name := npc.get_node_or_null("NameLabel") as CanvasItem if npc != null else null
	var npc_state := npc.get_node_or_null("StateLabel") as CanvasItem if npc != null else null
	var npc_favor := npc.get_node_or_null("FavorBar") as CanvasItem if npc != null else null
	var npc_hp := npc.get_node_or_null("HPBar") as CreatureHpBar if npc != null else null

	_expect(npc_name != null and npc_name.visible, "NPC NameLabel is visible when Clean mode is OFF")
	_expect(npc_state != null and npc_state.visible, "NPC StateLabel is visible when Clean mode is OFF")
	_expect(npc_hp != null and npc_hp.visible, "NPC full HPBar is visible when Clean mode is OFF")
	_expect(
		work_spot != null and (work_spot.get_node("ZoneVisual") as CanvasItem).visible,
		"MomWorkNeedSpot ZoneVisual is visible when Clean mode is OFF"
	)
	_expect(
		garden_spot != null and (garden_spot.get_node("ZoneVisual") as CanvasItem).visible,
		"GardenRecreationSpot ZoneVisual is visible when Clean mode is OFF"
	)
	_expect(
		summon_station == null and fx_station == null,
		"realtest1 unified redundant MonsterSummonStation and PixelFxPreviewStation into SaveSpot"
	)
	_expect(
		save_spot != null and (save_spot.get_node("SpawnLink") as CanvasItem).visible,
		"Unified SaveSpot SpawnLink is visible when Clean mode is OFF"
	)

	clean_mode.call("set_clean_mode", true, false)
	await process_frame

	_expect(not npc_name.visible, "Clean mode hides NPC NameLabel")
	_expect(not npc_state.visible, "Clean mode hides NPC StateLabel")
	_expect(npc_favor == null or not npc_favor.visible, "Clean mode hides NPC FavorBar")
	_expect(not npc_hp.visible, "Clean mode hides NPC HPBar when at full HP")

	npc_hp.set_hp(npc_hp.max_value * 0.5)
	_expect(npc_hp.visible, "Clean mode shows NPC HPBar when damaged")
	npc_hp.set_hp(npc_hp.max_value)
	_expect(not npc_hp.visible, "Clean mode hides NPC HPBar again when healed to full")

	_expect(
		not (work_spot.get_node("ZoneVisual") as CanvasItem).visible
		and not (work_spot.get_node("Label") as CanvasItem).visible,
		"Clean mode hides MomWorkNeedSpot ZoneVisual and Label"
	)
	_expect(
		not (garden_spot.get_node("ZoneVisual") as CanvasItem).visible
		and not (garden_spot.get_node("Label") as CanvasItem).visible,
		"Clean mode hides GardenRecreationSpot ZoneVisual and Label"
	)
	_expect(
		not (save_spot.get_node("SpawnPoint") as CanvasItem).visible
		and not (save_spot.get_node("SpawnLink") as CanvasItem).visible,
		"Clean mode hides unified SaveSpot dev SpawnPoint and SpawnLink"
	)
	if debug_sword != null:
		_expect(not debug_sword.visible, "Clean mode hides development_only DebugWoodenSwordPickup")
	_expect(save_spot != null and save_spot.visible, "Clean mode preserves gameplay SaveSpot")
	_expect(
		save_spot != null and save_spot.has_method("is_dev_tools_enabled") and not bool(save_spot.call("is_dev_tools_enabled")),
		"Clean mode disables dev tabs on SaveSpot"
	)

	clean_mode.call("set_clean_mode", false, false)
	await process_frame

	_expect(npc_name.visible, "Turning Clean mode OFF restores NPC NameLabel")
	_expect(npc_state.visible, "Turning Clean mode OFF restores NPC StateLabel")
	_expect(npc_hp.visible, "Turning Clean mode OFF restores NPC HPBar")
	_expect(
		(work_spot.get_node("ZoneVisual") as CanvasItem).visible,
		"Turning Clean mode OFF restores MomWorkNeedSpot ZoneVisual"
	)
	_expect(
		(save_spot.get_node("SpawnLink") as CanvasItem).visible,
		"Turning Clean mode OFF restores unified SaveSpot SpawnLink"
	)

	current_scene = null
	yard.free()
	if world_time != null:
		world_time.set("auto_advance", original_auto_advance)
	if npc_world_sim != null:
		npc_world_sim.set_process(original_sim_process)
	await process_frame
	await process_frame
	completed_sections += 1


func _find_social_npc(scene_root: Node) -> Node2D:
	for candidate in get_nodes_in_group(&"social_npc"):
		var node := candidate as Node2D
		if node != null and is_instance_valid(node) and scene_root.is_ancestor_of(node):
			if node.get_node_or_null("NameLabel") != null and node.get_node_or_null("StateLabel") != null:
				return node
	return null


func _remove_test_file() -> void:
	var absolute_path := ProjectSettings.globalize_path(TEST_SETTINGS_PATH)
	if FileAccess.file_exists(absolute_path):
		DirAccess.remove_absolute(absolute_path)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("CLEAN MODE TEST FAILURE: " + message)


func _finish() -> void:
	if failures.is_empty():
		print("CLEAN_MODE_RUNTIME_OK")
		quit(0)
	else:
		print("CLEAN_MODE_RUNTIME_FAILED (%d): %s" % [failures.size(), "; ".join(failures)])
		quit(1)
