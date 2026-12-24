class_name NpcStateRoped extends NpcState

## Emitted once per uninterrupted rope session after attached/dragged are synced.
signal rope_reaction_started(session_id: int)
## Emitted once per pull when a delayed pull reaction finishes its delay window.
signal rope_delayed_reaction_triggered(session_id: int)

enum RopedPhase {
	REACTION,
	LIGHT_STRUGGLE,
	HARD_STRUGGLE,
	DANGLING,
	HARD_LANDING,
}

const NpcBehaviorIntentModel = preload(
	"res://scripts/systems/npc_behavior/npc_behavior_intent.gd"
)
const NpcFeedbackCatalogModel = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_feedback_catalog.gd"
)

const ATTACHED_REASON := "rope_attached_by_player"
const FIRST_DRAG_REASON := "rope_first_drag_by_player"
const CONTINUED_DRAG_REASON := "rope_continued_drag_by_player"
const HARD_OVERRIDE_MINIMUM_PRIORITIES := {
	&"Collapse": 95,
	&"Downed": 99,
	&"DisabledDead": 100,
}

@export_group("Ownership")
## Fight requests are normally 94; 95 lets a rope take control from Fight/Flee.
@export_range(0, 1000, 1) var request_priority: int = 95
## Downed starts at 99 and death/disabled at 100.
@export_range(0, 1000, 1) var minimum_interrupt_priority: int = 99

@export_group("Struggle")
@export var struggle_enabled: bool = true
## Position holding is deliberately slower than ordinary walking: the NPC braces
## against displacement without turning the rope into another locomotion state.
@export_range(0.0, 3.0, 0.05) var struggle_speed_multiplier: float = 0.35
@export_range(0.0, 3.0, 0.05) var dragged_speed_multiplier: float = 1.0
@export_range(0.0, 3000.0, 10.0, "suffix:px/s²") var struggle_acceleration := 800.0
## Converts displacement from the held point into a corrective velocity.
@export_range(0.0, 10.0, 0.1, "suffix:1/s") var hold_position_response := 2.0
## Small displacement is accepted so the NPC does not jitter around the held point.
@export_range(0.0, 64.0, 0.5, "suffix:px") var hold_position_deadzone := 6.0
## A short grounded reaction window before voluntary struggle begins.
@export_range(0.0, 10.0, 0.05, "suffix:s") var reaction_delay_seconds := 0.35
@export var reaction_animation_name: StringName = &"idle"
## Walk is a restrained in-place stand-in until a dedicated bracing pose exists.
@export var dragged_animation_name: StringName = &"walk"
## Idle is a safe stand-in; Mom's airborne controller supplies jump/fall poses.
@export var airborne_dangle_animation_name: StringName = &"idle"

@export_group("Delayed Pull Reaction")
## When true, slack rope attachment stays unobtrusive until the NPC is actually
## pulled, and the reaction delay counts down from the first pull instead of
## initial attachment.
@export var wait_for_drag_before_reaction: bool = false
## When true, attachment and first-drag directed opinions wait until the
## reaction delay finishes.
@export var defer_opinions_until_reaction: bool = false
## When true, pulling and detaching before the reaction delay expires still
## completes the delayed reaction after detach.
@export var trigger_delayed_reaction_after_detach: bool = false
## When true, once the reaction delay finishes she accepts the pull and walks
## in the direction of the rope instead of bracing back toward the held spot,
## while preserving her full rope_weight.
@export var follow_pull_movement: bool = false
## Optional NpcFeedbackCatalog cue code submitted once when the delayed reaction
## actually triggers (e.g. &"rope_pulled_delayed").
@export var reaction_feedback_cue_code: StringName = &""
@export_range(0, 1000, 1) var detached_reaction_priority: int = 85

@export_group("Hard Air Drag Landing")
@export var down_on_hard_air_drag_landing: bool = true
## Gravity-compensated acceleration catches horizontal or vertical rope yanks.
@export_range(0.0, 50000.0, 100.0, "suffix:px/s²") var hard_air_drag_acceleration_threshold := 3000.0
@export_range(0.0, 2.0, 0.01, "suffix:s") var minimum_hard_drag_airtime := 0.08
## Existing Downed behavior/recovery owns the result; 1.0 fills its knockout meter.
@export_range(0.01, 1.0, 0.01) var hard_landing_knockout_fraction := 1.0

@export_group("Directed Opinion")
@export var attached_opinion_delta: Dictionary = {}
@export var dragged_opinion_delta: Dictionary = {}
@export var continued_drag_opinion_delta: Dictionary = {}
@export_range(0.1, 60.0, 0.1, "suffix:s") var continued_drag_interval_seconds := 4.0

## These describe the uninterrupted physical rope session, not state entry.
var attached: bool = false
var dragged: bool = false

var _session_serial: int = 0
var _attached_opinion_sent: bool = false
var _first_drag_opinion_sent: bool = false
var _continued_drag_timer: float = 0.0
var _reaction_delay_remaining: float = 0.0
var _pull_reaction_armed: bool = false
var _pull_reaction_triggered: bool = false
var _detached_reaction_pending: bool = false
var _detached_reaction_remaining: float = 0.0
var _detached_reaction_session_id: int = 0
var _request_queued: bool = false
var _idle_request_queued: bool = false
var _initialized: bool = false
var _hold_position_x: float = 0.0
var _hold_position_initialized: bool = false
## Voluntary movement intent must stay separate from the velocity Rope solved last
## frame. Feeding the solved velocity back as intent makes repeated pulls erase
## the endpoint's weight.
var _struggle_intent_velocity_x: float = 0.0
var _struggle_intent_initialized: bool = false
var _active_struggle_animation: StringName = &""
var _current_roped_phase: int = -1
var _airborne_episode_active: bool = false
var _airborne_episode_seconds: float = 0.0
var _air_motion_sample_valid: bool = false
var _previous_air_motion_velocity: Vector2 = Vector2.ZERO
var _previous_air_motion_dragged: bool = false
var _proposed_motion_sample_valid: bool = false
var _proposed_motion_velocity: Vector2 = Vector2.ZERO
var _proposed_motion_dragged: bool = false
var _peak_air_drag_acceleration: float = 0.0
var _hard_air_drag_latched: bool = false
var _hard_landing_pending: bool = false


func init() -> void:
	if _initialized or npc == null or machine == null:
		return
	_initialized = true

	var rope_callback := Callable(self, "_on_rope_status_changed")
	if (
		npc.has_signal(&"rope_status_changed")
		and not npc.is_connected(&"rope_status_changed", rope_callback)
	):
		npc.connect(&"rope_status_changed", rope_callback)

	var state_callback := Callable(self, "_on_machine_state_changed")
	if not machine.state_changed.is_connected(state_callback):
		machine.state_changed.connect(state_callback)

	_sync_initial_rope_status()
	set_physics_process(attached or _detached_reaction_pending)


func enter() -> void:
	# Session flags deliberately survive enter/exit so a hard override cannot
	# replay attachment or first-drag opinions.
	begin_enter_without_animation()
	_sync_initial_rope_status()
	if not dragged and is_grounded_for_rope_behavior():
		_capture_hold_position()
	_initialize_struggle_intent()
	_seed_motion_sample_if_needed()
	_current_roped_phase = -1
	_update_roped_phase()
	_refresh_struggle_animation(true)


func exit() -> void:
	_active_struggle_animation = &""
	_current_roped_phase = -1
	_reset_airborne_episode_tracking()


func physics_process(delta: float) -> NpcState:
	if not attached or not _npc_is_roped():
		if attached:
			_end_rope_session()
		return get_state(&"Idle")
	if not _should_own_roped_state():
		return get_state(&"Idle")

	_sample_pre_state_air_motion(delta)
	if not dragged and is_grounded_for_rope_behavior():
		if not wait_for_drag_before_reaction or not _pull_reaction_armed:
			_capture_hold_position()
	var phase := get_roped_phase()
	_update_roped_phase(phase)
	_refresh_struggle_animation()
	match phase:
		RopedPhase.DANGLING:
			# Preserve physical velocity: gravity, inertia, Rope, and rope_weight own air.
			pass
		RopedPhase.REACTION, RopedPhase.HARD_LANDING:
			_apply_passive_grounded_intent()
		_:
			_apply_struggle_movement(delta)
	_capture_proposed_motion_sample()
	return next_state


func can_exit_to(new_state: NpcState, outgoing_priority: int) -> bool:
	if not _should_own_roped_state():
		return true
	if new_state != null:
		var new_state_name := StringName(new_state.name)
		if HARD_OVERRIDE_MINIMUM_PRIORITIES.has(new_state_name):
			return outgoing_priority >= int(
				HARD_OVERRIDE_MINIMUM_PRIORITIES[new_state_name]
			)
	return outgoing_priority >= minimum_interrupt_priority


func get_player_interaction_block_reason(_actor: Node2D = null) -> String:
	return "npc_roped" if _should_own_roped_state() else ""


func can_attempt_break_free() -> bool:
	return (
		attached
		and npc != null
		and bool(npc.get(&"can_break_free_from_rope"))
		and npc.has_method(&"try_break_free_from_rope")
	)


func try_break_free() -> bool:
	if not can_attempt_break_free():
		return false
	return bool(npc.call(&"try_break_free_from_rope"))


## Override these hooks in a specialized Roped state to select behavior
## from anger, fear, personality, or any other NPC stat without changing Rope.
func get_struggle_speed() -> float:
	if machine == null:
		return 0.0
	var dragged_multiplier := dragged_speed_multiplier if dragged else 1.0
	return (
		machine.get_effective_walk_speed()
		* maxf(struggle_speed_multiplier, 0.0)
		* maxf(dragged_multiplier, 0.0)
	)


func get_reaction_delay_seconds() -> float:
	return maxf(reaction_delay_seconds, 0.0)


func get_struggle_animation_name() -> StringName:
	return get_roped_phase_animation_name(get_roped_phase())


func get_roped_phase() -> int:
	if _hard_landing_pending:
		return RopedPhase.HARD_LANDING
	if not is_grounded_for_rope_behavior():
		return RopedPhase.DANGLING
	if _reaction_delay_remaining > 0.0:
		return RopedPhase.REACTION
	# Attachment alone is passive. The rope's load-bearing signal already has
	# enter/exit hysteresis, so it is the stable and inexpensive struggle gate.
	if not dragged:
		return RopedPhase.REACTION
	if is_struggling_hard():
		return RopedPhase.HARD_STRUGGLE
	return RopedPhase.LIGHT_STRUGGLE


func get_roped_phase_animation_name(phase: int) -> StringName:
	match phase:
		RopedPhase.REACTION:
			return reaction_animation_name
		RopedPhase.HARD_STRUGGLE:
			return dragged_animation_name if dragged_animation_name != &"" else animation_name
		RopedPhase.DANGLING:
			return airborne_dangle_animation_name
		RopedPhase.HARD_LANDING:
			# The real Downed state owns its animation after the handoff.
			return reaction_animation_name
		_:
			return animation_name


func get_roped_phase_animation_fallback(phase: int) -> StringName:
	if phase == RopedPhase.HARD_STRUGGLE:
		return animation_name
	return reaction_animation_name


func is_grounded_for_rope_behavior() -> bool:
	return npc != null and npc.is_on_floor()


func is_struggling_hard() -> bool:
	return dragged


func on_rope_reaction_started() -> void:
	pass


func on_rope_delayed_reaction_triggered() -> void:
	pass


func is_waiting_for_delayed_pull_reaction() -> bool:
	return (
		_pull_reaction_armed
		and not _pull_reaction_triggered
		and _reaction_delay_remaining > 0.0
	)


func has_pending_detached_reaction() -> bool:
	return _detached_reaction_pending and _detached_reaction_remaining > 0.0


func get_reaction_delay_remaining() -> float:
	if attached:
		return _reaction_delay_remaining
	if _detached_reaction_pending:
		return _detached_reaction_remaining
	return 0.0


func measure_air_drag_acceleration(
	previous_velocity: Vector2,
	current_velocity: Vector2,
	delta: float
) -> float:
	if delta <= 0.0:
		return 0.0
	var measured_acceleration := (current_velocity - previous_velocity) / delta
	return (measured_acceleration - get_expected_air_gravity_acceleration()).length()


func measure_post_intent_air_acceleration(
	proposed_velocity: Vector2,
	current_velocity: Vector2,
	delta: float
) -> float:
	if delta <= 0.0:
		return 0.0
	# Gravity and Roped's own reaction/struggle intent are already present in the
	# proposed velocity. The remaining same-frame delta is constraint/collision
	# acceleration, so neither is counted twice.
	return (current_velocity - proposed_velocity).length() / delta


func get_expected_air_gravity_acceleration() -> Vector2:
	var gravity_strength := machine.gravity if machine != null else 0.0
	if npc != null:
		var custom_gravity = npc.get(&"gravity")
		if custom_gravity is int or custom_gravity is float:
			gravity_strength = float(custom_gravity)
	return Vector2(0.0, maxf(gravity_strength, 0.0))


func should_down_after_hard_air_drag(
	peak_acceleration: float,
	airborne_seconds: float
) -> bool:
	return (
		down_on_hard_air_drag_landing
		and peak_acceleration >= maxf(hard_air_drag_acceleration_threshold, 0.0)
		and airborne_seconds >= maxf(minimum_hard_drag_airtime, 0.0)
	)


func get_struggle_direction() -> float:
	return signf(_get_grounded_movement_target_velocity_x())


func _physics_process(delta: float) -> void:
	if not _initialized:
		return

	if not attached:
		if _detached_reaction_pending:
			_update_detached_reaction(delta)
		else:
			set_physics_process(false)
		return

	if wait_for_drag_before_reaction and not _pull_reaction_armed:
		if is_grounded_for_rope_behavior():
			_capture_hold_position()
		if machine != null and machine.is_primary_state(&"Roped"):
			_update_airborne_drag_episode(delta)
		if _should_own_roped_state():
			_queue_roped_request(&"rope_reacquire")
		return

	_update_reaction_delay(delta)

	if _can_send_opinions_now():
		_try_send_initial_opinions()
		if dragged:
			_continued_drag_timer -= maxf(delta, 0.0)
			if _continued_drag_timer <= 0.0:
				_send_opinion(
					continued_drag_opinion_delta,
					CONTINUED_DRAG_REASON,
					&"continued_drag"
				)
				_reset_continued_drag_timer()
		else:
			_reset_continued_drag_timer()
	else:
		_reset_continued_drag_timer()

	if machine != null and machine.is_primary_state(&"Roped"):
		_update_airborne_drag_episode(delta)

	if _should_own_roped_state():
		_queue_roped_request(&"rope_reacquire")


func _on_rope_status_changed(is_roped: bool, is_being_dragged: bool) -> void:
	if not is_roped:
		if attached:
			_end_rope_session()
		return

	if not attached:
		_begin_rope_session(is_being_dragged)
	else:
		_set_dragged(is_being_dragged)
	if _can_send_opinions_now():
		_try_send_initial_opinions()
	if _should_own_roped_state():
		_queue_roped_request(&"rope_attached")


func _on_machine_state_changed(
	_new_state_name: StringName,
	_previous_state_name: StringName
) -> void:
	if _should_own_roped_state():
		_queue_roped_request(&"rope_reacquire")


func _begin_rope_session(initially_dragged: bool = false) -> void:
	_clear_detached_reaction()
	attached = true
	dragged = initially_dragged
	set_physics_process(true)
	_session_serial += 1
	_pull_reaction_armed = false
	_pull_reaction_triggered = false
	_reaction_delay_remaining = 0.0
	_capture_hold_position()
	_struggle_intent_initialized = false
	_initialize_struggle_intent()
	_current_roped_phase = -1
	_hard_landing_pending = false
	_reset_airborne_episode_tracking()
	# Capture the pre-solve velocity immediately, including for an attachment that
	# starts in the air. Roped entry is deferred, so resetting this there would
	# discard the launch frame that may contain the only hard yank.
	_seed_motion_sample_if_needed()
	_attached_opinion_sent = false
	_first_drag_opinion_sent = false
	_reset_continued_drag_timer()
	if not wait_for_drag_before_reaction:
		_pull_reaction_armed = true
		_reaction_delay_remaining = get_reaction_delay_seconds()
		if _reaction_delay_remaining <= 0.0:
			_pull_reaction_triggered = true
	elif initially_dragged:
		_arm_pull_reaction()
	rope_reaction_started.emit(_session_serial)
	on_rope_reaction_started()


func _end_rope_session() -> void:
	var should_finish_reaction_after_detach := (
		trigger_delayed_reaction_after_detach
		and _pull_reaction_armed
		and not _pull_reaction_triggered
		and _reaction_delay_remaining > 0.0
	)
	var remaining_after_detach := _reaction_delay_remaining
	var session_after_detach := _session_serial

	attached = false
	dragged = false
	_reaction_delay_remaining = 0.0
	_pull_reaction_armed = false
	_pull_reaction_triggered = false
	_hold_position_x = 0.0
	_hold_position_initialized = false
	_struggle_intent_velocity_x = 0.0
	_struggle_intent_initialized = false
	_current_roped_phase = -1
	_hard_landing_pending = false
	_reset_airborne_episode_tracking()
	_attached_opinion_sent = false
	_first_drag_opinion_sent = false
	_reset_continued_drag_timer()

	if should_finish_reaction_after_detach:
		_detached_reaction_pending = true
		_detached_reaction_remaining = remaining_after_detach
		_detached_reaction_session_id = session_after_detach
		set_physics_process(true)
	else:
		set_physics_process(false)

	if machine != null and machine.is_primary_state(&"Roped"):
		_queue_idle_after_detach()


func _set_dragged(is_being_dragged: bool) -> void:
	if dragged == is_being_dragged:
		return
	dragged = is_being_dragged
	_reset_continued_drag_timer()
	if dragged and wait_for_drag_before_reaction and not _pull_reaction_armed:
		_arm_pull_reaction()
	elif not dragged:
		if not wait_for_drag_before_reaction or not _pull_reaction_armed:
			_capture_hold_position()
	if machine != null and machine.is_primary_state(&"Roped"):
		_update_roped_phase()
		_refresh_struggle_animation()


func _arm_pull_reaction() -> void:
	_pull_reaction_armed = true
	_pull_reaction_triggered = false
	_reaction_delay_remaining = get_reaction_delay_seconds()
	if is_grounded_for_rope_behavior():
		_capture_hold_position()
	if _reaction_delay_remaining <= 0.0:
		_fire_delayed_pull_reaction()


func _should_own_roped_state() -> bool:
	if not attached:
		return false
	if not wait_for_drag_before_reaction:
		return true
	return _pull_reaction_armed or dragged or not is_grounded_for_rope_behavior()


func _can_send_opinions_now() -> bool:
	if not attached:
		return false
	if wait_for_drag_before_reaction and not _pull_reaction_armed:
		return false
	if defer_opinions_until_reaction and _reaction_delay_remaining > 0.0:
		return false
	return true


func _clear_detached_reaction() -> void:
	_detached_reaction_pending = false
	_detached_reaction_remaining = 0.0
	_detached_reaction_session_id = 0


func _update_roped_phase(resolved_phase: int = -1) -> void:
	var next_phase := get_roped_phase() if resolved_phase < 0 else resolved_phase
	if next_phase == _current_roped_phase:
		return
	_current_roped_phase = next_phase
	if next_phase in [
		RopedPhase.REACTION,
		RopedPhase.DANGLING,
		RopedPhase.HARD_LANDING,
	]:
		# These phases never inherit a prior rope-solved/yanked velocity as intent.
		_struggle_intent_velocity_x = 0.0
		_struggle_intent_initialized = true


func _apply_passive_grounded_intent() -> void:
	if npc == null:
		return
	_struggle_intent_velocity_x = 0.0
	_struggle_intent_initialized = true
	npc.velocity.x = 0.0


func _update_reaction_delay(delta: float) -> void:
	if _reaction_delay_remaining <= 0.0 or delta <= 0.0:
		return
	# Airborne presentation is dangling; the grounded reaction resumes on landing.
	if not is_grounded_for_rope_behavior():
		return
	_reaction_delay_remaining = maxf(_reaction_delay_remaining - delta, 0.0)
	if _reaction_delay_remaining <= 0.0:
		_fire_delayed_pull_reaction()


func _fire_delayed_pull_reaction() -> void:
	if _pull_reaction_triggered:
		return
	_pull_reaction_triggered = true
	if _can_send_opinions_now():
		_try_send_initial_opinions()
	_reset_continued_drag_timer()
	_submit_reaction_feedback_cue(_session_serial)
	if wait_for_drag_before_reaction and not dragged:
		_face_player()
	rope_delayed_reaction_triggered.emit(_session_serial)
	on_rope_delayed_reaction_triggered()
	if machine != null and machine.is_primary_state(&"Roped"):
		_update_roped_phase()
		_refresh_struggle_animation()


func _update_detached_reaction(delta: float) -> void:
	if not _detached_reaction_pending or delta <= 0.0:
		return
	if _hard_override_is_active() or _scripted_control_is_active():
		_clear_detached_reaction()
		set_physics_process(false)
		return
	if not is_grounded_for_rope_behavior():
		return
	_detached_reaction_remaining = maxf(_detached_reaction_remaining - delta, 0.0)
	if _detached_reaction_remaining > 0.0:
		return

	var session_id := _detached_reaction_session_id
	_clear_detached_reaction()
	set_physics_process(false)
	_fire_detached_delayed_pull_reaction(session_id)


func _fire_detached_delayed_pull_reaction(session_id: int) -> void:
	_send_opinion(
		attached_opinion_delta,
		ATTACHED_REASON,
		&"attached",
		session_id,
		true
	)
	_send_opinion(
		dragged_opinion_delta,
		FIRST_DRAG_REASON,
		&"first_drag",
		session_id,
		true
	)
	_submit_reaction_feedback_cue(session_id)
	_face_player()
	if (
		machine != null
		and machine.active
		and not _hard_override_is_active()
		and not _scripted_control_is_active()
	):
		var current_name := (
			StringName(machine.current_state.name)
			if machine.current_state != null
			else &""
		)
		if current_name not in [&"Fight", &"Flee", &"Talk", &"Roped"]:
			var player := _get_player()
			if (
				player != null
				and machine.can_transition_to_state(
					&"ReactToEvent",
					detached_reaction_priority
				)
			):
				machine.request_state(
					&"ReactToEvent",
					player,
					"rope_delayed_pull_reaction",
					detached_reaction_priority
				)
	rope_delayed_reaction_triggered.emit(session_id)
	on_rope_delayed_reaction_triggered()


func _submit_reaction_feedback_cue(session_id: int) -> void:
	if reaction_feedback_cue_code == &"" or machine == null:
		return
	var presenter := machine.get_node_or_null("NpcFeedbackPresenter")
	if presenter == null or not presenter.has_method(&"submit_cue"):
		return
	var cue := NpcFeedbackCatalogModel.create_cue(reaction_feedback_cue_code, {
		"metadata": {
			"identity_key": "%s:%d" % [String(reaction_feedback_cue_code), session_id],
			"cooldown_key": String(reaction_feedback_cue_code),
			"rope_session_id": session_id,
		},
	})
	if cue != null:
		presenter.call(&"submit_cue", cue)


func _face_player() -> void:
	var player := _get_player()
	if player == null or npc == null:
		return
	var x_delta := player.global_position.x - npc.global_position.x
	if not is_zero_approx(x_delta):
		face_x_direction(signf(x_delta))


func _update_airborne_drag_episode(delta: float) -> void:
	if npc == null or delta <= 0.0:
		return
	if is_grounded_for_rope_behavior():
		_proposed_motion_sample_valid = false
		_finish_airborne_drag_episode()
		return

	var current_velocity := npc.velocity
	_ensure_airborne_episode_started()

	_airborne_episode_seconds += delta
	if _proposed_motion_sample_valid:
		var acceleration := measure_post_intent_air_acceleration(
			_proposed_motion_velocity,
			current_velocity,
			delta
		)
		_record_air_drag_acceleration(
			acceleration,
			dragged or _proposed_motion_dragged
		)

	_previous_air_motion_velocity = current_velocity
	_previous_air_motion_dragged = dragged
	_air_motion_sample_valid = true
	_proposed_motion_sample_valid = false


func _sample_pre_state_air_motion(delta: float) -> void:
	if npc == null or delta <= 0.0 or is_grounded_for_rope_behavior():
		return
	_ensure_airborne_episode_started()
	if _air_motion_sample_valid:
		var acceleration := measure_air_drag_acceleration(
			_previous_air_motion_velocity,
			npc.velocity,
			delta
		)
		_record_air_drag_acceleration(
			acceleration,
			dragged or _previous_air_motion_dragged
		)
	_previous_air_motion_velocity = npc.velocity
	_previous_air_motion_dragged = dragged
	_air_motion_sample_valid = true


func _capture_proposed_motion_sample() -> void:
	if npc == null:
		_proposed_motion_sample_valid = false
		return
	_proposed_motion_velocity = npc.velocity
	_proposed_motion_dragged = dragged
	_proposed_motion_sample_valid = true


func _ensure_airborne_episode_started() -> void:
	if _airborne_episode_active:
		return
	_airborne_episode_active = true
	_airborne_episode_seconds = 0.0
	_peak_air_drag_acceleration = 0.0
	_hard_air_drag_latched = false
	_update_roped_phase(RopedPhase.DANGLING)
	_refresh_struggle_animation()


func _record_air_drag_acceleration(acceleration: float, qualifies_as_dragged: bool) -> void:
	if not qualifies_as_dragged:
		return
	_peak_air_drag_acceleration = maxf(
		_peak_air_drag_acceleration,
		maxf(acceleration, 0.0)
	)
	if acceleration >= maxf(hard_air_drag_acceleration_threshold, 0.0):
		_hard_air_drag_latched = true


func _finish_airborne_drag_episode() -> void:
	if not _airborne_episode_active:
		# Keep a post-movement grounded baseline so the pre-state sampler can compare
		# the first airborne frame without counting Roped's own authored intent.
		_previous_air_motion_velocity = npc.velocity if npc != null else Vector2.ZERO
		_previous_air_motion_dragged = dragged
		_air_motion_sample_valid = npc != null
		return

	var peak_acceleration := _peak_air_drag_acceleration
	var airborne_seconds := _airborne_episode_seconds
	var hard_landing := (
		_hard_air_drag_latched
		and should_down_after_hard_air_drag(peak_acceleration, airborne_seconds)
	)
	_reset_airborne_episode_tracking()
	if not hard_landing:
		_update_roped_phase()
		_refresh_struggle_animation()
		return

	_hard_landing_pending = true
	_update_roped_phase(RopedPhase.HARD_LANDING)
	_refresh_struggle_animation()
	_apply_hard_landing_knockout()


func _reset_airborne_episode_tracking() -> void:
	_airborne_episode_active = false
	_airborne_episode_seconds = 0.0
	_air_motion_sample_valid = false
	_previous_air_motion_velocity = Vector2.ZERO
	_previous_air_motion_dragged = false
	_proposed_motion_sample_valid = false
	_proposed_motion_velocity = Vector2.ZERO
	_proposed_motion_dragged = false
	_peak_air_drag_acceleration = 0.0
	_hard_air_drag_latched = false


func _seed_motion_sample_if_needed() -> void:
	if npc == null or _air_motion_sample_valid:
		return
	_previous_air_motion_velocity = npc.velocity
	_previous_air_motion_dragged = dragged
	_air_motion_sample_valid = true


func _apply_hard_landing_knockout() -> void:
	if npc == null or machine == null or not attached:
		_hard_landing_pending = false
		return
	var actor := _get_player()
	var max_knockout := 100.0
	var max_value = npc.get(&"max_knockout")
	if max_value is int or max_value is float:
		max_knockout = maxf(float(max_value), 0.0)
	if max_knockout <= 0.0:
		_finish_hard_landing_handoff()
		return
	var current_knockout := machine.get_value(&"knockout", 0.0)
	if npc.has_method(&"get_knockout"):
		current_knockout = maxf(float(npc.call(&"get_knockout")), 0.0)
	var target_knockout := max_knockout * clampf(hard_landing_knockout_fraction, 0.01, 1.0)
	var knockout_amount := maxf(target_knockout - current_knockout, 0.0)

	if knockout_amount > 0.0 and npc.has_method(&"apply_knockout"):
		npc.call(&"apply_knockout", knockout_amount, actor, true)
	elif knockout_amount > 0.0:
		var machine_target := target_knockout
		if machine.clamp_percent_values:
			machine_target = minf(machine_target, 100.0)
		machine.set_value(&"knockout", machine_target, actor, true)

	var committed_knockout := machine.get_value(&"knockout", 0.0)
	if npc.has_method(&"get_knockout"):
		committed_knockout = maxf(float(npc.call(&"get_knockout")), 0.0)
	if committed_knockout > 0.0 and not machine.is_primary_state(&"Downed"):
		machine.request_state(&"Downed", actor, "rope_hard_drag_landing", 99)
	_finish_hard_landing_handoff()


func _finish_hard_landing_handoff() -> void:
	_hard_landing_pending = false
	# The stock SocialNpc transitions synchronously. If a custom fixture is immune,
	# lacks Downed, or rejects the handoff, resume Roped instead of freezing forever.
	if machine != null and machine.is_primary_state(&"Roped"):
		_update_roped_phase()
		_refresh_struggle_animation()


func _apply_struggle_movement(delta: float) -> void:
	if npc == null or delta <= 0.0:
		return

	_initialize_struggle_intent()
	var acceleration_step := maxf(struggle_acceleration, 0.0) * delta
	var target_velocity := _get_grounded_movement_target_velocity_x()
	var direction := signf(target_velocity)
	if not is_zero_approx(direction):
		face_x_direction(direction)
	_struggle_intent_velocity_x = move_toward(
		_struggle_intent_velocity_x,
		target_velocity,
		acceleration_step
	)
	npc.velocity.x = _struggle_intent_velocity_x


func _initialize_struggle_intent() -> void:
	if _struggle_intent_initialized:
		return
	_struggle_intent_initialized = true
	_struggle_intent_velocity_x = 0.0


func _get_grounded_movement_target_velocity_x() -> float:
	if not struggle_enabled:
		return 0.0
	if follow_pull_movement:
		return _get_follow_pull_target_velocity_x()
	return _get_hold_target_velocity_x()


func _get_follow_pull_target_velocity_x() -> float:
	if npc == null or not dragged:
		return 0.0
	var pull_direction := _get_rope_pull_direction_x()
	if is_zero_approx(pull_direction):
		return 0.0
	var speed_limit := maxf(get_struggle_speed(), 0.0)
	return pull_direction * speed_limit


func _get_rope_pull_direction_x() -> float:
	if npc == null:
		return 0.0
	var net_dx := 0.0
	var found_rope_endpoint := false
	if npc.has_method(&"get_attached_ropes"):
		var ropes = npc.call(&"get_attached_ropes")
		if ropes is Array:
			for require_load_bearing in [true, false]:
				for rope_value in ropes:
					var rope := rope_value as Rope
					if rope == null or not is_instance_valid(rope) or not rope.active:
						continue
					if require_load_bearing and not rope.is_load_bearing():
						continue
					var other_body: Node2D = null
					if rope.start_body == npc:
						other_body = rope.end_body
					elif rope.end_body == npc:
						other_body = rope.start_body
					if other_body != null and is_instance_valid(other_body):
						net_dx += other_body.global_position.x - npc.global_position.x
						found_rope_endpoint = true
				if found_rope_endpoint:
					break
	if not found_rope_endpoint:
		var player := _get_player()
		if player != null and is_instance_valid(player):
			net_dx = player.global_position.x - npc.global_position.x
	if absf(net_dx) <= maxf(hold_position_deadzone, 0.0):
		return 0.0
	return signf(net_dx)


func _get_hold_target_velocity_x() -> float:
	if npc == null or not _hold_position_initialized:
		return 0.0
	var position_error := _hold_position_x - npc.global_position.x
	if absf(position_error) <= maxf(hold_position_deadzone, 0.0):
		return 0.0
	var speed_limit := maxf(get_struggle_speed(), 0.0)
	return clampf(
		position_error * maxf(hold_position_response, 0.0),
		-speed_limit,
		speed_limit
	)


func _capture_hold_position() -> void:
	if npc == null:
		return
	_hold_position_x = npc.global_position.x
	_hold_position_initialized = true


func _refresh_struggle_animation(force: bool = false) -> void:
	var phase := get_roped_phase()
	var requested_animation := get_struggle_animation_name()
	if requested_animation == &"":
		requested_animation = get_roped_phase_animation_fallback(phase)
	if requested_animation == &"":
		return
	if not force and requested_animation == _active_struggle_animation:
		return
	_active_struggle_animation = requested_animation

	var accepted := (
		machine.play_fixed_animation(requested_animation)
		if machine != null
		else false
	)
	if not accepted and machine != null:
		var fallback_animation := get_roped_phase_animation_fallback(phase)
		if fallback_animation != &"" and fallback_animation != requested_animation:
			machine.play_fixed_animation(fallback_animation)


func _try_send_initial_opinions() -> void:
	if not _can_send_opinions_now():
		return
	if not _attached_opinion_sent:
		_attached_opinion_sent = _send_opinion(
			attached_opinion_delta,
			ATTACHED_REASON,
			&"attached"
		)
	var should_send_first_drag := dragged or (
		wait_for_drag_before_reaction and _pull_reaction_armed
	)
	if should_send_first_drag and not _first_drag_opinion_sent:
		_first_drag_opinion_sent = _send_opinion(
			dragged_opinion_delta,
			FIRST_DRAG_REASON,
			&"first_drag"
		)


func _send_opinion(
	opinion_delta: Dictionary,
	reason: String,
	phase: StringName,
	session_id_override: int = -1,
	is_dragged_override: Variant = null
) -> bool:
	if opinion_delta.is_empty():
		return true
	var player := _get_player()
	if player == null or machine == null:
		return false

	var resolved_session_id := (
		session_id_override if session_id_override >= 0 else _session_serial
	)
	var resolved_dragged := (
		bool(is_dragged_override) if is_dragged_override is bool else dragged
	)
	machine.apply_explicit_directed_social_event(
		{},
		opinion_delta,
		player,
		false,
		reason,
		{
			"source": "roped_state",
			"rope_session_id": resolved_session_id,
			"rope_phase": String(phase),
			"is_being_dragged": resolved_dragged,
			"attached_rope_count": _get_attached_rope_count(),
		}
	)
	# A valid batched transaction is one event attempt even when values are
	# clamped or zero; do not retry it every frame.
	return true


func _queue_roped_request(reason: StringName) -> void:
	if (
		_request_queued
		or not _should_own_roped_state()
		or machine == null
		or not machine.active
		or machine.is_primary_state(&"Roped")
		or _hard_override_is_active()
		or _scripted_control_is_active()
	):
		return
	_request_queued = true
	call_deferred("_request_roped_if_needed", reason)


func _request_roped_if_needed(reason: StringName) -> void:
	_request_queued = false
	if (
		not _should_own_roped_state()
		or machine == null
		or not machine.active
		or machine.is_primary_state(&"Roped")
		or _hard_override_is_active()
		or _scripted_control_is_active()
		or not machine.can_transition_to_state(&"Roped", request_priority)
	):
		return

	var intent := NpcBehaviorIntentModel.create(
		&"Roped",
		&"Roped",
		NpcBehaviorIntentModel.SOURCE_EMERGENCY,
		String(reason),
		request_priority
	)
	intent.reason_code = reason
	intent.feedback_text = "Roped"
	intent.metadata = {"rope_session_id": _session_serial}
	if wait_for_drag_before_reaction and is_waiting_for_delayed_pull_reaction():
		# Suppress the generic immediate emergency bubble while the delayed pull
		# reaction window is still counting down.
		intent.lifecycle_only = true
	machine.request_behavior_intent(intent, _get_player())


func _queue_idle_after_detach() -> void:
	if _idle_request_queued:
		return
	_idle_request_queued = true
	call_deferred("_request_idle_after_detach")


func _request_idle_after_detach() -> void:
	_idle_request_queued = false
	if (
		attached
		or machine == null
		or not machine.active
		or not machine.is_primary_state(&"Roped")
	):
		return
	machine.request_state(&"Idle", null, "rope_detached", 0)


func _hard_override_is_active() -> bool:
	if machine == null or machine.current_state == null:
		return false
	return HARD_OVERRIDE_MINIMUM_PRIORITIES.has(
		StringName(machine.current_state.name)
	)


func _scripted_control_is_active() -> bool:
	return (
		machine != null
		and machine.has_method(&"has_scripted_control_claim")
		and bool(machine.call(&"has_scripted_control_claim"))
	)


func _sync_initial_rope_status() -> void:
	if npc == null or not npc.has_method(&"is_roped"):
		return
	_on_rope_status_changed(
		bool(npc.call(&"is_roped")),
		bool(npc.call(&"is_being_dragged_by_rope"))
			if npc.has_method(&"is_being_dragged_by_rope")
			else false
	)


func _npc_is_roped() -> bool:
	return (
		npc != null
		and npc.has_method(&"is_roped")
		and bool(npc.call(&"is_roped"))
	)


func _get_player() -> Node2D:
	if machine == null or not machine.is_inside_tree():
		return null
	return machine.get_tree().get_first_node_in_group(&"player") as Node2D


func _get_attached_rope_count() -> int:
	if npc == null or not npc.has_method(&"get_attached_ropes"):
		return 0
	var ropes = npc.call(&"get_attached_ropes")
	return ropes.size() if ropes is Array else 0


func _reset_continued_drag_timer() -> void:
	_continued_drag_timer = maxf(continued_drag_interval_seconds, 0.1)
