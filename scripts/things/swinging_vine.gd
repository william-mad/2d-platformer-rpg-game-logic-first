@tool
class_name SwingingVine extends Node2D

## Reusable Verlet-simulated pixel-art swinging vine.
## Pinned at points[0] (top ceiling/branch anchor), sways gently in ambient wind,
## renders with chunky braided pixel-art Line2D + outline + tangent-aligned leaves,
## and acts directly AS the rope when the player (or an S-linked body) grabs it:
## Rope hides its own Line2D while the vine connects points[0] straight into the
## holder's hands with a freely trailing leafy tail below.

const VineRopeHandleScript := preload("res://scripts/things/vine_rope_handle.gd")

const COLOR_OUTLINE := Color(0.086, 0.161, 0.078, 1.0)
const COLOR_DARK_GREEN := Color(0.145, 0.294, 0.118, 1.0)
const COLOR_MID_GREEN := Color(0.235, 0.459, 0.157, 1.0)
const COLOR_LIGHT_GREEN := Color(0.388, 0.639, 0.204, 1.0)
const COLOR_HIGHLIGHT := Color(0.588, 0.812, 0.294, 1.0)
const COLOR_BARK_OUTLINE := Color(0.169, 0.114, 0.071, 1.0)
const COLOR_BARK_DARK := Color(0.298, 0.208, 0.125, 1.0)
const COLOR_BARK_MID := Color(0.451, 0.322, 0.196, 1.0)
const COLOR_BARK_LIGHT := Color(0.596, 0.447, 0.286, 1.0)

# 16x8 horizontal tileable braided vine strip (U runs along vine, V runs across thickness)
const STEM_PATTERN: PackedStringArray = [
	"OOOOOOOOOOOOOOOO",
	"DDMMDDDDDMMDDDDD",
	"MMLHMDMMMLHMDMMM",
	"LHMDMMLHMDMMLHMD",
	"MDMMLHMDMMLHMDMM",
	"DMMLMDDMMLMDDMML",
	"DDDDDODDDDDODDDD",
	"OOOOOOOOOOOOOOOO",
]

# Leaf variant 0 (14x13): lush broad tropical jungle leaf sprouting outward from (0,1)
const LEAF_PATTERN_BROAD: PackedStringArray = [
	"OOO...........",
	"OMMOOO........",
	".ODMLMOOO.....",
	".ODMLHLLMO....",
	"..ODMLHMLMO...",
	"..ODMMHLLMMO..",
	"...ODMMHMLMMO.",
	"...ODDMMLLMMO.",
	"....ODDMMLLMO.",
	".....ODDMMMO..",
	"......OODMMO..",
	"........OODO..",
	"..........OO..",
]

# Leaf variant 1 (14x12): twin sprouting jungle leaflets
const LEAF_PATTERN_TWIN: PackedStringArray = [
	"OOO...........",
	"OMMOO..OOOO...",
	".ODMMOOMHLMO..",
	".ODLMMOMHLLMO.",
	"..ODMMHLMLMMO.",
	"..OODMMLLMMO..",
	"...ODMHLLMO...",
	"...ODMLMMO....",
	"....ODMMO.....",
	"....ODMO......",
	".....OO.......",
	"..............",
]

# Leaf variant 2 (15x12): sweeping lance leaf with curled tendril tip
const LEAF_PATTERN_LANCE: PackedStringArray = [
	"OOO............",
	"OMMOOO.........",
	".ODMLMOOO......",
	".ODMLHLLMO.....",
	"..ODMMHLLMO....",
	"...ODMMHLLMO...",
	"....ODMMLLMO...",
	".....OODMMMO...",
	".......OODMO.O.",
	"..........OMOMO",
	"...........OMO.",
	"............O..",
]

# Trailing terminal leaf bud capping the hanging tip (13x11, centered on y=5 along +X)
const TIP_LEAF_PATTERN: PackedStringArray = [
	"....OOO......",
	"...OMHMO.....",
	"..ODMLMMO....",
	"OOODMMLLMO...",
	"OMMMLMHLLMO..",
	"OMHLLLLHHMMO.",
	"OMMMLMHLLMO..",
	"OOODMMLLMO...",
	"..ODMLMMO....",
	"...OMHMO.....",
	"....OOO......",
]

# Top branch/ceiling mount knot (16x14)
const ANCHOR_KNOT_PATTERN: PackedStringArray = [
	"....KKKKKKKK....",
	"..KKBBbbbbBBKK..",
	".KBbbBBBBbbBBBK.",
	"KBbBOOOOOOOObBBK",
	"KBBOODMMMHDOOBBK",
	"KKBODMLHMLMDOBKK",
	".OODMMLLMMMDDOO.",
	"..OODDMMLMDDOO..",
	"...OODMLMDDOO...",
	"....OODMMDOO....",
	".....ODMMDO.....",
	".....ODLLDO.....",
	"......ODDO......",
	".......OO.......",
]

@export_category("Vine Shape")
@export_range(48.0, 640.0, 2.0, "suffix:px") var vine_length: float = 200.0:
	set(value):
		vine_length = clampf(value, 48.0, 640.0)
		if is_inside_tree():
			_rebuild_all()

@export_range(4, 28, 1) var segment_count: int = 11:
	set(value):
		segment_count = clampi(value, 4, 28)
		if is_inside_tree():
			_rebuild_all()

@export_range(4.0, 18.0, 0.5, "suffix:px") var vine_width: float = 7.0:
	set(value):
		vine_width = clampf(value, 4.0, 18.0)
		if is_inside_tree():
			_apply_line_style()

@export_range(0, 16, 1) var leaf_count: int = 6:
	set(value):
		leaf_count = clampi(value, 0, 16)
		if is_inside_tree():
			_rebuild_leaves()
			_sync_visuals(_sample_wind_clock(), _compute_vine_phase())

@export_range(0.0, 4.0, 0.05) var wind_strength: float = 1.0

@export var tint_color: Color = Color.WHITE:
	set(value):
		tint_color = value
		if is_inside_tree():
			_apply_tint()

@export_category("Vine Visuals")
@export var show_outline: bool = true:
	set(value):
		show_outline = value
		if is_inside_tree():
			_apply_line_style()

@export var outline_color: Color = COLOR_OUTLINE:
	set(value):
		outline_color = value
		if is_inside_tree():
			_apply_line_style()

@export var show_anchor_knot: bool = true:
	set(value):
		show_anchor_knot = value
		if is_inside_tree() and _anchor_visual != null:
			_anchor_visual.visible = show_anchor_knot

@export var use_normal_map: bool = true:
	set(value):
		use_normal_map = value
		if is_inside_tree():
			_build_procedural_textures()
			_apply_textures_to_visuals()

@export_category("Vine Physics")
@export_range(100.0, 3000.0, 10.0, "suffix:px/s²") var gravity: float = 980.0
@export_range(0.85, 0.999, 0.001) var damping: float = 0.985
@export_range(2, 24, 1) var constraint_iterations: int = 8
@export_range(4.0, 36.0, 1.0, "suffix:px") var collider_radius: float = 12.0:
	set(value):
		collider_radius = clampf(value, 4.0, 36.0)
		if is_inside_tree() and not Engine.is_editor_hint():
			_rebuild_segment_colliders()
			_update_segment_collider_transforms()

@export_category("Direct Grab")
## Extra reach beyond vine_length allowed for grabbing the vine directly mid-jump.
@export_range(0.0, 96.0, 2.0, "suffix:px") var throw_grab_margin: float = 28.0
## Seconds for the grabbed segment to pull smoothly into the player's hands on catch.
@export_range(0.0, 0.25, 0.005, "suffix:s") var grab_snap_seconds: float = 0.055
@export_range(0.0, 600.0, 10.0, "suffix:px/s") var attach_gust_impulse: float = 85.0

var _points: PackedVector2Array = PackedVector2Array()
var _prev_points: PackedVector2Array = PackedVector2Array()
var _last_anchor_world: Vector2 = Vector2.ZERO
var _elapsed_time: float = 0.0
var _last_dt: float = 1.0 / 60.0
var _attached_segment: int = -1
var _attached_end_id: StringName = &""
var _active_rope: Node = null
var _grab_blend: float = 1.0
var _grab_start_world: Vector2 = Vector2.ZERO
var _last_holder_pos: Vector2 = Vector2.ZERO
var _last_holder_velocity: Vector2 = Vector2.ZERO
var _last_holder_body: Node2D = null
var _has_last_holder_pos: bool = false
var _gust_energy: float = 0.0
var _gust_direction: float = 1.0

var _outline_line: Line2D
var _vine_line: Line2D
var _leaves_root: Node2D
var _anchor_visual: Sprite2D
var _tip_visual: Sprite2D
var _rope_handle: CharacterBody2D
var _segment_colliders: Array[CollisionShape2D] = []
var _leaf_entries: Array[Dictionary] = []

# Per-instance textures (never cached in static vars so headless exit never leaks RIDs).
var _stem_texture: Texture2D
var _leaf_textures: Array[Texture2D] = []
var _anchor_texture: Texture2D
var _tip_texture: Texture2D


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_priority = 50
	_ensure_scene_nodes()
	_build_procedural_textures()
	_apply_textures_to_visuals()
	_rebuild_all()
	var is_runtime := not Engine.is_editor_hint()
	set_physics_process(is_runtime)
	set_process(is_runtime)


func _exit_tree() -> void:
	_active_rope = null
	_segment_colliders.clear()
	_leaf_entries.clear()
	_leaf_textures.clear()
	_stem_texture = null
	_anchor_texture = null
	_tip_texture = null


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	step_physics(delta)


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _points.size() < 2:
		return
	# Lock grabbed segment pixel-tight to the holder's post-move position every render frame.
	if _attached_segment >= 1 and _active_rope != null and is_instance_valid(_active_rope):
		if bool(_active_rope.get("active")):
			var anchor_world := global_position
			var holder_pos := _get_other_rope_endpoint_position(_active_rope)
			var target_k := _compute_blended_hand_position(holder_pos)
			var seg_len := get_segment_length()
			_relax_attached_chain(anchor_world, _attached_segment, target_k, seg_len, 2)
			_sync_visuals(_sample_wind_clock(), _compute_vine_phase())


func step_physics(delta: float) -> void:
	if delta <= 0.0 or _points.size() < 2:
		return

	var dt := clampf(delta, 0.001, 1.0 / 30.0)
	_elapsed_time += dt
	var anchor_world := global_position

	# If the vine was teleported to a new position after _ready(), shift the chain cleanly.
	var anchor_delta := anchor_world - _last_anchor_world
	var teleport_threshold := maxf(vine_length * 0.5, 64.0)
	if anchor_delta.length_squared() > teleport_threshold * teleport_threshold:
		for i in range(_points.size()):
			_points[i] += anchor_delta
			_prev_points[i] += anchor_delta
	_last_anchor_world = anchor_world

	_refresh_active_rope_state()

	var count := _points.size()
	var seg_len := get_segment_length()
	var dt_ratio := clampf(dt / maxf(_last_dt, 0.001), 0.25, 4.0)
	var damping_factor := pow(clampf(damping, 0.5, 0.9999), dt * 60.0)
	var max_step := maxf(seg_len * 2.2, 32.0)
	var wind_clock := _sample_wind_clock()
	var weather_wind_mult := _sample_weather_wind_multiplier()
	var phase := _compute_vine_phase()

	if _gust_energy > 0.001:
		_gust_energy = maxf(_gust_energy - dt * 2.6, 0.0)

	var is_held := (
		_attached_segment >= 1
		and _attached_segment < count
		and _active_rope != null
		and is_instance_valid(_active_rope)
		and bool(_active_rope.get("active"))
	)
	var target_k_pos := Vector2.ZERO
	var holder_vel := Vector2.ZERO
	if is_held:
		var holder_pos := _get_other_rope_endpoint_position(_active_rope)
		holder_vel = _read_holder_velocity(_active_rope, holder_pos, dt)
		_last_holder_velocity = holder_vel
		_last_holder_pos = holder_pos
		_has_last_holder_pos = true

		# Climbing up (Up) or sliding down (Down) shifts the gripped segment k along the vine.
		var rest_len := float(_active_rope.call("get_rest_length"))
		var target_seg := clampi(int(ceil(rest_len / seg_len)), 1, count - 1)
		_attached_segment = target_seg

		if _grab_blend < 1.0:
			var snap_dur := maxf(grab_snap_seconds, 0.001)
			_grab_blend = minf(_grab_blend + dt / snap_dur, 1.0)
		target_k_pos = _compute_blended_hand_position(holder_pos)

	# 1. Verlet integration for free nodes.
	_points[0] = anchor_world
	_prev_points[0] = anchor_world
	for i in range(1, count):
		if is_held and i == _attached_segment:
			continue
		var current := _points[i]
		var vel := (current - _prev_points[i]) * dt_ratio * damping_factor
		var speed_sq := vel.length_squared()
		if speed_sq > max_step * max_step:
			vel *= max_step / sqrt(speed_sq)
		_prev_points[i] = current

		var frac := float(i) / float(count - 1)
		var wind_x := _compute_wind_acceleration(
			frac,
			wind_clock,
			phase,
			weather_wind_mult
		)
		var next_pos := current + vel + Vector2(wind_x, gravity) * (dt * dt)
		if not next_pos.is_finite():
			next_pos = anchor_world + Vector2(0.0, float(i) * seg_len)
			_prev_points[i] = next_pos
		_points[i] = next_pos

	# 2. Pin grabbed segment k directly to the holder's hands and solve constraints.
	var iterations := maxi(constraint_iterations, 2)
	if is_held:
		var k := _attached_segment
		_points[k] = target_k_pos
		_prev_points[k] = target_k_pos - holder_vel.limit_length(1200.0) * dt
		_relax_attached_chain(anchor_world, k, target_k_pos, seg_len, iterations)
		# Keep _prev_points[k] synchronized with holder velocity for natural release momentum.
		_prev_points[k] = _points[k] - holder_vel.limit_length(1200.0) * dt
	else:
		for iter in range(iterations):
			_points[0] = anchor_world
			if iter % 2 == 0 or iter == iterations - 1:
				for i in range(count - 1):
					_solve_segment_constraint(i, seg_len, i == 0, false)
			else:
				for i in range(count - 2, -1, -1):
					_solve_segment_constraint(i, seg_len, i == 0, false)
		_points[0] = anchor_world
		_prev_points[0] = anchor_world

	# Final finite-safety guard.
	for i in range(count):
		if not _points[i].is_finite():
			_points[i] = anchor_world + Vector2(0.0, float(i) * seg_len)
			_prev_points[i] = _points[i]

	_last_dt = dt
	_sync_rope_handle_and_colliders()
	_sync_visuals(wind_clock, phase)


# Public Query & Direct Vine-As-Rope API -------------------------------------

func get_segment_length() -> float:
	return maxf(vine_length, 16.0) / float(maxi(segment_count, 2))


func get_points_world() -> PackedVector2Array:
	return _points.duplicate()


func get_point_count() -> int:
	return _points.size()


func get_tip_world_position() -> Vector2:
	if _points.is_empty():
		return global_position + Vector2(0.0, vine_length)
	return _points[_points.size() - 1]


func get_rope_handle() -> CharacterBody2D:
	return _rope_handle


func get_attached_segment_index() -> int:
	return _attached_segment


func get_rope_max_length() -> float:
	return maxf(vine_length, 16.0)


func get_rope_initial_rest_length(
	rope: Node,
	_end_id: StringName,
	origin_world: Vector2
) -> float:
	var min_len := 56.0
	if rope != null and is_instance_valid(rope):
		min_len = float(rope.get("minimum_rope_length"))
	var max_len := get_rope_max_length()
	var anchor_dist := global_position.distance_to(origin_world)
	# Match actual grab distance (including small detector/reach margin at the tip) so
	# grabbing a vine at max range starts with zero pre-stretch and never bounces upward.
	var max_initial := max_len + maxf(throw_grab_margin, 0.0) + 32.0
	return clampf(anchor_dist, minf(min_len, max_len), max_initial)


func accepts_rope_throw_from(end_id: StringName, throw_origin: Vector2) -> bool:
	if end_id != Rope.END_X and end_id != Rope.END_S:
		return false
	# Only allow grabbing the vine directly as the rope when within the vine's reach.
	var max_grab_dist := get_rope_max_length() + maxf(throw_grab_margin, 0.0)
	return global_position.distance_to(throw_origin) <= max_grab_dist


func get_vine_line() -> Line2D:
	return _vine_line


func get_outline_line() -> Line2D:
	return _outline_line


func get_leaf_sprites() -> Array[Sprite2D]:
	var sprites: Array[Sprite2D] = []
	for entry in _leaf_entries:
		var sprite := entry.get("sprite") as Sprite2D
		if sprite != null and is_instance_valid(sprite):
			sprites.append(sprite)
	return sprites


func get_leaf_segment_indices() -> PackedInt32Array:
	var indices := PackedInt32Array()
	for entry in _leaf_entries:
		indices.append(int(entry.get("segment", 1)))
	return indices


func find_closest_segment_index(world_position: Vector2) -> int:
	var count := _points.size()
	if count < 2:
		return 0
	var best_idx := 1
	var best_dist_sq := INF
	for i in range(1, count):
		var d_sq := world_position.distance_squared_to(_points[i])
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_idx = i
	return best_idx


func resolve_rope_attach_world_position(origin: Vector2) -> Vector2:
	if _points.size() < 2:
		return global_position + Vector2(0.0, vine_length * 0.5)
	var idx := find_closest_segment_index(origin)
	return _points[idx]


func get_rope_attach_point() -> Node2D:
	if _rope_handle != null and is_instance_valid(_rope_handle):
		var marker := _rope_handle.get_node_or_null("RopeAttachPoint") as Node2D
		if marker != null:
			return marker
		return _rope_handle
	return self


func prepare_rope_attachment(
	rope: Node,
	end_id: StringName,
	world_position: Vector2
) -> Node2D:
	if _points.size() < 2:
		_rebuild_chain()
	var seg_len := get_segment_length()
	var rest_len := get_rope_initial_rest_length(rope, end_id, world_position)
	var idx := clampi(int(ceil(rest_len / seg_len)), 1, _points.size() - 1)
	_attached_segment = idx
	_attached_end_id = end_id
	_active_rope = rope
	_grab_start_world = _points[idx]
	_grab_blend = (
		1.0
		if _grab_start_world.distance_to(world_position) <= 6.0 or grab_snap_seconds <= 0.001
		else 0.0
	)
	_last_holder_pos = world_position
	_has_last_holder_pos = true
	_last_holder_velocity = Vector2.ZERO
	_sync_rope_handle_and_colliders()
	# Return the vine's ceiling anchor marker so Rope swings directly around points[0].
	return get_rope_attach_point()


func on_rope_attached(rope: Node = null) -> void:
	if _points.size() < 2:
		return
	if rope != null and is_instance_valid(rope):
		_active_rope = rope
	var holder_pos := (
		_get_other_rope_endpoint_position(rope)
		if rope != null and is_instance_valid(rope)
		else global_position + Vector2(0.0, vine_length * 0.5)
	)
	var seg_len := get_segment_length()
	if _attached_segment < 1 or _attached_segment >= _points.size():
		var dist := global_position.distance_to(holder_pos)
		_attached_segment = clampi(int(ceil(dist / seg_len)), 1, _points.size() - 1)
		_grab_start_world = _points[_attached_segment]
		_grab_blend = 1.0 if _grab_start_world.distance_to(holder_pos) <= 6.0 else 0.0

	var pull_dir_x := signf(holder_pos.x - _points[_attached_segment].x)
	if is_zero_approx(pull_dir_x):
		pull_dir_x = 1.0
	_gust_direction = pull_dir_x
	_gust_energy = 0.85
	# Impart a subtle whip to the dangling tail below the grip.
	if _attached_segment + 1 < _points.size():
		apply_segment_impulse(
			_attached_segment + 1,
			Vector2(pull_dir_x * attach_gust_impulse, 0.0)
		)


func receive_rope_state(rope: Node, reason: StringName) -> void:
	if reason == &"detached":
		_refresh_active_rope_state()
	elif reason == &"attachment_changed" and rope != null and is_instance_valid(rope):
		_refresh_active_rope_state()


func apply_segment_impulse(segment_index: int, velocity_impulse: Vector2) -> void:
	if segment_index < 1 or segment_index >= _points.size():
		return
	var dt := maxf(_last_dt, 1.0 / 60.0)
	_prev_points[segment_index] -= velocity_impulse * dt


func reset_chain() -> void:
	_attached_segment = -1
	_attached_end_id = &""
	_active_rope = null
	_has_last_holder_pos = false
	_last_holder_velocity = Vector2.ZERO
	_rebuild_chain()
	if not Engine.is_editor_hint():
		_sync_rope_handle_and_colliders()
	_sync_visuals(_sample_wind_clock(), _compute_vine_phase())


# Internal Setup & Rebuilding ------------------------------------------------

func _ensure_scene_nodes() -> void:
	_outline_line = get_node_or_null("OutlineLine") as Line2D
	if _outline_line == null:
		_outline_line = Line2D.new()
		_outline_line.name = "OutlineLine"
		add_child(_outline_line)

	_vine_line = get_node_or_null("VineLine") as Line2D
	if _vine_line == null:
		_vine_line = Line2D.new()
		_vine_line.name = "VineLine"
		add_child(_vine_line)

	_leaves_root = get_node_or_null("Leaves") as Node2D
	if _leaves_root == null:
		_leaves_root = Node2D.new()
		_leaves_root.name = "Leaves"
		add_child(_leaves_root)

	_anchor_visual = get_node_or_null("AnchorVisual") as Sprite2D
	if _anchor_visual == null:
		_anchor_visual = Sprite2D.new()
		_anchor_visual.name = "AnchorVisual"
		add_child(_anchor_visual)

	_tip_visual = get_node_or_null("TipVisual") as Sprite2D
	if _tip_visual == null:
		_tip_visual = Sprite2D.new()
		_tip_visual.name = "TipVisual"
		add_child(_tip_visual)

	_rope_handle = get_node_or_null("VineRopeHandle") as CharacterBody2D
	if _rope_handle == null:
		_rope_handle = VineRopeHandleScript.new()
		_rope_handle.name = "VineRopeHandle"
		_rope_handle.collision_layer = 256
		_rope_handle.collision_mask = 0
		_rope_handle.add_to_group(&"rope_attachable")
		_rope_handle.add_to_group(&"rope_anchor_only")
		var marker := Marker2D.new()
		marker.name = "RopeAttachPoint"
		_rope_handle.add_child(marker)
		add_child(_rope_handle)

	_outline_line.z_index = 0
	_vine_line.z_index = 1
	_leaves_root.z_index = 2
	_tip_visual.z_index = 2
	_anchor_visual.z_index = 3


func _rebuild_all() -> void:
	_ensure_scene_nodes()
	_rebuild_chain()
	_apply_line_style()
	_rebuild_leaves()
	_apply_tint()
	if not Engine.is_editor_hint():
		_rebuild_segment_colliders()
		_sync_rope_handle_and_colliders()
	_sync_visuals(_sample_wind_clock(), _compute_vine_phase())


func _rebuild_chain() -> void:
	var count := maxi(segment_count, 2) + 1
	var seg_len := get_segment_length()
	_last_anchor_world = global_position
	_points.resize(count)
	_prev_points.resize(count)
	var is_editor := Engine.is_editor_hint()
	for i in range(count):
		var frac := float(i) / float(count - 1)
		var preview_x := sin(frac * PI * 1.35) * 8.0 * frac if is_editor else 0.0
		var pt := _last_anchor_world + Vector2(preview_x, float(i) * seg_len)
		_points[i] = pt
		_prev_points[i] = pt


func _apply_line_style() -> void:
	if _outline_line == null or _vine_line == null:
		return

	var taper := _build_width_curve(1.10, 1.0, 0.72)
	var outline_taper := _build_width_curve(1.12, 1.0, 0.76)

	_outline_line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_outline_line.visible = show_outline
	_outline_line.width = vine_width + 2.0
	_outline_line.width_curve = outline_taper
	_outline_line.default_color = outline_color * tint_color
	_outline_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_outline_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_outline_line.end_cap_mode = Line2D.LINE_CAP_ROUND

	_vine_line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_vine_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_vine_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	_vine_line.width = vine_width
	_vine_line.width_curve = taper
	_vine_line.default_color = tint_color
	_vine_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_vine_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_vine_line.end_cap_mode = Line2D.LINE_CAP_ROUND


func _apply_tint() -> void:
	if _outline_line != null:
		_outline_line.default_color = outline_color * tint_color
	if _vine_line != null:
		_vine_line.default_color = tint_color
	if _anchor_visual != null:
		_anchor_visual.modulate = tint_color
	if _tip_visual != null:
		_tip_visual.modulate = tint_color
	for entry in _leaf_entries:
		var sprite := entry.get("sprite") as Sprite2D
		if sprite != null and is_instance_valid(sprite):
			sprite.modulate = tint_color


func _apply_textures_to_visuals() -> void:
	if _vine_line != null and _stem_texture != null:
		_vine_line.texture = _stem_texture
	if _anchor_visual != null and _anchor_texture != null:
		_anchor_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_anchor_visual.texture = _anchor_texture
		_anchor_visual.centered = true
		_anchor_visual.position = Vector2.ZERO
		_anchor_visual.visible = show_anchor_knot
	if _tip_visual != null and _tip_texture != null:
		_tip_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_tip_visual.texture = _tip_texture
		_tip_visual.centered = false
		_tip_visual.offset = Vector2(-2.0, -float(_tip_texture.get_height()) * 0.5)
		_tip_visual.visible = leaf_count > 0
	for entry in _leaf_entries:
		var sprite := entry.get("sprite") as Sprite2D
		var variant := int(entry.get("variant", 0))
		if (
			sprite != null
			and is_instance_valid(sprite)
			and not _leaf_textures.is_empty()
		):
			sprite.texture = _leaf_textures[variant % _leaf_textures.size()]


func _rebuild_leaves() -> void:
	if _leaves_root == null:
		return
	for child in _leaves_root.get_children():
		_leaves_root.remove_child(child)
		child.free()
	_leaf_entries.clear()

	if leaf_count <= 0 or _points.size() < 3 or _leaf_textures.is_empty():
		if _tip_visual != null:
			_tip_visual.visible = false
		return
	if _tip_visual != null:
		_tip_visual.visible = true

	var max_seg := _points.size() - 2
	var min_seg := 1
	for idx in range(leaf_count):
		var t := (
			0.5
			if leaf_count == 1
			else float(idx) / float(leaf_count - 1)
		)
		var seg_idx := clampi(
			int(round(lerpf(float(min_seg), float(max_seg), t))),
			min_seg,
			max_seg
		)
		var variant := idx % _leaf_textures.size()
		var flipped := (idx % 2) == 1
		var leaf_tex := _leaf_textures[variant]
		var tex_h := float(leaf_tex.get_height())

		var sprite := Sprite2D.new()
		sprite.name = "Leaf_%d" % idx
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.texture = leaf_tex
		sprite.centered = false
		sprite.flip_v = flipped
		sprite.offset = (
			Vector2(-1.0, -tex_h - 1.0)
			if flipped
			else Vector2(-1.0, 2.0)
		)
		sprite.modulate = tint_color
		_leaves_root.add_child(sprite)

		_leaf_entries.append({
			"sprite": sprite,
			"segment": seg_idx,
			"variant": variant,
			"side": -1.0 if flipped else 1.0,
			"flutter_phase": float(idx) * 1.73 + 0.4,
			"flutter_freq": 2.6 + float(idx % 3) * 0.75,
			"flutter_amp": 0.11 + float(idx % 2) * 0.04,
		})


func _rebuild_segment_colliders() -> void:
	if _rope_handle == null or not is_instance_valid(_rope_handle):
		return
	for col in _segment_colliders:
		if is_instance_valid(col):
			if col.get_parent() != null:
				col.get_parent().remove_child(col)
			col.free()
	_segment_colliders.clear()

	var segs := maxi(_points.size() - 1, 1)
	var seg_len := get_segment_length()
	for i in range(segs):
		var col := CollisionShape2D.new()
		col.name = "VineSegmentShape_%d" % i
		var capsule := CapsuleShape2D.new()
		capsule.radius = collider_radius
		capsule.height = maxf(seg_len + collider_radius * 2.0, collider_radius * 2.0 + 2.0)
		col.shape = capsule
		_rope_handle.add_child(col)
		_segment_colliders.append(col)


# Verlet Constraint & Direct Grab Helpers ------------------------------------

func _solve_segment_constraint(
	index: int,
	seg_len: float,
	pin_first: bool,
	pin_second: bool
) -> void:
	if pin_first and pin_second:
		return
	var p1 := _points[index]
	var p2 := _points[index + 1]
	var diff := p2 - p1
	var dist := diff.length()
	if dist < 0.0001:
		diff = Vector2(0.0, seg_len)
		dist = seg_len
	var error := (dist - seg_len) / dist
	if pin_first:
		_points[index + 1] = p2 - diff * error
	elif pin_second:
		_points[index] = p1 + diff * error
	else:
		var half_corr := diff * (error * 0.5)
		_points[index] = p1 + half_corr
		_points[index + 1] = p2 - half_corr


func _relax_attached_chain(
	anchor_world: Vector2,
	k: int,
	target_k_pos: Vector2,
	seg_len: float,
	iterations: int
) -> void:
	var count := _points.size()
	if k < 1 or k >= count:
		return
	var span := anchor_world.distance_to(target_k_pos)
	# Allow minimal elastic elongation if the rope briefly stretches under peak swing load
	# so points[0] stays pinned to the ceiling and points[k] stays glued to the holder's hands.
	var upper_seg_len := maxf(seg_len, span / float(k))

	for iter in range(iterations):
		_points[0] = anchor_world
		_points[k] = target_k_pos
		if iter % 2 == 0 or iter == iterations - 1:
			for i in range(k):
				_solve_segment_constraint(i, upper_seg_len, i == 0, i + 1 == k)
			for i in range(k, count - 1):
				_solve_segment_constraint(i, seg_len, i == k, false)
		else:
			for i in range(k - 1, -1, -1):
				_solve_segment_constraint(i, upper_seg_len, i == 0, i + 1 == k)
			for i in range(count - 2, k - 1, -1):
				_solve_segment_constraint(i, seg_len, i == k, false)

	_points[0] = anchor_world
	_points[k] = target_k_pos


func _compute_blended_hand_position(holder_pos: Vector2) -> Vector2:
	if _grab_blend >= 0.999:
		return holder_pos
	return _grab_start_world.lerp(holder_pos, smoothstep(0.0, 1.0, _grab_blend))


func _refresh_active_rope_state() -> void:
	if _rope_handle == null or not is_instance_valid(_rope_handle):
		_clear_attachment_with_momentum()
		return
	var ropes := Rope.get_attached_ropes_for_body(_rope_handle)
	if ropes.is_empty():
		_clear_attachment_with_momentum()
		return

	var rope: Rope = ropes[0]
	var switched_rope := rope != _active_rope
	_active_rope = rope
	if _attached_segment < 1 or _attached_segment >= _points.size() or switched_rope:
		var seg_len := get_segment_length()
		var rest_len := rope.get_rest_length()
		_attached_segment = clampi(
			int(ceil(rest_len / seg_len)),
			1,
			maxi(_points.size() - 1, 1)
		)
		var holder_pos := _get_other_rope_endpoint_position(rope)
		_grab_start_world = _points[_attached_segment]
		_grab_blend = 1.0 if _grab_start_world.distance_to(holder_pos) <= 6.0 else 0.0
		_last_holder_pos = holder_pos
		_has_last_holder_pos = true


func _clear_attachment_with_momentum() -> void:
	if _attached_segment >= 1 and _attached_segment < _points.size():
		var dt := maxf(_last_dt, 1.0 / 60.0)
		var release_vel := _last_holder_velocity.limit_length(900.0)
		var k := _attached_segment
		_prev_points[k] = _points[k] - release_vel * dt
		if k - 1 >= 1:
			_prev_points[k - 1] = _points[k - 1] - release_vel * (0.65 * dt)
		if k + 1 < _points.size():
			_prev_points[k + 1] = _points[k + 1] - release_vel * (0.65 * dt)
	_attached_segment = -1
	_attached_end_id = &""
	_active_rope = null
	_grab_blend = 1.0
	_has_last_holder_pos = false
	_last_holder_body = null
	_last_holder_velocity = Vector2.ZERO


func _sync_rope_handle_and_colliders() -> void:
	if _rope_handle == null or not is_instance_valid(_rope_handle) or _points.size() < 2:
		return
	# Keep VineRopeHandle anchored at points[0] (top ceiling mount) while its child
	# segment CapsuleShape2Ds follow the live curved Verlet chain.
	_rope_handle.position = Vector2.ZERO
	_rope_handle.velocity = Vector2.ZERO
	_update_segment_collider_transforms()


func _update_segment_collider_transforms() -> void:
	if _rope_handle == null or not is_instance_valid(_rope_handle):
		return
	var seg_count := mini(_segment_colliders.size(), _points.size() - 1)
	var nominal_len := get_segment_length()
	for i in range(seg_count):
		var col := _segment_colliders[i]
		if not is_instance_valid(col):
			continue
		var p1 := _points[i]
		var p2 := _points[i + 1]
		var seg_vec := p2 - p1
		var mid := (p1 + p2) * 0.5
		col.position = _rope_handle.to_local(mid)
		if seg_vec.length_squared() > 0.0001:
			col.rotation = seg_vec.angle() - PI * 0.5
			var seg_len := seg_vec.length()
			if absf(seg_len - nominal_len) > 4.0 and col.shape is CapsuleShape2D:
				(col.shape as CapsuleShape2D).height = maxf(
					seg_len + collider_radius * 2.0,
					collider_radius * 2.0 + 2.0
				)
		else:
			col.rotation = 0.0


func _get_other_rope_endpoint_position(rope: Node) -> Vector2:
	if rope == null or not is_instance_valid(rope):
		return global_position
	var start_b := rope.get("start_body") as Node2D
	var end_b := rope.get("end_body") as Node2D
	var start_vis := rope.get("start_visual_point") as Node2D
	var end_vis := rope.get("end_visual_point") as Node2D
	if start_b == _rope_handle:
		if end_vis != null and is_instance_valid(end_vis):
			return end_vis.global_position
		if end_b != null and is_instance_valid(end_b):
			return end_b.global_position
	elif end_b == _rope_handle:
		if start_vis != null and is_instance_valid(start_vis):
			return start_vis.global_position
		if start_b != null and is_instance_valid(start_b):
			return start_b.global_position
	if rope.has_method("get_throw_origin"):
		return rope.call("get_throw_origin")
	return global_position


func _read_holder_velocity(rope: Node, holder_pos: Vector2, dt: float) -> Vector2:
	var other_body: Node2D = null
	if rope != null and is_instance_valid(rope):
		var start_b := rope.get("start_body") as Node2D
		var end_b := rope.get("end_body") as Node2D
		if start_b == _rope_handle:
			other_body = end_b
		elif end_b == _rope_handle:
			other_body = start_b
	if other_body != _last_holder_body:
		_last_holder_body = other_body
		_has_last_holder_pos = false
		if _attached_segment >= 1 and _attached_segment < _points.size():
			_grab_start_world = _points[_attached_segment]
			_grab_blend = (
				1.0
				if _grab_start_world.distance_to(holder_pos) <= 6.0 or grab_snap_seconds <= 0.001
				else 0.0
			)
	if other_body is CharacterBody2D:
		var vel := (other_body as CharacterBody2D).velocity
		if vel.length_squared() > 0.01:
			return vel
	elif other_body is RigidBody2D:
		var vel := (other_body as RigidBody2D).linear_velocity
		if vel.length_squared() > 0.01:
			return vel
	if _has_last_holder_pos and dt > 0.0001:
		return (holder_pos - _last_holder_pos) / dt
	return Vector2.ZERO


# Ambient Wind & Visual Sync -------------------------------------------------

func _sample_wind_clock() -> float:
	if not Engine.is_editor_hint() and is_inside_tree():
		var weather := get_node_or_null("/root/WeatherSystem")
		if weather != null and weather.has_method("get_weather_clock"):
			var clock := float(weather.call("get_weather_clock"))
			if clock > 0.0:
				return clock
	return _elapsed_time


func _sample_weather_wind_multiplier() -> float:
	if Engine.is_editor_hint() or not is_inside_tree():
		return 1.0
	var weather := get_node_or_null("/root/WeatherSystem")
	if weather == null or not weather.has_method("get_active_weather"):
		return 1.0
	var weather_id := StringName(weather.call("get_active_weather"))
	match weather_id:
		&"weather/storm", &"weather/storm-1to1", &"weather/blizzard":
			return 1.65
		&"weather/rain", &"weather/rain-1to1":
			return 1.25
		_:
			return 1.0


func _compute_vine_phase() -> float:
	return global_position.x * 0.017 + global_position.y * 0.011


func _compute_wind_acceleration(
	frac: float,
	wind_clock: float,
	phase: float,
	weather_mult: float
) -> float:
	var base := maxf(wind_strength, 0.0) * weather_mult
	if base <= 0.0 and _gust_energy <= 0.001:
		return 0.0
	var gust_envelope := 0.68 + 0.32 * sin(wind_clock * 0.37 + phase * 0.5)
	var primary := sin(wind_clock * 1.15 + phase)
	var harmonic := 0.42 * sin(wind_clock * 2.43 + phase * 1.7 + frac * 1.8)
	var height_weight := 0.25 + 0.75 * frac
	var ambient := (primary + harmonic) * gust_envelope * 52.0 * base * height_weight
	var attach_gust := (
		_gust_energy * _gust_direction * 140.0 * height_weight
		* sin(wind_clock * 9.0 + frac * 2.2)
	)
	return ambient + attach_gust


func _sync_visuals(wind_clock: float, phase: float) -> void:
	if _points.size() < 2:
		return

	var local_points := PackedVector2Array()
	local_points.resize(_points.size())
	for i in range(_points.size()):
		local_points[i] = to_local(_points[i])

	if _outline_line != null:
		_outline_line.points = local_points
	if _vine_line != null:
		_vine_line.points = local_points

	# Position and orient each leaf along its Verlet segment tangent + wind flutter.
	var last_idx := _points.size() - 1
	var flutter_scale := 0.45 + 0.55 * clampf(wind_strength, 0.0, 2.5) + _gust_energy * 0.9
	for entry in _leaf_entries:
		var sprite := entry.get("sprite") as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue
		var seg_idx := clampi(int(entry.get("segment", 1)), 1, maxi(last_idx - 1, 1))
		var prev_idx := maxi(seg_idx - 1, 0)
		var next_idx := mini(seg_idx + 1, last_idx)
		var tangent := _points[next_idx] - _points[prev_idx]
		var base_angle := tangent.angle() if tangent.length_squared() > 0.0001 else PI * 0.5
		var flutter := (
			sin(wind_clock * float(entry.get("flutter_freq", 3.0)) + phase + float(entry.get("flutter_phase", 0.0)))
			* float(entry.get("flutter_amp", 0.12))
			* flutter_scale
		)
		sprite.position = local_points[seg_idx]
		sprite.rotation = base_angle + flutter

	if _tip_visual != null and is_instance_valid(_tip_visual):
		var tip_tangent := _points[last_idx] - _points[maxi(last_idx - 1, 0)]
		var tip_angle := (
			tip_tangent.angle()
			if tip_tangent.length_squared() > 0.0001
			else PI * 0.5
		)
		var tip_flutter := (
			sin(wind_clock * 3.1 + phase + 2.3) * 0.14 * flutter_scale
		)
		_tip_visual.position = local_points[last_idx]
		_tip_visual.rotation = tip_angle + tip_flutter


# Procedural Pixel-Art Texture Builders (Headless-Safe, Non-Static) ----------

func _build_procedural_textures() -> void:
	_stem_texture = _make_pixel_texture(
		STEM_PATTERN,
		use_normal_map,
		true
	)
	_leaf_textures = [
		_make_pixel_texture(LEAF_PATTERN_BROAD, use_normal_map, false),
		_make_pixel_texture(LEAF_PATTERN_TWIN, use_normal_map, false),
		_make_pixel_texture(LEAF_PATTERN_LANCE, use_normal_map, false),
	]
	_anchor_texture = _make_pixel_texture(
		ANCHOR_KNOT_PATTERN,
		use_normal_map,
		false
	)
	_tip_texture = _make_pixel_texture(
		TIP_LEAF_PATTERN,
		use_normal_map,
		false
	)


func _make_pixel_texture(
	pattern: PackedStringArray,
	include_normal: bool,
	cylindrical_stem: bool
) -> Texture2D:
	var height := pattern.size()
	var width := pattern[0].length() if height > 0 else 1
	var diffuse_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	diffuse_img.fill(Color(0.0, 0.0, 0.0, 0.0))

	for y in range(height):
		var row := pattern[y]
		for x in range(mini(width, row.length())):
			var ch := row.substr(x, 1)
			if ch == ".":
				continue
			diffuse_img.set_pixel(x, y, _palette_color_for_char(ch))

	var diffuse_tex := ImageTexture.create_from_image(diffuse_img)
	if not include_normal:
		return diffuse_tex

	var normal_img := _build_normal_image(pattern, cylindrical_stem)
	var normal_tex := ImageTexture.create_from_image(normal_img)
	var canvas_tex := CanvasTexture.new()
	canvas_tex.diffuse_texture = diffuse_tex
	canvas_tex.normal_texture = normal_tex
	return canvas_tex


func _build_normal_image(
	pattern: PackedStringArray,
	cylindrical_stem: bool
) -> Image:
	var height := pattern.size()
	var width := pattern[0].length() if height > 0 else 1
	var normal_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	normal_img.fill(Color(0.5, 0.5, 1.0, 0.0))

	var denom_x := maxf(float(width - 1), 1.0)
	var denom_y := maxf(float(height - 1), 1.0)
	for y in range(height):
		var row := pattern[y]
		for x in range(mini(width, row.length())):
			var ch := row.substr(x, 1)
			if ch == ".":
				continue
			var nx := 0.0
			var ny := 0.0
			if cylindrical_stem:
				ny = lerpf(-0.72, 0.72, float(y) / denom_y)
				nx = sin(float(x + y) * PI * 0.25) * 0.28
			else:
				nx = lerpf(-0.45, 0.45, float(x) / denom_x)
				ny = lerpf(-0.45, 0.45, float(y) / denom_y)
				if ch == "H" or ch == "L":
					ny -= 0.18
			var nz := sqrt(maxf(1.0 - nx * nx - ny * ny, 0.12))
			var n := Vector3(nx, ny, nz).normalized()
			normal_img.set_pixel(
				x,
				y,
				Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0)
			)
	return normal_img


static func _palette_color_for_char(ch: String) -> Color:
	match ch:
		"O":
			return COLOR_OUTLINE
		"D":
			return COLOR_DARK_GREEN
		"M":
			return COLOR_MID_GREEN
		"L":
			return COLOR_LIGHT_GREEN
		"H":
			return COLOR_HIGHLIGHT
		"B":
			return COLOR_BARK_MID
		"b":
			return COLOR_BARK_LIGHT
		"K":
			return COLOR_BARK_OUTLINE
		_:
			return COLOR_BARK_DARK


static func _build_width_curve(
	top_scale: float,
	mid_scale: float,
	tip_scale: float
) -> Curve:
	var curve := Curve.new()
	curve.min_value = 0.0
	curve.max_value = 1.5
	curve.add_point(Vector2(0.0, top_scale))
	curve.add_point(Vector2(0.45, mid_scale))
	curve.add_point(Vector2(1.0, tip_scale))
	return curve
