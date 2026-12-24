extends SceneTree

const SETTINGS_SCRIPT := preload("res://scripts/systems/game_settings.gd")
const PROMPT_SCENE := preload("res://scenes/ui/interaction_key_prompt.tscn")
const TITLE_SCENE_PATH := "res://scenes/levels/title_screen.tscn"
const TEST_SETTINGS_PATH := "user://test_control_keybindings_runtime.cfg"

var failures: Array[String] = []
var completed_sections: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	await process_frame
	await process_frame

	var global_settings := root.get_node_or_null("GameSettings") as GameSettingsSystem
	_expect(global_settings != null, "GameSettings autoload is registered")
	if global_settings == null:
		_finish()
		return

	# Snapshot existing bindings so we restore cleanly at the end without touching user config.
	var original_bindings: Dictionary = {}
	for action_name: StringName in global_settings.get_rebindable_actions():
		var ev := global_settings.get_action_binding(action_name)
		original_bindings[action_name] = ev.duplicate(true) if ev != null else null
	global_settings.reset_all_input_bindings(false)

	_test_default_snapshot_and_labels(global_settings)
	_test_rebinding_conflict_swap_and_escape_safety(global_settings)
	_test_persistence_and_resets_with_temp_file()
	await _test_live_prompt_and_hud_sync(global_settings)
	await _test_pause_menu_controls_tab(global_settings)
	await _test_title_screen_controls_tab(global_settings)

	_expect(completed_sections == 6, "All 6 keybinding test sections completed (got %d)" % completed_sections)

	# Restore clean defaults and clean up temp config file.
	global_settings.reset_all_input_bindings(false)
	for action_name: StringName in original_bindings.keys():
		var orig_ev := original_bindings[action_name] as InputEvent
		if orig_ev != null:
			var def_ev := global_settings.get_default_action_binding(action_name)
			if not GameSettingsSystem._events_equal(orig_ev, def_ev):
				global_settings.set_action_binding(action_name, orig_ev, false)
	original_bindings.clear()
	_remove_test_file()
	await process_frame
	_finish()


func _test_default_snapshot_and_labels(settings: GameSettingsSystem) -> void:
	var actions := settings.get_rebindable_actions()
	for required_action: StringName in [
		&"left", &"right", &"up", &"crouch", &"jump",
		&"attack", &"charm", &"attach_rope", &"attach_rope_npc",
		&"inventory", &"stats", &"map", &"pause",
		&"cast_mana_clone", &"cycle_magic_loadout",
		&"magic_loadout_1", &"magic_loadout_2", &"magic_loadout_3", &"magic_loadout_4",
	]:
		_expect(actions.has(required_action), "rebindable actions include %s" % String(required_action))

	_expect(not actions.has(&"debug_scripted_event_smoke"), "debug_scripted_event_smoke is excluded")
	_expect(not actions.has(&"ui_accept"), "ui_accept is excluded")

	_expect(settings.format_event_label(settings.get_action_binding(&"jump")) == "Space", "jump default formats as Space")
	_expect(settings.format_event_label(settings.get_action_binding(&"left")) == "Left Arrow", "left default formats as Left Arrow")
	_expect(settings.format_event_label(settings.get_action_binding(&"attack")) == "Z", "attack default formats as Z")
	_expect(settings.format_event_label(settings.get_action_binding(&"pause")) == "Esc", "pause default formats as Esc")
	_expect(not settings.has_any_modified_input_bindings(), "fresh defaults report zero modified bindings")

	var lmb := _make_mouse(MOUSE_BUTTON_LEFT)
	var rb := _make_joy_button(JOY_BUTTON_RIGHT_SHOULDER)
	var pad_a := _make_joy_button(JOY_BUTTON_A)
	var ls_left := _make_joy_motion(JOY_AXIS_LEFT_X, -1.0)
	var rt := _make_joy_motion(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_expect(settings.format_event_label(lmb) == "LMB", "MOUSE_BUTTON_LEFT formats as LMB")
	_expect(settings.format_event_label(rb) == "RB", "JOY_BUTTON_RIGHT_SHOULDER formats as RB")
	_expect(settings.format_event_label(pad_a) == "A", "JOY_BUTTON_A formats as A")
	_expect(settings.format_event_label(ls_left) == "LS Left", "negative LEFT_X formats as LS Left")
	_expect(settings.format_event_label(rt) == "RT", "TRIGGER_RIGHT formats as RT")

	completed_sections += 1


func _test_rebinding_conflict_swap_and_escape_safety(settings: GameSettingsSystem) -> void:
	var emitted: Array[StringName] = []
	var on_changed := func(action_name: StringName) -> void: emitted.append(action_name)
	settings.input_bindings_changed.connect(on_changed)

	# 1. Key rebind updates InputMap and emits signal.
	var key_k := _make_key(KEY_K)
	_expect(settings.set_action_binding(&"jump", key_k, false), "rebinding jump to K succeeds")
	_expect(emitted == [&"jump"], "input_bindings_changed emits [&'jump']")
	_expect(key_k.is_action_pressed(&"jump"), "InputMap immediately matches new key K for jump")
	_expect(not _make_key(KEY_SPACE).is_action_pressed(&"jump"), "old Space key no longer triggers jump")
	_expect(settings.is_action_binding_modified(&"jump"), "jump reports modified after rebind")

	# 2. Mouse button rebind.
	emitted.clear()
	var lmb := _make_mouse(MOUSE_BUTTON_LEFT)
	_expect(settings.set_action_binding(&"attack", lmb, false), "rebinding attack to LMB succeeds")
	_expect(emitted == [&"attack"], "input_bindings_changed emits [&'attack']")
	_expect(lmb.is_action_pressed(&"attack"), "InputMap immediately matches LMB for attack")

	# 3. Gamepad button rebind.
	emitted.clear()
	var rb := _make_joy_button(JOY_BUTTON_RIGHT_SHOULDER)
	_expect(settings.set_action_binding(&"charm", rb, false), "rebinding charm to RB succeeds")
	_expect(emitted == [&"charm"], "input_bindings_changed emits [&'charm']")
	_expect(rb.is_action_pressed(&"charm"), "InputMap immediately matches RB for charm")

	# 4. Gamepad axis rebind with deadzone and direction.
	emitted.clear()
	var ls_left := _make_joy_motion(JOY_AXIS_LEFT_X, -0.85)
	_expect(settings.set_action_binding(&"left", ls_left, false), "rebinding left to LS Left succeeds")
	_expect(emitted == [&"left"], "input_bindings_changed emits [&'left']")
	var bound_left := settings.get_action_binding(&"left") as InputEventJoypadMotion
	_expect(
		bound_left != null and bound_left.axis == JOY_AXIS_LEFT_X and bound_left.axis_value < 0.0,
		"left binding stores negative JOY_AXIS_LEFT_X direction"
	)
	_expect(
		is_equal_approx(InputMap.action_get_deadzone(&"left"), GameSettingsSystem.JOYPAD_AXIS_CAPTURE_DEADZONE),
		"joypad axis binding applies axis deadzone"
	)

	# 5. Conflict swapping: bind inventory (I) onto jump's current key (K) -> swaps jump to I and inventory to K.
	emitted.clear()
	_expect(settings.set_action_binding(&"inventory", _make_key(KEY_K), false), "conflicting rebind succeeds via clean swap")
	_expect(emitted.has(&"inventory") and emitted.has(&"jump"), "conflict swap emits input_bindings_changed for both actions")
	_expect(settings.format_event_label(settings.get_action_binding(&"inventory")) == "K", "inventory receives K")
	_expect(settings.format_event_label(settings.get_action_binding(&"jump")) == "I", "jump cleanly receives inventory's previous key I")
	var swap_info := settings.get_last_binding_change_info()
	_expect(StringName(swap_info.get("swapped_action", &"")) == &"jump", "swap metadata identifies swapped action")

	# 6. Esc safety: cannot bind Esc onto a non-pause action.
	_expect(not settings.set_action_binding(&"jump", _make_key(KEY_ESCAPE), false), "Esc cannot be bound onto jump")
	_expect(settings.format_event_label(settings.get_action_binding(&"jump")) == "I", "rejected Esc leaves jump intact")

	# 7. Pause safety: cannot swap Esc off pause onto another action.
	_expect(
		not settings.set_action_binding(&"pause", _make_key(KEY_M), false),
		"rebinding pause (while Esc) onto map's key M is rejected safely instead of putting Esc on map"
	)
	_expect(settings.format_event_label(settings.get_action_binding(&"map")) == "M", "map retains M after rejected pause swap")
	_expect(settings.format_event_label(settings.get_action_binding(&"pause")) == "Esc", "pause retains Esc after rejected swap")

	# Rebinding pause to an unused key (Tab) succeeds cleanly.
	_expect(settings.set_action_binding(&"pause", _make_key(KEY_TAB), false), "rebinding pause to unused Tab succeeds")
	_expect(settings.format_event_label(settings.get_action_binding(&"pause")) == "Tab", "pause updates to Tab")

	# 8. Reset back to defaults restores everything.
	settings.reset_all_input_bindings(false)
	_expect(not settings.has_any_modified_input_bindings(), "reset_all_input_bindings clears all modifications")
	_expect(settings.format_event_label(settings.get_action_binding(&"jump")) == "Space", "jump restored to Space")
	_expect(settings.format_event_label(settings.get_action_binding(&"attack")) == "Z", "attack restored to Z")
	_expect(settings.format_event_label(settings.get_action_binding(&"pause")) == "Esc", "pause restored to Esc")

	settings.input_bindings_changed.disconnect(on_changed)
	completed_sections += 1


func _test_persistence_and_resets_with_temp_file() -> void:
	_remove_test_file()

	var first := SETTINGS_SCRIPT.new() as GameSettingsSystem
	first.settings_path = TEST_SETTINGS_PATH
	root.add_child(first)

	_expect(first.set_action_binding(&"jump", _make_key(KEY_K), true), "temp GameSettings saves key binding")
	_expect(first.set_action_binding(&"attack", _make_mouse(MOUSE_BUTTON_RIGHT), true), "temp GameSettings saves mouse binding")
	_expect(first.set_action_binding(&"charm", _make_joy_button(JOY_BUTTON_Y), true), "temp GameSettings saves joypad button binding")
	_expect(first.set_action_binding(&"right", _make_joy_motion(JOY_AXIS_LEFT_X, 1.0), true), "temp GameSettings saves joypad axis binding")

	# Verify config file contains [input_bindings] section.
	var raw_cfg := ConfigFile.new()
	_expect(raw_cfg.load(TEST_SETTINGS_PATH) == OK, "temp settings file exists and loads")
	_expect(raw_cfg.has_section(GameSettingsSystem.INPUT_BINDINGS_SECTION), "settings file has [input_bindings] section")
	_expect(raw_cfg.has_section_key(GameSettingsSystem.INPUT_BINDINGS_SECTION, "jump"), "[input_bindings] persists jump")
	_expect(raw_cfg.has_section_key(GameSettingsSystem.INPUT_BINDINGS_SECTION, "attack"), "[input_bindings] persists attack")
	_expect(raw_cfg.has_section_key(GameSettingsSystem.INPUT_BINDINGS_SECTION, "charm"), "[input_bindings] persists charm")
	_expect(raw_cfg.has_section_key(GameSettingsSystem.INPUT_BINDINGS_SECTION, "right"), "[input_bindings] persists right")

	# Reset InputMap in memory (without persisting) to prove reload truly reads from disk.
	first.reset_all_input_bindings(false)
	_expect(first.format_event_label(first.get_action_binding(&"jump")) == "Space", "InputMap reset before reload verification")
	first.free()

	var restored := SETTINGS_SCRIPT.new() as GameSettingsSystem
	restored.settings_path = TEST_SETTINGS_PATH
	root.add_child(restored)
	_expect(restored.format_event_label(restored.get_action_binding(&"jump")) == "K", "reload restores custom key binding (K)")
	_expect(restored.format_event_label(restored.get_action_binding(&"attack")) == "RMB", "reload restores custom mouse binding (RMB)")
	_expect(restored.format_event_label(restored.get_action_binding(&"charm")) == "Y", "reload restores custom joypad button (Y)")
	_expect(restored.format_event_label(restored.get_action_binding(&"right")) == "LS Right", "reload restores custom joypad axis (LS Right)")
	_expect(
		is_equal_approx(InputMap.action_get_deadzone(&"right"), GameSettingsSystem.JOYPAD_AXIS_CAPTURE_DEADZONE),
		"reload restores custom joypad axis deadzone"
	)

	# Per-action reset restores project.godot default for jump only.
	_expect(restored.reset_action_binding(&"jump", true), "per-action reset for jump succeeds")
	_expect(not restored.is_action_binding_modified(&"jump"), "jump is no longer modified after per-action reset")
	_expect(restored.format_event_label(restored.get_action_binding(&"jump")) == "Space", "jump restored to Space")
	_expect(restored.format_event_label(restored.get_action_binding(&"attack")) == "RMB", "attack keeps custom RMB after resetting jump")

	# Test resetting a swapped pair resolves conflict cleanly without duplicates.
	_expect(restored.set_action_binding(&"jump", _make_key(KEY_I), false), "swap jump with inventory (I)")
	_expect(restored.format_event_label(restored.get_action_binding(&"inventory")) == "Space", "inventory holds Space after swap")
	_expect(restored.reset_action_binding(&"jump", false), "resetting swapped jump succeeds")
	_expect(restored.format_event_label(restored.get_action_binding(&"jump")) == "Space", "jump back to Space")
	_expect(restored.format_event_label(restored.get_action_binding(&"inventory")) == "I", "inventory automatically swapped back to I")

	# Global reset restores exact project.godot defaults including multi-event actions.
	_expect(restored.set_action_binding(&"cycle_magic_loadout", _make_key(KEY_R), true), "override multi-event cycle_magic_loadout")
	_expect(InputMap.action_get_events(&"cycle_magic_loadout").size() == 1, "custom binding replaces event list cleanly")
	restored.reset_all_input_bindings(true)
	_expect(not restored.has_any_modified_input_bindings(), "global reset restores all actions to defaults")
	_expect(
		InputMap.action_get_events(&"cycle_magic_loadout").size() == 2,
		"global reset restores exact multi-event project.godot snapshot for cycle_magic_loadout"
	)
	restored.free()

	_remove_test_file()
	completed_sections += 1


func _test_live_prompt_and_hud_sync(settings: GameSettingsSystem) -> void:
	settings.reset_all_input_bindings(false)

	var visual := PROMPT_SCENE.instantiate() as InteractionKeyPromptVisual
	root.add_child(visual)
	await process_frame

	visual.show_for_action(&"charm", Vector2(100.0, 100.0), true)
	_expect(visual.get_active_glyph_key() == &"c", "InteractionKeyPrompt initially displays C glyph for charm")

	# Rebind charm to E -> prompt updates live without calling show_for_action again!
	settings.set_action_binding(&"charm", _make_key(KEY_E), false)
	_expect(visual.get_active_glyph_key() == &"e", "InteractionKeyPrompt live-syncs to E glyph when charm is rebound to E")

	# Rebind charm to RMB -> prompt switches to fallback text RMB!
	settings.set_action_binding(&"charm", _make_mouse(MOUSE_BUTTON_RIGHT), false)
	_expect(
		visual.get_active_glyph_key() == &"" and visual.get_active_fallback_text() == "RMB",
		"InteractionKeyPrompt live-syncs to RMB text keycap when rebound to mouse button"
	)

	# Rebind charm to Gamepad A -> prompt updates to A!
	settings.set_action_binding(&"charm", _make_joy_button(JOY_BUTTON_A), false)
	_expect(
		visual.get_active_glyph_key() == &"" and visual.get_active_fallback_text() == "A",
		"InteractionKeyPrompt live-syncs to A when rebound to gamepad button A"
	)

	# Reset restores C glyph live!
	settings.reset_action_binding(&"charm", false)
	_expect(visual.get_active_glyph_key() == &"c", "InteractionKeyPrompt live-reverts to C glyph on reset")

	visual.queue_free()

	# Also verify MagicLoadoutHudWidget updates hotkey labels live on rebind!
	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	var hud := root.get_node_or_null("PlayerHud")
	if progression != null and hud != null and hud.has_method("get_magic_loadout_widget"):
		var was_awakened := progression.is_mana_awakened()
		if not was_awakened:
			progression.unlock_magic_for_testing(true)
		var widget := hud.call("get_magic_loadout_widget") as MagicLoadoutHudWidget
		if widget != null:
			widget.refresh_now()
			settings.set_action_binding(&"magic_loadout_1", _make_key(KEY_F1), false)
			settings.set_action_binding(&"cycle_magic_loadout", _make_key(KEY_R), false)
			var hud_state := widget.get_hud_state()
			_expect(String(hud_state.get("active_hotkey", "")) == "F1", "MagicLoadoutHudWidget live-syncs slot 1 hotkey label to F1")
			_expect(widget._cycle_key_label != null and widget._cycle_key_label.text == "R", "MagicLoadoutHudWidget live-syncs cycle key label to R")
			settings.reset_all_input_bindings(false)
			hud_state = widget.get_hud_state()
			_expect(String(hud_state.get("active_hotkey", "")) == "1", "MagicLoadoutHudWidget reverts slot 1 label to 1 on reset")
			_expect(widget._cycle_key_label != null and widget._cycle_key_label.text == "Q", "MagicLoadoutHudWidget reverts cycle label to Q on reset")
		if not was_awakened:
			progression.reset_progression(false)

	await process_frame
	completed_sections += 1


func _test_pause_menu_controls_tab(settings: GameSettingsSystem) -> void:
	settings.reset_all_input_bindings(false)
	var pause_system := root.get_node("PauseSystem")
	pause_system.set_paused(true, true)
	var menu := pause_system.get_pause_menu() as PauseMenu
	menu.show_options_page()
	await process_frame
	await process_frame

	_expect(menu.get_selected_options_tab() == PauseMenu.OPTIONS_TAB_GENERAL, "Options opens on General tab by default")
	_expect(menu.options_general_tab != null and menu.options_general_tab.visible, "General tab content is visible by default")
	_expect(menu.options_controls_panel != null and not menu.options_controls_panel.visible, "Controls tab starts hidden")

	# Switch to Controls tab.
	menu.options_tab_controls.pressed.emit()
	await process_frame
	await process_frame
	_expect(menu.get_selected_options_tab() == PauseMenu.OPTIONS_TAB_CONTROLS, "Clicking Controls tab switches to Controls")
	_expect(not menu.options_general_tab.visible and menu.options_controls_panel.visible, "Controls panel becomes visible and hides General")

	var shell := menu.get_node("PauseRoot/Center/MenuShell") as Control
	var panel := menu.get_control_bindings_panel()
	_expect(root.get_visible_rect().encloses(shell.get_global_rect()), "Pause Options -> Controls fits inside 754x496 viewport")
	_expect(
		shell.get_global_rect().encloses(panel.get_global_rect()),
		"ControlBindingsPanel stays cleanly inside Pause Menu shell without clipping"
	)

	var jump_btn := panel.get_binding_button(&"jump")
	var jump_reset_btn := panel.get_reset_button(&"jump")
	var reset_all_btn := panel.get_reset_all_button()
	_expect(jump_btn != null and jump_btn.text == "Space", "Jump row displays Space initially")
	_expect(jump_reset_btn != null and not jump_reset_btn.visible, "Jump per-row reset button is hidden when at default")
	_expect(reset_all_btn != null and reset_all_btn.disabled, "Reset All to Defaults starts disabled when no overrides exist")
	_expect(panel.get_binding_button(&"debug_scripted_event_smoke") == null, "debug action has no UI row")
	_expect(panel.get_binding_button(&"ui_accept") == null, "ui_accept has no UI row")

	# Enter listening mode by pressing Jump's binding button.
	jump_btn.pressed.emit()
	await process_frame
	_expect(menu.is_listening_for_rebind(), "PauseMenu reports listening mode active")
	_expect(panel.get_listening_action() == &"jump", "ControlBindingsPanel listens for jump")
	_expect("Esc to cancel" in panel.get_status_text(), "Status banner shows Esc to cancel prompt")

	# Echo key press must be ignored.
	var echo_key := _make_key(KEY_J)
	echo_key.echo = true
	panel._input(echo_key)
	_expect(panel.is_listening(), "Key echo is ignored during listening mode")

	# Esc cancels listening without closing the pause menu.
	var esc_key := _make_key(KEY_ESCAPE)
	panel._input(esc_key)
	await process_frame
	_expect(not panel.is_listening(), "Esc cancels listening mode")
	_expect(pause_system.is_pause_menu_open(), "Esc during listening does NOT close PauseMenu")
	_expect(settings.format_event_label(settings.get_action_binding(&"jump")) == "Space", "Cancelled listening keeps Space binding")
	_expect(menu.get_viewport().gui_get_focus_owner() == jump_btn, "Focus returns to Jump binding button after cancel")

	# PauseSystem must ignore pause input while listening.
	jump_btn.pressed.emit()
	await process_frame
	pause_system.call("_unhandled_input", esc_key)
	_expect(pause_system.is_pause_menu_open() and panel.is_listening(), "PauseSystem does not close menu while Controls is listening")

	# Capture a valid key press (K) in listening mode.
	var k_key := _make_key(KEY_K)
	panel._input(k_key)
	await process_frame
	_expect(not panel.is_listening(), "Valid key press exits listening mode")
	_expect(jump_btn.text == "K", "Jump button updates to K")
	_expect(k_key.is_action_pressed(&"jump"), "InputMap updated to K via listening mode")
	_expect(jump_reset_btn.visible and not jump_reset_btn.disabled, "Per-row reset button appears when Jump is modified")
	_expect(not reset_all_btn.disabled, "Reset All to Defaults enables when any binding is modified")
	_expect(menu.get_viewport().gui_get_focus_owner() == jump_btn, "Focus restores to Jump binding button after capture")
	_expect(
		jump_btn.get_node_or_null(jump_btn.focus_neighbor_right) == jump_reset_btn,
		"Right focus from modified Jump binding reaches its per-row Reset button"
	)
	_expect(
		jump_reset_btn.get_node_or_null(jump_reset_btn.focus_neighbor_left) == jump_btn,
		"Left focus from per-row Reset returns to Jump binding button"
	)
	_expect(
		menu.options_tab_general.get_node_or_null(menu.options_tab_general.focus_neighbor_right) == menu.options_tab_controls,
		"Right focus from General tab reaches Controls tab"
	)
	_expect(
		menu.options_tab_controls.get_node_or_null(menu.options_tab_controls.focus_neighbor_bottom) == panel.get_first_focusable_control(),
		"Down focus from Controls tab enters first binding row"
	)

	# Per-row reset restores Jump cleanly.
	jump_reset_btn.pressed.emit()
	await process_frame
	_expect(jump_btn.text == "Space", "Per-row reset restores Jump pill to Space")
	_expect(not jump_reset_btn.visible, "Per-row reset hides again once Jump returns to default")

	# Capture a gamepad button for attack, then Reset All.
	var attack_btn := panel.get_binding_button(&"attack")
	attack_btn.pressed.emit()
	await process_frame
	panel._input(_make_joy_button(JOY_BUTTON_RIGHT_SHOULDER))
	await process_frame
	_expect(attack_btn.text == "RB", "Listening mode captures gamepad button RB")
	reset_all_btn.pressed.emit()
	await process_frame
	_expect(attack_btn.text == "Z", "Reset All restores Attack to Z")
	_expect(reset_all_btn.disabled, "Reset All disables again when all defaults restored")

	# Closing PauseMenu while listening cleanly cancels listening mode.
	jump_btn.pressed.emit()
	await process_frame
	_expect(panel.is_listening(), "Listening active before menu close")
	pause_system.close_pause_menu()
	await process_frame
	_expect(not pause_system.is_pause_menu_open(), "PauseMenu closes cleanly")
	_expect(not panel.is_listening(), "Closing PauseMenu cancels active listening mode")

	completed_sections += 1


func _test_title_screen_controls_tab(settings: GameSettingsSystem) -> void:
	settings.reset_all_input_bindings(false)

	var title_packed := load(TITLE_SCENE_PATH) as PackedScene
	_expect(title_packed != null, "TitleScreen scene loads cleanly")
	if title_packed == null:
		return
	var title := title_packed.instantiate() as Control
	root.add_child(title)
	current_scene = title
	await process_frame
	await process_frame

	title.call("_show_options_menu")
	await process_frame
	await process_frame

	_expect(StringName(title.call("get_selected_options_tab")) == &"general", "Title Screen Options opens on General tab")
	var controls_tab_btn := title.get_node("%OptionsTabControls") as Button
	controls_tab_btn.pressed.emit()
	await process_frame
	await process_frame

	_expect(StringName(title.call("get_selected_options_tab")) == &"controls", "Title Screen Options switches to Controls tab")
	var options_menu := title.get_node("%OptionsMenu") as Control
	var options_panel := options_menu.get_node("OptionsCenter/OptionsPanel") as Control
	var panel := title.call("get_control_bindings_panel") as ControlBindingsPanel
	_expect(panel != null and panel.visible, "Title Screen Controls panel is visible")
	_expect(
		root.get_visible_rect().encloses(options_panel.get_global_rect()),
		"Title Screen Options -> Controls panel fits inside 754x496 viewport (rect=%s)" % options_panel.get_global_rect()
	)

	var attack_btn := panel.get_binding_button(&"attack")
	attack_btn.pressed.emit()
	await process_frame
	_expect(bool(title.call("is_listening_for_rebind")), "Title Screen enters listening mode")

	# Esc cancels listening without closing Title Screen Options.
	panel._input(_make_key(KEY_ESCAPE))
	await process_frame
	_expect(not bool(title.call("is_listening_for_rebind")), "Esc cancels listening on Title Screen")
	_expect(options_menu.visible, "Esc during listening does NOT close Title Screen Options")

	# Bind attack to RMB on Title Screen.
	attack_btn.pressed.emit()
	await process_frame
	panel._input(_make_mouse(MOUSE_BUTTON_RIGHT))
	await process_frame
	_expect(attack_btn.text == "RMB", "Title Screen Controls captures mouse button RMB")

	panel.reset_all_bindings()
	await process_frame
	_expect(attack_btn.text == "Z", "Title Screen Reset All restores Attack to Z")

	current_scene = null
	title.free()
	await process_frame
	completed_sections += 1


func _make_key(keycode: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	return ev


func _make_mouse(button_index: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	ev.pressed = true
	return ev


func _make_joy_button(button_index: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button_index
	ev.pressed = true
	return ev


func _make_joy_motion(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev


func _remove_test_file() -> void:
	var absolute_path := ProjectSettings.globalize_path(TEST_SETTINGS_PATH)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(absolute_path)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("CONTROL KEYBINDINGS TEST FAILURE: " + message)


func _finish() -> void:
	if failures.is_empty():
		print("CONTROL_KEYBINDINGS_RUNTIME_OK")
		quit(0)
	else:
		print("CONTROL_KEYBINDINGS_RUNTIME_FAILED (%d)" % failures.size())
		quit(1)
