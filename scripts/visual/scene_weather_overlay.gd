class_name SceneWeatherOverlay
extends CanvasLayer

## Full-scene code-driven pixel-art weather system adapted from patch-gg/pixelfx
## weather recipes (MIT), plus pluggable 1:1 browser-faithful modular weather
## modules (e.g. weather/aurora-1to1).
##
## Automatically routes sky-depth weather (stars, aurora, clouds, shooting stars)
## behind clouds, mountains, foothills, trees, buildings, and the player, while
## foreground precipitation/atmosphere (rain, storm, snow, leaves, etc.) stays
## on layer 1 above the world and below the HUD.

const OVERLAY_NODE_NAME := &"SceneWeatherOverlay"
const FOREGROUND_WEATHER_LAYER := 1
const FALLBACK_SKY_WEATHER_LAYER := -1

const AURORA_1TO1_MODULE_SCRIPT := preload("res://scripts/visual/weather_modules/aurora_1to1_module.gd")

const WEATHER_IDS: Array[StringName] = [
	&"weather/aurora",
	&"weather/blizzard",
	&"weather/cherry-blossoms",
	&"weather/clouds",
	&"weather/falling-leaves",
	&"weather/fireflies",
	&"weather/fog",
	&"weather/god-rays",
	&"weather/rain",
	&"weather/shooting-stars",
	&"weather/snow",
	&"weather/storm",
]

const SKY_WEATHER_IDS: Array[StringName] = [
	&"weather/aurora",
	&"weather/aurora-1to1",
	&"weather/clouds",
	&"weather/shooting-stars",
]

## Modular 1:1 browser-faithful weather ports coexisting alongside the classic
## code-driven versions so both can be previewed and applied in the scene.
const MODULAR_WEATHER_DEFS: Dictionary = {
	&"weather/aurora-1to1": {
		"id": "weather/aurora-1to1",
		"id_name": &"weather/aurora-1to1",
		"base_id": &"weather/aurora",
		"category": "weather",
		"name": "Aurora (1:1 Modular)",
		"desc": "1:1 native-pixel modular port of pixelfx Aurora: 3 folding green-to-violet curtains with blazing hems, vertical ray strands, 4x4 Bayer dithering, soft bloom, and twinkling stars layered behind clouds, mountains, and scenery.",
		"loop": true,
		"fps": 24,
		"frameSize": [754, 496],
		"frames": 288,
		"script": AURORA_1TO1_MODULE_SCRIPT,
	},
}

var active_weather: StringName = &""
var intensity: float = 1.0
var ground_world_y: float = 384.0

var _canvas: _WeatherDrawCanvas
var _active_module: Node


static func is_weather_id(effect_id: StringName) -> bool:
	return WEATHER_IDS.has(effect_id) or MODULAR_WEATHER_DEFS.has(effect_id)


static func is_modular_weather_id(effect_id: StringName) -> bool:
	return MODULAR_WEATHER_DEFS.has(effect_id)


static func is_sky_weather_id(effect_id: StringName) -> bool:
	return SKY_WEATHER_IDS.has(effect_id)


static func get_modular_weather_entry(effect_id: StringName) -> Dictionary:
	if not MODULAR_WEATHER_DEFS.has(effect_id):
		return {}
	return (MODULAR_WEATHER_DEFS[effect_id] as Dictionary).duplicate(true)


static func get_modular_weather_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in MODULAR_WEATHER_DEFS.keys():
		out.append((MODULAR_WEATHER_DEFS[key] as Dictionary).duplicate(true))
	return out


static func set_weather(context: Node, weather_id: StringName, weather_intensity: float = 1.0) -> SceneWeatherOverlay:
	if context == null or not context.is_inside_tree():
		return null
	if weather_id == &"" or not is_weather_id(weather_id):
		clear_weather(context)
		return null
	var host := _resolve_host(context)
	if host == null:
		return null
	var overlay := host.get_node_or_null(NodePath(OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	if overlay == null or not is_instance_valid(overlay) or overlay.is_queued_for_deletion():
		overlay = SceneWeatherOverlay.new()
		overlay.name = OVERLAY_NODE_NAME
		host.add_child(overlay)
	overlay.configure(weather_id, weather_intensity)
	return overlay


static func clear_weather(context: Node) -> void:
	if context == null or not context.is_inside_tree():
		return
	var host := _resolve_host(context)
	if host == null:
		return
	var overlay := host.get_node_or_null(NodePath(OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	if overlay != null and is_instance_valid(overlay):
		overlay.active_weather = &""
		overlay.visible = false
		overlay.name = &"SceneWeatherOverlay_Clearing"
		overlay.queue_free()


static func get_active_weather(context: Node) -> StringName:
	if context == null or not context.is_inside_tree():
		return &""
	var host := _resolve_host(context)
	if host == null:
		return &""
	var overlay := host.get_node_or_null(NodePath(OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	if overlay == null or not is_instance_valid(overlay) or overlay.is_queued_for_deletion():
		return &""
	return overlay.active_weather


static func _resolve_host(context: Node) -> Node:
	var tree := context.get_tree()
	if tree == null:
		return null
	if tree.current_scene != null:
		return tree.current_scene
	return tree.root


func _ready() -> void:
	layer = FOREGROUND_WEATHER_LAYER
	follow_viewport_enabled = false
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ensure_canvas()


func configure(weather_id: StringName, weather_intensity: float = 1.0) -> void:
	active_weather = weather_id
	intensity = clampf(weather_intensity, 0.1, 2.5)
	visible = active_weather != &""
	layer = _resolve_target_layer(active_weather)

	_clear_active_module()
	_ensure_canvas()

	if MODULAR_WEATHER_DEFS.has(active_weather):
		_canvas.set_weather(&"", intensity)
		_canvas.visible = false
		var def: Dictionary = MODULAR_WEATHER_DEFS[active_weather]
		var mod_script := def.get("script") as Script
		if mod_script != null:
			_active_module = mod_script.new()
			_active_module.name = "ModularWeather"
			add_child(_active_module)
			if _active_module.has_method("configure"):
				_active_module.call("configure", intensity)
	else:
		_canvas.visible = visible
		_canvas.set_weather(active_weather, intensity)


func get_active_module() -> Node:
	return _active_module


func _ensure_canvas() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		return
	_canvas = _WeatherDrawCanvas.new()
	_canvas.name = "WeatherCanvas"
	_canvas.owner_overlay = self
	add_child(_canvas)


func _clear_active_module() -> void:
	if _active_module != null and is_instance_valid(_active_module):
		_active_module.queue_free()
	_active_module = null


func _resolve_target_layer(weather_id: StringName) -> int:
	if is_sky_weather_id(weather_id):
		return _resolve_sky_layer()
	return FOREGROUND_WEATHER_LAYER


func _resolve_sky_layer() -> int:
	var host := get_parent()
	if host == null:
		return FALLBACK_SKY_WEATHER_LAYER
	# Place sky weather (stars, aurora, clouds, shooting stars) right above
	# BaseSky (-102) & StarLayer (-101) and BEHIND CloudLayer (-99),
	# MountainLayer (-99), SkyOverlay (-98), foothills, trees, house, and player.
	var star_layer := _find_canvas_layer_by_name(host, &"StarLayer")
	if star_layer != null:
		return star_layer.layer + 1
	var base_sky := _find_canvas_layer_by_name(host, &"BaseSky")
	if base_sky != null:
		return base_sky.layer + 1
	return FALLBACK_SKY_WEATHER_LAYER


static func _find_canvas_layer_by_name(root_node: Node, target_name: StringName) -> CanvasLayer:
	if root_node == null:
		return null
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CanvasLayer and cur.name == target_name:
			return cur as CanvasLayer
		for child in cur.get_children():
			stack.append(child)
	return null


class _WeatherDrawCanvas extends Node2D:
	var owner_overlay: SceneWeatherOverlay
	var weather_id: StringName = &""
	var weather_intensity: float = 1.0
	var time_elapsed: float = 0.0
	var _particles: Array[Dictionary] = []
	var _splashes: Array[Dictionary] = []
	var _bolts: Array[Dictionary] = []
	var _meteors: Array[Dictionary] = []
	var _bolt_timer: float = 2.4
	var _flash_alpha: float = 0.0
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = mat
		_rng.seed = 20261129

	func set_weather(new_id: StringName, new_intensity: float) -> void:
		weather_id = new_id
		weather_intensity = new_intensity
		time_elapsed = 0.0
		_flash_alpha = 0.0
		_bolt_timer = 1.4
		_particles.clear()
		_splashes.clear()
		_bolts.clear()
		_meteors.clear()
		if weather_id != &"":
			_seed_weather_state()
		queue_redraw()

	func _process(delta: float) -> void:
		if weather_id == &"":
			return
		var dt := clampf(delta, 0.0, 0.05)
		time_elapsed += dt
		_step_dynamic_events(dt)
		queue_redraw()

	func _get_view_size() -> Vector2:
		var vp := get_viewport()
		if vp != null:
			var s := vp.get_visible_rect().size
			if s.x > 1.0 and s.y > 1.0:
				return s
		return Vector2(754.0, 496.0)

	func _get_cam_offset() -> Vector2:
		var vp := get_viewport()
		if vp == null:
			return Vector2.ZERO
		return vp.get_canvas_transform().affine_inverse() * Vector2.ZERO

	func _get_ground_screen_y(view_size: Vector2) -> float:
		var vp := get_viewport()
		var world_y := owner_overlay.ground_world_y if owner_overlay != null else 384.0
		var tree := get_tree()
		if tree != null:
			var player := tree.get_first_node_in_group("player") as CharacterBody2D
			if player != null and is_instance_valid(player) and player.is_on_floor():
				world_y = player.global_position.y
				if owner_overlay != null:
					owner_overlay.ground_world_y = world_y
		if vp != null:
			var screen_pt := vp.get_canvas_transform() * Vector2(0.0, world_y)
			if screen_pt.y > 40.0 and screen_pt.y < view_size.y + 40.0:
				return screen_pt.y
		return view_size.y - 52.0

	func _seed_weather_state() -> void:
		_rng.seed = int(hash(String(weather_id))) & 0x7fffffff
		var v := _get_view_size()
		match weather_id:
			&"weather/rain":
				_seed_drops(240, v, false)
			&"weather/storm":
				_seed_drops(310, v, true)
			&"weather/snow":
				_seed_flakes(190, v, false)
			&"weather/blizzard":
				_seed_flakes(290, v, true)
			&"weather/fireflies":
				for i in range(int(64 * weather_intensity)):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(v.y * 0.28, v.y * 0.94),
						"phase": _rng.randf_range(0.0, TAU),
						"freq": _rng.randf_range(0.55, 1.45),
						"rx": _rng.randf_range(12.0, 34.0),
						"ry": _rng.randf_range(6.0, 18.0),
						"vx": _rng.randf_range(-10.0, 10.0),
						"parallax": _rng.randf_range(0.45, 0.95),
						"big": _rng.randf() < 0.35,
					})
			&"weather/falling-leaves":
				for i in range(int(92 * weather_intensity)):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(0.0, v.y),
						"vx": _rng.randf_range(-34.0, -14.0),
						"vy": _rng.randf_range(22.0, 48.0),
						"phase": _rng.randf_range(0.0, TAU),
						"sway": _rng.randf_range(10.0, 26.0),
						"spin": _rng.randf_range(2.2, 5.0),
						"family": _rng.randi_range(0, 2),
						"depth": _rng.randi_range(0, 2),
					})
			&"weather/cherry-blossoms":
				for i in range(int(115 * weather_intensity)):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(0.0, v.y),
						"vx": _rng.randf_range(-42.0, -18.0),
						"vy": _rng.randf_range(18.0, 42.0),
						"phase": _rng.randf_range(0.0, TAU),
						"sway": _rng.randf_range(12.0, 28.0),
						"spin": _rng.randf_range(2.6, 5.8),
						"blossom": _rng.randf() < 0.16,
						"depth": _rng.randi_range(0, 2),
					})
			&"weather/fog":
				for i in range(28):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(v.y * 0.42, v.y * 0.96),
						"w": _rng.randf_range(130.0, 290.0),
						"h": _rng.randf_range(22.0, 52.0),
						"vx": _rng.randf_range(8.0, 26.0),
						"depth": _rng.randi_range(0, 2),
						"phase": _rng.randf_range(0.0, TAU),
					})
			&"weather/clouds":
				for i in range(20):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(16.0, v.y * 0.44),
						"w": _rng.randf_range(92.0, 210.0),
						"h": _rng.randf_range(20.0, 42.0),
						"vx": _rng.randf_range(4.0, 14.0),
						"depth": _rng.randi_range(0, 2),
					})
			&"weather/aurora":
				for i in range(95):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(4.0, v.y * 0.52),
						"phase": _rng.randf_range(0.0, TAU),
						"bright": _rng.randf_range(0.35, 1.0),
					})
			&"weather/god-rays":
				for i in range(int(120 * weather_intensity)):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(0.0, v.y * 0.94),
						"phase": _rng.randf_range(0.0, TAU),
						"rx": _rng.randf_range(10.0, 26.0),
						"ry": _rng.randf_range(6.0, 16.0),
						"big": _rng.randf() < 0.3,
					})
			&"weather/shooting-stars":
				for i in range(130):
					_particles.append({
						"x": _rng.randf_range(0.0, v.x),
						"y": _rng.randf_range(4.0, v.y * 0.56),
						"phase": _rng.randf_range(0.0, TAU),
						"freq": _rng.randf_range(1.2, 3.6),
						"bright": _rng.randf_range(0.3, 1.0),
					})

	func _seed_drops(count: int, v: Vector2, stormy: bool) -> void:
		var total := int(float(count) * weather_intensity)
		var speeds := PackedFloat32Array([260.0, 350.0, 460.0, 620.0])
		var lengths := PackedFloat32Array([3.0, 6.0, 10.0, 16.0])
		var storm_mult := 1.2 if stormy else 1.0
		for i in range(total):
			var depth := 0
			var r := _rng.randf()
			if r > 0.86:
				depth = 3
			elif r > 0.62:
				depth = 2
			elif r > 0.34:
				depth = 1
			var speed: float = speeds[depth] * storm_mult
			var length: float = lengths[depth]
			_particles.append({
				"x": _rng.randf_range(0.0, v.x),
				"y": _rng.randf_range(0.0, v.y),
				"speed": speed * _rng.randf_range(0.88, 1.15),
				"len": length,
				"depth": depth,
				"stop_ratio": _rng.randf_range(0.55, 0.92),
			})

	func _seed_flakes(count: int, v: Vector2, blizzard: bool) -> void:
		var total := int(float(count) * weather_intensity)
		var vx_list := PackedFloat32Array([-180.0, -280.0, -400.0]) if blizzard else PackedFloat32Array([-14.0, -24.0, -38.0])
		var vy_list := PackedFloat32Array([62.0, 96.0, 138.0]) if blizzard else PackedFloat32Array([24.0, 42.0, 68.0])
		for i in range(total):
			var depth := 0
			var r := _rng.randf()
			if r > 0.78:
				depth = 2
			elif r > 0.42:
				depth = 1
			_particles.append({
				"x": _rng.randf_range(0.0, v.x),
				"y": _rng.randf_range(0.0, v.y),
				"vx": vx_list[depth] * _rng.randf_range(0.85, 1.18),
				"vy": vy_list[depth] * _rng.randf_range(0.85, 1.18),
				"phase": _rng.randf_range(0.0, TAU),
				"sway": _rng.randf_range(4.0, 16.0),
				"depth": depth,
			})

	func _step_dynamic_events(dt: float) -> void:
		var v := _get_view_size()
		# Update rain/storm floor splashes
		if weather_id == &"weather/rain" or weather_id == &"weather/storm":
			var kept_splashes: Array[Dictionary] = []
			for sp in _splashes:
				sp["age"] = float(sp["age"]) + dt
				if float(sp["age"]) < float(sp["dur"]):
					kept_splashes.append(sp)
			_splashes = kept_splashes

			var target_rate := (42.0 if weather_id == &"weather/storm" else 26.0) * weather_intensity
			var spawns := int(target_rate * dt) + (1 if _rng.randf() < fmod(target_rate * dt, 1.0) else 0)
			for _i in range(spawns):
				if _splashes.size() < 48:
					_splashes.append({
						"x": _rng.randf_range(8.0, v.x - 8.0),
						"dy": _rng.randf_range(-2.0, 8.0),
						"age": 0.0,
						"dur": _rng.randf_range(0.22, 0.38),
						"ring": _rng.randf() < 0.45,
					})

		# Update storm lightning bolts & flash
		if weather_id == &"weather/storm":
			_flash_alpha = maxf(_flash_alpha - dt * 2.8, 0.0)
			var kept_bolts: Array[Dictionary] = []
			for b in _bolts:
				b["age"] = float(b["age"]) + dt
				if float(b["age"]) < float(b["dur"]):
					kept_bolts.append(b)
			_bolts = kept_bolts

			_bolt_timer -= dt
			if _bolt_timer <= 0.0:
				_bolt_timer = _rng.randf_range(2.8, 6.2)
				_spawn_lightning_bolt(v)

		# Update shooting star meteors
		if weather_id == &"weather/shooting-stars":
			var kept_meteors: Array[Dictionary] = []
			for m in _meteors:
				m["age"] = float(m["age"]) + dt
				if float(m["age"]) < float(m["dur"]):
					kept_meteors.append(m)
			_meteors = kept_meteors
			_bolt_timer -= dt
			if _bolt_timer <= 0.0:
				_bolt_timer = _rng.randf_range(0.9, 2.2)
				_meteors.append({
					"x": _rng.randf_range(v.x * 0.12, v.x * 0.92),
					"y": _rng.randf_range(12.0, v.y * 0.26),
					"vx": _rng.randf_range(-340.0, -190.0),
					"vy": _rng.randf_range(95.0, 180.0),
					"age": 0.0,
					"dur": _rng.randf_range(0.55, 0.95),
					"big": _rng.randf() < 0.35,
				})

	func _spawn_lightning_bolt(v: Vector2) -> void:
		var pts := PackedVector2Array()
		var x := _rng.randf_range(v.x * 0.14, v.x * 0.86)
		var y := 0.0
		var ground_y := _get_ground_screen_y(v)
		pts.append(Vector2(x, y))
		var branches: Array[PackedVector2Array] = []
		while y < ground_y:
			y = minf(y + _rng.randf_range(20.0, 38.0), ground_y)
			x += _rng.randf_range(-24.0, 24.0)
			pts.append(Vector2(roundf(x), roundf(y)))
			if _rng.randf() < 0.32 and y < ground_y * 0.78:
				var br := PackedVector2Array([Vector2(roundf(x), roundf(y))])
				var bx := x
				var by := y
				var dir := -1.0 if _rng.randf() < 0.5 else 1.0
				for _s in range(3):
					bx += dir * _rng.randf_range(10.0, 22.0)
					by += _rng.randf_range(14.0, 26.0)
					br.append(Vector2(roundf(bx), roundf(by)))
				branches.append(br)
		_bolts.append({"pts": pts, "branches": branches, "age": 0.0, "dur": 0.34})
		_flash_alpha = 0.42

	func _draw() -> void:
		if weather_id == &"":
			return
		var v := _get_view_size()
		var cam := _get_cam_offset()
		match weather_id:
			&"weather/rain":
				_draw_rain(v, cam, false)
			&"weather/storm":
				_draw_rain(v, cam, true)
			&"weather/snow":
				_draw_snow(v, cam, false)
			&"weather/blizzard":
				_draw_snow(v, cam, true)
			&"weather/fireflies":
				_draw_fireflies(v, cam)
			&"weather/falling-leaves":
				_draw_falling_leaves(v, cam)
			&"weather/cherry-blossoms":
				_draw_cherry_blossoms(v, cam)
			&"weather/fog":
				_draw_fog(v, cam)
			&"weather/clouds":
				_draw_clouds(v, cam)
			&"weather/aurora":
				_draw_aurora(v, cam)
			&"weather/god-rays":
				_draw_god_rays(v, cam)
			&"weather/shooting-stars":
				_draw_shooting_stars(v, cam)

	func _draw_rain(v: Vector2, cam: Vector2, stormy: bool) -> void:
		var slant := -0.34 if stormy else -0.20
		var ground_y := _get_ground_screen_y(v)
		var wash := Color(0.06, 0.07, 0.14, 0.24 if stormy else 0.15)
		draw_rect(Rect2(Vector2.ZERO, v), wash)
		if stormy:
			for b in _bolts:
				var u := float(b["age"]) / float(b["dur"])
				var flick := 1.0 if (u < 0.22 or (u > 0.36 and u < 0.56)) else maxf(0.0, 1.0 - (u - 0.56) * 2.5)
				if flick <= 0.02:
					continue
				var pts: PackedVector2Array = b["pts"]
				draw_polyline(pts, Color(0.42, 0.42, 1.0, 0.42 * flick), 5.0)
				draw_polyline(pts, Color(0.78, 0.92, 1.0, 0.85 * flick), 2.0)
				draw_polyline(pts, Color(1.0, 1.0, 1.0, flick), 1.0)
				for br in b["branches"]:
					draw_polyline(br, Color(0.65, 0.82, 1.0, 0.65 * flick), 1.0)
			if _flash_alpha > 0.01:
				draw_rect(Rect2(Vector2.ZERO, v), Color(0.78, 0.86, 1.0, _flash_alpha * 0.45))

		var drop_cols := [
			Color(0.32, 0.44, 0.66, 0.45),
			Color(0.42, 0.58, 0.82, 0.62),
			Color(0.58, 0.76, 0.94, 0.78),
			Color(0.86, 0.95, 1.0, 0.95),
		]
		var parallax_by_depth := [0.22, 0.45, 0.72, 1.0]
		var dir := Vector2(slant, 1.0).normalized()
		for p in _particles:
			var d: int = int(p["depth"])
			var sp: float = float(p["speed"])
			var l: float = float(p["len"])
			var px := fposmod(float(p["x"]) + time_elapsed * sp * slant - cam.x * parallax_by_depth[d], v.x)
			var max_y := ground_y + (6.0 if d >= 2 else -20.0 * float(2 - d))
			if max_y < 40.0:
				max_y = v.y
			var py := fposmod(float(p["y"]) + time_elapsed * sp - cam.y * parallax_by_depth[d], max_y + 24.0) - 16.0
			if py > max_y:
				continue
			var head := Vector2(floorf(px), floorf(py))
			var tail := (head - dir * l).floor()
			var col: Color = drop_cols[d]
			draw_line(tail, head, col, 1.0)
			if d == 3:
				draw_rect(Rect2(head, Vector2(1.0, 1.0)), Color(0.95, 0.98, 1.0, 0.95))

		for sp in _splashes:
			var u := float(sp["age"]) / float(sp["dur"])
			var a := (1.0 - u) * 0.78
			var sx := floorf(float(sp["x"]))
			var sy := floorf(ground_y + float(sp["dy"]))
			if bool(sp["ring"]):
				var rw := floorf(2.0 + u * 8.0)
				draw_rect(Rect2(sx - rw, sy, rw * 2.0, 1.0), Color(0.75, 0.88, 1.0, a * 0.75))
			else:
				var spread := floorf(1.0 + u * 5.0)
				var lift := floorf(sin(u * PI) * 4.0)
				var sc := Color(0.84, 0.94, 1.0, a)
				draw_rect(Rect2(sx - spread, sy - lift, 1.0, 1.0), sc)
				draw_rect(Rect2(sx + spread, sy - lift, 1.0, 1.0), sc)
				if u < 0.45:
					draw_rect(Rect2(sx, sy - 1.0, 1.0, 1.0), sc)

		draw_rect(Rect2(0.0, ground_y - 18.0, v.x, 22.0), Color(0.55, 0.68, 0.85, 0.08 if not stormy else 0.13))

	func _draw_snow(v: Vector2, cam: Vector2, blizzard: bool) -> void:
		if blizzard:
			draw_rect(Rect2(Vector2.ZERO, v), Color(0.68, 0.78, 0.92, 0.14))
			for g_i in range(4):
				var gy := fposmod(float(g_i) * 124.0 + sin(time_elapsed * 0.8 + g_i) * 28.0, v.y)
				var gx := fposmod(-time_elapsed * (240.0 + g_i * 55.0) + float(g_i) * 210.0, v.x + 280.0) - 280.0
				draw_rect(Rect2(floorf(gx), floorf(gy), 240.0, 16.0), Color(0.85, 0.92, 1.0, 0.08))

		var cols := [
			Color(0.58, 0.68, 0.84, 0.55),
			Color(0.82, 0.89, 0.98, 0.80),
			Color(1.0, 1.0, 1.0, 0.95),
		]
		var parallax := [0.25, 0.55, 0.90]
		for p in _particles:
			var d: int = int(p["depth"])
			var sway := sin(time_elapsed * (1.8 if not blizzard else 4.2) + float(p["phase"])) * float(p["sway"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) + sway - cam.x * parallax[d], v.x)
			var py := fposmod(float(p["y"]) + time_elapsed * float(p["vy"]) - cam.y * parallax[d], v.y)
			var pt := Vector2(floorf(px), floorf(py))
			var col: Color = cols[d]
			if blizzard:
				var streak := Vector2(-float(3 + d * 3), 1.0)
				draw_line(pt, pt + streak, col, 1.0)
			elif d == 0:
				draw_rect(Rect2(pt, Vector2(1.0, 1.0)), col)
			elif d == 1:
				draw_rect(Rect2(pt, Vector2(2.0, 2.0)), col)
			else:
				draw_rect(Rect2(pt + Vector2(1, 0), Vector2(1, 3)), col)
				draw_rect(Rect2(pt + Vector2(0, 1), Vector2(3, 1)), col)
				draw_rect(Rect2(pt + Vector2(1, 1), Vector2(1, 1)), Color(1.0, 1.0, 1.0, 1.0))

	func _draw_fireflies(v: Vector2, cam: Vector2) -> void:
		for p in _particles:
			var pulse := 0.5 + 0.5 * sin(time_elapsed * float(p["freq"]) * 2.2 + float(p["phase"]))
			if pulse < 0.14:
				continue
			var par: float = float(p["parallax"])
			var ox := sin(time_elapsed * 0.7 + float(p["phase"])) * float(p["rx"])
			var oy := cos(time_elapsed * 0.9 + float(p["phase"]) * 1.3) * float(p["ry"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) + ox - cam.x * par, v.x)
			var py := fposmod(float(p["y"]) + oy - cam.y * par * 0.5, v.y)
			var pt := Vector2(floorf(px), floorf(py))
			var big: bool = bool(p["big"])
			draw_circle(pt, 5.0 if big else 3.0, Color(0.60, 0.82, 0.16, 0.16 * pulse))
			draw_rect(Rect2(pt - Vector2(1, 1), Vector2(3, 3)), Color(0.84, 1.0, 0.35, 0.35 * pulse))
			draw_rect(Rect2(pt, Vector2(1, 1)), Color(0.98, 1.0, 0.85, pulse))

	func _draw_falling_leaves(v: Vector2, cam: Vector2) -> void:
		var families := [
			[Color("#8a3a14"), Color("#f0982e"), Color("#ffcf72")],
			[Color("#7c1c22"), Color("#e85a3c"), Color("#ff9a72")],
			[Color("#7a5c14"), Color("#e8c23a"), Color("#fff09a")],
		]
		var parallax := [0.3, 0.6, 0.92]
		for p in _particles:
			var d: int = int(p["depth"])
			var sway := sin(time_elapsed * 1.9 + float(p["phase"])) * float(p["sway"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) + sway - cam.x * parallax[d], v.x)
			var py := fposmod(float(p["y"]) + time_elapsed * float(p["vy"]) - cam.y * parallax[d], v.y)
			var pt := Vector2(floorf(px), floorf(py))
			var flip := sin(time_elapsed * float(p["spin"]) + float(p["phase"]))
			var pal: Array = families[int(p["family"])]
			var col: Color = pal[2] if flip > 0.35 else (pal[1] if flip > -0.35 else pal[0])
			var w := 3.0 if absf(flip) > 0.25 else 2.0
			var h := 2.0 if d > 0 else 1.0
			draw_rect(Rect2(pt, Vector2(w, h)), col)
			if d == 2 and w >= 3.0:
				draw_rect(Rect2(pt + Vector2(1.0, -1.0), Vector2(1.0, 1.0)), pal[0])

	func _draw_cherry_blossoms(v: Vector2, cam: Vector2) -> void:
		var parallax := [0.3, 0.6, 0.92]
		var pal := [Color("#d26a94"), Color("#f2a2c0"), Color("#ffd2e2"), Color("#fff4f8")]
		for p in _particles:
			var d: int = int(p["depth"])
			var sway := sin(time_elapsed * 2.1 + float(p["phase"])) * float(p["sway"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) + sway - cam.x * parallax[d], v.x)
			var py := fposmod(float(p["y"]) + time_elapsed * float(p["vy"]) - cam.y * parallax[d], v.y)
			var pt := Vector2(floorf(px), floorf(py))
			var shimmer := sin(time_elapsed * float(p["spin"]) + float(p["phase"]))
			var col: Color = pal[3] if shimmer > 0.55 else (pal[2] if shimmer > 0.0 else pal[1])
			if bool(p["blossom"]):
				draw_rect(Rect2(pt + Vector2(1, 0), Vector2(1, 3)), pal[2])
				draw_rect(Rect2(pt + Vector2(0, 1), Vector2(3, 1)), pal[2])
				draw_rect(Rect2(pt + Vector2(1, 1), Vector2(1, 1)), pal[0])
			else:
				draw_rect(Rect2(pt, Vector2(2.0 if d > 0 else 1.0, 1.0 if absf(shimmer) < 0.4 else 2.0)), col)

	func _draw_fog(v: Vector2, cam: Vector2) -> void:
		var cols := [
			Color(0.31, 0.29, 0.42, 0.14),
			Color(0.57, 0.55, 0.67, 0.16),
			Color(0.84, 0.82, 0.92, 0.18),
		]
		var parallax := [0.18, 0.40, 0.68]
		draw_rect(Rect2(0.0, v.y * 0.48, v.x, v.y * 0.52), Color(0.22, 0.20, 0.31, 0.12))
		for p in _particles:
			var d: int = int(p["depth"])
			var w: float = float(p["w"])
			var h: float = float(p["h"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) - cam.x * parallax[d], v.x + w) - w
			var py := float(p["y"]) + sin(time_elapsed * 0.45 + float(p["phase"])) * 5.0
			var col: Color = cols[d]
			draw_rect(Rect2(floorf(px), floorf(py), w, h), col)
			draw_rect(Rect2(floorf(px + w * 0.16), floorf(py - h * 0.25), w * 0.68, h * 0.45), Color(col.r, col.g, col.b, col.a * 0.75))

	func _draw_clouds(v: Vector2, cam: Vector2) -> void:
		var top_cols := [Color(0.50, 0.54, 0.70, 0.34), Color(0.72, 0.76, 0.88, 0.42), Color(0.90, 0.92, 0.98, 0.48)]
		var bot_cols := [Color(0.14, 0.15, 0.25, 0.30), Color(0.21, 0.23, 0.35, 0.36), Color(0.32, 0.35, 0.50, 0.40)]
		var parallax := [0.06, 0.12, 0.20]
		for p in _particles:
			var d: int = int(p["depth"])
			var w: float = float(p["w"])
			var h: float = float(p["h"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) - cam.x * parallax[d], v.x + w) - w
			var py := floorf(float(p["y"]))
			draw_rect(Rect2(floorf(px), py + h * 0.35, w, h * 0.65), bot_cols[d])
			draw_rect(Rect2(floorf(px + w * 0.14), py, w * 0.72, h * 0.55), top_cols[d])
			draw_rect(Rect2(floorf(px + w * 0.28), py - 4.0, w * 0.40, 6.0), top_cols[d])

	func _draw_aurora(v: Vector2, cam: Vector2) -> void:
		for p in _particles:
			var tw := 0.5 + 0.5 * sin(time_elapsed * 2.0 + float(p["phase"]))
			var sx := fposmod(float(p["x"]) - cam.x * 0.04, v.x)
			draw_rect(Rect2(floorf(sx), floorf(float(p["y"])), 1.0, 1.0), Color(0.86, 0.96, 1.0, 0.55 * float(p["bright"]) * tw))

		var step_x := 4.0
		var x := 0.0
		while x < v.x:
			var wx := x + cam.x * 0.10
			var wave := sin(wx * 0.011 + time_elapsed * 0.65) * 24.0 + sin(wx * 0.027 - time_elapsed * 0.95) * 11.0
			var shimmer := 0.55 + 0.45 * sin(wx * 0.045 + time_elapsed * 1.8)
			var base_y := floorf(v.y * 0.26 + wave)
			var curtain_h := floorf((52.0 + 34.0 * shimmer) * weather_intensity)
			draw_rect(Rect2(x, base_y - 4.0, step_x, 5.0), Color(0.60, 0.97, 0.75, 0.42 * shimmer))
			draw_rect(Rect2(x, base_y - curtain_h * 0.48, step_x, curtain_h * 0.48), Color(0.18, 0.80, 0.52, 0.24 * shimmer))
			draw_rect(Rect2(x, base_y - curtain_h, step_x, curtain_h * 0.52), Color(0.46, 0.24, 0.82, 0.16 * shimmer))
			x += step_x

	func _draw_god_rays(v: Vector2, cam: Vector2) -> void:
		var shafts := [
			{"x": 0.08, "w": 54.0, "a": 0.14, "spd": 0.55},
			{"x": 0.24, "w": 84.0, "a": 0.18, "spd": 0.42},
			{"x": 0.44, "w": 46.0, "a": 0.13, "spd": 0.68},
			{"x": 0.61, "w": 92.0, "a": 0.17, "spd": 0.38},
			{"x": 0.82, "w": 60.0, "a": 0.14, "spd": 0.52},
		]
		var slant_x := 190.0
		for i in range(shafts.size()):
			var s: Dictionary = shafts[i]
			var breathe := 0.72 + 0.28 * sin(time_elapsed * float(s["spd"]) + float(i) * 1.7)
			var sway := sin(time_elapsed * 0.35 + float(i)) * 16.0
			var top_x := fposmod(float(s["x"]) * v.x - cam.x * 0.15 + sway, v.x + 120.0) - 60.0
			var w: float = float(s["w"])
			var a: float = float(s["a"]) * breathe * weather_intensity
			var outer := PackedVector2Array([
				Vector2(top_x, 0.0),
				Vector2(top_x + w, 0.0),
				Vector2(top_x + w + slant_x, v.y),
				Vector2(top_x + slant_x, v.y),
			])
			draw_colored_polygon(outer, Color(0.95, 0.82, 0.48, a * 0.72))
			var inner := PackedVector2Array([
				Vector2(top_x + w * 0.25, 0.0),
				Vector2(top_x + w * 0.75, 0.0),
				Vector2(top_x + w * 0.75 + slant_x, v.y),
				Vector2(top_x + w * 0.25 + slant_x, v.y),
			])
			draw_colored_polygon(inner, Color(1.0, 0.95, 0.76, a))

		for p in _particles:
			var px := fposmod(float(p["x"]) + sin(time_elapsed * 0.5 + float(p["phase"])) * float(p["rx"]) - cam.x * 0.55, v.x)
			var py := fposmod(float(p["y"]) + cos(time_elapsed * 0.6 + float(p["phase"])) * float(p["ry"]) - cam.y * 0.35, v.y)
			var glow := 0.45 + 0.55 * sin(time_elapsed * 1.4 + float(p["phase"]))
			var pt := Vector2(floorf(px), floorf(py))
			var sz := 2.0 if bool(p["big"]) else 1.0
			draw_rect(Rect2(pt, Vector2(sz, sz)), Color(1.0, 0.94, 0.74, 0.75 * glow))

	func _draw_shooting_stars(v: Vector2, cam: Vector2) -> void:
		for p in _particles:
			var tw := 0.4 + 0.6 * (0.5 + 0.5 * sin(time_elapsed * float(p["freq"]) + float(p["phase"])))
			var sx := fposmod(float(p["x"]) - cam.x * 0.05, v.x)
			draw_rect(Rect2(floorf(sx), floorf(float(p["y"])), 1.0, 1.0), Color(0.86, 0.88, 1.0, 0.75 * float(p["bright"]) * tw))

		for m in _meteors:
			var age: float = float(m["age"])
			var dur: float = float(m["dur"])
			var u := age / dur
			var fade := sin(u * PI)
			var head := Vector2(float(m["x"]) + float(m["vx"]) * age, float(m["y"]) + float(m["vy"]) * age)
			var vel := Vector2(float(m["vx"]), float(m["vy"])).normalized()
			var trail_len := (48.0 if bool(m["big"]) else 28.0) * fade
			var mid := head - vel * trail_len * 0.45
			var tail := head - vel * trail_len
			draw_line(tail, mid, Color(0.88, 0.38, 0.48, 0.62 * fade), 1.0)
			draw_line(mid, head, Color(1.0, 0.84, 0.52, 0.9 * fade), 1.5 if bool(m["big"]) else 1.0)
			draw_rect(Rect2(head.floor() - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 1.0, 1.0, fade))
