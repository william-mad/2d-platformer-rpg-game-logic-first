class_name NpcStateIdle extends NpcState

@export var idle_wander_enabled: bool = true
@export var idle_wander_interval_seconds: float = 5.0
@export var idle_wander_interval_jitter: float = 1.0
@export var idle_wander_min_distance: float = 12.0
@export var idle_wander_max_distance: float = 28.0
@export var idle_wander_home_radius: float = 36.0
@export var idle_wander_arrive_distance: float = 4.0
@export_range(0.0, 1.0, 0.01) var idle_wander_chance: float = 0.85
@export var idle_wander_animation_name: StringName = &"walk"
@export_range(0.1, 15.0, 0.1, "suffix:s") var idle_wander_max_duration_seconds: float = 2.5
@export_range(0.05, 5.0, 0.05, "suffix:s") var idle_wander_stall_timeout_seconds: float = 0.35

var home_x: float = 0.0
var wander_target_x: float = 0.0
var wander_timer: float = 0.0
var wander_direction: float = 1.0
var is_wandering: bool = false
var _wander_elapsed: float = 0.0
var _wander_stall_elapsed: float = 0.0
var _last_wander_x: float = 0.0
var rng := RandomNumberGenerator.new()


func enter() -> void:
	super.enter()
	stop_horizontal()
	if npc == null:
		return

	rng.randomize()
	wander_direction = -1.0 if rng.randf() < 0.5 else 1.0
	_reanchor_idle_at_current_position()


func exit() -> void:
	_stop_wander_state()
	stop_horizontal()


func physics_process(delta: float) -> NpcState:
	# Idle only decides to wander on a timer; movement frames just finish that small step.
	if not idle_wander_enabled or npc == null:
		_stop_wander_state()
		stop_horizontal()
		return next_state

	if is_wandering:
		_update_idle_wander_motion(delta)
		return next_state

	stop_horizontal()
	wander_timer -= delta
	if wander_timer > 0.0:
		return next_state

	_maybe_start_idle_wander()
	return next_state


func can_continue_during_talk() -> bool:
	return true


func process_talk_overlay(_delta: float) -> StringName:
	# Conversation owns facing/movement while an otherwise idle NPC talks.
	# Clear any in-flight idle wander so Talk never leaves stale motion behind.
	_stop_wander_state()
	stop_horizontal()
	return &"Idle"


func resume_presentation_after_talk_overlay() -> void:
	# Talk may have approached or followed a partner away from the old idle anchor.
	# Re-anchor here so cancelling or finishing Talk never snaps/slides back.
	_reanchor_idle_at_current_position()
	stop_horizontal()
	super.resume_presentation_after_talk_overlay()


func on_external_displacement_ended() -> void:
	# External impulses like damage_hop move the NPC without exiting Idle.
	# Re-anchor at the new position so Idle does not immediately walk back.
	var was_wandering := is_wandering
	_reanchor_idle_at_current_position()
	stop_horizontal()
	if was_wandering and animation_name != &"":
		play_animation(animation_name)


func _maybe_start_idle_wander() -> void:
	_reset_wander_timer()
	if rng.randf() > idle_wander_chance:
		return

	var min_distance := maxf(idle_wander_min_distance, 0.0)
	var max_distance := maxf(idle_wander_max_distance, min_distance)
	var distance := rng.randf_range(min_distance, max_distance)
	var radius := maxf(idle_wander_home_radius, max_distance)

	wander_target_x = clampf(home_x + (wander_direction * distance), home_x - radius, home_x + radius)
	wander_direction *= -1.0

	if absf(wander_target_x - npc.global_position.x) <= idle_wander_arrive_distance:
		return

	is_wandering = true
	_wander_elapsed = 0.0
	_wander_stall_elapsed = 0.0
	_last_wander_x = npc.global_position.x
	if idle_wander_animation_name != &"":
		play_animation(idle_wander_animation_name)


func _update_idle_wander_motion(delta: float) -> void:
	var target_position := Vector2(wander_target_x, npc.global_position.y)
	var arrived := move_toward_position(
		target_position,
		machine.get_effective_walk_speed(),
		maxf(idle_wander_arrive_distance, 0.0)
	)

	var safe_delta := maxf(delta, 0.0)
	_wander_elapsed += safe_delta
	var moved_x := absf(npc.global_position.x - _last_wander_x)
	_last_wander_x = npc.global_position.x
	if moved_x < 0.05:
		_wander_stall_elapsed += safe_delta
	else:
		_wander_stall_elapsed = 0.0

	var blocked_or_timed_out := (
		npc.is_on_wall()
		or _wander_elapsed >= maxf(idle_wander_max_duration_seconds, 0.1)
		or _wander_stall_elapsed >= maxf(idle_wander_stall_timeout_seconds, 0.05)
	)
	if not arrived and not blocked_or_timed_out:
		return

	if blocked_or_timed_out and not arrived:
		_reanchor_idle_at_current_position()
	else:
		_stop_wander_state()
	stop_horizontal()
	if animation_name != &"":
		play_animation(animation_name)


func _reanchor_idle_at_current_position() -> void:
	_stop_wander_state()
	if npc != null:
		home_x = npc.global_position.x
		wander_target_x = home_x
		_last_wander_x = home_x
	_reset_wander_timer()


func _stop_wander_state() -> void:
	is_wandering = false
	_wander_elapsed = 0.0
	_wander_stall_elapsed = 0.0


func _reset_wander_timer() -> void:
	var jitter := maxf(idle_wander_interval_jitter, 0.0)
	wander_timer = maxf(
		idle_wander_interval_seconds + rng.randf_range(-jitter, jitter),
		0.1
	)
