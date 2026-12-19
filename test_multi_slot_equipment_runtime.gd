extends SceneTree

const ScreenScene := preload("res://ui/inventory/player_inventory_screen.tscn")
const PlayerScene := preload("res://player/player.tscn")

var _failures: Array[String] = []


class EquipmentPlayerStub:
	extends Node2D

	@warning_ignore("unused_signal")
	signal hunger_changed(current_hunger: float, changed_by: float)

	var hunger: float = 20.0


func _initialize() -> void:
	await process_frame
	_test_multi_slot_catalog_and_reservations()
	_test_stat_aggregation_and_deltas()
	_test_multi_slot_save_reconciliation()
	await _test_player_runtime_stat_effects()
	await _test_multi_slot_inventory_ui()
	_finish()


func _test_multi_slot_catalog_and_reservations() -> void:
	var catalog := ItemCatalog.new()
	_expect(catalog.load_definitions(), "item catalog loads cleanly with multi-slot equipment")
	for item_id: StringName in [&"wooden_sword", &"leather_cap", &"padded_tunic", &"focus_charm"]:
		var definition := catalog.get_definition(item_id)
		_expect(definition != null, "catalog contains %s" % String(item_id))
		if definition != null:
			_expect(
				definition.equipment_profile != null and definition.equipment_profile.is_valid_profile(),
				"%s has a valid EquipmentProfile" % String(item_id)
			)

	var inventory := InventoryModel.new()
	inventory.add(&"wooden_sword", 1)
	inventory.add(&"leather_cap", 1)
	inventory.add(&"padded_tunic", 1)
	inventory.add(&"focus_charm", 1)

	var equipment := PlayerEquipmentComponent.new()
	equipment.bind_inventory(inventory)

	_expect(bool(equipment.equip(&"wooden_sword").get("success")), "weapon equips")
	_expect(bool(equipment.equip(&"leather_cap").get("success")), "head equips")
	_expect(bool(equipment.equip(&"padded_tunic").get("success")), "body equips")
	_expect(bool(equipment.equip(&"focus_charm").get("success")), "accessory equips")

	_expect(equipment.get_equipped_item_id(&"weapon") == &"wooden_sword", "weapon slot stores wooden_sword")
	_expect(equipment.get_equipped_item_id(&"head") == &"leather_cap", "head slot stores leather_cap")
	_expect(equipment.get_equipped_item_id(&"body") == &"padded_tunic", "body slot stores padded_tunic")
	_expect(equipment.get_equipped_item_id(&"accessory") == &"focus_charm", "accessory slot stores focus_charm")
	_expect(inventory.get_all_reservations().size() == 4, "each occupied slot owns its own reservation")
	_expect(
		inventory.get_reservation(PlayerEquipmentComponent.get_reservation_id(&"head")) == {"leather_cap": 1},
		"head slot uses stable player_equipment:head reservation"
	)
	_expect(equipment.is_equipped(&"leather_cap"), "is_equipped detects non-weapon slots")
	_expect(equipment.get_equipped_slot_for_item(&"focus_charm") == &"accessory", "slot lookup finds accessory")

	_expect(bool(equipment.unequip(&"head").get("success")), "head slot unequips independently")
	_expect(equipment.get_equipped_item_id(&"head") == &"", "head slot clears")
	_expect(equipment.get_equipped_item_id(&"body") == &"padded_tunic", "other slots remain equipped")
	_expect(inventory.get_all_reservations().size() == 3, "unequip releases only that slot reservation")

	_expect(bool(equipment.unequip_all().get("success")), "unequip_all succeeds")
	_expect(inventory.get_all_reservations().is_empty(), "unequip_all clears every equipment reservation")
	equipment.free()


func _test_stat_aggregation_and_deltas() -> void:
	var inventory := InventoryModel.new()
	inventory.add(&"wooden_sword", 1)
	inventory.add(&"leather_cap", 1)
	inventory.add(&"padded_tunic", 1)
	inventory.add(&"focus_charm", 1)

	var equipment := PlayerEquipmentComponent.new()
	equipment.bind_inventory(inventory)

	var pre_deltas := equipment.preview_stat_deltas(&"padded_tunic")
	_expect(not bool(pre_deltas.get("removing", true)), "preview_stat_deltas marks unequipped item as equip")
	_expect(is_equal_approx(float(pre_deltas.get("defense", 0.0)), 2.0), "padded_tunic preview shows +2 defense")
	_expect(is_equal_approx(float(pre_deltas.get("max_hp_bonus", 0.0)), 8.0), "padded_tunic preview shows +8 max hp")

	equipment.equip(&"wooden_sword")
	equipment.equip(&"leather_cap")
	equipment.equip(&"padded_tunic")
	equipment.equip(&"focus_charm")

	var totals := equipment.get_total_stat_bonuses()
	_expect(is_equal_approx(float(totals["max_hp_bonus"]), 12.0), "total max_hp_bonus sums head + body (12)")
	_expect(is_equal_approx(float(totals["max_mana_bonus"]), 50.0), "total max_mana_bonus reflects focus_charm (50)")
	_expect(is_equal_approx(float(totals["defense"]), 3.0), "total defense sums head + body (3)")
	_expect(is_equal_approx(float(totals["move_speed_bonus"]), 18.0), "total move_speed_bonus reflects focus_charm (18)")
	_expect(is_equal_approx(float(totals["mana_charge_bonus"]), 15.0), "total mana_charge_bonus reflects focus_charm (15)")
	_expect(is_equal_approx(float(totals["knockout_resistance"]), 0.15), "total knockout_resistance reflects leather_cap (0.15)")

	var melee_mods := equipment.get_attack_modifiers([&"melee"])
	_expect(is_equal_approx(float(melee_mods["damage_multiplier"]), 1.65), "melee damage stacks multiplicatively (1.5 * 1.1 = 1.65)")
	var ranged_mods := equipment.get_attack_modifiers([&"ranged"])
	_expect(is_equal_approx(float(ranged_mods["damage_multiplier"]), 1.0), "ranged attacks are unaffected by melee-only gear")

	var remove_deltas := equipment.preview_stat_deltas(&"padded_tunic")
	_expect(bool(remove_deltas.get("removing", false)), "preview_stat_deltas marks equipped item as unequip")
	_expect(is_equal_approx(float(remove_deltas.get("defense", 0.0)), -2.0), "unequip preview shows -2 defense")
	_expect(is_equal_approx(float(remove_deltas.get("max_hp_bonus", 0.0)), -8.0), "unequip preview shows -8 max hp")
	equipment.free()


func _test_multi_slot_save_reconciliation() -> void:
	var inventory := InventoryModel.new()
	inventory.add(&"wooden_sword", 1)
	inventory.add(&"leather_cap", 1)
	inventory.add(&"padded_tunic", 1)
	inventory.add(&"focus_charm", 1)

	var equipment := PlayerEquipmentComponent.new()
	equipment.bind_inventory(inventory)
	equipment.equip(&"wooden_sword")
	equipment.equip(&"leather_cap")
	equipment.equip(&"focus_charm")

	var inv_save := inventory.get_save_data()
	var equip_save := equipment.get_save_data()

	var restored_inv := InventoryModel.new()
	restored_inv.apply_save_data(inv_save)
	var restored_equip := PlayerEquipmentComponent.new()
	restored_equip.bind_inventory(restored_inv)
	_expect(bool(restored_equip.apply_save_data(equip_save).get("success")), "multi-slot save restores cleanly")
	_expect(restored_equip.get_equipped_item_id(&"weapon") == &"wooden_sword", "restored weapon matches")
	_expect(restored_equip.get_equipped_item_id(&"head") == &"leather_cap", "restored head matches")
	_expect(restored_equip.get_equipped_item_id(&"body") == &"", "empty body stays empty")
	_expect(restored_equip.get_equipped_item_id(&"accessory") == &"focus_charm", "restored accessory matches")
	_expect(restored_inv.get_all_reservations().size() == 3, "restored multi-slot reservations do not duplicate")

	# Legacy weapon-only save dict still works and clears other slots
	_expect(bool(restored_equip.apply_save_data({"weapon": "wooden_sword"}).get("success")), "legacy weapon-only save restores")
	_expect(restored_equip.get_equipped_item_id(&"weapon") == &"wooden_sword", "legacy save keeps weapon")
	_expect(restored_equip.get_equipped_item_id(&"head") == &"", "legacy save clears non-weapon slots")
	_expect(restored_inv.get_all_reservations().size() == 1, "legacy save releases stale non-weapon reservations")

	equipment.free()
	restored_equip.free()


func _test_player_runtime_stat_effects() -> void:
	var player := PlayerScene.instantiate() as Player
	root.add_child(player)
	await process_frame

	var base_max_hp := player.get_effective_max_hp()
	var base_max_mana := player.get_effective_max_mana()
	var base_speed := player.get_run_speed()
	var base_charge := player.get_effective_mana_charge_rate()

	var inv := player.get_inventory()
	inv.add(&"leather_cap", 1)
	inv.add(&"padded_tunic", 1)
	inv.add(&"focus_charm", 1)

	player.player_equipment.equip(&"leather_cap")
	player.player_equipment.equip(&"padded_tunic")
	player.player_equipment.equip(&"focus_charm")

	_expect(is_equal_approx(player.get_effective_max_hp(), base_max_hp + 12.0), "Player effective max HP includes head + body bonuses")
	_expect(is_equal_approx(player.get_effective_max_mana(), base_max_mana + 50.0), "Player effective max mana includes accessory bonus")
	_expect(is_equal_approx(player.get_run_speed(), base_speed + 18.0), "Player run speed includes accessory speed bonus")
	_expect(is_equal_approx(player.get_effective_mana_charge_rate(), base_charge + 15.0), "Player mana charge rate includes accessory bonus")

	# Full heal fills to boosted max HP, and defense reduces incoming damage
	player.full_heal()
	_expect(is_equal_approx(player.hp, base_max_hp + 12.0), "full_heal fills up to boosted max HP")
	var hp_before_hit := player.hp
	player.take_damage(5.0, Vector2.ZERO, null, 10.0)
	# Defense = 3.0 -> effective damage = 2.0; knockout resistance = 15% -> knockout = 8.5
	_expect(is_equal_approx(hp_before_hit - player.hp, 2.0), "defense reduces incoming damage (5 - 3 = 2)")
	_expect(is_equal_approx(player.knockout_amount, 8.5), "knockout_resistance reduces incoming knockout damage (10 * 0.85 = 8.5)")

	# Saving and restoring preserves HP above base max_hp when gear is equipped
	player.full_heal()
	var save_data := player.get_save_data()
	var loaded_player := PlayerScene.instantiate() as Player
	root.add_child(loaded_player)
	await process_frame
	loaded_player.apply_save_data(save_data)
	_expect(is_equal_approx(loaded_player.hp, base_max_hp + 12.0), "save/load preserves boosted HP ceiling from equipped armor")
	_expect(loaded_player.get_equipped_item_id(&"body") == &"padded_tunic", "save/load preserves equipped body slot")

	loaded_player.queue_free()
	player.queue_free()
	await process_frame


func _test_multi_slot_inventory_ui() -> void:
	var inventory := InventoryModel.new()
	inventory.add(&"wooden_sword", 1)
	inventory.add(&"leather_cap", 1)
	inventory.add(&"padded_tunic", 1)
	inventory.add(&"focus_charm", 1)

	var owner := EquipmentPlayerStub.new()
	root.add_child(owner)
	var equipment := PlayerEquipmentComponent.new()
	equipment.name = "PlayerEquipment"
	owner.add_child(equipment)
	equipment.bind_inventory(inventory)

	var screen := ScreenScene.instantiate() as PlayerInventoryScreen
	root.add_child(screen)
	screen.bind_inventory(inventory, owner)
	screen.open_screen()
	await process_frame

	var head_slot := screen.get_equipment_slot_control(&"head")
	var body_slot := screen.get_equipment_slot_control(&"body")
	var accessory_slot := screen.get_equipment_slot_control(&"accessory")
	_expect(head_slot != null and body_slot != null and accessory_slot != null, "UI exposes all 4 equipment slot controls")

	var cap_item := _find_slot(screen, &"leather_cap")
	var cap_payload := cap_item.get_equipment_drag_payload()
	_expect(bool(head_slot.call("_can_drop_data", Vector2.ZERO, cap_payload)), "head slot accepts leather_cap drag")
	_expect(not bool(body_slot.call("_can_drop_data", Vector2.ZERO, cap_payload)), "body slot rejects head-slot item")

	screen.call("_on_slot_inspected", cap_item)
	await process_frame
	_expect("If equipped:" in screen.details_label.text, "inspecting unequipped item shows stat comparison preview")
	_expect("DEF +1" in screen.details_label.text, "details preview shows defense bonus")

	head_slot.call("_drop_data", Vector2.ZERO, cap_payload)
	equipment.equip(&"wooden_sword")
	equipment.equip(&"padded_tunic")
	equipment.equip(&"focus_charm")
	await process_frame
	await process_frame

	_expect(head_slot.equipped_item_id == &"leather_cap", "head slot UI displays leather_cap")
	_expect(body_slot.equipped_item_id == &"padded_tunic", "body slot UI displays padded_tunic")
	_expect(accessory_slot.equipped_item_id == &"focus_charm", "accessory slot UI displays focus_charm")
	_expect("ATK ×1.65" in screen.loadout_stats_label.text, "loadout stats bar displays stacked melee ATK multiplier")
	_expect("DEF +3" in screen.loadout_stats_label.text, "loadout stats bar displays aggregated defense")
	_expect("HP +12" in screen.loadout_stats_label.text, "loadout stats bar displays aggregated max HP")
	_expect("MP +50" in screen.loadout_stats_label.text, "loadout stats bar displays aggregated max mana")
	_expect("SPD +18" in screen.loadout_stats_label.text, "loadout stats bar displays aggregated speed")

	var panel := screen.get_node("Center/Panel") as Control
	_expect(panel.size.x <= 754.0 and panel.size.y <= 496.0, "multi-slot equipment screen fits 754x496 PC viewport")

	screen.free()
	owner.free()


func _find_slot(screen: PlayerInventoryScreen, item_id: StringName) -> InventoryItemSlot:
	for child: Node in screen.items_grid.get_children():
		if child is InventoryItemSlot and child.item_id == item_id:
			return child
	return null


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("MULTI_SLOT_EQUIPMENT_RUNTIME_OK")
		quit(0)
		return
	for failure: String in _failures:
		push_error(failure)
	quit(1)
