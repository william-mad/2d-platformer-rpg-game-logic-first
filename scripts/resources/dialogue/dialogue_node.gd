class_name DialogueNode
extends Resource

enum BoxPortraitSide { DEFAULT, LEFT, RIGHT, HIDDEN }
enum PresentationStyle { SPEECH, THOUGHT, RED_THOUGHT }

@export var node_id: StringName = &""
@export var speaker_id: StringName = &""
@export_multiline var speaker_text: String = ""
@export var choices: Array[DialogueChoice] = []
@export var next_node_id: StringName = &""
@export var terminal: bool = false

@export_category("Box Portrait (optional overrides)")
## Empty uses the current speaker, including the actual NPC behind generic "npc" lines.
@export var portrait_character_id: StringName = &""
## Optional expression key looked up on the speaker's portrait catalog entry
## (e.g. &"happy", &"shocked", &"tea"). Empty uses the default portrait.
@export var portrait_expression: StringName = &""
## Default uses the character's catalog preference; Hidden affects only this line.
@export var portrait_side: BoxPortraitSide = BoxPortraitSide.DEFAULT

@export_category("Presentation")
## SPEECH renders normal dialogue; THOUGHT renders quiet inner thoughts;
## RED_THOUGHT renders the intrusive second voice in crimson styling.
@export var presentation_style: PresentationStyle = PresentationStyle.SPEECH

@export_category("Content Mode (optional SFW override)")
## When non-empty, replaces speaker_text while SFW mode is active.
@export_multiline var sfw_speaker_text: String = ""


func get_effective_speaker_text(sfw_enabled: bool) -> String:
	if sfw_enabled and not sfw_speaker_text.strip_edges().is_empty():
		return sfw_speaker_text
	return speaker_text


func get_choice(choice_id: StringName) -> DialogueChoice:
	for choice in choices:
		if choice != null and choice.choice_id == choice_id:
			return choice
	return null


func get_validation_error() -> String:
	if String(node_id).strip_edges().is_empty():
		return "node_id_empty"
	if speaker_text.strip_edges().is_empty():
		return "node_text_empty"
	if choices.is_empty():
		if terminal and next_node_id != &"":
			return "terminal_node_has_next_node"
		if not terminal and next_node_id == &"":
			return "node_next_node_empty"
		return ""
	if terminal or next_node_id != &"":
		return "choice_node_has_direct_route"
	var choice_ids: Dictionary = {}
	for choice in choices:
		if choice == null:
			return "node_choice_missing"
		var choice_error := choice.get_validation_error()
		if not choice_error.is_empty():
			return choice_error
		if choice_ids.has(choice.choice_id):
			return "duplicate_choice_id"
		choice_ids[choice.choice_id] = true
	return ""
