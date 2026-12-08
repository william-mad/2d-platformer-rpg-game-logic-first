class_name DialogueBoxPortraitCatalog
extends Resource

## Shared by every dialogue box. Images and side preferences live here, not in dialogue code.
@export var enabled: bool = true
@export var portraits: Array[DialogueBoxPortrait] = []
## Unknown speakers use this entry; leave empty for text-only unknown speakers.
@export var fallback_character_id: StringName = &"npc"


func get_portrait(character_id: StringName) -> DialogueBoxPortrait:
	if not enabled or character_id == &"":
		return null
	for portrait in portraits:
		if portrait != null and portrait.matches(character_id):
			# An explicitly disabled entry must not fall back to another picture.
			return portrait
	if fallback_character_id == &"":
		return null
	for portrait in portraits:
		if portrait != null and portrait.character_id == fallback_character_id:
			return portrait
	return null
