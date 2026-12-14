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
const SNOW_COL_W := 4.0

const AURORA_1TO1_MODULE_PATH := "res://scripts/visual/weather_modules/aurora_1to1_module.gd"
const FIREFLIES_1TO1_MODULE_PATH := "res://scripts/visual/weather_modules/fireflies_1to1_module.gd"
const RAIN_1TO1_MODULE_PATH := "res://scripts/visual/weather_modules/rain_1to1_module.gd"
const SHOOTING_STARS_1TO1_MODULE_PATH := "res://scripts/visual/weather_modules/shooting_stars_1to1_module.gd"
const STORM_1TO1_MODULE_PATH := "res://scripts/visual/weather_modules/storm_1to1_module.gd"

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
	&"weather/shooting-stars-1to1",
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
		"fps": 60,
		"frameSize": [754, 496],
		"frames": 720,
		"script_path": AURORA_1TO1_MODULE_PATH,
	},
	&"weather/fireflies-1to1": {
		"id": "weather/fireflies-1to1",
		"id_name": &"weather/fireflies-1to1",
		"base_id": &"weather/fireflies",
		"category": "weather",
		"name": "Fireflies (1:1 Modular)",
		"desc": "1:1 native-pixel modular port of pixelfx Fireflies: 3 depth tiers drifting over the real meadow — close fireflies feature dark bodies, 30fps beating wings, double-pulse glow rhythms, glowing trails, cross glints, and quadratic bloom.",
		"loop": true,
		"fps": 60,
		"frameSize": [754, 496],
		"frames": 720,
		"script_path": FIREFLIES_1TO1_MODULE_PATH,
	},
	&"weather/rain-1to1": {
		"id": "weather/rain-1to1",
		"id_name": &"weather/rain-1to1",
		"base_id": &"weather/rain",
		"category": "weather",
		"name": "Rain (1:1 Modular)",
		"desc": "Split-layer 1:1 modular port of pixelfx Rain: darkened overcast sky, 4 slanted rain depths with FBM wind gusts, world-locked puddle strips with gliding glints, edge-on puddle rings, and crisp solid splash crowns.",
		"loop": true,
		"fps": 60,
		"frameSize": [754, 496],
		"frames": 480,
		"script_path": RAIN_1TO1_MODULE_PATH,
	},
	&"weather/shooting-stars-1to1": {
		"id": "weather/shooting-stars-1to1",
		"id_name": &"weather/shooting-stars-1to1",
		"base_id": &"weather/shooting-stars",
		"category": "weather",
		"name": "Shooting Stars (1:1 Modular)",
		"desc": "1:1 native-pixel modular port of pixelfx Shooting Stars: diagonal Milky Way dust band, cross-glint starfield, gold-to-rose meteors with twisting 1.6s plasma trains, and flaring breakup bursts layered behind clouds, mountains, and scenery.",
		"loop": true,
		"fps": 60,
		"frameSize": [754, 496],
		"frames": 600,
		"script_path": SHOOTING_STARS_1TO1_MODULE_PATH,
	},
	&"weather/storm-1to1": {
		"id": "weather/storm-1to1",
		"id_name": &"weather/storm-1to1",
		"base_id": &"weather/storm",
		"category": "weather",
		"name": "Storm (1:1 Modular)",
		"desc": "Multi-layer 1:1 modular port of pixelfx Storm: darkened storm sky and distant forked lightning behind the mountains, far rain behind scenery, plus foreground stepped-leader double-flash bolts, ground arcs, sparks, steam, near rain, and splashes.",
		"loop": true,
		"fps": 60,
		"frameSize": [754, 496],
		"frames": 600,
		"script_path": STORM_1TO1_MODULE_PATH,
	},
}

static var _soft_fog_tex: ImageTexture
static var _soft_vgrad_tex: ImageTexture
static var _sky_dark_grad_tex: ImageTexture
static var _unshaded_mix_mat: CanvasItemMaterial

var active_weather: StringName = &""
var intensity: float = 1.0
var ground_world_y: float = 385.0
var _ground_probed: bool = false

var _canvas: _WeatherDrawCanvas
var _active_module: Node
var _fog_deep_sky_layer: CanvasLayer
var _fog_mid_sky_layer: CanvasLayer
var _fog_world_back: Node2D
var _fog_back_canvas: _FogBackCanvas
var _snow_world_back: Node2D
var _snow_back_canvas: _SnowBackCanvas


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
	var host := _resolve_host(context)
	return set_weather_on_host(host, weather_id, weather_intensity)


static func set_weather_on_host(
	host: Node,
	weather_id: StringName,
	weather_intensity: float = 1.0,
	weather_clock: float = -1.0
) -> SceneWeatherOverlay:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	if weather_id == &"" or not is_weather_id(weather_id):
		clear_weather_on_host(host)
		return null
	var clamped_intensity := clampf(weather_intensity, 0.1, 2.5)
	var overlay := host.get_node_or_null(NodePath(OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	if overlay != null and is_instance_valid(overlay) and not overlay.is_queued_for_deletion():
		if overlay.active_weather == weather_id and is_equal_approx(overlay.intensity, clamped_intensity):
			return overlay
	else:
		overlay = SceneWeatherOverlay.new()
		overlay.name = OVERLAY_NODE_NAME
		host.add_child(overlay)
	overlay.configure(weather_id, clamped_intensity)
	if weather_clock >= 0.0:
		overlay.sync_weather_clock(weather_clock)
	return overlay


static func clear_weather(context: Node) -> void:
	if context == null or not context.is_inside_tree():
		return
	var host := _resolve_host(context)
	clear_weather_on_host(host)


static func clear_weather_on_host(host: Node) -> void:
	if host == null or not is_instance_valid(host):
		return
	var overlay := host.get_node_or_null(NodePath(OVERLAY_NODE_NAME)) as SceneWeatherOverlay
	if overlay != null and is_instance_valid(overlay):
		overlay.active_weather = &""
		overlay.visible = false
		overlay._clear_active_module()
		overlay._clear_aux_layers()
		overlay.name = &"SceneWeatherOverlay_Clearing"
		overlay.queue_free()


static func get_active_weather(context: Node) -> StringName:
	if context == null or not context.is_inside_tree():
		return &""
	var host := _resolve_host(context)
	return get_active_weather_on_host(host)


static func get_active_weather_on_host(host: Node) -> StringName:
	if host == null or not is_instance_valid(host):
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


func _exit_tree() -> void:
	_clear_active_module()
	_clear_aux_layers()
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.owner_overlay = null


func configure(weather_id: StringName, weather_intensity: float = 1.0) -> void:
	active_weather = weather_id
	intensity = clampf(weather_intensity, 0.1, 2.5)
	visible = active_weather != &""
	layer = _resolve_target_layer(active_weather)

	_clear_active_module()
	_clear_aux_layers()
	_ensure_canvas()

	var render_intensity := clampf(intensity * 0.62, 0.35, 1.4) if OS.has_feature("mobile") else intensity
	if MODULAR_WEATHER_DEFS.has(active_weather):
		_canvas.set_weather(&"", render_intensity)
		_canvas.visible = false
		var def: Dictionary = MODULAR_WEATHER_DEFS[active_weather]
		var script_path := String(def.get("script_path", ""))
		var mod_script := load(script_path) as Script if not script_path.is_empty() else null
		if mod_script != null:
			_active_module = mod_script.new()
			_active_module.name = "ModularWeather"
			if "owner_overlay" in _active_module:
				_active_module.set("owner_overlay", self)
			add_child(_active_module)
			if _active_module.has_method("configure"):
				_active_module.call("configure", render_intensity)
	else:
		_canvas.visible = visible
		_canvas.set_weather(active_weather, render_intensity)
		if active_weather == &"weather/fog":
			_setup_fog_aux_layers()
		elif active_weather == &"weather/snow":
			_setup_snow_aux_layers()


func get_active_module() -> Node:
	return _active_module


func sync_weather_clock(elapsed_seconds: float) -> void:
	var safe_clock := maxf(elapsed_seconds, 0.0)
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.time_elapsed = safe_clock
	if _active_module != null and is_instance_valid(_active_module) and _active_module.has_method("set_weather_clock"):
		_active_module.call("set_weather_clock", safe_clock)


static func release_shared_resources() -> void:
	_soft_fog_tex = null
	_soft_vgrad_tex = null
	_sky_dark_grad_tex = null
	_unshaded_mix_mat = null
	for script_path in [
		AURORA_1TO1_MODULE_PATH,
		FIREFLIES_1TO1_MODULE_PATH,
		RAIN_1TO1_MODULE_PATH,
		SHOOTING_STARS_1TO1_MODULE_PATH,
		STORM_1TO1_MODULE_PATH,
	]:
		if ResourceLoader.has_cached(script_path):
			var mod_script := ResourceLoader.load(script_path) as Script
			if mod_script != null and mod_script.has_method("release_shared_resources"):
				mod_script.call("release_shared_resources")


func get_ground_world_y() -> float:
	if not _ground_probed:
		_ground_probed = true
		var probe_x := 0.0
		var vp := get_viewport()
		if vp != null:
			var view_sz := vp.get_visible_rect().size
			var center_world := vp.get_canvas_transform().affine_inverse() * (view_sz * 0.5)
			probe_x = center_world.x
		ground_world_y = sample_ground_world_y(probe_x)
	return ground_world_y


func sample_ground_world_y(world_x: float) -> float:
	var vp := get_viewport()
	if vp == null:
		return ground_world_y
	var world_2d := vp.find_world_2d()
	if world_2d == null:
		return ground_world_y
	var space := world_2d.direct_space_state
	var exclude: Array[RID] = []
	for _attempt in range(6):
		var query := PhysicsRayQueryParameters2D.create(
			Vector2(world_x, -900.0),
			Vector2(world_x, 1200.0),
			1
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var col: Object = hit.get("collider")
		if col is TileMapLayer or (col is Node and String(col.name).to_lower().contains("ground")):
			var gy := float((hit["position"] as Vector2).y)
			ground_world_y = gy
			return gy
		if col is CollisionObject2D:
			exclude.append((col as CollisionObject2D).get_rid())
		else:
			break
	return ground_world_y


func sample_landing_surfaces_at(world_x: float) -> PackedFloat32Array:
	var ys := PackedFloat32Array()
	var vp := get_viewport()
	if vp == null:
		ys.append(ground_world_y)
		return ys
	var world_2d := vp.find_world_2d()
	if world_2d == null:
		ys.append(ground_world_y)
		return ys
	var space := world_2d.direct_space_state
	var exclude: Array[RID] = []
	for _attempt in range(6):
		var query := PhysicsRayQueryParameters2D.create(
			Vector2(world_x, -600.0),
			Vector2(world_x, 900.0),
			1 | 256
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var col: Object = hit.get("collider")
		var rid := RID()
		if col is CollisionObject2D:
			rid = (col as CollisionObject2D).get_rid()
		elif hit.has("rid"):
			rid = hit["rid"]
		if rid.is_valid():
			exclude.append(rid)

		var skip_body := false
		if col is Node and (col as Node).is_in_group("rope_anchor_only"):
			skip_body = true
		var normal: Vector2 = hit.get("normal", Vector2.UP)
		if not skip_body and normal.y < -0.45:
			var sy := float((hit["position"] as Vector2).y)
			var dup := false
			for existing in ys:
				if absf(existing - sy) < 4.0:
					dup = true
					break
			if not dup:
				ys.append(sy)
		var is_ground := col is TileMapLayer or (col is Node and String(col.name).to_lower().contains("ground"))
		if is_ground:
			break
		if not rid.is_valid():
			break

	if ys.is_empty():
		ys.append(ground_world_y)
	else:
		ys.sort()
	return ys


func get_ground_screen_y(view_size: Vector2) -> float:
	var vp := get_viewport()
	var world_y := get_ground_world_y()
	if vp != null:
		return (vp.get_canvas_transform() * Vector2(0.0, world_y)).y
	return view_size.y - 52.0


func _ensure_canvas() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		return
	_canvas = _WeatherDrawCanvas.new()
	_canvas.name = "WeatherCanvas"
	_canvas.owner_overlay = self
	add_child(_canvas)


func _clear_active_module() -> void:
	if _active_module != null and is_instance_valid(_active_module):
		if _active_module.has_method("cleanup"):
			_active_module.call("cleanup")
		if _active_module is CanvasItem:
			(_active_module as CanvasItem).visible = false
		_active_module.name = &"ModularWeather_Clearing"
		_active_module.queue_free()
	_active_module = null


func _clear_aux_layers() -> void:
	for n in [_fog_deep_sky_layer, _fog_mid_sky_layer, _fog_world_back, _snow_world_back]:
		if is_instance_valid(n):
			if n is CanvasItem:
				(n as CanvasItem).visible = false
			elif n is CanvasLayer:
				(n as CanvasLayer).visible = false
			n.queue_free()
	_fog_deep_sky_layer = null
	_fog_mid_sky_layer = null
	_fog_world_back = null
	_fog_back_canvas = null
	_snow_world_back = null
	_snow_back_canvas = null


func get_soft_fog_textures() -> Array:
	_ensure_soft_fog_textures()
	return [_soft_fog_tex, _soft_vgrad_tex]


static func _ensure_soft_fog_textures() -> void:
	if _unshaded_mix_mat == null:
		_unshaded_mix_mat = CanvasItemMaterial.new()
		_unshaded_mix_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_unshaded_mix_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	if _soft_fog_tex == null:
		# Smooth rounded radial-ellipse fog puff with silky zero-slope feathered border
		const W := 128
		const H := 64
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		var hx := float(W) * 0.5
		var hy := float(H) * 0.5
		for y in range(H):
			var dy := (float(y) + 0.5 - hy) / hy
			for x in range(W):
				var dx := (float(x) + 0.5 - hx) / hx
				var r2 := dx * dx + dy * dy
				if r2 >= 1.0:
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				else:
					var t := 1.0 - r2
					var a := t * t * (0.40 + 0.60 * t)
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_soft_fog_tex = ImageTexture.create_from_image(img)
	if _soft_vgrad_tex == null:
		# Smooth vertical ground-mist bell curve (zero at top & bottom, soft cushion near meadow)
		const GH := 64
		var vimg := Image.create(1, GH, false, Image.FORMAT_RGBA8)
		for y in range(GH):
			var u := (float(y) + 0.5) / float(GH)
			var up := smoothstep(0.0, 0.72, u)
			var down := 1.0 - smoothstep(0.76, 1.0, u)
			vimg.set_pixel(0, y, Color(1.0, 1.0, 1.0, up * up * down))
		_soft_vgrad_tex = ImageTexture.create_from_image(vimg)
	if _sky_dark_grad_tex == null:
		# Smooth Storm-style vertical sky darkening ramp (deepest overhead, softer at horizon)
		const SH := 64
		var simg := Image.create(1, SH, false, Image.FORMAT_RGBA8)
		for y in range(SH):
			var u := (float(y) + 0.5) / float(SH)
			var a := lerpf(1.0, 0.56, u)
			simg.set_pixel(0, y, Color(1.0, 1.0, 1.0, a))
		_sky_dark_grad_tex = ImageTexture.create_from_image(simg)


func _setup_fog_aux_layers() -> void:
	_ensure_soft_fog_textures()
	var a_scale := clampf(intensity, 0.25, 1.0)

	# 1. Deep sky darkening (layer -100, behind CloudLayer & MountainLayer — matches Storm)
	_fog_deep_sky_layer = CanvasLayer.new()
	_fog_deep_sky_layer.name = "FogDeepSkyLayer"
	_fog_deep_sky_layer.layer = _resolve_sky_layer()
	_fog_deep_sky_layer.follow_viewport_enabled = false
	add_child(_fog_deep_sky_layer)

	var deep_rect := TextureRect.new()
	deep_rect.name = "FogDeepSkyDarken"
	deep_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deep_rect.texture = _sky_dark_grad_tex
	deep_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	deep_rect.stretch_mode = TextureRect.STRETCH_SCALE
	deep_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	deep_rect.modulate = Color(0.04, 0.05, 0.11, 0.62 * a_scale)
	deep_rect.material = _unshaded_mix_mat
	_fog_deep_sky_layer.add_child(deep_rect)

	# 2. Mid atmosphere cloud/mountain dim (layer -1, over clouds & mountains, behind world scenery)
	_fog_mid_sky_layer = CanvasLayer.new()
	_fog_mid_sky_layer.name = "FogMidSkyLayer"
	_fog_mid_sky_layer.layer = -1
	_fog_mid_sky_layer.follow_viewport_enabled = false
	add_child(_fog_mid_sky_layer)

	var mid_rect := TextureRect.new()
	mid_rect.name = "FogMidSkyDarken"
	mid_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_rect.texture = _sky_dark_grad_tex
	mid_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mid_rect.stretch_mode = TextureRect.STRETCH_SCALE
	mid_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid_rect.modulate = Color(0.08, 0.09, 0.17, 0.34 * a_scale)
	mid_rect.material = _unshaded_mix_mat
	_fog_mid_sky_layer.add_child(mid_rect)

	# 3. Back/mid soft fog banks behind characters & props (world root z_index = -5)
	var world_root: Node = get_parent()
	if world_root is Node2D:
		_fog_world_back = Node2D.new()
		_fog_world_back.name = "FogWorldBack"
		_fog_world_back.z_index = -5
		_fog_world_back.z_as_relative = false
		_fog_world_back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		world_root.add_child(_fog_world_back)

		_fog_back_canvas = _FogBackCanvas.new()
		_fog_back_canvas.name = "FogBackPuffs"
		_fog_back_canvas.material = _unshaded_mix_mat
		_fog_back_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_fog_back_canvas.owner_canvas = _canvas
		_fog_world_back.add_child(_fog_back_canvas)


func sync_fog_world_back(view_size: Vector2) -> void:
	if not is_instance_valid(_fog_world_back) or not is_instance_valid(_fog_back_canvas):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var inv := vp.get_canvas_transform().affine_inverse()
	var world_tl := inv * Vector2.ZERO
	var world_br := inv * view_size
	_fog_world_back.global_position = world_tl
	_fog_world_back.scale = Vector2(
		(world_br.x - world_tl.x) / maxf(view_size.x, 1.0),
		(world_br.y - world_tl.y) / maxf(view_size.y, 1.0)
	)
	_fog_back_canvas.queue_redraw()


func has_fog_world_back() -> bool:
	return is_instance_valid(_fog_world_back) and is_instance_valid(_fog_back_canvas)


func _setup_snow_aux_layers() -> void:
	_ensure_soft_fog_textures()
	var world_root: Node = get_parent()
	if world_root is Node2D:
		_snow_world_back = Node2D.new()
		_snow_world_back.name = "SnowWorldBack"
		_snow_world_back.z_index = -5
		_snow_world_back.z_as_relative = false
		_snow_world_back.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_root.add_child(_snow_world_back)

		_snow_back_canvas = _SnowBackCanvas.new()
		_snow_back_canvas.name = "SnowBackFlakes"
		_snow_back_canvas.material = _unshaded_mix_mat
		_snow_back_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_snow_back_canvas.owner_canvas = _canvas
		_snow_world_back.add_child(_snow_back_canvas)


func sync_snow_world_back(view_size: Vector2) -> void:
	if not is_instance_valid(_snow_world_back) or not is_instance_valid(_snow_back_canvas):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var inv := vp.get_canvas_transform().affine_inverse()
	var world_tl := inv * Vector2.ZERO
	var world_br := inv * view_size
	_snow_world_back.global_position = world_tl
	_snow_world_back.scale = Vector2(
		(world_br.x - world_tl.x) / maxf(view_size.x, 1.0),
		(world_br.y - world_tl.y) / maxf(view_size.y, 1.0)
	)
	_snow_back_canvas.queue_redraw()


func has_snow_world_back() -> bool:
	return is_instance_valid(_snow_world_back) and is_instance_valid(_snow_back_canvas)


func resolve_sky_layer() -> int:
	return _resolve_sky_layer()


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


class _FogBackCanvas extends Node2D:
	var owner_canvas: Node2D

	func _draw() -> void:
		if owner_canvas == null or owner_canvas.weather_id != &"weather/fog":
			return
		var v := owner_canvas.call("_get_view_size") as Vector2
		var cam := owner_canvas.call("_get_cam_offset") as Vector2
		owner_canvas.call("draw_fog_pass", self, v, cam, true)


class _SnowBackCanvas extends Node2D:
	var owner_canvas: Node2D

	func _draw() -> void:
		if owner_canvas == null or owner_canvas.weather_id != &"weather/snow":
			return
		var v := owner_canvas.call("_get_view_size") as Vector2
		var cam := owner_canvas.call("_get_cam_offset") as Vector2
		owner_canvas.call("draw_snow_back", self, v, cam)


class _WeatherDrawCanvas extends Node2D:
	const _SNOW_COL_W := 4.0

	var owner_overlay: Node
	var weather_id: StringName = &""
	var weather_intensity: float = 1.0
	var time_elapsed: float = 0.0
	var _particles: Array[Dictionary] = []
	var _splashes: Array[Dictionary] = []
	var _bolts: Array[Dictionary] = []
	var _meteors: Array[Dictionary] = []
	var _snow_flakes: Array[Dictionary] = []
	var _snow_settled: Array[Dictionary] = []
	var _snow_piles: Dictionary = {}
	var _snow_piles_by_col: Dictionary = {}
	var _snow_surface_cache: Dictionary = {}
	var _snow_refresh_cursor: int = 0
	var _snow_refresh_accum: float = 0.0
	var _snow_melt_accum: float = 0.0
	var _snow_prewarmed: bool = false
	var _bolt_timer: float = 2.4
	var _flash_alpha: float = 0.0
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		process_priority = 100
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = mat
		_rng.seed = 20261129

	func set_weather(new_id: StringName, new_intensity: float) -> void:
		weather_id = new_id
		weather_intensity = new_intensity
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if weather_id == &"weather/fog" else CanvasItem.TEXTURE_FILTER_NEAREST
		time_elapsed = 0.0
		_flash_alpha = 0.0
		_bolt_timer = 1.4
		_particles.clear()
		_splashes.clear()
		_bolts.clear()
		_meteors.clear()
		_snow_flakes.clear()
		_snow_settled.clear()
		_snow_piles.clear()
		_snow_piles_by_col.clear()
		_snow_surface_cache.clear()
		_snow_refresh_cursor = 0
		_snow_refresh_accum = 0.0
		_snow_melt_accum = 0.0
		_snow_prewarmed = false
		if weather_id != &"":
			_seed_weather_state()
		queue_redraw()

	func _process(delta: float) -> void:
		if weather_id == &"":
			return
		var dt := clampf(delta, 0.0, 0.05)
		time_elapsed += dt
		_step_dynamic_events(dt)
		if weather_id == &"weather/fog" and owner_overlay != null:
			owner_overlay.sync_fog_world_back(_get_view_size())
		elif weather_id == &"weather/snow" and owner_overlay != null:
			owner_overlay.sync_snow_world_back(_get_view_size())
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
		if owner_overlay != null:
			return owner_overlay.get_ground_screen_y(view_size)
		return view_size.y - 52.0

	func _get_canvas_xform() -> Transform2D:
		var vp := get_viewport()
		return vp.get_canvas_transform() if vp != null else Transform2D.IDENTITY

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
				if owner_overlay != null:
					owner_overlay.call("get_soft_fog_textures")
				# World-anchored soft rounded fog banks across 3 depth tiers
				for i in range(34):
					var depth := 0 if i < 11 else (1 if i < 23 else 2)
					var h_above := _rng.randf_range(42.0, 140.0) if depth == 0 else (_rng.randf_range(16.0, 78.0) if depth == 1 else _rng.randf_range(-4.0, 36.0))
					var w := _rng.randf_range(210.0, 370.0) if depth == 0 else (_rng.randf_range(170.0, 310.0) if depth == 1 else _rng.randf_range(150.0, 275.0))
					var h := _rng.randf_range(62.0, 108.0) if depth == 0 else (_rng.randf_range(46.0, 82.0) if depth == 1 else _rng.randf_range(34.0, 62.0))
					var vx := _rng.randf_range(5.0, 11.0) if depth == 0 else (_rng.randf_range(9.0, 17.0) if depth == 1 else _rng.randf_range(13.0, 23.0))
					_particles.append({
						"x": _rng.randf_range(0.0, v.x + 420.0),
						"h_above": h_above,
						"w": w,
						"h": h,
						"vx": vx,
						"depth": depth,
						"phase": _rng.randf_range(0.0, TAU),
						"lobe_shift": _rng.randf_range(-0.16, 0.16),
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
		if not blizzard:
			# Far background snow specks (drawn at world z_index = -5 behind characters & props)
			var far_count := clampi(int(round(92.0 * weather_intensity)), 40, 180)
			for _i in range(far_count):
				_particles.append({
					"x": _rng.randf_range(0.0, v.x + 80.0),
					"y": _rng.randf_range(0.0, v.y + 64.0),
					"vx": _rng.randf_range(-18.0, -8.0),
					"vy": _rng.randf_range(22.0, 36.0),
					"phase": _rng.randf_range(0.0, TAU),
					"sway": _rng.randf_range(5.0, 14.0),
					"depth": 0,
				})
			_snow_flakes.clear()
			_snow_settled.clear()
			_snow_piles.clear()
			_snow_piles_by_col.clear()
			_snow_surface_cache.clear()
			_snow_refresh_cursor = 0
			_snow_refresh_accum = 0.0
			_snow_melt_accum = 0.0
			_snow_prewarmed = false
			return
		var vx_list := PackedFloat32Array([-180.0, -280.0, -400.0])
		var vy_list := PackedFloat32Array([62.0, 96.0, 138.0])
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

	func _make_world_snowflake(cam: Vector2, v: Vector2, spawn_top: bool, depth: int) -> Dictionary:
		var wx := cam.x + _rng.randf_range(-70.0, v.x + 70.0)
		var wy := cam.y - _rng.randf_range(6.0, 72.0) if spawn_top else cam.y + _rng.randf_range(-40.0, v.y * 0.85)
		return {
			"wx": wx,
			"wy": wy,
			"vx": _rng.randf_range(-24.0, -10.0) if depth == 1 else _rng.randf_range(-34.0, -16.0),
			"vy": _rng.randf_range(34.0, 56.0) if depth == 1 else _rng.randf_range(48.0, 74.0),
			"phase": _rng.randf_range(0.0, TAU),
			"sway": _rng.randf_range(10.0, 22.0) if depth == 1 else _rng.randf_range(14.0, 28.0),
			"depth": depth,
			"pass_roof": _rng.randf() < 0.22,
		}

	func _get_snow_surfaces(col_idx: int) -> PackedFloat32Array:
		if _snow_surface_cache.has(col_idx):
			return _snow_surface_cache[col_idx] as PackedFloat32Array
		var wx := (float(col_idx) + 0.5) * _SNOW_COL_W
		var surfs: PackedFloat32Array
		if owner_overlay != null:
			surfs = owner_overlay.sample_landing_surfaces_at(wx)
		else:
			surfs = PackedFloat32Array([385.0])
		_snow_surface_cache[col_idx] = surfs
		return surfs

	func _has_surface_near(col_idx: int, target_y: float) -> float:
		var surfs := _get_snow_surfaces(col_idx)
		for sy in surfs:
			if absf(sy - target_y) <= 6.0:
				return sy
		return NAN

	func _deposit_snow_pile(col_idx: int, sy: float, amount_delta: float, spread_neighbors: bool) -> void:
		var sy_bucket := int(round(sy / 4.0))
		var key := Vector2i(col_idx, sy_bucket)
		if _snow_piles.has(key):
			var pile: Dictionary = _snow_piles[key]
			pile["amount"] = minf(1.0, float(pile["amount"]) + amount_delta)
			pile["wy"] = sy
			pile["last_hit"] = time_elapsed
			pile["unsupported"] = false
		else:
			if _snow_piles.size() < 700:
				_snow_piles[key] = {
					"wx": float(col_idx) * _SNOW_COL_W,
					"wy": sy,
					"col": col_idx,
					"sy_bucket": sy_bucket,
					"amount": minf(1.0, amount_delta),
					"last_hit": time_elapsed,
					"unsupported": false,
				}
				if not _snow_piles_by_col.has(col_idx):
					_snow_piles_by_col[col_idx] = []
				(_snow_piles_by_col[col_idx] as Array).append(key)
		if spread_neighbors:
			for dcol: int in [-1, 1]:
				var n_sy := _has_surface_near(col_idx + dcol, sy)
				if not is_nan(n_sy):
					_deposit_snow_pile(col_idx + dcol, n_sy, amount_delta * 0.45, false)

	func _step_snow_landing(dt: float, v: Vector2, cam: Vector2) -> void:
		if _snow_flakes.is_empty():
			var mid_n := clampi(int(round(92.0 * weather_intensity)), 36, 170)
			var near_n := clampi(int(round(46.0 * weather_intensity)), 18, 90)
			for _i in range(mid_n):
				_snow_flakes.append(_make_world_snowflake(cam, v, false, 1))
			for _i in range(near_n):
				_snow_flakes.append(_make_world_snowflake(cam, v, false, 2))

		if not _snow_prewarmed:
			_snow_prewarmed = true
			for _w in range(28):
				_step_snow_landing_once(0.045, v, cam, false)

		_step_snow_landing_once(dt, v, cam, true)

	func _step_snow_landing_once(dt: float, v: Vector2, cam: Vector2, do_refresh: bool) -> void:
		# 1. Throttled O(1) surface column refresh (1 col per 0.05s -> auto-detects moved crates at near-zero CPU cost)
		if do_refresh and owner_overlay != null:
			_snow_refresh_accum += dt
			if _snow_refresh_accum >= 0.10:
				_snow_refresh_accum -= 0.10
				var col_min := int(floor((cam.x - 40.0) / _SNOW_COL_W))
				var col_max := int(floor((cam.x + v.x + 40.0) / _SNOW_COL_W))
				var col_span := maxi(1, col_max - col_min + 1)
				var cidx := col_min + posmod(_snow_refresh_cursor, col_span)
				_snow_refresh_cursor += 1
				var fresh_surfs: PackedFloat32Array = owner_overlay.sample_landing_surfaces_at((float(cidx) + 0.5) * _SNOW_COL_W)
				_snow_surface_cache[cidx] = fresh_surfs
				if _snow_piles_by_col.has(cidx):
					for key in (_snow_piles_by_col[cidx] as Array):
						if not _snow_piles.has(key):
							continue
						var pile: Dictionary = _snow_piles[key]
						var pwy := float(pile["wy"])
						var supported := false
						for sy in fresh_surfs:
							if absf(sy - pwy) <= 8.0:
								supported = true
								pile["wy"] = sy
								break
						pile["unsupported"] = not supported

		# 2. Age settled flakes & periodic gentle pile melting (every 0.25s)
		var kept_settled: Array[Dictionary] = []
		for sf in _snow_settled:
			var age := float(sf["age"]) + dt
			if age < float(sf["dur"]):
				sf["age"] = age
				kept_settled.append(sf)
		_snow_settled = kept_settled

		_snow_melt_accum += dt
		if _snow_melt_accum >= 0.25:
			var melt_dt := _snow_melt_accum
			_snow_melt_accum = 0.0
			var remove_keys: Array[Vector2i] = []
			var cam_mid_x := cam.x + v.x * 0.5
			for key in _snow_piles.keys():
				var pile: Dictionary = _snow_piles[key]
				var amt := float(pile["amount"])
				if bool(pile["unsupported"]):
					amt -= melt_dt * 1.4
				elif time_elapsed - float(pile["last_hit"]) > 10.0:
					amt -= melt_dt * 0.015
				pile["amount"] = amt
				if amt <= 0.01 or absf(float(pile["wx"]) - cam_mid_x) > 2200.0:
					remove_keys.append(key as Vector2i)
			for rk in remove_keys:
				_snow_piles.erase(rk)
				if _snow_piles_by_col.has(rk.x):
					var arr := _snow_piles_by_col[rk.x] as Array
					arr.erase(rk)
					if arr.is_empty():
						_snow_piles_by_col.erase(rk.x)

		# 3. Advance falling world-space snowflakes & land them on real surfaces
		var gust_vx := sin(time_elapsed * 0.55) * 14.0 + sin(time_elapsed * 1.25 + 1.4) * 6.0
		var left_b := cam.x - 80.0
		var right_b := cam.x + v.x + 80.0
		var span_x := right_b - left_b
		var bottom_b := cam.y + v.y + 80.0

		for fl in _snow_flakes:
			var d: int = int(fl["depth"])
			var prev_wy := float(fl["wy"])
			var sway_vx := cos(time_elapsed * 1.85 + float(fl["phase"])) * float(fl["sway"])
			var wx := float(fl["wx"]) + (float(fl["vx"]) + sway_vx + gust_vx) * dt
			var wy := prev_wy + float(fl["vy"]) * dt

			if wx < left_b or wx > right_b:
				wx = left_b + fposmod(wx - left_b, span_x)

			var col_idx := int(floor(wx / _SNOW_COL_W))
			var surfs := _get_snow_surfaces(col_idx)
			var landed := false
			var start_idx := 1 if (surfs.size() > 1 and bool(fl["pass_roof"])) else 0
			for si in range(start_idx, surfs.size()):
				var sy := surfs[si]
				if prev_wy <= sy + 3.0 and wy >= sy:
					landed = true
					_deposit_snow_pile(col_idx, sy, 0.30 if d == 2 else 0.18, true)
					if _snow_settled.size() < 190:
						_snow_settled.append({
							"wx": wx,
							"wy": sy,
							"age": 0.0,
							"dur": _rng.randf_range(4.2, 7.6),
							"big": d == 2,
						})
					var fresh := _make_world_snowflake(cam, v, true, d)
					for fk in fresh.keys():
						fl[fk] = fresh[fk]
					break

			if not landed:
				if wy > bottom_b:
					var fresh := _make_world_snowflake(cam, v, true, d)
					for fk in fresh.keys():
						fl[fk] = fresh[fk]
				else:
					fl["wx"] = wx
					fl["wy"] = wy

	func _step_dynamic_events(dt: float) -> void:
		var v := _get_view_size()
		# Update world-space surface-landing snow
		if weather_id == &"weather/snow":
			_step_snow_landing(dt, v, _get_cam_offset())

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
			var cam := _get_cam_offset()
			for _i in range(spawns):
				if _splashes.size() < 48:
					var wx := cam.x + _rng.randf_range(8.0, v.x - 8.0)
					var wy: float = owner_overlay.sample_ground_world_y(wx) if owner_overlay != null else 385.0
					_splashes.append({
						"wx": wx,
						"wy": wy + _rng.randf_range(-1.5, 6.0),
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
		var cam := _get_cam_offset()
		var pts := PackedVector2Array()
		var wx := cam.x + _rng.randf_range(v.x * 0.14, v.x * 0.86)
		var ground_wy: float = owner_overlay.sample_ground_world_y(wx) if owner_overlay != null else 385.0
		var wy := minf(cam.y, ground_wy - 220.0)
		pts.append(Vector2(wx, wy))
		var branches: Array[PackedVector2Array] = []
		while wy < ground_wy:
			wy = minf(wy + _rng.randf_range(20.0, 38.0), ground_wy)
			wx += _rng.randf_range(-24.0, 24.0)
			pts.append(Vector2(roundf(wx), roundf(wy)))
			if _rng.randf() < 0.32 and wy < ground_wy - 80.0:
				var br := PackedVector2Array([Vector2(roundf(wx), roundf(wy))])
				var bx := wx
				var by := wy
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
		var xform := _get_canvas_xform()
		var wash := Color(0.06, 0.07, 0.14, 0.24 if stormy else 0.15)
		draw_rect(Rect2(Vector2.ZERO, v), wash)
		if stormy:
			for b in _bolts:
				var u := float(b["age"]) / float(b["dur"])
				var flick := 1.0 if (u < 0.22 or (u > 0.36 and u < 0.56)) else maxf(0.0, 1.0 - (u - 0.56) * 2.5)
				if flick <= 0.02:
					continue
				var w_pts: PackedVector2Array = b["pts"]
				var s_pts := PackedVector2Array()
				s_pts.resize(w_pts.size())
				for pi in range(w_pts.size()):
					s_pts[pi] = xform * w_pts[pi]
				draw_polyline(s_pts, Color(0.42, 0.42, 1.0, 0.42 * flick), 5.0)
				draw_polyline(s_pts, Color(0.78, 0.92, 1.0, 0.85 * flick), 2.0)
				draw_polyline(s_pts, Color(1.0, 1.0, 1.0, flick), 1.0)
				for br in b["branches"]:
					var w_br: PackedVector2Array = br
					var s_br := PackedVector2Array()
					s_br.resize(w_br.size())
					for bi in range(w_br.size()):
						s_br[bi] = xform * w_br[bi]
					draw_polyline(s_br, Color(0.65, 0.82, 1.0, 0.65 * flick), 1.0)
			if _flash_alpha > 0.01:
				draw_rect(Rect2(Vector2.ZERO, v), Color(0.78, 0.86, 1.0, _flash_alpha * 0.45))

		var drop_cols := [
			Color(0.32, 0.44, 0.66, 0.45),
			Color(0.42, 0.58, 0.82, 0.62),
			Color(0.58, 0.76, 0.94, 0.78),
			Color(0.86, 0.95, 1.0, 0.95),
		]
		var parallax_by_depth := [0.28, 0.52, 0.78, 1.0]
		var dir := Vector2(slant, 1.0).normalized()
		# Constant wrap height so jumping / vertical camera motion never teleports drops!
		var wrap_h := v.y + 64.0
		for p in _particles:
			var d: int = int(p["depth"])
			var sp: float = float(p["speed"])
			var l: float = float(p["len"])
			var par: float = parallax_by_depth[d]
			var px := fposmod(float(p["x"]) + time_elapsed * sp * slant - cam.x * par, v.x)
			var py := fposmod(float(p["y"]) + time_elapsed * sp - cam.y * par, wrap_h) - 24.0
			var max_y := ground_y + (5.0 if d >= 2 else -22.0 * float(2 - d))
			var tail := Vector2(px, py) - dir * l
			if tail.y > max_y or py < -20.0:
				continue
			var head := Vector2(px, py)
			if head.y > max_y:
				var excess := head.y - max_y
				head -= dir * (excess / maxf(dir.y, 0.001))
			head = head.floor()
			tail = tail.floor()
			var col: Color = drop_cols[d]
			draw_line(tail, head, col, 1.0)
			if d == 3:
				draw_rect(Rect2(head, Vector2(1.0, 1.0)), Color(0.95, 0.98, 1.0, 0.95))

		# World-locked ground splashes & puddle rings
		for sp in _splashes:
			var pt := xform * Vector2(float(sp["wx"]), float(sp["wy"]))
			if pt.x < -16.0 or pt.x > v.x + 16.0 or pt.y < -16.0 or pt.y > v.y + 16.0:
				continue
			var u := float(sp["age"]) / float(sp["dur"])
			var a := (1.0 - u) * 0.78
			var sx := floorf(pt.x)
			var sy := floorf(pt.y)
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

		if stormy and ground_y < v.y + 24.0:
			draw_rect(Rect2(0.0, ground_y - 18.0, v.x, 22.0), Color(0.55, 0.68, 0.85, 0.13))

	func draw_snow_back(target: CanvasItem, v: Vector2, cam: Vector2) -> void:
		var ground_y := _get_ground_screen_y(v)
		var wrap_h := v.y + 64.0
		var span_x := v.x + 80.0
		var far_col := Color(0.68, 0.78, 0.94, 0.56)
		for p in _particles:
			var sway := sin(time_elapsed * 1.55 + float(p["phase"])) * float(p["sway"])
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) + sway - cam.x * 0.42, span_x) - 40.0
			var py := fposmod(float(p["y"]) + time_elapsed * float(p["vy"]) - cam.y * 0.42, wrap_h) - 24.0
			if py > ground_y - 4.0 or py < -16.0:
				continue
			var fade := clampf((ground_y - 4.0 - py) / 28.0, 0.15, 1.0)
			target.draw_rect(Rect2(floorf(px), floorf(py), 1.0, 1.0), Color(far_col.r, far_col.g, far_col.b, far_col.a * fade))

	func _draw_snow(v: Vector2, cam: Vector2, blizzard: bool) -> void:
		if blizzard:
			draw_rect(Rect2(Vector2.ZERO, v), Color(0.68, 0.78, 0.92, 0.14))
			for g_i in range(4):
				var gy := fposmod(float(g_i) * 124.0 + sin(time_elapsed * 0.8 + g_i) * 28.0, v.y)
				var gx := fposmod(-time_elapsed * (240.0 + g_i * 55.0) + float(g_i) * 210.0, v.x + 280.0) - 280.0
				draw_rect(Rect2(floorf(gx), floorf(gy), 240.0, 16.0), Color(0.85, 0.92, 1.0, 0.08))
			var b_cols := [
				Color(0.58, 0.68, 0.84, 0.55),
				Color(0.82, 0.89, 0.98, 0.80),
				Color(1.0, 1.0, 1.0, 0.95),
			]
			var b_par := [0.25, 0.55, 0.90]
			for p in _particles:
				var d: int = int(p["depth"])
				var sway := sin(time_elapsed * 4.2 + float(p["phase"])) * float(p["sway"])
				var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) + sway - cam.x * b_par[d], v.x)
				var py := fposmod(float(p["y"]) + time_elapsed * float(p["vy"]) - cam.y * b_par[d], v.y)
				var pt := Vector2(floorf(px), floorf(py))
				draw_line(pt, pt + Vector2(-float(3 + d * 3), 1.0), b_cols[d], 1.0)
			return

		# Surface-landing snow (weather/snow)
		var has_back: bool = owner_overlay != null and bool(owner_overlay.has_snow_world_back())
		if not has_back:
			draw_snow_back(self, v, cam)

		var xform := _get_canvas_xform()
		var col_w := _SNOW_COL_W

		# 1. Accumulating world-locked snow dusting / caps along real surfaces (ground, Stand roof, Lamp bars, crates)
		for key in _snow_piles.keys():
			var pile: Dictionary = _snow_piles[key]
			var amt := float(pile["amount"])
			if amt < 0.08:
				continue
			var p0 := xform * Vector2(float(pile["wx"]), float(pile["wy"]))
			if p0.x < -col_w - 4.0 or p0.x > v.x + 4.0 or p0.y < -12.0 or p0.y > v.y + 12.0:
				continue
			var col_idx: int = int(pile["col"])
			var sy_b: int = int(pile["sy_bucket"])
			var has_left := _snow_piles.has(Vector2i(col_idx - 1, sy_b)) and float((_snow_piles[Vector2i(col_idx - 1, sy_b)] as Dictionary)["amount"]) >= 0.08
			var has_right := _snow_piles.has(Vector2i(col_idx + 1, sy_b)) and float((_snow_piles[Vector2i(col_idx + 1, sy_b)] as Dictionary)["amount"]) >= 0.08
			var hash_v := posmod(col_idx * 37 + sy_b * 17, 11)
			var h_px := 1.0
			if amt >= 0.85:
				h_px = 4.0 if hash_v < 5 else 3.0
			elif amt >= 0.56:
				h_px = 3.0 if hash_v < 6 else 2.0
			elif amt >= 0.28:
				h_px = 2.0
			var rx := floorf(p0.x)
			var rw := col_w
			# Cozy rounded pixel-art ends on roofs, crossbars, and crate corners
			if not has_left and not has_right:
				h_px = minf(h_px, 2.0)
				rx += 1.0
				rw = maxf(2.0, col_w - 2.0)
			elif not has_left:
				h_px = maxf(1.0, h_px - 1.0)
				rx += 1.0
				rw = maxf(2.0, col_w - 1.0)
			elif not has_right:
				h_px = maxf(1.0, h_px - 1.0)
				rw = maxf(2.0, col_w - 1.0)

			var ry := floorf(p0.y)
			var fade := clampf((amt - 0.06) / 0.28, 0.35, 1.0)
			if h_px >= 3.0:
				# Cool ice-blue underside shadow hugging the surface
				draw_rect(Rect2(rx, ry, rw, 1.0), Color(0.55, 0.66, 0.83, 0.60 * fade))
				draw_rect(Rect2(rx, ry - h_px + 2.0, rw, h_px - 2.0), Color(0.81, 0.88, 0.98, 0.86 * fade))
				draw_rect(Rect2(rx, ry - h_px + 1.0, rw, 1.0), Color(0.97, 0.99, 1.0, 0.95 * fade))
			elif h_px >= 2.0:
				draw_rect(Rect2(rx, ry, rw, 1.0), Color(0.80, 0.87, 0.98, 0.82 * fade))
				draw_rect(Rect2(rx, ry - 1.0, rw, 1.0), Color(0.97, 0.99, 1.0, 0.93 * fade))
			else:
				draw_rect(Rect2(rx, ry - 1.0, rw, 1.0), Color(0.94, 0.97, 1.0, 0.78 * fade))

			# Subtle twinkling frost glint on accumulated snow
			if hash_v == 0 and amt >= 0.45:
				var tw := sin(time_elapsed * 2.4 + float(col_idx) * 1.7)
				if tw > 0.78:
					draw_rect(Rect2(rx + 1.0, ry - h_px, 1.0, 1.0), Color(1.0, 1.0, 1.0, (tw - 0.78) / 0.22))

		# 2. Individual freshly landed resting snowflakes melting gently on surfaces
		for sf in _snow_settled:
			var pt := xform * Vector2(float(sf["wx"]), float(sf["wy"]))
			if pt.x < -8.0 or pt.x > v.x + 8.0 or pt.y < -8.0 or pt.y > v.y + 8.0:
				continue
			var u := float(sf["age"]) / maxf(float(sf["dur"]), 0.01)
			var fade := 1.0 if u < 0.65 else clampf((1.0 - u) / 0.35, 0.0, 1.0)
			var sx := floorf(pt.x)
			var sy := floorf(pt.y) - 1.0
			if bool(sf["big"]):
				draw_rect(Rect2(sx - 1.0, sy, 3.0, 1.0), Color(0.84, 0.91, 0.99, 0.82 * fade))
				draw_rect(Rect2(sx, sy - 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.95 * fade))
			else:
				draw_rect(Rect2(sx, sy, 2.0, 1.0), Color(0.95, 0.98, 1.0, 0.85 * fade))

		# 3. Falling world-space mid & near snowflakes
		var mid_col := Color(0.85, 0.91, 0.99, 0.84)
		var near_arm := Color(0.82, 0.90, 0.99, 0.88)
		var near_core := Color(1.0, 1.0, 1.0, 0.98)
		for fl in _snow_flakes:
			var pt := xform * Vector2(float(fl["wx"]), float(fl["wy"]))
			if pt.x < -8.0 or pt.x > v.x + 8.0 or pt.y < -8.0 or pt.y > v.y + 8.0:
				continue
			var p := pt.floor()
			if int(fl["depth"]) == 1:
				draw_rect(Rect2(p, Vector2(2.0, 2.0)), mid_col)
				draw_rect(Rect2(p, Vector2(1.0, 1.0)), near_core)
			else:
				draw_rect(Rect2(p + Vector2(1.0, 0.0), Vector2(1.0, 3.0)), near_arm)
				draw_rect(Rect2(p + Vector2(0.0, 1.0), Vector2(3.0, 1.0)), near_arm)
				draw_rect(Rect2(p + Vector2(1.0, 1.0), Vector2(1.0, 1.0)), near_core)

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
		var has_back: bool = owner_overlay != null and bool(owner_overlay.has_fog_world_back())
		if not has_back:
			draw_fog_pass(self, v, cam, true)
		draw_fog_pass(self, v, cam, false)

	func draw_fog_pass(target: CanvasItem, v: Vector2, cam: Vector2, back_pass: bool) -> void:
		if owner_overlay == null:
			return
		var fog_textures: Array = owner_overlay.call("get_soft_fog_textures")
		var puff_tex := fog_textures[0] as Texture2D
		var vgrad_tex := fog_textures[1] as Texture2D
		var ground_y := _get_ground_screen_y(v)
		var a_scale := clampf(weather_intensity, 0.25, 1.15)

		# Smooth vertical ground-mist cushion anchored cleanly to real terrain ground_y
		if back_pass and ground_y < v.y + 180.0 and ground_y > -120.0:
			var band_top := ground_y - 165.0
			var band_h := 195.0
			target.draw_texture_rect(
				vgrad_tex,
				Rect2(0.0, band_top, v.x, band_h),
				false,
				Color(0.30, 0.31, 0.44, 0.26 * a_scale)
			)

		# Soft round-edged multi-lobe fog puffs with world-anchored ground parallax
		# (depth 0 matches distant landmarks 0.62, depth 1 is 0.88, depth 2 ground fog is 1.0 world-locked!)
		var cols := [
			Color(0.40, 0.41, 0.56, 0.17 * a_scale),
			Color(0.58, 0.59, 0.74, 0.16 * a_scale),
			Color(0.76, 0.77, 0.89, 0.15 * a_scale),
		]
		var parallax := [0.62, 0.88, 1.0]
		var span_pad := 420.0
		var span_x := v.x + span_pad
		for p in _particles:
			var d: int = int(p["depth"])
			if back_pass and d == 2:
				continue
			if not back_pass and d != 2:
				continue
			var w: float = float(p["w"])
			var h: float = float(p["h"])
			var par: float = parallax[d]
			var px := fposmod(float(p["x"]) + time_elapsed * float(p["vx"]) - cam.x * par, span_x) - span_pad * 0.5 - w * 0.5
			if px + w < -40.0 or px > v.x + 40.0:
				continue
			var bob := sin(time_elapsed * 0.45 + float(p["phase"])) * (3.5 if d == 2 else 5.0)
			var cy := ground_y - float(p["h_above"]) + bob
			if cy - h > v.y + 30.0 or cy + h < -30.0:
				continue
			var col: Color = cols[d]
			var shift := float(p["lobe_shift"]) * w
			# Wide soft base pillow
			target.draw_texture_rect(puff_tex, Rect2(px, cy - h * 0.55, w, h), false, col)
			# Rounded upper crest lobe (offset slightly for organic cloud silhouette)
			var crest_col := Color(col.r, col.g, col.b, col.a * 0.72)
			target.draw_texture_rect(
				puff_tex,
				Rect2(px + w * 0.16 + shift, cy - h * 0.82, w * 0.68, h * 0.72),
				false,
				crest_col
			)
			# Gentle trailing wisp lobe
			var tail_col := Color(col.r, col.g, col.b, col.a * 0.55)
			target.draw_texture_rect(
				puff_tex,
				Rect2(px + w * 0.28 - shift * 0.8, cy - h * 0.42, w * 0.62, h * 0.68),
				false,
				tail_col
			)

		# Delicate foreground meadow breath hugging the grass (strictly anchored to ground_y)
		if not back_pass and ground_y < v.y + 90.0 and ground_y > -60.0:
			target.draw_texture_rect(
				vgrad_tex,
				Rect2(0.0, ground_y - 68.0, v.x, 86.0),
				false,
				Color(0.72, 0.73, 0.86, 0.14 * a_scale)
			)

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
