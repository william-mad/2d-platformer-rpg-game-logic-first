class_name UnifiedTotemTheme
extends RefCounted

## Shared visual theme and reusable widget helpers for the Unified Save/Dev Shrine.
## Derived from Sunlit Village Theme and sized cleanly for the 754x496 viewport.

const BASE_THEME := preload("res://ui/themes/sunlit_village_theme.tres")

const COLOR_INK := Color(0.14902, 0.192157, 0.180392, 1.0)
const COLOR_INK_MUTED := Color(0.352941, 0.396078, 0.368627, 1.0)
const COLOR_CREAM := Color(1.0, 0.945098, 0.823529, 1.0)
const COLOR_PARCHMENT := Color(0.917647, 0.85098, 0.678431, 0.99)
const COLOR_CARD_BG := Color(0.875, 0.812, 0.642, 0.94)
const COLOR_BORDER := Color(0.501961, 0.4, 0.278431, 0.92)
const COLOR_TERRACOTTA := Color(0.721569, 0.368627, 0.262745, 1.0)
const COLOR_SAGE := Color(0.305, 0.495, 0.345, 1.0)
const COLOR_ARCANE := Color(0.215, 0.445, 0.565, 1.0)
const COLOR_GOLD := Color(0.695, 0.485, 0.175, 1.0)
const COLOR_DANGER := Color(0.685, 0.265, 0.235, 1.0)


static func build_theme() -> Theme:
	var compact := BASE_THEME.duplicate(false) as Theme
	if compact == null:
		return BASE_THEME

	compact.default_font_size = 12
	compact.set_font_size("font_size", "Label", 12)
	compact.set_font_size("font_size", "Button", 12)
	compact.set_font_size("font_size", "OptionButton", 12)
	compact.set_font_size("font_size", "CheckButton", 12)
	compact.set_font_size("font_size", "CheckBox", 12)
	compact.set_font_size("font_size", "LineEdit", 12)
	compact.set_font_size("font_size", "PopupMenu", 12)
	compact.set_constant("v_separation", "PopupMenu", 3)

	for style_name: String in ["normal", "hover", "pressed", "disabled"]:
		var src := BASE_THEME.get_stylebox(style_name, "Button")
		if src is StyleBoxFlat:
			var dup := (src as StyleBoxFlat).duplicate() as StyleBoxFlat
			dup.content_margin_left = 7.0
			dup.content_margin_right = 7.0
			dup.content_margin_top = 3.0
			dup.content_margin_bottom = 3.0
			compact.set_stylebox(style_name, "Button", dup)
			compact.set_stylebox(style_name, "OptionButton", dup)

	var popup_hover := BASE_THEME.get_stylebox("hover", "PopupMenu")
	if popup_hover is StyleBoxFlat:
		var dup_hover := (popup_hover as StyleBoxFlat).duplicate() as StyleBoxFlat
		dup_hover.content_margin_left = 8.0
		dup_hover.content_margin_right = 8.0
		dup_hover.content_margin_top = 3.0
		dup_hover.content_margin_bottom = 3.0
		compact.set_stylebox("hover", "PopupMenu", dup_hover)

	for style_name: String in ["normal", "focus"]:
		var src := BASE_THEME.get_stylebox(style_name, "LineEdit")
		if src is StyleBoxFlat:
			var dup := (src as StyleBoxFlat).duplicate() as StyleBoxFlat
			dup.content_margin_left = 6.0
			dup.content_margin_right = 6.0
			dup.content_margin_top = 2.0
			dup.content_margin_bottom = 2.0
			compact.set_stylebox(style_name, "LineEdit", dup)

	return compact


static func make_scroll_page(page_name: String) -> Dictionary:
	var scroll := ScrollContainer.new()
	scroll.name = page_name
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true

	var content := VBoxContainer.new()
	content.name = page_name + "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)

	return {"scroll": scroll, "content": content}


static func make_section_card(title_text: String, accent: Color = COLOR_SAGE) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_CARD_BG
	style.border_color = COLOR_BORDER
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 6.0
	# Tint left bar via separate header underline + subtle border warmth
	style.border_color = accent.lerp(COLOR_BORDER, 0.35)
	panel.add_theme_stylebox_override("panel", style)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 5)
	panel.add_child(body)

	var header := Label.new()
	header.text = title_text.to_upper()
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", accent.darkened(0.18))
	body.add_child(header)

	return {"panel": panel, "body": body, "header": header}


static func make_tab_button(label_text: String, tab_id: StringName) -> Button:
	var btn := Button.new()
	btn.name = "Tab_%s" % String(tab_id)
	btn.text = label_text
	btn.toggle_mode = true
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 26.0)
	btn.add_theme_font_size_override("font_size", 11)
	apply_button_accent(btn, &"tab")
	return btn


static func make_action_button(
	label_text: String,
	accent: StringName = &"default",
	min_size: Vector2 = Vector2(0.0, 25.0)
) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.custom_minimum_size = min_size
	apply_button_accent(btn, accent)
	return btn


static func apply_button_accent(btn: Button, accent: StringName) -> void:
	if btn == null:
		return
	match accent:
		&"primary":
			_apply_flat_button_palette(btn, COLOR_TERRACOTTA, COLOR_TERRACOTTA.lightened(0.12), COLOR_TERRACOTTA.darkened(0.12), COLOR_CREAM)
		&"success":
			_apply_flat_button_palette(btn, COLOR_SAGE, COLOR_SAGE.lightened(0.12), COLOR_SAGE.darkened(0.12), COLOR_CREAM)
		&"arcane":
			_apply_flat_button_palette(btn, COLOR_ARCANE, COLOR_ARCANE.lightened(0.12), COLOR_ARCANE.darkened(0.12), COLOR_CREAM)
		&"gold":
			_apply_flat_button_palette(btn, COLOR_GOLD, COLOR_GOLD.lightened(0.12), COLOR_GOLD.darkened(0.12), COLOR_CREAM)
		&"danger":
			_apply_flat_button_palette(btn, COLOR_DANGER, COLOR_DANGER.lightened(0.12), COLOR_DANGER.darkened(0.12), COLOR_CREAM)
		&"tab":
			var normal := _make_btn_box(Color(0.825, 0.755, 0.585, 0.92), COLOR_BORDER, 1)
			var hover := _make_btn_box(Color(0.772, 0.415, 0.290, 0.90), COLOR_TERRACOTTA, 2)
			var pressed := _make_btn_box(COLOR_TERRACOTTA, Color(0.32, 0.16, 0.10, 1.0), 2)
			btn.add_theme_stylebox_override("normal", normal)
			btn.add_theme_stylebox_override("hover", hover)
			btn.add_theme_stylebox_override("pressed", pressed)
			btn.add_theme_stylebox_override("hover_pressed", pressed)
			btn.add_theme_color_override("font_color", COLOR_INK)
			btn.add_theme_color_override("font_hover_color", COLOR_CREAM)
			btn.add_theme_color_override("font_pressed_color", COLOR_CREAM)
			btn.add_theme_color_override("font_hover_pressed_color", COLOR_CREAM)
		&"toggle_on":
			_apply_flat_button_palette(btn, COLOR_SAGE, COLOR_SAGE.lightened(0.1), COLOR_SAGE.darkened(0.1), COLOR_CREAM)
		_:
			btn.remove_theme_stylebox_override("normal")
			btn.remove_theme_stylebox_override("hover")
			btn.remove_theme_stylebox_override("pressed")
			btn.remove_theme_stylebox_override("hover_pressed")
			btn.remove_theme_color_override("font_color")
			btn.remove_theme_color_override("font_hover_color")
			btn.remove_theme_color_override("font_pressed_color")
			btn.remove_theme_color_override("font_hover_pressed_color")


static func make_toast_style(kind: StringName = &"neutral") -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(4)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	match kind:
		&"success":
			style.bg_color = Color(0.81, 0.87, 0.74, 0.96)
			style.border_color = COLOR_SAGE
		&"error":
			style.bg_color = Color(0.92, 0.78, 0.74, 0.96)
			style.border_color = COLOR_DANGER
		_:
			style.bg_color = Color(0.85, 0.78, 0.61, 0.92)
			style.border_color = COLOR_BORDER
	return style


static func make_pill_badge(text_value: String, bg: Color, text_color: Color = COLOR_CREAM) -> PanelContainer:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(3)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", style)

	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", text_color)
	pill.add_child(lbl)
	return pill


static func _apply_flat_button_palette(
	btn: Button,
	normal_bg: Color,
	hover_bg: Color,
	pressed_bg: Color,
	font_col: Color
) -> void:
	var border_col := normal_bg.darkened(0.32)
	btn.add_theme_stylebox_override("normal", _make_btn_box(normal_bg, border_col, 1))
	btn.add_theme_stylebox_override("hover", _make_btn_box(hover_bg, border_col, 2))
	btn.add_theme_stylebox_override("pressed", _make_btn_box(pressed_bg, border_col, 2))
	btn.add_theme_stylebox_override("hover_pressed", _make_btn_box(pressed_bg, border_col, 2))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_hover_pressed_color", font_col)


static func _make_btn_box(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(4)
	box.content_margin_left = 7.0
	box.content_margin_right = 7.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	return box
