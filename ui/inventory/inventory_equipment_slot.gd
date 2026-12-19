class_name InventoryEquipmentSlot
extends Button

signal equipment_activated(slot_id: StringName)
signal equipment_dropped(slot_id: StringName, payload: Dictionary)

# The scene is reusable for all supported equipment slots. Slot compatibility
# and ownership stay in the screen/component, never in a texture or drag preview.
@export var slot_id: StringName = &"weapon"
@export var slot_label: String = "WEAPON"
@export var empty_style: StyleBox
@export var occupied_style: StyleBox

@onready var icon_rect: TextureRect = %EquipmentIcon
@onready var title_label: Label = %SlotTitle
@onready var item_label: Label = %EquippedItem
@onready var action_label: Label = %SlotAction

var equipped_item_id: StringName = &""
var drop_validator: Callable


func _ready() -> void:
	pressed.connect(func() -> void: equipment_activated.emit(slot_id))


func configure(item_id: StringName, definition: ItemDefinition, available: bool) -> void:
	equipped_item_id = item_id
	disabled = not available
	title_label.text = slot_label
	icon_rect.texture = definition.icon if definition != null else null
	icon_rect.visible = icon_rect.texture != null
	var empty_name := "Unarmed" if slot_id == PlayerEquipmentComponent.WEAPON_SLOT else "Empty"
	item_label.text = definition.display_name if definition != null else empty_name
	var is_occupied := item_id != &""
	action_label.text = "Click to unequip" if is_occupied else "Drop or click to equip"
	if is_occupied and occupied_style != null:
		add_theme_stylebox_override("normal", occupied_style)
	elif empty_style != null:
		add_theme_stylebox_override("normal", empty_style)
	tooltip_text = "%s: %s\n%s" % [slot_label.capitalize(), item_label.text, action_label.text]
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and drop_validator.is_valid() and bool(drop_validator.call(slot_id, data))


func _drop_data(at_position: Vector2, data: Variant) -> void:
	# Revalidate at release: the item could have been reserved or removed after
	# dragging began. No inventory quantities are ever changed by the UI itself.
	if _can_drop_data(at_position, data):
		equipment_dropped.emit(slot_id, data)
