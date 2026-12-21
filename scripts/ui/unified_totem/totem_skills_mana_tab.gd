class_name TotemSkillsManaTab
extends RefCounted

const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")

## Dev panel for Mana Bar awakening/sealing, individual abilities grouped by branch,
## spell books, ability points, XP, vitals, and starter/all equipment.

const BRANCH_ORDER: Array[StringName] = [
	&"mana_core",
	&"mana_control",
	&"earth_magic",
	&"fire_magic",
	&"agility",
	&"stealth",
	&"rope_craft",
	&"social_trade",
]

const BRANCH_LABELS: Dictionary = {
	&"mana_core": "Mana Core",
	&"mana_control": "Mana Control",
	&"earth_magic": "Earth Magic",
	&"fire_magic": "Fire Magic",
	&"agility": "Agility & Guard",
	&"stealth": "Stealth",
	&"rope_craft": "Rope Craft",
	&"social_trade": "Social & Trade",
}

const STARTER_EQUIPMENT_IDS: Array[StringName] = [
	&"wooden_sword",
	&"leather_cap",
	&"padded_tunic",
	&"focus_charm",
]

var host: Node
var root_control: Control

var _summary_label: Label
var _mana_toggle_button: Button
var _vitals_label: Label
var _domain_option: OptionButton
var _domain_keys: Array[StringName] = []
var _abilities_container: VBoxContainer
var _ability_buttons: Dictionary = {}


func build(owner_host: Node) -> Control:
	host = owner_host
	var page := ThemeHelper.make_scroll_page("SkillsManaTabScroll")
	root_control = page["scroll"] as Control
	var content := page["content"] as VBoxContainer

	content.add_child(_build_mana_progression_card())
	content.add_child(_build_vitals_equipment_card())
	content.add_child(_build_abilities_card())

	_rebuild_ability_buttons()
	refresh()
	return root_control


func refresh() -> void:
	_refresh_progression_summary()
	_refresh_vitals_summary()
	_refresh_ability_button_states()


func get_primary_focus_control() -> Control:
	return _mana_toggle_button


func hide_popups() -> void:
	if _domain_option != null:
		var popup := _domain_option.get_popup()
		if popup != null and popup.visible:
			popup.hide()


# Public Dev Actions (callable from UI and headless tests) --------------------

func set_mana_awakened(awakened: bool) -> bool:
	var progression := _get_progression()
	if progression == null:
		_notify("ProgressionSystem unavailable", false)
		return false

	if progression.has_method("dev_set_mana_awakened"):
		progression.call("dev_set_mana_awakened", awakened)
	else:
		var unlocked_dict = progression.get("unlocked_ability_ids")
		if unlocked_dict is Dictionary:
			if awakened:
				unlocked_dict[String(ProgressionIds.ABILITY_BASIC_MAGIC)] = true
			else:
				unlocked_dict.erase(String(ProgressionIds.ABILITY_BASIC_MAGIC))

	var player := _resolve_player()
	if player != null:
		if awakened:
			if player.has_method("get_effective_max_mana"):
				player.set("mana_2_amount", float(player.call("get_effective_max_mana")))
		else:
			if "mana_amount" in player:
				player.set("mana_amount", 0.0)
			if "mana_2_amount" in player:
				player.set("mana_2_amount", 0.0)
		if player.has_method("sync_stats_to_hud"):
			player.call("sync_stats_to_hud")

	var hud := _get_player_hud()
	if hud != null and hud.has_method("set_mana_locked"):
		hud.call("set_mana_locked", not awakened, awakened)

	refresh()
	_notify("Mana Bar %s" % ("AWAKENED (full reserve)" if awakened else "SEALED"), true)
	return true


func toggle_mana_awakened() -> bool:
	var progression := _get_progression()
	var currently_awakened := progression != null and progression.has_method("is_mana_awakened") and bool(progression.call("is_mana_awakened"))
	return set_mana_awakened(not currently_awakened)


func set_ability_unlocked(ability_id: StringName, unlocked: bool) -> bool:
	var progression := _get_progression()
	if progression == null:
		_notify("ProgressionSystem unavailable", false)
		return false

	var ok := false
	if progression.has_method("dev_set_ability_unlocked"):
		ok = bool(progression.call("dev_set_ability_unlocked", ability_id, unlocked))
	elif unlocked and progression.has_method("unlock_ability"):
		ok = bool(progression.call("unlock_ability", ability_id))

	var player := _resolve_player()
	if player != null and player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	var hud := _get_player_hud()
	if hud != null and hud.has_method("_sync_mana_lock_from_progression"):
		hud.call("_sync_mana_lock_from_progression", false)

	refresh()
	var def := _get_ability_def(ability_id)
	var label_name := def.display_name if (def != null and not def.display_name.is_empty()) else String(ability_id)
	_notify("%s: %s" % [label_name, "UNLOCKED" if unlocked else "LOCKED"], true)
	return ok


func toggle_ability(ability_id: StringName) -> bool:
	var progression := _get_progression()
	if progression == null:
		return false
	var is_unlocked := progression.has_method("is_ability_unlocked") and bool(progression.call("is_ability_unlocked", ability_id))
	return set_ability_unlocked(ability_id, not is_unlocked)


func unlock_all_abilities() -> int:
	var progression := _get_progression()
	if progression == null:
		_notify("ProgressionSystem unavailable", false)
		return 0
	var count := 0
	if progression.has_method("dev_unlock_all_abilities"):
		count = int(progression.call("dev_unlock_all_abilities"))
	var player := _resolve_player()
	if player != null:
		if player.has_method("get_effective_max_mana"):
			player.set("mana_2_amount", float(player.call("get_effective_max_mana")))
		if player.has_method("sync_stats_to_hud"):
			player.call("sync_stats_to_hud")
	refresh()
	_notify("Unlocked all abilities & tomes (+%d new)" % count, true)
	return count


func reset_progression() -> bool:
	var progression := _get_progression()
	if progression == null:
		_notify("ProgressionSystem unavailable", false)
		return false
	if progression.has_method("reset_progression"):
		progression.call("reset_progression", true)
	var player := _resolve_player()
	if player != null and player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Progression reset to fresh state", true)
	return true


func discover_all_books() -> int:
	var progression := _get_progression()
	if progression == null:
		_notify("ProgressionSystem unavailable", false)
		return 0
	var count := 0
	if progression.has_method("dev_discover_all_books"):
		count = int(progression.call("dev_discover_all_books"))
	refresh()
	_notify("Discovered all spell tomes (+%d new)" % count, true)
	return count


func add_ability_points(amount: int) -> bool:
	var progression := _get_progression()
	if progression == null or not progression.has_method("add_ability_points"):
		_notify("ProgressionSystem unavailable", false)
		return false
	var ok := bool(progression.call("add_ability_points", amount, &"dev_totem"))
	refresh()
	_notify("Added +%d Ability Point(s)" % amount, ok)
	return ok


func add_global_xp(amount: int) -> bool:
	var progression := _get_progression()
	if progression == null or not progression.has_method("add_global_xp"):
		_notify("ProgressionSystem unavailable", false)
		return false
	var ok := bool(progression.call("add_global_xp", amount, &"dev_totem", {}))
	var player := _resolve_player()
	if player != null and player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Added +%d Global XP" % amount, ok)
	return ok


func add_selected_skill_xp(amount: int, domain_override: StringName = &"") -> bool:
	var progression := _get_progression()
	if progression == null or not progression.has_method("add_skill_xp"):
		_notify("ProgressionSystem unavailable", false)
		return false
	var domain_id := domain_override
	if domain_id == &"" and _domain_option != null and _domain_option.selected >= 0 and _domain_option.selected < _domain_keys.size():
		domain_id = _domain_keys[_domain_option.selected]
	if domain_id == &"":
		_notify("No skill domain selected", false)
		return false
	var ok := bool(progression.call("add_skill_xp", domain_id, amount, &"dev_totem", {}))
	refresh()
	_notify("Added +%d %s XP" % [amount, String(domain_id).capitalize()], ok)
	return ok


func set_player_hp_ratio(ratio: float, absolute_min: float = 0.0) -> bool:
	var player := _resolve_player()
	if player == null:
		_notify("No active player found", false)
		return false
	var max_hp := float(player.call("get_effective_max_hp")) if player.has_method("get_effective_max_hp") else float(player.get("max_hp"))
	var target := maxf(max_hp * clampf(ratio, 0.0, 1.0), absolute_min)
	player.set("hp", target)
	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Player HP set to %.0f / %.0f" % [target, max_hp], true)
	return true


func set_player_mana_ratio(ratio: float) -> bool:
	var player := _resolve_player()
	if player == null:
		_notify("No active player found", false)
		return false
	if player.has_method("is_mana_awakened") and not bool(player.call("is_mana_awakened")):
		set_mana_awakened(true)
	var max_mana := float(player.call("get_effective_max_mana")) if player.has_method("get_effective_max_mana") else float(player.get("max_mana"))
	var target := max_mana * clampf(ratio, 0.0, 1.0)
	player.set("mana_2_amount", target)
	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Player Mana set to %.0f / %.0f" % [target, max_mana], true)
	return true


func set_player_hunger(value: float) -> bool:
	var player := _resolve_player()
	if player == null or not ("hunger" in player):
		_notify("No active player found", false)
		return false
	var target := clampf(value, 0.0, 100.0)
	player.set("hunger", target)
	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Player Hunger set to %.0f%%" % target, true)
	return true


func set_player_sleepiness(value: float) -> bool:
	var player := _resolve_player()
	if player == null or not ("sleep_need" in player):
		_notify("No active player found", false)
		return false
	var target := clampf(value, 0.0, 100.0)
	player.set("sleep_need", target)
	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Player Sleepiness set to %.0f%%" % target, true)
	return true


func full_restore_player() -> bool:
	var player := _resolve_player()
	if player == null:
		_notify("No active player found", false)
		return false
	if player.has_method("get_effective_max_hp"):
		player.set("hp", float(player.call("get_effective_max_hp")))
	if player.has_method("is_mana_awakened") and bool(player.call("is_mana_awakened")) and player.has_method("get_effective_max_mana"):
		player.set("mana_2_amount", float(player.call("get_effective_max_mana")))
	if "hunger" in player:
		player.set("hunger", 0.0)
	if "sleep_need" in player:
		player.set("sleep_need", 0.0)
	if "knockout_amount" in player:
		player.set("knockout_amount", 0.0)
		player.set("knockout_active", false)
	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Full vitals restored (HP, Mana, Hunger, Sleep)", true)
	return true


func grant_starter_equipment() -> int:
	var player := _resolve_player()
	if player == null or not player.has_method("get_inventory"):
		_notify("No active player inventory found", false)
		return 0
	var inventory: InventoryModel = player.call("get_inventory") as InventoryModel
	if inventory == null:
		_notify("Player inventory unavailable", false)
		return 0

	var catalog := ItemCatalog.new()
	catalog.load_definitions()
	var equipment := player.get("player_equipment") as PlayerEquipmentComponent
	var added := 0

	for item_id: StringName in STARTER_EQUIPMENT_IDS:
		if not catalog.has_item(item_id):
			continue
		if inventory.get_quantity(item_id) < 1:
			var res := inventory.add(item_id, 1)
			if res.success:
				added += 1
		if equipment != null:
			var def := catalog.get_definition(item_id)
			if def != null and def.equipment_profile != null:
				if equipment.get_equipped_item_id(def.equipment_profile.slot_id) == &"":
					equipment.equip(item_id)

	if catalog.has_item(&"cooked_slime_meat"):
		if inventory.add(&"cooked_slime_meat", 3).success:
			added += 3
	if catalog.has_item(&"gold_coin"):
		if inventory.add(&"gold_coin", 50).success:
			added += 1

	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Granted starter gear + 3 cooked meat + 50 gold", true)
	return added


func grant_all_equipment_items() -> int:
	var player := _resolve_player()
	if player == null or not player.has_method("get_inventory"):
		_notify("No active player inventory found", false)
		return 0
	var inventory: InventoryModel = player.call("get_inventory") as InventoryModel
	if inventory == null:
		_notify("Player inventory unavailable", false)
		return 0

	var catalog := ItemCatalog.new()
	catalog.load_definitions()
	var equipment := player.get("player_equipment") as PlayerEquipmentComponent
	var granted_types := 0

	for item_id: StringName in catalog.get_all_item_ids():
		var def := catalog.get_definition(item_id)
		if def == null:
			continue
		var qty := 1
		if item_id == &"gold_coin":
			qty = 100
		elif def.edible:
			qty = 3
		if def.equipment_profile != null and def.equipment_profile.is_valid_profile():
			if inventory.get_quantity(item_id) < 1:
				if inventory.add(item_id, 1).success:
					granted_types += 1
			if equipment != null and equipment.get_equipped_item_id(def.equipment_profile.slot_id) == &"":
				equipment.equip(item_id)
		else:
			if inventory.add(item_id, qty).success:
				granted_types += 1

	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	refresh()
	_notify("Granted all catalog equipment & items (%d entries)" % granted_types, true)
	return granted_types


# UI Builders -----------------------------------------------------------------

func _build_mana_progression_card() -> Control:
	var card := ThemeHelper.make_section_card("Mana Bar & Progression", ThemeHelper.COLOR_ARCANE)
	var body := card["body"] as VBoxContainer

	_summary_label = Label.new()
	_summary_label.name = "ProgressionSummaryLabel"
	_summary_label.text = "Lv 1 | XP 0 | AP 0 | Mana: SEALED"
	_summary_label.clip_text = true
	body.add_child(_summary_label)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 5)
	body.add_child(row1)

	_mana_toggle_button = ThemeHelper.make_action_button("Awaken Mana Bar", &"arcane", Vector2(0.0, 27.0))
	_mana_toggle_button.name = "ToggleManaAwakenButton"
	_mana_toggle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mana_toggle_button.pressed.connect(toggle_mana_awakened)
	row1.add_child(_mana_toggle_button)

	var unlock_all_btn := ThemeHelper.make_action_button("Unlock All Abilities", &"gold", Vector2(0.0, 27.0))
	unlock_all_btn.name = "UnlockAllAbilitiesButton"
	unlock_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlock_all_btn.pressed.connect(unlock_all_abilities)
	row1.add_child(unlock_all_btn)

	var books_btn := ThemeHelper.make_action_button("Discover All Tomes", &"primary", Vector2(0.0, 27.0))
	books_btn.name = "DiscoverAllBooksButton"
	books_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	books_btn.pressed.connect(discover_all_books)
	row1.add_child(books_btn)

	var reset_btn := ThemeHelper.make_action_button("Reset Prog", &"danger", Vector2(88.0, 27.0))
	reset_btn.name = "ResetProgressionButton"
	reset_btn.pressed.connect(reset_progression)
	row1.add_child(reset_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 5)
	body.add_child(row2)

	for pair in [
		["+1 AP", func() -> void: add_ability_points(1), "AddAp1Button"],
		["+5 AP", func() -> void: add_ability_points(5), "AddAp5Button"],
		["+100 XP", func() -> void: add_global_xp(100), "AddXp100Button"],
		["+500 XP", func() -> void: add_global_xp(500), "AddXp500Button"],
	]:
		var btn := ThemeHelper.make_action_button(String(pair[0]), &"default", Vector2(64.0, 24.0))
		btn.name = String(pair[2])
		btn.pressed.connect(pair[1] as Callable)
		row2.add_child(btn)

	_domain_option = OptionButton.new()
	_domain_option.name = "SkillDomainOption"
	_domain_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_domain_option.clip_text = true
	_populate_domain_options()
	row2.add_child(_domain_option)

	var skill_25 := ThemeHelper.make_action_button("+25 Skill", &"success", Vector2(68.0, 24.0))
	skill_25.name = "AddSkillXp25Button"
	skill_25.pressed.connect(add_selected_skill_xp.bind(25))
	row2.add_child(skill_25)

	var skill_100 := ThemeHelper.make_action_button("+100 Skill", &"success", Vector2(74.0, 24.0))
	skill_100.name = "AddSkillXp100Button"
	skill_100.pressed.connect(add_selected_skill_xp.bind(100))
	row2.add_child(skill_100)

	return card["panel"] as Control


func _build_vitals_equipment_card() -> Control:
	var card := ThemeHelper.make_section_card("Vitals & Equipment", ThemeHelper.COLOR_SAGE)
	var body := card["body"] as VBoxContainer

	_vitals_label = Label.new()
	_vitals_label.name = "PlayerVitalsLabel"
	_vitals_label.text = "HP --/-- | Mana --/-- | Hunger --% | Sleep --%"
	_vitals_label.clip_text = true
	body.add_child(_vitals_label)

	var vitals_row1 := HBoxContainer.new()
	vitals_row1.add_theme_constant_override("separation", 4)
	body.add_child(vitals_row1)

	var full_all := ThemeHelper.make_action_button("Full Restore", &"success", Vector2(90.0, 24.0))
	full_all.name = "FullRestoreButton"
	full_all.pressed.connect(full_restore_player)
	vitals_row1.add_child(full_all)

	for spec in [
		["HP Full", func() -> void: set_player_hp_ratio(1.0), "HpFullBtn"],
		["HP 50%", func() -> void: set_player_hp_ratio(0.5, 1.0), "HpHalfBtn"],
		["HP 1", func() -> void: set_player_hp_ratio(0.0, 1.0), "HpOneBtn"],
		["MP Full", func() -> void: set_player_mana_ratio(1.0), "MpFullBtn"],
		["MP 50%", func() -> void: set_player_mana_ratio(0.5), "MpHalfBtn"],
		["MP 0", func() -> void: set_player_mana_ratio(0.0), "MpZeroBtn"],
	]:
		var btn := ThemeHelper.make_action_button(String(spec[0]), &"default", Vector2(0.0, 24.0))
		btn.name = String(spec[2])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(spec[1] as Callable)
		vitals_row1.add_child(btn)

	var vitals_row2 := HBoxContainer.new()
	vitals_row2.add_theme_constant_override("separation", 4)
	body.add_child(vitals_row2)

	for spec in [
		["Hunger 0%", func() -> void: set_player_hunger(0.0), "Hunger0Btn"],
		["Hunger 50%", func() -> void: set_player_hunger(50.0), "Hunger50Btn"],
		["Hunger 90%", func() -> void: set_player_hunger(90.0), "Hunger90Btn"],
		["Sleep 0%", func() -> void: set_player_sleepiness(0.0), "Sleep0Btn"],
		["Sleep 50%", func() -> void: set_player_sleepiness(50.0), "Sleep50Btn"],
		["Sleep 95%", func() -> void: set_player_sleepiness(95.0), "Sleep95Btn"],
	]:
		var btn := ThemeHelper.make_action_button(String(spec[0]), &"default", Vector2(0.0, 24.0))
		btn.name = String(spec[2])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(spec[1] as Callable)
		vitals_row2.add_child(btn)

	var equip_row := HBoxContainer.new()
	equip_row.add_theme_constant_override("separation", 6)
	body.add_child(equip_row)

	var starter_btn := ThemeHelper.make_action_button("Grant Starter Gear + Gold", &"primary", Vector2(0.0, 25.0))
	starter_btn.name = "GrantStarterGearButton"
	starter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	starter_btn.pressed.connect(grant_starter_equipment)
	equip_row.add_child(starter_btn)

	var all_gear_btn := ThemeHelper.make_action_button("Grant All Equipment & Items", &"gold", Vector2(0.0, 25.0))
	all_gear_btn.name = "GrantAllItemsButton"
	all_gear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	all_gear_btn.pressed.connect(grant_all_equipment_items)
	equip_row.add_child(all_gear_btn)

	return card["panel"] as Control


func _build_abilities_card() -> Control:
	var card := ThemeHelper.make_section_card("Individual Abilities (Click to Toggle)", ThemeHelper.COLOR_GOLD)
	var body := card["body"] as VBoxContainer

	_abilities_container = VBoxContainer.new()
	_abilities_container.name = "AbilityBranchesContainer"
	_abilities_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_abilities_container.add_theme_constant_override("separation", 6)
	body.add_child(_abilities_container)

	return card["panel"] as Control


func _populate_domain_options() -> void:
	_domain_option.clear()
	_domain_keys.clear()
	var progression := _get_progression()
	if progression == null:
		return
	var defs = progression.get("skill_domain_definitions")
	if not (defs is Dictionary):
		return
	var keys: Array = (defs as Dictionary).keys()
	keys.sort()
	for raw_key in keys:
		var domain_id := StringName(String(raw_key))
		var def = (defs as Dictionary)[raw_key]
		var title := String(def.get("display_name")) if (def != null and "display_name" in def and not String(def.get("display_name")).is_empty()) else String(domain_id).capitalize()
		_domain_keys.append(domain_id)
		_domain_option.add_item(title)


func _rebuild_ability_buttons() -> void:
	if _abilities_container == null:
		return
	for child in _abilities_container.get_children():
		_abilities_container.remove_child(child)
		child.queue_free()
	_ability_buttons.clear()

	var progression := _get_progression()
	if progression == null:
		return
	var defs = progression.get("ability_definitions")
	if not (defs is Dictionary):
		return

	var grouped: Dictionary = {}
	for raw_def in (defs as Dictionary).values():
		var def := raw_def as AbilityDefinition
		if def == null or not def.is_valid_definition():
			continue
		var branch: StringName = def.branch_id if def.branch_id != &"" else &"other"
		if not grouped.has(branch):
			grouped[branch] = []
		(grouped[branch] as Array).append(def)

	var ordered_branches: Array[StringName] = []
	for b: StringName in BRANCH_ORDER:
		if grouped.has(b):
			ordered_branches.append(b)
	for raw_b in grouped.keys():
		var b := StringName(raw_b)
		if not ordered_branches.has(b):
			ordered_branches.append(b)

	for branch_id: StringName in ordered_branches:
		var list: Array = grouped[branch_id]
		list.sort_custom(func(a: AbilityDefinition, b: AbilityDefinition) -> bool:
			if a.tree_position.x != b.tree_position.x:
				return a.tree_position.x < b.tree_position.x
			if a.tree_position.y != b.tree_position.y:
				return a.tree_position.y < b.tree_position.y
			return String(a.id) < String(b.id)
		)

		var branch_header := Label.new()
		branch_header.text = String(BRANCH_LABELS.get(branch_id, String(branch_id).replace("_", " ").capitalize()))
		branch_header.add_theme_font_size_override("font_size", 11)
		branch_header.add_theme_color_override("font_color", ThemeHelper.COLOR_TERRACOTTA)
		_abilities_container.add_child(branch_header)

		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		_abilities_container.add_child(grid)

		for def: AbilityDefinition in list:
			var label_text := def.display_name if not def.display_name.is_empty() else String(def.id)
			var btn := ThemeHelper.make_action_button(label_text, &"default", Vector2(0.0, 24.0))
			btn.name = "AbilityToggle_%s" % String(def.id)
			btn.tooltip_text = "%s (%s)" % [label_text, String(def.id)]
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.pressed.connect(toggle_ability.bind(def.id))
			grid.add_child(btn)
			_ability_buttons[def.id] = btn


func _refresh_progression_summary() -> void:
	var progression := _get_progression()
	if progression == null:
		if _summary_label != null:
			_summary_label.text = "ProgressionSystem unavailable"
		return

	var level := int(progression.call("get_global_level")) if progression.has_method("get_global_level") else 1
	var xp := int(progression.call("get_global_xp")) if progression.has_method("get_global_xp") else 0
	var ap := int(progression.call("get_ability_points")) if progression.has_method("get_ability_points") else 0
	var awakened := progression.has_method("is_mana_awakened") and bool(progression.call("is_mana_awakened"))
	var unlocked_dict = progression.get("unlocked_ability_ids")
	var all_defs = progression.get("ability_definitions")
	var unlocked_count := (unlocked_dict as Dictionary).size() if unlocked_dict is Dictionary else 0
	var total_count := (all_defs as Dictionary).size() if all_defs is Dictionary else 0
	var books_found := (progression.call("get_discovered_book_ids") as Array).size() if progression.has_method("get_discovered_book_ids") else 0
	var books_total := int(progression.call("get_total_known_book_count")) if progression.has_method("get_total_known_book_count") else 0

	if _summary_label != null:
		_summary_label.text = "Lv %d (%d XP) | AP: %d | Mana: %s | Abilities: %d/%d | Tomes: %d/%d" % [
			level,
			xp,
			ap,
			"AWAKENED" if awakened else "SEALED",
			unlocked_count,
			total_count,
			books_found,
			books_total,
		]

	if _mana_toggle_button != null:
		_mana_toggle_button.text = "Seal Mana Bar" if awakened else "Awaken Mana Bar"
		ThemeHelper.apply_button_accent(_mana_toggle_button, &"danger" if awakened else &"arcane")


func _refresh_vitals_summary() -> void:
	if _vitals_label == null:
		return
	var player := _resolve_player()
	if player == null:
		_vitals_label.text = "No active Player node in scene"
		return
	var hp_val := float(player.get("hp")) if "hp" in player else 0.0
	var max_hp := float(player.call("get_effective_max_hp")) if player.has_method("get_effective_max_hp") else float(player.get("max_hp"))
	var mp_val := float(player.get("mana_2_amount")) if "mana_2_amount" in player else 0.0
	var max_mp := float(player.call("get_effective_max_mana")) if player.has_method("get_effective_max_mana") else float(player.get("max_mana"))
	var hunger_val := float(player.get("hunger")) if "hunger" in player else 0.0
	var sleep_val := float(player.get("sleep_need")) if "sleep_need" in player else 0.0
	_vitals_label.text = "HP %.0f/%.0f  |  Mana %.0f/%.0f  |  Hunger %.0f%%  |  Sleep %.0f%%" % [
		hp_val, max_hp, mp_val, max_mp, hunger_val, sleep_val,
	]


func _refresh_ability_button_states() -> void:
	var progression := _get_progression()
	if progression == null:
		return
	for ability_id_variant in _ability_buttons.keys():
		var ability_id := StringName(ability_id_variant)
		var btn := _ability_buttons[ability_id_variant] as Button
		if btn == null:
			continue
		var unlocked := progression.has_method("is_ability_unlocked") and bool(progression.call("is_ability_unlocked", ability_id))
		var def := _get_ability_def(ability_id)
		var label_name := def.display_name if (def != null and not def.display_name.is_empty()) else String(ability_id)
		btn.text = ("[ON] " if unlocked else "") + label_name
		ThemeHelper.apply_button_accent(btn, &"toggle_on" if unlocked else &"default")


func _get_ability_def(ability_id: StringName) -> AbilityDefinition:
	var progression := _get_progression()
	if progression != null and progression.has_method("get_ability_definition"):
		return progression.call("get_ability_definition", ability_id) as AbilityDefinition
	return null


func _get_progression() -> Node:
	return host.get_node_or_null("/root/ProgressionSystem") if host != null else null


func _get_player_hud() -> Node:
	return host.get_node_or_null("/root/PlayerHud") if host != null else null


func _resolve_player() -> Node2D:
	if host != null and host.has_method("resolve_player"):
		return host.call("resolve_player") as Node2D
	return null


func _notify(message: String, success: bool) -> void:
	if host != null and host.has_method("show_toast"):
		host.call("show_toast", message, success)
