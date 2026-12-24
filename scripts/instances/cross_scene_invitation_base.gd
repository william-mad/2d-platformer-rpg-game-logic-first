class_name CrossSceneInvitationBase
extends Node2D

@warning_ignore("unused_signal")
signal invitation_started(npc: Node2D, player: Node2D)
@warning_ignore("unused_signal")
signal invitation_declined(npc: Node2D, player: Node2D)
@warning_ignore("unused_signal")
signal interaction_cancelled(reason: StringName)

const STATE_IDLE := &"idle"
const STATE_INVITING := &"inviting"
const STATE_DECLINED := &"declined"
const STATE_CANCELLED := &"cancelled"
const STATE_FAILED := &"failed"

@export var spot_id: StringName = &""
@export var world_definition: NpcSpotDefinition
@export var interaction_id: StringName = &""
@export_range(0.5, 60.0, 0.1, "suffix:s") var prompt_timeout_seconds: float = 20.0
@export var prompt_title: String = ""
@export var prompt_options: PackedStringArray = ["Yes", "Not now"]
@export var invitation_dialogue_definition: DialogueDefinition
@export var invitation_accept_choice_id: StringName = CrossSceneInvitationDialogue.DEFAULT_ACCEPT_CHOICE_ID
@export var invitation_portrait_expression: StringName = CrossSceneInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
@export var mark_spot_unavailable_after_attempt: bool = true

var state: StringName = STATE_IDLE
var active_npc: Node2D
var active_player: Node2D
var completed_day: int = -1
var skipped_day: int = -1
var active_action_session_id: String = ""
var active_npc_id: String = ""
var active_invitation_dialogue_session_id: StringName = &""


func is_invitation_pending_for(npc: Node2D, player: Node2D) -> bool:
	return state == STATE_INVITING and npc == active_npc and player == active_player


func is_invitation_modal_dialogue_active() -> bool:
	return state == STATE_INVITING and active_invitation_dialogue_session_id != &""


func is_interaction_active_for(_npc: Node2D, _player: Node2D) -> bool:
	return false


func is_interaction_handoff_for(_npc: Node2D, _player: Node2D) -> bool:
	return false


func is_accepted_interaction_pending_for(_npc: Node2D, _player: Node2D) -> bool:
	return false


func interaction_is_done_for(_npc: Node2D, _player: Node2D) -> bool:
	var current_day := _get_current_day()
	return (
		(state == STATE_DECLINED and skipped_day == current_day)
		or (completed_day == current_day)
	)


func is_interaction_spot_enabled() -> bool:
	return not _is_debug_disabled_for_spot()


func can_start_interaction(_npc: Node2D, _player: Node2D) -> bool:
	return false


func begin_invitation(_npc: Node2D, _player: Node2D) -> bool:
	return false


func accept_invitation(_npc: Node2D, _player: Node2D, _prompt_id: StringName = &"") -> bool:
	return false


func decline_invitation(_npc: Node2D, _player: Node2D, _prompt_id: StringName = &"") -> void:
	pass


func cancel_interaction(_reason: StringName, _expected_session_id: String = "") -> bool:
	return false


func start_interaction(
	_npc: Node2D,
	_player: Node2D,
	_expected_session_id: String = ""
) -> Dictionary:
	return {"accepted": false, "reason": "not_implemented"}


func get_active_interaction_session_id() -> String:
	return ""


func can_defer_invitation_start_for_player(player: Node2D) -> Dictionary:
	return CrossSceneInvitationDialogue.can_defer_invitation_start(self, player)


func can_defer_interaction_start_for_player(_player: Node2D) -> Dictionary:
	return {"deferred": false, "reason": ""}


func stage_pending_participants(_npc: Node2D, _player: Node2D) -> void:
	pass


func get_invitation_animation_name() -> StringName:
	if world_definition == null:
		return &""
	return world_definition.routine_animation_name


func _get_resolved_interaction_id() -> StringName:
	if interaction_id != &"":
		return interaction_id
	if spot_id != &"":
		return spot_id
	if world_definition != null and world_definition.spot_id != &"":
		return world_definition.spot_id
	return &""


func _get_default_prompt_title() -> String:
	return "Join me?"


func _get_fallback_speaker_id() -> StringName:
	return &"npc"


func _get_default_npc_display_name() -> String:
	return "NPC"


func _apply_invitation_config_defaults(
	config: CrossSceneInvitationConfig,
	overwrite_existing: bool = false
) -> void:
	if config == null:
		return
	if overwrite_existing or prompt_title.strip_edges().is_empty():
		if not config.prompt_title.is_empty() or overwrite_existing:
			prompt_title = config.prompt_title
	if overwrite_existing or prompt_options == PackedStringArray(["Yes", "Not now"]):
		if not config.prompt_options.is_empty():
			prompt_options = config.prompt_options
	if overwrite_existing or invitation_dialogue_definition == null:
		if config.invitation_dialogue_definition != null or overwrite_existing:
			invitation_dialogue_definition = config.invitation_dialogue_definition
	if (
		overwrite_existing
		or invitation_accept_choice_id == CrossSceneInvitationDialogue.DEFAULT_ACCEPT_CHOICE_ID
	):
		if config.invitation_accept_choice_id != &"" or overwrite_existing:
			invitation_accept_choice_id = config.invitation_accept_choice_id
	if (
		overwrite_existing
		or invitation_portrait_expression == CrossSceneInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
	):
		if config.invitation_portrait_expression != &"" or overwrite_existing:
			invitation_portrait_expression = config.invitation_portrait_expression
	if overwrite_existing or is_equal_approx(prompt_timeout_seconds, 20.0):
		prompt_timeout_seconds = config.prompt_timeout_seconds
	if overwrite_existing:
		mark_spot_unavailable_after_attempt = config.mark_spot_unavailable_after_attempt


func _begin_invitation_modal_dialogue(npc: Node2D, player: Node2D) -> bool:
	if not CrossSceneInvitationDialogue.should_use_modal_dialogue(self, player):
		_log_invitation_dialogue_rejection("modal_dialogue_unavailable")
		return false
	var controller := get_node_or_null("/root/DialogueController")
	if controller == null or not controller.has_method("begin_modal_dialogue"):
		_log_invitation_dialogue_rejection("dialogue_controller_missing")
		return false
	var definition := CrossSceneInvitationDialogue.resolve_definition(
		invitation_dialogue_definition,
		_get_resolved_interaction_id(),
		prompt_title,
		prompt_options,
		npc,
		invitation_portrait_expression,
		invitation_accept_choice_id,
		_get_default_prompt_title(),
		_get_fallback_speaker_id()
	)
	var speaker_names := CrossSceneInvitationDialogue.build_speaker_names(
		npc,
		player,
		definition,
		_get_default_npc_display_name()
	)
	var callback := Callable(self, "_on_invitation_dialogue_finished")
	if controller.has_signal(&"dialogue_session_finished") and not controller.is_connected(
		&"dialogue_session_finished",
		callback
	):
		controller.connect(&"dialogue_session_finished", callback)
	CrossSceneInvitationDialogue.face_participants_for_invitation(npc, player)
	var result = controller.call("begin_modal_dialogue", self, definition, speaker_names, player)
	if not (result is Dictionary) or not bool(result.get("accepted", false)):
		_disconnect_invitation_dialogue_signal()
		var reason := (
			String(result.get("reason", "rejected"))
			if result is Dictionary
			else "rejected"
		)
		_log_invitation_dialogue_rejection("invitation_dialogue_%s" % reason)
		return false
	active_invitation_dialogue_session_id = StringName(result.get("session_id", &""))
	return true


func _close_active_invitation_dialogue(reason: String) -> void:
	var session_id := active_invitation_dialogue_session_id
	active_invitation_dialogue_session_id = &""
	_disconnect_invitation_dialogue_signal()
	if session_id == &"":
		return
	var controller := get_node_or_null("/root/DialogueController")
	if controller != null and controller.has_method("cancel_dialogue_session"):
		controller.call("cancel_dialogue_session", session_id, reason)


func _disconnect_invitation_dialogue_signal() -> void:
	var controller := get_node_or_null("/root/DialogueController")
	if controller == null or not controller.has_signal(&"dialogue_session_finished"):
		return
	var callback := Callable(self, "_on_invitation_dialogue_finished")
	if controller.is_connected(&"dialogue_session_finished", callback):
		controller.disconnect(&"dialogue_session_finished", callback)


func _on_invitation_dialogue_finished(result: Dictionary) -> void:
	if active_invitation_dialogue_session_id == &"":
		return
	var finished_session_id := StringName(result.get("session_id", &""))
	if finished_session_id != active_invitation_dialogue_session_id:
		return
	active_invitation_dialogue_session_id = &""
	_disconnect_invitation_dialogue_signal()
	if state != STATE_INVITING:
		return
	var npc := active_npc
	var player := active_player
	if npc == null or player == null or not is_instance_valid(npc) or not is_instance_valid(player):
		cancel_interaction(&"invalid_participant")
		return
	var resolved_interaction_id := _get_resolved_interaction_id()
	if CrossSceneInvitationDialogue.is_accept_result(result, invitation_accept_choice_id):
		accept_invitation(npc, player, resolved_interaction_id)
		return
	if bool(result.get("completed", false)) or CrossSceneInvitationDialogue.is_player_cancelled_result(result):
		decline_invitation(npc, player, resolved_interaction_id)
		return
	cancel_interaction(StringName("invitation_dialogue_%s" % String(result.get("reason", "cancelled"))))


func _log_invitation_dialogue_rejection(_reason: String) -> void:
	pass


func _transition_activity(updates: Dictionary) -> Dictionary:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("transition_scheduled_activity"):
		return {"accepted": false, "reason": "activity_transition_service_missing"}
	if active_npc_id.is_empty():
		return {"accepted": false, "reason": "npc_id_missing"}
	if active_action_session_id.is_empty():
		return {"accepted": false, "reason": "interaction_session_missing"}
	return locations.call(
		"transition_scheduled_activity",
		StringName(active_npc_id),
		StringName(active_action_session_id),
		updates
	)


func _mark_attempt_consumed() -> void:
	if not mark_spot_unavailable_after_attempt:
		return
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator != null and simulator.has_method("set_spot_value") and world_definition != null:
		simulator.call("set_spot_value", spot_id, world_definition.spot_value_done_threshold, false)


func _session_is_current(expected_session_id: String) -> bool:
	if expected_session_id.is_empty() or active_npc_id.is_empty():
		return false
	if not active_action_session_id.is_empty() and expected_session_id != active_action_session_id:
		return false
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("get_record_snapshot"):
		return false
	var record: Dictionary = locations.call("get_record_snapshot", active_npc_id)
	var activity = record.get("activity", {})
	if not (activity is Dictionary) or activity.is_empty():
		return false
	if NpcActionSession._descriptor_session_id(activity) != expected_session_id:
		return false
	var action = record.get("action", {})
	return (
		not (action is Dictionary)
		or action.is_empty()
		or NpcActionSession._descriptor_session_id(action) == expected_session_id
	)


func _attempt_already_used_today() -> bool:
	var current_day := _get_current_day()
	return completed_day == current_day or skipped_day == current_day


func _get_current_day() -> int:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("get_snapshot"):
		var snapshot: Dictionary = world_time.call("get_snapshot")
		return int(snapshot.get("day", 0))
	return 0


func _get_current_total_hours() -> float:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("get_snapshot"):
		var snapshot: Dictionary = world_time.call("get_snapshot")
		return float(snapshot.get(
			"total_hours",
			float(snapshot.get("day", 0)) * 24.0 + float(snapshot.get(
				"time_of_day_hours",
				snapshot.get("hour", 0.0)
			))
		))
	return 0.0


func _get_current_scene_path() -> String:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		return ""
	return current_scene.scene_file_path


func _get_npc_id(candidate: Node) -> String:
	if candidate == null or not is_instance_valid(candidate):
		return ""
	if candidate.has_method("get_npc_location_id"):
		return String(candidate.call("get_npc_location_id")).strip_edges()
	if candidate.has_meta("npc_location_id"):
		return String(candidate.get_meta("npc_location_id")).strip_edges()
	return ""


func _is_magic_lesson_spot_id() -> bool:
	return (
		spot_id == &"mom_magic_lesson"
		or (world_definition != null and world_definition.spot_id == &"mom_magic_lesson")
	)


func _is_debug_disabled_for_spot() -> bool:
	return (
		DebugToolsConfig.TROUBLESHOOTING_MODE
		and DebugToolsConfig.DEBUG_DISABLE_MAGIC_LESSON_ACTIVITY
		and _is_magic_lesson_spot_id()
	)


func _get_activity_phase(
	activity: Dictionary,
	default_phase: String = "inviting"
) -> String:
	if activity.has("lesson_phase") and activity.has("interaction_phase"):
		var lesson_phase := String(activity.get("lesson_phase", default_phase))
		var interaction_phase := String(activity.get("interaction_phase", default_phase))
		if lesson_phase != interaction_phase:
			return lesson_phase
		return interaction_phase
	return String(activity.get("interaction_phase", activity.get("lesson_phase", default_phase)))


func _log_interaction_event(
	scope_label: String,
	scene_path_label: String,
	old_phase: String,
	new_phase: String,
	accepted: bool,
	reason: String
) -> void:
	if not OS.is_debug_build():
		return
	var reservation_ids = []
	var locations := get_node_or_null("/root/NpcLocations")
	if locations != null and locations.has_method("get_record_snapshot") and not active_npc_id.is_empty():
		var record: Dictionary = locations.call("get_record_snapshot", active_npc_id)
		var activity = record.get("activity", {})
		if activity is Dictionary:
			reservation_ids = activity.get("reservation_ids", [])
	print("%s: npc=%s session=%s phase=%s->%s scene=%s reservation=%s accepted=%s reason=%s" % [
		scope_label,
		active_npc_id,
		active_action_session_id,
		old_phase,
		new_phase,
		scene_path_label,
		str(reservation_ids),
		str(accepted),
		reason,
	])
