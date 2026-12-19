class_name InventoryEquipmentSlot
extends Button

signal equipment_activated(slot_id: StringName)
signal equipment_dropped(slot_id: StringName, payload: Dictionary)

const SLOT_SILHOUETTES := {
	&"weapon": preload("res://images/sprites/assets/gpticons/wooden_sword.png"),
	&"head": preload("res://images/sprites/assets/gpticons/helmet.png"),
	&"body": preload("res://images/sprites/assets/gpticons/shield.png"),
	&"accessory": preload("res://images/sprites/assets/gpticons/gem.png"),
}

const COLOR_TITLE_EMPTY := Color(0.451, 0.353, 0.235, 1.0)
const COLOR_TITLE_OCCUPIED := Color(0.227, 0.427, 0.251, 1.0)
const COLOR_ITEM_EMPTY := Color(0.412, 0.376, 0.310, 0.88)
const COLOR_ITEM_OCCUPIED := Color(0.149, 0.192, 0.180, 1.0)
const COLOR_HINT_EMPTY := Color(0.455, 0.412, 0.337, 0.82)
const COLOR_HINT_OCCUPIED := Color(0.275, 0.435, 0.290, 1.0)

# The scene is reusable for all supported equipment slots. Slot compatibility
# and ownership stay in the screen/component, never in a texture or drag preview.
@export var slot_id: StringName = &"weapon"
@export var slot_label: String = "WEAPON"
@export var empty_style: StyleBox
@export var occupied_style: StyleBox

@onready var icon_socket: Panel = %IconSocket
@onready var slot_silhouette: TextureRect = %SlotSilhouette
@onready var icon_rect: TextureRect = %EquipmentIcon
@onready var equipped_dot: ColorRect = %EquippedDot
@onready var title_label: Label = %SlotTitle
@onready var item_label: Label = %EquippedItem
@onready var action_label: Label = %SlotAction

var equipped_item_id: StringName = &""
var drop_validator: Callable

var _socket_empty_style: StyleBoxFlat
var _socket_occupied_style: StyleBoxFlat
var _socket_active_style: StyleBoxFlat
var _pulse_tween: Tween


func _ready() -> void:
	_build_socket_styles()
	pressed.connect(func() -> void: equipment_activated.emit(slot_id))
	mouse_entered.connect(_refresh_socket_style)
	mouse_exited.connect(_refresh_socket_style)
	focus_entered.connect(_refresh_socket_style)
	focus_exited.connect(_refresh_socket_style)
	_apply_slot_silhouette()


func _build_socket_styles() -> void:
	_socket_empty_style = StyleBoxFlat.new()
	_socket_empty_style.bg_color = Color(0.757, 0.690, 0.541, 0.95)
	_socket_empty_style.border_color = Color(0.494, 0.400, 0.282, 0.85)
	_socket_empty_style.set_border_width_all(1)
	_socket_empty_style.set_corner_radius_all(5)

	_socket_occupied_style = StyleBoxFlat.new()
	_socket_occupied_style.bg_color = Color(0.969, 0.929, 0.808, 1.0)
	_socket_occupied_style.border_color = Color(0.286, 0.478, 0.306, 0.95)
	_socket_occupied_style.set_border_width_all(2)
	_socket_occupied_style.set_corner_radius_all(5)

	_socket_active_style = StyleBoxFlat.new()
	_socket_active_style.bg_color = Color(1.0, 0.957, 0.839, 1.0)
	_socket_active_style.border_color = Color(0.722, 0.369, 0.263, 1.0)
	_socket_active_style.set_border_width_all(2)
	_socket_active_style.set_corner_radius_all(5)


func _apply_slot_silhouette() -> void:
	if slot_silhouette == null:
		return
	var silhouette: Texture2D = SLOT_SILHOUETTES.get(slot_id, null)
	slot_silhouette.texture = silhouette


func configure(item_id: StringName, definition: ItemDefinition, available: bool) -> void:
	equipped_item_id = item_id
	disabled = not available
	title_label.text = slot_label
	_apply_slot_silhouette()
	var has_icon := definition != null and definition.icon != null
	icon_rect.texture = definition.icon if has_icon else null
	icon_rect.visible = has_icon
	var is_occupied := item_id != &""
	slot_silhouette.visible = not has_icon
	equipped_dot.visible = is_occupied
	var empty_name := "Unarmed" if slot_id == PlayerEquipmentComponent.WEAPON_SLOT else "Empty"
	item_label.text = definition.display_name if definition != null else empty_name
	action_label.text = _build_slot_subtext(definition, is_occupied)

	title_label.add_theme_color_override("font_color", COLOR_TITLE_OCCUPIED if is_occupied else COLOR_TITLE_EMPTY)
	item_label.add_theme_color_override("font_color", COLOR_ITEM_OCCUPIED if is_occupied else COLOR_ITEM_EMPTY)
	action_label.add_theme_color_override("font_color", COLOR_HINT_OCCUPIED if is_occupied else COLOR_HINT_EMPTY)

	if is_occupied and occupied_style != null:
		add_theme_stylebox_override("normal", occupied_style)
	elif empty_style != null:
		add_theme_stylebox_override("normal", empty_style)

	_refresh_socket_style()
	var action_hint := "Click to unequip" if is_occupied else "Drop or click to equip"
	tooltip_text = "%s: %s\n%s" % [slot_label.capitalize(), item_label.text, action_hint]
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW


func _build_slot_subtext(definition: ItemDefinition, is_occupied: bool) -> String:
	if not is_occupied:
		return "Drop or click"
	if definition != null and definition.equipment_profile != null:
		var profile := definition.equipment_profile
		var parts: Array[String] = []
		if not is_equal_approx(profile.damage_multiplier, 1.0):
			parts.append("ATK ×%.2f" % profile.damage_multiplier)
		if not is_zero_approx(profile.defense):
			parts.append("DEF +%.0f" % profile.defense)
		if not is_zero_approx(profile.max_hp_bonus):
			parts.append("HP +%.0f" % profile.max_hp_bonus)
		if not is_zero_approx(profile.max_mana_bonus):
			parts.append("MP +%.0f" % profile.max_mana_bonus)
		if not is_zero_approx(profile.move_speed_bonus):
			parts.append("SPD +%.0f" % profile.move_speed_bonus)
		if not parts.is_empty():
			return " • ".join(parts.slice(0, 2))
	return "Click to unequip"


func _refresh_socket_style() -> void:
	if icon_socket == null or _socket_empty_style == null:
		return
	var highlighted := has_focus() or is_hovered()
	if highlighted:
		icon_socket.add_theme_stylebox_override("panel", _socket_active_style)
	elif equipped_item_id != &"":
		icon_socket.add_theme_stylebox_override("panel", _socket_occupied_style)
	else:
		icon_socket.add_theme_stylebox_override("panel", _socket_empty_style)


func play_equip_feedback(equipped_now: bool) -> void:
	if not is_inside_tree():
		return
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	var flash_color := Color(1.12, 1.15, 0.96, 1.0) if equipped_now else Color(1.06, 0.94, 0.88, 1.0)
	modulate = flash_color
	_pulse_tween = create_tween()
	_pulse_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_pulse_tween.tween_property(self, "modulate", Color.WHITE, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and drop_validator.is_valid() and bool(drop_validator.call(slot_id, data))


func _drop_data(at_position: Vector2, data: Variant) -> void:
	# Revalidate at release: the item could have been reserved or removed after
	# dragging began. No inventory quantities are ever changed by the UI itself.
	if _can_drop_data(at_position, data):
		equipment_dropped.emit(slot_id, data)
