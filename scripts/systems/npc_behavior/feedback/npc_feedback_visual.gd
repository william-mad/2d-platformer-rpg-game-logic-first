class_name NpcFeedbackVisual extends Node2D

const MoodIcons = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_mood_state_icons.gd"
)

@onready var panel: PanelContainer = %Panel
@onready var icon: TextureRect = %Icon
@onready var label: Label = %Label


func _ready() -> void:
	if material == null:
		material = MoodIcons.get_unshaded_material()
	if panel != null:
		panel.use_parent_material = true
	if icon != null:
		icon.use_parent_material = true
	if label != null:
		label.use_parent_material = true
	visible = false
	call_deferred("_center_panel")


func set_content(text: String, texture: Texture2D = null) -> void:
	if label == null or icon == null:
		return
	if label.text != text:
		label.text = text
	icon.texture = texture
	icon.visible = texture != null
	set_opacity(1.0)
	call_deferred("_center_panel")


func set_opacity(opacity: float) -> void:
	modulate.a = clampf(opacity, 0.0, 1.0)


func clear_content() -> void:
	if label == null or icon == null:
		visible = false
		return
	if label.text != "":
		label.text = ""
	icon.texture = null
	icon.visible = false
	set_opacity(1.0)
	visible = false


func _center_panel() -> void:
	if panel == null:
		return
	panel.position = Vector2(
		-floorf(panel.size.x * 0.5),
		-floorf(panel.size.y * 0.5)
	)
