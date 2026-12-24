class_name TitleScreen extends Control

const FOCUS_COLOR := Color(0.721569, 0.368627, 0.262745, 1.0)
const OPTION_LABEL_COLOR := Color(0.14902, 0.192157, 0.180392, 1.0)
const FOCUS_ACCENT_COLOR := Color(1.0, 0.905882, 0.639216, 1.0)
const MobileUi = preload("res://scripts/ui/mobile_ui.gd")
const OPTIONS_TAB_GENERAL := &"general"
const OPTIONS_TAB_CONTROLS := &"controls"

@export_file("*.tscn") var start_scene_path: String = "res://scenes/levels/start_game_intro.tscn"
@export var preload_scenes_on_title: bool = false

@onready var atmosphere_fx: Control = get_node_or_null("%AtmosphereFx") as Control
@onready var start_button: Button = %StartButton
@onready var load_button: Button = _get_load_button()
@onready var options_button: Button = %OptionsButton
@onready var content_mode_button: Button = get_node_or_null("%ContentModeButton") as Button
@onready var save_file_menu: Control = get_node_or_null("%SaveFileMenu") as Control
@onready var no_saves_label: Label = get_node_or_null("%NoSavesLabel") as Label
@onready var close_load_menu_button: Button = get_node_or_null("%CloseLoadMenuButton") as Button
@onready var options_menu: Control = %OptionsMenu
@onready var options_tab_general: Button = get_node_or_null("%OptionsTabGeneral") as Button
@onready var options_tab_controls: Button = get_node_or_null("%OptionsTabControls") as Button
@onready var options_general_tab: Control = get_node_or_null("%OptionsGeneralTab") as Control
@onready var options_controls_panel: ControlBindingsPanel = get_node_or_null("%OptionsControlsTab") as ControlBindingsPanel
@onready var volume_label: Label = %VolumeLabel
@onready var master_volume_slider: HSlider = %MasterVolumeSlider
@onready var master_volume_value: Label = %MasterVolumeValue
@onready var music_volume_label: Label = get_node_or_null("%MusicVolumeLabel") as Label
@onready var music_volume_slider: HSlider = get_node_or_null("%MusicVolumeSlider") as HSlider
@onready var music_volume_value: Label = get_node_or_null("%MusicVolumeValue") as Label
@onready var ambience_volume_label: Label = get_node_or_null("%AmbienceVolumeLabel") as Label
@onready var ambience_volume_slider: HSlider = get_node_or_null("%AmbienceVolumeSlider") as HSlider
@onready var ambience_volume_value: Label = get_node_or_null("%AmbienceVolumeValue") as Label
@onready var sfx_volume_label: Label = get_node_or_null("%SfxVolumeLabel") as Label
@onready var sfx_volume_slider: HSlider = get_node_or_null("%SfxVolumeSlider") as HSlider
@onready var sfx_volume_value: Label = get_node_or_null("%SfxVolumeValue") as Label
@onready var fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var sfw_mode_toggle: CheckButton = get_node_or_null("%SfwModeToggle") as CheckButton
@onready var clean_mode_toggle: CheckButton = get_node_or_null("%CleanModeToggle") as CheckButton
@onready var back_options_button: Button = %BackOptionsButton

var save_slot_buttons: Array[Button] = []
var selected_options_tab: StringName = OPTIONS_TAB_GENERAL
var _syncing_options := false
var _fx_time := 0.0
var _fx_redraw_accum := 0.0
var _motes: Array[Dictionary] = []
var _mobile_ui_enabled := false
var _touch_light_toggle: CheckButton
var _mobile_layout_queued := false


func _ready() -> void:
	if has_node("/root/PlayerHud"):
		get_node("/root/PlayerHud").set("visible", false)

	_setup_atmosphere_fx()

	if preload_scenes_on_title:
		_preload_scene(start_scene_path)

	start_button.pressed.connect(_on_start_button_pressed)
	_configure_load_menu()
	_refresh_load_button()

	options_button.pressed.connect(_show_options_menu)
	if content_mode_button != null:
		content_mode_button.pressed.connect(_on_content_mode_button_pressed)
	master_volume_slider.value_changed.connect(_on_master_volume_changed)
	if music_volume_slider != null:
		music_volume_slider.value_changed.connect(_on_music_volume_changed)
	if ambience_volume_slider != null:
		ambience_volume_slider.value_changed.connect(_on_ambience_volume_changed)
	if sfx_volume_slider != null:
		sfx_volume_slider.value_changed.connect(_on_sfx_volume_changed)
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	if sfw_mode_toggle != null:
		sfw_mode_toggle.toggled.connect(_on_sfw_mode_toggled)
	if clean_mode_toggle != null:
		clean_mode_toggle.toggled.connect(_on_clean_mode_toggled)
	if options_tab_general != null:
		options_tab_general.pressed.connect(select_options_tab.bind(OPTIONS_TAB_GENERAL, false))
	if options_tab_controls != null:
		options_tab_controls.pressed.connect(select_options_tab.bind(OPTIONS_TAB_CONTROLS, false))
	if options_controls_panel != null:
		options_controls_panel.binding_changed.connect(func(_action: StringName) -> void:
			_configure_options_menu_focus()
		)
	back_options_button.pressed.connect(_hide_options_menu)
	_bind_content_mode_signals()
	_bind_clean_mode_signals()
	_configure_options_controls_panel()
	_sync_options_controls()
	_configure_main_menu_focus()
	_configure_options_menu_focus()
	_configure_focus_cues()
	if OS.has_feature("mobile"):
		_apply_mobile_navigation()
	start_button.grab_focus.call_deferred()


func _process(delta: float) -> void:
	if atmosphere_fx == null:
		return
	_fx_time += delta
	if _mobile_ui_enabled:
		_fx_redraw_accum += delta
		if _fx_redraw_accum < 0.033:
			return
		_fx_redraw_accum = 0.0
	atmosphere_fx.queue_redraw()


func _setup_atmosphere_fx() -> void:
	if atmosphere_fx == null:
		return
	_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4217
	var mote_count := 10 if OS.has_feature("mobile") else 16
	for _i in range(mote_count):
		_motes.append({
			"x": rng.randf_range(0.32, 0.96),
			"y": rng.randf_range(0.42, 0.96),
			"speed": rng.randf_range(0.012, 0.026),
			"drift": rng.randf_range(0.008, 0.020),
			"phase": rng.randf_range(0.0, TAU),
			"size": 2.0 if rng.randf() < 0.72 else 3.0,
		})
	atmosphere_fx.draw.connect(_on_atmosphere_fx_draw)


func _on_atmosphere_fx_draw() -> void:
	if atmosphere_fx == null:
		return
	var vp := atmosphere_fx.size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	# Gentle breathing glow over the cottage porch lantern and warm windows
	var lantern_pulse := 0.5 + 0.5 * sin(_fx_time * 2.4)
	var window_pulse := 0.5 + 0.5 * sin(_fx_time * 1.5 + 0.9)
	var glow_anchors := [
		[Vector2(516.6 / 754.0, 359.1 / 496.0), 22.0, 0.14 + 0.08 * lantern_pulse],
		[Vector2(483.1 / 754.0, 283.6 / 496.0), 20.0, 0.08 + 0.04 * window_pulse],
		[Vector2(409.3 / 754.0, 356.0 / 496.0), 22.0, 0.07 + 0.04 * window_pulse],
		[Vector2(594.1 / 754.0, 355.2 / 496.0), 26.0, 0.07 + 0.04 * window_pulse],
	]
	for item in glow_anchors:
		var center := Vector2(vp.x * item[0].x, vp.y * item[0].y)
		var base_r := float(item[1])
		var alpha := float(item[2])
		atmosphere_fx.draw_circle(center, base_r, Color(1.0, 0.74, 0.32, alpha * 0.45))
		atmosphere_fx.draw_circle(center, base_r * 0.55, Color(1.0, 0.86, 0.48, alpha))

	# Soft warm golden meadow motes drifting gently in the golden-hour breeze
	for mote in _motes:
		var cycle := fposmod(float(mote["y"]) - _fx_time * float(mote["speed"]) - 0.36, 0.62)
		var norm_y := 0.36 + cycle
		var norm_x := float(mote["x"]) + sin(_fx_time * 0.85 + float(mote["phase"])) * float(mote["drift"])
		var fade := sin((cycle / 0.62) * PI)
		var twinkle := 0.6 + 0.4 * sin(_fx_time * 2.8 + float(mote["phase"]))
		var mote_alpha := clampf(fade * twinkle * 0.78, 0.0, 0.85)
		var pos := Vector2(roundf(norm_x * vp.x), roundf(norm_y * vp.y))
		var sz := float(mote["size"])
		atmosphere_fx.draw_rect(
			Rect2(pos - Vector2(1.0, 1.0), Vector2(sz + 2.0, sz + 2.0)),
			Color(1.0, 0.82, 0.42, mote_alpha * 0.35)
		)
		atmosphere_fx.draw_rect(
			Rect2(pos, Vector2(sz, sz)),
			Color(1.0, 0.96, 0.78, mote_alpha)
		)


func _apply_mobile_navigation() -> void:
	if _mobile_ui_enabled:
		return
	_mobile_ui_enabled = true
	MobileUi.apply_theme(self)
	var menu_margin := get_node_or_null("MenuMargin") as MarginContainer
	if menu_margin != null:
		menu_margin.add_theme_constant_override("margin_left", 14)
		menu_margin.add_theme_constant_override("margin_top", 8)
		menu_margin.add_theme_constant_override("margin_right", 14)
		menu_margin.add_theme_constant_override("margin_bottom", 8)
	var menu_spacer := get_node_or_null("MenuMargin/TitleStack/MenuSpacer") as Control
	if menu_spacer != null:
		menu_spacer.custom_minimum_size.y = 8.0
	var button_stack := get_node_or_null("MenuMargin/TitleStack/ButtonStack") as VBoxContainer
	if button_stack != null:
		button_stack.add_theme_constant_override("separation", 6)
	var title_label := get_node_or_null("MenuMargin/TitleStack/Title") as Label
	if title_label != null:
		title_label.add_theme_font_size_override("font_size", 50)
	if has_node("%ControlsHint"):
		%ControlsHint.text = "Tap an option to begin"
	if has_node("%OptionsHint"):
		%OptionsHint.text = "Drag to adjust volume  •  Tap Back to return"
	if close_load_menu_button != null:
		close_load_menu_button.text = "‹ BACK"
	back_options_button.text = "‹ BACK"
	fullscreen_toggle.visible = false
	_ensure_touch_light_toggle()
	for slider: Control in [master_volume_slider, music_volume_slider, ambience_volume_slider, sfx_volume_slider]:
		if slider != null:
			slider.custom_minimum_size.x = 140.0
	var options_stack := back_options_button.get_parent() as VBoxContainer
	options_stack.custom_minimum_size = Vector2.ZERO
	var content := VBoxContainer.new()
	content.name = "MobileOptionsContent"
	options_stack.add_child(content)
	options_stack.move_child(content, 1)
	for child in options_stack.get_children():
		if child == content or child == back_options_button or child.name == &"OptionsTitle":
			continue
		child.reparent(content, false)
	if content.has_node("OptionsOrnament"):
		content.get_node("OptionsOrnament").visible = false
	if content.has_node("ControlsGrid"):
		content.get_node("ControlsGrid").call("_apply_touch_hints")
	MobileUi.wrap_in_scroll(content, "OptionsScroll")
	_configure_options_menu_focus()
	for button in save_slot_buttons:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not get_viewport().size_changed.is_connected(_queue_mobile_layout):
		get_viewport().size_changed.connect(_queue_mobile_layout)
	_refresh_mobile_layout()


func _queue_mobile_layout() -> void:
	if not _mobile_ui_enabled or _mobile_layout_queued:
		return
	_mobile_layout_queued = true
	call_deferred("_refresh_mobile_layout")


func _refresh_mobile_layout() -> void:
	_mobile_layout_queued = false
	if not _mobile_ui_enabled:
		return
	var safe := MobileUi.get_safe_rect(get_viewport())
	var options_panel := get_node_or_null("OptionsMenu/OptionsCenter/OptionsPanel") as Control
	if options_panel != null:
		options_panel.custom_minimum_size = Vector2(
			minf(660.0, safe.size.x), minf(448.0, safe.size.y)
		)
	var load_panel := get_node_or_null("SaveFileMenu/LoadMenuCenter/LoadPanel") as Control
	if load_panel != null:
		load_panel.custom_minimum_size.x = minf(466.0, safe.size.x)
	var menu_margin := get_node_or_null("MenuMargin") as Control
	if menu_margin != null:
		MobileUi.set_bounds(menu_margin, safe)
	var options_center := get_node_or_null("OptionsMenu/OptionsCenter") as Control
	if options_center != null:
		MobileUi.set_bounds(options_center, safe)
	var load_center := get_node_or_null("SaveFileMenu/LoadMenuCenter") as Control
	if load_center != null:
		MobileUi.set_bounds(load_center, safe)


func _unhandled_input(event: InputEvent) -> void:
	if is_listening_for_rebind():
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	var wants_to_close := event.is_action_pressed(&"ui_cancel")
	if InputMap.has_action(&"pause"):
		wants_to_close = wants_to_close or event.is_action_pressed(&"pause")
	if not wants_to_close:
		return
	if options_menu.visible:
		_hide_options_menu()
		get_viewport().set_input_as_handled()
	elif save_file_menu != null and save_file_menu.visible:
		_hide_save_file_menu()
		get_viewport().set_input_as_handled()


func _configure_focus_cues() -> void:
	for button in [start_button, load_button, options_button, content_mode_button]:
		_register_focus_button(button)
	for button in save_slot_buttons:
		_register_focus_button(button)
	_register_focus_button(close_load_menu_button)
	_register_focus_button(fullscreen_toggle)
	_register_focus_button(sfw_mode_toggle)
	_register_focus_button(clean_mode_toggle)
	_register_focus_button(back_options_button)
	_register_volume_slider_focus(master_volume_slider, volume_label)
	_register_volume_slider_focus(music_volume_slider, music_volume_label)
	_register_volume_slider_focus(ambience_volume_slider, ambience_volume_label)
	_register_volume_slider_focus(sfx_volume_slider, sfx_volume_label)


func _register_focus_button(button: Button) -> void:
	if button == null or button.has_meta("focus_cue_registered"):
		return
	button.set_meta("focus_cue_registered", true)
	var accent := ColorRect.new()
	accent.name = "FocusAccent"
	accent.visible = false
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	accent.color = FOCUS_COLOR if button is CheckButton else FOCUS_ACCENT_COLOR
	accent.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	accent.offset_left = 6.0
	accent.offset_right = 10.0
	accent.offset_top = 6.0
	accent.offset_bottom = -6.0
	button.add_child(accent)
	button.set_meta("focus_accent_bar", accent)
	button.focus_entered.connect(_on_focus_button_entered.bind(button))
	button.focus_exited.connect(_on_focus_button_exited.bind(button))
	button.mouse_entered.connect(_on_focus_button_mouse_entered.bind(button))
	button.pressed.connect(_on_ui_button_pressed)


func _on_focus_button_entered(button: Button) -> void:
	var accent := button.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = true
	_play_ui_cue(&"ui.focus")


func _on_focus_button_exited(button: Button) -> void:
	var accent := button.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = false


func _on_ui_button_pressed() -> void:
	_play_ui_cue(&"ui.confirm")


func _play_ui_cue(cue_id: StringName) -> void:
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("play_ui"):
		audio_director.call("play_ui", cue_id)


func _on_focus_button_mouse_entered(button: Button) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree():
		return
	if button.focus_mode != Control.FOCUS_NONE:
		button.grab_focus()


func _register_volume_slider_focus(slider: HSlider, label: Label) -> void:
	if slider == null or label == null:
		return
	if not label.has_meta("focus_accent_bar"):
		var accent := ColorRect.new()
		accent.name = "VolumeFocusAccent"
		accent.visible = false
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent.color = FOCUS_COLOR
		accent.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		accent.offset_top = -2.0
		accent.offset_bottom = 0.0
		label.add_child(accent)
		label.set_meta("focus_accent_bar", accent)
	slider.focus_entered.connect(_on_volume_slider_focus_entered.bind(label))
	slider.focus_exited.connect(_on_volume_slider_focus_exited.bind(label))


func _on_volume_slider_focus_entered(label: Label) -> void:
	if label == null:
		return
	label.add_theme_color_override("font_color", FOCUS_COLOR)
	var accent := label.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = true
	_play_ui_cue(&"ui.focus")


func _on_volume_slider_focus_exited(label: Label) -> void:
	if label == null:
		return
	label.add_theme_color_override("font_color", OPTION_LABEL_COLOR)
	var accent := label.get_meta("focus_accent_bar", null) as ColorRect
	if accent != null:
		accent.visible = false


func _on_start_button_pressed() -> void:
	if has_node("/root/SaveSystem"):
		SaveSystem.clear_runtime_values()
	var memory_repository := get_node_or_null(
		"/root/NpcMemoryRuntimeRepository"
	)
	if memory_repository != null:
		memory_repository.call("clear_all_runtime_memory", &"new_game")

	load_scene(start_scene_path)


func _on_load_button_pressed() -> void:
	if not has_node("/root/SaveSystem"):
		return

	_show_save_file_menu()


func load_scene(scene_path: String) -> void:
	if scene_path.is_empty():
		push_warning("TitleScreen target scene path is empty.")
		return

	if _change_scene_with_loader(scene_path):
		return

	get_tree().change_scene_to_file(scene_path)


func _configure_load_menu() -> void:
	save_slot_buttons.clear()
	for button_name in ["%SaveSlot1Button", "%SaveSlot2Button", "%SaveSlot3Button"]:
		var button := get_node_or_null(button_name) as Button
		if button == null:
			continue

		var slot_index := save_slot_buttons.size()
		save_slot_buttons.append(button)
		button.pressed.connect(_on_save_slot_button_pressed.bind(slot_index))

	if load_button != null:
		load_button.text = "LOAD GAME"
		load_button.pressed.connect(_on_load_button_pressed)

	if close_load_menu_button != null:
		close_load_menu_button.pressed.connect(_hide_save_file_menu)

	if save_file_menu != null:
		save_file_menu.visible = false


func _refresh_load_button() -> void:
	if load_button != null:
		load_button.disabled = not has_node("/root/SaveSystem")
	_configure_main_menu_focus()


func _configure_main_menu_focus() -> void:
	var controls: Array[Control] = []
	for button in [start_button, load_button, options_button, content_mode_button]:
		if button != null and button.visible and not button.disabled:
			controls.append(button)
	_wire_vertical_focus_loop(controls)


func _configure_options_controls_panel() -> void:
	if options_controls_panel == null:
		return
	options_controls_panel.configure(
		get_node_or_null("/root/GameSettings"),
		options_tab_controls,
		back_options_button,
		null
	)


func select_options_tab(tab: StringName, focus_content: bool = false) -> void:
	var valid_tab := OPTIONS_TAB_CONTROLS if tab == OPTIONS_TAB_CONTROLS else OPTIONS_TAB_GENERAL
	if options_controls_panel != null and options_controls_panel.is_listening():
		options_controls_panel.cancel_listening("")
	selected_options_tab = valid_tab
	if options_general_tab != null:
		options_general_tab.visible = selected_options_tab == OPTIONS_TAB_GENERAL
	if options_controls_panel != null:
		options_controls_panel.visible = selected_options_tab == OPTIONS_TAB_CONTROLS
		if options_controls_panel.visible:
			options_controls_panel.reset_status_banner()
			_configure_options_controls_panel()
			options_controls_panel.refresh_bindings()
	if options_tab_general != null:
		options_tab_general.button_pressed = selected_options_tab == OPTIONS_TAB_GENERAL
	if options_tab_controls != null:
		options_tab_controls.button_pressed = selected_options_tab == OPTIONS_TAB_CONTROLS
	_configure_options_menu_focus()
	if focus_content:
		if selected_options_tab == OPTIONS_TAB_CONTROLS and options_controls_panel != null:
			var first_ctrl := options_controls_panel.get_first_focusable_control()
			if first_ctrl != null:
				first_ctrl.grab_focus.call_deferred()
			elif options_tab_controls != null:
				options_tab_controls.grab_focus.call_deferred()
		else:
			master_volume_slider.grab_focus.call_deferred()


func get_selected_options_tab() -> StringName:
	return selected_options_tab


func is_listening_for_rebind() -> bool:
	return (
		options_menu != null
		and options_menu.visible
		and selected_options_tab == OPTIONS_TAB_CONTROLS
		and options_controls_panel != null
		and options_controls_panel.is_listening()
	)


func get_control_bindings_panel() -> ControlBindingsPanel:
	return options_controls_panel


func _configure_options_menu_focus() -> void:
	if selected_options_tab == OPTIONS_TAB_CONTROLS and options_controls_panel != null:
		var first_ctrl := options_controls_panel.get_first_focusable_control()
		var last_ctrl := options_controls_panel.get_last_focusable_control()
		var tab_down: Control = first_ctrl if first_ctrl != null else back_options_button
		if options_tab_general != null and options_tab_controls != null:
			options_tab_general.focus_neighbor_left = options_tab_general.get_path_to(options_tab_general)
			options_tab_general.focus_neighbor_right = options_tab_general.get_path_to(options_tab_controls)
			options_tab_general.focus_neighbor_top = options_tab_general.get_path_to(back_options_button)
			options_tab_general.focus_neighbor_bottom = options_tab_general.get_path_to(tab_down)
			options_tab_controls.focus_neighbor_left = options_tab_controls.get_path_to(options_tab_general)
			options_tab_controls.focus_neighbor_right = options_tab_controls.get_path_to(options_tab_controls)
			options_tab_controls.focus_neighbor_top = options_tab_controls.get_path_to(back_options_button)
			options_tab_controls.focus_neighbor_bottom = options_tab_controls.get_path_to(tab_down)
		options_controls_panel.set_external_focus_targets(
			options_tab_controls,
			back_options_button,
			null
		)
		var back_up: Control = last_ctrl if last_ctrl != null else options_tab_controls
		var back_down: Control = options_tab_controls if options_tab_controls != null else back_options_button
		back_options_button.focus_neighbor_top = back_options_button.get_path_to(back_up if back_up != null else back_options_button)
		back_options_button.focus_neighbor_bottom = back_options_button.get_path_to(back_down)
		back_options_button.focus_neighbor_left = back_options_button.get_path_to(back_options_button)
		back_options_button.focus_neighbor_right = back_options_button.get_path_to(back_options_button)
		return

	var controls: Array[Control] = []
	for control: Control in [
		master_volume_slider,
		music_volume_slider,
		ambience_volume_slider,
		sfx_volume_slider,
		fullscreen_toggle,
		sfw_mode_toggle,
		clean_mode_toggle,
		back_options_button,
	]:
		if control != null and control.visible and (not (control is BaseButton) or not (control as BaseButton).disabled):
			controls.append(control)
	_wire_vertical_focus_loop(controls)
	if options_tab_general != null and options_tab_controls != null and not controls.is_empty():
		var first_general := controls[0]
		var last_general := controls[controls.size() - 1]
		options_tab_general.focus_neighbor_left = options_tab_general.get_path_to(options_tab_general)
		options_tab_general.focus_neighbor_right = options_tab_general.get_path_to(options_tab_controls)
		options_tab_general.focus_neighbor_top = options_tab_general.get_path_to(last_general)
		options_tab_general.focus_neighbor_bottom = options_tab_general.get_path_to(first_general)
		options_tab_controls.focus_neighbor_left = options_tab_controls.get_path_to(options_tab_general)
		options_tab_controls.focus_neighbor_right = options_tab_controls.get_path_to(options_tab_controls)
		options_tab_controls.focus_neighbor_top = options_tab_controls.get_path_to(last_general)
		options_tab_controls.focus_neighbor_bottom = options_tab_controls.get_path_to(first_general)
		first_general.focus_neighbor_top = first_general.get_path_to(options_tab_general)
		last_general.focus_neighbor_bottom = last_general.get_path_to(options_tab_general)


func _wire_vertical_focus_loop(controls: Array[Control]) -> void:
	if controls.is_empty():
		return
	for index in controls.size():
		var control := controls[index]
		var previous := controls[wrapi(index - 1, 0, controls.size())]
		var next := controls[wrapi(index + 1, 0, controls.size())]
		control.focus_neighbor_top = control.get_path_to(previous)
		control.focus_neighbor_bottom = control.get_path_to(next)
		control.focus_neighbor_left = control.get_path_to(control)
		control.focus_neighbor_right = control.get_path_to(control)


func _show_save_file_menu() -> void:
	_queue_mobile_layout()
	_refresh_save_file_menu()
	if save_file_menu == null:
		return

	options_menu.visible = false
	save_file_menu.visible = true
	var focus_button := _get_first_enabled_slot_button()
	if focus_button != null:
		focus_button.grab_focus()
	elif close_load_menu_button != null:
		close_load_menu_button.grab_focus()


func _hide_save_file_menu() -> void:
	if save_file_menu != null:
		save_file_menu.visible = false

	if load_button != null:
		load_button.grab_focus()


func _show_options_menu() -> void:
	_queue_mobile_layout()
	if save_file_menu != null:
		save_file_menu.visible = false
	select_options_tab(OPTIONS_TAB_GENERAL, false)
	_sync_options_controls()
	options_menu.visible = true
	master_volume_slider.grab_focus.call_deferred()


func _hide_options_menu() -> void:
	if options_controls_panel != null and options_controls_panel.is_listening():
		options_controls_panel.cancel_listening("")
	options_menu.visible = false
	options_button.grab_focus()


func _sync_options_controls() -> void:
	_syncing_options = true
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null:
		if game_settings.has_method("get_master_volume"):
			master_volume_slider.value = float(
				game_settings.call("get_master_volume")
			) * 100.0
		if music_volume_slider != null and game_settings.has_method("get_music_volume"):
			music_volume_slider.value = float(
				game_settings.call("get_music_volume")
			) * 100.0
		if ambience_volume_slider != null and game_settings.has_method("get_ambience_volume"):
			ambience_volume_slider.value = float(
				game_settings.call("get_ambience_volume")
			) * 100.0
		if sfx_volume_slider != null and game_settings.has_method("get_sfx_volume"):
			sfx_volume_slider.value = float(
				game_settings.call("get_sfx_volume")
			) * 100.0
		if game_settings.has_method("is_fullscreen"):
			fullscreen_toggle.button_pressed = bool(
				game_settings.call("is_fullscreen")
			)
		if _touch_light_toggle != null and game_settings.has_method("is_touch_light_enabled"):
			_touch_light_toggle.button_pressed = bool(
				game_settings.call("is_touch_light_enabled")
			)
	master_volume_value.text = "%d%%" % roundi(master_volume_slider.value)
	if music_volume_slider != null and music_volume_value != null:
		music_volume_value.text = "%d%%" % roundi(music_volume_slider.value)
	if ambience_volume_slider != null and ambience_volume_value != null:
		ambience_volume_value.text = "%d%%" % roundi(ambience_volume_slider.value)
	if sfx_volume_slider != null and sfx_volume_value != null:
		sfx_volume_value.text = "%d%%" % roundi(sfx_volume_slider.value)
	_sync_content_mode_controls()
	_sync_clean_mode_controls()
	_syncing_options = false


func _bind_content_mode_signals() -> void:
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode == null or not content_mode.has_signal(&"mode_changed"):
		return
	var callback := Callable(self, "_on_content_mode_changed")
	if not content_mode.is_connected(&"mode_changed", callback):
		content_mode.connect(&"mode_changed", callback)


func _on_content_mode_changed(_sfw_enabled: bool) -> void:
	var was_syncing := _syncing_options
	_syncing_options = true
	_sync_content_mode_controls()
	_syncing_options = was_syncing


func _sync_content_mode_controls() -> void:
	var content_mode := get_node_or_null("/root/ContentMode")
	var toggle_visible := true
	var sfw_enabled := false
	if content_mode != null:
		if content_mode.has_method("is_toggle_visible"):
			toggle_visible = bool(content_mode.call("is_toggle_visible"))
		if content_mode.has_method("is_sfw"):
			sfw_enabled = bool(content_mode.call("is_sfw"))
	else:
		var game_settings := get_node_or_null("/root/GameSettings")
		if game_settings != null and game_settings.has_method("is_sfw_mode"):
			sfw_enabled = bool(game_settings.call("is_sfw_mode"))

	if content_mode_button != null:
		content_mode_button.visible = toggle_visible
		content_mode_button.disabled = not toggle_visible
		content_mode_button.focus_mode = Control.FOCUS_ALL if toggle_visible else Control.FOCUS_NONE
		content_mode_button.text = "MODE: %s" % ("SFW" if sfw_enabled else "NSFW")
	if sfw_mode_toggle != null:
		sfw_mode_toggle.visible = toggle_visible
		sfw_mode_toggle.disabled = not toggle_visible
		sfw_mode_toggle.focus_mode = Control.FOCUS_ALL if toggle_visible else Control.FOCUS_NONE
		sfw_mode_toggle.button_pressed = sfw_enabled
	_configure_main_menu_focus()
	_configure_options_menu_focus()


func _on_content_mode_button_pressed() -> void:
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode != null and content_mode.has_method("toggle_sfw_mode"):
		content_mode.call("toggle_sfw_mode")
		_sync_options_controls()
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_sfw_mode"):
		var current := bool(game_settings.call("is_sfw_mode")) if game_settings.has_method("is_sfw_mode") else false
		game_settings.call("set_sfw_mode", not current)
		_sync_options_controls()


func _on_sfw_mode_toggled(enabled: bool) -> void:
	if _syncing_options:
		return
	var content_mode := get_node_or_null("/root/ContentMode")
	if content_mode != null and content_mode.has_method("set_sfw_mode"):
		content_mode.call("set_sfw_mode", enabled)
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_sfw_mode"):
		game_settings.call("set_sfw_mode", enabled)


func _bind_clean_mode_signals() -> void:
	var clean_mode := get_node_or_null("/root/CleanMode")
	if clean_mode == null or not clean_mode.has_signal(&"mode_changed"):
		return
	var callback := Callable(self, "_on_clean_mode_changed")
	if not clean_mode.is_connected(&"mode_changed", callback):
		clean_mode.connect(&"mode_changed", callback)


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	var was_syncing := _syncing_options
	_syncing_options = true
	_sync_clean_mode_controls()
	_syncing_options = was_syncing


func _sync_clean_mode_controls() -> void:
	if clean_mode_toggle == null:
		return
	var clean_mode := get_node_or_null("/root/CleanMode")
	var toggle_visible := true
	var clean_enabled := false
	if clean_mode != null:
		if clean_mode.has_method("is_toggle_visible"):
			toggle_visible = bool(clean_mode.call("is_toggle_visible"))
		if clean_mode.has_method("is_clean"):
			clean_enabled = bool(clean_mode.call("is_clean"))
	else:
		var game_settings := get_node_or_null("/root/GameSettings")
		if game_settings != null and game_settings.has_method("is_clean_mode"):
			clean_enabled = bool(game_settings.call("is_clean_mode"))
	clean_mode_toggle.visible = toggle_visible
	clean_mode_toggle.disabled = not toggle_visible
	clean_mode_toggle.focus_mode = Control.FOCUS_ALL if toggle_visible else Control.FOCUS_NONE
	clean_mode_toggle.button_pressed = clean_enabled
	_configure_options_menu_focus()


func _on_clean_mode_toggled(enabled: bool) -> void:
	if _syncing_options:
		return
	var clean_mode := get_node_or_null("/root/CleanMode")
	if clean_mode != null and clean_mode.has_method("set_clean_mode"):
		clean_mode.call("set_clean_mode", enabled)
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_clean_mode"):
		game_settings.call("set_clean_mode", enabled)


func _on_master_volume_changed(value: float) -> void:
	master_volume_value.text = "%d%%" % roundi(value)
	if _syncing_options:
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_master_volume"):
		game_settings.call("set_master_volume", value / 100.0)


func _on_music_volume_changed(value: float) -> void:
	if music_volume_value != null:
		music_volume_value.text = "%d%%" % roundi(value)
	if _syncing_options:
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_music_volume"):
		game_settings.call("set_music_volume", value / 100.0)


func _on_ambience_volume_changed(value: float) -> void:
	if ambience_volume_value != null:
		ambience_volume_value.text = "%d%%" % roundi(value)
	if _syncing_options:
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_ambience_volume"):
		game_settings.call("set_ambience_volume", value / 100.0)


func _on_sfx_volume_changed(value: float) -> void:
	if sfx_volume_value != null:
		sfx_volume_value.text = "%d%%" % roundi(value)
	if _syncing_options:
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_sfx_volume"):
		game_settings.call("set_sfx_volume", value / 100.0)
		_play_ui_cue(&"ui.focus")


func _on_fullscreen_toggled(enabled: bool) -> void:
	if _syncing_options:
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_fullscreen"):
		game_settings.call("set_fullscreen", enabled)


func _ensure_touch_light_toggle() -> void:
	if _touch_light_toggle != null or fullscreen_toggle == null:
		return
	var parent := fullscreen_toggle.get_parent()
	if parent == null:
		return
	_touch_light_toggle = CheckButton.new()
	_touch_light_toggle.name = "TouchLightToggle"
	_touch_light_toggle.text = "Glowing Touch"
	_touch_light_toggle.custom_minimum_size.y = MobileUi.TOUCH_TARGET
	_touch_light_toggle.mouse_filter = Control.MOUSE_FILTER_PASS
	_touch_light_toggle.toggled.connect(_on_touch_light_toggled)
	parent.add_child(_touch_light_toggle)
	parent.move_child(_touch_light_toggle, fullscreen_toggle.get_index() + 1)
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("is_touch_light_enabled"):
		_touch_light_toggle.set_pressed_no_signal(bool(game_settings.call("is_touch_light_enabled")))
	else:
		_touch_light_toggle.set_pressed_no_signal(true)


func _on_touch_light_toggled(enabled: bool) -> void:
	if _syncing_options:
		return
	var game_settings := get_node_or_null("/root/GameSettings")
	if game_settings != null and game_settings.has_method("set_touch_light"):
		game_settings.call("set_touch_light", enabled)


func _refresh_save_file_menu() -> void:
	var loadable_count := 0
	if not has_node("/root/SaveSystem"):
		for button in save_slot_buttons:
			button.text = "No SaveSystem"
			button.disabled = true
		if no_saves_label != null:
			no_saves_label.visible = true
			no_saves_label.text = "No save system found."
		_configure_load_menu_focus()
		return

	var summaries: Array = SaveSystem.get_save_summaries()
	for index in range(save_slot_buttons.size()):
		var button := save_slot_buttons[index]
		if index >= summaries.size():
			button.visible = false
			continue

		var summary: Dictionary = summaries[index]
		var can_load := bool(summary.get("exists", false)) and bool(summary.get("valid", false))
		button.visible = true
		button.text = SaveSystem.format_save_summary(summary, "Empty")
		button.disabled = not can_load
		if can_load:
			loadable_count += 1

	if no_saves_label != null:
		no_saves_label.visible = loadable_count == 0
		no_saves_label.text = "No saved games yet." if loadable_count == 0 else ""
	_configure_load_menu_focus()


func _configure_load_menu_focus() -> void:
	if close_load_menu_button == null:
		return
	var controls: Array[Control] = []
	for button in save_slot_buttons:
		if button.visible and not button.disabled:
			controls.append(button)
	controls.append(close_load_menu_button)
	_wire_vertical_focus_loop(controls)


func _on_save_slot_button_pressed(slot_index: int) -> void:
	if not has_node("/root/SaveSystem"):
		return

	var slots: Array = SaveSystem.get_save_slots()
	if slot_index < 0 or slot_index >= slots.size():
		return

	var slot := String(slots[slot_index])
	if not SaveSystem.save_exists(slot):
		return

	_hide_save_file_menu()
	SaveSystem.load_game(slot)


func _get_first_enabled_slot_button() -> Button:
	for button in save_slot_buttons:
		if button.visible and not button.disabled:
			return button

	return null


func _get_load_button() -> Button:
	var button := get_node_or_null("%LoadButton") as Button
	if button == null:
		button = get_node_or_null("%ContinueButton") as Button

	return button


func _preload_scene(scene_path: String) -> void:
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("preload_scene"):
		scene_loader.call("preload_scene", scene_path)


func _change_scene_with_loader(scene_path: String) -> bool:
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader == null or not scene_loader.has_method("change_scene"):
		return false

	return bool(scene_loader.call("change_scene", scene_path))
