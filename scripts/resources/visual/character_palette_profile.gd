class_name CharacterPaletteProfile
extends Resource

## Data-driven color-zone & curated RPG preset profile for a customizable character.
## Source colors are sampled directly from each character's pixel-art PNG sprite sheets
## so skin tones and ink outlines stay 100% crisp and untouched during swaps.

const ZONE_HAIR: StringName = &"hair"
const ZONE_OUTFIT_PRIMARY: StringName = &"outfit_primary"
const ZONE_OUTFIT_SECONDARY: StringName = &"outfit_secondary"
const ZONE_ACCENT: StringName = &"accent"

const MAX_ZONES: int = 4
const MAX_SOURCE_COLORS_PER_ZONE: int = 4

const MODE_OFF: int = 0
const MODE_HSV_SHIFT: int = 1
const MODE_TARGET_RECOLOR: int = 2

@export var character_id: StringName = &""
@export var display_name: String = ""
@export var subtitle: String = ""
## Each zone dict:
## { "id": StringName, "label": String, "source_colors": Array[Color],
##   "tolerance": float, "achromatic": bool }
@export var zones: Array[Dictionary] = []
## Each preset dict:
## { "id": StringName, "name": String, "swatches": Array[Color], "zones": Dictionary }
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
	return state


static func make_default_zone_state() -> Dictionary:
	return {
		"mode": MODE_OFF,
		"hue": 0.0,
		"saturation": 0.0,
		"brightness": 0.0,
		"target_color": Color(0.0, 0.0, 0.0, 0.0),
	}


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
	# Exact colors sampled from player_idle.png, player_edit1.png, player_attacks.png,
	# player_casts.png, player_sword_attacks.png, player_special1.png, player_fall.png.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair",
			"source_colors": [
				Color("#FFA200"),
				Color("#C37100"),
				Color("#FFF392"),
				Color("#B7772C"),
			],
			"tolerance": 0.068,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Tunic",
			"source_colors": [
				Color("#EBEBEB"),
				Color("#B2B2B2"),
			],
			"tolerance": 0.065,
			"achromatic": true,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Shorts",
			"source_colors": [
				Color("#794100"),
				Color("#402200"),
				Color("#210A00"),
			],
			"tolerance": 0.062,
			"achromatic": false,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Trim & Collar",
			"source_colors": [
				Color("#A2A2A2"),
				Color("#797979"),
			],
			"tolerance": 0.065,
			"achromatic": true,
		},
	]
	profile.presets = [
		{
			"id": &"default",
			"name": "Sunlit Classic",
			"swatches": [Color("#FFA200"), Color("#EBEBEB"), Color("#794100"), Color("#A2A2A2")],
			"zones": {},
		},
		{
			"id": &"cobalt_mage",
			"name": "Cobalt Mage",
			"swatches": [Color("#B8DCFF"), Color("#3658B8"), Color("#2A3458"), Color("#55D6E8")],
			"zones": {
				"hair": make_target_zone_state(Color("#B8DCFF")),
				"outfit_primary": make_target_zone_state(Color("#3658B8")),
				"outfit_secondary": make_target_zone_state(Color("#2A3458")),
				"accent": make_target_zone_state(Color("#55D6E8")),
			},
		},
		{
			"id": &"verdant_ranger",
			"name": "Verdant Ranger",
			"swatches": [Color("#9E4B20"), Color("#3C7A4B"), Color("#3B4D2B"), Color("#D9A73B")],
			"zones": {
				"hair": make_target_zone_state(Color("#9E4B20")),
				"outfit_primary": make_target_zone_state(Color("#3C7A4B")),
				"outfit_secondary": make_target_zone_state(Color("#3B4D2B")),
				"accent": make_target_zone_state(Color("#D9A73B")),
			},
		},
		{
			"id": &"ember_vanguard",
			"name": "Ember Vanguard",
			"swatches": [Color("#F2C96B"), Color("#B82D34"), Color("#383238"), Color("#E87A2E")],
			"zones": {
				"hair": make_target_zone_state(Color("#F2C96B")),
				"outfit_primary": make_target_zone_state(Color("#B82D34")),
				"outfit_secondary": make_target_zone_state(Color("#383238")),
				"accent": make_target_zone_state(Color("#E87A2E")),
			},
		},
		{
			"id": &"twilight_blade",
			"name": "Twilight Blade",
			"swatches": [Color("#8A5CD4"), Color("#3A3D54"), Color("#23253A"), Color("#C46EEB")],
			"zones": {
				"hair": make_target_zone_state(Color("#8A5CD4")),
				"outfit_primary": make_target_zone_state(Color("#3A3D54")),
				"outfit_secondary": make_target_zone_state(Color("#23253A")),
				"accent": make_target_zone_state(Color("#C46EEB")),
			},
		},
	]
	return profile


static func _build_mom_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"mom"
	profile.display_name = "Mom"
	profile.subtitle = "Hearth & Magic Tutor"
	# Exact colors sampled from mom_actions_1.png, zen_walk1.png, run_1_mom.png, jump_1_mom.png.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair",
			"source_colors": [
				Color("#EBD320"),
				Color("#FFA200"),
				Color("#FFF392"),
			],
			"tolerance": 0.068,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Dress",
			"source_colors": [
				Color("#A23000"),
				Color("#800E25"),
				Color("#B21030"),
			],
			"tolerance": 0.072,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Boots",
			"source_colors": [
				Color("#794100"),
				Color("#C37100"),
				Color("#402200"),
				Color("#210A00"),
			],
			"tolerance": 0.062,
			"achromatic": false,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Eyes & Charm",
			"source_colors": [
				Color("#92D3FF"),
				Color("#2800BA"),
				Color("#2000B2"),
				Color("#71F341"),
			],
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
		},
	]
	return profile


static func _build_dad_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"dad"
	profile.display_name = "Dad"
	profile.subtitle = "Seasoned Swordsman"
	# Exact colors sampled from dad_sprites.png & dad_walk_1.png.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair & Trousers",
			"source_colors": [
				Color("#C37100"),
				Color("#794100"),
			],
			"tolerance": 0.065,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Tunic Vest",
			"source_colors": [
				Color("#797979"),
			],
			"tolerance": 0.068,
			"achromatic": true,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Scabbard & Boots",
			"source_colors": [
				Color("#402200"),
				Color("#1B1B1B"),
			],
			"tolerance": 0.058,
			"achromatic": false,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Hilt & Ember",
			"source_colors": [
				Color("#E35100"),
				Color("#FF7930"),
				Color("#A23000"),
			],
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
		},
	]
	return profile


static func _build_maid_profile() -> CharacterPaletteProfile:
	var profile := new()
	profile.character_id = &"maid"
	profile.display_name = "Maid"
	profile.subtitle = "Household Attendant"
	# Exact colors sampled from maid_idle_1.png, maid_walk_1.png, maid_run_1.png, maid_actions_1.png.
	profile.zones = [
		{
			"id": ZONE_HAIR,
			"label": "Hair",
			"source_colors": [
				Color("#B21030"),
				Color("#800E25"),
				Color("#BB112B"),
				Color("#FFBAEB"),
			],
			"tolerance": 0.088,
			"achromatic": false,
		},
		{
			"id": ZONE_OUTFIT_PRIMARY,
			"label": "Dress",
			"source_colors": [
				Color("#1B1B1B"),
				Color("#2D2D2A"),
				Color("#191B19"),
				Color("#1D1A1C"),
			],
			"tolerance": 0.060,
			"achromatic": true,
		},
		{
			"id": ZONE_OUTFIT_SECONDARY,
			"label": "Apron & Lace",
			"source_colors": [
				Color("#EBEBEB"),
				Color("#CCCCCC"),
				Color("#B2B2B2"),
				Color("#A2A2A2"),
			],
			"tolerance": 0.090,
			"achromatic": true,
		},
		{
			"id": ZONE_ACCENT,
			"label": "Eyes & Trim",
			"source_colors": [
				Color("#E0BA5F"),
				Color("#585556"),
				Color("#797979"),
				Color("#306141"),
			],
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
		},
	]
	return profile
