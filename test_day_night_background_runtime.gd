extends SceneTree

## Coverage for the background day/night system: the brightness curve (bright
## plateau 12-15, dusk 17-20, night at night), both background gradients being
## tinted from the world clock, and the star field fading with darkness.

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	_test_brightness_curve()
	_test_star_visibility_curve()
	_test_screen_sun_math()
	await _test_background_scene_tints()
	await _test_distant_landmarks_day_night_and_windmill()
	_test_monster_normal_maps()
	await _test_realtest1_still_loads()

	_finish()


func _test_screen_sun_math() -> void:
	var screen_size := Vector2(754, 496)
	var horizon_y := 0.64
	var noon_y := 0.25
	var dawn := RealTest1TimeView.sun_screen_position(0.0, screen_size, 0.05, 0.95, horizon_y, noon_y)
	var noon := RealTest1TimeView.sun_screen_position(0.5, screen_size, 0.05, 0.95, horizon_y, noon_y)
	var dusk := RealTest1TimeView.sun_screen_position(1.0, screen_size, 0.05, 0.95, horizon_y, noon_y)
	_expect(dawn.x < screen_size.x * 0.1, "the sun rises near the left screen edge")
	_expect(dusk.x > screen_size.x * 0.9, "the sun sets on the opposite side of the screen")
	_expect(noon.x > dawn.x and noon.x < dusk.x, "the sun crosses the screen during the day")
	_expect(is_equal_approx(noon.y, screen_size.y * noon_y), "the sun peaks cleanly at zenith at noon")
	_expect(absf(dawn.y - dusk.y) < 0.5, "dawn and dusk share the same horizon height")
	_expect(is_equal_approx(dawn.y, screen_size.y * horizon_y), "dawn and dusk sit at the horizon behind the mountains")

	var mid_left := RealTest1TimeView.sun_screen_position(0.25, screen_size, 0.05, 0.95, horizon_y, noon_y)
	var mid_right := RealTest1TimeView.sun_screen_position(0.75, screen_size, 0.05, 0.95, horizon_y, noon_y)
	_expect(is_equal_approx(mid_left.y, mid_right.y), "the sun follows a symmetrical sine sky arc")
	_expect(mid_left.y > noon.y and mid_left.y < dawn.y, "mid-morning is smoothly between horizon and zenith")

	var moon_midnight := RealTest1TimeView.moon_screen_position(0.5, screen_size, 0.05, 0.95, horizon_y, noon_y)
	_expect(is_equal_approx(moon_midnight.y, screen_size.y * noon_y), "moon follows the matching smooth sky arc")

	var noon_shape := RealTest1TimeView.sun_shape_for_noon_strength(1.0)
	var horizon_shape := RealTest1TimeView.sun_shape_for_noon_strength(0.0)
	_expect(is_equal_approx(noon_shape.x, noon_shape.y), "the sun halo is circular at noon")
	_expect(horizon_shape.x > 1.2 and horizon_shape.x < 1.4, "the horizon halo widens gently without flattening")
	_expect(horizon_shape.y > 0.85, "the horizon halo keeps a natural round profile")

	var dawn_col := Color(1.0, 0.46, 0.22, 1.0)
	var noon_col := Color(1.0, 0.94, 0.36, 1.0)
	var dusk_col := Color(0.96, 0.16, 0.12, 1.0)
	var at_noon := RealTest1TimeView.sun_color_for_progress(0.5, dawn_col, noon_col, dusk_col)
	var at_dusk := RealTest1TimeView.sun_color_for_progress(0.88, dawn_col, noon_col, dusk_col)
	_expect(at_noon.r > 0.95 and at_noon.g > 0.88 and at_noon.b < 0.50, "the sun is bright yellow at noon")
	_expect(at_dusk.r > 0.90 and at_dusk.g < 0.25 and at_dusk.b < 0.20, "the sun turns red at dusk")

	_expect(is_zero_approx(RealTest1HandmadeBackground.mountain_vertical_offset_for_rise(0.0, 0.22, 82.0)), "mountains sit at rest at ground camera")
	var mid_mtn := RealTest1HandmadeBackground.mountain_vertical_offset_for_rise(150.0, 0.22, 82.0)
	_expect(is_equal_approx(mid_mtn, 33.0), "mountains track upward player climb proportionally")
	_expect(is_equal_approx(RealTest1HandmadeBackground.mountain_vertical_offset_for_rise(1000.0, 0.22, 82.0), 82.0), "mountains stop dropping past their vertical clamp")
	var mid_hill := RealTest1Layer2.vertical_drop_for_rise(150.0, 0.28, 92.0)
	_expect(is_equal_approx(mid_hill, 42.0) and is_equal_approx(RealTest1Layer2.vertical_drop_for_rise(1000.0, 0.28, 92.0), 92.0), "foothills track climb proportionally and stay ahead of lower mountains")


func _test_brightness_curve() -> void:
	_expect(is_equal_approx(RealTest1HandmadeBackground.brightness_for_hour(12.0), 1.0), "12:00 is at full brightness")
	_expect(is_equal_approx(RealTest1HandmadeBackground.brightness_for_hour(13.5), 1.0), "13:30 is at full brightness")
	_expect(is_equal_approx(RealTest1HandmadeBackground.brightness_for_hour(15.0), 1.0), "15:00 is still at full brightness")
	_expect(is_equal_approx(RealTest1HandmadeBackground.brightness_for_hour(17.0), 0.85), "darkness has only begun at 17:00")
	_expect(is_equal_approx(RealTest1HandmadeBackground.brightness_for_hour(20.0), 0.12), "20:00 is nearly fully dark")
	_expect(RealTest1HandmadeBackground.brightness_for_hour(21.0) <= 0.01, "21:00 is deep night")
	_expect(RealTest1HandmadeBackground.brightness_for_hour(3.0) <= 0.01, "03:00 is deep night")
	_expect(is_equal_approx(RealTest1HandmadeBackground.brightness_for_hour(8.0), 0.85), "08:00 is nearly fully bright again")

	var dusk_falling := (
		RealTest1HandmadeBackground.brightness_for_hour(17.5)
		> RealTest1HandmadeBackground.brightness_for_hour(18.5)
		and RealTest1HandmadeBackground.brightness_for_hour(18.5)
		> RealTest1HandmadeBackground.brightness_for_hour(19.5)
	)
	_expect(dusk_falling, "brightness falls monotonically through the 17-20 dusk window")
	var dawn_rising := (
		RealTest1HandmadeBackground.brightness_for_hour(5.5)
		< RealTest1HandmadeBackground.brightness_for_hour(6.5)
		and RealTest1HandmadeBackground.brightness_for_hour(6.5)
		< RealTest1HandmadeBackground.brightness_for_hour(7.5)
	)
	_expect(dawn_rising, "brightness rises monotonically through dawn")


func _test_star_visibility_curve() -> void:
	_expect(is_equal_approx(RealTest1HandmadeBackground.star_visibility_for_brightness(0.7), 0.0), "no stars in full daylight")
	_expect(is_equal_approx(RealTest1HandmadeBackground.star_visibility_for_brightness(0.85), 0.0), "no stars at the 17:00 brightness")
	var mid_dusk := RealTest1HandmadeBackground.star_visibility_for_brightness(0.35)
	_expect(mid_dusk > 0.2 and mid_dusk < 0.9, "stars fade in while it gets darker")
	_expect(is_equal_approx(RealTest1HandmadeBackground.star_visibility_for_brightness(0.1), 1.0), "full stars on a dark night sky")
	_expect(is_equal_approx(RealTest1HandmadeBackground.day_cloud_alpha_for_brightness(1.0), 1.0), "day clouds are fully visible in daylight")
	var dusk_cloud := RealTest1HandmadeBackground.day_cloud_alpha_for_brightness(0.35)
	_expect(dusk_cloud > 0.1 and dusk_cloud < 0.9, "day clouds soften through twilight")
	_expect(is_equal_approx(RealTest1HandmadeBackground.day_cloud_alpha_for_brightness(0.1), 0.0), "day clouds disappear on dark nights")


func _test_background_scene_tints() -> void:
	var scene: PackedScene = load("res://scenes/art/realtest1_background.tscn")
	var background := scene.instantiate() as RealTest1HandmadeBackground
	root.add_child(background)
	await process_frame
	_expect(background.base_sky != null, "background exposes the base sky gradient")
	_expect(background.sky_overlay != null, "background exposes the sky overlay gradient")
	_expect(background.star_field != null, "background exposes the star field")
	_expect(background.star_field.material is ShaderMaterial, "star field uses the star shader")
	# Stars must draw behind the mountain silhouettes: their layer sits at the
	# mountain layer's level but earlier in the tree, so peaks cover stars.
	var star_layer := background.get_node_or_null("StarLayer") as CanvasLayer
	var mountain_layer := background.get_node_or_null("MountainLayer") as CanvasLayer
	var cloud_layer := background.get_node_or_null("CloudLayer") as CanvasLayer
	_expect(
		star_layer != null and cloud_layer != null and mountain_layer != null
		and star_layer.layer <= mountain_layer.layer
		and star_layer.get_index() < mountain_layer.get_index()
		and cloud_layer.layer <= mountain_layer.layer
		and star_layer.get_index() < cloud_layer.get_index()
		and cloud_layer.get_index() < mountain_layer.get_index(),
		"stars and day clouds render behind the mountains, never in front"
	)
	_expect(background.high_clouds != null and background.mid_clouds != null, "both cloud depth strips exist")
	if background.mid_clouds != null:
		_expect(background.mid_clouds.get_node_or_null("TileB") != null, "mid clouds spawn wrap tile for seamless drift")

	var world_time := root.get_node_or_null("/root/WorldTime")
	_expect(world_time != null, "world time autoload is available")
	if world_time == null:
		background.queue_free()
		await process_frame
		return

	world_time.call("set_total_hours", 13.0)
	await _await_poll(background)
	var mid_cloud_x_start: float = background.mid_clouds.position.x if background.mid_clouds != null else 0.0
	for _f in 12:
		await process_frame
	if background.mid_clouds != null:
		_expect(
			background.mid_clouds.position.x != mid_cloud_x_start,
			"day clouds gently drift across the sky over time"
		)
		_expect(cloud_layer.visible and background.mid_clouds.modulate.a > 0.95, "day clouds are visible at 13:00")
	_expect(_colors_close(background.base_sky.modulate, Color(1, 1, 1)), "the sky gradient is untinted at 13:00")
	_expect(
		is_equal_approx(float(background.star_field.material.get_shader_parameter("star_visibility")), 0.0),
		"stars are hidden at 13:00"
	)

	world_time.call("set_total_hours", 18.5)
	await _await_poll(background)
	var dusk_tint := background.base_sky.modulate
	_expect(
		dusk_tint.r > dusk_tint.b and dusk_tint.g > dusk_tint.b,
		"the dusk sky leans warm before going dark"
	)
	if background.mid_clouds != null:
		_expect(
			background.mid_clouds.modulate.r > background.mid_clouds.modulate.b
			and background.mid_clouds.modulate.a > 0.05
			and background.mid_clouds.modulate.a < 0.95,
			"day clouds blush warm sunset tones while fading out at dusk"
		)
	var dusk_stars: float = float(background.star_field.material.get_shader_parameter("star_visibility"))
	_expect(dusk_stars > 0.0 and dusk_stars < 1.0, "stars are fading in during the 17-20 darkening")

	world_time.call("set_total_hours", 22.0)
	await _await_poll(background)
	var night_tint := background.base_sky.modulate
	_expect(night_tint.b > night_tint.r, "the night sky leans blue")
	_expect(night_tint.r < 0.5, "the night sky is actually dark")
	_expect(
		is_equal_approx(float(background.star_field.material.get_shader_parameter("star_visibility")), 1.0),
		"stars are fully out at 22:00"
	)
	var night_overlay := background.sky_overlay.modulate
	_expect(night_overlay.a < 0.9, "the sky overlay thins out at night")
	if cloud_layer != null:
		_expect(not cloud_layer.visible, "day clouds hide cleanly at 22:00")

	world_time.call("set_total_hours", 13.0)
	await _await_poll(background)
	background.queue_free()
	await process_frame


func _test_distant_landmarks_day_night_and_windmill() -> void:
	var scene: PackedScene = load("res://scenes/art/realtest1_layer2.tscn")
	_expect(scene != null, "layer2 scene loads cleanly")
	if scene == null:
		return
	var layer2 := scene.instantiate() as RealTest1Layer2
	root.add_child(layer2)
	await process_frame

	var west_village := layer2.get_node_or_null("DistantLandmarksParallax/DistantVillageWestView") as DayNightSprite
	var east_village := layer2.get_node_or_null("DistantLandmarksParallax/DistantVillageEastApproach") as DayNightSprite
	var belltower := layer2.get_node_or_null("DistantLandmarksParallax/DistantBelltower") as Sprite2D
	var windmill := layer2.get_node_or_null("DistantLandmarksParallax/DistantWindmill") as Sprite2D
	var wings := layer2.get_node_or_null("DistantLandmarksParallax/DistantWindmill/WindmillWings") as DistantWindmillWings
	var hill_west := layer2.get_node_or_null("DistantLandmarksParallax/UnderHousesHillWest") as Sprite2D
	var hill_windmill := layer2.get_node_or_null("DistantLandmarksParallax/UnderHousesHillWindmill") as Sprite2D
	var hill_east := layer2.get_node_or_null("DistantLandmarksParallax/UnderHousesHillEast") as Sprite2D
	var foothills_strip := layer2.get_node_or_null("FoothillsParallax/FoothillsStrip") as Sprite2D

	_expect(west_village != null and east_village != null, "both distant village cottages use DayNightSprite")
	_expect(belltower != null and windmill != null and wings != null, "belltower, windmill, and rotating windmill wings exist")
	_expect(
		hill_west != null and hill_windmill != null and hill_east != null,
		"under_houses_bg elevation hills support west village, windmill, and east village"
	)
	if hill_west != null:
		var hill_tex := hill_west.texture as CanvasTexture
		_expect(
			hill_tex != null and hill_tex.diffuse_texture != null and hill_tex.normal_texture != null
			and hill_tex.diffuse_texture.resource_path.ends_with("under_houses_bg.png")
			and hill_tex.normal_texture.resource_path.ends_with("under_houses_bg_n.png")
			and hill_tex.diffuse_texture.get_size() == hill_tex.normal_texture.get_size(),
			"under_houses_bg uses matching diffuse and generated normal map"
		)
	if west_village != null and east_village != null and windmill != null:
		_expect(
			west_village.position.y < 310.0 and east_village.position.y < 330.0 and windmill.position.y < 280.0,
			"distant cottages and windmill are elevated onto under_houses_bg mounds for better visibility"
		)
	var cott_n_tex: Texture2D = load("res://images/sprites/assets/layer2_twilight/distant_village_cottages_n.png")
	var hill_n_tex: Texture2D = load("res://images/sprites/assets/layer2_twilight/under_houses_bg_n.png")
	if cott_n_tex != null and hill_n_tex != null:
		var cn_img := cott_n_tex.get_image()
		var hn_img := hill_n_tex.get_image()
		var cott_bot_g := cn_img.get_pixel(200, cn_img.get_height() - 1).g
		var hill_mid_g := hn_img.get_pixel(280, hn_img.get_height() - 10).g
		_expect(
			absf(cott_bot_g - hill_mid_g) < 0.05,
			"cottages bottom normal matches under_houses_bg interior normal without a lighting seam"
		)
	if foothills_strip != null:
		var fh_tex := foothills_strip.texture as CanvasTexture
		_expect(
			fh_tex != null and fh_tex.diffuse_texture != null and fh_tex.normal_texture != null
			and fh_tex.diffuse_texture.get_size() == fh_tex.normal_texture.get_size()
			and fh_tex.normal_texture.resource_path.ends_with("twilight_foothills_bg_n.png"),
			"foothills strip uses matching diffuse and regenerated normal map"
		)
		if fh_tex != null and fh_tex.normal_texture != null:
			var fh_img := fh_tex.normal_texture.get_image()
			var max_x := fh_img.get_width() - 1
			var left_bot := fh_img.get_pixel(0, fh_img.get_height() - 10)
			var right_bot := fh_img.get_pixel(max_x, fh_img.get_height() - 10)
			var mid_seam_diff := absf(fh_img.get_pixel(0, 90).r - fh_img.get_pixel(max_x, 90).r)
			_expect(
				absf(left_bot.r - 0.5) < 0.04 and absf(right_bot.r - 0.5) < 0.04 and mid_seam_diff < 0.04,
				"foothills normal map has no differential elevation at horizontal extremities"
			)
		var clamped_foothills_y := foothills_strip.position.y + RealTest1Layer2.vertical_drop_for_rise(
			1000.0,
			layer2.foothills_vertical_parallax_factor,
			layer2.foothills_max_vertical_drop
		)
		_expect(
			foothills_strip.position.y < 360.0 and is_equal_approx(clamped_foothills_y, 472.0),
			"elevated foothills drop the full extra distance on high jumps to match the low horizon clamp"
		)

	if west_village != null and east_village != null:
		layer2.apply_time_of_day(13.0)
		var west_day := west_village.texture as CanvasTexture
		var east_day := east_village.texture as CanvasTexture
		_expect(
			west_day != null and west_day.diffuse_texture != null and west_day.normal_texture != null
			and west_day.diffuse_texture.resource_path.ends_with("distant_village_cottages_day.png")
			and west_day.normal_texture.resource_path.ends_with("distant_village_cottages_day_n.png"),
			"west distant cottages show day sprite with updated day normal map at 13:00"
		)
		_expect(
			east_day != null and east_day.diffuse_texture != null and east_day.normal_texture != null
			and east_day.diffuse_texture.resource_path.ends_with("distant_village_cottages_day.png")
			and east_day.normal_texture.resource_path.ends_with("distant_village_cottages_day_n.png"),
			"east distant cottages show day sprite with updated day normal map at 13:00"
		)

		layer2.apply_time_of_day(22.0)
		var west_night := west_village.texture as CanvasTexture
		var east_night := east_village.texture as CanvasTexture
		_expect(
			west_night != null and west_night.diffuse_texture != null and west_night.normal_texture != null
			and west_night.diffuse_texture.resource_path.ends_with("distant_village_cottages.png")
			and west_night.normal_texture.resource_path.ends_with("distant_village_cottages_n.png"),
			"west distant cottages switch to lit night sprite with updated normal map at 22:00"
		)
		_expect(
			east_night != null and east_night.diffuse_texture != null and east_night.normal_texture != null
			and east_night.diffuse_texture.resource_path.ends_with("distant_village_cottages.png")
			and east_night.normal_texture.resource_path.ends_with("distant_village_cottages_n.png"),
			"east distant cottages switch to lit night sprite with updated normal map at 22:00"
		)
		layer2.apply_time_of_day(13.0)

	if belltower != null:
		var bell_tex := belltower.texture as CanvasTexture
		_expect(
			bell_tex != null and bell_tex.diffuse_texture != null and bell_tex.normal_texture != null
			and bell_tex.diffuse_texture.get_size() == bell_tex.normal_texture.get_size()
			and bell_tex.normal_texture.resource_path.ends_with("distant_belltower_n.png"),
			"distant belltower uses matching diffuse and updated normal map"
		)

	if windmill != null:
		var wm_tex := windmill.texture as CanvasTexture
		_expect(
			wm_tex != null and wm_tex.diffuse_texture != null and wm_tex.normal_texture != null
			and wm_tex.diffuse_texture.get_size() == wm_tex.normal_texture.get_size()
			and wm_tex.normal_texture.resource_path.ends_with("distant_windmill_n.png"),
			"distant windmill uses matching diffuse and updated normal map"
		)
		if wm_tex != null and wm_tex.diffuse_texture != null and wm_tex.normal_texture != null:
			var d_img := wm_tex.diffuse_texture.get_image()
			var n_img := wm_tex.normal_texture.get_image()
			# Top-left corner (10, 10) previously had baked-in static sail normals; must now be transparent.
			_expect(
				d_img.get_pixel(10, 10).a < 0.05 and n_img.get_pixel(10, 10).a < 0.05,
				"distant windmill normal map no longer contains stale static sails"
			)

	if wings != null:
		var wing_tex := wings.texture as CanvasTexture
		_expect(
			wing_tex != null and wing_tex.diffuse_texture != null and wing_tex.normal_texture != null
			and wing_tex.diffuse_texture.get_size() == wing_tex.normal_texture.get_size()
			and wing_tex.normal_texture.resource_path.ends_with("distant_windmill_wing2_n.png"),
			"windmill wings use matching diffuse and normal map"
		)
		_expect(
			wings.material == null,
			"windmill wings spin cleanly without a motion-blur shader material"
		)
		_expect(
			is_equal_approx(wings.angular_speed, 0.42),
			"windmill wings preserve slow base angular speed"
		)
		var start_rot := wings.rotation
		for _i in 12:
			await process_frame
		_expect(
			not is_equal_approx(wings.rotation, start_rot),
			"windmill wings rotate smoothly over time"
		)

	var wing1_n: Texture2D = load("res://images/sprites/assets/layer2_twilight/distant_windmill_wing1_n.png")
	var wing1_d: Texture2D = load("res://images/sprites/assets/layer2_twilight/distant_windmill_wing1.png")
	_expect(
		wing1_n != null and wing1_d != null and wing1_n.get_size() == wing1_d.get_size(),
		"distant_windmill_wing1_n.png exists and matches wing1 dimensions"
	)

	layer2.queue_free()
	await process_frame


func _test_monster_normal_maps() -> void:
	for entry in [
		{
			"frames": "res://images/sprites/monsters/mushroom_frames.tres",
			"normal_suffix": "mushroom_n.png",
			"label": "sporeling mushroom",
		},
		{
			"frames": "res://images/sprites/monsters/puffshroom_frames.tres",
			"normal_suffix": "earthball_bombshroom_n.png",
			"label": "puffshroom bombshroom",
		},
	]:
		var sf: SpriteFrames = load(String(entry["frames"]))
		_expect(sf != null, "%s SpriteFrames loads cleanly" % entry["label"])
		if sf == null:
			continue
		var checked_frames := 0
		var all_ok := true
		for anim_name in sf.get_animation_names():
			for i in sf.get_frame_count(anim_name):
				var tex := sf.get_frame_texture(anim_name, i) as AtlasTexture
				var atlas_ct := tex.atlas as CanvasTexture if tex != null else null
				if (
					atlas_ct == null
					or atlas_ct.diffuse_texture == null
					or atlas_ct.normal_texture == null
					or not atlas_ct.normal_texture.resource_path.ends_with(String(entry["normal_suffix"]))
					or atlas_ct.diffuse_texture.get_size() != atlas_ct.normal_texture.get_size()
				):
					all_ok = false
				checked_frames += 1
		_expect(
			checked_frames > 0 and all_ok,
			"%s frames all bind matching CanvasTexture normal map (%s)" % [entry["label"], entry["normal_suffix"]]
		)


func _test_realtest1_still_loads() -> void:
	var scene: PackedScene = load("res://scenes/testscenes/realtest1.tscn")
	_expect(scene != null, "the yard level still loads after the background changes")
	if scene == null:
		return
	var instance := scene.instantiate()
	_expect(instance != null, "the yard level still instantiates")
	root.add_child(instance)
	await process_frame
	var background := instance.get_node_or_null("HandmadeBackground") as RealTest1HandmadeBackground
	_expect(background != null, "the yard level still owns its background driver")
	var sun_layer := instance.get_node_or_null("SunScreenLayer") as CanvasLayer
	_expect(sun_layer != null and background.cloud_layer != null and sun_layer.layer < background.cloud_layer.layer, "sun renders behind day clouds so translucent wisps pass over it")
	_expect(instance.get_node_or_null("SunScreenLayer/SunRoot") != null, "sun root builds cleanly")
	_expect(instance.get_node_or_null("SunScreenLayer/MoonRoot") != null, "moon root builds cleanly")
	_expect(instance.get_node_or_null("CelestialDirectionalLight") is DirectionalLight2D, "celestial directional light builds cleanly")
	instance.queue_free()
	await process_frame


func _await_poll(_background: RealTest1HandmadeBackground) -> void:
	# The background refreshes on a 0.25s poll; wait past one full cycle.
	for index in 30:
		await physics_frame


func _colors_close(left: Color, right: Color) -> bool:
	return (
		is_equal_approx(left.r, right.r)
		and is_equal_approx(left.g, right.g)
		and is_equal_approx(left.b, right.b)
	)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("DAY_NIGHT_BACKGROUND_OK")
	else:
		for failure in failures:
			push_error("DAY/NIGHT TEST FAILURE: " + failure)
		print("DAY_NIGHT_BACKGROUND_FAILED (%d)" % failures.size())
	quit(1 if not failures.is_empty() else 0)
