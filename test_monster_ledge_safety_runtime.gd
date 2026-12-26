extends SceneTree

## Headless runtime verification that ground monsters (Slime, Sporeling,
## Puffshroom) do not walk, hop, ambush-pop, or cap-slam off narrow ledges into
## bottomless pits while still moving freely on flat ground and safe hops.

const SLIME_SCENE: PackedScene = preload("res://scenes/monsters/slime.tscn")
const SPORELING_SCENE: PackedScene = preload("res://scenes/monsters/sporeling.tscn")
const PUFFSHROOM_SCENE: PackedScene = preload("res://scenes/monsters/puffshroom.tscn")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var world := Node2D.new()
	world.name = "MonsterLedgeSafetyWorld"
	root.add_child(world)
	current_scene = world

	await _test_slime_holds_narrow_ledge_during_chase(world)
	await _test_sporeling_holds_ledge_during_chase_and_slam(world)
	await _test_puffshroom_holds_ledge_during_unearth_rush_and_fuse(world)
	await _test_safe_flat_ground_and_valid_gap_jump_allowed(world)

	world.queue_free()
	await process_frame
	_finish()


func _test_slime_holds_narrow_ledge_during_chase(world: Node2D) -> void:
	# 160px pillar at x=[0..160], y=0 with bottomless pits on both sides,
	# and a player standing across an unbridgeable 280px chasm (within alert_radius=520).
	var pillar := _add_platform(world, Rect2(0.0, 0.0, 160.0, 180.0))
	var far_cliff := _add_platform(world, Rect2(440.0, 0.0, 200.0, 180.0))

	var slime := SLIME_SCENE.instantiate() as Slime
	world.add_child(slime)
	slime.global_position = Vector2(90.0, -2.0)
	slime.focus_refresh_seconds = 0.05
	slime.decision_interval_seconds = 0.05
	slime.state_commit_seconds = 0.0
	slime.minimum_state_seconds = 0.05
	slime.idle_hop_interval_seconds = 0.15
	slime.alert_hop_interval_seconds = 0.15
	slime.chase_hop_interval_seconds = 0.15
	slime.jump_windup_seconds = 0.05
	slime.chase_jump_extra_windup_seconds = 0.0
	slime.landing_recovery_seconds = 0.05
	slime.state_transition_windup_seconds = 0.05

	var target := _spawn_stub_target(world, Vector2(470.0, -10.0))
	await _step_frames(180)

	_expect(
		slime.global_position.y <= 12.0 and slime.global_position.x >= -8.0 and slime.global_position.x <= 168.0,
		"Slime stayed safely on narrow pillar while chasing across unbridgeable chasm (pos=%s)" % slime.global_position
	)
	_cleanup_nodes([slime, target, pillar, far_cliff])
	await process_frame


func _test_sporeling_holds_ledge_during_chase_and_slam(world: Node2D) -> void:
	var pillar := _add_platform(world, Rect2(1000.0, 0.0, 176.0, 180.0))
	var far_cliff := _add_platform(world, Rect2(1340.0, 0.0, 200.0, 180.0))

	var sporeling := SPORELING_SCENE.instantiate() as Sporeling
	sporeling.randomize_size = false
	sporeling.size_scale = 1.5
	world.add_child(sporeling)
	sporeling.global_position = Vector2(1110.0, -2.0)
	sporeling.focus_refresh_seconds = 0.05
	sporeling.decision_interval_seconds = 0.05
	sporeling.state_commit_seconds = 0.0
	sporeling.minimum_state_seconds = 0.05
	sporeling.chase_hop_interval_seconds = 0.15
	sporeling.alert_hop_interval_seconds = 0.15
	sporeling.jump_windup_seconds = 0.05
	sporeling.chase_jump_extra_windup_seconds = 0.0
	sporeling.slam_windup_seconds = 0.05
	sporeling.slam_charge_seconds = 0.1
	sporeling.slam_recovery_seconds = 0.05
	sporeling.slam_cooldown_seconds = 0.2
	sporeling.puff_cooldown_seconds = 999.0

	# Place player just beyond the cliff lip inside slam trigger range!
	var target := _spawn_stub_target(world, Vector2(1240.0, -10.0))
	await _step_frames(180)

	_expect(
		sporeling.global_position.y <= 12.0 and sporeling.global_position.x >= 992.0 and sporeling.global_position.x <= 1184.0,
		"Sporeling stayed safely on pillar during chase & cap slam near cliff (pos=%s)" % sporeling.global_position
	)
	_cleanup_nodes([sporeling, target, pillar, far_cliff])
	await process_frame


func _test_puffshroom_holds_ledge_during_unearth_rush_and_fuse(world: Node2D) -> void:
	var pillar := _add_platform(world, Rect2(2000.0, 0.0, 160.0, 180.0))

	var puff := PUFFSHROOM_SCENE.instantiate() as Puffshroom
	world.add_child(puff)
	puff.global_position = Vector2(2118.0, -2.0)
	puff.focus_refresh_seconds = 0.05
	puff.decision_interval_seconds = 0.05
	puff.state_commit_seconds = 0.0
	puff.minimum_state_seconds = 0.05
	puff.charm_hop_interval_seconds = 0.15
	puff.fuse_seconds = 5.0

	# Target hovering just off the right ledge edge -> triggers unearth hop + rush + fuse!
	var target := _spawn_stub_target(world, Vector2(2235.0, -8.0))
	await _step_frames(120)

	_expect(not puff.dead, "Puffshroom stayed alive during ledge rush test")
	_expect(
		puff.global_position.y <= 12.0 and puff.global_position.x >= 1992.0 and puff.global_position.x <= 2168.0,
		"Puffshroom did not ambush-hop, sprint, or fuse-creep off the ledge (pos=%s)" % puff.global_position
	)
	_cleanup_nodes([puff, target, pillar])
	await process_frame


func _test_safe_flat_ground_and_valid_gap_jump_allowed(world: Node2D) -> void:
	var flat_floor := _add_platform(world, Rect2(3000.0, 0.0, 1200.0, 120.0))
	var slime := SLIME_SCENE.instantiate() as Slime
	world.add_child(slime)
	slime.global_position = Vector2(3300.0, -2.0)
	await _step_frames(8)

	var desired := Vector2(420.0, -560.0)
	var chosen := slime.find_safe_jump_velocity(desired, slime.gravity, true)
	_expect(
		chosen == desired,
		"On open flat ground, full chase hop velocity is preserved unmodified (got %s)" % chosen
	)

	# Now test a real safe jump across a 100px chasm onto a reachable terrace.
	var left_ledge := _add_platform(world, Rect2(4600.0, 0.0, 160.0, 180.0))
	var right_ledge := _add_platform(world, Rect2(4860.0, 0.0, 220.0, 180.0))
	slime.global_position = Vector2(4720.0, -2.0)
	slime.velocity = Vector2.ZERO
	await _step_frames(6)

	var clear_jump := Vector2(340.0, -520.0) # airtime ~0.69s -> dx ~235px -> lands at 4955 solidly on right_ledge!
	_expect(
		slime.is_jump_landing_safe(clear_jump, slime.gravity),
		"Ballistic jump that lands cleanly across a gap on solid ground is allowed"
	)

	var lethal_jump := Vector2(120.0, -400.0) # airtime ~0.53s -> dx ~64px -> lands at 4784 in the chasm!
	_expect(
		not slime.is_jump_landing_safe(lethal_jump, slime.gravity),
		"Ballistic jump that lands inside the bottomless chasm is rejected"
	)

	_cleanup_nodes([slime, flat_floor, left_ledge, right_ledge])
	await process_frame


func _add_platform(world: Node2D, rect: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	shape.position = rect.position + rect.size * 0.5
	body.add_child(shape)
	world.add_child(body)
	return body


func _spawn_stub_target(world: Node2D, pos: Vector2) -> StubLedgeTarget:
	var target := StubLedgeTarget.new()
	world.add_child(target)
	target.global_position = pos
	return target


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _cleanup_nodes(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("MONSTER_LEDGE_SAFETY_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error("LEDGE SAFETY TEST FAILURE: " + failure)
		print("MONSTER_LEDGE_SAFETY_RUNTIME_FAILED (%d)" % failures.size())
		quit(1)


class StubLedgeTarget extends CharacterBody2D:
	func _init() -> void:
		add_to_group("player")
		collision_layer = 2
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 10.0
		shape.shape = circle
		add_child(shape)

	func take_damage(_amount: float, _source_position: Vector2, _source: Node, _knockout: float) -> void:
		pass

	func get_current_health() -> float:
		return 20.0
