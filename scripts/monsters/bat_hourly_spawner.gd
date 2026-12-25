class_name BatHourlySpawner
extends Node2D

## Night-only hourly spawner for flying bats. Spawns roosting bats underneath
## authored ceiling/platform markers between dusk and dawn (19:00..06:00).

const DEFAULT_BAT_SCENE_PATH := "res://scenes/monsters/bat.tscn"

@export var bat_scene: PackedScene
@export_range(0.0, 1.0, 0.01) var spawn_chance_per_hour: float = 0.25
@export_range(1, 24, 1, "suffix:h") var spawn_attempt_interval_hours: int = 1
@export_range(0, 50, 1) var max_live_bats: int = 4
@export var spawn_count_group: StringName = &"bat"
@export_range(0, 23, 1, "suffix:h") var active_window_start_hour: int = 19
@export_range(0, 24, 1, "suffix:h") var active_window_end_hour: int = 6
@export var start_roosted: bool = true
@export var nocturnal_only: bool = true
@export var randomize_variant: bool = true
@export var spawn_points_root_path: NodePath
@export var spawn_parent_path: NodePath

var rng := RandomNumberGenerator.new()
var last_attempt_total_hour: int = -1


func _init() -> void:
	if bat_scene == null:
		bat_scene = load(DEFAULT_BAT_SCENE_PATH) as PackedScene


func _exit_tree() -> void:
	bat_scene = null


func _ready() -> void:
	rng.randomize()
	_connect_world_time()


func spawn_bat_at_random_point() -> Bat:
	var points := _get_spawn_points()
	if not points.is_empty():
		var point := points[rng.randi_range(0, points.size() - 1)] as Node2D
		return spawn_bat(point.global_position)
	return spawn_bat(global_position)


func spawn_bat(spawn_position: Vector2) -> Bat:
	if bat_scene == null:
		return null
	var bat := bat_scene.instantiate() as Bat
	if bat == null:
		return null
	bat.start_roosted = start_roosted
	bat.nocturnal_only = nocturnal_only
	if randomize_variant:
		bat.variant = Bat.Variant.DUSK if rng.randf() < 0.5 else Bat.Variant.SHADOW
	var parent := _get_spawn_parent()
	parent.add_child(bat)
	bat.global_position = spawn_position
	bat.set_home_anchor(spawn_position)
	return bat


func try_spawn_for_hour(hour: int, snapshot: Dictionary = {}) -> Bat:
	var total_hour := _get_total_hour(hour, snapshot)
	if total_hour == last_attempt_total_hour:
		return null
	last_attempt_total_hour = total_hour
	if spawn_attempt_interval_hours > 1 and total_hour % spawn_attempt_interval_hours != 0:
		return null
	if not _hour_in_active_window(hour):
		return null
	if _get_live_bat_count() >= max_live_bats:
		return null
	if rng.randf() > spawn_chance_per_hour:
		return null
	return spawn_bat_at_random_point()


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


func _get_spawn_points() -> Array[Node]:
	var points: Array[Node] = []
	if spawn_points_root_path.is_empty():
		return points
	var root_node := get_node_or_null(spawn_points_root_path)
	if root_node == null:
		return points
	for child in root_node.get_children():
		if child is Node2D:
			points.append(child)
	return points


func _get_live_bat_count() -> int:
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
