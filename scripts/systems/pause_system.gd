extends Node

signal hit_stop_started(seconds: float)
signal hit_stop_finished()
signal pause_state_changed(is_paused: bool, is_manual: bool)

@export var pause_action: StringName = &"pause"
@export var map_action: StringName = &"map"
@export var pause_menu_scene: PackedScene = preload("res://ui/pause/pause_menu.tscn")
@export var stats_overlay_scene: PackedScene = preload("res://scenes/ui/character_stats_overlay.tscn")
@export_file("*.tscn") var title_scene_path: String = "res://scenes/levels/title_screen.tscn"
@export var hit_stop_enabled: bool = true
@export_range(0.0, 0.08, 0.001) var maximum_hit_stop_seconds: float = 0.06

var pause_menu: PauseMenu
var stats_overlay: CharacterStatsOverlay
var world_progression_lock_token: int = 0
var _manual_pause_requested: bool = false
var _last_emitted_paused: bool = false
var _last_emitted_manual: bool = false
var _hit_stop_until_usec: int = 0
var _hit_stop_started_usec: int = 0
var _hit_stop_started_frame: int = 0
var _hit_stop_source: WeakRef
var _hit_stop_scene_id: int = 0
var _hit_stop_epoch: int = 0
var _buffered_combat_inputs: Array[InputEvent] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_input(true)
	set_process(false)
	get_tree().paused = false
	get_tree().quit_on_go_back = false
	var loader := get_node_or_null("/root/SceneLoader")
	if loader != null:
		loader.scene_load_started.connect(_on_hit_stop_scene_change)


func request_hit_stop(seconds: float, source: Node) -> bool:
	if not hit_stop_enabled or not is_finite(seconds) or seconds <= 0.0:
		return false
	if source == null or not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion():
		return false
	if _manual_pause_requested or _is_game_over_active():
		return false
	if get_tree().paused and not is_hit_stop_active():
		return false
	var loader := get_node_or_null("/root/SceneLoader")
	if loader != null and bool(loader.call("is_scene_transition_in_progress")):
		return false
	var duration := clampf(seconds, 0.0, maximum_hit_stop_seconds)
	if duration <= 0.0:
		return false
	var now := Time.get_ticks_usec()
	var requested_end := now + int(duration * 1000000.0)
	if is_hit_stop_active():
		# Simultaneous hits can use the longer stop, never add their durations.
		var limit := _hit_stop_started_usec + int(maximum_hit_stop_seconds * 1000000.0)
		_hit_stop_until_usec = mini(maxi(_hit_stop_until_usec, requested_end), limit)
		return true
	_hit_stop_epoch += 1
	_hit_stop_started_usec = now
	_hit_stop_until_usec = requested_end
	_hit_stop_started_frame = Engine.get_process_frames()
	_hit_stop_source = weakref(source)
	_hit_stop_scene_id = _current_scene_id()
	_buffered_combat_inputs.clear()
	_apply_pause_state()
	set_process(true)
	hit_stop_started.emit(duration)
	return true


func is_hit_stop_active() -> bool:
	return _hit_stop_until_usec != 0


func is_hit_stop_only() -> bool:
	return is_hit_stop_active() and not _manual_pause_requested


func cancel_hit_stop() -> void:
	_hit_stop_epoch += 1
	_finish_hit_stop(false)


func _process(_delta: float) -> void:
	var source := _hit_stop_source.get_ref() as Node if _hit_stop_source != null else null
	if source == null or source.is_queued_for_deletion() or _current_scene_id() != _hit_stop_scene_id:
		cancel_hit_stop()
	elif Time.get_ticks_usec() >= _hit_stop_until_usec and Engine.get_process_frames() > _hit_stop_started_frame:
		_finish_hit_stop(true)


func _finish_hit_stop(replay_inputs: bool) -> void:
	if not is_hit_stop_active():
		return
	var pending := _buffered_combat_inputs.duplicate()
	var source_ref := _hit_stop_source
	var scene_id := _hit_stop_scene_id
	_buffered_combat_inputs.clear()
	_hit_stop_until_usec = 0
	_hit_stop_source = null
	set_process(false)
	_apply_pause_state()
	hit_stop_finished.emit()
	if replay_inputs and not get_tree().paused and not pending.is_empty():
		call_deferred("_replay_hit_stop_inputs", pending, source_ref, scene_id, _hit_stop_epoch)


func _replay_hit_stop_inputs(events: Array, source_ref: WeakRef, scene_id: int, epoch: int) -> void:
	if epoch != _hit_stop_epoch or get_tree().paused or scene_id != _current_scene_id():
		return
	var source := source_ref.get_ref() as Node if source_ref != null else null
	if source == null or not source.is_inside_tree() or source.is_queued_for_deletion():
		return
	for event: InputEvent in events:
		if get_tree().paused or not is_instance_valid(source) or source.is_queued_for_deletion():
			break
		if source.has_method("_unhandled_input"):
			# Replay intent to the same player; do not mutate Input's held-key state.
			source.call("_unhandled_input", event)


func _current_scene_id() -> int:
	var scene := get_tree().current_scene
	return scene.get_instance_id() if scene != null else 0


func _on_hit_stop_scene_change(_scene_path: String) -> void:
	cancel_hit_stop()


func _apply_pause_state() -> void:
	var should_pause := _manual_pause_requested or is_hit_stop_active()
	_set_world_progression_paused(should_pause)
	get_tree().paused = should_pause
	if should_pause != _last_emitted_paused or _manual_pause_requested != _last_emitted_manual:
		_last_emitted_paused = should_pause
		_last_emitted_manual = _manual_pause_requested
		pause_state_changed.emit(should_pause, _manual_pause_requested)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	# Android Back follows the same input route as Escape, so the active modal
	# gets first refusal and narrative dialogue keeps its existing behavior.
	var back_event := InputEventKey.new()
	back_event.keycode = KEY_ESCAPE
	back_event.physical_keycode = KEY_ESCAPE
	back_event.pressed = true
	Input.parse_input_event(back_event)
	var release_event := InputEventKey.new()
	release_event.keycode = KEY_ESCAPE
	release_event.physical_keycode = KEY_ESCAPE
	Input.parse_input_event(release_event)


func _unhandled_input(event: InputEvent) -> void:
	if is_hit_stop_only():
		for action in [&"attack", &"dash", &"jump", &"crouch"]:
			if event.is_action(action) and not event.is_echo():
				if _buffered_combat_inputs.size() < 8:
					_buffered_combat_inputs.append(event.duplicate() as InputEvent)
				get_viewport().set_input_as_handled()
				return
	if (
		is_pause_menu_open()
		and pause_menu != null
		and pause_menu.has_method("is_listening_for_rebind")
		and bool(pause_menu.call("is_listening_for_rebind"))
	):
		return

	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return

	var is_pause_pressed := pause_action != &"" and event.is_action_pressed(pause_action)
	if (
		not is_pause_pressed
		and key_event != null
		and key_event.pressed
		and (key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE)
	):
		# Safety fallback: Esc can never be bound to non-pause gameplay actions, so if
		# the player rebound pause to a gamepad/other key they can never lock themselves out.
		is_pause_pressed = true
	var is_map_pressed := (
		map_action != &""
		and InputMap.has_action(map_action)
		and event.is_action_pressed(map_action)
	)
	if not is_pause_pressed and not is_map_pressed:
		return
	if _is_game_over_active():
		return

	if is_map_pressed:
		if is_pause_menu_open():
			get_viewport().set_input_as_handled()
			if pause_menu != null and pause_menu.get_current_page() == PauseMenu.PAGE_MAP:
				close_pause_menu()
			elif pause_menu != null:
				pause_menu.show_map_page()
			return
		if (get_tree().paused and not is_hit_stop_only()) or not _is_gameplay_available():
			return
		get_viewport().set_input_as_handled()
		open_map_menu()
		return

	if is_pause_menu_open():
		get_viewport().set_input_as_handled()
		pause_menu.go_back()
		return
	# A paused tree without this menu belongs to inventory, cooking, dialogue,
	# or another modal owner. Escape must never unpause behind that UI.
	if (get_tree().paused and not is_hit_stop_only()) or not _is_gameplay_available():
		return

	get_viewport().set_input_as_handled()
	open_pause_menu()


func set_paused(should_pause: bool, show_ui: bool = true) -> void:
	_manual_pause_requested = should_pause
	if should_pause:
		# A menu, cooking panel or game-over screen takes over the pause. Ending
		# the transient effect must not unpause behind it or replay combat input.
		cancel_hit_stop()
	_apply_pause_state()
	_clear_legacy_pause_presentation()
	if should_pause and show_ui and not _is_game_over_active():
		# Keep the independent P-key inspector lazily available without using it
		# as the Escape presentation.
		_ensure_stats_overlay()
		_clear_legacy_pause_presentation()
		_ensure_pause_menu()
		if pause_menu != null:
			var hud := get_node_or_null("/root/PlayerHud")
			pause_menu.show_menu(
				hud != null and bool(hud.call("is_inventory_available"))
			)
	else:
		_hide_pause_menu()


func open_pause_menu() -> void:
	if _is_game_over_active() or not _is_gameplay_available():
		return
	set_paused(true, true)


func open_map_menu() -> void:
	if _is_game_over_active() or not _is_gameplay_available():
		return
	set_paused(true, true)
	if pause_menu != null:
		pause_menu.show_map_page()


func open_style_menu(character_id: StringName = &"") -> void:
	if _is_game_over_active() or not _is_gameplay_available():
		return
	set_paused(true, true)
	if pause_menu != null and pause_menu.has_method("show_style_page"):
		pause_menu.call("show_style_page", character_id)


func toggle_map_menu() -> void:
	if is_pause_menu_open():
		if pause_menu != null and pause_menu.get_current_page() == PauseMenu.PAGE_MAP:
			close_pause_menu()
		elif pause_menu != null:
			pause_menu.show_map_page()
		return
	open_map_menu()


func close_pause_menu() -> void:
	set_paused(false, false)


func is_pause_menu_open() -> bool:
	return (
		pause_menu != null
		and is_instance_valid(pause_menu)
		and pause_menu.is_open()
	)


func get_pause_menu() -> PauseMenu:
	_ensure_pause_menu()
	return pause_menu


func _ensure_pause_menu() -> void:
	if pause_menu != null and is_instance_valid(pause_menu):
		return
	if pause_menu_scene == null:
		return
	pause_menu = pause_menu_scene.instantiate() as PauseMenu
	if pause_menu == null:
		return
	pause_menu.name = "PauseMenu"
	get_tree().root.add_child(pause_menu)
	pause_menu.resume_requested.connect(close_pause_menu)
	pause_menu.inventory_requested.connect(_on_inventory_requested)
	pause_menu.load_slot_requested.connect(_on_load_slot_requested)
	pause_menu.return_to_title_requested.connect(_on_return_to_title_requested)


func _hide_pause_menu() -> void:
	if pause_menu != null and is_instance_valid(pause_menu):
		pause_menu.hide_menu()


func _on_inventory_requested() -> void:
	if not is_pause_menu_open():
		return
	var hud := get_node_or_null("/root/PlayerHud")
	if hud != null:
		hud.call("open_inventory", true)



func _on_load_slot_requested(slot: String) -> void:
	close_pause_menu()
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system == null or not save_system.has_method("load_game"):
		return
	if not bool(save_system.call("load_game", slot)):
		open_pause_menu()
		if pause_menu != null:
			pause_menu.show_load_page()


func _on_return_to_title_requested() -> void:
	close_pause_menu()
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("change_scene"):
		if bool(scene_loader.call("change_scene", title_scene_path)):
			return
	get_tree().change_scene_to_file(title_scene_path)


func _clear_legacy_pause_presentation() -> void:
	# Only unwind the overlay's old pause-owned mode. A developer who toggled the
	# independent P-key inspector keeps that choice; the new menu simply renders
	# above it on a higher CanvasLayer.
	if (
		stats_overlay != null
		and is_instance_valid(stats_overlay)
		and stats_overlay.has_method("hide_pause_overlay")
	):
		stats_overlay.hide_pause_overlay()


func _ensure_stats_overlay() -> void:
	if stats_overlay != null and is_instance_valid(stats_overlay):
		return

	stats_overlay = _find_stats_overlay(get_tree().root)
	if stats_overlay != null:
		return

	if stats_overlay_scene == null:
		return

	stats_overlay = stats_overlay_scene.instantiate() as CharacterStatsOverlay
	if stats_overlay == null:
		return

	stats_overlay.name = "PauseStatsOverlay"
	get_tree().root.add_child(stats_overlay)


func _set_world_progression_paused(should_pause: bool) -> void:
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow == null:
		return

	if should_pause:
		if world_progression_lock_token == 0:
			world_progression_lock_token = int(gameplay_flow.call(
				"acquire_world_progression_lock", self, &"pause_system"
			))
		return

	if world_progression_lock_token != 0:
		gameplay_flow.call(
			"release_world_progression_lock", world_progression_lock_token, self
		)
		world_progression_lock_token = 0


func _is_game_over_active() -> bool:
	var game_over_screen := get_node_or_null("/root/GameOverScreen")
	return (
		game_over_screen != null
		and game_over_screen.has_method("is_game_over_active")
		and bool(game_over_screen.call("is_game_over_active"))
	)


func _is_gameplay_available() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	return player != null and is_instance_valid(player) and not player.is_queued_for_deletion()


func _find_stats_overlay(node: Node) -> CharacterStatsOverlay:
	if node == null or not is_instance_valid(node):
		return null

	var overlay := node as CharacterStatsOverlay
	if overlay != null:
		return overlay

	for child in node.get_children():
		var found := _find_stats_overlay(child)
		if found != null:
			return found

	return null
