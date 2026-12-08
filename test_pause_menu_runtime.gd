extends "res://test/native_scene_tree_test.gd"

const MenuScene := preload("res://ui/pause/pause_menu.tscn")


class RelationshipStub:
	extends RefCounted

	var rows: Dictionary = {}
	var names: Dictionary = {}

	func get_relationships_for_id(owner_id: String) -> Dictionary:
		return (rows.get(owner_id, {}) as Dictionary).duplicate(true)

	func get_relationship_by_id(owner_id: String, subject_id: String) -> Dictionary:
		return (
			(rows.get(owner_id, {}) as Dictionary).get(subject_id, {})
			as Dictionary
		).duplicate(true)

	func get_known_character_ids_snapshot(
		viewer_id: String = "",
		include_player: bool = false
	) -> PackedStringArray:
		var result := PackedStringArray()
		for actor_id in names.keys():
			var id := String(actor_id)
			if id == viewer_id or (not include_player and id == "__player__"):
				continue
			if _is_met(viewer_id, id):
				result.append(id)
		result.sort()
		return result

	func get_known_actor_directory_snapshot(viewer_id: String = "") -> Dictionary:
		var result: Dictionary = {}
		for actor_id in names.keys():
			var id := String(actor_id)
			if id == viewer_id or _is_met(viewer_id, id):
				result[id] = {"actor_id": id, "display_name": names[actor_id]}
		return result

	func _is_met(viewer_id: String, actor_id: String) -> bool:
		var forward = (rows.get(viewer_id, {}) as Dictionary).get(actor_id, {})
		var reverse = (rows.get(actor_id, {}) as Dictionary).get(viewer_id, {})
		return (
			forward is Dictionary and bool(forward.get("met", false))
		) or (
			reverse is Dictionary and bool(reverse.get("met", false))
		)


class LocationStub:
	extends RefCounted

	var records: Dictionary = {}
	var active_scene_path: String = "res://scenes/testscenes/realtest1.tscn"
	var live_ids: Dictionary = {}

	func synchronize_live_records() -> void:
		pass

	func get_records_snapshot() -> Dictionary:
		return records.duplicate(true)

	func get_record_snapshot(actor_id: String) -> Dictionary:
		return (records.get(actor_id, {}) as Dictionary).duplicate(true)

	func is_npc_live(actor_id: String) -> bool:
		return bool(live_ids.get(actor_id, false))


class SaveStub:
	extends RefCounted

	var save_calls: Array[String] = []
	var summaries: Array[Dictionary] = [
		{"display_name": "File 1", "exists": false, "valid": false},
		{
			"display_name": "File 2",
			"exists": true,
			"valid": true,
			"scene_name": "Home",
		},
		{"display_name": "File 3", "exists": false, "valid": false},
	]

	func get_save_slots() -> Array[String]:
		return ["slot_1", "slot_2", "slot_3"]

	func get_save_summaries() -> Array[Dictionary]:
		return summaries.duplicate(true)

	func format_save_summary(summary: Dictionary, empty_label: String = "Empty") -> String:
		var label := String(summary.get("display_name", "File"))
		if not bool(summary.get("exists", false)):
			return "%s - %s" % [label, empty_label]
		return "%s - %s" % [label, String(summary.get("scene_name", "Unknown"))]

	func save_game(slot: String) -> bool:
		save_calls.append(slot)
		var index := get_save_slots().find(slot)
		if index >= 0:
			summaries[index] = {
				"display_name": "File %d" % [index + 1],
				"exists": true,
				"valid": true,
				"scene_name": "Saved Scene",
			}
		return true


class SettingsStub:
	extends RefCounted

	var volume := 0.75
	var fullscreen := false

	func get_master_volume() -> float:
		return volume

	func is_fullscreen() -> bool:
		return fullscreen

	func set_master_volume(value: float) -> void:
		volume = value

	func set_fullscreen(enabled: bool) -> void:
		fullscreen = enabled


func before_each() -> void:
	var pause_system := root.get_node_or_null("PauseSystem")
	if pause_system != null:
		pause_system.call("set_paused", false, false)
	paused = false


func after_each() -> void:
	var pause_system := root.get_node_or_null("PauseSystem")
	if pause_system != null:
		pause_system.call("set_paused", false, false)
	paused = false


func test_escape_toggles_real_menu_and_respects_other_modal_pause() -> void:
	var player := Node.new()
	player.name = "PauseMenuTestPlayer"
	player.add_to_group("player")
	add_child_autofree(player)
	var pause_system := root.get_node("PauseSystem")
	var pause_event := InputEventAction.new()
	pause_event.action = &"pause"
	pause_event.pressed = true

	pause_system.call("_unhandled_input", pause_event)
	assert_true(paused, "Escape pauses the SceneTree during gameplay")
	assert_true(bool(pause_system.call("is_pause_menu_open")), "Escape opens the actual pause menu")
	var legacy_overlay = pause_system.get("stats_overlay")
	assert_true(legacy_overlay != null, "legacy P-key inspector remains lazily available")
	assert_false(
		bool(legacy_overlay.get("pause_overlay_visible")),
		"legacy inspector is not used as the Escape presentation"
	)
	pause_system.call("_unhandled_input", pause_event)
	assert_false(paused, "second Escape resumes gameplay")
	assert_false(bool(pause_system.call("is_pause_menu_open")), "second Escape closes the pause menu")
	legacy_overlay.call("_set_overlay_visible", true)
	pause_system.call("_unhandled_input", pause_event)
	assert_true(
		bool(legacy_overlay.get("visible")),
		"an independently P-visible inspector is preserved beneath the menu"
	)
	pause_system.call("_unhandled_input", pause_event)
	legacy_overlay.call("_set_overlay_visible", false)

	pause_system.call("set_paused", true, false)
	pause_system.call("_unhandled_input", pause_event)
	assert_true(paused, "Escape does not unpause another modal owner")
	assert_false(bool(pause_system.call("is_pause_menu_open")), "manual menu stays hidden behind another modal")
	pause_system.call("set_paused", false, false)

	var map_event := InputEventAction.new()
	map_event.action = &"map"
	map_event.pressed = true
	pause_system.call("_unhandled_input", map_event)
	assert_true(paused, "M key pauses the SceneTree during gameplay")
	assert_true(bool(pause_system.call("is_pause_menu_open")), "M key opens the pause menu")
	var live_menu: PauseMenu = pause_system.call("get_pause_menu")
	assert_eq(live_menu.get_current_page(), PauseMenu.PAGE_MAP, "M key opens directly on the Map page")
	pause_system.call("_unhandled_input", map_event)
	assert_false(paused, "pressing M again while on Map page resumes gameplay")
	assert_false(bool(pause_system.call("is_pause_menu_open")), "pressing M again closes the pause menu")


func test_character_page_has_player_first_explicit_direction_and_no_opinion_state() -> void:
	var relationships := RelationshipStub.new()
	var mom_player := _row("mom", "__player__")
	mom_player.merge({
		"favor": 75.0,
		"trust": 80.0,
		"love": 70.0,
		"anger": 3.0,
		"fear": 1.0,
		"suspicion": 5.0,
	}, true)
	relationships.rows = {
		"mom": {"__player__": mom_player},
		"guard": {"__player__": _row("guard", "__player__")},
	}
	relationships.names = {
		"__player__": "Player",
		"mom": "Mom",
		"guard": "Guard",
	}
	var locations := LocationStub.new()
	locations.records = {
		"mom": _record("Mom"),
		"guard": _record("Guard"),
	}
	var menu := _menu(relationships, locations)
	menu.show_menu()
	menu.show_characters_page()
	menu.select_owner("mom")
	assert_eq(menu.get_subject_ids(), ["__player__", "guard"], "Player is the default first subject")
	assert_eq(menu.get_selected_subject_id(), "__player__", "character page opens on opinion of Player")
	assert_eq(menu.get_direction_text(), "MOM  ->  PLAYER", "UI makes opinion direction explicit")
	assert_eq(menu.get_opinion_status_text(), "Recorded opinion", "existing opinion is identified")
	assert_true(menu.opinion_metrics.get_child_count() > 0, "recorded schema metrics render as bars")

	menu.browse_subject(1)
	assert_eq(menu.get_selected_subject_id(), "guard", "right navigation advances one subject")
	assert_eq(menu.get_direction_text(), "MOM  ->  GUARD", "direction updates with subject")
	assert_eq(menu.get_opinion_status_text(), "No opinion recorded", "missing row has explicit empty state")
	assert_eq(menu.opinion_metrics.get_child_count(), 0, "missing opinion does not render neutral bars")

	relationships.rows["bard"] = {"__player__": _row("bard", "__player__")}
	relationships.names["bard"] = "Bard"
	locations.records["bard"] = _record("Bard")
	menu.show_characters_page()
	menu.select_owner("mom")
	assert_eq(
		menu.get_subject_ids(),
		["__player__", "bard", "guard"],
		"carousel grows deterministically with newly known characters"
	)


func test_save_and_load_slot_pages_refresh_from_save_system() -> void:
	var save_system := SaveStub.new()
	var menu := _menu(
		RelationshipStub.new(),
		LocationStub.new(),
		save_system
	)
	menu.show_menu()
	menu.show_save_page()
	assert_eq(menu.get_save_slot_button_count(), 3, "save page follows configured slot count")
	menu.save_slot_buttons[0].pressed.emit()
	assert_eq(save_system.save_calls, ["slot_1"], "save button uses the matching SaveSystem slot")
	assert_true("Saved Scene" in menu.save_slot_buttons[0].text, "slot summary refreshes after saving")

	menu.show_load_page()
	assert_eq(menu.get_load_slot_button_count(), 3, "load page follows configured slot count")
	assert_false(menu.load_slot_buttons[0].disabled, "freshly saved slot becomes loadable")
	assert_false(menu.load_slot_buttons[1].disabled, "existing valid slot remains loadable")
	assert_true(menu.load_slot_buttons[2].disabled, "empty slot cannot be loaded")


func test_map_page_displays_scenes_and_character_buttons_for_live_and_simulated_locations() -> void:
	var relationships := RelationshipStub.new()
	relationships.rows = {
		"mom": {"__player__": _row("mom", "__player__")},
		"dad": {"__player__": _row("dad", "__player__")},
	}
	relationships.names = {
		"__player__": "Player",
		"mom": "Mom",
		"dad": "Dad",
	}

	var locations := LocationStub.new()
	locations.active_scene_path = "res://scenes/testscenes/realtest1.tscn"
	locations.live_ids = {"bob": true}

	var mom_rec := _record("Mom")
	mom_rec["scene_path"] = "res://scenes/testscenes/mom_bedroom.tscn"
	mom_rec["activity"] = {"state_name": "Sleep", "spot_id": "mom_bed"}

	var dad_rec := _record("Dad")
	dad_rec["scene_path"] = "res://scenes/simulated/dad_workplace.tscn"
	dad_rec["activity"] = {"state_name": "Work", "spot_id": "dad_workplace_work"}

	var maid_rec := _record("Maid")
	maid_rec["scene_path"] = "res://scenes/simulated/maid_room.tscn"
	maid_rec["activity"] = {"state_name": "Sleep", "spot_id": "maid_room_sleep"}

	var bob_rec := _record("Bob")
	bob_rec["scene_path"] = "res://scenes/testscenes/path_to_jungle.tscn"
	bob_rec["pending_travel"] = {
		"target_scene_path": "res://scenes/testscenes/realtest1.tscn",
		"requested_state_name": "Work",
	}

	locations.records = {
		"mom": mom_rec,
		"dad": dad_rec,
		"maid": maid_rec,
		"bob": bob_rec,
	}

	var menu := _menu(relationships, locations)
	menu.show_menu()
	menu.map_button.pressed.emit()
	assert_eq(menu.get_current_page(), PauseMenu.PAGE_MAP, "Map button switches to Map page")
	assert_true(menu.map_view.visible, "Map view is visible")
	assert_eq(menu.map_canvas.get_scene_button_count(), 14, "All 14 Village 1 topology scenes are rendered")
	assert_eq(menu.map_canvas.get_character_button_count(), 5, "Player and all 4 NPCs render as character buttons")

	var player_btn := menu.get_map_character_button("__player__")
	var mom_btn := menu.get_map_character_button("mom")
	var dad_btn := menu.get_map_character_button("dad")
	var maid_btn := menu.get_map_character_button("maid")
	var bob_btn := menu.get_map_character_button("bob")

	assert_true(player_btn != null and String(player_btn.get_meta("map_node_id")) == "2", "Player button is in [2] REALTEST")
	assert_true(mom_btn != null and String(mom_btn.get_meta("map_node_id")) == "1", "Mom in mom_bedroom maps to [1] REALHOMETEST")
	assert_true(maid_btn != null and String(maid_btn.get_meta("map_node_id")) == "1", "Maid in simulated maid_room maps to [1] REALHOMETEST")
	assert_true(dad_btn != null and String(dad_btn.get_meta("map_node_id")) == "3", "Dad in simulated dad_workplace maps to [3] NEIGHBOR 1")
	assert_true(bob_btn != null and String(bob_btn.get_meta("map_node_id")) == "5", "Bob in path_to_jungle maps to [5] PATH TO JUNGLE")
	assert_eq(bob_btn.text, "BOB→", "Travelling character button shows route arrow indicator")

	dad_btn.pressed.emit()
	assert_eq(menu.get_selected_map_actor_id(), "dad", "Clicking Dad's character button selects Dad on the map")
	assert_true("DAD" in menu.get_map_detail_title_text(), "Map detail title shows selected character")
	assert_true("Dad Workplace Work" in menu.get_map_detail_status_text(), "Map detail status shows simulated spot activity")
	assert_true(menu.map_open_profile_button.visible, "Known character shows profile jump button")

	assert_eq(menu.get_map_zoom_level(), 1.0, "Map starts at 100% overview zoom")
	var base_scene_3_size := menu.get_map_scene_button("3").size
	menu.map_zoom_in_button.pressed.emit()
	assert_eq(menu.get_map_zoom_level(), 1.5, "Zoom in button increases zoom to 150%")
	assert_eq(menu.map_zoom_reset_button.text, "150%", "Zoom reset button displays current zoom percentage")
	assert_true(menu.get_map_scene_button("3").size.x > base_scene_3_size.x, "Zooming in enlarges selected scene button")
	assert_true(menu.map_canvas.get_view_origin().length() > 0.0, "Zooming in pans view toward selected part of map")

	menu.map_zoom_reset_button.pressed.emit()
	assert_eq(menu.get_map_zoom_level(), 1.0, "Reset button returns zoom to 100%")

	var c_event := InputEventKey.new()
	c_event.pressed = true
	c_event.keycode = KEY_C
	c_event.physical_keycode = KEY_C
	dad_btn.grab_focus()
	assert_eq(menu.get_viewport().gui_get_focus_owner(), dad_btn, "Dad button has GUI focus before zooming")
	menu._unhandled_input(c_event)
	assert_eq(menu.get_map_zoom_level(), 1.5, "Pressing C zooms in on the map")
	assert_eq(menu.get_viewport().gui_get_focus_owner(), dad_btn, "Pressing C preserves GUI focus on the active map button")

	var x_event := InputEventKey.new()
	x_event.pressed = true
	x_event.keycode = KEY_X
	x_event.physical_keycode = KEY_X
	menu._unhandled_input(x_event)
	assert_eq(menu.get_map_zoom_level(), 1.0, "Pressing X zooms out on the map")
	assert_eq(menu.get_viewport().gui_get_focus_owner(), dad_btn, "Pressing X preserves GUI focus on the active map button")

	# Pressing X again at 100% zoom must also keep focus and arrow navigation intact.
	menu._unhandled_input(x_event)
	assert_eq(menu.get_viewport().gui_get_focus_owner(), dad_btn, "Pressing X at minimum zoom keeps GUI focus on the map")

	var right_event := InputEventAction.new()
	right_event.action = &"ui_right"
	right_event.pressed = true
	menu._unhandled_input(right_event)
	assert_eq(menu.get_selected_map_node_id(), "6", "Right arrow after zooming out with X navigates to [6] NEIGHBOR 2")
	assert_eq(menu.get_viewport().gui_get_focus_owner(), menu.get_map_scene_button("6"), "GUI focus moves to SceneButton_6")

	var down_event := InputEventAction.new()
	down_event.action = &"ui_down"
	down_event.pressed = true
	menu._unhandled_input(down_event)
	assert_eq(menu.get_selected_map_node_id(), "4", "Down arrow navigates from [6] NEIGHBOR 2 to [4] REALTEST 2")

	var left_event := InputEventAction.new()
	left_event.action = &"ui_left"
	left_event.pressed = true
	menu._unhandled_input(left_event)
	assert_eq(menu.get_selected_map_node_id(), "2", "Left arrow navigates from [4] REALTEST 2 to [2] REALTEST")

	dad_btn.pressed.emit()
	assert_eq(menu.title_button.theme_type_variation, &"", "Return to Title button is not tinted red when unselected")

	menu.map_open_profile_button.pressed.emit()
	assert_eq(menu.get_current_page(), PauseMenu.PAGE_CHARACTERS, "Profile button jumps to Characters page")
	assert_eq(menu.get_selected_owner_id(), "dad", "Characters page selects the clicked map character")


func test_open_space_scene_boundaries_have_no_door_visuals_or_prompts() -> void:
	var r1: Node = load("res://scenes/testscenes/realtest1.tscn").instantiate()
	var r2: Node = load("res://scenes/testscenes/realtest2.tscn").instantiate()
	var pj: Node = load("res://scenes/testscenes/path_to_jungle.tscn").instantiate()

	var r1_west := r1.get_node_or_null("PathToJungleBoundary") as SceneBoundary
	var r1_east := r1.get_node_or_null("RealTest2Boundary") as SceneBoundary
	var r2_west := r2.get_node_or_null("RealTest1Boundary") as SceneBoundary
	var pj_east := pj.get_node_or_null("RealTest1Boundary") as SceneBoundary

	for boundary: SceneBoundary in [r1_west, r1_east, r2_west, pj_east]:
		assert_true(boundary != null, "Open-space edge uses SceneBoundary instead of a physical door")
		assert_true(boundary.auto_trigger_for_player, "SceneBoundary auto-triggers on crossing")
		assert_true(boundary.get_node_or_null("DoorVisual") == null, "SceneBoundary has no DoorVisual polygon")
		assert_true(boundary.get_node_or_null("DoorKnob") == null, "SceneBoundary has no DoorKnob polygon")
		assert_false(boundary.can_interact(null), "SceneBoundary does not expose a press-up door interaction")

	var n2_door := r2.get_node_or_null("Neighbor2Door") as NpcTravelDoor
	assert_true(n2_door != null and n2_door.hide_door_visual, "Neighbor2Door uses custom facade with hide_door_visual")
	n2_door._ready()
	assert_true(n2_door.get_node_or_null("DoorVisual") == null, "Placeholder DoorVisual polygon was removed")
	assert_true(n2_door.get_node_or_null("DoorKnob") == null, "Placeholder DoorKnob polygon was removed")

	r1.free()
	r2.free()
	pj.free()


func test_character_profile_card_stays_aligned_for_long_descriptions() -> void:
	var relationships := RelationshipStub.new()
	relationships.rows = {
		"bob": {"__player__": _row("bob", "__player__")},
		"dad": {"__player__": _row("dad", "__player__")},
		"maid": {"__player__": _row("maid", "__player__")},
	}
	relationships.names = {
		"__player__": "Player",
		"bob": "Bob",
		"dad": "Dad",
		"maid": "Maid",
	}
	var bob_rec := _record("Bob")
	bob_rec["scene_path"] = "res://scenes/testscenes/realtest1.tscn"
	bob_rec["activity"] = {"state_name": "Idle"}
	bob_rec["character_profile"]["subtitle"] = "Tavern regular"
	bob_rec["character_profile"]["description"] = "Easygoing village regular with tall tales and crooked balance."

	var dad_rec := _record("Dad")
	dad_rec["scene_path"] = "res://scenes/testscenes/realtest1.tscn"
	dad_rec["activity"] = {"state_name": "Idle"}
	dad_rec["character_profile"]["subtitle"] = "Seasoned swordsman"
	dad_rec["character_profile"]["description"] = "Battle-tested father who trains steel at dawn and guards home. ".repeat(6)

	var maid_rec := _record("Maid")
	maid_rec["scene_path"] = "res://scenes/testscenes/realtest1.tscn"
	maid_rec["activity"] = {"state_name": "Idle"}
	maid_rec["character_profile"]["subtitle"] = "Household attendant"
	maid_rec["character_profile"]["description"] = "Attentive household helper, quick with tea, clean linens, and watchful errands around the estate."

	var locations := LocationStub.new()
	locations.records = {
		"bob": bob_rec,
		"dad": dad_rec,
		"maid": maid_rec,
	}
	var menu := _menu(relationships, locations)
	menu.show_menu()
	menu.show_characters_page()

	var character_detail := menu.get_node(
		"PauseRoot/Center/MenuShell/OuterMargin/Layout/Body/ContentPanel/ContentMargin/Views/CharactersView/CharacterDetail"
	) as Control
	var profile_panel := character_detail.get_node("DetailBody/ProfilePanel") as Control
	var views := menu.get_node(
		"PauseRoot/Center/MenuShell/OuterMargin/Layout/Body/ContentPanel/ContentMargin/Views"
	) as Control
	var text_scroll := profile_panel.get_node_or_null(
		"ProfileMargin/ProfileColumn/ProfileTextScroll"
	) as ScrollContainer

	assert_true(text_scroll != null, "ProfilePanel wraps text fields in a vertical ScrollContainer")
	assert_eq(
		menu.get_node_or_null("%OwnerDescription"),
		menu.owner_description,
		"reparented OwnerDescription preserves unique-name lookup"
	)

	menu.select_owner("bob")
	var bob_profile_min := profile_panel.get_combined_minimum_size()
	var bob_detail_min := character_detail.get_combined_minimum_size()

	for owner_id in ["dad", "maid"]:
		menu.select_owner(owner_id)
		var card_min := profile_panel.get_combined_minimum_size()
		var detail_min := character_detail.get_combined_minimum_size()
		assert_eq(
			card_min,
			bob_profile_min,
			"%s card keeps identical minimum framing dimensions to Bob" % owner_id
		)
		assert_eq(
			detail_min.y,
			bob_detail_min.y,
			"%s detail column never grows vertically beyond Bob" % owner_id
		)
		assert_true(
			detail_min.y <= views.custom_minimum_size.y,
			"%s detail column fits inside Views height (%s <= %s)" % [owner_id, detail_min.y, views.custom_minimum_size.y]
		)

	menu.select_owner("dad")
	text_scroll.scroll_vertical = 48
	menu.select_owner("maid")
	assert_eq(text_scroll.scroll_vertical, 0, "switching owners resets bio scroll position to the top")


func _menu(
	relationships: Object,
	locations: Object,
	save_system: Object = null
) -> PauseMenu:
	var menu := MenuScene.instantiate() as PauseMenu
	add_child_autofree(menu)
	menu.set_services_for_testing(
		relationships,
		locations,
		save_system,
		SettingsStub.new()
	)
	return menu


func _row(owner_id: String, other_id: String) -> Dictionary:
	return {
		"owner_id": owner_id,
		"other_id": other_id,
		"owner_name": owner_id.capitalize(),
		"other_name": "Player" if other_id == "__player__" else other_id.capitalize(),
		"met": true,
	}


func _record(display_name: String) -> Dictionary:
	return {
		"node_name": display_name,
		"character_profile": {
			"display_name": display_name,
			"subtitle": "Known character",
			"description": "%s profile." % display_name,
			"portrait_path": "",
			"accent_color": Color(0.5, 0.8, 0.65),
		},
		"node_state": {
			"social_stats": {
				"hunger": 20.0,
				"sadness": 5.0,
				"anger": 2.0,
			},
		},
		"scene_path": "res://scenes/testscenes/realhometest.tscn",
	}
