class_name NightPointLight extends PointLight2D

## Subtle 2D point light that stays off during daylight and fades in
## smoothly at dusk and night according to RealTest1HandmadeBackground's
## time-of-day brightness curve.

const NIGHT_LIGHTS_GROUP: StringName = &"realtest1_night_lights"

static var _shared_falloff_texture: GradientTexture2D

@export_range(0.0, 3.0, 0.01) var night_energy: float = 0.62
@export_range(0.0, 1.0, 0.01) var turn_on_brightness: float = 0.65
@export_range(0.0, 1.0, 0.01) var full_night_brightness: float = 0.15


func _ready() -> void:
	add_to_group(NIGHT_LIGHTS_GROUP)
	if texture == null:
		texture = _get_shared_falloff_texture()
	range_layer_min = -20
	range_layer_max = 1
	range_z_min = -1024
	range_z_max = 1024
	_connect_world_time()
	apply_from_current_time()


func apply_from_current_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		apply_for_hour(12.0)
		return
	var snapshot: Dictionary = world_time.call("get_snapshot")
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func apply_for_hour(hour: float) -> void:
	var brightness := RealTest1HandmadeBackground.brightness_for_hour(hour)
	apply_for_brightness(brightness)


func apply_for_brightness(brightness: float) -> void:
	var night_factor := night_factor_for_brightness(
		brightness,
		full_night_brightness,
		turn_on_brightness
	)
	energy = night_energy * night_factor
	enabled = night_factor > 0.005


static func night_factor_for_brightness(
	brightness: float,
	full_below: float = 0.15,
	gone_above: float = 0.65
) -> float:
	return clampf(1.0 - smoothstep(full_below, gone_above, clampf(brightness, 0.0, 1.0)), 0.0, 1.0)


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal("time_changed"):
		return
	var callback := Callable(self, "_on_world_time_changed")
	if not world_time.is_connected("time_changed", callback):
		world_time.connect("time_changed", callback)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


static func _get_shared_falloff_texture() -> GradientTexture2D:
	if _shared_falloff_texture != null:
		return _shared_falloff_texture
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.62, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.72),
		Color(1.0, 1.0, 1.0, 0.24),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var gradient_texture := GradientTexture2D.new()
	gradient_texture.gradient = gradient
	gradient_texture.fill = GradientTexture2D.FILL_RADIAL
	gradient_texture.fill_from = Vector2(0.5, 0.5)
	gradient_texture.fill_to = Vector2(0.5, 0.0)
	gradient_texture.width = 256
	gradient_texture.height = 256
	_shared_falloff_texture = gradient_texture
	return _shared_falloff_texture


static func release_shared_resources() -> void:
	_shared_falloff_texture = null
