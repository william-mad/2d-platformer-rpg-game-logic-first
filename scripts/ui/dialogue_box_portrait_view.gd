class_name DialogueBoxPortraitView
extends PanelContainer

## Reusable, passive square image. Its parent chooses the speaker and the side.
@export_range(48, 128, 4, "suffix:px") var portrait_size: int = 88
@onready var image: TextureRect = $Image


func _ready() -> void:
	custom_minimum_size = Vector2(portrait_size, portrait_size)
	clear()


func show_portrait(
	portrait: DialogueBoxPortrait,
	expression_id: StringName = &""
) -> void:
	clear()
	if portrait == null or not portrait.enabled:
		return
	var resolved_texture := portrait.get_texture(expression_id)
	if resolved_texture == null:
		return
	image.texture = resolved_texture
	image.flip_h = portrait.flip_h
	visible = true


func clear() -> void:
	visible = false
	if image != null:
		image.texture = null
		image.flip_h = false
