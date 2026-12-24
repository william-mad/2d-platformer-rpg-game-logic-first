class_name AbilityTreeCanvas
extends Control

signal ability_selected(ability_id: StringName)
signal ability_activated(ability_id: StringName)

const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")
const TITLE_FONT: FontFile = preload("res://fonts/theme_showcase/AlegreyaSC-Bold.ttf")

const FOLIO_BG := Color(0.92, 0.86, 0.70, 0.98)
const FOLIO_INSET := Color(0.87, 0.80, 0.62, 0.52)
const FOLIO_GRID := Color(0.50, 0.40, 0.28, 0.11)
const FOLIO_BORDER := Color(0.50, 0.40, 0.28, 0.94)
const FOLIO_INNER_BORDER := Color(0.69, 0.57, 0.40, 0.68)
const SECTION_BAND_BG := Color(0.84, 0.76, 0.58, 0.72)
const SECTION_BAND_LINE := Color(0.56, 0.44, 0.30, 0.48)

const CONNECTOR_OUTLINE := Color(0.20, 0.17, 0.14, 0.88)
const CONNECTOR_AVAILABLE := Color(0.88, 0.54, 0.16, 0.98)
const CONNECTOR_LOCKED := Color(0.52, 0.46, 0.37, 0.72)
const CONNECTOR_SHROUDED := Color(0.40, 0.34, 0.46, 0.65)

const SELECTION_RING_COLOR := Color(0.76, 0.34, 0.20, 1.0)
const SELECTION_HIGHLIGHT_COLOR := Color(1.0, 0.93, 0.68, 0.98)

const NODE_SIZE := 38.0
const ICON_SIZE := 32.0
const HORIZONTAL_MARGIN := 18.0
const TOP_MARGIN := 12.0
const BOTTOM_MARGIN := 18.0
const ROW_STEP := 58.0
const SECTION_HEADER_HEIGHT := 20.0
const SCROLLBAR_WIDTH := 6.0
const SCROLL_WHEEL_STEP := 36.0

const REALM_ORDER := [&"magic", &"field", &"social"]

var _definitions: Array[AbilityDefinition] = []
var _node_states: Dictionary = {}
var _equipped_slot_badges: Dictionary = {}
var _node_world_rects: Dictionary = {}
var _node_buttons: Dictionary = {}
var _ordered_buttons: Array[Button] = []
var _connectors: Array[Dictionary] = []
var _section_headers: Array[Dictionary] = []
var _row_labels: Array[Dictionary] = []
var _selected_ability_id: StringName = &""
var _external_left_control: Control = null
var _external_right_control: Control = null
var _external_top_control: Control = null
var _external_bottom_control: Control = null
var _suppress_focus_selection: bool = false
var _scroll_y: float = 0.0
var _content_height: float = 0.0
var _is_dragging: bool = false
var _drag_start_y: float = 0.0
var _drag_start_scroll_y: float = 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_on_resized)


func set_external_navigation_targets(
	left_control: Control,
	right_control: Control,
	top_control: Control = null,
	bottom_control: Control = null
) -> void:
	_external_left_control = left_control
	_external_right_control = right_control
	_external_top_control = top_control
	_external_bottom_control = bottom_control
	_configure_focus_neighbors()


func render_tree(
	definitions: Array[AbilityDefinition],
	node_states: Dictionary,
	selected_id: StringName = &"",
	equipped_slot_badges: Dictionary = {}
) -> void:
	var focus_ability_id := _capture_focused_ability_id()
	_definitions = definitions.duplicate()
	_node_states = node_states.duplicate(true)
	_equipped_slot_badges = equipped_slot_badges.duplicate(true)
	_selected_ability_id = selected_id
	if _selected_ability_id == &"" and not _definitions.is_empty():
		_selected_ability_id = _definitions[0].id
	_compute_layout()
	_clamp_scroll()
	_rebuild_connectors()
	_rebuild_node_buttons()
	ensure_ability_visible(_selected_ability_id)
	_restore_focused_ability_id(focus_ability_id)
	queue_redraw()


func set_selected_ability(ability_id: StringName) -> void:
	_selected_ability_id = ability_id
	ensure_ability_visible(ability_id)
	_refresh_button_styles()
	queue_redraw()


func get_node_button(ability_id: StringName) -> Button:
	return _node_buttons.get(String(ability_id), null) as Button


func get_node_count() -> int:
	return _node_buttons.size()


func get_connector_count() -> int:
	return _connectors.size()


func get_scroll_y() -> float:
	return _scroll_y


func get_max_scroll_y() -> float:
	return maxf(_content_height - maxf(size.y, 240.0), 0.0)


func set_scroll_y(value: float) -> void:
	var clamped := clampf(value, 0.0, get_max_scroll_y())
	if is_equal_approx(clamped, _scroll_y):
		return
	_scroll_y = clamped
	_sync_button_positions()
	queue_redraw()


func ensure_ability_visible(ability_id: StringName) -> void:
	var key := String(ability_id)
	if not _node_world_rects.has(key):
		return
	var view_h := maxf(size.y, 240.0)
	if _content_height <= view_h:
		set_scroll_y(0.0)
		return
	var rect: Rect2 = _node_world_rects[key]
	var top_pad := 28.0
	var bottom_pad := 18.0
	if rect.position.y - top_pad < _scroll_y:
		set_scroll_y(rect.position.y - top_pad)
	elif rect.end.y + bottom_pad > _scroll_y + view_h:
		set_scroll_y(rect.end.y + bottom_pad - view_h)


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
	if not _node_world_rects.has(origin_id):
		return null
	var origin_center := (_node_world_rects[origin_id] as Rect2).get_center()
	var dir_norm := direction.normalized()
	var is_horizontal := absf(dir_norm.x) >= absf(dir_norm.y)

	if is_horizontal:
		# 1. Strictly prefer the nearest visible node on the SAME row.
		var same_row_best: Button = null
		var same_row_dist := INF
		for definition: AbilityDefinition in _definitions:
			var cand_id := String(definition.id)
			if cand_id == origin_id or not _node_world_rects.has(cand_id):
				continue
			var candidate := _node_buttons.get(cand_id, null) as Button
			if candidate == null or not is_instance_valid(candidate) or not candidate.visible:
				continue
			var target_center := (_node_world_rects[cand_id] as Rect2).get_center()
			var delta := target_center - origin_center
			var forward := delta.dot(dir_norm)
			if forward <= 8.0:
				continue
			if absf(delta.y) <= ROW_STEP * 0.45 and forward < same_row_dist:
				same_row_dist = forward
				same_row_best = candidate
		if same_row_best != null:
			return same_row_best

		# 2. Moving RIGHT from the rightmost node of a row exits to the Inspector Panel.
		if dir_norm.x > 0.0:
			return null

		# 3. Moving LEFT from a row that starts at col > 0 (e.g. Mana Focus or Fire I)
		# steps cleanly to an adjacent-row node to the left (e.g. Mana Unlock I or Mana Clone).
		var adj_left_best: Button = null
		var adj_left_score := INF
		for definition: AbilityDefinition in _definitions:
			var cand_id := String(definition.id)
			if cand_id == origin_id or not _node_world_rects.has(cand_id):
				continue
			var candidate := _node_buttons.get(cand_id, null) as Button
			if candidate == null or not is_instance_valid(candidate) or not candidate.visible:
				continue
			var target_center := (_node_world_rects[cand_id] as Rect2).get_center()
			var delta := target_center - origin_center
			var forward := delta.dot(dir_norm)
			if forward <= 8.0:
				continue
			if absf(delta.y) <= ROW_STEP * 1.15:
				var score := forward + absf(delta.y) * 1.5
				if score < adj_left_score:
					adj_left_score = score
					adj_left_best = candidate
		return adj_left_best

	# Vertical navigation (UP / DOWN): always step to the NEAREST row first,
	# then pick the node on that row with the closest X coordinate.
	var min_row_forward := INF
	for definition: AbilityDefinition in _definitions:
		var cand_id := String(definition.id)
		if cand_id == origin_id or not _node_world_rects.has(cand_id):
			continue
		var candidate := _node_buttons.get(cand_id, null) as Button
		if candidate == null or not is_instance_valid(candidate) or not candidate.visible:
			continue
		var target_center := (_node_world_rects[cand_id] as Rect2).get_center()
		var forward := (target_center - origin_center).dot(dir_norm)
		if forward > 8.0 and forward < min_row_forward:
			min_row_forward = forward

	if not is_finite(min_row_forward):
		return null

	var best_vert_button: Button = null
	var best_vert_dx := INF
	for definition: AbilityDefinition in _definitions:
		var cand_id := String(definition.id)
		if cand_id == origin_id or not _node_world_rects.has(cand_id):
			continue
		var candidate := _node_buttons.get(cand_id, null) as Button
		if candidate == null or not is_instance_valid(candidate) or not candidate.visible:
			continue
		var target_center := (_node_world_rects[cand_id] as Rect2).get_center()
		var delta := target_center - origin_center
		var forward := delta.dot(dir_norm)
		if forward > 8.0 and forward <= min_row_forward + 16.0:
			var dx := absf(delta.x)
			if dx < best_vert_dx:
				best_vert_dx = dx
				best_vert_button = candidate
	return best_vert_button


func get_edge_focusable_button(at_bottom: bool, prefer_x: float = -1.0) -> Button:
	if _ordered_buttons.is_empty():
		return null
	var extreme_y := -INF if at_bottom else INF
	for definition: AbilityDefinition in _definitions:
		var cand_id := String(definition.id)
		if not _node_world_rects.has(cand_id):
			continue
		var btn := _node_buttons.get(cand_id, null) as Button
		if btn == null or not is_instance_valid(btn) or not btn.visible:
			continue
		var cy := (_node_world_rects[cand_id] as Rect2).get_center().y
		if at_bottom:
			extreme_y = maxf(extreme_y, cy)
		else:
			extreme_y = minf(extreme_y, cy)
	if not is_finite(extreme_y):
		return get_first_focusable_button()

	var best_btn: Button = null
	var best_metric := INF
	for definition: AbilityDefinition in _definitions:
		var cand_id := String(definition.id)
		if not _node_world_rects.has(cand_id):
			continue
		var btn := _node_buttons.get(cand_id, null) as Button
		if btn == null or not is_instance_valid(btn) or not btn.visible:
			continue
		var center := (_node_world_rects[cand_id] as Rect2).get_center()
		if absf(center.y - extreme_y) > 16.0:
			continue
		var metric := absf(center.x - prefer_x) if prefer_x >= 0.0 else center.x
		if metric < best_metric:
			best_metric = metric
			best_btn = btn
	return best_btn if best_btn != null else get_first_focusable_button()


func _gui_input(event: InputEvent) -> void:
	var mouse_btn := event as InputEventMouseButton
	if mouse_btn != null:
		if mouse_btn.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_btn.pressed:
			set_scroll_y(_scroll_y - SCROLL_WHEEL_STEP)
			accept_event()
			return
		if mouse_btn.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_btn.pressed:
			set_scroll_y(_scroll_y + SCROLL_WHEEL_STEP)
			accept_event()
			return
		if mouse_btn.button_index == MOUSE_BUTTON_LEFT:
			if mouse_btn.pressed and get_max_scroll_y() > 0.0:
				_is_dragging = true
				_drag_start_y = mouse_btn.position.y
				_drag_start_scroll_y = _scroll_y
			else:
				_is_dragging = false
			return
	var mouse_motion := event as InputEventMouseMotion
	if mouse_motion != null and _is_dragging:
		var delta_y := mouse_motion.position.y - _drag_start_y
		set_scroll_y(_drag_start_scroll_y - delta_y)
		accept_event()


func _on_resized() -> void:
	if _definitions.is_empty():
		return
	_compute_layout()
	_clamp_scroll()
	_rebuild_connectors()
	_sync_button_positions()
	queue_redraw()


func _clamp_scroll() -> void:
	_scroll_y = clampf(_scroll_y, 0.0, get_max_scroll_y())


func _compute_layout() -> void:
	_node_world_rects.clear()
	_section_headers.clear()
	_row_labels.clear()
	_content_height = 0.0
	if _definitions.is_empty():
		return

	var min_col := 999999
	var max_col := -999999
	var rows_by_index: Dictionary = {}
	for definition: AbilityDefinition in _definitions:
		min_col = mini(min_col, definition.tree_position.x)
		max_col = maxi(max_col, definition.tree_position.x)
		var r := definition.tree_position.y
		if not rows_by_index.has(r):
			rows_by_index[r] = []
		(rows_by_index[r] as Array).append(definition)

	var sorted_rows: Array[int] = []
	for raw_r in rows_by_index.keys():
		sorted_rows.append(int(raw_r))
	sorted_rows.sort()

	var canvas_w := maxf(size.x, 316.0)
	var right_reserve := SCROLLBAR_WIDTH + 6.0
	var col_span := maxi(max_col - min_col, 1)
	var usable_w := maxf(canvas_w - HORIZONTAL_MARGIN * 2.0 - right_reserve - NODE_SIZE, 1.0)
	var max_step_x := 64.0
	var step_x := minf(usable_w / float(col_span), max_step_x) if max_col > min_col else 0.0
	var total_grid_w := NODE_SIZE + step_x * float(max_col - min_col)
	var start_x := roundf((canvas_w - right_reserve - total_grid_w) * 0.5)
	start_x = maxf(start_x, HORIZONTAL_MARGIN)

	# Group rows by realm section so ALL view displays clean realm dividers and filtered views stay compact.
	var realms_present: Dictionary = {}
	for r in sorted_rows:
		var defs_in_row: Array = rows_by_index[r]
		var realm := get_realm_for_branch((defs_in_row[0] as AbilityDefinition).branch_id)
		realms_present[String(realm)] = true
	var show_realm_headers := realms_present.size() > 1

	var cursor_y := TOP_MARGIN
	var current_realm: StringName = &""
	for r in sorted_rows:
		var defs_in_row: Array = rows_by_index[r]
		var first_def := defs_in_row[0] as AbilityDefinition
		var realm := get_realm_for_branch(first_def.branch_id)
		if realm != current_realm:
			if current_realm != &"":
				cursor_y += 8.0
			current_realm = realm
			if show_realm_headers:
				_section_headers.append({
					"realm": realm,
					"title": _get_realm_title(realm),
					"y": cursor_y,
					"color": _get_realm_accent(realm),
				})
				cursor_y += SECTION_HEADER_HEIGHT + 4.0

		var row_label_y := cursor_y + 9.0
		var node_y := cursor_y + 16.0
		var row_min_x := INF
		for raw_def in defs_in_row:
			var definition := raw_def as AbilityDefinition
			var col_idx := definition.tree_position.x - min_col
			var x := roundf(start_x + float(col_idx) * step_x)
			row_min_x = minf(row_min_x, x)
			var rect := Rect2(Vector2(x, roundf(node_y)), Vector2(NODE_SIZE, NODE_SIZE))
			_node_world_rects[String(definition.id)] = rect
		var row_label_x := row_min_x if row_min_x < INF else start_x
		var label_branch := first_def.branch_id
		if (r == 1 or r == 2 or r == 3) and max_col > min_col:
			row_label_x = roundf(start_x + step_x)
			for raw_def in defs_in_row:
				var d := raw_def as AbilityDefinition
				if d != null and d.tree_position.x >= min_col + 1:
					label_branch = d.branch_id
					break
		_row_labels.append({
			"text": _get_row_lane_label(r, label_branch),
			"x": row_label_x,
			"y": row_label_y,
			"color": _get_branch_accent(label_branch),
		})
		cursor_y += ROW_STEP

	_content_height = cursor_y + BOTTOM_MARGIN


func _rebuild_connectors() -> void:
	_connectors.clear()
	for definition: AbilityDefinition in _definitions:
		var child_key := String(definition.id)
		if not _node_world_rects.has(child_key):
			continue
		var child_rect: Rect2 = _node_world_rects[child_key]
		var child_state := StringName(_node_states.get(child_key, &"locked"))
		var has_forward_or_vertical_parent := false
		for prereq_check: StringName in definition.prerequisite_ability_ids:
			var check_key := String(prereq_check)
			if _node_world_rects.has(check_key):
				var check_rect: Rect2 = _node_world_rects[check_key]
				if check_rect.position.x <= child_rect.position.x + 1.0:
					has_forward_or_vertical_parent = true
					break
		for prereq_id: StringName in definition.prerequisite_ability_ids:
			var parent_key := String(prereq_id)
			if not _node_world_rects.has(parent_key):
				continue
			var parent_rect: Rect2 = _node_world_rects[parent_key]
			if has_forward_or_vertical_parent and parent_rect.position.x > child_rect.position.x + 1.0:
				continue
			var parent_state := StringName(_node_states.get(parent_key, &"locked"))
			var is_vertical := is_equal_approx(parent_rect.position.x, child_rect.position.x)
			var from_pt := Vector2(parent_rect.end.x, parent_rect.get_center().y)
			var to_pt := Vector2(child_rect.position.x, child_rect.get_center().y)
			if is_vertical:
				if child_rect.position.y >= parent_rect.position.y:
					from_pt = Vector2(parent_rect.get_center().x, parent_rect.end.y)
					to_pt = Vector2(child_rect.get_center().x, child_rect.position.y)
				else:
					from_pt = Vector2(parent_rect.get_center().x, parent_rect.position.y)
					to_pt = Vector2(child_rect.get_center().x, child_rect.end.y)
			_connectors.append({
				"from_id": prereq_id,
				"to_id": definition.id,
				"from_point": from_pt,
				"to_point": to_pt,
				"vertical": is_vertical,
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
		var world_rect: Rect2 = _node_world_rects.get(key, Rect2(0, 0, NODE_SIZE, NODE_SIZE))
		var state := StringName(_node_states.get(key, &"locked"))

		var btn := Button.new()
		btn.name = "AbilityNode_%s" % key.validate_node_name()
		btn.position = Vector2(world_rect.position.x, world_rect.position.y - _scroll_y)
		btn.size = world_rect.size
		btn.custom_minimum_size = world_rect.size
		btn.focus_mode = Control.FOCUS_ALL
		btn.toggle_mode = true
		btn.text = ""
		btn.tooltip_text = (
			"??? — Find the spell tome to reveal"
			if state == &"shrouded"
			else "%s (%s)" % [definition.display_name, String(state).capitalize()]
		)
		btn.set_meta("ability_id", key)
		btn.set_meta("node_state", String(state))
		btn.set_meta("branch_id", String(definition.branch_id))
		btn.set_meta("tree_position", definition.tree_position)
		btn.pressed.connect(_on_node_button_pressed.bind(definition.id))
		btn.focus_entered.connect(_on_node_button_focused.bind(definition.id))
		add_child(btn)
		_populate_node_button_contents(btn, definition, state)

		_node_buttons[key] = btn
		_ordered_buttons.append(btn)

	_configure_focus_neighbors()
	_refresh_button_styles()


func _sync_button_positions() -> void:
	for definition: AbilityDefinition in _definitions:
		var key := String(definition.id)
		var btn := _node_buttons.get(key, null) as Button
		if btn != null and is_instance_valid(btn) and _node_world_rects.has(key):
			var world_rect: Rect2 = _node_world_rects[key]
			btn.position = Vector2(world_rect.position.x, roundf(world_rect.position.y - _scroll_y))
			btn.size = world_rect.size
			btn.custom_minimum_size = world_rect.size


func _populate_node_button_contents(
	btn: Button,
	definition: AbilityDefinition,
	state: StringName
) -> void:
	var icon_offset := floorf((NODE_SIZE - ICON_SIZE) * 0.5)
	var icon_rect := TextureRect.new()
	icon_rect.name = "IconRect"
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.position = Vector2(icon_offset, icon_offset)
	icon_rect.size = Vector2(ICON_SIZE, ICON_SIZE)
	icon_rect.texture = definition.icon
	icon_rect.visible = state != &"shrouded" and definition.icon != null
	btn.add_child(icon_rect)

	var shroud_lbl := Label.new()
	shroud_lbl.name = "ShroudLabel"
	shroud_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shroud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shroud_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shroud_lbl.position = Vector2(2.0, 2.0)
	shroud_lbl.size = Vector2(NODE_SIZE - 4.0, NODE_SIZE - 4.0)
	shroud_lbl.text = "?" if state == &"shrouded" else ""
	shroud_lbl.visible = state == &"shrouded" or definition.icon == null
	if definition.icon == null and state != &"shrouded":
		shroud_lbl.text = definition.display_name.left(2).to_upper()
	shroud_lbl.add_theme_font_override("font", PIXEL_FONT)
	shroud_lbl.add_theme_font_size_override("font_size", 16 if state == &"shrouded" else 11)
	btn.add_child(shroud_lbl)

	# Compact bottom-right micro-badge chip for node state (check, AP cost, or lock pip).
	var chip_bg := ColorRect.new()
	chip_bg.name = "StatusChipBg"
	chip_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip_bg.position = Vector2(NODE_SIZE - 13.0, NODE_SIZE - 13.0)
	chip_bg.size = Vector2(11.0, 11.0)
	btn.add_child(chip_bg)

	var chip_lbl := Label.new()
	chip_lbl.name = "StatusChipLabel"
	chip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip_lbl.position = Vector2(NODE_SIZE - 14.0, NODE_SIZE - 14.0)
	chip_lbl.size = Vector2(13.0, 13.0)
	chip_lbl.add_theme_font_override("font", PIXEL_FONT)
	chip_lbl.add_theme_font_size_override("font_size", 8)
	match state:
		&"shrouded":
			chip_bg.color = Color(0.28, 0.20, 0.36, 0.95)
			chip_lbl.text = "?"
		&"unlocked":
			chip_bg.color = Color(0.16, 0.42, 0.24, 0.95)
			chip_lbl.text = "★"
		&"available":
			chip_bg.color = Color(0.84, 0.46, 0.12, 0.98)
			chip_lbl.text = str(definition.ability_point_cost) if definition.ability_point_cost > 0 else "+"
		_:
			chip_bg.color = Color(0.24, 0.22, 0.20, 0.92)
			chip_lbl.text = "×"
	btn.add_child(chip_lbl)

	# Compact top-left loadout slot badge when this spell is equipped in slot 1-4.
	var key := String(definition.id)
	if state == &"unlocked" and _equipped_slot_badges.has(key):
		var badge_info: Dictionary = _equipped_slot_badges[key]
		var badge_text := String(badge_info.get("label", ""))
		var is_active_slot := bool(badge_info.get("is_active", false))
		var badge_accent: Color = badge_info.get("color", Color(0.95, 0.78, 0.30, 1.0)) as Color
		if not badge_text.is_empty():
			var badge_w := maxf(11.0, float(badge_text.length()) * 6.0 + 4.0)
			var l_bg := ColorRect.new()
			l_bg.name = "LoadoutBadgeBg"
			l_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l_bg.position = Vector2(2.0, 2.0)
			l_bg.size = Vector2(badge_w, 11.0)
			l_bg.color = badge_accent.darkened(0.15) if is_active_slot else Color(0.16, 0.19, 0.22, 0.90)
			btn.add_child(l_bg)

			var l_lbl := Label.new()
			l_lbl.name = "LoadoutBadgeLabel"
			l_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l_lbl.position = Vector2(2.0, 1.0)
			l_lbl.size = Vector2(badge_w, 12.0)
			l_lbl.add_theme_font_override("font", PIXEL_FONT)
			l_lbl.add_theme_font_size_override("font_size", 8)
			l_lbl.add_theme_color_override("font_color", Color.WHITE if is_active_slot else Color(0.88, 0.90, 0.92, 0.95))
			l_lbl.text = badge_text
			btn.add_child(l_lbl)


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
		var border_w := 2 if (is_selected or state == &"available" or state == &"unlocked") else 1

		var normal_style := _make_node_style(bg, border, border_w)
		var hover_style := _make_node_style(bg_hover, border.lightened(0.2), 2)
		var focus_style := _make_node_style(bg_hover, SELECTION_HIGHLIGHT_COLOR, 2)
		btn.add_theme_stylebox_override("normal", normal_style)
		btn.add_theme_stylebox_override("hover", hover_style)
		btn.add_theme_stylebox_override("pressed", hover_style)
		btn.add_theme_stylebox_override("focus", focus_style)

		var icon_rect := btn.get_node_or_null("IconRect") as TextureRect
		if icon_rect != null:
			match state:
				&"unlocked", &"available":
					icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
				_:
					icon_rect.modulate = Color(0.62, 0.60, 0.56, 0.84)

		var shroud_lbl := btn.get_node_or_null("ShroudLabel") as Label
		if shroud_lbl != null:
			shroud_lbl.add_theme_color_override("font_color", palette["text"])

		var chip_lbl := btn.get_node_or_null("StatusChipLabel") as Label
		if chip_lbl != null:
			chip_lbl.add_theme_color_override("font_color", palette["badge"])


func _get_node_palette(definition: AbilityDefinition, state: StringName) -> Dictionary:
	var accent := _get_branch_accent(definition.branch_id)
	match state:
		&"shrouded":
			return {
				"bg": Color(0.20, 0.17, 0.25, 0.98),
				"bg_hover": Color(0.27, 0.23, 0.34, 1.0),
				"border": Color(0.54, 0.45, 0.64, 0.94),
				"text": Color(0.84, 0.78, 0.92, 0.96),
				"badge": Color(0.84, 0.74, 0.96, 0.96),
			}
		&"available":
			return {
				"bg": Color(0.30, 0.24, 0.14, 0.98),
				"bg_hover": Color(0.38, 0.30, 0.17, 1.0),
				"border": Color(0.95, 0.66, 0.20, 1.0),
				"text": Color(1.0, 0.95, 0.80, 1.0),
				"badge": Color(1.0, 0.96, 0.82, 1.0),
			}
		&"unlocked":
			return {
				"bg": accent.darkened(0.58),
				"bg_hover": accent.darkened(0.44),
				"border": accent.lightened(0.22),
				"text": Color(0.98, 0.96, 0.88, 1.0),
				"badge": Color(0.98, 0.92, 0.56, 1.0),
			}
		_:
			return {
				"bg": Color(0.34, 0.31, 0.27, 0.94),
				"bg_hover": Color(0.42, 0.38, 0.33, 0.98),
				"border": Color(0.48, 0.43, 0.36, 0.88),
				"text": Color(0.76, 0.72, 0.65, 0.86),
				"badge": Color(0.72, 0.68, 0.62, 0.88),
			}


func _make_node_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(4)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _configure_focus_neighbors() -> void:
	var valid_left := _is_valid_external_target(_external_left_control)
	var valid_right := _is_valid_external_target(_external_right_control)
	var valid_top := _is_valid_external_target(_external_top_control)
	var valid_bottom := _is_valid_external_target(_external_bottom_control)
	for btn: Button in _ordered_buttons:
		if btn == null or not is_instance_valid(btn):
			continue
		var up_btn := find_next_focus_control(btn, Vector2.UP)
		var down_btn := find_next_focus_control(btn, Vector2.DOWN)
		var left_btn := find_next_focus_control(btn, Vector2.LEFT)
		var right_btn := find_next_focus_control(btn, Vector2.RIGHT)

		if up_btn != null:
			btn.focus_neighbor_top = btn.get_path_to(up_btn)
		elif valid_top:
			btn.focus_neighbor_top = btn.get_path_to(_external_top_control)
		else:
			btn.focus_neighbor_top = btn.get_path_to(btn)

		if down_btn != null:
			btn.focus_neighbor_bottom = btn.get_path_to(down_btn)
		elif valid_bottom:
			btn.focus_neighbor_bottom = btn.get_path_to(_external_bottom_control)
		else:
			btn.focus_neighbor_bottom = btn.get_path_to(btn)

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
	ensure_ability_visible(ability_id)
	_refresh_button_styles()
	queue_redraw()
	ability_selected.emit(ability_id)


func _on_node_button_pressed(ability_id: StringName) -> void:
	_selected_ability_id = ability_id
	ensure_ability_visible(ability_id)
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

	# Subtle botanical grimoire grid lines aligned to scroll offset.
	var grid_step := 28.0
	var gx := grid_step
	while gx < size.x:
		draw_line(Vector2(gx, 4.0), Vector2(gx, size.y - 4.0), FOLIO_GRID, 1.0)
		gx += grid_step
	var gy := fposmod(-_scroll_y, grid_step)
	while gy < size.y:
		if gy > 4.0 and gy < size.y - 4.0:
			draw_line(Vector2(4.0, gy), Vector2(size.x - 4.0, gy), FOLIO_GRID, 1.0)
		gy += grid_step

	# Draw realm section divider headers.
	for header: Dictionary in _section_headers:
		var hy := float(header["y"]) - _scroll_y
		if hy + SECTION_HEADER_HEIGHT < 0.0 or hy > size.y:
			continue
		var band := Rect2(Vector2(6.0, hy), Vector2(size.x - 16.0, SECTION_HEADER_HEIGHT - 2.0))
		draw_rect(band, SECTION_BAND_BG)
		draw_line(Vector2(band.position.x, band.end.y), Vector2(band.end.x, band.end.y), SECTION_BAND_LINE, 1.0)
		draw_string(
			TITLE_FONT,
			Vector2(band.position.x + 6.0, band.position.y + 13.0),
			String(header["title"]),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			11,
			header["color"]
		)

	# Draw subtle lane headers aligned cleanly above the first node of each branch row.
	for row_info: Dictionary in _row_labels:
		var ly := float(row_info["y"]) - _scroll_y
		if ly < -12.0 or ly > size.y + 12.0:
			continue
		var lx := float(row_info.get("x", 10.0))
		draw_string(
			PIXEL_FONT,
			Vector2(lx, ly),
			String(row_info["text"]),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			9,
			(row_info["color"] as Color).darkened(0.18)
		)

	# Draw prerequisite connector lines behind icon sockets.
	for conn: Dictionary in _connectors:
		_draw_connector(conn)

	# Draw selection frame around the active icon socket.
	var selected_key := String(_selected_ability_id)
	if _node_world_rects.has(selected_key):
		var world_sel: Rect2 = _node_world_rects[selected_key]
		var screen_sel := Rect2(
			Vector2(world_sel.position.x, roundf(world_sel.position.y - _scroll_y)),
			world_sel.size
		).grow(3.0)
		draw_rect(screen_sel, SELECTION_RING_COLOR, false, 2.0)

	# Draw compact parchment scrollbar thumb when scrollable.
	var max_scroll := get_max_scroll_y()
	if max_scroll > 0.0 and _content_height > 0.0:
		var track_x := size.x - SCROLLBAR_WIDTH - 4.0
		var track_top := 8.0
		var track_h := maxf(size.y - 16.0, 20.0)
		draw_rect(Rect2(Vector2(track_x, track_top), Vector2(SCROLLBAR_WIDTH, track_h)), Color(0.56, 0.46, 0.34, 0.24))
		var thumb_h := clampf(track_h * (size.y / _content_height), 24.0, track_h)
		var scroll_ratio := _scroll_y / max_scroll
		var thumb_y := track_top + (track_h - thumb_h) * scroll_ratio
		draw_rect(Rect2(Vector2(track_x, thumb_y), Vector2(SCROLLBAR_WIDTH, thumb_h)), Color(0.54, 0.38, 0.22, 0.78))


func _draw_connector(conn: Dictionary) -> void:
	var scroll_offset := Vector2(0.0, _scroll_y)
	var start: Vector2 = (conn["from_point"] as Vector2) - scroll_offset
	var finish: Vector2 = (conn["to_point"] as Vector2) - scroll_offset
	if maxf(start.y, finish.y) < -20.0 or minf(start.y, finish.y) > size.y + 20.0:
		return

	var parent_state: StringName = conn["parent_state"]
	var child_state: StringName = conn["child_state"]
	var branch_id: StringName = conn["branch_id"]
	var is_vertical := bool(conn.get("vertical", false))

	var mid_x := roundf((start.x + finish.x) * 0.5)
	var points: PackedVector2Array
	if is_vertical:
		points = PackedVector2Array([start, finish])
	else:
		points = PackedVector2Array([
			start,
			Vector2(mid_x, start.y),
			Vector2(mid_x, finish.y),
			finish,
		])

	var line_color := CONNECTOR_LOCKED
	var dashed := false
	if child_state == &"unlocked" and parent_state == &"unlocked":
		line_color = _get_branch_accent(branch_id)
	elif child_state == &"available":
		line_color = CONNECTOR_AVAILABLE
	elif child_state == &"shrouded":
		line_color = CONNECTOR_SHROUDED
		dashed = true

	if dashed:
		for seg_idx in range(points.size() - 1):
			draw_dashed_line(points[seg_idx], points[seg_idx + 1], line_color, 2.0, 4.0)
		return

	draw_polyline(points, CONNECTOR_OUTLINE, 4.0, true)
	draw_polyline(points, line_color, 2.0, true)

	if child_state == &"unlocked" or child_state == &"available":
		var jewel := Vector2(mid_x, (start.y + finish.y) * 0.5)
		draw_colored_polygon(
			PackedVector2Array([
				jewel + Vector2(0, -3.0),
				jewel + Vector2(3.0, 0),
				jewel + Vector2(0, 3.0),
				jewel + Vector2(-3.0, 0),
			]),
			line_color.lightened(0.25)
		)


static func get_realm_for_branch(branch_id: StringName) -> StringName:
	match branch_id:
		ProgressionIds.BRANCH_MANA_CORE, ProgressionIds.BRANCH_MANA_CONTROL, ProgressionIds.BRANCH_EARTH_MAGIC, ProgressionIds.BRANCH_FIRE_MAGIC:
			return &"magic"
		ProgressionIds.BRANCH_AGILITY, ProgressionIds.BRANCH_STEALTH, ProgressionIds.BRANCH_ROPE:
			return &"field"
		ProgressionIds.BRANCH_SOCIAL_TRADE:
			return &"social"
		_:
			return &"magic"


static func _get_realm_title(realm: StringName) -> String:
	match realm:
		&"magic":
			return "ARCANE & MANA"
		&"field":
			return "FIELD, AGILITY & STEALTH"
		&"social":
			return "TRADE & SOCIAL"
		_:
			return String(realm).to_upper()


static func _get_realm_accent(realm: StringName) -> Color:
	match realm:
		&"magic":
			return Color(0.16, 0.36, 0.44, 0.96)
		&"field":
			return Color(0.22, 0.42, 0.24, 0.96)
		&"social":
			return Color(0.56, 0.34, 0.14, 0.96)
		_:
			return Color(0.32, 0.28, 0.22, 0.96)


static func _get_branch_accent(branch_id: StringName) -> Color:
	match branch_id:
		ProgressionIds.BRANCH_MANA_CORE:
			return Color(0.20, 0.74, 0.76, 1.0)
		ProgressionIds.BRANCH_MANA_CONTROL:
			return Color(0.32, 0.62, 0.92, 1.0)
		ProgressionIds.BRANCH_EARTH_MAGIC:
			return Color(0.84, 0.56, 0.24, 1.0)
		ProgressionIds.BRANCH_FIRE_MAGIC:
			return Color(0.92, 0.36, 0.18, 1.0)
		ProgressionIds.BRANCH_AGILITY:
			return Color(0.34, 0.68, 0.88, 1.0)
		ProgressionIds.BRANCH_STEALTH:
			return Color(0.30, 0.68, 0.38, 1.0)
		ProgressionIds.BRANCH_ROPE:
			return Color(0.76, 0.56, 0.30, 1.0)
		ProgressionIds.BRANCH_SOCIAL_TRADE:
			return Color(0.86, 0.64, 0.20, 1.0)
		_:
			return Color(0.46, 0.64, 0.76, 1.0)


static func _get_row_lane_label(row_index: int, branch_id: StringName) -> String:
	match row_index:
		0:
			return "MANA CONTROL"
		1:
			return "MANA VESSEL (I · II · III)"
		2:
			return "EARTH SPELLS (I · II · III)"
		3:
			return "FIRE SPELLS (I · II · III)"
		4:
			return "AGILITY & GUARD"
		5:
			return "BUSHCRAFT & STEALTH"
		6:
			return "ROPE CRAFT"
		7:
			return "TRADE & PERSUASION"
		8:
			return "VILLAGE WORK & BONDS"
		_:
			return String(branch_id).replace("_", " ").to_upper()
