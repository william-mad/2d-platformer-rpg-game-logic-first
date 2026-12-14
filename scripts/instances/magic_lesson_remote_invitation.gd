class_name MagicLessonRemoteInvitation
extends CrossSceneRemoteInvitation

signal lesson_invitation_started(mom: Node2D, player: Node2D)
signal lesson_declined(mom: Node2D, player: Node2D)
signal lesson_cancelled(reason: StringName)

var lesson_scene_path: String:
	get:
		return destination_scene_path
	set(value):
		destination_scene_path = value

var lesson_position: Vector2:
	get:
		return destination_position
	set(value):
		destination_position = value

var mom_lesson_position: Vector2:
	get:
		return npc_destination_position
	set(value):
		npc_destination_position = value

var has_mom_lesson_position: bool:
	get:
		return has_npc_destination_position
	set(value):
		has_npc_destination_position = value

var active_mom: Node2D:
	get:
		return active_npc
	set(value):
		active_npc = value

var active_mom_id: String:
	get:
		return active_npc_id
	set(value):
		active_npc_id = value

var lesson_id: StringName:
	get:
		return interaction_id
	set(value):
		interaction_id = value


func _init() -> void:
	super._init()
	prompt_title = "Study magic with Mom?"
	invitation_portrait_expression = MagicLessonInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION


func _get_default_prompt_title() -> String:
	return "Study magic with Mom?"


func _get_fallback_speaker_id() -> StringName:
	return &"mom"


func _get_default_npc_display_name() -> String:
	return "Mom"


func _get_default_portrait_expression() -> StringName:
	return MagicLessonInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION


func _get_log_scope_label() -> String:
	return "Magic lesson remote"


func _on_invitation_started(npc: Node2D, player: Node2D) -> void:
	lesson_invitation_started.emit(npc, player)


func _on_invitation_declined(npc: Node2D, player: Node2D) -> void:
	lesson_declined.emit(npc, player)


func _on_interaction_cancelled(reason: StringName) -> void:
	lesson_cancelled.emit(reason)


func _move_player_to_destination_scene(player: Node2D) -> bool:
	return _move_player_to_lesson_scene(player)


func _move_player_to_lesson_scene(player: Node2D) -> bool:
	return super._move_player_to_destination_scene(player)


func can_start_lesson(mom: Node2D, player: Node2D) -> bool:
	return can_start_interaction(mom, player)


func accept_lesson(mom: Node2D, player: Node2D, prompt_id: StringName = &"") -> bool:
	return accept_invitation(mom, player, prompt_id)


func decline_lesson(mom: Node2D, player: Node2D, prompt_id: StringName = &"") -> void:
	decline_invitation(mom, player, prompt_id)


func cancel_lesson(reason: StringName, expected_session_id: String = "") -> bool:
	return cancel_interaction(reason, expected_session_id)


func is_lesson_handoff_for(mom: Node2D, player: Node2D) -> bool:
	return is_interaction_handoff_for(mom, player)


func is_lesson_spot_enabled() -> bool:
	return is_interaction_spot_enabled()


func is_lesson_active_for(mom: Node2D, player: Node2D) -> bool:
	return is_interaction_active_for(mom, player)


func lesson_is_done_for(mom: Node2D, player: Node2D) -> bool:
	return interaction_is_done_for(mom, player)
