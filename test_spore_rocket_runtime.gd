extends SceneTree

## Runtime coverage for the Spore Rocket: identity, perception -> windup ->
## launch, missile homing with limited turn rate, impact blast on a player,
## terrain impact, flight timeout, ground-kill loot vs air-kill suppression,
## and the daytime hourly spawner.

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var world := Node2D.new()
	world.name = "SporeRocketRuntimeWorld"
	root.add_child(world)
	current_scene = world
	_add_floor(world)

	await _test_identity(world)
	await _test_perception_and_launch(world)
	await _test_missile_homing(world)
	await _test_impact_on_player(world)
	await _test_terrain_impact(world)
	await _test_flight_timeout(world)
	await _test_ground_kill_loot(world)
	await _test_air_kill_no_blast(world)
	await _test_hourly_spawner(world)
	await _test_item_catalog_and_loot_table()

	world.queue_free()
	await process_frame
	_finish()


func _test_identity(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(1000, 0))
	await process_frame
	_expect(rocket != null, "spore rocket scene instantiates")
	_expect(rocket is Monster, "spore rocket extends Monster")
	_expect(rocket.is_in_group("monster"), "spore rocket joins the monster group")
	_expect(rocket.is_in_group("attack_target"), "spore rocket joins attack_target")
	_expect(rocket.is_in_group("spore_rocket"), "spore rocket joins its own count group")
	_expect(rocket.get_current_health() == 3.0, "spore rocket has 3 hp")
	_expect(not rocket.touch_damage_enabled, "spore rocket has no touch damage: the threat is the impact")
	_expect(
		String(rocket.progression_kill_reward_id) == "enemy_kill.spore_rocket",
		"spore rocket awards its own kill reward"
	)
	rocket.queue_free()
	await process_frame


func _test_perception_and_launch(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(1400, 0))
	var target := _spawn_stub_target(world, Vector2(1700, 0))
	# Checked before any physics frame runs: the planted rocket starts dormant.
	_expect(rocket.phase == SporeRocket.Phase.DORMANT, "rocket starts dormant")
	_configure_rocket(rocket)
	await process_frame

	var is_flying := func() -> bool:
		return rocket.phase == SporeRocket.Phase.LAUNCH or rocket.phase == SporeRocket.Phase.FLY
	var launched := await _await_until(is_flying, 300)
	_expect(launched, "perceiving the player triggers the launch sequence")

	await _step_frames(5)
	_expect(rocket.velocity.y < -100.0, "the rocket launches upward")
	_expect(rocket.global_position.y < 0.0, "the rocket leaves the ground")
	_expect(rocket.collision_mask == 3, "flight collides only with terrain and players/NPCs")
	_cleanup_nodes([target, rocket])
	await process_frame


func _test_missile_homing(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(2000, 0))
	# Target to the right and within perception range: the rocket launches
	# straight up, then must turn toward it.
	var target := _spawn_stub_target(world, Vector2(2300, 0))
	_configure_rocket(rocket)
	await process_frame

	var is_flying := func() -> bool:
		return rocket.phase == SporeRocket.Phase.FLY
	var flying := await _await_until(is_flying, 300)
	_expect(flying, "launch transitions into homing flight")

	await _step_frames(20)
	_expect(rocket.velocity.x > 100.0, "the rocket turns from vertical toward its target")
	_expect(absf(rocket.body_visual.rotation) > 0.3, "the body visually rotates with the flight direction")
	var hit_or_near := await _await_until(func() -> bool: return rocket.dead or rocket.global_position.distance_to(target.global_position) < 120.0, 240)
	_expect(hit_or_near, "the rocket b-lines toward the target")
	_cleanup_nodes([target, rocket])
	_clear_bursts()
	await process_frame


func _test_impact_on_player(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(2800, 0))
	# 300px away: within homing reach but outside the missile's turning circle,
	# so it can actually reach the target instead of orbiting it.
	var target := _spawn_stub_target(world, Vector2(3100, 0))
	var far_target := _spawn_stub_target(world, Vector2(2400, 0))
	var known_containers := _collect_loot_containers(world)
	var known_bursts := _collect_bursts(world)
	_configure_rocket(rocket)
	await process_frame

	var detonated := await _await_until(func() -> bool: return rocket.dead, 600)
	_expect(detonated, "impact with the player detonates the rocket")

	await _step_frames(4)
	var blast_hit := false
	for hit in target.hits:
		if is_equal_approx(float(hit[0]), rocket.blast_damage):
			blast_hit = true
	_expect(blast_hit, "the impact blast deals its big configured damage")
	_expect(far_target.hits.is_empty(), "a target outside the blast radius is untouched")
	_expect(_count_new_bursts(world, known_bursts) >= 1, "impact spawns the impact burst visual")
	_expect(_find_new_loot_containers(world, known_containers).is_empty(), "an impact leaves no loot behind")
	_cleanup_nodes([target, far_target, rocket])
	_clear_bursts()
	await process_frame


func _test_terrain_impact(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(3200, 0))
	var target := _spawn_stub_target(world, Vector2(3600, 0))
	var ceiling := StaticBody2D.new()
	ceiling.collision_layer = 1
	var ceiling_shape := CollisionShape2D.new()
	var ceiling_rect := RectangleShape2D.new()
	ceiling_rect.size = Vector2(1200, 40)
	ceiling_shape.shape = ceiling_rect
	ceiling.add_child(ceiling_shape)
	world.add_child(ceiling)
	ceiling.global_position = Vector2(3200, -140)
	_configure_rocket(rocket)
	await process_frame

	var detonated := await _await_until(func() -> bool: return rocket.dead, 600)
	_expect(detonated, "flying into terrain detonates the rocket")
	_expect(target.hits.is_empty(), "no player was near the terrain impact")
	rocket.queue_free()
	ceiling.queue_free()
	_clear_bursts()
	await process_frame


func _test_flight_timeout(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(3800, 0))
	var target := _spawn_stub_target(world, Vector2(4150, 0))
	_configure_rocket(rocket)
	rocket.flight_timeout_seconds = 1.0
	await process_frame

	var is_flying := func() -> bool:
		return rocket.phase == SporeRocket.Phase.LAUNCH or rocket.phase == SporeRocket.Phase.FLY
	var launched := await _await_until(is_flying, 300)
	_expect(launched, "timeout test: rocket launches")

	target.queue_free()
	var detonated := await _await_until(func() -> bool: return rocket.dead, 600)
	_expect(detonated, "a rocket that never hits anything self-detonates on timeout")
	_cleanup_nodes([rocket])
	_clear_bursts()
	await process_frame


func _test_ground_kill_loot(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(4200, 0))
	var killer := _spawn_stub_target(world, Vector2(4700, 0))
	_configure_rocket(rocket)
	await _step_frames(4)

	var sacs := rocket.get_inventory().get_quantity(&"toxic_puff_sac")
	_expect(sacs >= 1, "rocket pre-rolls toxic puff sacs into its inventory")
	var known_containers := _collect_loot_containers(world)
	var known_bursts := _collect_bursts(world)

	var death_record := {"died": false}
	rocket.died.connect(func(_monster: Node) -> void: death_record["died"] = true)
	rocket.take_damage(999.0, killer.global_position, killer, 0.0)
	_expect(death_record["died"], "lethal ground damage emits died")
	_expect(rocket.dead, "lethal ground damage marks the rocket dead")
	_expect(_count_new_bursts(world, known_bursts) == 0, "a defused rocket explodes nowhere")

	await _step_frames(6)
	var fresh_containers := _find_new_loot_containers(world, known_containers)
	_expect(not fresh_containers.is_empty(), "a defused ground rocket drops its loot")
	if not fresh_containers.is_empty():
		_expect(
			fresh_containers[0].get_inventory().get_quantity(&"toxic_puff_sac") == sacs,
			"dropped loot matches the rolled toxic puff sacs"
		)
	_cleanup_nodes([killer] + fresh_containers + [rocket])
	await process_frame


func _test_air_kill_no_blast(world: Node2D) -> void:
	var rocket := _spawn_rocket(world, Vector2(4600, 0))
	var shooter := _spawn_stub_target(world, Vector2(4850, 0))
	_configure_rocket(rocket)
	await process_frame

	var is_flying := func() -> bool:
		return rocket.phase == SporeRocket.Phase.LAUNCH or rocket.phase == SporeRocket.Phase.FLY
	var launched := await _await_until(is_flying, 300)
	_expect(launched, "air-kill test: rocket launches")

	var known_bursts := _collect_bursts(world)
	var known_containers := _collect_loot_containers(world)
	rocket.take_damage(999.0, rocket.global_position + Vector2(20, 0), shooter, 0.0)
	_expect(rocket.dead, "shooting the rocket down in flight kills it")
	await _step_frames(4)
	_expect(_count_new_bursts(world, known_bursts) == 0, "an air kill never explodes")
	_expect(_find_new_loot_containers(world, known_containers).is_empty(), "an air kill drops no loot")
	_cleanup_nodes([shooter, rocket])
	_clear_bursts()
	await process_frame


func _test_hourly_spawner(world: Node2D) -> void:
	var spawner := SporeRocketHourlySpawner.new()
	spawner.name = "TestSporeRocketSpawner"
	spawner.spawn_chance_per_hour = 1.0
	spawner.max_live_spore_rockets = 1
	spawner.active_window_start_hour = 6
	spawner.active_window_end_hour = 19
	spawner.scene_min_x = -800.0
	spawner.scene_max_x = 800.0
	world.add_child(spawner)
	await process_frame

	_expect(spawner.try_spawn_for_hour(22) == null, "night hours stay outside the daytime window")
	var first := spawner.try_spawn_for_hour(12)
	_expect(first != null, "day hour blooms a spore rocket")
	_expect(spawner.try_spawn_for_hour(12) == null, "the same game hour never attempts twice")
	_expect(spawner.try_spawn_for_hour(13) == null, "the live cap stops further blooms")
	if first != null:
		first.queue_free()
	spawner.queue_free()
	await process_frame


func _test_item_catalog_and_loot_table() -> void:
	var table: LootTableDefinition = load("res://data/loot_tables/spore_rocket_loot_table.tres")
	_expect(table != null, "spore rocket loot table loads")
	if table != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20260927
		var rolled := table.roll_loot(rng)
		_expect(rolled.has("toxic_puff_sac"), "loot table rolls toxic puff sacs")

	var reward: XPRewardDefinition = load("res://data/progression/xp_rewards/spore_rocket_kill.tres")
	_expect(reward != null, "spore rocket kill reward resource loads")
	if reward != null:
		_expect(String(reward.id) == "enemy_kill.spore_rocket", "kill reward keeps its canonical id")


# Helpers ---------------------------------------------------------------------

func _configure_rocket(rocket: SporeRocket) -> void:
	rocket.focus_refresh_seconds = 0.05
	rocket.windup_seconds = 0.05
	rocket.launch_duration_seconds = 0.1
	rocket.flight_turn_rate = 3.4
	rocket.flight_timeout_seconds = 4.0
	rocket.rng.seed = 20260927


func _spawn_rocket(world: Node2D, spawn_position: Vector2) -> SporeRocket:
	var scene: PackedScene = load("res://scenes/monsters/spore_rocket.tscn")
	var rocket := scene.instantiate() as SporeRocket
	world.add_child(rocket)
	rocket.global_position = spawn_position
	return rocket


func _spawn_stub_target(world: Node2D, spawn_position: Vector2) -> StubSporeRocketTarget:
	var target := StubSporeRocketTarget.new()
	world.add_child(target)
	target.global_position = spawn_position
	return target


func _add_floor(world: Node2D) -> void:
	var floor_body := StaticBody2D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(12000, 100)
	shape.shape = rectangle
	floor_body.add_child(shape)
	world.add_child(floor_body)
	floor_body.global_position = Vector2(0, 50)


func _collect_bursts(world: Node2D) -> Array:
	var bursts: Array = []
	for child in world.get_children():
		if child is ImpactBurst:
			bursts.append(child)
	return bursts


func _count_new_bursts(world: Node2D, known: Array) -> int:
	var fresh := 0
	for child in world.get_children():
		if child is ImpactBurst and not known.has(child):
			fresh += 1
	return fresh


func _clear_bursts() -> void:
	for burst in get_nodes_in_group("impact_burst"):
		if burst != null and is_instance_valid(burst):
			burst.queue_free()


func _collect_loot_containers(world: Node2D) -> Array:
	var containers: Array = []
	for child in world.get_children():
		if child is WorldLootContainer:
			containers.append(child)
	return containers


func _find_new_loot_containers(world: Node2D, known: Array) -> Array:
	var fresh: Array = []
	for child in world.get_children():
		if child is WorldLootContainer and not known.has(child) and not child.is_queued_for_deletion():
			fresh.append(child)
	return fresh


func _step_frames(frame_count: int) -> void:
	for index in frame_count:
		await physics_frame


func _await_until(predicate: Callable, max_frames: int) -> bool:
	for index in max_frames:
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()


func _cleanup_nodes(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("SPORE_ROCKET_RUNTIME_OK")
	else:
		for failure in failures:
			push_error("SPORE ROCKET TEST FAILURE: " + failure)
		print("SPORE_ROCKET_RUNTIME_FAILED (%d)" % failures.size())
	quit(1 if not failures.is_empty() else 0)


class StubSporeRocketTarget extends CharacterBody2D:
	var hits: Array = []

	func _init() -> void:
		add_to_group("player")
		collision_layer = 2
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 10.0
		shape.shape = circle
		add_child(shape)

	func take_damage(amount: float, _source_position: Vector2, source: Node, _knockout: float) -> void:
		hits.append([amount, source])

	func get_current_health() -> float:
		return 20.0
