class_name ControlBindingsPanel extends VBoxContainer

## Reusable RPG keybinding editor panel shared by PauseMenu Options and TitleScreen Options.
## Supports keyboard, mouse button, and gamepad button/axis rebinding with live conflict
## swapping, per-row reset, reset-all-to-defaults, and full keyboard/gamepad/mouse focus.

signal listening_state_changed(is_listening: bool, action_name: StringName)
signal binding_changed(action_name: StringName)

const JOYPAD_AXIS_CAPTURE_THRESHOLD := 0.55
const JOYPAD_AXIS_SWALLOW_THRESHOLD := 0.20

const INK_COLOR := Color(0.14902, 0.192157, 0.180392, 1.0)
const MUTED_INK_COLOR := Color(0.352941, 0.396078, 0.368627, 1.0)
const SAGE_COLOR := Color(0.4, 0.501961, 0.376471, 1.0)
const TERRACOTTA_COLOR := Color(0.721569, 0.368627, 0.262745, 1.0)
const CREAM_TEXT_COLOR := Color(1.0, 0.945098, 0.823529, 1.0)
const GOLD_ACCENT_COLOR := Color(1.0, 0.905882, 0.639216, 1.0)
const DEFAULT_STATUS_HINT := "Select any control to rebind  •  Keyboard, Mouse, or Gamepad"

var _game_settings: Object
var _connected_settings: Object
var _top_focus_target: Control
var _bottom_focus_target: Control
var _left_focus_target: Control

var _status_panel: PanelContainer
var _status_label: Label
var _scroll: ScrollContainer
var _rows_vbox: VBoxContainer
var _footer_hint: Label
var _reset_all_button: Button

var _action_order: Array[StringName] = []
var _row_widgets: Dictionary = {}
var _listening_action: StringName = &""
var _status_message: String = DEFAULT_STATUS_HINT
var _status_is_warning: bool = false
var _ui_built: bool = false

var _style_status_idle: StyleBoxFlat
var _style_status_listen: StyleBoxFlat
var _style_status_notice: StyleBoxFlat
var _style_keycap_normal: StyleBoxFlat
var _style_keycap_modified: StyleBoxFlat
var _style_keycap_hover: StyleBoxFlat
var _style_keycap_focus: StyleBoxFlat
var _style_keycap_listen: StyleBoxFlat
var _style_small_btn_normal: StyleBoxFlat
var _style_small_btn_hover: StyleBoxFlat
var _style_small_btn_disabled: StyleBoxFlat
var _style_row_even: StyleBoxFlat
var _style_row_odd: StyleBoxFlat


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(false)
	_ensure_ui_built()
	if _game_settings == null:
		_game_settings = get_node_or_null("/root/GameSettings")
	_connect_settings_signal()
	_rebuild_rows()
	refresh_bindings()


func _exit_tree() -> void:
	_listening_action = &""
	set_process_input(false)
	_disconnect_settings_signal()


func configure(
	game_settings: Object,
	top_target: Control = null,
	bottom_target: Control = null,
	left_target: Control = null
) -> void:
	_ensure_ui_built()
	var next_settings := game_settings if game_settings != null else get_node_or_null("/root/GameSettings")
	if next_settings != _game_settings:
		_disconnect_settings_signal()
		_game_settings = next_settings
		_connect_settings_signal()
	_top_focus_target = top_target
	_bottom_focus_target = bottom_target
	_left_focus_target = left_target
	if _row_widgets.is_empty():
		_rebuild_rows()
	refresh_bindings()


func set_external_focus_targets(
	top_target: Control = null,
	bottom_target: Control = null,
	left_target: Control = null
) -> void:
	_top_focus_target = top_target
	_bottom_focus_target = bottom_target
	_left_focus_target = left_target
	_configure_focus_navigation()


func is_listening() -> bool:
	return _listening_action != &""


func get_listening_action() -> StringName:
	return _listening_action


func get_status_text() -> String:
	return _status_label.text if _status_label != null else _status_message


func get_binding_button(action_name: StringName) -> Button:
	var row: Dictionary = _row_widgets.get(action_name, {})
	return row.get("bind_btn", null) as Button


func get_reset_button(action_name: StringName) -> Button:
	var row: Dictionary = _row_widgets.get(action_name, {})
	return row.get("reset_btn", null) as Button


func get_reset_all_button() -> Button:
	return _reset_all_button


func get_first_focusable_control() -> Control:
	for action_name: StringName in _action_order:
		var btn := get_binding_button(action_name)
		if btn != null and btn.visible and not btn.disabled and btn.focus_mode != Control.FOCUS_NONE:
			return btn
	if _reset_all_button != null and _reset_all_button.visible and not _reset_all_button.disabled:
		return _reset_all_button
	return null


func get_last_focusable_control() -> Control:
	if _reset_all_button != null and _reset_all_button.visible and not _reset_all_button.disabled:
		return _reset_all_button
	for idx in range(_action_order.size() - 1, -1, -1):
		var btn := get_binding_button(_action_order[idx])
		if btn != null and btn.visible and not btn.disabled and btn.focus_mode != Control.FOCUS_NONE:
			return btn
	return null


func has_control(control: Control) -> bool:
	if control == null:
		return false
	return control == self or is_ancestor_of(control)


func reset_status_banner() -> void:
	_status_message = DEFAULT_STATUS_HINT
	_status_is_warning = false
	_update_status_banner()


func begin_listening(action_name: StringName) -> void:
	_ensure_ui_built()
	if not _row_widgets.has(action_name):
		return
	_listening_action = action_name
	_status_is_warning = false
	set_process_input(true)
	refresh_bindings()
	var btn := get_binding_button(action_name)
	if btn != null and _scroll != null and is_inside_tree():
		_scroll.ensure_control_visible(btn)
	listening_state_changed.emit(true, action_name)


func cancel_listening(notice: String = "") -> void:
	if _listening_action == &"":
		return
	var prev_action := _listening_action
	_listening_action = &""
	set_process_input(false)
	if not notice.is_empty():
		_status_message = notice
		_status_is_warning = false
	else:
		_status_message = DEFAULT_STATUS_HINT
		_status_is_warning = false
	refresh_bindings()
	listening_state_changed.emit(false, prev_action)
	_focus_action_button(prev_action)


func reset_action(action_name: StringName) -> void:
	var settings := _resolve_settings()
	if settings == null or not settings.has_method("reset_action_binding"):
		return
	if _listening_action != &"":
		cancel_listening("")
	var ok := bool(settings.call("reset_action_binding", action_name, true))
	var info := _read_last_change_info(settings)
	var msg := String(info.get("message", ""))
	_status_message = msg if not msg.is_empty() else "Reset %s to default." % _get_action_label(action_name)
	_status_is_warning = not ok
	refresh_bindings()
	if ok:
		binding_changed.emit(action_name)
	_focus_action_button(action_name)


func reset_all_bindings() -> void:
	var settings := _resolve_settings()
	if settings == null or not settings.has_method("reset_all_input_bindings"):
		return
	if _listening_action != &"":
		cancel_listening("")
	settings.call("reset_all_input_bindings", true)
	_status_message = "All controls restored to defaults."
	_status_is_warning = false
	refresh_bindings()
	binding_changed.emit(&"")
	var first := get_first_focusable_control()
	if first != null:
		_focus_control(first)


func refresh_bindings() -> void:
	_ensure_ui_built()
	if _row_widgets.is_empty():
		_rebuild_rows()
	var settings := _resolve_settings()
	var any_modified := false

	for action_name: StringName in _action_order:
		var row: Dictionary = _row_widgets.get(action_name, {})
		if row.is_empty():
			continue
		var name_label := row.get("name_label") as Label
		var bind_btn := row.get("bind_btn") as Button
		var reset_btn := row.get("reset_btn") as Button
		var base_label := String(row.get("display_name", String(action_name)))

		var bound_event: InputEvent = null
		var is_modified := false
		if settings != null and settings.has_method("get_action_binding"):
			bound_event = settings.call("get_action_binding", action_name) as InputEvent
		elif InputMap.has_action(action_name):
			var events := InputMap.action_get_events(action_name)
			if not events.is_empty():
				bound_event = events[0]
		if settings != null and settings.has_method("is_action_binding_modified"):
			is_modified = bool(settings.call("is_action_binding_modified", action_name))
		if is_modified:
			any_modified = true

		var is_row_listening := _listening_action == action_name
		if name_label != null:
			name_label.text = "%s •" % base_label if is_modified else base_label
			name_label.add_theme_color_override(
				"font_color",
				TERRACOTTA_COLOR if is_row_listening else (INK_COLOR if not is_modified else Color(0.46, 0.24, 0.16, 1.0))
			)

		if bind_btn != null:
			if is_row_listening:
				bind_btn.text = "Press key..."
				bind_btn.add_theme_stylebox_override("normal", _style_keycap_listen)
				bind_btn.add_theme_stylebox_override("hover", _style_keycap_listen)
				bind_btn.add_theme_stylebox_override("pressed", _style_keycap_listen)
				bind_btn.add_theme_stylebox_override("focus", _style_keycap_listen)
				bind_btn.add_theme_color_override("font_color", CREAM_TEXT_COLOR)
			else:
				var formatted := _format_event(settings, bound_event)
				bind_btn.text = formatted
				bind_btn.add_theme_stylebox_override(
					"normal",
					_style_keycap_modified if is_modified else _style_keycap_normal
				)
				bind_btn.add_theme_stylebox_override("hover", _style_keycap_hover)
				bind_btn.add_theme_stylebox_override("pressed", _style_keycap_focus)
				bind_btn.add_theme_stylebox_override("focus", _style_keycap_focus)
				bind_btn.add_theme_color_override("font_color", INK_COLOR)

		if reset_btn != null:
			reset_btn.visible = is_modified
			reset_btn.disabled = not is_modified or _listening_action != &""
			reset_btn.focus_mode = Control.FOCUS_ALL if (is_modified and _listening_action == &"") else Control.FOCUS_NONE

	if _reset_all_button != null:
		_reset_all_button.disabled = not any_modified or _listening_action != &""
		_reset_all_button.focus_mode = Control.FOCUS_NONE if _reset_all_button.disabled else Control.FOCUS_ALL

	_update_status_banner()
	_configure_focus_navigation()


func _input(event: InputEvent) -> void:
	if _listening_action == &"" or not is_visible_in_tree():
		return
	if event is InputEventMouseMotion:
		return

	var vp := get_viewport()

	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if vp != null:
			vp.set_input_as_handled()
		if not key_ev.pressed or key_ev.echo:
			return
		var code: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
		if code == KEY_ESCAPE:
			cancel_listening("Rebind cancelled.")
			return
		if code in [
			KEY_NONE,
			KEY_META,
			KEY_CAPSLOCK,
			KEY_NUMLOCK,
			KEY_SCROLLLOCK,
			KEY_PRINT,
			KEY_SYSREQ,
			KEY_MENU,
			KEY_PAUSE,
		]:
			return
		_commit_captured_event(key_ev)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if vp != null:
			vp.set_input_as_handled()
		if not mb.pressed:
			return
		if mb.button_index in [
			MOUSE_BUTTON_WHEEL_UP,
			MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_WHEEL_LEFT,
			MOUSE_BUTTON_WHEEL_RIGHT,
		]:
			return
		if mb.button_index in [
			MOUSE_BUTTON_LEFT,
			MOUSE_BUTTON_RIGHT,
			MOUSE_BUTTON_MIDDLE,
			MOUSE_BUTTON_XBUTTON1,
			MOUSE_BUTTON_XBUTTON2,
		]:
			_commit_captured_event(mb)
		return

	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if vp != null:
			vp.set_input_as_handled()
		if not jb.pressed:
			return
		if jb.button_index == JOY_BUTTON_GUIDE or int(jb.button_index) < 0:
			return
		_commit_captured_event(jb)
		return

	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		var mag := absf(jm.axis_value)
		if mag >= JOYPAD_AXIS_CAPTURE_THRESHOLD:
			if vp != null:
				vp.set_input_as_handled()
			_commit_captured_event(jm)
		elif mag >= JOYPAD_AXIS_SWALLOW_THRESHOLD:
			if vp != null:
				vp.set_input_as_handled()
		return

	if event is InputEventAction:
		if vp != null:
			vp.set_input_as_handled()
		if event.is_action_pressed(&"ui_cancel"):
			cancel_listening("Rebind cancelled.")


func _commit_captured_event(event: InputEvent) -> void:
	var target_action := _listening_action
	_listening_action = &""
	set_process_input(false)

	var settings := _resolve_settings()
	var applied := false
	if settings != null and settings.has_method("set_action_binding"):
		applied = bool(settings.call("set_action_binding", target_action, event, true))
		var info := _read_last_change_info(settings)
		var msg := String(info.get("message", ""))
		if not msg.is_empty():
			_status_message = msg
		elif applied:
			_status_message = "Bound %s to %s" % [
				_get_action_label(target_action),
				_format_event(settings, event),
			]
		else:
			_status_message = "Could not bind that input."
		_status_is_warning = not applied
	else:
		_status_message = "Settings unavailable."
		_status_is_warning = true

	refresh_bindings()
	listening_state_changed.emit(false, target_action)
	if applied:
		binding_changed.emit(target_action)
	_focus_action_button(target_action)


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	_create_styles()

	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)

	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusBanner"
	_status_panel.custom_minimum_size = Vector2(0.0, 24.0)
	_status_panel.add_theme_stylebox_override("panel", _style_status_idle)
	add_child(_status_panel)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = DEFAULT_STATUS_HINT
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.clip_text = true
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", MUTED_INK_COLOR)
	_status_panel.add_child(_status_label)

	var list_frame := PanelContainer.new()
	list_frame.name = "BindingsListPanel"
	list_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.862745, 0.796078, 0.619608, 0.50)
	frame_style.border_color = Color(0.501961, 0.4, 0.278431, 0.78)
	frame_style.set_border_width_all(1)
	frame_style.set_corner_radius_all(4)
	frame_style.content_margin_left = 6.0
	frame_style.content_margin_right = 6.0
	frame_style.content_margin_top = 4.0
	frame_style.content_margin_bottom = 4.0
	list_frame.add_theme_stylebox_override("panel", frame_style)
	add_child(list_frame)

	_scroll = ScrollContainer.new()
	_scroll.name = "BindingsScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	list_frame.add_child(_scroll)

	_rows_vbox = VBoxContainer.new()
	_rows_vbox.name = "BindingsRows"
	_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_vbox.add_theme_constant_override("separation", 3)
	_scroll.add_child(_rows_vbox)

	var footer := HBoxContainer.new()
	footer.name = "ControlsFooter"
	footer.add_theme_constant_override("separation", 8)
	add_child(footer)

	_footer_hint = Label.new()
	_footer_hint.name = "FooterHint"
	_footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_hint.clip_text = true
	_footer_hint.theme_type_variation = &"MutedLabel"
	_footer_hint.add_theme_font_size_override("font_size", 10)
	_footer_hint.text = "Click / Z: rebind  •  Esc: cancel"
	footer.add_child(_footer_hint)

	_reset_all_button = Button.new()
	_reset_all_button.name = "ResetAllBindingsButton"
	_reset_all_button.custom_minimum_size = Vector2(158.0, 26.0)
	_reset_all_button.text = "Reset All to Defaults"
	_reset_all_button.add_theme_font_size_override("font_size", 11)
	_reset_all_button.add_theme_stylebox_override("normal", _style_small_btn_normal)
	_reset_all_button.add_theme_stylebox_override("hover", _style_small_btn_hover)
	_reset_all_button.add_theme_stylebox_override("pressed", _style_keycap_focus)
	_reset_all_button.add_theme_stylebox_override("focus", _style_keycap_focus)
	_reset_all_button.add_theme_stylebox_override("disabled", _style_small_btn_disabled)
	_reset_all_button.add_theme_color_override("font_color", INK_COLOR)
	_reset_all_button.add_theme_color_override("font_hover_color", CREAM_TEXT_COLOR)
	_reset_all_button.add_theme_color_override("font_pressed_color", CREAM_TEXT_COLOR)
	_reset_all_button.add_theme_color_override("font_focus_color", CREAM_TEXT_COLOR)
	_reset_all_button.add_theme_color_override("font_disabled_color", Color(0.352941, 0.396078, 0.368627, 0.58))
	_reset_all_button.pressed.connect(reset_all_bindings)
	footer.add_child(_reset_all_button)


func _rebuild_rows() -> void:
	if _rows_vbox == null:
		return
	for child in _rows_vbox.get_children():
		_rows_vbox.remove_child(child)
		child.queue_free()
	_action_order.clear()
	_row_widgets.clear()

	var catalog := _get_catalog()
	var current_category := ""
	var row_index := 0

	for entry: Dictionary in catalog:
		var action_name := StringName(entry["action"])
		var display_name := String(entry["label"])
		var category := String(entry["category"])

		if category != current_category:
			if not current_category.is_empty():
				var gap := Control.new()
				gap.custom_minimum_size = Vector2(0.0, 3.0)
				_rows_vbox.add_child(gap)
			current_category = category
			_add_category_header(category)
			row_index = 0

		_add_action_row(action_name, display_name, row_index)
		_action_order.append(action_name)
		row_index += 1


func _add_category_header(category_name: String) -> void:
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 2)

	var title := Label.new()
	title.text = category_name.to_upper()
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", SAGE_COLOR)
	header_box.add_child(title)

	var sep := HSeparator.new()
	header_box.add_child(sep)

	_rows_vbox.add_child(header_box)


func _add_action_row(action_name: StringName, display_name: String, row_index: int) -> void:
	var row_panel := PanelContainer.new()
	row_panel.name = "BindingRow_%s" % String(action_name)
	row_panel.add_theme_stylebox_override(
		"panel",
		_style_row_even if row_index % 2 == 0 else _style_row_odd
	)
	_rows_vbox.add_child(row_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row_panel.add_child(row)

	var name_label := Label.new()
	name_label.name = "ActionLabel"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.text = display_name
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.add_theme_color_override("font_color", INK_COLOR)
	row.add_child(name_label)

	var bind_btn := Button.new()
	bind_btn.name = "BindButton_%s" % String(action_name)
	bind_btn.custom_minimum_size = Vector2(124.0, 24.0)
	bind_btn.clip_text = true
	bind_btn.tooltip_text = "Click or press Enter to rebind %s" % display_name
	bind_btn.add_theme_font_size_override("font_size", 11)
	bind_btn.add_theme_color_override("font_color", INK_COLOR)
	bind_btn.add_theme_color_override("font_hover_color", CREAM_TEXT_COLOR)
	bind_btn.add_theme_color_override("font_pressed_color", CREAM_TEXT_COLOR)
	bind_btn.add_theme_color_override("font_focus_color", CREAM_TEXT_COLOR)
	bind_btn.add_theme_stylebox_override("normal", _style_keycap_normal)
	bind_btn.add_theme_stylebox_override("hover", _style_keycap_hover)
	bind_btn.add_theme_stylebox_override("pressed", _style_keycap_focus)
	bind_btn.add_theme_stylebox_override("focus", _style_keycap_focus)
	bind_btn.pressed.connect(_on_bind_button_pressed.bind(action_name))
	row.add_child(bind_btn)

	var reset_slot := CenterContainer.new()
	reset_slot.name = "ResetSlot"
	reset_slot.custom_minimum_size = Vector2(48.0, 24.0)
	row.add_child(reset_slot)

	var reset_btn := Button.new()
	reset_btn.name = "ResetButton_%s" % String(action_name)
	reset_btn.custom_minimum_size = Vector2(48.0, 22.0)
	reset_btn.text = "Reset"
	reset_btn.tooltip_text = "Reset %s to default" % display_name
	reset_btn.visible = false
	reset_btn.disabled = true
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_font_size_override("font_size", 10)
	reset_btn.add_theme_color_override("font_color", INK_COLOR)
	reset_btn.add_theme_color_override("font_hover_color", CREAM_TEXT_COLOR)
	reset_btn.add_theme_color_override("font_pressed_color", CREAM_TEXT_COLOR)
	reset_btn.add_theme_color_override("font_focus_color", CREAM_TEXT_COLOR)
	reset_btn.add_theme_stylebox_override("normal", _style_small_btn_normal)
	reset_btn.add_theme_stylebox_override("hover", _style_small_btn_hover)
	reset_btn.add_theme_stylebox_override("pressed", _style_keycap_focus)
	reset_btn.add_theme_stylebox_override("focus", _style_keycap_focus)
	reset_btn.add_theme_stylebox_override("disabled", _style_small_btn_disabled)
	reset_btn.pressed.connect(reset_action.bind(action_name))
	reset_slot.add_child(reset_btn)

	_row_widgets[action_name] = {
		"panel": row_panel,
		"name_label": name_label,
		"bind_btn": bind_btn,
		"reset_btn": reset_btn,
		"display_name": display_name,
	}


func _on_bind_button_pressed(action_name: StringName) -> void:
	if _listening_action == action_name:
		cancel_listening("Rebind cancelled.")
		return
	begin_listening(action_name)


func _update_status_banner() -> void:
	if _status_panel == null or _status_label == null:
		return
	if _listening_action != &"":
		_status_panel.add_theme_stylebox_override("panel", _style_status_listen)
		_status_label.text = "Press any key or button for %s... (Esc to cancel)" % _get_action_label(_listening_action)
		_status_label.add_theme_color_override("font_color", CREAM_TEXT_COLOR)
	elif _status_message != DEFAULT_STATUS_HINT:
		_status_panel.add_theme_stylebox_override("panel", _style_status_notice)
		_status_label.text = _status_message
		_status_label.add_theme_color_override(
			"font_color",
			TERRACOTTA_COLOR if _status_is_warning else INK_COLOR
		)
	else:
		_status_panel.add_theme_stylebox_override("panel", _style_status_idle)
		_status_label.text = DEFAULT_STATUS_HINT
		_status_label.add_theme_color_override("font_color", MUTED_INK_COLOR)


func _configure_focus_navigation() -> void:
	if not is_inside_tree():
		return
	var bind_buttons: Array[Button] = []
	var reset_buttons: Array[Button] = []
	for action_name: StringName in _action_order:
		var bind_btn := get_binding_button(action_name)
		var reset_btn := get_reset_button(action_name)
		if bind_btn != null:
			bind_buttons.append(bind_btn)
			reset_buttons.append(reset_btn)

	var reset_all_active := (
		_reset_all_button != null
		and _reset_all_button.visible
		and not _reset_all_button.disabled
	)

	for i in range(bind_buttons.size()):
		var bind_btn := bind_buttons[i]
		var reset_btn := reset_buttons[i]
		var top_target: Control = (
			bind_buttons[i - 1]
			if i > 0
			else (_top_focus_target if _top_focus_target != null else bind_btn)
		)
		var bottom_target: Control
		if i < bind_buttons.size() - 1:
			bottom_target = bind_buttons[i + 1]
		elif reset_all_active:
			bottom_target = _reset_all_button
		elif _bottom_focus_target != null:
			bottom_target = _bottom_focus_target
		else:
			bottom_target = bind_btn

		var left_target: Control = _left_focus_target if _left_focus_target != null else bind_btn
		var reset_active := reset_btn != null and reset_btn.visible and not reset_btn.disabled
		var right_target: Control = reset_btn if reset_active else bind_btn

		bind_btn.focus_neighbor_top = bind_btn.get_path_to(top_target)
		bind_btn.focus_neighbor_bottom = bind_btn.get_path_to(bottom_target)
		bind_btn.focus_neighbor_left = bind_btn.get_path_to(left_target)
		bind_btn.focus_neighbor_right = bind_btn.get_path_to(right_target)

		if reset_active:
			var r_top: Control = top_target
			for j in range(i - 1, -1, -1):
				if reset_buttons[j] != null and reset_buttons[j].visible and not reset_buttons[j].disabled:
					r_top = reset_buttons[j]
					break
			var r_bottom: Control = bottom_target
			for j in range(i + 1, reset_buttons.size()):
				if reset_buttons[j] != null and reset_buttons[j].visible and not reset_buttons[j].disabled:
					r_bottom = reset_buttons[j]
					break
			reset_btn.focus_neighbor_left = reset_btn.get_path_to(bind_btn)
			reset_btn.focus_neighbor_right = reset_btn.get_path_to(reset_btn)
			reset_btn.focus_neighbor_top = reset_btn.get_path_to(r_top)
			reset_btn.focus_neighbor_bottom = reset_btn.get_path_to(r_bottom)

	if _reset_all_button != null and reset_all_active:
		var last_bind: Control = bind_buttons[bind_buttons.size() - 1] if not bind_buttons.is_empty() else _top_focus_target
		var ra_top: Control = last_bind if last_bind != null else _reset_all_button
		var ra_bottom: Control = _bottom_focus_target if _bottom_focus_target != null else _reset_all_button
		var ra_left: Control = _left_focus_target if _left_focus_target != null else _reset_all_button
		_reset_all_button.focus_neighbor_top = _reset_all_button.get_path_to(ra_top)
		_reset_all_button.focus_neighbor_bottom = _reset_all_button.get_path_to(ra_bottom)
		_reset_all_button.focus_neighbor_left = _reset_all_button.get_path_to(ra_left)
		_reset_all_button.focus_neighbor_right = _reset_all_button.get_path_to(_reset_all_button)


func _connect_settings_signal() -> void:
	var settings := _resolve_settings()
	if settings == null or settings == _connected_settings:
		return
	_disconnect_settings_signal()
	_connected_settings = settings
	var cb := Callable(self, "_on_settings_bindings_changed")
	if settings.has_signal(&"input_bindings_changed") and not settings.is_connected(&"input_bindings_changed", cb):
		settings.connect(&"input_bindings_changed", cb)


func _disconnect_settings_signal() -> void:
	if _connected_settings == null or not is_instance_valid(_connected_settings):
		_connected_settings = null
		return
	var cb := Callable(self, "_on_settings_bindings_changed")
	if _connected_settings.has_signal(&"input_bindings_changed") and _connected_settings.is_connected(&"input_bindings_changed", cb):
		_connected_settings.disconnect(&"input_bindings_changed", cb)
	_connected_settings = null


func _on_settings_bindings_changed(_action_name: StringName) -> void:
	if is_inside_tree():
		refresh_bindings()


func _resolve_settings() -> Object:
	if _game_settings != null and is_instance_valid(_game_settings):
		return _game_settings
	return get_node_or_null("/root/GameSettings")


func _get_catalog() -> Array[Dictionary]:
	var settings := _resolve_settings()
	if settings != null and settings.has_method("get_rebindable_action_catalog"):
		var raw: Variant = settings.call("get_rebindable_action_catalog")
		if raw is Array:
			var list: Array[Dictionary] = []
			for item in raw:
				if item is Dictionary:
					list.append(item as Dictionary)
			if not list.is_empty():
				return list
	var fallback: Array[Dictionary] = []
	for entry: Dictionary in GameSettingsSystem.REBINDABLE_ACTION_CATALOG:
		if InputMap.has_action(StringName(entry["action"])):
			fallback.append(entry)
	return fallback


func _get_action_label(action_name: StringName) -> String:
	var row: Dictionary = _row_widgets.get(action_name, {})
	if row.has("display_name"):
		return String(row["display_name"])
	var settings := _resolve_settings()
	if settings != null and settings.has_method("get_action_display_name"):
		return String(settings.call("get_action_display_name", action_name))
	return String(action_name).replace("_", " ").capitalize()


func _format_event(settings: Object, event: InputEvent) -> String:
	if settings != null and settings.has_method("format_event_label"):
		return String(settings.call("format_event_label", event))
	return GameSettingsSystem.format_event_label_static(event)


func _read_last_change_info(settings: Object) -> Dictionary:
	if settings != null and settings.has_method("get_last_binding_change_info"):
		var info: Variant = settings.call("get_last_binding_change_info")
		if info is Dictionary:
			return info as Dictionary
	return {}


func _focus_action_button(action_name: StringName) -> void:
	var btn := get_binding_button(action_name)
	if btn == null:
		btn = get_first_focusable_control() as Button
	if btn != null:
		_focus_control(btn)


func _focus_control(control: Control) -> void:
	if control == null or not is_instance_valid(control):
		return
	if control.is_inside_tree() and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
		control.grab_focus()
		if _scroll != null and _scroll.is_ancestor_of(control):
			_scroll.ensure_control_visible(control)
		return
	call_deferred("_grab_focus_deferred", weakref(control))


func _grab_focus_deferred(ref: WeakRef) -> void:
	if ref == null:
		return
	var control := ref.get_ref() as Control
	if control != null and is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
		control.grab_focus()
		if _scroll != null and _scroll.is_ancestor_of(control):
			_scroll.ensure_control_visible(control)


func _create_styles() -> void:
	_style_status_idle = StyleBoxFlat.new()
	_style_status_idle.bg_color = Color(0.862745, 0.796078, 0.619608, 0.55)
	_style_status_idle.border_color = Color(0.501961, 0.4, 0.278431, 0.55)
	_style_status_idle.set_border_width_all(1)
	_style_status_idle.set_corner_radius_all(4)
	_style_status_idle.content_margin_left = 8.0
	_style_status_idle.content_margin_right = 8.0
	_style_status_idle.content_margin_top = 3.0
	_style_status_idle.content_margin_bottom = 3.0

	_style_status_listen = StyleBoxFlat.new()
	_style_status_listen.bg_color = Color(0.721569, 0.368627, 0.262745, 0.96)
	_style_status_listen.border_color = GOLD_ACCENT_COLOR
	_style_status_listen.set_border_width_all(2)
	_style_status_listen.set_corner_radius_all(4)
	_style_status_listen.content_margin_left = 8.0
	_style_status_listen.content_margin_right = 8.0
	_style_status_listen.content_margin_top = 3.0
	_style_status_listen.content_margin_bottom = 3.0

	_style_status_notice = StyleBoxFlat.new()
	_style_status_notice.bg_color = Color(0.956863, 0.901961, 0.752941, 0.95)
	_style_status_notice.border_color = SAGE_COLOR
	_style_status_notice.set_border_width_all(1)
	_style_status_notice.set_corner_radius_all(4)
	_style_status_notice.content_margin_left = 8.0
	_style_status_notice.content_margin_right = 8.0
	_style_status_notice.content_margin_top = 3.0
	_style_status_notice.content_margin_bottom = 3.0

	_style_keycap_normal = StyleBoxFlat.new()
	_style_keycap_normal.bg_color = Color(0.956863, 0.901961, 0.752941, 0.98)
	_style_keycap_normal.border_color = Color(0.501961, 0.4, 0.278431, 0.95)
	_style_keycap_normal.border_width_left = 1
	_style_keycap_normal.border_width_top = 1
	_style_keycap_normal.border_width_right = 1
	_style_keycap_normal.border_width_bottom = 3
	_style_keycap_normal.set_corner_radius_all(4)
	_style_keycap_normal.content_margin_left = 8.0
	_style_keycap_normal.content_margin_right = 8.0
	_style_keycap_normal.content_margin_top = 2.0
	_style_keycap_normal.content_margin_bottom = 2.0

	_style_keycap_modified = _style_keycap_normal.duplicate() as StyleBoxFlat
	_style_keycap_modified.bg_color = Color(0.99, 0.935, 0.76, 1.0)
	_style_keycap_modified.border_color = SAGE_COLOR
	_style_keycap_modified.border_width_left = 2
	_style_keycap_modified.border_width_top = 1
	_style_keycap_modified.border_width_right = 2
	_style_keycap_modified.border_width_bottom = 3

	_style_keycap_hover = StyleBoxFlat.new()
	_style_keycap_hover.bg_color = Color(0.772549, 0.415686, 0.290196, 0.94)
	_style_keycap_hover.border_color = SAGE_COLOR
	_style_keycap_hover.set_border_width_all(2)
	_style_keycap_hover.set_corner_radius_all(4)
	_style_keycap_hover.content_margin_left = 8.0
	_style_keycap_hover.content_margin_right = 8.0
	_style_keycap_hover.content_margin_top = 2.0
	_style_keycap_hover.content_margin_bottom = 2.0

	_style_keycap_focus = StyleBoxFlat.new()
	_style_keycap_focus.bg_color = TERRACOTTA_COLOR
	_style_keycap_focus.border_color = GOLD_ACCENT_COLOR
	_style_keycap_focus.set_border_width_all(2)
	_style_keycap_focus.set_corner_radius_all(4)
	_style_keycap_focus.content_margin_left = 8.0
	_style_keycap_focus.content_margin_right = 8.0
	_style_keycap_focus.content_margin_top = 2.0
	_style_keycap_focus.content_margin_bottom = 2.0

	_style_keycap_listen = StyleBoxFlat.new()
	_style_keycap_listen.bg_color = Color(0.64, 0.27, 0.17, 1.0)
	_style_keycap_listen.border_color = GOLD_ACCENT_COLOR
	_style_keycap_listen.set_border_width_all(2)
	_style_keycap_listen.set_corner_radius_all(4)
	_style_keycap_listen.content_margin_left = 8.0
	_style_keycap_listen.content_margin_right = 8.0
	_style_keycap_listen.content_margin_top = 2.0
	_style_keycap_listen.content_margin_bottom = 2.0

	_style_small_btn_normal = StyleBoxFlat.new()
	_style_small_btn_normal.bg_color = Color(0.862745, 0.796078, 0.619608, 0.96)
	_style_small_btn_normal.border_color = Color(0.501961, 0.4, 0.278431, 0.92)
	_style_small_btn_normal.set_border_width_all(1)
	_style_small_btn_normal.set_corner_radius_all(4)
	_style_small_btn_normal.content_margin_left = 6.0
	_style_small_btn_normal.content_margin_right = 6.0
	_style_small_btn_normal.content_margin_top = 2.0
	_style_small_btn_normal.content_margin_bottom = 2.0

	_style_small_btn_hover = StyleBoxFlat.new()
	_style_small_btn_hover.bg_color = Color(0.772549, 0.415686, 0.290196, 0.95)
	_style_small_btn_hover.border_color = SAGE_COLOR
	_style_small_btn_hover.set_border_width_all(1)
	_style_small_btn_hover.set_corner_radius_all(4)
	_style_small_btn_hover.content_margin_left = 6.0
	_style_small_btn_hover.content_margin_right = 6.0
	_style_small_btn_hover.content_margin_top = 2.0
	_style_small_btn_hover.content_margin_bottom = 2.0

	_style_small_btn_disabled = StyleBoxFlat.new()
	_style_small_btn_disabled.bg_color = Color(0.788235, 0.745098, 0.607843, 0.60)
	_style_small_btn_disabled.border_color = Color(0.501961, 0.4, 0.278431, 0.45)
	_style_small_btn_disabled.set_border_width_all(1)
	_style_small_btn_disabled.set_corner_radius_all(4)
	_style_small_btn_disabled.content_margin_left = 6.0
	_style_small_btn_disabled.content_margin_right = 6.0
	_style_small_btn_disabled.content_margin_top = 2.0
	_style_small_btn_disabled.content_margin_bottom = 2.0

	_style_row_even = StyleBoxFlat.new()
	_style_row_even.bg_color = Color(0.917647, 0.85098, 0.678431, 0.72)
	_style_row_even.set_corner_radius_all(3)
	_style_row_even.content_margin_left = 6.0
	_style_row_even.content_margin_right = 4.0
	_style_row_even.content_margin_top = 2.0
	_style_row_even.content_margin_bottom = 2.0

	_style_row_odd = StyleBoxFlat.new()
	_style_row_odd.bg_color = Color(0.862745, 0.796078, 0.619608, 0.44)
	_style_row_odd.set_corner_radius_all(3)
	_style_row_odd.content_margin_left = 6.0
	_style_row_odd.content_margin_right = 4.0
	_style_row_odd.content_margin_top = 2.0
	_style_row_odd.content_margin_bottom = 2.0
