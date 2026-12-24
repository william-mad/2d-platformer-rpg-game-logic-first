class_name RuneWeavingEffects
extends Node2D

## Lightweight, headless-safe chalk sigil backdrop & spark/shockwave effects
## for Rune Weaving, matching ManaBalanceField's arcane craft.

const COLOR_CHALK := Color(0.76, 0.68, 0.92, 1.0)
const COLOR_JADE := Color(0.32, 0.95, 0.72, 1.0)
const COLOR_GOLD := Color(0.98, 0.84, 0.44, 1.0)
const COLOR_MISTAKE := Color(0.96, 0.36, 0.46, 1.0)

var field_size: Vector2 = Vector2(420.0, 250.0)
var _time: float = 0.0
var _particles: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rng.seed = 91813


func configure_bounds(new_size: Vector2) -> void:
	field_size = new_size
	queue_redraw()


func clear_effects() -> void:
	_particles.clear()
	_ripples.clear()
	queue_redraw()


func spawn_link_burst(pos: Vector2) -> void:
	_ripples.append({
		"pos": pos,
		"radius": 6.0,
		"max_radius": 28.0,
		"age": 0.0,
		"duration": 0.38,
		"color": COLOR_JADE,
		"width": 2.0,
	})
	for i in 10:
		var a := TAU * float(i) / 10.0 + _rng.randf_range(-0.15, 0.15)
		_particles.append({
			"pos": pos,
			"vel": Vector2.from_angle(a) * _rng.randf_range(26.0, 62.0),
			"color": COLOR_JADE if i % 2 == 0 else COLOR_GOLD,
			"radius": _rng.randf_range(1.6, 2.8),
			"age": 0.0,
			"lifetime": _rng.randf_range(0.28, 0.5),
		})


func spawn_mistake_sparks(pos: Vector2) -> void:
	_ripples.append({
		"pos": pos,
		"radius": 5.0,
		"max_radius": 24.0,
		"age": 0.0,
		"duration": 0.3,
		"color": COLOR_MISTAKE,
		"width": 2.0,
	})
	for i in 8:
		var a := _rng.randf_range(0.0, TAU)
		_particles.append({
			"pos": pos,
			"vel": Vector2.from_angle(a) * _rng.randf_range(34.0, 74.0),
			"color": COLOR_MISTAKE,
			"radius": _rng.randf_range(1.5, 2.6),
			"age": 0.0,
			"lifetime": _rng.randf_range(0.2, 0.36),
		})


func spawn_completion_flourish(targets: PackedVector2Array) -> void:
	for pos in targets:
		_ripples.append({
			"pos": pos,
			"radius": 8.0,
			"max_radius": 38.0,
			"age": 0.0,
			"duration": 0.56,
			"color": COLOR_GOLD,
			"width": 2.2,
		})
	for i in 18:
		var a := TAU * float(i) / 18.0
		_particles.append({
			"pos": Vector2.ZERO,
			"vel": Vector2.from_angle(a) * _rng.randf_range(44.0, 108.0),
			"color": COLOR_GOLD if i % 2 == 0 else COLOR_JADE,
			"radius": _rng.randf_range(2.0, 3.2),
			"age": 0.0,
			"lifetime": _rng.randf_range(0.45, 0.72),
		})


func step_effects(delta: float) -> void:
	var safe_delta := maxf(delta, 0.0)
	_time += safe_delta
	for idx in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[idx]
		var age := float(p["age"]) + safe_delta
		if age >= float(p["lifetime"]):
			_particles.remove_at(idx)
			continue
		var vel: Vector2 = p["vel"]
		vel *= exp(-3.2 * safe_delta)
		p["pos"] = (p["pos"] as Vector2) + vel * safe_delta
		p["vel"] = vel
		p["age"] = age
		_particles[idx] = p
	for idx in range(_ripples.size() - 1, -1, -1):
		var r: Dictionary = _ripples[idx]
		var age := float(r["age"]) + safe_delta
		if age >= float(r["duration"]):
			_ripples.remove_at(idx)
			continue
		r["age"] = age
		_ripples[idx] = r
	queue_redraw()


func _draw() -> void:
	var half := field_size * 0.5
	var grid_col := Color(COLOR_CHALK.r, COLOR_CHALK.g, COLOR_CHALK.b, 0.09)
	# Subtle arcane parchment calibration circle and faint compass crosshairs.
	var outer_r := minf(half.x, half.y) * 0.84
	draw_arc(Vector2.ZERO, outer_r, 0.0, TAU, 48, Color(COLOR_CHALK.r, COLOR_CHALK.g, COLOR_CHALK.b, 0.14), 1.0, true)
	draw_arc(Vector2.ZERO, outer_r * 0.52, 0.0, TAU, 36, grid_col, 1.0, true)
	draw_line(Vector2(-half.x + 12.0, 0.0), Vector2(half.x - 12.0, 0.0), grid_col, 1.0)
	draw_line(Vector2(0.0, -half.y + 12.0), Vector2(0.0, half.y - 12.0), grid_col, 1.0)

	# Rotating faint chalk hexagram in center.
	var hex_r := outer_r * 0.72
	for offset: float in [0.0, PI / 3.0]:
		var pts := PackedVector2Array()
		for i in 4:
			var a: float = _time * 0.12 + offset + TAU * float(i % 3) / 3.0
			pts.append(Vector2.from_angle(a) * hex_r)
		draw_polyline(pts, Color(COLOR_CHALK.r, COLOR_CHALK.g, COLOR_CHALK.b, 0.10), 1.0, true)

	for r in _ripples:
		var t := clampf(float(r["age"]) / float(r["duration"]), 0.0, 1.0)
		var rad := lerpf(float(r["radius"]), float(r["max_radius"]), 1.0 - pow(1.0 - t, 3.0))
		var col: Color = r["color"]
		draw_arc(r["pos"] as Vector2, rad, 0.0, TAU, 28, Color(col.r, col.g, col.b, (1.0 - t) * 0.85), float(r["width"]), true)

	for p in _particles:
		var life_t := 1.0 - clampf(float(p["age"]) / float(p["lifetime"]), 0.0, 1.0)
		var col: Color = p["color"]
		var pos: Vector2 = p["pos"]
		var rad := float(p["radius"]) * (0.45 + 0.55 * life_t)
		draw_colored_polygon(
			PackedVector2Array([
				pos + Vector2(0.0, -rad),
				pos + Vector2(rad, 0.0),
				pos + Vector2(0.0, rad),
				pos + Vector2(-rad, 0.0),
			]),
			Color(col.r, col.g, col.b, life_t * 0.92)
		)
