class_name HouseExteriorDayNight extends DayNightSprite

## Swaps the house exterior and window artwork between day and night states
## and synchronizes attached NightPointLight and individual HouseWindow nodes
## with WorldTime.

@export_group("House Textures")
@export var day_exterior_texture: Texture2D
@export var night_exterior_texture: Texture2D
@export var closed_windows_texture: Texture2D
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
	closed_windows_texture = SpriteNormalMapBinder.wrap_texture(closed_windows_texture)
	day_windows_texture = SpriteNormalMapBinder.wrap_texture(day_windows_texture)
	night_windows_texture = SpriteNormalMapBinder.wrap_texture(night_windows_texture)
	if day_texture == null:
		day_texture = day_exterior_texture
	if night_texture == null:
		night_texture = night_exterior_texture
	for window in get_house_windows():
		window.set_shared_textures(
			closed_windows_texture,
			day_windows_texture,
			night_windows_texture
		)
	super._ready()


func get_house_windows() -> Array[HouseWindow]:
	var windows: Array[HouseWindow] = []
	var container := get_node_or_null(windows_sprite_path)
	if container != null:
		if container is HouseWindow:
			windows.append(container as HouseWindow)
		for child in container.get_children():
			if child is HouseWindow and not windows.has(child):
				windows.append(child as HouseWindow)
	for child in get_children():
		if child is HouseWindow and not windows.has(child):
			windows.append(child as HouseWindow)
	return windows


func apply_for_brightness(brightness: float) -> void:
	super.apply_for_brightness(brightness)
	var house_windows := get_house_windows()
	if not house_windows.is_empty():
		for window in house_windows:
			window.set_shared_textures(
				closed_windows_texture,
				day_windows_texture,
				night_windows_texture
			)
			window.apply_for_brightness(brightness)
		return
	if windows_sprite == null:
		windows_sprite = get_node_or_null(windows_sprite_path) as Sprite2D
	if windows_sprite != null:
		var target_windows := night_windows_texture if _is_night_lit else day_windows_texture
		if target_windows != null and windows_sprite.texture != target_windows:
			windows_sprite.texture = target_windows
