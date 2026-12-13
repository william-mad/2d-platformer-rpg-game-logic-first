extends SceneTree

## Runtime verification for the nightly WeatherSystem:
## - Random selection across the 6 nightly options:
##   nothing (""), snow, aurora-1to1, fireflies-1to1, storm-1to1, rain-1to1
## - Same weather persists throughout the entire night (including across midnight
##   from 18:00 Day N through 05:59 Day N+1) without rerolling or resetting overlay
## - Stable across outdoor scene crossings (realtest1 <-> path_to_jungle <-> realtest2)
## - Suppressed indoors (realhometest) and restored cleanly when returning outdoors
## - Persisted across SaveSystem save/load and compatible with manual overrides

const REALTEST1_SCENE := "res://scenes/testscenes/realtest1.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"
const REALTEST2_SCENE := "res://scenes/testscenes/realtest2.tscn"
const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"

const EXPECTED_POOL: Array[StringName] = [
	&"",
	&"weather/snow",
	&"weather/aurora-1to1",
	&"weather/fireflies-1to1",
	&"weather/storm-1to1",
	&"weather/rain-1to1",
]

var _failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var weather := root.get_node_or_null("/root/WeatherSystem") as WorldWeatherSystem
	var world_time := root.get_node_or_null("/root/WorldTime")
	var save_system := root.get_node_or_null("/root/SaveSystem")
	var scene_loader := root.get_node_or_null("/root/SceneLoader")

	_expect(weather != null, "WeatherSystem autoload is registered at /root/WeatherSystem")
	_expect(world_time != null, "WorldTime autoload is available")
	_expect(save_system != null, "SaveSystem autoload is available")
	if weather == null or world_time == null or save_system == null:
		_finish()
		return

	if scene_loader != null:
		scene_loader.use_threaded_loading = false
		scene_loader.show_loading_overlay = false

	_test_pool_and_distribution(weather)
	_test_night_index_math()
	await _test_same_night_stability_across_midnight(weather, world_time)
	await _test_scene_crossings_for_all_weather_types(weather, world_time)
	await _test_save_load_persistence(weather, world_time, save_system)
	await _test_manual_override_harmony(weather, world_time)

	weather.clear_manual_override()
	unload_current_scene()
	await _step_frames(2)
	SpriteNormalMapBinder._canvas_texture_cache.clear()

	_finish()


func _test_pool_and_distribution(weather: WorldWeatherSystem) -> void:
	_expect(
		weather.night_weather_pool == EXPECTED_POOL,
		"Default nightly pool matches the 6 requested options exactly (got %s)" % [str(weather.night_weather_pool)]
	)

	weather.set_world_seed(20261207, true)
	var counts: Dictionary = {}
	for option in EXPECTED_POOL:
		counts[option] = 0

	var all_valid := true
	for night_idx in range(120):
		var pick := weather.get_weather_for_night(night_idx)
		if not EXPECTED_POOL.has(pick):
			all_valid = false
		else:
			counts[pick] = int(counts[pick]) + 1
		# Re-querying the same night index must always return the exact same pick.
		if weather.get_weather_for_night(night_idx) != pick:
			_failures.append("Re-querying night %d changed weather" % night_idx)

	_expect(all_valid, "All 120 rolled nights stay strictly inside the 6-option nightly pool")
	for option in EXPECTED_POOL:
		var c := int(counts[option])
		_expect(
			c >= 8,
			"Nightly weather option '%s' appears with healthy frequency across 120 nights (got %d)" % [String(option), c]
		)


func _test_night_index_math() -> void:
	var day0_evening := WorldWeatherSystem.compute_night_index({
		"day": 0, "time_of_day_hours": 18.5, "total_hours": 18.5,
		"sunrise_hour": 6.0, "sunset_hour": 18.0, "is_daylight": false, "period": &"night",
	})
	var day0_late := WorldWeatherSystem.compute_night_index({
		"day": 0, "time_of_day_hours": 23.95, "total_hours": 23.95,
		"sunrise_hour": 6.0, "sunset_hour": 18.0, "is_daylight": false, "period": &"night",
	})
	var day1_post_midnight := WorldWeatherSystem.compute_night_index({
		"day": 1, "time_of_day_hours": 0.05, "total_hours": 24.05,
		"sunrise_hour": 6.0, "sunset_hour": 18.0, "is_daylight": false, "period": &"night",
	})
	var day1_pre_dawn := WorldWeatherSystem.compute_night_index({
		"day": 1, "time_of_day_hours": 5.9, "total_hours": 29.9,
		"sunrise_hour": 6.0, "sunset_hour": 18.0, "is_daylight": false, "period": &"night",
	})
	var day1_evening := WorldWeatherSystem.compute_night_index({
		"day": 1, "time_of_day_hours": 19.0, "total_hours": 43.0,
		"sunrise_hour": 6.0, "sunset_hour": 18.0, "is_daylight": false, "period": &"night",
	})
	var day2_early := WorldWeatherSystem.compute_night_index({
		"day": 2, "time_of_day_hours": 3.0, "total_hours": 51.0,
		"sunrise_hour": 6.0, "sunset_hour": 18.0, "is_daylight": false, "period": &"night",
	})

	_expect(
		day0_evening == 0 and day0_late == 0 and day1_post_midnight == 0 and day1_pre_dawn == 0,
		"Night 0 spans Day 0 18:30 through Day 1 05:54 continuously across midnight (%d, %d, %d, %d)" % [
			day0_evening, day0_late, day1_post_midnight, day1_pre_dawn
		]
	)
	_expect(
		day1_evening == 1 and day2_early == 1,
		"Night 1 spans Day 1 19:00 through Day 2 03:00 continuously across midnight (%d, %d)" % [
			day1_evening, day2_early
		]
	)


func _test_same_night_stability_across_midnight(weather: WorldWeatherSystem, world_time: Node) -> void:
	weather.set_world_seed(424242, true)
	# Ensure Night 0 has an active visible weather and Night 1 has a different weather
	# so we can assert both same-night lock and next-night transition cleanly.
	weather.set_night_weather(0, WorldWeatherSystem.WEATHER_SNOW)
	weather.set_night_weather(1, WorldWeatherSystem.WEATHER_AURORA)

	world_time.call("set_time", 0, 12.0)
	await _load_scene(REALTEST1_SCENE)

	_expect(not weather.is_night_active(), "12:00 Day 0 is not night")
	_expect(
		weather.get_active_weather() == &""
		and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == &"",
		"Daytime starts clear with no SceneWeatherOverlay on realtest1"
	)

	# Enter Night 0 at 18:30
	world_time.call("set_time", 0, 18.5)
	await _step_frames(3)
	var overlay_evening := current_scene.get_node_or_null(NodePath(SceneWeatherOverlay.OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	_expect(
		weather.is_night_active()
		and weather.get_active_night_index() == 0
		and weather.get_active_weather() == WorldWeatherSystem.WEATHER_SNOW
		and overlay_evening != null
		and overlay_evening.active_weather == WorldWeatherSystem.WEATHER_SNOW,
		"Night 0 (18:30) activates Night 0 snow overlay on realtest1"
	)
	var overlay_evening_id := overlay_evening.get_instance_id() if overlay_evening != null else 0

	# Cross midnight within Night 0: 23:45 Day 0 -> 00:15 Day 1 -> 04:30 Day 1
	for pair in [[0, 23.75], [1, 0.25], [1, 4.5]]:
		world_time.call("set_time", int(pair[0]), float(pair[1]))
		await _step_frames(3)
		var current_overlay := current_scene.get_node_or_null(NodePath(SceneWeatherOverlay.OVERLAY_NODE_NAME)) as SceneWeatherOverlay
		_expect(
			weather.is_night_active()
			and weather.get_active_night_index() == 0
			and weather.get_active_weather() == WorldWeatherSystem.WEATHER_SNOW
			and current_overlay != null
			and current_overlay.get_instance_id() == overlay_evening_id,
			"Day %d %.2fh remains Night 0 snow with the exact same overlay instance (no reroll/reset)" % [int(pair[0]), float(pair[1])]
		)

	# Sunrise on Day 1 (06:15) clears snow cleanly including SnowWorldBack aux layer
	world_time.call("set_time", 1, 6.25)
	await _step_frames(3)
	_expect(
		not weather.is_night_active()
		and weather.get_active_weather() == &""
		and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == &""
		and current_scene.get_node_or_null("SnowWorldBack") == null,
		"Dawn (Day 1 06:15) clears snow overlay and SnowWorldBack cleanly"
	)

	# Night 1 (Day 1 20:00) switches cleanly to Night 1 weather (aurora-1to1)
	world_time.call("set_time", 1, 20.0)
	await _step_frames(3)
	var overlay_night1 := current_scene.get_node_or_null(NodePath(SceneWeatherOverlay.OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	_expect(
		weather.is_night_active()
		and weather.get_active_night_index() == 1
		and weather.get_active_weather() == WorldWeatherSystem.WEATHER_AURORA
		and overlay_night1 != null
		and overlay_night1.active_weather == WorldWeatherSystem.WEATHER_AURORA
		and overlay_night1.layer == -100,
		"Night 1 (Day 1 20:00) applies Night 1 aurora-1to1 on sky layer -100"
	)


func _test_scene_crossings_for_all_weather_types(weather: WorldWeatherSystem, world_time: Node) -> void:
	world_time.call("set_time", 2, 22.0)

	for weather_id in EXPECTED_POOL:
		weather.set_night_weather(2, weather_id)
		var label := WorldWeatherSystem.get_weather_display_name(weather_id)

		# 1. Start in realtest1
		await _load_scene(REALTEST1_SCENE)
		_verify_outdoor_scene_weather(weather, current_scene, weather_id, "realtest1", label)

		# 2. Cross west to path_to_jungle
		await _load_scene(PATH_TO_JUNGLE_SCENE)
		_verify_outdoor_scene_weather(weather, current_scene, weather_id, "path_to_jungle", label)

		# 3. Cross east through realtest1 to realtest2
		await _load_scene(REALTEST2_SCENE)
		_verify_outdoor_scene_weather(weather, current_scene, weather_id, "realtest2", label)

		# 4. Enter indoor home scene -> weather suppressed indoors, night roll preserved
		await _load_scene(REALHOMETEST_SCENE)
		_expect(
			weather.get_active_night_index() == 2
			and weather.get_active_weather() == weather_id
			and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == &"",
			"[%s] Indoor realhometest hides weather overlay while keeping Night 2 weather locked" % label
		)

		# 5. Step back outdoors into realtest1 after midnight (Day 3 01:30, still Night 2!)
		world_time.call("set_time", 3, 1.5)
		await _load_scene(REALTEST1_SCENE)
		_verify_outdoor_scene_weather(weather, current_scene, weather_id, "realtest1 post-indoor+midnight", label)

		# Reset clock back to 22:00 Day 2 for next weather_id iteration
		world_time.call("set_time", 2, 22.0)


func _verify_outdoor_scene_weather(
	weather: WorldWeatherSystem,
	scene: Node,
	expected_weather: StringName,
	scene_label: String,
	weather_label: String
) -> void:
	_expect(
		weather.get_active_weather() == expected_weather,
		"[%s] WeatherSystem retains '%s' in %s" % [weather_label, String(expected_weather), scene_label]
	)
	var overlay := scene.get_node_or_null(NodePath(SceneWeatherOverlay.OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	if expected_weather == &"":
		_expect(
			overlay == null or overlay.active_weather == &"",
			"[%s] No weather overlay active in %s" % [weather_label, scene_label]
		)
		return

	_expect(
		overlay != null and overlay.active_weather == expected_weather and overlay.visible,
		"[%s] Active overlay renders '%s' in %s" % [weather_label, String(expected_weather), scene_label]
	)
	if overlay == null:
		return

	var active_mod := overlay.get_active_module()
	var mod_class := String(active_mod.get_script().get_global_name()) if active_mod != null and active_mod.get_script() != null else ""

	if expected_weather == WorldWeatherSystem.WEATHER_AURORA:
		_expect(
			overlay.layer == -100 and mod_class == "Aurora1To1WeatherModule",
			"[%s] Aurora renders on sky layer -100 with Aurora1To1WeatherModule in %s" % [weather_label, scene_label]
		)
	elif expected_weather == WorldWeatherSystem.WEATHER_FIREFLIES:
		_expect(
			overlay.layer == 1 and mod_class == "Fireflies1To1WeatherModule",
			"[%s] Fireflies render on layer 1 with Fireflies1To1WeatherModule in %s" % [weather_label, scene_label]
		)
	elif expected_weather == WorldWeatherSystem.WEATHER_RAIN:
		_expect(
			overlay.layer == 1
			and mod_class == "Rain1To1WeatherModule"
			and scene.get_node_or_null("RainWorldBack") != null,
			"[%s] Rain renders on layer 1 with Rain1To1WeatherModule + RainWorldBack in %s" % [weather_label, scene_label]
		)
	elif expected_weather == WorldWeatherSystem.WEATHER_STORM:
		_expect(
			overlay.layer == 1 and mod_class == "Storm1To1WeatherModule",
			"[%s] Storm renders on layer 1 with Storm1To1WeatherModule in %s" % [weather_label, scene_label]
		)
	elif expected_weather == WorldWeatherSystem.WEATHER_SNOW:
		_expect(
			overlay.layer == 1
			and active_mod == null
			and scene.get_node_or_null("SnowWorldBack") != null,
			"[%s] Snow renders on layer 1 with SnowWorldBack aux layer in %s" % [weather_label, scene_label]
		)


func _test_save_load_persistence(weather: WorldWeatherSystem, world_time: Node, save_system: Node) -> void:
	world_time.call("set_time", 4, 21.0)
	weather.set_world_seed(987654, true)
	weather.set_night_weather(4, WorldWeatherSystem.WEATHER_STORM)
	await _load_scene(REALTEST1_SCENE)

	var saved: Dictionary = bytes_to_var(var_to_bytes(save_system._build_save_data()))
	_expect(saved.has("weather_system"), "SaveSystem includes weather_system payload")

	# Scramble runtime state completely
	world_time.call("set_time", 0, 12.0)
	weather.set_world_seed(111111, true)
	weather.set_night_weather(4, WorldWeatherSystem.WEATHER_RAIN)
	await _step_frames(2)

	# Restore from save payload
	save_system._apply_system_save_data(save_system.WORLD_TIME_PATH, saved["world_time"])
	save_system._apply_system_save_data(save_system.WEATHER_SYSTEM_PATH, saved["weather_system"])
	await _step_frames(3)

	_expect(
		weather.world_weather_seed == 987654
		and weather.get_active_night_index() == 4
		and weather.get_active_weather() == WorldWeatherSystem.WEATHER_STORM
		and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == WorldWeatherSystem.WEATHER_STORM,
		"Save/load restores world_seed, Night 4 storm weather, and active SceneWeatherOverlay"
	)


func _test_manual_override_harmony(weather: WorldWeatherSystem, world_time: Node) -> void:
	# Daytime manual preview works and clears cleanly
	world_time.call("set_time", 5, 13.0)
	weather.set_night_weather(5, WorldWeatherSystem.WEATHER_FIREFLIES)
	await _load_scene(REALTEST1_SCENE)
	_expect(SceneWeatherOverlay.get_active_weather_on_host(current_scene) == &"", "Day 5 starts clear")

	weather.set_manual_override(WorldWeatherSystem.WEATHER_RAIN, 1.35)
	await _step_frames(2)
	_expect(
		weather.has_manual_override()
		and weather.get_active_weather() == WorldWeatherSystem.WEATHER_RAIN
		and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == WorldWeatherSystem.WEATHER_RAIN,
		"Manual preview override displays rain during daytime without being overwritten"
	)

	weather.clear_manual_override()
	await _step_frames(2)
	_expect(
		not weather.has_manual_override()
		and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == &"",
		"Clearing manual override in daytime returns outdoor scene to clear sky"
	)

	# Nighttime manual preview returns to tonight's rolled weather without altering the night roll
	world_time.call("set_time", 5, 22.5)
	await _step_frames(2)
	_expect(
		SceneWeatherOverlay.get_active_weather_on_host(current_scene) == WorldWeatherSystem.WEATHER_FIREFLIES,
		"Night 5 displays its rolled fireflies weather"
	)
	weather.set_manual_override(WorldWeatherSystem.WEATHER_STORM, 1.0)
	await _step_frames(2)
	_expect(
		SceneWeatherOverlay.get_active_weather_on_host(current_scene) == WorldWeatherSystem.WEATHER_STORM,
		"Manual override temporarily replaces night weather"
	)
	weather.clear_manual_override()
	await _step_frames(2)
	_expect(
		weather.get_weather_for_night(5) == WorldWeatherSystem.WEATHER_FIREFLIES
		and SceneWeatherOverlay.get_active_weather_on_host(current_scene) == WorldWeatherSystem.WEATHER_FIREFLIES,
		"Clearing manual override restores Night 5's original fireflies weather intact"
	)


func _load_scene(scene_path: String) -> void:
	var err := change_scene_to_file(scene_path)
	_expect(err == OK, "Loaded scene %s" % scene_path)
	await _step_frames(4)


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	var scene := current_scene
	current_scene = null
	if scene != null and is_instance_valid(scene):
		scene.free()
	if _failures.is_empty():
		print("WEATHER_SYSTEM_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error("WEATHER TEST FAILURE: " + failure)
	quit(1)
