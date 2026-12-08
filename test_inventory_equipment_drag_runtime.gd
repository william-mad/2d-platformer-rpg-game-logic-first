extends SceneTree

const ScreenScene := preload("res://ui/inventory/player_inventory_screen.tscn")
const ItemSlotScene := preload("res://ui/inventory/inventory_item_slot.tscn")

var _failures: Array[String] = []


class EquipmentPlayerStub:
	extends Node2D
	var hunger: float = 50.0
	var dead: bool = false

	func apply_hunger_delta(delta: float) -> void:
		hunger = clampf(hunger + delta, 0.0, 100.0)


func _initialize() -> void:
	await process_frame
	var inventory := InventoryModel.new()
	inventory.add(&"wooden_sword", 1)
	inventory.add(&"cooked_slime_meat", 2)
	var player_owner := EquipmentPlayerStub.new()
	root.add_child(player_owner)
	var equipment := PlayerEquipmentComponent.new()
	equipment.name = "PlayerEquipment"
	player_owner.add_child(equipment)
	equipment.bind_inventory(inventory)
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 100
	root.add_child(ui_layer)
	var screen := ScreenScene.instantiate() as PlayerInventoryScreen
	ui_layer.add_child(screen)
	screen.bind_inventory(inventory, player_owner)
	screen.open_screen()
	await process_frame
	var target := screen.get_node("%WeaponSlot") as InventoryEquipmentSlot
	_expect(target != null and not target.disabled, "weapon equipment target is visible and enabled")
	_expect(target.equipped_item_id == &"", "equipment target starts empty")
	await _test_pointer_controls(screen, equipment)
	var sword := _find_slot(screen, &"wooden_sword")
	var food := _find_slot(screen, &"cooked_slime_meat")
	_expect(food.get_equipment_drag_payload().is_empty(), "food cannot begin equipment dragging")
	var payload := sword.get_equipment_drag_payload()
	_expect(not payload.is_empty(), "owned sword produces an equipment drag payload")
	_expect(bool(target.call("_can_drop_data", Vector2.ZERO, payload)), "weapon slot accepts an available owned sword")
	_expect(not screen.can_drop_equipment(&"armor", payload), "weapon cannot be dropped into a different slot")
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, "wooden_sword")), "malformed drag payload is rejected")
	var other_inventory := InventoryModel.new()
	other_inventory.add(&"wooden_sword", 1)
	var foreign := payload.duplicate()
	foreign["inventory"] = other_inventory
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, foreign)), "another inventory cannot donate an item through drag data")
	var fake_food := payload.duplicate()
	fake_food["item_id"] = &"cooked_slime_meat"
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, fake_food)), "drop validates actual equipment profile, not just payload type")

	var merchant_slot := ItemSlotScene.instantiate() as InventoryItemSlot
	root.add_child(merchant_slot)
	merchant_slot.configure(sword.item_id, sword.definition, 1, 1, 0)
	_expect(merchant_slot.get_equipment_drag_payload().is_empty(), "shared merchant-style slots do not enable player equipment dragging")
	merchant_slot.free()

	# Test the actual drop callback and the visible slot's pressed signal. Both
	# paths must use reservations, not copy/remove inventory items themselves.
	target.call("_drop_data", Vector2.ZERO, payload)
	_expect(equipment.is_equipped(&"wooden_sword"), "dropping the sword equips it")
	_expect(target.equipped_item_id == &"wooden_sword", "drop immediately updates equipment display")
	_expect(inventory.get_quantity(&"wooden_sword") == 1, "equip does not duplicate or consume the owned sword")
	_expect(inventory.get_available_quantity(&"wooden_sword") == 0, "equipped sword is reserved")
	_expect(_find_slot(screen, &"wooden_sword").reserved_label.text == "E", "backpack marks the equipped sword")
	_expect(not inventory.remove(&"wooden_sword", 1).success, "equipped item cannot be consumed or dumped")
	target.call("_drop_data", Vector2.ZERO, payload)
	_expect(inventory.get_all_reservations().size() == 1, "repeated drop is idempotent")
	target.pressed.emit()
	_expect(not equipment.is_equipped(&"wooden_sword"), "clicking an occupied equipment slot unequips")
	_expect(inventory.get_available_quantity(&"wooden_sword") == 1, "unequip restores the same copy")
	target.pressed.emit()
	_expect(equipment.is_equipped(&"wooden_sword"), "clicking empty equipment slot equips the selected weapon")
	(screen.get_node("%EquipmentButton") as Button).pressed.emit()
	_expect(not equipment.is_equipped(&"wooden_sword"), "details action remains a clickable unequip alternative")

	inventory.reserve_items(&"test_other_use", {&"wooden_sword": 1})
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, payload)), "reservation acquired during drag rejects the stale payload")
	target.call("_drop_data", Vector2.ZERO, payload)
	_expect(not equipment.is_equipped(&"wooden_sword"), "rejected drop does not equip a reserved item")
	inventory.release_reservation(&"test_other_use")
	inventory.remove(&"wooden_sword", 1)
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, payload)), "removed item cannot be equipped from stale drag data")
	inventory.add(&"wooden_sword", 1)
	target.call("_drop_data", Vector2.ZERO, payload)
	food = _find_slot(screen, &"cooked_slime_meat")
	screen.call("_on_slot_inspected", food)
	(screen.get_node("%ConsumeButton") as Button).pressed.emit()
	_expect(inventory.get_quantity(&"cooked_slime_meat") == 1, "food consumption still removes exactly one item")
	_expect(equipment.is_equipped(&"wooden_sword") and target.equipped_item_id == &"wooden_sword", "inventory consumption leaves equipment model and display synchronized")
	screen.call("_on_slot_inspected", _find_slot(screen, &"wooden_sword"))
	await process_frame
	await process_frame
	var panel := screen.get_node("Center/Panel") as Control
	_expect(panel.size.x <= 754.0 and panel.size.y <= 496.0, "equipment panel retains PC viewport fit")
	if "--capture-equipment" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/inventory_equipment_preview.png")
	screen.close_screen()
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, payload)), "hidden inventory cannot accept equipment drops")
	screen.bind_inventory(other_inventory, player_owner)
	screen.open_screen()
	_expect(not bool(target.call("_can_drop_data", Vector2.ZERO, payload)), "old inventory payload is invalid after rebinding")
	screen.free()
	ui_layer.free()
	player_owner.free()
	await process_frame
	if _failures.is_empty():
		print("INVENTORY_EQUIPMENT_DRAG_RUNTIME_OK")
		quit(0)
	else:
		for failure: String in _failures:
			push_error(failure)
		quit(1)


func _find_slot(screen: PlayerInventoryScreen, item_id: StringName) -> InventoryItemSlot:
	for child: Node in screen.items_grid.get_children():
		if child is InventoryItemSlot and child.item_id == item_id:
			return child
	return null


func _test_pointer_controls(screen: PlayerInventoryScreen, equipment: PlayerEquipmentComponent) -> void:
	# Exercise Godot's real Control drag pipeline, not only our callback methods:
	# press the backpack tile, cross the drag threshold, then release over WEAPON.
	await process_frame
	var sword := _find_slot(screen, &"wooden_sword")
	var start := sword.get_global_rect().get_center()
	var destination := screen.weapon_slot.get_global_rect().get_center()
	_pointer_motion(start, Vector2.ZERO, false)
	_pointer_button(start, true)
	_pointer_motion(start + Vector2(24, 0), Vector2(24, 0), true)
	await process_frame
	_expect(root.gui_is_dragging(), "mouse movement starts a native equipment drag")
	_pointer_motion(destination, destination - start - Vector2(24, 0), true)
	await process_frame
	_pointer_button(destination, false)
	await process_frame
	_expect(equipment.is_equipped(&"wooden_sword"), "mouse drag and release over WEAPON equips the sword")
	_expect(not root.gui_is_dragging(), "successful drop ends the native drag")
	_pointer_button(destination, true)
	_pointer_button(destination, false)
	await process_frame
	_expect(not equipment.is_equipped(&"wooden_sword"), "mouse clicking the occupied weapon slot unequips")
	_pointer_motion(Vector2(1, 1), Vector2.ZERO, false)


func _pointer_motion(at: Vector2, relative: Vector2, held: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)


func _pointer_button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
