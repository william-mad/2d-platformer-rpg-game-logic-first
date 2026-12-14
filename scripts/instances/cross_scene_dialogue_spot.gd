class_name CrossSceneDialogueSpot
extends CrossSceneInteractionSpot

@export var destination_dialogue_definition: DialogueDefinition
@export var destination_portrait_expression: StringName = CrossSceneInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
@export var cancel_on_player_cancel: bool = false

var active_destination_dialogue_session_id: StringName = &""
var last_destination_dialogue_result: Dictionary = {}


func _init() -> void:
	complete_when_schedule_ends = false


func _requires_player_ready_before_start() -> bool:
	return destination_dialogue_definition != null


func _prepare_destination_interaction(
	_npc: Node2D,
	player: Node2D,
	_expected_session_id: String
) -> Dictionary:
	if destination_dialogue_definition == null:
		return {"accepted": false, "reason": "destination_dialogue_missing"}
	if not destination_dialogue_definition.get_validation_error().is_empty():
		return {"accepted": false, "reason": "destination_dialogue_invalid"}
	var controller := get_node_or_null("/root/DialogueController")
	if controller == null or not controller.has_method("begin_modal_dialogue"):
		return {"accepted": false, "reason": "dialogue_controller_missing"}
	if controller.has_method("is_dialogue_active") and bool(controller.call("is_dialogue_active")):
		return {"accepted": false, "reason": "dialogue_already_active"}
	if player != null and is_instance_valid(player) and player.has_method("can_accept_player_control_claim"):
		var claim = player.call("can_accept_player_control_claim", &"ui_only")
		if claim is Dictionary and not bool(claim.get("accepted", false)):
			return {"accepted": false, "reason": String(claim.get("reason", "player_claim_rejected"))}
	return {"accepted": true}


func _begin_destination_interaction(
	npc: Node2D,
	player: Node2D,
	_expected_session_id: String
) -> Dictionary:
	var controller := get_node_or_null("/root/DialogueController")
	if controller == null or not controller.has_method("begin_modal_dialogue"):
		return {"accepted": false, "reason": "dialogue_controller_missing"}
	var speaker_names := CrossSceneInvitationDialogue.build_speaker_names(
		npc,
		player,
		destination_dialogue_definition,
		_get_default_npc_display_name()
	)
	var callback := Callable(self, "_on_destination_dialogue_finished")
	if controller.has_signal(&"dialogue_session_finished") and not controller.is_connected(
		&"dialogue_session_finished",
		callback
	):
		controller.connect(&"dialogue_session_finished", callback)
	var result = controller.call(
		"begin_modal_dialogue",
		self,
		destination_dialogue_definition,
		speaker_names,
		player
	)
	if not (result is Dictionary) or not bool(result.get("accepted", false)):
		_disconnect_destination_dialogue_signal()
		var reason := (
			String(result.get("reason", "destination_dialogue_rejected"))
			if result is Dictionary
			else "destination_dialogue_rejected"
		)
		return {"accepted": false, "reason": reason}
	active_destination_dialogue_session_id = StringName(result.get("session_id", &""))
	last_destination_dialogue_result = {}
	return {"accepted": true}


func _finish_destination_interaction(reason: StringName) -> Dictionary:
	_close_active_destination_dialogue(String(reason))
	return last_destination_dialogue_result.duplicate(true)


func _cancel_destination_interaction(reason: StringName) -> void:
	_close_active_destination_dialogue(String(reason))


func _shutdown_destination_interaction_local(reason: StringName) -> void:
	_close_active_destination_dialogue(String(reason))


func _on_participants_cleared() -> void:
	active_destination_dialogue_session_id = &""


func _on_destination_dialogue_finished(result: Dictionary) -> void:
	if active_destination_dialogue_session_id == &"":
		return
	var finished_session_id := StringName(result.get("session_id", &""))
	if finished_session_id != active_destination_dialogue_session_id:
		return
	active_destination_dialogue_session_id = &""
	_disconnect_destination_dialogue_signal()
	last_destination_dialogue_result = result.duplicate(true)
	if state != STATE_RUNNING:
		return
	var completed := bool(result.get("completed", false))
	var player_cancelled := CrossSceneInvitationDialogue.is_player_cancelled_result(result)
	if completed or (player_cancelled and not cancel_on_player_cancel):
		complete_interaction(active_action_session_id)
		return
	cancel_interaction(StringName("destination_dialogue_%s" % String(result.get("reason", "cancelled"))))


func _close_active_destination_dialogue(reason: String) -> void:
	var session_id := active_destination_dialogue_session_id
	active_destination_dialogue_session_id = &""
	_disconnect_destination_dialogue_signal()
	if session_id == &"":
		return
	var controller := get_node_or_null("/root/DialogueController")
	if controller != null and controller.has_method("cancel_dialogue_session"):
		controller.call("cancel_dialogue_session", session_id, reason)


func _disconnect_destination_dialogue_signal() -> void:
	var controller := get_node_or_null("/root/DialogueController")
	if controller == null or not controller.has_signal(&"dialogue_session_finished"):
		return
	var callback := Callable(self, "_on_destination_dialogue_finished")
	if controller.is_connected(&"dialogue_session_finished", callback):
		controller.disconnect(&"dialogue_session_finished", callback)
