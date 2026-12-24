class_name CharacterPaletteProfile
extends Resource

## Data-driven color-zone, Light->Mid->Shadow ramp, and curated RPG preset profile
## for a customizable character. Source colors are sampled directly from each
## character's pixel-art PNG sprite sheets and organized from brightest (Light)
## to darkest (Shadow) so skin tones and ink outlines stay 100% crisp while
## shadows harmonize consistently with the light or follow player shadow controls.

const ZONE_HAIR: StringName = &"hair"
const ZONE_OUTFIT_PRIMARY: StringName = &"outfit_primary"
const ZONE_OUTFIT_SECONDARY: StringName = &"outfit_secondary"
const ZONE_ACCENT: StringName = &"accent"

const MAX_ZONES: int = 4
const MAX_SOURCE_COLORS_PER_ZONE: int = 4

const MODE_OFF: int = 0
const MODE_HSV_SHIFT: int = 1
const MODE_TARGET_RECOLOR: int = 2

const SHADOW_MODE_OFF: int = 0
const SHADOW_MODE_LIGHT_SYNC: int = 1
const SHADOW_MODE_CUSTOM: int = 2

const DEFAULT_SHADOW_COLOR := Color("#2D274C")
const DEFAULT_SHADOW_STRENGTH: float = 0.54
const DEFAULT_LIGHT_KEY_COLOR := Color("#FFF6E2")

const SHADOW_SWATCHES: Array[Dictionary] = [
	{"name": "Twilight Indigo", "color": Color("#2D274C")},
	{"name": "Deep Plum", "color": Color("#462248")},
	{"name": "Warm Umber", "color": Color("#4A2A1C")},
	{"name": "Forest Shade", "color": Color("#1D3B32")},
	{"name": "Abyssal Navy", "color": Color("#1A2E52")},
	{"name": "Crimson Shade", "color": Color("#521E2E")},
	{"name": "Slate Charcoal", "color": Color("#282D38")},
	{"name": "Arcane Violet", "color": Color("#3B266E")},
]

const LIGHT_PREVIEW_PRESETS: Array[Dictionary] = [
	{"id": &"day", "label": "SUN", "title": "Sunlit Day", "color": Color("#FFF6E2")},
	{"id": &"dusk", "label": "DUSK", "title": "Golden Dusk", "color": Color("#FFB27A")},
	{"id": &"night", "label": "MOON", "title": "Moonlit Night", "color": Color("#8AB2FF")},
	{"id": &"torch", "label": "FIRE", "title": "Hearth Torch", "color": Color("#FFCE6B")},
]

@export var character_id: StringName = &""
@export var display_name: String = ""
@export var subtitle: String = ""
## Each zone dict (source_colors strictly ordered Light -> Mid -> Shadow):
## { "id": StringName, "label": String, "source_colors": Array[Color],
##   "ref_color": Color, "tolerance": float, "achromatic": bool }
@export var zones: Array[Dictionary] = []
## Each preset dict:
## { "id": StringName, "name": String, "swatches": Array[Color],
##   "zones": Dictionary, "shadow": Dictionary (optional) }
@export var presets: Array[Dictionary] = []


func get_zone_count() -> int:
	return mini(zones.size(), MAX_ZONES)


func get_zone_by_index(index: int) -> Dictionary:
	if index < 0 or index >= zones.size():
		return {}
	return zones[index]


func get_zone_by_id(zone_id: StringName) -> Dictionary:
	for zone: Dictionary in zones:
		if StringName(zone.get("id", &"")) == zone_id:
			return zone
	return {}


func get_zone_index(zone_id: StringName) -> int:
	for i in range(mini(zones.size(), MAX_ZONES)):
		if StringName(zones[i].get("id", &"")) == zone_id:
			return i
	return -1


func get_preset_by_id(preset_id: StringName) -> Dictionary:
	for preset: Dictionary in presets:
		if StringName(preset.get("id", &"")) == preset_id:
			return preset
	return {}


func build_default_state() -> Dictionary:
	var zone_states: Dictionary = {}
	for i in range(mini(zones.size(), MAX_ZONES)):
		var zone_id := String(zones[i].get("id", "zone_%d" % i))
		zone_states[zone_id] = make_default_zone_state()
	return {
		"preset_id": "default",
		"zones": zone_states,
		"shadow": make_default_shadow_state(),
	}


func build_preset_state(preset_id: StringName) -> Dictionary:
	var state := build_default_state()
	var preset := get_preset_by_id(preset_id)
	if preset.is_empty():
		return state
	state["preset_id"] = String(preset.get("id", "default"))
	var preset_zones: Dictionary = preset.get("zones", {})
	var target_zones: Dictionary = state["zones"]
	for raw_key in preset_zones.keys():
		var key := String(raw_key)
		if not target_zones.has(key):
			continue
		var entry = preset_zones[raw_key]
		if entry is Dictionary:
			target_zones[key] = normalize_zone_state(entry as Dictionary)
	var preset_shadow = preset.get("shadow", null)
	if preset_shadow is Dictionary and not (preset_shadow as Dictionary).is_empty():
		state["shadow"] = normalize_shadow_state(preset_shadow as Dictionary)
	return state


static func make_default_zone_state() -> Dictionary:
	return {
		"mode": MODE_OFF,
		"hue": 0.0,
		"saturation": 0.0,
		"brightness": 0.0,
		"target_color": Color(0.0, 0.0, 0.0, 0.0),
	}


static func make_default_shadow_state() -> Dictionary:
	return {
		"mode": SHADOW_MODE_LIGHT_SYNC,
		"color": DEFAULT_SHADOW_COLOR,
		"strength": DEFAULT_SHADOW_STRENGTH,
		"hue": 0.0,
		"saturation": 0.0,
	}


static func make_shadow_state(
	mode: int = SHADOW_MODE_LIGHT_SYNC,
	color: Color = DEFAULT_SHADOW_COLOR,
	strength: float = DEFAULT_SHADOW_STRENGTH,
	hue: float = 0.0,
	saturation: float = 0.0
) -> Dictionary:
	return {
		"mode": clampi(mode, SHADOW_MODE_OFF, SHADOW_MODE_CUSTOM),
		"color": Color(color.r, color.g, color.b, 1.0),
		"strength": clampf(strength, 0.0, 1.0),
		"hue": clampf(hue, -0.5, 0.5),
		"saturation": clampf(saturation, -1.0, 1.0),
	}


static func normalize_shadow_state(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return make_default_shadow_state()
	var mode := clampi(int(raw.get("mode", SHADOW_MODE_LIGHT_SYNC)), SHADOW_MODE_OFF, SHADOW_MODE_CUSTOM)
	var strength := clampf(float(raw.get("strength", DEFAULT_SHADOW_STRENGTH)), 0.0, 1.0)
	var hue := clampf(float(raw.get("hue", 0.0)), -0.5, 0.5)
	var sat := clampf(float(raw.get("saturation", 0.0)), -1.0, 1.0)
	var col := DEFAULT_SHADOW_COLOR
	var raw_col = raw.get("color", null)
	if raw_col is Color:
		var c := raw_col as Color
		col = Color(c.r, c.g, c.b, 1.0)
	elif raw_col is String and not String(raw_col).is_empty():
		var parsed := Color.from_string(String(raw_col), DEFAULT_SHADOW_COLOR)
		col = Color(parsed.r, parsed.g, parsed.b, 1.0)
	elif raw_col is Dictionary:
		var cd := raw_col as Dictionary
		col = Color(
			clampf(float(cd.get("r", DEFAULT_SHADOW_COLOR.r)), 0.0, 1.0),
			clampf(float(cd.get("g", DEFAULT_SHADOW_COLOR.g)), 0.0, 1.0),
			clampf(float(cd.get("b", DEFAULT_SHADOW_COLOR.b)), 0.0, 1.0),
			1.0
		)
	return {
		"mode": mode,
		"color": col,
		"strength": strength,
		"hue": hue,
		"saturation": sat,
	}


static func is_shadow_state_modified(shadow_state: Dictionary) -> bool:
	var norm := normalize_shadow_state(shadow_state)
	var mode := int(norm.get("mode", SHADOW_MODE_LIGHT_SYNC))
	if mode != SHADOW_MODE_LIGHT_SYNC:
		return true
	if absf(float(norm.get("strength", DEFAULT_SHADOW_STRENGTH)) - DEFAULT_SHADOW_STRENGTH) > 0.01:
		return true
	if absf(float(norm.get("hue", 0.0))) > 0.005:
		return true
	if absf(float(norm.get("saturation", 0.0))) > 0.005:
		return true
	return false


static func make_target_zone_state(
	target: Color,
	strength: float = 1.0,
	hue: float = 0.0,
	saturation: float = 0.0,
	brightness: float = 0.0
) -> Dictionary:
	var col := Color(target.r, target.g, target.b, clampf(strength, 0.0, 1.0))
	return {
		"mode": MODE_TARGET_RECOLOR if col.a > 0.001 else MODE_OFF,
		"hue": clampf(hue, -0.5, 0.5),
		"saturation": clampf(saturation, -1.0, 1.0),
		"brightness": clampf(brightness, -1.0, 1.0),
		"target_color": col,
	}


static func make_hsv_zone_state(hue: float, saturation: float, brightness: float) -> Dictionary:
	var h := clampf(hue, -0.5, 0.5)
	var s := clampf(saturation, -1.0, 1.0)
	var v := clampf(brightness, -1.0, 1.0)
	var active := absf(h) > 0.001 or absf(s) > 0.001 or absf(v) > 0.001
	return {
		"mode": MODE_HSV_SHIFT if active else MODE_OFF,
		"hue": h,
		"saturation": s,
		"brightness": v,
		"target_color": Color(0.0, 0.0, 0.0, 0.0),
	}


static func normalize_zone_state(raw: Dictionary) -> Dictionary:
	var mode := clampi(int(raw.get("mode", MODE_OFF)), MODE_OFF, MODE_TARGET_RECOLOR)
	var hue := clampf(float(raw.get("hue", 0.0)), -0.5, 0.5)
	var sat := clampf(float(raw.get("saturation", 0.0)), -1.0, 1.0)
	var val := clampf(float(raw.get("brightness", 0.0)), -1.0, 1.0)
	var target := Color(0.0, 0.0, 0.0, 0.0)
	var raw_target = raw.get("target_color", null)
	if raw_target is Color:
		target = raw_target as Color
	elif raw_target is String and not String(raw_target).is_empty():
		target = Color.from_string(String(raw_target), Color(0.0, 0.0, 0.0, 0.0))
	elif raw_target is Dictionary:
		var td := raw_target as Dictionary
		target = Color(
			clampf(float(td.get("r", 0.0)), 0.0, 1.0),
			clampf(float(td.get("g", 0.0)), 0.0, 1.0),
			clampf(float(td.get("b", 0.0)), 0.0, 1.0),
			clampf(float(td.get("a", 0.0)), 0.0, 1.0)
		)
	if mode == MODE_TARGET_RECOLOR and target.a <= 0.001:
		mode = MODE_HSV_SHIFT if (absf(hue) > 0.001 or absf(sat) > 0.001 or absf(val) > 0.001) else MODE_OFF
	if mode == MODE_HSV_SHIFT and absf(hue) <= 0.001 and absf(sat) <= 0.001 and absf(val) <= 0.001:
		mode = MODE_OFF
	return {
		"mode": mode,
		"hue": hue,
		"saturation": sat,
		"brightness": val,
		"target_color": target,
	}


static func is_zone_state_modified(zone_state: Dictionary) -> bool:
	var norm := normalize_zone_state(zone_state)
	return int(norm.get("mode", MODE_OFF)) != MODE_OFF


static func get_color_luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


static func get_zone_ref_color(zone_def: Dictionary) -> Color:
	var ref_val = zone_def.get("ref_color", null)
	if ref_val is Color:
		return ref_val as Color
	var src: Array = zone_def.get("source_colors", [])
	if not src.is_empty() and src[0] is Color:
		return src[0] as Color
	return Color(0.5, 0.5, 0.5, 1.0)


static func get_zone_luma_bounds(zone_def: Dictionary) -> Vector4:
	var src: Array = zone_def.get("source_colors", [])
	if src.is_empty():
		return Vector4(0.15, 0.85, 0.5, 0.0)
	var min_luma := 1.0
	var max_luma := 0.0
	for item in src:
		if item is Color:
			var l := get_color_luma(item as Color)
			min_luma = minf(min_luma, l)
			max_luma = maxf(max_luma, l)
	var ref_col := get_zone_ref_color(zone_def)
	var ref_luma := get_color_luma(ref_col)
	if max_luma - min_luma < 0.04:
		min_luma = maxf(ref_luma - 0.18, 0.02)
		max_luma = minf(ref_luma + 0.18, 0.98)
	return Vector4(min_luma, max_luma, ref_luma, 1.0)


static func compute_consistent_shadow_color(
	light_color: Color = DEFAULT_LIGHT_KEY_COLOR,
	hue_offset: float = 0.0,
	sat_offset: float = 0.0
) -> Color:
	## Mirrors `derive_light_consistent_shadow()` in character_palette_fx.gdshader:
	## Maps warm light -> cool twilight indigo/plum shadows, cool light -> deep
	## warm-slate/violet shadows so all zones stay cohesive under any light.
	var lh := light_color.h
	var ls := light_color.s
	var warmth := clampf((light_color.r - light_color.b) * 0.5 + 0.5, 0.0, 1.0)
	var base_shadow_h := fposmod(lerpf(0.68, 0.72, warmth) + (lh - 0.11) * 0.12 * ls, 1.0)
	var out_h := fposmod(base_shadow_h + hue_offset, 1.0)
	var base_s := clampf(lerpf(0.36, 0.52, warmth) + ls * 0.14, 0.24, 0.76)
	var out_s := clampf(base_s + sat_offset * 0.55, 0.0, 0.92)
	var out_v := clampf(lerpf(0.24, 0.34, warmth), 0.18, 0.42)
	return Color.from_hsv(out_h, out_s, out_v, 1.0)


static func resolve_effective_shadow_color(
	shadow_state: Dictionary,
	light_color: Color = DEFAULT_LIGHT_KEY_COLOR
) -> Color:
	var norm := normalize_shadow_state(shadow_state)
	var mode := int(norm.get("mode", SHADOW_MODE_LIGHT_SYNC))
	var hue := float(norm.get("hue", 0.0))
	var sat := float(norm.get("saturation", 0.0))
	if mode == SHADOW_MODE_CUSTOM:
		var base_col: Color = norm.get("color", DEFAULT_SHADOW_COLOR) as Color
		var h := fposmod(base_col.h + hue, 1.0)
		var s := clampf(base_col.s + sat * 0.65, 0.0, 0.96)
		var v := clampf(base_col.v, 0.12, 0.52)
		return Color.from_hsv(h, s, v, 1.0)
	return compute_consistent_shadow_color(light_color, hue, sat)


static func compute_zone_ramp_preview(
	zone_def: Dictionary,
	zone_state: Dictionary,
	shadow_state: Dictionary,
	light_color: Color = DEFAULT_LIGHT_KEY_COLOR
) -> Dictionary:
	## Computes organized Light -> Mid -> Shadow preview swatches matching the
	## shader output for the selected zone so players see exact color harmony.
	var src: Array = zone_def.get("source_colors", [])
	var ref_col := get_zone_ref_color(zone_def)
	var light_src: Color = src[0] as Color if not src.is_empty() and src[0] is Color else ref_col
	var shadow_src: Color = src[src.size() - 1] as Color if not src.is_empty() and src[src.size() - 1] is Color else ref_col.darkened(0.4)
	var mid_src: Color = ref_col
	var norm_zone := normalize_zone_state(zone_state)
	var norm_shadow := normalize_shadow_state(shadow_state)
	var eff_shadow := resolve_effective_shadow_color(norm_shadow, light_color)
	var s_mode := int(norm_shadow.get("mode", SHADOW_MODE_LIGHT_SYNC))
	var s_str := float(norm_shadow.get("strength", DEFAULT_SHADOW_STRENGTH))

	var bounds := get_zone_luma_bounds(zone_def)
	var mid_t := clampf((bounds.z - bounds.x) / maxf(bounds.y - bounds.x, 0.06), 0.0, 1.0)
	var out_light := _preview_zone_pixel(light_src, ref_col, norm_zone, 1.0, eff_shadow, s_mode, s_str, light_color, bounds)
	var out_mid := _preview_zone_pixel(mid_src, ref_col, norm_zone, mid_t, eff_shadow, s_mode, s_str, light_color, bounds)
	var out_shadow := _preview_zone_pixel(shadow_src, ref_col, norm_zone, 0.0, eff_shadow, s_mode, s_str, light_color, bounds)
	return {
		"light": out_light,
		"mid": out_mid,
		"shadow": out_shadow,
		"shadow_tint": eff_shadow,
	}


static func _preview_zone_pixel(
	src_col: Color,
	_ref_col: Color,
	norm_zone: Dictionary,
	light_t: float,
	eff_shadow: Color,
	shadow_mode: int,
	shadow_strength: float,
	light_color: Color,
	zone_bounds: Vector4 = Vector4(0.15, 0.85, 0.5, 1.0)
) -> Color:
	var mode := int(norm_zone.get("mode", MODE_OFF))
	var out_col := src_col
	var clamped_t := clampf(light_t, 0.0, 1.0)
	var min_luma := zone_bounds.x
	var max_luma := zone_bounds.y
	var ref_luma := zone_bounds.z
	var ref_t := clampf((ref_luma - min_luma) / maxf(max_luma - min_luma, 0.06), 0.0, 1.0)

	if mode == MODE_TARGET_RECOLOR:
		var tgt: Color = norm_zone.get("target_color", Color.WHITE) as Color
		var h_shift := float(norm_zone.get("hue", 0.0))
		var s_shift := float(norm_zone.get("saturation", 0.0))
		var v_shift := float(norm_zone.get("brightness", 0.0))
		var out_h := fposmod(tgt.h + h_shift, 1.0)
		var base_s := tgt.s
		var base_v := tgt.v
		var out_s := base_s
		var out_v := base_v
		if clamped_t > ref_t + 0.001:
			var hi_t := clampf((clamped_t - ref_t) / maxf(1.0 - ref_t, 0.08), 0.0, 1.0)
			var hi_cap := minf(maxf(base_v + 0.20, lerpf(base_v, 1.0, 0.60)), 1.0)
			out_v = lerpf(base_v, hi_cap, hi_t)
			out_s = base_s * lerpf(1.0, 0.56, hi_t)
		else:
			var lo_t := clampf(clamped_t / maxf(ref_t, 0.08), 0.0, 1.0)
			var natural_floor := clampf(min_luma / maxf(ref_luma, 0.08), 0.16, 0.62)
			out_v = base_v * lerpf(natural_floor, 1.0, pow(lo_t, 0.92))
			out_s = clampf(base_s * lerpf(1.16, 1.0, lo_t), 0.0, 1.0)

		if s_shift >= 0.0:
			out_s = clampf(out_s + s_shift * (1.0 - out_s * 0.4), 0.0, 1.0)
		else:
			out_s *= clampf(1.0 + s_shift, 0.0, 1.0)
		if v_shift >= 0.0:
			out_v = clampf(out_v * (1.0 + v_shift * 0.72) + v_shift * 0.18 * (0.35 + 0.65 * clamped_t), 0.03, 1.0)
		else:
			out_v = clampf(out_v * clampf(1.0 + v_shift * 0.80, 0.14, 1.0), 0.02, 1.0)
		out_col = src_col.lerp(Color.from_hsv(out_h, out_s, out_v, 1.0), clampf(tgt.a, 0.0, 1.0))
	elif mode == MODE_HSV_SHIFT:
		var h_shift := float(norm_zone.get("hue", 0.0))
		var s_shift := float(norm_zone.get("saturation", 0.0))
		var v_shift := float(norm_zone.get("brightness", 0.0))
		var out_h := fposmod(src_col.h + h_shift, 1.0)
		var out_s := src_col.s
		if src_col.s < 0.08:
			out_h = fposmod(h_shift, 1.0)
			var auto_sat := 0.44 if (absf(h_shift) > 0.005 and s_shift >= -0.01) else 0.0
			out_s = clampf(auto_sat + s_shift * 0.85, 0.0, 1.0)
		else:
			out_s = clampf(src_col.s + s_shift * (1.0 - src_col.s * 0.35), 0.0, 1.0) if s_shift >= 0.0 else src_col.s * clampf(1.0 + s_shift, 0.0, 1.0)
		var out_v := clampf(src_col.v * (1.0 + v_shift * 0.85) + v_shift * 0.20 * (0.35 + 0.65 * clamped_t), 0.03, 1.0) if v_shift >= 0.0 else clampf(src_col.v * clampf(1.0 + v_shift * 0.85, 0.14, 1.0), 0.02, 1.0)
		out_col = Color.from_hsv(out_h, out_s, out_v, 1.0)

	if shadow_mode != SHADOW_MODE_OFF and shadow_strength > 0.001:
		out_col = _apply_consistent_shadow_cpu(out_col, clamped_t, eff_shadow, shadow_strength, light_color)
	return Color(clampf(out_col.r, 0.0, 1.0), clampf(out_col.g, 0.0, 1.0), clampf(out_col.b, 0.0, 1.0), 1.0)


static func _apply_consistent_shadow_cpu(
	col: Color,
	light_t: float,
	eff_shadow: Color,
	strength: float,
	light_color: Color
) -> Color:
	var clamped_t := clampf(light_t, 0.0, 1.0)
	var s_amt := clampf(strength, 0.0, 1.0)
	var shadow_w := pow(1.0 - clamped_t, 1.25) * s_amt
	var light_w := pow(clamped_t, 1.35) * s_amt
	var shd_dh := fposmod(eff_shadow.h - col.h + 0.5, 1.0) - 0.5
	var lgt_dh := fposmod(light_color.h - col.h + 0.5, 1.0) - 0.5
	var hue_pull := shadow_w * lerpf(0.68, 0.92, clampf(1.0 - col.s, 0.0, 1.0))
	var out_h := fposmod(col.h + shd_dh * hue_pull + lgt_dh * (light_w * 0.14 * light_color.s), 1.0)
	var target_shd_s := clampf(lerpf(col.s, maxf(eff_shadow.s, col.s * 0.85), 0.72), 0.0, 0.96)
	var out_s := lerpf(col.s, target_shd_s, shadow_w)
	var darken_factor := lerpf(1.0, lerpf(0.76, 0.90, clampf(eff_shadow.v * 2.0, 0.0, 1.0)), shadow_w)
	var lift_factor := lerpf(1.0, 1.06, light_w * 0.45)
	var out_v := clampf(col.v * darken_factor * lift_factor, 0.02, 1.0)
	return Color.from_hsv(out_h, out_s, out_v, 1.0)


static func compute_harmonized_outline_color(
	src_luma: float,
	shadow_state: Dictionary,
	light_color: Color = DEFAULT_LIGHT_KEY_COLOR
) -> Color:
	## Mirrors the shader's universal outline shadow-harmony rule: dark ink &
	## border outlines stay strictly darker than all area shadows while sharing
	## the same consistent shadow hue.
	var norm_shadow := normalize_shadow_state(shadow_state)
	var mode := int(norm_shadow.get("mode", SHADOW_MODE_LIGHT_SYNC))
	var strength := float(norm_shadow.get("strength", DEFAULT_SHADOW_STRENGTH))
	var base_col := Color(src_luma, src_luma, src_luma, 1.0)
	if mode == SHADOW_MODE_OFF or strength <= 0.001:
		return base_col
	var eff_shadow := resolve_effective_shadow_color(norm_shadow, light_color)
	var outline_v := clampf(maxf(src_luma * 1.12, 0.055), 0.055, 0.165)
	var outline_s := clampf(eff_shadow.s * 0.85, 0.14, 0.74)
	var ink := Color.from_hsv(eff_shadow.h, outline_s, outline_v, 1.0)
	var ink_mix := clampf(strength * (0.88 if mode == SHADOW_MODE_CUSTOM else 0.68), 0.0, 0.90)
	return base_col.lerp(ink, ink_mix)


static func build_builtin_profiles() -> Dictionary:
	return {
		&"player": _build_player_profile(),
		&"mom": _build_mom_profile(),
		&"dad": _build_dad_profile(),
		&"maid": _build_maid_profile(),
	}


static func get_builtin_character_order() -> Array[StringName]:
	return [&"player", &"mom", &"dad", &"maid"]


static func _build_player_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"player"
	profile.display_name = "Hero"
	profile.subtitle = "Adventurer & Mage"
	# Exact colors sampled from player sprite sheets, organized Light -> Mid -> Shadow.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair",
			"source_colors": [
				Color("#FFF392"), # Highlight
				Color("#FFA200"), # Midtone
				Color("#B7772C"), # Warm Shade
				Color("#C37100"), # Deep Shadow
			],
			"ref_color": Color("#FFA200"),
			"tolerance": 0.068,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Tunic",
			"source_colors": [
				Color("#EBEBEB"), # Lit Tunic
				Color("#B2B2B2"), # Soft Mid
				Color("#A2A2A2"), # Tunic Shadow (neck/sleeve/hem)
				Color("#797979"), # Deep Collar Fold
			],
			"ref_color": Color("#EBEBEB"),
			"tolerance": 0.068,
			"achromatic": true,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Shorts",
			"source_colors": [
				Color("#794100"), # Lit Shorts
				Color("#402200"), # Shorts Shadow
				Color("#210A00"), # Shorts Outline / Deep Shadow
			],
			"ref_color": Color("#794100"),
			"tolerance": 0.062,
			"achromatic": false,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Skin",
			"source_colors": [
				Color("#FFDBA2"), # Lit Skin
				Color("#F1C476"), # Warm Mid Skin
				Color("#D6AC69"), # Skin Shadow
				Color("#735C38"), # Skin Sel-Out Outline
			],
			"ref_color": Color("#FFDBA2"),
			"tolerance": 0.078,
			"achromatic": false,
		},
	]
	profile.presets = [
		{
			"id": &"default",
			"name": "Sunlit Classic",
			"swatches": [Color("#FFA200"), Color("#EBEBEB"), Color("#794100"), Color("#2D274C")],
			"zones": {},
		},
		{
			"id": &"cobalt_mage",
			"name": "Cobalt Mage",
			"swatches": [Color("#B8DCFF"), Color("#3D67C9"), Color("#2A3458"), Color("#1E2852")],
			"zones": {
				"hair": make_target_zone_state(Color("#B8DCFF")),
				"outfit_primary": make_target_zone_state(Color("#3D67C9")),
				"outfit_secondary": make_target_zone_state(Color("#2A3458")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1E2852"), 0.56),
		},
		{
			"id": &"verdant_ranger",
			"name": "Verdant Ranger",
			"swatches": [Color("#9E4B20"), Color("#3C7A4B"), Color("#3B4D2B"), Color("#1D3B32")],
			"zones": {
				"hair": make_target_zone_state(Color("#9E4B20")),
				"outfit_primary": make_target_zone_state(Color("#3C7A4B")),
				"outfit_secondary": make_target_zone_state(Color("#3B4D2B")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1D3B32"), 0.54),
		},
		{
			"id": &"ember_vanguard",
			"name": "Ember Vanguard",
			"swatches": [Color("#F2C96B"), Color("#B82D34"), Color("#383238"), Color("#462248")],
			"zones": {
				"hair": make_target_zone_state(Color("#F2C96B")),
				"outfit_primary": make_target_zone_state(Color("#B82D34")),
				"outfit_secondary": make_target_zone_state(Color("#383238")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#462248"), 0.56),
		},
		{
			"id": &"twilight_blade",
			"name": "Twilight Blade",
			"swatches": [Color("#8A5CD4"), Color("#434868"), Color("#23253A"), Color("#3B266E")],
			"zones": {
				"hair": make_target_zone_state(Color("#8A5CD4")),
				"outfit_primary": make_target_zone_state(Color("#434868")),
				"outfit_secondary": make_target_zone_state(Color("#23253A")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#3B266E"), 0.62),
		},
	]
	return profile


static func _build_mom_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"mom"
	profile.display_name = "Mom"
	profile.subtitle = "Hearth & Magic Tutor"
	# Exact colors sampled from Mom sprite sheets, organized Light -> Mid -> Shadow.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair",
			"source_colors": [
				Color("#FFF392"), # Highlight
				Color("#EBD320"), # Midtone
				Color("#FFA200"), # Shadow
			],
			"ref_color": Color("#EBD320"),
			"tolerance": 0.068,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Dress",
			"source_colors": [
				Color("#A23000"), # Light
				Color("#B21030"), # Midtone
				Color("#800E25"), # Shadow
			],
			"ref_color": Color("#A23000"),
			"tolerance": 0.072,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Boots",
			"source_colors": [
				Color("#C37100"), # Highlight
				Color("#794100"), # Midtone
				Color("#402200"), # Shade
				Color("#210A00"), # Deep Shadow
			],
			"ref_color": Color("#794100"),
			"tolerance": 0.062,
			"achromatic": false,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Eyes & Charm",
			"source_colors": [
				Color("#92D3FF"), # Light
				Color("#71F341"), # Bright Charm
				Color("#2800BA"), # Mid
				Color("#2000B2"), # Shadow
			],
			"ref_color": Color("#92D3FF"),
			"tolerance": 0.085,
			"achromatic": false,
		},
	]
	profile.presets = [
		{
			"id": &"default",
			"name": "Hearthside",
			"swatches": [Color("#EBD320"), Color("#A23000"), Color("#794100"), Color("#92D3FF")],
			"zones": {},
		},
		{
			"id": &"emerald_sage",
			"name": "Emerald Sage",
			"swatches": [Color("#D47B2A"), Color("#237854"), Color("#3C2B22"), Color("#5CE6B0")],
			"zones": {
				"hair": make_target_zone_state(Color("#D47B2A")),
				"outfit_primary": make_target_zone_state(Color("#237854")),
				"outfit_secondary": make_target_zone_state(Color("#3C2B22")),
				"accent": make_target_zone_state(Color("#5CE6B0")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1D3B32"), 0.54),
		},
		{
			"id": &"moonlit_plum",
			"name": "Moonlit Plum",
			"swatches": [Color("#DFDFE8"), Color("#6F2A6B"), Color("#2C2B3B"), Color("#C49EFF")],
			"zones": {
				"hair": make_target_zone_state(Color("#DFDFE8")),
				"outfit_primary": make_target_zone_state(Color("#6F2A6B")),
				"outfit_secondary": make_target_zone_state(Color("#2C2B3B")),
				"accent": make_target_zone_state(Color("#C49EFF")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#462248"), 0.58),
		},
		{
			"id": &"coastal_azure",
			"name": "Coastal Azure",
			"swatches": [Color("#F5E28C"), Color("#1E6B96"), Color("#8C6239"), Color("#70F0D8")],
			"zones": {
				"hair": make_target_zone_state(Color("#F5E28C")),
				"outfit_primary": make_target_zone_state(Color("#1E6B96")),
				"outfit_secondary": make_target_zone_state(Color("#8C6239")),
				"accent": make_target_zone_state(Color("#70F0D8")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1A2E52"), 0.54),
		},
		{
			"id": &"rosewood_noble",
			"name": "Rosewood Noble",
			"swatches": [Color("#6E2C24"), Color("#B8385C"), Color("#4D2C1E"), Color("#FFC857")],
			"zones": {
				"hair": make_target_zone_state(Color("#6E2C24")),
				"outfit_primary": make_target_zone_state(Color("#B8385C")),
				"outfit_secondary": make_target_zone_state(Color("#4D2C1E")),
				"accent": make_target_zone_state(Color("#FFC857")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#521E2E"), 0.56),
		},
	]
	return profile


static func _build_dad_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"dad"
	profile.display_name = "Dad"
	profile.subtitle = "Seasoned Swordsman"
	# Exact colors sampled from Dad sprite sheets, organized Light -> Mid -> Shadow.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair & Trousers",
			"source_colors": [
				Color("#C37100"), # Light
				Color("#794100"), # Shadow
			],
			"ref_color": Color("#C37100"),
			"tolerance": 0.065,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Tunic Vest",
			"source_colors": [
				Color("#797979"), # Midtone
			],
			"ref_color": Color("#797979"),
			"tolerance": 0.068,
			"achromatic": true,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Scabbard & Boots",
			"source_colors": [
				Color("#402200"), # Light
				Color("#1B1B1B"), # Shadow
			],
			"ref_color": Color("#402200"),
			"tolerance": 0.058,
			"achromatic": false,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Hilt & Ember",
			"source_colors": [
				Color("#FF7930"), # Highlight
				Color("#E35100"), # Midtone
				Color("#A23000"), # Shadow
			],
			"ref_color": Color("#E35100"),
			"tolerance": 0.075,
			"achromatic": false,
		},
	]
	profile.presets = [
		{
			"id": &"default",
			"name": "Iron Swordsman",
			"swatches": [Color("#C37100"), Color("#797979"), Color("#402200"), Color("#E35100")],
			"zones": {},
		},
		{
			"id": &"frost_warden",
			"name": "Frost Warden",
			"swatches": [Color("#8B9BB0"), Color("#3E5D82"), Color("#272D38"), Color("#4CE0FF")],
			"zones": {
				"hair": make_target_zone_state(Color("#8B9BB0")),
				"outfit_primary": make_target_zone_state(Color("#3E5D82")),
				"outfit_secondary": make_target_zone_state(Color("#272D38")),
				"accent": make_target_zone_state(Color("#4CE0FF")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1A2E52"), 0.56),
		},
		{
			"id": &"obsidian_veteran",
			"name": "Obsidian Veteran",
			"swatches": [Color("#5E4638"), Color("#33353E"), Color("#1F2129"), Color("#E6324B")],
			"zones": {
				"hair": make_target_zone_state(Color("#5E4638")),
				"outfit_primary": make_target_zone_state(Color("#33353E")),
				"outfit_secondary": make_target_zone_state(Color("#1F2129")),
				"accent": make_target_zone_state(Color("#E6324B")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#282D38"), 0.58),
		},
		{
			"id": &"forest_warden",
			"name": "Forest Warden",
			"swatches": [Color("#A66A2C"), Color("#3B6644"), Color("#3E2B1C"), Color("#42D97B")],
			"zones": {
				"hair": make_target_zone_state(Color("#A66A2C")),
				"outfit_primary": make_target_zone_state(Color("#3B6644")),
				"outfit_secondary": make_target_zone_state(Color("#3E2B1C")),
				"accent": make_target_zone_state(Color("#42D97B")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1D3B32"), 0.54),
		},
		{
			"id": &"gilded_champion",
			"name": "Gilded Champion",
			"swatches": [Color("#D99B26"), Color("#7D2638"), Color("#3B2318"), Color("#FFE047")],
			"zones": {
				"hair": make_target_zone_state(Color("#D99B26")),
				"outfit_primary": make_target_zone_state(Color("#7D2638")),
				"outfit_secondary": make_target_zone_state(Color("#3B2318")),
				"accent": make_target_zone_state(Color("#FFE047")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#4A2A1C"), 0.56),
		},
	]
	return profile


static func _build_maid_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"maid"
	profile.display_name = "Maid"
	profile.subtitle = "Household Attendant"
	# Exact colors sampled from Maid sprite sheets, organized Light -> Mid -> Shadow.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair",
			"source_colors": [
				Color("#FFBAEB"), # Highlight
				Color("#BB112B"), # Midtone
				Color("#B21030"), # Shade
				Color("#800E25"), # Deep Shadow
			],
			"ref_color": Color("#B21030"),
			"tolerance": 0.088,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Dress",
			"source_colors": [
				Color("#2D2D2A"), # Light Fold
				Color("#1C1E1B"), # Midtone
				Color("#161816"), # Shadow
				Color("#0E100E"), # Dress Outline
			],
			"ref_color": Color("#1C1E1B"),
			"tolerance": 0.048,
			"achromatic": true,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Apron & Lace",
			"source_colors": [
				Color("#EBEBEB"), # Highlight
				Color("#CCCCCC"), # Light
				Color("#B2B2B2"), # Midtone
				Color("#A2A2A2"), # Shadow
			],
			"ref_color": Color("#EBEBEB"),
			"tolerance": 0.090,
			"achromatic": true,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Eyes & Trim",
			"source_colors": [
				Color("#E0BA5F"), # Highlight
				Color("#797979"), # Midtone
				Color("#585556"), # Shade
				Color("#306141"), # Shadow
			],
			"ref_color": Color("#E0BA5F"),
			"tolerance": 0.048,
			"achromatic": false,
		},
	]
	profile.presets = [
		{
			"id": &"default",
			"name": "Crimson Manor",
			"swatches": [Color("#B21030"), Color("#1B1B1B"), Color("#EBEBEB"), Color("#E0BA5F")],
			"zones": {},
		},
		{
			"id": &"sapphire_parlor",
			"name": "Sapphire Parlor",
			"swatches": [Color("#2C52B8"), Color("#23355E"), Color("#E2EEFF"), Color("#66D4F0")],
			"zones": {
				"hair": make_target_zone_state(Color("#2C52B8")),
				"outfit_primary": make_target_zone_state(Color("#23355E")),
				"outfit_secondary": make_target_zone_state(Color("#E2EEFF")),
				"accent": make_target_zone_state(Color("#66D4F0")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1A2E52"), 0.56),
		},
		{
			"id": &"sakura_tea",
			"name": "Sakura Tea",
			"swatches": [Color("#E86B9B"), Color("#592A47"), Color("#FFF0E6"), Color("#F0B27A")],
			"zones": {
				"hair": make_target_zone_state(Color("#E86B9B")),
				"outfit_primary": make_target_zone_state(Color("#592A47")),
				"outfit_secondary": make_target_zone_state(Color("#FFF0E6")),
				"accent": make_target_zone_state(Color("#F0B27A")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#462248"), 0.54),
		},
		{
			"id": &"emerald_garden",
			"name": "Emerald Garden",
			"swatches": [Color("#B87333"), Color("#204A38"), Color("#E6F5EC"), Color("#5AD18B")],
			"zones": {
				"hair": make_target_zone_state(Color("#B87333")),
				"outfit_primary": make_target_zone_state(Color("#204A38")),
				"outfit_secondary": make_target_zone_state(Color("#E6F5EC")),
				"accent": make_target_zone_state(Color("#5AD18B")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#1D3B32"), 0.54),
		},
		{
			"id": &"starlight_velvet",
			"name": "Starlight Velvet",
			"swatches": [Color("#B8A4E6"), Color("#2F274D"), Color("#EEEBFF"), Color("#F5D061")],
			"zones": {
				"hair": make_target_zone_state(Color("#B8A4E6")),
				"outfit_primary": make_target_zone_state(Color("#2F274D")),
				"outfit_secondary": make_target_zone_state(Color("#EEEBFF")),
				"accent": make_target_zone_state(Color("#F5D061")),
			},
			"shadow": make_shadow_state(SHADOW_MODE_LIGHT_SYNC, Color("#3B266E"), 0.60),
		},
	]
	return profile
