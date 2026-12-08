class_name VillageMapCanvas extends Control

signal scene_node_selected(node_id: String)
signal character_selected(actor_id: String)
signal character_activated(actor_id: String)
signal zoom_changed(zoom_level: float)

const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")
const TITLE_FONT: FontFile = preload("res://fonts/theme_showcase/AlegreyaSC-Bold.ttf")

const BASE_CANVAS_SIZE := Vector2(524.0, 256.0)
const MIN_ZOOM := 1.0
const MAX_ZOOM := 3.0
const ZOOM_STEP := 0.5

const PARCHMENT_BG := Color(0.91, 0.84, 0.67, 0.98)
const PARCHMENT_INSET := Color(0.86, 0.78, 0.59, 0.55)
const GRID_COLOR := Color(0.48, 0.38, 0.26, 0.13)
const OUTER_BORDER_COLOR := Color(0.50, 0.40, 0.28, 0.95)
const INNER_BORDER_COLOR := Color(0.68, 0.56, 0.39, 0.65)
const CORRIDOR_OUTLINE := Color(0.16, 0.20, 0.22, 0.92)
const CORRIDOR_FILL := Color(0.45, 0.63, 0.80, 0.96)
const CORRIDOR_ACTIVE_FILL := Color(0.92, 0.46, 0.24, 1.0)
const PIN_STEM_COLOR := Color(0.76, 0.54, 0.16, 0.95)
const PIN_FILL_IDLE := Color(0.92, 0.72, 0.24, 0.96)
const PIN_FILL_ACTIVE := Color(0.98, 0.48, 0.22, 1.0)
const PIN_RIM_COLOR := Color(0.22, 0.18, 0.12, 0.95)

const ZONE_PALETTES := {
	"residential": {
		"bg": Color(0.18, 0.30, 0.22, 0.96),
		"bg_hover": Color(0.23, 0.37, 0.28, 0.98),
		"border": Color(0.42, 0.69, 0.49, 1.0),
		"title": Color(0.72, 0.94, 0.77, 1.0),
	},
	"road": {
		"bg": Color(0.15, 0.21, 0.28, 0.96),
		"bg_hover": Color(0.20, 0.27, 0.36, 0.98),
		"border": Color(0.47, 0.64, 0.84, 1.0),
		"title": Color(0.76, 0.88, 0.99, 1.0),
	},
	"natural": {
		"bg": Color(0.13, 0.27, 0.26, 0.96),
		"bg_hover": Color(0.18, 0.34, 0.33, 0.98),
		"border": Color(0.36, 0.73, 0.68, 1.0),
		"title": Color(0.70, 0.95, 0.91, 1.0),
	},
	"civic": {
		"bg": Color(0.25, 0.18, 0.31, 0.96),
		"bg_hover": Color(0.32, 0.23, 0.39, 0.98),
		"border": Color(0.67, 0.47, 0.78, 1.0),
		"title": Color(0.91, 0.78, 0.98, 1.0),
	},
	"commercial": {
		"bg": Color(0.30, 0.19, 0.13, 0.96),
		"bg_hover": Color(0.38, 0.25, 0.17, 0.98),
		"border": Color(0.80, 0.53, 0.30, 1.0),
		"title": Color(0.98, 0.82, 0.64, 1.0),
	},
}

var _nodes: Array[Dictionary] = []
var _corridors: Array[Dictionary] = []
var _exits: Array[Dictionary] = []
var _characters_by_node: Dictionary = {}
var _selected_node_id: String = ""
var _selected_actor_id: String = ""
var _zoom_level: float = 1.0
var _view_origin: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _suppress_focus_selection: bool = false
var _mouse_focus_actor_id: String = ""

var scene_buttons: Dictionary = {}
var character_buttons: Dictionary = {}
var _ordered_interactive_buttons: Array[Button] = []
var _external_left_nav_control: Control = null
var _external_top_nav_control: Control = null
var _external_bottom_nav_control: Control = null


func set_external_left_navigation_target(control: Control) -> void:
	_external_left_nav_control = control
	_configure_focus_neighbors()


func set_external_vertical_navigation_targets(top_control: Control, bottom_control: Control) -> void:
	_external_top_nav_control = top_control
	_external_bottom_nav_control = bottom_control
	_configure_focus_neighbors()


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = BASE_CANVAS_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_on_canvas_resized)


func _gui_input(event: InputEvent) -> void:
	if _handle_zoom_or_pan_input(event):
		accept_event()


func _handle_zoom_or_pan_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom_in(true)
				return true
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom_out(true)
				return true
			if mb.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
				_is_dragging = true
				return true
		else:
			if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
				_is_dragging = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if (
			_zoom_level > 1.0
			and (
				_is_dragging
				or (mm.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT)) != 0
			)
		):
			pan_by_screen_delta(mm.relative)
			return true
	return false


func render_map(
	nodes: Array[Dictionary],
	corridors: Array[Dictionary],
	exits: Array[Dictionary],
	characters: Array[Dictionary],
	selected_node_id: String = "",
	selected_actor_id: String = ""
) -> void:
	var focus_snapshot := _capture_focus_snapshot()
	_nodes = nodes.duplicate(true)
	_corridors = corridors.duplicate(true)
	_exits = exits.duplicate(true)
	_selected_node_id = selected_node_id
	_selected_actor_id = selected_actor_id

	_characters_by_node.clear()
	for node_def in _nodes:
		_characters_by_node[String(node_def.get("node_id", ""))] = []
	for entry in characters:
		var n_id := String(entry.get("node_id", "2"))
		if not _characters_by_node.has(n_id):
			_characters_by_node[n_id] = []
		(_characters_by_node[n_id] as Array).append(entry)

	if _zoom_level > 1.0:
		_focus_view_on_selection()
	else:
		_clamp_view_origin()
	_rebuild_controls()
	_restore_focus_snapshot(focus_snapshot)
	queue_redraw()


func set_selection(selected_node_id: String, selected_actor_id: String) -> void:
	_selected_node_id = selected_node_id
	_selected_actor_id = selected_actor_id
	if _zoom_level > 1.0:
		_focus_view_on_selection()
		_update_control_transforms()
	_refresh_button_highlights()
	queue_redraw()


func get_zoom_level() -> float:
	return _zoom_level


func get_view_origin() -> Vector2:
	return _view_origin


func set_zoom_level(new_zoom: float, focus_selected: bool = true) -> void:
	var clamped := clampf(snappedf(new_zoom, 0.25), MIN_ZOOM, MAX_ZOOM)
	var changed := not is_equal_approx(clamped, _zoom_level)
	_zoom_level = clamped
	if _zoom_level <= MIN_ZOOM + 0.01:
		_view_origin = Vector2.ZERO
	elif focus_selected:
		_focus_view_on_selection()
	else:
		_clamp_view_origin()
	# Update existing controls in-place so the focused button is never destroyed!
	_update_control_transforms()
	_refresh_button_highlights()
	queue_redraw()
	if changed:
		zoom_changed.emit(_zoom_level)


func zoom_in(focus_selected: bool = true) -> void:
	set_zoom_level(_zoom_level + ZOOM_STEP, focus_selected)


func zoom_out(focus_selected: bool = true) -> void:
	set_zoom_level(_zoom_level - ZOOM_STEP, focus_selected)


func reset_zoom() -> void:
	set_zoom_level(MIN_ZOOM, false)


func toggle_zoom_on_selected() -> void:
	if _zoom_level > MIN_ZOOM + 0.05:
		reset_zoom()
	else:
		set_zoom_level(2.0, true)


func focus_on_selected() -> void:
	_focus_view_on_selection()
	_update_control_transforms()
	queue_redraw()


func pan_by_screen_delta(screen_delta: Vector2) -> void:
	if _zoom_level <= MIN_ZOOM:
		return
	_view_origin -= screen_delta / _zoom_level
	_clamp_view_origin()
	_update_control_transforms()
	queue_redraw()


func find_next_focus_control(from_control: Control, direction: Vector2) -> Control:
	if _ordered_interactive_buttons.is_empty():
		return null
	if from_control == null or not has_control(from_control):
		return get_first_focusable_button()

	var from_btn := from_control as Button
	var origin_node_id := String(from_btn.get_meta("map_node_id", ""))
	var is_char_btn := from_btn.has_meta("actor_id")
	var dir_norm := direction.normalized()
	var scene_chars := _get_character_buttons_for_node(origin_node_id)

	if is_char_btn:
		var char_idx := scene_chars.find(from_btn)
		if char_idx >= 0:
			var col := char_idx % 2
			@warning_ignore("integer_division")
			var row := char_idx / 2
			if dir_norm.x < -0.5 and col > 0 and char_idx - 1 >= 0:
				return scene_chars[char_idx - 1]
			if dir_norm.x > 0.5 and col == 0 and char_idx + 1 < scene_chars.size():
				return scene_chars[char_idx + 1]
			if dir_norm.y < -0.5:
				if row > 0 and char_idx - 2 >= 0:
					return scene_chars[char_idx - 2]
				var parent_scene_btn := scene_buttons.get(origin_node_id, null) as Button
				if parent_scene_btn != null:
					return parent_scene_btn
			if dir_norm.y > 0.5 and char_idx + 2 < scene_chars.size():
				return scene_chars[char_idx + 2]
	else:
		if dir_norm.y > 0.5 and not scene_chars.is_empty():
			return scene_chars[0]

	return _find_next_scene_button(origin_node_id, dir_norm)


func _get_character_buttons_for_node(node_id: String) -> Array[Button]:
	var result: Array[Button] = []
	var chars_here: Array = _characters_by_node.get(node_id, [])
	for item in chars_here:
		if item is Dictionary:
			var actor_id := String((item as Dictionary).get("actor_id", ""))
			var btn := character_buttons.get(actor_id, null) as Button
			if btn != null and is_instance_valid(btn) and btn.visible and not btn.disabled:
				result.append(btn)
	return result


func _find_next_scene_button(origin_node_id: String, dir_norm: Vector2) -> Button:
	var origin_btn := scene_buttons.get(origin_node_id, null) as Button
	if origin_btn == null:
		return null
	var origin_rect: Rect2 = origin_btn.get_meta("world_rect", Rect2(0, 0, 64, 44))
	var origin_pos := origin_rect.get_center()
	var best_button: Button = null
	var best_score := INF

	for node_def in _nodes:
		var cand_id := String(node_def.get("node_id", ""))
		if cand_id == origin_node_id:
			continue
		var candidate := scene_buttons.get(cand_id, null) as Button
		if candidate == null or not is_instance_valid(candidate):
			continue
		if not candidate.visible or candidate.disabled:
			continue
		var target_rect: Rect2 = candidate.get_meta("world_rect", Rect2(0, 0, 64, 44))
		var target_pos := target_rect.get_center()
		var delta := target_pos - origin_pos
		var forward := delta.dot(dir_norm)
		if forward <= 4.0:
			continue
		var perpendicular := absf(delta.cross(dir_norm))
		if perpendicular > forward * 1.85 and perpendicular > 42.0:
			continue
		var score := forward + perpendicular * 2.15
		if score < best_score:
			best_score = score
			best_button = candidate

	if best_button != null:
		return best_button

	for node_def in _nodes:
		var cand_id := String(node_def.get("node_id", ""))
		if cand_id == origin_node_id:
			continue
		var candidate := scene_buttons.get(cand_id, null) as Button
		if candidate == null or not is_instance_valid(candidate):
			continue
		if not candidate.visible or candidate.disabled:
			continue
		var target_rect: Rect2 = candidate.get_meta("world_rect", Rect2(0, 0, 64, 44))
		var target_pos := target_rect.get_center()
		var delta := target_pos - origin_pos
		var forward := delta.dot(dir_norm)
		if forward <= 8.0:
			continue
		var perpendicular := absf(delta.cross(dir_norm))
		var score := forward * 1.2 + perpendicular * 2.8
		if score < best_score:
			best_score = score
			best_button = candidate

	return best_button


func _capture_focus_snapshot() -> Dictionary:
	if not is_inside_tree() or get_viewport() == null:
		return {}
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not has_control(focused):
		return {}
	if focused.has_meta("actor_id"):
		return {
			"kind": "character",
			"id": String(focused.get_meta("actor_id", "")),
		}
	if focused.has_meta("map_node_id"):
		return {
			"kind": "scene",
			"id": String(focused.get_meta("map_node_id", "")),
		}
	return {}


func _restore_focus_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty() or not is_inside_tree():
		return
	var target: Button = null
	var kind := String(snapshot.get("kind", ""))
	var id := String(snapshot.get("id", ""))
	if kind == "character" and character_buttons.has(id):
		target = character_buttons[id] as Button
	elif kind == "scene" and scene_buttons.has(id):
		target = scene_buttons[id] as Button
	if target == null:
		target = get_first_focusable_button()
	if target != null and target.is_inside_tree() and target.is_visible_in_tree():
		_suppress_focus_selection = true
		target.grab_focus()
		_suppress_focus_selection = false


func _focus_view_on_selection() -> void:
	if _zoom_level <= MIN_ZOOM + 0.01:
		_view_origin = Vector2.ZERO
		return
	var target_node_id := _selected_node_id
	if not _selected_actor_id.is_empty():
		var char_btn := character_buttons.get(_selected_actor_id, null) as Button
		if char_btn != null:
			target_node_id = String(char_btn.get_meta("map_node_id", target_node_id))
	var target_rect := _resolve_node_rect(target_node_id)
	if target_rect.size == Vector2.ZERO:
		for node_def in _nodes:
			if bool(node_def.get("is_player_here", false)):
				target_rect = node_def.get("rect", Rect2())
				break
	if target_rect.size == Vector2.ZERO and not _nodes.is_empty():
		target_rect = _nodes[0].get("rect", Rect2())
	var visible_world_size := _get_canvas_size() / _zoom_level
	_view_origin = target_rect.get_center() - visible_world_size * 0.5
	_clamp_view_origin()


func _resolve_node_rect(node_id: String) -> Rect2:
	for node_def in _nodes:
		if String(node_def.get("node_id", "")) == node_id:
			return node_def.get("rect", Rect2())
	return Rect2()


func _get_canvas_size() -> Vector2:
	return Vector2(
		maxf(size.x, BASE_CANVAS_SIZE.x),
		maxf(size.y, BASE_CANVAS_SIZE.y)
	)


func _clamp_view_origin() -> void:
	if _zoom_level <= MIN_ZOOM + 0.01:
		_view_origin = Vector2.ZERO
		return
	var canvas_sz := _get_canvas_size()
	var visible_world_size := canvas_sz / _zoom_level
	var max_origin := Vector2(
		maxf(BASE_CANVAS_SIZE.x - visible_world_size.x, 0.0),
		maxf(BASE_CANVAS_SIZE.y - visible_world_size.y, 0.0)
	)
	_view_origin.x = clampf(_view_origin.x, 0.0, max_origin.x)
	_view_origin.y = clampf(_view_origin.y, 0.0, max_origin.y)


func _to_view_pos(world_pos: Vector2) -> Vector2:
	return (world_pos - _view_origin) * _zoom_level


func _to_view_rect(world_rect: Rect2) -> Rect2:
	return Rect2(
		_to_view_pos(world_rect.position),
		world_rect.size * _zoom_level
	)


func _on_canvas_resized() -> void:
	_clamp_view_origin()
	_update_control_transforms()
	queue_redraw()


func get_scene_button(node_id: String) -> Button:
	return scene_buttons.get(node_id, null) as Button


func get_character_button(actor_id: String) -> Button:
	return character_buttons.get(actor_id, null) as Button


func get_character_button_count() -> int:
	return character_buttons.size()


func get_scene_button_count() -> int:
	return scene_buttons.size()


func get_first_focusable_button() -> Button:
	if not _selected_actor_id.is_empty() and character_buttons.has(_selected_actor_id):
		return character_buttons[_selected_actor_id] as Button
	if not _selected_node_id.is_empty() and scene_buttons.has(_selected_node_id):
		return scene_buttons[_selected_node_id] as Button
	if character_buttons.has("__player__"):
		return character_buttons["__player__"] as Button
	if not _ordered_interactive_buttons.is_empty():
		return _ordered_interactive_buttons[0]
	return null


func has_control(control: Control) -> bool:
	return control is Button and _ordered_interactive_buttons.has(control)


func _rebuild_controls() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	scene_buttons.clear()
	character_buttons.clear()
	_ordered_interactive_buttons.clear()

	for node_def in _nodes:
		var node_id := String(node_def.get("node_id", ""))
		var world_rect: Rect2 = node_def.get("rect", Rect2(0, 0, 64, 44))
		var view_rect := _to_view_rect(world_rect)
		var chars_here: Array = _characters_by_node.get(node_id, [])

		var scene_btn := Button.new()
		scene_btn.name = "SceneButton_%s" % node_id
		scene_btn.position = view_rect.position
		scene_btn.size = view_rect.size
		scene_btn.custom_minimum_size = view_rect.size
		scene_btn.focus_mode = Control.FOCUS_ALL
		scene_btn.toggle_mode = true
		scene_btn.text = ""
		scene_btn.tooltip_text = _build_scene_tooltip(node_def, chars_here)
		scene_btn.set_meta("map_node_id", node_id)
		scene_btn.set_meta("world_rect", world_rect)
		# Place scene nav pos near top center so Down arrow moves into character pills inside the scene
		var scene_nav_y := world_rect.position.y + (9.0 if not chars_here.is_empty() else world_rect.size.y * 0.5)
		scene_btn.set_meta("world_nav_pos", Vector2(world_rect.get_center().x, scene_nav_y))
		scene_btn.pressed.connect(_on_scene_button_pressed.bind(node_id))
		scene_btn.focus_entered.connect(_on_scene_button_focused.bind(node_id))
		scene_btn.gui_input.connect(_on_child_control_gui_input)
		add_child(scene_btn)
		scene_buttons[node_id] = scene_btn

		_populate_scene_card_contents(scene_btn, node_def, chars_here, view_rect.size)

	for actor_key in character_buttons.keys():
		var char_btn := character_buttons[actor_key] as Button
		if char_btn != null:
			_ordered_interactive_buttons.append(char_btn)
	for node_def in _nodes:
		var s_btn := scene_buttons.get(String(node_def.get("node_id", "")), null) as Button
		if s_btn != null:
			_ordered_interactive_buttons.append(s_btn)

	_configure_focus_neighbors()
	_refresh_button_highlights()


func _configure_focus_neighbors() -> void:
	var valid_top := _is_valid_external_target(_external_top_nav_control)
	var valid_bottom := _is_valid_external_target(_external_bottom_nav_control)
	var valid_left := _is_valid_external_target(_external_left_nav_control)
	for btn in _ordered_interactive_buttons:
		if btn == null or not is_instance_valid(btn):
			continue
		var up_btn := find_next_focus_control(btn, Vector2.UP)
		var down_btn := find_next_focus_control(btn, Vector2.DOWN)
		var right_btn := find_next_focus_control(btn, Vector2.RIGHT)
		var left_btn := find_next_focus_control(btn, Vector2.LEFT)

		if up_btn != null:
			btn.focus_neighbor_top = btn.get_path_to(up_btn)
		elif valid_top:
			btn.focus_neighbor_top = btn.get_path_to(_external_top_nav_control)
		else:
			btn.focus_neighbor_top = btn.get_path_to(btn)

		var force_bottom_external := false
		if valid_bottom and btn.has_meta("actor_id") and String(btn.get_meta("actor_id", "")) == _selected_actor_id:
			var origin_node_id := String(btn.get_meta("map_node_id", ""))
			var scene_chars := _get_character_buttons_for_node(origin_node_id)
			var char_idx := scene_chars.find(btn)
			force_bottom_external = char_idx < 0 or char_idx + 2 >= scene_chars.size()

		if force_bottom_external:
			btn.focus_neighbor_bottom = btn.get_path_to(_external_bottom_nav_control)
		elif down_btn != null:
			btn.focus_neighbor_bottom = btn.get_path_to(down_btn)
		elif valid_bottom:
			btn.focus_neighbor_bottom = btn.get_path_to(_external_bottom_nav_control)
		else:
			btn.focus_neighbor_bottom = btn.get_path_to(btn)

		btn.focus_neighbor_right = btn.get_path_to(right_btn if right_btn != null else btn)
		if left_btn != null:
			btn.focus_neighbor_left = btn.get_path_to(left_btn)
		elif valid_left:
			btn.focus_neighbor_left = btn.get_path_to(_external_left_nav_control)
		else:
			btn.focus_neighbor_left = btn.get_path_to(btn)


func _is_valid_external_target(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	if control is BaseButton and (control as BaseButton).disabled:
		return false
	return control.visible and control.focus_mode != Control.FOCUS_NONE


func _update_control_transforms() -> void:
	var scale_factor := clampf(_zoom_level, 1.0, 2.2)
	var title_height := roundf(13.0 * scale_factor)
	var sub_top := title_height + 2.0 * scale_factor
	var btn_scale := clampf(_zoom_level, 1.0, 1.8)

	for node_def in _nodes:
		var node_id := String(node_def.get("node_id", ""))
		var scene_btn := scene_buttons.get(node_id, null) as Button
		if scene_btn == null:
			continue
		var world_rect: Rect2 = node_def.get("rect", Rect2(0, 0, 64, 44))
		var view_rect := _to_view_rect(world_rect)
		scene_btn.position = view_rect.position
		scene_btn.size = view_rect.size
		scene_btn.custom_minimum_size = view_rect.size

		var title_label := scene_btn.get_node_or_null("NodeTitle") as Label
		if title_label != null:
			title_label.position = Vector2(3.0 * scale_factor, 2.0 * scale_factor)
			title_label.size = Vector2(maxf(view_rect.size.x - 6.0 * scale_factor, 24.0), title_height)
			var display_title := String(
				node_def.get("title", "")
				if _zoom_level >= 1.5
				else node_def.get("short_title", node_def.get("title", ""))
			)
			title_label.text = "%s %s" % [node_id, display_title]
			title_label.add_theme_font_size_override("font_size", roundi(9.0 * clampf(_zoom_level, 1.0, 1.75)))

		var sub_label := scene_btn.get_node_or_null("NodeSubtitle") as Label
		if sub_label != null:
			sub_label.position = Vector2(3.0 * scale_factor, sub_top)
			sub_label.size = Vector2(
				maxf(view_rect.size.x - 6.0 * scale_factor, 24.0),
				maxf(view_rect.size.y - sub_top - 2.0, 12.0)
			)
			var sub_text := String(node_def.get("subtitle", "")).to_upper()
			if _zoom_level >= 1.5:
				sub_text = "%s\n%s" % [sub_text, String(node_def.get("spot_summary", ""))]
			sub_label.text = sub_text
			sub_label.add_theme_font_size_override("font_size", roundi(8.0 * clampf(_zoom_level, 1.0, 1.6)))

		var tray := scene_btn.get_node_or_null("CharacterButtonsTray") as HFlowContainer
		if tray != null:
			tray.position = Vector2(3.0 * scale_factor, sub_top)
			tray.size = Vector2(
				maxf(view_rect.size.x - 6.0 * scale_factor, 24.0),
				maxf(view_rect.size.y - sub_top - 2.0, 14.0)
			)
			tray.add_theme_constant_override("h_separation", roundi(2.0 * scale_factor))
			tray.add_theme_constant_override("v_separation", roundi(2.0 * scale_factor))

	for actor_key in character_buttons.keys():
		var char_btn := character_buttons[actor_key] as Button
		if char_btn == null:
			continue
		char_btn.custom_minimum_size = Vector2(roundf(26.0 * btn_scale), roundf(14.0 * btn_scale))
		char_btn.add_theme_font_size_override("font_size", roundi(9.0 * clampf(_zoom_level, 1.0, 1.65)))


func _on_child_control_gui_input(event: InputEvent) -> void:
	if _handle_zoom_or_pan_input(event):
		accept_event()


func _populate_scene_card_contents(
	scene_btn: Button,
	node_def: Dictionary,
	chars_here: Array,
	card_size: Vector2
) -> void:
	var node_id := String(node_def.get("node_id", ""))
	var world_rect: Rect2 = node_def.get("rect", Rect2(0, 0, 64, 44))
	var zone_type := String(node_def.get("zone_type", "road"))
	var palette: Dictionary = ZONE_PALETTES.get(zone_type, ZONE_PALETTES["road"])
	var is_player_here := bool(node_def.get("is_player_here", false))
	var scale_factor := clampf(_zoom_level, 1.0, 2.2)
	var title_height := roundf(13.0 * scale_factor)

	var title_label := Label.new()
	title_label.name = "NodeTitle"
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.position = Vector2(3.0 * scale_factor, 2.0 * scale_factor)
	title_label.size = Vector2(maxf(card_size.x - 6.0 * scale_factor, 24.0), title_height)
	title_label.clip_text = true
	var display_title := String(
		node_def.get("title", "")
		if _zoom_level >= 1.5
		else node_def.get("short_title", node_def.get("title", ""))
	)
	title_label.text = "%s %s" % [node_id, display_title]
	title_label.add_theme_font_override("font", PIXEL_FONT)
	title_label.add_theme_font_size_override("font_size", roundi(9.0 * clampf(_zoom_level, 1.0, 1.75)))
	title_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.93, 0.68, 1.0) if is_player_here else (palette["title"] as Color)
	)
	scene_btn.add_child(title_label)

	var sub_top := title_height + 2.0 * scale_factor
	if chars_here.is_empty():
		var sub_label := Label.new()
		sub_label.name = "NodeSubtitle"
		sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_label.position = Vector2(3.0 * scale_factor, sub_top)
		sub_label.size = Vector2(
			maxf(card_size.x - 6.0 * scale_factor, 24.0),
			maxf(card_size.y - sub_top - 2.0, 12.0)
		)
		sub_label.clip_text = true
		var sub_text := String(node_def.get("subtitle", "")).to_upper()
		if _zoom_level >= 1.5:
			sub_text = "%s\n%s" % [sub_text, String(node_def.get("spot_summary", ""))]
		sub_label.text = sub_text
		sub_label.add_theme_font_override("font", PIXEL_FONT)
		sub_label.add_theme_font_size_override("font_size", roundi(8.0 * clampf(_zoom_level, 1.0, 1.6)))
		sub_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.82, 0.78))
		scene_btn.add_child(sub_label)
		return

	var tray := HFlowContainer.new()
	tray.name = "CharacterButtonsTray"
	tray.mouse_filter = Control.MOUSE_FILTER_PASS
	tray.position = Vector2(3.0 * scale_factor, sub_top)
	tray.size = Vector2(
		maxf(card_size.x - 6.0 * scale_factor, 24.0),
		maxf(card_size.y - sub_top - 2.0, 14.0)
	)
	tray.add_theme_constant_override("h_separation", roundi(2.0 * scale_factor))
	tray.add_theme_constant_override("v_separation", roundi(2.0 * scale_factor))
	scene_btn.add_child(tray)

	for idx in chars_here.size():
		var char_entry_val = chars_here[idx]
		if not (char_entry_val is Dictionary):
			continue
		var entry: Dictionary = char_entry_val
		var actor_id := String(entry.get("actor_id", ""))
		var col := idx % 2
		@warning_ignore("integer_division")
		var row := idx / 2
		var char_world_pos := world_rect.position + Vector2(
			18.0 + float(col) * 30.0,
			23.0 + float(row) * 14.0
		)
		var char_btn := _create_character_button(entry, char_world_pos)
		tray.add_child(char_btn)
		character_buttons[actor_id] = char_btn


func _create_character_button(entry: Dictionary, world_nav_pos: Vector2) -> Button:
	var actor_id := String(entry.get("actor_id", ""))
	var node_id := String(entry.get("node_id", "2"))
	var btn_scale := clampf(_zoom_level, 1.0, 1.8)
	var btn := Button.new()
	btn.name = "CharacterMapButton_%s" % actor_id.validate_node_name()
	btn.custom_minimum_size = Vector2(roundf(26.0 * btn_scale), roundf(14.0 * btn_scale))
	btn.focus_mode = Control.FOCUS_ALL
	btn.toggle_mode = true
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.text = String(entry.get("button_label", actor_id.to_upper()))
	btn.tooltip_text = "%s [%s]\nLocation: %s (%s)\n%s" % [
		String(entry.get("display_name", actor_id)),
		String(entry.get("status_badge", "")),
		String(entry.get("node_title", "")),
		String(entry.get("sub_location_label", "")),
		String(entry.get("activity_summary", "")),
	]
	btn.set_meta("actor_id", actor_id)
	btn.set_meta("map_node_id", node_id)
	btn.set_meta("world_nav_pos", world_nav_pos)
	btn.set_meta("scene_path", String(entry.get("scene_path", "")))
	btn.set_meta("is_live", bool(entry.get("is_live", false)))
	btn.set_meta("is_simulated_location", bool(entry.get("is_simulated_location", false)))
	btn.set_meta("accent_color", entry.get("accent_color", Color(0.5, 0.4, 0.3)))
	btn.add_theme_font_override("font", PIXEL_FONT)
	btn.add_theme_font_size_override("font_size", roundi(9.0 * clampf(_zoom_level, 1.0, 1.65)))
	btn.pressed.connect(_on_character_button_pressed.bind(actor_id))
	btn.focus_entered.connect(_on_character_button_focused.bind(actor_id))
	btn.gui_input.connect(_on_child_control_gui_input)
	return btn


func _refresh_button_highlights() -> void:
	for node_def in _nodes:
		var node_id := String(node_def.get("node_id", ""))
		var scene_btn := scene_buttons.get(node_id, null) as Button
		if scene_btn == null:
			continue
		var zone_type := String(node_def.get("zone_type", "road"))
		var palette: Dictionary = ZONE_PALETTES.get(zone_type, ZONE_PALETTES["road"])
		var is_player_here := bool(node_def.get("is_player_here", false))
		var is_selected := (node_id == _selected_node_id and _selected_actor_id.is_empty())
		scene_btn.button_pressed = is_selected

		var border_col: Color = palette["border"] as Color
		var border_w := 1
		if is_selected:
			border_col = Color(1.0, 0.92, 0.62, 1.0)
			border_w = 2
		elif is_player_here:
			border_col = Color(0.95, 0.76, 0.32, 1.0)
			border_w = 2

		var radius := roundi(4.0 * clampf(_zoom_level, 1.0, 1.8))
		var normal_style := _make_box_style(palette["bg"] as Color, border_col, border_w, radius)
		var hover_style := _make_box_style(palette["bg_hover"] as Color, border_col.lightened(0.18), 2, radius)
		var focus_style := _make_box_style(palette["bg_hover"] as Color, Color(1.0, 0.94, 0.72, 1.0), 2, radius)
		scene_btn.add_theme_stylebox_override("normal", normal_style)
		scene_btn.add_theme_stylebox_override("hover", hover_style)
		scene_btn.add_theme_stylebox_override("pressed", focus_style)
		scene_btn.add_theme_stylebox_override("focus", focus_style)

	for actor_key in character_buttons.keys():
		var actor_id := String(actor_key)
		var char_btn := character_buttons[actor_key] as Button
		if char_btn == null:
			continue
		var is_selected := (actor_id == _selected_actor_id)
		char_btn.button_pressed = is_selected
		var accent: Color = char_btn.get_meta("accent_color", Color(0.5, 0.4, 0.3))
		var is_live := bool(char_btn.get_meta("is_live", false))
		var border_col := Color(0.96, 0.92, 0.78, 0.96) if is_live else Color(0.94, 0.74, 0.28, 0.96)
		if is_selected:
			border_col = Color(1.0, 0.98, 0.86, 1.0)
		var bg_col := accent.lightened(0.12) if is_selected else accent
		var normal_style := _make_pill_style(bg_col, border_col, 2 if is_selected else 1)
		var hover_style := _make_pill_style(accent.lightened(0.18), Color(1.0, 0.96, 0.82, 1.0), 1)
		var focus_style := _make_pill_style(accent.lightened(0.20), Color(1.0, 0.98, 0.86, 1.0), 2)
		char_btn.add_theme_stylebox_override("normal", normal_style)
		char_btn.add_theme_stylebox_override("hover", hover_style)
		char_btn.add_theme_stylebox_override("pressed", focus_style)
		char_btn.add_theme_stylebox_override("focus", focus_style)
		char_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86, 1.0))
		char_btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.94, 1.0))
		char_btn.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 0.94, 1.0))
		char_btn.add_theme_color_override("font_focus_color", Color(1.0, 1.0, 0.94, 1.0))


func _on_scene_button_focused(node_id: String) -> void:
	if _suppress_focus_selection:
		return
	if _selected_node_id == node_id and _selected_actor_id.is_empty():
		return
	_on_scene_button_pressed(node_id)


func _on_character_button_focused(actor_id: String) -> void:
	if _suppress_focus_selection:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_focus_actor_id = actor_id
	else:
		_mouse_focus_actor_id = ""
	if _selected_actor_id == actor_id:
		return
	var btn := character_buttons.get(actor_id, null) as Button
	if btn != null:
		_selected_node_id = String(btn.get_meta("map_node_id", _selected_node_id))
	_selected_actor_id = actor_id
	if _zoom_level > 1.0:
		_focus_view_on_selection()
		_update_control_transforms()
	_refresh_button_highlights()
	character_selected.emit(actor_id)
	queue_redraw()


func _on_scene_button_pressed(node_id: String) -> void:
	_selected_node_id = node_id
	_selected_actor_id = ""
	if _zoom_level > 1.0:
		_focus_view_on_selection()
		_update_control_transforms()
	_refresh_button_highlights()
	scene_node_selected.emit(node_id)
	queue_redraw()


func _on_character_button_pressed(actor_id: String) -> void:
	var already_selected := (_selected_actor_id == actor_id and _mouse_focus_actor_id != actor_id)
	_mouse_focus_actor_id = ""
	var btn := character_buttons.get(actor_id, null) as Button
	if btn != null:
		_selected_node_id = String(btn.get_meta("map_node_id", _selected_node_id))
	_selected_actor_id = actor_id
	if _zoom_level > 1.0:
		_focus_view_on_selection()
		_update_control_transforms()
	_refresh_button_highlights()
	character_selected.emit(actor_id)
	if already_selected:
		character_activated.emit(actor_id)
	queue_redraw()


func _build_scene_tooltip(node_def: Dictionary, chars_here: Array) -> String:
	var lines: Array[String] = []
	lines.append("[%s] %s (%s)" % [
		String(node_def.get("node_id", "")),
		String(node_def.get("title", "")),
		String(node_def.get("zone_label", "")),
	])
	lines.append(String(node_def.get("spot_summary", "")))
	if chars_here.is_empty():
		lines.append("Characters present: None")
	else:
		var names: Array[String] = []
		for item in chars_here:
			if item is Dictionary:
				names.append(String((item as Dictionary).get("display_name", "")))
		lines.append("Characters present: %s" % ", ".join(names))
	return "\n".join(lines)


func _draw() -> void:
	var canvas_rect := Rect2(Vector2.ZERO, size)
	draw_rect(canvas_rect, PARCHMENT_BG, true)

	# Subtle cartographic grid lines that scale and pan with zoom.
	var step := 20.0 * _zoom_level
	var start_x := fposmod(-_view_origin.x * _zoom_level, step)
	var x := start_x
	while x < size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), GRID_COLOR, 1.0)
		x += step
	var start_y := fposmod(-_view_origin.y * _zoom_level, step)
	var y := start_y
	while y < size.y:
		draw_line(Vector2(0.0, y), Vector2(size.x, y), GRID_COLOR, 1.0)
		y += step

	# Draw Corridors between Scene Nodes.
	for corridor in _corridors:
		var p1 := _to_view_pos(corridor.get("from_point", Vector2.ZERO))
		var p2 := _to_view_pos(corridor.get("to_point", Vector2.ZERO))
		var active := bool(corridor.get("is_travelling", false))
		draw_line(p1, p2, CORRIDOR_OUTLINE, 5.0 * clampf(_zoom_level, 1.0, 1.8))
		draw_line(p1, p2, CORRIDOR_ACTIVE_FILL if active else CORRIDOR_FILL, 2.5 * clampf(_zoom_level, 1.0, 1.8))

	# Draw Exit Markers (JUNGLE, UNDERGROUND, MOUNTAIN, CITY ROAD).
	for marker in _exits:
		_draw_exit_marker(marker)

	# Draw the 18 Authored Routine Spot Pins ("s") and stems.
	for node_def in _nodes:
		_draw_node_pins(node_def)

	# Top-left Cartouche & Legend Box (full in overview, compact badge when zoomed).
	_draw_cartouche_legend()

	# Outer & inner vintage cartography border.
	draw_rect(canvas_rect.grow(-1.0), OUTER_BORDER_COLOR, false, 2.0)
	draw_rect(canvas_rect.grow(-4.0), INNER_BORDER_COLOR, false, 1.0)


func _draw_cartouche_legend() -> void:
	if _zoom_level > 1.05:
		var badge := Rect2(8.0, 8.0, 224.0, 20.0)
		draw_rect(badge, Color(0.91, 0.84, 0.67, 0.92), true)
		draw_rect(badge, INNER_BORDER_COLOR, false, 1.0)
		if PIXEL_FONT != null:
			draw_string(
				PIXEL_FONT,
				Vector2(13.0, 21.0),
				"ZOOM %d%%  •  X (-) / C (+) zoom  •  Drag to pan" % roundi(_zoom_level * 100.0),
				HORIZONTAL_ALIGNMENT_LEFT,
				214.0,
				9,
				Color(0.32, 0.20, 0.14, 0.96)
			)
		return

	var box := Rect2(8.0, 8.0, 314.0, 68.0)
	draw_rect(box, PARCHMENT_INSET, true)
	draw_rect(box, INNER_BORDER_COLOR, false, 1.0)

	if TITLE_FONT != null:
		draw_string(
			TITLE_FONT,
			Vector2(15.0, 23.0),
			"MAP VILLAGE 1  •  SIMULATED WORLD GRAPH",
			HORIZONTAL_ALIGNMENT_LEFT,
			300.0,
			12,
			Color(0.45, 0.24, 0.16, 1.0)
		)
	if PIXEL_FONT != null:
		draw_string(
			PIXEL_FONT,
			Vector2(15.0, 36.0),
			"Click character/scene • Press X (-) / C (+) to zoom on selection",
			HORIZONTAL_ALIGNMENT_LEFT,
			300.0,
			9,
			Color(0.22, 0.27, 0.25, 0.92)
		)

		var swatches := [
			{"label": "Home/Sim", "color": Color(0.42, 0.69, 0.49, 1.0)},
			{"label": "Road", "color": Color(0.47, 0.64, 0.84, 1.0)},
			{"label": "Natural", "color": Color(0.36, 0.73, 0.68, 1.0)},
			{"label": "Civic", "color": Color(0.67, 0.47, 0.78, 1.0)},
			{"label": "Inn/Shop", "color": Color(0.80, 0.53, 0.30, 1.0)},
		]
		var cursor_x := 15.0
		for item in swatches:
			var sw_col: Color = item["color"]
			draw_rect(Rect2(cursor_x, 45.0, 8.0, 8.0), sw_col, true)
			draw_rect(Rect2(cursor_x, 45.0, 8.0, 8.0), PIN_RIM_COLOR, false, 1.0)
			draw_string(
				PIXEL_FONT,
				Vector2(cursor_x + 11.0, 53.0),
				String(item["label"]),
				HORIZONTAL_ALIGNMENT_LEFT,
				56.0,
				9,
				Color(0.18, 0.22, 0.20, 0.95)
			)
			cursor_x += 58.0

		draw_circle(Vector2(19.0, 65.0), 4.0, PIN_FILL_IDLE)
		draw_arc(Vector2(19.0, 65.0), 4.0, 0.0, TAU, 12, PIN_RIM_COLOR, 1.0)
		draw_string(
			PIXEL_FONT,
			Vector2(27.0, 68.0),
			"s = Routine Spots (18)   •   Solid badge = Live   •   Gold rim = Offscreen Simulated",
			HORIZONTAL_ALIGNMENT_LEFT,
			290.0,
			8,
			Color(0.28, 0.33, 0.30, 0.92)
		)


func _draw_exit_marker(marker: Dictionary) -> void:
	var line_from := _to_view_pos(marker.get("line_from", Vector2.ZERO))
	var line_to := _to_view_pos(marker.get("line_to", Vector2.ZERO))
	var badge_rect := _to_view_rect(marker.get("badge_rect", Rect2(0, 0, 60, 16)))
	var col: Color = marker.get("color", Color(0.4, 0.6, 0.5, 1.0))
	var label := String(marker.get("label", "EXIT"))
	var w_scale := clampf(_zoom_level, 1.0, 1.7)

	draw_line(line_from, line_to, CORRIDOR_OUTLINE, 3.5 * w_scale)
	draw_line(line_from, line_to, col, 2.0 * w_scale)

	draw_rect(badge_rect, Color(0.13, 0.16, 0.18, 0.94), true)
	draw_rect(badge_rect, col, false, 1.5 * w_scale)
	if PIXEL_FONT != null:
		var font_sz := roundi(8.0 * clampf(_zoom_level, 1.0, 1.6))
		draw_string(
			PIXEL_FONT,
			Vector2(
				badge_rect.position.x + 3.0 * _zoom_level,
				badge_rect.position.y + badge_rect.size.y * 0.75
			),
			label,
			HORIZONTAL_ALIGNMENT_CENTER,
			badge_rect.size.x - 6.0 * _zoom_level,
			font_sz,
			col.lightened(0.28)
		)


func _draw_node_pins(node_def: Dictionary) -> void:
	var pins: Array = node_def.get("pins", [])
	if pins.is_empty():
		return
	var rect: Rect2 = node_def.get("rect", Rect2())
	var active_count := int(node_def.get("active_spot_count", 0))
	var anchor_mode := String(node_def.get("pin_anchor", "top"))
	var pin_scale := clampf(_zoom_level, 1.0, 1.75)

	for idx in pins.size():
		var world_pin: Vector2 = pins[idx]
		var world_stem_end := Vector2(world_pin.x, rect.position.y)
		if anchor_mode == "right":
			world_stem_end = Vector2(rect.end.x, world_pin.y)
		elif anchor_mode == "top_bottom" and world_pin.y > rect.end.y:
			world_stem_end = Vector2(world_pin.x, rect.end.y)

		var pin_pos := _to_view_pos(world_pin)
		var stem_end := _to_view_pos(world_stem_end)
		var radius := 4.5 * pin_scale

		draw_line(pin_pos, stem_end, PIN_STEM_COLOR, 1.5 * pin_scale)
		var is_active := idx < active_count
		draw_circle(pin_pos, radius, PIN_FILL_ACTIVE if is_active else PIN_FILL_IDLE)
		draw_arc(pin_pos, radius, 0.0, TAU, 12, PIN_RIM_COLOR, 1.0 * pin_scale)
		if PIXEL_FONT != null:
			var font_sz := roundi(7.0 * pin_scale)
			draw_string(
				PIXEL_FONT,
				pin_pos + Vector2(-2.5 * pin_scale, 3.0 * pin_scale),
				"s",
				HORIZONTAL_ALIGNMENT_LEFT,
				8.0 * pin_scale,
				font_sz,
				Color(0.12, 0.10, 0.08, 1.0)
			)


func _make_box_style(bg: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_right = radius
	style.corner_radius_bottom_left = radius
	return style


func _make_pill_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	var r := roundi(3.0 * clampf(_zoom_level, 1.0, 1.6))
	style.corner_radius_top_left = r
	style.corner_radius_top_right = r
	style.corner_radius_bottom_right = r
	style.corner_radius_bottom_left = r
	style.content_margin_left = 3.0 * clampf(_zoom_level, 1.0, 1.5)
	style.content_margin_right = 3.0 * clampf(_zoom_level, 1.0, 1.5)
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style
