extends SceneTree

const MeadowGrassScript := preload("res://scripts/things/meadow_grass.gd")
const MeadowGrassScene: PackedScene = preload("res://scenes/things/meadow_grass.tscn")
const PlayerScene: PackedScene = preload("res://player/player.tscn")
const RealTest1Scene: PackedScene = preload("res://scenes/testscenes/realtest1.tscn")
const UnarmedAttack: AttackDefinition = preload("res://player/combat/attacks/light_1.tres")
const SwordSlashAttack: AttackDefinition = preload("res://player/combat/attacks/sword_slash.tres")
const SpecialProjectileScript := preload("res://player/scripts/special_attack_projectile.gd")
const SpecialWallScript := preload("res://player/scripts/special_attack_wall.gd")
const SpecialBurstScript := preload("res://player/scripts/special_attack_burst.gd")
const STEP: float = 1.0 / 60.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_multimesh_lightweight_fuller_art_and_depth()
	await _test_subtle_gpu_wind_scaling_across_sizes()
	await _test_sparse_step_reactivity_and_auto_sleep()
	await _test_night_only_0_1_2_3_growth_and_state_persistence()
	await _test_blade_cut_vs_unarmed_and_nightly_regrowth()
	await _test_grass_herb_catalog_and_cutting_drops()
	await _test_fire_burning_spread_zero_drops_firebreak_and_spells()
	await _test_realtest1_consistent_lightweight_meadow_and_live_sword_cuts()

	if _failures.is_empty():
		print("MEADOW_GRASS_RUNTIME_OK (8 tests)")
		quit(0)
	else:
		for msg in _failures:
			push_error(msg)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _count_sprite_descendants(node: Node) -> int:
	var total := 0
	for child in node.get_children():
		if child is Sprite2D:
			total += 1
		total += _count_sprite_descendants(child)
	return total


func _test_multimesh_lightweight_fuller_art_and_depth() -> void:
	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(0.0, 0.0)
	grass.patch_width = 400.0
	grass.blade_spacing = 10.0
	grass.double_blade_ratio = 0.24
	grass.initial_size = MeadowGrassScript.GrowthSize.SHORT
	root.add_child(grass)
	await physics_frame

	# Ultra-light GPU-instanced architecture: zero Sprite2D children, just 2 MultiMeshInstance2Ds.
	_expect(
		_count_sprite_descendants(grass) == 0,
		"MeadowGrass creates ZERO Sprite2D nodes (uses GPU MultiMeshInstance2D)"
	)
	var back_mmi := grass.get_back_multimesh_instance()
	var front_mmi := grass.get_front_multimesh_instance()
	_expect(
		back_mmi != null and front_mmi != null and back_mmi.z_index < front_mmi.z_index,
		"MeadowGrass renders BackBlades MultiMeshInstance2D behind FrontBlades"
	)
	_expect(
		back_mmi.multimesh != null and front_mmi.multimesh != null
		and back_mmi.multimesh.instance_count + front_mmi.multimesh.instance_count == grass.get_blade_count(),
		"All meadow blades are packed into just 2 MultiMesh GPU buffers"
	)
	_expect(
		not grass.is_physics_awake(),
		"Idle MeadowGrass starts with physics asleep (0 ms CPU wind on GPU)"
	)

	var singles := grass.get_single_blade_count()
	var doubles := grass.get_double_blade_count()
	_expect(
		singles > doubles * 2 and doubles >= 3,
		"Short MeadowGrass has mostly single blades and a few double blades (singles=%d doubles=%d)" % [singles, doubles]
	)

	# Verify fuller grown sizes take noticeably more horizontal and vertical space.
	var h_short := grass.get_stage_pixel_height(MeadowGrassScript.GrowthSize.SHORT)
	var h_med := grass.get_stage_pixel_height(MeadowGrassScript.GrowthSize.MEDIUM)
	var h_tall := grass.get_stage_pixel_height(MeadowGrassScript.GrowthSize.TALL)
	var w_short := grass.get_stage_pixel_width(MeadowGrassScript.GrowthSize.SHORT)
	var w_med := grass.get_stage_pixel_width(MeadowGrassScript.GrowthSize.MEDIUM)
	var w_tall := grass.get_stage_pixel_width(MeadowGrassScript.GrowthSize.TALL)
	_expect(
		h_short <= 8 and h_med >= 12 and h_tall >= 22,
		"3 growth sizes scale cleanly (short=%d medium=%d tall=%d px)" % [h_short, h_med, h_tall]
	)
	_expect(
		w_med > w_short and w_tall >= 20,
		"Grown sizes (medium=%dpx tall=%dpx wide) are noticeably fuller than short (%dpx)" % [w_med, w_tall, w_short]
	)

	# Verify fresh lighter sunlit meadow green palette.
	var light_tip: Color = MeadowGrassScript.PALETTE_LIGHT_MEADOW["H"]
	var mid_body: Color = MeadowGrassScript.PALETTE_LIGHT_MEADOW["L"]
	_expect(
		light_tip.g > 0.85 and mid_body.g > 0.75,
		"MeadowGrass uses a fresh, lighter sunlit meadow green palette"
	)

	grass.free()


func _test_subtle_gpu_wind_scaling_across_sizes() -> void:
	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(100.0, 0.0)
	grass.patch_width = 160.0
	grass.initial_size = MeadowGrassScript.GrowthSize.CUT
	root.add_child(grass)
	await physics_frame

	var max_cut := 0.0
	for i in range(60):
		max_cut = maxf(max_cut, absf(grass.sample_idle_wind_bend(0, float(i) * 0.1)))
	_expect(is_zero_approx(max_cut), "Cut stubble (size 0) has zero wind sway")

	grass.advance_nights(1) # Size 1 (SHORT)
	var max_short := 0.0
	for i in range(80):
		max_short = maxf(max_short, absf(grass.sample_idle_wind_bend(0, float(i) * 0.1)))
	_expect(
		max_short > 0.002 and max_short < 0.025,
		"Size 1 (SHORT) grass has almost imperceptible idle wind movement (max=%.4f rad)" % max_short
	)

	grass.advance_nights(2) # Size 3 (TALL)
	var max_tall := 0.0
	for i in range(80):
		max_tall = maxf(max_tall, absf(grass.sample_idle_wind_bend(0, float(i) * 0.1)))
	_expect(
		max_tall > max_short * 3.5 and max_tall < 0.12,
		"Size 3 (TALL) grass sways gently more than Size 1 (short=%.4f tall=%.4f)" % [max_short, max_tall]
	)

	grass.free()


func _test_sparse_step_reactivity_and_auto_sleep() -> void:
	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(400.0, 385.0)
	grass.patch_width = 600.0
	grass.blade_spacing = 10.0
	grass.initial_size = MeadowGrassScript.GrowthSize.SHORT
	root.add_child(grass)

	var player := PlayerScene.instantiate() as Player
	player.position = Vector2(40.0, 384.0)
	player.gravity_multiplier = 0.0
	root.add_child(player)
	await physics_frame
	await physics_frame

	_expect(not grass.is_physics_awake(), "Untouched patch sleeps before player arrives")

	# Walk across only a slice of the 600 px patch.
	var short_peak := 0.0
	var max_active_blades := 0
	for _i in range(28):
		player.velocity = Vector2(240.0, 0.0)
		player.global_position += player.velocity * STEP
		await physics_frame
		short_peak = maxf(short_peak, grass.get_max_abs_bend())
		max_active_blades = maxi(max_active_blades, grass.get_active_physics_blade_count())

	_expect(
		short_peak > 0.02 and short_peak < 0.25,
		"Walking through Size 1 short grass produces subtle step lean (peak=%.3f rad)" % short_peak
	)
	_expect(
		max_active_blades > 0 and max_active_blades < grass.get_blade_count() / 2,
		"Sparse physics only simulates touched blades (%d of %d)" % [max_active_blades, grass.get_blade_count()]
	)

	# Player leaves patch -> blades settle and patch goes completely back to sleep!
	player.global_position = Vector2(40.0, 384.0)
	player.velocity = Vector2.ZERO
	await physics_frame
	for _i in range(90):
		await physics_frame
	_expect(
		grass.get_active_physics_blade_count() == 0 and not grass.is_physics_awake(),
		"MeadowGrass automatically sleeps (0 active blades) after player leaves"
	)

	# Grow to Size 3 (TALL) and verify stronger bend than Size 1.
	grass.advance_nights(2)
	var tall_peak := 0.0
	for _i in range(28):
		player.velocity = Vector2(240.0, 0.0)
		player.global_position += player.velocity * STEP
		await physics_frame
		tall_peak = maxf(tall_peak, grass.get_max_abs_bend())
	_expect(
		tall_peak > short_peak * 2.0,
		"Size 3 tall grass bends more expressively under footsteps (short=%.3f tall=%.3f)" % [short_peak, tall_peak]
	)

	player.free()
	grass.free()


func _test_night_only_0_1_2_3_growth_and_state_persistence() -> void:
	var wt := root.get_node_or_null("WorldTime")
	_expect(wt != null, "WorldTime autoload exists")
	if wt == null:
		return

	# Anchor cleanly at Day 0 morning (06:00).
	wt.call("set_time", 0, 6.0)
	await process_frame

	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(0.0, 0.0)
	grass.patch_width = 120.0
	grass.initial_size = MeadowGrassScript.GrowthSize.CUT
	grass.grow_at_night = true
	root.add_child(grass)
	await physics_frame

	var stage_events := [0]
	grass.growth_stage_changed.connect(func(_avg: float) -> void:
		stage_events[0] += 1
	)

	_expect(grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.CUT, "Starts at size 0 (CUT)")

	# Advance across ALL daytime/evening hours on Day 0 (06:00 -> 12:00 -> 18:00 -> 23:30) -> NO growth!
	wt.call("set_time", 0, 12.0)
	wt.call("set_time", 0, 18.0)
	wt.call("set_time", 0, 23.5)
	_expect(
		grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.CUT and stage_events[0] == 0,
		"Grass does NOT grow during daytime/evening of the same day"
	)

	# Night 1 passes (day 0 -> day 1): 0 -> 1 (SHORT)!
	wt.call("set_time", 1, 6.0)
	_expect(
		grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.SHORT,
		"After Night 1, cut grass grows to Size 1 (SHORT)"
	)

	# Daytime on Day 1: still Size 1!
	wt.call("set_time", 1, 16.0)
	_expect(
		grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.SHORT,
		"Grass stays Size 1 throughout Day 2 daytime"
	)

	# Night 2 passes (day 1 -> day 2): 1 -> 2 (MEDIUM)!
	wt.call("set_time", 2, 6.0)
	_expect(
		grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.MEDIUM,
		"After Night 2, grass grows to Size 2 (MEDIUM)"
	)

	# Night 3 passes (day 2 -> day 3): 2 -> 3 (TALL — max!)
	wt.call("set_time", 3, 6.0)
	_expect(
		grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.TALL,
		"After Night 3, grass reaches Size 3 (TALL max)"
	)

	# Night 4 passes (day 3 -> day 4): stays capped at Size 3!
	var events_at_max: int = stage_events[0]
	wt.call("set_time", 4, 6.0)
	_expect(
		grass.get_blade_size(0) == MeadowGrassScript.GrowthSize.TALL and stage_events[0] == events_at_max,
		"Size 3 is the maximum height and emits no redundant growth events"
	)

	# Verify compact save/restore state.
	var saved := grass.get_growth_state()
	grass.cut_at_world_x(0.0, 200.0, 1.0)
	_expect(is_zero_approx(grass.get_average_size()), "Full cut resets all blades to size 0")
	grass.apply_growth_state(saved)
	_expect(is_equal_approx(grass.get_average_size(), 3.0), "apply_growth_state restores all blade sizes cleanly")

	grass.free()
	wt.call("reset_time", false)


func _test_blade_cut_vs_unarmed_and_nightly_regrowth() -> void:
	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(200.0, 385.0)
	grass.patch_width = 240.0
	grass.initial_size = MeadowGrassScript.GrowthSize.TALL
	root.add_child(grass)

	var player := PlayerScene.instantiate() as Player
	player.position = Vector2(140.0, 384.0)
	root.add_child(player)
	await physics_frame
	await physics_frame

	var cut_events: Array[int] = []
	grass.blades_cut.connect(func(cnt: int, _center: Vector2, _src: Node) -> void:
		cut_events.append(cnt)
	)
	var combat_contacts := [0]
	player.attack_hitbox.contact_registered.connect(func(_v: Node, _pos: Vector2) -> void:
		combat_contacts[0] += 1
	)

	# 1. Unarmed punch does NOT cut grass.
	var avg_before := grass.get_average_size()
	player.attack_hitbox.activate(UnarmedAttack, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	_expect(
		cut_events.is_empty() and is_equal_approx(grass.get_average_size(), avg_before),
		"Unarmed punch does NOT cut meadow grass"
	)

	# 2. Sword slash cuts blades in its sweep down to Size 0 with ZERO combat contact/hit-stop!
	player.attack_hitbox.activate(SwordSlashAttack, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()

	_expect(
		cut_events.size() == 1 and cut_events[0] >= 4,
		"Sword slash cuts blades inside its sweep arc (cut=%s)" % str(cut_events)
	)
	_expect(combat_contacts[0] == 0, "Cutting grass with sword triggers zero combat contact/hit-stop events")

	var cut_found := false
	var untouched_tall_found := false
	for idx in range(grass.get_blade_count()):
		var bx := grass.global_position.x + grass.get_blade_local_x(idx)
		var sz := grass.get_blade_size(idx)
		if bx >= 150.0 and bx <= 200.0 and sz == MeadowGrassScript.GrowthSize.CUT:
			cut_found = true
		if bx >= 260.0 and sz == MeadowGrassScript.GrowthSize.TALL:
			untouched_tall_found = true
	_expect(cut_found, "Blades inside sword sweep are cleanly cut to Size 0")
	_expect(untouched_tall_found, "Blades outside sword sweep remain uncut Size 3")

	# 3. Cut stubble regrows across 3 nights: 0 -> 1 -> 2 -> 3!
	grass.advance_nights(1)
	var saw_short := false
	for idx in range(grass.get_blade_count()):
		var bx := grass.global_position.x + grass.get_blade_local_x(idx)
		if bx >= 150.0 and bx <= 200.0 and grass.get_blade_size(idx) == MeadowGrassScript.GrowthSize.SHORT:
			saw_short = true
			break
	_expect(saw_short, "Night 1 regrows cut stubble to Size 1 (SHORT)")

	grass.advance_nights(2)
	_expect(is_equal_approx(grass.get_average_size(), 3.0), "Two more nights regrow cut grass all the way back to Size 3 (TALL)")

	for child in root.get_children():
		if child is WorldLootContainer:
			child.free()
	player.free()
	grass.free()


func _test_grass_herb_catalog_and_cutting_drops() -> void:
	# 1. ItemCatalog registers grass_herb cleanly with icon and herb/material tags.
	var catalog := ItemCatalog.new()
	_expect(catalog.load_definitions(), "ItemCatalog loads cleanly with grass_herb (%s)" % str(catalog.get_validation_errors()))
	_expect(catalog.has_item(&"grass_herb"), "ItemCatalog registers &" + "grass_herb")
	var def := catalog.get_definition(&"grass_herb")
	_expect(
		def != null and def.display_name == "Grass Herb" and def.has_tag(&"herb") and def.icon != null,
		"grass_herb ItemDefinition has display_name, herb tag, and loaded icon"
	)

	# 2. Cutting grown Size 3 grass drops WorldLootContainer with grass_herb that magnetizes into player inventory.
	var arena := Node2D.new()
	root.add_child(arena)

	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(200.0, 385.0)
	grass.patch_width = 240.0
	grass.initial_size = MeadowGrassScript.GrowthSize.TALL
	arena.add_child(grass)

	var player := PlayerScene.instantiate() as Player
	player.position = Vector2(140.0, 384.0)
	player.gravity_multiplier = 0.0
	arena.add_child(player)
	await physics_frame
	await physics_frame

	var drop_events: Array[Dictionary] = []
	grass.herb_dropped.connect(func(item_id: StringName, qty: int, pos: Vector2) -> void:
		drop_events.append({"id": item_id, "qty": qty, "pos": pos})
	)

	var herbs_before := player.get_inventory().get_quantity(&"grass_herb")
	player.attack_hitbox.activate(SwordSlashAttack, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()

	_expect(
		drop_events.size() == 1 and drop_events[0]["id"] == &"grass_herb" and int(drop_events[0]["qty"]) >= 1,
		"Sword slashing grown grass drops Grass Herb (events=%s)" % str(drop_events)
	)
	var loot_containers: Array[WorldLootContainer] = []
	for child in arena.get_children():
		if child is WorldLootContainer:
			loot_containers.append(child as WorldLootContainer)
	_expect(
		loot_containers.size() == 1 and loot_containers[0].get_inventory().get_quantity(&"grass_herb") >= 1,
		"Cutting grass spawns a single clean WorldLootContainer holding grass_herb"
	)

	# Wait briefly past the 0.22s pop grace so the dropped Grass Herb magnetizes into player's inventory.
	for _i in range(45):
		await physics_frame
	var herbs_after := player.get_inventory().get_quantity(&"grass_herb")
	_expect(
		herbs_after > herbs_before,
		"Player automatically collects dropped Grass Herb (before=%d after=%d)" % [herbs_before, herbs_after]
	)

	# 3. Slashing already-cut stubble drops nothing.
	var prev_drops := drop_events.size()
	player.attack_hitbox.activate(SwordSlashAttack, player, 1.0, false)
	await physics_frame
	player.attack_hitbox.cancel()
	_expect(drop_events.size() == prev_drops, "Re-slashing cut stubble drops zero additional herbs")

	arena.queue_free()
	await process_frame


class _DummyFireTarget extends StaticBody2D:
	var hits: int = 0
	func take_damage(amount: float, _pos: Vector2, _src: Node, _ko: float = 0.0) -> void:
		if amount > 0.0:
			hits += 1


func _test_fire_burning_spread_zero_drops_firebreak_and_spells() -> void:
	var arena := Node2D.new()
	root.add_child(arena)

	var grass := MeadowGrassScene.instantiate() as MeadowGrassScript
	grass.position = Vector2(300.0, 385.0)
	grass.patch_width = 400.0 # spans x = 100..500
	grass.blade_spacing = 10.0
	grass.initial_size = MeadowGrassScript.GrowthSize.TALL
	grass.burn_duration = 0.45
	grass.fire_spread_radius = 28.0
	grass.max_spread_hops = 12
	arena.add_child(grass)
	await physics_frame

	# Carve a wide cut firebreak down the middle (x = 270..330) with drops disabled for setup.
	grass.drops_enabled = false
	grass.cut_at_world_x(300.0, 34.0, 1.0)
	grass.drops_enabled = true

	var herb_events := [0]
	var burn_events := [0]
	grass.herb_dropped.connect(func(_id: StringName, _qty: int, _p: Vector2) -> void:
		herb_events[0] += 1
	)
	grass.blades_burned.connect(func(cnt: int, _c: Vector2, _s: Node) -> void:
		burn_events[0] += cnt
	)

	# 1. Ignite the left side (x = 180) and simulate burn spread to completion.
	var ignited := grass.ignite_at_world_x(180.0, 20.0)
	_expect(ignited >= 2, "Direct fire ignition lights grass blades (ignited=%d)" % ignited)
	_expect(grass.get_burning_blade_count() >= 2, "Burning blades are tracked in active burn list")

	for _i in range(220):
		grass.step_physics(STEP)

	_expect(burn_events[0] > ignited, "Fire naturally spreads to neighboring uncut blades (ignited=%d burned=%d)" % [ignited, burn_events[0]])
	_expect(grass.get_charred_blade_count() >= burn_events[0], "Burned blades remain charred Size 0 stubble")
	_expect(herb_events[0] == 0, "Burning grass produces ZERO grass_herb drops")

	# Verify firebreak stopped fire from crossing to the right side (x > 360)!
	var right_intact := 0
	for i in range(grass.get_blade_count()):
		var bx := grass.global_position.x + grass.get_blade_local_x(i)
		if bx >= 360.0 and grass.get_blade_size(i) == MeadowGrassScript.GrowthSize.TALL and not grass.is_blade_charred(i):
			right_intact += 1
	_expect(right_intact >= 8, "Cut firebreak stops fire spread cleanly (right intact=%d)" % right_intact)
	_expect(grass.get_burning_blade_count() == 0 and not grass.is_physics_awake(), "Grass returns to sleep (0 ms CPU) once fire burns out")

	# 2. Nightly regrowth clears charred state and grows fresh green Size 1 blades!
	grass.advance_nights(1)
	_expect(grass.get_charred_blade_count() == 0, "Nightly regrowth clears charred ash back to fresh green grass")

	# 3. Verify Earth vs Fire spells interacting with MeadowGrass!
	# Reset right side & left side all to Size 3.
	grass.advance_nights(3)
	var target := _DummyFireTarget.new()
	target.position = Vector2(470.0, 351.0)
	target.collision_layer = 128
	target.collision_mask = 0
	var t_shape := CollisionShape2D.new()
	var t_rect := RectangleShape2D.new()
	t_rect.size = Vector2(18.0, 40.0)
	t_shape.shape = t_rect
	target.add_child(t_shape)
	arena.add_child(target)
	await physics_frame

	# 3a. Earth Rock projectile flies OVER grass WITHOUT igniting it AND still hits the target behind it!
	var earth_proj := SpecialProjectileScript.new()
	arena.add_child(earth_proj)
	earth_proj.set_element(ProgressionIds.MAGIC_ELEMENT_EARTH, &"earth_projectile")
	earth_proj.launch(Vector2(120.0, 351.0), Vector2.RIGHT, null, 15.0, 600.0, 1.0, 17.0, 129, 0.0)
	for _i in range(45):
		await physics_frame
	_expect(target.hits == 1, "Earth projectile passes unimpeded over MeadowGrass and hits target behind it")
	_expect(grass.get_burning_blade_count() == 0, "Earth projectile does NOT ignite MeadowGrass")

	# 3b. Fire I (Fireball) flies across grass, ignites a fiery trail, AND still hits target behind it!
	target.hits = 0
	var fire_proj := SpecialProjectileScript.new()
	arena.add_child(fire_proj)
	fire_proj.set_element(ProgressionIds.MAGIC_ELEMENT_FIRE, &"fire_1")
	fire_proj.launch(Vector2(120.0, 351.0), Vector2.RIGHT, null, 15.0, 600.0, 1.0, 17.0, 129, 0.0)
	for _i in range(45):
		await physics_frame
	_expect(target.hits == 1, "Fireball passes over MeadowGrass and still hits target behind it")
	_expect(grass.get_burning_blade_count() > 0 or grass.get_charred_blade_count() > 0, "Fire I (Fireball) ignites MeadowGrass")

	# 3c. Fire II (Flame Pillar) and Fire III (Burst) ignite fresh patches with ZERO herb drops!
	var g2 := MeadowGrassScene.instantiate() as MeadowGrassScript
	g2.position = Vector2(900.0, 385.0)
	g2.patch_width = 200.0
	g2.initial_size = MeadowGrassScript.GrowthSize.TALL
	arena.add_child(g2)
	var g3 := MeadowGrassScene.instantiate() as MeadowGrassScript
	g3.position = Vector2(1400.0, 385.0)
	g3.patch_width = 200.0
	g3.initial_size = MeadowGrassScript.GrowthSize.TALL
	arena.add_child(g3)
	await physics_frame

	var pillar := SpecialWallScript.new()
	arena.add_child(pillar)
	pillar.set_element(ProgressionIds.MAGIC_ELEMENT_FIRE, &"fire_2")
	pillar.launch(Vector2(900.0, 385.0), Vector2.RIGHT, null, 25.0, 0.0, 0.4, 0.15, Vector2(72.0, 20.0), Vector2(72.0, 140.0), 0.0, 129, 0.0)
	for _i in range(8):
		await physics_frame
	_expect(g2.get_burning_blade_count() > 0 or g2.get_charred_blade_count() > 0, "Fire II (Flame Pillar) ignites MeadowGrass")

	var burst := SpecialBurstScript.new()
	arena.add_child(burst)
	burst.set_element(ProgressionIds.MAGIC_ELEMENT_FIRE, &"fire_3")
	burst.launch(Vector2(1400.0, 385.0), null, 15.0, 200.0, 1, 0.1, 0.3, 128, 0.0, 0.0, 0.0)
	await physics_frame
	_expect(g3.get_burning_blade_count() > 0 or g3.get_charred_blade_count() > 0, "Fire III (Inferno Burst) ignites MeadowGrass")

	var any_loot_from_fire := false
	for child in arena.get_children():
		if child is WorldLootContainer:
			any_loot_from_fire = true
	_expect(not any_loot_from_fire, "Fire spells burning grass spawn ZERO loot containers")

	arena.queue_free()
	await process_frame


func _test_realtest1_consistent_lightweight_meadow_and_live_sword_cuts() -> void:
	var scene := RealTest1Scene.instantiate()
	root.add_child(scene)
	for _i in range(6):
		await physics_frame
		await process_frame

	# 1. Old static grass is cleanly removed from realtest1.
	var layer2 := scene.get_node_or_null("RealTest1Layer2")
	_expect(
		layer2 != null and layer2.get_node_or_null("TallMeadowGrass") == null,
		"Old static TallMeadowGrass strip is removed from RealTest1Layer2"
	)
	var props := scene.get_node_or_null("HandmadeProps")
	var old_weeds_found := false
	if props != null:
		for child in props.get_children():
			if child.name.begins_with("Weeds"):
				old_weeds_found = true
	_expect(not old_weeds_found, "Old static Weeds props are removed from RealTest1Props")

	# 2. Consistent, ultra-light MultiMesh MeadowGrass spans realtest1 edge-to-edge with 0 Sprite2Ds!
	var patches: Array[MeadowGrassScript] = []
	var total_grass_sprites := 0
	for child in scene.get_children():
		if child is MeadowGrassScript:
			var mg := child as MeadowGrassScript
			patches.append(mg)
			total_grass_sprites += _count_sprite_descendants(mg)
	_expect(patches.size() == 5, "realtest1.tscn uses 5 compact MultiMesh MeadowGrass segments (found %d)" % patches.size())
	_expect(total_grass_sprites == 0, "realtest1 MeadowGrass adds ZERO Sprite2D nodes (found %d)" % total_grass_sprites)

	patches.sort_custom(func(a: MeadowGrassScript, b: MeadowGrassScript) -> bool:
		return a.position.x < b.position.x
	)
	var min_x := INF
	var max_x := -INF
	var gaps_found := false
	for i in range(patches.size()):
		var p := patches[i]
		var left_e := p.position.x - p.patch_width * 0.5
		var right_e := p.position.x + p.patch_width * 0.5
		min_x = minf(min_x, left_e)
		max_x = maxf(max_x, right_e)
		if i > 0:
			var prev := patches[i - 1]
			var prev_right := prev.position.x + prev.patch_width * 0.5
			if left_e > prev_right + 2.0:
				gaps_found = true
	_expect(
		not gaps_found and min_x <= -4350.0 and max_x >= 2750.0,
		"MeadowGrass spans continuously across realtest1 from west edge to east edge (%.0f..%.0f)" % [min_x, max_x]
	)

	var west_edge := scene.get_node_or_null("MeadowGrassWestEdge") as MeadowGrassScript
	var east_edge := scene.get_node_or_null("MeadowGrassEastEdge") as MeadowGrassScript
	var yard := scene.get_node_or_null("MeadowGrassYard") as MeadowGrassScript
	_expect(west_edge != null and is_equal_approx(west_edge.get_average_size(), 3.0), "West edge starts full grown Size 3")
	_expect(east_edge != null and is_equal_approx(east_edge.get_average_size(), 3.0), "East edge starts full grown Size 3")
	_expect(yard != null and is_equal_approx(yard.get_average_size(), 1.0), "House yard starts trimmed Size 1")

	# 3. Measure 60 physics ticks across all 5 patches to guarantee ultra-light CPU cost (< 15 ms total for 60 ticks!).
	var t0 := Time.get_ticks_usec()
	for _tick in range(60):
		for p in patches:
			p.step_physics(STEP)
	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("MEADOW_GRASS_PERF_60_TICKS_MS=%.3f (patches=%d)" % [elapsed_ms, patches.size()])
	_expect(
		elapsed_ms < 15.0,
		"60 ticks across all 5 realtest1 MeadowGrass patches stay ultra-light (%.3f ms)" % elapsed_ms
	)

	# 4. Live wooden sword combo cuts grown edge blades cleanly in both directions with 0 combat side effects!
	var player := scene.get_node("Player") as Player
	if player.get_inventory().get_quantity(&"wooden_sword") == 0:
		player.get_inventory().add(&"wooden_sword", 1)
	var eq: Dictionary = player.player_equipment.equip(&"wooden_sword")
	_expect(bool(eq.get("success", false)), "Player equips wooden_sword in realtest1")

	var combat_contacts := [0]
	player.attack_hitbox.contact_registered.connect(func(_v: Node, _pos: Vector2) -> void:
		combat_contacts[0] += 1
	)
	var cut_totals := [0]
	west_edge.blades_cut.connect(func(cnt: int, _c: Vector2, _s: Node) -> void:
		cut_totals[0] += cnt
	)

	var moves := [
		{"state": "Attack1", "x": -3950.0, "left": false},
		{"state": "Attack2", "x": -3720.0, "left": true},
		{"state": "Attack3", "x": -3520.0, "left": false},
	]
	for mv in moves:
		var before_cuts: int = cut_totals[0]
		player.change_state(player.get_node("States/Idle") as PlayerState)
		player.velocity = Vector2.ZERO
		player.global_position = Vector2(float(mv["x"]), 385.0)
		player.apply_facing_left(bool(mv["left"]))
		await physics_frame
		var attack_state := player.get_node("States/" + String(mv["state"])) as PlayerComboAttackState
		player.change_state(attack_state)
		for _f in range(36):
			await physics_frame
			await process_frame
		_expect(
			cut_totals[0] > before_cuts,
			"Live sword %s (left=%s) cuts grown Size 3 blades in realtest1 (cut=%d)" % [
				mv["state"], str(mv["left"]), cut_totals[0] - before_cuts
			]
		)
	_expect(combat_contacts[0] == 0, "Live sword slashes on realtest1 grass trigger zero combat contact events")

	player.change_state(player.get_node("States/Idle") as PlayerState)
	scene.queue_free()
	await process_frame
