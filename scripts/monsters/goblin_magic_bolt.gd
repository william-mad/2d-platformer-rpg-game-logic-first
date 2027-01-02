class_name GoblinMagicBolt
extends Area2D

## Guided arcane bolt cast by a Goblin Mage.
## Gently curves toward its target during early flight (capped turn rate so
## jumping or dashing cleanly dodges it), bursts on terrain or valid non-monster
## targets, and never deals friendly fire to monsters.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

@export var damage: float = 1.5
@export var knockout_damage: float = 12.0
@export_range(120.0, 620.0, 10.0, "suffix:px/s") var speed: float = 285.0
@export_range(0.0, 5.0, 0.1, "suffix:rad/s") var homing_turn_rate: float = 1.65
@export_range(0.0, 2.0, 0.05, "suffix:s") var homing_duration_seconds: float = 0.72
@export_range(0.3, 6.0, 0.1, "suffix:s") var lifetime_seconds: float = 2.6

var velocity: Vector2 = Vector2.ZERO
var source: Node = null
var target_node: Node2D = null

var _lifetime_left: float = 0.0
var _homing_left: float = 0.0
var _burst_countdown: float = 0.0
var _pulse_phase: float = 0.0
var _spent: bool = false

@onready var visual: Node2D = get_node_or_null("Visual") as Node2D


func _ready() -> void:
	add_to_group(&"goblin_magic_bolt")
	add_to_group(&"enemy_projectile")
	_lifetime_left = maxf(lifetime_seconds, 0.25)
	_homing_left = maxf(homing_duration_seconds, 0.0)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func launch(direction: Vector2, spawn_source: Node, target: Node2D = null) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	velocity = dir * maxf(speed, 80.0)
	source = spawn_source
	target_node = target


func _physics_process(delta: float) -> void:
	if _spent:
		_burst_countdown = maxf(_burst_countdown - delta, 0.0)
		if _burst_countdown <= 0.0:
			queue_free()
		return

	_lifetime_left -= delta
	if _lifetime_left <= 0.0:
		queue_free()
		return

	# Gentle capped homing during early flight; drops off cleanly if target hides!
	if _homing_left > 0.0 and target_node != null and is_instance_valid(target_node):
		_homing_left = maxf(_homing_left - delta, 0.0)
		var hidden_target := target_node.has_method("is_hidden_from_monsters") and bool(target_node.call("is_hidden_from_monsters"))
		if not hidden_target:
			var aim_pos := target_node.global_position + Vector2(0.0, -30.0)
			if target_node.has_method("get_attack_aim_position"):
				aim_pos = target_node.call("get_attack_aim_position") as Vector2
			var desired_dir := (aim_pos - global_position).normalized()
			if desired_dir.length_squared() > 0.001 and velocity.length_squared() > 1.0:
				var current_dir := velocity.normalized()
				var angle_diff := clampf(current_dir.angle_to(desired_dir), -homing_turn_rate * delta, homing_turn_rate * delta)
				velocity = current_dir.rotated(angle_diff) * velocity.length()

	var prev_pos := global_position
	global_position += velocity * delta

	_pulse_phase += delta * 18.0
	if visual != null:
		visual.rotation = velocity.angle()
		var s := 1.0 + 0.14 * sin(_pulse_phase)
		visual.scale = Vector2(s, 2.0 - s)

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
		_burst()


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
		_burst()
		return

	var target := _resolve_target(hit_node)
	if target == null:
		_burst()
		return

	if target is Damage_Area:
		target.call("take_damage", self)
	else:
		target.call("take_damage", damage, global_position, source, knockout_damage)
	_burst()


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


func _burst() -> void:
	if _spent:
		return
	_spent = true
	_burst_countdown = 0.06
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if visual != null:
		visual.scale = Vector2.ONE * 1.9
		visual.modulate = Color(0.76, 0.45, 1.0, 0.5)
	if is_inside_tree() and PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		var fx_parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
		if fx_parent != null:
			PIXEL_FX_SCRIPT.spawn(fx_parent, &"spawn/poof", global_position, {
				"loop": false,
				"auto_free": true,
				"scale": 0.24,
				"speed_scale": 2.2,
				"unshaded": true,
				"z_index": 16,
				"modulate": Color(0.72, 0.36, 1.0, 0.85),
			})
