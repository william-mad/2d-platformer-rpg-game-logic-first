class_name DistantWindmillWings extends Sprite2D

## Slowly rotates the distant windmill sails around their axle hub with subtle
## wind-gust variation.

@export var angular_speed: float = 0.42
@export_range(0.0, 0.5, 0.01) var gust_amplitude: float = 0.08
@export_range(0.0, 3.0, 0.05) var gust_frequency: float = 0.35
@export var start_angle_radians: float = 0.38

var _elapsed: float = 0.0
var _current_angular_speed: float = 0.0


func _ready() -> void:
	texture = SpriteNormalMapBinder.wrap_texture(texture)
	rotation = start_angle_radians
	_current_angular_speed = angular_speed
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	var gust_factor := 1.0 + sin(_elapsed * gust_frequency * TAU) * gust_amplitude
	_current_angular_speed = angular_speed * gust_factor
	rotation = wrapf(rotation + _current_angular_speed * delta, -PI, PI)


func get_current_angular_speed() -> float:
	return _current_angular_speed
