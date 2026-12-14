class_name MagicLessonInvitationDialogue
extends RefCounted

const DEFAULT_ACCEPT_CHOICE_ID := CrossSceneInvitationDialogue.DEFAULT_ACCEPT_CHOICE_ID
const DEFAULT_DECLINE_CHOICE_ID := CrossSceneInvitationDialogue.DEFAULT_DECLINE_CHOICE_ID
const DEFAULT_PORTRAIT_EXPRESSION := &"magic"
const TRANSIENT_PLAYER_DEFER_REASONS := CrossSceneInvitationDialogue.TRANSIENT_PLAYER_DEFER_REASONS


static func should_use_modal_dialogue(owner: Node, player: Node2D) -> bool:
	return CrossSceneInvitationDialogue.should_use_modal_dialogue(owner, player)


static func can_defer_invitation_start(owner: Node, player: Node2D) -> Dictionary:
	return CrossSceneInvitationDialogue.can_defer_invitation_start(owner, player)


static func resolve_definition(
	configured_definition: DialogueDefinition,
	lesson_id: StringName,
	prompt_title: String,
	prompt_options: PackedStringArray,
	mom: Node2D,
	portrait_expression: StringName = DEFAULT_PORTRAIT_EXPRESSION,
	accept_choice_id: StringName = DEFAULT_ACCEPT_CHOICE_ID
) -> DialogueDefinition:
	return CrossSceneInvitationDialogue.resolve_definition(
		configured_definition,
		lesson_id,
		prompt_title,
		prompt_options,
		mom,
		portrait_expression,
		accept_choice_id,
		"Study magic with Mom?",
		&"mom"
	)


static func build_speaker_names(
	mom: Node2D,
	player: Node2D,
	definition: DialogueDefinition
) -> Dictionary:
	var speaker_names := CrossSceneInvitationDialogue.build_speaker_names(
		mom,
		player,
		definition,
		"Mom"
	)
	if not speaker_names.has(&"mom"):
		speaker_names[&"mom"] = speaker_names.get(&"npc", "Mom")
	return speaker_names


static func resolve_speaker_id(mom: Node2D) -> StringName:
	return CrossSceneInvitationDialogue.resolve_speaker_id(mom, &"mom")


static func face_participants_for_invitation(mom: Node2D, player: Node2D) -> void:
	CrossSceneInvitationDialogue.face_participants_for_invitation(mom, player)


static func is_accept_result(
	result: Dictionary,
	accept_choice_id: StringName = DEFAULT_ACCEPT_CHOICE_ID
) -> bool:
	return CrossSceneInvitationDialogue.is_accept_result(result, accept_choice_id)


static func is_player_cancelled_result(result: Dictionary) -> bool:
	return CrossSceneInvitationDialogue.is_player_cancelled_result(result)
