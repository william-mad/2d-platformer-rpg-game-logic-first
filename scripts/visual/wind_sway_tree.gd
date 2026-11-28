class_name WindSwayTree extends Node2D

## Holds on the clean resting pose (frame 3 on the 15-frame tree.png sheet),
## then plays natural randomized wind events:
##   - Full gust: [3..14, 0, 1, 2] -> returns to rest frame 3 as shed leaves
##     finish drifting to the ground.
##   - Light breeze: [3, 4, 5, 6, 5, 4] -> gentle upper-canopy rustle between gusts.

@export var sprite_path: NodePath = ^"Sprite2D"
@export_range(0.5, 30.0, 0.25, "suffix:s") var idle_hold_min: float = 5.0
@export_range(0.5, 60.0, 0.25, "suffix:s") var idle_hold_max: float = 11.0
@export_range(1.0, 24.0, 0.5, "suffix:fps") var wind_fps: float = 8.0
@export_range(1.0, 24.0, 0.5, "suffix:fps") var breeze_fps: float = 6.0
@export_range(0.0, 1.0, 0.05) var breeze_chance: float = 0.35
@export var rest_frame: int = 3
@export var gust_sequence: Array[int] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 0, 1, 2]
@export var breeze_sequence: Array[int] = [3, 4, 5, 6, 5, 4]

@onready var sprite: Sprite2D = get_node_or_null(sprite_path) as Sprite2D

var _rng := RandomNumberGenerator.new()
var _is_playing_wind: bool = false
var _idle_timer: float = 0.0
var _frame_timer: float = 0.0
var _active_sequence: Array[int] = []
var _sequence_index: int = 0
var _active_fps: float = 8.0


func _ready() -> void:
	_rng.randomize()
	if sprite != null:
		sprite.frame = _resolve_rest_frame()
	_schedule_next_gust()


func _process(delta: float) -> void:
	if sprite == null or sprite.hframes <= 1:
		return

	if not _is_playing_wind:
		_idle_timer -= delta
		if _idle_timer <= 0.0:
			if not breeze_sequence.is_empty() and _rng.randf() < breeze_chance:
				trigger_light_breeze()
			else:
				trigger_wind_gust()
		return

	var frame_duration := 1.0 / maxf(_active_fps, 0.1)
	_frame_timer += delta
	while _frame_timer >= frame_duration and _is_playing_wind:
		_frame_timer -= frame_duration
		_sequence_index += 1
		if _sequence_index >= _active_sequence.size():
			sprite.frame = _resolve_rest_frame()
			_is_playing_wind = false
			_active_sequence.clear()
			_schedule_next_gust()
		else:
			sprite.frame = _active_sequence[_sequence_index]


func trigger_wind_gust() -> void:
	_start_sequence(gust_sequence, wind_fps)


func trigger_light_breeze() -> void:
	var seq := breeze_sequence if not breeze_sequence.is_empty() else gust_sequence
	_start_sequence(seq, breeze_fps)


func is_playing_wind() -> bool:
	return _is_playing_wind


func get_rest_frame() -> int:
	return _resolve_rest_frame()


func get_active_sequence() -> Array[int]:
	return _active_sequence.duplicate()


func _start_sequence(raw_sequence: Array[int], playback_fps: float) -> void:
	if sprite == null or sprite.hframes <= 1:
		return
	_active_sequence = _build_valid_sequence(raw_sequence)
	if _active_sequence.is_empty():
		return
	_active_fps = playback_fps
	_sequence_index = 0
	_frame_timer = 0.0
	_is_playing_wind = true
	sprite.frame = _active_sequence[0]


func _build_valid_sequence(raw_sequence: Array[int]) -> Array[int]:
	var valid: Array[int] = []
	for idx in raw_sequence:
		if idx >= 0 and idx < sprite.hframes:
			valid.append(idx)
	if valid.is_empty() or valid.size() < raw_sequence.size():
		valid.clear()
		for i in range(sprite.hframes):
			valid.append(i)
	return valid


func _resolve_rest_frame() -> int:
	if sprite == null or sprite.hframes <= 0:
		return 0
	if rest_frame >= 0 and rest_frame < sprite.hframes:
		return rest_frame
	return 0


func _schedule_next_gust() -> void:
	var low := minf(idle_hold_min, idle_hold_max)
	var high := maxf(idle_hold_min, idle_hold_max)
	_idle_timer = _rng.randf_range(low, high)
