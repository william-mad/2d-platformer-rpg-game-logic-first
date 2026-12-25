extends SceneTree

const InteractiveGrassScript := preload("res://scripts/things/interactive_grass.gd")
const GrassScene: PackedScene = preload("res://scenes/things/interactive_grass.tscn")
const PlayerScene: PackedScene = preload("res://player/player.tscn")
const PathToJungleScene: PackedScene = preload("res://scenes/testscenes/path_to_jungle.tscn")
const RealTest1Scene: PackedScene = preload("res://scenes/testscenes/realtest1.tscn")
const STEP: float = 1.0 / 60.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_chunky_pixel_art_tufts_and_depth_layers()
	await _test_ambient_wind_sway_and_stability()
	await _test_player_steps_bend_part_and_spring_back()
	await _test_landing_stomp_parts_grass_outward_and_squashes()
	await _test_sensor_never_blocks_player_or_npc_movement()
	await _test_level_placements_load_cleanly()

	if _failures.is_empty():
		print("INTERACTIVE_GRASS_RUNTIME_OK (6 tests)")
		quit(0)
	else:
		for msg in _failures:
			push_error(msg)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_chunky_pixel_art_tufts_and_depth_layers() -> void:
	var grass := GrassScene.instantiate() as InteractiveGrassScript
	grass.position = Vector2(0.0, 0.0)
	grass.patch_width = 180.0
	grass.tuft_spacing = 14.0
	grass.two_layer_depth = true
	grass.biome_style = InteractiveGrassScript.BiomeStyle.MEADOW
	root.add_child(grass)
	await physics_frame

	var tufts := grass.get_tuft_sprites()
	_expect(tufts.size() >= 15, "Two-layer patch spawns lush back + front grass chunks (got %d)" % tufts.size())
	var back_root := grass.get_node_or_null("BackTufts") as Node2D
	var front_root := grass.get_node_or_null("FrontTufts") as Node2D
	_expect(
		back_root != null and front_root != null and back_root.z_index < front_root.z_index,
		"BackTufts sits behind FrontTufts so player boots walk through layered grass"
	)

	var all_nearest := true
	var all_chunky := true
	for sprite in tufts:
		if sprite.texture == null or sprite.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
			all_nearest = false
		if sprite.texture != null and (sprite.texture.get_width() < 10 or sprite.texture.get_height() < 10):
			all_chunky = false
	_expect(all_nearest, "Every grass tuft uses a crisp TEXTURE_FILTER_NEAREST pixel-art texture")
	_expect(all_chunky, "Every grass tuft is a chunky graphic cluster (>= 10x10 px)")

	# Verify runtime export updates rebuild cleanly across biomes.
	grass.biome_style = InteractiveGrassScript.BiomeStyle.JUNGLE
	grass.patch_width = 100.0
	grass.two_layer_depth = false
	_expect(grass.get_tuft_count() >= 5, "Resizing patch and switching biome rebuilds cleanly")

	grass.free()


func _test_ambient_wind_sway_and_stability() -> void:
	var grass := GrassScene.instantiate() as InteractiveGrassScript
	grass.position = Vector2(50.0, 0.0)
	grass.patch_width = 160.0
	grass.wind_strength = 1.4
	root.add_child(grass)
	await physics_frame

	var max_wind_bend := 0.0
	var all_finite := true
	for _i in range(120):
		grass.step_physics(STEP)
		for idx in range(grass.get_tuft_count()):
			var b := grass.get_tuft_bend(idx)
			if not is_finite(b):
				all_finite = false
			max_wind_bend = maxf(max_wind_bend, absf(b))

	_expect(all_finite, "All grass tuft bends remain finite under wind simulation")
	_expect(
		max_wind_bend > 0.03 and max_wind_bend < 0.45,
		"Ambient wind gently sways grass tufts (max_bend=%.3f rad)" % max_wind_bend
	)

	grass.free()


func _test_player_steps_bend_part_and_spring_back() -> void:
	var grass := GrassScene.instantiate() as InteractiveGrassScript
	grass.position = Vector2(200.0, 385.0)
	grass.patch_width = 200.0
	grass.wind_strength = 0.0
	grass.step_reactivity = 1.2
	root.add_child(grass)

	var player := PlayerScene.instantiate() as Player
	# Start outside the grass patch [100..300] so the grass begins completely upright.
	player.position = Vector2(40.0, 384.0)
	player.gravity_multiplier = 0.0
	root.add_child(player)
	await physics_frame
	await physics_frame

	_expect(grass.get_max_abs_bend() < 0.01, "Calm grass with zero wind starts upright")

	# Walk player briskly right across the grass patch!
	var peak_right_bend := 0.0
	for _i in range(46):
		player.velocity = Vector2(260.0, 0.0)
		player.global_position += player.velocity * STEP
		await physics_frame
		peak_right_bend = maxf(peak_right_bend, grass.get_max_abs_bend())

	_expect(
		peak_right_bend > 0.22,
		"Player stepping across grass visibly bends nearby tufts (peak_bend=%.3f rad)" % peak_right_bend
	)

	# Verify tufts right where player walked leaned in the player's step direction (+X)!
	var positive_lean_count := 0
	for idx in range(grass.get_tuft_count()):
		if grass.get_tuft_bend(idx) > 0.10:
			positive_lean_count += 1
	_expect(
		positive_lean_count >= 2,
		"Grass tufts brush forward in the direction of player movement (leaned=%d)" % positive_lean_count
	)

	# Move player out of the patch and let spring physics recover cleanly to upright.
	player.global_position = Vector2(600.0, 384.0)
	player.velocity = Vector2.ZERO
	await physics_frame
	for _i in range(90):
		grass.step_physics(STEP)
	var settled_bend := grass.get_max_abs_bend()
	_expect(
		settled_bend < 0.04,
		"Grass tufts spring back smoothly to rest after player leaves (settled=%.3f rad)" % settled_bend
	)

	player.free()
	grass.free()


func _test_landing_stomp_parts_grass_outward_and_squashes() -> void:
	var grass := GrassScene.instantiate() as InteractiveGrassScript
	grass.position = Vector2(200.0, 385.0)
	grass.patch_width = 160.0
	grass.wind_strength = 0.0
	root.add_child(grass)
	await physics_frame

	# Simulate a player landing smack in the center of the grass patch at +420 px/s downward!
	grass.apply_step_impulse(Vector2(200.0, 384.0), Vector2(0.0, 420.0))
	for _i in range(6):
		grass.step_physics(STEP)

	var left_parted := false
	var right_parted := false
	var any_squashed := false
	var sprites := grass.get_tuft_sprites()
	for idx in range(sprites.size()):
		var sp := sprites[idx]
		var bend := grass.get_tuft_bend(idx)
		if sp.position.x < -4.0 and sp.position.x > -30.0 and bend < -0.10:
			left_parted = true
		if sp.position.x > 4.0 and sp.position.x < 30.0 and bend > 0.10:
			right_parted = true
		if absf(sp.position.x) < 22.0 and sp.scale.y < 0.88:
			any_squashed = true

	_expect(left_parted and right_parted, "Landing stomp parts grass outward both left and right")
	_expect(any_squashed, "Landing stomp visibly squashes grass blades right underfoot")

	grass.free()


func _test_sensor_never_blocks_player_or_npc_movement() -> void:
	var grass := GrassScene.instantiate() as InteractiveGrassScript
	root.add_child(grass)
	await physics_frame

	var sensor := grass.get_step_sensor()
	_expect(sensor != null, "InteractiveGrass creates StepSensor Area2D")
	_expect(sensor.collision_layer == 0, "StepSensor sits on layer 0 (never blocks movement)")
	_expect(not sensor.monitorable, "StepSensor is non-monitorable so it never triggers foreign areas")
	_expect((sensor.collision_mask & 2) != 0, "StepSensor detects Player (Layer 2)")
	_expect((sensor.collision_mask & 4) != 0, "StepSensor detects NPCs & Monsters (Layer 3)")

	grass.free()


func _test_level_placements_load_cleanly() -> void:
	var inst := PathToJungleScene.instantiate()
	root.add_child(inst)
	await physics_frame
	await process_frame

	var patches: Array[InteractiveGrassScript] = []
	for child in inst.get_children():
		if child is InteractiveGrassScript:
			patches.append(child as InteractiveGrassScript)
	_expect(
		patches.size() >= 3,
		"path_to_jungle.tscn contains jungle InteractiveGrass patches (found %d)" % patches.size()
	)
	for patch in patches:
		_expect(patch.get_tuft_count() > 0, "path_to_jungle/%s generated jungle grass chunks" % patch.name)

	for _i in range(6):
		await physics_frame

	inst.queue_free()
	await process_frame
