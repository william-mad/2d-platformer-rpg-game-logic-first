class_name RuneWeavingTablet
extends Control

## Handcrafted Brass, Walnut & Amethyst-Slate Rune Tablet frame matching
## ManaBalanceVessel so both Magic Class exercises share one cohesive art language.

const TITLE_FONT: FontFile = preload("res://fonts/theme_showcase/AlegreyaSC-Bold.ttf")
const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")

const COLOR_WALNUT_DARK := Color(0.11, 0.095, 0.085, 0.96)
const COLOR_WALNUT_MID := Color(0.165, 0.14, 0.115, 0.96)
const COLOR_BRASS_DARK := Color(0.42, 0.33, 0.20, 1.0)
const COLOR_BRASS_MID := Color(0.67, 0.55, 0.34, 1.0)
const COLOR_BRASS_BRIGHT := Color(0.90, 0.78, 0.49, 1.0)
const COLOR_PARCHMENT_TEXT := Color(0.96, 0.90, 0.75, 1.0)
const COLOR_MUTED_TEXT := Color(0.76, 0.72, 0.62, 0.90)

const COLOR_AMETHYST := Color(0.72, 0.50, 0.98, 1.0)
const COLOR_JADE := Color(0.32, 0.95, 0.72, 1.0)
const COLOR_GOLD := Color(0.98, 0.84, 0.44, 1.0)
const COLOR_MISTAKE := Color(0.96, 0.36, 0.46, 1.0)

var field_rect: Rect2 = Rect2(48.0, 48.0, 420.0, 250.0)
var preview_text: String = "PREVIEW"
var progress_text: String = "RUNE 1  •  1/3"
var streak: int = 0
var score: int = 0
var feedback_text: String = "Study the rune"
var feedback_color: Color = Color(0.84, 0.90, 1.0, 1.0)
var preview_active: bool = false
var sequence_hidden: bool = false
var success_flash: float = 0.0
var mistake_flash: float = 0.0
var elapsed_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func set_field_rect(rect: Rect2) -> void:
	field_rect = rect
	queue_redraw()


func update_visual_state(state: Dictionary, delta: float) -> void:
	elapsed_time += maxf(delta, 0.0)
	preview_text = String(state.get("preview_text", preview_text))
	progress_text = String(state.get("progress_text", progress_text))
	streak = int(state.get("streak", 0))
	score = int(state.get("score", 0))
	feedback_text = String(state.get("feedback_text", feedback_text))
	feedback_color = state.get("feedback_color", feedback_color) as Color
	preview_active = bool(state.get("preview_active", false))
	sequence_hidden = bool(state.get("sequence_hidden", false))
	success_flash = clampf(float(state.get("success_flash", 0.0)), 0.0, 1.0)
	mistake_flash = clampf(float(state.get("mistake_flash", 0.0)), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var accent := COLOR_AMETHYST
	if mistake_flash > 0.05:
		accent = accent.lerp(COLOR_MISTAKE, mistake_flash)
	elif success_flash > 0.05:
		accent = accent.lerp(COLOR_JADE, success_flash)
	elif preview_active:
		accent = accent.lerp(COLOR_GOLD, 0.45)

	# Soft floating drop shadow & subtle resonance rim glow.
	draw_rect(Rect2(Vector2(-3.0, 4.0), size + Vector2(6.0, 4.0)), Color(0.02, 0.03, 0.04, 0.42))
	draw_rect(Rect2(Vector2(0.0, 2.0), size + Vector2(0.0, 2.0)), Color(0.02, 0.03, 0.04, 0.56))
	draw_rect(full.grow(2.0), Color(accent.r, accent.g, accent.b, 0.16 + success_flash * 0.45 + mistake_flash * 0.45), false, 2.0)

	# Carved dark walnut chassis + antique brass border.
	draw_rect(full, COLOR_WALNUT_DARK)
	draw_rect(full.grow(-2.0), COLOR_WALNUT_MID)
	draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), Color(0.075, 0.07, 0.11, 0.95))

	var brass_rim := COLOR_BRASS_MID.lerp(accent, clampf(success_flash * 0.65 + mistake_flash * 0.65, 0.0, 0.8))
	draw_rect(full, brass_rim, false, 2.0)
	draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), COLOR_BRASS_DARK, false, 1.0)
	draw_line(Vector2(2.0, 1.0), Vector2(size.x - 2.0, 1.0), COLOR_BRASS_BRIGHT.lerp(accent, 0.25), 1.0)

	_draw_corner_rivets(full, brass_rim)
	_draw_header(accent)
	_draw_field_bezel(accent)
	_draw_footer(accent)


func _draw_corner_rivets(bounds: Rect2, brass_color: Color) -> void:
	for corner: Vector2 in [
		Vector2(bounds.position.x + 7.0, bounds.position.y + 7.0),
		Vector2(bounds.end.x - 7.0, bounds.position.y + 7.0),
		Vector2(bounds.position.x + 7.0, bounds.end.y - 7.0),
		Vector2(bounds.end.x - 7.0, bounds.end.y - 7.0),
	]:
		draw_rect(Rect2(corner - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), COLOR_BRASS_DARK)
		draw_rect(Rect2(corner - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), brass_color)
		draw_rect(Rect2(corner - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), COLOR_BRASS_BRIGHT)


func _draw_header(accent: Color) -> void:
	var header_rect := Rect2(14.0, 8.0, size.x - 28.0, 28.0)
	draw_rect(header_rect, Color(0.085, 0.08, 0.135, 0.92))
	draw_rect(header_rect, COLOR_BRASS_DARK, false, 1.0)
	draw_line(
		Vector2(header_rect.position.x + 2.0, header_rect.end.y),
		Vector2(header_rect.end.x - 2.0, header_rect.end.y),
		COLOR_BRASS_MID.lerp(accent, 0.35),
		1.0
	)

	var cx := size.x * 0.5
	draw_string(TITLE_FONT, Vector2(cx - 86.0, 28.0), "RUNE WEAVING", HORIZONTAL_ALIGNMENT_CENTER, 172.0, 17, Color(0.03, 0.03, 0.05, 0.95))
	draw_string(TITLE_FONT, Vector2(cx - 86.0, 27.0), "RUNE WEAVING", HORIZONTAL_ALIGNMENT_CENTER, 172.0, 17, COLOR_PARCHMENT_TEXT)
	_draw_diamond(Vector2(cx - 80.0, 21.0), 3.2, accent)
	_draw_diamond(Vector2(cx + 80.0, 21.0), 3.2, accent)

	var left_pill := Rect2(20.0, 12.0, 112.0, 20.0)
	var left_col := COLOR_GOLD if preview_active else (COLOR_AMETHYST.lightened(0.18) if sequence_hidden else COLOR_JADE)
	draw_rect(left_pill, Color(0.055, 0.06, 0.105, 0.94))
	draw_rect(left_pill, left_col.lerp(COLOR_BRASS_DARK, 0.45), false, 1.0)
	draw_string(PIXEL_FONT, Vector2(left_pill.position.x, left_pill.position.y + 14.0), preview_text, HORIZONTAL_ALIGNMENT_CENTER, left_pill.size.x, 10, left_col)

	var right_pill := Rect2(size.x - 138.0, 12.0, 118.0, 20.0)
	draw_rect(right_pill, Color(0.055, 0.06, 0.105, 0.94))
	draw_rect(right_pill, COLOR_BRASS_MID, false, 1.0)
	draw_string(PIXEL_FONT, Vector2(right_pill.position.x, right_pill.position.y + 14.0), progress_text, HORIZONTAL_ALIGNMENT_CENTER, right_pill.size.x, 10, COLOR_PARCHMENT_TEXT)


func _draw_field_bezel(accent: Color) -> void:
	var outer := field_rect.grow(4.0)
	draw_rect(outer, COLOR_BRASS_DARK)
	draw_rect(outer, COLOR_BRASS_MID.lerp(accent, 0.35 + success_flash * 0.45 + mistake_flash * 0.45), false, 1.5)
	draw_rect(field_rect.grow(1.0), Color(0.03, 0.03, 0.06, 1.0), false, 1.5)
	var mid_x := field_rect.get_center().x
	var mid_y := field_rect.get_center().y
	for clasp: Rect2 in [
		Rect2(mid_x - 14.0, outer.position.y - 1.0, 28.0, 3.0),
		Rect2(mid_x - 14.0, outer.end.y - 2.0, 28.0, 3.0),
		Rect2(outer.position.x - 1.0, mid_y - 12.0, 3.0, 24.0),
		Rect2(outer.end.x - 2.0, mid_y - 12.0, 3.0, 24.0),
	]:
		draw_rect(clasp, COLOR_BRASS_BRIGHT.lerp(accent, 0.25))


func _draw_footer(_accent: Color) -> void:
	var row_y := maxf(field_rect.end.y + 21.0, size.y - 44.0)
	draw_string(PIXEL_FONT, Vector2(22.0, row_y), "STREAK  %d" % streak, HORIZONTAL_ALIGNMENT_LEFT, 116.0, 12, COLOR_GOLD if streak > 0 else COLOR_MUTED_TEXT)
	draw_string(PIXEL_FONT, Vector2(size.x - 138.0, row_y), "SCORE  %d" % score, HORIZONTAL_ALIGNMENT_RIGHT, 116.0, 12, COLOR_PARCHMENT_TEXT)
	draw_string(PIXEL_FONT, Vector2(138.0, row_y + 1.0), feedback_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 276.0, 12, Color(0.02, 0.02, 0.04, 0.92))
	draw_string(PIXEL_FONT, Vector2(138.0, row_y), feedback_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 276.0, 12, feedback_color)

	var trim_y := size.y - 24.0
	draw_line(Vector2(14.0, trim_y), Vector2(size.x - 14.0, trim_y), COLOR_BRASS_DARK, 1.0)
	draw_string(
		PIXEL_FONT,
		Vector2(14.0, trim_y + 13.0),
		"[Arrows / Stick] Guide Cursor   •   [Z] Weave Rune Node",
		HORIZONTAL_ALIGNMENT_CENTER,
		size.x - 28.0,
		10,
		COLOR_MUTED_TEXT
	)


func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array([
			center + Vector2(0.0, -radius),
			center + Vector2(radius, 0.0),
			center + Vector2(0.0, radius),
			center + Vector2(-radius, 0.0),
		]),
		color
	)
