class_name IntroTypewriterCaption
extends Control

signal line_started(index: int, text: String)
signal line_finished(index: int, text: String)
signal sequence_finished

const PC_THEME: Theme = preload("res://ui/themes/sunlit_village_theme.tres")

enum State {
	IDLE,
	LEAD_IN,
	TYPING,
	HOLDING,
	FADING,
	GAP,
}

@export var font_size: int = 16:
	set(value):
		font_size = maxi(value, 8)
		_apply_style()
@export var text_color: Color = Color(1.0, 1.0, 1.0, 1.0):
	set(value):
		text_color = value
		_apply_style()
@export var outline_color: Color = Color(0.04, 0.04, 0.06, 0.96):
	set(value):
		outline_color = value
		_apply_style()
@export var outline_size: int = 4:
	set(value):
		outline_size = maxi(value, 0)
		_apply_style()
@export var show_backdrop: bool = false:
	set(value):
		show_backdrop = value
		_apply_style()
@export var backdrop_color: Color = Color(0.04, 0.04, 0.07, 0.64):
	set(value):
		backdrop_color = value
		_apply_style()
@export var max_text_width: float = 620.0
@export var auto_process: bool = true

var _backdrop: Panel
var _label: Label
var _state: State = State.IDLE
var _lines: PackedStringArray = PackedStringArray()
var _line_index: int = -1
var _played_lines: PackedStringArray = PackedStringArray()
var _chars_per_second: float = 28.0
var _hold_seconds: float = 1.35
var _fade_seconds: float = 0.35
var _gap_seconds: float = 0.2
var _phase_elapsed: float = 0.0
var _revealed_chars: float = 0.0
var _lead_in_seconds: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = PC_THEME
	_ensure_children()
	_apply_style()
	visible = false
	set_process(false)


func _ensure_children() -> void:
	if _backdrop == null:
		_backdrop = Panel.new()
		_backdrop.name = "Backdrop"
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_backdrop)
	if _label == null:
		_label = Label.new()
		_label.name = "CaptionLabel"
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_label)


func _apply_style() -> void:
	if _label == null or _backdrop == null:
		return
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", text_color)
	_label.add_theme_color_override("font_outline_color", outline_color)
	_label.add_theme_constant_override("outline_size", outline_size)
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)

	var style := StyleBoxFlat.new()
	style.bg_color = backdrop_color
	style.set_corner_radius_all(6)
	_backdrop.add_theme_stylebox_override("panel", style)
	_backdrop.visible = show_backdrop
	_relayout_for_text(_label.text)


func play_sequence(
	lines: PackedStringArray,
	chars_per_second: float = 28.0,
	hold_seconds: float = 1.35,
	fade_seconds: float = 0.35,
	gap_seconds: float = 0.2,
	lead_in_seconds: float = 0.0
) -> void:
	_ensure_children()
	_apply_style()
	_lines = lines.duplicate()
	_played_lines.clear()
	_chars_per_second = maxf(chars_per_second, 1.0)
	_hold_seconds = maxf(hold_seconds, 0.0)
	_fade_seconds = maxf(fade_seconds, 0.0)
	_gap_seconds = maxf(gap_seconds, 0.0)
	_lead_in_seconds = maxf(lead_in_seconds, 0.0)
	_line_index = -1
	_phase_elapsed = 0.0
	_revealed_chars = 0.0

	if _lines.is_empty():
		clear()
		sequence_finished.emit()
		return

	if _lead_in_seconds > 0.0:
		_state = State.LEAD_IN
		_label.text = ""
		_label.visible_characters = 0
		modulate.a = 0.0
		visible = false
	else:
		_begin_next_line()
	set_process(auto_process)


func play_line(
	text: String,
	chars_per_second: float = 32.0,
	hold_seconds: float = 2.4,
	fade_seconds: float = 0.45
) -> void:
	play_sequence(
		PackedStringArray([text]),
		chars_per_second,
		hold_seconds,
		fade_seconds,
		0.0,
		0.0
	)


func clear() -> void:
	_state = State.IDLE
	_lines.clear()
	_line_index = -1
	_phase_elapsed = 0.0
	_revealed_chars = 0.0
	if _label != null:
		_label.text = ""
		_label.visible_characters = 0
	modulate.a = 1.0
	visible = false
	set_process(false)


func is_playing() -> bool:
	return _state != State.IDLE


func get_current_line_text() -> String:
	if _line_index < 0 or _line_index >= _lines.size():
		return ""
	return _lines[_line_index]


func get_visible_character_count() -> int:
	if _label == null:
		return 0
	if _label.visible_characters < 0:
		return _label.text.length()
	return _label.visible_characters


func get_played_lines() -> PackedStringArray:
	return _played_lines.duplicate()


static func compute_sequence_duration(
	lines: PackedStringArray,
	chars_per_second: float,
	hold_seconds: float,
	fade_seconds: float,
	gap_seconds: float,
	lead_in_seconds: float
) -> float:
	if lines.is_empty():
		return 0.0
	var total := maxf(lead_in_seconds, 0.0)
	var cps := maxf(chars_per_second, 1.0)
	for index in range(lines.size()):
		total += float(lines[index].length()) / cps
		total += maxf(hold_seconds, 0.0)
		total += maxf(fade_seconds, 0.0)
		if index < lines.size() - 1:
			total += maxf(gap_seconds, 0.0)
	return total


func _process(delta: float) -> void:
	if auto_process:
		step(delta)


func step(delta: float) -> void:
	if _state == State.IDLE:
		return
	var remaining := maxf(delta, 0.0)
	var guard := 0
	while _state != State.IDLE and guard < 64:
		guard += 1
		match _state:
			State.LEAD_IN:
				var need := _lead_in_seconds - _phase_elapsed
				if remaining < need:
					_phase_elapsed += remaining
					return
				remaining -= need
				_phase_elapsed = 0.0
				_begin_next_line()
			State.TYPING:
				var total_chars := _label.text.length()
				if total_chars == 0:
					_state = State.HOLDING
					_phase_elapsed = 0.0
					continue
				var chars_needed := float(total_chars) - _revealed_chars
				var time_needed := chars_needed / _chars_per_second
				if remaining < time_needed:
					_revealed_chars += remaining * _chars_per_second
					_label.visible_characters = clampi(int(floor(_revealed_chars)), 0, total_chars)
					return
				remaining -= time_needed
				_revealed_chars = float(total_chars)
				_label.visible_characters = total_chars
				_state = State.HOLDING
				_phase_elapsed = 0.0
			State.HOLDING:
				var need := _hold_seconds - _phase_elapsed
				if remaining < need:
					_phase_elapsed += remaining
					return
				remaining -= need
				_phase_elapsed = 0.0
				if _fade_seconds > 0.0:
					_state = State.FADING
				else:
					_finish_current_line()
			State.FADING:
				var need := _fade_seconds - _phase_elapsed
				if remaining < need:
					_phase_elapsed += remaining
					modulate.a = clampf(1.0 - (_phase_elapsed / _fade_seconds), 0.0, 1.0)
					return
				remaining -= need
				_phase_elapsed = 0.0
				modulate.a = 0.0
				_finish_current_line()
			State.GAP:
				var need := _gap_seconds - _phase_elapsed
				if remaining < need:
					_phase_elapsed += remaining
					return
				remaining -= need
				_phase_elapsed = 0.0
				_begin_next_line()


func _begin_next_line() -> void:
	_line_index += 1
	if _line_index >= _lines.size():
		_state = State.IDLE
		visible = false
		modulate.a = 1.0
		set_process(false)
		sequence_finished.emit()
		return
	var line_text := _lines[_line_index]
	_played_lines.append(line_text)
	_label.text = line_text
	_relayout_for_text(line_text)
	_revealed_chars = 0.0
	_label.visible_characters = 0
	_phase_elapsed = 0.0
	modulate.a = 1.0
	visible = true
	_state = State.TYPING
	line_started.emit(_line_index, line_text)


func _finish_current_line() -> void:
	var finished_index := _line_index
	var finished_text := get_current_line_text()
	visible = false
	line_finished.emit(finished_index, finished_text)
	if _line_index + 1 >= _lines.size():
		_state = State.IDLE
		modulate.a = 1.0
		set_process(false)
		sequence_finished.emit()
	elif _gap_seconds > 0.0:
		_state = State.GAP
		_phase_elapsed = 0.0
	else:
		_begin_next_line()


func _relayout_for_text(text: String) -> void:
	if _label == null or _backdrop == null:
		return
	var container_w := size.x if size.x > 1.0 else max_text_width
	var container_h := size.y if size.y > 1.0 else 48.0
	var text_w := minf(max_text_width, maxf(container_w - 28.0, 40.0))
	var font := _label.get_theme_font("font")
	var measured := Vector2(text_w, float(font_size) + 6.0)
	if font != null and not text.is_empty():
		measured = font.get_multiline_string_size(
			text,
			HORIZONTAL_ALIGNMENT_CENTER,
			text_w,
			font_size
		)
	var box_w := clampf(ceilf(measured.x) + 32.0, 80.0, container_w)
	var box_h := ceilf(measured.y) + 16.0
	var box_x := roundf((container_w - box_w) * 0.5)
	var box_y := roundf((container_h - box_h) * 0.5)
	_backdrop.position = Vector2(box_x, box_y)
	_backdrop.size = Vector2(box_w, box_h)
	_backdrop.visible = show_backdrop and not text.is_empty()

	_label.position = Vector2(roundf((container_w - text_w) * 0.5), box_y + 8.0)
	_label.size = Vector2(text_w, ceilf(measured.y) + 4.0)
