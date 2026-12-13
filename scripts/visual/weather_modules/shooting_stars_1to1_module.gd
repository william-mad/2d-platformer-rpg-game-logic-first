class_name ShootingStars1To1WeatherModule
extends Node2D

## Modular 1:1 native-pixel port of patch-gg/pixelfx weather/shooting-stars.js (MIT).
## Renders the diagonal Milky Way dust band, twinkling cross-glint starfield,
## hot gold-to-rose meteors with twisting lingering afterglow trains, and
## big flaring meteor breakups with sparkle rings & fragments — all on the sky
## layer behind clouds, mountains, foothills, windmill, trees, and characters.

const MILKYWAY_SHADER_PATH := "res://scripts/visual/weather_modules/shooting_stars_milkyway.gdshader"
const DEFAULT_VIEW_SIZE := Vector2(754.0, 496.0)
const LOOP_DURATION := 10.0
const TRAIN_DURATION := 1.6
const STAR_PARALLAX := 0.04

# Exact shooting-stars.js meteor palette C[0..5]
const C0 := Color("#3a1e5a")
const C1 := Color("#7a3a8a")
const C2 := Color("#e0607a")
const C3 := Color("#ffa86a")
const C4 := Color("#ffe6a8")
const C5 := Color("#ffffff")

# Exact shooting-stars.js sky star palette K[0..4]
const K2 := Color("#4c4c7c")
const K3 := Color("#8e8ec4")
const K4 := Color("#dcdcff")

static var _glow_tex: ImageTexture
static var _unshaded_mat: CanvasItemMaterial
static var _additive_mat: CanvasItemMaterial

var weather_intensity: float = 1.0
var _time_elapsed: float = 0.0
var _view_size: Vector2 = DEFAULT_VIEW_SIZE
var _stars: Array[Dictionary] = []
var _meteors: Array[Dictionary] = []

var _milky_rect: ColorRect
var _milky_mat: ShaderMaterial
var _glow_layer: _ShootingStarGlowCanvas
var _pixel_layer: _ShootingStarPixelCanvas


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_shared_resources()
	_view_size = _read_viewport_size()
	_build_layers()
	_seed_sky()


func set_weather_clock(elapsed_seconds: float) -> void:
	_time_elapsed = maxf(elapsed_seconds, 0.0)


static func release_shared_resources() -> void:
	_glow_tex = null
	_unshaded_mat = null
	_additive_mat = null


func configure(new_intensity: float) -> void:
	weather_intensity = clampf(new_intensity, 0.1, 2.5)
	if _milky_mat != null:
		_milky_mat.set_shader_parameter("intensity", clampf(weather_intensity, 0.25, 1.0))
	_seed_sky()


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_time_elapsed += dt

	var cur := _read_viewport_size()
	if not cur.is_equal_approx(_view_size):
		_view_size = cur
		if _milky_rect != null:
			_milky_rect.size = _view_size
		if _milky_mat != null:
			_milky_mat.set_shader_parameter("view_size", _view_size)
		_seed_sky()

	var cam_x := _read_camera_x()
	if _milky_mat != null:
		_milky_mat.set_shader_parameter("cam_x", cam_x)
	if _glow_layer != null:
		_glow_layer.time_elapsed = _time_elapsed
		_glow_layer.cam_x = cam_x
		_glow_layer.view_size = _view_size
		_glow_layer.queue_redraw()
	if _pixel_layer != null:
		_pixel_layer.time_elapsed = _time_elapsed
		_pixel_layer.cam_x = cam_x
		_pixel_layer.view_size = _view_size
		_pixel_layer.queue_redraw()


func _build_layers() -> void:
	_milky_rect = ColorRect.new()
	_milky_rect.name = "MilkyWayBand"
	_milky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_milky_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_milky_rect.color = Color.WHITE
	_milky_rect.position = Vector2.ZERO
	_milky_rect.size = _view_size

	_milky_mat = ShaderMaterial.new()
	_milky_mat.shader = load(MILKYWAY_SHADER_PATH) as Shader
	_milky_mat.set_shader_parameter("view_size", _view_size)
	_milky_mat.set_shader_parameter("cam_x", 0.0)
	_milky_mat.set_shader_parameter("max_sky_y", 335.0)
	_milky_mat.set_shader_parameter("intensity", clampf(weather_intensity, 0.25, 1.0))
	_milky_rect.material = _milky_mat
	add_child(_milky_rect)

	_glow_layer = _ShootingStarGlowCanvas.new()
	_glow_layer.name = "ShootingStarGlows"
	_glow_layer.material = _additive_mat
	_glow_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glow_layer.owner_module = self
	add_child(_glow_layer)

	_pixel_layer = _ShootingStarPixelCanvas.new()
	_pixel_layer.name = "ShootingStarPixels"
	_pixel_layer.material = _unshaded_mat
	_pixel_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pixel_layer.owner_module = self
	add_child(_pixel_layer)


func _seed_sky() -> void:
	_stars.clear()
	_meteors.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40404

	# Tastefully sparse starfield concentrated in the upper sky (matching tuned Aurora)
	var sky_h := minf(_view_size.y * 0.64, 315.0)
	var star_count := maxi(95, int(round((_view_size.x * sky_h) / 1620.0)))
	for i in range(star_count):
		var r := rng.randf()
		var kind := 0 if r < 0.60 else (1 if r < 0.93 else 2)
		var y_norm := pow(rng.randf(), 1.32)
		_stars.append({
			"x": rng.randf_range(0.0, _view_size.x),
			"y": 4.0 + y_norm * (sky_h - 4.0),
			"kind": kind,
			"bright_white": r >= 0.80,
			"cycles": float(1 + rng.randi_range(0, 3)),
			"phase": rng.randf_range(0.0, TAU),
		})

	# Full-width modular meteor schedule adapted from shooting-stars.js METEORS
	var specs: Array[Dictionary] = [
		{"t0": 0.45, "xr": 0.72, "y": 24.0, "a": 2.45, "v": 270.0, "life": 0.58, "s": 0.65, "flare": false},
		{"t0": 1.65, "xr": 0.42, "y": 14.0, "a": 2.22, "v": 235.0, "life": 0.72, "s": 0.85, "flare": false},
		{"t0": 2.85, "xr": 0.91, "y": 42.0, "a": 2.60, "v": 305.0, "life": 0.48, "s": 0.55, "flare": false},
		{"t0": 3.85, "xr": 0.78, "y": 16.0, "a": 2.36, "v": 250.0, "life": 1.05, "s": 1.40, "flare": true},
		{"t0": 5.20, "xr": 0.28, "y": 22.0, "a": 2.10, "v": 215.0, "life": 0.62, "s": 0.70, "flare": false},
		{"t0": 6.35, "xr": 0.62, "y": 30.0, "a": 2.48, "v": 285.0, "life": 0.52, "s": 0.62, "flare": false},
		{"t0": 7.45, "xr": 0.52, "y": 14.0, "a": 2.28, "v": 240.0, "life": 0.84, "s": 1.05, "flare": true},
		{"t0": 8.65, "xr": 0.86, "y": 20.0, "a": 2.42, "v": 265.0, "life": 0.60, "s": 0.75, "flare": false},
		{"t0": 9.35, "xr": 0.36, "y": 34.0, "a": 2.30, "v": 245.0, "life": 0.54, "s": 0.58, "flare": false},
	]
	for idx in range(specs.size()):
		var sp: Dictionary = specs[idx]
		var burst_stars: Array[Dictionary] = []
		var frags: Array[Dictionary] = []
		for j in range(7):
			burst_stars.append({
				"ang": rng.randf_range(0.0, TAU),
				"r": 5.0 + rng.randf() * 16.0,
				"d0": rng.randf() * 0.30,
				"white": (j % 3) == 0,
			})
		for j in range(4):
			frags.append({
				"da": (rng.randf() - 0.5) * 0.5,
				"sp": float(sp["v"]) * (0.5 + rng.randf() * 0.4),
			})
		_meteors.append({
			"t0": float(sp["t0"]),
			"x": float(sp["xr"]) * _view_size.x,
			"y": float(sp["y"]),
			"a": float(sp["a"]),
			"ca": cos(float(sp["a"])),
			"sa": sin(float(sp["a"])),
			"v": float(sp["v"]),
			"life": float(sp["life"]),
			"s": float(sp["s"]),
			"flare": bool(sp["flare"]),
			"burst_stars": burst_stars,
			"frags": frags,
		})


static func sample_meteor_ramp(u: float) -> Color:
	# Maps u in [0..1] along shooting-stars.js C[5] -> C[4] -> C[3] -> C[2] -> C[1]
	var t := clampf(u, 0.0, 1.0) * 4.0
	var i := mini(int(floor(t)), 3)
	var f := t - float(i)
	if i == 0:
		return C5.lerp(C4, f)
	if i == 1:
		return C4.lerp(C3, f)
	if i == 2:
		return C3.lerp(C2, f)
	return C2.lerp(C1, f)


func _read_viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var s := vp.get_visible_rect().size
		if s.x > 16.0 and s.y > 16.0:
			return s
	return DEFAULT_VIEW_SIZE


func _read_camera_x() -> float:
	var vp := get_viewport()
	if vp == null:
		return 0.0
	return (vp.get_canvas_transform().affine_inverse() * Vector2.ZERO).x


static func _ensure_shared_resources() -> void:
	if _unshaded_mat == null:
		_unshaded_mat = CanvasItemMaterial.new()
		_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_unshaded_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	if _additive_mat == null:
		_additive_mat = CanvasItemMaterial.new()
		_additive_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	if _glow_tex == null:
		const SZ := 64
		var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
		var half := float(SZ) * 0.5
		for y in range(SZ):
			var dy := (float(y) + 0.5 - half) / half
			for x in range(SZ):
				var dx := (float(x) + 0.5 - half) / half
				var d2 := dx * dx + dy * dy
				if d2 >= 1.0:
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				else:
					var f := 1.0 - sqrt(d2)
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, f * f))
		_glow_tex = ImageTexture.create_from_image(img)


class _ShootingStarGlowCanvas extends Node2D:
	var owner_module: ShootingStars1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_x: float = 0.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw_glow(pos: Vector2, radius: float, col: Color, alpha: float) -> void:
		if alpha <= 0.004 or radius < 1.0:
			return
		var r := Vector2(radius, radius)
		draw_texture_rect(
			ShootingStars1To1WeatherModule._glow_tex,
			Rect2(pos - r, r * 2.0),
			false,
			Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0))
		)

	func _draw() -> void:
		if owner_module == null:
			return
		var alpha_scale := clampf(owner_module.weather_intensity, 0.25, 1.0)
		var t := fposmod(time_elapsed, LOOP_DURATION)

		# Star soft halos
		for st in owner_module._stars:
			var kind: int = int(st["kind"])
			if kind == 0:
				continue
			var sx := floorf(fposmod(float(st["x"]) - cam_x * STAR_PARALLAX, view_size.x)) + 0.5
			var sy := floorf(float(st["y"])) + 0.5
			var tw := 0.5 + 0.5 * sin((TAU * float(st["cycles"]) * t) / LOOP_DURATION + float(st["phase"]))
			if kind == 1:
				_draw_glow(Vector2(sx, sy), 3.5, K3, 0.24 * tw * alpha_scale)
			else:
				_draw_glow(Vector2(sx, sy), 5.0 + tw * 3.0, K3, 0.30 * tw * alpha_scale)

		# Meteor head, mid-trail, twisting train, flare & fragment glows
		for m in owner_module._meteors:
			var life: float = m["life"]
			var is_flare: bool = bool(m["flare"])
			var flare_extra := 0.5 if is_flare else 0.0
			var end_t := life + flare_extra + TRAIN_DURATION
			var age := fposmod(t - float(m["t0"]), LOOP_DURATION)
			if age > end_t:
				continue

			var ca: float = m["ca"]
			var sa: float = m["sa"]
			var mv: float = m["v"]
			var ms: float = m["s"]
			var mx := fposmod(float(m["x"]) - cam_x * 0.05, view_size.x + 120.0) - 60.0
			var my: float = m["y"]
			var burn := minf(age, life)
			var hx := mx + ca * mv * burn
			var hy := my + sa * mv * burn

			# Lingering plasma train glows (every 8px along burned track)
			var train_k := 1.0 if age < life else 1.0 - (age - life) / (TRAIN_DURATION + flare_extra)
			if train_k > 0.01:
				var burned_len := mv * burn
				var nx := -sa
				var ny := ca
				var d := 0.0
				while d < burned_len:
					var passed := age - d / mv
					if passed >= 0.08:
						var g := train_k * minf(1.0, (passed - 0.08) * 4.0) * (0.35 + 0.65 * sin((PI * d) / maxf(burned_len, 1.0))) * ms
						var tw := sin(d * 0.09 + passed * 1.7) * minf(4.0, passed * 3.0)
						var px := mx + ca * d + nx * tw + passed * 4.0
						var py := my + sa * d + ny * tw
						_draw_glow(Vector2(px, py), 6.0 + passed * 4.0, C1, 0.14 * g * alpha_scale)
					d += 8.0

			if age > life + flare_extra:
				continue

			var u := age / life
			var k := minf(1.0, u * 6.0) * (1.0 - (u - 0.75) / 0.25 if u > 0.75 else 1.0) if age < life else 0.0
			if k > 0.01:
				var trail_len := (24.0 + 40.0 * ms) * minf(1.0, u * 3.0)
				_draw_glow(Vector2(hx, hy), 8.0 + 10.0 * ms, C4, 0.45 * k * alpha_scale)
				_draw_glow(Vector2(hx - ca * trail_len * 0.3, hy - sa * trail_len * 0.3), 10.0 + 8.0 * ms, C3, 0.22 * k * alpha_scale)

			if is_flare and age >= life * 0.82:
				var f := (age - life * 0.82) / (life * 0.18 + 0.5)
				var fx := mx + ca * mv * (life * 0.86)
				var fy := my + sa * mv * (life * 0.86)
				if f < 0.35:
					_draw_glow(Vector2(fx, fy), 40.0, C3, 0.50 * (1.0 - f / 0.35) * alpha_scale)
				for fr in m["frags"]:
					var g_fr := 1.0 - f
					if g_fr <= 0.01:
						continue
					var ang := float(m["a"]) + float(fr["da"])
					var tt := f * (life * 0.18 + 0.5)
					var px := fx + cos(ang) * float(fr["sp"]) * tt
					var py := fy + sin(ang) * float(fr["sp"]) * tt
					_draw_glow(Vector2(px, py), 5.0, C3, 0.35 * g_fr * alpha_scale)


class _ShootingStarPixelCanvas extends Node2D:
	var owner_module: ShootingStars1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_x: float = 0.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw_sparkle(sx: float, sy: float, arm: int, col: Color, alpha: float) -> void:
		if arm <= 0 or alpha <= 0.01:
			return
		var px := floorf(sx)
		var py := floorf(sy)
		for d in range(1, arm + 1):
			var falloff := (1.0 - float(d) / float(arm + 1)) * alpha
			var ac := Color(col.r, col.g, col.b, falloff)
			draw_rect(Rect2(px - float(d), py, 1.0, 1.0), ac)
			draw_rect(Rect2(px + float(d), py, 1.0, 1.0), ac)
			draw_rect(Rect2(px, py - float(d), 1.0, 1.0), ac)
			draw_rect(Rect2(px, py + float(d), 1.0, 1.0), ac)
		draw_rect(Rect2(px, py, 1.0, 1.0), Color(1.0, 1.0, 1.0, alpha))

	func _draw() -> void:
		if owner_module == null:
			return
		var alpha_scale := clampf(owner_module.weather_intensity, 0.25, 1.0)
		var t := fposmod(time_elapsed, LOOP_DURATION)

		# 1. Twinkling starfield + 4-arm diamond sparkle glints
		for st in owner_module._stars:
			var sx := floorf(fposmod(float(st["x"]) - cam_x * STAR_PARALLAX, view_size.x))
			var sy := floorf(float(st["y"]))
			var tw := 0.5 + 0.5 * sin((TAU * float(st["cycles"]) * t) / LOOP_DURATION + float(st["phase"]))
			var kind: int = int(st["kind"])
			if kind == 0:
				draw_rect(Rect2(sx, sy, 1.0, 1.0), Color(K3.r, K3.g, K3.b, (0.35 + 0.50 * tw) * alpha_scale))
			elif kind == 1:
				var col := Color.WHITE if bool(st["bright_white"]) else K4
				draw_rect(Rect2(sx, sy, 1.0, 1.0), Color(col.r, col.g, col.b, alpha_scale))
			else:
				_draw_sparkle(sx, sy, 1 + int(round(tw * 2.0)), K4, (0.65 + 0.35 * tw) * alpha_scale)

		# 2. Meteors, twisting lingering trains, and breakup flares
		for m in owner_module._meteors:
			var life: float = m["life"]
			var is_flare: bool = bool(m["flare"])
			var flare_extra := 0.5 if is_flare else 0.0
			var end_t := life + flare_extra + TRAIN_DURATION
			var age := fposmod(t - float(m["t0"]), LOOP_DURATION)
			if age > end_t:
				continue

			var ca: float = m["ca"]
			var sa: float = m["sa"]
			var mv: float = m["v"]
			var ms: float = m["s"]
			var mx := fposmod(float(m["x"]) - cam_x * 0.05, view_size.x + 120.0) - 60.0
			var my: float = m["y"]
			var burn := minf(age, life)
			var hx := mx + ca * mv * burn
			var hy := my + sa * mv * burn

			# Twisting, drifting ionized plasma train (exact shooting-stars.js lines 71-82)
			var train_k := 1.0 if age < life else 1.0 - (age - life) / (TRAIN_DURATION + flare_extra)
			if train_k > 0.01:
				var burned_len := mv * burn
				var nx := -sa
				var ny := ca
				var d := 0.0
				while d < burned_len:
					var passed := age - d / mv
					if passed >= 0.08:
						var g := train_k * minf(1.0, (passed - 0.08) * 4.0) * (0.35 + 0.65 * sin((PI * d) / maxf(burned_len, 1.0))) * ms
						var tw := sin(d * 0.09 + passed * 1.7) * minf(4.0, passed * 3.0)
						var px := floorf(mx + ca * d + nx * tw + passed * 4.0)
						var py := floorf(my + sa * d + ny * tw)
						var tc := C2 if passed < 0.6 else C1
						draw_rect(Rect2(px, py, 1.0, 1.0), Color(tc.r, tc.g, tc.b, clampf(g * 0.75 * alpha_scale, 0.0, 1.0)))
					d += 1.5

			if age > life + flare_extra:
				continue

			# Hot burning meteor head & 6-color cooling trail (lines 85-97)
			var u := age / life
			var k := minf(1.0, u * 6.0) * (1.0 - (u - 0.75) / 0.25 if u > 0.75 else 1.0) if age < life else 0.0
			if k > 0.01:
				var trail_len := (24.0 + 40.0 * ms) * minf(1.0, u * 3.0)
				var d := 0.0
				while d <= trail_len:
					var v := d / maxf(trail_len, 1.0)
					var px := floorf(hx - ca * d)
					var py := floorf(hy - sa * d)
					var tc := Color.WHITE if v < 0.08 else ShootingStars1To1WeatherModule.sample_meteor_ramp(v * 0.95)
					var ta := k * (1.0 if v < 0.6 else (1.0 - v) / 0.4) * alpha_scale
					draw_rect(Rect2(px, py, 1.0, 1.0), Color(tc.r, tc.g, tc.b, clampf(ta, 0.0, 1.0)))
					if ms > 0.9 and v < 0.4:
						var oc := C4 if v < 0.15 else C3
						draw_rect(Rect2(floorf(hx - ca * d - sa * 0.9), floorf(hy - sa * d + ca * 0.9), 1.0, 1.0), Color(oc.r, oc.g, oc.b, clampf(k * (1.0 - v / 0.4) * alpha_scale, 0.0, 1.0)))
					d += 1.0
				draw_rect(Rect2(floorf(hx), floorf(hy), 1.0, 1.0), Color(1.0, 1.0, 1.0, alpha_scale))
				if ms > 0.9:
					draw_rect(Rect2(floorf(hx) + 1.0, floorf(hy), 1.0, 1.0), Color(1.0, 1.0, 1.0, alpha_scale))
					draw_rect(Rect2(floorf(hx), floorf(hy) + 1.0, 1.0, 1.0), Color(C4.r, C4.g, C4.b, alpha_scale))

			# Big meteor breakup flare + 7 twinkling burst stars + 4 streaking fragments (lines 98-120)
			if is_flare and age >= life * 0.82:
				var f := (age - life * 0.82) / (life * 0.18 + 0.5)
				var fx := mx + ca * mv * (life * 0.86)
				var fy := my + sa * mv * (life * 0.86)
				if f < 0.35:
					var main_arm := int(round(9.0 * sin((PI * f) / 0.35) + 2.0))
					_draw_sparkle(fx, fy, main_arm, C4, 0.95 * alpha_scale)
				for bs in m["burst_stars"]:
					var g_bs := (f - float(bs["d0"])) / 0.45
					if g_bs <= 0.0 or g_bs >= 1.0:
						continue
					var bang: float = bs["ang"]
					var br: float = bs["r"]
					var sx := fx + cos(bang) * br * (0.6 + g_bs * 0.5)
					var sy := fy + sin(bang) * br * (0.6 + g_bs * 0.5) - g_bs * 3.0
					var arm := int(round(2.5 * sin(PI * g_bs)))
					var bcol := Color.WHITE if bool(bs["white"]) else C4
					if arm >= 1:
						_draw_sparkle(sx, sy, arm, bcol, (1.0 - g_bs) * alpha_scale)
					else:
						draw_rect(Rect2(floorf(sx), floorf(sy), 1.0, 1.0), Color(C4.r, C4.g, C4.b, (1.0 - g_bs) * alpha_scale))
				for fr in m["frags"]:
					var g_fr := 1.0 - f
					if g_fr <= 0.01:
						continue
					var ang := float(m["a"]) + float(fr["da"])
					var fc := cos(ang)
					var fs := sin(ang)
					var tt := f * (life * 0.18 + 0.5)
					var px := fx + fc * float(fr["sp"]) * tt
					var py := fy + fs * float(fr["sp"]) * tt
					draw_line(
						Vector2(px - fc * 5.0 * g_fr, py - fs * 5.0 * g_fr),
						Vector2(px, py),
						Color(C3.r, C3.g, C3.b, g_fr * alpha_scale),
						1.0
					)
					var hc := Color.WHITE if g_fr > 0.5 else C4
					draw_rect(Rect2(floorf(px), floorf(py), 1.0, 1.0), Color(hc.r, hc.g, hc.b, g_fr * alpha_scale))
