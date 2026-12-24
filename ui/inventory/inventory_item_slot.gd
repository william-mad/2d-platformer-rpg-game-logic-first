class_name InventoryItemSlot
extends Button

signal inspected(slot: InventoryItemSlot)

const FALLBACK_ICON: Texture2D = preload("res://images/sprites/assets/gpticons/book.png")

@export var normal_style: StyleBox
@export var equipped_style: StyleBox
@export var selected_style: StyleBox

@onready var icon_rect: TextureRect = %Icon
@onready var quantity_label: Label = %QuantityLabel
@onready var reserved_label: Label = %ReservedIndicator
@onready var price_label: Label = %PriceLabel
@onready var lock_overlay: Label = %LockOverlay

var item_id: StringName = &""
var definition: ItemDefinition
var total_quantity: int = 0
var available_quantity: int = 0
var reserved_quantity: int = 0
var unit_price: int = 0
var locked: bool = false
var lock_reason: String = ""
var visually_disabled: bool = false
var equipped: bool = false
var is_selected_item: bool = false
var _equipment_drag_inventory: InventoryModel


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: inspected.emit(self))
	focus_entered.connect(func() -> void: inspected.emit(self))
	pressed.connect(func() -> void: inspected.emit(self))
	_refresh_visuals()


func configure(
		new_item_id: StringName,
		new_definition: ItemDefinition,
		total: int,
		available: int,
		reserved: int,
		price: int = 0,
		is_locked: bool = false,
		new_lock_reason: String = "",
		slot_disabled: bool = false
) -> void:
	item_id = new_item_id
	definition = new_definition
	total_quantity = total
	available_quantity = available
	reserved_quantity = reserved
	unit_price = price
	locked = is_locked
	lock_reason = new_lock_reason
	visually_disabled = slot_disabled
	tooltip_text = definition.display_name if definition != null else String(item_id)
	_refresh_visuals()


func set_selected_state(selected: bool) -> void:
	if is_selected_item == selected:
		return
	is_selected_item = selected
	_apply_surface_style()


func _refresh_visuals() -> void:
	if not is_node_ready():
		return
	icon_rect.texture = definition.icon if definition != null and definition.icon != null else FALLBACK_ICON
	quantity_label.text = "x%d" % total_quantity
	reserved_label.visible = reserved_quantity > 0 or equipped
	reserved_label.text = "E" if equipped else "R%d" % reserved_quantity
	if equipped:
		reserved_label.add_theme_color_override("font_color", Color(0.18, 0.44, 0.23, 1.0))
		reserved_label.add_theme_color_override("font_outline_color", Color(0.99, 0.96, 0.84, 1.0))
		reserved_label.add_theme_constant_override("outline_size", 4)
	else:
		reserved_label.add_theme_color_override("font_color", Color(0.721569, 0.368627, 0.262745, 1.0))
		reserved_label.add_theme_color_override("font_outline_color", Color(0.99, 0.95, 0.82, 0.96))
		reserved_label.add_theme_constant_override("outline_size", 3)
	price_label.visible = unit_price > 0
	price_label.text = "%dg" % unit_price
	lock_overlay.visible = locked
	lock_overlay.text = "LOCK"
	modulate = Color(0.62, 0.62, 0.62, 1.0) if visually_disabled else Color.WHITE
	_apply_surface_style()


func _apply_surface_style() -> void:
	if not is_node_ready():
		return
	if is_selected_item and selected_style != null:
		add_theme_stylebox_override("normal", selected_style)
	elif equipped and equipped_style != null:
		add_theme_stylebox_override("normal", equipped_style)
	elif normal_style != null:
		add_theme_stylebox_override("normal", normal_style)


func configure_equipment_drag(inventory: InventoryModel, is_equipped: bool) -> void:
	# Only the player's inventory opts into equipment dragging. Shared merchant
	# slots remain inspectable and cannot mint a player-owned equipment payload.
	_equipment_drag_inventory = inventory
	equipped = is_equipped
	if definition != null and definition.equipment_profile != null:
		tooltip_text += "\nEquipped" if equipped else "\nDrag to its equipment slot, or select Equip."
	_refresh_visuals()


func get_equipment_drag_payload() -> Dictionary:
	if _equipment_drag_inventory == null or locked or visually_disabled:
		return {}
	if definition == null or definition.equipment_profile == null:
		return {}
	if not definition.equipment_profile.is_valid_profile():
		return {}
	if not equipped and not _equipment_drag_inventory.has_available(item_id, 1):
		return {}
	return {
		"type": &"player_inventory_equipment",
		"inventory": _equipment_drag_inventory,
		"item_id": item_id,
	}


func _get_drag_data(_at_position: Vector2) -> Variant:
	var payload := get_equipment_drag_payload()
	if payload.is_empty():
		return null
	var preview := TextureRect.new()
	preview.texture = icon_rect.texture
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(56, 56)
	preview.size = Vector2(56, 56)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_drag_preview(preview)
	return payload
