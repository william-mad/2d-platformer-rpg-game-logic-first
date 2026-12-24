class_name SaveSpot extends Area2D

## Unified Save Shrine & Dev/Debug Totem.
## - In Clean Mode (or when dev tools are disabled), acts strictly as a clean RPG Save Spot.
## - When Dev tools are enabled, opens a cohesive tabbed modal unifying Save/Load,
##   Weather & PixelFX, Monster Summoner, Skills & Mana, Scenes & Animations, and World Systems.

const TAB_SAVE: StringName = &"save"
const TAB_WEATHER: StringName = &"weather"
const TAB_MONSTERS: StringName = &"monsters"
const TAB_SKILLS: StringName = &"skills"
const TAB_SCENES: StringName = &"scenes"
const TAB_WORLD: StringName = &"world"

const ThemeHelper := preload("res://scripts/ui/unified_totem/unified_totem_theme.gd")
const SaveTabScript := preload("res://scripts/ui/unified_totem/totem_save_tab.gd")
const WeatherFxTabScript := preload("res://scripts/ui/unified_totem/totem_weather_fx_tab.gd")
const MonstersTabScript := preload("res://scripts/ui/unified_totem/totem_monsters_tab.gd")
const SkillsManaTabScript := preload("res://scripts/ui/unified_totem/totem_skills_mana_tab.gd")
const ScenesAnimTabScript := preload("res://scripts/ui/unified_totem/totem_scenes_anim_tab.gd")
const WorldSystemsTabScript := preload("res://scripts/ui/unified_totem/totem_world_systems_tab.gd")

const TAB_DEFINITIONS: Array[Dictionary] = [
	{"id": TAB_SAVE, "label": "Save / Load", "dev_only": false},
	{"id": TAB_WEATHER, "label": "Weather & FX", "dev_only": true},
	{"id": TAB_MONSTERS, "label": "Monsters", "dev_only": true},
	{"id": TAB_SKILLS, "label": "Skills & Mana", "dev_only": true},
	{"id": TAB_SCENES, "label": "Scenes & Anim", "dev_only": true},
	{"id": TAB_WORLD, "label": "World & Sys", "dev_only": true},
]

const ZONE_IDLE_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const ZONE_FLASH_OK_MODULATE := Color(0.75, 1.15, 0.82, 1.0)
const ZONE_FLASH_ERR_MODULATE := Color(1.15, 0.72, 0.70, 1.0)
const SPAWN_IDLE_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const SPAWN_FLASH_MODULATE := Color(0.85, 1.18, 1.12, 1.0)
const SPAWN_LINK_IDLE_COLOR := Color(0.52, 0.84, 0.90, 0.08)
const SPAWN_LINK_ACTIVE_COLOR := Color(0.62, 0.92, 0.96, 0.28)

@export var save_slot: String = "slot_1"
@export var choose_slot_on_save: bool = true
@export var save_action: StringName = &"charm"
@export var ready_text: String = "C: SAVE"
@export var dev_ready_text: String = "CLICK / C: SHRINE"
@export var saved_text: String = "SAVED"
@export var missing_system_text: String = "No SaveSystem"
@export var save_menu_title: String = "SAVE SHRINE"
@export var dev_menu_title: String = "WAYSTONE SHRINE"
@export var save_menu_cancel_text: String = "Close"
@export var feedback_seconds: float = 1.4
@export var interaction_priority: int = 80
@export var allow_dev_tabs: bool = true
@export var spawn_offset: Vector2 = Vector2(260.0, 0.0)
@export var click_rect: Rect2 = Rect2(-38.0, -108.0, 76.0, 112.0)
@export var spawn_parent_path: NodePath
@export var show_spawn_marker: bool = true

@onready var label: Label = get_node_or_null("%Label") as Label
@onready var zone_visual: CanvasItem = get_node_or_null("%ZoneVisual") as CanvasItem
@onready var pedestal_visual: Node2D = get_node_or_null("%PedestalVisual") as Node2D
@onready var orb_visual: CanvasItem = get_node_or_null("%OrbVisual") as CanvasItem
@onready var spawn_point: Node2D = get_node_or_null("%SpawnPoint") as Node2D
@onready var spawn_visual: CanvasItem = get_node_or_null("%SpawnVisual") as CanvasItem
@onready var spawn_label: Label = get_node_or_null("%SpawnLabel") as Label
@onready var spawn_link: Line2D = get_node_or_null("%SpawnLink") as Line2D

var feedback_timer: float = 0.0
var feedback_success: bool = true
var player_inside: bool = false
var save_menu_open: bool = false
var save_menu_layer: CanvasLayer
var save_menu_title_label: Label
var save_menu_slot_buttons: Array[Button] = []
var save_menu_cancel_button: Button
var active_player: Node2D
var player_control_claim_token: int = 0
var interaction_focused: bool = false
var is_mouse_hovered: bool = false

var _active_tab_id: StringName = TAB_SAVE
var _menu_frame: MarginContainer
var _menu_shell: PanelContainer
var _dev_badge: PanelContainer
var _tab_bar_container: HBoxContainer
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _tab_controllers: Dictionary = {}
var _toast_panel: PanelContainer
var _toast_label: Label


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_refresh_spawn_point_visual()
	_update_world_visuals(_get_idle_prompt_text())
	set_process(false)
	call_deferred("_refresh_player_inside")


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	_release_player_control_claim()


func _process(delta: float) -> void:
	if feedback_timer > 0.0:
		feedback_timer = maxf(feedback_timer - delta, 0.0)
		if is_zero_approx(feedback_timer):
			_update_world_visuals(_get_idle_prompt_text())

	if save_menu_open:
		if _is_cancel_pressed():
			close_menu()
			return
		return

	if not save_menu_open and is_zero_approx(feedback_timer):
		set_process(false)


func _input(event: InputEvent) -> void:
	if save_menu_open:
		if _is_cancel_event(event):
			close_menu()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if _handle_open_menu_shortcut_event(event):
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		return

	if event is InputEventMouseMotion:
		var hovered := _is_mouse_event_over_pedestal(event as InputEventMouse)
		if hovered != is_mouse_hovered:
			is_mouse_hovered = hovered
			_refresh_orb_and_label_state()


func _unhandled_input(event: InputEvent) -> void:
	if save_menu_open or not is_inside_tree() or get_tree().paused:
		return

	var mb := event as InputEventMouseButton
	if (
		mb != null
		and mb.button_index == MOUSE_BUTTON_LEFT
		and mb.pressed
		and not mb.is_echo()
		and _is_mouse_event_over_pedestal(mb)
	):
		if open_menu(resolve_player()) and get_viewport() != null:
			get_viewport().set_input_as_handled()


# Interaction Contract --------------------------------------------------------

func can_interact(actor: Node) -> bool:
	return (
		actor != null
		and is_instance_valid(actor)
		and actor == active_player
		and player_inside
		and not save_menu_open
	)


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return _save_here(actor as Node2D)


func get_interaction_action(_actor: Node) -> StringName:
	return save_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return _get_idle_prompt_text()


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + Vector2(0.0, -114.0)


func set_interaction_focused(_actor: Node, focused: bool) -> void:
	interaction_focused = focused
	_refresh_orb_and_label_state()


func consume_player_interaction_input(actor: Node) -> bool:
	return save_menu_open and actor == active_player


# Public Unified Shrine API ---------------------------------------------------

func is_dev_tools_enabled() -> bool:
	return (
		allow_dev_tabs
		and DebugToolsConfig.UNIFIED_DEV_TOTEM_ENABLED
		and not CleanModeSystem.is_clean_active(self)
	)


func is_menu_open() -> bool:
	return save_menu_open


func open_menu(player: Node2D = null, initial_tab: StringName = &"") -> bool:
	if save_menu_open:
		if initial_tab != &"":
			select_tab(initial_tab)
		return true

	var claim_target := player if player != null else resolve_player()
	if not _acquire_player_control_claim(claim_target):
		return false

	_ensure_save_menu()
	_sync_mode_layout()

	var target_tab := initial_tab if initial_tab != &"" else _active_tab_id
	if not _is_tab_allowed(target_tab):
		target_tab = TAB_SAVE
	select_tab(target_tab)

	save_menu_open = true
	is_mouse_hovered = false
	save_menu_layer.visible = true
	set_process(true)
	_refresh_orb_and_label_state()
	_focus_active_tab_control()
	return true


func close_menu() -> void:
	for tab_ctrl in _tab_controllers.values():
		if tab_ctrl != null and tab_ctrl.has_method("hide_popups"):
			tab_ctrl.call("hide_popups")
	if save_menu_layer != null:
		save_menu_layer.visible = false
	save_menu_open = false
	_release_player_control_claim()
	_refresh_orb_and_label_state()
	if is_zero_approx(feedback_timer):
		set_process(false)


func select_tab(tab_id: StringName) -> bool:
	if save_menu_layer == null:
		_ensure_save_menu()
	if not _tab_pages.has(tab_id) or not _is_tab_allowed(tab_id):
		return false

	_active_tab_id = tab_id
	for id_variant in _tab_pages.keys():
		var tid := StringName(id_variant)
		var page := _tab_pages[tid] as Control
		if page != null:
			page.visible = (tid == _active_tab_id)
		var btn := _tab_buttons.get(tid, null) as Button
		if btn != null:
			btn.button_pressed = (tid == _active_tab_id)

	var active_ctrl = _tab_controllers.get(_active_tab_id, null)
	if active_ctrl != null and active_ctrl.has_method("refresh"):
		active_ctrl.call("refresh")
	_sync_legacy_slot_button_refs()
	if save_menu_open:
		_focus_active_tab_control()
	return true


func get_active_tab_id() -> StringName:
	return _active_tab_id


func get_visible_tab_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	var dev_enabled := is_dev_tools_enabled()
	for entry: Dictionary in TAB_DEFINITIONS:
		var tid: StringName = entry["id"]
		if bool(entry.get("dev_only", false)) and not dev_enabled:
			continue
		ids.append(tid)
	return ids


func get_tab_controller(tab_id: StringName):
	if save_menu_layer == null:
		_ensure_save_menu()
	return _tab_controllers.get(tab_id, null)


func get_menu_shell() -> PanelContainer:
	return _menu_shell


func show_toast(message: String, success: bool = true) -> void:
	if _toast_label != null:
		_toast_label.text = message
	if _toast_panel != null:
		_toast_panel.add_theme_stylebox_override(
			"panel",
			ThemeHelper.make_toast_style(&"success" if success else &"error")
		)
	_show_world_feedback(message if message.length() <= 22 else (saved_text if success else "Action failed"), success)


func resolve_player() -> Node2D:
	if active_player != null and is_instance_valid(active_player):
		return active_player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Node2D
	return null


func get_spawn_position() -> Vector2:
	if spawn_point != null:
		return spawn_point.global_position
	return global_position + spawn_offset


func get_spawn_parent() -> Node:
	if not String(spawn_parent_path).is_empty():
		var configured_parent := get_node_or_null(spawn_parent_path)
		if configured_parent != null:
			return configured_parent
	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()


# Internal Save & World Visuals -----------------------------------------------

func _save_here(player: Node2D) -> bool:
	if choose_slot_on_save or is_dev_tools_enabled():
		return open_menu(player, TAB_SAVE)
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system == null:
		_show_world_feedback(missing_system_text, false)
		return true
	var success := bool(save_system.call("save_current_game", save_slot))
	_show_world_feedback(saved_text if success else "Save failed", success)
	return true


func _close_save_menu() -> void:
	close_menu()


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_refresh_spawn_point_visual()
	if save_menu_layer != null:
		_sync_mode_layout()
		if not _is_tab_allowed(_active_tab_id):
			select_tab(TAB_SAVE)
	if is_zero_approx(feedback_timer):
		_update_world_visuals(_get_idle_prompt_text())
	else:
		_refresh_orb_and_label_state()


func _show_world_feedback(message: String, success: bool) -> void:
	feedback_timer = feedback_seconds
	feedback_success = success
	set_process(true)
	_update_world_visuals(message)
	if zone_visual != null:
		zone_visual.modulate = ZONE_FLASH_OK_MODULATE if success else ZONE_FLASH_ERR_MODULATE


func _update_world_visuals(message: String) -> void:
	if label != null:
		label.text = message
	if zone_visual != null and is_zero_approx(feedback_timer):
		zone_visual.modulate = ZONE_IDLE_MODULATE
	_refresh_orb_and_label_state()


func _refresh_orb_and_label_state() -> void:
	var highlighted := is_mouse_hovered or interaction_focused
	var feedback_active := feedback_timer > 0.0

	if label != null:
		label.visible = not save_menu_open and (feedback_active or is_mouse_hovered)

	if pedestal_visual != null and pedestal_visual.has_method("set_shrine_state"):
		pedestal_visual.call("set_shrine_state", highlighted, feedback_active, feedback_success)

	if spawn_visual != null:
		spawn_visual.modulate = SPAWN_FLASH_MODULATE if feedback_active else SPAWN_IDLE_MODULATE
	if spawn_label != null:
		spawn_label.visible = is_dev_tools_enabled() and not save_menu_open and (is_mouse_hovered or feedback_active)
	if spawn_link != null:
		spawn_link.default_color = SPAWN_LINK_ACTIVE_COLOR if (is_mouse_hovered or feedback_active) else SPAWN_LINK_IDLE_COLOR


func _refresh_spawn_point_visual() -> void:
	var marker_visible := show_spawn_marker and is_dev_tools_enabled()
	if spawn_point != null:
		spawn_point.position = spawn_offset
		spawn_point.visible = marker_visible
	if spawn_link != null:
		spawn_link.points = PackedVector2Array([Vector2(0.0, -2.0), spawn_offset + Vector2(0.0, -2.0)])
		spawn_link.visible = marker_visible


func _get_idle_prompt_text() -> String:
	return dev_ready_text if is_dev_tools_enabled() else ready_text


func _is_tab_allowed(tab_id: StringName) -> bool:
	for entry: Dictionary in TAB_DEFINITIONS:
		if entry["id"] == tab_id:
			return not bool(entry.get("dev_only", false)) or is_dev_tools_enabled()
	return false


# Modal Construction ----------------------------------------------------------

func _ensure_save_menu() -> void:
	if save_menu_layer != null:
		return

	save_menu_layer = CanvasLayer.new()
	save_menu_layer.name = "SaveFileMenu"
	save_menu_layer.layer = 105
	save_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	save_menu_layer.visible = false
	add_child(save_menu_layer)

	var root := Control.new()
	root.name = "UnifiedShrineRoot"
	root.theme = ThemeHelper.build_theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_menu_layer.add_child(root)

	var shade := ColorRect.new()
	shade.name = "Backdrop"
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.11, 0.14, 0.14, 0.72)
	shade.gui_input.connect(_on_backdrop_gui_input)
	root.add_child(shade)

	_menu_frame = MarginContainer.new()
	_menu_frame.name = "ShrineFrame"
	_menu_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_menu_frame)

	_menu_shell = PanelContainer.new()
	_menu_shell.name = "ShrineShell"
	_menu_shell.theme_type_variation = &"MenuShell"
	_menu_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_shell.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_frame.add_child(_menu_shell)

	var inner_margin := MarginContainer.new()
	inner_margin.add_theme_constant_override("margin_left", 10)
	inner_margin.add_theme_constant_override("margin_top", 8)
	inner_margin.add_theme_constant_override("margin_right", 10)
	inner_margin.add_theme_constant_override("margin_bottom", 8)
	_menu_shell.add_child(inner_margin)

	var outer := VBoxContainer.new()
	outer.name = "ShrineLayout"
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 6)
	inner_margin.add_child(outer)

	outer.add_child(_build_header_row())
	outer.add_child(_build_tab_bar())

	var divider := HSeparator.new()
	outer.add_child(divider)

	var body_host := PanelContainer.new()
	body_host.name = "TabBodyHost"
	body_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body_style := StyleBoxFlat.new()
	body_style.bg_color = Color(0.895, 0.835, 0.665, 0.70)
	body_style.border_color = ThemeHelper.COLOR_BORDER
	body_style.set_border_width_all(1)
	body_style.set_corner_radius_all(5)
	body_style.content_margin_left = 7.0
	body_style.content_margin_right = 7.0
	body_style.content_margin_top = 6.0
	body_style.content_margin_bottom = 6.0
	body_host.add_theme_stylebox_override("panel", body_style)
	outer.add_child(body_host)

	var page_stack := MarginContainer.new()
	page_stack.name = "TabPageStack"
	page_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_host.add_child(page_stack)

	_build_tab_controllers(page_stack)
	outer.add_child(_build_toast_banner())
	_sync_legacy_slot_button_refs()
	_sync_mode_layout()


func _build_header_row() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "HeaderRow"
	header.add_theme_constant_override("separation", 8)

	save_menu_title_label = Label.new()
	save_menu_title_label.name = "ShrineTitle"
	save_menu_title_label.theme_type_variation = &"MenuTitle"
	save_menu_title_label.add_theme_font_size_override("font_size", 20)
	save_menu_title_label.text = dev_menu_title
	save_menu_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(save_menu_title_label)

	_dev_badge = ThemeHelper.make_pill_badge("DEV TOTEM", ThemeHelper.COLOR_ARCANE)
	_dev_badge.name = "DevModeBadge"
	_dev_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_dev_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	save_menu_cancel_button = ThemeHelper.make_action_button("%s [Esc]" % save_menu_cancel_text, &"default", Vector2(88.0, 26.0))
	save_menu_cancel_button.name = "CloseShrineButton"
	save_menu_cancel_button.pressed.connect(close_menu)
	header.add_child(save_menu_cancel_button)
	return header


func _build_tab_bar() -> HBoxContainer:
	_tab_bar_container = HBoxContainer.new()
	_tab_bar_container.name = "TabBar"
	_tab_bar_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar_container.add_theme_constant_override("separation", 4)

	_tab_buttons.clear()
	for entry: Dictionary in TAB_DEFINITIONS:
		var tid: StringName = entry["id"]
		var btn := ThemeHelper.make_tab_button(String(entry["label"]), tid)
		btn.pressed.connect(select_tab.bind(tid))
		_tab_bar_container.add_child(btn)
		_tab_buttons[tid] = btn

	return _tab_bar_container


func _build_tab_controllers(page_stack: Control) -> void:
	_tab_controllers.clear()
	_tab_pages.clear()

	var builders := {
		TAB_SAVE: SaveTabScript.new(),
		TAB_WEATHER: WeatherFxTabScript.new(),
		TAB_MONSTERS: MonstersTabScript.new(),
		TAB_SKILLS: SkillsManaTabScript.new(),
		TAB_SCENES: ScenesAnimTabScript.new(),
		TAB_WORLD: WorldSystemsTabScript.new(),
	}

	for entry: Dictionary in TAB_DEFINITIONS:
		var tid: StringName = entry["id"]
		var ctrl = builders.get(tid, null)
		if ctrl == null:
			continue
		var page: Control = ctrl.build(self)
		page.visible = false
		page_stack.add_child(page)
		_tab_controllers[tid] = ctrl
		_tab_pages[tid] = page


func _build_toast_banner() -> PanelContainer:
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "StatusToastBanner"
	_toast_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toast_panel.add_theme_stylebox_override("panel", ThemeHelper.make_toast_style(&"neutral"))

	_toast_label = Label.new()
	_toast_label.name = "StatusToastLabel"
	_toast_label.text = "Ready — press Esc to close."
	_toast_label.clip_text = true
	_toast_label.add_theme_font_size_override("font_size", 11)
	_toast_panel.add_child(_toast_label)
	return _toast_panel


func _sync_mode_layout() -> void:
	var dev_enabled := is_dev_tools_enabled()
	if save_menu_title_label != null:
		save_menu_title_label.text = dev_menu_title if dev_enabled else save_menu_title
	if _dev_badge != null:
		_dev_badge.visible = dev_enabled
	if _tab_bar_container != null:
		_tab_bar_container.visible = dev_enabled
		for entry: Dictionary in TAB_DEFINITIONS:
			var tid: StringName = entry["id"]
			var btn := _tab_buttons.get(tid, null) as Button
			if btn != null:
				btn.visible = dev_enabled or not bool(entry.get("dev_only", false))
	if _menu_frame != null:
		if dev_enabled:
			_menu_frame.add_theme_constant_override("margin_left", 14)
			_menu_frame.add_theme_constant_override("margin_top", 10)
			_menu_frame.add_theme_constant_override("margin_right", 14)
			_menu_frame.add_theme_constant_override("margin_bottom", 10)
		else:
			_menu_frame.add_theme_constant_override("margin_left", 112)
			_menu_frame.add_theme_constant_override("margin_top", 72)
			_menu_frame.add_theme_constant_override("margin_right", 112)
			_menu_frame.add_theme_constant_override("margin_bottom", 72)
	if _toast_label != null and _toast_label.text.is_empty():
		_toast_label.text = "Choose a slot to save or load — press Esc to close." if not dev_enabled else "Ready — Q/E switch tabs, Esc closes."


func _sync_legacy_slot_button_refs() -> void:
	var save_tab = _tab_controllers.get(TAB_SAVE, null)
	if save_tab != null and "save_slot_buttons" in save_tab:
		save_menu_slot_buttons = save_tab.get("save_slot_buttons")


func _focus_active_tab_control() -> void:
	call_deferred("_apply_active_tab_focus")


func _apply_active_tab_focus() -> void:
	if not save_menu_open or not is_inside_tree():
		return
	var active_ctrl = _tab_controllers.get(_active_tab_id, null)
	if active_ctrl != null and active_ctrl.has_method("get_primary_focus_control"):
		var target := active_ctrl.call("get_primary_focus_control") as Control
		if target != null and is_instance_valid(target) and target.visible and target.is_inside_tree():
			target.grab_focus()
			return
	if save_menu_cancel_button != null and save_menu_cancel_button.is_inside_tree():
		save_menu_cancel_button.grab_focus()


# Input & Shortcuts -----------------------------------------------------------

func _handle_open_menu_shortcut_event(event: InputEvent) -> bool:
	var active_ctrl = _tab_controllers.get(_active_tab_id, null)
	if active_ctrl != null and active_ctrl.has_method("has_text_input_focus") and bool(active_ctrl.call("has_text_input_focus")):
		return false

	# Number keys 1-3 quick-save when on Save / Load tab.
	if _active_tab_id == TAB_SAVE:
		var save_tab = _tab_controllers.get(TAB_SAVE, null)
		if save_tab != null:
			for index in range(3):
				var action := StringName("option%d" % [index + 1])
				if InputMap.has_action(action) and event.is_action_pressed(action) and not event.is_echo():
					save_tab.call("save_slot_by_index", index)
					return true

	# Q / E cycle tabs when Dev tabs are visible.
	if is_dev_tools_enabled():
		var key_ev := event as InputEventKey
		if key_ev != null and key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_Q or key_ev.physical_keycode == KEY_Q:
				_cycle_tab(-1)
				return true
			if key_ev.keycode == KEY_E or key_ev.physical_keycode == KEY_E:
				_cycle_tab(1)
				return true
	return false


func _cycle_tab(step: int) -> void:
	var visible_tabs := get_visible_tab_ids()
	if visible_tabs.size() <= 1:
		return
	var current_idx := visible_tabs.find(_active_tab_id)
	if current_idx < 0:
		current_idx = 0
	var next_idx := wrapi(current_idx + step, 0, visible_tabs.size())
	select_tab(visible_tabs[next_idx])


func _on_backdrop_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.is_echo():
		close_menu()


func _is_mouse_event_over_pedestal(mouse_event: InputEventMouse) -> bool:
	if not is_inside_tree() or get_tree().paused or save_menu_open or mouse_event == null:
		return false
	var viewport := get_viewport()
	if viewport == null:
		return false
	var world_pos := viewport.get_canvas_transform().affine_inverse() * mouse_event.position
	return click_rect.has_point(to_local(world_pos))


func _is_cancel_pressed() -> bool:
	return (
		(InputMap.has_action(&"ui_cancel") and Input.is_action_just_pressed(&"ui_cancel"))
		or (InputMap.has_action(&"pause") and Input.is_action_just_pressed(&"pause"))
	)


func _is_cancel_event(event: InputEvent) -> bool:
	return (
		(InputMap.has_action(&"ui_cancel") and event.is_action_pressed(&"ui_cancel"))
		or (InputMap.has_action(&"pause") and event.is_action_pressed(&"pause"))
	)


# Overlap & GameplayFlow Control Claim ----------------------------------------

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_inside = true
		active_player = body
		if body.has_method("register_interaction_candidate"):
			body.call("register_interaction_candidate", self)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		if body.has_method("unregister_interaction_candidate"):
			body.call("unregister_interaction_candidate", self)
		player_inside = false
		if save_menu_open and body == active_player:
			close_menu()
		if body == active_player:
			active_player = null


func _refresh_player_inside() -> void:
	if (
		active_player != null
		and is_instance_valid(active_player)
		and active_player.has_method("unregister_interaction_candidate")
	):
		active_player.call("unregister_interaction_candidate", self)
	player_inside = false
	active_player = null
	for body in get_overlapping_bodies():
		if body.is_in_group("player"):
			player_inside = true
			active_player = body
			if body.has_method("register_interaction_candidate"):
				body.call("register_interaction_candidate", self)
			break
	set_process(feedback_timer > 0.0 or save_menu_open)


func _acquire_player_control_claim(player: Node2D) -> bool:
	if player_control_claim_token != 0:
		return true
	if not is_inside_tree():
		return false
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow == null or not gameplay_flow.has_method("acquire_player_control_claim"):
		return true
	if gameplay_flow.has_method("is_world_progression_locked") and bool(gameplay_flow.call("is_world_progression_locked")):
		return false
	if player == null or not is_instance_valid(player):
		return true
	player_control_claim_token = int(gameplay_flow.call(
		"acquire_player_control_claim", self, player, &"save_menu", &"ui_only"
	))
	return player_control_claim_token != 0


func _release_player_control_claim() -> void:
	if player_control_claim_token == 0:
		return
	if not is_inside_tree():
		player_control_claim_token = 0
		return
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow != null and gameplay_flow.has_method("release_player_control_claim"):
		gameplay_flow.call("release_player_control_claim", player_control_claim_token, self)
	player_control_claim_token = 0
