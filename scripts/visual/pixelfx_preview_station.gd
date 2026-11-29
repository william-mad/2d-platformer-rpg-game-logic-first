class_name PixelFxPreviewStation
extends Area2D

## Clickable and walk-up in-game PixelFX browser station.
## Lets you browse, search, preview live at pixel scale, and cast any of the
## imported patch-gg/pixelfx effects in the world or directly on the player.

const UI_THEME := preload("res://ui/themes/sunlit_village_theme.tres")
const FX_PLAYER_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const WEATHER_OVERLAY_SCRIPT := preload("res://scripts/visual/scene_weather_overlay.gd")

const ORB_IDLE_COLOR := Color(0.72, 0.42, 0.96, 0.92)
const ORB_HOVER_COLOR := Color(0.95, 0.72, 1.0, 1.0)
const ORB_FLASH_COLOR := Color(1.0, 0.88, 0.42, 1.0)
const SPAWN_IDLE_COLOR := Color(0.72, 0.48, 0.95, 0.42)
const SPAWN_FLASH_COLOR := Color(1.0, 0.88, 0.42, 0.8)

@export var interact_action: StringName = &"charm"
@export var ready_text: String = "CLICK / C: PIXEL FX"
@export var spawn_offset: Vector2 = Vector2(-520.0, -24.0)
@export var click_rect: Rect2 = Rect2(-38.0, -78.0, 76.0, 94.0)
@export var spawn_parent_path: NodePath
@export var interaction_priority: int = 20
@export var show_spawn_marker: bool = true

@onready var label: Label = get_node_or_null("%Label") as Label
@onready var orb_visual: Polygon2D = get_node_or_null("%OrbVisual") as Polygon2D
@onready var spawn_point: Node2D = get_node_or_null("%SpawnPoint") as Node2D
@onready var spawn_visual: Polygon2D = get_node_or_null("%SpawnVisual") as Polygon2D
@onready var spawn_link: Line2D = get_node_or_null("%SpawnLink") as Line2D

var player_inside: bool = false
var active_player: Node2D
var interaction_focused: bool = false
var is_mouse_hovered: bool = false
var menu_open: bool = false
var feedback_timer: float = 0.0
var player_control_claim_token: int = 0

var selected_effect_id: StringName = &""
var active_category: String = "all"
var search_query: String = ""
var preview_loop: bool = true
var scale_2x: bool = false

var _active_world_fx: Array[Node] = []
var _menu_layer: CanvasLayer
var _title_label: Label
var _category_option: OptionButton
var _search_edit: LineEdit
var _effect_list: VBoxContainer
var _preview_stage: Control
var _preview_fx: PixelFxPlayer
var _info_label: Label
var _status_label: Label
var _loop_toggle: CheckButton
var _scale_toggle: CheckButton
var _yard_button: Button
var _player_button: Button
var _close_button: Button
var _category_keys: Array[String] = []


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_refresh_spawn_point_visual()
	_update_world_visuals(ready_text)
	set_process(false)
	call_deferred("_refresh_player_inside")


func _process(delta: float) -> void:
	if feedback_timer > 0.0:
		feedback_timer = maxf(feedback_timer - delta, 0.0)
		if feedback_timer <= 0.0:
			_update_world_visuals(ready_text)

	if menu_open and _is_cancel_pressed():
		close_menu()
		return

	if feedback_timer <= 0.0 and not menu_open:
		set_process(false)


func _input(event: InputEvent) -> void:
	if menu_open:
		if _is_cancel_event(event):
			close_menu()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var hovered := _is_mouse_event_over_pedestal(event as InputEventMouse)
		if hovered != is_mouse_hovered:
			is_mouse_hovered = hovered
			_refresh_orb_and_label_state()


func _unhandled_input(event: InputEvent) -> void:
	if menu_open or not is_inside_tree() or get_tree().paused:
		return

	var mb := event as InputEventMouseButton
	if (
		mb != null
		and mb.button_index == MOUSE_BUTTON_LEFT
		and mb.pressed
		and not mb.is_echo()
		and _is_mouse_event_over_pedestal(mb)
	):
		if open_menu(_resolve_player()) and get_viewport() != null:
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_release_player_control_claim()


func can_interact(actor: Node) -> bool:
	return actor == active_player and player_inside and not menu_open


func get_interaction_action(_actor: Node) -> StringName:
	return interact_action


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return open_menu(actor as Node2D)


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return ready_text


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + Vector2(0.0, -90.0)


func set_interaction_focused(_actor: Node, focused: bool) -> void:
	interaction_focused = focused
	_refresh_orb_and_label_state()


func open_menu(player: Node2D = null) -> bool:
	if menu_open:
		return true
	var claim_target := player if player != null else _resolve_player()
	if not _acquire_player_control_claim(claim_target):
		return false

	_ensure_menu()
	_rebuild_effect_list()
	if selected_effect_id == &"" and not FX_PLAYER_SCRIPT.get_catalog().is_empty():
		var first_entry: Dictionary = FX_PLAYER_SCRIPT.get_catalog()[0]
		select_effect(first_entry["id_name"])
	elif selected_effect_id != &"":
		select_effect(selected_effect_id)

	menu_open = true
	is_mouse_hovered = false
	_menu_layer.visible = true
	set_process(true)
	_refresh_orb_and_label_state()
	return true


func close_menu() -> void:
	if _menu_layer != null:
		_menu_layer.visible = false
	menu_open = false
	_release_player_control_claim()
	_refresh_orb_and_label_state()
	if feedback_timer <= 0.0:
		set_process(false)


func set_category_filter(category: String) -> void:
	active_category = category
	if _category_option != null:
		var idx := _category_keys.find(category)
		if idx >= 0 and _category_option.selected != idx:
			_category_option.select(idx)
	_rebuild_effect_list()


func set_search_query(query: String) -> void:
	search_query = query.strip_edges().to_lower()
	if _search_edit != null and _search_edit.text != query:
		_search_edit.text = query
	_rebuild_effect_list()


func select_effect(effect_id: StringName) -> bool:
	var entry := _get_browser_entry(effect_id)
	if entry.is_empty():
		return false
	selected_effect_id = effect_id
	_play_live_preview(entry)
	_update_info_label(entry)
	_refresh_action_button_labels()
	return true


func spawn_selected_in_yard() -> PixelFxPlayer:
	if selected_effect_id == &"":
		return null
	if WEATHER_OVERLAY_SCRIPT.is_weather_id(selected_effect_id):
		WEATHER_OVERLAY_SCRIPT.set_weather(self, selected_effect_id, 1.35 if scale_2x else 1.0)
		_trigger_feedback("WEATHER ON!")
		_update_status("Full-scene weather: %s" % String(selected_effect_id))
		return null
	var fx := _spawn_world_fx(selected_effect_id, _get_spawn_position())
	if fx != null:
		_trigger_feedback("FX SPAWNED!")
		_update_status("Played %s in yard (Active: %d)" % [String(selected_effect_id), get_active_world_fx_count()])
	return fx


func spawn_selected_on_player() -> PixelFxPlayer:
	if selected_effect_id == &"":
		return null
	if WEATHER_OVERLAY_SCRIPT.is_weather_id(selected_effect_id):
		WEATHER_OVERLAY_SCRIPT.set_weather(self, selected_effect_id, 1.35 if scale_2x else 1.0)
		_trigger_feedback("WEATHER ON!")
		_update_status("Full-scene weather: %s" % String(selected_effect_id))
		if menu_open:
			close_menu()
		return null
	var target := _resolve_player()
	var pos := target.global_position if target != null else _get_spawn_position()
	var fx := _spawn_world_fx(selected_effect_id, pos)
	if fx != null:
		_trigger_feedback("CAST ON PLAYER!")
		_update_status("Cast %s on player" % String(selected_effect_id))
		if menu_open:
			close_menu()
	return fx


func clear_world_fx() -> int:
	var had_weather := WEATHER_OVERLAY_SCRIPT.get_active_weather(self) != &""
	WEATHER_OVERLAY_SCRIPT.clear_weather(self)
	var cleared := 0
	for fx in _active_world_fx:
		if fx != null and is_instance_valid(fx):
			fx.queue_free()
			cleared += 1
	_active_world_fx.clear()
	if had_weather:
		_update_status("Cleared scene weather and %d active FX" % cleared)
	else:
		_update_status("Cleared %d active FX" % cleared)
	return cleared


func get_active_world_fx_count() -> int:
	_prune_active_world_fx()
	return _active_world_fx.size()


func get_visible_effect_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if _effect_list == null:
		return buttons
	for child in _effect_list.get_children():
		var btn := child as Button
		if btn != null and btn.visible:
			buttons.append(btn)
	return buttons


func _spawn_world_fx(effect_id: StringName, world_pos: Vector2) -> PixelFxPlayer:
	var parent := _get_spawn_parent()
	if parent == null:
		return null
	var entry := FX_PLAYER_SCRIPT.get_entry(effect_id)
	var use_loop := bool(entry.get("loop", false)) if not preview_loop else false
	var fx := FX_PLAYER_SCRIPT.spawn(parent, effect_id, world_pos, {
		"scale": 2.0 if scale_2x else 1.0,
		"loop": use_loop,
		"auto_free": not use_loop,
		"unshaded": true,
		"z_index": 25,
	})
	if fx != null:
		_active_world_fx.append(fx)
		_prune_active_world_fx()
	return fx


func _ensure_menu() -> void:
	if _menu_layer != null:
		return

	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "PixelFxBrowserMenu"
	_menu_layer.layer = 96
	_menu_layer.visible = false
	add_child(_menu_layer)

	var root := Control.new()
	root.name = "BrowserRoot"
	root.theme = UI_THEME
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(root)

	var shade := ColorRect.new()
	shade.name = "Backdrop"
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.11, 0.13, 0.16, 0.68)
	shade.gui_input.connect(_on_backdrop_gui_input)
	root.add_child(shade)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "BrowserPanel"
	panel.custom_minimum_size = Vector2(620.0, 420.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)

	outer.add_child(_build_header_row())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	outer.add_child(body)

	body.add_child(_build_left_browser_column())
	body.add_child(_build_right_preview_column())

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Select an effect to preview, or cast in the yard / on player"
	_status_label.clip_text = true
	outer.add_child(_status_label)


func _build_header_row() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)

	_title_label = Label.new()
	_title_label.text = "PIXELFX BROWSER (%d)" % _get_browser_catalog().size()
	_title_label.theme_type_variation = &"MenuTitle"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "Close"
	_close_button.custom_minimum_size = Vector2(72.0, 28.0)
	_close_button.pressed.connect(close_menu)
	header.add_child(_close_button)
	return header


func _build_left_browser_column() -> VBoxContainer:
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(262.0, 0.0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)

	_category_option = OptionButton.new()
	_category_option.name = "CategoryOption"
	_populate_category_options()
	_category_option.item_selected.connect(_on_category_selected)
	left.add_child(_category_option)

	_search_edit = LineEdit.new()
	_search_edit.name = "SearchEdit"
	_search_edit.placeholder_text = "Search effects..."
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(new_text: String) -> void: set_search_query(new_text))
	left.add_child(_search_edit)

	var scroll := ScrollContainer.new()
	scroll.name = "EffectScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)

	_effect_list = VBoxContainer.new()
	_effect_list.name = "EffectList"
	_effect_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_effect_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_effect_list)
	return left


func _build_right_preview_column() -> VBoxContainer:
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)

	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_frame.custom_minimum_size = Vector2(280.0, 186.0)
	right.add_child(stage_frame)

	_preview_stage = Control.new()
	_preview_stage.name = "PreviewStage"
	_preview_stage.clip_contents = true
	_preview_stage.custom_minimum_size = Vector2(272.0, 178.0)
	_preview_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_stage.resized.connect(_recenter_preview_fx)
	stage_frame.add_child(_preview_stage)

	var stage_bg := ColorRect.new()
	stage_bg.color = Color(0.08, 0.10, 0.12, 1.0)
	stage_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_stage.add_child(stage_bg)

	_preview_fx = FX_PLAYER_SCRIPT.new()
	_preview_fx.name = "LivePreviewFx"
	_preview_fx.process_mode = Node.PROCESS_MODE_ALWAYS
	_preview_stage.add_child(_preview_fx)
	_recenter_preview_fx()

	_info_label = Label.new()
	_info_label.name = "InfoLabel"
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_label.text = "Pick an effect on the left."
	right.add_child(_info_label)

	var opts_row := HBoxContainer.new()
	opts_row.add_theme_constant_override("separation", 8)
	_loop_toggle = CheckButton.new()
	_loop_toggle.name = "LoopToggle"
	_loop_toggle.text = "Loop"
	_loop_toggle.button_pressed = preview_loop
	_loop_toggle.toggled.connect(_on_loop_toggled)
	opts_row.add_child(_loop_toggle)

	_scale_toggle = CheckButton.new()
	_scale_toggle.name = "Scale2xToggle"
	_scale_toggle.text = "2x Size"
	_scale_toggle.button_pressed = scale_2x
	_scale_toggle.toggled.connect(_on_scale_toggled)
	opts_row.add_child(_scale_toggle)

	var replay_btn := Button.new()
	replay_btn.name = "ReplayButton"
	replay_btn.text = "Replay"
	replay_btn.pressed.connect(func() -> void:
		if _preview_fx != null:
			_preview_fx.replay()
	)
	opts_row.add_child(replay_btn)
	right.add_child(opts_row)

	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 6)

	_yard_button = Button.new()
	_yard_button.name = "PlayInYardButton"
	_yard_button.text = "Play in Yard"
	_yard_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yard_button.pressed.connect(spawn_selected_in_yard)
	actions_row.add_child(_yard_button)

	_player_button = Button.new()
	_player_button.name = "PlayOnPlayerButton"
	_player_button.text = "Play on Player"
	_player_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_button.pressed.connect(spawn_selected_on_player)
	actions_row.add_child(_player_button)

	var clear_btn := Button.new()
	clear_btn.name = "ClearFxButton"
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(clear_world_fx)
	actions_row.add_child(clear_btn)

	right.add_child(actions_row)
	return right


func _populate_category_options() -> void:
	_category_option.clear()
	_category_keys.clear()
	var catalog := _get_browser_catalog()
	var counts: Dictionary = {}
	for entry in catalog:
		var cat := String(entry.get("category", ""))
		counts[cat] = int(counts.get(cat, 0)) + 1

	_category_keys.append("all")
	_category_option.add_item("All Categories (%d)" % catalog.size())
	for cat in FX_PLAYER_SCRIPT.get_categories():
		_category_keys.append(cat)
		_category_option.add_item("%s (%d)" % [cat.capitalize(), int(counts.get(cat, 0))])


func _get_browser_catalog() -> Array[Dictionary]:
	var merged: Array[Dictionary] = []
	var modular_by_base: Dictionary = {}
	for mod_entry in WEATHER_OVERLAY_SCRIPT.get_modular_weather_entries():
		var base_id: StringName = mod_entry.get("base_id", &"")
		if not modular_by_base.has(base_id):
			modular_by_base[base_id] = []
		(modular_by_base[base_id] as Array).append(mod_entry)

	for entry in FX_PLAYER_SCRIPT.get_catalog():
		merged.append(entry)
		var eid: StringName = entry.get("id_name", &"")
		if modular_by_base.has(eid):
			for mod_entry in modular_by_base[eid]:
				merged.append(mod_entry)
	return merged


func _get_browser_entry(effect_id: StringName) -> Dictionary:
	var fx_entry := FX_PLAYER_SCRIPT.get_entry(effect_id)
	if not fx_entry.is_empty():
		return fx_entry
	return WEATHER_OVERLAY_SCRIPT.get_modular_weather_entry(effect_id)


func _on_category_selected(index: int) -> void:
	if index >= 0 and index < _category_keys.size():
		active_category = _category_keys[index]
		_rebuild_effect_list()


func _on_loop_toggled(pressed: bool) -> void:
	preview_loop = pressed
	if selected_effect_id != &"":
		select_effect(selected_effect_id)


func _on_scale_toggled(pressed: bool) -> void:
	scale_2x = pressed
	if selected_effect_id != &"":
		select_effect(selected_effect_id)


func _rebuild_effect_list() -> void:
	if _effect_list == null:
		return
	for child in _effect_list.get_children():
		child.queue_free()

	for entry in _get_browser_catalog():
		var cat := String(entry.get("category", ""))
		if active_category != "all" and cat != active_category:
			continue
		var id_str := String(entry.get("id", ""))
		var title_str := String(entry.get("name", id_str))
		if not search_query.is_empty():
			var haystack := ("%s %s %s" % [id_str, title_str, String(entry.get("desc", ""))]).to_lower()
			if not haystack.contains(search_query):
				continue

		var fx_id: StringName = entry["id_name"]
		var btn := Button.new()
		btn.name = "Fx_%s" % id_str.replace("/", "_")
		btn.text = "%s  [%s]" % [title_str, cat]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 28.0)
		btn.pressed.connect(select_effect.bind(fx_id))
		_effect_list.add_child(btn)


func _play_live_preview(entry: Dictionary) -> void:
	if _preview_fx == null:
		return
	var preview_id: StringName = entry.get("base_id", entry["id_name"])
	var preview_entry := FX_PLAYER_SCRIPT.get_entry(preview_id)
	var fs: Array = preview_entry.get("frameSize", entry.get("frameSize", [48, 48]))
	var max_dim := maxi(int(fs[0]), int(fs[1]))
	var preview_scale := 2.0 if scale_2x else (2.0 if max_dim <= 64 else 1.0)
	_preview_fx.play(preview_id, {
		"scale": preview_scale,
		"loop": preview_loop,
		"auto_free": false,
		"unshaded": true,
	})
	_recenter_preview_fx()


func _recenter_preview_fx() -> void:
	if _preview_fx == null or _preview_stage == null:
		return
	var stage_size := _preview_stage.size
	if stage_size.x < 10.0 or stage_size.y < 10.0:
		stage_size = _preview_stage.custom_minimum_size
	var fs := _preview_fx.get_frame_size()
	var pv := _preview_fx.get_pivot()
	var s := _preview_fx.scale.x
	var center := stage_size * 0.5
	var visual_center_offset := Vector2((float(fs.x) * 0.5 - pv.x) * s, (float(fs.y) * 0.5 - pv.y) * s)
	_preview_fx.position = (center - visual_center_offset).round()


func _update_info_label(entry: Dictionary) -> void:
	if _info_label == null:
		return
	var fs: Array = entry.get("frameSize", [0, 0])
	var eid: StringName = entry["id_name"]
	var mode_str := "Full-Scene Weather (1:1 Modular)" if WEATHER_OVERLAY_SCRIPT.is_modular_weather_id(eid) else (
		"Full-Scene Weather" if WEATHER_OVERLAY_SCRIPT.is_weather_id(eid) else (
			"Looping" if bool(entry.get("loop", false)) else "One-shot"
		)
	)
	_info_label.text = "%s (%s)\n%dx%d px | %d frames @ %d fps | %s\n%s" % [
		String(entry.get("name", "")),
		String(entry.get("id", "")),
		int(fs[0]),
		int(fs[1]),
		int(entry.get("frames", 0)),
		int(entry.get("fps", 30)),
		mode_str,
		String(entry.get("desc", "")),
	]


func _refresh_action_button_labels() -> void:
	var is_weather := WEATHER_OVERLAY_SCRIPT.is_weather_id(selected_effect_id)
	if _yard_button != null:
		_yard_button.text = "Apply Scene Weather" if is_weather else "Play in Yard"
	if _player_button != null:
		_player_button.text = "Apply & Close" if is_weather else "Play on Player"


func _on_backdrop_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.is_echo():
		close_menu()


func _trigger_feedback(message: String) -> void:
	feedback_timer = 0.65
	set_process(true)
	_update_world_visuals(message)


func _update_world_visuals(message: String) -> void:
	if label != null:
		label.text = message
	_refresh_orb_and_label_state()


func _refresh_orb_and_label_state() -> void:
	if label != null:
		label.visible = not menu_open and (interaction_focused or is_mouse_hovered or feedback_timer > 0.0)

	if orb_visual != null:
		if feedback_timer > 0.0:
			orb_visual.color = ORB_FLASH_COLOR
		elif is_mouse_hovered or interaction_focused:
			orb_visual.color = ORB_HOVER_COLOR
		else:
			orb_visual.color = ORB_IDLE_COLOR

	if spawn_visual != null:
		spawn_visual.color = SPAWN_FLASH_COLOR if feedback_timer > 0.0 else SPAWN_IDLE_COLOR


func _update_status(message: String) -> void:
	if _status_label != null:
		_status_label.text = message


func _prune_active_world_fx() -> void:
	var kept: Array[Node] = []
	for fx in _active_world_fx:
		if fx != null and is_instance_valid(fx) and not fx.is_queued_for_deletion():
			kept.append(fx)
	_active_world_fx = kept


func _is_mouse_event_over_pedestal(mouse_event: InputEventMouse) -> bool:
	if not is_inside_tree() or get_tree().paused or menu_open or mouse_event == null:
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
		if body == active_player:
			active_player = null


func _refresh_player_inside() -> void:
	if active_player != null and is_instance_valid(active_player) and active_player.has_method("unregister_interaction_candidate"):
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
	set_process(feedback_timer > 0.0 or menu_open)


func _resolve_player() -> Node2D:
	if active_player != null and is_instance_valid(active_player):
		return active_player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Node2D
	return null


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
		"acquire_player_control_claim", self, player, &"pixelfx_browser_menu", &"ui_only"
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


func _get_spawn_position() -> Vector2:
	if spawn_point != null:
		return spawn_point.global_position
	return global_position + spawn_offset


func _refresh_spawn_point_visual() -> void:
	if spawn_point != null:
		spawn_point.position = spawn_offset
		spawn_point.visible = show_spawn_marker

	if spawn_link != null:
		spawn_link.points = PackedVector2Array([Vector2.ZERO, spawn_offset])
		spawn_link.visible = show_spawn_marker


func _get_spawn_parent() -> Node:
	if not String(spawn_parent_path).is_empty():
		var configured_parent := get_node_or_null(spawn_parent_path)
		if configured_parent != null:
			return configured_parent

	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene

	return get_parent()
