class_name NpcStateWork extends NpcState

enum WorkPosePhase {
	NONE,
	STANDING,
	KNEELING_DOWN,
	KNEELING,
	STANDING_UP,
}

@export var work_target_path: NodePath
@export var work_value_name: StringName = &"boredom"
@export var boredom_drop_per_full_work: float = 60.0
@export var fallback_work_needed_capacity: float = 100.0
@export var work_progress_tick_seconds: float = 3.0

@export_group("Phased Work Presentation")
@export var work_stand_animation_name: StringName = &"work_stand"
@export var work_stand_cycle_animation_name: StringName = &"work_stand_cycle"
@export var work_kneel_down_animation_name: StringName = &"work_kneel_down"
@export var work_kneel_animation_name: StringName = &"work_kneel"
@export var work_kneel_cycle_animation_name: StringName = &"work_kneel_cycle"
@export var work_stand_up_animation_name: StringName = &"work_stand_up"
@export_range(0.5, 60.0, 0.25, "suffix:s") var work_stand_phase_min_seconds: float = 4.5
@export_range(0.5, 60.0, 0.25, "suffix:s") var work_stand_phase_max_seconds: float = 6.5
@export_range(0.5, 60.0, 0.25, "suffix:s") var work_kneel_phase_min_seconds: float = 4.5
@export_range(0.5, 60.0, 0.25, "suffix:s") var work_kneel_phase_max_seconds: float = 6.5
@export_range(0.2, 30.0, 0.1, "suffix:s") var work_stand_cycle_min_interval: float = 1.6
@export_range(0.2, 30.0, 0.1, "suffix:s") var work_stand_cycle_max_interval: float = 3.2
@export_range(0.2, 30.0, 0.1, "suffix:s") var work_kneel_cycle_min_interval: float = 1.6
@export_range(0.2, 30.0, 0.1, "suffix:s") var work_kneel_cycle_max_interval: float = 3.2

var active_work_target: Node2D
var work_progress_elapsed: float = 0.0
var work_rng := RandomNumberGenerator.new()

var _registered_work_spot: Node2D = null
var _pose_phase: WorkPosePhase = WorkPosePhase.NONE
var _phase_timer: float = 0.0
var _cycle_timer: float = 0.0
var _cycle_remaining_seconds: float = 0.0
var _playing_sparse_cycle: bool = false
var _transition_remaining_seconds: float = 0.0
var _active_presentation_clip: StringName = &""


func init() -> void:
	work_rng.randomize()


func on_action_session_refreshed() -> void:
	active_work_target = machine.get_work_target()


func enter() -> void:
	# Work now clears the area's own work_needed value instead of waiting on a fixed timer.
	# Resolve the spot-specific clip before playback; super.enter() would play the generic
	# work clip first and then immediately replace it.
	begin_enter_without_animation()
	_clear_work_presentation()
	active_work_target = _resolve_work_target()
	work_progress_elapsed = 0.0

	if active_work_target == null:
		next_state = get_state(&"Idle")
		stop_horizontal()
		return

	if not _is_within_work_range(active_work_target):
		_play_work_animation(active_work_target)
		_walk_to_work_target(active_work_target)
		return

	if _target_work_is_done(active_work_target):
		_play_work_animation(active_work_target)
		next_state = get_state(&"Idle")
		stop_horizontal()
		return

	stop_horizontal()
	_register_with_work_spot(active_work_target)
	if _supports_phased_work_presentation():
		_enter_phased_work_presentation()
	else:
		_play_work_animation(active_work_target)


func exit() -> void:
	_clear_work_presentation()
	super.exit()


func _play_work_animation(work_target: Node2D) -> bool:
	var target_animation := animation_name
	if work_target != null and work_target.has_method("get_routine_task_animation_name"):
		var configured_animation := StringName(String(
			work_target.call("get_routine_task_animation_name")
		))
		if configured_animation != &"":
			target_animation = configured_animation

	if target_animation != &"":
		return play_animation(target_animation)
	return false


func physics_process(delta: float) -> NpcState:
	if not action_session_is_current():
		return reconcile_invalid_action_session()
	# Every frame of successful work lowers both the spot's work and the NPC's boredom.
	stop_horizontal()

	if next_state != null:
		return next_state

	if active_work_target == null or not is_instance_valid(active_work_target):
		active_work_target = _resolve_work_target()

	if active_work_target == null:
		return get_state(&"Idle")

	if not _target_can_be_worked(active_work_target):
		_clear_work_presentation()
		machine.set_action_target(&"Work", null, action_session_id)
		active_work_target = _resolve_work_target()
		if active_work_target == null:
			return get_state(&"Idle")

	if not _is_within_work_range(active_work_target):
		_clear_work_presentation()
		machine.begin_active_action_approach(action_session_id)
		return get_state(&"MoveToTarget")

	if _target_work_is_done(active_work_target):
		_clear_work_presentation()
		return get_state(&"Idle")

	_register_with_work_spot(active_work_target)
	_update_phased_work_presentation(delta)
	_apply_work_progress(delta, active_work_target)
	if _target_work_is_done(active_work_target):
		_clear_work_presentation()
		return get_state(&"Idle")

	return next_state


func can_continue_during_talk() -> bool:
	var work_target := active_work_target
	if work_target == null or not is_instance_valid(work_target):
		work_target = _resolve_work_target()

	return (
		work_target != null
		and is_instance_valid(work_target)
		and _target_can_be_worked(work_target)
		and _is_within_work_range(work_target)
		and not _target_work_is_done(work_target)
	)


func process_talk_overlay(delta: float) -> StringName:
	stop_horizontal()

	if active_work_target == null or not is_instance_valid(active_work_target):
		active_work_target = _resolve_work_target()

	if active_work_target == null:
		_clear_work_presentation()
		return &"Idle"

	if _target_work_is_done(active_work_target):
		_clear_work_presentation()
		return &"Idle"

	if not _target_can_be_worked(active_work_target):
		_clear_work_presentation()
		machine.set_action_target(&"Work", null, action_session_id)
		return &"Idle"

	if not _is_within_work_range(active_work_target):
		_clear_work_presentation()
		machine.begin_active_action_approach(action_session_id)
		return &"MoveToTarget"

	_register_with_work_spot(active_work_target)
	_update_phased_work_presentation(delta)
	_apply_work_progress(delta, active_work_target)
	if _target_work_is_done(active_work_target):
		_clear_work_presentation()
		return &"Idle"

	return &"Work"


func resume_presentation_after_talk_overlay() -> void:
	if _pose_phase != WorkPosePhase.NONE and _active_presentation_clip != &"":
		play_animation(_active_presentation_clip)
		_advance_animation_player_zero()
		return
	_play_work_animation(active_work_target)


func get_work_pose_phase_name() -> StringName:
	match _pose_phase:
		WorkPosePhase.STANDING:
			return &"standing"
		WorkPosePhase.KNEELING_DOWN:
			return &"kneeling_down"
		WorkPosePhase.KNEELING:
			return &"kneeling"
		WorkPosePhase.STANDING_UP:
			return &"standing_up"
	return &""


func is_playing_sparse_work_cycle() -> bool:
	return _playing_sparse_cycle


func _apply_work_progress(delta: float, work_target: Node2D) -> void:
	# The area's actual clamped work change determines how much boredom can fall.
	work_progress_elapsed += delta
	var tick_seconds := maxf(work_progress_tick_seconds, 0.0)
	if tick_seconds > 0.0 and work_progress_elapsed < tick_seconds:
		return

	var progress_delta := work_progress_elapsed
	work_progress_elapsed = 0.0

	var work_capacity := _get_target_work_capacity(work_target)
	var actual_work_delta := _apply_worker_work_progress(work_target, progress_delta)

	if is_equal_approx(actual_work_delta, 0.0):
		return

	_record_watchdog_marker(
		&"npc:work_progress",
		"%s %.2f" % [work_target.name, actual_work_delta]
	)

	if work_value_name == &"":
		return

	var progress_fraction := absf(actual_work_delta) / work_capacity
	var value_drop := _get_value_drop_per_full_work(work_target)
	var boredom_delta := -value_drop * progress_fraction
	if is_equal_approx(boredom_delta, 0.0):
		return

	machine.apply_value_delta({String(work_value_name): boredom_delta}, null, false)


func _resolve_work_target() -> Node2D:
	# Target priority: exported path, assigned spot, then closest matching Work spot.
	if machine == null:
		return null

	var assigned_target := machine.get_work_target()
	if _target_can_be_worked(assigned_target):
		return assigned_target

	if String(work_target_path) != "" and machine.npc != null:
		var configured_target := machine.npc.get_node_or_null(work_target_path) as Node2D
		if _target_can_be_worked(configured_target):
			machine.set_action_target(&"Work", configured_target, action_session_id)
			return configured_target

	machine.set_action_target(&"Work", null, action_session_id)
	var closest_spot := find_closest_need_spot(&"Work", work_value_name)
	if closest_spot != null:
		machine.set_action_target(&"Work", closest_spot, action_session_id)
		return closest_spot

	return null


func _walk_to_work_target(_work_target: Node2D) -> void:
	# MoveToTarget will return to Work, where progress can start once the NPC arrives.
	machine.call_deferred(
		"request_active_action_approach", action_session_id, "walk_to_work", 20
	)


func _target_can_be_worked(work_target: Node2D) -> bool:
	if work_target == null or not is_instance_valid(work_target):
		return false

	if work_target.has_method("can_serve_npc_need"):
		return bool(work_target.call("can_serve_npc_need", npc, &"Work", work_value_name))

	if work_target.has_method("has_work_needed"):
		return bool(work_target.call("has_work_needed"))

	return false


func _target_work_is_done(work_target: Node2D) -> bool:
	if work_target == null or not is_instance_valid(work_target):
		return true

	if work_target.has_method("is_work_complete"):
		return bool(work_target.call("is_work_complete"))

	if work_target.has_method("has_work_needed"):
		return not bool(work_target.call("has_work_needed"))

	return true


func _apply_target_work_delta(work_target: Node2D, requested_delta: float) -> float:
	if work_target != null and work_target.has_method("apply_work_needed_delta"):
		return float(work_target.call("apply_work_needed_delta", requested_delta))

	return 0.0


func _apply_worker_work_progress(work_target: Node2D, progress_delta: float) -> float:
	if work_target != null and work_target.has_method("apply_worker_work_progress"):
		return float(work_target.call("apply_worker_work_progress", npc, progress_delta, 1.0))

	var full_work_seconds := _get_seconds_to_clear_full_work(work_target)
	var work_capacity := _get_target_work_capacity(work_target)
	var requested_work_delta := -(work_capacity / full_work_seconds) * progress_delta
	return _apply_target_work_delta(work_target, requested_work_delta)


func _get_target_work_capacity(work_target: Node2D) -> float:
	if work_target != null and work_target.has_method("get_work_needed_capacity"):
		return maxf(float(work_target.call("get_work_needed_capacity")), 0.001)

	return maxf(fallback_work_needed_capacity, 0.001)


func _get_seconds_to_clear_full_work(work_target: Node2D) -> float:
	# Prefer the spot's rate so short chores and long jobs can share the same Work state.
	if work_target != null and work_target.has_method("get_full_work_real_seconds"):
		var spot_seconds := float(work_target.call("get_full_work_real_seconds"))
		if spot_seconds > 0.0:
			return maxf(spot_seconds, 0.001)

	if machine == null:
		return maxf(fallback_work_needed_capacity, 0.001)

	var game_hours := machine.default_work_game_hours
	if work_target != null and work_target.has_method("get_full_work_game_hours"):
		var spot_game_hours := float(work_target.call("get_full_work_game_hours"))
		if spot_game_hours > 0.0:
			game_hours = spot_game_hours

	return maxf(
		machine.get_real_seconds_for_game_hours(
			game_hours,
			machine.default_work_time
		),
		0.001
	)


func _get_value_drop_per_full_work(work_target: Node2D) -> float:
	if work_target != null and work_target.has_method("get_value_drop_per_full_work"):
		var spot_value_drop := float(work_target.call(
			"get_value_drop_per_full_work",
			work_value_name
		))
		if spot_value_drop >= 0.0:
			return spot_value_drop

	return absf(boredom_drop_per_full_work)


func _record_watchdog_marker(source: StringName, detail: String = "") -> void:
	var watchdog := get_node_or_null("/root/PerformanceWatchdog")
	if watchdog != null and watchdog.has_method("record_marker"):
		watchdog.call("record_marker", source, detail)


func _is_within_work_range(work_target: Node2D) -> bool:
	if work_target == null or not is_instance_valid(work_target) or machine == null:
		return false
	if (
		work_target.has_method("is_active_worker")
		and bool(work_target.call("is_active_worker", npc))
	):
		if work_target.has_method("get_worker_target_global_position"):
			var slot_pos := work_target.call("get_worker_target_global_position", npc) as Vector2
			if is_close_to(slot_pos, maxf(machine.stop_distance, 4.0)):
				return true
		if work_target.has_method("get_worker_approach_tolerance"):
			var tol := float(work_target.call("get_worker_approach_tolerance", npc, machine.stop_distance))
			return is_close_to(work_target.global_position, tol)
	return is_close_to(work_target.global_position, machine.stop_distance)


func _register_with_work_spot(work_target: Node2D) -> void:
	if _registered_work_spot != null and _registered_work_spot != work_target:
		if is_instance_valid(_registered_work_spot) and _registered_work_spot.has_method("unregister_active_worker"):
			_registered_work_spot.call("unregister_active_worker", npc)
		_registered_work_spot = null
	if work_target == null or not is_instance_valid(work_target):
		return
	if work_target.has_method("register_active_worker"):
		_registered_work_spot = work_target
		work_target.call("register_active_worker", npc)


func _unregister_from_work_spot() -> void:
	if _registered_work_spot != null and is_instance_valid(_registered_work_spot):
		if _registered_work_spot.has_method("unregister_active_worker"):
			_registered_work_spot.call("unregister_active_worker", npc)
	_registered_work_spot = null


func _clear_work_presentation() -> void:
	_unregister_from_work_spot()
	_pose_phase = WorkPosePhase.NONE
	_phase_timer = 0.0
	_cycle_timer = 0.0
	_cycle_remaining_seconds = 0.0
	_playing_sparse_cycle = false
	_transition_remaining_seconds = 0.0
	_active_presentation_clip = &""


func _has_custom_work_spot_animation(work_target: Node2D) -> bool:
	if work_target == null or not is_instance_valid(work_target):
		return false
	if not work_target.has_method("get_routine_task_animation_name"):
		return false
	var configured_animation := StringName(String(
		work_target.call("get_routine_task_animation_name")
	))
	if configured_animation == &"":
		return false
	var resolved_custom := _resolve_npc_animation_name(configured_animation)
	if resolved_custom == &"":
		return false
	var resolved_stand := _resolve_npc_animation_name(work_stand_animation_name)
	return resolved_custom != resolved_stand


func _supports_phased_work_presentation() -> bool:
	if _has_custom_work_spot_animation(active_work_target):
		return false
	return (
		_resolve_npc_animation_name(work_stand_animation_name) != &""
		and _resolve_npc_animation_name(work_kneel_down_animation_name) != &""
		and _resolve_npc_animation_name(work_kneel_animation_name) != &""
	)


func _enter_phased_work_presentation() -> void:
	_begin_standing_work_phase()


func _begin_standing_work_phase() -> void:
	_pose_phase = WorkPosePhase.STANDING
	_phase_timer = _roll_interval(work_stand_phase_min_seconds, work_stand_phase_max_seconds)
	_playing_sparse_cycle = false
	_cycle_remaining_seconds = 0.0
	_transition_remaining_seconds = 0.0
	_cycle_timer = _roll_interval(work_stand_cycle_min_interval, work_stand_cycle_max_interval)
	_active_presentation_clip = work_stand_animation_name
	play_animation(work_stand_animation_name)
	_advance_animation_player_zero()


func _begin_kneel_down_phase() -> void:
	_pose_phase = WorkPosePhase.KNEELING_DOWN
	_playing_sparse_cycle = false
	_cycle_remaining_seconds = 0.0
	_active_presentation_clip = work_kneel_down_animation_name
	_transition_remaining_seconds = _play_one_shot_clip(work_kneel_down_animation_name, 1.12)


func _begin_kneeling_work_phase() -> void:
	_pose_phase = WorkPosePhase.KNEELING
	_phase_timer = _roll_interval(work_kneel_phase_min_seconds, work_kneel_phase_max_seconds)
	_playing_sparse_cycle = false
	_cycle_remaining_seconds = 0.0
	_transition_remaining_seconds = 0.0
	_cycle_timer = _roll_interval(work_kneel_cycle_min_interval, work_kneel_cycle_max_interval)
	_active_presentation_clip = work_kneel_animation_name
	play_animation(work_kneel_animation_name)
	_advance_animation_player_zero()


func _begin_stand_up_phase() -> void:
	if _resolve_npc_animation_name(work_stand_up_animation_name) == &"":
		_begin_standing_work_phase()
		return
	_pose_phase = WorkPosePhase.STANDING_UP
	_playing_sparse_cycle = false
	_cycle_remaining_seconds = 0.0
	_active_presentation_clip = work_stand_up_animation_name
	_transition_remaining_seconds = _play_one_shot_clip(work_stand_up_animation_name, 1.12)


func _update_phased_work_presentation(delta: float) -> void:
	if not _supports_phased_work_presentation():
		return
	if _pose_phase == WorkPosePhase.NONE:
		_enter_phased_work_presentation()
		return

	var step := maxf(delta, 0.0)
	match _pose_phase:
		WorkPosePhase.STANDING:
			_phase_timer -= step
			if _playing_sparse_cycle:
				_cycle_remaining_seconds -= step
				if _cycle_remaining_seconds <= 0.0 or _is_one_shot_clip_finished(work_stand_cycle_animation_name):
					_playing_sparse_cycle = false
					_cycle_remaining_seconds = 0.0
					if _phase_timer <= 0.0:
						_begin_kneel_down_phase()
					else:
						_cycle_timer = _roll_interval(work_stand_cycle_min_interval, work_stand_cycle_max_interval)
						_active_presentation_clip = work_stand_animation_name
						play_animation(work_stand_animation_name)
						_advance_animation_player_zero()
				return
			if _phase_timer <= 0.0:
				_begin_kneel_down_phase()
				return
			if _resolve_npc_animation_name(work_stand_cycle_animation_name) != &"":
				_cycle_timer -= step
				if _cycle_timer <= 0.0:
					_playing_sparse_cycle = true
					_active_presentation_clip = work_stand_cycle_animation_name
					_cycle_remaining_seconds = _play_one_shot_clip(work_stand_cycle_animation_name, 1.24)
		WorkPosePhase.KNEELING_DOWN:
			_transition_remaining_seconds -= step
			if _transition_remaining_seconds <= 0.0 or _is_one_shot_clip_finished(work_kneel_down_animation_name):
				_begin_kneeling_work_phase()
		WorkPosePhase.KNEELING:
			_phase_timer -= step
			if _playing_sparse_cycle:
				_cycle_remaining_seconds -= step
				if _cycle_remaining_seconds <= 0.0 or _is_one_shot_clip_finished(work_kneel_cycle_animation_name):
					_playing_sparse_cycle = false
					_cycle_remaining_seconds = 0.0
					if _phase_timer <= 0.0:
						_begin_stand_up_phase()
					else:
						_cycle_timer = _roll_interval(work_kneel_cycle_min_interval, work_kneel_cycle_max_interval)
						_active_presentation_clip = work_kneel_animation_name
						play_animation(work_kneel_animation_name)
						_advance_animation_player_zero()
				return
			if _phase_timer <= 0.0:
				_begin_stand_up_phase()
				return
			if _resolve_npc_animation_name(work_kneel_cycle_animation_name) != &"":
				_cycle_timer -= step
				if _cycle_timer <= 0.0:
					_playing_sparse_cycle = true
					_active_presentation_clip = work_kneel_cycle_animation_name
					_cycle_remaining_seconds = _play_one_shot_clip(work_kneel_cycle_animation_name, 1.24)
		WorkPosePhase.STANDING_UP:
			_transition_remaining_seconds -= step
			if _transition_remaining_seconds <= 0.0 or _is_one_shot_clip_finished(work_stand_up_animation_name):
				_begin_standing_work_phase()


func _play_one_shot_clip(requested_name: StringName, fallback_length: float) -> float:
	var resolved := _resolve_npc_animation_name(requested_name)
	play_animation(requested_name)
	var anim_player := _get_npc_animation_player()
	var clip_length := fallback_length
	if anim_player != null and resolved != &"" and anim_player.has_animation(resolved):
		var clip := anim_player.get_animation(resolved)
		if clip != null and clip.length > 0.0:
			clip_length = clip.length
		anim_player.seek(0.0, true)
	return clip_length


func _is_one_shot_clip_finished(requested_name: StringName) -> bool:
	var anim_player := _get_npc_animation_player()
	if anim_player == null:
		return false
	var resolved := _resolve_npc_animation_name(requested_name)
	if resolved == &"":
		return true
	return anim_player.current_animation == resolved and not anim_player.is_playing()


func _roll_interval(raw_min: float, raw_max: float) -> float:
	var min_val := maxf(minf(raw_min, raw_max), 0.1)
	var max_val := maxf(maxf(raw_min, raw_max), min_val)
	return work_rng.randf_range(min_val, max_val)


func _advance_animation_player_zero() -> void:
	var anim_player := _get_npc_animation_player()
	if anim_player != null:
		anim_player.advance(0.0)


func _get_npc_animation_controller() -> NpcAnimationController:
	if npc == null or not is_instance_valid(npc):
		return null
	return npc.get_node_or_null("NpcAnimationController") as NpcAnimationController


func _get_npc_animation_player() -> AnimationPlayer:
	var controller := _get_npc_animation_controller()
	if controller != null:
		if controller.animation_player == null:
			controller._resolve_nodes()
		if controller.animation_player != null:
			return controller.animation_player
	if npc == null or not is_instance_valid(npc):
		return null
	return npc.get_node_or_null("AnimationPlayer") as AnimationPlayer


func _resolve_npc_animation_name(requested_name: StringName) -> StringName:
	if requested_name == &"":
		return &""
	var controller := _get_npc_animation_controller()
	if controller != null:
		return controller.resolve_animation_name(requested_name)
	var anim_player := _get_npc_animation_player()
	if anim_player != null and anim_player.has_animation(requested_name):
		return requested_name
	return &""
