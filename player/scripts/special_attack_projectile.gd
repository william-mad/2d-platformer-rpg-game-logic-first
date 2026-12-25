class_name PlayerSpecialAttackProjectile extends Area2D

const ROCK_SHEET_PATH := "res://images/sprites/effects/earth/rock.png"
const Impact := preload("res://player/scripts/earth_spell_impact.gd")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

const PROGRESSION_TAGS: Array[StringName] = [&"magic"]

@export var damage: float = 15.0
@export var knockout_damage: float = 0.0
@export var speed: float = 560.0
@export var lifetime: float = 1.1
@export var collision_radius: float = 17.0
@export var collision_mask_value: int = 129

var source_player: Node
var direction: Vector2 = Vector2.RIGHT
var elapsed: float = 0.0
var launched: bool = false
var has_hit: bool = false
var visual_frame: int = 0
var sweep: ShapeCast2D
var _rock_sheet: Texture2D
var spell_element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH
var spell_id: StringName = &"earth_projectile"
var _elemental_fx: PixelFxPlayer
var _touched_foliage: Array[Node] = []


func set_element(element: StringName, id_value: StringName = &"") -> void:
	spell_element = element if element != &"" else ProgressionIds.MAGIC_ELEMENT_EARTH
	if id_value != &"":
		spell_id = id_value
	var tags: Array[StringName] = [&"magic", spell_element]
	set_meta("progression_tags", tags)
	set_meta("spell_element", spell_element)
	set_meta("spell_id", spell_id)


func _ready() -> void:
	_rock_sheet = load(ROCK_SHEET_PATH) as Texture2D
	set_meta("progression_tags", PROGRESSION_TAGS)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 10
	CombatLayers.mark_attack_spell(self)
	collision_mask = collision_mask_value
	monitoring = false
	monitorable = false

	_ensure_collision_shape()
	queue_redraw()


func launch(
	from_position: Vector2,
	travel_direction: Vector2,
	attack_source: Node,
	attack_damage: float = 15.0,
	attack_speed: float = 560.0,
	attack_lifetime: float = 1.1,
	attack_radius: float = 17.0,
	attack_collision_mask: int = 129,
	attack_knockout_damage: float = 0.0
) -> void:
	source_player = attack_source
	damage = attack_damage
	knockout_damage = maxf(attack_knockout_damage, 0.0)
	speed = maxf(attack_speed, 0.0)
	lifetime = maxf(attack_lifetime, 0.01)
	collision_radius = maxf(attack_radius, 1.0)
	collision_mask_value = attack_collision_mask
	collision_mask = collision_mask_value
	direction = travel_direction.normalized()

	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT

	global_position = from_position
	elapsed = 0.0
	launched = true
	has_hit = false
	visual_frame = 0
	_touched_foliage.clear()

	_ensure_collision_shape()
	if sweep == null:
		sweep = ShapeCast2D.new()
		sweep.enabled = false # Only the explicit sweep below runs; no second automatic query.
		sweep.collide_with_areas = true
		sweep.collide_with_bodies = true
		sweep.max_results = 8
		add_child(sweep)
	sweep.shape = _get_collision_shape().shape
	sweep.collision_mask = collision_mask_value
	sweep.clear_exceptions()
	sweep.add_exception(self)
	_exclude_source_shapes(source_player)
	_sync_elemental_visual()
	queue_redraw()


func _sync_elemental_visual() -> void:
	if _elemental_fx != null and is_instance_valid(_elemental_fx):
		_elemental_fx.queue_free()
		_elemental_fx = null
	if spell_element != ProgressionIds.MAGIC_ELEMENT_FIRE:
		return
	if PIXEL_FX_SCRIPT.has_effect(&"fire/fireball"):
		_elemental_fx = PIXEL_FX_SCRIPT.spawn(self, &"fire/fireball", global_position, {
			"scale": 0.95,
			"speed_scale": 1.35,
			"flip_h": direction.x < 0.0,
			"loop": true,
			"auto_free": false,
			"unshaded": true,
			"z_index": 11,
		})
		if _elemental_fx != null:
			_elemental_fx.position = Vector2.ZERO


func get_damage_source() -> Node:
	return source_player if is_instance_valid(source_player) else self


func get_knockout_damage() -> float:
	return knockout_damage


func _physics_process(delta: float) -> void:
	if not launched or has_hit:
		return

	elapsed += delta
	if elapsed >= lifetime:
		queue_free()
		return

	var motion := direction * speed * delta
	var moved := false
	for _attempt in range(8):
		sweep.target_position = to_local(global_position + motion)
		sweep.force_shapecast_update()
		if not sweep.is_colliding():
			global_position += motion
			moved = true
			break

		var excluded_pass_through := false
		for index in range(sweep.get_collision_count()):
			var col_node := sweep.get_collider(index) as Node
			if _ignore_immune_collider(col_node) or _handle_foliage_pass_through(col_node):
				excluded_pass_through = true
		if excluded_pass_through:
			continue

		var fraction := sweep.get_closest_collision_safe_fraction()
		global_position += motion * fraction
		for index in range(sweep.get_collision_count()):
			_try_hit(sweep.get_collider(index) as Node, sweep.get_collision_point(index))
			if has_hit:
				return
		global_position += motion * (1.0 - fraction)
		moved = true
		break
	if not moved:
		global_position += motion
	_ignite_tracked_foliage(collision_radius + 18.0)
	var next_frame := int(elapsed / 0.07) % 4
	if next_frame != visual_frame:
		visual_frame = next_frame
		queue_redraw()


func _draw() -> void:
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		if _elemental_fx == null or not is_instance_valid(_elemental_fx):
			draw_circle(Vector2.ZERO, collision_radius * 0.85, Color(1.0, 0.45, 0.12, 0.92))
			draw_circle(Vector2.ZERO, collision_radius * 0.45, Color(1.0, 0.92, 0.56, 0.95))
		return
	if _rock_sheet == null:
		_rock_sheet = load(ROCK_SHEET_PATH) as Texture2D
	var visual_scale := Vector2.ONE * collision_radius / 17.0
	if is_zero_approx(direction.y):
		visual_scale.x *= signf(direction.x)
		draw_set_transform(Vector2.ZERO, 0.0, visual_scale)
	else:
		draw_set_transform(Vector2.ZERO, direction.angle(), visual_scale)
	if _rock_sheet != null:
		draw_texture_rect_region(_rock_sheet, Rect2(-40, -24, 64, 48), Rect2(visual_frame * 64, 0, 64, 48))


func _exit_tree() -> void:
	_rock_sheet = null


func _try_hit(hit_node: Node, contact: Vector2 = Vector2.INF) -> void:
	if not launched or has_hit or not is_instance_valid(hit_node) or _is_source_or_child(hit_node):
		return
	if _ignore_immune_collider(hit_node):
		return
	var damageable := hit_node is Damage_Area or hit_node.has_method("take_damage")
	if not damageable and not hit_node is PhysicsBody2D and not hit_node is TileMapLayer:
		return
	has_hit = true
	var point := contact if contact.is_finite() else Impact.contact_point(hit_node, global_position)
	if hit_node is Damage_Area:
		hit_node.take_damage(self)
	elif damageable:
		if hit_node.has_method("set_last_damage_tags"):
			var damage_tags: Array[StringName] = [&"magic", spell_element]
			hit_node.call("set_last_damage_tags", damage_tags)
		hit_node.call("take_damage", damage, global_position, get_damage_source(), knockout_damage)
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		_ignite_tracked_foliage(collision_radius + 32.0, point)
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and PIXEL_FX_SCRIPT.has_effect(&"explosions/small-explosion"):
		PIXEL_FX_SCRIPT.spawn(get_parent(), &"explosions/small-explosion", point, {
			"scale": 0.9,
			"speed_scale": 1.3,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 12,
		})
	else:
		Impact.spawn(get_parent(), point, direction)
	if damageable and damage > 0.0:
		Impact.request_stop(self, source_player, 0.025)
	queue_free()


func _handle_foliage_pass_through(hit_node: Node) -> bool:
	if hit_node == null or not is_instance_valid(hit_node):
		return false
	if not (hit_node.has_method("try_ignite_with_fire") or hit_node.has_method("try_cut_with_attack")):
		return false
	if hit_node is CollisionObject2D:
		sweep.add_exception(hit_node)
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and hit_node.has_method("try_ignite_with_fire"):
		if not _touched_foliage.has(hit_node):
			_touched_foliage.append(hit_node)
		hit_node.call("try_ignite_with_fire", global_position, collision_radius + 18.0, get_damage_source())
	return true


func _ignite_tracked_foliage(ignite_radius: float, pos_override: Vector2 = Vector2.INF) -> void:
	if spell_element != ProgressionIds.MAGIC_ELEMENT_FIRE or _touched_foliage.is_empty():
		return
	var pos := pos_override if pos_override.is_finite() else global_position
	var alive: Array[Node] = []
	for area in _touched_foliage:
		if area == null or not is_instance_valid(area):
			continue
		alive.append(area)
		area.call("try_ignite_with_fire", pos, ignite_radius, get_damage_source())
	_touched_foliage = alive


func _ignore_immune_collider(hit_node: Node) -> bool:
	if not CombatLayers.is_combat_immune_pair(get_damage_source(), hit_node):
		return false
	if hit_node is CollisionObject2D:
		sweep.add_exception(hit_node)
	var actor := CombatLayers.resolve_combat_actor(hit_node)
	if actor != null:
		_exclude_source_shapes(actor)
	return true


func _exclude_source_shapes(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is CollisionObject2D:
		sweep.add_exception(node)
	for child in node.get_children():
		_exclude_source_shapes(child)


func _is_source_or_child(node: Node) -> bool:
	var current := node
	while current != null:
		if current == source_player:
			return true

		current = current.get_parent()

	return false


func _ensure_collision_shape() -> void:
	var collision_shape := _get_collision_shape()
	if collision_shape == null:
		collision_shape = CollisionShape2D.new()
		add_child(collision_shape)

	var circle := collision_shape.shape as CircleShape2D
	if circle == null:
		circle = CircleShape2D.new()
		collision_shape.shape = circle

	circle.radius = collision_radius
	# ShapeCast uses the resource; an additional monitoring Area would duplicate work.
	collision_shape.disabled = true


func _get_collision_shape() -> CollisionShape2D:
	for child in get_children():
		var collision_shape := child as CollisionShape2D
		if collision_shape != null:
			return collision_shape

	return null
