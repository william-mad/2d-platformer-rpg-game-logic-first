class_name MagicLessonInvitationBase
extends CrossSceneInvitationBase

signal lesson_invitation_started(mom: Node2D, player: Node2D)
signal lesson_declined(mom: Node2D, player: Node2D)
signal lesson_cancelled(reason: StringName)

var lesson_id: StringName:
	get:
		return interaction_id
	set(value):
		interaction_id = value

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


func _init() -> void:
	spot_id = &"mom_magic_lesson"
	interaction_id = &"mom_magic_lesson"
	prompt_title = "Study magic with Mom?"
	invitation_portrait_expression = MagicLessonInvitationDialogue.DEFAULT_PORTRAIT_EXPRESSION
	invitation_started.connect(func(npc: Node2D, player: Node2D) -> void:
		lesson_invitation_started.emit(npc, player)
	)
	invitation_declined.connect(func(npc: Node2D, player: Node2D) -> void:
		lesson_declined.emit(npc, player)
	)
	interaction_cancelled.connect(func(reason: StringName) -> void:
		lesson_cancelled.emit(reason)
	)


func _get_default_prompt_title() -> String:
	return "Study magic with Mom?"


func _get_fallback_speaker_id() -> StringName:
	return &"mom"


func _get_default_npc_display_name() -> String:
	return "Mom"


func is_lesson_active_for(mom: Node2D, player: Node2D) -> bool:
	return is_interaction_active_for(mom, player)


func lesson_is_done_for(mom: Node2D, player: Node2D) -> bool:
	return interaction_is_done_for(mom, player)


func can_start_lesson(mom: Node2D, player: Node2D) -> bool:
	return can_start_interaction(mom, player)


func is_lesson_spot_enabled() -> bool:
	return is_interaction_spot_enabled()


func accept_lesson(mom: Node2D, player: Node2D, prompt_id: StringName = &"") -> bool:
	return accept_invitation(mom, player, prompt_id)


func decline_lesson(mom: Node2D, player: Node2D, prompt_id: StringName = &"") -> void:
	decline_invitation(mom, player, prompt_id)


func cancel_lesson(reason: StringName, expected_session_id: String = "") -> bool:
	return cancel_interaction(reason, expected_session_id)


func _log_magic_lesson_event(
	scope_label: String,
	scene_path_label: String,
	old_phase: String,
	new_phase: String,
	accepted: bool,
	reason: String
) -> void:
	_log_interaction_event(
		scope_label,
		scene_path_label,
		old_phase,
		new_phase,
		accepted,
		reason
	)
