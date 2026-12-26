class_name PlayerSpecialAttackProjectile extends Area2D

const ROCK_SHEET_PATH := "res://images/sprites/effects/earth/rock.png"
const BOULDER_FX_ID := &"nature/boulder"
const FIREBALL_FX_ID := &"fire/fireball"
const Impact := preload("res://player/scripts/earth_spell_impact.gd")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

const PROGRESSION_TAGS: Array[StringName] = [&"magic"]

# Pixel-exact tight bounding boxes of the 8 tumbling faceted boulder poses in
# res://images/sprites/effects/pixelfx/nature/boulder.png (cols=4, frame=264x120).
const BOULDER_FRAME_RECTS: Array[Rect2] = [
	Rect2(35.0, 68.0, 24.0, 18.0),
	Rect2(315.0, 59.0, 20.0, 21.0),
	Rect2(594.0, 52.0, 19.0, 23.0),
	Rect2(871.0, 52.0, 21.0, 19.0),
	Rect2(93.0, 174.0, 22.0, 19.0),
	Rect2(375.0, 177.0, 17.0, 23.0),
	Rect2(652.0, 188.0, 20.0, 20.0),
	Rect2(929.0, 203.0, 24.0, 18.0),
]

# Horizontal slice x-coordinates across a 136x56 frame of fire/fireball.png (pivot at x=112, y=28).
const FIREBALL_SLICE_XS: Array[float] = [
	18.0, 30.0, 42.0, 54.0, 66.0, 78.0, 88.0, 98.0, 106.0, 112.0, 122.0, 134.0
]
const FIREBALL_FRAME_SIZE := Vector2(136.0, 56.0)
const FIREBALL_PIVOT_X := 112.0
const FIREBALL_COLUMNS := 3
const FIREBALL_FRAMES := 18
const FIREBALL_FPS := 20.25 # 15 fps * 1.35 speed

@export var damage: float = 15.0
@export var knockout_damage: float = 0.0
@export var speed: float = 560.0
@export var lifetime: float = 1.1
@export var collision_radius: float = 17.0
@export var collision_mask_value: int = 129
@export_group("Earth Arc")
@export var earth_arc_enabled: bool = true
@export var earth_arc_gravity: float = 880.0
@export var earth_arc_launch_vy: float = -205.0
@export_group("Fire Homing")
@export var fire_homing_enabled: bool = true
@export var fire_homing_range: float = 380.0
@export var fire_homing_turn_rate: float = 3.15
@export var fire_homing_max_cone_cos: float = 0.2
@export var fire_homing_delay: float = 0.025

var source_player: Node
var direction: Vector2 = Vector2.RIGHT
var launch_direction: Vector2 = Vector2.RIGHT
var launch_facing_x: float = 1.0
var velocity: Vector2 = Vector2.ZERO
var elapsed: float = 0.0
var launched: bool = false
var has_hit: bool = false
var visual_frame: int = 0
var sweep: ShapeCast2D
var _rock_sheet: Texture2D
var _boulder_sheet: Texture2D
var _fireball_sheet: Texture2D
var spell_element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH
var spell_id: StringName = &"earth_projectile"
var _elemental_fx: PixelFxPlayer
var _touched_foliage: Array[Node] = []
var _trail_points: Array[Vector2] = []
var _homing_target: Node = null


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
	_boulder_sheet = PIXEL_FX_SCRIPT.get_texture(BOULDER_FX_ID)
	_fireball_sheet = PIXEL_FX_SCRIPT.get_texture(FIREBALL_FX_ID)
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

	launch_direction = direction
	launch_facing_x = -1.0 if direction.x < 0.0 else 1.0
	velocity = direction * speed
	if spell_element == ProgressionIds.MAGIC_ELEMENT_EARTH and earth_arc_enabled and speed > 10.0:
		if absf(direction.y) < 0.05:
			var speed_ratio := clampf(speed / 560.0, 0.45, 1.35)
			velocity.y = earth_arc_launch_vy * speed_ratio
			direction = velocity.normalized()

	global_position = from_position
	elapsed = 0.0
	launched = true
	has_hit = false
	visual_frame = 0
	_touched_foliage.clear()
	_trail_points.clear()
	_trail_points.append(from_position)
	_homing_target = null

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
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		if _fireball_sheet == null:
			_fireball_sheet = PIXEL_FX_SCRIPT.get_texture(FIREBALL_FX_ID)
		material = PIXEL_FX_SCRIPT._get_unshaded_material()
		z_index = 11
	else:
		if _boulder_sheet == null:
			_boulder_sheet = PIXEL_FX_SCRIPT.get_texture(BOULDER_FX_ID)
		material = null
		z_index = 10


func get_damage_source() -> Node:
	return source_player if is_instance_valid(source_player) else self


func get_knockout_damage() -> float:
	return knockout_damage


func get_trail_points() -> PackedVector2Array:
	return PackedVector2Array(_trail_points)


func get_homing_target() -> Node:
	return _homing_target if is_instance_valid(_homing_target) else null


func is_using_boulder_fx() -> bool:
	return spell_element == ProgressionIds.MAGIC_ELEMENT_EARTH and _boulder_sheet != null


func _physics_process(delta: float) -> void:
	if not launched or has_hit:
		return

	elapsed += delta
	if elapsed >= lifetime:
		queue_free()
		return

	if spell_element == ProgressionIds.MAGIC_ELEMENT_EARTH and earth_arc_enabled:
		velocity.y += earth_arc_gravity * delta
		if velocity.length_squared() > 0.001:
			direction = velocity.normalized()
	elif spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		_step_fire_homing(delta)
		velocity = direction * speed
	else:
		velocity = direction * speed

	var motion := velocity * delta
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

	_record_trail_point(global_position)
	_ignite_tracked_foliage(collision_radius + 18.0)

	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		visual_frame = int(floor(elapsed * FIREBALL_FPS)) % FIREBALL_FRAMES
	else:
		visual_frame = int(floor(elapsed * 16.0)) % BOULDER_FRAME_RECTS.size()
	queue_redraw()


func _record_trail_point(world_pos: Vector2) -> void:
	if _trail_points.is_empty():
		_trail_points.append(world_pos)
		return
	if _trail_points[_trail_points.size() - 1].distance_squared_to(world_pos) >= 9.0:
		_trail_points.append(world_pos)
		# Keep ~240px of recent spine history (well beyond the ~112px fireball tail).
		while _trail_points.size() > 48:
			_trail_points.pop_front()


func _step_fire_homing(delta: float) -> void:
	if not fire_homing_enabled or elapsed < fire_homing_delay:
		return
	var target := _resolve_fire_homing_target()
	_homing_target = target
	if target == null:
		return
	var aim_point := _get_target_aim_point(target)
	var to_target := aim_point - global_position
	var dist_sq := to_target.length_squared()
	if dist_sq < 4.0:
		return
	var desired_dir := to_target / sqrt(dist_sq)
	var angle_diff := direction.angle_to(desired_dir)
	var max_step := fire_homing_turn_rate * delta
	direction = direction.rotated(clampf(angle_diff, -max_step, max_step)).normalized()


func _resolve_fire_homing_target() -> Node:
	if _homing_target != null and _is_valid_homing_candidate(_homing_target, fire_homing_range * 1.18, 0.05):
		return _homing_target
	var candidates := _gather_homing_candidates()
	var best_node: Node = null
	var best_score := INF
	for cand in candidates:
		if not _is_valid_homing_candidate(cand, fire_homing_range, fire_homing_max_cone_cos):
			continue
		var aim := _get_target_aim_point(cand)
		var delta_vec := aim - global_position
		var dist := delta_vec.length()
		if dist < 2.0:
			continue
		var align := direction.dot(delta_vec / dist)
		var score := dist * (1.35 - 0.35 * align)
		if score < best_score:
			best_score = score
			best_node = cand
	return best_node


func _gather_homing_candidates() -> Array[Node]:
	var results: Array[Node] = []
	var seen: Dictionary = {}
	if is_inside_tree():
		var tree := get_tree()
		for grp: StringName in [&"monsters", &"enemies", &"attack_target"]:
			for node in tree.get_nodes_in_group(grp):
				if node is Node2D and not seen.has(node.get_instance_id()):
					seen[node.get_instance_id()] = true
					results.append(node)
	var parent := get_parent()
	if parent != null:
		for child in parent.get_children():
			if not (child is Node2D) or child == self or seen.has(child.get_instance_id()):
				continue
			if child.has_method("take_damage") or _find_damage_area_child(child) != null:
				seen[child.get_instance_id()] = true
				results.append(child)
	return results


func _is_valid_homing_candidate(candidate: Node, max_dist: float, min_cos: float) -> bool:
	if candidate == null or not is_instance_valid(candidate) or not (candidate is Node2D):
		return false
	if candidate == self or _is_source_or_child(candidate):
		return false
	if candidate.is_queued_for_deletion() or not (candidate as Node2D).visible:
		return false
	if CombatLayers.is_combat_immune_pair(get_damage_source(), candidate):
		return false
	if _is_actor_defeated(candidate):
		return false
	if not candidate.has_method("take_damage") and _find_damage_area_child(candidate) == null:
		return false
	var aim := _get_target_aim_point(candidate)
	var delta_vec := aim - global_position
	var dist := delta_vec.length()
	if dist > max_dist or dist < 2.0:
		return false
	return direction.dot(delta_vec / dist) >= min_cos


func _is_actor_defeated(node: Node) -> bool:
	for prop in ["is_dead", "dead", "is_downed"]:
		var val: Variant = node.get(prop)
		if val is bool and bool(val):
			return true
	for hp_prop in ["hp", "health", "current_health"]:
		var val: Variant = node.get(hp_prop)
		if (val is int or val is float) and float(val) <= 0.0:
			return true
	return false


func _find_damage_area_child(node: Node) -> Damage_Area:
	for child in node.get_children():
		if child is Damage_Area:
			return child as Damage_Area
	return null


func _get_target_aim_point(candidate: Node) -> Vector2:
	var dmg_area := _find_damage_area_child(candidate)
	if dmg_area != null:
		for sub in dmg_area.get_children():
			if sub is CollisionShape2D and not (sub as CollisionShape2D).disabled:
				return (sub as CollisionShape2D).global_position
		return dmg_area.global_position
	for child in candidate.get_children():
		if child is CollisionShape2D and not (child as CollisionShape2D).disabled:
			return (child as CollisionShape2D).global_position
	if candidate is Node2D:
		return (candidate as Node2D).global_position + Vector2(0.0, -24.0)
	return global_position


func _sample_trail_at_distance(dist_back: float) -> Dictionary:
	# Walk backward along _trail_points starting from the live head position.
	var prev_pt := global_position
	var accum := 0.0
	var count := _trail_points.size()
	for idx in range(count - 1, -1, -1):
		var pt := _trail_points[idx]
		var seg := prev_pt - pt
		var seg_len := seg.length()
		if seg_len > 0.001:
			if accum + seg_len >= dist_back:
				var frac := clampf((dist_back - accum) / seg_len, 0.0, 1.0)
				return {
					"pos": prev_pt.lerp(pt, frac),
					"tangent": seg / seg_len,
				}
			accum += seg_len
			prev_pt = pt
	# Extrapolate straight behind the spawn point during the opening frames.
	var extra := maxf(dist_back - accum, 0.0)
	var base_tan := launch_direction if launch_direction != Vector2.ZERO else direction
	return {
		"pos": prev_pt - base_tan * extra,
		"tangent": base_tan,
	}


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if spell_element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		_draw_bending_fireball()
		return
	_draw_tumbling_boulder()


func _draw_bending_fireball() -> void:
	if _fireball_sheet == null:
		_fireball_sheet = PIXEL_FX_SCRIPT.get_texture(FIREBALL_FX_ID)
	if _fireball_sheet == null:
		draw_circle(Vector2.ZERO, collision_radius * 0.85, Color(1.0, 0.45, 0.12, 0.92))
		draw_circle(Vector2.ZERO, collision_radius * 0.45, Color(1.0, 0.92, 0.56, 0.95))
		return

	var tex_size := _fireball_sheet.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	var col := visual_frame % FIREBALL_COLUMNS
	@warning_ignore("integer_division")
	var row := visual_frame / FIREBALL_COLUMNS
	var v_top := (float(row) * FIREBALL_FRAME_SIZE.y) / tex_size.y
	var v_bot := (float(row + 1) * FIREBALL_FRAME_SIZE.y) / tex_size.y

	var fb_scale := (collision_radius / 17.0) * 1.06
	var half_h := FIREBALL_FRAME_SIZE.y * 0.5 * fb_scale
	var flip_v := launch_facing_x < 0.0
	var tail_grow := clampf(elapsed / 0.08, 0.45, 1.0)

	var slice_count := FIREBALL_SLICE_XS.size()
	var centers: Array[Vector2] = []
	var tangents: Array[Vector2] = []
	var us: Array[float] = []
	centers.resize(slice_count)
	tangents.resize(slice_count)
	us.resize(slice_count)

	for i in range(slice_count):
		var x_px := FIREBALL_SLICE_XS[i]
		us[i] = (float(col) * FIREBALL_FRAME_SIZE.x + x_px) / tex_size.x
		if x_px >= FIREBALL_PIVOT_X:
			var ahead := (x_px - FIREBALL_PIVOT_X) * fb_scale
			centers[i] = direction * ahead
			tangents[i] = direction
		else:
			var dist_back := (FIREBALL_PIVOT_X - x_px) * fb_scale * tail_grow
			var sample := _sample_trail_at_distance(dist_back)
			centers[i] = (sample["pos"] as Vector2) - global_position
			tangents[i] = sample["tangent"] as Vector2

	var tops: Array[Vector2] = []
	var bots: Array[Vector2] = []
	tops.resize(slice_count)
	bots.resize(slice_count)
	for i in range(slice_count):
		var tan_vec := tangents[i]
		if i > 0 and i < slice_count - 1:
			var blended := (tangents[i - 1] + tangents[i] * 2.0 + tangents[i + 1]).normalized()
			if blended.length_squared() > 0.01:
				tan_vec = blended
		var normal := Vector2(-tan_vec.y, tan_vec.x)
		if flip_v:
			normal = -normal
		tops[i] = centers[i] - normal * half_h
		bots[i] = centers[i] + normal * half_h

	var tri_colors := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	for i in range(slice_count - 1):
		var u0 := us[i]
		var u1 := us[i + 1]
		var tri1 := PackedVector2Array([tops[i], tops[i + 1], bots[i + 1]])
		var uv1 := PackedVector2Array([Vector2(u0, v_top), Vector2(u1, v_top), Vector2(u1, v_bot)])
		draw_polygon(tri1, tri_colors, uv1, _fireball_sheet)
		var tri2 := PackedVector2Array([tops[i], bots[i + 1], bots[i]])
		var uv2 := PackedVector2Array([Vector2(u0, v_top), Vector2(u1, v_bot), Vector2(u0, v_bot)])
		draw_polygon(tri2, tri_colors, uv2, _fireball_sheet)


func _draw_tumbling_boulder() -> void:
	if _boulder_sheet == null:
		_boulder_sheet = PIXEL_FX_SCRIPT.get_texture(BOULDER_FX_ID)
	var scale_mult := collision_radius / 17.0

	# Draw subtle dust puffs, flying pebbles, and wind streaks along the real parabolic arc.
	if _trail_points.size() >= 2:
		var trail_samples := [16.0, 32.0, 50.0, 70.0, 92.0]
		for k in range(trail_samples.size()):
			var d: float = float(trail_samples[k]) * scale_mult
			var sample := _sample_trail_at_distance(d)
			var local_p := (sample["pos"] as Vector2) - global_position
			var fade := 1.0 - float(k) / float(trail_samples.size())
			var puff_r := lerpf(4.2, 2.0, float(k) / float(trail_samples.size())) * scale_mult
			draw_circle(local_p, puff_r, Color(0.56, 0.53, 0.48, 0.34 * fade))
			if k < 3:
				var tan_v := sample["tangent"] as Vector2
				var perp := Vector2(-tan_v.y, tan_v.x)
				var side := 1.0 if (k % 2 == 0) else -1.0
				var pebble_pos := local_p + perp * side * (6.0 + float(k) * 2.5) * scale_mult
				draw_rect(Rect2(pebble_pos - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(0.45, 0.43, 0.42, 0.72 * fade))
		# Two crisp speed-streak lines hugging the boulder's live velocity tangent.
		var speed_tan := direction if direction != Vector2.ZERO else Vector2(launch_facing_x, 0.0)
		var speed_perp := Vector2(-speed_tan.y, speed_tan.x)
		for side_sign: float in [-1.0, 1.0]:
			var s_start: Vector2 = -speed_tan * 11.0 * scale_mult + speed_perp * side_sign * 9.5 * scale_mult
			var s_end: Vector2 = s_start - speed_tan * 15.0 * scale_mult
			draw_line(s_start, s_end, Color(0.92, 0.9, 0.85, 0.52), 1.0)

	if _boulder_sheet != null:
		var frame_idx := visual_frame % BOULDER_FRAME_RECTS.size()
		var src_rect := BOULDER_FRAME_RECTS[frame_idx]
		var draw_scale := scale_mult * 1.48
		var dst_size := src_rect.size * draw_scale
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(launch_facing_x, 1.0))
		draw_texture_rect_region(
			_boulder_sheet,
			Rect2((-dst_size * 0.5).round(), dst_size.round()),
			src_rect
		)
		return

	# Fallback if PixelFx boulder texture is missing.
	if _rock_sheet == null:
		_rock_sheet = load(ROCK_SHEET_PATH) as Texture2D
	var visual_scale := Vector2.ONE * scale_mult
	if is_zero_approx(direction.y):
		visual_scale.x *= signf(direction.x)
		draw_set_transform(Vector2.ZERO, 0.0, visual_scale)
	else:
		draw_set_transform(Vector2.ZERO, direction.angle(), visual_scale)
	if _rock_sheet != null:
		draw_texture_rect_region(_rock_sheet, Rect2(-40, -24, 64, 48), Rect2((visual_frame % 4) * 64, 0, 64, 48))


func _exit_tree() -> void:
	_rock_sheet = null
	_boulder_sheet = null
	_fireball_sheet = null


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
			"scale": 0.72,
			"max_frame": 26,
			"fade_out_frames": 8,
			"speed_scale": 1.45,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 12,
		})
	else:
		var impact_dir := Vector2(launch_facing_x, 0.0) if absf(velocity.x) > 1.0 else direction
		Impact.spawn(get_parent(), point, impact_dir)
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
