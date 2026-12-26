class_name FireBlastDebris extends Area2D

## Arcing burning meteor debris launched outward from Fire Skill 3 (Fire Blast).
## Renders a pixel-art bending flame tail (from fire/fireball) + charred glowing boulder chunk,
## deals small secondary debris damage to enemies, and pops cleanly on ground impact.

const BOULDER_FX_ID := &"nature/boulder"
const FIREBALL_FX_ID := &"fire/fireball"
const SMALL_EXPLOSION_FX_ID := &"explosions/small-explosion"
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const Impact := preload("res://player/scripts/earth_spell_impact.gd")

const DEBRIS_FRAME_RECTS: Array[Rect2] = [
	Rect2(35.0, 68.0, 24.0, 18.0),
	Rect2(315.0, 59.0, 20.0, 21.0),
	Rect2(594.0, 52.0, 19.0, 23.0),
	Rect2(871.0, 52.0, 21.0, 19.0),
	Rect2(93.0, 174.0, 22.0, 19.0),
	Rect2(375.0, 177.0, 17.0, 23.0),
	Rect2(652.0, 188.0, 20.0, 20.0),
	Rect2(929.0, 203.0, 24.0, 18.0),
]

const TAIL_SLICE_XS: Array[float] = [20.0, 36.0, 54.0, 72.0, 90.0, 104.0, 112.0, 126.0]
const FIREBALL_FRAME_SIZE := Vector2(136.0, 56.0)
const FIREBALL_PIVOT_X := 112.0
const FIREBALL_COLUMNS := 3
const FIREBALL_FRAMES := 18

@export var damage: float = 4.0
@export var knockout_damage: float = 0.0
@export var fall_gravity: float = 1120.0
@export var lifetime: float = 1.65
@export var collision_radius: float = 9.0
@export var collision_mask_value: int = 129
@export var ascent_terrain_grace: float = 0.16

var source_player: Node
var velocity: Vector2 = Vector2.ZERO
var launch_dir: Vector2 = Vector2.UP
var elapsed: float = 0.0
var launched: bool = false
var has_hit: bool = false
var visual_frame: int = 0
var sweep: ShapeCast2D
var _boulder_sheet: Texture2D
var _fireball_sheet: Texture2D
var _trail_points: Array[Vector2] = []


func _ready() -> void:
	_boulder_sheet = PIXEL_FX_SCRIPT.get_texture(BOULDER_FX_ID)
	_fireball_sheet = PIXEL_FX_SCRIPT.get_texture(FIREBALL_FX_ID)
	set_meta("progression_tags", [&"magic", ProgressionIds.MAGIC_ELEMENT_FIRE, &"debris"])
	set_meta("spell_element", ProgressionIds.MAGIC_ELEMENT_FIRE)
	set_meta("spell_id", &"meteor_storm_debris")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	material = PIXEL_FX_SCRIPT._get_unshaded_material()
	z_index = 14
	CombatLayers.mark_attack_spell(self)
	collision_mask = collision_mask_value
	monitoring = false
	monitorable = false
	_ensure_collision_shape()
	queue_redraw()


func launch(
	from_position: Vector2,
	initial_velocity: Vector2,
	attack_source: Node,
	debris_damage: float = 4.0,
	debris_gravity: float = 1120.0,
	debris_lifetime: float = 1.65,
	debris_collision_mask: int = 129,
	debris_knockout: float = 0.0
) -> void:
	source_player = attack_source
	damage = maxf(debris_damage, 1.0)
	knockout_damage = maxf(debris_knockout, 0.0)
	fall_gravity = maxf(debris_gravity, 120.0)
	lifetime = maxf(debris_lifetime, 0.15)
	collision_mask_value = debris_collision_mask
	collision_mask = collision_mask_value
	velocity = initial_velocity
	launch_dir = initial_velocity.normalized() if initial_velocity.length_squared() > 0.01 else Vector2.UP
	global_position = from_position
	elapsed = 0.0
	launched = true
	has_hit = false
	visual_frame = 0
	_trail_points.clear()
	_trail_points.append(from_position)

	_ensure_collision_shape()
	if sweep == null:
		sweep = ShapeCast2D.new()
		sweep.enabled = false
		sweep.collide_with_areas = true
		sweep.collide_with_bodies = true
		sweep.max_results = 8
		add_child(sweep)
	sweep.shape = _get_collision_shape().shape
	sweep.collision_mask = collision_mask_value
	sweep.clear_exceptions()
	sweep.add_exception(self)
	_exclude_source_shapes(source_player)
	queue_redraw()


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

	velocity.y += fall_gravity * delta
	var motion := velocity * delta
	var moved := false
	for _attempt in range(6):
		sweep.target_position = to_local(global_position + motion)
		sweep.force_shapecast_update()
		if not sweep.is_colliding():
			global_position += motion
			moved = true
			break

		var skip_pass := false
		for idx in range(sweep.get_collision_count()):
			var col_node := sweep.get_collider(idx) as Node
			if _should_pass_through(col_node):
				skip_pass = true
		if skip_pass:
			continue

		var frac := sweep.get_closest_collision_safe_fraction()
		global_position += motion * frac
		for idx in range(sweep.get_collision_count()):
			_try_hit(sweep.get_collider(idx) as Node, sweep.get_collision_point(idx))
			if has_hit:
				return
		global_position += motion * (1.0 - frac)
		moved = true
		break

	if not moved:
		global_position += motion

	if _trail_points.is_empty() or _trail_points[_trail_points.size() - 1].distance_squared_to(global_position) >= 9.0:
		_trail_points.append(global_position)
		while _trail_points.size() > 28:
			_trail_points.pop_front()
	visual_frame = int(floor(elapsed * 20.0)) % FIREBALL_FRAMES
	queue_redraw()


func _should_pass_through(col_node: Node) -> bool:
	if col_node == null or not is_instance_valid(col_node):
		return false
	if _is_source_or_child(col_node) or CombatLayers.is_combat_immune_pair(get_damage_source(), col_node):
		if col_node is CollisionObject2D:
			sweep.add_exception(col_node)
		var actor := CombatLayers.resolve_combat_actor(col_node)
		if actor != null:
			_exclude_source_shapes(actor)
		return true
	if col_node.has_method("try_ignite_with_fire") or col_node.has_method("try_cut_with_attack"):
		if col_node is CollisionObject2D:
			sweep.add_exception(col_node)
		if col_node.has_method("try_ignite_with_fire"):
			col_node.call("try_ignite_with_fire", global_position, collision_radius + 16.0, get_damage_source())
		return true
	var is_damageable := col_node is Damage_Area or col_node.has_method("take_damage")
	if not is_damageable and elapsed < ascent_terrain_grace and velocity.y < 0.0:
		if col_node is CollisionObject2D:
			sweep.add_exception(col_node)
		return true
	return false


func _try_hit(hit_node: Node, contact: Vector2 = Vector2.INF) -> void:
	if not launched or has_hit or not is_instance_valid(hit_node) or _is_source_or_child(hit_node):
		return
	if CombatLayers.is_combat_immune_pair(get_damage_source(), hit_node):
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
			var damage_tags: Array[StringName] = [&"magic", ProgressionIds.MAGIC_ELEMENT_FIRE, &"debris"]
			hit_node.call("set_last_damage_tags", damage_tags)
		hit_node.call("take_damage", damage, global_position, get_damage_source(), knockout_damage)

	var fx_parent := get_parent()
	if fx_parent != null and PIXEL_FX_SCRIPT.has_effect(SMALL_EXPLOSION_FX_ID):
		PIXEL_FX_SCRIPT.spawn(fx_parent, SMALL_EXPLOSION_FX_ID, point + Vector2(0.0, 2.0), {
			"scale": Vector2(0.42, 0.24),
			"max_frame": 16,
			"fade_out_frames": 6,
			"speed_scale": 1.85,
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 13,
		})
	queue_free()


func _sample_trail(dist_back: float) -> Dictionary:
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
	var extra := maxf(dist_back - accum, 0.0)
	return {
		"pos": prev_pt - launch_dir * extra,
		"tangent": launch_dir,
	}


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _fireball_sheet == null:
		_fireball_sheet = PIXEL_FX_SCRIPT.get_texture(FIREBALL_FX_ID)

	# 1. Crisp pixel-art curved flame tail rendered from fire/fireball.png along the real parabolic arc.
	if _fireball_sheet != null:
		var tex_size := _fireball_sheet.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var col := visual_frame % FIREBALL_COLUMNS
			@warning_ignore("integer_division")
			var row := visual_frame / FIREBALL_COLUMNS
			var v_top := (float(row) * FIREBALL_FRAME_SIZE.y) / tex_size.y
			var v_bot := (float(row + 1) * FIREBALL_FRAME_SIZE.y) / tex_size.y
			var fx_scale := 0.52
			var half_h := FIREBALL_FRAME_SIZE.y * 0.5 * fx_scale
			var cur_dir := velocity.normalized() if velocity.length_squared() > 0.01 else launch_dir
			var flip_v := velocity.x < 0.0
			var tail_grow := clampf(elapsed / 0.09, 0.3, 1.0)

			var n := TAIL_SLICE_XS.size()
			var centers: Array[Vector2] = []
			var tangents: Array[Vector2] = []
			var us: Array[float] = []
			centers.resize(n)
			tangents.resize(n)
			us.resize(n)
			for i in range(n):
				var x_px := TAIL_SLICE_XS[i]
				us[i] = (float(col) * FIREBALL_FRAME_SIZE.x + x_px) / tex_size.x
				if x_px >= FIREBALL_PIVOT_X:
					centers[i] = cur_dir * ((x_px - FIREBALL_PIVOT_X) * fx_scale)
					tangents[i] = cur_dir
				else:
					var s := _sample_trail((FIREBALL_PIVOT_X - x_px) * fx_scale * tail_grow)
					centers[i] = (s["pos"] as Vector2) - global_position
					tangents[i] = s["tangent"] as Vector2

			var tops: Array[Vector2] = []
			var bots: Array[Vector2] = []
			tops.resize(n)
			bots.resize(n)
			for i in range(n):
				var tvec := tangents[i]
				if i > 0 and i < n - 1:
					var avg := (tangents[i - 1] + tangents[i] * 2.0 + tangents[i + 1]).normalized()
					if avg.length_squared() > 0.01:
						tvec = avg
				var norm := Vector2(-tvec.y, tvec.x)
				if flip_v:
					norm = -norm
				tops[i] = centers[i] - norm * half_h
				bots[i] = centers[i] + norm * half_h

			var cols3 := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
			for i in range(n - 1):
				var u0 := us[i]
				var u1 := us[i + 1]
				draw_polygon(
					PackedVector2Array([tops[i], tops[i + 1], bots[i + 1]]),
					cols3,
					PackedVector2Array([Vector2(u0, v_top), Vector2(u1, v_top), Vector2(u1, v_bot)]),
					_fireball_sheet
				)
				draw_polygon(
					PackedVector2Array([tops[i], bots[i + 1], bots[i]]),
					cols3,
					PackedVector2Array([Vector2(u0, v_top), Vector2(u1, v_bot), Vector2(u0, v_bot)]),
					_fireball_sheet
				)

	# 2. Tumbling scorched magma rock core from nature/boulder.png right inside the fireball head.
	if _boulder_sheet == null:
		_boulder_sheet = PIXEL_FX_SCRIPT.get_texture(BOULDER_FX_ID)
	if _boulder_sheet != null:
		var src := DEBRIS_FRAME_RECTS[visual_frame % DEBRIS_FRAME_RECTS.size()]
		var dst := src.size * 0.62
		draw_texture_rect_region(
			_boulder_sheet,
			Rect2((-dst * 0.5).round(), dst.round()),
			src,
			Color(1.0, 0.52, 0.22, 0.96)
		)


func _exit_tree() -> void:
	_boulder_sheet = null
	_fireball_sheet = null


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
	collision_shape.disabled = true


func _get_collision_shape() -> CollisionShape2D:
	for child in get_children():
		var collision_shape := child as CollisionShape2D
		if collision_shape != null:
			return collision_shape
	return null
