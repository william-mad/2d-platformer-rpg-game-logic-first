@tool
class_name SwingingVine extends Node2D

## Reusable Verlet-simulated pixel-art swinging vine.
## Configurable length (short or long), visual styles (jungle green, rotten dry,
## hibiscus, orchid, sunburst golden), optional one-swing rotten snap timer,
## and optional pre-bent arch for effortless swing momentum on grab.
## Acts directly AS the rope when grabbed (hiding Rope's own Line2D).

signal vine_snapped(vine: SwingingVine)
signal vine_regrown(vine: SwingingVine)

enum VineStyle {
	JUNGLE_GREEN,
	ROTTEN_DRY,
	BLOOMING_HIBISCUS,
	ORCHID_VIOLET,
	SUNBURST_GOLDEN,
}

enum RottenState {
	INTACT,
	CREAKING,
	SNAPPED,
	REGROWING,
}

const VineRopeHandleScript := preload("res://scripts/things/vine_rope_handle.gd")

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

# 16x8 cracked/fissured dry rot stem strip
const ROTTEN_STEM_PATTERN: PackedStringArray = [
	"OOOOO.OOOOOOOO.O",
	"DDOODDMDDDOODDDD",
	"MDOMLHDMDOMLHDMD",
	"LHODMDMLHODMDMLH",
	"MDMLHOMDMLHOMDML",
	"DMOODDDMOODDDMOO",
	"DDODDDDDODDDDDOD",
	"OOO.OOOOOOOOO.OO",
]

# Leaf variant 0 (14x13): lush broad tropical jungle leaf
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

# Colorful flowering leaf variant (15x13) with bright blossom (F/f) nested in foliage
const LEAF_PATTERN_BLOSSOM: PackedStringArray = [
	"OOO............",
	"OMMOOO..OOO....",
	".ODMLMOOFFFO...",
	".ODMLHLOFfFFO..",
	"..ODMLHOOFFFO..",
	"..ODMMHLLMMO...",
	"...ODMMHMLMMO..",
	"...ODDMMLLMMO..",
	"....ODDMMLLMO..",
	".....ODDMMMO...",
	"......OODMMO...",
	"........OODO...",
	"..........OO...",
]

# Colorful berry/petal cluster variant (14x12)
const LEAF_PATTERN_PETAL_TWIN: PackedStringArray = [
	"OOO...........",
	"OMMOO..OOOO...",
	".ODMMOOMHLMO..",
	".ODLMOOFfFLMO.",
	"..ODMMOFFFMMO.",
	"..OODMMLLMMO..",
	"...ODMHLLMO...",
	"...ODMLMMO....",
	"....ODMMO.....",
	"....ODMO......",
	".....OO.......",
	"..............",
]

# Rotten tattered dry leaf 0 (14x12): jagged/notched brittle dead leaf
const LEAF_PATTERN_ROTTEN_0: PackedStringArray = [
	"OOO...........",
	"ODDOOO........",
	".ODMDMOO......",
	".ODMLO.OO.....",
	"..ODMDMDOO....",
	"..OD.OMDMO....",
	"...ODDOMMO....",
	"....OD.ODMO...",
	".....OO.OMO...",
	".........OO...",
	"..............",
	"..............",
]

# Rotten dry twig/curled dead leaf 1 (13x11)
const LEAF_PATTERN_ROTTEN_1: PackedStringArray = [
	"OO...........",
	"ODDOO........",
	".ODMDMO......",
	"..O.ODMO.OO..",
	"....ODMOOMDO.",
	".....ODMDMO..",
	"......ODDO...",
	".......O.O...",
	".............",
	".............",
	".............",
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

# Blooming flower tip bud for colorful vine styles (13x11)
const TIP_BLOSSOM_PATTERN: PackedStringArray = [
	"....OOO......",
	"...OFFFO.....",
	"..ODFfFMO....",
	"OOODFFFLMO...",
	"OMMMLFfFFMO..",
	"OMHLLFFfFFFO.",
	"OMMMLFfFFMO..",
	"OOODFFFLMO...",
	"..ODFfFMO....",
	"...OFFFO.....",
	"....OOO......",
]

# Frayed broken-fiber tip for rotten dry vines (13x9)
const TIP_ROTTEN_PATTERN: PackedStringArray = [
	".............",
	"..OO.........",
	".ODMO..OO....",
	"OODMDMO.MO...",
	"ODDMHMDMDO...",
	"OODMDMO..O...",
	".ODDO..OO....",
	"..OO.........",
	".............",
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
## Total length of the vine in pixels (freely configurable from short 48px to tall 640px).
@export_range(32.0, 640.0, 2.0, "suffix:px") var vine_length: float = 128.0:
	set(value):
		vine_length = clampf(value, 32.0, 640.0)
		if is_inside_tree():
			_rebuild_all()

@export_range(4, 28, 1) var segment_count: int = 8:
	set(value):
		segment_count = clampi(value, 4, 28)
		if is_inside_tree():
			_rebuild_all()

@export_range(4.0, 18.0, 0.5, "suffix:px") var vine_width: float = 7.0:
	set(value):
		vine_width = clampf(value, 4.0, 18.0)
		if is_inside_tree():
			_apply_line_style()

@export_range(0, 16, 1) var leaf_count: int = 5:
	set(value):
		leaf_count = clampi(value, 0, 16)
		if is_inside_tree():
			_rebuild_leaves()
			_sync_visuals(_sample_wind_clock(), _compute_vine_phase())

@export_range(0.0, 4.0, 0.05) var wind_strength: float = 1.0

@export_category("Vine Style & Variants")
## Preset pixel-art palette & foliage style (normal jungle, rotten dry, or colorful blossoms).
@export var vine_style: VineStyle = VineStyle.JUNGLE_GREEN:
	set(value):
		vine_style = value
		if is_inside_tree():
			_build_procedural_textures()
			_apply_line_style()
			_rebuild_leaves()
			_apply_textures_to_visuals()
			_apply_tint()
			_sync_visuals(_sample_wind_clock(), _compute_vine_phase())

@export var tint_color: Color = Color.WHITE:
	set(value):
		tint_color = value
		if is_inside_tree():
			_apply_tint()

@export_group("Rotten One-Swing Vine")
## When enabled, the vine starts creaking on grab and snaps after rotten_snap_seconds.
@export var rotten_enabled: bool = false
## Seconds after first grab before the rotten vine snaps (always ticks once armed).
@export_range(0.15, 5.0, 0.05, "suffix:s") var rotten_snap_seconds: float = 0.85
## Seconds until a snapped rotten vine regrows (0 = stays permanently broken).
@export_range(0.0, 30.0, 0.25, "suffix:s") var rotten_regrow_seconds: float = 4.5

@export_group("Pre-Bent Momentum Vine")
## Resting arch angle in degrees (- leans left toward a left start to swing right; + leans right toward a right start to swing left).
@export_range(-55.0, 55.0, 1.0, "suffix:deg") var pre_bend_angle_degrees: float = 0.0:
	set(value):
		pre_bend_angle_degrees = clampf(value, -55.0, 55.0)
		if is_inside_tree():
			_rebuild_chain()
			if not Engine.is_editor_hint():
				_sync_rope_handle_and_colliders()
			_sync_visuals(_sample_wind_clock(), _compute_vine_phase())
## Spring strength keeping an idle pre-bent vine arched toward pre_bend_angle_degrees.
@export_range(0.0, 40.0, 0.5) var pre_bend_stiffness: float = 14.0
## Smooth tangential speed assist on grab when pre-bent so forward momentum flows cleanly.
@export_range(0.0, 300.0, 5.0, "suffix:px/s") var momentum_boost_on_grab: float = 95.0

@export_category("Vine Visuals")
@export var show_outline: bool = true:
	set(value):
		show_outline = value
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
@export_range(0.85, 0.999, 0.001) var damping: float = 0.978
## Woody bending resistance (0 = floppy string, 1 = sturdy stiff jungle vine).
@export_range(0.0, 1.0, 0.05) var vine_rigidity: float = 0.68
@export_range(2, 24, 1) var constraint_iterations: int = 8
@export_range(4.0, 32.0, 1.0, "suffix:px") var collider_radius: float = 18.0:
	set(value):
		collider_radius = clampf(value, 4.0, 32.0)
		if is_inside_tree() and not Engine.is_editor_hint():
			_rebuild_segment_colliders()
			_update_segment_collider_transforms()

@export_category("Direct Grab")
## Maximum distance from the live vine stem to the player's hands to allow a grab.
@export_range(12.0, 64.0, 1.0, "suffix:px") var grab_reach: float = 36.0
## Small tolerance at the bottom tip so hands must actually reach the vine (never expands it).
@export_range(0.0, 16.0, 1.0, "suffix:px") var tip_reach_tolerance: float = 8.0
## Seconds for the grabbed point to pull smoothly into the player's hands on catch.
@export_range(0.0, 0.25, 0.005, "suffix:s") var grab_snap_seconds: float = 0.035
@export_range(0.0, 600.0, 10.0, "suffix:px/s") var attach_gust_impulse: float = 40.0

var _points: PackedVector2Array = PackedVector2Array()
var _prev_points: PackedVector2Array = PackedVector2Array()
var _last_anchor_world: Vector2 = Vector2.ZERO
var _elapsed_time: float = 0.0
var _last_dt: float = 1.0 / 60.0
var _is_held_active: bool = false
var _attached_segment: int = -1
var _grab_arc_length: float = 0.0
var _grab_hand_world: Vector2 = Vector2.ZERO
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

# Rotten one-swing state
var _rotten_state: RottenState = RottenState.INTACT
var _rotten_timer: float = 0.0
var _rotten_snap_elapsed: float = 0.0
var _rotten_regrow_elapsed: float = 0.0
var _crumble_spawn_accum: float = 0.0
var _crumbles: Array[Dictionary] = []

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
	_is_held_active = false
	_crumbles.clear()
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
	if _rotten_state == RottenState.SNAPPED:
		return
	# Lock grabbed point pixel-tight to the holder's post-move position every render frame.
	if _is_held_active and _active_rope != null and is_instance_valid(_active_rope):
		if bool(_active_rope.get("active")):
			var anchor_world := global_position
			var holder_pos := _get_other_rope_endpoint_position(_active_rope)
			var hand_pos := _compute_blended_hand_position(holder_pos)
			_grab_hand_world = hand_pos
			var seg_len := get_segment_length()
			_relax_held_chain_continuous(
				anchor_world,
				hand_pos,
				_grab_arc_length,
				seg_len,
				3,
				false
			)
			_sync_visuals(_sample_wind_clock(), _compute_vine_phase())


func _draw() -> void:
	if _crumbles.is_empty():
		return
	for c in _crumbles:
		var pos: Vector2 = c["pos"]
		var col: Color = c["color"]
		var sz: float = float(c["size"])
		draw_rect(Rect2(pos.round(), Vector2(sz, sz)), col, true)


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

	_update_crumbles(dt)

	# Handle snapped & regrowing rotten vine lifecycle.
	if _rotten_state == RottenState.SNAPPED:
		_step_snapped_vine(dt)
		return
	if _rotten_state == RottenState.REGROWING:
		_step_regrowing_vine(dt)
		return

	_refresh_active_rope_state()

	# Advance armed rotten countdown even if the player released early (true one-swing vine!).
	if _rotten_state == RottenState.CREAKING:
		_rotten_timer -= dt
		_crumble_spawn_accum += dt
		if _crumble_spawn_accum >= 0.075:
			_crumble_spawn_accum = 0.0
			_spawn_crumble_fleck()
		if _rotten_timer <= 0.0:
			_trigger_rotten_snap()
			return

	var count := _points.size()
	var seg_len := get_segment_length()
	var dt_ratio := clampf(dt / maxf(_last_dt, 0.001), 0.25, 4.0)
	var damping_factor := pow(clampf(damping, 0.5, 0.9999), dt * 60.0)
	var max_step := maxf(seg_len * 2.0, 28.0)
	var wind_clock := _sample_wind_clock()
	var weather_wind_mult := _sample_weather_wind_multiplier()
	var phase := _compute_vine_phase()

	if _gust_energy > 0.001:
		_gust_energy = maxf(_gust_energy - dt * 2.8, 0.0)

	var is_held := (
		_is_held_active
		and _active_rope != null
		and is_instance_valid(_active_rope)
		and bool(_active_rope.get("active"))
	)
	var hand_pos := Vector2.ZERO
	var holder_vel := Vector2.ZERO
	var k_above := 0
	var k_below := count
	if is_held:
		if _active_rope.has_method("ratchet_rest_length_down"):
			_active_rope.call("ratchet_rest_length_down", get_rope_max_length())

		var holder_pos := _get_other_rope_endpoint_position(_active_rope)
		holder_vel = _read_holder_velocity(_active_rope, holder_pos, dt)
		_last_holder_velocity = holder_vel
		_last_holder_pos = holder_pos
		_has_last_holder_pos = true

		var rest_len := float(_active_rope.call("get_rest_length"))
		_grab_arc_length = clampf(rest_len, 1.0, get_rope_max_length())
		k_above = clampi(int(floor(_grab_arc_length / seg_len)), 0, count - 1)
		k_below = k_above + 1
		_attached_segment = clampi(int(round(_grab_arc_length / seg_len)), 1, count - 1)

		if _grab_blend < 1.0:
			var snap_dur := maxf(grab_snap_seconds, 0.001)
			_grab_blend = minf(_grab_blend + dt / snap_dur, 1.0)
		hand_pos = _compute_blended_hand_position(holder_pos)
		_grab_hand_world = hand_pos

	# 1. Verlet integration for free nodes.
	var held_tail_rel_damping := pow(
		lerpf(0.92, 0.76, clampf(vine_rigidity, 0.0, 1.0)),
		dt * 60.0
	)
	var holder_step := holder_vel.limit_length(1000.0) * dt
	var has_pre_bend := not is_held and absf(pre_bend_angle_degrees) >= 0.5 and pre_bend_stiffness > 0.01
	var rest_arch: PackedVector2Array = (
		_build_pre_bent_arch(anchor_world, count, seg_len)
		if has_pre_bend
		else PackedVector2Array()
	)

	_points[0] = anchor_world
	_prev_points[0] = anchor_world
	for i in range(1, count):
		var current := _points[i]
		var vel := (current - _prev_points[i]) * dt_ratio
		if is_held and i >= k_below:
			var rel_vel := (vel - holder_step) * held_tail_rel_damping
			vel = holder_step + rel_vel.limit_length(seg_len * 0.65)
		else:
			vel *= damping_factor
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
		if is_held:
			wind_x *= 0.25
		var accel := Vector2(wind_x, gravity)
		if has_pre_bend:
			# Soft woody spring holds idle pre-bent vine along its cocked arc while letting it sway.
			var to_rest := rest_arch[i] - current
			accel = Vector2(wind_x, gravity * 0.35) + to_rest * (pre_bend_stiffness * 6.0)
		var next_pos := current + vel + accel * (dt * dt)
		if not next_pos.is_finite():
			next_pos = anchor_world + Vector2(0.0, float(i) * seg_len)
			_prev_points[i] = next_pos
		_points[i] = next_pos

	# 2. Solve distance + woody bending rigidity constraints.
	var iterations := maxi(constraint_iterations, 2)
	if is_held:
		_relax_held_chain_continuous(
			anchor_world,
			hand_pos,
			_grab_arc_length,
			seg_len,
			iterations,
			true
		)
		var clamped_hvel := holder_vel.limit_length(750.0)
		if k_above >= 1 and k_above < count:
			_prev_points[k_above] = _points[k_above] - clamped_hvel * dt
		if k_below < count:
			_prev_points[k_below] = _points[k_below] - clamped_hvel * dt
	else:
		_relax_free_chain(anchor_world, seg_len, iterations)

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
	return _attached_segment if _is_held_active else -1


func get_grab_world_position() -> Vector2:
	if _is_held_active:
		return _grab_hand_world
	return global_position


func get_rotten_state() -> RottenState:
	return _rotten_state


func get_rotten_time_remaining() -> float:
	return maxf(_rotten_timer, 0.0) if _rotten_state == RottenState.CREAKING else 0.0


func is_snapped() -> bool:
	return _rotten_state == RottenState.SNAPPED or _rotten_state == RottenState.REGROWING


func get_rope_max_length() -> float:
	return maxf(vine_length, 16.0)


func can_rope_attach_from(origin: Vector2) -> bool:
	if is_snapped() or _points.size() < 2:
		return false
	# Strict length check: hands must actually be within the vine's real length so the vine
	# NEVER expands/stretches downward to grab a player standing below its tip.
	if global_position.distance_to(origin) > get_rope_max_length() + maxf(tip_reach_tolerance, 0.0):
		return false
	var closest := _closest_point_on_chain(origin)
	return origin.distance_to(closest) <= maxf(grab_reach, 8.0)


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
	# Clamp strictly to vine_length so the vine never stretches past its authored length.
	return clampf(anchor_dist, minf(min_len, max_len), max_len)


func accepts_rope_throw_from(end_id: StringName, throw_origin: Vector2) -> bool:
	if is_snapped() or (end_id != Rope.END_X and end_id != Rope.END_S):
		return false
	var max_grab_dist := get_rope_max_length() + maxf(tip_reach_tolerance, 0.0)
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
	return _closest_point_on_chain(origin)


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
	_grab_arc_length = clampf(rest_len, 1.0, get_rope_max_length())
	var idx := clampi(int(round(_grab_arc_length / seg_len)), 1, _points.size() - 1)
	_is_held_active = true
	_attached_segment = idx
	_attached_end_id = end_id
	_active_rope = rope
	_grab_start_world = _sample_chain_at_arc_length(_grab_arc_length)
	_grab_hand_world = world_position
	_grab_blend = (
		1.0
		if _grab_start_world.distance_to(world_position) <= 6.0 or grab_snap_seconds <= 0.001
		else 0.0
	)
	_last_holder_pos = world_position
	_has_last_holder_pos = true
	_last_holder_velocity = Vector2.ZERO
	_sync_rope_handle_and_colliders()
	return get_rope_attach_point()


func on_rope_attached(rope: Node = null) -> void:
	if _points.size() < 2 or is_snapped():
		return
	if rope != null and is_instance_valid(rope):
		_active_rope = rope

	var holder_pos := (
		_get_other_rope_endpoint_position(rope)
		if rope != null and is_instance_valid(rope)
		else global_position + Vector2(0.0, vine_length * 0.5)
	)
	var seg_len := get_segment_length()
	if not _is_held_active:
		var dist := clampf(global_position.distance_to(holder_pos), 1.0, get_rope_max_length())
		_is_held_active = true
		_grab_arc_length = dist
		_attached_segment = clampi(int(round(dist / seg_len)), 1, _points.size() - 1)
		_grab_start_world = _sample_chain_at_arc_length(dist)
		_grab_hand_world = holder_pos
		_grab_blend = 1.0 if _grab_start_world.distance_to(holder_pos) <= 6.0 else 0.0

	# Arm rotten one-swing countdown immediately on first grab.
	if rotten_enabled and _rotten_state == RottenState.INTACT:
		_rotten_state = RottenState.CREAKING
		_rotten_timer = maxf(rotten_snap_seconds, 0.08)
		_crumble_spawn_accum = 0.0
		_spawn_crumble_fleck()
		_spawn_crumble_fleck()

	# Pre-bent momentum assist: redirect & boost incoming velocity cleanly along the swing tangent!
	_apply_pre_bend_momentum_assist(rope, holder_pos)

	var pull_dir_x := signf(holder_pos.x - _grab_start_world.x)
	if is_zero_approx(pull_dir_x):
		pull_dir_x = 1.0
	_gust_direction = pull_dir_x
	_gust_energy = 0.45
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
	_is_held_active = false
	_attached_segment = -1
	_grab_arc_length = 0.0
	_attached_end_id = &""
	_active_rope = null
	_has_last_holder_pos = false
	_last_holder_body = null
	_last_holder_velocity = Vector2.ZERO
	_rotten_state = RottenState.INTACT
	_rotten_timer = 0.0
	_rotten_snap_elapsed = 0.0
	_rotten_regrow_elapsed = 0.0
	_crumbles.clear()
	_set_vine_body_alpha(1.0)
	_set_colliders_disabled(false)
	_rebuild_chain()
	if not Engine.is_editor_hint():
		_sync_rope_handle_and_colliders()
	_sync_visuals(_sample_wind_clock(), _compute_vine_phase())
	queue_redraw()


# Rotten One-Swing Lifecycle & Pre-Bend Momentum -----------------------------

func _apply_pre_bend_momentum_assist(rope: Node, holder_pos: Vector2) -> void:
	if absf(pre_bend_angle_degrees) < 5.0 or momentum_boost_on_grab <= 0.0:
		return
	var holder := _get_other_rope_endpoint_body(rope)
	if not (holder is CharacterBody2D):
		return
	var char_body := holder as CharacterBody2D
	if char_body.is_on_floor():
		return

	var offset := holder_pos - global_position
	var dist := offset.length()
	if dist <= 4.0:
		return
	var radial := offset / dist
	var swing_dir := -signf(pre_bend_angle_degrees)
	var tangent := Vector2(-radial.y, radial.x)
	if tangent.x * swing_dir < 0.0:
		tangent = -tangent

	var incoming_speed := char_body.velocity.length()
	var current_tangent_speed := char_body.velocity.dot(tangent)
	var target_tangent_speed := maxf(
		current_tangent_speed + momentum_boost_on_grab,
		minf(incoming_speed * 0.92 + momentum_boost_on_grab * 0.55, 520.0)
	)
	var delta_tangent := maxf(target_tangent_speed - current_tangent_speed, 0.0)
	if delta_tangent > 0.0:
		char_body.velocity += tangent * minf(delta_tangent, momentum_boost_on_grab * 1.65)


func _trigger_rotten_snap() -> void:
	_rotten_state = RottenState.SNAPPED
	_rotten_timer = 0.0
	_rotten_snap_elapsed = 0.0

	if _rope_handle != null and is_instance_valid(_rope_handle):
		Rope.detach_all_from_body(_rope_handle)
	_clear_attachment_with_momentum()
	_set_colliders_disabled(true)

	# Burst of dry wood/rot crumble flecks at the top snap point.
	for _i in range(6):
		_spawn_crumble_fleck(true)

	# Give the broken vine a slight tumble velocity as it falls free from the ceiling knot.
	var dt := maxf(_last_dt, 1.0 / 60.0)
	var kick_x := _gust_direction * 45.0
	for i in range(_points.size()):
		_prev_points[i] = _points[i] - Vector2(kick_x * (0.4 + 0.6 * float(i) / maxf(float(_points.size() - 1), 1.0)), 35.0) * dt

	vine_snapped.emit(self)


func _step_snapped_vine(dt: float) -> void:
	_rotten_snap_elapsed += dt
	var count := _points.size()
	var seg_len := get_segment_length()
	var fade_duration := 0.55
	var alpha := clampf(1.0 - _rotten_snap_elapsed / fade_duration, 0.0, 1.0)

	if alpha > 0.0:
		for i in range(count):
			var cur := _points[i]
			var vel := (cur - _prev_points[i]) * 0.96
			_prev_points[i] = cur
			_points[i] = cur + vel + Vector2(0.0, gravity * 1.1) * (dt * dt)
		for _iter in range(3):
			for i in range(count - 1):
				_solve_segment_constraint(i, seg_len, false, false)
		_set_vine_body_alpha(alpha)
		_sync_visuals(_sample_wind_clock(), _compute_vine_phase())
	else:
		_set_vine_body_alpha(0.0)

	if rotten_regrow_seconds > 0.0 and _rotten_snap_elapsed >= rotten_regrow_seconds:
		_rotten_state = RottenState.REGROWING
		_rotten_regrow_elapsed = 0.0
		_rebuild_chain()
		_set_vine_body_alpha(0.0)


func _step_regrowing_vine(dt: float) -> void:
	_rotten_regrow_elapsed += dt
	var regrow_dur := 0.42
	var progress := clampf(_rotten_regrow_elapsed / regrow_dur, 0.0, 1.0)
	var eased := smoothstep(0.0, 1.0, progress)
	var count := _points.size()
	var seg_len := get_segment_length()
	var full_arch := _build_pre_bent_arch(global_position, count, seg_len)
	for i in range(count):
		var pt := global_position.lerp(full_arch[i], eased)
		_points[i] = pt
		_prev_points[i] = pt
	_set_vine_body_alpha(eased)
	_sync_visuals(_sample_wind_clock(), _compute_vine_phase())

	if progress >= 1.0:
		_rotten_state = RottenState.INTACT
		_set_vine_body_alpha(1.0)
		_set_colliders_disabled(false)
		_sync_rope_handle_and_colliders()
		vine_regrown.emit(self)


func _spawn_crumble_fleck(at_anchor: bool = false) -> void:
	if _points.size() < 2:
		return
	var pal := _get_style_palette()
	var idx := 0 if at_anchor else (int(_elapsed_time * 97.0) % _points.size())
	var base_local := to_local(_points[idx])
	var seed_val := sin(_elapsed_time * 131.7 + float(_crumbles.size()) * 2.1)
	var vx := seed_val * (70.0 if at_anchor else 32.0)
	var vy := -25.0 if at_anchor else 10.0
	_crumbles.append({
		"pos": base_local + Vector2(seed_val * 5.0, 2.0),
		"vel": Vector2(vx, vy),
		"life": 0.45,
		"max_life": 0.45,
		"size": 2.0 if (_crumbles.size() % 2 == 0) else 3.0,
		"color": pal["M"] if (_crumbles.size() % 2 == 0) else pal["L"],
	})
	queue_redraw()


func _update_crumbles(dt: float) -> void:
	if _crumbles.is_empty():
		return
	var kept: Array[Dictionary] = []
	for c in _crumbles:
		var life := float(c["life"]) - dt
		if life <= 0.0:
			continue
		var vel: Vector2 = c["vel"]
		vel.y += gravity * 0.45 * dt
		c["vel"] = vel
		c["pos"] = (c["pos"] as Vector2) + vel * dt
		c["life"] = life
		var col: Color = c["color"]
		col.a = clampf(life / maxf(float(c["max_life"]), 0.01), 0.0, 1.0)
		c["color"] = col
		kept.append(c)
	_crumbles = kept
	queue_redraw()


func _set_vine_body_alpha(alpha: float) -> void:
	if _outline_line != null:
		_outline_line.modulate.a = alpha
	if _vine_line != null:
		_vine_line.modulate.a = alpha
	if _leaves_root != null:
		_leaves_root.modulate.a = alpha
	if _tip_visual != null:
		_tip_visual.modulate.a = alpha


func _set_colliders_disabled(disabled: bool) -> void:
	for col in _segment_colliders:
		if is_instance_valid(col):
			col.disabled = disabled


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


func _build_pre_bent_arch(
	anchor_world: Vector2,
	count: int,
	seg_len: float
) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(count)
	var rad := deg_to_rad(pre_bend_angle_degrees)
	var cur := anchor_world
	pts[0] = cur
	for i in range(1, count):
		var frac := float(i) / maxf(float(count - 1), 1.0)
		var seg_angle := rad * (0.65 + 0.35 * frac)
		cur += Vector2(sin(seg_angle), cos(seg_angle)) * seg_len
		pts[i] = cur
	return pts


func _rebuild_chain() -> void:
	var count := maxi(segment_count, 2) + 1
	var seg_len := get_segment_length()
	_last_anchor_world = global_position
	_points.resize(count)
	_prev_points.resize(count)
	var is_editor := Engine.is_editor_hint()
	if absf(pre_bend_angle_degrees) >= 0.5:
		var arch := _build_pre_bent_arch(_last_anchor_world, count, seg_len)
		for i in range(count):
			_points[i] = arch[i]
			_prev_points[i] = arch[i]
	else:
		for i in range(count):
			var frac := float(i) / float(count - 1)
			var preview_x := sin(frac * PI * 1.35) * 6.0 * frac if is_editor else 0.0
			var pt := _last_anchor_world + Vector2(preview_x, float(i) * seg_len)
			_points[i] = pt
			_prev_points[i] = pt


func _apply_line_style() -> void:
	if _outline_line == null or _vine_line == null:
		return

	var pal := _get_style_palette()
	var style_outline: Color = pal["O"]
	var taper := _build_width_curve(1.10, 1.0, 0.74)
	var outline_taper := _build_width_curve(1.12, 1.0, 0.78)

	_outline_line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_outline_line.visible = show_outline
	_outline_line.width = vine_width + 2.0
	_outline_line.width_curve = outline_taper
	_outline_line.default_color = style_outline * tint_color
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
	var pal := _get_style_palette()
	var style_outline: Color = pal["O"]
	if _outline_line != null:
		_outline_line.default_color = style_outline * tint_color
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
		_tip_visual.visible = leaf_count > 0 or vine_style == VineStyle.ROTTEN_DRY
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
			_tip_visual.visible = vine_style == VineStyle.ROTTEN_DRY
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
			"flutter_amp": 0.08 + float(idx % 2) * 0.03,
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
		col.disabled = is_snapped()
		_rope_handle.add_child(col)
		_segment_colliders.append(col)


# Verlet Constraint, Continuous Grip & Woody Rigidity Helpers ----------------

func _closest_point_on_chain(world_point: Vector2) -> Vector2:
	var count := _points.size()
	if count == 0:
		return global_position
	if count == 1:
		return _points[0]
	var best_pt := _points[1]
	var best_dist_sq := INF
	for i in range(count - 1):
		var a := _points[i]
		var b := _points[i + 1]
		var ab := b - a
		var ab_len_sq := ab.length_squared()
		var proj := a if ab_len_sq <= 0.0001 else a + ab * clampf((world_point - a).dot(ab) / ab_len_sq, 0.0, 1.0)
		var d_sq := world_point.distance_squared_to(proj)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_pt = proj
	return best_pt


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


func _constrain_point_to_fixed(
	point_idx: int,
	fixed_pos: Vector2,
	target_dist: float,
	fallback_dir: Vector2
) -> void:
	if target_dist <= 0.05:
		_points[point_idx] = fixed_pos
		return
	var diff := _points[point_idx] - fixed_pos
	var dist := diff.length()
	if dist < 0.0001:
		_points[point_idx] = fixed_pos + fallback_dir * target_dist
		return
	_points[point_idx] = fixed_pos + diff * (target_dist / dist)


func _relax_free_chain(
	anchor_world: Vector2,
	seg_len: float,
	iterations: int
) -> void:
	var count := _points.size()
	for iter in range(iterations):
		_points[0] = anchor_world
		if iter % 2 == 0 or iter == iterations - 1:
			for i in range(count - 1):
				_solve_segment_constraint(i, seg_len, i == 0, false)
		else:
			for i in range(count - 2, -1, -1):
				_solve_segment_constraint(i, seg_len, i == 0, false)

	var bend_blend := clampf(vine_rigidity, 0.0, 1.0) * 0.22
	if bend_blend > 0.001 and count >= 3:
		for _b in range(2):
			for i in range(1, count - 1):
				var mid := (_points[i - 1] + _points[i + 1]) * 0.5
				_points[i] = _points[i].lerp(mid, bend_blend)
			_points[0] = anchor_world
			for i in range(count - 1):
				_solve_segment_constraint(i, seg_len, i == 0, false)
	_points[0] = anchor_world
	_prev_points[0] = anchor_world


func _relax_held_chain_continuous(
	anchor_world: Vector2,
	hand_pos: Vector2,
	s_grab: float,
	seg_len: float,
	iterations: int,
	apply_rigidity: bool
) -> void:
	var count := _points.size()
	if count < 2:
		return

	var clamped_s := clampf(s_grab, 1.0, float(count - 1) * seg_len)
	var k_above := clampi(int(floor(clamped_s / seg_len)), 0, count - 1)
	var d_above := maxf(clamped_s - float(k_above) * seg_len, 0.0)
	var k_below := k_above + 1
	var d_below := maxf(seg_len - d_above, 0.0)

	var to_hand := hand_pos - anchor_world
	var span := to_hand.length()
	var vine_axis := to_hand / span if span > 0.001 else Vector2.DOWN
	var upper_scale := maxf(1.0, span / maxf(clamped_s, 1.0))
	var upper_seg := seg_len * upper_scale
	var eff_d_above := d_above * upper_scale

	for iter in range(iterations):
		_points[0] = anchor_world
		if k_above >= 1:
			_constrain_point_to_fixed(k_above, hand_pos, eff_d_above, -vine_axis)
			var pin_top_end := eff_d_above <= 0.05
			if iter % 2 == 0 or iter == iterations - 1:
				for i in range(k_above):
					_solve_segment_constraint(i, upper_seg, i == 0, pin_top_end and i + 1 == k_above)
			else:
				for i in range(k_above - 1, -1, -1):
					_solve_segment_constraint(i, upper_seg, i == 0, pin_top_end and i + 1 == k_above)
			_constrain_point_to_fixed(k_above, hand_pos, eff_d_above, -vine_axis)

		if k_below < count:
			_constrain_point_to_fixed(k_below, hand_pos, d_below, vine_axis)
			var pin_tail_start := d_below <= 0.05
			if iter % 2 == 0 or iter == iterations - 1:
				for i in range(k_below, count - 1):
					_solve_segment_constraint(i, seg_len, pin_tail_start and i == k_below, false)
			else:
				for i in range(count - 2, k_below - 1, -1):
					_solve_segment_constraint(i, seg_len, pin_tail_start and i == k_below, false)
			_constrain_point_to_fixed(k_below, hand_pos, d_below, vine_axis)

	var rigid := clampf(vine_rigidity, 0.0, 1.0)
	if apply_rigidity and rigid > 0.001:
		var tautness := clampf(span / maxf(clamped_s, 1.0), 0.0, 1.0)
		var upper_blend := lerpf(0.28, 0.88, smoothstep(0.65, 0.98, tautness)) * rigid
		for i in range(1, k_above + 1):
			var u := clampf((float(i) * seg_len) / maxf(clamped_s, 1.0), 0.0, 1.0)
			var straight_pt := anchor_world.lerp(hand_pos, u)
			_points[i] = _points[i].lerp(straight_pt, upper_blend)

		if k_below < count:
			var tail_dir := vine_axis.lerp(Vector2.DOWN, 0.40).normalized()
			var tail_blend := lerpf(0.18, 0.56, rigid)
			for j in range(k_below, count):
				var parent_pos := hand_pos if j == k_below else _points[j - 1]
				var step_len := d_below if j == k_below else seg_len
				var ideal_pos := parent_pos + tail_dir * step_len
				_points[j] = _points[j].lerp(ideal_pos, tail_blend)
				_constrain_point_to_fixed(j, parent_pos, step_len, tail_dir)

	_points[0] = anchor_world
	if k_above >= 1:
		_constrain_point_to_fixed(k_above, hand_pos, eff_d_above, -vine_axis)
		var pin_top_end := eff_d_above <= 0.05
		for i in range(k_above):
			_solve_segment_constraint(i, upper_seg, i == 0, pin_top_end and i + 1 == k_above)
		_points[0] = anchor_world
		_constrain_point_to_fixed(k_above, hand_pos, eff_d_above, -vine_axis)
	if k_below < count:
		_constrain_point_to_fixed(k_below, hand_pos, d_below, vine_axis)
		for i in range(k_below, count - 1):
			_solve_segment_constraint(i, seg_len, i == k_below, false)


func _sample_chain_at_arc_length(arc_length: float) -> Vector2:
	var count := _points.size()
	if count == 0:
		return global_position
	if count == 1:
		return _points[0]
	var seg_len := get_segment_length()
	var clamped := clampf(arc_length, 0.0, float(count - 1) * seg_len)
	var idx := clampi(int(floor(clamped / seg_len)), 0, count - 2)
	var frac := clampf((clamped - float(idx) * seg_len) / maxf(seg_len, 0.001), 0.0, 1.0)
	return _points[idx].lerp(_points[idx + 1], frac)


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
	if not _is_held_active or switched_rope:
		var seg_len := get_segment_length()
		var rest_len := rope.get_rest_length()
		_is_held_active = true
		_grab_arc_length = clampf(rest_len, 1.0, get_rope_max_length())
		_attached_segment = clampi(
			int(round(_grab_arc_length / seg_len)),
			1,
			maxi(_points.size() - 1, 1)
		)
		var holder_pos := _get_other_rope_endpoint_position(rope)
		_grab_start_world = _sample_chain_at_arc_length(_grab_arc_length)
		_grab_hand_world = holder_pos
		_grab_blend = 1.0 if _grab_start_world.distance_to(holder_pos) <= 6.0 else 0.0
		_last_holder_pos = holder_pos
		_has_last_holder_pos = true


func _clear_attachment_with_momentum() -> void:
	if _is_held_active and _points.size() >= 2:
		var dt := maxf(_last_dt, 1.0 / 60.0)
		var release_vel := _last_holder_velocity.limit_length(650.0)
		var seg_len := get_segment_length()
		var k_above := clampi(int(floor(_grab_arc_length / seg_len)), 1, _points.size() - 1)
		_prev_points[k_above] = _points[k_above] - release_vel * dt
		if k_above - 1 >= 1:
			_prev_points[k_above - 1] = _points[k_above - 1] - release_vel * (0.60 * dt)
		if k_above + 1 < _points.size():
			_prev_points[k_above + 1] = _points[k_above + 1] - release_vel * (0.75 * dt)
	_is_held_active = false
	_attached_segment = -1
	_grab_arc_length = 0.0
	_attached_end_id = &""
	_active_rope = null
	_grab_blend = 1.0
	_has_last_holder_pos = false
	_last_holder_body = null
	_last_holder_velocity = Vector2.ZERO


func _sync_rope_handle_and_colliders() -> void:
	if _rope_handle == null or not is_instance_valid(_rope_handle) or _points.size() < 2:
		return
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


func _get_other_rope_endpoint_body(rope: Node) -> Node2D:
	if rope == null or not is_instance_valid(rope):
		return null
	var start_b := rope.get("start_body") as Node2D
	var end_b := rope.get("end_body") as Node2D
	if start_b == _rope_handle:
		return end_b
	if end_b == _rope_handle:
		return start_b
	return null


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
	var other_body := _get_other_rope_endpoint_body(rope)
	if other_body != _last_holder_body:
		_last_holder_body = other_body
		_has_last_holder_pos = false
		if _is_held_active and _points.size() >= 2:
			_grab_start_world = _sample_chain_at_arc_length(_grab_arc_length)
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
	var harmonic := 0.38 * sin(wind_clock * 2.43 + phase * 1.7 + frac * 1.5)
	var height_weight := 0.25 + 0.75 * frac
	var ambient := (primary + harmonic) * gust_envelope * 44.0 * base * height_weight
	var attach_gust := (
		_gust_energy * _gust_direction * 90.0 * height_weight
		* sin(wind_clock * 8.0 + frac * 2.0)
	)
	return ambient + attach_gust


func _sync_visuals(wind_clock: float, phase: float) -> void:
	if _points.size() < 2:
		return

	# Subtle creaking shiver & warning tint flash when a rotten vine is about to snap.
	var creak_offset := Vector2.ZERO
	var warning_tint := tint_color
	if _rotten_state == RottenState.CREAKING:
		var urgency := clampf(1.0 - _rotten_timer / maxf(rotten_snap_seconds, 0.08), 0.0, 1.0)
		var amp := lerpf(0.8, 2.4, urgency)
		creak_offset = Vector2(sin(_elapsed_time * 62.0) * amp, cos(_elapsed_time * 49.0) * amp * 0.35)
		var flash := 0.5 + 0.5 * sin(_elapsed_time * (14.0 + urgency * 24.0))
		warning_tint = tint_color.lerp(Color(1.0, 0.62, 0.44, 1.0), urgency * 0.55 * flash)
	if _vine_line != null:
		_vine_line.default_color = warning_tint

	var count := _points.size()
	var local_points := PackedVector2Array()
	if _is_held_active:
		var seg_len := get_segment_length()
		var k_above := clampi(int(floor(_grab_arc_length / seg_len)), 0, count - 1)
		var d_above := maxf(_grab_arc_length - float(k_above) * seg_len, 0.0)
		var k_below := k_above + 1
		var d_below := maxf(seg_len - d_above, 0.0)
		var insert_hand := d_above > 0.5 and (k_below >= count or d_below > 0.5)
		local_points.resize(count + (1 if insert_hand else 0))
		var write_idx := 0
		for i in range(k_above + 1):
			local_points[write_idx] = to_local(_points[i]) + (creak_offset if i > 0 else Vector2.ZERO)
			write_idx += 1
		if insert_hand:
			local_points[write_idx] = to_local(_grab_hand_world) + creak_offset
			write_idx += 1
		for i in range(k_below, count):
			local_points[write_idx] = to_local(_points[i]) + creak_offset
			write_idx += 1
	else:
		local_points.resize(count)
		for i in range(count):
			var jitter := creak_offset if (i > 0 and _rotten_state == RottenState.CREAKING) else Vector2.ZERO
			local_points[i] = to_local(_points[i]) + jitter

	if _outline_line != null:
		_outline_line.points = local_points
	if _vine_line != null:
		_vine_line.points = local_points

	var last_idx := count - 1
	var flutter_scale := 0.4 + 0.45 * clampf(wind_strength, 0.0, 2.5) + _gust_energy * 0.65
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
			* float(entry.get("flutter_amp", 0.09))
			* flutter_scale
		)
		sprite.position = to_local(_points[seg_idx]) + creak_offset
		sprite.rotation = base_angle + flutter
		sprite.modulate = Color(warning_tint.r, warning_tint.g, warning_tint.b, sprite.modulate.a)

	if _tip_visual != null and is_instance_valid(_tip_visual):
		var tip_tangent := _points[last_idx] - _points[maxi(last_idx - 1, 0)]
		var tip_angle := (
			tip_tangent.angle()
			if tip_tangent.length_squared() > 0.0001
			else PI * 0.5
		)
		var tip_flutter := (
			sin(wind_clock * 3.1 + phase + 2.3) * 0.10 * flutter_scale
		)
		_tip_visual.position = to_local(_points[last_idx]) + creak_offset
		_tip_visual.rotation = tip_angle + tip_flutter
		_tip_visual.modulate = Color(warning_tint.r, warning_tint.g, warning_tint.b, _tip_visual.modulate.a)


# Style Palettes & Procedural Pixel-Art Texture Builders ---------------------

func _get_style_palette() -> Dictionary:
	match vine_style:
		VineStyle.ROTTEN_DRY:
			return {
				"O": Color(0.137, 0.102, 0.078, 1.0),
				"D": Color(0.278, 0.208, 0.141, 1.0),
				"M": Color(0.420, 0.337, 0.212, 1.0),
				"L": Color(0.588, 0.494, 0.302, 1.0),
				"H": Color(0.729, 0.643, 0.408, 1.0),
				"F": Color(0.520, 0.360, 0.200, 1.0),
				"f": Color(0.760, 0.610, 0.360, 1.0),
			}
		VineStyle.BLOOMING_HIBISCUS:
			return {
				"O": Color(0.067, 0.169, 0.125, 1.0),
				"D": Color(0.122, 0.341, 0.220, 1.0),
				"M": Color(0.227, 0.522, 0.294, 1.0),
				"L": Color(0.408, 0.710, 0.365, 1.0),
				"H": Color(0.651, 0.871, 0.467, 1.0),
				"F": Color(0.902, 0.224, 0.337, 1.0),
				"f": Color(1.000, 0.820, 0.322, 1.0),
			}
		VineStyle.ORCHID_VIOLET:
			return {
				"O": Color(0.102, 0.086, 0.180, 1.0),
				"D": Color(0.176, 0.247, 0.290, 1.0),
				"M": Color(0.239, 0.439, 0.400, 1.0),
				"L": Color(0.408, 0.659, 0.545, 1.0),
				"H": Color(0.647, 0.847, 0.737, 1.0),
				"F": Color(0.851, 0.275, 0.722, 1.0),
				"f": Color(0.961, 0.678, 1.000, 1.0),
			}
		VineStyle.SUNBURST_GOLDEN:
			return {
				"O": Color(0.169, 0.110, 0.063, 1.0),
				"D": Color(0.329, 0.294, 0.118, 1.0),
				"M": Color(0.541, 0.549, 0.157, 1.0),
				"L": Color(0.788, 0.659, 0.204, 1.0),
				"H": Color(0.953, 0.855, 0.361, 1.0),
				"F": Color(0.941, 0.424, 0.141, 1.0),
				"f": Color(1.000, 0.878, 0.400, 1.0),
			}
		_:
			return {
				"O": Color(0.086, 0.161, 0.078, 1.0),
				"D": Color(0.145, 0.294, 0.118, 1.0),
				"M": Color(0.235, 0.459, 0.157, 1.0),
				"L": Color(0.388, 0.639, 0.204, 1.0),
				"H": Color(0.588, 0.812, 0.294, 1.0),
				"F": Color(0.388, 0.639, 0.204, 1.0),
				"f": Color(0.588, 0.812, 0.294, 1.0),
			}


func _build_procedural_textures() -> void:
	var pal := _get_style_palette()
	var is_rotten := vine_style == VineStyle.ROTTEN_DRY
	var is_floral := (
		vine_style == VineStyle.BLOOMING_HIBISCUS
		or vine_style == VineStyle.ORCHID_VIOLET
		or vine_style == VineStyle.SUNBURST_GOLDEN
	)

	_stem_texture = _make_pixel_texture(
		ROTTEN_STEM_PATTERN if is_rotten else STEM_PATTERN,
		pal,
		use_normal_map,
		true
	)

	if is_rotten:
		_leaf_textures = [
			_make_pixel_texture(LEAF_PATTERN_ROTTEN_0, pal, use_normal_map, false),
			_make_pixel_texture(LEAF_PATTERN_ROTTEN_1, pal, use_normal_map, false),
		]
	elif is_floral:
		_leaf_textures = [
			_make_pixel_texture(LEAF_PATTERN_BLOSSOM, pal, use_normal_map, false),
			_make_pixel_texture(LEAF_PATTERN_PETAL_TWIN, pal, use_normal_map, false),
			_make_pixel_texture(LEAF_PATTERN_LANCE, pal, use_normal_map, false),
		]
	else:
		_leaf_textures = [
			_make_pixel_texture(LEAF_PATTERN_BROAD, pal, use_normal_map, false),
			_make_pixel_texture(LEAF_PATTERN_TWIN, pal, use_normal_map, false),
			_make_pixel_texture(LEAF_PATTERN_LANCE, pal, use_normal_map, false),
		]

	_anchor_texture = _make_pixel_texture(
		ANCHOR_KNOT_PATTERN,
		pal,
		use_normal_map,
		false
	)
	var tip_pat := (
		TIP_ROTTEN_PATTERN
		if is_rotten
		else (TIP_BLOSSOM_PATTERN if is_floral else TIP_LEAF_PATTERN)
	)
	_tip_texture = _make_pixel_texture(
		tip_pat,
		pal,
		use_normal_map,
		false
	)


func _make_pixel_texture(
	pattern: PackedStringArray,
	palette: Dictionary,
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
			diffuse_img.set_pixel(x, y, _palette_color_for_char(ch, palette))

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
				if ch == "H" or ch == "L" or ch == "F" or ch == "f":
					ny -= 0.18
			var nz := sqrt(maxf(1.0 - nx * nx - ny * ny, 0.12))
			var n := Vector3(nx, ny, nz).normalized()
			normal_img.set_pixel(
				x,
				y,
				Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0)
			)
	return normal_img


static func _palette_color_for_char(ch: String, palette: Dictionary) -> Color:
	if palette.has(ch):
		return palette[ch]
	match ch:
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
