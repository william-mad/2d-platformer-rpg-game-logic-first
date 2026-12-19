class_name PlayerEquipmentComponent
extends Node

signal equipment_changed(slot_id: StringName, previous_item_id: StringName, new_item_id: StringName)

const WEAPON_SLOT: StringName = &"weapon"
const HEAD_SLOT: StringName = &"head"
const BODY_SLOT: StringName = &"body"
const ACCESSORY_SLOT: StringName = &"accessory"

const SUPPORTED_SLOTS: Array[StringName] = [
	WEAPON_SLOT,
	HEAD_SLOT,
	BODY_SLOT,
	ACCESSORY_SLOT,
]

const SLOT_LABELS: Dictionary = {
	WEAPON_SLOT: "WEAPON",
	HEAD_SLOT: "HEAD",
	BODY_SLOT: "BODY",
	ACCESSORY_SLOT: "ACCESSORY",
}

const WEAPON_RESERVATION_ID: StringName = &"player_equipment:weapon"
const RESERVATION_PREFIX: String = "player_equipment:"

var _inventory: InventoryModel
var _catalog := ItemCatalog.new()
var _equipped_by_slot: Dictionary = {}


func _init() -> void:
	for slot_id: StringName in SUPPORTED_SLOTS:
		_equipped_by_slot[slot_id] = &""


static func is_supported_slot(slot_id: StringName) -> bool:
	return slot_id in SUPPORTED_SLOTS


static func get_reservation_id(slot_id: StringName) -> StringName:
	return StringName("%s%s" % [RESERVATION_PREFIX, String(slot_id)])


static func get_slot_label(slot_id: StringName) -> String:
	return String(SLOT_LABELS.get(slot_id, String(slot_id).to_upper()))


func bind_inventory(inventory: InventoryModel) -> void:
	_inventory = inventory
	if not _catalog.load_definitions():
		push_warning("Player equipment catalog errors: %s" % str(_catalog.get_validation_errors()))


func is_bound_to(inventory: InventoryModel) -> bool:
	return inventory != null and _inventory == inventory


func can_equip(item_id: StringName) -> Dictionary:
	if _inventory == null:
		return _failed("inventory_unavailable", "Player inventory is unavailable.")
	var normalized_id := StringName(String(item_id).strip_edges())
	var definition := _catalog.get_definition(normalized_id)
	if definition == null:
		return _failed("item_not_found", "Item definition was not found.")
	var profile := definition.equipment_profile
	if profile == null or not profile.is_valid_profile():
		return _failed("not_equipment", "Item has no valid equipment profile.")
	if not is_supported_slot(profile.slot_id):
		return _failed("unsupported_slot", "Equipment slot '%s' is not supported." % String(profile.slot_id))
	if normalized_id == get_equipped_item_id(profile.slot_id):
		return _succeeded("Item is already equipped.")
	if not _inventory.has_available(normalized_id, 1):
		return _failed("item_unavailable", "No available copy can be equipped.")
	return _succeeded("Item can be equipped.")


func equip(item_id: StringName) -> Dictionary:
	var check := can_equip(item_id)
	if not bool(check.get("success", false)):
		return check
	var new_item_id := StringName(String(item_id).strip_edges())
	var definition := _catalog.get_definition(new_item_id)
	var slot_id := definition.equipment_profile.slot_id
	var reservation_id := get_reservation_id(slot_id)
	var previous_item_id := get_equipped_item_id(slot_id)
	if new_item_id == previous_item_id:
		return check

	var previous_had_reservation := _inventory.has_reservation(reservation_id)
	if previous_had_reservation:
		var release_result := _inventory.release_reservation(reservation_id)
		if not release_result.success:
			return _failed("release_failed", release_result.message)

	var reserve_result := _inventory.reserve_items(reservation_id, {new_item_id: 1})
	if not reserve_result.success:
		if previous_item_id != &"" and previous_had_reservation:
			var restore_result := _inventory.reserve_items(
				reservation_id, {previous_item_id: 1}
			)
			if not restore_result.success:
				_equipped_by_slot[slot_id] = &""
				equipment_changed.emit(slot_id, previous_item_id, &"")
				return _failed(
					"rollback_failed",
					"New equipment reservation failed and the previous reservation could not be restored."
				)
		return _failed("reserve_failed", reserve_result.message)

	_equipped_by_slot[slot_id] = new_item_id
	equipment_changed.emit(slot_id, previous_item_id, new_item_id)
	return _succeeded("%s equipped." % definition.display_name)


func unequip(slot_id: StringName) -> Dictionary:
	if not is_supported_slot(slot_id):
		return _failed("unsupported_slot", "Equipment slot '%s' is not supported." % String(slot_id))
	if _inventory == null:
		return _failed("inventory_unavailable", "Player inventory is unavailable.")
	var reservation_id := get_reservation_id(slot_id)
	var previous_item_id := get_equipped_item_id(slot_id)
	if previous_item_id == &"":
		if _inventory.has_reservation(reservation_id):
			var stale_release_result := _inventory.release_reservation(reservation_id)
			if not stale_release_result.success:
				return _failed("release_failed", stale_release_result.message)
		return _succeeded("%s slot is already empty." % String(slot_id).capitalize())

	if _inventory.has_reservation(reservation_id):
		var release_result := _inventory.release_reservation(reservation_id)
		if not release_result.success:
			return _failed("release_failed", release_result.message)
	_equipped_by_slot[slot_id] = &""
	equipment_changed.emit(slot_id, previous_item_id, &"")
	return _succeeded("%s unequipped." % String(slot_id).capitalize())


func unequip_all() -> Dictionary:
	if _inventory == null:
		return _failed("inventory_unavailable", "Player inventory is unavailable.")
	for slot_id: StringName in SUPPORTED_SLOTS:
		var result := unequip(slot_id)
		if not bool(result.get("success", false)):
			return result
	return _succeeded("All equipment unequipped.")


func get_equipped_item_id(slot_id: StringName) -> StringName:
	if not is_supported_slot(slot_id):
		return &""
	return _equipped_by_slot.get(slot_id, &"")


func get_equipped_profile(slot_id: StringName) -> EquipmentProfile:
	var item_id := get_equipped_item_id(slot_id)
	if item_id == &"":
		return null
	var definition := _catalog.get_definition(item_id)
	return definition.equipment_profile if definition != null else null


func get_equipped_slot_for_item(item_id: StringName) -> StringName:
	var normalized_id := StringName(String(item_id).strip_edges())
	if normalized_id == &"":
		return &""
	for slot_id: StringName in SUPPORTED_SLOTS:
		if get_equipped_item_id(slot_id) == normalized_id:
			return slot_id
	return &""


func get_all_equipped_items() -> Dictionary:
	var result: Dictionary = {}
	for slot_id: StringName in SUPPORTED_SLOTS:
		result[slot_id] = get_equipped_item_id(slot_id)
	return result


func is_equipped(item_id: StringName) -> bool:
	return get_equipped_slot_for_item(item_id) != &""


func get_total_stat_bonuses() -> Dictionary:
	var totals := {
		"max_hp_bonus": 0.0,
		"max_mana_bonus": 0.0,
		"defense": 0.0,
		"move_speed_bonus": 0.0,
		"mana_charge_bonus": 0.0,
		"knockout_resistance": 0.0,
	}
	for slot_id: StringName in SUPPORTED_SLOTS:
		var profile := get_equipped_profile(slot_id)
		if profile == null or not profile.is_valid_profile():
			continue
		totals["max_hp_bonus"] = float(totals["max_hp_bonus"]) + profile.max_hp_bonus
		totals["max_mana_bonus"] = float(totals["max_mana_bonus"]) + profile.max_mana_bonus
		totals["defense"] = float(totals["defense"]) + profile.defense
		totals["move_speed_bonus"] = float(totals["move_speed_bonus"]) + profile.move_speed_bonus
		totals["mana_charge_bonus"] = float(totals["mana_charge_bonus"]) + profile.mana_charge_bonus
		totals["knockout_resistance"] = clampf(
			float(totals["knockout_resistance"]) + profile.knockout_resistance,
			0.0,
			0.9
		)
	return totals


func get_attack_modifiers(attack_tags: Array[StringName]) -> Dictionary:
	var damage_multiplier := 1.0
	var knockout_multiplier := 1.0
	for slot_id: StringName in SUPPORTED_SLOTS:
		var profile := get_equipped_profile(slot_id)
		if profile == null or not profile.is_valid_profile():
			continue
		if not profile.applies_to_attack(attack_tags):
			continue
		damage_multiplier *= profile.damage_multiplier
		knockout_multiplier *= profile.knockout_multiplier
	return {
		"damage_multiplier": damage_multiplier,
		"knockout_multiplier": knockout_multiplier,
	}


func preview_stat_deltas(item_id: StringName) -> Dictionary:
	var normalized_id := StringName(String(item_id).strip_edges())
	var definition := _catalog.get_definition(normalized_id)
	if definition == null or definition.equipment_profile == null or not definition.equipment_profile.is_valid_profile():
		return {}
	var candidate := definition.equipment_profile
	if not is_supported_slot(candidate.slot_id):
		return {}

	var removing := is_equipped(normalized_id)
	var current_profile := get_equipped_profile(candidate.slot_id)
	var before_hp := current_profile.max_hp_bonus if current_profile != null else 0.0
	var before_mp := current_profile.max_mana_bonus if current_profile != null else 0.0
	var before_def := current_profile.defense if current_profile != null else 0.0
	var before_spd := current_profile.move_speed_bonus if current_profile != null else 0.0
	var before_charge := current_profile.mana_charge_bonus if current_profile != null else 0.0
	var before_ko_res := current_profile.knockout_resistance if current_profile != null else 0.0
	var before_dmg := current_profile.damage_multiplier if current_profile != null else 1.0
	var before_ko := current_profile.knockout_multiplier if current_profile != null else 1.0

	var after_hp := 0.0 if removing else candidate.max_hp_bonus
	var after_mp := 0.0 if removing else candidate.max_mana_bonus
	var after_def := 0.0 if removing else candidate.defense
	var after_spd := 0.0 if removing else candidate.move_speed_bonus
	var after_charge := 0.0 if removing else candidate.mana_charge_bonus
	var after_ko_res := 0.0 if removing else candidate.knockout_resistance
	var after_dmg := 1.0 if removing else candidate.damage_multiplier
	var after_ko := 1.0 if removing else candidate.knockout_multiplier

	return {
		"removing": removing,
		"max_hp_bonus": after_hp - before_hp,
		"max_mana_bonus": after_mp - before_mp,
		"defense": after_def - before_def,
		"move_speed_bonus": after_spd - before_spd,
		"mana_charge_bonus": after_charge - before_charge,
		"knockout_resistance": after_ko_res - before_ko_res,
		"damage_multiplier": after_dmg - before_dmg,
		"knockout_multiplier": after_ko - before_ko,
	}


func get_save_data() -> Dictionary:
	var save_data: Dictionary = {}
	for slot_id: StringName in SUPPORTED_SLOTS:
		save_data[String(slot_id)] = String(get_equipped_item_id(slot_id))
	return save_data


func apply_save_data(data: Dictionary) -> Dictionary:
	if _inventory == null:
		return _failed("inventory_unavailable", "Player inventory is unavailable.")
	var first_error: Dictionary = {}
	for slot_id: StringName in SUPPORTED_SLOTS:
		var slot_result := _apply_slot_save_data(slot_id, data)
		if not bool(slot_result.get("success", false)) and first_error.is_empty():
			first_error = slot_result
	if not first_error.is_empty():
		return first_error
	return _succeeded("Equipment restored.")


func _apply_slot_save_data(slot_id: StringName, data: Dictionary) -> Dictionary:
	var key := String(slot_id)
	var reservation_id := get_reservation_id(slot_id)
	var previous_item_id := get_equipped_item_id(slot_id)
	var saved_item_id: StringName = &""
	if data.has(key) and (typeof(data[key]) == TYPE_STRING or typeof(data[key]) == TYPE_STRING_NAME):
		saved_item_id = StringName(String(data[key]).strip_edges())

	var reservation_is_exact := false
	if _inventory.has_reservation(reservation_id):
		var reservation := _inventory.get_reservation(reservation_id)
		reservation_is_exact = (
			saved_item_id != &""
			and reservation.size() == 1
			and int(reservation.get(String(saved_item_id), 0)) == 1
		)
		if not reservation_is_exact:
			_inventory.release_reservation(reservation_id)

	if saved_item_id == &"" or not _is_valid_owned_equipment(saved_item_id, slot_id):
		_equipped_by_slot[slot_id] = &""
		_emit_change_if_needed(slot_id, previous_item_id)
		return _succeeded("%s slot restored empty." % key.capitalize())

	if not reservation_is_exact:
		var reserve_result := _inventory.reserve_items(
			reservation_id, {saved_item_id: 1}
		)
		if not reserve_result.success:
			_equipped_by_slot[slot_id] = &""
			_emit_change_if_needed(slot_id, previous_item_id)
			return _failed("reconcile_failed", reserve_result.message)

	_equipped_by_slot[slot_id] = saved_item_id
	_emit_change_if_needed(slot_id, previous_item_id)
	return _succeeded("%s restored." % key.capitalize())


func _is_valid_owned_equipment(item_id: StringName, slot_id: StringName) -> bool:
	var definition := _catalog.get_definition(item_id)
	return (
		definition != null
		and definition.equipment_profile != null
		and definition.equipment_profile.is_valid_profile()
		and definition.equipment_profile.slot_id == slot_id
		and _inventory.get_quantity(item_id) >= 1
	)


func _emit_change_if_needed(slot_id: StringName, previous_item_id: StringName) -> void:
	var current_item_id := get_equipped_item_id(slot_id)
	if previous_item_id != current_item_id:
		equipment_changed.emit(slot_id, previous_item_id, current_item_id)


func _succeeded(message: String) -> Dictionary:
	return {"success": true, "reason": "", "message": message}


func _failed(reason: String, message: String) -> Dictionary:
	return {"success": false, "reason": reason, "message": message}
