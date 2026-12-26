class_name PlayerSpecialAttackWall extends Area2D

const WALL_SHEET_PATH := "res://images/sprites/effects/earth/wall.png"
const DUST_SHEET_PATH := "res://images/sprites/effects/earth/dust.png"
const EARTH_SPIKE_FX_ID := &"nature/earth-spike"
const Impact := preload("res://player/scripts/earth_spell_impact.gd")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

const PROGRESSION_TAGS: Array[StringName] = [&"magic"]

@export var damage: float = 25.0
@export var knockout_damage: float = 0.0
@export var speed: float = 320.0
@export var lifetime: float = 0.9
@export var grow_time: float = 0.35
@export var start_size: Vector2 = Vector2(17.0, 35.0)
@export var final_size: Vector2 = Vector2(68.0, 140.0)
@export var push_speed: float = 460.0
@export var collision_mask_value: int = 129
@export var earth_spike_spacing: float = 52.0

var source_player: Node
var direction: Vector2 = Vector2.RIGHT
var elapsed: float = 0.0
var launched: bool = false
var current_size: Vector2 = start_size
var damaged_victims: Array[Node] = []
var stopped: bool = false
var hit_stop_requested: bool = false
var visual_frame: int = 0
var world_sweep: ShapeCast2D
var _wall_sheet: Texture2D
var _dust_sheet: Texture2D
var spell_element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH
var spell_id: StringName = &"earth_wall"
var _flame_fx: PixelFxPlayer
var _earth_spike_fx_enabled: bool = false
var _earth_distance_traveled: float = 0.0
var _next_earth_spike_distance: float = 0.0
var _earth_spikes_spawned: int = 0
var _spawned_earth_spikes: Array[PixelFxPlayer] = []


func set_element(element: StringName, id_value: StringName = &"") -> void:
	spell_element = element if element != &"" else ProgressionIds.MAGIC_ELEMENT_EARTH
	if id_value != &"":
		spell_id = id_value
	set_meta("progression_tags", [&"magic", spell_element])
	set_meta("spell_element", spell_element)
	set_meta("spell_id", spell_id)


func _ready() -> void:
	_wall_sheet = load(WALL_SHEET_PATH) as Texture2D
	_dust_sheet = load(DUST_SHEET_PATH) as Texture2D
	set_meta("progression_tags", PROGRESSION_TAGS)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 10
	CombatLayers.mark_attack_spell(self)
	collision_mask = collision_mask_value
	monitoring = true
	monitorable = false

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	_update_wall_shape()
	if world_sweep == null:
		world_sweep = ShapeCast2D.new()
		world_sweep.enabled = false
		world_sweep.collide_with_areas = false
		world_sweep.collide_with_bodies = true
		world_sweep.max_results = 8
		world_sweep.shape = RectangleShape2D.new()
		add_child(world_sweep)
	queue_redraw()


func launch(
	from_position: Vector2,
	travel_direction: Vector2,
	attack_source: Node,
	attack_damage: float = 25.0,
	attack_speed: float = 320.0,
	attack_lifetime: float = 0.9,
	attack_grow_time: float = 0.35,
	attack_start_size: Vector2 = Vector2(17.0, 35.0),
	attack_final_size: Vector2 = Vector2(68.0, 140.0),
	attack_push_speed: float = 460.0,
	attack_collision_mask: int = 129,
	attack_knockout_damage: float = 0.0
) -> void:
	source_player = attack_source
	damage = attack_damage
	knockout_damage = maxf(attack_knockout_damage, 0.0)
	speed = maxf(attack_speed, 0.0)
	lifetime = maxf(attack_lifetime, 0.01)
	grow_time = maxf(attack_grow_time, 0.0)
	start_size = _sanitize_size(attack_start_size)
	final_size = _sanitize_size(attack_final_size)
	push_speed = maxf(attack_push_speed, 0.0)
	collision_mask_value = attack_collision_mask
	collision_mask = collision_mask_value
	direction = travel_direction.normalized()

	if is_zero_approx(direction.x):
		direction = Vector2.RIGHT
	else:
		direction = Vector2(signf(direction.x), 0.0)

	global_position = from_position
	elapsed = 0.0
	launched = true
	current_size = start_size
	damaged_victims.clear()
	stopped = false
	hit_stop_requested = false
	visual_frame = 0
	_earth_distance_traveled = 0.0
	_next_earth_spike_distance = 0.0
	_earth_spikes_spawned = 0
	_spawned_earth_spikes.clear()
	world_sweep.collision_mask = collision_mask_value
	world_sweep.clear_exceptions()
	_exclude_source_shapes(source_player)

	_update_wall_shape()
	_sync_elemental_visual()
	queue_redraw()


func is_static_pillar() -> bool:
	return spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE


func get_spawned_earth_spike_count() -> int:
	return _earth_spikes_spawned


func _sync_elemental_visual() -> void:
	if _flame_fx != null and is_instance_valid(_flame_fx):
		_flame_fx.queue_free()
		_flame_fx = null
	_earth_spike_fx_enabled = false
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		if PIXEL_FX_SCRIPT.has_effect(&"fire/flame-pillar"):
			# fire/flame-pillar pivot [92, 232] is already anchored at the ground baseline;
			# playing one-shot bottom-up from Vector2(0, 4) keeps the eruption flush with the floor.
			_flame_fx = PIXEL_FX_SCRIPT.spawn(self, &"fire/flame-pillar", global_position, {
				"scale": 0.92,
				"speed_scale": 2.2,
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 11,
			})
			if _flame_fx != null:
				_flame_fx.position = Vector2(0.0, 4.0)
		return
	if PIXEL_FX_SCRIPT.has_effect(EARTH_SPIKE_FX_ID):
		_earth_spike_fx_enabled = true
		_spawn_progressive_earth_spike(global_position + Vector2(direction.x * 16.0, 0.0))
		_next_earth_spike_distance = maxf(earth_spike_spacing * 0.82, 28.0)


func get_damage_source() -> Node:
	return source_player if is_instance_valid(source_player) else self


func get_knockout_damage() -> float:
	return knockout_damage


func _physics_process(delta: float) -> void:
	if not launched or stopped:
		return

	elapsed += delta
	if elapsed >= lifetime:
		_finish_wall(false)
		return

	var next_frame := int(elapsed / 0.08) % 4
	if next_frame != visual_frame:
		visual_frame = next_frame
		queue_redraw()
	_update_growth()
	if is_static_pillar():
		_damage_overlapping_victims()
		return
	var motion := direction * speed * delta
	var prev_x := global_position.x
	# Sweep solids as well as monitoring hurtboxes. A half-pixel clearance keeps
	# a grounded cast from treating the floor it rests on as a forward obstacle.
	world_sweep.shape.size = Vector2(current_size.x, maxf(current_size.y - 0.5, 0.5))
	world_sweep.position = Vector2(current_size.x * 0.5 * direction.x, -current_size.y * 0.5 - 0.25)
	var moved := false
	for _attempt in range(8):
		world_sweep.target_position = to_local(global_position + motion)
		world_sweep.force_shapecast_update()
		if not world_sweep.is_colliding():
			global_position += motion
			moved = true
			break

		var excluded_immune := false
		for index in range(world_sweep.get_collision_count()):
			if _ignore_immune_collider(world_sweep.get_collider(index) as Node):
				excluded_immune = true
		if excluded_immune:
			continue

		var fraction := world_sweep.get_closest_collision_safe_fraction()
		global_position += motion * fraction
		for index in range(world_sweep.get_collision_count()):
			_try_hit(world_sweep.get_collider(index) as Node, world_sweep.get_collision_point(index))
			if stopped:
				return
		global_position += motion * (1.0 - fraction)
		moved = true
		break
	if not moved:
		global_position += motion
	_step_progressive_earth_spikes(absf(global_position.x - prev_x))
	_push_overlapping_victims()


func _step_progressive_earth_spikes(step_dx: float) -> void:
	if not _earth_spike_fx_enabled or spell_element != ProgressionIds.MAGIC_ELEMENT_EARTH:
		return
	_earth_distance_traveled += step_dx
	while _earth_distance_traveled >= _next_earth_spike_distance and _earth_spikes_spawned < 9:
		var lead_x := global_position.x + direction.x * clampf(current_size.x * 0.55, 18.0, 42.0)
		_spawn_progressive_earth_spike(Vector2(lead_x, global_position.y))
		var step_grow := lerpf(0.86, 1.16, clampf(float(_earth_spikes_spawned) / 5.0, 0.0, 1.0))
		_next_earth_spike_distance += maxf(earth_spike_spacing * step_grow, 32.0)


func _spawn_progressive_earth_spike(world_pos: Vector2) -> void:
	var fx_parent := get_parent()
	if fx_parent == null or not PIXEL_FX_SCRIPT.has_effect(EARTH_SPIKE_FX_ID):
		return
	var snapped_pos := _snap_spike_to_ground(world_pos)
	var growth_t := clampf(
		maxf(float(_earth_spikes_spawned) / 4.0, (current_size.y - start_size.y) / maxf(final_size.y - start_size.y, 1.0)),
		0.0,
		1.0
	)
	var sx := lerpf(0.46, 1.06, growth_t)
	var sy := lerpf(0.44, 1.24, growth_t)
	var flip_spike := ((_earth_spikes_spawned % 2) == 1) != (direction.x < 0.0)
	var fx := PIXEL_FX_SCRIPT.spawn(fx_parent, EARTH_SPIKE_FX_ID, snapped_pos + Vector2(0.0, 3.0), {
		"scale": Vector2(sx, sy),
		"speed_scale": lerpf(2.05, 1.65, growth_t),
		"flip_h": flip_spike,
		"loop": false,
		"auto_free": true,
		"unshaded": true,
		"z_index": 10 + (_earth_spikes_spawned % 2),
	})
	if fx != null:
		_earth_spikes_spawned += 1
		_spawned_earth_spikes.append(fx)


func _snap_spike_to_ground(world_pos: Vector2) -> Vector2:
	if not is_inside_tree() or get_world_2d() == null:
		return world_pos
	var space := get_world_2d().direct_space_state
	if space == null:
		return world_pos
	var query := PhysicsRayQueryParameters2D.create(
		Vector2(world_pos.x, world_pos.y - 26.0),
		Vector2(world_pos.x, world_pos.y + 44.0),
		513
	)
	if source_player is CollisionObject2D:
		query.exclude = [(source_player as CollisionObject2D).get_rid()]
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector2 = hit.get("position", world_pos)
		return Vector2(world_pos.x, hit_pos.y)
	return world_pos


func _draw() -> void:
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		if _flame_fx == null or not is_instance_valid(_flame_fx):
			draw_rect(_get_wall_rect(), Color(0.98, 0.42, 0.12, 0.72))
		return
	if _dust_sheet == null:
		_dust_sheet = load(DUST_SHEET_PATH) as Texture2D
	if _earth_spike_fx_enabled:
		# Progressive nature/earth-spike PixelFx clusters carry the jagged rock silhouettes;
		# draw only the advancing ground-rupture dust plume at the front of the wave.
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(direction.x, 1.0))
		if _dust_sheet != null:
			draw_texture_rect_region(_dust_sheet, Rect2(-22, -24, 78, 30), Rect2(visual_frame * 80, 0, 80, 32), Color(1.0, 0.96, 0.9, 0.78))
		return
	if _wall_sheet == null:
		_wall_sheet = load(WALL_SHEET_PATH) as Texture2D
	# Reveal the stone from the ground instead of stretching its pixels as it grows.
	var revealed := Vector2(68, 140) * (current_size / final_size)
	revealed = revealed.clamp(Vector2.ONE, Vector2(68, 140)).round()
	var region := Rect2(Vector2(visual_frame * 80 + 6 + (68 - revealed.x) * 0.5, 0).round(), revealed)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(direction.x, 1.0))
	if _wall_sheet != null:
		draw_texture_rect_region(_wall_sheet, Rect2(Vector2(0, -current_size.y).round(), current_size.round()), region)
	if _dust_sheet != null:
		draw_texture_rect_region(_dust_sheet, Rect2(-28, -24, 80, 32), Rect2(visual_frame * 80, 0, 80, 32))


func _exit_tree() -> void:
	_wall_sheet = null
	_dust_sheet = null


func _on_body_entered(body: Node2D) -> void:
	_try_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit(area)


func _try_hit(hit_node: Node, contact: Vector2 = Vector2.INF) -> void:
	if not launched or stopped or not is_instance_valid(hit_node):
		return

	if _is_source_or_child(hit_node):
		return
	if _ignore_immune_collider(hit_node):
		return

	if hit_node.has_method("try_ignite_with_fire") or hit_node.has_method("try_cut_with_attack"):
		if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and hit_node.has_method("try_ignite_with_fire"):
			hit_node.call("try_ignite_with_fire", global_position, current_size.x * 0.55 + 18.0, get_damage_source())
		return

	var victim := _get_hit_victim(hit_node)
	if victim == null:
		if not is_static_pillar():
			_stop_on_world_hit(hit_node, contact)
		return

	if push_speed > 0.0:
		_push_victim(victim)
	if damaged_victims.has(victim):
		return

	damaged_victims.append(victim)
	var center_offset_x := 0.0 if is_static_pillar() else (current_size.x * direction.x)
	var point := contact if contact.is_finite() else Impact.contact_point(hit_node, global_position + Vector2(center_offset_x, -current_size.y * 0.5))
	if hit_node is Damage_Area:
		hit_node.take_damage(self)
	elif hit_node.has_method("take_damage"):
		if hit_node.has_method("set_last_damage_tags"):
			var damage_tags: Array[StringName] = [&"magic", spell_element]
			hit_node.call("set_last_damage_tags", damage_tags)
		hit_node.call("take_damage", damage, global_position, get_damage_source(), knockout_damage)
	if damaged_victims.size() <= 8:
		if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE and PIXEL_FX_SCRIPT.has_effect(&"explosions/small-explosion"):
			PIXEL_FX_SCRIPT.spawn(get_parent(), &"explosions/small-explosion", point, {
				"scale": 0.45,
				"speed_scale": 1.6,
				"loop": false,
				"auto_free": true,
				"unshaded": true,
				"z_index": 12,
			})
		else:
			Impact.spawn(get_parent(), point, direction)
	if damage > 0.0 and not hit_stop_requested:
		hit_stop_requested = true
		Impact.request_stop(self, source_player, 0.04)


func _get_hit_victim(hit_node: Node) -> Node:
	if hit_node is Damage_Area:
		var victim_owner := hit_node.get_parent()
		if victim_owner != null and victim_owner.has_method("take_damage"):
			return victim_owner

	if hit_node.has_method("take_damage"):
		return hit_node

	return null


func _damage_overlapping_victims() -> void:
	for area in get_overlapping_areas():
		if area != null and is_instance_valid(area):
			_try_hit(area)
	for body in get_overlapping_bodies():
		if body != null and is_instance_valid(body):
			_try_hit(body)


func _push_overlapping_victims() -> void:
	for area in get_overlapping_areas():
		if area == null or not is_instance_valid(area):
			continue

		if _is_source_or_child(area):
			continue

		var victim := _get_hit_victim(area)
		if victim != null:
			_push_victim(victim)


func _push_victim(victim: Node) -> void:
	if CombatLayers.is_combat_immune_pair(get_damage_source(), victim):
		return
	var character := victim as CharacterBody2D
	if character == null or not is_instance_valid(character):
		return

	var pushed_velocity := character.velocity
	var target_x := direction.x * push_speed
	if direction.x > 0.0:
		pushed_velocity.x = maxf(pushed_velocity.x, target_x)
	else:
		pushed_velocity.x = minf(pushed_velocity.x, target_x)

	character.velocity = pushed_velocity


func _ignore_immune_collider(hit_node: Node) -> bool:
	if not CombatLayers.is_combat_immune_pair(get_damage_source(), hit_node):
		return false
	if hit_node is CollisionObject2D:
		world_sweep.add_exception(hit_node)
	var actor := CombatLayers.resolve_combat_actor(hit_node)
	if actor != null:
		_exclude_source_shapes(actor)
	return true


func _stop_on_world_hit(hit_node: Node, contact: Vector2 = Vector2.INF) -> void:
	if hit_node is PhysicsBody2D or hit_node is TileMapLayer:
		_finish_wall(true, contact)


func _finish_wall(collided: bool, contact: Vector2 = Vector2.INF) -> void:
	if stopped:
		return
	stopped = true
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		queue_free()
		return
	if collided:
		var point := contact if contact.is_finite() else global_position + Vector2(current_size.x * direction.x, -current_size.y * 0.5)
		Impact.spawn(get_parent(), point, direction)
	for fraction in [0.2, 0.55, 0.85]:
		var point := global_position + Vector2(current_size.x * direction.x * 0.5, -current_size.y * fraction)
		Impact.spawn(get_parent(), point, direction, 1.0, true)
	queue_free()


func _exclude_source_shapes(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is CollisionObject2D:
		world_sweep.add_exception(node)
	for child in node.get_children():
		_exclude_source_shapes(child)


func _is_source_or_child(node: Node) -> bool:
	var current := node
	while current != null:
		if current == source_player:
			return true

		current = current.get_parent()

	return false


func _update_growth() -> void:
	var growth_progress := 1.0
	if grow_time > 0.0:
		growth_progress = clampf(elapsed / grow_time, 0.0, 1.0)

	var grown_size := start_size.lerp(final_size, growth_progress)
	if current_size.is_equal_approx(grown_size):
		return
	current_size = grown_size
	_update_wall_shape()
	queue_redraw()


func _update_wall_shape() -> void:
	current_size = _sanitize_size(current_size)
	var collision_shape := _get_collision_shape()
	if collision_shape == null:
		collision_shape = CollisionShape2D.new()
		add_child(collision_shape)

	var rectangle := collision_shape.shape as RectangleShape2D
	if rectangle == null:
		rectangle = RectangleShape2D.new()
		collision_shape.shape = rectangle

	rectangle.size = current_size
	if is_static_pillar():
		collision_shape.position = Vector2(0.0, -current_size.y * 0.5)
	else:
		collision_shape.position = Vector2(current_size.x * 0.5 * direction.x, -current_size.y * 0.5)


func _get_collision_shape() -> CollisionShape2D:
	for child in get_children():
		var collision_shape := child as CollisionShape2D
		if collision_shape != null:
			return collision_shape

	return null


func _get_wall_rect() -> Rect2:
	if is_static_pillar():
		return Rect2(Vector2(-current_size.x * 0.5, -current_size.y), current_size)
	if direction.x < 0.0:
		return Rect2(Vector2(-current_size.x, -current_size.y), current_size)

	return Rect2(Vector2(0.0, -current_size.y), current_size)


func _sanitize_size(size: Vector2) -> Vector2:
	return Vector2(maxf(size.x, 1.0), maxf(size.y, 1.0))
