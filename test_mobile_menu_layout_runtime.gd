extends SceneTree

const MobileUi = preload("res://scripts/ui/mobile_ui.gd")
const Fixtures = preload("res://test_pause_menu_runtime.gd")

class HistoryRelationships:
	extends Fixtures.RelationshipStub

	func get_recent_changes_by_id(_owner: String, subject: String, _limit: int) -> Array:
		if subject != "__player__":
			return []
		var entries: Array = []
		for index in 12:
			entries.append({
				"actor_id": "__player__", "reason": "damaged_by_player",
				"metrics": [
					{"id": "favor", "delta": -2.0, "before": 50.0, "after": 48.0},
					{"id": "anger", "delta": 4.0, "before": 0.0, "after": 4.0},
				],
			})
		return entries

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	root.mode = Window.MODE_WINDOWED
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Vector2i(754, 496)
	var hud := root.get_node("PlayerHud")
	hud.visible = true
	var player := Node2D.new()
	player.add_to_group("player")
	root.add_child(player)
	var inventory := InventoryModel.new()
	hud.bind_player_inventory(inventory, player)
	var relationships := HistoryRelationships.new()
	var locations := Fixtures.LocationStub.new()
	for index in 12:
		var actor_id := "character_%02d" % index
		var actor_name := "Character %d with a long name" % index
		relationships.names[actor_id] = actor_name
		relationships.rows[actor_id] = {"__player__": {
			"owner_id": actor_id, "other_id": "__player__", "met": true,
			"owner_name": actor_name, "other_name": "Player", "love": 35.0,
		}}
		locations.records[actor_id] = {
			"node_name": actor_name,
			"character_profile": {"display_name": actor_name,
				"description": "A long character profile that must remain readable. ".repeat(30)},
			"node_state": {"social_stats": {"hunger": 20.0, "sadness": 5.0}},
		}
	var pause_system := root.get_node("PauseSystem")
	var menu := pause_system.get_pause_menu() as PauseMenu
	menu.set_services_for_testing(relationships, locations, Fixtures.SaveStub.new(), Fixtures.SettingsStub.new())
	menu.call("_apply_mobile_navigation")
	for phone_size in [Vector2i(754, 496), Vector2i(1280, 720), Vector2i(1600, 720)]:
		root.size = phone_size
		pause_system.open_pause_menu()
		await _layout_frame()
		_check_bounds(menu.get_node("%MenuShell"), "Pause landing")
		_expect(menu.inventory_button.size.y >= MobileUi.TOUCH_TARGET, "Inventory keeps a full touch target")
		menu.show_characters_page()
		await _layout_frame()
		var compact := bool(menu.get("_compact_layout"))
		_expect(menu.get_node("%OwnerPanel").is_visible_in_tree(), "Characters opens on the list")
		_expect(menu.get_node("%CharacterDetail").is_visible_in_tree() != compact,
			"compact phones show one character panel at a time")
		menu.owner_buttons[0].pressed.emit()
		await _layout_frame()
		_expect(menu.get_node("%CharacterDetail").is_visible_in_tree(), "selecting a character reveals details")
		_expect(not compact or not menu.get_node("%OwnerPanel").is_visible_in_tree(),
			"compact detail replaces the list")
		_check_bounds(menu.get_node("%MenuShell"), "Character menu")
		_check_bounds(menu.get_node("%CharacterDetail"), "Character detail")
		menu.recent_changes_toggle.button_pressed = true
		await _layout_frame()
		_expect(menu.recent_changes_panel.is_visible_in_tree(), "optional history opens on mobile")
		_expect(menu.recent_changes_toggle.size.y >= MobileUi.TOUCH_TARGET, "history keeps a full touch target")
		var social_scroll: ScrollContainer = menu.get_node("%SocialScroll")
		_expect(social_scroll.get_child(0).size.x <= social_scroll.size.x + 1.0,
			"expanded history fits without horizontal overflow")
		_expect(social_scroll.get_v_scroll_bar().max_value > social_scroll.size.y,
			"long relationship history scrolls inside character details")
		menu.recent_changes_toggle.button_pressed = false
		var profile_scroll: ScrollContainer = menu.get("_mobile_profile_scroll")
		_expect(profile_scroll.get_v_scroll_bar().max_value > profile_scroll.size.y,
			"long character descriptions can scroll")
		var subject := menu.get_selected_subject_id()
		menu.next_subject_button.pressed.emit()
		_expect(menu.get_selected_subject_id() != subject, "subject arrows still browse relationship targets")
		menu.go_back()
		if compact:
			_expect(menu.current_page == PauseMenu.PAGE_CHARACTERS,
				"Back from compact detail returns to the character list")
			menu.go_back()
		_expect(menu.current_page == PauseMenu.PAGE_LANDING and paused,
			"Back leaves the menu paused at its landing")
		for page in [PauseMenu.PAGE_SAVE, PauseMenu.PAGE_LOAD, PauseMenu.PAGE_OPTIONS]:
			match page:
				PauseMenu.PAGE_SAVE: menu.show_save_page()
				PauseMenu.PAGE_LOAD: menu.show_load_page()
				PauseMenu.PAGE_OPTIONS: menu.show_options_page()
			await _layout_frame()
			_check_bounds(menu.get_node("%MenuShell"), "Pause " + String(page))
			_check_bounds(menu.back_button, "Page Back")
			var scroll: ScrollContainer = menu.get("_mobile_page_scrolls")[page]
			_expect(scroll.get_child(0).size.x <= scroll.size.x + 1.0,
				String(page) + " content fits without horizontal overflow")
		menu.go_back()
		menu.inventory_button.pressed.emit()
		hud.close_inventory()
		_expect(menu.is_open() and paused, "Inventory returns to the responsive pause menu")
		pause_system.close_pause_menu()
	# Resize with a selected subject: presentation must not reset game data.
	pause_system.open_pause_menu()
	menu.show_characters_page()
	menu.select_owner("character_00")
	menu.browse_subject(1)
	var selected_subject := menu.get_selected_subject_id()
	root.size = Vector2i(754, 496)
	await _layout_frame()
	_expect(menu.get_selected_subject_id() == selected_subject,
		"resizing to compact keeps the selected relationship subject")
	_expect(menu.get_node("%CharacterDetail").is_visible_in_tree(), "selected detail stays open after resizing")
	pause_system.close_pause_menu()
	hud.unbind_player_inventory(inventory)
	player.free()
	var title = load("res://scenes/levels/title_screen.tscn").instantiate()
	root.add_child(title)
	title.call("_apply_mobile_navigation")
	var expected_slider_bottom: Control = (
		title.music_volume_slider
		if title.get("music_volume_slider") != null and title.music_volume_slider.visible
		else (
			title.sfw_mode_toggle
			if title.sfw_mode_toggle != null and title.sfw_mode_toggle.visible
			else title.back_options_button
		)
	)
	_expect(title.master_volume_slider.get_node_or_null(title.master_volume_slider.focus_neighbor_bottom)
		== expected_slider_bottom, "title focus navigation follows the scroll layout")
	for phone_size in [Vector2i(754, 496), Vector2i(1280, 720)]:
		root.size = phone_size
		await _layout_frame()
		_check_bounds(title.get_node("MenuMargin/TitleStack"), "Title menu")
		title.call("_show_options_menu")
		await _layout_frame()
		_check_bounds(title.get_node("OptionsMenu/OptionsCenter/OptionsPanel"), "Title options")
		_check_bounds(title.back_options_button, "Title Back")
		title.call("_show_save_file_menu")
		await _layout_frame()
		_check_bounds(title.get_node("SaveFileMenu/LoadMenuCenter/LoadPanel"), "Title load")
		title.call("_hide_save_file_menu")
	title.free()
	var safe := MobileUi.safe_rect_from_display(Rect2(0, 0, 1000, 500),
		Rect2(120, 50, 1820, 880), Transform2D(Vector2(2, 0), Vector2(0, 2), Vector2(20, 10)))
	_expect(safe.is_equal_approx(Rect2(62, 32, 886, 416)),
		"safe area converts physical cutout bounds through viewport scaling and window offset")
	_expect(MobileUi.BASE_THEME.default_font_size == 14, "the desktop base theme remains unchanged")
	if failures.is_empty():
		print("Mobile menu layout and navigation checks passed.")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _layout_frame() -> void:
	await process_frame
	await process_frame
	await process_frame
	await process_frame


func _check_bounds(control: Control, description: String) -> void:
	var rect := control.get_global_rect()
	var safe := MobileUi.get_safe_rect(root)
	_expect(safe.grow(1.0).encloses(rect), "%s fits safe bounds: %s inside %s" % [description, rect, safe])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
