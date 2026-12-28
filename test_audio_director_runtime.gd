extends SceneTree

const SETTINGS_SCRIPT := preload("res://scripts/systems/game_settings.gd")
const TITLE_SCENE_PATH := "res://scenes/levels/title_screen.tscn"
const DAMAGE_AREA_SCRIPT_PATH := "res://player/scripts/damage_area.gd"
const MONSTER_BELL_SCRIPT_PATH := "res://scripts/instances/monster_bell.gd"
const TEST_SETTINGS_PATH := "user://test_audio_director_runtime.cfg"

var failures: Array[String] = []
var completed_sections: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	await process_frame
	await process_frame

	var audio := root.get_node_or_null("AudioDirector") as AudioDirectorSystem
	var settings := root.get_node_or_null("GameSettings") as GameSettingsSystem
	_expect(audio != null, "AudioDirector autoload is registered")
	_expect(settings != null, "GameSettings autoload is registered")
	if audio == null or settings == null:
		_finish()
		return

	# Snapshot user settings volumes so test never alters local config.
	var orig_master := settings.get_master_volume()
	var orig_music := settings.get_music_volume()
	var orig_ambience := settings.get_ambience_volume()
	var orig_sfx := settings.get_sfx_volume()

	settings.set_master_volume(1.0, false)
	settings.set_music_volume(1.0, false)
	settings.set_ambience_volume(1.0, false)
	settings.set_sfx_volume(1.0, false)

	await _test_bus_layout_and_routing()
	await _test_game_settings_multi_bus_persistence()
	await _test_options_ui_sliders_and_viewport_fit(settings)
	_test_catalog_and_track_assignments(audio)
	await _test_priority_music_stack_and_crossfade(audio)
	await _test_smart_ducking_and_ambience(audio, settings)
	await _test_missing_cue_safety_and_sfx_pooling(audio)
	await _test_signal_integrations(audio)

	# Restore clean state.
	audio.clear_music_layers(0.0)
	audio.set_pause_ducked(false, true)
	audio.set_dialogue_ducked(false, true)
	settings.set_master_volume(orig_master, false)
	settings.set_music_volume(orig_music, false)
	settings.set_ambience_volume(orig_ambience, false)
	settings.set_sfx_volume(orig_sfx, false)
	_remove_test_file()
	await process_frame

	_expect(completed_sections == 8, "All 8 AudioDirector test sections completed (got %d)" % completed_sections)
	_finish()


func _test_bus_layout_and_routing() -> void:
	for bus_name: StringName in [&"Master", &"Music", &"Ambience", &"SFX", &"UI"]:
		var idx := AudioServer.get_bus_index(bus_name)
		_expect(idx >= 0, "Audio bus exists: %s" % String(bus_name))
		if idx >= 0 and bus_name != &"Master":
			_expect(AudioServer.get_bus_send(idx) == &"Master", "Bus %s routes to Master" % String(bus_name))

	var master_idx := AudioServer.get_bus_index(&"Master")
	var has_limiter := false
	if master_idx >= 0:
		for i in range(AudioServer.get_bus_effect_count(master_idx)):
			if AudioServer.get_bus_effect(master_idx, i) is AudioEffectLimiter and AudioServer.is_bus_effect_enabled(master_idx, i):
				has_limiter = true
	_expect(has_limiter, "Master bus has an enabled AudioEffectLimiter")

	var music_idx := AudioServer.get_bus_index(&"Music")
	var has_music_lpf := false
	if music_idx >= 0:
		for i in range(AudioServer.get_bus_effect_count(music_idx)):
			if AudioServer.get_bus_effect(music_idx, i) is AudioEffectLowPassFilter:
				has_music_lpf = true
	_expect(has_music_lpf, "Music bus has an AudioEffectLowPassFilter")

	var ambience_idx := AudioServer.get_bus_index(&"Ambience")
	var has_ambience_lpf := false
	if ambience_idx >= 0:
		for i in range(AudioServer.get_bus_effect_count(ambience_idx)):
			if AudioServer.get_bus_effect(ambience_idx, i) is AudioEffectLowPassFilter:
				has_ambience_lpf = true
	_expect(has_ambience_lpf, "Ambience bus has an AudioEffectLowPassFilter")

	var birds := root.get_node_or_null("MorningBirds") as AudioStreamPlayer
	var crickets := root.get_node_or_null("NightCrickets") as AudioStreamPlayer
	_expect(birds != null and birds.bus == &"Ambience", "MorningBirds routes to Ambience bus")
	_expect(crickets != null and crickets.bus == &"Ambience", "NightCrickets routes to Ambience bus")

	# Verify dynamic SFX players route to SFX bus.
	var probe_root := Node2D.new()
	root.add_child(probe_root)

	LockedDoorCue.show(probe_root)
	var locked_audio := probe_root.get_node_or_null("LockedDoorCueAudio") as AudioStreamPlayer2D
	_expect(locked_audio != null and locked_audio.bus == &"SFX", "LockedDoorCueAudio routes to SFX bus")
	LockedDoorCue.clear(probe_root)

	var damage_area_script := load(DAMAGE_AREA_SCRIPT_PATH) as GDScript
	var monster_bell_script := load(MONSTER_BELL_SCRIPT_PATH) as GDScript
	var dmg_area := damage_area_script.new() as Node
	probe_root.add_child(dmg_area)
	var bell := monster_bell_script.new() as Node
	probe_root.add_child(bell)
	await process_frame
	var hit_audio := dmg_area.get("hit_audio_player") as AudioStreamPlayer2D
	_expect(hit_audio != null and hit_audio.bus == &"SFX", "Damage_Area hit audio routes to SFX bus")
	var bell_audio := bell.get_node_or_null("BellAudio") as AudioStreamPlayer2D
	_expect(bell_audio != null and bell_audio.bus == &"SFX", "MonsterBell BellAudio routes to SFX bus")

	probe_root.free()
	await process_frame
	completed_sections += 1


func _test_game_settings_multi_bus_persistence() -> void:
	_remove_test_file()

	var first := SETTINGS_SCRIPT.new() as GameSettingsSystem
	first.settings_path = TEST_SETTINGS_PATH
	root.add_child(first)

	var seen_signals: Dictionary = {}
	first.master_volume_changed.connect(func(v: float) -> void: seen_signals["master"] = v)
	first.music_volume_changed.connect(func(v: float) -> void: seen_signals["music"] = v)
	first.ambience_volume_changed.connect(func(v: float) -> void: seen_signals["ambience"] = v)
	first.sfx_volume_changed.connect(func(v: float) -> void: seen_signals["sfx"] = v)

	first.set_master_volume(0.75)
	first.set_music_volume(0.50)
	first.set_ambience_volume(0.40)
	first.set_sfx_volume(0.65)

	_expect(is_equal_approx(float(seen_signals.get("master", -1.0)), 0.75), "master_volume_changed emitted")
	_expect(is_equal_approx(float(seen_signals.get("music", -1.0)), 0.50), "music_volume_changed emitted")
	_expect(is_equal_approx(float(seen_signals.get("ambience", -1.0)), 0.40), "ambience_volume_changed emitted")
	_expect(is_equal_approx(float(seen_signals.get("sfx", -1.0)), 0.65), "sfx_volume_changed emitted")

	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Master")), linear_to_db(0.75)),
		"Master bus volume dB matches setting"
	)
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")), linear_to_db(0.50)),
		"Music bus volume dB matches setting"
	)
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Ambience")), linear_to_db(0.40)),
		"Ambience bus volume dB matches setting"
	)
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX")), linear_to_db(0.65)),
		"SFX bus volume dB matches setting"
	)
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"UI")), linear_to_db(0.65)),
		"UI bus volume dB tracks SFX volume setting"
	)

	first.free()

	var restored := SETTINGS_SCRIPT.new() as GameSettingsSystem
	restored.settings_path = TEST_SETTINGS_PATH
	root.add_child(restored)
	_expect(is_equal_approx(restored.get_master_volume(), 0.75), "master_volume persisted across reload")
	_expect(is_equal_approx(restored.get_music_volume(), 0.50), "music_volume persisted across reload")
	_expect(is_equal_approx(restored.get_ambience_volume(), 0.40), "ambience_volume persisted across reload")
	_expect(is_equal_approx(restored.get_sfx_volume(), 0.65), "sfx_volume persisted across reload")

	restored.set_music_volume(0.0, false)
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")), GameSettingsSystem.SILENT_DB),
		"Zero music volume applies SILENT_DB"
	)
	restored.free()

	# Restore live autoload volumes to 1.0 for subsequent tests.
	var live_settings := root.get_node("GameSettings") as GameSettingsSystem
	live_settings.set_master_volume(1.0, false)
	live_settings.set_music_volume(1.0, false)
	live_settings.set_ambience_volume(1.0, false)
	live_settings.set_sfx_volume(1.0, false)
	_remove_test_file()
	await process_frame
	completed_sections += 1


func _test_options_ui_sliders_and_viewport_fit(settings: GameSettingsSystem) -> void:
	# 1. PauseMenu Options General tab
	var pause_menu_packed := load("res://ui/pause/pause_menu.tscn") as PackedScene
	_expect(pause_menu_packed != null, "PauseMenu scene loads cleanly")
	if pause_menu_packed == null:
		return
	var menu := pause_menu_packed.instantiate() as PauseMenu
	root.add_child(menu)
	menu.show_menu()
	menu.show_options_page()
	await process_frame
	await process_frame

	_expect(menu.master_volume_slider != null, "PauseMenu has MasterVolumeSlider")
	_expect(menu.music_volume_slider != null, "PauseMenu has MusicVolumeSlider")
	_expect(menu.ambience_volume_slider != null, "PauseMenu has AmbienceVolumeSlider")
	_expect(menu.sfx_volume_slider != null, "PauseMenu has SfxVolumeSlider")

	var shell := menu.get_node("PauseRoot/Center/MenuShell") as Control
	_expect(
		root.get_visible_rect().encloses(shell.get_global_rect()),
		"PauseMenu with 4 audio sliders fits inside 754x496 viewport (rect=%s)" % shell.get_global_rect()
	)

	menu.music_volume_slider.value = 60.0
	menu.ambience_volume_slider.value = 45.0
	menu.sfx_volume_slider.value = 80.0
	_expect(is_equal_approx(settings.get_music_volume(), 0.60), "PauseMenu Music slider updates GameSettings")
	_expect(is_equal_approx(settings.get_ambience_volume(), 0.45), "PauseMenu Ambience slider updates GameSettings")
	_expect(is_equal_approx(settings.get_sfx_volume(), 0.80), "PauseMenu SFX slider updates GameSettings")

	menu.hide_menu()
	menu.free()
	await process_frame

	# 2. TitleScreen Options General tab
	var title_packed := load(TITLE_SCENE_PATH) as PackedScene
	_expect(title_packed != null, "TitleScreen scene loads cleanly")
	if title_packed == null:
		return
	var title := title_packed.instantiate() as Control
	root.add_child(title)
	await process_frame
	title.call("_show_options_menu")
	await process_frame
	await process_frame

	var title_options_panel := title.get_node("%OptionsMenu/OptionsCenter/OptionsPanel") as Control
	_expect(title.get_node_or_null("%MusicVolumeSlider") is HSlider, "TitleScreen has MusicVolumeSlider")
	_expect(title.get_node_or_null("%AmbienceVolumeSlider") is HSlider, "TitleScreen has AmbienceVolumeSlider")
	_expect(title.get_node_or_null("%SfxVolumeSlider") is HSlider, "TitleScreen has SfxVolumeSlider")
	_expect(
		root.get_visible_rect().encloses(title_options_panel.get_global_rect()),
		"TitleScreen Options with 4 audio sliders fits inside 754x496 viewport (rect=%s)" % title_options_panel.get_global_rect()
	)

	title.free()
	settings.set_music_volume(1.0, false)
	settings.set_ambience_volume(1.0, false)
	settings.set_sfx_volume(1.0, false)
	await process_frame
	completed_sections += 1


func _test_catalog_and_track_assignments(audio: AudioDirectorSystem) -> void:
	_expect(audio.catalog != null, "AudioDirector loads AudioCatalog resource")
	if audio.catalog == null:
		return

	for music_cue: StringName in [
		&"music.title",
		&"music.home_day",
		&"music.home_night",
		&"music.village_day",
		&"music.village_dusk",
		&"music.village_night",
		&"music.intro_walk",
		&"music.outskirts_day",
		&"music.outskirts_night",
		&"music.expedition_day",
		&"music.expedition_mid_day",
		&"music.expedition_night",
		&"music.expedition_deep",
		&"music.magic_class",
		&"music.curfew",
		&"music.mother_care_search",
		&"music.mother_care_chase",
		&"music.combat",
		&"music.combat_boss",
		&"music.game_over",
	]:
		_expect(audio.catalog.has_playable_cue(music_cue), "Catalog has playable stream for %s" % String(music_cue))

	_expect(audio.catalog.has_cue(&"music.cutscene_silence") and not audio.catalog.has_playable_cue(&"music.cutscene_silence"), "music.cutscene_silence is an intentional silence entry")
	_expect(audio.catalog.has_playable_cue(&"stinger.mana_awakening"), "Catalog has stinger.mana_awakening")
	_expect(audio.catalog.has_playable_cue(&"stinger.level_up"), "Catalog has stinger.level_up")
	_expect(audio.catalog.has_playable_cue(&"stinger.spell_book_discovered"), "Catalog has stinger.spell_book_discovered")
	_expect(audio.catalog.has_playable_cue(&"sfx.door_open"), "Catalog has sfx.door_open")
	_expect(audio.catalog.has_playable_cue(&"sfx.door_close"), "Catalog has sfx.door_close")
	_expect(audio.catalog.has_playable_cue(&"sfx.door_locked"), "Catalog has sfx.door_locked")

	# Documented drop-in empty slots exist cleanly without streams.
	for drop_in_cue: StringName in [&"ambience.weather_rain", &"sfx.combat_hit", &"sfx.spell_cast", &"ui.focus"]:
		_expect(audio.catalog.has_cue(drop_in_cue), "Catalog declares drop-in slot %s" % String(drop_in_cue))

	# Verify looping BGM tracks have native loop enabled in imported OGG resources.
	for looping_cue_id: StringName in [
		&"music.title",
		&"music.home_day",
		&"music.home_night",
		&"music.village_day",
		&"music.village_night",
		&"music.intro_walk",
		&"music.outskirts_day",
		&"music.outskirts_night",
		&"music.expedition_day",
		&"music.expedition_mid_day",
		&"music.expedition_night",
		&"music.expedition_deep",
		&"music.magic_class",
		&"music.curfew",
		&"music.mother_care_search",
		&"music.mother_care_chase",
		&"music.combat",
		&"music.combat_boss",
	]:
		var cue := audio.catalog.get_cue(looping_cue_id)
		var ogg := cue.stream as AudioStreamOggVorbis if cue != null else null
		_expect(cue != null and cue.loop, "Catalog marks %s as looping" % String(looping_cue_id))
		_expect(ogg != null and ogg.loop, "Imported OGG stream for %s has native loop=true" % String(looping_cue_id))

	var fanfare_cue := audio.catalog.get_cue(&"stinger.mana_awakening")
	var fanfare_ogg := fanfare_cue.stream as AudioStreamOggVorbis if fanfare_cue != null else null
	_expect(fanfare_ogg != null and not fanfare_ogg.loop, "Victory Fanfare stinger remains non-looping")

	# Verify Shadow Protocol is completely removed from the active catalog mix.
	for cue_id: StringName in audio.catalog.get_all_cue_ids():
		var entry := audio.catalog.get_cue(cue_id)
		var stream_path := entry.stream.resource_path if (entry != null and entry.stream != null) else ""
		_expect(
			not stream_path.contains("Shadow Protocol"),
			"Shadow Protocol is excluded from catalog cue %s" % String(cue_id)
		)

	var search_cue := audio.catalog.get_cue(&"music.mother_care_search")
	_expect(
		search_cue != null and search_cue.stream != null and search_cue.stream.resource_path.ends_with("Fractured Obsession.ogg"),
		"music.mother_care_search uses Fractured Obsession.ogg instead of Shadow Protocol"
	)

	# Verify Midnight Syndicate belongs to intro walk, while village night uses a fantasy night theme.
	var intro_walk_cue := audio.catalog.get_cue(&"music.intro_walk")
	var village_night_cue := audio.catalog.get_cue(&"music.village_night")
	_expect(
		intro_walk_cue != null and intro_walk_cue.stream != null and intro_walk_cue.stream.resource_path.ends_with("Midnight Syndicate.ogg"),
		"music.intro_walk uses Midnight Syndicate.ogg"
	)
	_expect(
		village_night_cue != null and village_night_cue.stream != null and village_night_cue.stream.resource_path.ends_with("Forgotten Realities.ogg"),
		"music.village_night uses Forgotten Realities.ogg instead of Midnight Syndicate"
	)

	# Verify consistent scene/time/weather cue routing (steady daytime vs nighttime per scene).
	_expect(audio.resolve_scene_music_cue("res://scenes/levels/title_screen.tscn") == &"music.title", "Title scene maps to music.title")
	_expect(audio.resolve_scene_music_cue("res://scenes/levels/start_game_intro.tscn") == &"music.cutscene_silence", "Phone intro scene maps to cutscene silence")
	_expect(audio.resolve_scene_music_cue("res://scenes/levels/intro_walk_interlude.tscn") == &"music.intro_walk", "Intro walk interlude maps to music.intro_walk")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realhometest.tscn", &"dawn") == &"music.home_day", "Home dawn stays on music.home_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realhometest.tscn", &"day") == &"music.home_day", "Home day maps to music.home_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realhometest.tscn", &"dusk") == &"music.home_day", "Home dusk stays on music.home_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realhometest.tscn", &"night") == &"music.home_night", "Home night maps to music.home_night")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realtest1.tscn", &"dawn", &"") == &"music.village_day", "Village dawn stays consistently on music.village_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realtest1.tscn", &"day", &"") == &"music.village_day", "Village day maps to music.village_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realtest1.tscn", &"dusk", &"") == &"music.village_day", "Village dusk stays consistently on music.village_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realtest1.tscn", &"night", &"") == &"music.village_night", "Village clear night maps to music.village_night")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/realtest1.tscn", &"night", &"weather/rain-1to1") == &"music.outskirts_night", "Village rainy night pairs with Forgotten Realities")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/path_to_jungle.tscn", &"day") == &"music.outskirts_day", "Path to jungle day maps to music.outskirts_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/path_to_jungle.tscn", &"dusk") == &"music.outskirts_day", "Path to jungle dusk stays on music.outskirts_day")
	_expect(audio.resolve_scene_music_cue("res://scenes/testscenes/path_to_jungle.tscn", &"night") == &"music.outskirts_night", "Path to jungle night maps to music.outskirts_night")

	# Deliberate expedition (after path_to_jungle) depth-based music progression.
	var exp_path := "res://scenes/levels/procedural_expedition.tscn"
	_expect(audio.resolve_scene_music_cue(exp_path, &"day", &"", 1) == &"music.expedition_day", "Expedition Depth 1 day plays music.expedition_day (Reborn Echoes)")
	_expect(audio.resolve_scene_music_cue(exp_path, &"day", &"", 2) == &"music.expedition_mid_day", "Expedition Depth 2 day plays music.expedition_mid_day (Reborn Horizon)")
	_expect(audio.resolve_scene_music_cue(exp_path, &"night", &"", 1) == &"music.expedition_night", "Expedition Depth 1 night plays music.expedition_night (Forgotten Realities)")
	_expect(audio.resolve_scene_music_cue(exp_path, &"day", &"", 3) == &"music.expedition_deep", "Expedition Depth 3+ plays music.expedition_deep (Fractured Obsession)")
	_expect(audio.resolve_scene_music_cue(exp_path, &"night", &"", 4) == &"music.expedition_deep", "Expedition Depth 4 night plays music.expedition_deep")

	completed_sections += 1


func _test_priority_music_stack_and_crossfade(audio: AudioDirectorSystem) -> void:
	audio.clear_music_layers(0.0)
	_expect(audio.get_active_music_layer() == &"", "Cleared stack has empty active layer")

	audio.push_music_layer(AudioDirectorSystem.LAYER_TITLE, &"music.title", -1, 0.0)
	var state_title := audio.get_deck_state()
	var first_deck := int(state_title["active_deck_index"])
	_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_TITLE, "Title layer active")
	_expect(audio.get_active_music_cue() == &"music.title", "Title cue active")
	_expect(
		bool(state_title["deck_a_playing"]) or bool(state_title["deck_b_playing"]),
		"Active deck starts playing title theme"
	)

	# Push higher-priority exploration layer with crossfade -> alternates deck!
	audio.push_music_layer(AudioDirectorSystem.LAYER_SCENE_EXPLORATION, &"music.village_day", -1, 0.25)
	var state_crossfade := audio.get_deck_state()
	_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Exploration overrides title")
	_expect(int(state_crossfade["active_deck_index"]) != first_deck, "Dual-deck crossfade alternates active deck")
	_expect(bool(state_crossfade["crossfade_active"]), "Crossfade tween is running")

	await create_timer(0.32).timeout
	var state_after_fade := audio.get_deck_state()
	_expect(not bool(state_after_fade["crossfade_active"]), "Crossfade completes cleanly")

	# Climb full priority stack: curfew < activity_minigame < mother_care_chase < combat < cutscene.
	audio.push_music_layer(AudioDirectorSystem.LAYER_CURFEW, &"music.curfew", -1, 0.0)
	_expect(audio.get_active_music_cue() == &"music.curfew", "Curfew overrides exploration")

	audio.push_music_layer(AudioDirectorSystem.LAYER_ACTIVITY_MINIGAME, &"music.magic_class", -1, 0.0)
	_expect(audio.get_active_music_cue() == &"music.magic_class", "Activity minigame overrides curfew")

	audio.push_music_layer(AudioDirectorSystem.LAYER_MOTHER_CARE_CHASE, &"music.mother_care_chase", -1, 0.0)
	_expect(audio.get_active_music_cue() == &"music.mother_care_chase", "Mother care chase overrides activity")

	audio.push_music_layer(AudioDirectorSystem.LAYER_COMBAT, &"music.combat", -1, 0.0)
	_expect(audio.get_active_music_cue() == &"music.combat", "Combat overrides mother care chase")

	# Lower-priority push must NOT steal top slot.
	audio.push_music_layer(AudioDirectorSystem.LAYER_SCENE_EXPLORATION, &"music.home_day", -1, 0.0)
	_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_COMBAT, "Lower-priority update does not override Combat")

	audio.push_music_layer(AudioDirectorSystem.LAYER_CUTSCENE, &"music.cutscene_silence", -1, 0.0)
	_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_CUTSCENE, "Cutscene overrides combat")
	var silent_state := audio.get_deck_state()
	_expect(
		not bool(silent_state["deck_a_playing"]) and not bool(silent_state["deck_b_playing"]),
		"Cutscene silence stops active decks cleanly"
	)

	# Unwind stack and verify seamless restoration at every step.
	audio.pop_music_layer(AudioDirectorSystem.LAYER_CUTSCENE, 0.0)
	_expect(audio.get_active_music_cue() == &"music.combat", "Popping cutscene restores combat")
	audio.pop_music_layer(AudioDirectorSystem.LAYER_COMBAT, 0.0)
	_expect(audio.get_active_music_cue() == &"music.mother_care_chase", "Popping combat restores mother care chase")
	audio.pop_music_layer(AudioDirectorSystem.LAYER_MOTHER_CARE_CHASE, 0.0)
	_expect(audio.get_active_music_cue() == &"music.magic_class", "Popping chase restores magic class")
	audio.pop_music_layer(AudioDirectorSystem.LAYER_ACTIVITY_MINIGAME, 0.0)
	_expect(audio.get_active_music_cue() == &"music.curfew", "Popping activity restores curfew")
	audio.pop_music_layer(AudioDirectorSystem.LAYER_CURFEW, 0.0)
	_expect(audio.get_active_music_cue() == &"music.home_day", "Popping curfew restores updated exploration cue")

	completed_sections += 1


func _test_smart_ducking_and_ambience(audio: AudioDirectorSystem, settings: GameSettingsSystem) -> void:
	var music_bus := AudioServer.get_bus_index(&"Music")
	var ambience_bus := AudioServer.get_bus_index(&"Ambience")
	settings.set_music_volume(1.0, false)
	settings.set_ambience_volume(1.0, false)
	audio.set_pause_ducked(false, true)
	audio.set_dialogue_ducked(false, true)

	_expect(not audio.is_music_ducked(), "Music starts unducked")
	_expect(not AudioServer.is_bus_effect_enabled(music_bus, 0), "Music low-pass filter disabled at rest")

	# 1. Dialogue ducking + low-pass muffle
	audio.set_dialogue_ducked(true, true)
	_expect(audio.is_music_ducked(), "Dialogue marks music ducked")
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(music_bus), AudioDirectorSystem.MUSIC_DUCK_DB),
		"Dialogue ducks Music bus by %.1f dB" % AudioDirectorSystem.MUSIC_DUCK_DB
	)
	_expect(AudioServer.is_bus_effect_enabled(music_bus, 0), "Dialogue enables Music low-pass filter")
	var music_lpf := AudioServer.get_bus_effect(music_bus, 0) as AudioEffectLowPassFilter
	_expect(music_lpf != null and music_lpf.cutoff_hz <= 1500.0, "Music low-pass cutoff muffles highs during dialogue")

	# Verify user Music slider combines cleanly with active duck!
	settings.set_music_volume(0.5, false)
	_expect(
		is_equal_approx(
			AudioServer.get_bus_volume_db(music_bus),
			linear_to_db(0.5) + AudioDirectorSystem.MUSIC_DUCK_DB
		),
		"User Music volume combines additively with active duck dB"
	)
	settings.set_music_volume(1.0, false)
	audio.set_dialogue_ducked(false, true)
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), 0.0), "Ending dialogue restores Music bus to 0 dB")
	_expect(not AudioServer.is_bus_effect_enabled(music_bus, 0), "Ending dialogue disables Music low-pass filter")

	# 2. PauseSystem manual pause ducks Music; hit-stop does NOT!
	var pause_system := root.get_node("PauseSystem")
	var hit_source := Node.new()
	root.add_child(hit_source)
	var hit_ok := bool(pause_system.call("request_hit_stop", 0.05, hit_source))
	await process_frame
	_expect(hit_ok, "Hit-stop activates for testing")
	_expect(not audio.is_music_ducked(), "Brief combat hit-stop does NOT duck or muffle Music")
	pause_system.call("cancel_hit_stop")
	hit_source.queue_free()
	await process_frame

	pause_system.set_paused(true, false)
	await create_timer(0.28).timeout
	_expect(audio.is_music_ducked(), "Manual pause ducks Music")
	_expect(AudioServer.get_bus_volume_db(music_bus) <= -5.5, "Manual pause lowers Music bus dB")
	_expect(AudioServer.is_bus_effect_enabled(music_bus, 0), "Manual pause engages Music low-pass filter")
	pause_system.set_paused(false, false)
	await create_timer(0.38).timeout
	_expect(not audio.is_music_ducked(), "Unpausing releases Music duck")
	_expect(not AudioServer.is_bus_effect_enabled(music_bus, 0), "Unpausing disables Music low-pass filter")

	# 3. Indoor vs Outdoor Ambience ducking
	audio.apply_scene_context("res://scenes/testscenes/realhometest.tscn", true)
	_expect(audio.is_indoors(), "realhometest classified as indoors")
	_expect(
		is_equal_approx(AudioServer.get_bus_volume_db(ambience_bus), AudioDirectorSystem.INDOOR_AMBIENCE_DUCK_DB),
		"Indoor scene ducks Ambience bus subtly"
	)
	_expect(AudioServer.is_bus_effect_enabled(ambience_bus, 0), "Indoor scene engages subtle Ambience low-pass")

	audio.apply_scene_context("res://scenes/testscenes/realtest1.tscn", true)
	_expect(not audio.is_indoors(), "realtest1 classified as outdoors")
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(ambience_bus), 0.0), "Outdoor scene restores Ambience bus to 0 dB")
	_expect(not AudioServer.is_bus_effect_enabled(ambience_bus, 0), "Outdoor scene disables Ambience low-pass")

	# 4. Celebratory stinger ducks music decks without ducking the stinger itself
	audio.reset_cooldowns()
	var stinger_started := audio.play_stinger(&"stinger.level_up", -8.0)
	await create_timer(0.16).timeout
	var stinger_state := audio.get_deck_state()
	_expect(stinger_started, "Celebratory stinger plays cleanly")
	_expect(bool(stinger_state["stinger_active"]), "Stinger reports active state")
	_expect(float(stinger_state["stinger_duck_db"]) <= -6.0, "Stinger ducks background music decks")

	completed_sections += 1


func _test_missing_cue_safety_and_sfx_pooling(audio: AudioDirectorSystem) -> void:
	audio.reset_cooldowns()

	# Missing and empty-stream drop-in cues fail silently with null/false and zero errors.
	_expect(audio.play_sfx(&"sfx.does_not_exist") == null, "Unknown SFX cue returns null safely")
	_expect(audio.play_sfx(&"sfx.combat_hit") == null, "Empty drop-in SFX slot returns null safely")
	_expect(audio.play_sfx_2d(&"sfx.does_not_exist", Vector2(10, 20)) == null, "Unknown 2D SFX returns null safely")
	_expect(audio.play_ui(&"ui.focus") == null, "Empty drop-in UI slot returns null safely")
	_expect(not audio.play_stinger(&"stinger.does_not_exist"), "Unknown stinger returns false safely")

	# Playable SFX cue with pitch jitter and cooldown anti-spam protection.
	var p1 := audio.play_sfx(&"sfx.door_open", 0.05, -1.0)
	_expect(p1 != null and p1.playing, "Playable sfx.door_open plays via SFX pool")
	_expect(p1 != null and p1.bus == &"SFX", "Pooled SFX player uses SFX bus")
	_expect(p1 != null and p1.pitch_scale >= 0.949 and p1.pitch_scale <= 1.051, "SFX pitch stays within jitter bounds")

	var spam := audio.play_sfx(&"sfx.door_open", 0.05)
	_expect(spam == null, "Immediate repeat within cooldown is suppressed by anti-spam protection")

	# 2D positional SFX pool.
	audio.reset_cooldowns()
	var p2d := audio.play_sfx_2d(&"sfx.door_close", Vector2(240.0, -32.0), 0.04)
	_expect(p2d != null and p2d.playing, "Playable sfx.door_close plays via 2D SFX pool")
	_expect(p2d != null and p2d.bus == &"SFX", "Pooled 2D SFX player uses SFX bus")
	_expect(p2d != null and p2d.global_position.is_equal_approx(Vector2(240.0, -32.0)), "2D SFX player moves to world position")

	# Voice stealing stress test: fire 16 cues across a 12-player pool.
	for i in range(16):
		audio.reset_cooldowns()
		var player := audio.play_sfx(&"sfx.door_open", 0.06)
		_expect(player != null, "Pooled SFX voice stealing returns valid player on burst %d" % i)
	var stats := audio.get_sfx_pool_stats()
	_expect(int(stats["sfx_pool_size"]) == AudioDirectorSystem.SFX_POOL_SIZE, "SFX pool size stays strictly bounded")

	await process_frame
	completed_sections += 1


func _test_signal_integrations(audio: AudioDirectorSystem) -> void:
	audio.clear_music_layers(0.0)
	audio.apply_scene_context("res://scenes/testscenes/realtest1.tscn", true)
	_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Exploration baseline active")

	# MotherCareSystem curfew & search signals update priority stack automatically.
	var mother_care := root.get_node_or_null("MotherCareSystem")
	if mother_care != null:
		mother_care.emit_signal(&"curfew_state_changed", true, {})
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_CURFEW, "MotherCareSystem curfew signal pushes curfew layer")
		_expect(audio.get_active_music_cue() == &"music.curfew", "Curfew signal plays music.curfew")

		mother_care.emit_signal(&"mom_search_requested", "res://scenes/testscenes/realtest1.tscn", 80.0)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_MOTHER_CARE_CHASE, "Mom search signal pushes chase/search layer")
		_expect(audio.get_active_music_cue() == &"music.mother_care_search", "Mom search plays music.mother_care_search")

		mother_care.emit_signal(&"player_hide_state_changed", false, true, Vector2.ZERO)
		_expect(audio.get_active_music_cue() == &"music.mother_care_chase", "Being spotted escalates to music.mother_care_chase")

		mother_care.emit_signal(&"mom_search_resolved", &"returned_home", 0.0)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_CURFEW, "Resolving search returns to curfew layer")

		mother_care.emit_signal(&"curfew_state_changed", false, {})
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Ending curfew restores exploration layer")

	# DamageEvents deliberate combat & expedition checks:
	# - Safe village yard (realtest1) does NOT remix exploration music on monster skirmishes.
	# - Inside procedural_expedition, MotherCareSystem signals NEVER hijack expedition music.
	# - Outside safe village (path_to_jungle / procedural_expedition), swatting a single stray mob
	#   keeps exploration flowing; combat music engages deliberately for multi-enemy packs,
	#   sustained duels (3+ hits), bosses, or combat-arena setpieces — never for NPCs or dummy.
	var damage_events := root.get_node_or_null("DamageEvents")
	if damage_events != null:
		var dummy := Node2D.new()
		dummy.add_to_group(&"training_dummy")
		var player_stub := Node2D.new()
		player_stub.add_to_group(&"player")
		player_stub.position = Vector2(100.0, 0.0)
		var npc_stub := Node2D.new()
		npc_stub.add_to_group(&"npc")
		var monster_a := Node2D.new()
		monster_a.add_to_group(&"monster")
		monster_a.position = Vector2(180.0, 0.0)
		var monster_b := Node2D.new()
		monster_b.add_to_group(&"monster")
		monster_b.position = Vector2(260.0, 0.0)
		var boss_stub := Node2D.new()
		boss_stub.add_to_group(&"monster")
		boss_stub.add_to_group(&"boss")
		boss_stub.position = Vector2(220.0, 0.0)
		root.add_child(dummy)
		root.add_child(player_stub)
		root.add_child(npc_stub)
		root.add_child(monster_a)

		damage_events.emit_damage_dealt(10.0, player_stub, dummy)
		_expect(audio.get_active_music_layer() != AudioDirectorSystem.LAYER_COMBAT, "Hitting practice dummy does NOT trigger battle music")

		damage_events.emit_damage_dealt(15.0, player_stub, monster_a)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Monster skirmish in safe realtest1 does NOT remix village music into battle music")

		# Switch to procedural expedition (beyond path_to_jungle).
		var world_time_ref := root.get_node_or_null("WorldTime")
		var saved_day := int(world_time_ref.get("day")) if world_time_ref != null else 0
		var saved_hour := float(world_time_ref.get("time_of_day_hours")) if world_time_ref != null else 10.0
		if world_time_ref != null:
			world_time_ref.call("set_time", 0, 12.0)

		audio.apply_scene_context("res://scenes/levels/procedural_expedition.tscn", true)
		audio.set_expedition_context(1, &"full_expedition", true)
		_expect(audio.is_in_expedition(), "AudioDirector recognizes procedural_expedition as expedition scene")
		_expect(audio.get_active_music_cue() == &"music.expedition_day", "Expedition Depth 1 daytime plays music.expedition_day")

		# MotherCare signals must NEVER hijack expedition music (Mom cannot enter expeditions).
		if mother_care != null:
			mother_care.emit_signal(&"curfew_state_changed", true, {})
			mother_care.emit_signal(&"mom_search_requested", "res://scenes/levels/procedural_expedition.tscn", 95.0)
			mother_care.emit_signal(&"anxiety_tier_changed", &"searching", &"worried", 95.0)
			_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "MotherCare search/curfew signals do NOT hijack expedition music")
			_expect(audio.get_active_music_cue() == &"music.expedition_day", "Expedition music stays consistent despite MotherCare signals")

		# Descending deeper smoothly advances expedition music by depth.
		audio.set_expedition_context(2, &"full_expedition", true)
		_expect(audio.get_active_music_cue() == &"music.expedition_mid_day", "Expedition Depth 2 advances to music.expedition_mid_day")
		audio.set_expedition_context(3, &"full_expedition", true)
		_expect(audio.get_active_music_cue() == &"music.expedition_deep", "Expedition Depth 3 advances to music.expedition_deep")

		# Deliberate fighting checks inside expedition:
		# 1. Background NPC hit never triggers battle music.
		damage_events.emit_damage_dealt(15.0, npc_stub, monster_a)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Background NPC-vs-monster hit does NOT hijack player music")

		# 2. A single stray hit against 1 lone monster keeps expedition exploration music steady.
		audio.reset_cooldowns()
		damage_events.emit_damage_dealt(10.0, player_stub, monster_a)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Single stray hit on 1 lone mob does NOT abruptly switch to battle music")

		# 3. Sustained 3-hit duel against a living monster deliberately engages combat music.
		damage_events.emit_damage_dealt(10.0, player_stub, monster_a)
		damage_events.emit_damage_dealt(10.0, player_stub, monster_a)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_COMBAT, "Sustained 3-hit duel deliberately triggers combat music")
		_expect(audio.get_active_music_cue() == &"music.combat", "Deliberate fight plays music.combat (Trial by Steel)")

		audio.clear_combat_music(0.0)
		audio.reset_cooldowns()
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_SCENE_EXPLORATION, "Clearing combat music restores expedition layer")

		# 4. Engaging a pack of 2+ live monsters immediately triggers deliberate combat music.
		root.add_child(monster_b)
		damage_events.emit_damage_dealt(10.0, player_stub, monster_a)
		_expect(audio.get_active_music_layer() == AudioDirectorSystem.LAYER_COMBAT, "Fighting a pack of 2+ live monsters triggers combat music")
		audio.clear_combat_music(0.0)
		audio.reset_cooldowns()

		# 5. Boss engagement triggers music.combat_boss.
		root.add_child(boss_stub)
		damage_events.emit_damage_dealt(10.0, player_stub, boss_stub)
		_expect(audio.get_active_music_cue() == &"music.combat_boss", "Boss monster fight triggers music.combat_boss")
		audio.clear_combat_music(0.0)

		# Returning to path_to_jungle clears expedition mode cleanly.
		audio.apply_scene_context("res://scenes/testscenes/path_to_jungle.tscn", true)
		_expect(not audio.is_in_expedition(), "Leaving expedition clears expedition mode")
		_expect(audio.get_active_music_cue() == &"music.outskirts_day", "Returning to path_to_jungle plays music.outskirts_day")

		if world_time_ref != null:
			world_time_ref.call("set_time", saved_day, saved_hour)

		dummy.queue_free()
		player_stub.queue_free()
		npc_stub.queue_free()
		monster_a.queue_free()
		monster_b.queue_free()
		boss_stub.queue_free()

	# Verify FirstCombatTutorial never plays a special dummy song outside Dad's training hours (07:40-09:30).
	var world_time := root.get_node_or_null("WorldTime")
	var saves := root.get_node_or_null("SaveSystem")
	var tutorial_packed := load("res://scenes/instances/first_combat_tutorial.tscn") as PackedScene
	if world_time != null and saves != null and tutorial_packed != null:
		var prev_day := int(world_time.get("day"))
		var prev_hour := float(world_time.get("time_of_day_hours"))
		var prev_phase = saves.get_value(&"first_combat_tutorial_phase", &"")
		var dummy_node := load("res://scenes/instances/practice_dummy.tscn").instantiate() as Node2D
		var tut_container := Node2D.new()
		tut_container.add_child(dummy_node)
		var tutorial := tutorial_packed.instantiate() as Node2D
		tutorial.set("dummy_path", NodePath("../" + String(dummy_node.name)))
		tut_container.add_child(tutorial)
		saves.set_value(&"first_combat_tutorial_phase", &"hit_dummy")
		world_time.call("set_time", 0, 14.0) # 14:00 — outside 07:40-09:30 training hours
		root.add_child(tut_container)
		await process_frame
		tutorial.call("_sync_tutorial_music_layer")
		_expect(not audio.has_music_layer(AudioDirectorSystem.LAYER_ACTIVITY_MINIGAME), "Dummy tutorial does NOT play a special song outside training hours (14:00)")

		world_time.call("set_time", 0, 8.0) # 08:00 — inside 07:40-09:30 training hours
		tutorial.call("_sync_tutorial_music_layer")
		_expect(audio.has_music_layer(AudioDirectorSystem.LAYER_ACTIVITY_MINIGAME), "Dummy tutorial plays training song during Dad's training hours (08:00)")

		world_time.call("set_time", 0, 11.0) # 11:00 — past training hours
		tutorial.call("_sync_tutorial_music_layer")
		_expect(not audio.has_music_layer(AudioDirectorSystem.LAYER_ACTIVITY_MINIGAME), "Dummy tutorial stops special song once outside training hours (11:00)")

		tut_container.free()
		saves.set_value(&"first_combat_tutorial_phase", prev_phase)
		world_time.call("set_time", prev_day, prev_hour)

	await process_frame
	completed_sections += 1


func _remove_test_file() -> void:
	var absolute_path := ProjectSettings.globalize_path(TEST_SETTINGS_PATH)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(absolute_path)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("AUDIO DIRECTOR TEST FAILURE: " + message)


func _finish() -> void:
	if failures.is_empty():
		print("AUDIO_DIRECTOR_RUNTIME_OK")
		quit(0)
		return
	print("AUDIO_DIRECTOR_RUNTIME_FAILED (%d)" % failures.size())
	quit(1)
