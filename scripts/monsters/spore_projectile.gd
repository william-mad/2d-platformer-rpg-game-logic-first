class_name SporeProjectile
extends Area2D

## A glowing spore spat by a sporeling. Follows a gravity-shaped arc, hurts
## the first player/NPC/prop it touches, pops on terrain, and never hurts
## monsters — sporelings only threaten the household, each other is off-limits.

@export var damage: float = 0.5
@export var knockout_damage: float = 8.0
@export_range(0.1, 10.0, 0.1, "suffix:s") var lifetime_seconds: float = 1.5
@export_range(0.0, 20.0, 0.5, "suffix:rad/s") var spin_speed: float = 6.0
@export_range(0.0, 1800.0, 25.0, "suffix:px/s²") var gravity_acceleration: float = 900.0
@export_range(100.0, 1600.0, 25.0, "suffix:px/s") var maximum_fall_speed: float = 900.0

var velocity: Vector2 = Vector2.ZERO
var source: Node = null

var _lifetime_left: float = 0.0
var _pop_countdown: float = 0.0
var _spent: bool = false

@onready var visual: Node2D = get_node_or_null("Visual") as Node2D


func _ready() -> void:
	add_to_group(&"spore_projectile")
	_lifetime_left = maxf(lifetime_seconds, 0.1)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func launch(spawn_velocity: Vector2, spawn_source: Node) -> void:
	velocity = spawn_velocity
	source = spawn_source


func _physics_process(delta: float) -> void:
	if _spent:
		# Popped: hold the burst pose briefly, then free. A node-owned countdown
		# instead of an await keeps no coroutine pointing at a freed projectile.
		_pop_countdown = maxf(_pop_countdown - delta, 0.0)
		if _pop_countdown <= 0.0:
			queue_free()
		return
	_lifetime_left -= delta
	if _lifetime_left <= 0.0:
		queue_free()
		return
	if velocity != Vector2.ZERO:
		var velocity_before_gravity := velocity
		velocity.y = minf(velocity.y + gravity_acceleration * delta, maximum_fall_speed)
		global_position += (velocity_before_gravity + velocity) * 0.5 * delta
	if visual != null:
		visual.rotation += spin_speed * delta
	_sweep_terrain()


# Static terrain never raises body_entered for a teleporting Area2D, so walls
# and floors are checked with a direct space sweep against the world layer.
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
	# The spore is spawned inside its own hurtbox area; anything belonging to
	# the shooter is ignored entirely so the spore can leave the body cleanly.
	if _belongs_to_source(hit_node):
		return
	if typeof(source) == TYPE_OBJECT and not is_instance_valid(source):
		# The shooter is gone; the spore becomes a harmless husk.
		_pop()
		return
	# Monster bodies and their separate hurtbox areas are pass-through targets:
	# spores are for the household, never friendly fire against another mushroom.
	if _belongs_to_monster_or_mushroom(hit_node):
		return
	var target := _resolve_target(hit_node)
	if target == null:
		# Terrain or something the spore cannot hurt: pop without dealing damage.
		_pop()
		return

	if target is Damage_Area:
		# Damage_Area accepts an attack object and forwards its damage/source data
		# to the owning actor; actor nodes accept the expanded damage arguments.
		target.call("take_damage", self)
	else:
		target.call("take_damage", damage, global_position, source, knockout_damage)
	_pop()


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


func _belongs_to_monster_or_mushroom(node: Node) -> bool:
	var current := node
	while current != null:
		if (
			current.is_in_group("monster")
			or current.is_in_group("monsters")
			or current.is_in_group("sporeling")
			or current.is_in_group("mushroom")
			or current.is_in_group("mushrooms")
		):
			return true
		current = current.get_parent()
	return false


func _pop() -> void:
	if _spent:
		return
	_spent = true
	_pop_countdown = 0.06
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if visual != null:
		visual.scale = Vector2.ONE * 1.6
		visual.modulate = Color(0.96, 0.9, 0.75, 0.4)
