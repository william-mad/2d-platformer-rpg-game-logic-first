@tool
class_name PlayerStatBar extends Range

## Native, resizable PC meter. Range Value/Max Value preview directly in the
## editor; gameplay continues to own those values through PlayerHud's old API.
@export_group("Identity")
@export var title := "HEALTH":
	set(next):
		title = next
		_refresh()
@export var show_title := true:
	set(next):
		show_title = next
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
@export var ambient_reserve_color := Color("255a9a"):
	set(next):
		ambient_reserve_color = next
		queue_redraw()
@export_group("Reserved Clone Mana")
@export var reserved_clone_amount: float = 0.0:
	set(next):
		reserved_clone_amount = maxf(next, 0.0)
		_refresh()
@export var reserved_clone_slots: int = 0:
	set(next):
		reserved_clone_slots = maxi(next, 0)
		_refresh()
@export var reserved_clone_total_max: float = 0.0:
	set(next):
		reserved_clone_total_max = maxf(next, 0.0)
		_refresh()
@export var reserved_clone_color := Color(0.14, 0.46, 0.60, 0.84):
	set(next):
		reserved_clone_color = next
		queue_redraw()
@export var reserved_clone_hatch_color := Color(0.48, 0.92, 1.0, 0.56):
	set(next):
		reserved_clone_hatch_color = next
		queue_redraw()
@export var reserved_clone_border_color := Color(0.56, 0.96, 1.0, 0.96):
	set(next):
		reserved_clone_border_color = next
		queue_redraw()
@export_group("Locked State")
@export var locked := false:
	set(next):
		if locked == next:
			return
		locked = next
		_refresh()
@export_range(0.0, 1.0, 0.01) var unlocked_ratio := 1.0:
	set(next):
		var clamped := clampf(next, 0.0, 1.0)
		if is_equal_approx(unlocked_ratio, clamped) and is_equal_approx(_display_unlocked_ratio, clamped):
			return
		unlocked_ratio = clamped
		_display_unlocked_ratio = clamped
		_refresh()
@export var locked_status_text := "SEALED":
	set(next):
		locked_status_text = next
		_refresh()
@export var locked_panel_color := Color("191f21"):
	set(next):
		locked_panel_color = next
		queue_redraw()
@export var locked_border_color := Color("555d5b"):
	set(next):
		locked_border_color = next
		queue_redraw()
@export var locked_track_color := Color("0e1417"):
	set(next):
		locked_track_color = next
		queue_redraw()
@export var locked_hatch_color := Color("283338"):
	set(next):
		locked_hatch_color = next
		queue_redraw()
@export var locked_text_color := Color("8d9793"):
	set(next):
		locked_text_color = next
		_refresh()
@export var lock_barrier_color := Color("a58d64"):
	set(next):
		lock_barrier_color = next
		queue_redraw()
@export_group("Frame Texture")
@export var frame_texture: Texture2D:
	set(next):
		frame_texture = next
		update_minimum_size()
		_refresh()
@export var frame_region := Rect2(21.0, 34.0, 128.0, 29.0):
	set(next):
		frame_region = next
		update_minimum_size()
		_refresh()
@export var frame_slice_left := 55.0:
	set(next):
		frame_slice_left = next
		queue_redraw()
@export var frame_slice_right := 47.0:
	set(next):
		frame_slice_right = next
		queue_redraw()
@export var frame_track_margins := Vector4(16.0, 10.0, 11.0, 11.0):
	set(next):
		frame_track_margins = next
		_refresh()

@onready var reserve: Range = $Reserve
@onready var title_label: Label = $Title
@onready var value_label: Label = $Value
@onready var reserve_label: Label = $ReserveValue
var _trail_ratio := 0.0
var _trail_tween: Tween
var _unseal_flash_alpha := 0.0
var _unseal_tween: Tween
var _display_unlocked_ratio := 1.0
var _unlock_expand_tween: Tween
var _panel := _panel_style(panel_color, border_color)
var _shadow := _panel_style(Color(0.04, 0.07, 0.07, 0.45), Color.TRANSPARENT)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_trail_ratio = get_fill_ratio()
	value_changed.connect(_on_value_changed)
	changed.connect(_on_range_changed)
	resized.connect(_refresh)
	reserve.value_changed.connect(func(_value: float): _refresh())
	reserve.changed.connect(_refresh)
	update_minimum_size()
	_refresh()


func _get_minimum_size() -> Vector2:
	if frame_texture != null:
		var frame_h := maxf(frame_region.size.y, 24.0)
		return Vector2(220.0, frame_h + (7.0 if reserve_enabled else 1.0))
	return Vector2(220.0, track_top + track_height + inset + (6.0 if reserve_enabled else 0.0))


func get_fill_ratio() -> float:
	if is_fully_locked():
		return 0.0
	return _range_ratio(self)


func get_reserve_ratio() -> float:
	if is_fully_locked():
		return 0.0
	return _range_ratio(reserve) if is_instance_valid(reserve) else 0.0


func is_fully_locked() -> bool:
	return locked or unlocked_ratio <= 0.001


func has_locked_portion() -> bool:
	return locked or unlocked_ratio < 0.999


func set_reserved_clone_mana(amount: float, slots: int, total_unreserved_max: float = 0.0) -> void:
	reserved_clone_amount = maxf(amount, 0.0)
	reserved_clone_slots = maxi(slots, 0)
	reserved_clone_total_max = maxf(total_unreserved_max, 0.0)
	_refresh()


func get_reserved_clone_slots() -> int:
	return reserved_clone_slots if reserved_clone_amount > 0.01 else 0


func get_reserved_clone_amount() -> float:
	return reserved_clone_amount


func get_reserved_clone_ratio() -> float:
	if is_fully_locked() or reserved_clone_amount <= 0.01:
		return 0.0
	var reserve_max := reserve.max_value if is_instance_valid(reserve) else max_value
	var denom := maxf(reserved_clone_total_max, reserve_max + reserved_clone_amount)
	if denom <= 0.0:
		denom = maxf(max_value, 1.0)
	return clampf(reserved_clone_amount / denom, 0.0, 0.92)


func get_reserved_clone_track_rect() -> Rect2:
	var clone_ratio := get_reserved_clone_ratio()
	if clone_ratio <= 0.001:
		return Rect2()
	var open_rect := get_unlocked_track_rect()
	var w := floorf(open_rect.size.x * clone_ratio)
	if w < 1.0:
		return Rect2()
	return Rect2(Vector2(open_rect.end.x - w, open_rect.position.y), Vector2(w, open_rect.size.y))


func set_unlocked_ratio(next_ratio: float, animate_expansion: bool = false) -> void:
	var target := clampf(next_ratio, 0.0, 1.0)
	if is_equal_approx(unlocked_ratio, target):
		if not animate_expansion and (_unlock_expand_tween == null or not _unlock_expand_tween.is_running()):
			_display_unlocked_ratio = target
		return
	var previous := _display_unlocked_ratio
	unlocked_ratio = target
	if _unlock_expand_tween != null:
		_unlock_expand_tween.kill()
		_unlock_expand_tween = null
	if animate_expansion and target > previous + 0.005 and is_inside_tree() and not Engine.is_editor_hint():
		_display_unlocked_ratio = previous
		_unlock_expand_tween = create_tween()
		_unlock_expand_tween.tween_method(_set_display_unlocked_ratio, previous, target, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		play_unseal_flash()
	else:
		_display_unlocked_ratio = target
	_refresh()


func _set_display_unlocked_ratio(next_ratio: float) -> void:
	_display_unlocked_ratio = clampf(next_ratio, 0.0, 1.0)
	queue_redraw()


func get_unlocked_track_rect() -> Rect2:
	var track := get_track_rect()
	var open_ratio := 0.0 if locked else clampf(unlocked_ratio, 0.0, 1.0)
	return Rect2(track.position, Vector2(floorf(track.size.x * open_ratio), track.size.y))


func get_locked_track_rect() -> Rect2:
	var track := get_track_rect()
	var open_rect := get_unlocked_track_rect()
	var locked_x := open_rect.end.x
	return Rect2(Vector2(locked_x, track.position.y), Vector2(maxf(0.0, track.end.x - locked_x), track.size.y))


func play_unseal_flash() -> void:
	if _unseal_tween != null:
		_unseal_tween.kill()
	_unseal_flash_alpha = 1.0
	queue_redraw()
	if not is_inside_tree() or Engine.is_editor_hint():
		return
	_unseal_tween = create_tween()
	_unseal_tween.tween_method(_set_unseal_flash, 1.0, 0.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_unseal_flash(alpha: float) -> void:
	_unseal_flash_alpha = clampf(alpha, 0.0, 1.0)
	queue_redraw()


func get_track_rect() -> Rect2:
	return Rect2(inset, track_top, maxf(0.0, size.x - inset * 2.0), track_height)


func _get_visual_track_rect() -> Rect2:
	if frame_texture == null:
		return get_track_rect()
	var frame_h := maxf(frame_region.size.y, 24.0)
	var left := frame_track_margins.x
	var top := frame_track_margins.y
	var right := frame_track_margins.z
	var bottom := frame_track_margins.w
	return Rect2(left, top, maxf(0.0, size.x - left - right), maxf(4.0, frame_h - top - bottom))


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
	var fully_locked := is_fully_locked()
	title_label.text = title
	title_label.visible = show_title and not title.is_empty()
	if fully_locked:
		value_label.text = locked_status_text
		value_label.visible = show_values
		reserve_label.visible = false
	else:
		value_label.text = "%s / %s" % [_format_number(value), _format_number(max_value)]
		value_label.visible = show_values
		reserve_label.visible = reserve_enabled and show_values
		reserve_label.text = "RES %s" % _format_number(reserve.value)
	var label_color := locked_text_color if fully_locked else text_color
	var textured := frame_texture != null
	var visual_track := _get_visual_track_rect()
	for label: Label in [title_label, value_label, reserve_label]:
		label.add_theme_color_override("font_color", label_color)
		if textured:
			label.add_theme_font_size_override("font_size", 10)
			label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.08, 0.96))
			label.add_theme_constant_override("outline_size", 3)
			label.position.y = floorf(visual_track.get_center().y - 7.0)
			label.size.y = 14.0
		else:
			label.remove_theme_font_size_override("font_size")
			label.remove_theme_color_override("font_outline_color")
			label.remove_theme_constant_override("outline_size")
			label.position.y = 1.0
			label.size.y = track_top - 1.0
	if not fully_locked:
		reserve_label.add_theme_color_override("font_color", reserve_color.lightened(0.18) if textured else reserve_color)
	if textured:
		var text_left := visual_track.position.x + (13.0 if fully_locked else 5.0)
		var text_right := visual_track.end.x - 4.0
		var usable_w := maxf(0.0, text_right - text_left)
		title_label.position.x = text_left
		title_label.size.x = usable_w * 0.36
		if show_title:
			reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			reserve_label.position.x = text_left + usable_w * 0.36
			reserve_label.size.x = usable_w * 0.28
			value_label.position.x = text_left + usable_w * 0.62
			value_label.size.x = maxf(0.0, text_right - value_label.position.x)
		else:
			reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			reserve_label.position.x = text_left
			reserve_label.size.x = usable_w * 0.45
			value_label.position.x = text_left + usable_w * 0.45
			value_label.size.x = maxf(0.0, text_right - value_label.position.x)
	else:
		reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_label.position.x = inset + 9.0
		title_label.size.x = maxf(0.0, size.x * 0.4 - title_label.position.x)
		value_label.position.x = size.x * 0.62
		value_label.size.x = maxf(0.0, size.x - inset - value_label.position.x)
		reserve_label.position.x = size.x * 0.4
		reserve_label.size.x = size.x * 0.21
	if fully_locked:
		tooltip_text = "%s: %s (0 mana) — Attend Magic Class to awaken mana." % [title, locked_status_text]
	else:
		tooltip_text = "%s: %s / %s" % [title, _format_number(value), _format_number(max_value)]
		if reserve_enabled:
			tooltip_text += " charged; reserve: %s / %s" % [_format_number(reserve.value), _format_number(reserve.max_value)]
			if reserved_clone_amount > 0.01:
				var slot_word := "slot" if reserved_clone_slots == 1 else "slots"
				tooltip_text += " (Mana Clone reserving %s MP / %d %s)" % [_format_number(reserved_clone_amount), reserved_clone_slots, slot_word]
		if has_locked_portion():
			tooltip_text += " (bar unlocked to %d%% — unlock higher spells in Abilities to expand)" % roundi(unlocked_ratio * 100.0)
	queue_redraw()


func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	var fully_locked := is_fully_locked()
	var effective_unlocked := 0.0 if locked else clampf(_display_unlocked_ratio, 0.0, 1.0)
	var textured := frame_texture != null
	var track := _get_visual_track_rect()
	var frame_h := maxf(frame_region.size.y, 24.0) if textured else size.y
	var rail := Rect2(
		track.position.x if textured else inset,
		(frame_h + 1.0) if textured else (track.end.y + 3.0),
		track.size.x,
		4.0 if textured else 3.0
	)

	if textured:
		var frame_tint := Color(0.62, 0.66, 0.70, 1.0) if fully_locked else Color.WHITE
		_draw_frame_three_slice(frame_h, frame_tint)
		draw_rect(track, locked_track_color if fully_locked else empty_color)
	else:
		# Small chamfered corners and one-pixel bevels fit the PC's pixel art without
		# a baked frame image. Every dimension is derived from the Control's size.
		_panel.bg_color = locked_panel_color if fully_locked else panel_color
		_panel.border_color = locked_border_color if fully_locked else border_color
		draw_style_box(_shadow, Rect2(Vector2(0, 2), size))
		draw_style_box(_panel, bounds)
		draw_rect(track.grow(1.0), Color("0c1519"))
		draw_rect(track, locked_track_color if fully_locked else empty_color)

	var open_width := floorf(track.size.x * effective_unlocked)
	var open_track := Rect2(track.position, Vector2(open_width, track.size.y))
	var locked_track := Rect2(
		Vector2(track.position.x + open_width, track.position.y),
		Vector2(maxf(0.0, track.size.x - open_width), track.size.y)
	)

	if fully_locked or open_width < 1.0:
		_draw_locked_track(track)
		var lock_pos := Vector2(track.position.x + 6.0, floorf(track.get_center().y)) if textured else Vector2(inset + 2.0, 8.0)
		_draw_lock_icon(lock_pos, locked_text_color)
		if reserve_enabled:
			if textured:
				draw_rect(rail.grow(1.0), Color(0.06, 0.08, 0.10, 0.9))
			draw_rect(rail, locked_track_color)
			if not textured:
				_draw_locked_padlock_badge(Rect2(track.position, Vector2(track.size.x, rail.end.y - track.position.y)))
			else:
				_draw_locked_padlock_badge(track)
		else:
			_draw_locked_padlock_badge(track)
		return

	var amount := get_fill_ratio()
	var active_color := low_value_color if low_value_warning_enabled and amount <= low_value_ratio else fill_color
	if show_loss_trail and not Engine.is_editor_hint() and _trail_ratio > amount:
		var trail_w := minf(floorf(track.size.x * _trail_ratio), open_width)
		if trail_w >= 1.0:
			draw_rect(Rect2(track.position, Vector2(trail_w, track.size.y)), Color("f0c47a"))

	# When reserve_enabled (ManaBar), render the player's available stored mana pool
	# right inside the unlocked portion so current mana is immediately legible at a glance.
	var clone_res_ratio := get_reserved_clone_ratio() if reserve_enabled else 0.0
	var clone_res_w := floorf(open_width * clone_res_ratio) if clone_res_ratio > 0.001 else 0.0
	var usable_open_width := maxf(0.0, open_width - clone_res_w)
	var usable_open_track := Rect2(open_track.position, Vector2(usable_open_width, open_track.size.y))

	if reserve_enabled:
		var reserve_ratio := get_reserve_ratio()
		_draw_fill(usable_open_track, reserve_ratio, ambient_reserve_color)

	# Draw active fill (HP or live Z-charge), clamped cleanly to the usable unlocked boundary.
	var charge_width := minf(floorf(track.size.x * amount), open_width)
	if charge_width >= 1.0:
		var charge_ratio_in_open := clampf(charge_width / maxf(open_width, 1.0), 0.0, 1.0)
		_draw_fill(open_track, charge_ratio_in_open, active_color)

	# Overlay arcane-tinted reserved clone mana segments on the right side of the open track.
	if reserve_enabled and clone_res_w >= 2.0:
		var clone_track := Rect2(Vector2(open_track.end.x - clone_res_w, open_track.position.y), Vector2(clone_res_w, open_track.size.y))
		_draw_reserved_clone_track(clone_track, reserved_clone_slots)

	for marker: float in marker_ratios:
		if marker <= 0.0 or marker >= 1.0:
			continue
		var x := floorf(track.position.x + track.size.x * marker)
		if x >= open_track.end.x - 1.0:
			continue
		draw_rect(Rect2(x, track.position.y, 1, track.size.y), Color(0.04, 0.08, 0.09, 0.55))
		draw_rect(Rect2(x, track.position.y, 1, 2), text_color.darkened(0.25))

	if not textured:
		# Tiny diamond accent on the left header once awakened.
		var center := Vector2(inset + 2.0, 8.0)
		draw_colored_polygon(PackedVector2Array([center + Vector2(0, -3), center + Vector2(3, 0), center + Vector2(0, 3), center + Vector2(-3, 0)]), active_color)

	if reserve_enabled:
		if textured:
			draw_rect(rail.grow(1.0), Color(0.08, 0.10, 0.12, 0.94))
			draw_rect(Rect2(rail.position.x - 1.0, rail.position.y - 1.0, rail.size.x + 2.0, 1.0), Color(0.55, 0.44, 0.24, 0.75))
		draw_rect(rail, empty_color)
		var open_rail := Rect2(rail.position, Vector2(open_width, rail.size.y))
		if clone_res_w >= 2.0:
			var usable_rail := Rect2(open_rail.position, Vector2(usable_open_width, open_rail.size.y))
			_draw_fill(usable_rail, get_reserve_ratio(), reserve_color)
			var clone_rail := Rect2(Vector2(open_rail.end.x - clone_res_w, open_rail.position.y), Vector2(clone_res_w, open_rail.size.y))
			draw_rect(clone_rail, reserved_clone_color.lightened(0.18))
			draw_rect(Rect2(clone_rail.position, Vector2(clone_rail.size.x, 1.0)), reserved_clone_border_color)
			draw_rect(Rect2(clone_rail.position.x, clone_rail.position.y, 1.0, clone_rail.size.y), reserved_clone_border_color)
			if reserved_clone_slots >= 2:
				var mid_x := floorf(clone_rail.position.x + clone_rail.size.x * 0.5)
				draw_rect(Rect2(mid_x, clone_rail.position.y, 1.0, clone_rail.size.y), Color(0.06, 0.14, 0.20, 0.85))
		else:
			_draw_fill(open_rail, get_reserve_ratio(), reserve_color)
		if locked_track.size.x >= 1.0:
			var locked_rail := Rect2(Vector2(open_rail.end.x, rail.position.y), Vector2(maxf(0.0, rail.end.x - open_rail.end.x), rail.size.y))
			draw_rect(locked_rail, locked_track_color)

	# Draw the locked remainder to the right of the unlocked expansion boundary with a padlock emblem.
	if locked_track.size.x >= 1.0:
		draw_rect(locked_track, locked_track_color)
		_draw_locked_track(locked_track)
		var barrier_h := track.size.y if textured else ((rail.end.y - track.position.y) if reserve_enabled else track.size.y)
		draw_rect(Rect2(open_track.end.x - 1.0, track.position.y - 1.0, 2.0, barrier_h + 2.0), lock_barrier_color)
		draw_rect(Rect2(open_track.end.x - 1.0, track.position.y - 1.0, 1.0, barrier_h + 2.0), lock_barrier_color.lightened(0.25))
		var badge_region := locked_track if textured else Rect2(
			locked_track.position,
			Vector2(locked_track.size.x, (rail.end.y - track.position.y) if reserve_enabled else locked_track.size.y)
		)
		_draw_locked_padlock_badge(badge_region)

	if _unseal_flash_alpha > 0.01:
		var flash_color := Color(0.42, 0.96, 0.88, _unseal_flash_alpha * 0.55)
		draw_rect(open_track, flash_color)
		var flash_outline := open_track.grow(1.0) if textured else bounds.grow(-1.0)
		draw_rect(flash_outline, Color(0.95, 0.88, 0.56, _unseal_flash_alpha * 0.85), false, 1.0 if textured else 2.0)


func _draw_frame_three_slice(frame_h: float, modulate_color: Color) -> void:
	var src := frame_region
	var left_w := minf(frame_slice_left, floorf(size.x * 0.5))
	var right_w := minf(frame_slice_right, maxf(0.0, size.x - left_w))
	var mid_dest_w := maxf(0.0, size.x - left_w - right_w)
	var mid_src_w := maxf(1.0, src.size.x - frame_slice_left - frame_slice_right)

	if left_w > 0.0:
		var src_left := Rect2(src.position, Vector2(left_w, src.size.y))
		draw_texture_rect_region(frame_texture, Rect2(0.0, 0.0, left_w, frame_h), src_left, modulate_color)

	if mid_dest_w > 0.0:
		var cursor := left_w
		var end_x := left_w + mid_dest_w
		while cursor < end_x:
			var seg_w := minf(mid_src_w, end_x - cursor)
			var src_mid := Rect2(Vector2(src.position.x + frame_slice_left, src.position.y), Vector2(seg_w, src.size.y))
			draw_texture_rect_region(frame_texture, Rect2(cursor, 0.0, seg_w, frame_h), src_mid, modulate_color)
			cursor += seg_w

	if right_w > 0.0:
		var src_right := Rect2(Vector2(src.end.x - right_w, src.position.y), Vector2(right_w, src.size.y))
		draw_texture_rect_region(frame_texture, Rect2(left_w + mid_dest_w, 0.0, right_w, frame_h), src_right, modulate_color)


func _draw_reserved_clone_track(track: Rect2, slots: int) -> void:
	if track.size.x < 2.0 or track.size.y < 1.0:
		return
	draw_rect(track, reserved_clone_color)
	draw_rect(Rect2(track.position, Vector2(track.size.x, 1.0)), reserved_clone_border_color.darkened(0.15))
	var hatch_step := 7.0
	var x := track.position.x - track.size.y
	while x < track.end.x:
		var p1 := Vector2(maxf(x, track.position.x), track.end.y)
		var p2 := Vector2(minf(x + track.size.y, track.end.x), track.position.y)
		if p2.x > p1.x:
			draw_line(p1, p2, reserved_clone_hatch_color, 1.0)
		x += hatch_step
	# Crisp left arcane tether barrier separating usable mana from clone-held slots.
	draw_rect(Rect2(track.position.x, track.position.y, 2.0, track.size.y), reserved_clone_border_color)
	# Subdivide 2-slot reservation clearly so the player reads 1 vs 2 slots at a glance.
	if slots >= 2 and track.size.x >= 16.0:
		var mid_x := floorf(track.position.x + track.size.x * 0.5)
		draw_rect(Rect2(mid_x, track.position.y, 1.0, track.size.y), reserved_clone_border_color.darkened(0.22))


func _draw_locked_track(track: Rect2) -> void:
	if track.size.x <= 2.0 or track.size.y <= 1.0:
		return
	var hatch_step := 10.0
	var x := track.position.x - track.size.y
	while x < track.end.x:
		var p1 := Vector2(maxf(x, track.position.x), track.end.y)
		var p2 := Vector2(minf(x + track.size.y, track.end.x), track.position.y)
		if p2.x > p1.x:
			draw_line(p1, p2, locked_hatch_color, 1.0)
		x += hatch_step
	# Subtle horizontal seal bar through the center of the locked track.
	var mid_y := floorf(track.position.y + track.size.y * 0.5)
	draw_rect(Rect2(track.position.x, mid_y, track.size.x, 1.0), locked_border_color.darkened(0.2))


func _draw_locked_padlock_badge(region: Rect2) -> void:
	if region.size.x < 12.0:
		return
	var badge_center := Vector2(floorf(region.get_center().x), floorf(region.get_center().y))
	_draw_lock_icon(badge_center + Vector2(0.0, 1.0), lock_barrier_color.lightened(0.22))


func _draw_lock_icon(center: Vector2, color: Color) -> void:
	# Crisp 6x7 pixel padlock icon.
	var body := Rect2(floorf(center.x - 3.0), floorf(center.y - 1.0), 6.0, 5.0)
	draw_rect(body, color)
	draw_rect(Rect2(body.position.x + 2.0, body.position.y + 1.0, 2.0, 2.0), locked_panel_color)
	# Shackle arch.
	draw_rect(Rect2(body.position.x + 1.0, body.position.y - 3.0, 4.0, 1.0), color)
	draw_rect(Rect2(body.position.x + 1.0, body.position.y - 2.0, 1.0, 2.0), color)
	draw_rect(Rect2(body.position.x + 4.0, body.position.y - 2.0, 1.0, 2.0), color)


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
