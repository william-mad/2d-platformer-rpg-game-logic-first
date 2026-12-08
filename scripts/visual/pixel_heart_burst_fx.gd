class_name PixelHeartBurstFX extends Control

const PIXEL_SIZE := 2.0

const COLOR_OUTLINE := Color("360e22")
const COLOR_RUBY := Color("f03862")
const COLOR_CORAL := Color("ff7090")
const COLOR_BLUSH := Color("ffbacc")
const COLOR_WHITE := Color("fff8f4")
const COLOR_GOLD := Color("f4ae30")
const COLOR_GOLD_BRIGHT := Color("ffe072")
const COLOR_ROSE := Color("f25c86")
const COLOR_NEGATIVE_OUTLINE := Color("2d2236")
const COLOR_NEGATIVE_FILL := Color("8b6b94")
const COLOR_NEGATIVE_LIGHT := Color("bfa3c7")

# 7x6 logical pixel mini-heart (14x12 physical px at PIXEL_SIZE = 2)
const MINI_HEART_LARGE := [
	".OO.OO.",
	"OLLOLLO",
	"OWRRRRO",
	".ORRRRO",
	"..ORRO.",
	"...OO..",
]

# 5x5 logical pixel tiny-heart (10x10 physical px at PIXEL_SIZE = 2)
const MINI_HEART_SMALL := [
	".O.O.",
	"OLRLO",
	"ORRRO",
	".ORO.",
	"..O..",
]

var auto_process: bool = true
var _elapsed: float = 0.0
var _duration: float = 0.0
var _origin: Vector2 = Vector2.ZERO
var _ring_active: bool = false
var _ring_duration: float = 0.24
var _ring_start_radius: float = 16.0
var _ring_end_radius: float = 46.0
var _ring_positive: bool = true
var _particles: Array[Dictionary] = []
var _burst_counter: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)
	visible = false


func is_active() -> bool:
	return _duration > 0.0 and _elapsed < _duration


func clear() -> void:
	_elapsed = 0.0
	_duration = 0.0
	_ring_active = false
	_particles.clear()
	visible = false
	set_process(false)
	queue_redraw()


func play_insta_like(origin: Vector2) -> void:
	clear()
	_burst_counter += 1
	_origin = _snap_px(origin)
	_elapsed = 0.0
	_duration = 0.78
	_ring_active = true
	_ring_duration = 0.24
	_ring_start_radius = 18.0
	_ring_end_radius = 52.0
	_ring_positive = true

	var rng := RandomNumberGenerator.new()
	rng.seed = 0x51A7 + _burst_counter * 97

	# 6 crisp mini pixel hearts popping outward around the main heart
	var heart_angles: Array[float] = [-2.55, -1.95, -1.15, -0.55, 0.45, 2.65]
	for idx in heart_angles.size():
		var angle := heart_angles[idx] + rng.randf_range(-0.14, 0.14)
		var speed := rng.randf_range(58.0, 92.0)
		var start_dist := rng.randf_range(16.0, 22.0)
		var dir := Vector2.from_angle(angle)
		_particles.append({
			"kind": &"heart",
			"large": idx % 2 == 0,
			"positive": true,
			"origin": _origin + dir * start_dist,
			"vel": dir * speed,
			"lift": rng.randf_range(26.0, 44.0),
			"sway_amp": rng.randf_range(3.0, 6.0),
			"sway_freq": rng.randf_range(6.0, 9.0),
			"phase": rng.randf_range(0.0, TAU),
			"delay": rng.randf_range(0.0, 0.06),
			"life": rng.randf_range(0.56, 0.74),
		})

	# 10 twinkling 4-point pixel stars & gold/rose pixel dust sparks
	for idx in 10:
		var angle := (TAU * float(idx) / 10.0) + rng.randf_range(-0.18, 0.18)
		var speed := rng.randf_range(76.0, 128.0)
		var start_dist := rng.randf_range(14.0, 24.0)
		var dir := Vector2.from_angle(angle)
		_particles.append({
			"kind": &"sparkle",
			"big": idx % 3 == 0,
			"color": COLOR_GOLD if idx % 2 == 0 else COLOR_ROSE,
			"origin": _origin + dir * start_dist,
			"vel": dir * speed,
			"lift": rng.randf_range(10.0, 24.0),
			"delay": rng.randf_range(0.0, 0.05),
			"life": rng.randf_range(0.34, 0.56),
			"phase": rng.randf_range(0.0, TAU),
		})

	visible = true
	set_process(auto_process)
	queue_redraw()


func play_affection_gain(origin: Vector2, intensity: int = 1, positive: bool = true) -> void:
	clear()
	_burst_counter += 1
	var clamped_intensity := clampi(intensity, 1, 3)
	_origin = _snap_px(origin)
	_elapsed = 0.0
	_duration = 1.25 + float(clamped_intensity - 1) * 0.12
	_ring_active = positive
	_ring_duration = 0.24
	_ring_start_radius = 16.0
	_ring_end_radius = 42.0 + float(clamped_intensity - 1) * 8.0
	_ring_positive = positive

	var rng := RandomNumberGenerator.new()
	rng.seed = 0xAFFE + _burst_counter * 131 + clamped_intensity * 17

	var heart_count := 3 + clamped_intensity * 2
	for idx in heart_count:
		var t := 0.5 if heart_count <= 1 else float(idx) / float(heart_count - 1)
		# Fan mini hearts cleanly along an outer upper-arc halo around the 64px heart
		# so they frame the main heart instead of overlapping its face.
		var arc_angle := lerpf(-PI * 0.92, -PI * 0.08, t) + rng.randf_range(-0.10, 0.10)
		if not positive:
			arc_angle = lerpf(PI * 0.15, PI * 0.85, t) + rng.randf_range(-0.10, 0.10)
		var dir := Vector2.from_angle(arc_angle)
		var start_radius := rng.randf_range(28.0, 36.0)
		var burst_speed := rng.randf_range(44.0, 74.0)
		_particles.append({
			"kind": &"heart",
			"large": (idx % 2 == 0) and clamped_intensity >= 2,
			"positive": positive,
			"origin": _origin + dir * start_radius,
			"vel": dir * burst_speed,
			"lift": rng.randf_range(30.0, 52.0) if positive else -rng.randf_range(16.0, 28.0),
			"sway_amp": rng.randf_range(3.0, 6.0),
			"sway_freq": rng.randf_range(4.5, 7.2),
			"phase": rng.randf_range(0.0, TAU),
			"delay": rng.randf_range(0.0, 0.10),
			"life": rng.randf_range(0.78, 1.15),
		})

	var sparkle_count := 5 + clamped_intensity * 3
	for idx in sparkle_count:
		var angle := (TAU * float(idx) / float(sparkle_count)) + rng.randf_range(-0.18, 0.18)
		var dir := Vector2.from_angle(angle)
		var speed := rng.randf_range(54.0, 96.0)
		var col := (
			(COLOR_GOLD if idx % 2 == 0 else COLOR_ROSE)
			if positive
			else COLOR_NEGATIVE_LIGHT
		)
		_particles.append({
			"kind": &"sparkle",
			"big": positive and (idx % 3 == 0),
			"color": col,
			"origin": _origin + dir * rng.randf_range(24.0, 32.0),
			"vel": dir * speed + Vector2(0.0, -18.0 if positive else 14.0),
			"lift": rng.randf_range(20.0, 36.0) if positive else -10.0,
			"delay": rng.randf_range(0.0, 0.10),
			"life": rng.randf_range(0.45, 0.85),
			"phase": rng.randf_range(0.0, TAU),
		})

	visible = true
	set_process(auto_process)
	queue_redraw()


func set_elapsed(seconds: float) -> void:
	if _duration <= 0.0:
		return
	_elapsed = maxf(seconds, 0.0)
	if _elapsed >= _duration:
		clear()
		return
	visible = true
	queue_redraw()


func step(delta: float) -> void:
	if not is_active():
		return
	_elapsed += maxf(delta, 0.0)
	if _elapsed >= _duration:
		clear()
		return
	queue_redraw()


func _process(delta: float) -> void:
	step(delta)


func _draw() -> void:
	if not is_active():
		return
	if _ring_active and _elapsed < _ring_duration:
		_draw_pixel_ring(_elapsed / _ring_duration)
	for p in _particles:
		var local_t := _elapsed - float(p["delay"])
		if local_t < 0.0:
			continue
		var life := float(p["life"])
		if local_t >= life:
			continue
		var u := clampf(local_t / life, 0.0, 1.0)
		var ease_out := 1.0 - pow(1.0 - u, 2.4)
		var pos: Vector2 = p["origin"] + (p["vel"] as Vector2) * (ease_out * 0.48)
		pos.y -= float(p["lift"]) * u * (0.65 + 0.35 * u)
		if p["kind"] == &"heart":
			var sway := sin(local_t * float(p["sway_freq"]) + float(p["phase"])) * float(p["sway_amp"]) * u
			pos.x += sway
			var alpha := 1.0 if u < 0.58 else clampf(1.0 - (u - 0.58) / 0.42, 0.0, 1.0)
			var use_large := bool(p["large"]) and u < 0.72
			_draw_mini_heart(_snap_px(pos), use_large, bool(p["positive"]), alpha)
		else:
			var alpha := 1.0 if u < 0.5 else clampf(1.0 - (u - 0.5) / 0.5, 0.0, 1.0)
			var twinkle := 0.5 + 0.5 * sin(local_t * 22.0 + float(p["phase"]))
			_draw_sparkle(_snap_px(pos), p["color"] as Color, bool(p["big"]), u, twinkle, alpha)


func _draw_pixel_ring(u: float) -> void:
	var ease_out := 1.0 - pow(1.0 - u, 2.2)
	var radius := lerpf(_ring_start_radius, _ring_end_radius, ease_out)
	var alpha := clampf(1.0 - u * u, 0.0, 1.0)
	var points := 16
	for i in points:
		# Dissolve alternating pixels as the shock ring expands
		if u > 0.55 and (i % 2 == 1):
			continue
		var angle := (TAU * float(i) / float(points)) + (PI / 16.0)
		var pos := _snap_px(_origin + Vector2.from_angle(angle) * radius)
		var col := (
			(COLOR_GOLD_BRIGHT if i % 2 == 0 else COLOR_BLUSH)
			if _ring_positive
			else COLOR_NEGATIVE_LIGHT
		)
		col.a = alpha * 0.92
		_draw_px(pos, col)
		if u < 0.42 and i % 4 == 0:
			var inner_pos := _snap_px(_origin + Vector2.from_angle(angle) * (radius - PIXEL_SIZE))
			var wcol := COLOR_WHITE
			wcol.a = alpha * 0.85
			_draw_px(inner_pos, wcol)


func _draw_mini_heart(center: Vector2, large: bool, positive: bool, alpha: float) -> void:
	var bitmap: Array = MINI_HEART_LARGE if large else MINI_HEART_SMALL
	var rows := bitmap.size()
	var cols := String(bitmap[0]).length()
	var top_left := _snap_px(center - Vector2(float(cols) * 0.5, float(rows) * 0.5) * PIXEL_SIZE)
	var c_out := COLOR_OUTLINE if positive else COLOR_NEGATIVE_OUTLINE
	var c_fill := COLOR_RUBY if positive else COLOR_NEGATIVE_FILL
	var c_light := COLOR_CORAL if positive else COLOR_NEGATIVE_LIGHT
	var c_spec := COLOR_WHITE if positive else COLOR_NEGATIVE_LIGHT
	c_out.a = alpha
	c_fill.a = alpha
	c_light.a = alpha
	c_spec.a = alpha

	for r in rows:
		var line := String(bitmap[r])
		for c in cols:
			var ch := line.substr(c, 1)
			if ch == ".":
				continue
			var col := c_fill
			if ch == "O":
				col = c_out
			elif ch == "L":
				col = c_light
			elif ch == "W":
				col = c_spec
			_draw_px(top_left + Vector2(float(c), float(r)) * PIXEL_SIZE, col)


func _draw_sparkle(center: Vector2, base_color: Color, big: bool, u: float, twinkle: float, alpha: float) -> void:
	var core := COLOR_WHITE
	core.a = alpha
	var arm := base_color
	arm.a = alpha * 0.92
	var glow := COLOR_GOLD_BRIGHT if base_color == COLOR_GOLD else COLOR_BLUSH
	glow.a = alpha * 0.88

	# Stage progression: dot -> crisp 4-point star -> shrinking dot
	if u < 0.14 or u > 0.78 or twinkle < 0.25:
		_draw_px(center, arm if u > 0.5 else core)
		return

	_draw_px(center, core)
	for offset in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		_draw_px(center + offset * PIXEL_SIZE, glow if big else arm)
	if big and u < 0.52 and twinkle > 0.45:
		for offset in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			_draw_px(center + offset * PIXEL_SIZE, arm)


func _draw_px(pos: Vector2, color: Color) -> void:
	draw_rect(Rect2(pos, Vector2(PIXEL_SIZE, PIXEL_SIZE)), color, true)


func _snap_px(v: Vector2) -> Vector2:
	return (v / PIXEL_SIZE).round() * PIXEL_SIZE
