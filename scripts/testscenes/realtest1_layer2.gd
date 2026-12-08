class_name RealTest1Layer2 extends Node2D

## Controls time-of-day atmospheric visibility and vertical parallax masking
## for Layer 2 elements (e.g. valley mist and rolling foothills that gently
## drop and clamp as the camera rises so lower mountains remain covered).

@export var mist_parallax_path: NodePath = ^"ValleyMistParallax"
@export var foothills_parallax_path: NodePath = ^"FoothillsParallax"
@export var use_world_time: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25

@export_group("Valley Mist")
@export var mist_color: Color = Color(0.82, 0.88, 0.98, 1.0)
@export_range(0.0, 1.0, 0.01) var max_night_mist_alpha: float = 0.14
@export_range(0.0, 1.0, 0.05) var mist_full_below_brightness: float = 0.15
@export_range(0.0, 1.0, 0.05) var mist_gone_above_brightness: float = 0.65

@export_group("Vertical Parallax")
@export_range(0.0, 1.0, 0.01) var foothills_vertical_parallax_factor: float = 0.36
@export_range(0.0, 200.0, 1.0) var foothills_max_vertical_drop: float = 134.0
@export_range(0.0, 1.0, 0.01) var mist_vertical_parallax_factor: float = 0.32
@export_range(0.0, 200.0, 1.0) var mist_max_vertical_drop: float = 118.0
@export var fallback_ground_camera_y: float = 194.0

@onready var mist_parallax: Parallax2D = get_node_or_null(mist_parallax_path) as Parallax2D
@onready var foothills_parallax: Parallax2D = get_node_or_null(foothills_parallax_path) as Parallax2D

var _world_time_poll_timer: float = 0.0
var _foothills_rest_scroll_y: float = 0.0
var _mist_rest_scroll_y: float = 0.0


func _ready() -> void:
	# Run after Player._process() finalizes smooth Camera2D offset/scroll.
	process_priority = 100
	if foothills_parallax != null:
		_foothills_rest_scroll_y = foothills_parallax.scroll_offset.y
	if mist_parallax != null:
		_mist_rest_scroll_y = mist_parallax.scroll_offset.y
	_update_vertical_parallax()
	_update_from_current_time()
	set_process(true)


func _process(delta: float) -> void:
	_update_vertical_parallax()
	if not use_world_time:
		return

	_world_time_poll_timer -= delta
	if world_time_poll_seconds > 0.0 and _world_time_poll_timer > 0.0:
		return

	_world_time_poll_timer = world_time_poll_seconds
	_update_from_current_time()


static func vertical_drop_for_rise(
	rise: float,
	parallax_factor: float,
	max_drop: float
) -> float:
	return minf(maxf(rise, 0.0) * maxf(parallax_factor, 0.0), maxf(max_drop, 0.0))


func _update_vertical_parallax() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var baseline_y := fallback_ground_camera_y
	if camera.limit_bottom < 1000000:
		var viewport_h := float(get_viewport().get_visible_rect().size.y)
		if viewport_h <= 1.0:
			viewport_h = 496.0
		baseline_y = float(camera.limit_bottom) - viewport_h * 0.5
	var rise := maxf(0.0, baseline_y - camera.get_screen_center_position().y)
	if foothills_parallax != null:
		var foothills_drop := vertical_drop_for_rise(
			rise, foothills_vertical_parallax_factor, foothills_max_vertical_drop
		)
		# Drive Parallax2D.scroll_offset.y instead of position.y: Godot's
		# Parallax2D::_camera_moved() overwrites position on every camera move.
		var target_foothills_y := _foothills_rest_scroll_y - (rise - foothills_drop)
		if not is_equal_approx(foothills_parallax.scroll_offset.y, target_foothills_y):
			foothills_parallax.scroll_offset.y = target_foothills_y
	if mist_parallax != null:
		var mist_drop := vertical_drop_for_rise(
			rise, mist_vertical_parallax_factor, mist_max_vertical_drop
		)
		var target_mist_y := _mist_rest_scroll_y - (rise - mist_drop)
		if not is_equal_approx(mist_parallax.scroll_offset.y, target_mist_y):
			mist_parallax.scroll_offset.y = target_mist_y


func _update_from_current_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		apply_time_of_day(12.0)
		return
	var snapshot: Dictionary = world_time.call("get_snapshot")
	apply_time_of_day(float(snapshot.get("time_of_day_hours", 12.0)))


func apply_time_of_day(hour: float) -> void:
	if mist_parallax == null:
		return
	var brightness := RealTest1HandmadeBackground.brightness_for_hour(hour)
	var alpha := mist_alpha_for_brightness(
		brightness,
		max_night_mist_alpha,
		mist_full_below_brightness,
		mist_gone_above_brightness
	)
	mist_parallax.modulate = Color(mist_color.r, mist_color.g, mist_color.b, alpha)
	mist_parallax.visible = alpha > 0.005
	if is_inside_tree():
		get_tree().call_group(NightPointLight.NIGHT_LIGHTS_GROUP, "apply_for_hour", hour)
		get_tree().call_group(HouseExteriorDayNight.TIME_OF_DAY_GROUP, "apply_for_hour", hour)


static func mist_alpha_for_brightness(
	brightness: float,
	max_alpha: float,
	full_below: float,
	gone_above: float
) -> float:
	var visibility := 1.0 - smoothstep(full_below, gone_above, brightness)
	return clampf(visibility * max_alpha, 0.0, 1.0)
