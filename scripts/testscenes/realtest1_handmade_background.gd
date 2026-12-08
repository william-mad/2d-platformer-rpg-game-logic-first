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
@export_range(0.0, 1.0, 0.01) var mountain_vertical_parallax_factor: float = 0.22
@export_range(0.0, 200.0, 1.0) var mountain_max_vertical_drop: float = 82.0
@export var fallback_ground_camera_y: float = 194.0
@export var mountains_path: NodePath = ^"MountainLayer/MountainStrip"

@export_group("Day Clouds")
@export var cloud_layer_path: NodePath = ^"CloudLayer"
@export var high_clouds_path: NodePath = ^"CloudLayer/HighClouds"
@export var mid_clouds_path: NodePath = ^"CloudLayer/MidClouds"
@export_range(400.0, 4000.0, 10.0) var high_cloud_repeat_width: float = 1800.0
@export_range(400.0, 4000.0, 10.0) var mid_cloud_repeat_width: float = 2000.0
@export_range(0.0, 60.0, 0.5) var high_cloud_drift_speed: float = 5.5
@export_range(0.0, 60.0, 0.5) var mid_cloud_drift_speed: float = 10.5
@export_range(0.0, 0.25, 0.002) var high_cloud_parallax_factor: float = 0.012
@export_range(0.0, 0.25, 0.002) var mid_cloud_parallax_factor: float = 0.028
@export var day_cloud_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var dawn_cloud_tint: Color = Color(1.0, 0.80, 0.64, 1.0)
@export var dusk_cloud_tint: Color = Color(1.0, 0.64, 0.50, 1.0)
@export_range(0.0, 1.0, 0.05) var high_cloud_opacity_scale: float = 0.86

@export_group("Time of Day")
@export var use_world_time: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25
@export var base_sky_path: NodePath = ^"BaseSky/Gradient"
@export var sky_overlay_path: NodePath = ^"SkyOverlay/Gradient"
@export var star_field_path: NodePath = ^"StarLayer/StarField"
## Multiplies the night sky tint for stronger/weaker nights.
@export_range(0.0, 1.0, 0.05) var night_darkness: float = 1.0

@onready var mountains: Node2D = get_node_or_null(mountains_path) as Node2D
@onready var cloud_layer: CanvasLayer = get_node_or_null(cloud_layer_path) as CanvasLayer
@onready var high_clouds: Node2D = get_node_or_null(high_clouds_path) as Node2D
@onready var mid_clouds: Node2D = get_node_or_null(mid_clouds_path) as Node2D
@onready var base_sky: TextureRect = get_node_or_null(base_sky_path) as TextureRect
@onready var sky_overlay: TextureRect = get_node_or_null(sky_overlay_path) as TextureRect
@onready var star_field: ColorRect = get_node_or_null(star_field_path) as ColorRect

var world_time_poll_timer: float = 0.0
var cloud_elapsed: float = 0.0


func _ready() -> void:
	# Run after Player._process() finalizes smooth Camera2D offset/scroll so
	# mountains and clouds never read a 1-frame-stale or unsmoothed camera center.
	process_priority = 100
	_ensure_cloud_tile_pair(high_clouds, high_cloud_repeat_width)
	_ensure_cloud_tile_pair(mid_clouds, mid_cloud_repeat_width)
	_update_mountain_parallax()
	_update_cloud_parallax()
	_update_from_current_time()
	set_process(true)


func _process(delta: float) -> void:
	cloud_elapsed += delta
	_update_mountain_parallax()
	_update_cloud_parallax()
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
	_apply_clouds_for_time(hour, brightness)
	if is_inside_tree():
		get_tree().call_group(NightPointLight.NIGHT_LIGHTS_GROUP, "apply_for_hour", hour)
		get_tree().call_group(HouseExteriorDayNight.TIME_OF_DAY_GROUP, "apply_for_hour", hour)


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


static func day_cloud_alpha_for_brightness(brightness: float) -> float:
	# Day clouds fade out cleanly before full starry night (<= 0.14) and stay
	# crisply visible through daylight & golden twilight transitions.
	return smoothstep(0.14, 0.62, brightness)


func cloud_tint_for_hour(hour: float, brightness: float) -> Color:
	if brightness >= 0.96:
		return day_cloud_tint
	var horizon_tint := dawn_cloud_tint if hour < 12.0 else dusk_cloud_tint
	var warm_mix := 1.0 - smoothstep(0.45, 0.96, brightness)
	return day_cloud_tint.lerp(horizon_tint, warm_mix)


func _apply_clouds_for_time(hour: float, brightness: float) -> void:
	var cloud_alpha := day_cloud_alpha_for_brightness(brightness)
	var cloud_tint := cloud_tint_for_hour(hour, brightness)
	if cloud_layer != null:
		cloud_layer.visible = cloud_alpha > 0.005
	if high_clouds != null:
		high_clouds.modulate = Color(
			cloud_tint.r,
			cloud_tint.g,
			cloud_tint.b,
			cloud_alpha * high_cloud_opacity_scale
		)
	if mid_clouds != null:
		mid_clouds.modulate = Color(cloud_tint.r, cloud_tint.g, cloud_tint.b, cloud_alpha)


func _ensure_cloud_tile_pair(strip: Node2D, repeat_width: float) -> void:
	if strip == null:
		return
	var tile_a := strip.get_node_or_null("TileA") as Node2D
	if tile_a == null or strip.get_node_or_null("TileB") != null:
		return
	var tile_b := tile_a.duplicate() as Node2D
	tile_b.name = "TileB"
	tile_b.position = Vector2(repeat_width, 0.0)
	strip.add_child(tile_b)


func _update_cloud_parallax() -> void:
	var cam_x := 0.0
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		cam_x = camera.get_screen_center_position().x
	_update_cloud_strip(high_clouds, cam_x, high_cloud_parallax_factor, high_cloud_drift_speed, high_cloud_repeat_width)
	_update_cloud_strip(mid_clouds, cam_x, mid_cloud_parallax_factor, mid_cloud_drift_speed, mid_cloud_repeat_width)


func _update_cloud_strip(
	strip: Node2D,
	cam_x: float,
	parallax_factor: float,
	drift_speed: float,
	repeat_width: float
) -> void:
	if strip == null or repeat_width <= 1.0:
		return
	var raw_offset := -cam_x * parallax_factor + cloud_elapsed * drift_speed
	strip.position.x = fposmod(raw_offset, repeat_width) - repeat_width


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

static func mountain_vertical_offset_for_rise(
	rise: float,
	parallax_factor: float,
	max_drop: float
) -> float:
	return minf(maxf(rise, 0.0) * maxf(parallax_factor, 0.0), maxf(max_drop, 0.0))


func _update_mountain_parallax() -> void:
	if mountains == null:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var cam_center := camera.get_screen_center_position()
	var camera_offset := -cam_center.x * mountain_parallax_factor
	mountains.position.x = fposmod(camera_offset, MOUNTAIN_REPEAT_WIDTH)
	var baseline_y := fallback_ground_camera_y
	if camera.limit_bottom < 1000000:
		var viewport_h := float(get_viewport().get_visible_rect().size.y)
		if viewport_h <= 1.0:
			viewport_h = 496.0
		baseline_y = float(camera.limit_bottom) - viewport_h * 0.5
	var rise := maxf(0.0, baseline_y - cam_center.y)
	mountains.position.y = mountain_vertical_offset_for_rise(
		rise,
		mountain_vertical_parallax_factor,
		mountain_max_vertical_drop
	)
