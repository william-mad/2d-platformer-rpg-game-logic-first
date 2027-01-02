extends SceneTree

## Headless runtime verification for the Unified SaveSpot / Dev Totem shrine.
## Tests:
## - Single unified SaveSpot in realtest1 (no redundant MonsterSummonStation / PixelFxPreviewStation)
## - Clean open/close + GameplayFlow control claim acquisition & release + viewport bounds
## - Save / Load & Shrine Rest workflow
## - Weather & PixelFX tab (WeatherSystem overrides, auto-cycle toggle, world FX spawn/clear)
## - Monsters tab (single/multi summon, wave summon, clear monsters)
## - Skills & Mana Dev tab (Awaken/Seal mana bar synced to Player & PlayerHud, individual ability toggle,
##   unlock all, discover all books, AP/XP, vitals, starter/all equipment)
## - Scenes & Animations Dev tab (safe Player AnimationPlayer previews + SceneLoader scene warp to realtest2)
## - World & Systems Dev tab (WorldTime jumps/pause, MotherCareSystem anxiety/curfew/search, toggles)
## - CleanMode live gating (hides dev tabs & stage markers while keeping SaveSpot visible and usable)

const REALTEST1_SCENE := "res://scenes/testscenes/realtest1.tscn"
const REALTEST2_SCENE := "res://scenes/testscenes/realtest2.tscn"
const TEST_SAVE_SLOT := "unified_dev_totem_runtime_test"
const SaveTabScript := preload("res://scripts/ui/unified_totem/totem_save_tab.gd")
const WeatherFxTabScript := preload("res://scripts/ui/unified_totem/totem_weather_fx_tab.gd")
const MonstersTabScript := preload("res://scripts/ui/unified_totem/totem_monsters_tab.gd")
const SkillsManaTabScript := preload("res://scripts/ui/unified_totem/totem_skills_mana_tab.gd")
const ScenesAnimTabScript := preload("res://scripts/ui/unified_totem/totem_scenes_anim_tab.gd")
const WorldSystemsTabScript := preload("res://scripts/ui/unified_totem/totem_world_systems_tab.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	await process_frame
	await process_frame

	var clean_mode := root.get_node_or_null("CleanMode")
	var world_time := root.get_node_or_null("WorldTime")
	var weather := root.get_node_or_null("WeatherSystem")
	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var mother_care := root.get_node_or_null("MotherCareSystem")
	var save_system := root.get_node_or_null("SaveSystem")
	var scene_loader := root.get_node_or_null("SceneLoader")
	var gameplay_flow := root.get_node_or_null("GameplayFlow")
	var player_hud := root.get_node_or_null("PlayerHud")
	var npc_world_sim := root.get_node_or_null("NpcWorldSimulation")
	var debug_clock := root.get_node_or_null("DebugClockHud")

	_expect(clean_mode != null and world_time != null and weather != null, "Core autoloads present")
	_expect(progression != null and mother_care != null and save_system != null, "Progression/MotherCare/Save autoloads present")
	_expect(scene_loader != null and gameplay_flow != null and player_hud != null, "SceneLoader/GameplayFlow/PlayerHud autoloads present")
	if clean_mode == null or world_time == null or weather == null or progression == null or mother_care == null or save_system == null:
		_finish()
		return

	var original_clean := bool(clean_mode.call("is_clean"))
	var original_auto_advance := bool(world_time.get("auto_advance"))
	var original_sim_process := npc_world_sim.is_processing() if npc_world_sim != null else false
	var original_clock_enabled := bool(debug_clock.get("debug_clock_enabled")) if debug_clock != null else true

	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", false, false)
	world_time.set("auto_advance", false)
	world_time.call("set_time", 0, 12.0)
	if npc_world_sim != null:
		npc_world_sim.set_process(false)
	if scene_loader != null:
		scene_loader.use_threaded_loading = false
		scene_loader.show_loading_overlay = false
	save_system.call("delete_save", TEST_SAVE_SLOT)

	# 1. Load realtest1 and verify scene unification + open/close control claims
	var yard := await _load_scene_direct(REALTEST1_SCENE)
	var save_spot := yard.get_node_or_null("SaveSpot") as SaveSpot
	var player := yard.get_node_or_null("Player") as Player
	_expect(save_spot != null and save_spot.visible, "realtest1 has visible unified SaveSpot")
	_expect(yard.get_node_or_null("MonsterSummonStation") == null, "Redundant MonsterSummonStation removed from realtest1")
	_expect(yard.get_node_or_null("PixelFxPreviewStation") == null, "Redundant PixelFxPreviewStation removed from realtest1")
	_expect(player != null, "realtest1 has live Player")

	if save_spot == null or player == null:
		_finish()
		return

	await _settle_player_at_spot(player, save_spot)

	_expect(save_spot.is_dev_tools_enabled(), "Dev tools enabled when CleanMode is OFF")
	_expect(save_spot.open_menu(player), "Unified SaveSpot opens cleanly")
	await process_frame
	await process_frame
	_expect(save_spot.is_menu_open(), "SaveSpot reports menu open")
	_expect(bool(gameplay_flow.call("is_player_control_claimed", player)), "Opening SaveSpot claims player control via GameplayFlow")
	_expect(
		save_spot.get_visible_tab_ids() == [
			SaveSpot.TAB_SAVE,
			SaveSpot.TAB_WEATHER,
			SaveSpot.TAB_MONSTERS,
			SaveSpot.TAB_SKILLS,
			SaveSpot.TAB_SCENES,
			SaveSpot.TAB_WORLD,
		],
		"All 6 unified tabs are visible in Dev mode"
	)

	var dev_shell := save_spot.get_menu_shell()
	_expect(
		dev_shell != null and root.get_visible_rect().encloses(dev_shell.get_global_rect()),
		"Unified Dev modal fits inside 754x496 viewport (shell=%s, vp=%s)" % [
			dev_shell.get_global_rect() if dev_shell != null else Rect2(),
			root.get_visible_rect(),
		]
	)

	# Verify Escape closes cleanly without opening PauseMenu
	var esc_event := InputEventKey.new()
	esc_event.keycode = KEY_ESCAPE
	esc_event.physical_keycode = KEY_ESCAPE
	esc_event.pressed = true
	save_spot._input(esc_event)
	await process_frame
	_expect(not save_spot.is_menu_open(), "Escape closes unified SaveSpot modal")
	_expect(not bool(gameplay_flow.call("is_player_control_claimed", player)), "Closing SaveSpot releases player control claim")
	var pause_system := root.get_node_or_null("PauseSystem")
	_expect(pause_system == null or not bool(pause_system.call("is_pause_menu_open")), "Escape did not leak to PauseMenu")

	# Re-open for tab-by-tab verification
	_expect(save_spot.open_menu(player), "Unified SaveSpot re-opens cleanly")
	await process_frame

	# 2. Save / Load & Shrine Rest Tab
	await _test_save_tab(save_spot, player, save_system)

	# 3. Weather & PixelFX Tab
	await _test_weather_fx_tab(save_spot, weather)

	# 4. Monsters Tab
	await _test_monsters_tab(save_spot, yard)

	# 5. Skills & Mana Dev Tab
	await _test_skills_mana_tab(save_spot, player, progression, player_hud)

	# 6. World & Systems Dev Tab
	await _test_world_systems_tab(save_spot, world_time, mother_care, debug_clock)

	# 7. CleanMode live gating while open
	await _test_clean_mode_gating(save_spot, clean_mode)

	# 8. Scenes & Animations Tab (animation previews + live SceneLoader warp to realtest2)
	await _test_scenes_and_animations_tab(save_spot, player, scene_loader)

	# Cleanup & restore autoload states
	clean_mode.call("reset_build_lock")
	clean_mode.call("set_clean_mode", original_clean, false)
	world_time.set("auto_advance", original_auto_advance)
	world_time.call("set_time", 0, 6.0)
	weather.call("clear_manual_override")
	mother_care.call("reset_state", false)
	progression.reset_progression(false)
	save_system.call("delete_save", TEST_SAVE_SLOT)
	if debug_clock != null:
		debug_clock.set("debug_clock_enabled", original_clock_enabled)
		if debug_clock.has_method("_sync_clean_mode_visibility"):
			debug_clock.call("_sync_clean_mode_visibility")
	if npc_world_sim != null:
		npc_world_sim.set_process(original_sim_process)

	unload_current_scene()
	await process_frame
	await process_frame
	_finish()


func _test_save_tab(save_spot: SaveSpot, player: Player, save_system: Node) -> void:
	_expect(save_spot.select_tab(SaveSpot.TAB_SAVE), "Select Save / Load tab")
	var save_tab := save_spot.get_tab_controller(SaveSpot.TAB_SAVE) as SaveTabScript
	_expect(save_tab != null, "TotemSaveTab controller exists")

	player.hp = 5.0
	player.hunger = 65.0
	player.sleep_need = 75.0
	_expect(save_tab.rest_at_shrine(), "Shrine rest heals player")
	_expect(is_equal_approx(player.hp, player.get_effective_max_hp()), "Shrine rest fills HP to effective max")
	_expect(is_zero_approx(player.hunger) and is_zero_approx(player.sleep_need), "Shrine rest clears hunger & sleepiness")

	_expect(save_tab.save_to_slot(TEST_SAVE_SLOT), "Save tab saves game to slot")
	_expect(bool(save_system.call("save_exists", TEST_SAVE_SLOT)), "Saved slot file exists on disk")
	await process_frame


func _test_weather_fx_tab(save_spot: SaveSpot, weather: Node) -> void:
	_expect(save_spot.select_tab(SaveSpot.TAB_WEATHER), "Select Weather & FX tab")
	var weather_tab := save_spot.get_tab_controller(SaveSpot.TAB_WEATHER) as WeatherFxTabScript
	_expect(weather_tab != null, "TotemWeatherFxTab controller exists")

	weather_tab.apply_weather(&"weather/rain-1to1")
	await process_frame
	_expect(StringName(weather.call("get_active_weather")) == &"weather/rain-1to1", "Weather tab sets Rain on WeatherSystem")
	_expect(SceneWeatherOverlay.get_active_weather(save_spot) == &"weather/rain-1to1", "Rain overlay active on scene")

	weather_tab.apply_weather(&"weather/storm-1to1")
	await process_frame
	_expect(StringName(weather.call("get_active_weather")) == &"weather/storm-1to1", "Weather tab sets Storm on WeatherSystem")

	weather_tab.apply_weather(&"weather/snow")
	await process_frame
	_expect(StringName(weather.call("get_active_weather")) == &"weather/snow", "Weather tab sets Snow on WeatherSystem")

	weather_tab.apply_weather(&"weather/fog")
	await process_frame
	_expect(StringName(weather.call("get_active_weather")) == &"weather/fog", "Weather tab sets Fog on WeatherSystem")

	weather_tab.set_auto_cycle_enabled(true)
	await process_frame
	_expect(not bool(weather.call("has_manual_override")), "Auto-Cycle toggle clears manual weather override")
	_expect(StringName(weather.call("get_active_weather")) == &"", "Daytime clear weather resumes under Auto-Cycle")

	_expect(weather_tab.select_effect(&"spawn/spawn-portal"), "Select PixelFX effect in browser")
	var fx := weather_tab.spawn_selected_in_yard()
	_expect(fx != null and weather_tab.get_active_world_fx_count() >= 1, "Spawned PixelFX preview in yard")
	var cleared_fx := weather_tab.clear_world_fx()
	await process_frame
	_expect(cleared_fx >= 1 and weather_tab.get_active_world_fx_count() == 0, "Cleared spawned PixelFX cleanly")


func _test_monsters_tab(save_spot: SaveSpot, yard: Node) -> void:
	_expect(save_spot.select_tab(SaveSpot.TAB_MONSTERS), "Select Monsters tab")
	var monsters_tab := save_spot.get_tab_controller(SaveSpot.TAB_MONSTERS) as MonstersTabScript
	_expect(monsters_tab != null, "TotemMonstersTab controller exists")
	monsters_tab.keep_menu_open = true

	monsters_tab.set_spawn_count(2)
	var slimes := monsters_tab.summon_monster(&"slime")
	await process_frame
	_expect(slimes.size() == 2, "Monsters tab spawned 2 Slimes")
	_expect(monsters_tab.get_live_summoned_count() == 2, "Live summoned monster count is 2")
	_expect(slimes[0].get_parent() == yard, "Spawned monsters are added to current scene")

	var wave := monsters_tab.summon_wave()
	await process_frame
	_expect(wave.size() == 7, "Summon Wave spawns all 7 core monsters")
	_expect(monsters_tab.get_live_summoned_count() == 9, "Live summoned monster count is 9 after wave")

	var goblins := monsters_tab.summon_monster(&"goblin", 1)
	await process_frame
	_expect(goblins.size() == 1 and goblins[0] is Goblin, "Monsters tab summons Goblin")
	_expect(monsters_tab.get_live_summoned_count() == 10, "Live summoned monster count is 10 after goblin summon")

	var goblin_mages := monsters_tab.summon_monster(&"goblin_mage", 1)
	await process_frame
	_expect(goblin_mages.size() == 1 and goblin_mages[0] is GoblinMage, "Monsters tab summons Goblin Mage")
	_expect(monsters_tab.get_live_summoned_count() == 11, "Live summoned monster count is 11 after goblin mage summon")

	var bosses := monsters_tab.summon_monster(&"slime_boss", 1)
	await process_frame
	_expect(bosses.size() == 1 and bosses[0] is SlimeBoss, "Monsters tab summons Slime Boss")
	_expect(monsters_tab.get_live_summoned_count() == 12, "Live summoned monster count is 12 after boss summon")

	var cleared := monsters_tab.clear_summoned_monsters()
	await process_frame
	_expect(cleared == 12 and monsters_tab.get_live_summoned_count() == 0, "Clear Summoned removes all 12 spawned monsters")


func _test_skills_mana_tab(
	save_spot: SaveSpot,
	player: Player,
	progression: GameProgressionSystem,
	player_hud: Node
) -> void:
	_expect(save_spot.select_tab(SaveSpot.TAB_SKILLS), "Select Skills & Mana tab")
	var skills_tab := save_spot.get_tab_controller(SaveSpot.TAB_SKILLS) as SkillsManaTabScript
	_expect(skills_tab != null, "TotemSkillsManaTab controller exists")

	skills_tab.reset_progression()
	await process_frame
	_expect(not progression.is_mana_awakened(), "Reset progression seals mana")
	_expect(bool(player_hud.call("is_mana_locked")), "PlayerHud mana bar is locked after reset")

	# One-click Awaken Mana Bar
	_expect(skills_tab.set_mana_awakened(true), "Awaken Mana Bar succeeds")
	await process_frame
	_expect(progression.is_mana_awakened() and player.is_mana_awakened(), "Awaken Mana Bar unlocks basic_magic on ProgressionSystem and Player")
	_expect(not bool(player_hud.call("is_mana_locked")), "Awaken Mana Bar unseals PlayerHud mana bar immediately")
	_expect(player.mana_2_amount > 0.0, "Awaken Mana Bar fills mana reserve")

	# One-click Seal Mana Bar
	_expect(skills_tab.set_mana_awakened(false), "Seal Mana Bar succeeds")
	await process_frame
	_expect(not progression.is_mana_awakened() and not player.is_mana_awakened(), "Seal Mana Bar revokes basic_magic")
	_expect(bool(player_hud.call("is_mana_locked")), "Seal Mana Bar re-locks PlayerHud mana bar immediately")
	_expect(is_zero_approx(player.mana_2_amount), "Seal Mana Bar zeroes player mana reserve")

	# Individual ability toggle
	_expect(skills_tab.toggle_ability(ProgressionIds.ABILITY_DASH), "Toggle dash ability ON")
	_expect(progression.is_ability_unlocked(ProgressionIds.ABILITY_DASH), "Dash ability is now unlocked")
	_expect(skills_tab.toggle_ability(ProgressionIds.ABILITY_DASH), "Toggle dash ability OFF")
	_expect(not progression.is_ability_unlocked(ProgressionIds.ABILITY_DASH), "Dash ability is now locked again")

	# Books, AP, XP
	var books_added := skills_tab.discover_all_books()
	_expect(
		books_added > 0 and progression.get_discovered_book_ids().size() >= progression.get_total_known_book_count(),
		"Discover All Tomes discovers every spell book"
	)

	var ap_before := progression.get_ability_points()
	skills_tab.add_ability_points(5)
	_expect(progression.get_ability_points() == ap_before + 5, "Add +5 Ability Points works")

	var xp_before := progression.get_global_xp()
	skills_tab.add_global_xp(100)
	_expect(progression.get_global_xp() == xp_before + 100, "Add +100 Global XP works")

	var sword_before := progression.get_skill_xp(ProgressionIds.DOMAIN_SWORD)
	skills_tab.add_selected_skill_xp(25, ProgressionIds.DOMAIN_SWORD)
	_expect(progression.get_skill_xp(ProgressionIds.DOMAIN_SWORD) == sword_before + 25, "Add +25 Sword skill XP works")

	# Unlock All Abilities
	skills_tab.unlock_all_abilities()
	await process_frame
	_expect(progression.is_mana_awakened(), "Unlock All Abilities awakens mana")
	_expect(
		progression.unlocked_ability_ids.size() == progression.ability_definitions.size(),
		"Unlock All Abilities unlocks every defined ability (%d/%d)" % [
			progression.unlocked_ability_ids.size(),
			progression.ability_definitions.size(),
		]
	)
	_expect(is_equal_approx(float(player_hud.call("get_mana_unlocked_ratio")), 1.0), "Unlock All expands HUD mana bar to 100%")

	# Vitals & Equipment
	skills_tab.set_player_hp_ratio(0.5, 1.0)
	_expect(is_equal_approx(player.hp, player.get_effective_max_hp() * 0.5), "Set HP 50% updates player.hp")
	skills_tab.set_player_mana_ratio(0.5)
	_expect(is_equal_approx(player.mana_2_amount, player.get_effective_max_mana() * 0.5), "Set Mana 50% updates player.mana_2_amount")
	skills_tab.set_player_hunger(90.0)
	skills_tab.set_player_sleepiness(95.0)
	_expect(is_equal_approx(player.hunger, 90.0) and is_equal_approx(player.sleep_need, 95.0), "Hunger & sleepiness setters update player")

	skills_tab.grant_starter_equipment()
	var inv := player.get_inventory()
	_expect(inv != null and inv.get_quantity(&"wooden_sword") >= 1 and inv.get_quantity(&"gold_coin") >= 50, "Grant Starter Gear adds equipment & gold")
	skills_tab.grant_all_equipment_items()
	_expect(inv != null and inv.get_quantity(&"focus_charm") >= 1 and inv.get_quantity(&"padded_tunic") >= 1, "Grant All Equipment adds catalog gear")


func _test_world_systems_tab(
	save_spot: SaveSpot,
	world_time: Node,
	mother_care: Node,
	debug_clock: Node
) -> void:
	_expect(save_spot.select_tab(SaveSpot.TAB_WORLD), "Select World & Systems tab")
	var world_tab := save_spot.get_tab_controller(SaveSpot.TAB_WORLD) as WorldSystemsTabScript
	_expect(world_tab != null, "TotemWorldSystemsTab controller exists")

	world_tab.set_hour(22.0)
	_expect(int(world_time.call("get_hour")) == 22, "WorldTime jumped to 22:00")
	_expect(bool(mother_care.call("is_curfew_active")), "22:00 activates MotherCare curfew")

	world_tab.set_hour(23.5)
	_expect(int(world_time.call("get_hour")) == 23 and int(world_time.call("get_minute")) == 30, "WorldTime jumped to 23:30")

	var day_before := int(world_time.get("day"))
	world_tab.advance_days(1)
	_expect(int(world_time.get("day")) == day_before + 1, "+1 Day advances WorldTime day")

	world_tab.advance_hours(1.0)
	_expect(int(world_time.call("get_hour")) == 0, "+1 Hour wraps from 23:30 to 00:30")

	world_tab.set_clock_paused(false)
	_expect(bool(world_time.get("auto_advance")), "Resume Clock enables auto_advance")
	world_tab.set_clock_paused(true)
	_expect(not bool(world_time.get("auto_advance")), "Pause Clock disables auto_advance")

	# MotherCare anxiety & search controls
	world_tab.set_mom_anxiety(50.0)
	_expect(is_equal_approx(float(mother_care.call("get_anxiety")), 50.0), "MotherCare anxiety set to 50")
	world_tab.set_mom_anxiety(85.0)
	_expect(is_equal_approx(float(mother_care.call("get_anxiety")), 85.0), "MotherCare anxiety set to 85")
	_expect(bool(mother_care.get("is_searching")), "Setting anxiety to 85 triggers Mom search")

	world_tab.resolve_mom_search()
	_expect(not bool(mother_care.get("is_searching")), "Resolve Mom Search ends active search")

	world_tab.set_mom_anxiety(100.0)
	_expect(is_equal_approx(float(mother_care.call("get_anxiety")), 100.0), "MotherCare anxiety set to 100")

	mother_care.set("curfew_catch_count", 2)
	world_tab.reset_curfew_and_strikes()
	_expect(int(mother_care.get("curfew_catch_count")) == 0, "Reset Strikes clears curfew_catch_count")

	world_tab.set_mom_anxiety(0.0)
	_expect(is_equal_approx(float(mother_care.call("get_anxiety")), 0.0), "MotherCare anxiety reset to 0")

	# DebugClockHud toggle
	if debug_clock != null:
		world_tab.set_debug_clock_enabled(false)
		await process_frame
		_expect(not bool(debug_clock.get("visible")), "DebugClockHud toggle hides clock HUD")
		world_tab.set_debug_clock_enabled(true)
		await process_frame
		_expect(bool(debug_clock.get("visible")), "DebugClockHud toggle restores clock HUD")


func _test_clean_mode_gating(save_spot: SaveSpot, clean_mode: Node) -> void:
	save_spot.select_tab(SaveSpot.TAB_WORLD)
	_expect(save_spot.get_active_tab_id() == SaveSpot.TAB_WORLD, "Dev tab active before CleanMode toggle")

	clean_mode.call("set_clean_mode", true, false)
	await process_frame
	await process_frame

	_expect(save_spot.visible, "CleanMode keeps SaveSpot node visible")
	_expect(not save_spot.is_dev_tools_enabled(), "CleanMode disables dev tools on SaveSpot")
	_expect(save_spot.get_visible_tab_ids() == [SaveSpot.TAB_SAVE], "CleanMode exposes ONLY Save / Load tab")
	_expect(save_spot.get_active_tab_id() == SaveSpot.TAB_SAVE, "CleanMode forces open modal back to Save / Load tab")
	_expect(not save_spot.select_tab(SaveSpot.TAB_SKILLS), "CleanMode rejects switching to dev tabs")
	_expect(
		not (save_spot.get_node("SpawnPoint") as CanvasItem).visible
		and not (save_spot.get_node("SpawnLink") as CanvasItem).visible,
		"CleanMode hides SaveSpot dev stage markers"
	)

	var clean_shell := save_spot.get_menu_shell()
	_expect(
		clean_shell != null and root.get_visible_rect().encloses(clean_shell.get_global_rect()),
		"CleanMode Save Shrine modal fits inside 754x496 viewport"
	)

	clean_mode.call("set_clean_mode", false, false)
	await process_frame
	_expect(save_spot.is_dev_tools_enabled(), "Disabling CleanMode restores dev tools on SaveSpot")
	_expect(save_spot.get_visible_tab_ids().size() == 6, "Disabling CleanMode restores all 6 tabs")


func _test_scenes_and_animations_tab(save_spot: SaveSpot, player: Player, scene_loader: Node) -> void:
	_expect(save_spot.select_tab(SaveSpot.TAB_SCENES), "Select Scenes & Animations tab")
	var scenes_tab := save_spot.get_tab_controller(SaveSpot.TAB_SCENES) as ScenesAnimTabScript
	_expect(scenes_tab != null, "TotemScenesAnimTab controller exists")

	var anim_names := scenes_tab.get_player_animation_names()
	_expect(anim_names.size() >= 10, "Animation tester lists Player animations (got %d)" % anim_names.size())

	for anim_name: StringName in [&"walk", &"attack_1", &"cast_rock", &"sit", &"idle"]:
		_expect(scenes_tab.play_player_animation(anim_name), "Play player animation '%s' safely" % String(anim_name))
		_expect(player.animation_player.current_animation == anim_name, "Player AnimationPlayer switched to '%s'" % String(anim_name))

	# Test live Scene Warper via SceneLoader from realtest1 -> realtest2
	var warped := scenes_tab.warp_to_scene(REALTEST2_SCENE, &"from_realtest1", true)
	_expect(warped, "Scene Warper initiates transition to realtest2")
	for _step in range(8):
		await process_frame
		if current_scene != null and current_scene.scene_file_path == REALTEST2_SCENE:
			break
	await physics_frame
	await process_frame
	_expect(
		current_scene != null and current_scene.scene_file_path == REALTEST2_SCENE,
		"Scene Warper loaded realtest2.tscn cleanly"
	)
	_expect(not bool(scene_loader.call("is_scene_transition_in_progress")), "SceneLoader finished transition cleanly")
	var east_save_spot := current_scene.get_node_or_null("SaveSpot") as SaveSpot if current_scene != null else null
	_expect(east_save_spot != null and east_save_spot.visible, "realtest2 also hosts unified SaveSpot")


func _load_scene_direct(scene_path: String) -> Node:
	if current_scene != null:
		current_scene.free()
		current_scene = null
		await process_frame
	var packed := load(scene_path) as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	current_scene = inst
	await physics_frame
	await process_frame
	await process_frame
	return inst


func _settle_player_at_spot(player: Player, spot: Node2D) -> void:
	player.global_position = Vector2(spot.global_position.x, 381.0)
	player.velocity = Vector2.ZERO
	for _i in range(30):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			break


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		push_error("UNIFIED DEV TOTEM TEST FAILURE: " + message)


func _finish() -> void:
	if _failures.is_empty():
		print("UNIFIED_DEV_TOTEM_RUNTIME_OK")
		quit(0)
	else:
		print("UNIFIED_DEV_TOTEM_RUNTIME_FAILED (%d): %s" % [_failures.size(), "; ".join(_failures)])
		quit(1)
