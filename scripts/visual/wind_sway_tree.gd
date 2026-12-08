class_name WindSwayTree extends Node2D

## Holds on the clean resting pose (frame 3 on the 15-frame tree.png sheet),
## plays natural randomized wind events, rustles when a rope latches on, and
## supports treetop hiding via tree_hide_anim.png (first 3 frames very fast,
## then peeking eyes held on the final frame).

enum VisualState {
	IDLE,
	WIND,
	HIDING_ENTER,
	HIDDEN,
	HIDING_EXIT,
}

@export var sprite_path: NodePath = ^"Sprite2D"
@export_range(0.5, 30.0, 0.25, "suffix:s") var idle_hold_min: float = 5.0
@export_range(0.5, 60.0, 0.25, "suffix:s") var idle_hold_max: float = 11.0
@export_range(1.0, 24.0, 0.5, "suffix:fps") var wind_fps: float = 8.0
@export_range(1.0, 24.0, 0.5, "suffix:fps") var breeze_fps: float = 6.0
@export_range(0.0, 1.0, 0.05) var breeze_chance: float = 0.35
@export var rest_frame: int = 3
@export var gust_sequence: Array[int] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 0, 1, 2]
@export var breeze_sequence: Array[int] = [3, 4, 5, 6, 5, 4]

@export_group("Rope Anchor")
@export var trunk_rope_enabled: bool = true:
	set(next):
		trunk_rope_enabled = next
		_sync_trunk_rope_collision()

@export_group("Treetop Hide Animation")
@export var hide_texture: Texture2D
@export var hide_hframes: int = 6
@export_range(0.015, 0.2, 0.005, "suffix:s") var hide_dive_frame_duration: float = 0.04
@export_range(0.03, 0.3, 0.01, "suffix:s") var hide_peek_frame_duration: float = 0.095
@export_range(0.02, 0.2, 0.005, "suffix:s") var hide_exit_frame_duration: float = 0.045

@onready var sprite: Sprite2D = get_node_or_null(sprite_path) as Sprite2D

var _rng := RandomNumberGenerator.new()
var _visual_state: VisualState = VisualState.IDLE
var _is_playing_wind: bool = false
var _idle_timer: float = 0.0
var _frame_timer: float = 0.0
var _active_sequence: Array[int] = []
var _sequence_index: int = 0
var _active_fps: float = 8.0
var _wind_texture: Texture2D
var _wind_hframes: int = 15
var _hide_steps: Array[Dictionary] = []
var _hide_step_index: int = 0
var _hide_step_timer: float = 0.0


func _ready() -> void:
	_rng.randomize()
	if sprite != null:
		_wind_texture = sprite.texture
		_wind_hframes = maxi(sprite.hframes, 1)
		sprite.frame = _resolve_rest_frame()
	_visual_state = VisualState.IDLE
	_sync_trunk_rope_collision()
	_schedule_next_gust()


func _sync_trunk_rope_collision() -> void:
	var trunk_shape := get_node_or_null("RopeAnchorBody/TrunkRopeShape") as CollisionShape2D
	if trunk_shape != null:
		trunk_shape.disabled = not trunk_rope_enabled


func _process(delta: float) -> void:
	if sprite == null:
		return

	match _visual_state:
		VisualState.HIDING_ENTER, VisualState.HIDING_EXIT:
			_advance_hide_steps(delta)
			return
		VisualState.HIDDEN:
			var hold_frame := _get_hide_hold_frame()
			if sprite.frame != hold_frame:
				sprite.frame = hold_frame
			return
		_:
			pass

	if sprite.hframes <= 1:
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
			_visual_state = VisualState.IDLE
			_active_sequence.clear()
			_schedule_next_gust()
		else:
			sprite.frame = _active_sequence[_sequence_index]


func on_rope_attached() -> void:
	if is_player_hidden() or _visual_state == VisualState.HIDING_EXIT:
		return
	trigger_wind_gust()


func trigger_wind_gust() -> void:
	if is_player_hidden() or _visual_state == VisualState.HIDING_EXIT:
		return
	_start_sequence(gust_sequence, wind_fps)


func trigger_light_breeze() -> void:
	if is_player_hidden() or _visual_state == VisualState.HIDING_EXIT:
		return
	var seq := breeze_sequence if not breeze_sequence.is_empty() else gust_sequence
	_start_sequence(seq, breeze_fps)


func play_hide_enter() -> void:
	if sprite == null or hide_texture == null or hide_hframes < 6:
		return
	_is_playing_wind = false
	_active_sequence.clear()
	if _wind_texture == null:
		_wind_texture = sprite.texture
		_wind_hframes = maxi(sprite.hframes, 1)
	sprite.texture = hide_texture
	sprite.hframes = hide_hframes
	# First 3 frames (0, 1, 2) play very fast for the dive-in whoosh; frames 3-4
	# settle into the peeking-eyes pose held on frame 5.
	_start_hide_steps(VisualState.HIDING_ENTER, [
		{"frame": 0, "duration": hide_dive_frame_duration},
		{"frame": 1, "duration": hide_dive_frame_duration},
		{"frame": 2, "duration": hide_dive_frame_duration},
		{"frame": 3, "duration": hide_peek_frame_duration},
		{"frame": 4, "duration": hide_peek_frame_duration},
	])


func play_hide_exit() -> void:
	if sprite == null:
		return
	if _visual_state != VisualState.HIDING_ENTER and _visual_state != VisualState.HIDDEN:
		return
	if hide_texture == null or hide_hframes < 6:
		_restore_wind_sprite(true)
		return
	var exit_steps: Array[Dictionary] = []
	if sprite.frame >= 4:
		exit_steps.append({"frame": 4, "duration": hide_exit_frame_duration})
	if sprite.frame >= 3:
		exit_steps.append({"frame": 3, "duration": hide_exit_frame_duration})
	if exit_steps.is_empty():
		_restore_wind_sprite(true)
		return
	_start_hide_steps(VisualState.HIDING_EXIT, exit_steps)


func get_visual_state() -> VisualState:
	return _visual_state


func is_player_hidden() -> bool:
	return _visual_state == VisualState.HIDING_ENTER or _visual_state == VisualState.HIDDEN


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
	_visual_state = VisualState.WIND
	sprite.frame = _active_sequence[0]


func _start_hide_steps(next_state: VisualState, steps: Array[Dictionary]) -> void:
	if steps.is_empty():
		_finish_hide_state(next_state)
		return
	_visual_state = next_state
	_hide_steps = steps
	_hide_step_index = 0
	_hide_step_timer = 0.0
	sprite.frame = clampi(int(_hide_steps[0]["frame"]), 0, maxi(sprite.hframes - 1, 0))


func _advance_hide_steps(delta: float) -> void:
	if _hide_steps.is_empty():
		_finish_hide_state(_visual_state)
		return
	_hide_step_timer += delta
	while _hide_step_index < _hide_steps.size():
		var current_duration := maxf(float(_hide_steps[_hide_step_index]["duration"]), 0.001)
		if _hide_step_timer < current_duration:
			return
		_hide_step_timer -= current_duration
		_hide_step_index += 1
		if _hide_step_index >= _hide_steps.size():
			_finish_hide_state(_visual_state)
			return
		sprite.frame = clampi(
			int(_hide_steps[_hide_step_index]["frame"]),
			0,
			maxi(sprite.hframes - 1, 0)
		)


func _finish_hide_state(finished_state: VisualState) -> void:
	_hide_steps.clear()
	_hide_step_index = 0
	_hide_step_timer = 0.0
	if finished_state == VisualState.HIDING_ENTER:
		_visual_state = VisualState.HIDDEN
		if sprite != null:
			sprite.frame = _get_hide_hold_frame()
	else:
		_restore_wind_sprite(true)


func _restore_wind_sprite(trigger_breeze_rustle: bool) -> void:
	_visual_state = VisualState.IDLE
	_is_playing_wind = false
	if sprite != null and _wind_texture != null:
		sprite.texture = _wind_texture
		sprite.hframes = maxi(_wind_hframes, 1)
		sprite.frame = _resolve_rest_frame()
	if trigger_breeze_rustle:
		trigger_light_breeze()
	else:
		_schedule_next_gust()


func _get_hide_hold_frame() -> int:
	if sprite == null or sprite.hframes <= 0:
		return 0
	return clampi(hide_hframes - 1, 0, sprite.hframes - 1)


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
