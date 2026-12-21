class_name MagicLoadoutSwitchCue
extends Node2D

## Diegetic in-world visual cue displayed right on the player when switching
## magical skillsets (1-4 or Q / LB). Plays an elemental rune pulse around
## the character and floats a crisp pixel badge above the player's head.

const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")
const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")

const DURATION_SECONDS: float = 0.85
const RING_DURATION_SECONDS: float = 0.36
const BADGE_BASE_Y: float = -84.0
const BADGE_RISE_PX: float = 12.0

var slot_index: int = 0
var hotkey_label: String = "1"
var display_name: String = "EARTH"
var element_id: StringName = &"earth"
var accent_color: Color = Color(0.42, 0.78, 0.44, 1.0)
var icon_texture: Texture2D = null

var _elapsed: float = 0.0
var _badge_text: String = "[1] EARTH"


func setup(loadout: Dictionary, primary_icon: Texture2D = null) -> void:
	slot_index = int(loadout.get("slot_index", 0))
	hotkey_label = String(loadout.get("hotkey_label", str(slot_index + 1)))
	display_name = String(loadout.get("display_name", "EMPTY"))
	element_id = StringName(loadout.get("element_id", &"empty"))
	accent_color = loadout.get("accent_color", Color(0.54, 0.72, 0.94, 1.0)) as Color
	icon_texture = primary_icon
	_badge_text = "[%s] %s" % [hotkey_label, display_name]
	_elapsed = 0.0
	name = "MagicLoadoutSwitchCue"
	z_index = 25
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	_spawn_elemental_fx()
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += maxf(delta, 0.0)
	if _elapsed >= DURATION_SECONDS:
		queue_free()
		return
	queue_redraw()


func _spawn_elemental_fx() -> void:
	if not is_inside_tree():
		return
	var fx_id := &"arcane/rune-circle"
	if not PIXEL_FX_SCRIPT.has_effect(fx_id):
		fx_id = &"arcane/spell-charge"
	if not PIXEL_FX_SCRIPT.has_effect(fx_id):
		return
	var fx_parent := get_parent()
	if fx_parent == null:
		return
	var world_pos := global_position + Vector2(0.0, -24.0)
	var fx: PixelFxPlayer = PIXEL_FX_SCRIPT.spawn(fx_parent, fx_id, world_pos, {
		"scale": 0.65,
		"speed_scale": 1.75,
		"loop": false,
		"auto_free": true,
		"unshaded": true,
		"additive": true,
		"modulate": accent_color.lightened(0.22),
		"z_index": 18,
	})
	if fx != null:
		fx.name = "MagicLoadoutSwitchFx"


func _draw() -> void:
	var t := clampf(_elapsed / DURATION_SECONDS, 0.0, 1.0)
	var fade := 1.0 if t < 0.62 else clampf(1.0 - (t - 0.62) / 0.38, 0.0, 1.0)

	# 1. Crisp expanding elemental diamond pulse centered on the player's body.
	if _elapsed <= RING_DURATION_SECONDS:
		var rt := clampf(_elapsed / RING_DURATION_SECONDS, 0.0, 1.0)
		var ease_rt := 1.0 - pow(1.0 - rt, 2.0)
		var ring_alpha := (1.0 - rt) * 0.85
		var rx := lerpf(10.0, 30.0, ease_rt)
		var ry := lerpf(12.0, 34.0, ease_rt)
		var center := Vector2(0.0, -24.0)
		var diamond := PackedVector2Array([
			center + Vector2(0.0, -ry),
			center + Vector2(rx, 0.0),
			center + Vector2(0.0, ry),
			center + Vector2(-rx, 0.0),
			center + Vector2(0.0, -ry),
		])
		var ring_col := accent_color.lightened(0.28)
		ring_col.a = ring_alpha
		draw_polyline(diamond, ring_col, 2.0, false)

	# 2. Floating pixel pill above the player's head showing keycap + school icon + name.
	var rise := (1.0 - pow(1.0 - t, 2.0)) * BADGE_RISE_PX
	var font_size := 10
	var text_size := PIXEL_FONT.get_string_size(_badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var icon_w := 14.0 if icon_texture != null else 0.0
	var icon_gap := 4.0 if icon_texture != null else 0.0
	var pad_x := 6.0
	var pad_y := 3.0
	var pill_w := roundf(text_size.x + icon_w + icon_gap + pad_x * 2.0)
	var pill_h := roundf(maxf(text_size.y, 14.0) + pad_y * 2.0)
	var pill_rect := Rect2(
		roundf(-pill_w * 0.5),
		roundf(BADGE_BASE_Y - rise - pill_h * 0.5),
		pill_w,
		pill_h
	)

	var bg := Color(0.07, 0.09, 0.11, 0.90 * fade)
	var border := accent_color
	border.a = 0.96 * fade
	draw_rect(pill_rect, bg, true)
	draw_rect(pill_rect, border, false, 1.5)

	var cursor_x := pill_rect.position.x + pad_x
	if icon_texture != null:
		var icon_rect := Rect2(
			cursor_x,
			roundf(pill_rect.position.y + (pill_h - 14.0) * 0.5),
			14.0,
			14.0
		)
		draw_texture_rect(icon_texture, icon_rect, false, Color(1.0, 1.0, 1.0, fade))
		cursor_x += icon_w + icon_gap

	var text_pos := Vector2(
		cursor_x,
		roundf(pill_rect.position.y + (pill_h + font_size * 0.72) * 0.5)
	)
	var text_col := accent_color.lightened(0.45)
	text_col.a = fade
	draw_string(PIXEL_FONT, text_pos + Vector2(1.0, 1.0), _badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.0, 0.0, 0.0, 0.85 * fade))
	draw_string(PIXEL_FONT, text_pos, _badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)
