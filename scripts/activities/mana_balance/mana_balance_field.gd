class_name ManaBalanceField
extends Node2D

## Custom-drawn Arcane Astrolabe Basin for Mana Balance:
## - Chalk-and-gold sacred geometry & rotating calibration rings
## - Distinct Sweet-Spot Sanctum (with integrated radial concentration halo),
##   amber Drift Band, and crimson Collapse Perimeter
## - Ambient aether wind streams, orbiting compass pointer, and pre-shift
##   golden telegraph beacon + anticipation arc
## - Silky orb comet trail, harmonic/crackling tether, orbiting resonance sparks,
##   and headless-safe CPU particle wisps, shockwaves, and floating callouts.

const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")

const COMPASS_DIRECTIONS: Array[Vector2] = [
	Vector2.UP,
	Vector2(0.70710678, -0.70710678),
	Vector2.RIGHT,
	Vector2(0.70710678, 0.70710678),
	Vector2.DOWN,
	Vector2(-0.70710678, 0.70710678),
	Vector2.LEFT,
	Vector2(-0.70710678, -0.70710678),
]

const COLOR_CHALK_GOLD := Color(0.84, 0.73, 0.48, 1.0)
const COLOR_HARMONY_CYAN := Color(0.24, 0.88, 0.94, 1.0)
const COLOR_HARMONY_GOLD := Color(0.98, 0.87, 0.50, 1.0)
const COLOR_AWAKENING_TEAL := Color(0.36, 0.98, 0.88, 1.0)
const COLOR_WARNING_AMBER := Color(0.96, 0.67, 0.22, 1.0)
const COLOR_FAILURE_CRIMSON := Color(0.96, 0.28, 0.36, 1.0)

const MAX_TRAIL_POINTS: int = 13
const MAX_PARTICLES: int = 64
const WIND_STREAK_COUNT: int = 16

var arena_size: Vector2 = Vector2(300.0, 210.0)
var perfect_radius: float = 25.0
var warning_radius: float = 54.0

var orb_position: Vector2 = Vector2.ZERO
var orb_velocity: Vector2 = Vector2.ZERO
var zone_name: StringName = &"perfect"
var concentration_ratio: float = 0.0
var multiplier: float = 1.0
var max_multiplier: float = 3.0
var applied_direction: Vector2 = Vector2.RIGHT
var target_direction: Vector2 = Vector2.RIGHT
var next_direction: Vector2 = Vector2.RIGHT
var telegraph_ratio: float = 0.0
var force_intensity_ratio: float = 0.0
var harmony_level: float = 0.0
var stress_level: float = 0.0
var awakening_pending: bool = false
var awakening_seal_broken: bool = false
var awakening_flourish: float = 0.0
var stabilization_flash: float = 0.0
var resetting: bool = false

var _time: float = 0.0
var _sigil_angle: float = 0.0
var _outer_ring_angle: float = 0.0
var _ripple_phase: float = 0.0
var _spark_spawn_accum: float = 0.0
var _wisp_spawn_accum: float = 0.0
var _gust_wave_progress: float = 1.0
var _gust_wave_dir: Vector2 = Vector2.RIGHT

var _trail_points: Array[Vector2] = []
var _wind_streaks: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []
var _fx_rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fx_rng.seed = 40729
	_init_wind_streaks()


func configure_geometry(
	new_arena_size: Vector2,
	new_perfect_radius: float,
	new_warning_radius: float
) -> void:
	arena_size = new_arena_size
	perfect_radius = new_perfect_radius
	warning_radius = new_warning_radius
	_init_wind_streaks()
	queue_redraw()


func reset_effects(initial_orb_pos: Vector2 = Vector2.ZERO) -> void:
	_trail_points.clear()
	_trail_points.append(initial_orb_pos)
	_particles.clear()
	_shockwaves.clear()
	_callouts.clear()
	_gust_wave_progress = 1.0
	_spark_spawn_accum = 0.0
	_wisp_spawn_accum = 0.0
	orb_position = initial_orb_pos
	orb_velocity = Vector2.ZERO
	queue_redraw()


func trigger_shift_wave(new_dir: Vector2) -> void:
	_gust_wave_dir = new_dir.normalized() if not new_dir.is_zero_approx() else Vector2.RIGHT
	_gust_wave_progress = 0.0
	# Spawn a crisp burst of wind-gold motes along the compass rim where the new gust originates.
	var ring_radius := _get_compass_ring_radius()
	var origin := -_gust_wave_dir * ring_radius
	for _i in 7:
		var spread := _fx_rng.randf_range(-0.45, 0.45)
		var vel := _gust_wave_dir.rotated(spread) * _fx_rng.randf_range(55.0, 115.0)
		_spawn_particle(
			origin + Vector2(_fx_rng.randf_range(-8.0, 8.0), _fx_rng.randf_range(-8.0, 8.0)),
			vel,
			COLOR_HARMONY_GOLD,
			_fx_rng.randf_range(1.6, 2.8),
			_fx_rng.randf_range(0.28, 0.48),
			&"diamond"
		)


func trigger_stabilization_burst(
	awarded_score: int,
	awarded_multiplier: float,
	is_awakening: bool
) -> void:
	if is_awakening:
		awakening_seal_broken = true
		_shockwaves.append({
			"radius": perfect_radius * 0.45,
			"max_radius": minf(arena_size.x, arena_size.y) * 0.62,
			"age": 0.0,
			"duration": 0.85,
			"color": COLOR_AWAKENING_TEAL,
			"width": 3.2,
		})
		_shockwaves.append({
			"radius": perfect_radius * 0.25,
			"max_radius": minf(arena_size.x, arena_size.y) * 0.46,
			"age": 0.0,
			"duration": 0.68,
			"color": COLOR_HARMONY_GOLD,
			"width": 2.2,
		})
		for index in 26:
			var angle := (TAU * float(index) / 26.0) + _fx_rng.randf_range(-0.1, 0.1)
			var speed := _fx_rng.randf_range(48.0, 132.0)
			var col := COLOR_AWAKENING_TEAL if index % 2 == 0 else COLOR_HARMONY_GOLD
			_spawn_particle(
				Vector2.from_angle(angle) * _fx_rng.randf_range(2.0, 10.0),
				Vector2.from_angle(angle) * speed,
				col,
				_fx_rng.randf_range(2.2, 3.8),
				_fx_rng.randf_range(0.55, 0.95),
				&"star"
			)
		_callouts.append({
			"text": "MANA AWAKENED!",
			"pos": Vector2(0.0, -perfect_radius - 16.0),
			"vel": Vector2(0.0, -18.0),
			"age": 0.0,
			"duration": 1.35,
			"color": COLOR_AWAKENING_TEAL.lightened(0.25),
			"size": 13,
		})
		if awarded_score > 0:
			_callouts.append({
				"text": "+%d  x%.1f" % [awarded_score, awarded_multiplier],
				"pos": Vector2(0.0, -perfect_radius - 1.0),
				"vel": Vector2(0.0, -14.0),
				"age": 0.0,
				"duration": 1.05,
				"color": COLOR_HARMONY_GOLD,
				"size": 11,
			})
		return

	_shockwaves.append({
		"radius": perfect_radius * 0.55,
		"max_radius": warning_radius * 1.48,
		"age": 0.0,
		"duration": 0.52,
		"color": COLOR_HARMONY_CYAN,
		"width": 2.6,
	})
	_shockwaves.append({
		"radius": perfect_radius * 0.35,
		"max_radius": warning_radius * 1.08,
		"age": 0.0,
		"duration": 0.42,
		"color": COLOR_HARMONY_GOLD,
		"width": 1.8,
	})
	for index in 18:
		var angle := (TAU * float(index) / 18.0) + _fx_rng.randf_range(-0.12, 0.12)
		var speed := _fx_rng.randf_range(38.0, 96.0)
		var col := COLOR_HARMONY_CYAN if index % 3 != 0 else COLOR_HARMONY_GOLD
		_spawn_particle(
			Vector2.from_angle(angle) * _fx_rng.randf_range(2.0, 8.0),
			Vector2.from_angle(angle) * speed,
			col,
			_fx_rng.randf_range(1.8, 3.2),
			_fx_rng.randf_range(0.38, 0.68),
			&"diamond"
		)
	var label_text := "+%d  x%.1f" % [awarded_score, awarded_multiplier]
	_callouts.append({
		"text": label_text,
		"pos": Vector2(0.0, -perfect_radius - 10.0),
		"vel": Vector2(0.0, -22.0),
		"age": 0.0,
		"duration": 0.85,
		"color": COLOR_HARMONY_GOLD if awarded_multiplier > 1.05 else COLOR_HARMONY_CYAN.lightened(0.25),
		"size": 12,
	})


func update_field_state(state: Dictionary, delta: float) -> void:
	var safe_delta := maxf(delta, 0.0)
	_time += safe_delta

	orb_position = state.get("orb_position", Vector2.ZERO) as Vector2
	orb_velocity = state.get("orb_velocity", Vector2.ZERO) as Vector2
	zone_name = StringName(state.get("zone", &"perfect"))
	concentration_ratio = clampf(float(state.get("concentration_ratio", 0.0)), 0.0, 1.0)
	multiplier = float(state.get("multiplier", 1.0))
	max_multiplier = maxf(float(state.get("max_multiplier", 3.0)), 1.0)
	applied_direction = (state.get("applied_direction", Vector2.RIGHT) as Vector2).normalized()
	target_direction = (state.get("target_direction", applied_direction) as Vector2).normalized()
	next_direction = (state.get("next_direction", target_direction) as Vector2).normalized()
	telegraph_ratio = clampf(float(state.get("telegraph_ratio", 0.0)), 0.0, 1.0)
	force_intensity_ratio = clampf(float(state.get("force_intensity_ratio", 0.0)), 0.0, 1.0)
	harmony_level = clampf(float(state.get("harmony_level", 0.0)), 0.0, 1.0)
	stress_level = clampf(float(state.get("stress_level", 0.0)), 0.0, 1.0)
	awakening_pending = bool(state.get("awakening_pending", false))
	awakening_flourish = clampf(float(state.get("awakening_flourish", 0.0)), 0.0, 1.0)
	stabilization_flash = clampf(float(state.get("stabilization_flash", 0.0)), 0.0, 1.0)
	resetting = bool(state.get("resetting", false))

	# Rotate sacred geometry serenely in Harmony, slower in Warning, jittered in Failure.
	var spin_speed := 0.24 + harmony_level * 0.42 + awakening_flourish * 1.4
	if zone_name == &"warning":
		spin_speed *= 0.45
	elif zone_name == &"failure":
		spin_speed = -0.35 + sin(_time * 28.0) * 0.45
	_sigil_angle = wrapf(_sigil_angle + spin_speed * safe_delta, 0.0, TAU)
	_outer_ring_angle = wrapf(_outer_ring_angle - (0.12 + force_intensity_ratio * 0.16) * safe_delta, 0.0, TAU)
	_ripple_phase = fposmod(_ripple_phase + safe_delta * (0.7 + harmony_level * 0.9), 1.0)

	if _gust_wave_progress < 1.0:
		_gust_wave_progress = minf(1.0, _gust_wave_progress + safe_delta * 2.4)

	_update_trail(safe_delta)
	_update_wind_streaks(safe_delta)
	_update_particles(safe_delta)
	_update_shockwaves(safe_delta)
	_update_callouts(safe_delta)
	queue_redraw()


func _init_wind_streaks() -> void:
	_wind_streaks.clear()
	var half := arena_size * 0.5
	for _i in WIND_STREAK_COUNT:
		_wind_streaks.append({
			"pos": Vector2(
				_fx_rng.randf_range(-half.x, half.x),
				_fx_rng.randf_range(-half.y, half.y)
			),
			"length": _fx_rng.randf_range(12.0, 26.0),
			"speed_mult": _fx_rng.randf_range(0.75, 1.35),
			"alpha": _fx_rng.randf_range(0.14, 0.34),
		})


func _update_trail(delta: float) -> void:
	if resetting:
		if _trail_points.size() > 1:
			_trail_points.pop_back()
		return
	if _trail_points.is_empty():
		_trail_points.append(orb_position)
	elif _trail_points[0].distance_to(orb_position) >= 1.5 or delta >= 0.014:
		_trail_points.push_front(orb_position)
		while _trail_points.size() > MAX_TRAIL_POINTS:
			_trail_points.pop_back()


func _update_wind_streaks(delta: float) -> void:
	var half := arena_size * 0.5
	var base_speed := 32.0 + force_intensity_ratio * 62.0
	for index in _wind_streaks.size():
		var streak: Dictionary = _wind_streaks[index]
		var pos: Vector2 = streak["pos"]
		pos += applied_direction * base_speed * float(streak["speed_mult"]) * delta
		if pos.x < -half.x - 16.0:
			pos.x = half.x + 14.0
		elif pos.x > half.x + 16.0:
			pos.x = -half.x - 14.0
		if pos.y < -half.y - 16.0:
			pos.y = half.y + 14.0
		elif pos.y > half.y + 16.0:
			pos.y = -half.y - 14.0
		streak["pos"] = pos
		_wind_streaks[index] = streak


func _update_particles(delta: float) -> void:
	if not resetting:
		if zone_name == &"perfect":
			_wisp_spawn_accum += delta * (6.0 + harmony_level * 12.0 + (multiplier - 1.0) * 5.0)
			while _wisp_spawn_accum >= 1.0:
				_wisp_spawn_accum -= 1.0
				var angle := _fx_rng.randf_range(0.0, TAU)
				var spawn_pos := orb_position + Vector2.from_angle(angle) * _fx_rng.randf_range(4.0, 12.0)
				var tangent := Vector2(-sin(angle), cos(angle)) * _fx_rng.randf_range(10.0, 22.0)
				var lift := Vector2(0.0, -_fx_rng.randf_range(12.0, 26.0))
				var col := COLOR_AWAKENING_TEAL if awakening_pending else COLOR_HARMONY_CYAN
				if multiplier >= 2.0 and _fx_rng.randf() < 0.35:
					col = COLOR_HARMONY_GOLD
				_spawn_particle(
					spawn_pos,
					tangent + lift,
					col,
					_fx_rng.randf_range(1.4, 2.5),
					_fx_rng.randf_range(0.35, 0.65),
					&"diamond"
				)
		else:
			var rate := 8.0 if zone_name == &"warning" else 18.0
			_spark_spawn_accum += delta * rate
			while _spark_spawn_accum >= 1.0:
				_spark_spawn_accum -= 1.0
				var angle := _fx_rng.randf_range(0.0, TAU)
				var speed := _fx_rng.randf_range(28.0, 74.0)
				var col := COLOR_WARNING_AMBER if zone_name == &"warning" else COLOR_FAILURE_CRIMSON
				if _fx_rng.randf() < 0.3:
					col = COLOR_HARMONY_GOLD
				_spawn_particle(
					orb_position + Vector2.from_angle(angle) * 5.0,
					Vector2.from_angle(angle) * speed,
					col,
					_fx_rng.randf_range(1.4, 2.6),
					_fx_rng.randf_range(0.18, 0.38),
					&"spark"
				)

	for index in range(_particles.size() - 1, -1, -1):
		var particle: Dictionary = _particles[index]
		var age := float(particle["age"]) + delta
		if age >= float(particle["lifetime"]):
			_particles.remove_at(index)
			continue
		var vel: Vector2 = particle["vel"]
		vel *= exp(-2.2 * delta)
		particle["pos"] = (particle["pos"] as Vector2) + vel * delta
		particle["vel"] = vel
		particle["age"] = age
		_particles[index] = particle


func _update_shockwaves(delta: float) -> void:
	for index in range(_shockwaves.size() - 1, -1, -1):
		var wave: Dictionary = _shockwaves[index]
		var age := float(wave["age"]) + delta
		if age >= float(wave["duration"]):
			_shockwaves.remove_at(index)
			continue
		wave["age"] = age
		_shockwaves[index] = wave


func _update_callouts(delta: float) -> void:
	for index in range(_callouts.size() - 1, -1, -1):
		var callout: Dictionary = _callouts[index]
		var age := float(callout["age"]) + delta
		if age >= float(callout["duration"]):
			_callouts.remove_at(index)
			continue
		callout["age"] = age
		callout["pos"] = (callout["pos"] as Vector2) + (callout["vel"] as Vector2) * delta
		_callouts[index] = callout


func _spawn_particle(
	pos: Vector2,
	vel: Vector2,
	color: Color,
	radius: float,
	lifetime: float,
	shape: StringName
) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.pop_front()
	_particles.append({
		"pos": pos,
		"vel": vel,
		"color": color,
		"radius": radius,
		"age": 0.0,
		"lifetime": maxf(lifetime, 0.05),
		"shape": shape,
	})


func _draw() -> void:
	_draw_wind_streaks()
	_draw_sacred_geometry()
	_draw_zones()
	_draw_compass_and_telegraph()
	_draw_gust_wave()
	_draw_tether_and_trail()
	_draw_living_orb()
	_draw_particles()
	_draw_shockwaves()
	_draw_callouts()


func _draw_wind_streaks() -> void:
	var half := arena_size * 0.5
	var wind_color := COLOR_CHALK_GOLD.lerp(COLOR_WARNING_AMBER, force_intensity_ratio * 0.55)
	if telegraph_ratio > 0.01:
		wind_color = wind_color.lerp(COLOR_HARMONY_GOLD, telegraph_ratio * 0.4)
	for streak in _wind_streaks:
		var pos: Vector2 = streak["pos"]
		var edge_x := 1.0 - clampf((absf(pos.x) - (half.x - 24.0)) / 24.0, 0.0, 1.0)
		var edge_y := 1.0 - clampf((absf(pos.y) - (half.y - 20.0)) / 20.0, 0.0, 1.0)
		var fade := edge_x * edge_y
		if fade <= 0.02:
			continue
		var seg_len := float(streak["length"]) * (0.75 + force_intensity_ratio * 0.55)
		var p_start := pos - applied_direction * (seg_len * 0.5)
		var p_end := pos + applied_direction * (seg_len * 0.5)
		var alpha := float(streak["alpha"]) * fade * (0.65 + force_intensity_ratio * 0.55)
		draw_line(p_start, p_end, Color(wind_color.r, wind_color.g, wind_color.b, alpha), 1.2, true)
		draw_circle(p_end, 1.2, Color(wind_color.r, wind_color.g, wind_color.b, alpha * 1.35))


func _draw_sacred_geometry() -> void:
	var compass_r := _get_compass_ring_radius()
	var chalk_alpha := 0.16 + harmony_level * 0.14
	var chalk_col := Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, chalk_alpha)
	if zone_name == &"failure":
		chalk_col = chalk_col.lerp(Color(COLOR_FAILURE_CRIMSON.r, COLOR_FAILURE_CRIMSON.g, COLOR_FAILURE_CRIMSON.b, 0.28), 0.55)

	# Hairline crosshairs clipped inside compass ring.
	draw_line(Vector2(-compass_r, 0.0), Vector2(compass_r, 0.0), Color(chalk_col.r, chalk_col.g, chalk_col.b, chalk_alpha * 0.65), 1.0)
	draw_line(Vector2(0.0, -compass_r), Vector2(0.0, compass_r), Color(chalk_col.r, chalk_col.g, chalk_col.b, chalk_alpha * 0.65), 1.0)

	# Subtle rotating inscribed square pair (8-point astrolabe octagram).
	var oct_r := warning_radius * 0.96
	_draw_regular_polygon_outline(oct_r, 4, _sigil_angle, Color(chalk_col.r, chalk_col.g, chalk_col.b, chalk_alpha * 0.85), 1.0)
	_draw_regular_polygon_outline(oct_r, 4, _sigil_angle + PI * 0.25, Color(chalk_col.r, chalk_col.g, chalk_col.b, chalk_alpha * 0.65), 1.0)

	# Outer astrolabe calibration ring + 24 fine engraved degree ticks.
	draw_arc(Vector2.ZERO, compass_r, 0.0, TAU, 56, Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, 0.24), 1.2, true)
	draw_arc(Vector2.ZERO, compass_r + 4.0, 0.0, TAU, 56, Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, 0.11), 1.0, true)
	for tick_index in 24:
		var angle := _outer_ring_angle + TAU * float(tick_index) / 24.0
		var dir := Vector2.from_angle(angle)
		var major := tick_index % 3 == 0
		var inner_r := compass_r - (4.5 if major else 2.2)
		var outer_r := compass_r + (2.5 if major else 1.0)
		draw_line(dir * inner_r, dir * outer_r, Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, 0.28 if major else 0.14), 1.0)


func _draw_zones() -> void:
	var half := arena_size * 0.5

	# 1. Critical overload perimeter feedback when orb strays outside warning_radius.
	if zone_name == &"failure" or stress_level > 0.05:
		var danger_alpha := clampf(stress_level * 0.42 + (0.18 if zone_name == &"failure" else 0.0), 0.0, 0.55)
		var danger_pulse := 0.72 + 0.28 * sin(_time * 12.0)
		var perimeter := Rect2(-half, arena_size)
		draw_rect(perimeter.grow(-1.0), Color(COLOR_FAILURE_CRIMSON.r, COLOR_FAILURE_CRIMSON.g, COLOR_FAILURE_CRIMSON.b, danger_alpha * danger_pulse), false, 2.5)
		_draw_danger_corner_chevrons(half, danger_alpha * danger_pulse)

	# 2. Warning drift containment band (amber-ochre translucent ring + rotating dashed rim).
	var warn_fill_alpha := 0.10 + (0.12 if zone_name == &"warning" else 0.0)
	var warn_tint := COLOR_WARNING_AMBER if zone_name == &"warning" else Color(0.24, 0.44, 0.64, 1.0)
	if zone_name == &"failure":
		warn_tint = COLOR_FAILURE_CRIMSON
	draw_circle(Vector2.ZERO, warning_radius, Color(warn_tint.r, warn_tint.g, warn_tint.b, warn_fill_alpha))

	var dash_count := 16
	var dash_arc := TAU / float(dash_count)
	var warn_rim_color := COLOR_WARNING_AMBER if zone_name == &"warning" else (COLOR_FAILURE_CRIMSON if zone_name == &"failure" else Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, 0.45))
	var warn_rim_alpha := 0.78 if zone_name != &"perfect" else 0.34
	for dash_idx in dash_count:
		var a0 := _outer_ring_angle * 0.6 + float(dash_idx) * dash_arc
		var a1 := a0 + dash_arc * 0.55
		draw_arc(
			Vector2.ZERO,
			warning_radius,
			a0,
			a1,
			6,
			Color(warn_rim_color.r, warn_rim_color.g, warn_rim_color.b, warn_rim_alpha),
			1.6 if zone_name != &"perfect" else 1.2,
			true
		)

	# 3. Sweet-spot Harmonic Sanctum (<= perfect_radius): glowing cerulean-aqua sanctuary.
	var tier_t := clampf((multiplier - 1.0) / maxf(max_multiplier - 1.0, 0.5), 0.0, 1.0)
	var sanctum_base := COLOR_AWAKENING_TEAL if (awakening_pending or awakening_flourish > 0.05) else COLOR_HARMONY_CYAN
	var sanctum_color := sanctum_base.lerp(COLOR_HARMONY_GOLD, tier_t * 0.38 + stabilization_flash * 0.55)
	var breath := 1.0 + 0.04 * sin(_time * (3.2 + harmony_level * 3.5))
	var active_perfect := zone_name == &"perfect"

	# Layered soft inner glow.
	draw_circle(Vector2.ZERO, perfect_radius * 1.18 * breath, Color(sanctum_color.r, sanctum_color.g, sanctum_color.b, 0.08 + harmony_level * 0.12))
	draw_circle(Vector2.ZERO, perfect_radius, Color(sanctum_color.r, sanctum_color.g, sanctum_color.b, 0.16 + harmony_level * 0.18 + stabilization_flash * 0.28))
	draw_circle(Vector2.ZERO, perfect_radius * 0.56, Color(sanctum_color.r, sanctum_color.g, sanctum_color.b, 0.14 + concentration_ratio * 0.22))

	# Expanding harmonic pulse ripple while holding balance inside the sanctum.
	if active_perfect and not resetting:
		var ripple_r := lerpf(4.0, perfect_radius * 1.28, _ripple_phase)
		var ripple_a := (1.0 - _ripple_phase) * (0.28 + harmony_level * 0.32)
		draw_arc(Vector2.ZERO, ripple_r, 0.0, TAU, 32, Color(sanctum_color.r, sanctum_color.g, sanctum_color.b, ripple_a), 1.4, true)

	# Double sanctum border ring.
	var rim_alpha := 0.88 if active_perfect else 0.42
	draw_arc(Vector2.ZERO, perfect_radius, 0.0, TAU, 44, Color(sanctum_color.r, sanctum_color.g, sanctum_color.b, rim_alpha), 1.6, true)
	draw_arc(Vector2.ZERO, perfect_radius - 3.0, 0.0, TAU, 36, Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, rim_alpha * 0.45), 1.0, true)

	# Integrated Diegetic Concentration Arc hugging the sanctum perimeter so eyes never leave the orb!
	if concentration_ratio > 0.005:
		var arc_r := perfect_radius + 3.0
		var arc_col := sanctum_color.lerp(COLOR_HARMONY_GOLD, clampf(concentration_ratio * 0.75, 0.0, 0.75))
		var start_angle := -PI * 0.5
		var end_angle := start_angle + TAU * concentration_ratio
		draw_arc(Vector2.ZERO, arc_r, start_angle, end_angle, 40, Color(arc_col.r, arc_col.g, arc_col.b, 0.32), 4.5, true)
		draw_arc(Vector2.ZERO, arc_r, start_angle, end_angle, 40, arc_col.lightened(0.2), 2.2, true)
		var tip := Vector2.from_angle(end_angle) * arc_r
		draw_circle(tip, 3.6, Color(arc_col.r, arc_col.g, arc_col.b, 0.45))
		draw_circle(tip, 2.0, Color(0.98, 1.0, 0.96, 0.98))

	# Center focal crystal (or antique golden Awakening Seal filigree on first-time awakening lesson!).
	if awakening_pending and not awakening_seal_broken:
		var seal_pulse := 0.72 + 0.28 * sin(_time * 4.5)
		var seal_col := COLOR_HARMONY_GOLD.lerp(COLOR_AWAKENING_TEAL, concentration_ratio * 0.6)
		_draw_regular_polygon_outline(9.5, 6, _sigil_angle * 0.5, Color(seal_col.r, seal_col.g, seal_col.b, 0.65 * seal_pulse), 1.2)
		_draw_diamond(Vector2.ZERO, 4.5, Color(seal_col.r, seal_col.g, seal_col.b, 0.85))
		draw_circle(Vector2.ZERO, 2.0, Color(1.0, 0.98, 0.88, 0.95))
	else:
		_draw_diamond(Vector2.ZERO, 5.0, Color(sanctum_color.r, sanctum_color.g, sanctum_color.b, 0.45))
		_draw_diamond(Vector2.ZERO, 3.0, Color(0.94, 1.0, 1.0, 0.95))


func _draw_compass_and_telegraph() -> void:
	var compass_r := _get_compass_ring_radius()
	var active_idx := _nearest_compass_index(target_direction)
	var next_idx := _nearest_compass_index(next_direction)

	# 8 cardinal/intercardinal astrolabe brass pips around the ring.
	for idx in COMPASS_DIRECTIONS.size():
		var dir := COMPASS_DIRECTIONS[idx]
		var pip_pos := dir * compass_r
		var is_active := idx == active_idx
		var is_next := telegraph_ratio > 0.01 and idx == next_idx
		var pip_r := 3.2 if (is_active or is_next) else 2.0
		var pip_col := Color(COLOR_CHALK_GOLD.r, COLOR_CHALK_GOLD.g, COLOR_CHALK_GOLD.b, 0.35)
		if is_active:
			pip_col = COLOR_WARNING_AMBER.lightened(0.15)
		if is_next:
			var pulse := 0.5 + 0.5 * sin(_time * 16.0)
			pip_col = COLOR_HARMONY_GOLD.lerp(Color.WHITE, pulse * 0.45)
		_draw_diamond(pip_pos, pip_r, pip_col)

	# Active Current Orbiting Brass Pointer + Directional Push Chevrons.
	var pointer_angle := applied_direction.angle()
	var pointer_base := applied_direction * (compass_r - 1.0)
	var pointer_tip := applied_direction * (compass_r + 11.0)
	var perp := Vector2(-applied_direction.y, applied_direction.x)
	var pointer_col := COLOR_WARNING_AMBER.lerp(COLOR_HARMONY_GOLD, 0.35)
	draw_colored_polygon(
		PackedVector2Array([
			pointer_tip,
			pointer_base + perp * 6.0,
			applied_direction * (compass_r + 2.5),
			pointer_base - perp * 6.0,
		]),
		pointer_col
	)
	draw_polyline(
		PackedVector2Array([
			pointer_base + perp * 6.0,
			pointer_tip,
			pointer_base - perp * 6.0,
		]),
		Color(1.0, 0.95, 0.78, 0.92),
		1.2,
		true
	)

	# 3 subtle animated flow chevrons gliding outward along applied_direction to make push force effortless to read.
	var flow_phase := fposmod(_time * (1.1 + force_intensity_ratio * 1.1), 1.0)
	for step in 3:
		var u := fposmod(flow_phase + float(step) / 3.0, 1.0)
		var chevron_dist := lerpf(perfect_radius + 7.0, compass_r - 6.0, u)
		var chevron_alpha := sin(u * PI) * (0.28 + force_intensity_ratio * 0.38)
		_draw_chevron(
			applied_direction * chevron_dist,
			pointer_angle,
			5.2,
			Color(pointer_col.r, pointer_col.g, pointer_col.b, chevron_alpha),
			1.5
		)

	# PRE-SHIFT TELEGRAPH BEACON: clearly warns the player before the current shifts!
	if telegraph_ratio > 0.01 and not resetting:
		var next_angle := next_direction.angle()
		var pulse := 0.55 + 0.45 * sin(_time * 18.0)
		var tele_col := COLOR_HARMONY_GOLD.lerp(Color(1.0, 0.97, 0.82, 1.0), pulse * 0.45)

		# Sweeping anticipation arc around the upcoming compass node (shrinks inward as shift nears!).
		var half_span := lerpf(0.42, 0.08, telegraph_ratio)
		draw_arc(
			Vector2.ZERO,
			compass_r + 4.5,
			next_angle - half_span,
			next_angle + half_span,
			16,
			Color(tele_col.r, tele_col.g, tele_col.b, 0.45 + telegraph_ratio * 0.5),
			2.4,
			true
		)

		# Pulsing ghost chevron beacon on the compass rim at next_direction.
		var beacon_dist := compass_r + 7.0 + (1.0 - telegraph_ratio) * 6.0
		_draw_chevron(
			next_direction * beacon_dist,
			next_angle,
			7.5,
			Color(tele_col.r, tele_col.g, tele_col.b, 0.45 + telegraph_ratio * 0.55),
			2.0
		)
		_draw_chevron(
			next_direction * (compass_r - 9.0),
			next_angle,
			5.5,
			Color(tele_col.r, tele_col.g, tele_col.b, 0.25 + telegraph_ratio * 0.45),
			1.5
		)

		# Delicate dotted guide ray pointing from center toward upcoming current shift.
		var guide_steps := 4
		for step_idx in guide_steps:
			var t := float(step_idx + 1) / float(guide_steps + 1)
			var dot_pos := next_direction * lerpf(perfect_radius + 4.0, compass_r - 8.0, t)
			draw_circle(
				dot_pos,
				1.3 + telegraph_ratio * 0.7,
				Color(tele_col.r, tele_col.g, tele_col.b, (0.2 + telegraph_ratio * 0.45) * pulse)
			)


func _draw_gust_wave() -> void:
	if _gust_wave_progress >= 1.0:
		return
	var compass_r := _get_compass_ring_radius()
	var alpha := (1.0 - _gust_wave_progress) * 0.55
	var center_offset := _gust_wave_dir * lerpf(-compass_r * 0.65, compass_r * 0.85, _gust_wave_progress)
	var wave_angle := _gust_wave_dir.angle()
	draw_arc(
		center_offset - _gust_wave_dir * 26.0,
		34.0 + _gust_wave_progress * 18.0,
		wave_angle - 0.65,
		wave_angle + 0.65,
		16,
		Color(COLOR_HARMONY_GOLD.r, COLOR_HARMONY_GOLD.g, COLOR_HARMONY_GOLD.b, alpha),
		2.0,
		true
	)


func _draw_tether_and_trail() -> void:
	var dist := orb_position.length()
	var orb_col := _get_orb_tint()

	# Center-to-orb harmonic tether or crackling overload filament.
	if dist > 4.0 and not resetting:
		if zone_name == &"perfect":
			draw_line(
				Vector2.ZERO,
				orb_position,
				Color(orb_col.r, orb_col.g, orb_col.b, 0.26 + harmony_level * 0.24),
				1.4,
				true
			)
		elif zone_name == &"warning":
			_draw_crackling_tether(Vector2.ZERO, orb_position, COLOR_WARNING_AMBER, 2.2, 5)
		else:
			_draw_crackling_tether(Vector2.ZERO, orb_position, COLOR_FAILURE_CRIMSON, 4.8, 7)

	# Silky tapered comet ribbon behind the orb.
	if _trail_points.size() >= 2:
		for index in _trail_points.size() - 1:
			var t := 1.0 - float(index) / float(_trail_points.size() - 1)
			var width := lerpf(1.0, 6.2, t * t)
			var alpha := t * t * (0.34 if zone_name == &"perfect" else 0.42)
			draw_line(
				_trail_points[index],
				_trail_points[index + 1],
				Color(orb_col.r, orb_col.g, orb_col.b, alpha),
				width,
				true
			)


func _draw_crackling_tether(
	from_pos: Vector2,
	to_pos: Vector2,
	color: Color,
	amplitude: float,
	segments: int
) -> void:
	var diff := to_pos - from_pos
	var length := diff.length()
	if length <= 1.0:
		return
	var perp := Vector2(-diff.y, diff.x) / length
	var pts := PackedVector2Array()
	pts.append(from_pos)
	for step in range(1, segments):
		var u := float(step) / float(segments)
		var jitter := sin(_time * 42.0 + float(step) * 2.9) * amplitude * sin(u * PI)
		pts.append(from_pos.lerp(to_pos, u) + perp * jitter)
	pts.append(to_pos)
	draw_polyline(pts, Color(color.r, color.g, color.b, 0.35), 3.4, true)
	draw_polyline(pts, color.lightened(0.2), 1.4, true)


func _draw_living_orb() -> void:
	var orb_col := _get_orb_tint()
	var pulse := 1.0 + 0.08 * sin(_time * (5.5 + harmony_level * 4.0))
	var scale_boost := 1.0 + stabilization_flash * 0.35 + awakening_flourish * 0.45
	var base_r := 8.2 * pulse * scale_boost

	# Soft layered outer corona bloom.
	draw_circle(orb_position, base_r * 2.25, Color(orb_col.r, orb_col.g, orb_col.b, 0.11 + harmony_level * 0.08))
	draw_circle(orb_position, base_r * 1.55, Color(orb_col.r, orb_col.g, orb_col.b, 0.24))

	# Orbiting harmonic rune-sparks (1..4 orbiting motes as streak multiplier rises!).
	var mote_count := clampi(int(floor((multiplier - 1.0) * 2.0)) + 1, 1, 4)
	var orbit_r := base_r + 5.5
	var orbit_speed := 2.4 + (multiplier - 1.0) * 1.6
	for idx in mote_count:
		var angle := _time * orbit_speed + TAU * float(idx) / float(mote_count)
		var mote_pos := orb_position + Vector2.from_angle(angle) * orbit_r
		var mote_col := COLOR_HARMONY_GOLD if multiplier >= 1.5 else orb_col.lightened(0.3)
		_draw_diamond(mote_pos, 2.2, mote_col)

	# Rotating faceted arcane diamond halo around the crystal core.
	_draw_regular_polygon_outline(base_r * 1.15, 4, _time * 1.8, Color(orb_col.r, orb_col.g, orb_col.b, 0.72), 1.1, orb_position)

	# Luminous crystal orb body + white-hot specular heart.
	draw_circle(orb_position, base_r, orb_col)
	draw_circle(orb_position, base_r * 0.66, orb_col.lightened(0.45))
	draw_circle(orb_position + Vector2(-1.8, -2.0), base_r * 0.32, Color(1.0, 1.0, 1.0, 0.96))


func _draw_particles() -> void:
	for particle in _particles:
		var life_t := 1.0 - clampf(float(particle["age"]) / float(particle["lifetime"]), 0.0, 1.0)
		var col: Color = particle["color"]
		var draw_col := Color(col.r, col.g, col.b, life_t * 0.95)
		var pos: Vector2 = particle["pos"]
		var r := float(particle["radius"]) * (0.45 + 0.55 * life_t)
		var shape: StringName = particle["shape"]
		if shape == &"star":
			draw_line(pos - Vector2(r * 1.5, 0.0), pos + Vector2(r * 1.5, 0.0), draw_col, 1.2)
			draw_line(pos - Vector2(0.0, r * 1.5), pos + Vector2(0.0, r * 1.5), draw_col, 1.2)
			_draw_diamond(pos, r * 0.85, Color(1.0, 0.99, 0.92, life_t))
		elif shape == &"spark":
			var vel: Vector2 = particle["vel"]
			var tail := vel.normalized() * minf(vel.length() * 0.08, 6.0) if not vel.is_zero_approx() else Vector2(2.0, 0.0)
			draw_line(pos - tail, pos + tail * 0.4, draw_col, 1.4)
		else:
			_draw_diamond(pos, r, draw_col)


func _draw_shockwaves() -> void:
	for wave in _shockwaves:
		var t := clampf(float(wave["age"]) / float(wave["duration"]), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var radius := lerpf(float(wave["radius"]), float(wave["max_radius"]), eased)
		var col: Color = wave["color"]
		var alpha := (1.0 - t) * 0.88
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(col.r, col.g, col.b, alpha), float(wave["width"]) * (1.0 - t * 0.5), true)


func _draw_callouts() -> void:
	for callout in _callouts:
		var t := clampf(float(callout["age"]) / float(callout["duration"]), 0.0, 1.0)
		var alpha := 1.0 if t < 0.65 else clampf((1.0 - t) / 0.35, 0.0, 1.0)
		var pos: Vector2 = callout["pos"]
		var text: String = callout["text"]
		var col: Color = callout["color"]
		var font_size: int = int(callout["size"])
		var outline_col := Color(0.02, 0.03, 0.05, alpha * 0.96)
		for offset: Vector2 in [
			Vector2(-1.0, 0.0),
			Vector2(1.0, 0.0),
			Vector2(0.0, -1.0),
			Vector2(0.0, 1.0),
		]:
			draw_string(
				PIXEL_FONT,
				Vector2(pos.x - 95.0, pos.y) + offset,
				text,
				HORIZONTAL_ALIGNMENT_CENTER,
				190.0,
				font_size,
				outline_col
			)
		draw_string(
			PIXEL_FONT,
			Vector2(pos.x - 95.0, pos.y),
			text,
			HORIZONTAL_ALIGNMENT_CENTER,
			190.0,
			font_size,
			Color(col.r, col.g, col.b, alpha)
		)


func _draw_danger_corner_chevrons(half: Vector2, alpha: float) -> void:
	var col := Color(COLOR_FAILURE_CRIMSON.r, COLOR_FAILURE_CRIMSON.g, COLOR_FAILURE_CRIMSON.b, alpha)
	var inset := 8.0
	var leg := 12.0
	var corners := [
		[Vector2(-half.x + inset, -half.y + inset), Vector2(1.0, 0.0), Vector2(0.0, 1.0)],
		[Vector2(half.x - inset, -half.y + inset), Vector2(-1.0, 0.0), Vector2(0.0, 1.0)],
		[Vector2(-half.x + inset, half.y - inset), Vector2(1.0, 0.0), Vector2(0.0, -1.0)],
		[Vector2(half.x - inset, half.y - inset), Vector2(-1.0, 0.0), Vector2(0.0, -1.0)],
	]
	for corner in corners:
		var c: Vector2 = corner[0]
		var dx: Vector2 = corner[1]
		var dy: Vector2 = corner[2]
		draw_line(c, c + dx * leg, col, 2.0)
		draw_line(c, c + dy * leg, col, 2.0)


func _draw_chevron(center: Vector2, angle: float, size_len: float, color: Color, width: float) -> void:
	var forward := Vector2.from_angle(angle)
	var back := -forward
	var perp := Vector2(-forward.y, forward.x)
	var tip := center + forward * (size_len * 0.5)
	var left_wing := center + back * (size_len * 0.5) + perp * (size_len * 0.65)
	var right_wing := center + back * (size_len * 0.5) - perp * (size_len * 0.65)
	draw_polyline(PackedVector2Array([left_wing, tip, right_wing]), color, width, true)


func _draw_regular_polygon_outline(
	radius: float,
	sides: int,
	rotation_offset: float,
	color: Color,
	width: float,
	center: Vector2 = Vector2.ZERO
) -> void:
	var pts := PackedVector2Array()
	for i in sides + 1:
		var angle := rotation_offset + TAU * float(i % sides) / float(sides)
		pts.append(center + Vector2.from_angle(angle) * radius)
	draw_polyline(pts, color, width, true)


func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array([
			center + Vector2(0.0, -radius),
			center + Vector2(radius, 0.0),
			center + Vector2(0.0, radius),
			center + Vector2(-radius, 0.0),
		]),
		color
	)


func _get_compass_ring_radius() -> float:
	var min_half := minf(arena_size.x, arena_size.y) * 0.5
	return clampf(maxf(warning_radius + 16.0, min_half * 0.78), warning_radius + 6.0, min_half - 12.0)


func _nearest_compass_index(dir: Vector2) -> int:
	var best_idx := 0
	var best_dot := -2.0
	var norm := dir.normalized() if not dir.is_zero_approx() else Vector2.RIGHT
	for idx in COMPASS_DIRECTIONS.size():
		var d := norm.dot(COMPASS_DIRECTIONS[idx])
		if d > best_dot:
			best_dot = d
			best_idx = idx
	return best_idx


func _get_orb_tint() -> Color:
	if awakening_flourish > 0.08:
		return COLOR_AWAKENING_TEAL.lerp(COLOR_HARMONY_GOLD, 0.35)
	if stabilization_flash > 0.08:
		return COLOR_HARMONY_CYAN.lerp(COLOR_HARMONY_GOLD, stabilization_flash)
	if zone_name == &"failure":
		return COLOR_FAILURE_CRIMSON.lerp(COLOR_WARNING_AMBER, 0.25)
	if zone_name == &"warning":
		return COLOR_WARNING_AMBER
	var tier_t := clampf((multiplier - 1.0) / maxf(max_multiplier - 1.0, 0.5), 0.0, 1.0)
	return COLOR_HARMONY_CYAN.lerp(COLOR_HARMONY_GOLD, tier_t * 0.5)
