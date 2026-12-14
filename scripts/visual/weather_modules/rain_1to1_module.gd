class_name Rain1To1WeatherModule
extends Node2D

## Modular 1:1 native-pixel port of patch-gg/pixelfx weather/rain.js (MIT).
## Split cleanly across three real scene depth tiers and world-locked to real terrain ground:
##   1. Sky Overcast Layers (CanvasLayer -100 & -1): Moody Storm-style sky darkening.
##   2. World Mid-Back Layer (world root z_index = -5 -> over foothills, windmill,
##      cottages & fence, behind characters & props):
##      - Far rain depths 0 & 1 modulated by sweeping FBM wind gusts.
##   3. Foreground Layer (on SceneWeatherOverlay CanvasLayer 1 -> above world &
##      player, below HUD):
##      - Mid & near rain depths 2 & 3 (straight collinear 3-tone tapered streaks
##        + near glints) with CONSTANT wrap height (zero jump teleporting!) clipped
##        cleanly at the real terrain ground.
##      - 2x pixel-art world-tiled wet-ground puddle strips with sliding sky glints.
##      - World-locked edge-on puddle rings() and solid pixel splash crowns() with
##        arcing micro-droplets.

const RAIN_MIST_SHADER_PATH := "res://scripts/visual/weather_modules/rain_1to1_mist.gdshader"
const DEFAULT_VIEW_SIZE := Vector2(754.0, 496.0)
const LOOP_DURATION := 8.0
const SLANT := -0.20
const FIELD_W := 256
const FIELD_H := 128
const PUDDLE_TILE_W := 360.0
const ART_PX := 2.0

# Exact rain.js palette C[0..7]
const C0 := Color("#0e1322")
const C1 := Color("#1a2440")
const C2 := Color("#283a5e")
const C3 := Color("#3a5482")
const C4 := Color("#5674a8")
const C5 := Color("#84a6d6")
const C6 := Color("#c0dcf8")
const C7 := Color("#f2f8ff")

static var _cached_gust_field: PackedFloat32Array = PackedFloat32Array()
static var _glow_tex: ImageTexture
static var _unshaded_mat: CanvasItemMaterial
static var _additive_mat: CanvasItemMaterial

var owner_overlay: Node
var weather_intensity: float = 1.0
var _time_elapsed: float = 0.0
var _view_size: Vector2 = DEFAULT_VIEW_SIZE
var _rng := RandomNumberGenerator.new()

var _far_drops: Array[Dictionary] = []
var _near_drops: Array[Dictionary] = []
var _splashes: Array[Dictionary] = []

var _deep_sky_layer: CanvasLayer
var _deep_sky_rect: ColorRect
var _deep_sky_mat: ShaderMaterial

var _sky_layer: CanvasLayer
var _sky_rect: ColorRect
var _sky_mat: ShaderMaterial

var _world_back_node: Node2D
var _back_rain_canvas: _RainBackCanvas

var _fg_glow_canvas: _RainFgGlowCanvas
var _fg_pixel_canvas: _RainFgPixelCanvas


func _ready() -> void:
	process_priority = 100
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_shared_resources()
	_rng.seed = 40444
	_view_size = _read_viewport_size()
	_build_layers()
	_seed_drops()


func _exit_tree() -> void:
	cleanup()


func cleanup() -> void:
	visible = false
	for layer_node in [_deep_sky_layer, _sky_layer]:
		if is_instance_valid(layer_node):
			layer_node.visible = false
	if is_instance_valid(_world_back_node):
		_world_back_node.visible = false
		_world_back_node.queue_free()
	_world_back_node = null


func configure(new_intensity: float) -> void:
	weather_intensity = clampf(new_intensity, 0.1, 2.5)
	var a_scale := clampf(weather_intensity, 0.25, 1.0)
	for m in [_deep_sky_mat, _sky_mat]:
		if m != null:
			m.set_shader_parameter("intensity", a_scale)
	_seed_drops()


func set_weather_clock(elapsed_seconds: float) -> void:
	_time_elapsed = maxf(elapsed_seconds, 0.0)


static func release_shared_resources() -> void:
	_glow_tex = null
	_unshaded_mat = null
	_additive_mat = null


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_time_elapsed += dt

	var cur := _read_viewport_size()
	if not cur.is_equal_approx(_view_size):
		_view_size = cur
		for r in [_deep_sky_rect, _sky_rect]:
			if r != null:
				r.size = _view_size
		for m in [_deep_sky_mat, _sky_mat]:
			if m != null:
				m.set_shader_parameter("view_size", _view_size)
		_seed_drops()

	var xform := _read_canvas_xform()
	var inv := xform.affine_inverse()
	var cam := inv * Vector2.ZERO
	var ground_y := _read_ground_screen_y(_view_size)

	_step_splashes(dt, cam)

	if is_instance_valid(_world_back_node):
		var world_tl := inv * Vector2.ZERO
		var world_br := inv * _view_size
		var sc := Vector2(
			(world_br.x - world_tl.x) / maxf(_view_size.x, 1.0),
			(world_br.y - world_tl.y) / maxf(_view_size.y, 1.0)
		)
		_world_back_node.global_position = world_tl
		_world_back_node.scale = sc

	for c in [_back_rain_canvas, _fg_glow_canvas, _fg_pixel_canvas]:
		if is_instance_valid(c):
			c.set("time_elapsed", _time_elapsed)
			c.set("cam_offset", cam)
			c.set("canvas_xform", xform)
			c.set("ground_y", ground_y)
			c.set("view_size", _view_size)
			c.queue_redraw()


func _resolve_deep_sky_layer() -> int:
	if owner_overlay != null and owner_overlay.has_method("resolve_sky_layer"):
		return int(owner_overlay.call("resolve_sky_layer"))
	return -100


func _build_layers() -> void:
	var a_scale := clampf(weather_intensity, 0.25, 1.0)

	# 1. Deep overcast sky darkening on layer -100 (behind clouds & mountains — matches Storm)
	_deep_sky_layer = CanvasLayer.new()
	_deep_sky_layer.name = "RainDeepSkyLayer"
	_deep_sky_layer.layer = _resolve_deep_sky_layer()
	_deep_sky_layer.follow_viewport_enabled = false
	add_child(_deep_sky_layer)

	_deep_sky_rect = ColorRect.new()
	_deep_sky_rect.name = "RainDeepOvercast"
	_deep_sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deep_sky_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_deep_sky_rect.color = Color.WHITE
	_deep_sky_rect.position = Vector2.ZERO
	_deep_sky_rect.size = _view_size

	_deep_sky_mat = ShaderMaterial.new()
	_deep_sky_mat.shader = load(RAIN_MIST_SHADER_PATH) as Shader
	_deep_sky_mat.set_shader_parameter("view_size", _view_size)
	_deep_sky_mat.set_shader_parameter("pass_role", 0.0)
	_deep_sky_mat.set_shader_parameter("intensity", a_scale)
	_deep_sky_rect.material = _deep_sky_mat
	_deep_sky_layer.add_child(_deep_sky_rect)

	# 2. Mid overcast dim over clouds & mountains on CanvasLayer -1
	_sky_layer = CanvasLayer.new()
	_sky_layer.name = "RainBackLayer"
	_sky_layer.layer = -1
	_sky_layer.follow_viewport_enabled = false
	add_child(_sky_layer)

	_sky_rect = ColorRect.new()
	_sky_rect.name = "RainOvercastSky"
	_sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sky_rect.color = Color.WHITE
	_sky_rect.position = Vector2.ZERO
	_sky_rect.size = _view_size

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(RAIN_MIST_SHADER_PATH) as Shader
	_sky_mat.set_shader_parameter("view_size", _view_size)
	_sky_mat.set_shader_parameter("pass_role", 1.0)
	_sky_mat.set_shader_parameter("intensity", a_scale)
	_sky_rect.material = _sky_mat
	_sky_layer.add_child(_sky_rect)

	# 3. Far wind-gust rain at world z_index = -5 (over hills/windmill, behind characters)
	var world_root: Node = owner_overlay.get_parent() if owner_overlay != null else null
	var mid_parent: Node = _sky_layer
	if world_root is Node2D:
		_world_back_node = Node2D.new()
		_world_back_node.name = "RainWorldBack"
		_world_back_node.z_index = -5
		_world_back_node.z_as_relative = false
		_world_back_node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_root.add_child(_world_back_node)
		mid_parent = _world_back_node

	_back_rain_canvas = _RainBackCanvas.new()
	_back_rain_canvas.name = "RainFarDrops"
	_back_rain_canvas.material = _unshaded_mat
	_back_rain_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_back_rain_canvas.owner_module = self
	mid_parent.add_child(_back_rain_canvas)

	# 3. Foreground rain, puddles, rings & crowns on SceneWeatherOverlay (CanvasLayer 1)
	_fg_glow_canvas = _RainFgGlowCanvas.new()
	_fg_glow_canvas.name = "RainFgGlows"
	_fg_glow_canvas.material = _additive_mat
	_fg_glow_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fg_glow_canvas.owner_module = self
	add_child(_fg_glow_canvas)

	_fg_pixel_canvas = _RainFgPixelCanvas.new()
	_fg_pixel_canvas.name = "RainFgPixels"
	_fg_pixel_canvas.material = _unshaded_mat
	_fg_pixel_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fg_pixel_canvas.owner_module = self
	add_child(_fg_pixel_canvas)


func _seed_drops() -> void:
	_far_drops.clear()
	_near_drops.clear()
	_splashes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40404
	var scale_n := clampf(weather_intensity, 0.35, 2.0)
	var wrap_h := _view_size.y + 80.0

	# Far rain depths 0 & 1 (rain.js LAYERS[0..1], modulated by sweeping wind gusts)
	var far0 := clampi(int(round(240.0 * scale_n)), 80, 400)
	var far1 := clampi(int(round(190.0 * scale_n)), 65, 320)
	for i in range(far0 + far1):
		var depth := 0 if i < far0 else 1
		_far_drops.append({
			"depth": depth,
			"x": rng.randf_range(0.0, _view_size.x + 120.0),
			"y": rng.randf_range(0.0, wrap_h),
			"speed": rng.randf_range(260.0, 340.0) if depth == 0 else rng.randf_range(350.0, 440.0),
			"len": 4.0 if depth == 0 else 9.0,
			"stop_above": rng.randf_range(18.0, 108.0) if depth == 0 else rng.randf_range(6.0, 56.0),
			"gust_roll": rng.randf(),
		})

	# Mid & near rain depths 2 & 3 (rain.js LAYERS[2..3], 2x game-art scale streaks)
	var mid2 := clampi(int(round(155.0 * scale_n)), 55, 260)
	var near3 := clampi(int(round(72.0 * scale_n)), 26, 140)
	for i in range(mid2 + near3):
		var depth := 2 if i < mid2 else 3
		_near_drops.append({
			"depth": depth,
			"x": rng.randf_range(0.0, _view_size.x + 140.0),
			"y": rng.randf_range(0.0, wrap_h),
			"speed": rng.randf_range(460.0, 570.0) if depth == 2 else rng.randf_range(600.0, 730.0),
			"len": 15.5 if depth == 2 else 24.0,
			"z": rng.randf_range(0.0, 3.0) if depth == 2 else rng.randf_range(2.0, 8.0),
		})


func _step_splashes(dt: float, cam: Vector2) -> void:
	var kept: Array[Dictionary] = []
	for sp in _splashes:
		var age := float(sp["age"]) + dt
		if age < float(sp["dur"]):
			sp["age"] = age
			kept.append(sp)
	_splashes = kept

	var rate := 52.0 * clampf(weather_intensity, 0.35, 2.0)
	var spawns := int(rate * dt) + (1 if _rng.randf() < fmod(rate * dt, 1.0) else 0)
	for _i in range(spawns):
		if _splashes.size() >= 68:
			break
		var wx := cam.x + _rng.randf_range(8.0, _view_size.x - 8.0)
		var base_wy := _sample_ground_world_y(wx)
		var pool := get_puddle_at(wx)
		if not pool.is_empty() and _rng.randf() < 0.72:
			_splashes.append({
				"kind": 1, # puddle rings()
				"wx": wx,
				"wy": base_wy + float(pool["dy"]),
				"x0": float(pool["x0"]),
				"x1": float(pool["x1"]),
				"age": 0.0,
				"dur": 0.68,
			})
		else:
			var near := _rng.randf() < 0.45
			var sz := _rng.randf_range(0.55, 1.0) if near else _rng.randf_range(0.22, 0.48)
			_splashes.append({
				"kind": 0, # solid pixel crown()
				"wx": wx,
				"wy": base_wy + (_rng.randf_range(2.0, 7.0) if near else _rng.randf_range(0.0, 3.0)),
				"size": sz,
				"near": near,
				"age": 0.0,
				"dur": 0.24 + 0.14 * sz,
				"d1_vx": (_rng.randf() - 0.5) * 2.0 * (24.0 + 36.0 * sz),
				"d1_vy": -(58.0 + _rng.randf() * 68.0 * (0.4 + sz)),
				"d2_vx": (_rng.randf() - 0.5) * 2.0 * (24.0 + 36.0 * sz),
				"d2_vy": -(58.0 + _rng.randf() * 68.0 * (0.4 + sz)),
			})


## Deterministic world-space puddle strips repeating cleanly every 360px across the ground.
static func get_puddles_for_tile(tile_idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var base_x := float(tile_idx) * PUDDLE_TILE_W
	for i in range(5):
		var rx := _hash_rand(tile_idx, i, 61, 4)
		var ry := _hash_rand(tile_idx, i, 62, 4)
		var rw := _hash_rand(tile_idx, i, 63, 4)
		var x0 := base_x + float(i) * 70.0 + rx * 22.0
		var w := 24.0 + rw * 36.0
		out.append({
			"idx": tile_idx * 5 + i,
			"x0": x0,
			"x1": x0 + w,
			"dy": 2.0 + floorf(ry * 3.0) * 2.0,
		})
	return out


static func get_puddle_at(wx: float) -> Dictionary:
	var tile_idx := int(floor(wx / PUDDLE_TILE_W))
	for p in get_puddles_for_tile(tile_idx):
		if wx >= float(p["x0"]) + 3.0 and wx <= float(p["x1"]) - 3.0:
			return p
	return {}


static func sample_gust(u: float, v: float) -> float:
	if _cached_gust_field.is_empty():
		return 0.5
	var x := int(floor(u))
	var y := int(floor(v))
	var fx := u - float(x)
	var fy := v - float(y)
	var x0 := x & (FIELD_W - 1)
	var x1 := (x + 1) & (FIELD_W - 1)
	var y0 := (y & (FIELD_H - 1)) * FIELD_W
	var y1 := ((y + 1) & (FIELD_H - 1)) * FIELD_W
	var a := _cached_gust_field[y0 + x0]
	var b := _cached_gust_field[y0 + x1]
	var c := _cached_gust_field[y1 + x0]
	var e := _cached_gust_field[y1 + x1]
	return a + (b - a) * fx + (c - a + (a - b - c + e) * fx) * fy


func _read_viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var s := vp.get_visible_rect().size
		if s.x > 16.0 and s.y > 16.0:
			return s
	return DEFAULT_VIEW_SIZE


func _read_canvas_xform() -> Transform2D:
	var vp := get_viewport()
	return vp.get_canvas_transform() if vp != null else Transform2D.IDENTITY


func _sample_ground_world_y(world_x: float) -> float:
	if owner_overlay != null and owner_overlay.has_method("sample_ground_world_y"):
		return float(owner_overlay.call("sample_ground_world_y", world_x))
	return 385.0


func _read_ground_screen_y(view_size: Vector2) -> float:
	if owner_overlay != null and owner_overlay.has_method("get_ground_screen_y"):
		return float(owner_overlay.call("get_ground_screen_y", view_size))
	return view_size.y - 52.0


static func _hash_rand(a: int, b: int, c: int, d: int = 0) -> float:
	var h: int = (a * 374761393 + b * 668265263 + c * 2147483647 + d * 1597334677) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	return float(h) / 2147483647.0


static func _bake_field_floats(seed_val: int, octaves: PackedInt32Array) -> PackedFloat32Array:
	var total_cells := FIELD_W * FIELD_H
	var buf := PackedFloat32Array()
	buf.resize(total_cells)
	buf.fill(0.0)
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
	for i in range(total_cells):
		buf[i] /= norm_total
	return buf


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
	if _cached_gust_field.is_empty():
		_cached_gust_field = _bake_field_floats(25, PackedInt32Array([4, 8, 16]))


class _RainBackCanvas extends Node2D:
	var owner_module: Rain1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw() -> void:
		if owner_module == null:
			return
		var dir := Vector2(SLANT, 1.0).normalized()
		var sweep := (256.0 * fposmod(time_elapsed, LOOP_DURATION)) / LOOP_DURATION
		var span_x := view_size.x + 120.0
		var wrap_h := view_size.y + 80.0
		for d in owner_module._far_drops:
			var depth: int = int(d["depth"])
			var sp: float = d["speed"]
			var l: float = d["len"]
			var par := 0.25 if depth == 0 else 0.45
			var px := fposmod(float(d["x"]) + time_elapsed * sp * SLANT - cam_offset.x * par, span_x) - 60.0
			# Exact rain.js sweeping wind-gust modulation
			var gust_v := Rain1To1WeatherModule.sample_gust((px + cam_offset.x * par) * 0.6 + sweep, 9.0 + float(depth) * 40.0)
			if float(d["gust_roll"]) > 0.42 + 1.3 * (gust_v - 0.32):
				continue
			var py := fposmod(float(d["y"]) + time_elapsed * sp - cam_offset.y * par, wrap_h) - 24.0
			var max_y := ground_y - float(d["stop_above"])
			var head := Vector2(px, py)
			var tail := head - dir * l
			if tail.y > max_y or py < -28.0:
				continue
			if head.y > max_y:
				head -= dir * ((head.y - max_y) / maxf(dir.y, 0.001))
			var fade := clampf((max_y - head.y) / 28.0, 0.22, 1.0)
			var seg_len := head.distance_to(tail)
			if seg_len < 0.8:
				continue
			var head_s := head.floor() + Vector2(0.5, 0.5)
			var tail_s := head_s - dir * seg_len
			if depth == 0:
				draw_line(tail_s, head_s, Color(C3.r, C3.g, C3.b, fade * 0.85), 1.0)
			else:
				var mid_s := head_s - dir * (seg_len * 0.48)
				draw_line(tail_s, mid_s, Color(C2.r, C2.g, C2.b, fade * 0.72), 1.0)
				draw_line(mid_s, head_s, Color(C3.r, C3.g, C3.b, fade), 1.0)
				draw_rect(Rect2(head.floor(), Vector2(1.0, 1.0)), Color(C4.r, C4.g, C4.b, fade))


class _RainFgGlowCanvas extends Node2D:
	var owner_module: Rain1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw_glow(pos: Vector2, radius: float, col: Color, alpha: float) -> void:
		if alpha <= 0.004 or radius < 1.0:
			return
		var r := Vector2(radius, radius)
		draw_texture_rect(Rain1To1WeatherModule._glow_tex, Rect2(pos - r, r * 2.0), false, Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0)))

	func _draw() -> void:
		if owner_module == null:
			return
		# 1. Near drop soft glints (rain.js line 83)
		var span_x := view_size.x + 140.0
		var wrap_h := view_size.y + 80.0
		for d in owner_module._near_drops:
			if int(d["depth"]) != 3:
				continue
			var sp: float = d["speed"]
			var px := fposmod(float(d["x"]) + time_elapsed * sp * SLANT - cam_offset.x, span_x) - 70.0
			var py := fposmod(float(d["y"]) + time_elapsed * sp - cam_offset.y, wrap_h) - 24.0
			if py > ground_y + float(d["z"]) or py < -10.0:
				continue
			_draw_glow(Vector2(px, py - 2.0), 5.5, C5, 0.16)

		# 2. Puddle sliding glint blooms (rain.js line 137)
		if ground_y < view_size.y + 24.0 and ground_y > -24.0:
			var t := fposmod(time_elapsed, LOOP_DURATION)
			var t0 := int(floor((cam_offset.x - 40.0) / PUDDLE_TILE_W))
			var t1 := int(floor((cam_offset.x + view_size.x + 40.0) / PUDDLE_TILE_W))
			var base_wy := owner_module._sample_ground_world_y(cam_offset.x + view_size.x * 0.5)
			for tile_idx in range(t0, t1 + 1):
				for p in Rain1To1WeatherModule.get_puddles_for_tile(tile_idx):
					var x0: float = p["x0"]
					var x1: float = p["x1"]
					var gx := x0 + 4.0 + (x1 - x0 - 8.0) * (0.5 + 0.5 * sin((TAU * t) / LOOP_DURATION + float(p["idx"]) * 1.9))
					var pt := canvas_xform * Vector2(gx, base_wy + float(p["dy"]))
					if pt.x >= -12.0 and pt.x <= view_size.x + 12.0:
						_draw_glow(pt, 6.0, C5, 0.28)

		# 3. Near splash crown impact glow (rain.js line 94)
		for sp in owner_module._splashes:
			if int(sp["kind"]) == 0 and bool(sp["near"]) and float(sp["age"]) < 0.11:
				var pt := canvas_xform * Vector2(float(sp["wx"]), float(sp["wy"]))
				if pt.y >= -16.0 and pt.y <= view_size.y + 16.0:
					_draw_glow(pt + Vector2(0.0, -2.0), 7.5, C5, 0.34 * (1.0 - float(sp["age"]) / 0.11))


class _RainFgPixelCanvas extends Node2D:
	var owner_module: Rain1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw() -> void:
		if owner_module == null:
			return

		# 1. World-locked wet-ground puddle strips + sliding sky glints at 2x pixel-art scale
		if ground_y < view_size.y + 24.0 and ground_y > -24.0:
			var t := fposmod(time_elapsed, LOOP_DURATION)
			var t0 := int(floor((cam_offset.x - 40.0) / PUDDLE_TILE_W))
			var t1 := int(floor((cam_offset.x + view_size.x + 40.0) / PUDDLE_TILE_W))
			var base_wy := owner_module._sample_ground_world_y(cam_offset.x + view_size.x * 0.5)
			for tile_idx in range(t0, t1 + 1):
				for p in Rain1To1WeatherModule.get_puddles_for_tile(tile_idx):
					var x0: float = p["x0"]
					var x1: float = p["x1"]
					var wy := base_wy + float(p["dy"])
					var p0 := canvas_xform * Vector2(x0, wy)
					var p1 := canvas_xform * Vector2(x1, wy)
					if p1.x < -4.0 or p0.x > view_size.x + 4.0:
						continue
					var sx0 := floorf(p0.x / ART_PX) * ART_PX
					var sx1 := floorf(p1.x / ART_PX) * ART_PX
					var sy := floorf(p0.y / ART_PX) * ART_PX
					draw_rect(Rect2(sx0, sy, maxf(ART_PX, sx1 - sx0), ART_PX), Color(C3.r, C3.g, C3.b, 0.72))
					if sx1 - sx0 > ART_PX * 3.0:
						draw_rect(Rect2(sx0 + ART_PX * 2.0, sy, sx1 - sx0 - ART_PX * 4.0, ART_PX), Color(C4.r, C4.g, C4.b, 0.84))
					var gx := x0 + 4.0 + (x1 - x0 - 8.0) * (0.5 + 0.5 * sin((TAU * t) / LOOP_DURATION + float(p["idx"]) * 1.9))
					var gp := canvas_xform * Vector2(gx, wy)
					draw_rect(Rect2(floorf(gp.x / ART_PX) * ART_PX, sy, ART_PX, ART_PX), C6)

		# 2. Mid & near rain drops (CONSTANT wrap_h, straight collinear tapered streaks, clipped at true ground)
		var dir := Vector2(SLANT, 1.0).normalized()
		var span_x := view_size.x + 140.0
		var wrap_h := view_size.y + 80.0
		for d in owner_module._near_drops:
			var depth: int = int(d["depth"])
			var sp: float = d["speed"]
			var l: float = d["len"]
			var par := 0.78 if depth == 2 else 1.0
			var px := fposmod(float(d["x"]) + time_elapsed * sp * SLANT - cam_offset.x * par, span_x) - 70.0
			var py := fposmod(float(d["y"]) + time_elapsed * sp - cam_offset.y * par, wrap_h) - 24.0
			var max_y := ground_y + float(d["z"])
			var head := Vector2(px, py)
			var tail := head - dir * l
			if tail.y > max_y or py < -30.0:
				continue
			if head.y > max_y:
				head -= dir * ((head.y - max_y) / maxf(dir.y, 0.001))
			var seg_len := head.distance_to(tail)
			if seg_len < 1.0:
				continue
			var head_s := head.floor() + Vector2(0.5, 0.5)
			var mid_s := head_s - dir * (seg_len * 0.46)
			var tail_s := head_s - dir * seg_len
			if depth == 2:
				draw_line(tail_s, mid_s, Color(C3.r, C3.g, C3.b, 0.65), 1.0)
				draw_line(mid_s, head_s, C4, 1.0)
				draw_rect(Rect2(head.floor(), Vector2(1.0, 1.0)), C5)
			else:
				draw_line(tail_s, mid_s, Color(C3.r, C3.g, C3.b, 0.72), 1.5)
				draw_line(mid_s, head_s, C5, 1.5)
				draw_rect(Rect2(head.floor(), Vector2(ART_PX, ART_PX)), C7)

		# 3. World-locked edge-on puddle rings() & solid pixel splash crowns() at 2x pixel-art scale
		for sp in owner_module._splashes:
			var pt := canvas_xform * Vector2(float(sp["wx"]), float(sp["wy"]))
			if pt.x < -24.0 or pt.x > view_size.x + 24.0 or pt.y < -24.0 or pt.y > view_size.y + 24.0:
				continue
			var age: float = sp["age"]
			var sx := floorf(pt.x / ART_PX) * ART_PX
			var sz := floorf(pt.y / ART_PX) * ART_PX
			if int(sp["kind"]) == 1:
				var p_left := (canvas_xform * Vector2(float(sp["x0"]), float(sp["wy"]))).x
				var p_right := (canvas_xform * Vector2(float(sp["x1"]), float(sp["wy"]))).x
				if age < 0.055:
					draw_rect(Rect2(sx, sz, ART_PX, ART_PX), C7)
				for r in range(2):
					var a := age - float(r) * 0.16
					var u := a / 0.50
					if u <= 0.0 or u >= 1.0:
						continue
					var w := roundf(1.0 + 7.0 * sqrt(u))
					var rc := C6 if (u < 0.4 and r == 0) else C5
					var dash_len := 2 if u < 0.6 else 1
					for side: float in [-1.0, 1.0]:
						for dd in range(dash_len):
							var rx: float = sx + side * (w - float(dd)) * ART_PX
							if rx > p_left and rx < p_right:
								draw_rect(Rect2(rx, sz, ART_PX, ART_PX), rc)
			else:
				var size: float = sp["size"]
				var dur: float = sp["dur"]
				var u := age / dur
				if u >= 1.0:
					continue
				if age < 0.105:
					var up := 1 if age < 0.035 else (2 if age < 0.070 else (3 if size > 0.5 else 2))
					var max_d := mini(up, 3 if size > 0.5 else 1)
					draw_rect(Rect2(sx, sz - ART_PX, ART_PX, ART_PX), Color.WHITE if age < 0.055 else C6)
					for dd in range(1, max_d + 1):
						var lift := float(dd - 1) * ART_PX if dd > 1 else 0.0
						var ac := C6 if dd == 1 else C4
						draw_rect(Rect2(sx - float(dd) * ART_PX, sz - ART_PX - lift, ART_PX, ART_PX), ac)
						draw_rect(Rect2(sx + float(dd) * ART_PX, sz - ART_PX - lift, ART_PX, ART_PX), ac)
				if u > 0.15:
					var w := int(round(1.0 + (1.5 + 3.5 * size) * sqrt(u)))
					var gap := maxi(0, w - 2) if u > 0.55 else -1
					for dd in range(-w, w + 1):
						if absi(dd) > gap:
							var dc := C6 if (absi(dd) >= w - 1 and u < 0.6) else C4
							draw_rect(Rect2(sx + float(dd) * ART_PX, sz, ART_PX, ART_PX), dc)
				if age < 0.30:
					var nd := 2 if size > 0.5 else 1
					for di in range(nd):
						var dvx: float = sp["d1_vx"] if di == 0 else sp["d2_vx"]
						var dvy: float = sp["d1_vy"] if di == 0 else sp["d2_vy"]
						var dy := sz - ART_PX + dvy * age + 475.0 * age * age
						if dy < sz - 0.5:
							var dx := sx + dvx * age
							draw_rect(Rect2(floorf(dx / ART_PX) * ART_PX, floorf(dy / ART_PX) * ART_PX, ART_PX, ART_PX), Color.WHITE if age < 0.1 else C6)
