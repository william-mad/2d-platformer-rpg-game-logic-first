extends SceneTree

## Runtime coverage for the Sporeling monster: identity, state transitions,
## both attack patterns (cap slam shockwave + spore puff fan), hurt-cancel,
## death loot/drop, and the night-window hourly spawner.

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var world := Node2D.new()
	world.name = "SporelingRuntimeWorld"
	root.add_child(world)
	current_scene = world
	_add_floor(world)

	await _test_identity(world)
	await _test_size_scaling(world)
	await _test_state_transitions(world)
	await _test_cap_slam(world)
	await _test_spore_puff(world)
	await _test_projectile_blocked_by_wall(world)
	await _test_hurt_cancels_windup(world)
	await _test_death_loot_and_drop(world)
	await _test_hourly_spawner(world)
	await _test_item_catalog_and_loot_table()

	world.queue_free()
	await process_frame
	_finish()


func _test_identity(world: Node2D) -> void:
	var sporeling := _spawn_sporeling(world, Vector2(1200, 0))
	await process_frame
	_expect(sporeling != null, "sporeling scene instantiates")
	_expect(sporeling is Monster, "sporeling extends Monster")
	_expect(sporeling.is_in_group("monster"), "sporeling joins the monster group")
	_expect(sporeling.is_in_group("attack_target"), "sporeling joins attack_target")
	_expect(sporeling.is_in_group("sporeling"), "sporeling joins its own count group")
	_expect(sporeling.get_current_health() == 10.0, "sporeling has 10 hp")
	_expect(
		String(sporeling.progression_kill_reward_id) == "enemy_kill.sporeling",
		"sporeling awards its own kill reward"
	)
	sporeling.queue_free()
	await process_frame


func _test_size_scaling(world: Node2D) -> void:
	var small := _spawn_sporeling(world, Vector2(4400, 0), 1.0)
	var medium := _spawn_sporeling(world, Vector2(4600, 0), 2.0)
	var large := _spawn_sporeling(world, Vector2(4800, 0), 3.0)
	await _step_frames(2)

	_expect(small.get_current_health() == 10.0, "smallest sporeling keeps its authored hp pool")
	_expect(medium.get_current_health() == 40.0, "2x size sporeling has 4x the hp pool")
	_expect(large.get_current_health() == 90.0, "3x size sporeling has 9x the hp pool")
	_expect(is_equal_approx(medium._get_progression_xp_scale(), 2.0), "2x size sporeling awards 2x xp")
	_expect(is_equal_approx(large._get_progression_xp_scale(), 3.0), "3x size sporeling awards 3x xp")

	var large_capsule := large.body_collision.shape as CapsuleShape2D
	_expect(
		large_capsule != null and is_equal_approx(large_capsule.radius, 54.0) and is_equal_approx(large_capsule.height, 120.0),
		"3x size sporeling scales its body capsule"
	)
	var small_capsule := small.body_collision.shape as CapsuleShape2D
	_expect(
		small_capsule != null and is_equal_approx(small_capsule.radius, 18.0) and is_equal_approx(small_capsule.height, 40.0),
		"larger siblings never resize the small sporeling's capsule"
	)
	_expect(
		small.body_collision.shape != large.body_collision.shape,
		"each sporeling owns its own collision shapes"
	)
	_expect(is_equal_approx(medium.touch_damage, 2.0), "2x size sporeling deals 2x touch damage")
	_expect(is_equal_approx(large.touch_damage, 3.0), "3x size sporeling deals 3x touch damage")
	_expect(is_equal_approx(large.slam_shockwave_damage, 4.5), "3x size sporeling deals 3x shockwave damage")
	_expect(is_equal_approx(medium.slam_windup_seconds, 0.8), "2x size sporeling winds up its slam 2x longer")
	_expect(is_equal_approx(large.slam_windup_seconds, 1.2), "3x size sporeling winds up its slam 3x longer")
	_expect(is_equal_approx(large.slam_charge_seconds, 1.8), "3x size sporeling charges its burst 3x longer")
	_expect(is_equal_approx(large.slam_shockwave_radius, 285.0), "3x size sporeling bursts a 3x wider shockwave")
	_expect(is_equal_approx(large.slam_shockwave_visual_seconds, 2.1), "3x size sporeling's wave expands 3x slower")
	var ring_max_radius := 0.0
	for ring_point in large.shockwave_range_ring.points:
		ring_max_radius = maxf(ring_max_radius, ring_point.length())
	_expect(
		is_equal_approx(ring_max_radius, 285.0),
		"the limit ring is drawn exactly at the shockwave damage radius"
	)
	var large_touch := large.touch_damage_shape.shape as CircleShape2D
	_expect(
		large_touch != null and is_equal_approx(large_touch.radius, 90.0),
		"3x size sporeling scales its touch damage radius"
	)
	# Let the spawn transition squish settle so the visual reads its rest pose.
	await _step_frames(25)
	_expect(
		is_equal_approx(large.body_visual.scale.x, 3.0) and is_equal_approx(large.body_visual.scale.y, 3.0),
		"3x size sporeling scales its body visual"
	)
	_expect(
		is_equal_approx(large.hp_bar.offset_top, -174.0) and is_equal_approx(large.hp_bar.offset_left, -78.0),
		"3x size sporeling lifts and widens its hp bar"
	)

	large._apply_visual_squish(1.16, 0.8, Color.WHITE)
	_expect(
		is_equal_approx(large.body_visual.scale.y, 2.4) and large.body_visual.position == Vector2.ZERO,
		"windup squash contracts a large sporeling toward its grounded base"
	)
	large._restore_visual_shape()

	large.take_damage(89.0, large.global_position + Vector2(30, 0), small, 0.0)
	_expect(is_equal_approx(large.get_current_health(), 1.0), "3x size sporeling survives 89 damage")
	var known_containers := _collect_loot_containers(world)
	large.take_damage(1.0, large.global_position + Vector2(30, 0), small, 0.0)
	_expect(large.dead, "3x size sporeling dies to its 90th damage point")
	await _step_frames(6)
	for leftover in _find_new_loot_containers(world, known_containers):
		leftover.queue_free()
	await _step_frames(2)

	# Every size must settle onto the same ground line.
	var grounded := _spawn_sporeling(world, Vector2(5300, 0), 1.0)
	var grounded_medium := _spawn_sporeling(world, Vector2(5400, 0), 2.0)
	var grounded_large := _spawn_sporeling(world, Vector2(5560, 0), 3.0)
	await _step_frames(30)
	for rest_candidate: Sporeling in [grounded, grounded_medium, grounded_large]:
		_expect(rest_candidate.is_on_floor(), "size %.1f sporeling rests on the floor" % rest_candidate.size_scale)
	_expect(
		is_equal_approx(grounded.global_position.y, grounded_large.global_position.y)
		and is_equal_approx(grounded_medium.global_position.y, grounded_large.global_position.y),
		"all sporeling sizes rest at the same ground line"
	)

	# Spore projectiles inherit the linear damage scale of their shooter.
	var puff_stub := _spawn_stub_target(world, Vector2(5750, 0))
	grounded_large.focus_target = puff_stub
	grounded_large._start_attack(Sporeling.Attack.PUFF)
	var fan_spawned := await _await_until(func() -> bool: return _spore_count() >= grounded_large.puff_projectile_count, 120)
	_expect(fan_spawned, "3x size sporeling fires its spore fan")
	if fan_spawned:
		var spore: SporeProjectile = get_nodes_in_group("spore_projectile")[0]
		_expect(is_equal_approx(spore.damage, 1.5), "3x size sporeling's spores deal 3x damage")
	_clear_spores()
	_cleanup_nodes([grounded, grounded_medium, grounded_large, puff_stub])
	await process_frame

	var seeded_scene: PackedScene = load("res://scenes/monsters/sporeling.tscn")
	var seeded := seeded_scene.instantiate() as Sporeling
	seeded.rng.seed = 20260924
	world.add_child(seeded)
	seeded.global_position = Vector2(5000, 0)
	await process_frame
	_expect(
		seeded.size_scale >= 1.0 and seeded.size_scale <= 3.0,
		"randomized size stays inside the authored range"
	)
	_expect(
		seeded.get_current_health() == 10.0 * seeded.size_scale * seeded.size_scale,
		"randomized sporeling scales its hp pool with the square of its size"
	)
	_cleanup_nodes([small, medium, large, seeded])
	await process_frame


func _test_state_transitions(world: Node2D) -> void:
	var sporeling := _spawn_sporeling(world, Vector2(1600, 0))
	var target := _spawn_stub_target(world, Vector2(1400, 0))
	_configure_sporeling(sporeling, 120.0)
	# The first decision timer was drawn before the config shortened it, so
	# poll for the state instead of assuming it committed within a fixed wait.
	var is_focused := func() -> bool: return sporeling.focus_target == target
	var focused := await _await_until(is_focused, 120)
	_expect(focused, "sporeling focuses the nearby player stub")
	var is_alert := func() -> bool: return sporeling.state == Sporeling.State.ALERT
	var reached_alert := await _await_until(is_alert, 120)
	_expect(reached_alert, "mid-range target triggers ALERT")

	target.global_position = sporeling.global_position + Vector2(60, 0)
	var is_chasing := func() -> bool: return sporeling.state == Sporeling.State.CHASE
	var reached_chase := await _await_until(is_chasing, 120)
	_expect(reached_chase, "close target triggers CHASE")

	target.global_position = sporeling.global_position + Vector2(900, 0)
	var is_idle := func() -> bool: return sporeling.state == Sporeling.State.IDLE
	var returned_idle := await _await_until(is_idle, 180)
	_expect(returned_idle, "lost target returns to IDLE")
	_cleanup_nodes([target, sporeling])
	await process_frame


func _test_cap_slam(world: Node2D) -> void:
	var sporeling := _spawn_sporeling(world, Vector2(2000, 0))
	var near_target := _spawn_stub_target(world, Vector2(2060, 0))
	var far_target := _spawn_stub_target(world, Vector2(1680, 0))
	_configure_sporeling(sporeling, 300.0)
	await _step_frames(5)

	var is_winding_slam := func() -> bool:
		return sporeling.attack == Sporeling.Attack.SLAM and sporeling.attack_phase == Sporeling.AttackPhase.WINDUP
	var slammed := await _await_until(is_winding_slam, 300)
	_expect(slammed, "close target triggers the cap slam windup")

	var is_charging := func() -> bool:
		return sporeling.attack_phase == Sporeling.AttackPhase.CHARGE
	var charging := await _await_until(is_charging, 600)
	_expect(charging, "landing starts the shockwave charge warning")
	# Let a few charge frames run so the ring has been shown.
	await _step_frames(3)
	_expect(sporeling.shockwave_range_ring.visible, "the damage limit ring shows during the charge")
	_expect(
		sporeling.shockwave_range_ring.get_global_transform().get_scale() == Vector2.ONE,
		"the limit ring keeps a constant shape while the body squishes"
	)
	var ring_damage_radius := 0.0
	for ring_point in sporeling.shockwave_range_ring.points:
		ring_damage_radius = maxf(ring_damage_radius, ring_point.length())
	_expect(
		is_equal_approx(ring_damage_radius, sporeling.slam_shockwave_radius),
		"the limit ring sits exactly at the shockwave damage radius"
	)
	_expect(
		not _has_shockwave_hit(near_target, sporeling),
		"no shockwave damage lands during the charge warning"
	)

	var is_attack_done := func() -> bool: return sporeling.attack == Sporeling.Attack.NONE
	var finished := await _await_until(is_attack_done, 600)
	_expect(finished, "cap slam completes and returns to normal behaviour")
	_expect(_has_shockwave_hit(near_target, sporeling), "landing shockwave damages the nearby target")
	_expect(near_target.hits.size() > 0, "near target registered at least one hit")
	_expect(far_target.hits.is_empty(), "far target takes no slam damage")

	# Stop follow-up slams (the timer, not just the export: the first burst
	# already scheduled a short cooldown that expires immediately), then let
	# the wave sweep to the limit line and fade.
	sporeling.slam_cooldown_seconds = 999.0
	sporeling.slam_cooldown_timer = 999.0
	sporeling.puff_cooldown_seconds = 999.0
	sporeling.puff_cooldown_timer = 999.0
	await _step_frames(55)
	_expect(not sporeling.shockwave_range_ring.visible, "the limit ring fades out after the burst")
	_cleanup_nodes([near_target, far_target, sporeling])
	await process_frame


func _test_spore_puff(world: Node2D) -> void:
	var sporeling := _spawn_sporeling(world, Vector2(2400, 0))
	var target := _spawn_stub_target(world, Vector2(2660, 0))
	_configure_sporeling(sporeling, 120.0, true)
	sporeling.alert_hop_horizontal_speed = 0.001
	sporeling.alert_hop_vertical_speed = 140.0
	await _step_frames(5)

	var is_winding_puff := func() -> bool:
		return sporeling.attack == Sporeling.Attack.PUFF and sporeling.attack_phase == Sporeling.AttackPhase.WINDUP
	var puffed := await _await_until(is_winding_puff, 300)
	_expect(puffed, "mid-range target triggers the spore puff windup")

	var fan_spawned := await _await_until(func() -> bool: return _spore_count() >= sporeling.puff_projectile_count, 120)
	_expect(fan_spawned, "spore puff releases a fan of projectiles")
	_expect(_spore_count() == sporeling.puff_projectile_count, "puff fan matches the configured projectile count")

	var hit_by_spore := await _await_until(func() -> bool: return not target.hits.is_empty(), 300)
	_expect(hit_by_spore, "center spore reaches the mid-range target")
	if hit_by_spore:
		_expect(
			is_equal_approx(float(target.hits[0][0]), 0.5),
			"spore projectile deals its configured damage"
		)
	var fan_cleared := await _await_until(func() -> bool: return _spore_count() == 0, 240)
	_expect(fan_cleared, "spore projectiles clean themselves up")
	_clear_spores()
	_cleanup_nodes([target, sporeling])
	await process_frame


func _test_projectile_blocked_by_wall(world: Node2D) -> void:
	_clear_spores()
	var sporeling := _spawn_sporeling(world, Vector2(2800, 0))
	var target := _spawn_stub_target(world, Vector2(3000, 0))
	var wall := StaticBody2D.new()
	wall.name = "Wall"
	wall.collision_layer = 1
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(40, 240)
	wall_shape.shape = rectangle
	wall.add_child(wall_shape)
	world.add_child(wall)
	wall.global_position = Vector2(2900, -120)
	_configure_sporeling(sporeling, 120.0)
	sporeling.alert_hop_horizontal_speed = 0.001
	sporeling.alert_hop_vertical_speed = 140.0
	await _step_frames(5)

	await _await_until(func() -> bool: return _spore_count() >= sporeling.puff_projectile_count, 300)
	var all_spent := await _await_until(func() -> bool: return _spore_count() == 0, 300)
	_expect(all_spent, "spores pop against the wall")
	_expect(target.hits.is_empty(), "walled target takes no spore damage")
	_clear_spores()
	_cleanup_nodes([target, sporeling, wall])
	await process_frame


func _test_hurt_cancels_windup(world: Node2D) -> void:
	var sporeling := _spawn_sporeling(world, Vector2(3200, 0))
	var target := _spawn_stub_target(world, Vector2(3260, 0))
	_configure_sporeling(sporeling, 300.0)
	await _step_frames(5)

	var is_winding_cancel := func() -> bool:
		return sporeling.attack == Sporeling.Attack.SLAM and sporeling.attack_phase == Sporeling.AttackPhase.WINDUP
	var winding := await _await_until(is_winding_cancel, 300)
	_expect(winding, "slam windup started before the cancel check")

	sporeling.take_damage(0.5, sporeling.global_position + Vector2(40, 0), target, 0.0)
	await _step_frames(2)
	_expect(sporeling.attack == Sporeling.Attack.NONE, "damage during windup cancels the attack")
	_expect(sporeling.get_current_health() < 10.0, "sporeling registers the interrupting damage")

	sporeling._start_attack(Sporeling.Attack.SLAM)
	sporeling.attack_phase = Sporeling.AttackPhase.CHARGE
	sporeling.attack_phase_timer = 0.2
	sporeling.hurt_stagger_timer = 0.0
	sporeling.shockwave_range_ring.visible = true
	sporeling.take_damage(0.5, sporeling.global_position + Vector2(40, 0), target, 0.0)
	await _step_frames(2)
	_expect(
		sporeling.attack == Sporeling.Attack.SLAM and sporeling.attack_phase == Sporeling.AttackPhase.CHARGE,
		"melee damage during the committed charge does not interrupt the shockwave"
	)
	_expect(sporeling.get_current_health() < 9.5, "the committed shockwave still takes melee damage")
	_expect(sporeling.shockwave_range_ring.visible, "the committed shockwave keeps its warning ring")
	_cleanup_nodes([target, sporeling])
	await process_frame


func _test_death_loot_and_drop(world: Node2D) -> void:
	var sporeling := _spawn_sporeling(world, Vector2(3600, 0))
	var killer := _spawn_stub_target(world, Vector2(4200, 0))
	await _step_frames(4)

	var caps := sporeling.get_inventory().get_quantity(&"sporeling_cap")
	_expect(caps >= 1, "sporeling pre-rolls sporeling caps into its inventory")
	_expect(
		sporeling.get_inventory().get_quantity(&"raw_slime_meat") == 0,
		"sporeling loot table does not leak slime items"
	)

	var known_containers := _collect_loot_containers(world)
	var death_record := {"died": false}
	sporeling.died.connect(func(_monster: Node) -> void: death_record["died"] = true)
	sporeling.take_damage(999.0, killer.global_position, killer, 0.0)
	_expect(death_record["died"], "lethal damage emits died")
	_expect(sporeling.dead, "lethal damage marks the sporeling dead")

	await _step_frames(6)
	var fresh_containers := _find_new_loot_containers(world, known_containers)
	_expect(not fresh_containers.is_empty(), "death drop spawns a world loot container")
	if not fresh_containers.is_empty():
		_expect(
			fresh_containers[0].get_inventory().get_quantity(&"sporeling_cap") == caps,
			"dropped loot matches the sporeling's rolled caps"
		)
	_cleanup_nodes([killer] + fresh_containers + [sporeling])
	await process_frame


func _test_hourly_spawner(world: Node2D) -> void:
	var spawner := SporelingHourlySpawner.new()
	spawner.name = "TestSporelingSpawner"
	spawner.spawn_chance_per_hour = 1.0
	spawner.max_live_sporelings = 1
	spawner.active_window_start_hour = 19
	spawner.active_window_end_hour = 6
	spawner.scene_min_x = -800.0
	spawner.scene_max_x = 800.0
	world.add_child(spawner)
	await process_frame

	_expect(spawner.try_spawn_for_hour(12) == null, "daytime hours stay inside the window policy")
	var first := spawner.try_spawn_for_hour(22)
	_expect(first != null, "night hour blooms a sporeling")
	_expect(spawner.try_spawn_for_hour(22) == null, "the same game hour never attempts twice")
	_expect(spawner.try_spawn_for_hour(23) == null, "the live cap stops further blooms")
	if first != null:
		_expect(
			first.global_position.y == spawner.ground_y,
			"spawned sporeling rests on the yard ground line"
		)
		first.queue_free()
	spawner.queue_free()
	await process_frame


func _test_item_catalog_and_loot_table() -> void:
	var catalog := ItemCatalog.new()
	_expect(catalog.load_definitions(), "item catalog loads with the sporeling cap")
	_expect(catalog.has_item(&"sporeling_cap"), "catalog registers sporeling_cap")

	var table: LootTableDefinition = load("res://data/loot_tables/sporeling_loot_table.tres")
	_expect(table != null, "sporeling loot table loads")
	if table != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20260924
		var rolled := table.roll_loot(rng)
		_expect(rolled.has("sporeling_cap"), "loot table rolls sporeling caps")
		if rolled.has("sporeling_cap"):
			var quantity := int(rolled["sporeling_cap"])
			_expect(quantity >= 1 and quantity <= 2, "cap roll respects its quantity range")

	var reward: XPRewardDefinition = load("res://data/progression/xp_rewards/sporeling_kill.tres")
	_expect(reward != null, "sporeling kill reward resource loads")
	if reward != null:
		_expect(String(reward.id) == "enemy_kill.sporeling", "kill reward keeps its canonical id")


# Helpers ---------------------------------------------------------------------

func _configure_sporeling(sporeling: Sporeling, chase_radius: float, allow_puffs: bool = false) -> void:
	sporeling.chase_radius = chase_radius
	sporeling.decision_interval_seconds = 0.05
	sporeling.state_commit_seconds = 0.0
	sporeling.minimum_state_seconds = 0.1
	sporeling.focus_refresh_seconds = 0.05
	sporeling.jump_windup_seconds = 0.05
	sporeling.chase_jump_extra_windup_seconds = 0.0
	sporeling.state_transition_windup_seconds = 0.05
	sporeling.slam_windup_seconds = 0.05
	sporeling.slam_charge_seconds = 0.15
	sporeling.slam_recovery_seconds = 0.05
	sporeling.puff_windup_seconds = 0.05
	sporeling.puff_recovery_seconds = 0.05
	sporeling.slam_cooldown_seconds = 0.1
	# Puffs are opt-in so tests that only exercise movement or slams never get
	# their decision loop paused by a spore attack.
	sporeling.puff_cooldown_seconds = 30.0 if allow_puffs else 999.0
	sporeling.idle_hop_interval_seconds = 30.0
	sporeling.alert_hop_interval_seconds = 30.0
	sporeling.chase_hop_interval_seconds = 30.0
	sporeling.hop_timing_jitter_ratio = 0.0
	sporeling.rng.seed = 20260924


func _spawn_sporeling(world: Node2D, spawn_position: Vector2, size: float = 1.0) -> Sporeling:
	var scene: PackedScene = load("res://scenes/monsters/sporeling.tscn")
	var sporeling := scene.instantiate() as Sporeling
	sporeling.randomize_size = false
	sporeling.size_scale = size
	world.add_child(sporeling)
	sporeling.global_position = spawn_position
	return sporeling


func _spawn_stub_target(world: Node2D, spawn_position: Vector2) -> StubSporelingTarget:
	var target := StubSporelingTarget.new()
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


func _has_shockwave_hit(target: StubSporelingTarget, sporeling: Sporeling) -> bool:
	for hit in target.hits:
		if is_equal_approx(float(hit[0]), sporeling.slam_shockwave_damage):
			return true
	return false


func _spore_count() -> int:
	return get_nodes_in_group("spore_projectile").size()


func _clear_spores() -> void:
	for spore in get_nodes_in_group("spore_projectile"):
		if spore != null and is_instance_valid(spore):
			spore.queue_free()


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
		print("SPORELING_RUNTIME_OK")
	else:
		for failure in failures:
			push_error("SPORELING TEST FAILURE: " + failure)
		print("SPORELING_RUNTIME_FAILED (%d)" % failures.size())
	# Give pending pop-flash coroutines and tweens a beat to drain before the
	# engine tears the tree down (headless exit is crash-sensitive to them).
	await create_timer(0.4).timeout
	quit(1 if not failures.is_empty() else 0)


class StubSporelingTarget extends CharacterBody2D:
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
