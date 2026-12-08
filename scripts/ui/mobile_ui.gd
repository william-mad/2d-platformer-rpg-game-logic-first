extends RefCounted

const BASE_THEME: Theme = preload("res://ui/themes/sunlit_village_theme.tres")
const BODY_FONT_SIZE := 18
const SECONDARY_FONT_SIZE := 16
const BUTTON_FONT_SIZE := 18
const TOUCH_TARGET := 48.0
const EDGE_MARGIN := 12.0
const COMPACT_WIDTH := 960.0

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		# Only UI roots opt into this copy; the world and desktop theme keep their scale.
		_theme = BASE_THEME.duplicate() as Theme
		_theme.default_font_size = BODY_FONT_SIZE
		_theme.set_font_size("font_size", "Button", BUTTON_FONT_SIZE)
		_theme.set_font_size("font_size", "MutedLabel", SECONDARY_FONT_SIZE)
		_theme.set_font_size("font_size", "SectionTitle", 20)
		_theme.set_font_size("font_size", "DirectionLabel", 20)
		for type_name in ["HScrollBar", "VScrollBar"]:
			if not _theme.has_stylebox("scroll", type_name):
				continue
			var track := _theme.get_stylebox("scroll", type_name).duplicate() as StyleBox
			if track == null:
				continue
			track.content_margin_left = 8.0
			track.content_margin_right = 8.0
			track.content_margin_top = 8.0
			track.content_margin_bottom = 8.0
			_theme.set_stylebox("scroll", type_name, track)
	return _theme


static func apply_theme(root: Control) -> void:
	root.theme = get_theme()
	style_controls(root)


static func style_controls(node: Node) -> void:
	var control := node as Control
	if control is ScrollContainer:
		configure_touch_scroll(control as ScrollContainer)
	if control is Button:
		control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, TOUCH_TARGET)
		if control.has_theme_font_size_override("font_size"):
			control.add_theme_font_size_override("font_size",
				maxi(BUTTON_FONT_SIZE, control.get_theme_font_size("font_size")))
	elif control is Slider or control is LineEdit:
		control.custom_minimum_size.y = maxf(control.custom_minimum_size.y, TOUCH_TARGET)
	elif control is Label and control.has_theme_font_size_override("font_size"):
		control.add_theme_font_size_override("font_size",
			maxi(SECONDARY_FONT_SIZE, control.get_theme_font_size("font_size")))
	for child in node.get_children():
		style_controls(child)


static func configure_touch_scroll(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	scroll.scroll_deadzone = 16
	_set_scroll_children_pass(scroll)


static func _set_scroll_children_pass(node: Node) -> void:
	for child in node.get_children():
		if child is ScrollBar or child is Slider:
			continue
		var control := child as Control
		if control != null and control.mouse_filter == Control.MOUSE_FILTER_STOP:
			control.mouse_filter = Control.MOUSE_FILTER_PASS
		_set_scroll_children_pass(child)


static func get_safe_rect(viewport: Viewport, margin: float = EDGE_MARGIN) -> Rect2:
	var display_rect := Rect2()
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		display_rect = Rect2(DisplayServer.get_display_safe_area())
	return safe_rect_from_display(viewport.get_visible_rect(), display_rect,
		viewport.get_screen_transform(), margin)


static func safe_rect_from_display(
	viewport_rect: Rect2, display_rect: Rect2, screen_transform: Transform2D,
	margin: float = EDGE_MARGIN
) -> Rect2:
	var safe := viewport_rect
	if display_rect.has_area():
		var mapped := screen_transform.affine_inverse() * display_rect
		var intersection := viewport_rect.intersection(mapped)
		if intersection.has_area():
			safe = intersection
	var inset := minf(margin, minf(safe.size.x, safe.size.y) * 0.1)
	return safe.grow(-inset)


static func set_bounds(control: Control, viewport_rect: Rect2) -> void:
	var local_rect := viewport_rect
	var parent := control.get_parent_control()
	if parent != null:
		local_rect = parent.get_global_transform_with_canvas().affine_inverse() * viewport_rect
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.position = local_rect.position
	control.size = local_rect.size


static func wrap_in_scroll(content: Control, scroll_name: String) -> ScrollContainer:
	var parent := content.get_parent()
	var index := content.get_index()
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.scroll_deadzone = 16
	parent.add_child(scroll)
	parent.move_child(scroll, index)
	content.reparent(scroll, false)
	content.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_FILL
	configure_touch_scroll(scroll)
	return scroll
