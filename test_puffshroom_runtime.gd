extends SceneTree

## Runtime coverage for the Puffshroom (kamikaze monster): identity, rush
## approach, fuse trigger and inflation, fuse defusal by damage, detonation
## (blast + poison cloud + no loot), death-before-detonation (loot, no cloud),
## cloud ticks, and the daytime hourly spawner.

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var world := Node2D.new()
	world.name = "PuffshroomRuntimeWorld"
	root.add_child(world)
	current_scene = world
	_add_floor(world)

	await _test_identity(world)
	await _test_animation_setup(world)
	await _test_rush_approach(world)
	await _test_fuse_trigger_and_defusal(world)
	await _test_detonation(world)
	await _test_chain_detonation(world)
	await _test_death_before_detonation(world)
	await _test_poison_cloud(world)
	await _test_hourly_spawner(world)
	await _test_item_catalog_and_loot_table()

	world.queue_free()
	await process_frame
	_finish()


func _test_identity(world: Node2D) -> void:
	var puffshroom := _spawn_puffshroom(world, Vector2(1000, 0))
	await process_frame
	_expect(puffshroom != null, "puffshroom scene instantiates")
	_expect(puffshroom is Monster, "puffshroom extends Monster")
	_expect(puffshroom.is_in_group("monster"), "puffshroom joins the monster group")
	_expect(puffshroom.is_in_group("attack_target"), "puffshroom joins attack_target")
	_expect(puffshroom.is_in_group("puffshroom"), "puffshroom joins its own count group")
	_expect(puffshroom.get_current_health() == 4.0, "puffshroom has 4 hp")
	_expect(not puffshroom.touch_damage_enabled, "puffshroom has no touch damage: the threat is the blast")
	_expect(
		String(puffshroom.progression_kill_reward_id) == "enemy_kill.puffshroom",
		"puffshroom awards its own kill reward"
	)
	puffshroom.queue_free()
	await process_frame


func _test_animation_setup(world: Node2D) -> void:
	var puffshroom := _spawn_puffshroom(world, Vector2(1100, 0))
	await process_frame
	var sprite := puffshroom.puffshroom_sprite as AnimatedSprite2D
	var frames := sprite.sprite_frames as SpriteFrames
	_expect(frames.has_animation(&"idle"), "earthball sheet wires an idle loop")
	_expect(frames.has_animation(&"alert"), "earthball sheet wires a one-shot alert")
	_expect(frames.has_animation(&"run"), "earthball sheet wires a run loop")
	_expect(frames.has_animation(&"fuse"), "green transformation is the pre-blast fuse animation")
	_expect(frames.has_animation(&"explode"), "earthball sheet wires the poison explosion")
	_expect(not frames.has_animation(&"poison_linger"), "there is no post-explosion animation loop")
	_expect(
		_get_sheet_frame_numbers(frames, &"idle") == [1, 2, 1, 3],
		"idle uses frames 1-2-1-3"
	)
	_expect(
		_get_sheet_frame_numbers(frames, &"alert") == [1, 4, 5, 6, 7, 8],
		"alert uses frames 1-4-5-6-7-8"
	)
	_expect(
		_get_sheet_frame_numbers(frames, &"run") == [9, 10, 11],
		"run loops frames 9-10-11"
	)
	_expect(
		_get_sheet_frame_numbers(frames, &"fuse") == range(12, 19),
		"green fuse sequence plays frames 12-18 before detonation"
	)
	_expect(
		_get_sheet_frame_numbers(frames, &"explode") == range(19, 27),
		"explosion plays cloud frames 19-26 in left-to-right sheet order"
	)
	_expect(frames.get_animation_loop(&"idle"), "idle loops")
	_expect(not frames.get_animation_loop(&"alert"), "alert plays once")
	_expect(frames.get_animation_loop(&"run"), "run loops")
	_expect(not frames.get_animation_loop(&"fuse"), "green fuse sequence plays once and holds its final pose")
	_expect(not frames.get_animation_loop(&"explode"), "explosion plays once")
	_expect(
		is_equal_approx(
			frames.get_frame_duration(&"explode", frames.get_frame_count(&"explode") - 1),
			5.0
		),
		"the last poison image is held longer for a readable cloud linger"
	)
	_expect(
		is_equal_approx(sprite.position.y, -40.0),
		"sprite cell bottom is aligned with the ground line (offset %s)" % sprite.position.y
	)
	puffshroom.velocity.x = -100.0
	puffshroom._update_sprite_facing()
	_expect(sprite.flip_h, "leftward running mirrors the directional run frames")
	puffshroom.velocity.x = 100.0
	puffshroom._update_sprite_facing()
	_expect(not sprite.flip_h, "rightward running restores the authored facing direction")

	puffshroom.set_physics_process(false)
	puffshroom._set_state(Puffshroom.State.ALERT, true)
	var ran_after_alert := await _await_until(
		func() -> bool: return sprite.animation == &"run",
		60
	)
	_expect(ran_after_alert, "the alert animation naturally transitions into the run loop")
	puffshroom.queue_free()
	await process_frame


func _test_rush_approach(world: Node2D) -> void:
	var puffshroom := _spawn_puffshroom(world, Vector2(1200, 0))
	var target := _spawn_stub_target(world, Vector2(1500, 0))
	_configure_puffshroom(puffshroom)
	await _step_frames(10)
	_expect(puffshroom.focus_target == target, "puffshroom focuses the nearby player stub")

	var start_distance := puffshroom.global_position.distance_to(target.global_position)
	await _step_frames(45)
	var end_distance := puffshroom.global_position.distance_to(target.global_position)
	_expect(end_distance < start_distance - 30.0, "alert state waddle-rushes toward the target")

	var is_alert := func() -> bool: return puffshroom.state == Puffshroom.State.ALERT
	_expect(is_alert.call(), "mid-range approach keeps the alert rush state")
	_cleanup_nodes([target, puffshroom])
	await process_frame


func _test_fuse_trigger_and_defusal(world: Node2D) -> void:
	var puffshroom := _spawn_puffshroom(world, Vector2(1800, 0))
	var target := _spawn_stub_target(world, Vector2(1860, 0))
	_configure_puffshroom(puffshroom)
	await _step_frames(5)

	var is_fusing := func() -> bool: return puffshroom.state == Puffshroom.State.FUSE
	var fusing := await _await_until(is_fusing, 300)
	_expect(fusing, "close target lights the fuse")
	_expect(
		puffshroom.puffshroom_sprite.animation == &"fuse",
		"fuse starts the green transformation before the explosion"
	)

	await _step_frames(12)
	var progress_before_hit: float = puffshroom.fuse_progress
	_expect(progress_before_hit > 0.0, "fuse progress builds while inflating")
	_expect(puffshroom.body_visual.scale.x > 1.05, "fuse visibly inflates the body")

	puffshroom.take_damage(1.0, puffshroom.global_position + Vector2(30, 0), target, 0.0)
	await _step_frames(2)
	_expect(
		puffshroom.fuse_progress < progress_before_hit,
		"a hit during the fuse deflates the progress"
	)
	_expect(puffshroom.get_current_health() < 4.0, "puffshroom registers the interrupting damage")

	var refusing := await _await_until(func() -> bool:
		return puffshroom.state == Puffshroom.State.FUSE and not puffshroom.hurt_stagger_timer > 0.0,
		300)
	_expect(refusing, "defused puffshroom re-lights its fuse")
	_expect(_spore_cloud_count() == 0, "no poison cloud while the puffshroom is alive")
	_cleanup_nodes([target, puffshroom])
	_clear_clouds()
	await process_frame


func _test_detonation(world: Node2D) -> void:
	var puffshroom := _spawn_puffshroom(world, Vector2(2200, 0))
	var near_target := _spawn_stub_target(world, Vector2(2280, 0))
	var far_target := _spawn_stub_target(world, Vector2(1900, 0))
	var known_containers := _collect_loot_containers(world)
	_configure_puffshroom(puffshroom)
	await _step_frames(5)

	var is_fusing := func() -> bool: return puffshroom.state == Puffshroom.State.FUSE
	var fusing := await _await_until(is_fusing, 300)
	_expect(fusing, "detonation test reaches the fuse state")

	puffshroom.fuse_progress = 0.99
	var detonated := await _await_until(func() -> bool: return puffshroom.dead, 120)
	_expect(detonated, "the fuse ends in a self-detonation")
	_expect(
		puffshroom.puffshroom_sprite.animation == &"explode"
		and puffshroom.puffshroom_sprite.is_playing(),
		"self-detonation starts the one-shot explosion animation"
	)

	await _step_frames(4)
	_expect(near_target.hits.size() > 0, "blast damages targets inside the radius")
	var blast_hit := false
	for hit in near_target.hits:
		if is_equal_approx(float(hit[0]), puffshroom.blast_damage):
			blast_hit = true
	_expect(blast_hit, "blast deals its configured damage")
	_expect(far_target.hits.is_empty(), "far target takes no blast damage")
	_expect(_spore_cloud_count() >= 1, "detonation leaves a lingering poison cloud")
	var explosion_finished := await _await_until(
		func() -> bool: return not puffshroom.puffshroom_sprite.is_playing(),
		240
	)
	_expect(explosion_finished, "the explosion plays once without transitioning to another animation")
	_expect(
		_get_sheet_frame_numbers(
			puffshroom.puffshroom_sprite.sprite_frames,
			&"explode"
		)[puffshroom.puffshroom_sprite.frame] == 26,
		"the completed explosion holds its final cloud frame"
	)
	await _step_frames(8)
	_expect(
		puffshroom.puffshroom_sprite.animation == &"explode"
		and not puffshroom.puffshroom_sprite.is_playing()
		and not puffshroom.death_cleanup_started,
		"the cloud frame stays still and visible before the fade"
	)
	var cleanup_started := await _await_until(func() -> bool:
		return puffshroom.death_cleanup_started,
		120
	)
	_expect(cleanup_started, "the final cloud image lingers before death cleanup begins")
	var fresh_containers := _find_new_loot_containers(world, known_containers)
	_expect(fresh_containers.is_empty(), "self-detonation drops no loot")
	_cleanup_nodes([near_target, far_target] + fresh_containers + [puffshroom])
	_clear_clouds()
	await process_frame


func _test_chain_detonation(world: Node2D) -> void:
	var prime := _spawn_puffshroom(world, Vector2(3000, 0))
	var chained := _spawn_puffshroom(world, Vector2(3090, 0))
	var outside := _spawn_puffshroom(world, Vector2(3450, 0))
	var target := _spawn_stub_target(world, Vector2(2960, 0))
	_configure_puffshroom(prime)
	_configure_puffshroom(chained)
	_configure_puffshroom(outside)
	# Freeze the siblings so only the chain mechanic can kill them: the stub is
	# outside their fuse trigger range and they cannot walk into it.
	chained.alert_ground_speed = 0.001
	outside.alert_ground_speed = 0.001
	chained.fuse_creep_speed = 0.001
	outside.fuse_creep_speed = 0.001
	await _step_frames(5)

	var is_fusing := func() -> bool: return prime.state == Puffshroom.State.FUSE
	var fusing := await _await_until(is_fusing, 300)
	_expect(fusing, "chain test: prime reaches its fuse")
	_expect(not chained.dead, "chain test: sibling is alive before the blast")

	prime.fuse_progress = 0.99
	var prime_dead := await _await_until(func() -> bool: return prime.dead, 120)
	_expect(prime_dead, "chain test: prime detonates")

	var chained_dead := await _await_until(func() -> bool: return chained.dead, 120)
	_expect(chained_dead, "a sibling inside the blast radius is chain-lit and detonates")
	_expect(not outside.dead, "a puffshroom outside the blast radius is left alone")
	await _step_frames(4)
	_expect(_spore_cloud_count() >= 2, "the chain leaves one poison cloud per puffshroom")
	_cleanup_nodes([prime, chained, outside, target])
	_clear_clouds()
	await process_frame


func _test_death_before_detonation(world: Node2D) -> void:
	var puffshroom := _spawn_puffshroom(world, Vector2(2600, 0))
	var killer := _spawn_stub_target(world, Vector2(3200, 0))
	_configure_puffshroom(puffshroom)
	await _step_frames(4)

	var caps := puffshroom.get_inventory().get_quantity(&"toxic_puff_sac")
	_expect(caps >= 1, "puffshroom pre-rolls toxic puff sacs into its inventory")
	var known_containers := _collect_loot_containers(world)

	var death_record := {"died": false}
	puffshroom.died.connect(func(_monster: Node) -> void: death_record["died"] = true)
	puffshroom.take_damage(999.0, killer.global_position, killer, 0.0)
	_expect(death_record["died"], "lethal damage emits died")
	_expect(puffshroom.dead, "lethal damage marks the puffshroom dead")
	_expect(_spore_cloud_count() == 0, "death before detonation spawns no poison cloud")
	_expect(
		puffshroom.puffshroom_sprite.animation != &"explode",
		"killing it before the fuse does not show its poison explosion"
	)

	await _step_frames(6)
	var fresh_containers := _find_new_loot_containers(world, known_containers)
	_expect(not fresh_containers.is_empty(), "defused puffshroom drops its loot")
	if not fresh_containers.is_empty():
		_expect(
			fresh_containers[0].get_inventory().get_quantity(&"toxic_puff_sac") == caps,
			"dropped loot matches the rolled toxic puff sacs"
		)
	_cleanup_nodes([killer] + fresh_containers + [puffshroom])
	_clear_clouds()
	await process_frame


func _test_poison_cloud(world: Node2D) -> void:
	var victim := _spawn_stub_target(world, Vector2(3400, 0))
	var slime := _spawn_slime(world, Vector2(3420, 0))
	var cloud_scene: PackedScene = load("res://scenes/monsters/poison_cloud.tscn")
	var cloud := cloud_scene.instantiate() as PoisonCloud
	world.add_child(cloud)
	cloud.global_position = Vector2(3400, 0)
	await process_frame

	var slime_hp_before := slime.get_current_health()
	await _step_frames(40)
	_expect(victim.hits.size() >= 1, "poison cloud ticks damage on the standing target")
	# The slime's own touch damage also lands on the stub; assert the cloud's
	# tick amount specifically.
	var cloud_tick := false
	for hit in victim.hits:
		if is_equal_approx(float(hit[0]), cloud.damage_per_tick):
			cloud_tick = true
	_expect(cloud_tick, "poison ticks deal their configured damage")
	_expect(
		is_equal_approx(slime.get_current_health(), slime_hp_before),
		"poison cloud never damages monsters"
	)
	_cleanup_nodes([victim, slime, cloud])
	await process_frame


func _test_hourly_spawner(world: Node2D) -> void:
	var spawner := PuffshroomHourlySpawner.new()
	spawner.name = "TestPuffshroomSpawner"
	spawner.spawn_chance_per_hour = 1.0
	spawner.max_live_puffshrooms = 1
	spawner.active_window_start_hour = 6
	spawner.active_window_end_hour = 19
	spawner.scene_min_x = -800.0
	spawner.scene_max_x = 800.0
	world.add_child(spawner)
	await process_frame

	_expect(spawner.try_spawn_for_hour(22) == null, "night hours stay outside the daytime window")
	var first := spawner.try_spawn_for_hour(12)
	_expect(first != null, "day hour blooms a puffshroom")
	_expect(spawner.try_spawn_for_hour(12) == null, "the same game hour never attempts twice")
	_expect(spawner.try_spawn_for_hour(13) == null, "the live cap stops further blooms")
	if first != null:
		_expect(
			first.global_position.y == spawner.ground_y,
			"spawned puffshroom rests on the yard ground line"
		)
		first.queue_free()
	spawner.queue_free()
	await process_frame


func _test_item_catalog_and_loot_table() -> void:
	var catalog := ItemCatalog.new()
	_expect(catalog.load_definitions(), "item catalog loads with the toxic puff sac")
	_expect(catalog.has_item(&"toxic_puff_sac"), "catalog registers toxic_puff_sac")

	var table: LootTableDefinition = load("res://data/loot_tables/puffshroom_loot_table.tres")
	_expect(table != null, "puffshroom loot table loads")
	if table != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20260927
		var rolled := table.roll_loot(rng)
		_expect(rolled.has("toxic_puff_sac"), "loot table rolls toxic puff sacs")
		if rolled.has("toxic_puff_sac"):
			var quantity := int(rolled["toxic_puff_sac"])
			_expect(quantity >= 1 and quantity <= 2, "sac roll respects its quantity range")

	var reward: XPRewardDefinition = load("res://data/progression/xp_rewards/puffshroom_kill.tres")
	_expect(reward != null, "puffshroom kill reward resource loads")
	if reward != null:
		_expect(String(reward.id) == "enemy_kill.puffshroom", "kill reward keeps its canonical id")


# Helpers ---------------------------------------------------------------------

func _configure_puffshroom(puffshroom: Puffshroom) -> void:
	puffshroom.decision_interval_seconds = 0.05
	puffshroom.state_commit_seconds = 0.0
	puffshroom.minimum_state_seconds = 0.1
	puffshroom.focus_refresh_seconds = 0.05
	puffshroom.charm_hop_interval_seconds = 30.0
	puffshroom.fuse_creep_hop_interval_seconds = 30.0
	puffshroom.fuse_seconds = 0.8
	puffshroom.rng.seed = 20260927


func _spawn_puffshroom(world: Node2D, spawn_position: Vector2) -> Puffshroom:
	var scene: PackedScene = load("res://scenes/monsters/puffshroom.tscn")
	var puffshroom := scene.instantiate() as Puffshroom
	world.add_child(puffshroom)
	puffshroom.global_position = spawn_position
	return puffshroom


func _spawn_slime(world: Node2D, spawn_position: Vector2) -> Slime:
	var scene: PackedScene = load("res://scenes/monsters/slime.tscn")
	var slime := scene.instantiate() as Slime
	world.add_child(slime)
	slime.global_position = spawn_position
	return slime


func _spawn_stub_target(world: Node2D, spawn_position: Vector2) -> StubPuffshroomTarget:
	var target := StubPuffshroomTarget.new()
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


func _spore_cloud_count() -> int:
	return get_nodes_in_group("poison_cloud").size()


func _clear_clouds() -> void:
	for cloud in get_nodes_in_group("poison_cloud"):
		if cloud != null and is_instance_valid(cloud):
			cloud.queue_free()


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


func _get_sheet_frame_numbers(frames: SpriteFrames, animation_name: StringName) -> Array[int]:
	var result: Array[int] = []
	for frame_index in frames.get_frame_count(animation_name):
		var atlas := frames.get_frame_texture(animation_name, frame_index) as AtlasTexture
		if atlas == null:
			result.append(-1)
			continue
		var sheet_column := int(atlas.region.position.x / 80.0)
		var sheet_row := int(atlas.region.position.y / 80.0)
		result.append(sheet_row * 6 + sheet_column + 1)
	return result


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
		print("PUFFSHROOM_RUNTIME_OK")
	else:
		for failure in failures:
			push_error("PUFFSHROOM TEST FAILURE: " + failure)
		print("PUFFSHROOM_RUNTIME_FAILED (%d)" % failures.size())
	quit(1 if not failures.is_empty() else 0)


class StubPuffshroomTarget extends CharacterBody2D:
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
