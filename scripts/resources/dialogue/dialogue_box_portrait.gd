class_name DialogueBoxPortrait
extends Resource

## One character's square portrait. Edit these entries in the shared catalog.
enum PortraitSide { LEFT, RIGHT }

@export var character_id: StringName = &""
@export var aliases: Array[StringName] = []
@export var texture: Texture2D
@export var side: PortraitSide = PortraitSide.RIGHT
## Disable to hide this character's portrait while retaining its image/settings.
@export var enabled: bool = true


func matches(id: StringName) -> bool:
	return character_id == id or aliases.has(id)
