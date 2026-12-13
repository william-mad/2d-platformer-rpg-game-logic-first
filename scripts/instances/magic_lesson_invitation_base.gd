class_name MagicLessonInvitationBase
extends Node2D

signal lesson_invitation_started(mom: Node2D, player: Node2D)
signal lesson_declined(mom: Node2D, player: Node2D)
signal lesson_cancelled(reason: StringName)

const STATE_IDLE := &"idle"
const STATE_INVITING := &"inviting"
const STATE_DECLINED := &"declined"
const STATE_CANCELLED := &"cancelled"
const STATE_FAILED := &"failed"

@export var spot_id: StringName = &"mom_magic_lesson"
@export var world_definition: NpcSpotDefinition
@export var lesson_id: StringName = &"mom_magic_lesson"
@export_range(0.5, 60.0, 0.1, "suffix:s") var prompt_timeout_seconds: float = 20.0
@export var prompt_title: String = "Study magic with Mom?"
@export var prompt_options: PackedStringArray = ["Yes", "Not now"]
@export var invitation_dialogue_definition: DialogueDefinition
@export var invitation_accept_choice_id: StringName = MagicLessonInvitationDialogue.DEFAULT_ACCEPT_CHOICE_ID
@export var invitation_portrait_expression: StringName = MagicLessonInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
@export var mark_spot_unavailable_after_attempt: bool = true

var state: StringName = STATE_IDLE
var active_mom: Node2D
var active_player: Node2D
var completed_day: int = -1
var skipped_day: int = -1
var active_action_session_id: String = ""
var active_mom_id: String = ""
var active_invitation_dialogue_session_id: StringName = &""


func is_invitation_pending_for(mom: Node2D, player: Node2D) -> bool:
	return state == STATE_INVITING and mom == active_mom and player == active_player


func is_invitation_modal_dialogue_active() -> bool:
	return state == STATE_INVITING and active_invitation_dialogue_session_id != &""


func is_lesson_active_for(_mom: Node2D, _player: Node2D) -> bool:
	return false


func lesson_is_done_for(_mom: Node2D, _player: Node2D) -> bool:
	var current_day := _get_current_day()
	return (
		(state == STATE_DECLINED and skipped_day == current_day)
		or (completed_day == current_day)
	)


func can_defer_invitation_start_for_player(player: Node2D) -> Dictionary:
	return MagicLessonInvitationDialogue.can_defer_invitation_start(self, player)


func accept_lesson(_mom: Node2D, _player: Node2D, _prompt_id: StringName = &"") -> bool:
	return false


func decline_lesson(_mom: Node2D, _player: Node2D, _prompt_id: StringName = &"") -> void:
	pass


func cancel_lesson(_reason: StringName, _expected_session_id: String = "") -> bool:
	return false


func _begin_invitation_modal_dialogue(mom: Node2D, player: Node2D) -> bool:
	if not MagicLessonInvitationDialogue.should_use_modal_dialogue(self, player):
		_log_invitation_dialogue_rejection("modal_dialogue_unavailable")
		return false
	var controller := get_node_or_null("/root/DialogueController")
	if controller == null or not controller.has_method("begin_modal_dialogue"):
		_log_invitation_dialogue_rejection("dialogue_controller_missing")
		return false
	var definition := MagicLessonInvitationDialogue.resolve_definition(
		invitation_dialogue_definition,
		lesson_id,
		prompt_title,
		prompt_options,
		mom,
		invitation_portrait_expression,
		invitation_accept_choice_id
	)
	var speaker_names := MagicLessonInvitationDialogue.build_speaker_names(
		mom,
		player,
		definition
	)
	var callback := Callable(self, "_on_invitation_dialogue_finished")
	if controller.has_signal(&"dialogue_session_finished") and not controller.is_connected(
		&"dialogue_session_finished",
		callback
	):
		controller.connect(&"dialogue_session_finished", callback)
	MagicLessonInvitationDialogue.face_participants_for_invitation(mom, player)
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
	var mom := active_mom
	var player := active_player
	if mom == null or player == null or not is_instance_valid(mom) or not is_instance_valid(player):
		cancel_lesson(&"invalid_participant")
		return
	if MagicLessonInvitationDialogue.is_accept_result(result, invitation_accept_choice_id):
		accept_lesson(mom, player, lesson_id)
		return
	if bool(result.get("completed", false)) or MagicLessonInvitationDialogue.is_player_cancelled_result(result):
		decline_lesson(mom, player, lesson_id)
		return
	cancel_lesson(StringName("invitation_dialogue_%s" % String(result.get("reason", "cancelled"))))


func _log_invitation_dialogue_rejection(_reason: String) -> void:
	pass


func _transition_activity(updates: Dictionary) -> Dictionary:
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("transition_scheduled_activity"):
		return {"accepted": false, "reason": "activity_transition_service_missing"}
	if active_mom_id.is_empty():
		return {"accepted": false, "reason": "mom_id_missing"}
	if active_action_session_id.is_empty():
		return {"accepted": false, "reason": "lesson_session_missing"}
	return locations.call(
		"transition_scheduled_activity",
		StringName(active_mom_id),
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
	if expected_session_id.is_empty() or active_mom_id.is_empty():
		return false
	if not active_action_session_id.is_empty() and expected_session_id != active_action_session_id:
		return false
	var locations := get_node_or_null("/root/NpcLocations")
	if locations == null or not locations.has_method("get_record_snapshot"):
		return false
	var record: Dictionary = locations.call("get_record_snapshot", active_mom_id)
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


func _log_magic_lesson_event(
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
	if locations != null and locations.has_method("get_record_snapshot") and not active_mom_id.is_empty():
		var record: Dictionary = locations.call("get_record_snapshot", active_mom_id)
		var activity = record.get("activity", {})
		if activity is Dictionary:
			reservation_ids = activity.get("reservation_ids", [])
	print("%s: npc=%s session=%s phase=%s->%s scene=%s reservation=%s accepted=%s reason=%s" % [
		scope_label,
		active_mom_id,
		active_action_session_id,
		old_phase,
		new_phase,
		scene_path_label,
		str(reservation_ids),
		str(accepted),
		reason,
	])
