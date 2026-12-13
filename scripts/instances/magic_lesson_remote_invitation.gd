class_name MagicLessonRemoteInvitation extends MagicLessonInvitationBase

const STATE_ACCEPTED := &"accepted"
const STATE_HANDOFF := &"handoff"

var lesson_scene_path: String = ""
var lesson_position: Vector2 = Vector2.ZERO
var mom_lesson_position: Vector2 = Vector2.ZERO
var has_mom_lesson_position: bool = false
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
		lesson_id = definition.spot_id
		lesson_scene_path = definition.scene_path
		lesson_position = definition.position
		var target_position = activity.get("target_position", definition.position)
		if target_position is Vector2:
			global_position = target_position
	if activity.has("lesson_scene_path"):
		lesson_scene_path = String(activity.get("lesson_scene_path", lesson_scene_path))
	var activity_position = activity.get("lesson_position", lesson_position)
	if activity_position is Vector2:
		lesson_position = activity_position
	var next_config_key := _get_scene_spot_config_key()
	if next_config_key != _scene_spot_config_key:
		_scene_spot_config_key = next_config_key
		_scene_spot_config_loaded = false
		_cached_scene_spot_enabled = true
	_apply_scene_spot_config()


func can_start_lesson(mom: Node2D, player: Node2D) -> bool:
	if _magic_lesson_disabled():
		return false
	if mom == null or player == null:
		return false
	if not is_instance_valid(mom) or not is_instance_valid(player):
		return false
	if state == STATE_INVITING:
		return mom == active_mom and player == active_player
	if state in [STATE_ACCEPTED, STATE_HANDOFF]:
		return false
	if _attempt_already_used_today():
		return false
	if not _world_spot_is_available():
		return false

	return mom.is_inside_tree() and player.is_inside_tree() and is_inside_tree()


func begin_invitation(mom: Node2D, player: Node2D) -> bool:
	if not can_start_lesson(mom, player):
		return false
	if state == STATE_INVITING and mom == active_mom and player == active_player:
		return true

	var machine := mom.get_node_or_null("NpcStateMachine")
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

	active_mom = mom
	active_player = player
	active_mom_id = _get_npc_id(mom)
	invitation_scene_path = _get_current_scene_path()
	invitation_position = mom.global_position
	state = STATE_INVITING

	if not _begin_invitation_modal_dialogue(mom, player):
		_clear_participants()
		state = STATE_IDLE
		return false

	lesson_invitation_started.emit(mom, player)
	return true


func accept_lesson(mom: Node2D, player: Node2D, _prompt_id: StringName = &"") -> bool:
	if state != STATE_INVITING:
		return false
	if mom != active_mom or player != active_player:
		return false
	_close_active_invitation_dialogue("invitation_accepted")
	var validation_reason := _validate_handoff(mom, player)
	if not validation_reason.is_empty():
		_fail_handoff(StringName(validation_reason))
		return false

	var handoff_mom_position := (
		mom_lesson_position if has_mom_lesson_position else lesson_position
	)
	var transition_result := _transition_activity({
		"expected_lesson_phases": ["inviting"],
		"lesson_phase": "handoff",
		"target_scene_path": lesson_scene_path,
		"target_position": handoff_mom_position,
		"lesson_scene_path": lesson_scene_path,
		"lesson_position": handoff_mom_position,
		"last_total_hours": _get_current_total_hours(),
		"relocate_npc": true,
	})
	if not bool(transition_result.get("accepted", false)):
		_fail_handoff(StringName(String(transition_result.get("reason", "activity_transfer_failed"))))
		return false
	state = STATE_HANDOFF
	_log_transition("inviting", "handoff", true, "activity_transferred")
	if not _move_player_to_lesson_scene(player):
		_fail_handoff(&"player_travel_failed")
		return false
	return true


func decline_lesson(mom: Node2D, player: Node2D, _prompt_id: StringName = &"") -> void:
	if state != STATE_INVITING:
		return
	if mom != active_mom or player != active_player:
		return
	_close_active_invitation_dialogue("invitation_declined")

	if not _persistent_session_is_current():
		_log_transition("inviting", "declined", false, "stale_terminal_session")
		return
	if not _finish_scheduled_activity(active_action_session_id):
		return
	skipped_day = _get_current_day()
	state = STATE_DECLINED
	lesson_declined.emit(mom, player)
	_mark_attempt_consumed()
	_clear_participants()
	call_deferred("queue_free")


func cancel_lesson(reason: StringName, _expected_session_id: String = "") -> bool:
	if state in [STATE_IDLE, STATE_DECLINED, STATE_CANCELLED, STATE_FAILED]:
		return false
	_close_active_invitation_dialogue("lesson_cancelled_%s" % String(reason))
	if not _persistent_session_is_current():
		_log_transition(String(state), "cancelled", false, "stale_terminal_session")
		return false
	if not _finish_scheduled_activity(active_action_session_id):
		return false
	state = STATE_CANCELLED
	lesson_cancelled.emit(reason)
	_clear_participants()
	call_deferred("queue_free")
	return true


func is_lesson_handoff_for(mom: Node2D, player: Node2D) -> bool:
	return state == STATE_HANDOFF and mom == active_mom and player == active_player


func is_lesson_spot_enabled() -> bool:
	return not _magic_lesson_disabled()


func _move_player_to_lesson_scene(player: Node2D) -> bool:
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime != null and runtime.has_method("capture_player"):
		runtime.call("capture_player", player, player_arrival_spawn_id, lesson_scene_path)

	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("change_scene"):
		return bool(scene_loader.call("change_scene", lesson_scene_path))

	return get_tree().change_scene_to_file(lesson_scene_path) == OK


func _finish_scheduled_activity(expected_session_id: String) -> bool:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("finish_scheduled_activity"):
		return false
	if active_mom_id.is_empty() or expected_session_id.is_empty():
		return false
	return bool(locations.call(
		"finish_scheduled_activity",
		active_mom_id,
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


func _validate_handoff(mom: Node2D, player: Node2D) -> String:
	if state != STATE_INVITING:
		return "invitation_not_pending"
	if mom == null or player == null or not is_instance_valid(mom) or not is_instance_valid(player):
		return "invalid_participant"
	if active_action_session_id.is_empty() or active_mom_id.is_empty():
		return "lesson_session_missing"
	if lesson_scene_path.is_empty() or not ResourceLoader.exists(lesson_scene_path, "PackedScene"):
		return "lesson_scene_unavailable"
	var machine := mom.get_node_or_null("NpcStateMachine")
	if (
		machine == null
		or not machine.has_method("get_active_action_session_id")
		or String(machine.call("get_active_action_session_id")) != active_action_session_id
	):
		return "active_session_mismatch"
	if not _persistent_session_is_current():
		return "persistent_session_mismatch"
	var locations := get_node_or_null("/root/NpcLocations")
	var record: Dictionary = locations.call("get_record_snapshot", active_mom_id)
	var activity: Dictionary = record.get("activity", {})
	if String(activity.get("lesson_phase", "inviting")) != "inviting":
		return "lesson_phase_not_inviting"
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator == null or not simulator.has_method("session_owns_spot"):
		return "reservation_service_missing"
	if not bool(simulator.call(
		"session_owns_spot",
		StringName(active_mom_id),
		active_action_session_id,
		spot_id,
		StringName(String(activity.get("reservation_purpose", "activity")))
	)):
		return "lesson_reservation_missing"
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
		lesson_cancelled.emit(reason)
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
	_log_magic_lesson_event(
		"Magic lesson remote",
		lesson_scene_path,
		old_phase,
		new_phase,
		accepted,
		reason
	)


func _clear_participants() -> void:
	active_mom = null
	active_player = null


func _magic_lesson_disabled() -> bool:
	if not _scene_spot_enabled():
		return true
	return (
		DebugToolsConfig.TROUBLESHOOTING_MODE
		and DebugToolsConfig.DEBUG_DISABLE_MAGIC_LESSON_ACTIVITY
	)


func _scene_spot_enabled() -> bool:
	_ensure_scene_spot_config_loaded()
	return _cached_scene_spot_enabled


func _node_matches_lesson_spot(node: Node) -> bool:
	if node == null:
		return false
	var value = _get_property_if_present(node, &"spot_id")
	if value == null:
		return false

	return String(value) == String(spot_id)


func _apply_scene_spot_config() -> void:
	_ensure_scene_spot_config_loaded()


func _ensure_scene_spot_config_loaded() -> void:
	if _scene_spot_config_loaded:
		return

	_scene_spot_config_loaded = true
	_cached_scene_spot_enabled = true
	invitation_dialogue_definition = null
	invitation_accept_choice_id = MagicLessonInvitationDialogue.DEFAULT_ACCEPT_CHOICE_ID
	invitation_portrait_expression = MagicLessonInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
	has_mom_lesson_position = false
	mom_lesson_position = lesson_position
	player_arrival_spawn_id = &""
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

	var spot := _find_scene_lesson_spot(root)
	if spot != null:
		var enabled = _get_property_if_present(spot, &"lesson_enabled")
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
		var mom_marker_path_value = _get_property_if_present(spot, &"mom_marker_path")
		var mom_marker_path := (
			mom_marker_path_value as NodePath
			if mom_marker_path_value is NodePath
			else NodePath("MomLessonPosition")
		)
		var mom_marker := spot.get_node_or_null(mom_marker_path) as Node2D
		if mom_marker != null:
			mom_lesson_position = _get_node_position_in_scene(root, mom_marker)
			has_mom_lesson_position = true
		var player_marker_path_value = _get_property_if_present(spot, &"player_marker_path")
		var player_marker_path := (
			player_marker_path_value as NodePath
			if player_marker_path_value is NodePath
			else NodePath("PlayerLessonPosition")
		)
		var player_marker := spot.get_node_or_null(player_marker_path)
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
	if not lesson_scene_path.is_empty():
		return lesson_scene_path
	if world_definition != null:
		return world_definition.scene_path

	return ""


func _get_scene_spot_config_key() -> String:
	return "%s|%s" % [_get_scene_spot_config_scene_path(), String(spot_id)]


func _find_scene_lesson_spot(node: Node) -> Node:
	if _node_matches_lesson_spot(node):
		return node

	for child in node.get_children():
		var found := _find_scene_lesson_spot(child)
		if found != null:
			return found

	return null


func _get_property_if_present(object: Object, property_name: StringName):
	for property in object.get_property_list():
		if String(property.get("name", "")) == String(property_name):
			return object.get(property_name)

	return null
