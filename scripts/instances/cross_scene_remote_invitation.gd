class_name CrossSceneRemoteInvitation
extends CrossSceneInvitationBase

const STATE_ACCEPTED := &"accepted"
const STATE_HANDOFF := &"handoff"

var destination_scene_path: String = ""
var destination_position: Vector2 = Vector2.ZERO
var npc_destination_position: Vector2 = Vector2.ZERO
var has_npc_destination_position: bool = false
var player_arrival_spawn_id: StringName = &""

var _scene_spot_config_loaded: bool = false
var _scene_spot_config_key: String = ""
var _cached_scene_spot_enabled: bool = true
var _scene_spot_config_load_count: int = 0
var invitation_scene_path: String = ""
var invitation_position: Vector2 = Vector2.ZERO


func _init() -> void:
	spot_id = &""


func _exit_tree() -> void:
	_close_active_invitation_dialogue("remote_invitation_exit")


func configure(definition: NpcSpotDefinition, activity: Dictionary = {}) -> void:
	world_definition = definition
	active_action_session_id = String(activity.get(
		"session_id", activity.get("action_session_id", activity.get("activity_id", ""))
	))
	if definition != null:
		spot_id = definition.spot_id
		interaction_id = definition.spot_id
		destination_scene_path = definition.scene_path
		destination_position = definition.position
		var target_position = activity.get("target_position", definition.position)
		if target_position is Vector2:
			global_position = target_position
	if activity.has("destination_scene_path"):
		destination_scene_path = String(activity.get("destination_scene_path", destination_scene_path))
	elif activity.has("lesson_scene_path"):
		destination_scene_path = String(activity.get("lesson_scene_path", destination_scene_path))
	var activity_position = activity.get(
		"destination_position",
		activity.get("lesson_position", destination_position)
	)
	if activity_position is Vector2:
		destination_position = activity_position
	var next_config_key := _get_scene_spot_config_key()
	if next_config_key != _scene_spot_config_key:
		_scene_spot_config_key = next_config_key
		_scene_spot_config_loaded = false
		_cached_scene_spot_enabled = true
	_apply_scene_spot_config()


func can_start_interaction(npc: Node2D, player: Node2D) -> bool:
	if not is_interaction_spot_enabled():
		return false
	if npc == null or player == null:
		return false
	if not is_instance_valid(npc) or not is_instance_valid(player):
		return false
	if state == STATE_INVITING:
		return npc == active_npc and player == active_player
	if state in [STATE_ACCEPTED, STATE_HANDOFF]:
		return false
	if _attempt_already_used_today():
		return false
	if not _world_spot_is_available():
		return false

	return npc.is_inside_tree() and player.is_inside_tree() and is_inside_tree()


func begin_invitation(npc: Node2D, player: Node2D) -> bool:
	if not can_start_interaction(npc, player):
		return false
	if state == STATE_INVITING and npc == active_npc and player == active_player:
		return true

	var machine := npc.get_node_or_null("NpcStateMachine")
	var machine_session_id := (
		String(machine.call("get_active_action_session_id"))
		if machine != null and machine.has_method("get_active_action_session_id")
		else ""
	)
	if active_action_session_id.is_empty():
		active_action_session_id = machine_session_id
	if (
		active_action_session_id.is_empty()
		or machine_session_id != active_action_session_id
	):
		_log_transition("inviting", "inviting", false, "active_session_mismatch")
		return false

	active_npc = npc
	active_player = player
	active_npc_id = _get_npc_id(npc)
	invitation_scene_path = _get_current_scene_path()
	invitation_position = npc.global_position
	state = STATE_INVITING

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
	var validation_reason := _validate_handoff(npc, player)
	if not validation_reason.is_empty():
		_fail_handoff(StringName(validation_reason))
		return false

	var handoff_npc_position := (
		npc_destination_position if has_npc_destination_position else destination_position
	)
	var transition_result := _transition_activity({
		"expected_interaction_phases": ["inviting"],
		"expected_lesson_phases": ["inviting"],
		"interaction_phase": "handoff",
		"lesson_phase": "handoff",
		"target_scene_path": destination_scene_path,
		"target_position": handoff_npc_position,
		"destination_scene_path": destination_scene_path,
		"destination_position": handoff_npc_position,
		"lesson_scene_path": destination_scene_path,
		"lesson_position": handoff_npc_position,
		"last_total_hours": _get_current_total_hours(),
		"relocate_npc": true,
	})
	if not bool(transition_result.get("accepted", false)):
		_fail_handoff(StringName(String(transition_result.get("reason", "activity_transfer_failed"))))
		return false
	state = STATE_HANDOFF
	_log_transition("inviting", "handoff", true, "activity_transferred")
	if not _move_player_to_destination_scene(player):
		_fail_handoff(&"player_travel_failed")
		return false
	return true


func decline_invitation(npc: Node2D, player: Node2D, _prompt_id: StringName = &"") -> void:
	if state != STATE_INVITING:
		return
	if npc != active_npc or player != active_player:
		return
	_close_active_invitation_dialogue("invitation_declined")

	if not _persistent_session_is_current():
		_log_transition("inviting", "declined", false, "stale_terminal_session")
		return
	if not _finish_scheduled_activity(active_action_session_id):
		return
	skipped_day = _get_current_day()
	state = STATE_DECLINED
	invitation_declined.emit(npc, player)
	_on_invitation_declined(npc, player)
	_mark_attempt_consumed()
	_clear_participants()
	call_deferred("queue_free")


func cancel_interaction(reason: StringName, _expected_session_id: String = "") -> bool:
	if state in [STATE_IDLE, STATE_DECLINED, STATE_CANCELLED, STATE_FAILED]:
		return false
	_close_active_invitation_dialogue("interaction_cancelled_%s" % String(reason))
	if not _persistent_session_is_current():
		_log_transition(String(state), "cancelled", false, "stale_terminal_session")
		return false
	if not _finish_scheduled_activity(active_action_session_id):
		return false
	state = STATE_CANCELLED
	interaction_cancelled.emit(reason)
	_on_interaction_cancelled(reason)
	_clear_participants()
	call_deferred("queue_free")
	return true


func is_interaction_handoff_for(npc: Node2D, player: Node2D) -> bool:
	return state == STATE_HANDOFF and npc == active_npc and player == active_player


func is_interaction_spot_enabled() -> bool:
	return _scene_spot_enabled() and not _is_debug_disabled_for_spot()


func _move_player_to_destination_scene(player: Node2D) -> bool:
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime != null and runtime.has_method("capture_player"):
		runtime.call("capture_player", player, player_arrival_spawn_id, destination_scene_path)

	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("change_scene"):
		return bool(scene_loader.call("change_scene", destination_scene_path))

	return get_tree().change_scene_to_file(destination_scene_path) == OK


func _finish_scheduled_activity(expected_session_id: String) -> bool:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("finish_scheduled_activity"):
		return false
	if active_npc_id.is_empty() or expected_session_id.is_empty():
		return false
	return bool(locations.call(
		"finish_scheduled_activity",
		active_npc_id,
		invitation_scene_path,
		invitation_position,
		expected_session_id
	))


func _world_spot_is_available() -> bool:
	if world_definition == null:
		return true

	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator == null or not simulator.has_method("get_spot_value"):
		return world_definition.spot_value_initial > world_definition.spot_value_done_threshold

	return (
		float(simulator.call("get_spot_value", spot_id, world_definition.spot_value_initial))
		> world_definition.spot_value_done_threshold
	)


func _validate_handoff(npc: Node2D, player: Node2D) -> String:
	if state != STATE_INVITING:
		return "invitation_not_pending"
	if npc == null or player == null or not is_instance_valid(npc) or not is_instance_valid(player):
		return "invalid_participant"
	if active_action_session_id.is_empty() or active_npc_id.is_empty():
		return "interaction_session_missing"
	if destination_scene_path.is_empty() or not ResourceLoader.exists(destination_scene_path, "PackedScene"):
		return "destination_scene_unavailable"
	var machine := npc.get_node_or_null("NpcStateMachine")
	if (
		machine == null
		or not machine.has_method("get_active_action_session_id")
		or String(machine.call("get_active_action_session_id")) != active_action_session_id
	):
		return "active_session_mismatch"
	if not _persistent_session_is_current():
		return "persistent_session_mismatch"
	var locations := get_node_or_null("/root/NpcLocations")
	var record: Dictionary = locations.call("get_record_snapshot", active_npc_id)
	var activity: Dictionary = record.get("activity", {})
	if _get_activity_phase(activity) != "inviting":
		return "interaction_phase_not_inviting"
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator == null or not simulator.has_method("session_owns_spot"):
		return "reservation_service_missing"
	if not bool(simulator.call(
		"session_owns_spot",
		StringName(active_npc_id),
		active_action_session_id,
		spot_id,
		StringName(String(activity.get("reservation_purpose", "activity")))
	)):
		return "interaction_reservation_missing"
	return ""


func _persistent_session_is_current() -> bool:
	return not active_action_session_id.is_empty() and _session_is_current(active_action_session_id)


func _fail_handoff(reason: StringName) -> void:
	if state in [STATE_DECLINED, STATE_CANCELLED, STATE_FAILED]:
		return
	_close_active_invitation_dialogue("handoff_failed_%s" % String(reason))
	var previous_state := String(state)
	var owns_current_session := _persistent_session_is_current()
	var finished := false
	if owns_current_session:
		finished = _finish_scheduled_activity(active_action_session_id)
	state = STATE_FAILED
	if owns_current_session and finished:
		interaction_cancelled.emit(reason)
		_on_interaction_cancelled(reason)
	_log_transition(previous_state, "failed", finished, String(reason))
	_clear_participants()
	call_deferred("queue_free")


func _log_invitation_dialogue_rejection(reason: String) -> void:
	_log_transition("idle", "inviting", false, reason)


func _log_transition(
	old_phase: String,
	new_phase: String,
	accepted: bool,
	reason: String
) -> void:
	_log_interaction_event(
		_get_log_scope_label(),
		destination_scene_path,
		old_phase,
		new_phase,
		accepted,
		reason
	)


func _get_log_scope_label() -> String:
	return "Cross-scene remote"


func _clear_participants() -> void:
	active_npc = null
	active_player = null


func _scene_spot_enabled() -> bool:
	_ensure_scene_spot_config_loaded()
	return _cached_scene_spot_enabled


func _node_matches_destination_spot(node: Node) -> bool:
	if node == null:
		return false
	var value = _get_property_if_present(node, &"spot_id")
	if value == null:
		return false

	return String(value) == String(spot_id)


func _apply_scene_spot_config() -> void:
	_ensure_scene_spot_config_loaded()


func _get_default_portrait_expression() -> StringName:
	return CrossSceneInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION


func _ensure_scene_spot_config_loaded() -> void:
	if _scene_spot_config_loaded:
		return

	_scene_spot_config_loaded = true
	_cached_scene_spot_enabled = true
	invitation_dialogue_definition = null
	invitation_accept_choice_id = CrossSceneInvitationDialogue.DEFAULT_ACCEPT_CHOICE_ID
	invitation_portrait_expression = _get_default_portrait_expression()
	has_npc_destination_position = false
	npc_destination_position = destination_position
	player_arrival_spawn_id = &""

	if world_definition != null and world_definition.invitation_config != null:
		var config := world_definition.invitation_config
		_cached_scene_spot_enabled = config.enabled
		_apply_invitation_config_defaults(config, true)
		player_arrival_spawn_id = config.player_arrival_spawn_id
		if config.use_npc_arrival_position:
			npc_destination_position = config.npc_arrival_position
			has_npc_destination_position = true
		return

	var scene_path := _get_scene_spot_config_scene_path()
	if scene_path.is_empty():
		return

	_scene_spot_config_load_count += 1
	var packed_scene := load(scene_path) as PackedScene
	if packed_scene == null:
		return

	var root := packed_scene.instantiate()
	if root == null:
		return

	var spot := _find_scene_destination_spot(root)
	if spot != null:
		var enabled = _get_property_if_present(spot, &"interaction_enabled")
		if enabled == null:
			enabled = _get_property_if_present(spot, &"lesson_enabled")
		if enabled != null:
			_cached_scene_spot_enabled = bool(enabled)
		var title = _get_property_if_present(spot, &"prompt_title")
		if title != null:
			prompt_title = String(title)
		var options = _get_property_if_present(spot, &"prompt_options")
		if options is PackedStringArray:
			prompt_options = options
		var dialogue_def = _get_property_if_present(spot, &"invitation_dialogue_definition")
		if dialogue_def is DialogueDefinition:
			invitation_dialogue_definition = dialogue_def
		var accept_choice_id = _get_property_if_present(spot, &"invitation_accept_choice_id")
		if accept_choice_id != null:
			invitation_accept_choice_id = StringName(String(accept_choice_id))
		var portrait_expression = _get_property_if_present(spot, &"invitation_portrait_expression")
		if portrait_expression != null:
			invitation_portrait_expression = StringName(String(portrait_expression))
		var timeout = _get_property_if_present(spot, &"prompt_timeout_seconds")
		if timeout != null:
			prompt_timeout_seconds = float(timeout)
		var consume = _get_property_if_present(spot, &"mark_spot_unavailable_after_attempt")
		if consume != null:
			mark_spot_unavailable_after_attempt = bool(consume)

		var npc_marker_path_value = _get_property_if_present(spot, &"npc_marker_path")
		if npc_marker_path_value == null:
			npc_marker_path_value = _get_property_if_present(spot, &"mom_marker_path")
		var npc_marker_path := (
			npc_marker_path_value as NodePath
			if npc_marker_path_value is NodePath
			else NodePath("NpcPosition")
		)
		var npc_marker := spot.get_node_or_null(npc_marker_path) as Node2D
		if npc_marker == null and npc_marker_path != NodePath("MomLessonPosition"):
			npc_marker = spot.get_node_or_null(NodePath("MomLessonPosition")) as Node2D
		if npc_marker == null and npc_marker_path != NodePath("NpcPosition"):
			npc_marker = spot.get_node_or_null(NodePath("NpcPosition")) as Node2D
		if npc_marker != null:
			npc_destination_position = _get_node_position_in_scene(root, npc_marker)
			has_npc_destination_position = true

		var player_marker_path_value = _get_property_if_present(spot, &"player_marker_path")
		var player_marker_path := (
			player_marker_path_value as NodePath
			if player_marker_path_value is NodePath
			else NodePath("PlayerPosition")
		)
		var player_marker := spot.get_node_or_null(player_marker_path)
		if player_marker == null and player_marker_path != NodePath("PlayerLessonPosition"):
			player_marker = spot.get_node_or_null(NodePath("PlayerLessonPosition"))
		if player_marker == null and player_marker_path != NodePath("PlayerPosition"):
			player_marker = spot.get_node_or_null(NodePath("PlayerPosition"))
		if player_marker != null:
			if player_marker.has_method("get_spawn_id"):
				player_arrival_spawn_id = StringName(String(player_marker.call("get_spawn_id")))
			else:
				var spawn_id_value = _get_property_if_present(player_marker, &"spawn_id")
				if spawn_id_value != null:
					player_arrival_spawn_id = StringName(String(spawn_id_value))
	root.free()


func _get_node_position_in_scene(scene_root: Node, target: Node2D) -> Vector2:
	var scene_position := target.position
	var current := target.get_parent()
	while current != null and current != scene_root:
		if current is Node2D:
			scene_position = (current as Node2D).transform * scene_position
		current = current.get_parent()
	if scene_root is Node2D and target != scene_root:
		scene_position = (scene_root as Node2D).transform * scene_position
	return scene_position


func _get_scene_spot_config_scene_path() -> String:
	if not destination_scene_path.is_empty():
		return destination_scene_path
	if world_definition != null:
		return world_definition.scene_path

	return ""


func _get_scene_spot_config_key() -> String:
	var config_tag := (
		str(world_definition.invitation_config.get_instance_id())
		if world_definition != null and world_definition.invitation_config != null
		else ""
	)
	return "%s|%s|%s" % [_get_scene_spot_config_scene_path(), String(spot_id), config_tag]


func _find_scene_destination_spot(node: Node) -> Node:
	if _node_matches_destination_spot(node):
		return node

	for child in node.get_children():
		var found := _find_scene_destination_spot(child)
		if found != null:
			return found

	return null


func _get_property_if_present(object: Object, property_name: StringName):
	for property in object.get_property_list():
		if String(property.get("name", "")) == String(property_name):
			return object.get(property_name)

	return null


func _on_invitation_started(_npc: Node2D, _player: Node2D) -> void:
	pass


func _on_invitation_declined(_npc: Node2D, _player: Node2D) -> void:
	pass


func _on_interaction_cancelled(_reason: StringName) -> void:
	pass
