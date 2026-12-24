class_name ManaBalanceVessel
extends Control

## Handcrafted Brass, Walnut & Slate Astrolabe frame and integrated diegetic
## gauges (liquid aether conduit, stabilization crystals, multiplier medallion,
## and etched control legend) for the Mana Balance Magic Class exercise.

const TITLE_FONT: FontFile = preload("res://fonts/theme_showcase/AlegreyaSC-Bold.ttf")
const PIXEL_FONT: FontFile = preload("res://fonts/theme_showcase/PixelifySans-Variable.ttf")

const COLOR_WALNUT_DARK := Color(0.11, 0.095, 0.085, 0.96)
const COLOR_WALNUT_MID := Color(0.165, 0.14, 0.115, 0.96)
const COLOR_SLATE_INSET := Color(0.065, 0.095, 0.125, 0.95)
const COLOR_BRASS_DARK := Color(0.42, 0.33, 0.20, 1.0)
const COLOR_BRASS_MID := Color(0.67, 0.55, 0.34, 1.0)
const COLOR_BRASS_BRIGHT := Color(0.90, 0.78, 0.49, 1.0)
const COLOR_PARCHMENT_TEXT := Color(0.96, 0.90, 0.75, 1.0)
const COLOR_MUTED_TEXT := Color(0.76, 0.72, 0.62, 0.90)

const COLOR_HARMONY := Color(0.26, 0.88, 0.92, 1.0)
const COLOR_HARMONY_GOLD := Color(0.96, 0.85, 0.48, 1.0)
const COLOR_WARNING := Color(0.96, 0.68, 0.24, 1.0)
const COLOR_FAILURE := Color(0.94, 0.28, 0.36, 1.0)
const COLOR_AWAKENING := Color(0.36, 0.97, 0.86, 1.0)

var concentration_ratio: float = 0.0
var display_concentration_ratio: float = 0.0
var multiplier: float = 1.0
var max_multiplier: float = 3.0
var multiplier_step_progress: float = 0.0
var successes: int = 0
var score: int = 0
var zone_name: StringName = &"perfect"
var current_dir_name: String = "E"
var next_dir_name: String = "E"
var telegraph_ratio: float = 0.0
var force_intensity_ratio: float = 0.0
var status_text: String = "Steady the orb within the sanctum"
var resetting: bool = false
var awakening_pending: bool = false
var awakening_flourish: float = 0.0
var stabilization_flash: float = 0.0
var multiplier_pop: float = 0.0
var stress_level: float = 0.0
var harmony_level: float = 0.0
var elapsed_time: float = 0.0
var basin_rect: Rect2 = Rect2(80.0, 48.0, 300.0, 210.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func set_basin_rect(rect: Rect2) -> void:
	basin_rect = rect
	queue_redraw()


func update_visual_state(state: Dictionary, delta: float) -> void:
	var safe_delta := maxf(delta, 0.0)
	elapsed_time += safe_delta

	var next_ratio := clampf(float(state.get("concentration_ratio", 0.0)), 0.0, 1.0)
	var prev_mult := multiplier
	concentration_ratio = next_ratio
	var lerp_weight := 1.0 - exp(-14.0 * safe_delta) if safe_delta > 0.0 else 1.0
	display_concentration_ratio = lerpf(display_concentration_ratio, concentration_ratio, lerp_weight)

	multiplier = float(state.get("multiplier", 1.0))
	if multiplier > prev_mult + 0.05:
		multiplier_pop = 1.0
	multiplier_pop = maxf(0.0, multiplier_pop - safe_delta * 2.8)

	max_multiplier = maxf(float(state.get("max_multiplier", 3.0)), 1.0)
	multiplier_step_progress = clampf(float(state.get("multiplier_step_progress", 0.0)), 0.0, 1.0)
	successes = int(state.get("successes", 0))
	score = int(state.get("score", 0))
	zone_name = StringName(state.get("zone", &"perfect"))
	current_dir_name = String(state.get("current_dir_name", "E"))
	next_dir_name = String(state.get("next_dir_name", current_dir_name))
	telegraph_ratio = clampf(float(state.get("telegraph_ratio", 0.0)), 0.0, 1.0)
	force_intensity_ratio = clampf(float(state.get("force_intensity_ratio", 0.0)), 0.0, 1.0)
	status_text = String(state.get("status_text", status_text))
	resetting = bool(state.get("resetting", false))
	awakening_pending = bool(state.get("awakening_pending", false))
	awakening_flourish = clampf(float(state.get("awakening_flourish", 0.0)), 0.0, 1.0)
	stabilization_flash = clampf(float(state.get("stabilization_flash", 0.0)), 0.0, 1.0)
	harmony_level = clampf(float(state.get("harmony_level", 0.0)), 0.0, 1.0)
	stress_level = clampf(float(state.get("stress_level", 0.0)), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var accent := _get_active_accent()

	# Soft ambient drop shadow behind the apparatus so it floats cleanly over the classroom.
	draw_rect(Rect2(Vector2(-3.0, 4.0), size + Vector2(6.0, 4.0)), Color(0.02, 0.03, 0.04, 0.42))
	draw_rect(Rect2(Vector2(0.0, 2.0), size + Vector2(0.0, 2.0)), Color(0.02, 0.03, 0.04, 0.56))

	# Dynamic outer resonance halo that breathes with harmony / cracks with stress.
	var halo_alpha := 0.14 + harmony_level * 0.22 + stress_level * 0.28 + stabilization_flash * 0.45 + awakening_flourish * 0.55
	draw_rect(full.grow(2.0), Color(accent.r, accent.g, accent.b, clampf(halo_alpha, 0.0, 0.85)), false, 2.0)

	# Carved dark walnut chassis with subtle inner bevel.
	draw_rect(full, COLOR_WALNUT_DARK)
	draw_rect(full.grow(-2.0), COLOR_WALNUT_MID)
	draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), Color(0.085, 0.09, 0.105, 0.94))

	# Outer antique brass trim + highlight top/left + deep bronze shadow bottom/right.
	var brass_rim := COLOR_BRASS_MID.lerp(accent, clampf(stabilization_flash * 0.65 + awakening_flourish * 0.8 + stress_level * 0.35, 0.0, 0.85))
	draw_rect(full, brass_rim, false, 2.0)
	draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), COLOR_BRASS_DARK, false, 1.0)
	draw_line(Vector2(2.0, 1.0), Vector2(size.x - 2.0, 1.0), COLOR_BRASS_BRIGHT.lerp(accent, 0.25), 1.0)
	draw_line(Vector2(1.0, 2.0), Vector2(1.0, size.y - 2.0), COLOR_BRASS_MID, 1.0)

	_draw_corner_filigree(full, brass_rim)
	_draw_header_crest(accent)
	_draw_basin_bezel(accent)
	_draw_left_stabilization_column(accent)
	_draw_right_resonance_column(accent)
	_draw_conduit_gauge(accent)
	_draw_footer_trim()


func _get_active_accent() -> Color:
	if awakening_flourish > 0.08:
		return COLOR_AWAKENING.lerp(COLOR_HARMONY_GOLD, 0.35 + 0.25 * sin(elapsed_time * 12.0))
	if stabilization_flash > 0.08:
		return COLOR_HARMONY.lerp(COLOR_HARMONY_GOLD, stabilization_flash)
	if zone_name == &"failure":
		return COLOR_FAILURE
	if zone_name == &"warning":
		return COLOR_WARNING
	return COLOR_HARMONY.lerp(COLOR_HARMONY_GOLD, clampf((multiplier - 1.0) / maxf(max_multiplier - 1.0, 1.0) * 0.55, 0.0, 0.55))


func _draw_corner_filigree(bounds: Rect2, brass_color: Color) -> void:
	var corners: Array[Vector2] = [
		Vector2(bounds.position.x + 7.0, bounds.position.y + 7.0),
		Vector2(bounds.end.x - 7.0, bounds.position.y + 7.0),
		Vector2(bounds.position.x + 7.0, bounds.end.y - 7.0),
		Vector2(bounds.end.x - 7.0, bounds.end.y - 7.0),
	]
	for corner in corners:
		draw_rect(Rect2(corner - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), COLOR_BRASS_DARK)
		draw_rect(Rect2(corner - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), brass_color)
		draw_rect(Rect2(corner - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), COLOR_BRASS_BRIGHT)


func _draw_header_crest(accent: Color) -> void:
	var header_rect := Rect2(14.0, 8.0, size.x - 28.0, 30.0)
	draw_rect(header_rect, Color(0.09, 0.11, 0.135, 0.92))
	draw_rect(header_rect, COLOR_BRASS_DARK, false, 1.0)
	draw_line(
		Vector2(header_rect.position.x + 2.0, header_rect.end.y),
		Vector2(header_rect.end.x - 2.0, header_rect.end.y),
		COLOR_BRASS_MID.lerp(accent, 0.35),
		1.0
	)

	# Title centered in classic AlegreyaSC fantasy serif with delicate diamond flanks.
	var title := "MANA BALANCE"
	var center_x := size.x * 0.5
	var title_y := 29.0
	draw_string(
		TITLE_FONT,
		Vector2(center_x - 86.0, title_y + 1.0),
		title,
		HORIZONTAL_ALIGNMENT_CENTER,
		172.0,
		17,
		Color(0.03, 0.04, 0.05, 0.95)
	)
	draw_string(
		TITLE_FONT,
		Vector2(center_x - 86.0, title_y),
		title,
		HORIZONTAL_ALIGNMENT_CENTER,
		172.0,
		17,
		COLOR_PARCHMENT_TEXT.lerp(accent, awakening_flourish * 0.45)
	)
	_draw_diamond(Vector2(center_x - 82.0, 23.0), 3.5, accent)
	_draw_diamond(Vector2(center_x + 82.0, 23.0), 3.5, accent)

	# Left crest badge: "AWAKENING" (pulsing turquoise-gold when first awakening) or "ARCANE FOCUS".
	var left_pill := Rect2(20.0, 13.0, 96.0, 20.0)
	var left_accent := COLOR_AWAKENING if awakening_pending or awakening_flourish > 0.05 else COLOR_BRASS_MID
	draw_rect(left_pill, Color(0.06, 0.085, 0.11, 0.94))
	draw_rect(left_pill, left_accent.lerp(COLOR_BRASS_DARK, 0.4), false, 1.0)
	var badge_label := "AWAKENING" if awakening_pending else ("UNSEALED" if awakening_flourish > 0.05 else "FOCUS TRIAL")
	var badge_color := COLOR_AWAKENING.lightened(0.25) if (awakening_pending or awakening_flourish > 0.05) else COLOR_MUTED_TEXT
	draw_string(
		PIXEL_FONT,
		Vector2(left_pill.position.x, left_pill.position.y + 14.0),
		badge_label,
		HORIZONTAL_ALIGNMENT_CENTER,
		left_pill.size.x,
		10,
		badge_color
	)

	# Right crest badge: Live current compass & telegraph shift alert.
	var right_pill := Rect2(size.x - 116.0, 13.0, 96.0, 20.0)
	var shifting := telegraph_ratio > 0.01
	var pulse := 0.5 + 0.5 * sin(elapsed_time * 14.0)
	var right_border := COLOR_WARNING.lerp(COLOR_HARMONY_GOLD, pulse) if shifting else COLOR_BRASS_MID
	draw_rect(right_pill, Color(0.11, 0.085, 0.055, 0.94) if shifting else Color(0.06, 0.085, 0.11, 0.94))
	draw_rect(right_pill, right_border, false, 1.0)
	var wind_text := "%s > %s" % [current_dir_name, next_dir_name] if shifting else "DRIFT  %s" % current_dir_name
	var wind_color := COLOR_HARMONY_GOLD if shifting else Color(0.95, 0.80, 0.48, 1.0)
	draw_string(
		PIXEL_FONT,
		Vector2(right_pill.position.x, right_pill.position.y + 14.0),
		wind_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		right_pill.size.x,
		10,
		wind_color
	)


func _draw_basin_bezel(accent: Color) -> void:
	var outer := basin_rect.grow(4.0)
	draw_rect(outer, COLOR_BRASS_DARK)
	draw_rect(outer, COLOR_BRASS_MID.lerp(accent, clampf(harmony_level * 0.4 + stress_level * 0.5 + stabilization_flash * 0.7, 0.0, 0.85)), false, 1.5)
	draw_rect(basin_rect.grow(1.0), Color(0.025, 0.04, 0.055, 1.0), false, 1.5)

	# Engraved brass mounting clasps at the 4 midpoints of the basin frame.
	var mid_x := basin_rect.get_center().x
	var mid_y := basin_rect.get_center().y
	var clasps: Array[Rect2] = [
		Rect2(mid_x - 12.0, outer.position.y - 1.0, 24.0, 3.0),
		Rect2(mid_x - 12.0, outer.end.y - 2.0, 24.0, 3.0),
		Rect2(outer.position.x - 1.0, mid_y - 12.0, 3.0, 24.0),
		Rect2(outer.end.x - 2.0, mid_y - 12.0, 3.0, 24.0),
	]
	for clasp in clasps:
		draw_rect(clasp, COLOR_BRASS_BRIGHT.lerp(accent, 0.25))


func _draw_left_stabilization_column(accent: Color) -> void:
	var col_rect := Rect2(14.0, basin_rect.position.y, basin_rect.position.x - 24.0, basin_rect.size.y)
	if col_rect.size.x < 34.0:
		return
	draw_rect(col_rect, Color(0.055, 0.075, 0.10, 0.90))
	draw_rect(col_rect, COLOR_BRASS_DARK, false, 1.0)

	var cx := col_rect.get_center().x
	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, col_rect.position.y + 15.0),
		"SEALS",
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		10,
		COLOR_MUTED_TEXT
	)
	draw_line(
		Vector2(col_rect.position.x + 8.0, col_rect.position.y + 20.0),
		Vector2(col_rect.end.x - 8.0, col_rect.position.y + 20.0),
		COLOR_BRASS_DARK,
		1.0
	)

	# Five crystalline Stabilization sockets (matching bonus XP tiers up to 5 stabilizations).
	var slot_count := 5
	var usable_h := maxf(col_rect.size.y - 54.0, 50.0)
	var step_y := minf(27.0, usable_h / float(slot_count))
	var start_y := col_rect.position.y + 34.0 + maxf(0.0, (usable_h - step_y * float(slot_count - 1)) * 0.25)
	for index in slot_count:
		var slot_pos := Vector2(cx, start_y + float(index) * step_y)
		var lit := index < successes
		var next_slot := index == successes
		# Recessed socket housing.
		_draw_diamond(slot_pos, 9.0, Color(0.03, 0.045, 0.065, 1.0))
		_draw_diamond_outline(slot_pos, 9.0, COLOR_BRASS_MID if lit else COLOR_BRASS_DARK, 1.0)
		if lit:
			var glow_pulse := 0.8 + 0.2 * sin(elapsed_time * 4.0 + float(index) * 0.9)
			var gem_color := COLOR_AWAKENING.lerp(COLOR_HARMONY_GOLD, 0.25 if index == 0 and awakening_flourish > 0.05 else 0.12)
			_draw_diamond(slot_pos, 11.5, Color(gem_color.r, gem_color.g, gem_color.b, 0.22 * glow_pulse))
			_draw_diamond(slot_pos, 6.2, gem_color)
			_draw_diamond(slot_pos + Vector2(-1.0, -1.5), 2.2, Color(0.98, 1.0, 0.98, 0.92))
		elif next_slot and display_concentration_ratio > 0.02:
			var fill_r := 2.0 + 4.2 * display_concentration_ratio
			_draw_diamond(slot_pos, fill_r, Color(accent.r, accent.g, accent.b, 0.45 + 0.4 * display_concentration_ratio))
		else:
			_draw_diamond(slot_pos, 4.0, Color(0.11, 0.15, 0.20, 0.9))

	# Total stabilizations numeric engraving at bottom of column.
	var count_y := col_rect.end.y - 12.0
	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, count_y),
		"%d" % successes,
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		15,
		COLOR_HARMONY_GOLD if successes > 0 else COLOR_PARCHMENT_TEXT
	)


func _draw_right_resonance_column(_accent: Color) -> void:
	var left_x := basin_rect.end.x + 10.0
	var col_rect := Rect2(left_x, basin_rect.position.y, size.x - 14.0 - left_x, basin_rect.size.y)
	if col_rect.size.x < 34.0:
		return
	draw_rect(col_rect, Color(0.055, 0.075, 0.10, 0.90))
	draw_rect(col_rect, COLOR_BRASS_DARK, false, 1.0)

	var cx := col_rect.get_center().x
	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, col_rect.position.y + 15.0),
		"STREAK",
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		10,
		COLOR_MUTED_TEXT
	)
	draw_line(
		Vector2(col_rect.position.x + 8.0, col_rect.position.y + 20.0),
		Vector2(col_rect.end.x - 8.0, col_rect.position.y + 20.0),
		COLOR_BRASS_DARK,
		1.0
	)

	# Resonance Multiplier Medallion with radial progress arc to the next 0.5x step.
	var med_center := Vector2(cx, col_rect.position.y + 56.0)
	var med_radius := 20.0 + multiplier_pop * 3.0
	var tier_ratio := clampf((multiplier - 1.0) / maxf(max_multiplier - 1.0, 0.5), 0.0, 1.0)
	var med_color := COLOR_HARMONY.lerp(COLOR_HARMONY_GOLD, tier_ratio)
	draw_circle(med_center, med_radius + 3.0, Color(med_color.r, med_color.g, med_color.b, 0.10 + tier_ratio * 0.20 + multiplier_pop * 0.30))
	draw_circle(med_center, med_radius, Color(0.045, 0.07, 0.095, 0.98))
	draw_arc(med_center, med_radius, 0.0, TAU, 28, COLOR_BRASS_DARK, 1.5, true)

	# Next-step progress arc along medallion rim.
	var ring_progress := 1.0 if multiplier >= max_multiplier - 0.01 else multiplier_step_progress
	if ring_progress > 0.01:
		draw_arc(
			med_center,
			med_radius,
			-PI * 0.5,
			-PI * 0.5 + TAU * ring_progress,
			28,
			med_color,
			2.2,
			true
		)

	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, med_center.y + 5.0),
		"x%.1f" % multiplier,
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		13,
		COLOR_HARMONY_GOLD if multiplier > 1.05 else COLOR_PARCHMENT_TEXT
	)

	# Current Intensity vertical bar + pips showing escalating current difficulty.
	var div_y := col_rect.position.y + 92.0
	draw_line(Vector2(col_rect.position.x + 8.0, div_y), Vector2(col_rect.end.x - 8.0, div_y), COLOR_BRASS_DARK, 1.0)
	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, div_y + 14.0),
		"GUST",
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		10,
		COLOR_MUTED_TEXT
	)

	var pip_count := 6
	var pip_w := 24.0
	var pip_h := 5.0
	var pip_gap := 4.0
	var pip_top := div_y + 24.0
	for index in pip_count:
		var reversed_idx := pip_count - 1 - index
		var threshold := float(reversed_idx) / float(pip_count)
		var lit := force_intensity_ratio >= threshold - 0.01
		var pip_rect := Rect2(cx - pip_w * 0.5, pip_top + float(index) * (pip_h + pip_gap), pip_w, pip_h)
		draw_rect(pip_rect, Color(0.04, 0.055, 0.075, 1.0))
		if lit:
			var t := float(reversed_idx) / float(maxi(pip_count - 1, 1))
			var pip_col := Color(0.42, 0.78, 0.92, 1.0).lerp(COLOR_WARNING, t * 0.85)
			if t > 0.75:
				pip_col = pip_col.lerp(COLOR_FAILURE, 0.35)
			draw_rect(pip_rect.grow(-1.0), pip_col)
		draw_rect(pip_rect, COLOR_BRASS_DARK, false, 1.0)

	# Compact score engraving at bottom of right column.
	var score_top := col_rect.end.y - 25.0
	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, score_top),
		"SCORE",
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		10,
		COLOR_MUTED_TEXT
	)
	draw_string(
		PIXEL_FONT,
		Vector2(col_rect.position.x, col_rect.end.y - 9.0),
		"%d" % score,
		HORIZONTAL_ALIGNMENT_CENTER,
		col_rect.size.x,
		12,
		COLOR_PARCHMENT_TEXT
	)


func _draw_conduit_gauge(accent: Color) -> void:
	var gauge_top := maxf(basin_rect.end.y + 12.0, size.y - 84.0)
	var gauge_rect := Rect2(22.0, gauge_top, size.x - 44.0, 20.0)
	var track_rect := Rect2(gauge_rect.position.x + 12.0, gauge_rect.position.y + 4.0, gauge_rect.size.x - 24.0, 12.0)

	# Sculpted brass end-caps flanking the crystal conduit vial.
	draw_rect(Rect2(gauge_rect.position.x, gauge_rect.position.y + 2.0, 12.0, 16.0), COLOR_BRASS_DARK)
	draw_rect(Rect2(gauge_rect.position.x + 2.0, gauge_rect.position.y + 4.0, 8.0, 12.0), COLOR_BRASS_MID)
	draw_rect(Rect2(gauge_rect.end.x - 12.0, gauge_rect.position.y + 2.0, 12.0, 16.0), COLOR_BRASS_DARK)
	draw_rect(Rect2(gauge_rect.end.x - 10.0, gauge_rect.position.y + 4.0, 8.0, 12.0), COLOR_BRASS_MID)
	_draw_diamond(Vector2(gauge_rect.position.x + 6.0, gauge_rect.get_center().y), 3.0, accent)
	_draw_diamond(Vector2(gauge_rect.end.x - 6.0, gauge_rect.get_center().y), 3.0, accent)

	# Dark obsidian vial cavity.
	draw_rect(track_rect.grow(1.0), COLOR_BRASS_MID.lerp(accent, clampf(stabilization_flash * 0.7 + awakening_flourish * 0.85, 0.0, 0.9)), false, 1.0)
	draw_rect(track_rect, Color(0.035, 0.055, 0.08, 0.98))

	# Liquid aether fill with smooth chromatic harmony ramp & moving shimmer highlight.
	var fill_ratio := clampf(display_concentration_ratio, 0.0, 1.0)
	if stabilization_flash > 0.15:
		fill_ratio = maxf(fill_ratio, stabilization_flash)
	var fill_w := floorf(track_rect.size.x * fill_ratio)
	if fill_w >= 1.0:
		var fill_rect := Rect2(track_rect.position, Vector2(fill_w, track_rect.size.y))
		var base_fill := Color(0.18, 0.56, 0.92, 1.0).lerp(COLOR_HARMONY, fill_ratio)
		if fill_ratio > 0.72:
			base_fill = base_fill.lerp(COLOR_HARMONY_GOLD, (fill_ratio - 0.72) / 0.28 * 0.55)
		if zone_name == &"warning":
			base_fill = base_fill.lerp(COLOR_WARNING, 0.45)
		elif zone_name == &"failure":
			base_fill = base_fill.lerp(COLOR_FAILURE, 0.65)
		if stabilization_flash > 0.05 or awakening_flourish > 0.05:
			base_fill = base_fill.lerp(COLOR_AWAKENING.lightened(0.35), maxf(stabilization_flash, awakening_flourish))

		draw_rect(fill_rect, base_fill)
		# Crisp specular highlight along top edge and deep shadow along bottom edge.
		draw_rect(Rect2(fill_rect.position, Vector2(fill_w, 2.0)), base_fill.lightened(0.36))
		draw_rect(Rect2(fill_rect.position + Vector2(0.0, fill_rect.size.y - 2.0), Vector2(fill_w, 2.0)), base_fill.darkened(0.34))

		# Subtle traveling harmonic shimmer band inside the fluid.
		var shimmer_u := fposmod(elapsed_time * 0.55, 1.25) - 0.15
		var shimmer_x := track_rect.position.x + shimmer_u * track_rect.size.x
		if shimmer_x > track_rect.position.x and shimmer_x < fill_rect.end.x - 4.0:
			var shimmer_w := minf(26.0, fill_rect.end.x - shimmer_x)
			draw_rect(
				Rect2(shimmer_x, track_rect.position.y + 1.0, shimmer_w, track_rect.size.y - 2.0),
				Color(1.0, 0.98, 0.88, 0.18 + harmony_level * 0.16)
			)

		# Bright glowing meniscus edge at the front of the fill.
		draw_rect(
			Rect2(fill_rect.end.x - 2.0, track_rect.position.y, 2.0, track_rect.size.y),
			Color(0.95, 1.0, 0.98, 0.92)
		)

	# Engraved glass specular reflection & quarter-notches.
	draw_line(
		Vector2(track_rect.position.x + 2.0, track_rect.position.y + 2.0),
		Vector2(track_rect.end.x - 2.0, track_rect.position.y + 2.0),
		Color(1.0, 1.0, 1.0, 0.08),
		1.0
	)
	for tick_index: int in [1, 2, 3]:
		var tick_x := floorf(track_rect.position.x + track_rect.size.x * (float(tick_index) / 4.0))
		draw_line(
			Vector2(tick_x, track_rect.position.y),
			Vector2(tick_x, track_rect.position.y + 3.0),
			Color(0.92, 0.82, 0.56, 0.55),
			1.0
		)
		draw_line(
			Vector2(tick_x, track_rect.end.y - 3.0),
			Vector2(tick_x, track_rect.end.y),
			Color(0.92, 0.82, 0.56, 0.55),
			1.0
		)

	# Concise dynamic focus whisper centered beneath the conduit.
	var status_y := gauge_rect.end.y + 16.0
	var status_color := COLOR_PARCHMENT_TEXT
	if awakening_flourish > 0.08:
		status_color = COLOR_AWAKENING.lightened(0.28)
	elif stabilization_flash > 0.08:
		status_color = COLOR_HARMONY_GOLD
	elif zone_name == &"failure":
		status_color = COLOR_FAILURE.lightened(0.2)
	elif zone_name == &"warning":
		status_color = COLOR_WARNING.lightened(0.15)
	elif zone_name == &"perfect":
		status_color = COLOR_HARMONY.lightened(0.25)

	draw_string(
		PIXEL_FONT,
		Vector2(18.0, status_y + 1.0),
		status_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		size.x - 36.0,
		12,
		Color(0.02, 0.03, 0.04, 0.92)
	)
	draw_string(
		PIXEL_FONT,
		Vector2(18.0, status_y),
		status_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		size.x - 36.0,
		12,
		status_color
	)


func _draw_footer_trim() -> void:
	var bar_rect := Rect2(14.0, size.y - 26.0, size.x - 28.0, 18.0)
	draw_line(
		Vector2(bar_rect.position.x, bar_rect.position.y),
		Vector2(bar_rect.end.x, bar_rect.position.y),
		COLOR_BRASS_DARK,
		1.0
	)
	var hint_text := (
		"[Z] Continue immediately   •   [Arrows / Stick] Counter the drift"
		if resetting
		else "[Arrows / Stick] Steady the orb   •   Hold the bright center to seal mana"
	)
	draw_string(
		PIXEL_FONT,
		Vector2(bar_rect.position.x, bar_rect.position.y + 13.0),
		hint_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		bar_rect.size.x,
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


func _draw_diamond_outline(center: Vector2, radius: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
		center + Vector2(0.0, -radius),
	])
	draw_polyline(pts, color, width, false)
