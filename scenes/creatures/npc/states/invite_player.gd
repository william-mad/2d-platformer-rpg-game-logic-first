class_name NpcStateInvitePlayer
extends NpcState

@export_range(8.0, 160.0, 1.0, "suffix:px") var invitation_distance: float = 42.0
@export_range(0.5, 60.0, 0.1, "suffix:s") var approach_timeout_seconds: float = 20.0
@export_range(0.5, 60.0, 0.1, "suffix:s") var prompt_timeout_seconds: float = 20.0
@export var player_group: StringName = &"player"
@export var end_state_name: StringName = &"Idle"
@export var hold_animation_name: StringName = &""

@export_group("Interrupts")
@export_range(0, 1000, 1) var minimum_emergency_interrupt_priority: int = 90
@export var emergency_interrupt_states: Array[StringName] = [
	&"DisabledDead",
	&"Downed",
	&"Collapse",
	&"Flee",
	&"Fight",
]

var invitation_spot: Node2D
var player: Node2D
var approach_timer: float = 0.0
var prompt_timer: float = 0.0
var invitation_started: bool = false


func on_action_session_refreshed() -> void:
	invitation_spot = machine.get_invitation_spot()
	player = _find_player()


func enter() -> void:
	super.enter()
	invitation_spot = _resolve_invitation_spot()
	if _invitation_spot_disabled():
		_breadcrumb("npc_invite_player:disabled_enter", _npc_label())
		next_state = get_state(end_state_name)
		stop_horizontal()
		return

	player = _find_player()
	approach_timer = approach_timeout_seconds
	prompt_timer = prompt_timeout_seconds
	invitation_started = false
	stop_horizontal()


func exit() -> void:
	stop_horizontal()
	var newer_session_owns_spot := (
		machine != null
		and machine.get_active_action_session_id() != action_session_id
		and machine.get_invitation_spot() == invitation_spot
	)
	var prompt_pending := (
		_invitation_spot_has("is_invitation_pending_for")
		and bool(invitation_spot.call("is_invitation_pending_for", npc, player))
	)
	var interaction_active := _spot_is_active()
	var interaction_handoff := _spot_is_handoff()
	if not newer_session_owns_spot and not interaction_handoff and (prompt_pending or interaction_active):
		_cancel_if_possible(&"state_exit")
	if not interaction_handoff and machine != null and machine.get_invitation_spot() == invitation_spot:
		machine.set_action_target(&"InvitePlayer", null, action_session_id)


func physics_process(delta: float) -> NpcState:
	if not action_session_is_current():
		return reconcile_invalid_action_session()
	if _invitation_spot_disabled():
		_cancel_if_possible(&"debug_disabled")
		return get_state(end_state_name)

	if not _participants_are_valid():
		_cancel_if_possible(&"invalid_participant")
		return get_state(end_state_name)

	if _spot_is_done():
		return get_state(end_state_name)
	if _spot_is_handoff():
		return get_state(end_state_name)

	if _spot_is_active():
		_hold_inviter()
		return next_state
	if _spot_is_accepted_pending():
		_hold_inviter()
		return next_state

	if not invitation_started:
		return _process_approach(delta)

	var modal_dialogue_active := (
		_invitation_spot_has("is_invitation_modal_dialogue_active")
		and bool(invitation_spot.call("is_invitation_modal_dialogue_active"))
	)
	_hold_inviter(&"talk" if modal_dialogue_active else &"")
	if not modal_dialogue_active:
		prompt_timer -= delta
		if prompt_timer <= 0.0:
			_cancel_if_possible(&"invite_timeout")
			return get_state(end_state_name)

	if _invitation_spot_has("is_invitation_pending_for") and bool(invitation_spot.call("is_invitation_pending_for", npc, player)):
		return next_state

	return get_state(end_state_name)


func can_be_interrupted_by_scheduled_activity(_request_priority: int) -> bool:
	return false


func get_player_interaction_block_reason(actor: Node2D = null) -> String:
	if player != null and is_instance_valid(player) and actor != null and actor != player:
		return "npc_invitation_reserved"
	if not invitation_started:
		return "npc_invitation_approach"

	return ""


func can_exit_to(new_state: NpcState, request_priority: int) -> bool:
	if new_state == null:
		return false
	if String(new_state.name) == String(end_state_name):
		return true
	if _is_emergency_interrupt_state(StringName(String(new_state.name))):
		return true

	return request_priority >= minimum_emergency_interrupt_priority


func _process_approach(delta: float) -> NpcState:
	if not _spot_can_start():
		return get_state(end_state_name)

	var distance := absf(player.global_position.x - npc.global_position.x)
	if distance > invitation_distance:
		approach_timer -= delta
		if approach_timer <= 0.0:
			_cancel_if_possible(&"approach_timeout")
			return get_state(end_state_name)

		move_toward_position(player.global_position, machine.get_effective_walk_speed(), invitation_distance)
		return next_state

	if _invitation_spot_has("can_defer_invitation_start_for_player"):
		var defer_result = invitation_spot.call("can_defer_invitation_start_for_player", player)
		if defer_result is Dictionary and bool(defer_result.get("deferred", false)):
			_hold_inviter(&"idle")
			approach_timer -= delta
			if approach_timer <= 0.0:
				_cancel_if_possible(&"approach_timeout")
				return get_state(end_state_name)
			return next_state

	_hold_inviter(&"talk")
	invitation_started = true
	prompt_timer = prompt_timeout_seconds
	if not bool(invitation_spot.call("begin_invitation", npc, player)):
		return get_state(end_state_name)

	return next_state


func _hold_inviter(preferred_animation: StringName = &"") -> void:
	stop_horizontal()
	if preferred_animation != &"":
		var anim_player := npc.get_node_or_null("AnimationPlayer") as AnimationPlayer if npc != null else null
		if anim_player != null and anim_player.has_animation(preferred_animation):
			play_animation(preferred_animation)
	else:
		var active_hold_animation := _get_hold_animation_name()
		if active_hold_animation != &"":
			play_animation(active_hold_animation)
	if player != null and is_instance_valid(player):
		face_x_direction(player.global_position.x - npc.global_position.x)


func _get_hold_animation_name() -> StringName:
	if hold_animation_name != &"":
		return hold_animation_name
	if invitation_spot == null or not is_instance_valid(invitation_spot):
		return &""
	if not invitation_spot.has_method("get_invitation_animation_name"):
		return &""

	return StringName(String(invitation_spot.call("get_invitation_animation_name")))


func _spot_can_start() -> bool:
	if _invitation_spot_has("can_start_interaction"):
		return bool(invitation_spot.call("can_start_interaction", npc, player))
	if _invitation_spot_has("can_start_lesson"):
		return bool(invitation_spot.call("can_start_lesson", npc, player))

	return false


func _spot_is_done() -> bool:
	if _invitation_spot_has("interaction_is_done_for"):
		return bool(invitation_spot.call("interaction_is_done_for", npc, player))
	if _invitation_spot_has("lesson_is_done_for"):
		return bool(invitation_spot.call("lesson_is_done_for", npc, player))

	return false


func _spot_is_handoff() -> bool:
	if _invitation_spot_has("is_interaction_handoff_for"):
		return bool(invitation_spot.call("is_interaction_handoff_for", npc, player))
	if _invitation_spot_has("is_lesson_handoff_for"):
		return bool(invitation_spot.call("is_lesson_handoff_for", npc, player))

	return false


func _spot_is_active() -> bool:
	if _invitation_spot_has("is_interaction_active_for"):
		return bool(invitation_spot.call("is_interaction_active_for", npc, player))
	if _invitation_spot_has("is_lesson_active_for"):
		return bool(invitation_spot.call("is_lesson_active_for", npc, player))

	return false


func _spot_is_accepted_pending() -> bool:
	if _invitation_spot_has("is_accepted_interaction_pending_for"):
		return bool(invitation_spot.call("is_accepted_interaction_pending_for", npc, player))
	if _invitation_spot_has("is_accepted_lesson_pending_for"):
		return bool(invitation_spot.call("is_accepted_lesson_pending_for", npc, player))

	return false


func _cancel_if_possible(reason: StringName) -> void:
	if _invitation_spot_has("cancel_interaction"):
		invitation_spot.call("cancel_interaction", reason)
	elif _invitation_spot_has("cancel_lesson"):
		invitation_spot.call("cancel_lesson", reason)


func _resolve_invitation_spot() -> Node2D:
	if machine == null:
		return null

	var configured_spot = machine.get_invitation_spot()
	if configured_spot is Node2D and is_instance_valid(configured_spot):
		return configured_spot

	var active_target := machine.get_active_target()
	if active_target != null and active_target.has_method("begin_invitation"):
		return active_target

	return null


func _find_player() -> Node2D:
	if npc == null or not npc.is_inside_tree():
		return null

	return npc.get_tree().get_first_node_in_group(String(player_group)) as Node2D


func _participants_are_valid() -> bool:
	return (
		npc != null
		and is_instance_valid(npc)
		and invitation_spot != null
		and is_instance_valid(invitation_spot)
		and player != null
		and is_instance_valid(player)
	)


func _invitation_spot_has(method_name: StringName) -> bool:
	return (
		invitation_spot != null
		and is_instance_valid(invitation_spot)
		and invitation_spot.has_method(method_name)
	)


func _is_emergency_interrupt_state(state_name: StringName) -> bool:
	for emergency_state_name in emergency_interrupt_states:
		if String(emergency_state_name) == String(state_name):
			return true

	return false


func _invitation_spot_disabled() -> bool:
	var spot := invitation_spot if invitation_spot != null and is_instance_valid(invitation_spot) else _resolve_invitation_spot()
	if spot != null:
		if spot.has_method("is_interaction_spot_enabled"):
			if not bool(spot.call("is_interaction_spot_enabled")):
				return true
		elif spot.has_method("is_lesson_spot_enabled"):
			if not bool(spot.call("is_lesson_spot_enabled")):
				return true
	if not (
		DebugToolsConfig.TROUBLESHOOTING_MODE
		and DebugToolsConfig.DEBUG_DISABLE_MAGIC_LESSON_ACTIVITY
	):
		return false
	if spot == null:
		return false
	var resolved_spot_id := StringName(String(spot.get("spot_id")))
	if resolved_spot_id == &"" and spot.get("world_definition") is NpcSpotDefinition:
		resolved_spot_id = (spot.get("world_definition") as NpcSpotDefinition).spot_id
	return resolved_spot_id == &"mom_magic_lesson"


func _npc_label() -> String:
	if npc != null and is_instance_valid(npc):
		if npc.has_method("get_npc_location_id"):
			var npc_id := String(npc.call("get_npc_location_id")).strip_edges()
			if not npc_id.is_empty():
				return "%s(%s)" % [npc.name, npc_id]
		return npc.name
	return name


func _breadcrumb(source: String, detail: String = "") -> void:
	CrashBreadcrumbs.mark(source, detail)
