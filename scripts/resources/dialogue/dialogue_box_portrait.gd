class_name DialogueBoxPortrait
extends Resource

## One character's square portrait. Edit these entries in the shared catalog.
enum PortraitSide { LEFT, RIGHT }

@export var character_id: StringName = &""
@export var aliases: Array[StringName] = []
@export var texture: Texture2D
@export var side: PortraitSide = PortraitSide.RIGHT
@export var flip_h: bool = false
## Disable to hide this character's portrait while retaining its image/settings.
@export var enabled: bool = true
## Optional modular expression textures keyed by expression name (e.g. "happy",
## "shocked", "tea"). Missing keys fall back to the default `texture`.
@export var expressions: Dictionary = {}


func matches(id: StringName) -> bool:
	return character_id == id or aliases.has(id)


func get_texture(expression_id: StringName = &"") -> Texture2D:
	if expression_id != &"":
		var key := String(expression_id)
		var candidate = expressions.get(expression_id, expressions.get(key, null))
		if candidate is Texture2D:
			return candidate
	return texture
