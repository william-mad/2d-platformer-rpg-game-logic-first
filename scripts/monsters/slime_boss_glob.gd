class_name SlimeBossGlob
extends Area2D

## Dissolving toxic/acid gelatinous projectile launched by SlimeBoss when its
## active minion cap is reached. Uses the same pixel-snapped jelly shader in
## airborne orb mode and pops into harmless goo droplets on hit or terrain.

@export var damage: float = 1.25
@export var knockout_damage: float = 12.0
@export_range(0.2, 8.0, 0.1, "suffix:s") var lifetime_seconds: float = 2.6
@export_range(0.0, 2200.0, 25.0, "suffix:px/s²") var gravity_acceleration: float = 1100.0
@export_range(100.0, 1800.0, 25.0, "suffix:px/s") var maximum_fall_speed: float = 980.0
@export var glob_color: Color = Color(0.42, 0.96, 0.32, 0.90)

var velocity: Vector2 = Vector2.ZERO
var source: Node = null

var _lifetime_left: float = 0.0
var _pop_countdown: float = 0.0
var _wave_phase: float = 0.0
var _spent: bool = false
var _blob_mat: ShaderMaterial

@onready var blob_rect: ColorRect = get_node_or_null("BlobRect") as ColorRect
@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
var _trail_particles: CPUParticles2D


func _ready() -> void:
	add_to_group(&"slime_boss_glob")
	_lifetime_left = maxf(lifetime_seconds, 0.2)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_setup_visuals()


func _setup_visuals() -> void:
	if blob_rect != null and blob_rect.material is ShaderMaterial:
		_blob_mat = (blob_rect.material as ShaderMaterial).duplicate() as ShaderMaterial
		_blob_mat.resource_local_to_scene = true
		blob_rect.material = _blob_mat
		_blob_mat.set_shader_parameter(&"show_eyes", false)
		_blob_mat.set_shader_parameter(&"airborne_amount", 1.0)
		_blob_mat.set_shader_parameter(&"air_wave_strength", 0.9)
		_blob_mat.set_shader_parameter(&"base_color", glob_color)
		_blob_mat.set_shader_parameter(&"outline_color", Color(
			clampf(glob_color.r * 0.24, 0.02, 0.35),
			clampf(glob_color.g * 0.26, 0.02, 0.35),
			clampf(glob_color.b * 0.32 + 0.03, 0.03, 0.40),
			1.0
		))

	_trail_particles = CPUParticles2D.new()
	_trail_particles.name = "GooTrail"
	_trail_particles.amount = 10
	_trail_particles.lifetime = 0.26
	_trail_particles.local_coords = false
	_trail_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_trail_particles.emission_sphere_radius = 5.0
	_trail_particles.direction = Vector2(0.0, -1.0)
	_trail_particles.spread = 180.0
	_trail_particles.gravity = Vector2(0.0, 160.0)
	_trail_particles.initial_velocity_min = 10.0
	_trail_particles.initial_velocity_max = 36.0
	_trail_particles.scale_amount_min = 2.0
	_trail_particles.scale_amount_max = 4.0
	_trail_particles.color = Color(glob_color.r, glob_color.g, glob_color.b, 0.82)
	add_child(_trail_particles)


func launch(spawn_velocity: Vector2, spawn_source: Node, tint_color: Color = Color(-1.0, 0.0, 0.0, 1.0)) -> void:
	velocity = spawn_velocity
	source = spawn_source
	if tint_color.r >= 0.0:
		glob_color = tint_color
		if _blob_mat != null:
			_blob_mat.set_shader_parameter(&"base_color", glob_color)
			_blob_mat.set_shader_parameter(&"outline_color", Color(
				clampf(glob_color.r * 0.24, 0.02, 0.35),
				clampf(glob_color.g * 0.26, 0.02, 0.35),
				clampf(glob_color.b * 0.32 + 0.03, 0.03, 0.40),
				1.0
			))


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

	var prev_vel := velocity
	velocity.y = minf(velocity.y + gravity_acceleration * delta, maximum_fall_speed)
	global_position += (prev_vel + velocity) * 0.5 * delta

	_wave_phase += delta * 22.0
	if _blob_mat != null:
		_blob_mat.set_shader_parameter(&"air_wave_phase", _wave_phase)
		if velocity.length_squared() > 4.0:
			_blob_mat.set_shader_parameter(&"flight_dir", velocity.normalized())

	_sweep_terrain()


func _sweep_terrain() -> void:
	if _spent or not is_inside_tree():
		return
	var world := get_world_2d()
	if world == null or world.direct_space_state == null:
		return
	if collision_shape == null or collision_shape.shape == null:
		return
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = collision_shape.shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = 1
	params.collide_with_areas = false
	params.collide_with_bodies = true
	params.exclude = [get_rid()]
	if not world.direct_space_state.intersect_shape(params, 1).is_empty():
		_pop()


func _on_body_entered(body: Node2D) -> void:
	_try_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit(area)


func _try_hit(hit_node: Node) -> void:
	if _spent or hit_node == null or not is_instance_valid(hit_node):
		return
	if _belongs_to_source(hit_node) or _belongs_to_monster(hit_node):
		return
	if source != null and not is_instance_valid(source):
		_pop()
		return

	var target := _resolve_target(hit_node)
	if target == null:
		_pop()
		return

	var hit_position := global_position
	_pop()
	call_deferred("_deliver_damage", target, hit_position)


func _deliver_damage(target: Node, hit_position: Vector2) -> void:
	if target == null or not is_instance_valid(target):
		return
	var dmg_source: Node = source if (source != null and is_instance_valid(source)) else self
	if target is Damage_Area:
		target.call("take_damage", self)
	else:
		target.call("take_damage", damage, hit_position, dmg_source, knockout_damage)


func _belongs_to_source(node: Node) -> bool:
	if source == null or not is_instance_valid(source):
		return false
	var walker: Node = node
	while walker != null and is_instance_valid(walker):
		if walker == source:
			return true
		walker = walker.get_parent()
	return false


func _belongs_to_monster(node: Node) -> bool:
	var walker: Node = node
	while walker != null and is_instance_valid(walker):
		if (
			walker.is_in_group(&"monster")
			or walker.is_in_group(&"monsters")
			or walker.is_in_group(&"enemy")
			or walker.is_in_group(&"enemies")
		):
			return true
		walker = walker.get_parent()
	return false


func _resolve_target(hit_node: Node) -> Node:
	if hit_node is Damage_Area:
		var owner_node := hit_node.get_parent()
		if owner_node != null and is_instance_valid(owner_node) and owner_node.has_method("take_damage"):
			return hit_node
	if hit_node.has_method("take_damage"):
		return hit_node
	var parent := hit_node.get_parent()
	if parent != null and is_instance_valid(parent) and parent.has_method("take_damage"):
		return parent
	return null


func get_damage_source() -> Node:
	return source if (source != null and is_instance_valid(source)) else self


func _pop() -> void:
	if _spent:
		return
	_spent = true
	_pop_countdown = 0.24
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if collision_shape != null:
		collision_shape.set_deferred("disabled", true)
	if blob_rect != null:
		blob_rect.visible = false
	if _trail_particles != null:
		_trail_particles.emitting = false
	_spawn_splat_burst()


func _spawn_splat_burst() -> void:
	var burst := CPUParticles2D.new()
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.amount = 10
	burst.lifetime = 0.22
	burst.direction = Vector2(0.0, -1.0)
	burst.spread = 180.0
	burst.gravity = Vector2(0.0, 420.0)
	burst.initial_velocity_min = 45.0
	burst.initial_velocity_max = 130.0
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.0
	burst.color = Color(glob_color.r, glob_color.g, glob_color.b, 0.92)
	add_child(burst)
	burst.emitting = true
