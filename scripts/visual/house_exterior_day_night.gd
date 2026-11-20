class_name HouseExteriorDayNight extends DayNightSprite

## Swaps both the house exterior and aligned window layer between day and night
## artwork and synchronizes attached NightPointLight nodes with WorldTime.

@export_group("House Textures")
@export var day_exterior_texture: Texture2D
@export var night_exterior_texture: Texture2D
@export var day_windows_texture: Texture2D
@export var night_windows_texture: Texture2D

@export_group("House Nodes")
@export var windows_sprite_path: NodePath = ^"HouseWindows"

@onready var windows_sprite: Sprite2D = get_node_or_null(windows_sprite_path) as Sprite2D


func _ready() -> void:
	if windows_sprite == null:
		windows_sprite = get_node_or_null(windows_sprite_path) as Sprite2D
	day_exterior_texture = SpriteNormalMapBinder.wrap_texture(day_exterior_texture)
	night_exterior_texture = SpriteNormalMapBinder.wrap_texture(night_exterior_texture)
	day_windows_texture = SpriteNormalMapBinder.wrap_texture(day_windows_texture)
	night_windows_texture = SpriteNormalMapBinder.wrap_texture(night_windows_texture)
	if day_texture == null:
		day_texture = day_exterior_texture
	if night_texture == null:
		night_texture = night_exterior_texture
	super._ready()


func apply_for_brightness(brightness: float) -> void:
	super.apply_for_brightness(brightness)
	if windows_sprite == null:
		windows_sprite = get_node_or_null(windows_sprite_path) as Sprite2D
	if windows_sprite != null:
		var target_windows := night_windows_texture if _is_night_lit else day_windows_texture
		if target_windows != null and windows_sprite.texture != target_windows:
			windows_sprite.texture = target_windows
