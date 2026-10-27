extends SceneTree

# Pack spawner verification: hour-gated spawn attempts, live caps, spawn
# chance, and marker placement for a sample of roster monsters.

const SPAWNER := preload("res://scripts/monsters/pack/pack_hourly_spawner.gd")
const SAMPLES := ["mudspawn", "emberimp", "briar_beetle", "hollowsquire"]

var failures: Array[String] = []
var world: Node2D


func _initialize() -> void:
	await process_frame
	world = Node2D.new()
	root.add_child(world)
	current_scene = world

	for monster_name in SAMPLES:
		await _run_spawner_case(monster_name)

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("PACK_SPAWNER_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _run_spawner_case(monster_name: String) -> void:
	var spawner := SPAWNER.new()
	spawner.monster_scene = load("res://scenes/monsters/pack/%s.tscn" % monster_name)
	spawner.spawn_count_group = StringName(monster_name)
	spawner.max_live_monsters = 2
	spawner.spawn_chance_per_attempt = 1.0
	spawner.spawn_attempt_interval_hours = 1
	world.add_child(spawner)
	var points := Node2D.new()
	world.add_child(points)
	var marker := Marker2D.new()
	marker.position = Vector2(60, 40)
	points.add_child(marker)
	spawner.spawn_points_root_path = NodePath("../" + points.name)
	await process_frame

	var first = spawner.try_spawn_for_hour(8, {"total_hours": 10 * 24 + 8})
	_expect(first != null, "%s spawner produced a monster on its hour" % monster_name)
	_expect(
		is_instance_valid(first) and first.is_in_group("monster") and first.is_in_group(monster_name),
		"%s spawn joins the monster and count groups" % monster_name
	)
	_expect(
		is_instance_valid(first) and (first as Node2D).global_position.distance_to(marker.global_position) < 4.0,
		"%s spawn lands on its marker" % monster_name
	)

	# Same hour never double-spawns.
	_expect(spawner.try_spawn_for_hour(8, {"total_hours": 10 * 24 + 8}) == null, "%s spawner dedupes per hour" % monster_name)

	# Next hour: cap of 2 live monsters blocks the third.
	spawner.last_attempt_total_hour = -1
	var second = spawner.try_spawn_for_hour(9, {"total_hours": 10 * 24 + 9})
	_expect(second != null, "%s spawner fills to its cap" % monster_name)
	spawner.last_attempt_total_hour = -1
	_expect(spawner.try_spawn_for_hour(10, {"total_hours": 10 * 24 + 10}) == null, "%s spawner respects max_live_monsters" % monster_name)

	# A dead monster frees a slot. Mudspawn's death-split repopulates its own
	# group (each adult's death spawns two minis), so sweep until nothing lives.
	if is_instance_valid(first):
		first.call("die")
	await process_frame
	if monster_name == "mudspawn":
		for sweep in range(4):
			var any_alive := false
			for node in get_nodes_in_group("mudspawn"):
				if is_instance_valid(node) and not bool(node.get("dead")):
					node.call("die")
					any_alive = true
			await process_frame
			if not any_alive:
				break
	spawner.last_attempt_total_hour = -1
	var third = spawner.try_spawn_for_hour(11, {"total_hours": 10 * 24 + 11})
	_expect(third != null, "%s spawner replaces dead monsters" % monster_name)

	# Outside the active window: nothing spawns.
	spawner.last_attempt_total_hour = -1
	spawner.active_window_start_hour = 20
	spawner.active_window_end_hour = 6
	_expect(spawner.try_spawn_for_hour(12, {"total_hours": 10 * 24 + 12}) == null, "%s spawner honors its active window" % monster_name)

	for node in get_nodes_in_group("monster"):
		if is_instance_valid(node):
			node.call("die")
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)
