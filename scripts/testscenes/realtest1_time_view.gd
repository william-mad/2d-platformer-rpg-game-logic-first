class_name RealTest1TimeView extends Node2D

@export_group("World Time")
@export var use_world_time: bool = true
@export var poll_world_time_visuals: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25

@export_group("Screen Sun")
## The sun is a soft gradient ball of light stuck to the top of the player's
## screen: it rises as a red horizontal oval on the horizon, tightens into a
## yellow circle by noon, and sets as an oval again on the opposite side.
@export_range(0.0, 1.0) var sun_screen_left: float = 0.05
@export_range(0.0, 1.0) var sun_screen_right: float = 0.95
@export_range(0.0, 1.0) var sun_horizon_y: float = 0.8
@export_range(0.0, 1.0) var sun_noon_y: float = 0.11
## Sun glow diameter at noon, as a fraction of the screen height.
@export_range(0.1, 1.5) var sun_noon_size: float = 0.42
@export var sun_noon_color: Color = Color(1.0, 0.86, 0.38, 1.0)
@export var sun_horizon_color: Color = Color(1.0, 0.36, 0.16, 1.0)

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
var sun_sprite: Sprite2D
var gradient_overlay: ColorRect
var gradient_material: ShaderMaterial
var world_time_poll_timer: float = 0.0


func _ready() -> void:
	_build_screen_sun()
	_cache_gradient_overlay()
	_build_gradient_overlay()
	_connect_world_time()
	_update_from_current_time()
	set_process(use_world_time and poll_world_time_visuals)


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
		"period": &"dawn",
	})


func _on_world_time_changed(snapshot: Dictionary) -> void:
	_update_from_time_snapshot(snapshot)


func _update_from_time_snapshot(snapshot: Dictionary) -> void:
	var daylight_progress := float(snapshot.get("daylight_progress", 0.0))
	var night_progress := float(snapshot.get("night_progress", 0.0))
	var is_daylight := bool(snapshot.get("is_daylight", true))
	var noon_strength := sin(clampf(daylight_progress, 0.0, 1.0) * PI)

	_update_screen_sun(is_daylight, daylight_progress, noon_strength)
	_update_gradient(StringName(snapshot.get("period", &"day")), noon_strength, is_daylight, night_progress)


# Screen sun ------------------------------------------------------------------

func _build_screen_sun() -> void:
	sun_layer = CanvasLayer.new()
	sun_layer.name = "SunScreenLayer"
	# Same layer value as the background's own layers, but moved to the very
	# front of the child order: the sun draws over the sky gradient while
	# sinking behind the mountain ridge on the horizon.
	sun_layer.layer = -100
	add_child(sun_layer)
	move_child(sun_layer, 0)

	sun_sprite = Sprite2D.new()
	sun_sprite.name = "SunGlow"
	sun_sprite.texture = _make_sun_glow_texture()
	sun_layer.add_child(sun_sprite)


func _make_sun_glow_texture() -> GradientTexture2D:
	# A light gradient that is intense in the middle and melts into nothing at
	# the edge: no hard color anywhere.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.85),
		Color(1.0, 1.0, 1.0, 0.3),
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


func _update_screen_sun(is_daylight: bool, daylight_progress: float, noon_strength: float) -> void:
	if sun_layer == null or sun_sprite == null:
		return

	sun_layer.visible = is_daylight
	if not is_daylight:
		return

	var screen_size := Vector2(get_viewport().get_visible_rect().size)
	sun_sprite.position = sun_screen_position(
		daylight_progress,
		screen_size,
		sun_screen_left,
		sun_screen_right,
		sun_horizon_y,
		sun_noon_y
	)
	var shape := sun_shape_for_noon_strength(noon_strength)
	var diameter := sun_noon_size * screen_size.y
	sun_sprite.scale = shape * (diameter / 256.0)
	# The gradient's own alpha falloff makes the middle the intense point; the
	# modulate alone carries the red-to-yellow hue shift.
	sun_sprite.modulate = sun_horizon_color.lerp(sun_noon_color, noon_strength)


static func sun_screen_position(
	daylight_progress: float,
	screen_size: Vector2,
	left_fraction: float,
	right_fraction: float,
	horizon_fraction: float,
	noon_fraction: float
) -> Vector2:
	# Inverted-U trace: the sun lifts off the horizon quickly, rides the very
	# top of the screen for most of the day, then drops away at the far edge.
	var progress := clampf(daylight_progress, 0.0, 1.0)
	var x := lerpf(screen_size.x * left_fraction, screen_size.x * right_fraction, progress)
	var lift := smoothstep(0.0, 0.25, progress) * (1.0 - smoothstep(0.75, 1.0, progress))
	var y := lerpf(screen_size.y * horizon_fraction, screen_size.y * noon_fraction, lift)
	return Vector2(x, y)


static func sun_shape_for_noon_strength(noon_strength: float) -> Vector2:
	# Red, heavily stretched horizontal oval on the horizon; circular by noon.
	var flatten := 1.0 - clampf(noon_strength, 0.0, 1.0)
	return Vector2(1.0 + 1.8 * flatten, 1.0 - 0.7 * flatten)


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
