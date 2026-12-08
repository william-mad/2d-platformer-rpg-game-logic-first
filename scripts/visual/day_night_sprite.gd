class_name DayNightSprite extends Sprite2D

## Swaps a Sprite2D between day and night textures in sync with WorldTime and
## RealTest1HandmadeBackground's brightness curve, keeping attached NightPointLights aligned.

const TIME_OF_DAY_GROUP: StringName = &"realtest1_day_night_visuals"

@export_group("Day / Night Textures")
@export var day_texture: Texture2D
@export var night_texture: Texture2D

@export_group("Schedule")
@export var use_world_time: bool = true
@export_range(0.0, 5.0, 0.05, "suffix:s") var world_time_poll_seconds: float = 0.25
@export_range(0.0, 1.0, 0.01) var turn_on_brightness: float = 0.65
@export_range(0.0, 1.0, 0.01) var full_night_brightness: float = 0.15

var _world_time_poll_timer: float = 0.0
var _is_night_lit: bool = false


func _ready() -> void:
	add_to_group(TIME_OF_DAY_GROUP)
	day_texture = SpriteNormalMapBinder.wrap_texture(day_texture)
	night_texture = SpriteNormalMapBinder.wrap_texture(night_texture)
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


func is_night_lit() -> bool:
	return _is_night_lit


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
	var night_factor := NightPointLight.night_factor_for_brightness(
		brightness,
		full_night_brightness,
		turn_on_brightness
	)
	var lights_on := night_factor > 0.005
	_is_night_lit = lights_on

	var target_texture := night_texture if lights_on else day_texture
	if target_texture != null and texture != target_texture:
		texture = target_texture

	for child in get_children():
		if child is NightPointLight:
			(child as NightPointLight).apply_for_brightness(brightness)
		elif child.has_method("apply_for_brightness"):
			child.call("apply_for_brightness", brightness)


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal("time_changed"):
		return
	var callback := Callable(self, "_on_world_time_changed")
	if not world_time.is_connected("time_changed", callback):
		world_time.connect("time_changed", callback)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))
