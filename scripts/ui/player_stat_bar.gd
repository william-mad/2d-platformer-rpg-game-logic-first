@tool
class_name PlayerStatBar extends Range

## Native, resizable PC meter. Range Value/Max Value preview directly in the
## editor; gameplay continues to own those values through PlayerHud's old API.
@export_group("Identity")
@export var title := "HEALTH":
	set(next):
		title = next
		_refresh()
@export_range(0, 2, 1) var number_decimals := 0:
	set(next):
		number_decimals = next
		_refresh()
@export var show_values := true:
	set(next):
		show_values = next
		_refresh()
@export_group("Layout")
@export_range(3.0, 12.0, 1.0) var inset := 6.0:
	set(next):
		inset = next
		update_minimum_size()
		_refresh()
@export_range(14.0, 24.0, 1.0) var track_top := 15.0:
	set(next):
		track_top = next
		update_minimum_size()
		_refresh()
@export_range(6.0, 20.0, 1.0) var track_height := 9.0:
	set(next):
		track_height = next
		update_minimum_size()
		_refresh()
@export var marker_ratios := PackedFloat32Array([0.25, 0.5, 0.75]):
	set(next):
		marker_ratios = next
		_refresh()
@export_group("Palette")
@export var panel_color := Color("222e2c"):
	set(next):
		panel_color = next
		queue_redraw()
@export var border_color := Color("887b58"):
	set(next):
		border_color = next
		queue_redraw()
@export var empty_color := Color("111c21"):
	set(next):
		empty_color = next
		queue_redraw()
@export var fill_color := Color("dc6c58"):
	set(next):
		fill_color = next
		queue_redraw()
@export var text_color := Color("f3e5bf"):
	set(next):
		text_color = next
		_refresh()
@export_group("Health Feedback")
@export var show_loss_trail := true:
	set(next):
		show_loss_trail = next
		_on_range_changed()
@export var low_value_warning_enabled := true:
	set(next):
		low_value_warning_enabled = next
		queue_redraw()
@export_range(0.0, 1.0, 0.01) var low_value_ratio := 0.25:
	set(next):
		low_value_ratio = next
		queue_redraw()
@export var low_value_color := Color("ff584f"):
	set(next):
		low_value_color = next
		queue_redraw()
@export_range(0.0, 1.5, 0.05, "suffix:s") var loss_trail_seconds := 0.45
@export_group("Mana Reserve")
## The Reserve child is an independent Range: edit its Value/Max Value too.
## Charge remains the main track; stored mana has its own thin violet rail.
@export var reserve_enabled := false:
	set(next):
		reserve_enabled = next
		update_minimum_size()
		_refresh()
@export var reserve_color := Color("ae91da"):
	set(next):
		reserve_color = next
		_refresh()

@onready var reserve: Range = $Reserve
@onready var title_label: Label = $Title
@onready var value_label: Label = $Value
@onready var reserve_label: Label = $ReserveValue
var _trail_ratio := 0.0
var _trail_tween: Tween
var _panel := _panel_style(panel_color, border_color)
var _shadow := _panel_style(Color(0.04, 0.07, 0.07, 0.45), Color.TRANSPARENT)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trail_ratio = get_fill_ratio()
	value_changed.connect(_on_value_changed)
	changed.connect(_on_range_changed)
	resized.connect(_refresh)
	reserve.value_changed.connect(func(_value: float): _refresh())
	reserve.changed.connect(_refresh)
	update_minimum_size()
	_refresh()


func _get_minimum_size() -> Vector2:
	return Vector2(220.0, track_top + track_height + inset + (6.0 if reserve_enabled else 0.0))


func get_fill_ratio() -> float:
	return _range_ratio(self)


func get_reserve_ratio() -> float:
	return _range_ratio(reserve) if is_instance_valid(reserve) else 0.0


func get_track_rect() -> Rect2:
	return Rect2(inset, track_top, maxf(0.0, size.x - inset * 2.0), track_height)


func _range_ratio(source: Range) -> float:
	var span := source.max_value - source.min_value
	return clampf((source.value - source.min_value) / span, 0.0, 1.0) if span > 0.0 else 0.0


func _on_value_changed(_next: float) -> void:
	if _trail_tween != null:
		_trail_tween.kill()
	var target := get_fill_ratio()
	if not Engine.is_editor_hint() and show_loss_trail and target < _trail_ratio and loss_trail_seconds > 0.0:
		# Show the exact new fill immediately; a quiet pale trail makes losses legible.
		_trail_tween = create_tween()
		_trail_tween.tween_method(_set_trail, _trail_ratio, target, loss_trail_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_trail_ratio = target
	_refresh()


func _set_trail(next: float) -> void:
	_trail_ratio = next
	queue_redraw()


func _on_range_changed() -> void:
	# Rebinding/upgrading a maximum is not damage. Rebase the trail even when
	# current Value did not change, so a pale stale "full" bar cannot linger.
	if _trail_tween != null:
		_trail_tween.kill()
	_trail_ratio = get_fill_ratio()
	_refresh()


func _format_number(number: float) -> String:
	return ("%.*f" % [number_decimals, number])


func _refresh() -> void:
	if not is_node_ready():
		return
	title_label.text = title
	value_label.text = "%s / %s" % [_format_number(value), _format_number(max_value)]
	value_label.visible = show_values
	reserve_label.visible = reserve_enabled and show_values
	reserve_label.text = "RES %s" % _format_number(reserve.value)
	for label: Label in [title_label, value_label, reserve_label]:
		label.add_theme_color_override("font_color", text_color)
		label.position.y = 1.0
		label.size.y = track_top - 1.0
	reserve_label.add_theme_color_override("font_color", reserve_color)
	title_label.position.x = inset + 9.0
	title_label.size.x = maxf(0.0, size.x * 0.4 - title_label.position.x)
	value_label.position.x = size.x * 0.62
	value_label.size.x = maxf(0.0, size.x - inset - value_label.position.x)
	reserve_label.position.x = size.x * 0.4
	reserve_label.size.x = size.x * 0.21
	tooltip_text = "%s: %s / %s" % [title, _format_number(value), _format_number(max_value)]
	if reserve_enabled:
		tooltip_text += " charged; reserve: %s / %s" % [_format_number(reserve.value), _format_number(reserve.max_value)]
	queue_redraw()


func _draw() -> void:
	# Small chamfered corners and one-pixel bevels fit the PC's pixel art without
	# a baked frame image. Every dimension is derived from the Control's size.
	var bounds := Rect2(Vector2.ZERO, size)
	_panel.bg_color = panel_color
	_panel.border_color = border_color
	draw_style_box(_shadow, Rect2(Vector2(0, 2), size))
	draw_style_box(_panel, bounds)
	var track := get_track_rect()
	draw_rect(track.grow(1.0), Color("0c1519"))
	draw_rect(track, empty_color)
	var amount := get_fill_ratio()
	var active_color := low_value_color if low_value_warning_enabled and amount <= low_value_ratio else fill_color
	if show_loss_trail and not Engine.is_editor_hint() and _trail_ratio > amount:
		draw_rect(Rect2(track.position, Vector2(track.size.x * _trail_ratio, track.size.y)), Color("d0ad76"))
	_draw_fill(track, amount, active_color)
	for marker: float in marker_ratios:
		if marker <= 0.0 or marker >= 1.0:
			continue
		var x := floorf(track.position.x + track.size.x * marker)
		draw_rect(Rect2(x, track.position.y, 1, track.size.y), Color(0.04, 0.08, 0.09, 0.55))
		draw_rect(Rect2(x, track.position.y, 1, 2), text_color.darkened(0.25))
	# Tiny diamond is a separate accent, not an imported icon/sprite resize.
	var center := Vector2(inset + 2.0, 8.0)
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -3), center + Vector2(3, 0), center + Vector2(0, 3), center + Vector2(-3, 0)]), active_color)
	if reserve_enabled:
		var rail := Rect2(inset, track.end.y + 3.0, track.size.x, 3.0)
		draw_rect(rail, empty_color)
		_draw_fill(rail, get_reserve_ratio(), reserve_color)


func _draw_fill(track: Rect2, amount: float, color: Color) -> void:
	var width := floorf(track.size.x * amount)
	if width < 1.0:
		return
	draw_rect(Rect2(track.position, Vector2(width, track.size.y)), color)
	draw_rect(Rect2(track.position, Vector2(width, 1)), color.lightened(0.3))
	draw_rect(Rect2(track.position + Vector2(0, track.size.y - 1), Vector2(width, 1)), color.darkened(0.3))
	if amount < 1.0:
		draw_rect(Rect2(track.position + Vector2(width - 1, 0), Vector2(1, track.size.y)), color.lightened(0.45))


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.corner_detail = 1
	style.anti_aliasing = false
	return style
