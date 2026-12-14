class_name Storm1To1WeatherModule
extends Node2D

## Modular 1:1 native-pixel port of patch-gg/pixelfx weather/storm.js (MIT)
## with no cloud deck, a darkened moody storm sky, and 3-layer depth:
##   1. Deep Sky layer (CanvasLayer on sky layer -100 -> ABOVE BaseSky/StarLayer,
##      BEHIND CloudLayer, MountainLayer, foothills, windmill, trees, house, player):
##      - Dark storm sky wash + horizon flash glow.
##      - Distant background forked lightning bolts striking behind the mountains!
##   2. Mid Atmosphere layer (CanvasLayer on layer -1 -> ABOVE CloudLayer/Mountains,
##      BEHIND layer 0 windmill, trees, house, ground, player):
##      - Overcast storm dimming + slanted wind-gust rain veil catching flashes.
##      - Far depth slanted rain falling behind scenery.
##   3. Foreground layer (on SceneWeatherOverlay, layer = 1 -> ABOVE world &
##      player, BELOW HUD):
##      - World-locked stepped leader + recursive forked double-flash bolt
##        striking down to the real terrain ground.
##      - World-locked ground strike flash, skittering floor arcs, bouncing
##        sparks & steam vapour.
##      - Near driving 3-tone world-tracked rain (constant wrap height so
##        jumping never teleports drops) clipped cleanly at the real ground.
##      - World-locked pixel splash crowns, expanding puddle rings & droplets
##        planted on the real ground + feathered wet-ground mist.

const STORM_SKY_SHADER_PATH := "res://scripts/visual/weather_modules/storm_deck_1to1.gdshader"
const DEFAULT_VIEW_SIZE := Vector2(754.0, 496.0)
const LOOP_DURATION := 10.0
const SLANT := 0.42
const FIELD_W := 256
const FIELD_H := 128

# Foreground main strike timing (10s storm rhythm)
const T_LEAD := 2.62
const T1 := 3.00
const T2 := 3.30

# Exact storm.js palette C[0..7] & V[0..5]
const C0 := Color("#09080f")
const C1 := Color("#121120")
const C2 := Color("#1b1a30")
const C3 := Color("#262541")
const C4 := Color("#363a5c")
const C5 := Color("#4f5d8c")
const C6 := Color("#7790c6")
const C7 := Color("#c2d6ff")

const V0 := Color("#2a1a6e")
const V1 := Color("#4835c2")
const V2 := Color("#6a6cff")
const V3 := Color("#78b8ff")
const V4 := Color("#c6ebff")
const V5 := Color("#ffffff")

const F1_ENV: Array[float] = [1.0, 0.62, 0.95, 0.40, 0.70, 0.22]
const F2_ENV: Array[float] = [0.92, 0.50, 0.80, 0.30, 0.12]
const DIST_ENV: Array[float] = [0.85, 0.42, 0.95, 0.35, 0.55, 0.18, 0.08]

static var _cached_field_tex: ImageTexture
static var _glow_tex: ImageTexture
static var _unshaded_mat: CanvasItemMaterial
static var _additive_mat: CanvasItemMaterial

var owner_overlay: Node
var weather_intensity: float = 1.0
var _time_elapsed: float = 0.0
var _view_size: Vector2 = DEFAULT_VIEW_SIZE
var _cycle_index: int = -1

# Foreground main bolt in WORLD coordinates (stays planted on the ground!)
var _bolt_wx0: float = 520.0
var _bolt_wy0: float = -80.0
var _bolt_wx1: float = 496.0
var _bolt_wy1: float = 387.0
var _bolt_screen_x0: float = 520.0
var _bolt_screen_x1: float = 496.0
var _bolt_paths_1: Array[Dictionary] = []
var _bolt_paths_2: Array[Dictionary] = []
var _bolt_built_for_cycle: bool = false

# Distant background lightning events (rendered on DeepSkyLayer behind mountains!)
# Each entry: { "t0": float, "x0": float, "x1": float, "y1": float, "scale": float, "paths": Array[Dictionary] }
var _distant_bolts: Array[Dictionary] = []

# World-space impact sparks, steam vapour, and puddle splashes
var _sparks: Array[Dictionary] = []
var _vapours: Array[Dictionary] = []
var _stroke1_triggered: bool = false
var _stroke2_triggered: bool = false

# Far & near rain particle slots
var _far_drops: Array[Dictionary] = []
var _near_drops: Array[Dictionary] = []
var _splashes: Array[Dictionary] = []

# Layer 1 (Deep Sky behind mountains): sky darkening + distant background lightning
var _deep_sky_layer: CanvasLayer
var _deep_sky_rect: ColorRect
var _deep_sky_mat: ShaderMaterial
var _deep_glow_canvas: _StormDistantGlowCanvas
var _deep_pixel_canvas: _StormDistantPixelCanvas

# Layer 2 (Mid Atmosphere behind world): storm overcast gust veil + far rain
var _mid_sky_layer: CanvasLayer
var _mid_veil_rect: ColorRect
var _mid_veil_mat: ShaderMaterial
var _mid_rain_canvas: _StormFarRainCanvas

# Layer 3 (Foreground on SceneWeatherOverlay layer = 1)
var _fg_glow_canvas: _StormFgGlowCanvas
var _fg_pixel_canvas: _StormFgPixelCanvas
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_shared_resources()
	_rng.seed = 50505
	_view_size = _read_viewport_size()
	_build_layers()
	_seed_rain()
	_prepare_cycle(0, _read_cam_offset())


func cleanup() -> void:
	visible = false
	for layer_node in [_deep_sky_layer, _mid_sky_layer]:
		if is_instance_valid(layer_node):
			layer_node.visible = false


func configure(new_intensity: float) -> void:
	weather_intensity = clampf(new_intensity, 0.1, 2.5)
	var a_scale := clampf(weather_intensity, 0.25, 1.0)
	if _deep_sky_mat != null:
		_deep_sky_mat.set_shader_parameter("intensity", a_scale)
	if _mid_veil_mat != null:
		_mid_veil_mat.set_shader_parameter("intensity", a_scale)
	_seed_rain()


func set_weather_clock(elapsed_seconds: float) -> void:
	_time_elapsed = maxf(elapsed_seconds, 0.0)
	var cyc_idx := int(floor(_time_elapsed / LOOP_DURATION))
	var t := fposmod(_time_elapsed, LOOP_DURATION)
	_prepare_cycle(cyc_idx, _read_cam_offset())
	# Avoid firing a stale mid-cycle lightning strike burst immediately on scene entry.
	_bolt_built_for_cycle = t >= T_LEAD
	_stroke1_triggered = t >= T1
	_stroke2_triggered = t >= T2


static func release_shared_resources() -> void:
	_cached_field_tex = null
	_glow_tex = null
	_unshaded_mat = null
	_additive_mat = null


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	_time_elapsed += dt

	var cur := _read_viewport_size()
	if not cur.is_equal_approx(_view_size):
		_view_size = cur
		for rect in [_deep_sky_rect, _mid_veil_rect]:
			if rect != null:
				rect.size = _view_size
		for mat in [_deep_sky_mat, _mid_veil_mat]:
			if mat != null:
				mat.set_shader_parameter("view_size", _view_size)
		_seed_rain()

	var xform := _read_canvas_xform()
	var cam := xform.affine_inverse() * Vector2.ZERO
	var ground_y := _read_ground_screen_y(_view_size)
	var cyc_idx := int(floor(_time_elapsed / LOOP_DURATION))
	var t := fposmod(_time_elapsed, LOOP_DURATION)
	if cyc_idx != _cycle_index:
		_prepare_cycle(cyc_idx, cam)

	# Build the foreground lightning channel right as the leader begins so it always
	# strikes inside the current view, then stays 100% world-locked on the ground!
	if t >= T_LEAD and not _bolt_built_for_cycle:
		_build_foreground_strike(cyc_idx, cam)

	_bolt_screen_x0 = (xform * Vector2(_bolt_wx0, _bolt_wy0)).x
	_bolt_screen_x1 = (xform * Vector2(_bolt_wx1, _bolt_wy1)).x

	if t >= T1 and not _stroke1_triggered:
		_stroke1_triggered = true
		_spawn_strike_burst(48, 1.0)
	if t >= T2 and not _stroke2_triggered:
		_stroke2_triggered = true
		_spawn_strike_burst(18, 0.72)

	_step_particles(dt, cam)

	var flash_k := eval_flash_at(t)
	var dist_info := _eval_strongest_distant(t, cam.x)
	var dist_x: float = dist_info.x
	var dist_k: float = dist_info.y

	for mat in [_deep_sky_mat, _mid_veil_mat]:
		if mat != null:
			mat.set_shader_parameter("time_sec", _time_elapsed)
			mat.set_shader_parameter("cam_x", cam.x)
			mat.set_shader_parameter("bolt_x", _bolt_screen_x0)
			mat.set_shader_parameter("flash_k", flash_k)
			mat.set_shader_parameter("distant_x", dist_x)
			mat.set_shader_parameter("distant_k", dist_k)

	_sync_canvas(_deep_glow_canvas, t, cam, xform, ground_y, flash_k, dist_k)
	_sync_canvas(_deep_pixel_canvas, t, cam, xform, ground_y, flash_k, dist_k)
	_sync_canvas(_mid_rain_canvas, t, cam, xform, ground_y, flash_k, dist_k)
	_sync_canvas(_fg_glow_canvas, t, cam, xform, ground_y, flash_k, dist_k)
	_sync_canvas(_fg_pixel_canvas, t, cam, xform, ground_y, flash_k, dist_k)


func _sync_canvas(c: Node2D, t: float, cam: Vector2, xform: Transform2D, ground_y: float, flash_k: float, dist_k: float) -> void:
	if c == null:
		return
	c.set("cycle_t", t)
	c.set("time_elapsed", _time_elapsed)
	c.set("cam_offset", cam)
	c.set("canvas_xform", xform)
	c.set("ground_y", ground_y)
	c.set("view_size", _view_size)
	c.set("flash_k", flash_k)
	c.set("distant_k", dist_k)
	c.queue_redraw()


func _build_layers() -> void:
	var a_scale := clampf(weather_intensity, 0.25, 1.0)
	var sky_layer_idx := _resolve_deep_sky_layer()

	# 1. Deep Sky Layer (-100 in realtest1): BEHIND clouds, mountains, hills, trees, house, player!
	_deep_sky_layer = CanvasLayer.new()
	_deep_sky_layer.name = "StormDeepSkyLayer"
	_deep_sky_layer.layer = sky_layer_idx
	_deep_sky_layer.follow_viewport_enabled = false
	add_child(_deep_sky_layer)

	_deep_sky_rect = ColorRect.new()
	_deep_sky_rect.name = "StormSkyDarken"
	_deep_sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deep_sky_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_deep_sky_rect.color = Color.WHITE
	_deep_sky_rect.position = Vector2.ZERO
	_deep_sky_rect.size = _view_size

	_deep_sky_mat = ShaderMaterial.new()
	_deep_sky_mat.shader = load(STORM_SKY_SHADER_PATH) as Shader
	_deep_sky_mat.set_shader_parameter("field_tex", _cached_field_tex)
	_deep_sky_mat.set_shader_parameter("view_size", _view_size)
	_deep_sky_mat.set_shader_parameter("layer_role", 0.0)
	_deep_sky_mat.set_shader_parameter("intensity", a_scale)
	_deep_sky_rect.material = _deep_sky_mat
	_deep_sky_layer.add_child(_deep_sky_rect)

	_deep_glow_canvas = _StormDistantGlowCanvas.new()
	_deep_glow_canvas.name = "StormDistantGlows"
	_deep_glow_canvas.material = _additive_mat
	_deep_glow_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_deep_glow_canvas.owner_module = self
	_deep_sky_layer.add_child(_deep_glow_canvas)

	_deep_pixel_canvas = _StormDistantPixelCanvas.new()
	_deep_pixel_canvas.name = "StormDistantBolts"
	_deep_pixel_canvas.material = _unshaded_mat
	_deep_pixel_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_deep_pixel_canvas.owner_module = self
	_deep_sky_layer.add_child(_deep_pixel_canvas)

	# 2. Mid Atmosphere Layer (-1): ABOVE clouds/mountains (dims them stormy), BEHIND world scenery!
	_mid_sky_layer = CanvasLayer.new()
	_mid_sky_layer.name = "StormSkyLayer"
	_mid_sky_layer.layer = -1
	_mid_sky_layer.follow_viewport_enabled = false
	add_child(_mid_sky_layer)

	_mid_veil_rect = ColorRect.new()
	_mid_veil_rect.name = "StormOvercastVeil"
	_mid_veil_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mid_veil_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mid_veil_rect.color = Color.WHITE
	_mid_veil_rect.position = Vector2.ZERO
	_mid_veil_rect.size = _view_size

	_mid_veil_mat = ShaderMaterial.new()
	_mid_veil_mat.shader = load(STORM_SKY_SHADER_PATH) as Shader
	_mid_veil_mat.set_shader_parameter("field_tex", _cached_field_tex)
	_mid_veil_mat.set_shader_parameter("view_size", _view_size)
	_mid_veil_mat.set_shader_parameter("layer_role", 1.0)
	_mid_veil_mat.set_shader_parameter("intensity", a_scale)
	_mid_veil_rect.material = _mid_veil_mat
	_mid_sky_layer.add_child(_mid_veil_rect)

	_mid_rain_canvas = _StormFarRainCanvas.new()
	_mid_rain_canvas.name = "StormFarRain"
	_mid_rain_canvas.material = _unshaded_mat
	_mid_rain_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mid_rain_canvas.owner_module = self
	_mid_sky_layer.add_child(_mid_rain_canvas)

	# 3. Foreground Canvases (on SceneWeatherOverlay layer = 1)
	_fg_glow_canvas = _StormFgGlowCanvas.new()
	_fg_glow_canvas.name = "StormFgGlows"
	_fg_glow_canvas.material = _additive_mat
	_fg_glow_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fg_glow_canvas.owner_module = self
	add_child(_fg_glow_canvas)

	_fg_pixel_canvas = _StormFgPixelCanvas.new()
	_fg_pixel_canvas.name = "StormFgPixels"
	_fg_pixel_canvas.material = _unshaded_mat
	_fg_pixel_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fg_pixel_canvas.owner_module = self
	add_child(_fg_pixel_canvas)


func _resolve_deep_sky_layer() -> int:
	if owner_overlay != null and owner_overlay.has_method("resolve_sky_layer"):
		return int(owner_overlay.call("resolve_sky_layer"))
	return -100


func _seed_rain() -> void:
	_far_drops.clear()
	_near_drops.clear()
	_splashes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 50555
	var scale_n := clampf(weather_intensity, 0.35, 2.0)
	var wrap_h := _view_size.y + 80.0

	var far_n := clampi(int(round(240.0 * scale_n)), 90, 420)
	for i in range(far_n):
		_far_drops.append({
			"x": rng.randf_range(0.0, _view_size.x + 120.0),
			"y": rng.randf_range(0.0, wrap_h),
			"speed": rng.randf_range(360.0, 480.0),
			"len": rng.randf_range(4.0, 7.0),
			"stop_above": rng.randf_range(16.0, 115.0),
		})

	var near_n := clampi(int(round(115.0 * scale_n)), 45, 220)
	for i in range(near_n):
		_near_drops.append({
			"x": rng.randf_range(0.0, _view_size.x + 160.0),
			"y": rng.randf_range(0.0, wrap_h),
			"speed": rng.randf_range(520.0, 680.0),
			"len": rng.randf_range(10.0, 16.0),
			"z": rng.randf_range(0.0, 5.5),
		})


func _prepare_cycle(cyc_idx: int, cam: Vector2) -> void:
	_cycle_index = cyc_idx
	_bolt_built_for_cycle = false
	_stroke1_triggered = false
	_stroke2_triggered = false
	_bolt_paths_1.clear()
	_bolt_paths_2.clear()
	_sparks.clear()
	_vapours.clear()
	_distant_bolts.clear()

	var crng := RandomNumberGenerator.new()
	crng.seed = 9101 + cyc_idx * 7919

	# Three staggered distant background lightning bolts behind the mountains!
	var dist_specs: Array[Dictionary] = [
		{"t0": 0.85, "xr": crng.randf_range(0.12, 0.38), "strength": 0.82},
		{"t0": 5.35, "xr": crng.randf_range(0.54, 0.88), "strength": 1.00},
		{"t0": 8.05, "xr": crng.randf_range(0.22, 0.72), "strength": 0.88},
	]
	for sp in dist_specs:
		var dx0 := float(sp["xr"]) * _view_size.x
		var dx1 := dx0 + crng.randf_range(-56.0, 56.0)
		var dy0 := -14.0
		var dy1 := crng.randf_range(370.0, 425.0)
		var d_paths := _build_tree(crng, dx0, dy0, dx1, dy1, 0.22, 0.36, 0.85, 0)
		_distant_bolts.append({
			"t0": float(sp["t0"]),
			"anchor_cam_x": cam.x,
			"x0": dx0,
			"x1": dx1,
			"y1": dy1,
			"strength": float(sp["strength"]),
			"paths": d_paths,
		})


func _build_foreground_strike(cyc_idx: int, cam: Vector2) -> void:
	_bolt_built_for_cycle = true
	var crng := RandomNumberGenerator.new()
	crng.seed = 19307 + cyc_idx * 7919
	_bolt_wx0 = cam.x + crng.randf_range(_view_size.x * 0.20, _view_size.x * 0.80)
	_bolt_wx1 = _bolt_wx0 + crng.randf_range(-42.0, 42.0)
	_bolt_wy1 = _sample_ground_world_y(_bolt_wx1) + 2.0
	_bolt_wy0 = minf(cam.y - 18.0, _bolt_wy1 - 360.0)

	_bolt_paths_1 = _build_channel(crng, _bolt_wx0, _bolt_wy0, _bolt_wx1, _bolt_wy1)
	_bolt_paths_2 = [_bolt_paths_1[0]]
	var alt_tree := _build_tree(crng, _bolt_wx0, _bolt_wy0, _bolt_wx1, _bolt_wy1, 0.28, 0.30, 1.0, 0)
	var added_forks := 0
	for i in range(1, alt_tree.size()):
		if added_forks >= 2:
			break
		_bolt_paths_2.append(alt_tree[i])
		added_forks += 1


func _eval_strongest_distant(t: float, cam_x: float) -> Vector2:
	var best_k := 0.0
	var best_x := _view_size.x * 0.5
	for db in _distant_bolts:
		var k := eval_distant_bolt_k(t, db)
		if k > best_k:
			best_k = k
			var par_dx := (cam_x - float(db["anchor_cam_x"])) * 0.03
			best_x = float(db["x0"]) - par_dx
	return Vector2(best_x, best_k)


static func eval_distant_bolt_k(t: float, db: Dictionary) -> float:
	var t0: float = db["t0"]
	var strength: float = db["strength"]
	# Rapid double-flicker distant flash
	var k1 := _env(t, t0, DIST_ENV)
	var k2 := _env(t, t0 + 0.26, DIST_ENV) * 0.65
	return maxf(k1, k2) * strength


func _build_channel(rng: RandomNumberGenerator, x0: float, y0: float, x1: float, y1: float) -> Array[Dictionary]:
	var paths := _build_tree(rng, x0, y0, x1, y1, 0.24, 0.18, 1.0, 0)
	var trunk_pts: PackedVector2Array = paths[0]["pts"]
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var fork_us := PackedFloat32Array([0.20, 0.38, 0.56])
	for i in range(fork_us.size()):
		var u := fork_us[i]
		var k := clampi(int(floor(u * float(trunk_pts.size() - 1))), 0, maxi(trunk_pts.size() - 2, 0))
		var a_pt := trunk_pts[k]
		var b_pt := trunk_pts[mini(trunk_pts.size() - 1, k + 3)]
		var base_ang := atan2(b_pt.y - a_pt.y, b_pt.x - a_pt.x)
		var dir_sign := -side if (i % 2 == 1) else side
		var ang := base_ang + dir_sign * rng.randf_range(0.55, 0.95)
		var flen := rng.randf_range(68.0, 118.0) * (1.0 - u * 0.42)
		var sub := _build_tree(rng, a_pt.x, a_pt.y, a_pt.x + cos(ang) * flen, a_pt.y + sin(ang) * flen, 0.28, 0.48, 0.6, 1)
		for sp in sub:
			paths.append(sp)
	return paths


func _build_tree(
	rng: RandomNumberGenerator,
	x0: float,
	y0: float,
	x1: float,
	y1: float,
	jag: float,
	forks: float,
	w: float,
	depth: int
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var length := Vector2(x1 - x0, y1 - y0).length()
	var pts := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y1)])
	var off := length * jag
	var target_pts := clampi(int(2.0 + length / 6.0), 4, 68)
	while pts.size() < target_pts:
		var nxt := PackedVector2Array([pts[0]])
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var seg_l := maxf(a.distance_to(b), 1.0)
			var disp := rng.randf_range(-off, off)
			var mid := Vector2(
				(a.x + b.x) * 0.5 + (-(b.y - a.y) / seg_l) * disp,
				(a.y + b.y) * 0.5 + ((b.x - a.x) / seg_l) * disp
			)
			nxt.append(mid)
			nxt.append(b)
		pts = nxt
		off *= 0.52

	out.append({"pts": pts, "w": w, "depth": depth})
	if depth < 2 and pts.size() > 6:
		var chance := forks / float(1 + depth) / maxf(4.0, float(pts.size()) / 6.0)
		for i in range(2, pts.size() - 3):
			if rng.randf() < chance:
				var a := pts[i]
				var b := pts[mini(pts.size() - 1, i + 3)]
				var sign_dir := 1.0 if rng.randf() < 0.5 else -1.0
				var ang := atan2(b.y - a.y, b.x - a.x) + sign_dir * rng.randf_range(0.35, 0.95)
				var flen := (length - (float(i) / float(pts.size())) * length) * rng.randf_range(0.25, 0.55)
				if flen > 10.0:
					var sub := _build_tree(rng, a.x, a.y, a.x + cos(ang) * flen, a.y + sin(ang) * flen, jag * 1.1, forks, w * 0.55, depth + 1)
					for sp in sub:
						out.append(sp)
	return out


func _spawn_strike_burst(n: int, power: float) -> void:
	for _i in range(n):
		var ang := -PI * 0.5 + _rng.randf_range(-1.35, 1.35)
		var sp := _rng.randf_range(110.0, 380.0) * power
		_sparks.append({
			"wx": _bolt_wx1,
			"wy": _bolt_wy1 - 1.0,
			"vx": cos(ang) * sp,
			"vy": sin(ang) * sp,
			"age": 0.0,
			"dur": _rng.randf_range(0.18, 0.58),
		})
	var v_count := int(round(7.0 * power))
	for _i in range(v_count):
		var sd := 1.0 if _rng.randf() < 0.5 else -1.0
		_vapours.append({
			"wx": _bolt_wx1 + sd * _rng.randf_range(2.0, 9.0),
			"wy": _bolt_wy1 - _rng.randf_range(1.0, 4.0),
			"vx": sd * _rng.randf_range(28.0, 88.0),
			"vy": -_rng.randf_range(4.0, 16.0),
			"r": _rng.randf_range(3.0, 6.0),
			"age": 0.0,
			"dur": _rng.randf_range(0.60, 1.15),
		})


func _step_particles(dt: float, cam: Vector2) -> void:
	var kept_sparks: Array[Dictionary] = []
	for sp in _sparks:
		var age := float(sp["age"]) + dt
		if age >= float(sp["dur"]):
			continue
		sp["age"] = age
		var vx := float(sp["vx"]) * (1.0 - dt * 1.8)
		var vy := float(sp["vy"]) + 520.0 * dt
		var nx := float(sp["wx"]) + vx * dt
		var ny := float(sp["wy"]) + vy * dt
		if ny > _bolt_wy1:
			ny = _bolt_wy1
			vy = -absf(vy) * 0.35
			vx *= 0.65
		sp["wx"] = nx
		sp["wy"] = ny
		sp["vx"] = vx
		sp["vy"] = vy
		kept_sparks.append(sp)
	_sparks = kept_sparks

	var kept_vap: Array[Dictionary] = []
	for vp in _vapours:
		var age := float(vp["age"]) + dt
		if age >= float(vp["dur"]):
			continue
		vp["age"] = age
		vp["vx"] = float(vp["vx"]) * (1.0 - dt * 2.2)
		vp["wx"] = float(vp["wx"]) + float(vp["vx"]) * dt
		vp["wy"] = float(vp["wy"]) + float(vp["vy"]) * dt
		kept_vap.append(vp)
	_vapours = kept_vap

	var kept_splashes: Array[Dictionary] = []
	for s in _splashes:
		var age := float(s["age"]) + dt
		if age < float(s["dur"]):
			s["age"] = age
			kept_splashes.append(s)
	_splashes = kept_splashes

	var spawn_rate := 52.0 * clampf(weather_intensity, 0.35, 2.0)
	var spawns := int(spawn_rate * dt) + (1 if _rng.randf() < fmod(spawn_rate * dt, 1.0) else 0)
	for _i in range(spawns):
		if _splashes.size() >= 58:
			break
		var sz := _rng.randf_range(0.25, 1.0)
		var wx := cam.x + _rng.randf_range(10.0, _view_size.x - 10.0)
		var wy := _sample_ground_world_y(wx) + _rng.randf_range(-1.0, 5.5)
		_splashes.append({
			"wx": wx,
			"wy": wy,
			"size": sz,
			"age": 0.0,
			"dur": 0.30 + 0.12 * sz,
			"d1_vx": (_rng.randf() - 0.5) * 2.0 * (25.0 + 35.0 * sz),
			"d1_vy": -(55.0 + _rng.randf() * 70.0 * (0.5 + sz)),
			"d2_vx": (_rng.randf() - 0.5) * 2.0 * (25.0 + 35.0 * sz),
			"d2_vy": -(55.0 + _rng.randf() * 70.0 * (0.5 + sz)),
		})


static func _env(t: float, t0: float, arr: Array[float]) -> float:
	var idx := int(floor((t - t0) * 30.0 + 0.001))
	if idx >= 0 and idx < arr.size():
		return arr[idx]
	return 0.0


static func eval_flash_at(t: float) -> float:
	return maxf(_env(t, T1, F1_ENV), _env(t, T2, F2_ENV))


func eval_rain_lit(screen_x: float, flash_k: float, distant_k: float) -> int:
	var l := flash_k * (0.3 + 0.7 * maxf(0.0, 1.0 - absf(screen_x - _bolt_screen_x1) / 260.0))
	l = maxf(l, distant_k * 0.28)
	return 2 if l > 0.45 else (1 if l > 0.15 else 0)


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


func _read_cam_offset() -> Vector2:
	return _read_canvas_xform().affine_inverse() * Vector2.ZERO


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
	if _cached_field_tex == null:
		var total_cells := FIELD_W * FIELD_H
		var buf := PackedFloat32Array()
		buf.resize(total_cells)
		buf.fill(0.0)
		var octaves := PackedInt32Array([4, 8, 16, 32])
		var seed_val := 16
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
		var fimg := Image.create_from_data(FIELD_W, FIELD_H, false, Image.FORMAT_R8, bytes)
		_cached_field_tex = ImageTexture.create_from_image(fimg)


class _StormDistantGlowCanvas extends Node2D:
	# Soft atmospheric bloom behind distant background lightning bolts (layer -100, behind mountains)
	var owner_module: Storm1To1WeatherModule
	var cycle_t: float = 0.0
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE
	var flash_k: float = 0.0
	var distant_k: float = 0.0

	func _draw_glow(pos: Vector2, radius: float, col: Color, alpha: float) -> void:
		if alpha <= 0.004 or radius < 1.0:
			return
		var r := Vector2(radius, radius)
		draw_texture_rect(Storm1To1WeatherModule._glow_tex, Rect2(pos - r, r * 2.0), false, Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0)))

	func _draw() -> void:
		if owner_module == null:
			return
		for db in owner_module._distant_bolts:
			var k := Storm1To1WeatherModule.eval_distant_bolt_k(cycle_t, db)
			if k <= 0.01:
				continue
			var par_dx := (cam_offset.x - float(db["anchor_cam_x"])) * 0.03
			var shift := Vector2(-par_dx, 0.0)
			for p in db["paths"]:
				var pts: PackedVector2Array = p["pts"]
				var w: float = p["w"]
				var trunk := w >= 0.8
				if not trunk and k < 0.35:
					continue
				for i in range(0, pts.size() - 1, 4):
					_draw_glow(pts[i] + shift, 24.0 if trunk else 10.0, V2, (0.34 if trunk else 0.18) * k)
			# Soft horizon flash glow behind the mountain peaks
			_draw_glow(Vector2(float(db["x1"]) - par_dx, 320.0), 140.0, V2, 0.42 * k)


class _StormDistantPixelCanvas extends Node2D:
	# Thin, hazier distant forked lightning bolts striking behind the mountains (layer -100)
	var owner_module: Storm1To1WeatherModule
	var cycle_t: float = 0.0
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE
	var flash_k: float = 0.0
	var distant_k: float = 0.0

	func _shifted(pts: PackedVector2Array, dx: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		out.resize(pts.size())
		var off := Vector2(-dx, 0.0)
		for i in range(pts.size()):
			out[i] = pts[i] + off
		return out

	func _draw() -> void:
		if owner_module == null:
			return
		for db in owner_module._distant_bolts:
			var k := Storm1To1WeatherModule.eval_distant_bolt_k(cycle_t, db)
			var par_dx := (cam_offset.x - float(db["anchor_cam_x"])) * 0.03
			if k > 0.01:
				for p in db["paths"]:
					var w: float = p["w"]
					var trunk := w >= 0.8
					if not trunk and k < 0.35:
						continue
					var spts := _shifted(p["pts"], par_dx)
					if trunk:
						draw_polyline(spts, Color(V2.r, V2.g, V2.b, 0.62 * k), 3.5)
						draw_polyline(spts, Color(V3.r, V3.g, V3.b, 0.88 * k), 2.0)
						draw_polyline(spts, Color(V5.r if k > 0.65 else V4.r, V5.g if k > 0.65 else V4.g, V5.b if k > 0.65 else V4.b, clampf(k * 1.05, 0.0, 1.0)), 1.0)
					else:
						draw_polyline(spts, Color(V4.r, V4.g, V4.b, 0.68 * k), 1.0)
			else:
				# Brief faint violet distant afterglow
				var after := cycle_t - (float(db["t0"]) + 0.45)
				if after >= 0.0 and after < 0.28:
					var g := (1.0 - after / 0.28) * 0.45 * float(db["strength"])
					for p in db["paths"]:
						if float(p["w"]) >= 0.8:
							draw_polyline(_shifted(p["pts"], par_dx), Color(V1.r, V1.g, V1.b, g), 1.0)


class _StormFarRainCanvas extends Node2D:
	var owner_module: Storm1To1WeatherModule
	var cycle_t: float = 0.0
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE
	var flash_k: float = 0.0
	var distant_k: float = 0.0

	func _draw() -> void:
		if owner_module == null:
			return
		var dir := Vector2(SLANT, 1.0).normalized()
		var body_cols := [C4, C4, C5]
		var head_cols := [C5, C6, C6]
		var span_x := view_size.x + 120.0
		var wrap_h := view_size.y + 80.0
		for d in owner_module._far_drops:
			var sp: float = d["speed"]
			var l: float = d["len"]
			var px := fposmod(float(d["x"]) + time_elapsed * sp * SLANT - cam_offset.x * 0.35, span_x) - 60.0
			var py := fposmod(float(d["y"]) + time_elapsed * sp - cam_offset.y * 0.35, wrap_h) - 24.0
			var max_y := ground_y - float(d["stop_above"])
			var tail := Vector2(px, py) - dir * l
			if tail.y > max_y or py < -20.0:
				continue
			var head := Vector2(px, py)
			if head.y > max_y:
				head -= dir * ((head.y - max_y) / maxf(dir.y, 0.001))
			var lit := owner_module.eval_rain_lit(px, flash_k, distant_k)
			var mid := tail.lerp(head, 0.6).floor()
			draw_line(tail.floor(), mid, body_cols[lit], 1.0)
			draw_line(mid, head.floor(), head_cols[lit], 1.0)


class _StormFgGlowCanvas extends Node2D:
	var owner_module: Storm1To1WeatherModule
	var cycle_t: float = 0.0
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE
	var flash_k: float = 0.0
	var distant_k: float = 0.0

	func _draw_glow(pos: Vector2, radius: float, col: Color, alpha: float) -> void:
		if alpha <= 0.004 or radius < 1.0:
			return
		var r := Vector2(radius, radius)
		draw_texture_rect(Storm1To1WeatherModule._glow_tex, Rect2(pos - r, r * 2.0), false, Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0)))

	func _draw() -> void:
		if owner_module == null:
			return
		var t := cycle_t
		if t > T_LEAD and t < T1:
			var step_u := floorf(((t - T_LEAD) / (T1 - T_LEAD)) * 9.0) / 9.0
			var reach_wy := owner_module._bolt_wy0 + (owner_module._bolt_wy1 - owner_module._bolt_wy0) * pow(step_u, 1.25)
			for p in owner_module._bolt_paths_1:
				var pts: PackedVector2Array = p["pts"]
				var w: float = p["w"]
				for i in range(0, pts.size() - 1, 3):
					if pts[i].y > reach_wy:
						break
					_draw_glow(canvas_xform * pts[i], 7.0, V3, 0.24 * w)
			return

		var hit := canvas_xform * Vector2(owner_module._bolt_wx1, owner_module._bolt_wy1)
		if flash_k > 0.01:
			var paths: Array[Dictionary] = owner_module._bolt_paths_2 if t >= T2 else owner_module._bolt_paths_1
			for p in paths:
				var pts: PackedVector2Array = p["pts"]
				var w: float = p["w"]
				var trunk := w >= 1.0
				if not trunk and flash_k < 0.4:
					continue
				for i in range(0, pts.size() - 1, 3):
					_draw_glow(canvas_xform * pts[i], 20.0 if trunk else 9.0, V3, (0.50 if trunk else 0.30) * flash_k * w)

			if hit.y < view_size.y + 110.0:
				_draw_glow(hit + Vector2(0.0, -14.0), 98.0, V2, 0.55 * flash_k)
				_draw_glow(hit + Vector2(0.0, -4.0), 42.0, V3, 0.50 * flash_k)
				_draw_glow(hit + Vector2(0.0, -2.0), 15.0, V5, 0.65 * flash_k)

		var since_t1 := t - T1
		if since_t1 >= 0.0 and since_t1 < 1.6 and hit.y < view_size.y + 30.0:
			var cool := pow(1.0 - since_t1 / 1.6, 2.0)
			_draw_glow(hit, 18.0, V2, 0.42 * cool)


class _StormFgPixelCanvas extends Node2D:
	var owner_module: Storm1To1WeatherModule
	var cycle_t: float = 0.0
	var time_elapsed: float = 0.0
	var cam_offset: Vector2 = Vector2.ZERO
	var canvas_xform: Transform2D = Transform2D.IDENTITY
	var ground_y: float = 440.0
	var view_size: Vector2 = DEFAULT_VIEW_SIZE
	var flash_k: float = 0.0
	var distant_k: float = 0.0

	func _to_screen_poly(world_pts: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		out.resize(world_pts.size())
		for i in range(world_pts.size()):
			out[i] = canvas_xform * world_pts[i]
		return out

	func _draw() -> void:
		if owner_module == null:
			return
		var t := cycle_t

		# Subtle foreground flash on close strikes
		if flash_k > 0.04:
			draw_rect(Rect2(Vector2.ZERO, view_size), Color(V4.r, V4.g, V4.b, flash_k * 0.12))

		# 1. World-locked Stepped leader / Double-flash forked bolt / Violet afterglow
		if t > T_LEAD and t < T1:
			var step_u := floorf(((t - T_LEAD) / (T1 - T_LEAD)) * 9.0) / 9.0
			var reach_wy := owner_module._bolt_wy0 + (owner_module._bolt_wy1 - owner_module._bolt_wy0) * pow(step_u, 1.25)
			for p in owner_module._bolt_paths_1:
				var pts: PackedVector2Array = p["pts"]
				var col := V2 if float(p["w"]) >= 1.0 else V1
				for i in range(pts.size() - 1):
					if pts[i + 1].y > reach_wy:
						break
					draw_line(canvas_xform * pts[i], canvas_xform * pts[i + 1], col, 1.0)
		elif t >= T1 and t < T2 + 0.7:
			var paths: Array[Dictionary] = owner_module._bolt_paths_2 if t >= T2 else owner_module._bolt_paths_1
			var since_stroke := t - (T2 if t >= T2 else T1)
			if flash_k > 0.01:
				for p in paths:
					var w: float = p["w"]
					var trunk := w >= 1.0
					if not trunk and (flash_k < 0.4 or w < 0.5):
						continue
					draw_polyline(_to_screen_poly(p["pts"]), V2 if flash_k > 0.6 else V1, (5.0 if flash_k > 0.6 else 3.5) if trunk else 2.5)
				for p in paths:
					var w: float = p["w"]
					var trunk := w >= 1.0
					if not trunk and flash_k < 0.4:
						continue
					draw_polyline(_to_screen_poly(p["pts"]), V4 if trunk else V3, (3.0 if flash_k > 0.6 else 2.0) if trunk else 1.5)
				for p in paths:
					var w: float = p["w"]
					var trunk := w >= 1.0
					if trunk:
						draw_polyline(_to_screen_poly(p["pts"]), V5 if flash_k > 0.3 else V4, 2.0 if flash_k > 0.85 else 1.0)
					elif w > 0.4 and flash_k > 0.6:
						draw_polyline(_to_screen_poly(p["pts"]), V4, 1.0)
			elif since_stroke < 0.5:
				var g := (1.0 - since_stroke / 0.5) * 0.9
				var ac := Color(V1.r, V1.g, V1.b, g)
				for p in paths:
					if float(p["w"]) >= 1.0:
						draw_polyline(_to_screen_poly(p["pts"]), ac, 1.0)

		# 2. World-locked Ground strike impact: blinding core + skittering floor arcs + sparks + steam
		var hit := canvas_xform * Vector2(owner_module._bolt_wx1, owner_module._bolt_wy1)
		if flash_k > 0.01 and hit.y < view_size.y + 40.0 and hit.y > -40.0:
			var fr := int(floor(t * 30.0 + 0.001))
			var arc_rng := RandomNumberGenerator.new()
			arc_rng.seed = 4885 + fr * 977
			for i in range(4):
				var side := 1.0 if (i % 2 == 1) else -1.0
				var alen := arc_rng.randf_range(12.0, 34.0) * (0.6 + 0.4 * flash_k)
				var arcs := owner_module._build_tree(arc_rng, hit.x + side, hit.y - 1.0, hit.x + side * alen, hit.y + arc_rng.randf_range(-2.0, 3.0), 0.35, 0.45, 0.6, 1)
				for ap in arcs:
					var acol := V4 if (flash_k > 0.6 and float(ap["w"]) > 0.5) else V3
					draw_polyline(ap["pts"], acol, 1.0)
			draw_circle(hit + Vector2(0.0, -1.0), 2.0 + 3.0 * flash_k, V4)
			draw_circle(hit + Vector2(0.0, -1.0), 1.0 + 2.0 * flash_k, V5)

		var steam_col := C4.lerp(V3, 0.35)
		for vp in owner_module._vapours:
			var sp := canvas_xform * Vector2(float(vp["wx"]), float(vp["wy"]))
			if sp.y < -20.0 or sp.y > view_size.y + 20.0:
				continue
			var u := float(vp["age"]) / float(vp["dur"])
			var a := sin(u * PI) * 0.38
			var r := float(vp["r"]) * (0.7 + 0.8 * u)
			draw_circle(sp.floor(), r, Color(steam_col.r, steam_col.g, steam_col.b, a))

		for sp in owner_module._sparks:
			var pt := canvas_xform * Vector2(float(sp["wx"]), float(sp["wy"]))
			if pt.y < -12.0 or pt.y > view_size.y + 12.0:
				continue
			var u := float(sp["age"]) / float(sp["dur"])
			var scol := V5 if u < 0.25 else (V4 if u < 0.50 else (V3 if u < 0.78 else V2))
			var sa := clampf((1.0 - u) * 1.4, 0.0, 1.0)
			draw_rect(Rect2(floorf(pt.x), floorf(pt.y), 1.0, 1.0), Color(scol.r, scol.g, scol.b, sa))

		# 3. Near driving 3-tone slanted rain (world-tracked, CONSTANT wrap_h, clipped at true ground!)
		var dir := Vector2(SLANT, 1.0).normalized()
		var tail_cols := [C4, C5, V3]
		var body_cols := [C6, C6, V4]
		var head_cols := [C7, V5, V5]
		var span_x := view_size.x + 160.0
		var wrap_h := view_size.y + 80.0
		for d in owner_module._near_drops:
			var sp: float = d["speed"]
			var l: float = d["len"]
			var z: float = d["z"]
			var px := fposmod(float(d["x"]) + time_elapsed * sp * SLANT - cam_offset.x, span_x) - 80.0
			var py := fposmod(float(d["y"]) + time_elapsed * sp - cam_offset.y, wrap_h) - 24.0
			var max_y := ground_y + z
			var tail := Vector2(px, py) - dir * l
			if tail.y > max_y or py < -20.0:
				continue
			var head := Vector2(px, py)
			if head.y > max_y:
				head -= dir * ((head.y - max_y) / maxf(dir.y, 0.001))
			var lit := owner_module.eval_rain_lit(px, flash_k, distant_k)
			var mid := tail.lerp(head, 0.45).floor()
			var head_f := head.floor()
			draw_line(tail.floor(), mid, tail_cols[lit], 1.0)
			draw_line(mid, head_f, body_cols[lit], 1.0)
			draw_rect(Rect2(head_f, Vector2(1.0, 1.0)), head_cols[lit])

		# 4. World-locked pixel splash crowns, expanding flat rings & arcing droplets planted on real ground
		var cool_cols := [C5, C6, V4]
		for s in owner_module._splashes:
			var pt := canvas_xform * Vector2(float(s["wx"]), float(s["wy"]))
			if pt.x < -16.0 or pt.x > view_size.x + 16.0 or pt.y < -16.0 or pt.y > view_size.y + 16.0:
				continue
			var age: float = s["age"]
			var dur: float = s["dur"]
			var u := age / dur
			if u >= 1.0:
				continue
			var sx := floorf(pt.x)
			var sz := floorf(pt.y)
			var size: float = s["size"]
			var lit := owner_module.eval_rain_lit(sx, flash_k, distant_k)
			var hot := V5 if lit > 0 else C7
			var cool: Color = cool_cols[lit]

			if age < 0.07:
				draw_rect(Rect2(sx, sz - 1.0, 1.0, 1.0), hot)
				if size > 0.3:
					var lift := 2.0 if age > 0.035 else 1.0
					draw_rect(Rect2(sx - 1.0, sz - lift, 1.0, 1.0), hot)
					draw_rect(Rect2(sx + 1.0, sz - lift, 1.0, 1.0), hot)
				if size > 0.65 and age > 0.03:
					draw_rect(Rect2(sx - 2.0, sz - 2.0, 1.0, 1.0), cool)
					draw_rect(Rect2(sx + 2.0, sz - 2.0, 1.0, 1.0), cool)

			var rx := 1.0 + (1.2 + 3.6 * size) * sqrt(u)
			var ry := maxf(0.5, rx * 0.26)
			var segs := mini(int(ceil(rx * 5.0)), 18)
			for j in range(segs):
				var ang := (float(j) / float(segs)) * TAU
				var sv := sin(ang)
				if sv < -0.25:
					continue
				var rcol := hot if (u < 0.3 and sv > 0.0) else cool
				var ra := (1.0 if sv > 0.2 else 0.7) if u < 0.45 else (1.0 - u) * 1.6 * (1.0 if sv > 0.2 else 0.6)
				draw_rect(Rect2(floorf(sx + cos(ang) * rx), floorf(sz + sv * ry), 1.0, 1.0), Color(rcol.r, rcol.g, rcol.b, clampf(ra, 0.0, 1.0)))

			if age <= 0.34:
				for di in range(2):
					var dvx: float = s["d1_vx"] if di == 0 else s["d2_vx"]
					var dvy: float = s["d1_vy"] if di == 0 else s["d2_vy"]
					var dy := sz - 1.0 + dvy * age + 475.0 * age * age
					if dy <= sz - 0.5:
						var dx := sx + dvx * age
						draw_rect(Rect2(floorf(dx), floorf(dy), 1.0, 1.0), hot if age < 0.12 else cool)

		# 5. Subtle feathered low wet-ground mist — ONLY drawn at real ground level
		if ground_y < view_size.y + 24.0:
			var mist_col := C4.lerp(V3, flash_k) if flash_k > 0.1 else C4
			var mist_a := 0.09 + flash_k * 0.10
			draw_rect(Rect2(0.0, ground_y - 16.0, view_size.x, 6.0), Color(mist_col.r, mist_col.g, mist_col.b, mist_a * 0.28))
			draw_rect(Rect2(0.0, ground_y - 10.0, view_size.x, 6.0), Color(mist_col.r, mist_col.g, mist_col.b, mist_a * 0.60))
			draw_rect(Rect2(0.0, ground_y - 4.0, view_size.x, 6.0), Color(mist_col.r, mist_col.g, mist_col.b, mist_a))
