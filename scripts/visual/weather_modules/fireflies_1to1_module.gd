class_name Fireflies1To1WeatherModule
extends Node2D

## Modular 1:1 native-pixel port of patch-gg/pixelfx weather/fireflies.js (MIT).
## Omits the standalone dark night haze and painted grass strip so the genuine
## 3-depth fireflies (near ones with dark bodies, 30fps beating wings, double-
## pulse glow rhythms, glowing motion trails, cross glints, and quadratic bloom)
## drift organically over the scene's real meadow and scenery.

const DEFAULT_VIEW_SIZE := Vector2(754.0, 496.0)
const LOOP_DURATION := 12.0

# Exact fireflies.js palette C[0..5]
const C0 := Color("#2a3a10")
const C1 := Color("#5a7a1a")
const C2 := Color("#9ad02a")
const C3 := Color("#d6ff5a")
const C4 := Color("#f4ffb8")
const C5 := Color("#ffffff")

static var _glow_tex: ImageTexture
static var _unshaded_mat: CanvasItemMaterial
static var _additive_mat: CanvasItemMaterial

var owner_overlay: Node
var weather_intensity: float = 1.0
var _time_elapsed: float = 0.0
var _view_size: Vector2 = DEFAULT_VIEW_SIZE
var _flies: Array[Dictionary] = []

var _glow_layer: _FireflyGlowCanvas
var _pixel_layer: _FireflyPixelCanvas


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_shared_resources()
	_view_size = _read_viewport_size()
	_build_layers()
	_seed_flies()


func configure(new_intensity: float) -> void:
	weather_intensity = clampf(new_intensity, 0.1, 2.5)
	_seed_flies()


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
		_seed_flies()

	var cam := _read_cam_offset()
	var ground_y := _read_ground_screen_y(_view_size)
	if _glow_layer != null:
		_glow_layer.time_elapsed = _time_elapsed
		_glow_layer.cam_offset = cam
		_glow_layer.ground_y = ground_y
		_glow_layer.view_size = _view_size
		_glow_layer.queue_redraw()
	if _pixel_layer != null:
		_pixel_layer.time_elapsed = _time_elapsed
		_pixel_layer.cam_offset = cam
		_pixel_layer.ground_y = ground_y
		_pixel_layer.view_size = _view_size
		_pixel_layer.queue_redraw()


func _build_layers() -> void:
	_glow_layer = _FireflyGlowCanvas.new()
	_glow_layer.name = "FireflyGlows"
	_glow_layer.material = _additive_mat
	_glow_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glow_layer.owner_module = self
	add_child(_glow_layer)

	_pixel_layer = _FireflyPixelCanvas.new()
	_pixel_layer.name = "FireflyPixels"
	_pixel_layer.material = _unshaded_mat
	_pixel_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pixel_layer.owner_module = self
	add_child(_pixel_layer)


func _seed_flies() -> void:
	_flies.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20202
	# Proportional to fireflies.js (32 flies across 320px -> ~56 across 754px)
	var base_count := int(round((_view_size.x / 320.0) * 24.0 * clampf(weather_intensity, 0.35, 2.0)))
	var total := clampi(base_count, 24, 110)
	var far_cut := int(round(float(total) * 0.44))
	var mid_cut := int(round(float(total) * 0.81))

	for i in range(total):
		var depth := 0 if i < far_cut else (1 if i < mid_cut else 2)
		var k := 0.5 if depth == 0 else (0.8 if depth == 1 else 1.0)
		var par := 0.38 if depth == 0 else (0.68 if depth == 1 else 0.95)
		var max_alt := 95.0 if depth == 2 else 185.0
		_flies.append({
			"id": i,
			"depth": depth,
			"k": k,
			"parallax": par,
			"cx": rng.randf_range(0.0, _view_size.x + 64.0),
			"alt": 12.0 + rng.randf() * max_alt,
			"ax": (14.0 + rng.randf() * 26.0) * k,
			"ay": (8.0 + rng.randf() * 14.0) * k,
			"n1": float(1 + rng.randi_range(0, 1)),
			"n2": float(1 + rng.randi_range(0, 2)),
			"ph1": rng.randf_range(0.0, TAU),
			"ph2": rng.randf_range(0.0, TAU),
			"per": LOOP_DURATION / float(3 + rng.randi_range(0, 3)),
			"u_off": rng.randf(),
			"two": rng.randf() < 0.35,
			"noise_ph1": rng.randf_range(0.0, TAU),
			"noise_ph2": rng.randf_range(0.0, TAU),
			"noise_ph3": rng.randf_range(0.0, TAU),
			"noise_ph4": rng.randf_range(0.0, TAU),
		})


func eval_fly_pos(f: Dictionary, t: float, cam: Vector2, ground_y: float, view_size: Vector2) -> Vector2:
	var k: float = f["k"]
	var par: float = f["parallax"]
	var span_x := view_size.x + 64.0
	var wander_x: float = (
		float(f["ax"]) * sin((TAU * float(f["n1"]) * t) / LOOP_DURATION + float(f["ph1"]))
		+ 6.5 * k * sin((TAU * t) / LOOP_DURATION + float(f["noise_ph1"]))
		+ 3.5 * k * sin((TAU * 2.0 * t) / LOOP_DURATION + float(f["noise_ph2"]))
	)
	var wander_y: float = (
		float(f["ay"]) * sin((TAU * float(f["n2"]) * t) / LOOP_DURATION + float(f["ph2"]))
		+ 4.0 * k * sin((TAU * t) / LOOP_DURATION + float(f["noise_ph3"]))
		+ 2.0 * k * sin((TAU * 3.0 * t) / LOOP_DURATION + float(f["noise_ph4"]))
	)
	var x := fposmod(float(f["cx"]) + wander_x - cam.x * par, span_x) - 32.0
	var y := ground_y - float(f["alt"]) + wander_y
	return Vector2(x, y)


static func eval_fly_glow(f: Dictionary, t: float) -> float:
	var per: float = f["per"]
	var u := fposmod(t / per + float(f["u_off"]), 1.0)
	var g := _pulse(u)
	if bool(f["two"]):
		g = maxf(g, _pulse(fposmod(u - 0.22, 1.0)) * 0.8)
	return g


static func _pulse(v: float) -> float:
	if v < 0.06:
		return v / 0.06
	if v < 0.14:
		return 1.0
	if v < 0.40:
		return 1.0 - (v - 0.14) / 0.26
	return 0.0


func _read_viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var s := vp.get_visible_rect().size
		if s.x > 16.0 and s.y > 16.0:
			return s
	return DEFAULT_VIEW_SIZE


func _read_cam_offset() -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2.ZERO
	return vp.get_canvas_transform().affine_inverse() * Vector2.ZERO


func _read_ground_screen_y(view_size: Vector2) -> float:
	if owner_overlay != null and owner_overlay.has_method("get_ground_screen_y"):
		return float(owner_overlay.call("get_ground_screen_y", view_size))
	return view_size.y - 52.0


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
		# Exact quadratic radial falloff (1 - d)^2 matching pixelfx _lib.js glow()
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


class _FireflyGlowCanvas extends Node2D:
	var owner_module: Fireflies1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw_glow(pos: Vector2, radius: float, col: Color, alpha: float) -> void:
		if alpha <= 0.004 or radius < 1.0:
			return
		var r := Vector2(radius, radius)
		draw_texture_rect(
			Fireflies1To1WeatherModule._glow_tex,
			Rect2(pos - r, r * 2.0),
			false,
			Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0))
		)

	func _draw() -> void:
		if owner_module == null:
			return
		for f in owner_module._flies:
			var g := Fireflies1To1WeatherModule.eval_fly_glow(f, time_elapsed)
			if g < 0.04:
				continue
			var pos := owner_module.eval_fly_pos(f, time_elapsed, cam_offset, ground_y, view_size)
			if pos.y < -36.0 or pos.y > view_size.y + 36.0:
				continue
			var depth: int = int(f["depth"])
			if depth == 0:
				_draw_glow(pos, 6.0, C2, 0.45 * g)
			elif depth == 1:
				_draw_glow(pos, 9.0, C2, 0.50 * g)
				_draw_glow(pos, 3.5, C4, 0.50 * g)
			else:
				_draw_glow(pos, 26.0, C2, 0.42 * g)
				_draw_glow(pos, 10.0, C4, 0.50 * g)
				_draw_glow(pos, 4.0, C5, 0.55 * g)


class _FireflyPixelCanvas extends Node2D:
	var owner_module: Fireflies1To1WeatherModule
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE

	func _draw() -> void:
		if owner_module == null:
			return
		var wing_col := C1.lerp(Color.WHITE, 0.4)
		var beat := int(floor(time_elapsed * 30.0)) & 1
		var glint_dirs: Array[Vector2] = [
			Vector2(0.0, -2.0),
			Vector2(0.0, 2.0),
			Vector2(-2.0, 0.0),
			Vector2(2.0, 0.0),
		]

		for f in owner_module._flies:
			var depth: int = int(f["depth"])
			var g := Fireflies1To1WeatherModule.eval_fly_glow(f, time_elapsed)
			var pos := owner_module.eval_fly_pos(f, time_elapsed, cam_offset, ground_y, view_size)
			if pos.y < -16.0 or pos.y > view_size.y + 16.0:
				continue
			var px := roundf(pos.x)
			var py := roundf(pos.y)

			if depth == 0:
				if g < 0.08:
					continue
				var c0 := C4 if g > 0.6 else C3
				draw_rect(Rect2(px, py, 1.0, 1.0), Color(c0.r, c0.g, c0.b, minf(1.0, g * 1.6)))
				continue

			# Short trail of light where it has just been while lit (fireflies.js lines 73-77)
			if g > 0.3:
				for j in range(1, 5):
					var tp := owner_module.eval_fly_pos(f, time_elapsed - float(j) * 0.05, cam_offset, ground_y, view_size)
					if absf(tp.x - pos.x) < 40.0:
						var ta := clampf((g - 0.3) * (1.0 - float(j) / 5.0) * 1.3, 0.0, 1.0)
						draw_rect(Rect2(roundf(tp.x), roundf(tp.y), 1.0, 1.0), Color(C2.r, C2.g, C2.b, ta))

			if depth == 1:
				var c1 := C5 if g > 0.5 else (C3 if g > 0.15 else C1)
				draw_rect(Rect2(px, py, 1.0, 1.0), c1)
				if g > 0.4:
					draw_rect(Rect2(px, py + 1.0, 1.0, 1.0), C2)
				continue

			# Near firefly: dark body, animated 30fps wings, glowing tail lantern & peak glint
			var next_pos := owner_module.eval_fly_pos(f, time_elapsed + 0.05, cam_offset, ground_y, view_size)
			var dx := next_pos.x - pos.x
			var dir := 1.0 if (dx >= 0.0 or dx < -100.0) else -1.0
			draw_rect(Rect2(px + dir, py, 1.0, 1.0), C0)
			draw_rect(Rect2(px + dir * 2.0, py, 1.0, 1.0), C0)
			var wing_y := py - 1.0 - float(beat)
			draw_rect(Rect2(px, wing_y, 1.0, 1.0), Color(wing_col.r, wing_col.g, wing_col.b, 0.7))
			draw_rect(Rect2(px + dir, wing_y, 1.0, 1.0), Color(wing_col.r, wing_col.g, wing_col.b, 0.7))
			draw_rect(Rect2(px, py, 1.0, 1.0), C5 if g > 0.3 else C1)
			draw_rect(Rect2(px - dir, py, 1.0, 1.0), C4 if g > 0.5 else (C3 if g > 0.15 else C1))
			if g > 0.6:
				draw_rect(Rect2(px - dir, py + 1.0, 1.0, 1.0), C3)
			if g > 0.7:
				var ga := clampf((g - 0.7) * 3.0, 0.0, 1.0)
				var gc := Color(C3.r, C3.g, C3.b, ga)
				for off in glint_dirs:
					draw_rect(Rect2(px - dir + off.x, py + off.y, 1.0, 1.0), gc)
