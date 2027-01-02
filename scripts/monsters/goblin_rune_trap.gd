class_name GoblinRuneTrap
extends Area2D

## Delayed arcane ground rune conjured by a Goblin Mage at the player's predicted
## floor position. Displays a clear charging telegraph ring before erupting
## upward into a damaging arcane pillar.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

enum Phase {
	CHARGE,
	ERUPT,
	FADE
}

@export var damage: float = 2.0
@export var knockout_damage: float = 16.0
@export_range(0.25, 2.0, 0.05, "suffix:s") var charge_seconds: float = 0.78
@export_range(0.08, 0.6, 0.02, "suffix:s") var erupt_seconds: float = 0.22
@export_range(0.1, 0.6, 0.02, "suffix:s") var fade_seconds: float = 0.20

var source: Node = null
var phase: Phase = Phase.CHARGE

var _timer: float = 0.0
var _hit_target_ids: Dictionary = {}

@onready var rune_ring: Polygon2D = get_node_or_null("RuneRing") as Polygon2D
@onready var inner_ring: Polygon2D = get_node_or_null("InnerRing") as Polygon2D
@onready var pillar_visual: Polygon2D = get_node_or_null("PillarVisual") as Polygon2D
@onready var hit_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	add_to_group(&"goblin_rune_trap")
	add_to_group(&"enemy_projectile")
	_timer = maxf(charge_seconds, 0.2)
	monitoring = false
	monitorable = false
	if pillar_visual != null:
		pillar_visual.visible = false


func setup(caster: Node) -> void:
	source = caster


func _physics_process(delta: float) -> void:
	_timer = maxf(_timer - delta, 0.0)
	match phase:
		Phase.CHARGE:
			var progress := 1.0 - (_timer / maxf(charge_seconds, 0.05))
			progress = clampf(progress, 0.0, 1.0)
			if rune_ring != null:
				var pulse := 0.92 + 0.12 * sin(progress * 26.0)
				rune_ring.scale = Vector2(pulse, pulse)
				rune_ring.color = Color(0.84, 0.24, 0.92, lerpf(0.45, 0.92, progress))
			if inner_ring != null:
				var s := lerpf(0.25, 1.0, progress)
				inner_ring.scale = Vector2(s, s)
				inner_ring.color = Color(1.0, 0.72, 0.95, lerpf(0.35, 0.95, progress))
			if _timer <= 0.0:
				_begin_eruption()

		Phase.ERUPT:
			_apply_eruption_damage()
			if pillar_visual != null:
				var t := _timer / maxf(erupt_seconds, 0.05)
				pillar_visual.scale = Vector2(lerpf(0.7, 1.15, t), 1.0)
			if _timer <= 0.0:
				phase = Phase.FADE
				_timer = maxf(fade_seconds, 0.08)
				monitoring = false

		Phase.FADE:
			var alpha := _timer / maxf(fade_seconds, 0.05)
			modulate.a = clampf(alpha, 0.0, 1.0)
			if _timer <= 0.0:
				queue_free()


func _begin_eruption() -> void:
	phase = Phase.ERUPT
	_timer = maxf(erupt_seconds, 0.1)
	monitoring = true
	if pillar_visual != null:
		pillar_visual.visible = true
		pillar_visual.scale = Vector2(1.15, 1.0)
	if is_inside_tree() and PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		var fx_parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
		if fx_parent != null:
			PIXEL_FX_SCRIPT.spawn(fx_parent, &"spawn/poof", global_position + Vector2(0.0, -16.0), {
				"loop": false,
				"auto_free": true,
				"scale": 0.42,
				"speed_scale": 1.6,
				"unshaded": true,
				"z_index": 16,
				"modulate": Color(0.86, 0.32, 1.0, 0.85),
			})
	_apply_eruption_damage()


func _apply_eruption_damage() -> void:
	for body in get_overlapping_bodies():
		_try_damage(body)
	for area in get_overlapping_areas():
		_try_damage(area)
	if is_inside_tree() and hit_shape != null and hit_shape.shape != null:
		var world_2d := get_world_2d()
		if world_2d != null and world_2d.direct_space_state != null:
			var params := PhysicsShapeQueryParameters2D.new()
			params.shape = hit_shape.shape
			params.transform = hit_shape.global_transform
			params.collision_mask = collision_mask
			params.collide_with_bodies = true
			params.collide_with_areas = true
			for hit in world_2d.direct_space_state.intersect_shape(params, 12):
				_try_damage(hit.get("collider") as Node)


func _try_damage(hit_node: Node) -> void:
	if hit_node == null or not is_instance_valid(hit_node):
		return
	if _belongs_to_monster(hit_node):
		return
	var target := _resolve_target(hit_node)
	if target == null:
		return
	var target_id := target.get_instance_id()
	if _hit_target_ids.has(target_id):
		return
	_hit_target_ids[target_id] = true
	if target is Damage_Area:
		target.call("take_damage", self)
	else:
		target.call("take_damage", damage, global_position, source, knockout_damage)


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
