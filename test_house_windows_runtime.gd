extends SceneTree

## Runtime verification for individual interactive house exterior windows:
## - All 4 windows start closed with house_windows_closed.png (+ _n.png normal map)
## - Pressing C (`charm`) opens/closes only the window the player stands in front of
## - Opening during day shows house_windows_day.png (light off); opening at night
##   shows house_windows_night.png (individual night PointLight2D on)
## - Open windows automatically track day <-> night transitions; closed windows stay closed
## - Individual open/closed state persists via SaveSystem across scene reloads

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	await _run_tests()
	_finish()


func _run_tests() -> void:
	var save_system := root.get_node_or_null("/root/SaveSystem")
	var world_time := root.get_node_or_null("/root/WorldTime")
	_clear_window_save_keys(save_system)

	if world_time != null:
		world_time.call("set_total_hours", 13.0)

	var scene: PackedScene = load("res://scenes/testscenes/realtest1.tscn")
	_expect(scene != null, "realtest1.tscn loads cleanly")
	if scene == null:
		return

	var yard := scene.instantiate()
	root.add_child(yard)
	await _step_frames(4)

	var house := yard.get_node_or_null("HouseExterior") as HouseExteriorDayNight
	var player := yard.get_node_or_null("Player") as CharacterBody2D
	_expect(house != null, "HouseExterior exists with HouseExteriorDayNight script")
	_expect(player != null, "Player exists in realtest1")
	if house == null or player == null:
		yard.queue_free()
		return

	var windows := house.get_house_windows()
	_expect(windows.size() == 4, "HouseExterior exposes 4 individual HouseWindow nodes (got %d)" % windows.size())
	if windows.size() != 4:
		yard.queue_free()
		return

	var left_outer := yard.get_node_or_null("HouseExterior/HouseWindows/WindowLeftOuter") as HouseWindow
	var left_inner := yard.get_node_or_null("HouseExterior/HouseWindows/WindowLeftInner") as HouseWindow
	var right_inner := yard.get_node_or_null("HouseExterior/HouseWindows/WindowRightInner") as HouseWindow
	var right_outer := yard.get_node_or_null("HouseExterior/HouseWindows/WindowRightOuter") as HouseWindow
	_expect(
		left_outer != null and left_inner != null and right_inner != null and right_outer != null,
		"All 4 named HouseWindow nodes exist under HouseExterior/HouseWindows"
	)

	# Ensure daytime state (13:00)
	house.apply_for_hour(13.0)
	await _step_frames(2)

	for win in windows:
		_expect(not win.is_window_open(), "%s starts closed" % win.name)
		_expect(
			_sprite_diffuse_ends_with(win, "house_windows_closed.png"),
			"%s starts with house_windows_closed.png texture" % win.name
		)
		_expect(
			_sprite_normal_ends_with(win, "house_windows_closed_n.png"),
			"%s binds house_windows_closed_n.png normal map" % win.name
		)
		var light := win.get_window_light()
		_expect(light != null and not light.enabled and is_zero_approx(light.energy), "%s light starts off" % win.name)

	# 1) Stand in front of WindowLeftOuter during daytime and press C (`charm`).
	await _move_player_to_window(player, left_outer)
	var router := player.get_node_or_null("InteractionRouter") as InteractionRouter
	_expect(router != null, "Player has InteractionRouter")
	if router != null:
		_expect(
			router.get_focused_interactable() == left_outer,
			"Standing in front of WindowLeftOuter focuses it in InteractionRouter"
		)
		_expect(
			router.get_interaction_prompt() == "Open window",
			"Focused closed window reports 'Open window' prompt"
		)
		var prompt_pos := left_outer.get_interaction_prompt_position(player)
		_expect(
			prompt_pos.y < left_outer.global_position.y - 30.0,
			"C prompt sits cleanly above the window frame"
		)

	_press_and_release_action(player, &"up")
	await _step_frames(2)

	_expect(left_outer.is_window_open(), "Pressing C opens WindowLeftOuter")
	_expect(
		_sprite_diffuse_ends_with(left_outer, "house_windows_day.png"),
		"Opening WindowLeftOuter in daylight displays house_windows_day.png"
	)
	_expect(
		_sprite_normal_ends_with(left_outer, "house_windows_day_n.png"),
		"Opening WindowLeftOuter in daylight binds house_windows_day_n.png"
	)
	_expect(
		not left_outer.get_window_light().enabled,
		"Open window night light stays off during daylight"
	)
	for other in [left_inner, right_inner, right_outer]:
		_expect(
			not other.is_window_open() and _sprite_diffuse_ends_with(other, "house_windows_closed.png"),
			"%s remains closed when only WindowLeftOuter is opened" % other.name
		)

	# 2) Advance to night (22:00): open WindowLeftOuter switches to night variant + lights up;
	#    closed windows remain closed and dark.
	if world_time != null:
		world_time.call("set_total_hours", 22.0)
	house.apply_for_hour(22.0)
	await _step_frames(2)

	_expect(
		_sprite_diffuse_ends_with(left_outer, "house_windows_night.png"),
		"Open WindowLeftOuter automatically switches to house_windows_night.png at night"
	)
	_expect(
		_sprite_normal_ends_with(left_outer, "house_windows_night_n.png"),
		"Open WindowLeftOuter binds house_windows_night_n.png at night"
	)
	_expect(
		left_outer.get_window_light().enabled and left_outer.get_window_light().energy > 0.2,
		"Open WindowLeftOuter turns on its warm night PointLight2D at night"
	)
	for other in [left_inner, right_inner, right_outer]:
		_expect(
			_sprite_diffuse_ends_with(other, "house_windows_closed.png"),
			"Closed %s stays shuttered at night" % other.name
		)
		_expect(
			not other.get_window_light().enabled and is_zero_approx(other.get_window_light().energy),
			"Closed %s keeps its night PointLight2D off at night" % other.name
		)

	# 3) Move to WindowRightInner at night and press C: opens directly to night variant + light on.
	await _move_player_to_window(player, right_inner)
	_expect(
		router != null and router.get_focused_interactable() == right_inner,
		"Standing in front of WindowRightInner focuses it"
	)
	_press_and_release_action(player, &"up")
	await _step_frames(2)

	_expect(right_inner.is_window_open(), "Pressing C opens WindowRightInner at night")
	_expect(
		_sprite_diffuse_ends_with(right_inner, "house_windows_night.png"),
		"Opening WindowRightInner at night shows house_windows_night.png immediately"
	)
	_expect(
		right_inner.get_window_light().enabled and right_inner.get_window_light().energy > 0.2,
		"Opening WindowRightInner at night turns on its night light"
	)
	_expect(
		not left_inner.is_window_open() and not right_outer.is_window_open(),
		"Adjacent windows WindowLeftInner and WindowRightOuter remain closed"
	)

	# 4) Press C again on WindowRightInner at night: closes it back to closed sprite + light off.
	_press_and_release_action(player, &"up")
	await _step_frames(2)
	_expect(not right_inner.is_window_open(), "Pressing C again closes WindowRightInner")
	_expect(
		_sprite_diffuse_ends_with(right_inner, "house_windows_closed.png"),
		"Closing WindowRightInner restores house_windows_closed.png"
	)
	_expect(
		not right_inner.get_window_light().enabled,
		"Closing WindowRightInner turns its night light off"
	)

	yard.queue_free()
	await _step_frames(2)

	# 5) Reload realtest1.tscn: WindowLeftOuter should persist open (night variant at 22:00),
	#    while the other 3 remain closed.
	if save_system != null:
		var yard_reloaded := scene.instantiate()
		root.add_child(yard_reloaded)
		await _step_frames(4)
		var reloaded_left_outer := yard_reloaded.get_node_or_null(
			"HouseExterior/HouseWindows/WindowLeftOuter"
		) as HouseWindow
		var reloaded_right_inner := yard_reloaded.get_node_or_null(
			"HouseExterior/HouseWindows/WindowRightInner"
		) as HouseWindow
		_expect(
			reloaded_left_outer != null
			and reloaded_left_outer.is_window_open()
			and _sprite_diffuse_ends_with(reloaded_left_outer, "house_windows_night.png"),
			"WindowLeftOuter persists open in the right night variant after scene reload"
		)
		_expect(
			reloaded_right_inner != null
			and not reloaded_right_inner.is_window_open()
			and _sprite_diffuse_ends_with(reloaded_right_inner, "house_windows_closed.png"),
			"Closed WindowRightInner stays closed after scene reload"
		)
		yard_reloaded.queue_free()
		await _step_frames(2)


	# 6) Verify 4-window room mappings and closed vs open peek gating
	var yard_peek := scene.instantiate()
	root.add_child(yard_peek)
	await _step_frames(4)
	var peek_player := yard_peek.get_node_or_null("Player") as CharacterBody2D
	var expected_rooms := {
		"WindowLeftOuter": &"bedroom",
		"WindowLeftInner": &"classroom",
		"WindowRightInner": &"kitchen",
		"WindowRightOuter": &"hall",
	}
	for win_name in expected_rooms.keys():
		var w := yard_peek.get_node_or_null("HouseExterior/HouseWindows/" + win_name) as HouseWindow
		_expect(w != null and w.peek_room_id == expected_rooms[win_name], "%s maps to %s" % [win_name, String(expected_rooms[win_name])])
	var w_kitchen := yard_peek.get_node_or_null("HouseExterior/HouseWindows/WindowRightInner") as HouseWindow
	if peek_player != null and w_kitchen != null:
		w_kitchen.set_window_open(false, false)
		await _move_player_to_window(peek_player, w_kitchen)
		_expect(not w_kitchen.can_peek(peek_player), "Closed window rejects [C] peek")
		w_kitchen.set_window_open(true, false)
		await _step_frames(2)
		_expect(w_kitchen.can_peek(peek_player), "Open window allows [C] peek")
	yard_peek.queue_free()
	await _step_frames(2)

	# 7) Verify RealHomeTest in window-peek mode neutralizes Player, reveals only target room, and mounts glass overlay
	var runtime := root.get_node_or_null("/root/PlayerRuntime")
	if runtime != null:
		runtime.set("window_peek_session", {
			"active": true,
			"window_id": &"right_inner",
			"target_room": &"kitchen",
			"return_scene_path": "res://scenes/testscenes/realtest1.tscn",
			"return_position": Vector2(148.0, 381.0),
			"target_scene_path": "res://scenes/testscenes/realhometest.tscn",
			"saved_player_data": {},
		})
		var home_scene: PackedScene = load("res://scenes/testscenes/realhometest.tscn")
		var home := home_scene.instantiate()
		root.add_child(home)
		await _step_frames(4)
		var peek_ctrl := home.get_node_or_null("WindowPeekController") as RealHomeWindowPeekController
		var home_player := home.get_node_or_null("Player") as CanvasItem
		var kitchen_blackout := home.get_node_or_null("RoomBlackouts/KitchenBlackout") as Polygon2D
		var bedroom_blackout := home.get_node_or_null("RoomBlackouts/BedroomBlackout") as Polygon2D
		_expect(peek_ctrl != null and peek_ctrl.is_peek_active(), "WindowPeekController activates in realhometest during peek")
		_expect(home_player != null and not home_player.visible and not home_player.is_in_group(&"player"), "Player is hidden and removed from player group during peek")
		_expect(kitchen_blackout != null and not kitchen_blackout.visible, "Peeked room (Kitchen) is revealed")
		_expect(bedroom_blackout != null and bedroom_blackout.visible, "Non-peeked room (Bedroom) remains blacked out")
		_expect(peek_ctrl != null and peek_ctrl.get_peek_camera() != null and peek_ctrl.get_glass_overlay() != null, "Peek camera and glass tint overlay are active")
		home.queue_free()
		await _step_frames(2)
		runtime.call("clear_window_peek_session")

	_clear_window_save_keys(save_system)


func _move_player_to_window(player: CharacterBody2D, win: HouseWindow) -> void:
	player.global_position = Vector2(win.global_position.x, 381.0)
	player.velocity = Vector2.ZERO
	# Force physics & Area2D overlap synchronization
	for _i in 6:
		await physics_frame
	await process_frame


func _press_and_release_action(player: Node, action_name: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action_name
	press.pressed = true
	player.call("_unhandled_input", press)
	var release := InputEventAction.new()
	release.action = action_name
	release.pressed = false
	player.call("_unhandled_input", release)


func _sprite_diffuse_ends_with(win: HouseWindow, suffix: String) -> bool:
	var sprite := win.get_window_sprite()
	if sprite == null or sprite.texture == null:
		return false
	if sprite.texture is CanvasTexture:
		var ct := sprite.texture as CanvasTexture
		return ct.diffuse_texture != null and ct.diffuse_texture.resource_path.ends_with(suffix)
	return sprite.texture.resource_path.ends_with(suffix)


func _sprite_normal_ends_with(win: HouseWindow, suffix: String) -> bool:
	var sprite := win.get_window_sprite()
	if sprite == null or not (sprite.texture is CanvasTexture):
		return false
	var ct := sprite.texture as CanvasTexture
	return ct.normal_texture != null and ct.normal_texture.resource_path.ends_with(suffix)


func _clear_window_save_keys(save_system: Node) -> void:
	if save_system == null or not save_system.has_method("erase_value"):
		return
	for win_id in [&"left_outer", &"left_inner", &"right_inner", &"right_outer"]:
		save_system.call("erase_value", StringName("house_window_open_%s" % String(win_id)))


func _step_frames(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("HOUSE_WINDOWS_RUNTIME_OK")
	else:
		for failure in failures:
			push_error("HOUSE WINDOWS TEST FAILURE: " + failure)
		print("HOUSE_WINDOWS_RUNTIME_FAILED (%d)" % failures.size())
	quit(1 if not failures.is_empty() else 0)
