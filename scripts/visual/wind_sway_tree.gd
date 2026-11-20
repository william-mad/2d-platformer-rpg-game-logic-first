class_name WindSwayTree extends Node2D

## Holds on the resting frame (frame 0) for a randomized period, then plays
## the full wind-sway spritesheet slowly once before resting again.

@export var sprite_path: NodePath = ^"Sprite2D"
@export_range(0.5, 30.0, 0.25, "suffix:s") var idle_hold_min: float = 5.0
@export_range(0.5, 60.0, 0.25, "suffix:s") var idle_hold_max: float = 11.0
@export_range(1.0, 24.0, 0.5, "suffix:fps") var wind_fps: float = 5.0

@onready var sprite: Sprite2D = get_node_or_null(sprite_path) as Sprite2D

var _rng := RandomNumberGenerator.new()
var _is_playing_wind: bool = false
var _idle_timer: float = 0.0
var _frame_timer: float = 0.0


func _ready() -> void:
	_rng.randomize()
	if sprite != null:
		sprite.frame = 0
	_schedule_next_gust()


func _process(delta: float) -> void:
	if sprite == null or sprite.hframes <= 1:
		return

	if not _is_playing_wind:
		_idle_timer -= delta
		if _idle_timer <= 0.0:
			trigger_wind_gust()
		return

	var frame_duration := 1.0 / maxf(wind_fps, 0.1)
	_frame_timer += delta
	while _frame_timer >= frame_duration and _is_playing_wind:
		_frame_timer -= frame_duration
		var next_frame := sprite.frame + 1
		if next_frame >= sprite.hframes:
			sprite.frame = 0
			_is_playing_wind = false
			_schedule_next_gust()
		else:
			sprite.frame = next_frame


func trigger_wind_gust() -> void:
	if sprite == null or sprite.hframes <= 1:
		return
	_is_playing_wind = true
	_frame_timer = 0.0
	sprite.frame = 0


func is_playing_wind() -> bool:
	return _is_playing_wind


func _schedule_next_gust() -> void:
	var low := minf(idle_hold_min, idle_hold_max)
	var high := maxf(idle_hold_min, idle_hold_max)
	_idle_timer = _rng.randf_range(low, high)
