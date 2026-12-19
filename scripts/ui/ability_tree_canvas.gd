class_name AbilityTreeCanvas
extends Control

signal ability_selected(ability_id: StringName)
signal ability_activated(ability_id: StringName)

const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")
const TITLE_FONT: FontFile = preload("res://fonts/theme_showcase/AlegreyaSC-Bold.ttf")

const FOLIO_BG := Color(0.92, 0.86, 0.70, 0.98)
const FOLIO_INSET := Color(0.87, 0.80, 0.62, 0.52)
const FOLIO_GRID := Color(0.50, 0.40, 0.28, 0.12)
const FOLIO_BORDER := Color(0.50, 0.40, 0.28, 0.94)
const FOLIO_INNER_BORDER := Color(0.69, 0.57, 0.40, 0.68)

const CONNECTOR_OUTLINE := Color(0.20, 0.17, 0.14, 0.88)
const CONNECTOR_UNLOCKED_MANA := Color(0.20, 0.72, 0.68, 1.0)
const CONNECTOR_UNLOCKED_EARTH := Color(0.86, 0.56, 0.22, 1.0)
const CONNECTOR_AVAILABLE := Color(0.86, 0.52, 0.16, 0.96)
const CONNECTOR_LOCKED := Color(0.52, 0.46, 0.37, 0.72)
const CONNECTOR_SHROUDED := Color(0.38, 0.34, 0.43, 0.62)

const SELECTION_RING_COLOR := Color(0.76, 0.36, 0.22, 1.0)
const SELECTION_HIGHLIGHT_COLOR := Color(1.0, 0.93, 0.68, 0.95)

const NODE_WIDTH := 68.0
const NODE_HEIGHT := 56.0
const HORIZONTAL_MARGIN := 12.0
const TOP_MARGIN := 30.0
const BOTTOM_MARGIN := 16.0

var _definitions: Array[AbilityDefinition] = []
var _node_states: Dictionary = {}
var _node_rects: Dictionary = {}
var _node_buttons: Dictionary = {}
var _ordered_buttons: Array[Button] = []
var _connectors: Array[Dictionary] = []
var _selected_ability_id: StringName = &""
var _external_left_control: Control = null
var _external_right_control: Control = null
var _suppress_focus_selection: bool = false
var _row_bounds_y: Dictionary = {}


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_on_resized)


func set_external_navigation_targets(left_control: Control, right_control: Control) -> void:
	_external_left_control = left_control
	_external_right_control = right_control
	_configure_focus_neighbors()


func render_tree(
	definitions: Array[AbilityDefinition],
	node_states: Dictionary,
	selected_id: StringName = &""
) -> void:
	var focus_ability_id := _capture_focused_ability_id()
	_definitions = definitions.duplicate()
	_node_states = node_states.duplicate(true)
	_selected_ability_id = selected_id
	if _selected_ability_id == &"" and not _definitions.is_empty():
		_selected_ability_id = _definitions[0].id
	_compute_layout()
	_rebuild_connectors()
	_rebuild_node_buttons()
	_restore_focused_ability_id(focus_ability_id)
	queue_redraw()


func set_selected_ability(ability_id: StringName) -> void:
	_selected_ability_id = ability_id
	_refresh_button_styles()
	queue_redraw()


func get_node_button(ability_id: StringName) -> Button:
	return _node_buttons.get(String(ability_id), null) as Button


func get_node_count() -> int:
	return _node_buttons.size()


func get_connector_count() -> int:
	return _connectors.size()


func has_control(control: Control) -> bool:
	return control is Button and _ordered_buttons.has(control)


func get_first_focusable_button() -> Button:
	var selected_btn := get_node_button(_selected_ability_id)
	if selected_btn != null and is_instance_valid(selected_btn):
		return selected_btn
	if not _ordered_buttons.is_empty():
		return _ordered_buttons[0]
	return null


func find_next_focus_control(from_control: Control, direction: Vector2) -> Control:
	if _ordered_buttons.is_empty():
		return null
	if from_control == null or not has_control(from_control):
		return get_first_focusable_button()
	var origin_id := String(from_control.get_meta("ability_id", ""))
	if not _node_rects.has(origin_id):
		return null
	var origin_rect: Rect2 = _node_rects[origin_id]
	var origin_center := origin_rect.get_center()
	var dir_norm := direction.normalized()

	var best_button: Button = null
	var best_score := INF
	for definition: AbilityDefinition in _definitions:
		var cand_id := String(definition.id)
		if cand_id == origin_id or not _node_rects.has(cand_id):
			continue
		var candidate := _node_buttons.get(cand_id, null) as Button
		if candidate == null or not is_instance_valid(candidate) or not candidate.visible:
			continue
		var target_center := (_node_rects[cand_id] as Rect2).get_center()
		var delta := target_center - origin_center
		var forward := delta.dot(dir_norm)
		if forward <= 8.0:
			continue
		var perpendicular := absf(delta.cross(dir_norm))
		var score := forward + perpendicular * 2.1
		if score < best_score:
			best_score = score
			best_button = candidate
	return best_button


func _on_resized() -> void:
	if _definitions.is_empty():
		return
	_compute_layout()
	_rebuild_connectors()
	for definition: AbilityDefinition in _definitions:
		var key := String(definition.id)
		var btn := _node_buttons.get(key, null) as Button
		if btn != null and _node_rects.has(key):
			var rect: Rect2 = _node_rects[key]
			btn.position = rect.position
			btn.size = rect.size
			btn.custom_minimum_size = rect.size
			_layout_node_button_contents(btn, rect.size)
	queue_redraw()


func _compute_layout() -> void:
	_node_rects.clear()
	_row_bounds_y.clear()
	if _definitions.is_empty():
		return

	var min_col := 999999
	var max_col := -999999
	var min_row := 999999
	var max_row := -999999
	for definition: AbilityDefinition in _definitions:
		min_col = mini(min_col, definition.tree_position.x)
		max_col = maxi(max_col, definition.tree_position.x)
		min_row = mini(min_row, definition.tree_position.y)
		max_row = maxi(max_row, definition.tree_position.y)

	var col_span := maxi(max_col - min_col, 1)
	var row_span := maxi(max_row - min_row, 1)
	var canvas_size := Vector2(maxf(size.x, 316.0), maxf(size.y, 300.0))
	var usable_w := maxf(canvas_size.x - HORIZONTAL_MARGIN * 2.0 - NODE_WIDTH, 1.0)
	var usable_h := maxf(canvas_size.y - TOP_MARGIN - BOTTOM_MARGIN - NODE_HEIGHT, 1.0)
	var step_x := usable_w / float(col_span) if max_col > min_col else 0.0
	var step_y := usable_h / float(row_span) if max_row > min_row else 0.0

	for definition: AbilityDefinition in _definitions:
		var col_idx := definition.tree_position.x - min_col
		var row_idx := definition.tree_position.y - min_row
		var x := HORIZONTAL_MARGIN + (
			float(col_idx) * step_x
			if max_col > min_col
			else (canvas_size.x - NODE_WIDTH) * 0.5 - HORIZONTAL_MARGIN
		)
		var y := TOP_MARGIN + (
			float(row_idx) * step_y
			if max_row > min_row
			else (canvas_size.y - NODE_HEIGHT) * 0.5 - TOP_MARGIN
		)
		var rect := Rect2(Vector2(roundf(x), roundf(y)), Vector2(NODE_WIDTH, NODE_HEIGHT))
		_node_rects[String(definition.id)] = rect
		_row_bounds_y[definition.tree_position.y] = rect.position.y


func _rebuild_connectors() -> void:
	_connectors.clear()
	for definition: AbilityDefinition in _definitions:
		var child_key := String(definition.id)
		if not _node_rects.has(child_key):
			continue
		var child_rect: Rect2 = _node_rects[child_key]
		var child_state := StringName(_node_states.get(child_key, &"locked"))
		for prereq_id: StringName in definition.prerequisite_ability_ids:
			var parent_key := String(prereq_id)
			if not _node_rects.has(parent_key):
				continue
			var parent_rect: Rect2 = _node_rects[parent_key]
			var parent_state := StringName(_node_states.get(parent_key, &"locked"))
			_connectors.append({
				"from_id": prereq_id,
				"to_id": definition.id,
				"from_point": Vector2(parent_rect.end.x, parent_rect.get_center().y),
				"to_point": Vector2(child_rect.position.x, child_rect.get_center().y),
				"parent_state": parent_state,
				"child_state": child_state,
				"branch_id": definition.branch_id,
			})


func _rebuild_node_buttons() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_node_buttons.clear()
	_ordered_buttons.clear()

	for definition: AbilityDefinition in _definitions:
		var key := String(definition.id)
		var rect: Rect2 = _node_rects.get(key, Rect2(0, 0, NODE_WIDTH, NODE_HEIGHT))
		var state := StringName(_node_states.get(key, &"locked"))

		var btn := Button.new()
		btn.name = "AbilityNode_%s" % key.validate_node_name()
		btn.position = rect.position
		btn.size = rect.size
		btn.custom_minimum_size = rect.size
		btn.focus_mode = Control.FOCUS_ALL
		btn.toggle_mode = true
		btn.text = ""
		btn.set_meta("ability_id", key)
		btn.set_meta("node_state", String(state))
		btn.set_meta("branch_id", String(definition.branch_id))
		btn.set_meta("tree_position", definition.tree_position)
		btn.pressed.connect(_on_node_button_pressed.bind(definition.id))
		btn.focus_entered.connect(_on_node_button_focused.bind(definition.id))
		add_child(btn)
		_populate_node_button_contents(btn, definition, state, rect.size)

		_node_buttons[key] = btn
		_ordered_buttons.append(btn)

	_configure_focus_neighbors()
	_refresh_button_styles()


func _populate_node_button_contents(
	btn: Button,
	definition: AbilityDefinition,
	state: StringName,
	card_size: Vector2
) -> void:
	var title_lbl := Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.clip_text = true
	title_lbl.text = "???" if state == &"shrouded" else definition.display_name
	title_lbl.add_theme_font_override("font", PIXEL_FONT)
	title_lbl.add_theme_font_size_override("font_size", 10 if state != &"shrouded" else 13)
	btn.add_child(title_lbl)

	var badge_lbl := Label.new()
	badge_lbl.name = "BadgeLabel"
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_lbl.clip_text = true
	badge_lbl.text = _format_node_badge(definition, state)
	badge_lbl.add_theme_font_override("font", PIXEL_FONT)
	badge_lbl.add_theme_font_size_override("font_size", 9)
	btn.add_child(badge_lbl)

	_layout_node_button_contents(btn, card_size)


func _layout_node_button_contents(btn: Button, card_size: Vector2) -> void:
	var title_lbl := btn.get_node_or_null("TitleLabel") as Label
	if title_lbl != null:
		title_lbl.position = Vector2(3.0, 4.0)
		title_lbl.size = Vector2(maxf(card_size.x - 6.0, 20.0), maxf(card_size.y - 22.0, 16.0))
	var badge_lbl := btn.get_node_or_null("BadgeLabel") as Label
	if badge_lbl != null:
		badge_lbl.position = Vector2(3.0, card_size.y - 16.0)
		badge_lbl.size = Vector2(maxf(card_size.x - 6.0, 20.0), 13.0)


func _format_node_badge(definition: AbilityDefinition, state: StringName) -> String:
	match state:
		&"shrouded":
			return "TOME ???"
		&"unlocked":
			if definition.spell_tier > 0:
				return "★ TIER %d" % definition.spell_tier
			return "★ LEARNED"
		&"available":
			if definition.ability_point_cost > 0:
				return "READY %dAP" % definition.ability_point_cost
			return "READY"
		_:
			if definition.id == ProgressionIds.ABILITY_BASIC_MAGIC:
				return "CLASS"
			if definition.ability_point_cost > 0:
				return "LOCK · %dAP" % definition.ability_point_cost
			return "LOCKED"


func _refresh_button_styles() -> void:
	for definition: AbilityDefinition in _definitions:
		var key := String(definition.id)
		var btn := _node_buttons.get(key, null) as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var state := StringName(_node_states.get(key, &"locked"))
		var is_selected := definition.id == _selected_ability_id
		btn.button_pressed = is_selected

		var palette := _get_node_palette(definition, state)
		var bg: Color = palette["bg"]
		var bg_hover: Color = palette["bg_hover"]
		var border: Color = palette["border"]
		var text_col: Color = palette["text"]
		var badge_col: Color = palette["badge"]
		var border_w := 2 if (is_selected or state == &"available" or state == &"unlocked") else 1

		var normal_style := _make_node_style(bg, border, border_w)
		var hover_style := _make_node_style(bg_hover, border.lightened(0.18), 2)
		var focus_style := _make_node_style(bg_hover, SELECTION_HIGHLIGHT_COLOR, 2)
		btn.add_theme_stylebox_override("normal", normal_style)
		btn.add_theme_stylebox_override("hover", hover_style)
		btn.add_theme_stylebox_override("pressed", hover_style)
		btn.add_theme_stylebox_override("focus", focus_style)

		var title_lbl := btn.get_node_or_null("TitleLabel") as Label
		if title_lbl != null:
			title_lbl.add_theme_color_override("font_color", text_col)
		var badge_lbl := btn.get_node_or_null("BadgeLabel") as Label
		if badge_lbl != null:
			badge_lbl.add_theme_color_override("font_color", badge_col)


func _get_node_palette(definition: AbilityDefinition, state: StringName) -> Dictionary:
	match state:
		&"shrouded":
			return {
				"bg": Color(0.24, 0.22, 0.28, 0.96),
				"bg_hover": Color(0.30, 0.27, 0.35, 0.98),
				"border": Color(0.52, 0.46, 0.58, 0.90),
				"text": Color(0.78, 0.74, 0.86, 0.95),
				"badge": Color(0.68, 0.60, 0.78, 0.88),
			}
		&"available":
			return {
				"bg": Color(0.98, 0.93, 0.76, 0.99),
				"bg_hover": Color(1.0, 0.96, 0.84, 1.0),
				"border": Color(0.84, 0.48, 0.16, 1.0),
				"text": Color(0.15, 0.19, 0.18, 1.0),
				"badge": Color(0.74, 0.35, 0.14, 1.0),
			}
		&"unlocked":
			if definition.branch_id == ProgressionIds.BRANCH_EARTH_MAGIC:
				return {
					"bg": Color(0.45, 0.25, 0.16, 0.98),
					"bg_hover": Color(0.54, 0.31, 0.20, 1.0),
					"border": Color(0.95, 0.74, 0.34, 1.0),
					"text": Color(1.0, 0.95, 0.84, 1.0),
					"badge": Color(0.98, 0.82, 0.44, 1.0),
				}
			if definition.branch_id == ProgressionIds.BRANCH_MANA_CORE:
				return {
					"bg": Color(0.14, 0.40, 0.42, 0.98),
					"bg_hover": Color(0.18, 0.48, 0.50, 1.0),
					"border": Color(0.34, 0.88, 0.80, 1.0),
					"text": Color(0.98, 0.96, 0.88, 1.0),
					"badge": Color(0.54, 0.96, 0.88, 1.0),
				}
			return {
				"bg": Color(0.16, 0.33, 0.46, 0.98),
				"bg_hover": Color(0.21, 0.40, 0.55, 1.0),
				"border": Color(0.44, 0.79, 0.96, 1.0),
				"text": Color(0.97, 0.96, 0.90, 1.0),
				"badge": Color(0.64, 0.88, 1.0, 1.0),
			}
		_:
			return {
				"bg": Color(0.74, 0.69, 0.58, 0.92),
				"bg_hover": Color(0.80, 0.75, 0.63, 0.96),
				"border": Color(0.46, 0.40, 0.31, 0.85),
				"text": Color(0.25, 0.29, 0.27, 0.86),
				"badge": Color(0.38, 0.34, 0.29, 0.85),
			}


func _make_node_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(5)
	style.content_margin_left = 3.0
	style.content_margin_right = 3.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


func _configure_focus_neighbors() -> void:
	var valid_left := _is_valid_external_target(_external_left_control)
	var valid_right := _is_valid_external_target(_external_right_control)
	for btn: Button in _ordered_buttons:
		if btn == null or not is_instance_valid(btn):
			continue
		var up_btn := find_next_focus_control(btn, Vector2.UP)
		var down_btn := find_next_focus_control(btn, Vector2.DOWN)
		var left_btn := find_next_focus_control(btn, Vector2.LEFT)
		var right_btn := find_next_focus_control(btn, Vector2.RIGHT)

		btn.focus_neighbor_top = btn.get_path_to(up_btn if up_btn != null else btn)
		btn.focus_neighbor_bottom = btn.get_path_to(down_btn if down_btn != null else btn)
		if left_btn != null:
			btn.focus_neighbor_left = btn.get_path_to(left_btn)
		elif valid_left:
			btn.focus_neighbor_left = btn.get_path_to(_external_left_control)
		else:
			btn.focus_neighbor_left = btn.get_path_to(btn)

		if right_btn != null:
			btn.focus_neighbor_right = btn.get_path_to(right_btn)
		elif valid_right:
			btn.focus_neighbor_right = btn.get_path_to(_external_right_control)
		else:
			btn.focus_neighbor_right = btn.get_path_to(btn)


func _is_valid_external_target(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	if control is BaseButton and (control as BaseButton).disabled:
		return false
	return control.visible and control.focus_mode != Control.FOCUS_NONE


func _on_node_button_focused(ability_id: StringName) -> void:
	if _suppress_focus_selection:
		return
	_selected_ability_id = ability_id
	_refresh_button_styles()
	queue_redraw()
	ability_selected.emit(ability_id)


func _on_node_button_pressed(ability_id: StringName) -> void:
	_selected_ability_id = ability_id
	_refresh_button_styles()
	queue_redraw()
	ability_selected.emit(ability_id)
	ability_activated.emit(ability_id)


func _capture_focused_ability_id() -> StringName:
	if not is_inside_tree() or get_viewport() == null:
		return &""
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and has_control(focused):
		return StringName(String(focused.get_meta("ability_id", "")))
	return &""


func _restore_focused_ability_id(ability_id: StringName) -> void:
	if ability_id == &"" or not is_inside_tree():
		return
	var target := get_node_button(ability_id)
	if target != null and target.is_inside_tree() and target.is_visible_in_tree():
		_suppress_focus_selection = true
		target.grab_focus()
		_suppress_focus_selection = false


func _draw() -> void:
	var canvas_rect := Rect2(Vector2.ZERO, size)
	draw_rect(canvas_rect, FOLIO_BG)
	draw_rect(canvas_rect.grow(-5.0), FOLIO_INSET, false, 1.0)
	draw_rect(canvas_rect.grow(-2.0), FOLIO_INNER_BORDER, false, 1.0)
	draw_rect(canvas_rect, FOLIO_BORDER, false, 2.0)

	# Subtle botanical grimoire grid lines.
	var grid_step := 28.0
	var gx := grid_step
	while gx < size.x:
		draw_line(Vector2(gx, 4.0), Vector2(gx, size.y - 4.0), FOLIO_GRID, 1.0)
		gx += grid_step
	var gy := grid_step
	while gy < size.y:
		draw_line(Vector2(4.0, gy), Vector2(size.x - 4.0, gy), FOLIO_GRID, 1.0)
		gy += grid_step

	# Branch lane header labels.
	if _row_bounds_y.has(0):
		var mana_y := float(_row_bounds_y[0]) - 8.0
		draw_string(
			TITLE_FONT,
			Vector2(14.0, maxf(mana_y, 16.0)),
			"MANA CONTROL",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			11,
			Color(0.24, 0.42, 0.48, 0.85)
		)
	if _row_bounds_y.has(2):
		var earth_y := float(_row_bounds_y[2]) - 8.0
		draw_string(
			TITLE_FONT,
			Vector2(14.0, earth_y),
			"EARTH SPELLS",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			11,
			Color(0.58, 0.31, 0.18, 0.85)
		)

	# Draw prerequisite connector lines behind node cards.
	for conn: Dictionary in _connectors:
		_draw_connector(conn)

	# Draw selection frame around the active node so selection stays visible when inspecting/unlocking.
	var selected_key := String(_selected_ability_id)
	if _node_rects.has(selected_key):
		var sel_rect: Rect2 = (_node_rects[selected_key] as Rect2).grow(3.0)
		draw_rect(sel_rect, SELECTION_RING_COLOR, false, 2.0)


func _draw_connector(conn: Dictionary) -> void:
	var start: Vector2 = conn["from_point"]
	var finish: Vector2 = conn["to_point"]
	var parent_state: StringName = conn["parent_state"]
	var child_state: StringName = conn["child_state"]
	var branch_id: StringName = conn["branch_id"]

	var mid_x := roundf((start.x + finish.x) * 0.5)
	var points := PackedVector2Array([
		start,
		Vector2(mid_x, start.y),
		Vector2(mid_x, finish.y),
		finish,
	])

	var line_color := CONNECTOR_LOCKED
	var dashed := false
	if child_state == &"unlocked" and parent_state == &"unlocked":
		line_color = CONNECTOR_UNLOCKED_EARTH if branch_id == ProgressionIds.BRANCH_EARTH_MAGIC else CONNECTOR_UNLOCKED_MANA
	elif child_state == &"available":
		line_color = CONNECTOR_AVAILABLE
	elif child_state == &"shrouded":
		line_color = CONNECTOR_SHROUDED
		dashed = true

	if dashed:
		for seg_idx in range(points.size() - 1):
			draw_dashed_line(points[seg_idx], points[seg_idx + 1], line_color, 2.0, 5.0)
		return

	draw_polyline(points, CONNECTOR_OUTLINE, 4.0, true)
	draw_polyline(points, line_color, 2.0, true)

	if child_state == &"unlocked" or child_state == &"available":
		var jewel := Vector2(mid_x, (start.y + finish.y) * 0.5)
		draw_colored_polygon(
			PackedVector2Array([
				jewel + Vector2(0, -3.5),
				jewel + Vector2(3.5, 0),
				jewel + Vector2(0, 3.5),
				jewel + Vector2(-3.5, 0),
			]),
			line_color.lightened(0.25)
		)
