class_name RealTest1TimeView extends Node2D

const MOON_TEXTURE: Texture2D = preload("res://images/backgrounds/handmade/celestial_moon.png")

@export_group("World Time")
@export var use_world_time: bool = true
@export var enable_world_weather: bool = true
@export var poll_world_time_visuals: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25

@export_group("Celestial Sky Arc")
## Sun & Moon follow smooth natural sky arcs behind the mountain ridge.
@export_range(0.0, 1.0) var sun_screen_left: float = 0.05
@export_range(0.0, 1.0) var sun_screen_right: float = 0.95
@export_range(0.0, 1.0) var sun_horizon_y: float = 0.64
@export_range(0.0, 1.0) var sun_noon_y: float = 0.25
## Halo diameter around noon/midnight, as a fraction of screen height.
@export_range(0.1, 1.5) var sun_noon_size: float = 0.36
@export_range(0.04, 0.5) var sun_disc_size: float = 0.145
@export var sun_noon_color: Color = Color(1.0, 0.94, 0.36, 1.0)
@export var sun_dawn_color: Color = Color(1.0, 0.46, 0.22, 1.0)
@export var sun_dusk_color: Color = Color(0.96, 0.16, 0.12, 1.0)
@export_range(0.1, 1.5) var moon_halo_size: float = 0.24
@export var moon_disc_color: Color = Color(0.92, 0.96, 1.0, 1.0)
@export var moon_halo_color: Color = Color(0.55, 0.72, 1.0, 0.55)

@export_group("Scene Gradient")
@export var gradient_overlay_path: NodePath = ^"TimeGradientLayer/GradientOverlay"
@export var day_top_color: Color = Color(0.35, 0.62, 1.0, 0.10)
@export var day_bottom_color: Color = Color(1.0, 0.96, 0.66, 0.08)
@export var dawn_top_color: Color = Color(1.0, 0.45, 0.22, 0.18)
@export var dawn_bottom_color: Color = Color(1.0, 0.77, 0.31, 0.12)
@export var night_top_color: Color = Color(0.02, 0.04, 0.16, 0.44)
@export var night_bottom_color: Color = Color(0.07, 0.10, 0.24, 0.30)
@export var horizon_glow_color: Color = Color(1.0, 0.62, 0.22, 0.11)

var sun_layer: CanvasLayer
var sun_root: Node2D
var sun_halo: Sprite2D
var sun_disc: Sprite2D
var sun_core: Sprite2D
var sun_sprite: Sprite2D
var moon_root: Node2D
var moon_halo: Sprite2D
var moon_disc: Sprite2D
var celestial_directional_light: DirectionalLight2D
var gradient_overlay: ColorRect
var gradient_material: ShaderMaterial
var world_time_poll_timer: float = 0.0


func _ready() -> void:
	_build_screen_sun()
	_build_directional_celestial_light()
	_cache_gradient_overlay()
	_build_gradient_overlay()
	_connect_world_time()
	_update_from_current_time()
	SpriteNormalMapBinder.apply_to_subtree(self)
	if not child_entered_tree.is_connected(_on_child_entered_tree):
		child_entered_tree.connect(_on_child_entered_tree)
	set_process(use_world_time and poll_world_time_visuals)
	if enable_world_weather:
		call_deferred("_sync_world_weather")


func supports_world_weather() -> bool:
	return enable_world_weather


func _sync_world_weather() -> void:
	if not enable_world_weather or not is_inside_tree():
		return
	if get_tree().current_scene != self:
		return
	var weather_system := get_node_or_null("/root/WeatherSystem")
	if weather_system != null and weather_system.has_method("sync_scene"):
		weather_system.call("sync_scene", self)


func _on_child_entered_tree(node: Node) -> void:
	call_deferred("_bind_node_normals", node)


func _bind_node_normals(node: Node) -> void:
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		SpriteNormalMapBinder.apply_to_subtree(node)


func _process(delta: float) -> void:
	if not use_world_time or not poll_world_time_visuals:
		set_process(false)
		return

	if not has_node("/root/WorldTime"):
		return

	world_time_poll_timer -= delta
	if world_time_poll_seconds > 0.0 and world_time_poll_timer > 0.0:
		return

	world_time_poll_timer = world_time_poll_seconds
	_update_from_time_snapshot(get_node_or_null("/root/WorldTime").call("get_snapshot"))


func _cache_gradient_overlay() -> void:
	gradient_overlay = get_node_or_null(gradient_overlay_path) as ColorRect


func _build_gradient_overlay() -> void:
	if gradient_overlay == null:
		return

	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.35, 0.62, 1.0, 0.10);
uniform vec4 bottom_color : source_color = vec4(1.0, 0.96, 0.66, 0.08);
uniform vec4 horizon_color : source_color = vec4(1.0, 0.62, 0.22, 0.18);
uniform float horizon_strength = 0.0;
uniform float horizon_y = 0.72;

void fragment() {
	float y = clamp(UV.y, 0.0, 1.0);
	float blend = smoothstep(0.0, 1.0, y);
	vec4 base_color = mix(top_color, bottom_color, blend);
	float horizon_band = 1.0 - smoothstep(0.0, 0.42, abs(y - horizon_y));
	vec4 horizon_mix = horizon_color * horizon_band * horizon_strength;
	COLOR = vec4(
		mix(base_color.rgb, horizon_color.rgb, horizon_band * horizon_strength),
		clamp(base_color.a + horizon_mix.a, 0.0, 1.0)
	);
}
"""
	gradient_material = ShaderMaterial.new()
	gradient_material.shader = shader
	gradient_overlay.material = gradient_material


func _connect_world_time() -> void:
	if not use_world_time or not has_node("/root/WorldTime"):
		return

	var world_time := get_node_or_null("/root/WorldTime")
	var callback := Callable(self, "_on_world_time_changed")
	if world_time.has_signal("time_changed") and not world_time.is_connected("time_changed", callback):
		world_time.connect("time_changed", callback)


func _update_from_current_time() -> void:
	if use_world_time and has_node("/root/WorldTime"):
		_update_from_time_snapshot(get_node_or_null("/root/WorldTime").call("get_snapshot"))
		return

	_update_from_time_snapshot({
		"is_daylight": true,
		"daylight_progress": 0.0,
		"night_progress": 0.0,
		"period": &"dawn",
	})


func _on_world_time_changed(snapshot: Dictionary) -> void:
	_update_from_time_snapshot(snapshot)


func _update_from_time_snapshot(snapshot: Dictionary) -> void:
	var daylight_progress := float(snapshot.get("daylight_progress", 0.0))
	var night_progress := float(snapshot.get("night_progress", 0.0))
	var is_daylight := bool(snapshot.get("is_daylight", true))
	var noon_strength := sin(clampf(daylight_progress, 0.0, 1.0) * PI)

	_update_celestials(is_daylight, daylight_progress, night_progress, noon_strength)
	_update_directional_celestial_light(is_daylight, daylight_progress, night_progress)
	_update_gradient(StringName(snapshot.get("period", &"day")), noon_strength, is_daylight, night_progress)


# Screen sun & moon -----------------------------------------------------------

func _build_screen_sun() -> void:
	sun_layer = CanvasLayer.new()
	sun_layer.name = "SunScreenLayer"
	# Renders at the front of the background stack (-100, index 0): stays crisp
	# over the sky gradient while passing cleanly behind the mountains (-99).
	sun_layer.layer = -100
	add_child(sun_layer)
	move_child(sun_layer, 0)

	var additive_mat := CanvasItemMaterial.new()
	additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var halo_texture := _make_celestial_halo_texture()
	var sun_orb_texture := _make_sun_orb_texture()
	var sun_core_texture := _make_sun_core_texture()

	sun_root = Node2D.new()
	sun_root.name = "SunRoot"
	sun_layer.add_child(sun_root)

	sun_halo = Sprite2D.new()
	sun_halo.name = "SunHalo"
	sun_halo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sun_halo.texture = halo_texture
	sun_halo.material = additive_mat
	sun_root.add_child(sun_halo)

	sun_disc = Sprite2D.new()
	sun_disc.name = "SunDisc"
	sun_disc.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sun_disc.texture = sun_orb_texture
	sun_root.add_child(sun_disc)

	sun_core = Sprite2D.new()
	sun_core.name = "SunCore"
	sun_core.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sun_core.texture = sun_core_texture
	sun_core.material = additive_mat
	sun_root.add_child(sun_core)
	sun_sprite = sun_halo

	moon_root = Node2D.new()
	moon_root.name = "MoonRoot"
	sun_layer.add_child(moon_root)

	moon_halo = Sprite2D.new()
	moon_halo.name = "MoonHalo"
	moon_halo.texture = halo_texture
	moon_halo.material = additive_mat
	moon_root.add_child(moon_halo)

	moon_disc = Sprite2D.new()
	moon_disc.name = "MoonDisc"
	moon_disc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	moon_disc.texture = MOON_TEXTURE
	moon_root.add_child(moon_disc)


func _build_directional_celestial_light() -> void:
	celestial_directional_light = DirectionalLight2D.new()
	celestial_directional_light.name = "CelestialDirectionalLight"
	celestial_directional_light.blend_mode = Light2D.BLEND_MODE_ADD
	celestial_directional_light.range_layer_min = -10
	celestial_directional_light.range_layer_max = 10
	add_child(celestial_directional_light)


func _make_celestial_halo_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.54, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.72),
		Color(1.0, 1.0, 1.0, 0.36),
		Color(1.0, 1.0, 1.0, 0.10),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 256
	texture.height = 256
	return texture


func _make_sun_orb_texture() -> GradientTexture2D:
	# Smooth glowing ball of light: bright center fading softly through its limb.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.30, 0.45, 0.60, 0.80, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.98),
		Color(1.0, 1.0, 1.0, 0.95),
		Color(1.0, 1.0, 1.0, 0.76),
		Color(1.0, 1.0, 1.0, 0.28),
		Color(1.0, 1.0, 1.0, 0.05),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 256
	texture.height = 256
	return texture


func _make_sun_core_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.36, 0.72, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.95),
		Color(1.0, 1.0, 1.0, 0.52),
		Color(1.0, 1.0, 1.0, 0.10),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 256
	texture.height = 256
	return texture


func _update_celestials(
	is_daylight: bool,
	daylight_progress: float,
	night_progress: float,
	noon_strength: float
) -> void:
	if sun_layer == null:
		return

	sun_layer.visible = true
	var screen_size := Vector2(get_viewport().get_visible_rect().size)
	if screen_size.x <= 1.0 or screen_size.y <= 1.0:
		screen_size = Vector2(754.0, 496.0)

	if sun_root != null:
		sun_root.visible = is_daylight
		if is_daylight:
			var p := clampf(daylight_progress, 0.0, 1.0)
			var sun_alpha := smoothstep(0.0, 0.05, p) * (1.0 - smoothstep(0.95, 1.0, p))
			sun_root.position = sun_screen_position(
				p,
				screen_size,
				sun_screen_left,
				sun_screen_right,
				sun_horizon_y,
				sun_noon_y
			)
			var shape := sun_shape_for_noon_strength(noon_strength)
			var halo_diameter := sun_noon_size * screen_size.y
			sun_halo.scale = shape * (halo_diameter / 256.0)
			var orb_diameter := sun_disc_size * screen_size.y
			var orb_scale := Vector2.ONE * (orb_diameter / 256.0)
			var tint := sun_color_for_progress(p, sun_dawn_color, sun_noon_color, sun_dusk_color)
			sun_halo.modulate = Color(tint.r, tint.g, tint.b, 0.80 * sun_alpha)
			sun_disc.scale = orb_scale
			sun_disc.modulate = Color(tint.r, tint.g, tint.b, sun_alpha)
			if sun_core != null:
				var core_tint := tint.lerp(Color(1.0, 0.99, 0.86, 1.0), 0.35 + 0.30 * noon_strength)
				sun_core.scale = orb_scale * 0.72
				sun_core.modulate = Color(core_tint.r, core_tint.g, core_tint.b, 0.62 * sun_alpha)

	if moon_root != null:
		moon_root.visible = not is_daylight
		if not is_daylight:
			var np := clampf(night_progress, 0.0, 1.0)
			var moon_elev := sin(np * PI)
			var moon_alpha := smoothstep(0.0, 0.07, np) * (1.0 - smoothstep(0.93, 1.0, np))
			moon_root.position = moon_screen_position(
				np,
				screen_size,
				sun_screen_left,
				sun_screen_right,
				sun_horizon_y,
				sun_noon_y
			)
			var halo_diameter := moon_halo_size * screen_size.y
			moon_halo.scale = Vector2.ONE * (halo_diameter / 256.0)
			moon_halo.modulate = Color(
				moon_halo_color.r,
				moon_halo_color.g,
				moon_halo_color.b,
				moon_halo_color.a * moon_alpha * (0.6 + 0.4 * moon_elev)
			)
			moon_disc.scale = Vector2.ONE
			moon_disc.modulate = Color(moon_disc_color.r, moon_disc_color.g, moon_disc_color.b, moon_alpha)


func _update_directional_celestial_light(
	is_daylight: bool,
	daylight_progress: float,
	night_progress: float
) -> void:
	if celestial_directional_light == null:
		return

	if is_daylight:
		var dp := clampf(daylight_progress, 0.0, 1.0)
		var arc_elevation := sin(dp * PI)
		var edge_fade := smoothstep(0.0, 0.06, dp) * (1.0 - smoothstep(0.94, 1.0, dp))
		celestial_directional_light.rotation = lerpf(-0.95, 0.95, dp)
		celestial_directional_light.height = lerpf(0.28, 0.76, arc_elevation)
		celestial_directional_light.color = sun_color_for_progress(
			dp,
			Color(1.0, 0.56, 0.26),
			Color(1.0, 0.95, 0.68),
			Color(1.0, 0.30, 0.16)
		)
		celestial_directional_light.energy = lerpf(0.24, 0.14, arc_elevation) * edge_fade
	else:
		var np := clampf(night_progress, 0.0, 1.0)
		var moon_elevation := sin(np * PI)
		var moon_fade := smoothstep(0.0, 0.08, np) * (1.0 - smoothstep(0.92, 1.0, np))
		celestial_directional_light.rotation = lerpf(-0.90, 0.90, np)
		celestial_directional_light.height = lerpf(0.28, 0.72, moon_elevation)
		celestial_directional_light.color = Color(0.54, 0.72, 1.0)
		celestial_directional_light.energy = (0.14 + 0.14 * moon_elevation) * moon_fade

	celestial_directional_light.visible = celestial_directional_light.energy > 0.002
	celestial_directional_light.enabled = celestial_directional_light.visible


static func sun_screen_position(
	daylight_progress: float,
	screen_size: Vector2,
	left_fraction: float,
	right_fraction: float,
	horizon_fraction: float,
	noon_fraction: float
) -> Vector2:
	# Smooth sine celestial sky arc rising from the left ridge to zenith at noon
	# and setting behind the right ridge at dusk.
	var progress := clampf(daylight_progress, 0.0, 1.0)
	var x := lerpf(screen_size.x * left_fraction, screen_size.x * right_fraction, progress)
	var arc := sin(progress * PI)
	var y := lerpf(screen_size.y * horizon_fraction, screen_size.y * noon_fraction, arc)
	return Vector2(x, y)


static func moon_screen_position(
	night_progress: float,
	screen_size: Vector2,
	left_fraction: float,
	right_fraction: float,
	horizon_fraction: float,
	noon_fraction: float
) -> Vector2:
	return sun_screen_position(
		night_progress,
		screen_size,
		left_fraction,
		right_fraction,
		horizon_fraction,
		noon_fraction
	)


static func sun_color_for_progress(
	daylight_progress: float,
	dawn_color: Color,
	noon_color: Color,
	dusk_color: Color
) -> Color:
	var p := clampf(daylight_progress, 0.0, 1.0)
	if p < 0.5:
		var morning_t := smoothstep(0.08, 0.44, p)
		return dawn_color.lerp(noon_color, morning_t)
	var dusk_t := smoothstep(0.56, 0.86, p)
	return noon_color.lerp(dusk_color, dusk_t)


static func sun_shape_for_noon_strength(noon_strength: float) -> Vector2:
	# Gentle halo widening on the horizon, circular around noon.
	var flatten := 1.0 - clampf(noon_strength, 0.0, 1.0)
	return Vector2(1.0 + 0.25 * flatten, 1.0 - 0.08 * flatten)


func _update_gradient(
	period: StringName,
	noon_strength: float,
	is_daylight: bool,
	night_progress: float
) -> void:
	if gradient_material == null:
		return

	var top_color := night_top_color
	var bottom_color := night_bottom_color
	var horizon_strength := 0.0

	if is_daylight:
		var horizon_mix := 1.0 - noon_strength
		top_color = day_top_color.lerp(dawn_top_color, horizon_mix)
		bottom_color = day_bottom_color.lerp(dawn_bottom_color, horizon_mix)
		horizon_strength = horizon_mix * 0.85
	elif period == &"night":
		top_color = night_top_color
		bottom_color = night_bottom_color
		var night_edge_strength := maxf(
			1.0 - clampf(night_progress / 0.16, 0.0, 1.0),
			clampf((night_progress - 0.84) / 0.16, 0.0, 1.0)
		)
		horizon_strength = night_edge_strength * 0.45

	gradient_material.set_shader_parameter("top_color", top_color)
	gradient_material.set_shader_parameter("bottom_color", bottom_color)
	gradient_material.set_shader_parameter("horizon_color", horizon_glow_color)
	gradient_material.set_shader_parameter("horizon_strength", horizon_strength)
