class_name PlayerInventoryScreen
extends Control

signal close_requested

const SLOT_SCENE: PackedScene = preload("res://ui/inventory/inventory_item_slot.tscn")
const LOOT_SCENE_PATH := "res://scenes/items/world_loot_container.tscn"
const FALLBACK_ICON: Texture2D = preload("res://images/sprites/assets/gpticons/book.png")

const FEEDBACK_COLOR_NEUTRAL := Color(0.55, 0.30, 0.20, 1.0)
const FEEDBACK_COLOR_SUCCESS := Color(0.22, 0.45, 0.25, 1.0)

@export var dump_spawn_offset: Vector2 = Vector2(76.0, -24.0)
@export var dump_source_exclusion_seconds: float = 0.75

@onready var items_grid: GridContainer = %ItemsGrid
@onready var empty_label: Label = %EmptyLabel
@onready var details_label: Label = %DetailsLabel
@onready var consume_button: Button = %ConsumeButton
@onready var equipment_button: Button = %EquipmentButton
@onready var read_book_button: Button = get_node_or_null("%ReadBookButton") as Button
@onready var weapon_slot: InventoryEquipmentSlot = %WeaponSlot
@onready var head_slot: InventoryEquipmentSlot = %HeadSlot
@onready var body_slot: InventoryEquipmentSlot = %BodySlot
@onready var accessory_slot: InventoryEquipmentSlot = %AccessorySlot
@onready var loadout_stats_label: Label = %LoadoutStatsLabel
@onready var loadout_stats_grid: HBoxContainer = get_node_or_null("%LoadoutStatsGrid") as HBoxContainer
@onready var dump_quantity: SpinBox = %DumpQuantity
@onready var dump_button: Button = %DumpButton
@onready var feedback_label: Label = %FeedbackLabel
@onready var close_button: Button = %CloseButton

@onready var equipped_count_label: Label = get_node_or_null("%EquippedCountLabel") as Label
@onready var hero_level_label: Label = get_node_or_null("%HeroLevelLabel") as Label
@onready var backpack_count_label: Label = get_node_or_null("%BackpackCountLabel") as Label
@onready var inspector_icon: TextureRect = get_node_or_null("%InspectorIcon") as TextureRect
@onready var inspector_name: Label = get_node_or_null("%InspectorName") as Label
@onready var inspector_badges: HBoxContainer = get_node_or_null("%InspectorBadges") as HBoxContainer
@onready var delta_section: VBoxContainer = get_node_or_null("%DeltaSection") as VBoxContainer
@onready var delta_heading: Label = get_node_or_null("%DeltaHeading") as Label
@onready var delta_chips: HFlowContainer = get_node_or_null("%DeltaChips") as HFlowContainer
@onready var pip_head: Panel = get_node_or_null("%PipHead") as Panel
@onready var pip_weapon: Panel = get_node_or_null("%PipWeapon") as Panel
@onready var pip_body: Panel = get_node_or_null("%PipBody") as Panel
@onready var pip_accessory: Panel = get_node_or_null("%PipAccessory") as Panel

var _inventory: InventoryModel
var _player_owner: Node2D
var _equipment: PlayerEquipmentComponent
var _catalog := ItemCatalog.new()
var _display_dirty: bool = true
var _selected_item_id: StringName = &""
var _slots: Array[InventoryItemSlot] = []
var _equipment_slots: Array[InventoryEquipmentSlot] = []
var _food_service := FoodConsumptionService.new()
var _equipment_change_in_progress: bool = false

var _pip_empty_style: StyleBoxFlat
var _pip_filled_style: StyleBoxFlat
var _equip_btn_style: StyleBoxFlat
var _equip_btn_hover_style: StyleBoxFlat
var _unequip_btn_style: StyleBoxFlat
var _unequip_btn_hover_style: StyleBoxFlat


func _ready() -> void:
	visible = false
	_equipment_slots = [weapon_slot, head_slot, body_slot, accessory_slot]
	_build_ui_styles()
	dump_button.pressed.connect(_on_dump_pressed)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	consume_button.pressed.connect(_on_consume_pressed)
	equipment_button.pressed.connect(_on_equipment_pressed)
	if read_book_button != null:
		read_book_button.pressed.connect(_on_read_book_pressed)
	for equip_slot: InventoryEquipmentSlot in _equipment_slots:
		equip_slot.equipment_activated.connect(_on_equipment_slot_activated)
		equip_slot.equipment_dropped.connect(_on_equipment_dropped)
		equip_slot.drop_validator = can_drop_equipment
	dump_quantity.value_changed.connect(func(_value: float) -> void: _refresh_dump_controls())
	dump_quantity.get_line_edit().gui_input.connect(_on_quantity_line_edit_gui_input)
	if not _catalog.load_definitions():
		push_warning("Player inventory catalog errors: %s" % str(_catalog.get_validation_errors()))


func _build_ui_styles() -> void:
	_pip_empty_style = StyleBoxFlat.new()
	_pip_empty_style.bg_color = Color(0.667, 0.592, 0.451, 0.80)
	_pip_empty_style.border_color = Color(0.451, 0.365, 0.255, 0.85)
	_pip_empty_style.set_border_width_all(1)
	_pip_empty_style.set_corner_radius_all(2)

	_pip_filled_style = StyleBoxFlat.new()
	_pip_filled_style.bg_color = Color(0.286, 0.569, 0.333, 1.0)
	_pip_filled_style.border_color = Color(0.180, 0.369, 0.212, 1.0)
	_pip_filled_style.set_border_width_all(1)
	_pip_filled_style.set_corner_radius_all(2)

	_equip_btn_style = StyleBoxFlat.new()
	_equip_btn_style.bg_color = Color(0.298, 0.486, 0.322, 0.98)
	_equip_btn_style.border_color = Color(0.196, 0.333, 0.216, 1.0)
	_equip_btn_style.set_border_width_all(2)
	_equip_btn_style.set_corner_radius_all(5)
	_equip_btn_style.set_content_margin_all(4.0)

	_equip_btn_hover_style = StyleBoxFlat.new()
	_equip_btn_hover_style.bg_color = Color(0.353, 0.561, 0.376, 1.0)
	_equip_btn_hover_style.border_color = Color(0.953, 0.886, 0.690, 1.0)
	_equip_btn_hover_style.set_border_width_all(2)
	_equip_btn_hover_style.set_corner_radius_all(5)
	_equip_btn_hover_style.set_content_margin_all(4.0)

	_unequip_btn_style = StyleBoxFlat.new()
	_unequip_btn_style.bg_color = Color(0.698, 0.365, 0.255, 0.96)
	_unequip_btn_style.border_color = Color(0.467, 0.235, 0.165, 1.0)
	_unequip_btn_style.set_border_width_all(2)
	_unequip_btn_style.set_corner_radius_all(5)
	_unequip_btn_style.set_content_margin_all(4.0)

	_unequip_btn_hover_style = StyleBoxFlat.new()
	_unequip_btn_hover_style.bg_color = Color(0.773, 0.420, 0.294, 1.0)
	_unequip_btn_hover_style.border_color = Color(0.965, 0.906, 0.745, 1.0)
	_unequip_btn_hover_style.set_border_width_all(2)
	_unequip_btn_hover_style.set_corner_radius_all(5)
	_unequip_btn_hover_style.set_content_margin_all(4.0)


func get_equipment_slot_control(slot_id: StringName) -> InventoryEquipmentSlot:
	for equip_slot: InventoryEquipmentSlot in _equipment_slots:
		if equip_slot.slot_id == slot_id:
			return equip_slot
	return null


func bind_inventory(inventory: InventoryModel, player_owner: Node2D = null) -> void:
	_disconnect_player_signals()
	if _inventory != inventory:
		_disconnect_inventory_signals()
		_inventory = inventory
		_connect_inventory_signals()
	_player_owner = player_owner
	_equipment = (
		_player_owner.get_node_or_null("PlayerEquipment") as PlayerEquipmentComponent
		if _player_owner != null
		else null
	)
	if _equipment != null and not _equipment.is_bound_to(_inventory):
		_equipment = null
	_connect_player_signals()
	_display_dirty = true
	if visible:
		_refresh_items()


func unbind_inventory(inventory: InventoryModel = null) -> void:
	if inventory != null and _inventory != inventory:
		return
	_disconnect_inventory_signals()
	_disconnect_player_signals()
	_inventory = null
	_player_owner = null
	_equipment = null
	_display_dirty = true


func has_bound_inventory() -> bool:
	return _inventory != null


func is_bound_to(inventory: InventoryModel) -> bool:
	return _inventory == inventory


func open_screen(return_to_menu: bool = false) -> void:
	if _inventory == null:
		return
	var was_open := visible
	close_button.text = "‹ BACK TO MENU" if return_to_menu else "CLOSE  •  Z / I"
	if OS.has_feature("mobile"):
		close_button.custom_minimum_size.y = 44.0
		if not return_to_menu:
			close_button.text = "‹ BACK"
	visible = true
	_set_feedback("", false)
	_refresh_hero_badge()
	if _display_dirty:
		_refresh_items()
	_focus_selected_or_first()
	if not was_open:
		_play_ui_cue(&"ui.pause_open")


func close_screen() -> void:
	var was_open := visible
	visible = false
	if was_open:
		_play_ui_cue(&"ui.pause_close")


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close_requested.emit()
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is InventoryItemSlot and focused in _slots:
		if _move_slot_focus(focused, event):
			get_viewport().set_input_as_handled()
		return
	if focused != _get_quantity_focus_control():
		return
	if _handle_quantity_navigation_event(event):
		get_viewport().set_input_as_handled()


func _on_quantity_line_edit_gui_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if _handle_quantity_navigation_event(event):
		_get_quantity_focus_control().accept_event()


func _handle_quantity_navigation_event(event: InputEvent) -> bool:
	if event.is_action_pressed(&"ui_left"):
		dump_quantity.value = maxf(dump_quantity.value - 1.0, dump_quantity.min_value)
		return true
	if event.is_action_pressed(&"ui_right"):
		dump_quantity.value = minf(dump_quantity.value + 1.0, dump_quantity.max_value)
		return true
	if event.is_action_pressed(&"ui_up"):
		_focus_detail_control_before_quantity()
		return true
	if event.is_action_pressed(&"ui_down"):
		_defer_focus(dump_button if not dump_button.disabled else close_button)
		return true
	return false


func _move_slot_focus(slot: InventoryItemSlot, event: InputEvent) -> bool:
	var index := _slots.find(slot)
	if index < 0:
		return false
	var columns := items_grid.columns
	var column := index % columns
	if event.is_action_pressed(&"ui_left") and column > 0:
		_defer_focus(_slots[index - 1])
		return true
	if event.is_action_pressed(&"ui_right"):
		if index + 1 < _slots.size() and column < columns - 1:
			_defer_focus(_slots[index + 1])
		else:
			var detail_controls := _get_detail_focus_controls()
			_defer_focus(detail_controls[0] if not detail_controls.is_empty() else close_button)
		return true
	if event.is_action_pressed(&"ui_up"):
		var split_col := int(ceil(float(columns) * 0.5))
		var upper_equip := weapon_slot if column < split_col else accessory_slot
		var equip_target := upper_equip if not upper_equip.disabled else (head_slot if not head_slot.disabled else close_button)
		_defer_focus(_slots[index - columns] if index >= columns else equip_target)
		return true
	if event.is_action_pressed(&"ui_down"):
		_defer_focus(_slots[index + columns] if index + columns < _slots.size() else close_button)
		return true
	return false


func _refresh_items() -> void:
	_clear_slots()
	_display_dirty = false
	_refresh_hero_badge()
	_refresh_equipment_slots()
	_refresh_loadout_stats()
	if _inventory == null:
		empty_label.text = "Inventory is unavailable."
		empty_label.visible = true
		if backpack_count_label != null:
			backpack_count_label.text = "UNAVAILABLE"
		_refresh_details(null)
		return
	var entries: Array[Dictionary] = []
	for raw_id: Variant in _inventory.get_all_quantities():
		var item_id := StringName(String(raw_id))
		var total := _inventory.get_quantity(item_id)
		if total <= 0:
			continue
		var definition := _catalog.get_definition(item_id)
		entries.append({"id": item_id, "definition": definition, "total": total, "sort": _sort_key(item_id, definition)})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["sort"]) < String(b["sort"]))
	empty_label.visible = entries.is_empty()
	empty_label.text = "Inventory is empty."
	if backpack_count_label != null:
		if entries.is_empty():
			backpack_count_label.text = "EMPTY"
		elif entries.size() == 1:
			backpack_count_label.text = "1 ITEM"
		else:
			backpack_count_label.text = "%d ITEMS" % entries.size()
	for entry: Dictionary in entries:
		var slot := SLOT_SCENE.instantiate() as InventoryItemSlot
		slot.custom_minimum_size = Vector2(64, 64)
		items_grid.add_child(slot)
		var item_id: StringName = entry["id"]
		slot.configure(item_id, entry["definition"], entry["total"], _inventory.get_available_quantity(item_id), _inventory.get_reserved_quantity(item_id))
		slot.configure_equipment_drag(_inventory, _equipment != null and _equipment.is_equipped(item_id))
		slot.inspected.connect(_on_slot_inspected)
		_slots.append(slot)
	if not _has_slot(_selected_item_id):
		_selected_item_id = _slots[0].item_id if not _slots.is_empty() else &""
	_sync_slot_selection_visuals()
	_refresh_details(_get_selected_slot())
	_configure_focus_navigation()
	_focus_selected_or_first()


func _refresh_hero_badge() -> void:
	if hero_level_label == null:
		return
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression != null and progression.has_method("get_global_level"):
		hero_level_label.text = "LV. %d" % int(progression.call("get_global_level"))
	else:
		hero_level_label.text = "LV. 1"


func _sync_slot_selection_visuals() -> void:
	for slot: InventoryItemSlot in _slots:
		slot.set_selected_state(slot.item_id == _selected_item_id)


func _on_slot_inspected(slot: InventoryItemSlot) -> void:
	_selected_item_id = slot.item_id
	_sync_slot_selection_visuals()
	_refresh_details(slot)
	_configure_focus_navigation()


func _refresh_details(slot: InventoryItemSlot) -> void:
	if slot == null:
		if inspector_icon != null:
			inspector_icon.texture = null
		if inspector_name != null:
			inspector_name.text = "No Item Selected"
		_clear_container(inspector_badges)
		if delta_section != null:
			delta_section.visible = false
		_clear_container(delta_chips)
		details_label.text = "Select an item to view details."
		consume_button.visible = false
		consume_button.disabled = true
		equipment_button.visible = false
		equipment_button.disabled = true
		if read_book_button != null:
			read_book_button.visible = false
			read_book_button.disabled = true
		dump_quantity.max_value = 1
		dump_quantity.value = 1
		dump_button.disabled = true
		return
	var definition := slot.definition
	var name_text := definition.display_name if definition != null else String(slot.item_id)
	var description := definition.description if definition != null else "No item definition found."
	var category := String(definition.category) if definition != null else "unknown"
	var base_value := definition.base_value if definition != null else 0
	var food_text := ""
	var equipment_text := ""
	var is_food := definition != null and definition.edible and definition.hunger_reduction > 0.0
	var is_smoke_bomb := definition != null and definition.has_tag(&"smoke_bomb")
	if is_food:
		var current_hunger := float(_player_owner.get("hunger")) if _player_owner != null else 0.0
		food_text = "\nFood benefit: -%.0f hunger | Current hunger: %.0f" % [definition.hunger_reduction, current_hunger]
	elif is_smoke_bomb:
		food_text = "\nField gadget: Pop for instant 5s smoke cover (or press G)."
	var profile := definition.equipment_profile if definition != null else null
	var is_equipment := profile != null
	var is_equipped := is_equipment and _equipment != null and _equipment.is_equipped(slot.item_id)
	var deltas: Dictionary = {}
	if is_equipment:
		equipment_text = "\nEquipment slot: %s\nDamage: ×%.2f | Knockout: ×%.2f" % [
			String(profile.slot_id).capitalize(),
			profile.damage_multiplier,
			profile.knockout_multiplier,
		]
		var stat_parts := profile.get_stat_summary_parts()
		if not stat_parts.is_empty():
			equipment_text += "\nBonuses: %s" % " | ".join(stat_parts)
		if is_equipped:
			equipment_text += "\nEquipped: %s" % String(profile.slot_id).capitalize()
		if _equipment != null:
			deltas = _equipment.preview_stat_deltas(slot.item_id)
			var delta_text := _format_stat_deltas(deltas)
			if not delta_text.is_empty():
				var prefix := "If unequipped: " if is_equipped else "If equipped: "
				equipment_text += "\n%s%s" % [prefix, delta_text]
	var is_book := definition != null and definition.is_spell_book()
	var book_text := ""
	var book_discovered := false
	if is_book:
		var progression := get_node_or_null("/root/ProgressionSystem")
		book_discovered = (
			progression != null
			and progression.has_method("has_discovered_book")
			and bool(progression.call("has_discovered_book", definition.spell_book_id))
		)
		book_text = "\nSpell Tome: %s" % ("Studied" if book_discovered else "Unread — Read to reveal spell")
		if not definition.book_excerpt.strip_edges().is_empty():
			book_text += "\n\"%s\"" % definition.book_excerpt.strip_edges()

	_refresh_inspector_header(definition, name_text, category, base_value, is_equipment, is_equipped)
	_refresh_delta_chips(deltas, is_equipment, is_equipped)

	details_label.text = "%s\nTotal: %d | Available: %d | Reserved: %d\nType: %s | Base value: %d gold%s%s%s" % [description, slot.total_quantity, slot.available_quantity, slot.reserved_quantity, category, base_value, food_text, equipment_text, book_text]
	consume_button.visible = is_food or is_smoke_bomb
	if is_smoke_bomb:
		consume_button.text = "Use"
		var can_pop := (
			slot.available_quantity > 0
			and _player_owner != null
			and _player_owner.has_method("can_use_smoke_bomb")
			and bool(_player_owner.call("can_use_smoke_bomb", true).get("allowed", false))
		)
		consume_button.disabled = not can_pop
	else:
		consume_button.text = "Eat"
		consume_button.disabled = not is_food or slot.available_quantity <= 0 or _player_owner == null or float(_player_owner.get("hunger")) <= 0.0
	equipment_button.visible = is_equipment
	equipment_button.text = "Unequip" if is_equipped else "Equip"
	equipment_button.disabled = not is_equipment or _equipment == null or (not is_equipped and slot.available_quantity <= 0)
	_style_equipment_button(is_equipped)
	if read_book_button != null:
		read_book_button.visible = is_book
		read_book_button.text = "Review Tome" if book_discovered else "Read Tome"
		read_book_button.disabled = not is_book or slot.available_quantity <= 0
	dump_quantity.max_value = maxi(1, slot.available_quantity)
	dump_quantity.value = clampi(int(dump_quantity.value), 1, maxi(1, slot.available_quantity))
	_refresh_dump_controls()


func _refresh_inspector_header(
	definition: ItemDefinition,
	name_text: String,
	category: String,
	base_value: int,
	is_equipment: bool,
	is_equipped: bool
) -> void:
	if inspector_icon != null:
		inspector_icon.texture = definition.icon if definition != null and definition.icon != null else FALLBACK_ICON
	if inspector_name != null:
		inspector_name.text = name_text
	if inspector_badges == null:
		return
	_clear_container(inspector_badges)
	if is_equipment and definition != null and definition.equipment_profile != null:
		var slot_tag := String(definition.equipment_profile.slot_id).to_upper()
		inspector_badges.add_child(_create_tag_pill(slot_tag, Color(0.255, 0.345, 0.310, 0.94), Color(0.957, 0.914, 0.796, 1.0)))
	else:
		inspector_badges.add_child(_create_tag_pill(category.to_upper(), Color(0.506, 0.412, 0.294, 0.90), Color(0.976, 0.933, 0.824, 1.0)))
	if base_value > 0:
		inspector_badges.add_child(_create_tag_pill("%dg" % base_value, Color(0.792, 0.671, 0.435, 0.95), Color(0.220, 0.165, 0.106, 1.0)))
	if is_equipped:
		inspector_badges.add_child(_create_tag_pill("EQUIPPED", Color(0.212, 0.451, 0.255, 0.96), Color(0.957, 0.976, 0.898, 1.0)))


func _refresh_delta_chips(deltas: Dictionary, is_equipment: bool, is_equipped: bool) -> void:
	if delta_section == null or delta_chips == null:
		return
	_clear_container(delta_chips)
	if not is_equipment or deltas.is_empty():
		delta_section.visible = false
		return
	var entries := _extract_delta_entries(deltas)
	if entries.is_empty():
		delta_section.visible = false
		return
	delta_section.visible = true
	if delta_heading != null:
		delta_heading.text = "IF UNEQUIPPED" if is_equipped else "IF EQUIPPED"
		delta_heading.add_theme_color_override(
			"font_color",
			Color(0.659, 0.275, 0.204, 1.0) if is_equipped else Color(0.220, 0.427, 0.247, 1.0)
		)
	for entry: Dictionary in entries:
		delta_chips.add_child(_create_delta_chip(String(entry["text"]), float(entry["value"]) > 0.0))


func _extract_delta_entries(deltas: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var specs := [
		{"key": "damage_multiplier", "fmt": "ATK %+.2fx", "scale": 1.0},
		{"key": "knockout_multiplier", "fmt": "KO %+.2fx", "scale": 1.0},
		{"key": "defense", "fmt": "DEF %+.0f", "scale": 1.0},
		{"key": "max_hp_bonus", "fmt": "HP %+.0f", "scale": 1.0},
		{"key": "max_mana_bonus", "fmt": "MP %+.0f", "scale": 1.0},
		{"key": "move_speed_bonus", "fmt": "SPD %+.0f", "scale": 1.0},
		{"key": "mana_charge_bonus", "fmt": "Charge %+.0f", "scale": 1.0},
		{"key": "knockout_resistance", "fmt": "KO Res %+.0f%%", "scale": 100.0},
	]
	for spec: Dictionary in specs:
		var raw_val := float(deltas.get(spec["key"], 0.0))
		if is_zero_approx(raw_val):
			continue
		entries.append({
			"text": String(spec["fmt"]) % (raw_val * float(spec["scale"])),
			"value": raw_val,
		})
	return entries


func _create_tag_pill(text: String, bg: Color, fg: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(4)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", fg)
	panel.add_child(label)
	return panel


func _create_delta_chip(text: String, positive: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.184, 0.427, 0.251, 0.96) if positive else Color(0.612, 0.212, 0.184, 0.96)
	style.border_color = Color(0.427, 0.741, 0.478, 0.95) if positive else Color(0.894, 0.467, 0.408, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override(
		"font_color",
		Color(0.922, 0.992, 0.914, 1.0) if positive else Color(1.0, 0.925, 0.898, 1.0)
	)
	panel.add_child(label)
	return panel


func _style_equipment_button(is_equipped: bool) -> void:
	if _equip_btn_style == null:
		return
	var normal_box := _unequip_btn_style if is_equipped else _equip_btn_style
	var hover_box := _unequip_btn_hover_style if is_equipped else _equip_btn_hover_style
	equipment_button.add_theme_stylebox_override("normal", normal_box)
	equipment_button.add_theme_stylebox_override("hover", hover_box)
	equipment_button.add_theme_stylebox_override("focus", hover_box)
	equipment_button.add_theme_stylebox_override("pressed", hover_box)
	equipment_button.add_theme_color_override("font_color", Color(0.992, 0.953, 0.855, 1.0))
	equipment_button.add_theme_color_override("font_hover_color", Color(1.0, 0.976, 0.902, 1.0))
	equipment_button.add_theme_color_override("font_focus_color", Color(1.0, 0.976, 0.902, 1.0))


func _format_stat_deltas(deltas: Dictionary) -> String:
	if deltas.is_empty():
		return ""
	var parts: Array[String] = []
	for entry: Dictionary in _extract_delta_entries(deltas):
		parts.append(String(entry["text"]))
	return ", ".join(parts)


func _refresh_loadout_stats() -> void:
	if loadout_stats_label == null:
		return
	if _equipment == null:
		loadout_stats_label.text = "Equipment unavailable."
		loadout_stats_label.visible = true
		if loadout_stats_grid != null:
			loadout_stats_grid.visible = false
		return
	var bonuses := _equipment.get_total_stat_bonuses()
	var melee_mods := _equipment.get_attack_modifiers([&"melee"])
	var atk_val := float(melee_mods.get("damage_multiplier", 1.0))
	var def_val := float(bonuses.get("defense", 0.0))
	var hp_val := float(bonuses.get("max_hp_bonus", 0.0))
	var mp_val := float(bonuses.get("max_mana_bonus", 0.0))
	var spd_val := float(bonuses.get("move_speed_bonus", 0.0))
	var ko_res := float(bonuses.get("knockout_resistance", 0.0))

	var summary := "ATK ×%.2f | DEF +%.0f | HP +%.0f | MP +%.0f | SPD +%.0f" % [
		atk_val,
		def_val,
		hp_val,
		mp_val,
		spd_val,
	]
	if ko_res > 0.0:
		summary += " | KO Res %.0f%%" % (ko_res * 100.0)
	loadout_stats_label.text = summary

	if loadout_stats_grid == null:
		loadout_stats_label.visible = true
		return
	loadout_stats_label.visible = false
	loadout_stats_grid.visible = true
	_clear_container(loadout_stats_grid)

	var stat_items: Array[Dictionary] = [
		{"tag": "ATK", "val": "×%.2f" % atk_val, "boosted": atk_val > 1.001, "accent": Color(0.98, 0.78, 0.44, 1.0)},
		{"tag": "DEF", "val": "+%.0f" % def_val, "boosted": def_val > 0.0, "accent": Color(0.60, 0.88, 0.66, 1.0)},
		{"tag": "HP", "val": "+%.0f" % hp_val, "boosted": hp_val > 0.0, "accent": Color(0.96, 0.62, 0.56, 1.0)},
		{"tag": "MP", "val": "+%.0f" % mp_val, "boosted": mp_val > 0.0, "accent": Color(0.54, 0.83, 0.97, 1.0)},
		{"tag": "SPD", "val": "+%.0f" % spd_val, "boosted": spd_val > 0.0, "accent": Color(0.95, 0.86, 0.52, 1.0)},
	]
	if ko_res > 0.0:
		stat_items.append({"tag": "KO RES", "val": "%.0f%%" % (ko_res * 100.0), "boosted": true, "accent": Color(0.87, 0.74, 0.52, 1.0)})

	for item: Dictionary in stat_items:
		loadout_stats_grid.add_child(_create_stat_badge(String(item["tag"]), String(item["val"]), bool(item["boosted"]), item["accent"]))


func _create_stat_badge(tag: String, val: String, boosted: bool, accent: Color) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.225, 0.275, 0.250, 0.94) if boosted else Color(0.145, 0.178, 0.165, 0.85)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.52) if boosted else Color(0.365, 0.345, 0.282, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	cell.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 0)
	cell.add_child(vbox)

	var tag_lbl := Label.new()
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.text = tag
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_size_override("font_size", 9)
	tag_lbl.add_theme_color_override("font_color", Color(0.769, 0.725, 0.616, 0.90))
	vbox.add_child(tag_lbl)

	var val_lbl := Label.new()
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val_lbl.text = val
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", accent if boosted else Color(0.824, 0.788, 0.698, 0.82))
	vbox.add_child(val_lbl)
	return cell


func _set_feedback(text: String, positive: bool = false) -> void:
	feedback_label.text = text
	feedback_label.visible = not text.is_empty()
	feedback_label.add_theme_color_override("font_color", FEEDBACK_COLOR_SUCCESS if positive else FEEDBACK_COLOR_NEUTRAL)


func _on_consume_pressed() -> void:
	var slot := _get_selected_slot()
	if slot == null or _inventory == null or _player_owner == null:
		_set_feedback("Select an available consumable item.", false)
		return
	if slot.definition != null and slot.definition.has_tag(&"smoke_bomb"):
		if _player_owner.has_method("try_use_smoke_bomb"):
			var hud := get_node_or_null("/root/PlayerHud")
			if hud != null and hud.has_method("close_inventory"):
				hud.call("close_inventory")
			else:
				close_screen()
			var res: Dictionary = _player_owner.call("try_use_smoke_bomb", {"prefer_consumable_item": true})
			if not bool(res.get("used", false)):
				_set_feedback(String(res.get("message", "Cannot use Smoke Bomb right now.")), false)
		return
	var result := _food_service.consume_for_player(_inventory, _player_owner, slot.item_id)
	var msg := "You are not hungry." if result.code == InventoryResult.Code.NEED_ALREADY_SATISFIED else result.message
	_set_feedback(msg, result.success)
	if visible and not _display_dirty:
		_refresh_details(_get_selected_slot())


func _on_equipment_pressed() -> void:
	var slot := _get_selected_slot()
	if slot == null or _equipment == null:
		_set_feedback("Equipment is unavailable.", false)
		return
	var profile := slot.definition.equipment_profile if slot.definition != null else null
	if profile == null:
		_set_feedback("Select an equipment item.", false)
		return
	_change_equipment(slot.item_id, profile.slot_id, _equipment.is_equipped(slot.item_id))


func _on_read_book_pressed() -> void:
	var slot := _get_selected_slot()
	if slot == null or slot.definition == null or not slot.definition.is_spell_book():
		_set_feedback("Select a spell tome to read.", false)
		return
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null or not progression.has_method("discover_book"):
		_set_feedback("Progression system is unavailable.", false)
		return
	var newly_discovered := bool(progression.call("discover_book", slot.definition.spell_book_id))
	if newly_discovered:
		_set_feedback("Studied %s! Spell node revealed in Abilities." % slot.definition.display_name, true)
	else:
		var excerpt := slot.definition.book_excerpt.strip_edges()
		_set_feedback(excerpt if not excerpt.is_empty() else "You already studied %s." % slot.definition.display_name, true)
	_refresh_details(slot)
	_configure_focus_navigation()


func _on_equipment_slot_activated(slot_id: StringName) -> void:
	if _equipment == null:
		return
	var equipped_id := _equipment.get_equipped_item_id(slot_id)
	if equipped_id != &"":
		_selected_item_id = equipped_id
		_change_equipment(equipped_id, slot_id, true)
		return
	var selected := _get_selected_slot()
	if selected == null or selected.definition == null or selected.definition.equipment_profile == null:
		_set_feedback("Select a %s item in your backpack, or drag it into this slot." % String(slot_id), false)
		return
	if selected.definition.equipment_profile.slot_id != slot_id:
		_set_feedback("That item does not fit this equipment slot.", false)
		return
	_change_equipment(selected.item_id, slot_id, false)


func can_drop_equipment(slot_id: StringName, data: Variant) -> bool:
	if not visible or _inventory == null or _equipment == null or not data is Dictionary:
		return false
	if data.get("type") != &"player_inventory_equipment" or data.get("inventory") != _inventory:
		return false
	var raw_id: Variant = data.get("item_id")
	if not raw_id is String and not raw_id is StringName:
		return false
	var item_id := StringName(String(raw_id))
	var definition := _catalog.get_definition(item_id)
	if definition == null or definition.equipment_profile == null:
		return false
	if definition.equipment_profile.slot_id != slot_id:
		return false
	return bool(_equipment.can_equip(item_id).get("success", false))


func _on_equipment_dropped(slot_id: StringName, data: Dictionary) -> void:
	if not can_drop_equipment(slot_id, data):
		_set_feedback("That equipment is no longer available for this slot.", false)
		return
	var item_id := StringName(String(data["item_id"]))
	_selected_item_id = item_id
	_change_equipment(item_id, slot_id, false)


func _change_equipment(item_id: StringName, slot_id: StringName, remove: bool) -> void:
	# Reservations keep equipped items owned, but unavailable to dump/sell. Avoid
	# rebuilding the grid between reservation release and its replacement.
	_equipment_change_in_progress = true
	var result := _equipment.unequip(slot_id) if remove else _equipment.equip(item_id)
	_equipment_change_in_progress = false
	var succeeded := bool(result.get("success", false))
	_set_feedback(String(result.get("message", "Equipment could not be changed.")), succeeded)
	_refresh_items()
	if succeeded:
		_play_ui_cue(&"sfx.inventory_unequip" if remove else &"sfx.inventory_equip")
		var slot_control := get_equipment_slot_control(slot_id)
		if slot_control != null:
			slot_control.play_equip_feedback(not remove)


func _play_ui_cue(cue_id: StringName) -> void:
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("play_ui"):
		audio_director.call("play_ui", cue_id)


func _refresh_equipment_slots() -> void:
	var occupied_count := 0
	var pip_map := {
		&"head": pip_head,
		&"weapon": pip_weapon,
		&"body": pip_body,
		&"accessory": pip_accessory,
	}
	for equip_slot: InventoryEquipmentSlot in _equipment_slots:
		var item_id := _equipment.get_equipped_item_id(equip_slot.slot_id) if _equipment != null else &""
		var is_occupied := item_id != &""
		if is_occupied:
			occupied_count += 1
		equip_slot.configure(item_id, _catalog.get_definition(item_id), _equipment != null)
		var pip: Panel = pip_map.get(equip_slot.slot_id, null)
		if pip != null and _pip_empty_style != null:
			pip.add_theme_stylebox_override("panel", _pip_filled_style if is_occupied else _pip_empty_style)

	if equipped_count_label != null:
		equipped_count_label.text = "%d / %d EQUIPPED" % [occupied_count, _equipment_slots.size()]
		equipped_count_label.add_theme_color_override(
			"font_color",
			Color(0.204, 0.435, 0.243, 1.0) if occupied_count > 0 else Color(0.451, 0.365, 0.255, 1.0)
		)


func _refresh_dump_controls() -> void:
	var slot := _get_selected_slot()
	dump_button.disabled = slot == null or slot.available_quantity <= 0 or int(dump_quantity.value) > slot.available_quantity or _player_owner == null
	_configure_focus_navigation()
	if visible and is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			var focused := vp.gui_get_focus_owner()
			if focused is BaseButton and (focused as BaseButton).disabled:
				_focus_selected_or_first()


func _on_dump_pressed() -> void:
	var slot := _get_selected_slot()
	if slot == null or _inventory == null:
		_set_feedback("Select an item first.", false)
		return
	var quantity := int(dump_quantity.value)
	if quantity <= 0 or not _inventory.has_available(slot.item_id, quantity):
		_set_feedback("That quantity is no longer available.", false)
		return
	if _player_owner == null or not is_instance_valid(_player_owner) or not _player_owner.is_inside_tree():
		_set_feedback("The world is unavailable.", false)
		return
	var world_parent := get_tree().current_scene
	if world_parent == null:
		_set_feedback("No world scene is available.", false)
		return
	var loot_scene := load(LOOT_SCENE_PATH) as PackedScene
	var loot := loot_scene.instantiate() as WorldLootContainer if loot_scene != null else null
	if loot == null:
		_set_feedback("Could not create world loot.", false)
		return
	var staged := InventoryModel.new()
	var add_result := staged.add(slot.item_id, quantity)
	if not add_result.success:
		loot.free()
		_set_feedback(add_result.message, false)
		return
	var receiver := _player_owner.get_node_or_null("InventoryPickupReceiver") as InventoryPickupReceiver
	var receiver_id := receiver.get_receiver_id() if receiver != null else &"player"
	loot.source_type = &"player_dump"
	var initialization := loot.initialize_loot(staged.get_save_data(), receiver_id)
	if not initialization.success:
		loot.free()
		_set_feedback(initialization.message, false)
		return
	loot.exclude_receiver(receiver_id, dump_source_exclusion_seconds)
	var removal := _inventory.remove(slot.item_id, quantity)
	if not removal.success:
		loot.free()
		_set_feedback(removal.message, false)
		return
	world_parent.add_child(loot)
	loot.global_position = _player_owner.global_position + dump_spawn_offset
	_set_feedback("Dumped %d × %s into the world." % [quantity, slot.definition.display_name if slot.definition != null else String(slot.item_id)], true)


func _mark_display_dirty() -> void:
	_display_dirty = true
	if visible and not _equipment_change_in_progress:
		_refresh_items()


func _connect_inventory_signals() -> void:
	if _inventory == null:
		return
	_inventory.item_quantity_changed.connect(_on_item_quantity_changed)
	_inventory.reservation_changed.connect(_on_reservation_changed)
	_inventory.inventory_reset.connect(_on_inventory_reset)


func _disconnect_inventory_signals() -> void:
	if _inventory == null:
		return
	for signal_name: StringName in [&"item_quantity_changed", &"reservation_changed", &"inventory_reset"]:
		var callback := Callable(self, "_on_%s" % String(signal_name))
		if _inventory.is_connected(signal_name, callback):
			_inventory.disconnect(signal_name, callback)


func _on_item_quantity_changed(_id: StringName, _total: int, _available: int, _reason: StringName) -> void:
	_mark_display_dirty()


func _on_reservation_changed(_id: StringName, _reason: StringName) -> void:
	_mark_display_dirty()


func _on_inventory_reset() -> void:
	_mark_display_dirty()


func _connect_player_signals() -> void:
	if _player_owner == null:
		return
	if _player_owner.has_signal(&"hunger_changed") and not _player_owner.is_connected(&"hunger_changed", _on_player_hunger_changed):
		_player_owner.connect(&"hunger_changed", _on_player_hunger_changed)
	if _equipment != null and not _equipment.equipment_changed.is_connected(_on_equipment_changed):
		_equipment.equipment_changed.connect(_on_equipment_changed)


func _disconnect_player_signals() -> void:
	if _player_owner != null and is_instance_valid(_player_owner) and _player_owner.has_signal(&"hunger_changed") and _player_owner.is_connected(&"hunger_changed", _on_player_hunger_changed):
		_player_owner.disconnect(&"hunger_changed", _on_player_hunger_changed)
	if _equipment != null and is_instance_valid(_equipment) and _equipment.equipment_changed.is_connected(_on_equipment_changed):
		_equipment.equipment_changed.disconnect(_on_equipment_changed)


func _on_player_hunger_changed(_current_hunger: float, _changed_by: float) -> void:
	if visible:
		_refresh_details(_get_selected_slot())


func _on_equipment_changed(
	_slot_id: StringName,
	_previous_item_id: StringName,
	_new_item_id: StringName
) -> void:
	_mark_display_dirty()


func _clear_slots() -> void:
	for child: Node in items_grid.get_children():
		items_grid.remove_child(child)
		child.queue_free()
	_slots.clear()


func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _sort_key(item_id: StringName, definition: ItemDefinition) -> String:
	if definition == null:
		return "zzz|%s" % String(item_id)
	return "%s|%s|%s" % [String(definition.trade_group), definition.display_name.to_lower(), String(item_id)]


func _has_slot(item_id: StringName) -> bool:
	return _slots.any(func(slot: InventoryItemSlot) -> bool: return slot.item_id == item_id)


func _get_selected_slot() -> InventoryItemSlot:
	for slot: InventoryItemSlot in _slots:
		if slot.item_id == _selected_item_id:
			return slot
	return null


func _focus_selected_or_first() -> void:
	if not visible:
		return
	call_deferred("_focus_current_slot")


func _focus_current_slot() -> void:
	if not visible:
		return
	var slot := _get_selected_slot()
	if slot == null and not _slots.is_empty():
		slot = _slots[0]
	if slot != null and is_instance_valid(slot) and slot.is_inside_tree():
		slot.grab_focus()
	elif head_slot != null and not head_slot.disabled:
		head_slot.grab_focus()
	elif close_button != null:
		close_button.grab_focus()


func _configure_focus_navigation() -> void:
	var selected := _get_selected_slot()
	var detail_controls := _get_detail_focus_controls()
	var first_detail: Control = detail_controls[0] if not detail_controls.is_empty() else close_button
	var last_detail: Control = detail_controls[-1] if not detail_controls.is_empty() else close_button
	var fallback_left: Control = selected if selected != null else (
		weapon_slot if not weapon_slot.disabled else close_button
	)
	var below_equipment: Control = selected if selected != null else close_button
	if not weapon_slot.disabled:
		head_slot.focus_neighbor_top = head_slot.get_path_to(close_button)
		head_slot.focus_neighbor_bottom = head_slot.get_path_to(weapon_slot)
		head_slot.focus_neighbor_left = head_slot.get_path_to(head_slot)
		head_slot.focus_neighbor_right = head_slot.get_path_to(body_slot)

		body_slot.focus_neighbor_top = body_slot.get_path_to(close_button)
		body_slot.focus_neighbor_bottom = body_slot.get_path_to(accessory_slot)
		body_slot.focus_neighbor_left = body_slot.get_path_to(head_slot)
		body_slot.focus_neighbor_right = body_slot.get_path_to(first_detail)

		weapon_slot.focus_neighbor_top = weapon_slot.get_path_to(head_slot)
		weapon_slot.focus_neighbor_bottom = weapon_slot.get_path_to(below_equipment)
		weapon_slot.focus_neighbor_left = weapon_slot.get_path_to(weapon_slot)
		weapon_slot.focus_neighbor_right = weapon_slot.get_path_to(accessory_slot)

		accessory_slot.focus_neighbor_top = accessory_slot.get_path_to(body_slot)
		accessory_slot.focus_neighbor_bottom = accessory_slot.get_path_to(below_equipment)
		accessory_slot.focus_neighbor_left = accessory_slot.get_path_to(weapon_slot)
		accessory_slot.focus_neighbor_right = accessory_slot.get_path_to(first_detail)

	for index in _slots.size():
		var slot := _slots[index]
		var column := index % items_grid.columns
		var next_index := index + 1
		slot.focus_neighbor_left = slot.get_path_to(_slots[index - 1] if column > 0 else slot)
		if next_index < _slots.size() and column < items_grid.columns - 1:
			slot.focus_neighbor_right = slot.get_path_to(_slots[next_index])
		else:
			slot.focus_neighbor_right = slot.get_path_to(first_detail)
		if index >= items_grid.columns:
			slot.focus_neighbor_top = slot.get_path_to(_slots[index - items_grid.columns])
		elif not weapon_slot.disabled:
			var split_col := int(ceil(float(items_grid.columns) * 0.5))
			slot.focus_neighbor_top = slot.get_path_to(weapon_slot if column < split_col else accessory_slot)
		else:
			slot.focus_neighbor_top = slot.get_path_to(close_button)
		if index + items_grid.columns < _slots.size():
			slot.focus_neighbor_bottom = slot.get_path_to(_slots[index + items_grid.columns])
		else:
			slot.focus_neighbor_bottom = slot.get_path_to(close_button)

	for index in detail_controls.size():
		var control := detail_controls[index]
		var previous: Control = (body_slot if not body_slot.disabled else fallback_left) if index == 0 else detail_controls[index - 1]
		var next: Control = close_button if index == detail_controls.size() - 1 else detail_controls[index + 1]
		control.focus_neighbor_top = control.get_path_to(previous)
		control.focus_neighbor_bottom = control.get_path_to(next)
		control.focus_neighbor_left = control.get_path_to(fallback_left)
		control.focus_neighbor_right = control.get_path_to(control)

	var left_from_close: Control = _slots[-1] if not _slots.is_empty() else (weapon_slot if not weapon_slot.disabled else fallback_left)
	close_button.focus_neighbor_top = close_button.get_path_to(last_detail)
	close_button.focus_neighbor_bottom = close_button.get_path_to(head_slot if not head_slot.disabled else (_slots[0] if not _slots.is_empty() else first_detail))
	close_button.focus_neighbor_left = close_button.get_path_to(left_from_close)
	close_button.focus_neighbor_right = close_button.get_path_to(close_button)


func _get_detail_focus_controls() -> Array[Control]:
	var controls: Array[Control] = []
	if consume_button.visible and not consume_button.disabled:
		controls.append(consume_button)
	if equipment_button.visible and not equipment_button.disabled:
		controls.append(equipment_button)
	if read_book_button != null and read_book_button.visible and not read_book_button.disabled:
		controls.append(read_book_button)
	controls.append(_get_quantity_focus_control())
	if not dump_button.disabled:
		controls.append(dump_button)
	return controls


func _focus_detail_control_before_quantity() -> void:
	var controls := _get_detail_focus_controls()
	var quantity_index := controls.find(_get_quantity_focus_control())
	if quantity_index > 0:
		_defer_focus(controls[quantity_index - 1])
	else:
		_defer_focus(_get_selected_slot() if _get_selected_slot() != null else close_button)


func _defer_focus(control: Control) -> void:
	if control != null:
		control.grab_focus.call_deferred()


func _get_quantity_focus_control() -> Control:
	return dump_quantity.get_line_edit()
