class_name Aurora1To1WeatherModule
extends Node2D

## Modular 1:1 native-pixel port of patch-gg/pixelfx weather/aurora.js (MIT).
## Bakes the exact 256x128 tiling FBM noise field once into an R8 ImageTexture
## and runs the full 3-curtain folding ribbon, 5px bloom, 7-step Green->Violet
## posterization, 4x4 Bayer dithering, and bright ray strands on the GPU at 1:1
## viewport pixels (~0 ms CPU/frame), paired with pixel-exact twinkling stars
## behind the curtains. Mounted on the sky CanvasLayer (behind clouds,
## mountains, hills, trees, buildings, and player).

const AURORA_SHADER_PATH := "res://scripts/visual/weather_modules/aurora_1to1.gdshader"
const DEFAULT_VIEW_SIZE := Vector2i(754, 496)

const LOOP_DURATION := 12.0
const FIELD_W := 256
const FIELD_H := 128
const STAR_PARALLAX := 0.04
const SEED_VALUE := 3

static var _cached_field_tex: ImageTexture

var weather_intensity: float = 1.0
var _time_elapsed: float = 0.0
var _view_size: Vector2i = DEFAULT_VIEW_SIZE

var _star_canvas: _AuroraStarfieldCanvas
var _curtain_rect: ColorRect
var _shader_mat: ShaderMaterial


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_field_texture()
	_view_size = _read_viewport_size()
	_build_layers()


func configure(new_intensity: float) -> void:
	weather_intensity = clampf(new_intensity, 0.1, 2.0)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("intensity", weather_intensity)
	if _star_canvas != null:
		_star_canvas.weather_intensity = weather_intensity


func set_weather_clock(elapsed_seconds: float) -> void:
	_time_elapsed = maxf(elapsed_seconds, 0.0)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("time_sec", _time_elapsed)
	if _star_canvas != null:
		_star_canvas.time_elapsed = _time_elapsed


static func release_shared_resources() -> void:
	_cached_field_tex = null


var _star_redraw_accum: float = 0.0
var _last_star_cam_x: float = NAN


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_time_elapsed += dt

	var cur_size := _read_viewport_size()
	var resized := cur_size != _view_size
	if resized:
		_view_size = cur_size
		if _curtain_rect != null:
			_curtain_rect.size = Vector2(_view_size)
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("view_size", Vector2(_view_size))
		if _star_canvas != null:
			_star_canvas.reseed(_view_size)

	var cam_x := _read_camera_x()
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("time_sec", _time_elapsed)
		_shader_mat.set_shader_parameter("cam_x", cam_x)
	if _star_canvas != null:
		_star_canvas.time_elapsed = _time_elapsed
		_star_canvas.cam_x = cam_x
		if OS.has_feature("mobile"):
			_star_redraw_accum += dt
			if resized or not is_equal_approx(cam_x, _last_star_cam_x) or _star_redraw_accum >= 0.05:
				_star_redraw_accum = 0.0
				_last_star_cam_x = cam_x
				_star_canvas.queue_redraw()
		else:
			_star_canvas.queue_redraw()


func _build_layers() -> void:
	_star_canvas = _AuroraStarfieldCanvas.new()
	_star_canvas.name = "AuroraStars"
	_star_canvas.weather_intensity = weather_intensity
	add_child(_star_canvas)
	_star_canvas.reseed(_view_size)

	_curtain_rect = ColorRect.new()
	_curtain_rect.name = "AuroraCurtains"
	_curtain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_curtain_rect.color = Color.WHITE
	_curtain_rect.position = Vector2.ZERO
	_curtain_rect.size = Vector2(_view_size)

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = load(AURORA_SHADER_PATH) as Shader
	_shader_mat.set_shader_parameter("field_tex", _cached_field_tex)
	_shader_mat.set_shader_parameter("view_size", Vector2(_view_size))
	_shader_mat.set_shader_parameter("time_sec", 0.0)
	_shader_mat.set_shader_parameter("cam_x", 0.0)
	_shader_mat.set_shader_parameter("max_curtain_y", 350.0)
	_shader_mat.set_shader_parameter("intensity", weather_intensity)
	_curtain_rect.material = _shader_mat
	add_child(_curtain_rect)


func _read_viewport_size() -> Vector2i:
	var vp := get_viewport()
	if vp != null:
		var s := vp.get_visible_rect().size
		if s.x > 16.0 and s.y > 16.0:
			return Vector2i(int(round(s.x)), int(round(s.y)))
	return DEFAULT_VIEW_SIZE


func _read_camera_x() -> float:
	var vp := get_viewport()
	if vp == null:
		return 0.0
	var cam_top_left := vp.get_canvas_transform().affine_inverse() * Vector2.ZERO
	return cam_top_left.x


static func _hash_rand(a: int, b: int, c: int, d: int = 0) -> float:
	var h: int = (a * 374761393 + b * 668265263 + c * 2147483647 + d * 1597334677) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	return float(h) / 2147483647.0


static func _ensure_field_texture() -> void:
	if _cached_field_tex != null:
		return
	var total_cells := FIELD_W * FIELD_H
	var buf := PackedFloat32Array()
	buf.resize(total_cells)
	buf.fill(0.0)
	var octaves := PackedInt32Array([8, 16, 32])
	var seed_val := SEED_VALUE * 5 + 1
	var amp := 0.5
	var norm_total := 0.0
	for n in octaves:
		var cs := float(FIELD_W) / float(n)
		var rows := maxi(1, int(round(float(FIELD_H) / cs)))
		for y in range(FIELD_H):
			var gy := (float(y) / float(FIELD_H)) * float(rows)
			var iy := int(floor(gy))
			var v := gy - float(iy)
			var sv := v * v * (3.0 - 2.0 * v)
			var iy0 := posmod(iy, rows)
			var iy1 := posmod(iy + 1, rows)
			var ro := y * FIELD_W
			for x in range(FIELD_W):
				var gx := float(x) / cs
				var ix := int(floor(gx))
				var u := gx - float(ix)
				var su := u * u * (3.0 - 2.0 * u)
				var ix0 := posmod(ix, n)
				var ix1 := posmod(ix + 1, n)
				var n00 := _hash_rand(ix0, iy0, seed_val, n)
				var n10 := _hash_rand(ix1, iy0, seed_val, n)
				var n01 := _hash_rand(ix0, iy1, seed_val, n)
				var n11 := _hash_rand(ix1, iy1, seed_val, n)
				var top := n00 + (n10 - n00) * su
				var bot := n01 + (n11 - n01) * su
				buf[ro + x] += (top + (bot - top) * sv) * amp
		norm_total += amp
		amp *= 0.5

	var bytes := PackedByteArray()
	bytes.resize(total_cells)
	for i in range(total_cells):
		bytes[i] = clampi(int(round((buf[i] / norm_total) * 255.0)), 0, 255)
	var img := Image.create_from_data(FIELD_W, FIELD_H, false, Image.FORMAT_R8, bytes)
	_cached_field_tex = ImageTexture.create_from_image(img)


class _AuroraStarfieldCanvas extends Node2D:
	# Exact 1:1 port of aurora.js stars() + sparkle() cross glints, drawn behind
	# the aurora curtains and behind clouds/mountains/trees/world.
	const U3 := Color("#6a34c0")
	const U4 := Color("#9c62e8")
	const U5 := Color("#d2b4ff")

	var time_elapsed: float = 0.0
	var cam_x: float = 0.0
	var weather_intensity: float = 1.0
	var _view_size: Vector2 = Vector2(754.0, 496.0)
	var _stars: Array[Dictionary] = []

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = mat

	func reseed(sz: Vector2i) -> void:
		_view_size = Vector2(sz)
		_stars.clear()
		var rng := RandomNumberGenerator.new()
		rng.seed = 30303
		var sky_h := minf(_view_size.y * 0.64, 310.0)
		var count := maxi(95, int(round((_view_size.x * sky_h) / 1650.0)))
		for i in range(count):
			var r := rng.randf()
			var kind := 0 if r < 0.62 else (1 if r < 0.94 else 2)
			var col := U3.lerp(Color.WHITE, 0.2) if r < 0.62 else (U5.lerp(Color.WHITE, 0.5) if r < 0.90 else Color.WHITE)
			# Concentrate stars in the upper sky, sparser toward the horizon
			var y_norm := pow(rng.randf(), 1.35)
			_stars.append({
				"x": rng.randf_range(0.0, _view_size.x),
				"y": 4.0 + y_norm * (sky_h - 4.0),
				"kind": kind,
				"cycles": float(1 + rng.randi_range(0, 3)),
				"phase": rng.randf_range(0.0, TAU),
				"col": col,
			})

	func _draw() -> void:
		var alpha_scale := clampf(weather_intensity, 0.25, 1.0)
		var t := fposmod(time_elapsed, LOOP_DURATION)
		for st in _stars:
			var sx := floorf(fposmod(float(st["x"]) - cam_x * STAR_PARALLAX, _view_size.x))
			var sy := floorf(float(st["y"]))
			var tw := 0.5 + 0.5 * sin((TAU * float(st["cycles"]) * t) / LOOP_DURATION + float(st["phase"]))
			var col: Color = st["col"]
			var kind: int = int(st["kind"])
			if kind == 0:
				draw_rect(Rect2(sx, sy, 1.0, 1.0), Color(col.r, col.g, col.b, (0.35 + 0.50 * tw) * alpha_scale))
			elif kind == 1:
				draw_rect(Rect2(sx - 1.0, sy - 1.0, 3.0, 3.0), Color(U5.r, U5.g, U5.b, 0.22 * tw * alpha_scale))
				draw_rect(Rect2(sx, sy, 1.0, 1.0), Color(col.r, col.g, col.b, alpha_scale))
			else:
				var arm := 1 + int(round(tw * 2.0))
				var glint_col := U5.lerp(Color.WHITE, 0.6)
				draw_rect(Rect2(sx - float(arm), sy - float(arm), float(arm * 2 + 1), float(arm * 2 + 1)), Color(U4.r, U4.g, U4.b, 0.14 * tw * alpha_scale))
				for d in range(1, arm + 1):
					var falloff := (1.0 - float(d) / float(arm + 1)) * (0.65 + 0.35 * tw) * alpha_scale
					var ac := Color(glint_col.r, glint_col.g, glint_col.b, falloff)
					draw_rect(Rect2(sx - float(d), sy, 1.0, 1.0), ac)
					draw_rect(Rect2(sx + float(d), sy, 1.0, 1.0), ac)
					draw_rect(Rect2(sx, sy - float(d), 1.0, 1.0), ac)
					draw_rect(Rect2(sx, sy + float(d), 1.0, 1.0), ac)
				draw_rect(Rect2(sx, sy, 1.0, 1.0), Color(1.0, 1.0, 1.0, alpha_scale))
