class_name FloweringBush extends Node2D

## Controls the 9-frame bush_with_fowers.png spritesheet:
##   - Frames 0-2: occasional ambient wind movement (rests on frame 0).
##   - Frames 3-7: player hiding animation (frames 3-5 play very fast, then 6-7 peek).
##   - Frame 8: player hidden (held until exiting hide).

enum VisualState {
	IDLE,
	WIND,
	HIDING_ENTER,
	HIDDEN,
	HIDING_EXIT,
}

const REST_FRAME := 0
const HIDDEN_FRAME := 8

@export var sprite_path: NodePath = ^"Sprite2D"
@export_range(0.5, 30.0, 0.25, "suffix:s") var wind_hold_min: float = 4.0
@export_range(0.5, 60.0, 0.25, "suffix:s") var wind_hold_max: float = 10.0
@export_range(1.0, 24.0, 0.5, "suffix:fps") var wind_fps: float = 6.0
@export_range(0.015, 0.2, 0.005, "suffix:s") var hide_dive_frame_duration: float = 0.04
@export_range(0.03, 0.3, 0.01, "suffix:s") var hide_peek_frame_duration: float = 0.085
@export_range(0.02, 0.2, 0.005, "suffix:s") var hide_exit_frame_duration: float = 0.045

@onready var sprite: Sprite2D = get_node_or_null(sprite_path) as Sprite2D

var _rng := RandomNumberGenerator.new()
var _visual_state: VisualState = VisualState.IDLE
var _idle_timer: float = 0.0
var _step_timer: float = 0.0
var _active_steps: Array[Dictionary] = []
var _step_index: int = 0


func _ready() -> void:
	_rng.randomize()
	if sprite != null:
		sprite.frame = REST_FRAME
	_visual_state = VisualState.IDLE
	_schedule_next_wind()


func _process(delta: float) -> void:
	if sprite == null or sprite.hframes <= 1:
		return

	match _visual_state:
		VisualState.IDLE:
			_idle_timer -= delta
			if _idle_timer <= 0.0:
				trigger_wind()
		VisualState.HIDDEN:
			if sprite.frame != _clamp_frame(HIDDEN_FRAME):
				sprite.frame = _clamp_frame(HIDDEN_FRAME)
		VisualState.WIND, VisualState.HIDING_ENTER, VisualState.HIDING_EXIT:
			_advance_steps(delta)


func trigger_wind() -> void:
	if sprite == null or sprite.hframes < 3:
		return
	if _visual_state == VisualState.HIDING_ENTER or _visual_state == VisualState.HIDDEN:
		return
	var frame_dur := 1.0 / maxf(wind_fps, 0.1)
	_start_steps(VisualState.WIND, [
		{"frame": 0, "duration": frame_dur},
		{"frame": 1, "duration": frame_dur},
		{"frame": 2, "duration": frame_dur},
		{"frame": 1, "duration": frame_dur},
	])


func play_hide_enter() -> void:
	if sprite == null or sprite.hframes < 9:
		return
	_start_steps(VisualState.HIDING_ENTER, [
		{"frame": 3, "duration": hide_dive_frame_duration},
		{"frame": 4, "duration": hide_dive_frame_duration},
		{"frame": 5, "duration": hide_dive_frame_duration},
		{"frame": 6, "duration": hide_peek_frame_duration},
		{"frame": 7, "duration": hide_peek_frame_duration},
	])


func play_hide_exit() -> void:
	if sprite == null or sprite.hframes < 9:
		return
	if _visual_state == VisualState.IDLE or _visual_state == VisualState.WIND:
		return
	var exit_steps: Array[Dictionary] = []
	if sprite.frame >= 7:
		exit_steps.append({"frame": 7, "duration": hide_exit_frame_duration})
	if sprite.frame >= 6:
		exit_steps.append({"frame": 6, "duration": hide_exit_frame_duration})
	exit_steps.append({"frame": 1, "duration": hide_exit_frame_duration})
	exit_steps.append({"frame": 2, "duration": hide_exit_frame_duration})
	exit_steps.append({"frame": 1, "duration": hide_exit_frame_duration})
	_start_steps(VisualState.HIDING_EXIT, exit_steps)


func get_visual_state() -> VisualState:
	return _visual_state


func is_player_hidden() -> bool:
	return _visual_state == VisualState.HIDING_ENTER or _visual_state == VisualState.HIDDEN


func _start_steps(next_state: VisualState, steps: Array[Dictionary]) -> void:
	if steps.is_empty():
		_finish_active_state(next_state)
		return
	_visual_state = next_state
	_active_steps = steps
	_step_index = 0
	_step_timer = 0.0
	sprite.frame = _clamp_frame(int(_active_steps[0]["frame"]))


func _advance_steps(delta: float) -> void:
	if _active_steps.is_empty():
		_finish_active_state(_visual_state)
		return

	_step_timer += delta
	while _step_index < _active_steps.size():
		var current_duration := maxf(float(_active_steps[_step_index]["duration"]), 0.001)
		if _step_timer < current_duration:
			return
		_step_timer -= current_duration
		_step_index += 1
		if _step_index >= _active_steps.size():
			_finish_active_state(_visual_state)
			return
		sprite.frame = _clamp_frame(int(_active_steps[_step_index]["frame"]))


func _finish_active_state(finished_state: VisualState) -> void:
	_active_steps.clear()
	_step_index = 0
	_step_timer = 0.0
	if finished_state == VisualState.HIDING_ENTER:
		_visual_state = VisualState.HIDDEN
		if sprite != null:
			sprite.frame = _clamp_frame(HIDDEN_FRAME)
	else:
		_visual_state = VisualState.IDLE
		if sprite != null:
			sprite.frame = _clamp_frame(REST_FRAME)
		_schedule_next_wind()


func _clamp_frame(frame_idx: int) -> int:
	if sprite == null or sprite.hframes <= 0:
		return 0
	return clampi(frame_idx, 0, sprite.hframes - 1)


func _schedule_next_wind() -> void:
	var low := minf(wind_hold_min, wind_hold_max)
	var high := maxf(wind_hold_min, wind_hold_max)
	_idle_timer = _rng.randf_range(low, high)
