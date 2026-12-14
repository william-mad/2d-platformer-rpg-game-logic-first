class_name CrossSceneInvitationDialogue
extends RefCounted

const DEFAULT_ACCEPT_CHOICE_ID := &"accept"
const DEFAULT_DECLINE_CHOICE_ID := &"decline"
const DEFAULT_PORTRAIT_EXPRESSION := &"neutral"
const TRANSIENT_PLAYER_DEFER_REASONS := [
	"player_not_grounded",
	"already_control_claimed",
	"player_movement_locked",
	"player_spot_action_active",
	"scene_transition_in_progress",
]


static func should_use_modal_dialogue(owner: Node, player: Node2D) -> bool:
	if owner == null or not is_instance_valid(owner) or not owner.is_inside_tree():
		return false
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return false
	if not player.has_method("can_accept_player_control_claim"):
		return false
	var controller := owner.get_node_or_null("/root/DialogueController")
	return controller != null and controller.has_method("begin_modal_dialogue")


static func can_defer_invitation_start(owner: Node, player: Node2D) -> Dictionary:
	if not should_use_modal_dialogue(owner, player):
		return {"deferred": false, "reason": ""}
	var controller := owner.get_node_or_null("/root/DialogueController")
	if controller != null and controller.has_method("is_dialogue_active") and bool(
		controller.call("is_dialogue_active")
	):
		return {"deferred": true, "reason": "dialogue_already_active"}
	var eligibility = player.call("can_accept_player_control_claim", &"ui_only")
	if eligibility is Dictionary and not bool(eligibility.get("accepted", false)):
		var reason := String(eligibility.get("reason", ""))
		if reason in TRANSIENT_PLAYER_DEFER_REASONS:
			return {"deferred": true, "reason": reason}
	return {"deferred": false, "reason": ""}


static func resolve_definition(
	configured_definition: DialogueDefinition,
	interaction_id: StringName,
	prompt_title: String,
	prompt_options: PackedStringArray,
	npc: Node2D,
	portrait_expression: StringName = DEFAULT_PORTRAIT_EXPRESSION,
	accept_choice_id: StringName = DEFAULT_ACCEPT_CHOICE_ID,
	default_prompt_title: String = "Join me?",
	fallback_speaker_id: StringName = &"npc"
) -> DialogueDefinition:
	if configured_definition != null and configured_definition.get_validation_error().is_empty():
		return configured_definition

	var accept_id := accept_choice_id if accept_choice_id != &"" else DEFAULT_ACCEPT_CHOICE_ID
	var accept_text := (
		String(prompt_options[0]).strip_edges()
		if prompt_options.size() > 0 and not String(prompt_options[0]).strip_edges().is_empty()
		else "Yes"
	)
	var decline_text := (
		String(prompt_options[1]).strip_edges()
		if prompt_options.size() > 1 and not String(prompt_options[1]).strip_edges().is_empty()
		else "Not now"
	)

	var accept_choice := DialogueChoice.new()
	accept_choice.choice_id = accept_id
	accept_choice.text = accept_text
	accept_choice.terminal = true

	var decline_choice := DialogueChoice.new()
	decline_choice.choice_id = DEFAULT_DECLINE_CHOICE_ID
	decline_choice.text = decline_text
	decline_choice.terminal = true

	var speaker_id := resolve_speaker_id(npc, fallback_speaker_id)
	var invite_node := DialogueNode.new()
	invite_node.node_id = &"invite"
	invite_node.speaker_id = speaker_id
	invite_node.portrait_expression = portrait_expression
	var trimmed_title := prompt_title.strip_edges()
	invite_node.speaker_text = (
		trimmed_title
		if not trimmed_title.is_empty()
		else default_prompt_title
	)
	invite_node.choices = [accept_choice, decline_choice]

	var definition := DialogueDefinition.new()
	var id_prefix := String(interaction_id).strip_edges()
	definition.dialogue_id = StringName(
		"%s_invite" % id_prefix if not id_prefix.is_empty() else "cross_scene_invite"
	)
	definition.entry_node_id = &"invite"
	definition.nodes = [invite_node]
	return definition


static func build_speaker_names(
	npc: Node2D,
	player: Node2D,
	definition: DialogueDefinition,
	default_npc_name: String = "NPC"
) -> Dictionary:
	var npc_name := default_npc_name
	if npc != null and is_instance_valid(npc):
		if npc.has_method("get_display_name"):
			var display_name := String(npc.call("get_display_name")).strip_edges()
			if not display_name.is_empty():
				npc_name = display_name
		elif not String(npc.name).strip_edges().is_empty() and npc_name == "NPC":
			npc_name = String(npc.name).strip_edges()
	var player_name := "Player"
	if player != null and is_instance_valid(player) and player.has_method("get_display_name"):
		var display_name := String(player.call("get_display_name")).strip_edges()
		if not display_name.is_empty():
			player_name = display_name

	var speaker_names := {
		&"npc": npc_name,
		&"player": player_name,
	}
	var speaker_id := resolve_speaker_id(npc)
	if speaker_id != &"":
		speaker_names[speaker_id] = npc_name
	if definition != null:
		var entry_node := definition.get_node(definition.entry_node_id)
		if entry_node != null and entry_node.speaker_id != &"" and entry_node.speaker_id != &"player":
			speaker_names[entry_node.speaker_id] = npc_name
	return speaker_names


static func resolve_speaker_id(
	npc: Node2D,
	fallback_speaker_id: StringName = &"npc"
) -> StringName:
	if npc != null and is_instance_valid(npc):
		var stable_id := NpcIdentity.get_stable_actor_id(npc)
		if not stable_id.is_empty():
			return StringName(stable_id)
	return fallback_speaker_id


static func face_participants_for_invitation(npc: Node2D, player: Node2D) -> void:
	if npc == null or player == null or not is_instance_valid(npc) or not is_instance_valid(player):
		return
	var npc_to_player_dx := player.global_position.x - npc.global_position.x
	if not is_zero_approx(npc_to_player_dx):
		var machine := npc.get_node_or_null("NpcStateMachine")
		if machine != null and machine.has_method("face_x_direction"):
			machine.call("face_x_direction", npc_to_player_dx)
		elif npc.has_method("face_x_direction"):
			npc.call("face_x_direction", npc_to_player_dx)
		if player.has_method("apply_facing_left"):
			player.call("apply_facing_left", npc_to_player_dx > 0.0)


static func is_accept_result(
	result: Dictionary,
	accept_choice_id: StringName = DEFAULT_ACCEPT_CHOICE_ID
) -> bool:
	if not bool(result.get("completed", false)):
		return false
	var target_choice_id := (
		accept_choice_id if accept_choice_id != &"" else DEFAULT_ACCEPT_CHOICE_ID
	)
	var choice_ids = result.get("choice_ids", [])
	if not (choice_ids is Array) or choice_ids.is_empty():
		return false
	return StringName(choice_ids[choice_ids.size() - 1]) == target_choice_id


static func is_player_cancelled_result(result: Dictionary) -> bool:
	return (
		not bool(result.get("completed", false))
		and String(result.get("reason", "")) == "player_cancelled"
	)
