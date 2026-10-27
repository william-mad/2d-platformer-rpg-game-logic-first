class_name BeastBolt extends Area2D

## Shared projectile for the monster-pack roster: straight or arcing bolt that
## hurts the first player/NPC it touches, pops on terrain, and never hurts
## monsters unless its shooter opted in. Optional landing burst gives lobbed
## bolts a ground hazard without each monster owning projectile code.

@export var damage: float = 1.0
@export var knockout_damage: float = 8.0
@export_range(0.1, 10.0, 0.1, "suffix:s") var lifetime_seconds: float = 1.6
@export_range(0.0, 20.0, 0.5, "suffix:rad/s") var spin_speed: float = 0.0
@export_range(0.0, 1800.0, 25.0, "suffix:px/s²") var gravity_acceleration: float = 0.0
@export_range(100.0, 1600.0, 25.0, "suffix:px/s") var maximum_fall_speed: float = 900.0
@export_range(0.3, 3.0, 0.05) var bolt_scale: float = 1.0
@export var bolt_color: Color = Color(1.0, 0.9, 0.5, 1.0)
## When true the bolt may damage monster-family bodies (chain effects only).
@export var hit_monsters: bool = false
## Landing burst: > 0 creates a one-shot radial hit where the bolt pops.
@export_range(0.0, 200.0, 5.0, "suffix:px") var burst_radius: float = 0.0
@export var burst_damage: float = 0.0
@export var burst_knockout: float = 0.0
@export var burst_color: Color = Color(1.0, 0.6, 0.2, 0.7)
## On hit: drags the victim toward the shooter (snapvine grab).
@export var pull_strength: float = 0.0
## Boomerang flight: after this delay the bolt steers back to its shooter.
@export_range(0.0, 3.0, 0.05, "suffix:s") var boomerang_return_delay: float = 0.0
@export_range(100.0, 1600.0, 25.0, "suffix:px/s") var boomerang_return_speed: float = 640.0

var velocity: Vector2 = Vector2.ZERO
var source: Node = null

var _lifetime_left: float = 0.0
var _pop_countdown: float = 0.0
var _spent: bool = false
var _returning: bool = false

@onready var visual: Sprite2D = get_node_or_null("Visual") as Sprite2D
@onready var burst_visual: Node2D = get_node_or_null("Burst") as Node2D


func _ready() -> void:
	add_to_group(&"beast_bolt")
	_lifetime_left = maxf(lifetime_seconds, 0.1)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	if visual != null:
		visual.modulate = bolt_color
		visual.scale = Vector2.ONE * bolt_scale
	if burst_visual != null:
		burst_visual.visible = false


func launch(spawn_velocity: Vector2, spawn_source: Node) -> void:
	velocity = spawn_velocity
	source = spawn_source


func _physics_process(delta: float) -> void:
	if _spent:
		_pop_countdown = maxf(_pop_countdown - delta, 0.0)
		if _pop_countdown <= 0.0:
			queue_free()
		return
	_lifetime_left -= delta
	if _lifetime_left <= 0.0:
		_pop()
		return
	var velocity_before_gravity := velocity
	if boomerang_return_delay > 0.0:
		_process_boomerang(delta)
	elif gravity_acceleration > 0.0:
		velocity.y = minf(velocity.y + gravity_acceleration * delta, maximum_fall_speed)
	global_position += (velocity_before_gravity + velocity) * 0.5 * delta
	if visual != null:
		if spin_speed != 0.0:
			visual.rotation += spin_speed * delta
		elif velocity.length_squared() > 4.0:
			visual.rotation = velocity.angle()
	_sweep_terrain()


func _process_boomerang(delta: float) -> void:
	boomerang_return_delay = maxf(boomerang_return_delay - delta, 0.0)
	if boomerang_return_delay > 0.0:
		return
	_returning = true
	if source != null and is_instance_valid(source):
		var back := (source as Node2D).global_position - global_position
		if back.length() < 24.0:
			_pop()
			return
		velocity = velocity.lerp(back.normalized() * boomerang_return_speed, minf(10.0 * delta, 1.0))
	else:
		_pop()


func _sweep_terrain() -> void:
	if _spent or not is_inside_tree():
		return
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return
	var shape := _get_hit_shape()
	if shape == null:
		return
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = 1
	params.collide_with_areas = false
	params.collide_with_bodies = true
	params.exclude = [get_rid()]
	if not space_state.intersect_shape(params, 1).is_empty():
		_pop()


func _get_hit_shape() -> Shape2D:
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape != null:
		return collision_shape.shape
	return null


func _on_body_entered(body: Node2D) -> void:
	_try_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit(area)


func _try_hit(hit_node: Node) -> void:
	if _spent:
		return
	if _belongs_to_source(hit_node):
		return
	if not hit_monsters and _belongs_to_monster_family(hit_node):
		return
	var target := _resolve_target(hit_node)
	if target == null:
		_pop()
		return
	if target is Damage_Area:
		target.call("take_damage", self)
	else:
		target.call("take_damage", damage, global_position, source, knockout_damage)
	_apply_pull(target)
	_pop()


func _apply_pull(target: Node) -> void:
	if pull_strength <= 0.0 or source == null or not is_instance_valid(source):
		return
	var target_body := target as CharacterBody2D
	var source_node := source as Node2D
	if target_body == null or source_node == null:
		return
	var toward := (source_node.global_position - target_body.global_position).normalized()
	target_body.velocity = toward * pull_strength + Vector2(0.0, -120.0)


func get_damage_source() -> Node:
	return source


func get_knockout_damage() -> float:
	return knockout_damage


func _resolve_target(hit_node: Node) -> Node:
	if hit_node == null or not is_instance_valid(hit_node):
		return null
	if _belongs_to_source(hit_node):
		return null
	var current := hit_node
	while current != null:
		if current is Node2D and current.has_method("take_damage"):
			return current
		current = current.get_parent()
	return null


func _belongs_to_source(node: Node) -> bool:
	var current := node
	while current != null:
		if current == source:
			return true
		current = current.get_parent()
	return false


func _belongs_to_monster_family(node: Node) -> bool:
	var current := node
	while current != null:
		if current.is_in_group("monster") or current.is_in_group("monsters") or current.is_in_group("beast_pack"):
			return true
		current = current.get_parent()
	return false


func _pop() -> void:
	if _spent:
		return
	_spent = true
	_pop_countdown = 0.12 if burst_radius > 0.0 else 0.06
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if burst_radius > 0.0:
		_apply_burst()
	if visual != null:
		var pop_scale := Vector2.ONE * bolt_scale * (1.0 + burst_radius / 40.0)
		visual.scale = pop_scale
		visual.modulate = Color(burst_color.r, burst_color.g, burst_color.b, 0.45)


func _apply_burst() -> void:
	if not is_inside_tree() or burst_damage <= 0.0:
		return
	if burst_visual != null:
		burst_visual.visible = true
		burst_visual.scale = Vector2.ONE * (burst_radius / 18.0)
		var tween := create_tween()
		tween.tween_property(burst_visual, "modulate:a", 0.0, maxf(_pop_countdown, 0.06))
	var radius_squared := burst_radius * burst_radius
	var seen: Dictionary = {}
	for candidate in _collect_burst_candidates():
		var candidate_id := candidate.get_instance_id()
		if seen.has(candidate_id):
			continue
		seen[candidate_id] = true
		if not global_position.distance_squared_to(candidate.global_position) <= radius_squared:
			continue
		candidate.call("take_damage", burst_damage, global_position, source, burst_knockout)


func _collect_burst_candidates() -> Array[Node2D]:
	var candidates: Array[Node2D] = []
	for group_name in [&"player", &"npc"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var candidate := node as Node2D
			if candidate != null and is_instance_valid(candidate) and candidate.has_method("take_damage"):
				candidates.append(candidate)
	return candidates
