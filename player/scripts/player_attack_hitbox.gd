class_name PlayerAttackHitbox
extends Area2D

const PunchImpact := preload("res://player/scripts/punch_impact.gd")

signal contact_registered(victim: Node, contact_position: Vector2)

var damage: float = 0.0
var knockout_damage: float = 0.0
var source_player: Node
var active_definition: AttackDefinition
var damaged_victims: Array[Node] = []
var activation_serial: int = 0
var _active: bool = false
var _strike_facing_x: float = 1.0
var _hit_stop_requested: bool = false


func _ready() -> void:
	CombatLayers.mark_attack_spell(self)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	visible = false
	monitorable = false
	monitoring = false
	_ensure_collision_shape()


func _physics_process(_delta: float) -> void:
	if not _active or active_definition == null or not monitoring:
		return
	for area in get_overlapping_areas():
		if area != null and is_instance_valid(area) and area.has_method("try_cut_with_attack"):
			_try_hit(area)


func activate(definition: AttackDefinition, attack_source: Node, facing_x: float, auto_expire: bool = true) -> void:
	cancel()
	if definition == null:
		return

	activation_serial += 1
	var current_serial := activation_serial
	active_definition = definition
	source_player = attack_source
	_strike_facing_x = -1.0 if facing_x < 0.0 else 1.0
	_hit_stop_requested = false
	var equipment_modifiers: Dictionary = {}
	if attack_source != null and attack_source.has_method("get_attack_equipment_modifiers"):
		var returned_modifiers = attack_source.call("get_attack_equipment_modifiers", definition)
		if returned_modifiers is Dictionary:
			equipment_modifiers = returned_modifiers
	var damage_multiplier := _validated_multiplier(
		equipment_modifiers.get("damage_multiplier", 1.0)
	)
	var knockout_multiplier := _validated_multiplier(
		equipment_modifiers.get("knockout_multiplier", 1.0)
	)
	damage = definition.damage * damage_multiplier
	knockout_damage = maxf(definition.knockout_damage, 0.0) * knockout_multiplier
	collision_mask = definition.collision_mask
	damaged_victims.clear()
	_apply_definition_shape(definition, facing_x)
	_apply_definition_tags(definition)
	set_active(true)
	_hit_current_overlaps()
	if not auto_expire:
		return

	await get_tree().create_timer(maxf(definition.active_seconds, 0.0), false).timeout
	if current_serial == activation_serial:
		_deactivate()


func cancel() -> void:
	activation_serial += 1
	_deactivate()


func set_active(value: bool = true) -> void:
	_active = value
	set_deferred("monitoring", value)
	visible = value


func _deactivate() -> void:
	set_active(false)
	damaged_victims.clear()
	active_definition = null
	source_player = null
	damage = 0.0
	knockout_damage = 0.0


func get_damage_source() -> Node:
	if source_player != null and is_instance_valid(source_player):
		return source_player

	var damage_source := get_parent()
	return damage_source if damage_source != null else self


func get_knockout_damage() -> float:
	return knockout_damage


func _on_body_entered(body: Node2D) -> void:
	_try_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit(area)


func _try_hit(hit_node: Node) -> void:
	if not _active or active_definition == null:
		return
	if hit_node == null or not is_instance_valid(hit_node):
		return
	if _is_source_or_child(hit_node):
		return

	if hit_node.has_method("try_cut_with_attack"):
		var shape_node := _ensure_collision_shape()
		var attack_rect := Rect2(
			shape_node.global_position - Vector2(16.0, 16.0),
			Vector2(32.0, 32.0)
		)
		if shape_node.shape != null:
			attack_rect = shape_node.global_transform * shape_node.shape.get_rect()
		hit_node.call(
			"try_cut_with_attack",
			active_definition,
			attack_rect,
			_strike_facing_x,
			get_damage_source()
		)
		return

	var victim := _get_hit_victim(hit_node)
	if victim == null or damaged_victims.has(victim):
		return
	if CombatLayers.is_combat_immune_pair(get_damage_source(), victim):
		return
	damaged_victims.append(victim)
	var contact_position := _get_contact_position(hit_node)
	var show_impact := active_definition.show_contact_effect and damage > 0.0
	var impact_facing := _strike_facing_x
	var hit_stop_seconds := active_definition.hit_stop_seconds if damage > 0.0 else 0.0
	var request_stop := hit_stop_seconds > 0.0 and not _hit_stop_requested
	var stop_source := source_player
	if request_stop:
		_hit_stop_requested = true

	var damage_events := get_node_or_null("/root/DamageEvents")
	if damage_events != null:
		damage_events.begin_attack_delivery(get_damage_source(), victim, {
			"discipline_id": active_definition.discipline_id,
			"attack_id": active_definition.attack_id,
			"attack_instance_id": get_instance_id(), "strike_serial": activation_serial,
		})
	if hit_node is Damage_Area:
		hit_node.take_damage(self)
	elif hit_node.has_method("take_damage"):
		if hit_node.has_method("set_last_damage_tags"):
			hit_node.call("set_last_damage_tags", active_definition.tags)
		hit_node.call("take_damage", damage, global_position, get_damage_source(), knockout_damage)
	if damage_events != null:
		damage_events.end_attack_delivery()
	if show_impact:
		var impact := PunchImpact.new()
		impact.configure(impact_facing)
		get_tree().root.add_child(impact)
		impact.global_position = contact_position.round()
	if request_stop and is_instance_valid(stop_source):
		var pause_system := get_node_or_null("/root/PauseSystem")
		if pause_system != null:
			pause_system.call("request_hit_stop", hit_stop_seconds, stop_source)
	contact_registered.emit(victim if is_instance_valid(victim) else null, contact_position)


func _hit_current_overlaps() -> void:
	# One bounded query per swing, not a continuous scene scan. Catch targets
	# already touching the fist without waiting for another physics update.
	var collision_shape := _ensure_collision_shape()
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = collision_shape.global_transform
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	for hit: Dictionary in get_world_2d().direct_space_state.intersect_shape(query, 32):
		_try_hit(hit.get("collider") as Node)


func _get_contact_position(hit_node: Node) -> Vector2:
	var fist_center := _ensure_collision_shape().global_position
	for child in hit_node.get_children():
		var target_shape := child as CollisionShape2D
		if target_shape == null or target_shape.disabled or target_shape.shape == null:
			continue
		var bounds: Rect2 = target_shape.global_transform * target_shape.shape.get_rect()
		return fist_center.clamp(bounds.position, bounds.end)
	return fist_center


func _get_hit_victim(hit_node: Node) -> Node:
	if hit_node is Damage_Area:
		var victim_owner := hit_node.get_parent()
		if victim_owner != null and victim_owner.has_method("take_damage"):
			return victim_owner

	if hit_node.has_method("take_damage"):
		return hit_node

	return null


func _is_source_or_child(node: Node) -> bool:
	var current := node
	while current != null:
		if current == source_player:
			return true
		current = current.get_parent()

	return false


func _apply_definition_shape(definition: AttackDefinition, facing_x: float) -> void:
	var collision_shape := _ensure_collision_shape()
	var rectangle := collision_shape.shape as RectangleShape2D
	if rectangle == null:
		rectangle = RectangleShape2D.new()
		collision_shape.shape = rectangle

	rectangle.size = Vector2(maxf(definition.hitbox_size.x, 1.0), maxf(definition.hitbox_size.y, 1.0))
	var direction_x := -1.0 if facing_x < 0.0 else 1.0
	collision_shape.position = Vector2(absf(definition.hitbox_offset.x) * direction_x, definition.hitbox_offset.y)


func _apply_definition_tags(definition: AttackDefinition) -> void:
	if definition.tags.is_empty():
		if has_meta("progression_tags"):
			remove_meta("progression_tags")
		return

	set_meta("progression_tags", definition.tags)


func _ensure_collision_shape() -> CollisionShape2D:
	for child in get_children():
		var existing_collision_shape := child as CollisionShape2D
		if existing_collision_shape != null:
			return existing_collision_shape

	var new_collision_shape := CollisionShape2D.new()
	add_child(new_collision_shape)
	return new_collision_shape


func _validated_multiplier(value: Variant) -> float:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return 1.0
	var multiplier := float(value)
	return multiplier if is_finite(multiplier) and multiplier >= 0.0 else 1.0
