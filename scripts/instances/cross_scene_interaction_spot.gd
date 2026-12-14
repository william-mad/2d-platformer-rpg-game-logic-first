class_name CrossSceneInteractionSpot
extends CrossSceneInvitationBase

signal interaction_started(npc: Node2D, player: Node2D)
signal interaction_completed(npc: Node2D, player: Node2D, result: Dictionary)

const STATE_RUNNING := &"running"
const STATE_COMPLETED := &"completed"

@export var interaction_enabled: bool = true
@export var npc_marker_path: NodePath = NodePath("NpcPosition")
@export var player_marker_path: NodePath = NodePath("PlayerPosition")
@export var arrival_room_visibility_animation: StringName = &""
@export var lock_player_during_interaction: bool = false
@export var player_action_id: StringName = &"cross_scene_interaction"
@export var complete_when_schedule_ends: bool = true
@export var player_reward_meta: StringName = &""
@export var player_reward_amount: float = 0.0
@export var npc_reward_delta: Dictionary = {}
@export var npc_reward_event_reason: String = "cross_scene_interaction_reward"

var availability_value: float = 0.0
var last_interaction_result: Dictionary = {}
var player_action_mode: StringName = &""
var reward_applied: bool = false


func _ready() -> void:
	add_to_group("cross_scene_interaction_spot")
	if world_definition != null and spot_id == &"":
		spot_id = world_definition.spot_id
	if world_definition != null and world_definition.invitation_config != null:
		var config := world_definition.invitation_config
		_apply_invitation_config_defaults(config, false)
		if not config.enabled:
			interaction_enabled = false
		if (
			npc_marker_path == NodePath("NpcPosition")
			and config.npc_marker_path != NodePath("")
			and config.npc_marker_path != NodePath("NpcPosition")
		):
			npc_marker_path = config.npc_marker_path
		if (
			player_marker_path == NodePath("PlayerPosition")
			and config.player_marker_path != NodePath("")
			and config.player_marker_path != NodePath("PlayerPosition")
		):
			player_marker_path = config.player_marker_path
	_refresh_availability_value()
	_on_spot_ready()
	if not interaction_enabled:
		_register_live_spot()
		_breadcrumb("%s:disabled_ready" % _get_breadcrumb_prefix(), String(spot_id))
		_on_destination_state_changed()
		set_process(false)
		return
	if _is_spot_disabled():
		_breadcrumb("%s:disabled_ready" % _get_breadcrumb_prefix(), String(spot_id))
		_on_destination_state_changed()
		set_process(false)
		return
	_register_live_spot()
	_sync_arrival_presentation_if_needed()
	_on_destination_state_changed()


func _exit_tree() -> void:
	_on_spot_exit_tree()
	_close_active_invitation_dialogue("interaction_scene_unloaded")
	_shutdown_destination_interaction_local(&"interaction_scene_unloaded")
	_unlock_participants()
	_unregister_live_spot()


func _process(delta: float) -> void:
	if _is_spot_disabled():
		cancel_interaction(&"debug_disabled")
		set_process(false)
		return

	if state not in [STATE_INVITING, STATE_RUNNING]:
		return
	if state == STATE_INVITING:
		if not _interaction_schedule_is_active():
			cancel_interaction(&"schedule_ended")
			return
		if not _participants_valid():
			cancel_interaction(&"invalid_participant")
			return
		return

	if not _participants_valid():
		cancel_interaction(&"invalid_participant")
		return

	if complete_when_schedule_ends and not _interaction_schedule_is_active():
		complete_interaction()
		return

	_hold_participants()
	_process_destination_interaction(delta)


func can_start_interaction(npc: Node2D, player: Node2D) -> bool:
	if _is_spot_disabled():
		_breadcrumb("%s:can_start_disabled" % _get_breadcrumb_prefix(), String(spot_id))
		return false
	if npc == null or player == null:
		return false
	if not is_instance_valid(npc) or not is_instance_valid(player):
		return false
	if state == STATE_INVITING or state == STATE_RUNNING:
		return npc == active_npc and player == active_player
	if _attempt_already_used_today():
		return false
	if not _world_spot_is_available():
		return false

	return npc.is_inside_tree() and player.is_inside_tree() and is_inside_tree()


func begin_invitation(npc: Node2D, player: Node2D) -> bool:
	var invitation_reason := _validate_invitation_start(npc, player)
	if not invitation_reason.is_empty():
		_log_local_transition(String(state), "inviting", false, invitation_reason)
		return false
	if state == STATE_INVITING and npc == active_npc and player == active_player:
		return true

	active_npc = npc
	active_player = player
	var machine := npc.get_node_or_null("NpcStateMachine")
	active_action_session_id = (
		String(machine.call("get_active_action_session_id"))
		if machine != null and machine.has_method("get_active_action_session_id")
		else ""
	)
	active_npc_id = _get_npc_id(npc)
	if active_action_session_id.is_empty() or active_npc_id.is_empty():
		_log_local_transition(String(state), "inviting", false, "interaction_identity_missing")
		_clear_participants()
		state = STATE_IDLE
		return false
	state = STATE_INVITING
	reward_applied = false

	if not _begin_invitation_modal_dialogue(npc, player):
		_clear_participants()
		state = STATE_IDLE
		return false

	invitation_started.emit(npc, player)
	_on_invitation_started(npc, player)
	return true


func accept_invitation(npc: Node2D, player: Node2D, _prompt_id: StringName = &"") -> bool:
	if state != STATE_INVITING:
		return false
	if npc != active_npc or player != active_player:
		return false
	_close_active_invitation_dialogue("invitation_accepted")
	var handoff_result := _transition_activity({
		"expected_interaction_phases": ["inviting", "accepted"],
		"expected_lesson_phases": ["inviting", "accepted"],
		"interaction_phase": "handoff",
		"lesson_phase": "handoff",
		"last_total_hours": _get_current_total_hours(),
	})
	if not bool(handoff_result.get("accepted", false)):
		_log_local_transition("inviting", "handoff", false, String(handoff_result.get(
			"reason", "handoff_rejected"
		)))
		return false
	var defer_check := can_defer_interaction_start_for_player(player)
	if bool(defer_check.get("deferred", false)):
		var accepted_npc_id := active_npc_id
		state = STATE_IDLE
		_clear_participants()
		stage_pending_participants(npc, player)
		var simulator := get_node_or_null("/root/NpcWorldSimulation")
		if simulator != null and simulator.has_method("resume_live_activity") and not accepted_npc_id.is_empty():
			simulator.call("resume_live_activity", StringName(accepted_npc_id), npc)
		return true
	var start_result := start_interaction(npc, player, active_action_session_id)
	return bool(start_result.get("accepted", false))


func decline_invitation(npc: Node2D, player: Node2D, _prompt_id: StringName = &"") -> void:
	if state != STATE_INVITING:
		return
	if npc != active_npc or player != active_player:
		return
	_close_active_invitation_dialogue("invitation_declined")

	if not _terminal_session_is_current(active_action_session_id):
		_log_local_transition("inviting", "declined", false, "stale_terminal_session")
		return
	if not _finish_scheduled_activity_to_saved_origin(active_action_session_id):
		return
	skipped_day = _get_current_day()
	state = STATE_DECLINED
	invitation_declined.emit(npc, player)
	_on_interaction_declined(npc, player)
	_mark_attempt_consumed()
	_clear_participants()


func start_interaction(
	npc: Node2D,
	player: Node2D,
	expected_session_id: String = ""
) -> Dictionary:
	var validation_reason := _validate_interaction_start(npc, player, expected_session_id)
	if not validation_reason.is_empty():
		_log_local_transition(
			_get_persistent_interaction_phase(), "running", false, validation_reason
		)
		return {"accepted": false, "reason": validation_reason}
	if (
		state == STATE_RUNNING
		and active_action_session_id == expected_session_id
		and npc == active_npc
		and player == active_player
	):
		return {"accepted": true, "reason": "already_running"}

	active_npc_id = _get_npc_id(npc)
	active_action_session_id = expected_session_id
	var prepare_result := _prepare_destination_interaction(npc, player, expected_session_id)
	if not bool(prepare_result.get("accepted", true)):
		var prepare_reason := String(prepare_result.get(
			"reason", "destination_prepare_rejected"
		))
		_log_local_transition(
			_get_persistent_interaction_phase(), "running", false, prepare_reason
		)
		return {"accepted": false, "reason": prepare_reason}

	var previous_phase := _get_persistent_interaction_phase()
	var transition_result := _transition_activity({
		"expected_interaction_phases": ["handoff", "accepted", "running"],
		"expected_lesson_phases": ["handoff", "accepted", "running"],
		"interaction_phase": "running",
		"lesson_phase": "running",
		"last_total_hours": _get_current_total_hours(),
	})
	if not bool(transition_result.get("accepted", false)):
		_abort_prepared_destination_interaction(&"persistent_running_transition_rejected")
		var transition_reason := String(transition_result.get("reason", "running_transition_rejected"))
		_log_local_transition(previous_phase, "running", false, transition_reason)
		return {"accepted": false, "reason": transition_reason}

	active_npc = npc
	active_player = player
	state = STATE_RUNNING
	reward_applied = false
	last_interaction_result = {}
	_place_participants()
	var begin_result := _begin_destination_interaction(npc, player, expected_session_id)
	if not bool(begin_result.get("accepted", true)):
		var begin_reason := String(begin_result.get("reason", "destination_begin_rejected"))
		cancel_interaction(StringName(begin_reason), expected_session_id)
		return {"accepted": false, "reason": begin_reason}

	_on_destination_state_changed()
	interaction_started.emit(npc, player)
	_on_interaction_started(npc, player)
	_log_local_transition(previous_phase, "running", true, "local_start_accepted")
	return {"accepted": true, "reason": "started"}


func complete_interaction(expected_session_id: String = "") -> bool:
	var expected_session := (
		expected_session_id if not expected_session_id.is_empty() else active_action_session_id
	)
	if state != STATE_RUNNING or not _terminal_session_is_current(expected_session):
		_log_local_transition(String(state), "completed", false, "stale_or_inactive_completion")
		return false

	var completed_npc := active_npc
	var completed_player := active_player
	var destination_result := _finish_destination_interaction(_get_completion_action_reason())
	_finalize_destination_result(completed_npc, completed_player, destination_result)
	if not _finish_local_interaction_activity(expected_session, true):
		return false
	_apply_reward_once()
	completed_day = _get_current_day()
	state = STATE_COMPLETED
	_unlock_participants()
	_mark_attempt_consumed()
	_on_destination_state_changed()
	interaction_completed.emit(completed_npc, completed_player, last_interaction_result.duplicate(true))
	_on_interaction_completed(completed_npc, completed_player, last_interaction_result)
	_clear_participants()
	return true


func cancel_interaction(reason: StringName, expected_session_id: String = "") -> bool:
	if state in [STATE_IDLE, STATE_COMPLETED, STATE_DECLINED, STATE_CANCELLED, STATE_FAILED]:
		return false
	var expected_session := (
		expected_session_id if not expected_session_id.is_empty() else active_action_session_id
	)
	if not _terminal_session_is_current(expected_session):
		_log_local_transition(String(state), "cancelled", false, "stale_terminal_session")
		return false
	_close_active_invitation_dialogue("interaction_cancelled_%s" % String(reason))
	_cancel_destination_interaction(reason)
	var interaction_was_running := state == STATE_RUNNING
	var activity_finished := (
		_finish_local_interaction_activity(expected_session, false)
		if interaction_was_running
		else _finish_scheduled_activity_to_saved_origin(expected_session)
	)
	if not activity_finished:
		return false
	state = STATE_CANCELLED
	_unlock_participants()
	interaction_cancelled.emit(reason)
	_on_interaction_cancelled(reason)
	_on_destination_state_changed()
	_clear_participants()
	return true


func is_interaction_active_for(npc: Node2D, player: Node2D) -> bool:
	return state == STATE_RUNNING and npc == active_npc and player == active_player


func is_accepted_interaction_pending_for(npc: Node2D, player: Node2D) -> bool:
	if state != STATE_IDLE:
		return false
	if npc == null or player == null or not is_instance_valid(npc) or not is_instance_valid(player):
		return false
	var npc_id := _get_npc_id(npc)
	if npc_id.is_empty():
		return false
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("get_record_snapshot"):
		return false
	var record: Dictionary = locations.call("get_record_snapshot", npc_id)
	var activity = record.get("activity", {})
	if not (activity is Dictionary) or activity.is_empty():
		return false
	if String(activity.get("spot_id", "")) != String(spot_id):
		return false
	if _get_activity_phase(activity) not in ["handoff", "accepted", "running"]:
		return false
	var activity_session_id := NpcActionSession._descriptor_session_id(activity)
	var machine := npc.get_node_or_null("NpcStateMachine")
	if machine != null and machine.has_method("get_active_action_session_id"):
		var live_session_id := String(machine.call("get_active_action_session_id")).strip_edges()
		if not live_session_id.is_empty() and live_session_id != activity_session_id:
			return false
	return true


func can_defer_interaction_start_for_player(player: Node2D) -> Dictionary:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return {"deferred": false, "reason": ""}
	if not _requires_player_ready_before_start():
		return {"deferred": false, "reason": ""}
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow != null and gameplay_flow.has_method("get_player_claim_readiness"):
		var readiness: Dictionary = gameplay_flow.call("get_player_claim_readiness", player, &"ui_only")
		if not bool(readiness.get("ready", false)) and bool(readiness.get("transient", false)):
			return {"deferred": true, "reason": String(readiness.get("reason", ""))}
		return {"deferred": false, "reason": ""}
	if not player.has_method("can_accept_player_control_claim"):
		return {"deferred": false, "reason": ""}
	var eligibility = player.call("can_accept_player_control_claim", &"ui_only")
	if eligibility is Dictionary and not bool(eligibility.get("accepted", false)):
		var reason := String(eligibility.get("reason", ""))
		if reason in ["player_not_grounded", "scene_transition_in_progress"]:
			return {"deferred": true, "reason": reason}
	return {"deferred": false, "reason": ""}


func stage_pending_participants(npc: Node2D, player: Node2D) -> void:
	var npc_position := _get_marker_position(npc_marker_path, global_position + Vector2(-28.0, 0.0))
	var player_position := _get_marker_position(player_marker_path, global_position + Vector2(28.0, 0.0))

	if npc != null and is_instance_valid(npc):
		if (
			absf(npc.global_position.x - npc_position.x) > 4.0
			or absf(npc.global_position.y - npc_position.y) > 24.0
		):
			npc.global_position = npc_position
		var npc_body := npc as CharacterBody2D
		if npc_body != null:
			npc_body.velocity = Vector2.ZERO
		_face_npc_toward_x(npc, player_position.x)

	if player != null and is_instance_valid(player):
		if (
			absf(player.global_position.x - player_position.x) > 4.0
			or absf(player.global_position.y - player_position.y) > 24.0
		):
			player.global_position = player_position
			if player.has_method("reset_camera_smoothing"):
				player.call("reset_camera_smoothing")
		_stop_body(player)
		_face_player_toward_x(player, npc_position.x)

	_sync_room_visibility()


func interaction_is_done_for(_npc: Node2D, _player: Node2D) -> bool:
	var current_day := _get_current_day()
	return (
		(state == STATE_COMPLETED and completed_day == current_day)
		or (state == STATE_DECLINED and skipped_day == current_day)
	)


func get_interaction_state() -> StringName:
	return state


func get_active_interaction_session_id() -> String:
	return active_action_session_id if state == STATE_RUNNING else ""


func get_last_interaction_result() -> Dictionary:
	return last_interaction_result.duplicate(true)


func is_interaction_spot_enabled() -> bool:
	return not _is_spot_disabled()


func apply_world_spot_value(changed_spot_id: StringName, new_value: float) -> void:
	if changed_spot_id != spot_id:
		return

	availability_value = _clamp_availability_value(new_value)
	_on_destination_state_changed()


func _on_spot_ready() -> void:
	pass


func _on_spot_exit_tree() -> void:
	pass


func _requires_player_ready_before_start() -> bool:
	return false


func _prepare_destination_interaction(
	_npc: Node2D,
	_player: Node2D,
	_expected_session_id: String
) -> Dictionary:
	return {"accepted": true}


func _abort_prepared_destination_interaction(_reason: StringName) -> void:
	pass


func _begin_destination_interaction(
	_npc: Node2D,
	_player: Node2D,
	_expected_session_id: String
) -> Dictionary:
	_lock_participants()
	return {"accepted": true}


func _process_destination_interaction(_delta: float) -> void:
	pass


func _finish_destination_interaction(_reason: StringName) -> Dictionary:
	return {}


func _finalize_destination_result(
	_npc: Node2D,
	_player: Node2D,
	destination_result: Dictionary
) -> void:
	last_interaction_result = {
		"interaction_id": String(_get_resolved_interaction_id()),
		"spot_id": String(spot_id),
		"completed_day": _get_current_day(),
		"completed_total_hours": _get_current_total_hours(),
	}
	if not destination_result.is_empty():
		last_interaction_result["result"] = destination_result.duplicate(true)


func _cancel_destination_interaction(_reason: StringName) -> void:
	pass


func _shutdown_destination_interaction_local(_reason: StringName) -> void:
	pass


func _on_destination_state_changed() -> void:
	pass


func _on_participants_cleared() -> void:
	pass


func _on_invitation_started(_npc: Node2D, _player: Node2D) -> void:
	pass


func _on_interaction_started(_npc: Node2D, _player: Node2D) -> void:
	pass


func _on_interaction_completed(
	_npc: Node2D,
	_player: Node2D,
	_result: Dictionary
) -> void:
	pass


func _on_interaction_declined(_npc: Node2D, _player: Node2D) -> void:
	pass


func _on_interaction_cancelled(_reason: StringName) -> void:
	pass


func _get_reward_source_tag() -> String:
	return "cross_scene_interaction"


func _get_completion_action_reason() -> StringName:
	return &"cross_scene_interaction_completed"


func _get_cancel_action_reason() -> StringName:
	return &"cross_scene_interaction_cancelled"


func _get_log_scope_label() -> String:
	return "Cross-scene local"


func _get_breadcrumb_prefix() -> String:
	return "cross_scene_interaction"


func _place_participants() -> void:
	var npc_position := _get_marker_position(npc_marker_path, global_position + Vector2(-28.0, 0.0))
	var player_position := _get_marker_position(player_marker_path, global_position + Vector2(28.0, 0.0))

	if active_npc != null and is_instance_valid(active_npc):
		# Interaction staging is temporary. The location setter also changes the NPC's
		# persistent home position, so it must remain reserved for restoration.
		active_npc.global_position = npc_position
		var npc_body := active_npc as CharacterBody2D
		if npc_body != null:
			npc_body.velocity = Vector2.ZERO
		_face_npc_toward_x(active_npc, player_position.x)

	if active_player != null and is_instance_valid(active_player):
		active_player.global_position = player_position
		_stop_body(active_player)
		_face_player_toward_x(active_player, npc_position.x)
		if active_player.has_method("reset_camera_smoothing"):
			active_player.call("reset_camera_smoothing")

	_sync_room_visibility()


func _face_npc_toward_x(npc: Node2D, target_x: float) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	var dx := target_x - npc.global_position.x
	if is_zero_approx(dx):
		return
	var machine := npc.get_node_or_null("NpcStateMachine")
	if machine != null and machine.has_method("face_x_direction"):
		machine.call("face_x_direction", dx)
	elif npc.has_method("face_x_direction"):
		npc.call("face_x_direction", dx)


func _face_player_toward_x(player: Node2D, target_x: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var dx := target_x - player.global_position.x
	if is_zero_approx(dx):
		return
	if player.has_method("apply_facing_left"):
		player.call("apply_facing_left", dx < 0.0)


func _get_player_arrival_spawn_id() -> StringName:
	var marker := get_node_or_null(player_marker_path)
	if marker == null:
		return &""
	if marker.has_method("get_spawn_id"):
		return StringName(String(marker.call("get_spawn_id")))
	for property in marker.get_property_list():
		if String(property.get("name", "")) == "spawn_id":
			return StringName(String(marker.get(&"spawn_id")))
	return &""


func _has_pending_accepted_record_for_spot() -> bool:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("get_records_snapshot"):
		return false
	var records: Dictionary = locations.call("get_records_snapshot")
	for record_value in records.values():
		if not (record_value is Dictionary):
			continue
		var activity = (record_value as Dictionary).get("activity", {})
		if not (activity is Dictionary) or activity.is_empty():
			continue
		if String(activity.get("spot_id", "")) != String(spot_id):
			continue
		if _get_activity_phase(activity) in ["handoff", "accepted", "running"]:
			return true
	return false


func _sync_arrival_presentation_if_needed() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		return
	var arrival_spawn_id := _get_player_arrival_spawn_id()
	var arrived_for_interaction := (
		arrival_spawn_id != &""
		and StringName(player.get_meta(&"arrival_spawn_id", &"")) == arrival_spawn_id
	)
	var has_pending_interaction := arrived_for_interaction or _has_pending_accepted_record_for_spot()
	if not has_pending_interaction:
		return
	var npc_position := _get_marker_position(npc_marker_path, global_position + Vector2(-28.0, 0.0))
	var player_position := _get_marker_position(player_marker_path, global_position + Vector2(28.0, 0.0))
	if not arrived_for_interaction:
		player.global_position = player_position
		_stop_body(player)
	_face_player_toward_x(player, npc_position.x)
	if player.has_method("reset_camera_smoothing"):
		player.call("reset_camera_smoothing")
	_sync_room_visibility()


func _sync_room_visibility() -> void:
	if arrival_room_visibility_animation == &"":
		return
	var scene_host := get_parent()
	if scene_host == null:
		scene_host = get_tree().current_scene
	if scene_host == null:
		return
	var room_animation := scene_host.get_node_or_null("RoomVisibilityAnimation") as AnimationPlayer
	if room_animation != null and room_animation.has_animation(arrival_room_visibility_animation):
		room_animation.play(arrival_room_visibility_animation)
		room_animation.advance(0.0)
	var room_blackouts := scene_host.get_node_or_null("RoomBlackouts")
	if room_blackouts != null and room_blackouts.has_method("_sync_lit_room_uniforms"):
		room_blackouts.call("_sync_lit_room_uniforms", true)


func _lock_participants() -> void:
	player_action_mode = &""
	if active_player != null and is_instance_valid(active_player):
		if lock_player_during_interaction and active_player.has_method("begin_movement_lock"):
			active_player.call("begin_movement_lock", self, player_action_id)
			player_action_mode = &"movement_lock"
		elif active_player.has_method("begin_spot_action"):
			active_player.call("begin_spot_action", self, player_action_id)
			player_action_mode = &"spot_action"


func _unlock_participants() -> void:
	if active_player != null and is_instance_valid(active_player):
		if player_action_mode == &"movement_lock" and active_player.has_method("end_movement_lock"):
			active_player.call("end_movement_lock", self, player_action_id, state == STATE_COMPLETED)
		elif player_action_mode == &"spot_action" and active_player.has_method("end_spot_action"):
			active_player.call("end_spot_action", self, player_action_id, state == STATE_COMPLETED)
	player_action_mode = &""


func _hold_participants() -> void:
	if active_npc != null and is_instance_valid(active_npc):
		_stop_body(active_npc)
	if lock_player_during_interaction and active_player != null and is_instance_valid(active_player):
		_stop_body(active_player)


func _stop_body(body: Node) -> void:
	var character := body as CharacterBody2D
	if character != null:
		character.velocity.x = 0.0


func _apply_reward_once() -> void:
	if reward_applied:
		return
	reward_applied = true

	if active_player != null and is_instance_valid(active_player) and player_reward_meta != &"":
		var key := String(player_reward_meta)
		var previous_value := 0.0
		if active_player.has_meta(key):
			previous_value = float(active_player.get_meta(key))
		active_player.set_meta(key, previous_value + player_reward_amount)

	if active_npc != null and is_instance_valid(active_npc) and not npc_reward_delta.is_empty():
		if active_npc.has_method("apply_social_event"):
			active_npc.call("apply_social_event", npc_reward_delta, active_player, false)
		else:
			var machine := active_npc.get_node_or_null("NpcStateMachine")
			if machine != null and machine.has_method("apply_social_event"):
				machine.call(
					"apply_social_event",
					npc_reward_delta,
					active_player,
					false,
					npc_reward_event_reason,
					{"source": _get_reward_source_tag()}
				)


func _mark_attempt_consumed() -> void:
	if not mark_spot_unavailable_after_attempt:
		return

	_set_availability_value(_get_spot_done_threshold())


func _set_availability_value(new_value: float) -> void:
	var clamped_value := _clamp_availability_value(new_value)
	availability_value = clamped_value
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if world_definition != null and simulator != null and simulator.has_method("set_spot_value"):
		simulator.call("set_spot_value", spot_id, clamped_value, false)
		return

	_on_destination_state_changed()


func _finish_local_interaction_activity(
	expected_session_id: String,
	completed: bool
) -> bool:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("finish_scheduled_activity"):
		return false
	if active_npc_id.is_empty() or expected_session_id.is_empty():
		return false

	var finish_scene_path := _get_current_scene_path()
	var finish_position := (
		active_npc.global_position
		if active_npc != null and is_instance_valid(active_npc)
		else global_position
	)
	var finished := bool(locations.call(
		"finish_scheduled_activity",
		active_npc_id,
		finish_scene_path,
		finish_position,
		expected_session_id
	))
	if not finished:
		return false
	_reconcile_finished_local_action(expected_session_id, completed)
	return true


func _reconcile_finished_local_action(expected_session_id: String, completed: bool) -> void:
	if active_npc == null or not is_instance_valid(active_npc):
		return
	var machine := active_npc.get_node_or_null("NpcStateMachine")
	if (
		machine == null
		or not machine.has_method("get_active_action_session_id")
		or String(machine.call("get_active_action_session_id")) != expected_session_id
	):
		return

	var terminal_accepted := false
	if completed and machine.has_method("complete_active_action"):
		terminal_accepted = bool(machine.call(
			"complete_active_action", expected_session_id, String(_get_completion_action_reason())
		))
	elif not completed and machine.has_method("cancel_active_action"):
		terminal_accepted = bool(machine.call(
			"cancel_active_action", expected_session_id, String(_get_cancel_action_reason())
		))
	if terminal_accepted and machine.has_method("clear_terminal_action"):
		machine.call("clear_terminal_action", expected_session_id)


func _finish_scheduled_activity_to_saved_origin(expected_session_id: String) -> bool:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("finish_scheduled_activity"):
		return false
	if active_npc_id.is_empty() or expected_session_id.is_empty():
		return false
	var return_scene_path := _get_current_scene_path()
	var return_position := (
		active_npc.global_position
		if active_npc != null and is_instance_valid(active_npc)
		else global_position
	)
	if locations.has_method("get_record_snapshot"):
		var record: Dictionary = locations.call("get_record_snapshot", active_npc_id)
		var activity = record.get("activity", {})
		if activity is Dictionary:
			return_scene_path = String(activity.get("return_scene_path", return_scene_path))
			var saved_return_position = activity.get("return_position", return_position)
			if saved_return_position is Vector2:
				return_position = saved_return_position
	return bool(locations.call(
		"finish_scheduled_activity",
		active_npc_id,
		return_scene_path,
		return_position,
		expected_session_id
	))


func _register_live_spot() -> void:
	if _is_spot_disabled():
		_breadcrumb("%s:register_disabled" % _get_breadcrumb_prefix(), String(spot_id))
		return
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator != null and simulator.has_method("register_live_spot"):
		simulator.call("register_live_spot", spot_id, self)


func _unregister_live_spot() -> void:
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator != null and simulator.has_method("unregister_live_spot"):
		simulator.call("unregister_live_spot", spot_id, self)


func _get_marker_position(marker_path: NodePath, fallback: Vector2) -> Vector2:
	var marker := get_node_or_null(marker_path) as Node2D
	if marker == null:
		return fallback

	return marker.global_position


func _participants_valid() -> bool:
	return (
		active_npc != null
		and is_instance_valid(active_npc)
		and active_player != null
		and is_instance_valid(active_player)
	)


func _validate_interaction_start(
	npc: Node2D,
	player: Node2D,
	expected_session_id: String
) -> String:
	if _is_spot_disabled():
		return "interaction_disabled"
	if expected_session_id.strip_edges().is_empty():
		return "expected_session_missing"
	if npc == null or player == null or not is_instance_valid(npc) or not is_instance_valid(player):
		return "invalid_participant"
	if not npc.is_inside_tree() or not player.is_inside_tree() or not is_inside_tree():
		return "participant_not_in_tree"
	if state == STATE_RUNNING and active_action_session_id != expected_session_id:
		return "interaction_spot_owned_by_other_session"
	var npc_id := _get_npc_id(npc)
	if npc_id.is_empty():
		return "npc_id_missing"
	var machine := npc.get_node_or_null("NpcStateMachine")
	if machine == null or not machine.has_method("get_active_action_session_id"):
		return "npc_action_machine_missing"
	if String(machine.call("get_active_action_session_id")) != expected_session_id:
		return "npc_active_session_mismatch"
	if machine.has_method("get_active_action_descriptor"):
		var active_descriptor: Dictionary = machine.call("get_active_action_descriptor")
		if String(active_descriptor.get("action_kind", "")) != "InvitePlayer":
			return "npc_action_kind_mismatch"

	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("get_record_snapshot"):
		return "npc_locations_missing"
	var record: Dictionary = locations.call("get_record_snapshot", npc_id)
	var activity = record.get("activity", {})
	if not (activity is Dictionary) or activity.is_empty():
		return "scheduled_activity_missing"
	if NpcActionSession._descriptor_session_id(activity) != expected_session_id:
		return "persistent_activity_session_mismatch"
	var phase := _get_activity_phase(activity, "inviting")
	var action = record.get("action", {})
	if action is Dictionary and not action.is_empty():
		if NpcActionSession._descriptor_session_id(action) != expected_session_id:
			return "persistent_action_session_mismatch"
		var metadata = action.get("metadata", {})
		if metadata is Dictionary:
			if metadata.has("interaction_phase"):
				if String(metadata.get("interaction_phase", "")) != phase:
					return "interaction_phase_metadata_mismatch"
			elif metadata.has("lesson_phase"):
				if String(metadata.get("lesson_phase", "")) != phase:
					return "interaction_phase_metadata_mismatch"
	if phase not in ["handoff", "accepted", "running"]:
		return "interaction_phase_not_startable"
	if not _interaction_schedule_is_active():
		return "interaction_schedule_inactive"
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator == null or not simulator.has_method("session_owns_spot"):
		return "reservation_service_missing"
	if not bool(simulator.call(
		"session_owns_spot",
		StringName(npc_id),
		expected_session_id,
		spot_id,
		StringName(String(activity.get("reservation_purpose", "activity")))
	)):
		return "interaction_reservation_missing"
	return ""


func _validate_invitation_start(npc: Node2D, player: Node2D) -> String:
	if _is_spot_disabled():
		return "interaction_disabled"
	if npc == null or player == null or not is_instance_valid(npc) or not is_instance_valid(player):
		return "invalid_participant"
	if state == STATE_INVITING:
		return "" if npc == active_npc and player == active_player else "invitation_owned_by_other_participants"
	if state == STATE_RUNNING:
		return "interaction_already_running"
	if is_accepted_interaction_pending_for(npc, player):
		return "interaction_already_accepted"
	if _attempt_already_used_today():
		return "interaction_attempt_already_used"
	if not _world_spot_is_available():
		return "interaction_spot_unavailable"
	if not npc.is_inside_tree() or not player.is_inside_tree() or not is_inside_tree():
		return "participant_not_in_tree"
	return ""


func _terminal_session_is_current(expected_session_id: String) -> bool:
	return not active_action_session_id.is_empty() and _session_is_current(expected_session_id)


func _get_persistent_interaction_phase() -> String:
	if active_npc_id.is_empty():
		return ""
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("get_record_snapshot"):
		return ""
	var record: Dictionary = locations.call("get_record_snapshot", active_npc_id)
	var activity = record.get("activity", {})
	return _get_activity_phase(activity, "") if activity is Dictionary else ""


func _log_invitation_dialogue_rejection(reason: String) -> void:
	_log_local_transition(String(state), "inviting", false, reason)


func _log_local_transition(
	old_phase: String,
	new_phase: String,
	accepted: bool,
	reason: String
) -> void:
	_log_interaction_event(
		_get_log_scope_label(),
		_get_current_scene_path(),
		old_phase,
		new_phase,
		accepted,
		reason
	)


func _clear_participants() -> void:
	active_npc = null
	active_player = null
	_on_participants_cleared()


func _world_spot_is_available() -> bool:
	_refresh_availability_value()
	return availability_value > _get_spot_done_threshold()


func _refresh_availability_value() -> void:
	availability_value = _get_availability_default()
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if world_definition != null and simulator != null and simulator.has_method("get_spot_value"):
		availability_value = float(simulator.call(
			"get_spot_value",
			spot_id,
			_get_availability_default()
		))
	availability_value = _clamp_availability_value(availability_value)


func _get_availability_default() -> float:
	if world_definition == null:
		return 100.0

	return world_definition.spot_value_initial


func _get_spot_done_threshold() -> float:
	if world_definition == null:
		return 0.0

	return world_definition.spot_value_done_threshold


func _clamp_availability_value(value: float) -> float:
	if world_definition == null:
		return clampf(value, 0.0, 100.0)

	return clampf(
		value,
		minf(world_definition.spot_value_minimum, world_definition.spot_value_maximum),
		maxf(world_definition.spot_value_minimum, world_definition.spot_value_maximum)
	)


func _interaction_attempt_is_unavailable() -> bool:
	return availability_value <= _get_spot_done_threshold()


func _get_real_seconds_per_day() -> float:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		return 0.0

	var value = world_time.get("real_seconds_per_day")
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return maxf(float(value), 0.0)

	return 0.0


func _interaction_schedule_is_active() -> bool:
	if not _schedule_controls_interaction():
		return true

	return world_definition.is_active_at(_get_current_time_of_day_hours())


func _schedule_controls_interaction() -> bool:
	return (
		world_definition != null
		and not world_definition.active_time_windows.is_empty()
		and get_node_or_null("/root/WorldTime") != null
	)


func _get_current_time_of_day_hours() -> float:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("get_snapshot"):
		var snapshot: Dictionary = world_time.call("get_snapshot")
		return float(snapshot.get("time_of_day_hours", snapshot.get("hour", 0.0)))

	return 0.0


func _is_spot_disabled() -> bool:
	if not interaction_enabled:
		return true
	return _is_debug_disabled_for_spot()


func _breadcrumb(source: String, detail: String = "") -> void:
	CrashBreadcrumbs.mark(source, detail)
