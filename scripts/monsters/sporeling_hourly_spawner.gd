class_name SporelingHourlySpawner
extends Node2D

## Night counterpart to the slime spawner: sporelings bloom at the yard edges
## after dusk and despawn the way all monsters do (by being defeated). Attempts
## are deduped per game hour, so the window policies stay stable across saves.

const DEFAULT_SPORELING_SCENE_PATH := "res://scenes/monsters/sporeling.tscn"

@export var sporeling_scene: PackedScene


func _init() -> void:
	if sporeling_scene == null:
		sporeling_scene = load(DEFAULT_SPORELING_SCENE_PATH) as PackedScene


func _exit_tree() -> void:
	sporeling_scene = null
@export_range(0.0, 1.0, 0.01) var spawn_chance_per_hour: float = 0.2
@export_range(1, 24, 1, "suffix:h") var spawn_attempt_interval_hours: int = 1
@export_range(0, 50, 1) var max_live_sporelings: int = 3
@export var spawn_count_group: StringName = &"sporeling"
@export_range(0, 23, 1, "suffix:h") var active_window_start_hour: int = 19
@export_range(0, 24, 1, "suffix:h") var active_window_end_hour: int = 6
@export var scene_min_x: float = -4200.0
@export var scene_max_x: float = 2700.0
@export var ground_y: float = 368.0
@export var edge_inset: float = 96.0
@export var spawn_points_root_path: NodePath
@export var spawn_parent_path: NodePath

var rng := RandomNumberGenerator.new()
var last_attempt_total_hour: int = -1


func _ready() -> void:
	rng.randomize()
	_connect_world_time()


func spawn_sporeling_at_random_point() -> Sporeling:
	var points := _get_spawn_points()
	if not points.is_empty():
		var point := points[rng.randi_range(0, points.size() - 1)] as Node2D
		return spawn_sporeling(point.global_position)

	var side := -1 if rng.randf() < 0.5 else 1
	var spawn_x := scene_min_x + edge_inset if side < 0 else scene_max_x - edge_inset
	return spawn_sporeling(Vector2(spawn_x, ground_y))


func _get_spawn_points() -> Array[Node]:
	var points: Array[Node] = []
	if spawn_points_root_path.is_empty():
		return points
	var root := get_node_or_null(spawn_points_root_path)
	if root == null:
		return points
	for child in root.get_children():
		if child is Node2D:
			points.append(child)
	return points


func spawn_sporeling(spawn_position: Vector2) -> Sporeling:
	if sporeling_scene == null:
		return null

	var sporeling := sporeling_scene.instantiate() as Sporeling
	if sporeling == null:
		return null

	var parent := _get_spawn_parent()
	parent.add_child(sporeling)
	sporeling.global_position = spawn_position
	return sporeling


func try_spawn_for_hour(hour: int, snapshot: Dictionary = {}) -> Sporeling:
	var total_hour := _get_total_hour(hour, snapshot)
	if total_hour == last_attempt_total_hour:
		return null

	last_attempt_total_hour = total_hour
	if spawn_attempt_interval_hours > 1 and total_hour % spawn_attempt_interval_hours != 0:
		return null
	if not _hour_in_active_window(hour):
		return null
	if _get_live_sporeling_count() >= max_live_sporelings:
		return null
	if rng.randf() > spawn_chance_per_hour:
		return null

	return spawn_sporeling_at_random_point()


func _hour_in_active_window(hour: int) -> bool:
	if active_window_start_hour == active_window_end_hour:
		return true
	if active_window_start_hour < active_window_end_hour:
		return hour >= active_window_start_hour and hour < active_window_end_hour
	return hour >= active_window_start_hour or hour < active_window_end_hour


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal(&"hour_changed"):
		return

	var callback := Callable(self, "_on_world_hour_changed")
	if not world_time.is_connected(&"hour_changed", callback):
		world_time.connect(&"hour_changed", callback)


func _on_world_hour_changed(hour: int, snapshot: Dictionary) -> void:
	try_spawn_for_hour(hour, snapshot)


func _get_total_hour(hour: int, snapshot: Dictionary) -> int:
	if snapshot.has("total_hours"):
		return int(floor(float(snapshot["total_hours"])))

	var day := int(snapshot.get("day", 0))
	return day * 24 + hour


func _get_live_sporeling_count() -> int:
	if not is_inside_tree():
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
