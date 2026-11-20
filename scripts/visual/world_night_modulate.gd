class_name WorldNightModulate extends CanvasModulate

## Tints the world CanvasLayer (Layer 0) through dusk and night without
## darkening separate sky/star/HUD CanvasLayers, allowing NightPointLights to
## illuminate normal-mapped foreground/midground sprites clearly.

@export_group("Ambient Colors")
@export var day_ambient_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var dusk_ambient_color: Color = Color(0.66, 0.60, 0.76, 1.0)
@export var night_ambient_color: Color = Color(0.32, 0.36, 0.56, 1.0)

@export_group("Schedule")
@export var use_world_time: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25

var _world_time_poll_timer: float = 0.0


func _ready() -> void:
	add_to_group(DayNightSprite.TIME_OF_DAY_GROUP)
	_connect_world_time()
	apply_from_current_time()
	set_process(use_world_time)


func _process(delta: float) -> void:
	if not use_world_time:
		set_process(false)
		return

	_world_time_poll_timer -= delta
	if world_time_poll_seconds > 0.0 and _world_time_poll_timer > 0.0:
		return

	_world_time_poll_timer = world_time_poll_seconds
	apply_from_current_time()


func apply_from_current_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		apply_for_hour(12.0)
		return
	var snapshot: Dictionary = world_time.call("get_snapshot")
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func apply_time_of_day(hour: float) -> void:
	apply_for_hour(hour)


func apply_for_hour(hour: float) -> void:
	var brightness := RealTest1HandmadeBackground.brightness_for_hour(hour)
	apply_for_brightness(brightness)


func apply_for_brightness(brightness: float) -> void:
	var b := clampf(brightness, 0.0, 1.0)
	if b >= 0.5:
		var day_t := smoothstep(0.0, 1.0, (b - 0.5) / 0.5)
		color = dusk_ambient_color.lerp(day_ambient_color, day_t)
	else:
		var night_t := smoothstep(0.0, 1.0, b / 0.5)
		color = night_ambient_color.lerp(dusk_ambient_color, night_t)


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal("time_changed"):
		return
	var callback := Callable(self, "_on_world_time_changed")
	if not world_time.is_connected("time_changed", callback):
		world_time.connect("time_changed", callback)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))
