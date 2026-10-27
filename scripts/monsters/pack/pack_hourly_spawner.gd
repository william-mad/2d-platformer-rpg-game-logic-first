class_name PackHourlySpawner extends Node2D

## Generic summoner for the monster-pack roster. One script serves every pack
## monster: point it at a scene, a count group and spawn markers, and it keeps
## the area stocked on its world-time cadence without touching any other
## spawner system. Spawn markers live under a child root so scenes stay tidy.

@export var monster_scene: PackedScene
@export var spawn_count_group: StringName = &""
@export var spawn_points_root_path: NodePath
@export_range(0, 50, 1) var max_live_monsters: int = 2
@export_range(1, 24, 1, "suffix:h") var spawn_attempt_interval_hours: int = 2
@export_range(0.0, 1.0, 0.01) var spawn_chance_per_attempt: float = 0.9
@export_range(0, 24, 1, "suffix:h") var active_window_start_hour: int = 0
@export_range(0, 24, 1, "suffix:h") var active_window_end_hour: int = 24
@export var spawn_parent_path: NodePath

var rng := RandomNumberGenerator.new()
var last_attempt_total_hour: int = -1


func _ready() -> void:
	rng.randomize()
	_connect_world_time()


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal(&"hour_changed"):
		return
	var callback := Callable(self, "_on_world_hour_changed")
	if not world_time.is_connected(&"hour_changed", callback):
		world_time.connect(&"hour_changed", callback)


func _on_world_hour_changed(hour: int, snapshot: Dictionary) -> void:
	try_spawn_for_hour(hour, snapshot)


func try_spawn_for_hour(hour: int, snapshot: Dictionary = {}) -> Node:
	if monster_scene == null:
		return null
	var total_hour := _get_total_hour(hour, snapshot)
	if total_hour == last_attempt_total_hour:
		return null

	last_attempt_total_hour = total_hour
	if spawn_attempt_interval_hours > 1 and total_hour % spawn_attempt_interval_hours != 0:
		return null
	if not _hour_in_active_window(hour):
		return null
	if _get_live_count() >= max_live_monsters:
		return null
	if rng.randf() > spawn_chance_per_attempt:
		return null

	return spawn_at_random_point()


func _hour_in_active_window(hour: int) -> bool:
	if active_window_start_hour == active_window_end_hour:
		return true
	if active_window_start_hour < active_window_end_hour:
		return hour >= active_window_start_hour and hour < active_window_end_hour
	return hour >= active_window_start_hour or hour < active_window_end_hour


func spawn_at_random_point() -> Node:
	var points := _get_spawn_points()
	var spawn_position := _get_spawn_fallback_position()
	if not points.is_empty():
		spawn_position = (points[rng.randi_range(0, points.size() - 1)] as Node2D).global_position
	return spawn_at(spawn_position)


func spawn_at(spawn_position: Vector2) -> Node:
	var monster := monster_scene.instantiate() as Node
	if monster == null:
		return null
	var parent := _get_spawn_parent()
	parent.add_child(monster)
	if monster is Node2D:
		(monster as Node2D).global_position = spawn_position
	return monster


func _get_spawn_points() -> Array[Node]:
	var points: Array[Node] = []
	var root := get_node_or_null(spawn_points_root_path)
	if root == null:
		return points
	for child in root.get_children():
		if child is Node2D:
			points.append(child)
	return points


func _get_spawn_fallback_position() -> Vector2:
	return global_position + Vector2(0.0, -24.0)


func _get_total_hour(hour: int, snapshot: Dictionary) -> int:
	if snapshot.has("total_hours"):
		return int(floor(float(snapshot["total_hours"])))
	var day := int(snapshot.get("day", 0))
	return day * 24 + hour


func _get_live_count() -> int:
	if String(spawn_count_group).is_empty() or not is_inside_tree():
		return 0
	var count := 0
	for candidate in get_tree().get_nodes_in_group(String(spawn_count_group)):
		var node := candidate as Node
		if node == null or not is_instance_valid(node):
			continue
		var candidate_dead = node.get("dead")
		if typeof(candidate_dead) == TYPE_BOOL and bool(candidate_dead):
			continue
		count += 1
	return count


func _get_spawn_parent() -> Node:
	if not String(spawn_parent_path).is_empty():
		var configured_parent := get_node_or_null(spawn_parent_path)
		if configured_parent != null:
			return configured_parent
	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()
