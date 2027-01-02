class_name GoblinRockProjectile
extends Area2D

## Thrown scrap rock hurled by a Goblin skirmisher along a predictive ballistic arc.
## Hurts the first valid player/NPC/prop target it strikes, shatters cleanly on
## terrain, and never causes friendly fire against other monsters.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

@export var damage: float = 1.0
@export var knockout_damage: float = 10.0
@export_range(0.2, 6.0, 0.1, "suffix:s") var lifetime_seconds: float = 2.4
@export_range(0.0, 25.0, 0.5, "suffix:rad/s") var spin_speed: float = 11.5
@export_range(100.0, 1800.0, 25.0, "suffix:px/s²") var gravity_acceleration: float = 880.0
@export_range(100.0, 1600.0, 25.0, "suffix:px/s") var maximum_fall_speed: float = 920.0

var velocity: Vector2 = Vector2.ZERO
var source: Node = null

var _lifetime_left: float = 0.0
var _shatter_countdown: float = 0.0
var _spent: bool = false

@onready var visual: Node2D = get_node_or_null("Visual") as Node2D


func _ready() -> void:
	add_to_group(&"goblin_rock")
	add_to_group(&"enemy_projectile")
	_lifetime_left = maxf(lifetime_seconds, 0.2)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func launch(spawn_velocity: Vector2, spawn_source: Node) -> void:
	velocity = spawn_velocity
	source = spawn_source


func _physics_process(delta: float) -> void:
	if _spent:
		_shatter_countdown = maxf(_shatter_countdown - delta, 0.0)
		if _shatter_countdown <= 0.0:
			queue_free()
		return

	_lifetime_left -= delta
	if _lifetime_left <= 0.0:
		queue_free()
		return

	var prev_pos := global_position
	var velocity_before_gravity := velocity
	velocity.y = minf(velocity.y + gravity_acceleration * delta, maximum_fall_speed)
	global_position += (velocity_before_gravity + velocity) * 0.5 * delta

	if visual != null:
		var spin_dir := -1.0 if velocity.x < 0.0 else 1.0
		visual.rotation += spin_speed * spin_dir * delta

	_sweep_terrain(prev_pos)


func _sweep_terrain(from_pos: Vector2) -> void:
	if _spent or not is_inside_tree():
		return
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return
	var query := PhysicsRayQueryParameters2D.create(from_pos, global_position, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	if not world_2d.direct_space_state.intersect_ray(query).is_empty():
		_shatter()


func _on_body_entered(body: Node2D) -> void:
	_try_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit(area)


func _try_hit(hit_node: Node) -> void:
	if _spent or hit_node == null or not is_instance_valid(hit_node):
		return
	if _belongs_to_source(hit_node) or _belongs_to_monster(hit_node):
		return
	if typeof(source) == TYPE_OBJECT and not is_instance_valid(source):
		_shatter()
		return

	var target := _resolve_target(hit_node)
	if target == null:
		_shatter()
		return

	if target is Damage_Area:
		target.call("take_damage", self)
	else:
		target.call("take_damage", damage, global_position, source, knockout_damage)
	_shatter()


func get_damage_source() -> Node:
	return source


func get_knockout_damage() -> float:
	return knockout_damage


func _resolve_target(hit_node: Node) -> Node:
	var current := hit_node
	while current != null and is_instance_valid(current):
		if current is Node2D and current.has_method("take_damage"):
			return current
		current = current.get_parent()
	return null


func _belongs_to_source(node: Node) -> bool:
	var current := node
	while current != null and is_instance_valid(current):
		if current == source:
			return true
		current = current.get_parent()
	return false


func _belongs_to_monster(node: Node) -> bool:
	var current := node
	while current != null and is_instance_valid(current):
		if (
			current.is_in_group("monster")
			or current.is_in_group("monsters")
			or current.is_in_group("enemy")
			or current.is_in_group("enemies")
		):
			return true
		current = current.get_parent()
	return false


func _shatter() -> void:
	if _spent:
		return
	_spent = true
	_shatter_countdown = 0.06
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if visual != null:
		visual.scale = Vector2.ONE * 1.4
		visual.modulate = Color(0.76, 0.72, 0.64, 0.45)
	if is_inside_tree() and PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		var fx_parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
		if fx_parent != null:
			PIXEL_FX_SCRIPT.spawn(fx_parent, &"spawn/poof", global_position, {
				"loop": false,
				"auto_free": true,
				"scale": 0.18,
				"speed_scale": 2.4,
				"unshaded": true,
				"z_index": 15,
				"modulate": Color(0.78, 0.74, 0.68, 0.75),
			})
