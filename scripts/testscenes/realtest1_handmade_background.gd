class_name RealTest1HandmadeBackground extends Node

const MOUNTAIN_REPEAT_WIDTH: float = 1088.0

# Time-of-day brightness curve (hour -> brightness). Brightest plateau at
# 12:00-15:00, dusk from 17:00 into 20:00, deep night 21:00-05:00, dawn
# climbing back through 06:00-08:00.
const BRIGHTNESS_CURVE: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(5.0, 0.0),
	Vector2(6.0, 0.15),
	Vector2(8.0, 0.85),
	Vector2(10.0, 1.0),
	Vector2(15.0, 1.0),
	Vector2(17.0, 0.85),
	Vector2(20.0, 0.12),
	Vector2(21.0, 0.0),
	Vector2(24.0, 0.0),
]
const STAR_FULL_BELOW_BRIGHTNESS := 0.2
const STAR_GONE_ABOVE_BRIGHTNESS := 0.55

@export_group("Time of Day Tints")
@export var day_sky_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var dusk_sky_tint: Color = Color(1.0, 0.72, 0.55, 1.0)
## Deep blue-black so the stars read against total night.
@export var night_sky_tint: Color = Color(0.07, 0.09, 0.2, 1.0)
@export var day_overlay_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var dusk_overlay_tint: Color = Color(1.0, 0.78, 0.6, 0.9)
@export var night_overlay_tint: Color = Color(0.22, 0.28, 0.48, 0.4)

@export_group("Mountain Parallax")
@export_range(0.0, 1.0, 0.01) var mountain_parallax_factor: float = 0.02
@export var mountains_path: NodePath = ^"MountainLayer/MountainStrip"

@export_group("Time of Day")
@export var use_world_time: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25
@export var base_sky_path: NodePath = ^"BaseSky/Gradient"
@export var sky_overlay_path: NodePath = ^"SkyOverlay/Gradient"
@export var star_field_path: NodePath = ^"StarLayer/StarField"
## Multiplies the night sky tint for stronger/weaker nights.
@export_range(0.0, 1.0, 0.05) var night_darkness: float = 1.0

@onready var mountains: Node2D = get_node_or_null(mountains_path) as Node2D
@onready var base_sky: TextureRect = get_node_or_null(base_sky_path) as TextureRect
@onready var sky_overlay: TextureRect = get_node_or_null(sky_overlay_path) as TextureRect
@onready var star_field: ColorRect = get_node_or_null(star_field_path) as ColorRect

var world_time_poll_timer: float = 0.0


func _ready() -> void:
	_update_mountain_parallax()
	_update_from_current_time()
	set_process(use_world_time)


func _process(delta: float) -> void:
	_update_mountain_parallax()
	if not use_world_time:
		return

	world_time_poll_timer -= delta
	if world_time_poll_seconds > 0.0 and world_time_poll_timer > 0.0:
		return

	world_time_poll_timer = world_time_poll_seconds
	_update_from_current_time()


func _update_from_current_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		_apply_time_of_day(12.0)
		return
	var snapshot: Dictionary = world_time.call("get_snapshot")
	_apply_time_of_day(float(snapshot.get("time_of_day_hours", 12.0)))


# Time of day -----------------------------------------------------------------

func _apply_time_of_day(hour: float) -> void:
	var brightness := brightness_for_hour(hour)
	base_sky.modulate = sky_tint_for_brightness(brightness)
	sky_overlay.modulate = overlay_tint_for_brightness(brightness)
	if star_field != null and star_field.material is ShaderMaterial:
		star_field.material.set_shader_parameter(
			"star_visibility",
			star_visibility_for_brightness(brightness)
		)


static func brightness_for_hour(hour: float) -> float:
	return _sample_curve(BRIGHTNESS_CURVE, hour)


func sky_tint_for_brightness(brightness: float) -> Color:
	# Night blue -> dusk warm -> day white: hue and darkness in one tint.
	if brightness >= 0.5:
		var day_t := smoothstep(0.0, 1.0, (brightness - 0.5) / 0.5)
		return dusk_sky_tint.lerp(day_sky_tint, day_t)
	var t := smoothstep(0.0, 1.0, brightness / 0.5)
	var tint := night_sky_tint.lerp(dusk_sky_tint, t)
	return Color(
		lerpf(1.0, tint.r, night_darkness),
		lerpf(1.0, tint.g, night_darkness),
		lerpf(1.0, tint.b, night_darkness),
		1.0
	)


func overlay_tint_for_brightness(brightness: float) -> Color:
	if brightness >= 0.5:
		var day_t := smoothstep(0.0, 1.0, (brightness - 0.5) / 0.5)
		return dusk_overlay_tint.lerp(day_overlay_tint, day_t)
	var t := smoothstep(0.0, 1.0, brightness / 0.5)
	return night_overlay_tint.lerp(dusk_overlay_tint, t)


static func star_visibility_for_brightness(brightness: float) -> float:
	return 1.0 - smoothstep(STAR_FULL_BELOW_BRIGHTNESS, STAR_GONE_ABOVE_BRIGHTNESS, brightness)


static func _sample_curve(points: Array[Vector2], hour: float) -> float:
	var h := clampf(hour, 0.0, 24.0)
	for index in range(points.size() - 1):
		var start := points[index]
		var end := points[index + 1]
		if h >= start.x and h <= end.x:
			var t := (h - start.x) / maxf(end.x - start.x, 0.001)
			return lerpf(start.y, end.y, smoothstep(0.0, 1.0, t))
	return points[points.size() - 1].y


# Mountain parallax -----------------------------------------------------------

func _update_mountain_parallax() -> void:
	if mountains == null:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var camera_offset := -camera.get_screen_center_position().x * mountain_parallax_factor
	mountains.position.x = fposmod(camera_offset, MOUNTAIN_REPEAT_WIDTH)
