class_name TotemSaveTab
extends RefCounted

const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")

## Save / Load & Shrine Rest tab for the Unified SaveSpot.
## Preserves the full SaveSystem slot save/load flow plus quick shrine recovery.

var host: Node
var root_control: Control
var save_slot_buttons: Array[Button] = []
var load_slot_buttons: Array[Button] = []
var slot_summary_labels: Array[Label] = []
var rest_button: Button
var _slots_container: VBoxContainer
var _subtitle_label: Label


func build(owner_host: Node) -> Control:
	host = owner_host
	var page := ThemeHelper.make_scroll_page("SaveTabScroll")
	root_control = page["scroll"] as Control
	var content := page["content"] as VBoxContainer

	var slots_card := ThemeHelper.make_section_card("Save Files", ThemeHelper.COLOR_TERRACOTTA)
	content.add_child(slots_card["panel"] as Control)
	var slots_body := slots_card["body"] as VBoxContainer

	_subtitle_label = Label.new()
	_subtitle_label.name = "SaveSubtitle"
	_subtitle_label.text = "Press 1-3 or choose a slot to save or load your journey."
	_subtitle_label.theme_type_variation = &"MutedLabel"
	slots_body.add_child(_subtitle_label)

	_slots_container = VBoxContainer.new()
	_slots_container.name = "SlotRows"
	_slots_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_container.add_theme_constant_override("separation", 6)
	slots_body.add_child(_slots_container)

	_build_slot_rows(3)

	var rest_card := ThemeHelper.make_section_card("Shrine Sanctuary", ThemeHelper.COLOR_SAGE)
	content.add_child(rest_card["panel"] as Control)
	var rest_body := rest_card["body"] as VBoxContainer

	var rest_row := HBoxContainer.new()
	rest_row.add_theme_constant_override("separation", 8)
	rest_body.add_child(rest_row)

	var rest_desc := Label.new()
	rest_desc.text = "Rest at the shrine to recover full HP, awakened Mana, hunger, and fatigue."
	rest_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rest_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest_desc.theme_type_variation = &"MutedLabel"
	rest_row.add_child(rest_desc)

	rest_button = ThemeHelper.make_action_button("Rest & Heal", &"success", Vector2(118.0, 30.0))
	rest_button.name = "ShrineRestButton"
	rest_button.pressed.connect(rest_at_shrine)
	rest_row.add_child(rest_button)

	return root_control


func refresh() -> void:
	var save_system := _get_save_system()
	if save_system == null:
		for index in range(save_slot_buttons.size()):
			save_slot_buttons[index].disabled = true
			load_slot_buttons[index].disabled = true
			slot_summary_labels[index].text = "No SaveSystem available"
		return

	var slots: Array = save_system.call("get_save_slots")
	if slots.size() != save_slot_buttons.size():
		_build_slot_rows(maxi(slots.size(), 1))

	var summaries: Array = save_system.call("get_save_summaries")
	for index in range(save_slot_buttons.size()):
		var save_btn := save_slot_buttons[index]
		var load_btn := load_slot_buttons[index]
		var summary_lbl := slot_summary_labels[index]
		if index >= summaries.size():
			save_btn.get_parent().visible = false
			continue

		var summary: Dictionary = summaries[index]
		var exists := bool(summary.get("exists", false))
		var valid := bool(summary.get("valid", false))
		var formatted := String(save_system.call("format_save_summary", summary, "Empty"))

		save_btn.get_parent().visible = true
		save_btn.disabled = false
		save_btn.text = "Save %d" % [index + 1]
		load_btn.disabled = not (exists and valid)
		load_btn.text = "Load"
		summary_lbl.text = "%d: %s" % [index + 1, formatted]


func get_primary_focus_control() -> Control:
	for btn in save_slot_buttons:
		if btn != null and btn.visible and not btn.disabled:
			return btn
	return rest_button


func save_slot_by_index(slot_index: int) -> bool:
	var save_system := _get_save_system()
	if save_system == null:
		_notify("No SaveSystem available", false)
		return false
	var slots: Array = save_system.call("get_save_slots")
	if slot_index < 0 or slot_index >= slots.size():
		return false
	return save_to_slot(String(slots[slot_index]))


func save_to_slot(slot: String) -> bool:
	var save_system := _get_save_system()
	if save_system == null:
		_notify("No SaveSystem available", false)
		return false
	if "save_slot" in host:
		host.set("save_slot", slot)
	var success := bool(save_system.call("save_current_game", slot))
	var display_name := String(save_system.call("get_save_slot_display_name", slot)) if save_system.has_method("get_save_slot_display_name") else slot
	if success:
		refresh()
		_notify("Saved to %s" % display_name, true)
		if host.has_method("is_dev_tools_enabled") and not bool(host.call("is_dev_tools_enabled")):
			if host.has_method("close_menu"):
				host.call("close_menu")
	else:
		_notify("Save failed for %s" % display_name, false)
	return success


func load_slot_by_index(slot_index: int) -> bool:
	var save_system := _get_save_system()
	if save_system == null:
		_notify("No SaveSystem available", false)
		return false
	var slots: Array = save_system.call("get_save_slots")
	if slot_index < 0 or slot_index >= slots.size():
		return false
	var slot := String(slots[slot_index])
	if not bool(save_system.call("save_exists", slot)):
		_notify("Slot is empty", false)
		return false
	if host.has_method("close_menu"):
		host.call("close_menu")
	var loaded := bool(save_system.call("load_game", slot))
	if not loaded:
		_notify("Could not load %s" % slot, false)
	return loaded


func rest_at_shrine() -> bool:
	var player := _resolve_player()
	if player == null:
		_notify("No active player found to heal", false)
		return false
	if player.has_method("get_effective_max_hp"):
		player.set("hp", float(player.call("get_effective_max_hp")))
	elif "max_hp" in player:
		player.set("hp", float(player.get("max_hp")))
	if player.has_method("is_mana_awakened") and bool(player.call("is_mana_awakened")):
		if player.has_method("get_effective_max_mana"):
			player.set("mana_2_amount", float(player.call("get_effective_max_mana")))
	if "hunger" in player:
		player.set("hunger", 0.0)
	if "sleep_need" in player:
		player.set("sleep_need", 0.0)
	if "knockout_amount" in player:
		player.set("knockout_amount", 0.0)
		player.set("knockout_active", false)
		if bool(player.get("is_downed")) and player.has_method("exit_downed_state"):
			player.call("exit_downed_state")
	if player.has_method("sync_stats_to_hud"):
		player.call("sync_stats_to_hud")
	_notify("Rested at shrine — HP, Mana & needs restored", true)
	return true


func _build_slot_rows(slot_count: int) -> void:
	for child in _slots_container.get_children():
		_slots_container.remove_child(child)
		child.queue_free()
	save_slot_buttons.clear()
	load_slot_buttons.clear()
	slot_summary_labels.clear()

	for index in range(slot_count):
		var row_panel := PanelContainer.new()
		row_panel.name = "SlotRow_%d" % [index + 1]
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_style := StyleBoxFlat.new()
		row_style.bg_color = Color(0.92, 0.87, 0.72, 0.92)
		row_style.border_color = ThemeHelper.COLOR_BORDER
		row_style.set_border_width_all(1)
		row_style.set_corner_radius_all(4)
		row_style.content_margin_left = 8.0
		row_style.content_margin_right = 8.0
		row_style.content_margin_top = 5.0
		row_style.content_margin_bottom = 5.0
		row_panel.add_theme_stylebox_override("panel", row_style)
		_slots_container.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row_panel.add_child(row)

		var summary_lbl := Label.new()
		summary_lbl.name = "SlotSummary_%d" % [index + 1]
		summary_lbl.text = "%d: File %d - Empty" % [index + 1, index + 1]
		summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary_lbl.clip_text = true
		summary_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		summary_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(summary_lbl)
		slot_summary_labels.append(summary_lbl)

		var save_btn := ThemeHelper.make_action_button("Save %d" % [index + 1], &"primary", Vector2(78.0, 28.0))
		save_btn.name = "SaveSlotButton_%d" % [index + 1]
		save_btn.pressed.connect(save_slot_by_index.bind(index))
		row.add_child(save_btn)
		save_slot_buttons.append(save_btn)

		var load_btn := ThemeHelper.make_action_button("Load", &"arcane", Vector2(64.0, 28.0))
		load_btn.name = "LoadSlotButton_%d" % [index + 1]
		load_btn.pressed.connect(load_slot_by_index.bind(index))
		row.add_child(load_btn)
		load_slot_buttons.append(load_btn)


func _get_save_system() -> Node:
	return host.get_node_or_null("/root/SaveSystem") if host != null else null


func _resolve_player() -> Node2D:
	if host != null and host.has_method("resolve_player"):
		return host.call("resolve_player") as Node2D
	return null


func _notify(message: String, success: bool) -> void:
	if host != null and host.has_method("show_toast"):
		host.call("show_toast", message, success)
