@tool
class_name MeadowGrass extends Node2D

## Ultra-lightweight GPU-instanced meadow grass (MultiMeshInstance2D + vertex shader wind).
## - Only 2 draw calls per visible patch (BackBlades + FrontBlades) and 0 Sprite2D child nodes.
## - Zero CPU cost when idle: subtle wind runs 100% on GPU, and physics sleeps until a
##   walker moves on-screen or a sword slashes the patch.
## - Night-only discrete growth in 3 visible sizes (+ 0 cut stubble):
##     0 = CUT stubble -> Night 1 -> 1 = SHORT (simple single/double blades)
##                     -> Night 2 -> 2 = MEDIUM (fuller mid-height tufts)
##                     -> Night 3 -> 3 = TALL (full, lush grown meadow clusters)

signal blades_cut(cut_count: int, cut_world_center: Vector2, source: Node)
signal blades_burned(burned_count: int, burn_world_center: Vector2, source: Node)
signal herb_dropped(item_id: StringName, quantity: int, world_position: Vector2)
signal growth_stage_changed(average_size: float)

const MeadowGrassCutAreaScript := preload("res://scripts/things/meadow_grass_cut_area.gd")
const BladeShader: Shader = preload("res://shaders/meadow_grass_blades.gdshader")
const WorldLootContainerScene: PackedScene = preload("res://scenes/items/world_loot_container.tscn")
const GRASS_HERB_ICON_PATH: String = "res://images/sprites/assets/gpticons/grass_herb.png"

enum GrowthSize {
	CUT = 0,
	SHORT = 1,
	MEDIUM = 2,
	TALL = 3,
}

const ATLAS_COLS: int = 3
const ATLAS_ROWS: int = 4
const CELL_W: int = 24
const CELL_H: int = 28

# Light, airy sunlit meadow green palette (no heavy black outlines)
const PALETTE_LIGHT_MEADOW := {
	"D": Color(0.259, 0.510, 0.184, 1.0),
	"M": Color(0.388, 0.690, 0.239, 1.0),
	"L": Color(0.549, 0.831, 0.310, 1.0),
	"H": Color(0.737, 0.937, 0.455, 1.0),
	"T": Color(0.855, 0.973, 0.651, 1.0),
}

# Row 0: Size 0 — Freshly cut stubble (2-3 px crisp trim)
const PAT_CUT_0: PackedStringArray = [
	"..L..",
	".DM..",
]
const PAT_CUT_1: PackedStringArray = [
	"..M..",
	"..DD.",
]
const PAT_CUT_2: PackedStringArray = [
	".L...M.",
	".DD.DD.",
]

# Row 1: Size 1 (Day 1) — Simple small single blades & a few delicate double blades (5-7 px)
const PAT_SHORT_0: PackedStringArray = [
	"...H.",
	"..HL.",
	"..L..",
	"..M..",
	".LM..",
	".MD..",
	".DD..",
]
const PAT_SHORT_1: PackedStringArray = [
	"....H.",
	"...HL.",
	"..LM..",
	"..MD..",
	".MD...",
	".DD...",
]
const PAT_SHORT_2: PackedStringArray = [
	".....H..",
	".H..HL..",
	".LM..L..",
	"..M..M..",
	"..MD.MD.",
	"..DD.DD.",
	"..DD.DD.",
]

# Row 2: Size 2 (Day 2) — Fuller medium meadow tufts taking more space (12-14 px tall, 11-15 px wide)
const PAT_MEDIUM_0: PackedStringArray = [
	".....T......",
	"....HT......",
	"....HL...H..",
	".H..LM..HL..",
	".HL.LM..L...",
	"..L.MD.LM...",
	"..LM.MD.M...",
	"..MD.MD.MD..",
	"..MD.MD.MD..",
	"...MD.MD.D..",
	"...DD.DD.D..",
	"...DDDDDDD..",
	"....DDDDD...",
]
const PAT_MEDIUM_1: PackedStringArray = [
	".......T...",
	"......HT...",
	"..T...HL...",
	".HT..LM....",
	".HL..LM..H.",
	"..L..MD.HL.",
	"..LM.MD.LM.",
	"..MD.MD.MD.",
	"...MD.MD.D.",
	"...DD.DD.D.",
	"...DDDDDD..",
	"....DDDD...",
]
const PAT_MEDIUM_2: PackedStringArray = [
	".......T.......",
	"......HT....T..",
	"..H...HL...HT..",
	".HL...LM...HL..",
	"..L..LLM..LM...",
	"..LM.LMD..LM.H.",
	"..MD.MD..LMD.L.",
	"..MD.MD..MD.MD.",
	"...MD.MD.MD.MD.",
	"...MD.MD.MD.D..",
	"...DD.DD.DD.D..",
	"....DDDDDDDD...",
	"....DDDDDDD....",
	".....DDDDD.....",
]

# Row 3: Size 3 (Day 3 — Max!) — Full, wide, lush grown meadow clusters (20-24 px tall, 16-22 px wide)
const PAT_TALL_0: PackedStringArray = [
	"..........T.......",
	".........HT.......",
	"........HL........",
	"...T....LM.....T..",
	"..HT...LM.....HT..",
	"..HL...LM....HL...",
	"...L...MD....LM...",
	"...LM..MD...LM....",
	"...LM..MD...LM..H.",
	"...MD..MD..LMD.HL.",
	"H..MD..MD..MD..LM.",
	"HL.MD..MD..MD..MD.",
	".L.MD..MD..MD..MD.",
	".LM.MD.MD..MD.MD..",
	".MD.MD.MD..MD.MD..",
	"..MD.MD.MD.MD.MD..",
	"..MD.MD.MD.MD.DD..",
	"..DD.MD.DD.MD.DD..",
	"...DD.DD.DD.DD.D..",
	"...DDDDDDDDDDDD...",
	"....DDDDDDDDDD....",
	".....DDDDDDDD.....",
]
const PAT_TALL_1: PackedStringArray = [
	".......T.........",
	"......HT.........",
	".....HL......T...",
	".....LM.....HT...",
	"....LM.....HL....",
	".T..LM.....LM....",
	"HT..MD....LM.....",
	"HL..MD....LM...H.",
	".L..MD...LMD..HL.",
	".LM.MD...MD...LM.",
	".LM.MD...MD..LMD.",
	".MD.MD..LMD..MD..",
	"..MD.MD..MD..MD..",
	"..MD.MD..MD.MD...",
	"..MD.MD..MD.MD...",
	"...MD.MD.MD.DD...",
	"...DD.MD.DD.DD...",
	"...DD.DD.DD.DD...",
	"....DDDDDDDDD....",
	".....DDDDDDD.....",
]
const PAT_TALL_2: PackedStringArray = [
	"...........T..........",
	"..........HT..........",
	".........HL.....T.....",
	"....T....LM....HT.....",
	"...HT...LM....HL......",
	"...HL...LM....LM...T..",
	"....L...MD...LM...HT..",
	"....LM..MD...LM...HL..",
	".H..LM..MD..LMD...LM..",
	"HL..MD..MD..MD...LM...",
	".L..MD..MD..MD...LM.H.",
	".LM.MD..MD..MD..LMD.L.",
	".LM.MD..MD..MD..MD.MD.",
	".MD.MD..MD..MD..MD.MD.",
	"..MD.MD.MD..MD..MD.MD.",
	"..MD.MD.MD..MD.MD..MD.",
	"..MD.MD.MD..MD.MD..DD.",
	"...MD.MD.MD.MD.MD..DD.",
	"...DD.MD.DD.MD.DD.DD..",
	"...DD.DD.DD.DD.DD.DD..",
	"....DDDDDDDDDDDDDDD...",
	".....DDDDDDDDDDDDD....",
	"......DDDDDDDDDDD.....",
	".......DDDDDDDDD......",
]

const BLADE_DISCIPLINES: Array[StringName] = [
	&"sword",
	&"blade",
	&"dagger",
	&"scythe",
	&"katana",
]

const BLADE_TAGS: Array[StringName] = [
	&"sword",
	&"blade",
	&"slash",
	&"cut",
]

const FIRE_TAGS: Array[StringName] = [
	&"fire",
	&"flame",
	&"burn",
	&"ember",
]

const COLOR_HEALTHY := Color(1.0, 1.0, 1.0, 1.0)
const COLOR_FLAME_HOT := Color(1.65, 0.88, 0.28, 1.0)
const COLOR_EMBER_MID := Color(1.35, 0.42, 0.14, 1.0)
const COLOR_CHARRED := Color(0.32, 0.29, 0.27, 1.0)

@export_category("Grass Layout")
@export_range(16.0, 2400.0, 4.0, "suffix:px") var patch_width: float = 160.0:
	set(value):
		patch_width = clampf(value, 16.0, 2400.0)
		if is_inside_tree():
			_rebuild_patch()

@export_range(6.0, 28.0, 1.0, "suffix:px") var blade_spacing: float = 10.0:
	set(value):
		blade_spacing = clampf(value, 6.0, 28.0)
		if is_inside_tree():
			_rebuild_patch()

## Fraction of double/fuller cluster variants (at Size 1: ~24% double blades, ~76% single blades).
@export_range(0.0, 0.6, 0.02) var double_blade_ratio: float = 0.24:
	set(value):
		double_blade_ratio = clampf(value, 0.0, 0.6)
		if is_inside_tree():
			_rebuild_patch()

@export var two_layer_depth: bool = true:
	set(value):
		two_layer_depth = value
		if is_inside_tree():
			_rebuild_patch()

@export var random_seed: int = 0:
	set(value):
		random_seed = value
		if is_inside_tree():
			_rebuild_patch()

@export_category("Visual Style")
@export var tint_color: Color = Color(1.0, 1.0, 1.0, 1.0):
	set(value):
		tint_color = value
		if is_inside_tree():
			_apply_tint()

@export var back_row_tint: Color = Color(0.88, 0.95, 0.88, 1.0):
	set(value):
		back_row_tint = value
		if is_inside_tree():
			_apply_tint()

@export var use_normal_map: bool = true:
	set(value):
		use_normal_map = value
		if is_inside_tree():
			_build_atlas_texture()
			_apply_multimesh_visuals()

@export_category("Nightly Growth (Sizes 0..3)")
## Starting discrete size: 0 = cut stubble, 1 = short (Day 1), 2 = medium (Day 2), 3 = tall (Day 3 max).
@export_range(0, 3, 1) var initial_size: int = 1:
	set(value):
		initial_size = clampi(value, 0, 3)
		if is_inside_tree():
			_rebuild_patch()

## Optional smooth left-to-right size transition across this patch (0..3).
@export var use_size_gradient: bool = false:
	set(value):
		use_size_gradient = value
		if is_inside_tree():
			_rebuild_patch()

@export_range(0, 3, 1) var size_start: int = 1:
	set(value):
		size_start = clampi(value, 0, 3)
		if is_inside_tree() and use_size_gradient:
			_rebuild_patch()

@export_range(0, 3, 1) var size_end: int = 3:
	set(value):
		size_end = clampi(value, 0, 3)
		if is_inside_tree() and use_size_gradient:
			_rebuild_patch()

@export_range(1, 3, 1) var max_size: int = 3
## Grass grows automatically by +1 size each night (via WorldTime.day_changed), never during the day.
@export var grow_at_night: bool = true

@export_category("Subtle Movement & Cutting")
## Almost imperceptible idle breeze at Size 1; fuller gentle sway at Size 2-3 (100% GPU shader).
@export_range(0.0, 3.0, 0.05) var wind_strength: float = 0.55:
	set(value):
		wind_strength = maxf(value, 0.0)
		_sync_shader_wind()

@export_range(0.0, 3.0, 0.05) var step_reactivity: float = 0.75
@export_range(12.0, 48.0, 2.0, "suffix:px") var step_influence_radius: float = 24.0
@export_range(30.0, 240.0, 5.0) var spring_stiffness: float = 125.0
@export_range(3.0, 24.0, 0.5) var spring_damping: float = 10.5
## Only blade/sword attacks cut grass; unarmed punches gently rustle it without cutting.
@export var require_blade_to_cut: bool = true
@export var cut_clippings_enabled: bool = true

@export_category("Herb Drops & Fire Burning")
## Cutting healthy grass drops Grass Herb bundles; burning yields zero drops.
@export var drops_enabled: bool = true
@export var drop_item_id: StringName = &"grass_herb"
@export_range(0.0, 3.0, 0.05) var drop_yield_multiplier: float = 1.0
@export var flammable: bool = true
@export_range(0.25, 3.0, 0.05, "suffix:s") var burn_duration: float = 0.85
@export_range(8.0, 48.0, 2.0, "suffix:px") var fire_spread_radius: float = 26.0
@export_range(0, 30, 1) var max_spread_hops: int = 12

var _back_mmi: MultiMeshInstance2D
var _front_mmi: MultiMeshInstance2D
var _step_sensor: Area2D
var _step_sensor_shape: CollisionShape2D
var _cut_area: Area2D
var _cut_area_shape: CollisionShape2D

# Per-instance GPU resources (cleared in _exit_tree -> zero static RID leaks).
var _atlas_texture: Texture2D
var _quad_mesh: ArrayMesh
var _shader_mat: ShaderMaterial

# Compact flat typed arrays sorted ascending by local_x for O(log N) queries and zero dict overhead.
var _blade_count: int = 0
var _blade_x: PackedFloat32Array = PackedFloat32Array()
var _blade_size: PackedByteArray = PackedByteArray()
var _blade_variant: PackedByteArray = PackedByteArray()
var _blade_is_back: PackedByteArray = PackedByteArray()
var _blade_mm_idx: PackedInt32Array = PackedInt32Array()
var _blade_bend: PackedFloat32Array = PackedFloat32Array()
var _blade_bend_vel: PackedFloat32Array = PackedFloat32Array()
var _blade_hold: PackedFloat32Array = PackedFloat32Array()
var _blade_phase_packed: PackedFloat32Array = PackedFloat32Array()
var _blade_stiffness: PackedFloat32Array = PackedFloat32Array()
var _blade_damping: PackedFloat32Array = PackedFloat32Array()

# Sparse active-blade list: ONLY blades with live step motion are simulated!
var _active_flags: PackedByteArray = PackedByteArray()
var _active_list: PackedInt32Array = PackedInt32Array()

# Compact per-blade fire-burning state (0 CPU cost when nothing is burning).
var _blade_burn: PackedFloat32Array = PackedFloat32Array()
var _blade_burn_depth: PackedByteArray = PackedByteArray()
var _blade_spread_done: PackedByteArray = PackedByteArray()
var _blade_charred: PackedByteArray = PackedByteArray()
var _burning_list: PackedInt32Array = PackedInt32Array()
var _embers: Array[Dictionary] = []
var _flame_clock: float = 0.0
var _last_fire_source: WeakRef
var _harvest_accum: float = 0.0
var _recent_herb_drops: Array[WeakRef] = []
var _herb_icon_texture: Texture2D

var _tracked_bodies: Dictionary = {}
var _clippings: Array[Dictionary] = []
var _last_world_day: int = -1
var _physics_awake: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_scene_nodes()
	_build_quad_mesh()
	_build_atlas_texture()
	_build_shader_material()
	_rebuild_patch()
	# Sleep by default: GPU shader drives idle wind with ZERO CPU cost!
	set_physics_process(false)
	_physics_awake = false
	if not Engine.is_editor_hint():
		_connect_sensor()
		_connect_world_time()


func _exit_tree() -> void:
	_disconnect_sensor()
	_disconnect_world_time()
	_tracked_bodies.clear()
	_clippings.clear()
	_embers.clear()
	_active_list.clear()
	_burning_list.clear()
	_recent_herb_drops.clear()
	_last_fire_source = null
	_herb_icon_texture = null
	if _back_mmi != null and is_instance_valid(_back_mmi):
		_back_mmi.multimesh = null
		_back_mmi.texture = null
		_back_mmi.material = null
	if _front_mmi != null and is_instance_valid(_front_mmi):
		_front_mmi.multimesh = null
		_front_mmi.texture = null
		_front_mmi.material = null
	_atlas_texture = null
	_quad_mesh = null
	_shader_mat = null


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	step_physics(delta)


func _draw() -> void:
	if not _clippings.is_empty():
		for clip in _clippings:
			var life := float(clip["life"])
			var max_life := maxf(float(clip["max_life"]), 0.01)
			var alpha := clampf(1.0 - (life / max_life), 0.0, 1.0)
			var col: Color = clip["color"]
			col.a = alpha
			var pos: Vector2 = clip["pos"]
			var sz: Vector2 = clip["size"]
			draw_rect(Rect2(pos.round(), sz), col, true)

	# Crisp lightweight pixel-art tongues of flame over actively burning blades (1 draw batch).
	if not _burning_list.is_empty():
		var last_flame_x := -1e9
		for i in range(_burning_list.size()):
			var idx := _burning_list[i]
			var bx := _blade_x[idx]
			if absf(bx - last_flame_x) < 10.0:
				continue
			last_flame_x = bx
			var b := _blade_burn[idx]
			var sz := int(_blade_size[idx])
			var intensity := sin(clampf(b, 0.0, 1.0) * PI)
			if intensity <= 0.05:
				continue
			var flick := 0.72 + 0.28 * sin(_flame_clock * 18.0 + bx * 0.37)
			var base_h := (18.0 if sz >= GrowthSize.TALL else (12.0 if sz == GrowthSize.MEDIUM else 7.0)) * intensity * flick
			var rx := roundf(bx)
			# Outer fiery red-orange tongue
			var outer_h := maxf(roundf(base_h), 3.0)
			draw_rect(Rect2(Vector2(rx - 3.0, -outer_h), Vector2(6.0, outer_h)), Color(0.95, 0.30, 0.08, 0.82), true)
			# Mid warm flame
			var mid_h := maxf(roundf(base_h * 0.72), 2.0)
			draw_rect(Rect2(Vector2(rx - 2.0, -mid_h), Vector2(4.0, mid_h)), Color(1.0, 0.62, 0.14, 0.90), true)
			# Bright core
			var core_h := maxf(roundf(base_h * 0.42), 1.0)
			draw_rect(Rect2(Vector2(rx - 1.0, -core_h), Vector2(2.0, core_h)), Color(1.0, 0.95, 0.62, 0.95), true)

	if not _embers.is_empty():
		for em in _embers:
			var life := float(em["life"])
			var max_life := maxf(float(em["max_life"]), 0.01)
			var alpha := clampf(1.0 - (life / max_life), 0.0, 1.0)
			var col: Color = em["color"]
			col.a *= alpha
			draw_rect(Rect2((em["pos"] as Vector2).round(), em["size"] as Vector2), col, true)


func step_physics(delta: float) -> void:
	if delta <= 0.0 or _blade_count == 0:
		return

	# Completely skip off-screen patches when idle — even if NPCs are wandering there!
	if _active_list.is_empty() and _burning_list.is_empty() and _clippings.is_empty() and _embers.is_empty() and _is_far_offscreen():
		return

	var dt := clampf(delta, 0.001, 1.0 / 30.0)
	var needs_redraw := false

	# 1. Sample overlapping walkers (ONLY when on-screen or in headless tests without Camera2D).
	if not _is_far_offscreen():
		_poll_tracked_bodies(dt)

	# 2. Integrate ONLY the sparse subset of blades currently bent by footsteps/slashes!
	if not _active_list.is_empty():
		var back_mm := _back_mmi.multimesh if _back_mmi != null else null
		var front_mm := _front_mmi.multimesh if _front_mmi != null else null
		var next_active := PackedInt32Array()

		for i in range(_active_list.size()):
			var idx := _active_list[i]
			var sz := int(_blade_size[idx])
			var mobility := _size_to_mobility(sz)
			var max_bend := lerpf(0.06, 0.64, mobility)
			var hold := _blade_hold[idx]
			_blade_hold[idx] = 0.0

			var target_bend := clampf(hold * mobility, -max_bend, max_bend)
			var bend := _blade_bend[idx]
			var vel := _blade_bend_vel[idx]
			var k := _blade_stiffness[idx]
			var c := _blade_damping[idx]

			var accel := (target_bend - bend) * k - vel * c
			vel += accel * dt
			bend += vel * dt
			if not is_finite(bend) or not is_finite(vel):
				bend = 0.0
				vel = 0.0
			bend = clampf(bend, -max_bend * 1.12, max_bend * 1.12)

			var settled := absf(bend) <= 0.0025 and absf(vel) <= 0.012 and is_zero_approx(target_bend)
			if settled:
				bend = 0.0
				vel = 0.0
				_active_flags[idx] = 0
			else:
				next_active.append(idx)

			_blade_bend[idx] = bend
			_blade_bend_vel[idx] = vel

			var mm := back_mm if _blade_is_back[idx] == 1 else front_mm
			if mm != null:
				mm.set_instance_custom_data(
					_blade_mm_idx[idx],
					Color(float(_blade_variant[idx]), float(sz), bend, _blade_phase_packed[idx])
				)

		_active_list = next_active

	# 3. Advance sparse burning blades & natural fire spread (ZERO herb drops!).
	if not _burning_list.is_empty():
		_step_burning_blades(dt)
		needs_redraw = true

	# 4. Update falling cut-blade clippings.
	if not _clippings.is_empty():
		var alive: Array[Dictionary] = []
		for clip in _clippings:
			var life := float(clip["life"]) + dt
			if life >= float(clip["max_life"]):
				continue
			var vel: Vector2 = clip["vel"]
			vel.y += 250.0 * dt
			vel.x *= pow(0.93, dt * 60.0)
			clip["vel"] = vel
			clip["pos"] = (clip["pos"] as Vector2) + vel * dt
			clip["life"] = life
			alive.append(clip)
		_clippings = alive
		needs_redraw = true

	# 5. Update rising embers & ash smoke puffs.
	if not _embers.is_empty():
		var alive_embers: Array[Dictionary] = []
		for em in _embers:
			var life := float(em["life"]) + dt
			if life >= float(em["max_life"]):
				continue
			var vel: Vector2 = em["vel"]
			vel.y -= 24.0 * dt
			vel.x += sin(_flame_clock * 7.0 + float(em["seed"])) * 18.0 * dt
			em["vel"] = vel
			em["pos"] = (em["pos"] as Vector2) + vel * dt
			em["life"] = life
			alive_embers.append(em)
		_embers = alive_embers
		needs_redraw = true

	if needs_redraw:
		queue_redraw()

	# 6. Go back to sleep (0.000 ms CPU!) as soon as no bodies/blades/fire/particles need work.
	if _tracked_bodies.is_empty() and _active_list.is_empty() and _burning_list.is_empty() and _clippings.is_empty() and _embers.is_empty():
		_sleep_physics()


# Public Modular Growth, Query & Cutting API ---------------------------------

func get_blade_count() -> int:
	return _blade_count


func get_single_blade_count() -> int:
	var total := 0
	for i in range(_blade_count):
		if int(_blade_variant[i]) < 2:
			total += 1
	return total


func get_double_blade_count() -> int:
	var total := 0
	for i in range(_blade_count):
		if int(_blade_variant[i]) == 2:
			total += 1
	return total


func get_blade_local_x(index: int) -> float:
	if index < 0 or index >= _blade_count:
		return 0.0
	return _blade_x[index]


func get_blade_size(index: int) -> int:
	if index < 0 or index >= _blade_count:
		return GrowthSize.CUT
	return int(_blade_size[index])


func get_blade_growth_stage(index: int) -> int:
	return get_blade_size(index)


func get_average_size() -> float:
	if _blade_count == 0:
		return 0.0
	var accum := 0
	for i in range(_blade_count):
		accum += int(_blade_size[i])
	return float(accum) / float(_blade_count)


func get_average_growth() -> float:
	return get_average_size() / 3.0


func get_blade_bend(index: int) -> float:
	if index < 0 or index >= _blade_count:
		return 0.0
	return _blade_bend[index]


func get_max_abs_bend() -> float:
	var best := 0.0
	for i in range(_active_list.size()):
		best = maxf(best, absf(_blade_bend[_active_list[i]]))
	return best


func get_active_physics_blade_count() -> int:
	return _active_list.size()


func get_burning_blade_count() -> int:
	return _burning_list.size()


func get_charred_blade_count() -> int:
	var total := 0
	for i in range(_blade_count):
		if _blade_charred[i] == 1:
			total += 1
	return total


func is_blade_burning(index: int) -> bool:
	if index < 0 or index >= _blade_count:
		return false
	return _blade_burn[index] > 0.0


func is_blade_charred(index: int) -> bool:
	if index < 0 or index >= _blade_count:
		return false
	return _blade_charred[index] == 1


func is_physics_awake() -> bool:
	return _physics_awake


## Analytical match of the GPU vertex shader's idle wind bend at a given clock time.
func sample_idle_wind_bend(index: int, wind_time: float) -> float:
	if index < 0 or index >= _blade_count or wind_strength <= 0.0001:
		return 0.0
	var sz := int(_blade_size[index])
	var mobility := _size_to_mobility(sz)
	if mobility <= 0.0001:
		return 0.0
	var raw_a := _blade_phase_packed[index]
	var phase := (-raw_a - 1.0) if raw_a < 0.0 else raw_a
	var world_x := global_position.x + _blade_x[index]
	var gust := 0.65 + 0.35 * sin(wind_time * 0.38 + world_x * 0.005)
	var primary := sin(wind_time * 1.35 + world_x * 0.026 + phase * 0.25)
	var ripple := 0.25 * sin(wind_time * 2.55 + world_x * 0.055 + phase * 0.6)
	return (primary + ripple) * gust * 0.065 * wind_strength * mobility


func get_step_sensor() -> Area2D:
	return _step_sensor


func get_cut_area() -> Area2D:
	return _cut_area


func get_back_multimesh_instance() -> MultiMeshInstance2D:
	return _back_mmi


func get_front_multimesh_instance() -> MultiMeshInstance2D:
	return _front_mmi


func get_stage_pixel_height(size: int) -> int:
	match clampi(size, 0, 3):
		GrowthSize.CUT:
			return PAT_CUT_0.size()
		GrowthSize.SHORT:
			return PAT_SHORT_0.size()
		GrowthSize.MEDIUM:
			return PAT_MEDIUM_0.size()
		_:
			return PAT_TALL_2.size()


func get_stage_pixel_width(size: int) -> int:
	match clampi(size, 0, 3):
		GrowthSize.CUT:
			return PAT_CUT_2[0].length()
		GrowthSize.SHORT:
			return PAT_SHORT_2[0].length()
		GrowthSize.MEDIUM:
			return PAT_MEDIUM_2[0].length()
		_:
			return PAT_TALL_2[0].length()


func set_blade_size(index: int, new_size: int) -> void:
	if index < 0 or index >= _blade_count:
		return
	var clamped := clampi(new_size, 0, clampi(max_size, 1, 3))
	if int(_blade_size[index]) == clamped and _blade_charred[index] == 0:
		return
	_blade_size[index] = clamped
	if clamped > GrowthSize.CUT:
		_blade_charred[index] = 0
		_upload_blade_color(index, COLOR_HEALTHY)
	_upload_blade_custom_data(index)


## Grow all blades below max_size by +nights discrete size steps (0 -> 1 -> 2 -> 3).
## Fresh green regrowth also clears charred ash tint from previously burned grass.
func advance_nights(nights: int = 1) -> int:
	if nights <= 0 or _blade_count == 0:
		return 0
	var ceiling := clampi(max_size, 1, 3)
	var changed_count := 0
	var back_mm := _back_mmi.multimesh if _back_mmi != null else null
	var front_mm := _front_mmi.multimesh if _front_mmi != null else null

	for i in range(_blade_count):
		var cur := int(_blade_size[i])
		var was_charred := _blade_charred[i] == 1
		if cur >= ceiling and not was_charred:
			continue
		var nxt := mini(cur + nights, ceiling)
		_blade_size[i] = nxt
		_blade_charred[i] = 0
		changed_count += 1
		var mm := back_mm if _blade_is_back[i] == 1 else front_mm
		if mm != null:
			var mm_i := _blade_mm_idx[i]
			mm.set_instance_custom_data(
				mm_i,
				Color(float(_blade_variant[i]), float(nxt), _blade_bend[i], _blade_phase_packed[i])
			)
			if was_charred:
				mm.set_instance_color(mm_i, COLOR_HEALTHY)

	if changed_count > 0:
		growth_stage_changed.emit(get_average_size())
	return changed_count


func get_growth_state() -> Dictionary:
	return {
		"blade_sizes": _blade_size.duplicate(),
		"average_size": get_average_size(),
	}


func apply_growth_state(state: Dictionary) -> void:
	var raw = state.get("blade_sizes", PackedByteArray())
	if raw is PackedByteArray or raw is Array:
		var count := mini(_blade_count, raw.size())
		for i in range(count):
			set_blade_size(i, int(raw[i]))


static func is_blade_attack(definition: Resource) -> bool:
	if definition == null:
		return false
	var discipline := StringName(String(definition.get("discipline_id")))
	if BLADE_DISCIPLINES.has(discipline):
		return true
	var tags = definition.get("tags")
	if tags is Array:
		for raw_tag in tags:
			var tag := StringName(String(raw_tag))
			if BLADE_TAGS.has(tag):
				return true
	return false


static func is_fire_attack(definition: Resource) -> bool:
	if definition == null:
		return false
	var discipline := StringName(String(definition.get("discipline_id")))
	if FIRE_TAGS.has(discipline):
		return true
	var tags = definition.get("tags")
	if tags is Array:
		for raw_tag in tags:
			var tag := StringName(String(raw_tag))
			if FIRE_TAGS.has(tag):
				return true
	return false


func try_cut_with_attack(
	definition: Resource,
	attack_rect: Rect2,
	facing_x: float = 1.0,
	source: Node = null
) -> int:
	if flammable and is_fire_attack(definition):
		ignite_at_world_x(attack_rect.get_center().x, maxf(attack_rect.size.x * 0.5 + 8.0, 24.0), source)
		return 0
	var dir := -1.0 if facing_x < 0.0 else 1.0
	if require_blade_to_cut and not is_blade_attack(definition):
		var rustle_pos := Vector2(attack_rect.get_center().x, global_position.y)
		apply_step_impulse(rustle_pos, Vector2(dir * 180.0, 0.0), maxf(attack_rect.size.x * 0.65, 24.0))
		return 0
	return cut_in_world_rect(attack_rect, dir, source)


func try_ignite_with_fire(
	world_pos: Vector2,
	radius: float = 36.0,
	source: Node = null
) -> int:
	if not flammable or _blade_count == 0:
		return 0
	if world_pos.y < global_position.y - 84.0 or world_pos.y > global_position.y + 28.0:
		return 0
	return ignite_at_world_x(world_pos.x, radius, source, 0)


func ignite_at_world_x(
	world_x: float,
	radius: float = 36.0,
	source: Node = null,
	spread_depth: int = 0
) -> int:
	if not flammable or _blade_count == 0:
		return 0
	var r := maxf(radius, 4.0)
	var local_cx := world_x - global_position.x
	var lo := _lower_bound_x(local_cx - r)
	var hi := _upper_bound_x(local_cx + r)
	if lo >= hi:
		return 0

	var ignited := 0
	var back_mm := _back_mmi.multimesh if _back_mmi != null else null
	var front_mm := _front_mmi.multimesh if _front_mmi != null else null
	if source != null and is_instance_valid(source):
		_last_fire_source = weakref(source)

	for idx in range(lo, hi):
		if int(_blade_size[idx]) <= GrowthSize.CUT:
			continue
		if _blade_burn[idx] > 0.0:
			continue
		_blade_burn[idx] = 0.01
		_blade_burn_depth[idx] = clampi(spread_depth, 0, 255)
		_blade_spread_done[idx] = 0
		_burning_list.append(idx)
		var mm := back_mm if _blade_is_back[idx] == 1 else front_mm
		if mm != null:
			mm.set_instance_color(_blade_mm_idx[idx], COLOR_FLAME_HOT)
		if _embers.size() < 36 and ignited % 2 == 0:
			_spawn_ember(_blade_x[idx], int(_blade_size[idx]), false)
		ignited += 1

	if ignited > 0:
		_wake_physics()
		queue_redraw()
	return ignited


func cut_in_world_rect(
	world_rect: Rect2,
	swing_dir: float = 1.0,
	source: Node = null
) -> int:
	if _blade_count == 0:
		return 0
	if world_rect.end.y < global_position.y - 66.0 or world_rect.position.y > global_position.y + 20.0:
		return 0

	var dir := -1.0 if swing_dir < 0.0 else 1.0
	var min_x := world_rect.position.x - 6.0
	var max_x := world_rect.end.x + 6.0

	# Close the narrow gap between the player's front foot and the start of the sword hitbox.
	if source is Node2D and is_instance_valid(source):
		var source_x := (source as Node2D).global_position.x
		if dir > 0.0 and source_x <= world_rect.position.x + 24.0 and (world_rect.position.x - source_x) <= 64.0:
			min_x = minf(min_x, source_x - 4.0)
		elif dir < 0.0 and source_x >= world_rect.end.x - 24.0 and (source_x - world_rect.end.x) <= 64.0:
			max_x = maxf(max_x, source_x + 4.0)

	var local_min := min_x - global_position.x
	var local_max := max_x - global_position.x
	var search_lo := _lower_bound_x(local_min - 24.0)
	var search_hi := _upper_bound_x(local_max + 24.0)
	if search_lo >= search_hi:
		return 0

	var cut_count := 0
	var cut_x_sum := 0.0
	var yield_sum := 0.0
	var back_mm := _back_mmi.multimesh if _back_mmi != null else null
	var front_mm := _front_mmi.multimesh if _front_mmi != null else null

	for idx in range(search_lo, search_hi):
		var lx := _blade_x[idx]
		if lx < local_min or lx > local_max:
			var edge_dist := minf(absf(lx - local_min), absf(lx - local_max))
			if edge_dist < 24.0 and int(_blade_size[idx]) > 0:
				var falloff := 1.0 - (edge_dist / 24.0)
				_blade_bend_vel[idx] += dir * falloff * 3.2
				_mark_blade_active(idx)
			continue

		var sz := int(_blade_size[idx])
		if sz <= GrowthSize.CUT:
			continue

		var was_burning := _blade_burn[idx] > 0.0
		_blade_size[idx] = GrowthSize.CUT
		_blade_burn[idx] = 0.0
		_blade_bend[idx] = 0.0
		_blade_bend_vel[idx] = 0.0
		var mm := back_mm if _blade_is_back[idx] == 1 else front_mm
		if mm != null:
			var mm_i := _blade_mm_idx[idx]
			mm.set_instance_custom_data(
				mm_i,
				Color(float(_blade_variant[idx]), 0.0, 0.0, _blade_phase_packed[idx])
			)
			if was_burning:
				_blade_charred[idx] = 1
				mm.set_instance_color(mm_i, COLOR_CHARRED)
		cut_count += 1
		cut_x_sum += global_position.x + lx
		if not was_burning:
			yield_sum += _size_to_herb_yield(sz)

		if cut_clippings_enabled and _clippings.size() < 42:
			_spawn_cut_clipping(lx, sz, dir)

	if cut_count > 0:
		_wake_physics()
		var center := Vector2(cut_x_sum / float(cut_count), global_position.y - 4.0)
		blades_cut.emit(cut_count, center, source)
		if drops_enabled and drop_item_id != &"" and yield_sum > 0.0 and drop_yield_multiplier > 0.0:
			_harvest_accum += yield_sum * drop_yield_multiplier
			var drop_qty := int(floor(_harvest_accum))
			if drop_qty > 0:
				_harvest_accum -= float(drop_qty)
				_spawn_or_merge_herb_drop(center, drop_qty, source)
		queue_redraw()
	return cut_count


func cut_at_world_x(
	world_x: float,
	radius: float = 28.0,
	swing_dir: float = 1.0,
	source: Node = null
) -> int:
	var r := maxf(radius, 4.0)
	var rect := Rect2(
		Vector2(world_x - r, global_position.y - 44.0),
		Vector2(r * 2.0, 52.0)
	)
	return cut_in_world_rect(rect, swing_dir, source)


func apply_step_impulse(
	world_pos: Vector2,
	body_velocity: Vector2,
	radius_override: float = -1.0
) -> void:
	if _blade_count == 0 or step_reactivity <= 0.0:
		return

	var radius := radius_override if radius_override > 0.0 else maxf(step_influence_radius, 8.0)
	var dy := world_pos.y - global_position.y
	if dy < -40.0 or dy > 18.0:
		return

	var vx := body_velocity.x
	var vy := body_velocity.y
	var speed_x := absf(vx)
	var landing_burst := clampf((vy - 150.0) / 420.0, 0.0, 1.2)
	if speed_x <= 12.0 and landing_burst <= 0.05:
		return

	var local_cx := world_pos.x - global_position.x
	var lo := _lower_bound_x(local_cx - radius)
	var hi := _upper_bound_x(local_cx + radius)
	if lo >= hi:
		return

	var move_dir := signf(vx)
	var speed_scale := clampf(speed_x / 260.0, 0.15, 1.65)
	var react := maxf(step_reactivity, 0.0)
	var woke_any := false

	for idx in range(lo, hi):
		var sz := int(_blade_size[idx])
		var mobility := _size_to_mobility(sz)
		if mobility <= 0.01:
			continue

		var dx := _blade_x[idx] - local_cx
		var abs_dx := absf(dx)
		if abs_dx >= radius:
			continue
		var t := 1.0 - (abs_dx / radius)
		var falloff := t * t
		var outward := signf(dx)
		if is_zero_approx(outward):
			outward = move_dir if not is_zero_approx(move_dir) else (1.0 if idx % 2 == 0 else -1.0)

		if speed_x > 12.0:
			var sweep := (move_dir * 0.68 + outward * 0.32) * speed_scale * falloff * 3.1 * react * mobility
			_blade_bend_vel[idx] += sweep
			_blade_hold[idx] += (move_dir * 0.35 + outward * 0.25) * falloff * 0.42 * react
		if landing_burst > 0.05:
			_blade_bend_vel[idx] += outward * landing_burst * falloff * 5.2 * react * mobility

		_mark_blade_active(idx)
		woke_any = true

	if woke_any:
		_wake_physics()


# Internal Setup, MultiMesh Building & Binary Search -------------------------

func _ensure_scene_nodes() -> void:
	_back_mmi = get_node_or_null("BackBlades") as MultiMeshInstance2D
	if _back_mmi == null:
		var old_back := get_node_or_null("BackBlades")
		if old_back != null:
			remove_child(old_back)
			old_back.free()
		_back_mmi = MultiMeshInstance2D.new()
		_back_mmi.name = "BackBlades"
		add_child(_back_mmi)

	_front_mmi = get_node_or_null("FrontBlades") as MultiMeshInstance2D
	if _front_mmi == null:
		var old_front := get_node_or_null("FrontBlades")
		if old_front != null:
			remove_child(old_front)
			old_front.free()
		_front_mmi = MultiMeshInstance2D.new()
		_front_mmi.name = "FrontBlades"
		add_child(_front_mmi)

	_step_sensor = get_node_or_null("StepSensor") as Area2D
	if _step_sensor == null:
		_step_sensor = Area2D.new()
		_step_sensor.name = "StepSensor"
		add_child(_step_sensor)

	_step_sensor_shape = _step_sensor.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _step_sensor_shape == null:
		_step_sensor_shape = CollisionShape2D.new()
		_step_sensor_shape.name = "CollisionShape2D"
		_step_sensor.add_child(_step_sensor_shape)

	_cut_area = get_node_or_null("BladeCutArea") as Area2D
	if _cut_area == null:
		_cut_area = MeadowGrassCutAreaScript.new()
		_cut_area.name = "BladeCutArea"
		add_child(_cut_area)

	_cut_area_shape = _cut_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _cut_area_shape == null:
		_cut_area_shape = CollisionShape2D.new()
		_cut_area_shape.name = "CollisionShape2D"
		_cut_area.add_child(_cut_area_shape)

	_back_mmi.z_index = -1
	_back_mmi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_front_mmi.z_index = 1
	_front_mmi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_step_sensor.collision_layer = 0
	_step_sensor.collision_mask = 2 | 4 | 2048 | 4096
	_step_sensor.monitorable = false
	_step_sensor.monitoring = true

	_cut_area.collision_layer = 128
	_cut_area.collision_mask = 0
	_cut_area.monitoring = false
	_cut_area.monitorable = true


func _build_quad_mesh() -> void:
	# Explicit 2D root-pivoted quad: root at (0, 0), soil overlap +1 px, top at -(CELL_H - 1).
	var half_w := float(CELL_W) * 0.5
	var top_y := -float(CELL_H - 1)
	var bot_y := 1.0
	var verts := PackedVector2Array([
		Vector2(-half_w, top_y),
		Vector2(half_w, top_y),
		Vector2(half_w, bot_y),
		Vector2(-half_w, bot_y),
	])
	var uvs := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 1.0),
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_quad_mesh = ArrayMesh.new()
	_quad_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _build_shader_material() -> void:
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = BladeShader
	_shader_mat.set_shader_parameter("atlas_cols", float(ATLAS_COLS))
	_shader_mat.set_shader_parameter("atlas_rows", float(ATLAS_ROWS))
	_sync_shader_wind()


func _sync_shader_wind() -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("wind_strength", wind_strength * _sample_weather_wind_multiplier())


func _apply_multimesh_visuals() -> void:
	if _back_mmi != null:
		_back_mmi.texture = _atlas_texture
		_back_mmi.material = _shader_mat
	if _front_mmi != null:
		_front_mmi.texture = _atlas_texture
		_front_mmi.material = _shader_mat
	_apply_tint()


func _apply_tint() -> void:
	if _back_mmi != null:
		_back_mmi.modulate = back_row_tint * tint_color
	if _front_mmi != null:
		_front_mmi.modulate = tint_color


func _rebuild_patch() -> void:
	_ensure_scene_nodes()
	if _quad_mesh == null:
		_build_quad_mesh()
	if _atlas_texture == null:
		_build_atlas_texture()
	if _shader_mat == null:
		_build_shader_material()

	_update_sensor_shapes()

	var rng := RandomNumberGenerator.new()
	if random_seed != 0:
		rng.seed = random_seed
	else:
		rng.seed = int(hash("meadow_grass_mm:%d:%d:%d" % [
			int(round(position.x)),
			int(round(position.y)),
			int(round(patch_width)),
		]))

	var spacing := maxf(blade_spacing, 6.0)
	var half_w := patch_width * 0.5
	var ceiling := clampi(max_size, 1, 3)

	# Generate candidate blades for back + front rows, then sort by local_x for O(log N) lookups.
	var records: Array[Array] = []
	if two_layer_depth:
		var back_count := maxi(int(round(patch_width / (spacing * 1.28))), 1)
		for i in range(back_count):
			var u := 0.5 if back_count == 1 else float(i) / float(back_count - 1)
			var jitter := rng.randf_range(-spacing * 0.42, spacing * 0.42) if back_count > 1 else 0.0
			var lx := clampf(lerpf(-half_w, half_w, u) + jitter, -half_w, half_w)
			records.append([lx, 1, rng.randf(), rng.randf(), rng.randf(), rng.randf(), rng.randf()])

	var front_count := maxi(int(round(patch_width / spacing)), 1)
	for i in range(front_count):
		var u := 0.5 if front_count == 1 else float(i) / float(front_count - 1)
		var jitter := rng.randf_range(-spacing * 0.38, spacing * 0.38) if front_count > 1 else 0.0
		var lx := clampf(lerpf(-half_w, half_w, u) + jitter, -half_w, half_w)
		records.append([lx, 0, rng.randf(), rng.randf(), rng.randf(), rng.randf(), rng.randf()])

	records.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0])
	)

	_blade_count = records.size()
	_blade_x.resize(_blade_count)
	_blade_size.resize(_blade_count)
	_blade_variant.resize(_blade_count)
	_blade_is_back.resize(_blade_count)
	_blade_mm_idx.resize(_blade_count)
	_blade_bend.resize(_blade_count)
	_blade_bend_vel.resize(_blade_count)
	_blade_hold.resize(_blade_count)
	_blade_phase_packed.resize(_blade_count)
	_blade_stiffness.resize(_blade_count)
	_blade_damping.resize(_blade_count)
	_active_flags.resize(_blade_count)
	_active_list.clear()
	_blade_burn.resize(_blade_count)
	_blade_burn_depth.resize(_blade_count)
	_blade_spread_done.resize(_blade_count)
	_blade_charred.resize(_blade_count)
	_burning_list.clear()

	var back_total := 0
	var front_total := 0
	for i in range(_blade_count):
		if int(records[i][1]) == 1:
			back_total += 1
		else:
			front_total += 1

	var back_mm := _make_multimesh(back_total)
	var front_mm := _make_multimesh(front_total)
	var back_cursor := 0
	var front_cursor := 0

	for i in range(_blade_count):
		var rec: Array = records[i]
		var lx := float(rec[0])
		var is_back := int(rec[1])
		var r_var := float(rec[2])
		var r_flip := float(rec[3])
		var r_scale := float(rec[4])
		var r_phase := float(rec[5])
		var r_grad := float(rec[6])

		var variant := 2 if r_var < double_blade_ratio else (0 if r_var < (double_blade_ratio + (1.0 - double_blade_ratio) * 0.55) else 1)
		var start_sz := clampi(initial_size, 0, ceiling)
		if use_size_gradient and patch_width > 0.0:
			var u_x := clampf((lx + half_w) / patch_width, 0.0, 1.0)
			var f_sz := lerpf(float(size_start), float(size_end), u_x) + (r_grad - 0.5) * 0.45
			start_sz = clampi(int(round(f_sz)), 0, ceiling)

		var phase := r_phase * TAU
		var flipped := r_flip < 0.5
		var packed_a := -(phase + 1.0) if flipped else phase
		var sy := lerpf(0.92, 1.10, r_scale)
		var sx := lerpf(0.94, 1.08, r_grad)

		_blade_x[i] = lx
		_blade_size[i] = start_sz
		_blade_variant[i] = variant
		_blade_is_back[i] = is_back
		_blade_bend[i] = 0.0
		_blade_bend_vel[i] = 0.0
		_blade_hold[i] = 0.0
		_blade_phase_packed[i] = packed_a
		_blade_stiffness[i] = spring_stiffness * lerpf(0.88, 1.14, r_scale)
		_blade_damping[i] = spring_damping * lerpf(0.88, 1.14, r_grad)
		_active_flags[i] = 0
		_blade_burn[i] = 0.0
		_blade_burn_depth[i] = 0
		_blade_spread_done[i] = 0
		_blade_charred[i] = 0

		var xform := Transform2D(Vector2(sx, 0.0), Vector2(0.0, sy), Vector2(lx, -0.5 if is_back == 1 else 0.0))
		var custom := Color(float(variant), float(start_sz), 0.0, packed_a)
		if is_back == 1:
			_blade_mm_idx[i] = back_cursor
			back_mm.set_instance_transform_2d(back_cursor, xform)
			back_mm.set_instance_custom_data(back_cursor, custom)
			back_mm.set_instance_color(back_cursor, COLOR_HEALTHY)
			back_cursor += 1
		else:
			_blade_mm_idx[i] = front_cursor
			front_mm.set_instance_transform_2d(front_cursor, xform)
			front_mm.set_instance_custom_data(front_cursor, custom)
			front_mm.set_instance_color(front_cursor, COLOR_HEALTHY)
			front_cursor += 1

	_back_mmi.multimesh = back_mm
	_back_mmi.visible = back_total > 0
	_front_mmi.multimesh = front_mm
	_front_mmi.visible = front_total > 0
	_apply_multimesh_visuals()


func _make_multimesh(count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = _quad_mesh
	mm.instance_count = count
	return mm


func _upload_blade_custom_data(idx: int) -> void:
	var mm := (_back_mmi.multimesh if _back_mmi != null else null) if _blade_is_back[idx] == 1 else (_front_mmi.multimesh if _front_mmi != null else null)
	if mm == null:
		return
	mm.set_instance_custom_data(
		_blade_mm_idx[idx],
		Color(float(_blade_variant[idx]), float(_blade_size[idx]), _blade_bend[idx], _blade_phase_packed[idx])
	)


func _upload_blade_color(idx: int, col: Color) -> void:
	var mm := (_back_mmi.multimesh if _back_mmi != null else null) if _blade_is_back[idx] == 1 else (_front_mmi.multimesh if _front_mmi != null else null)
	if mm == null:
		return
	mm.set_instance_color(_blade_mm_idx[idx], col)


func _mark_blade_active(idx: int) -> void:
	if _active_flags[idx] == 0:
		_active_flags[idx] = 1
		_active_list.append(idx)


func _wake_physics() -> void:
	if not _physics_awake and not Engine.is_editor_hint():
		_physics_awake = true
		set_physics_process(true)


func _sleep_physics() -> void:
	if _physics_awake:
		_physics_awake = false
		set_physics_process(false)


func _lower_bound_x(target: float) -> int:
	var lo := 0
	var hi := _blade_count
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _blade_x[mid] < target:
			lo = mid + 1
		else:
			hi = mid
	return lo


func _upper_bound_x(target: float) -> int:
	var lo := 0
	var hi := _blade_count
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _blade_x[mid] <= target:
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _size_to_mobility(sz: int) -> float:
	match sz:
		GrowthSize.CUT:
			return 0.0
		GrowthSize.SHORT:
			return 0.20
		GrowthSize.MEDIUM:
			return 0.55
		_:
			return 1.0


func _update_sensor_shapes() -> void:
	if _step_sensor_shape != null:
		var step_rect := _step_sensor_shape.shape as RectangleShape2D
		if step_rect == null:
			step_rect = RectangleShape2D.new()
			_step_sensor_shape.shape = step_rect
		step_rect.size = Vector2(patch_width + step_influence_radius * 2.0, 26.0)
		_step_sensor_shape.position = Vector2(0.0, -9.0)

	if _cut_area_shape != null:
		var cut_rect := _cut_area_shape.shape as RectangleShape2D
		if cut_rect == null:
			cut_rect = RectangleShape2D.new()
			_cut_area_shape.shape = cut_rect
		cut_rect.size = Vector2(patch_width + 16.0, 64.0)
		_cut_area_shape.position = Vector2(0.0, -28.0)


# Event-Driven Nightly Growth (Zero Per-Frame Polling!) ----------------------

func _connect_world_time() -> void:
	var wt := get_node_or_null("/root/WorldTime")
	if wt == null:
		return
	_last_world_day = int(wt.get("day"))
	var cb := Callable(self, "_on_world_time_day_changed")
	if wt.has_signal(&"day_changed") and not wt.is_connected(&"day_changed", cb):
		wt.connect(&"day_changed", cb)


func _disconnect_world_time() -> void:
	var wt := get_node_or_null("/root/WorldTime")
	if wt == null or not is_instance_valid(wt):
		return
	var cb := Callable(self, "_on_world_time_day_changed")
	if wt.has_signal(&"day_changed") and wt.is_connected(&"day_changed", cb):
		wt.disconnect(&"day_changed", cb)


func _on_world_time_day_changed(new_day: int, _snapshot: Dictionary) -> void:
	if _last_world_day < 0:
		_last_world_day = new_day
		return
	if new_day > _last_world_day:
		var delta_nights := new_day - _last_world_day
		_last_world_day = new_day
		if grow_at_night:
			advance_nights(delta_nights)
	elif new_day < _last_world_day:
		# Save loaded or WorldTime reset.
		_last_world_day = new_day


# Step Sensor & Off-Screen Culling -------------------------------------------

func _connect_sensor() -> void:
	if _step_sensor == null:
		return
	var entered := Callable(self, "_on_step_body_entered")
	var exited := Callable(self, "_on_step_body_exited")
	if not _step_sensor.body_entered.is_connected(entered):
		_step_sensor.body_entered.connect(entered)
	if not _step_sensor.body_exited.is_connected(exited):
		_step_sensor.body_exited.connect(exited)
	for body in _step_sensor.get_overlapping_bodies():
		if body is Node2D:
			_register_body(body as Node2D)


func _disconnect_sensor() -> void:
	if _step_sensor == null or not is_instance_valid(_step_sensor):
		return
	var entered := Callable(self, "_on_step_body_entered")
	var exited := Callable(self, "_on_step_body_exited")
	if _step_sensor.body_entered.is_connected(entered):
		_step_sensor.body_entered.disconnect(entered)
	if _step_sensor.body_exited.is_connected(exited):
		_step_sensor.body_exited.disconnect(exited)


func _on_step_body_entered(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	_register_body(body)
	if not _is_far_offscreen():
		apply_step_impulse(body.global_position, _read_body_velocity(body))
		_wake_physics()


func _on_step_body_exited(body: Node2D) -> void:
	if body == null:
		return
	_tracked_bodies.erase(body.get_instance_id())


func _register_body(body: Node2D) -> void:
	var body_id := body.get_instance_id()
	if _tracked_bodies.has(body_id):
		return
	var vel := _read_body_velocity(body)
	_tracked_bodies[body_id] = {
		"ref": weakref(body),
		"last_pos": body.global_position,
		"last_vy": vel.y,
	}
	_wake_physics()


func _poll_tracked_bodies(dt: float) -> void:
	if _tracked_bodies.is_empty():
		return

	var expired_ids: Array[int] = []
	for body_id in _tracked_bodies.keys():
		var state: Dictionary = _tracked_bodies[body_id]
		var body_ref := state.get("ref") as WeakRef
		var body := body_ref.get_ref() as Node2D if body_ref != null else null
		if body == null or not is_instance_valid(body) or not body.is_inside_tree():
			expired_ids.append(int(body_id))
			continue

		var pos := body.global_position
		var last_pos: Vector2 = state["last_pos"]
		var vel := _read_body_velocity(body)
		if vel.length_squared() < 1.0:
			var dp := pos - last_pos
			if dp.length_squared() > 0.04:
				vel = dp / maxf(dt, 0.001)

		var prev_vy := float(state["last_vy"])
		var effective_vel := vel
		if prev_vy > 160.0 and vel.y <= 40.0:
			effective_vel.y = prev_vy

		if absf(effective_vel.x) > 12.0 or effective_vel.y > 150.0:
			apply_step_impulse(pos, effective_vel)
		state["last_pos"] = pos
		state["last_vy"] = vel.y
		_tracked_bodies[body_id] = state

	for dead_id in expired_ids:
		_tracked_bodies.erase(dead_id)


static func _read_body_velocity(body: Node2D) -> Vector2:
	if body is CharacterBody2D:
		return (body as CharacterBody2D).velocity
	if body is RigidBody2D:
		return (body as RigidBody2D).linear_velocity
	return Vector2.ZERO


func _is_far_offscreen() -> bool:
	if not is_inside_tree():
		return false
	var vp := get_viewport()
	if vp == null:
		return false
	var cam := vp.get_camera_2d()
	if cam == null:
		return false
	var cam_x := cam.get_screen_center_position().x
	return absf(cam_x - global_position.x) > (patch_width * 0.5 + 680.0)


func _sample_weather_wind_multiplier() -> float:
	if Engine.is_editor_hint() or not is_inside_tree():
		return 1.0
	var weather := get_node_or_null("/root/WeatherSystem")
	if weather == null or not weather.has_method("get_active_weather"):
		return 1.0
	var weather_id := StringName(weather.call("get_active_weather"))
	match weather_id:
		&"weather/storm", &"weather/storm-1to1", &"weather/blizzard":
			return 2.0
		&"weather/rain", &"weather/rain-1to1":
			return 1.4
		_:
			return 1.0


func _spawn_cut_clipping(local_x: float, prev_size: int, swing_dir: float) -> void:
	var pieces := 3 if prev_size >= GrowthSize.TALL else (2 if prev_size == GrowthSize.MEDIUM else 1)
	var max_h := 19.0 if prev_size >= GrowthSize.TALL else (11.0 if prev_size == GrowthSize.MEDIUM else 5.0)
	for i in range(pieces):
		var col_key := "T" if i == 0 else ("H" if i == 1 else "L")
		var col: Color = (PALETTE_LIGHT_MEADOW[col_key] as Color) * tint_color
		var start_h := maxf(max_h - float(i) * 3.5, 2.0)
		_clippings.append({
			"pos": Vector2(local_x + randf_range(-4.0, 4.0), -start_h),
			"vel": Vector2(
				swing_dir * randf_range(44.0, 120.0) + randf_range(-16.0, 16.0),
				randf_range(-112.0, -44.0)
			),
			"life": 0.0,
			"max_life": randf_range(0.36, 0.58),
			"size": Vector2(3.0, 1.0) if i == 0 else Vector2(2.0, 2.0),
			"color": col,
		})


static func _size_to_herb_yield(sz: int) -> float:
	match sz:
		GrowthSize.SHORT:
			return 0.09
		GrowthSize.MEDIUM:
			return 0.16
		GrowthSize.TALL:
			return 0.26
		_:
			return 0.0


func _spawn_or_merge_herb_drop(world_center: Vector2, quantity: int, source: Node) -> void:
	if quantity <= 0 or not is_inside_tree():
		return
	var drop_pos := Vector2(world_center.x, global_position.y - 8.0)

	# Merge into a nearby existing grass-herb drop to avoid clutter during rapid slashes.
	var alive_refs: Array[WeakRef] = []
	var merged := false
	for ref in _recent_herb_drops:
		var existing := ref.get_ref() as WorldLootContainer
		if existing == null or not is_instance_valid(existing) or existing.is_queued_for_deletion() or existing.is_empty():
			continue
		alive_refs.append(ref)
		if not merged and existing.global_position.distance_to(drop_pos) <= 56.0:
			var add_res := existing.get_inventory().add(drop_item_id, quantity)
			if add_res.success:
				merged = true
	_recent_herb_drops = alive_refs
	if merged:
		herb_dropped.emit(drop_item_id, quantity, drop_pos)
		return

	var drop_parent := get_parent()
	if drop_parent == null:
		drop_parent = get_tree().current_scene
	if drop_parent == null:
		return

	var container := WorldLootContainerScene.instantiate() as WorldLootContainer
	if container == null:
		return
	drop_parent.add_child(container)
	container.global_position = drop_pos

	var loot_inv := InventoryModel.new()
	var added := loot_inv.add(drop_item_id, quantity)
	if not added.success:
		container.queue_free()
		return
	var init_res := container.initialize_from_inventory(loot_inv, &"meadow_grass")
	if not init_res.success:
		container.queue_free()
		return

	# Show our crisp Grass Herb bundle icon instead of a giant generic loot sack.
	var bag_sprite := container.get_node_or_null("BagSprite") as Sprite2D
	if bag_sprite != null:
		if _herb_icon_texture == null and ResourceLoader.exists(GRASS_HERB_ICON_PATH):
			_herb_icon_texture = ResourceLoader.load(GRASS_HERB_ICON_PATH) as Texture2D
		if _herb_icon_texture != null:
			bag_sprite.texture = _herb_icon_texture
			bag_sprite.scale = Vector2(0.75, 0.75)
			bag_sprite.position = Vector2(0.0, -14.0)

	# Player-cut herbs belong to the player and briefly pop into view before magnetizing in.
	if source != null and is_instance_valid(source) and source.is_in_group(&"player"):
		container.collision_mask = 2
		var receiver := source.get_node_or_null("InventoryPickupReceiver") as InventoryPickupReceiver
		if receiver != null:
			container.exclude_receiver(receiver.get_receiver_id(), 0.22)

	_recent_herb_drops.append(weakref(container))
	herb_dropped.emit(drop_item_id, quantity, drop_pos)


func _step_burning_blades(dt: float) -> void:
	_flame_clock += dt
	var inv_dur := 1.0 / maxf(burn_duration, 0.2)
	var back_mm := _back_mmi.multimesh if _back_mmi != null else null
	var front_mm := _front_mmi.multimesh if _front_mmi != null else null
	var next_burning := PackedInt32Array()
	var spread_targets: Array[Array] = [] # [world_x, next_depth]
	var burned_now := 0
	var burned_x_sum := 0.0

	for i in range(_burning_list.size()):
		var idx := _burning_list[i]
		var b := _blade_burn[idx]
		if b <= 0.0 or int(_blade_size[idx]) <= GrowthSize.CUT:
			_blade_burn[idx] = 0.0
			continue

		b += dt * inv_dur
		_blade_burn[idx] = b
		var mm := back_mm if _blade_is_back[idx] == 1 else front_mm
		var mm_i := _blade_mm_idx[idx]

		# Spread naturally along adjacent uncut grass blades (stops at cut firebreaks!).
		if b >= 0.26 and _blade_spread_done[idx] == 0:
			_blade_spread_done[idx] = 1
			var depth := int(_blade_burn_depth[idx])
			if depth < max_spread_hops and fire_spread_radius > 0.0:
				spread_targets.append([global_position.x + _blade_x[idx], depth + 1])

		if b >= 1.0:
			_blade_burn[idx] = 0.0
			_blade_size[idx] = GrowthSize.CUT
			_blade_charred[idx] = 1
			_blade_bend[idx] = 0.0
			_blade_bend_vel[idx] = 0.0
			if mm != null:
				mm.set_instance_custom_data(
					mm_i,
					Color(float(_blade_variant[idx]), 0.0, 0.0, _blade_phase_packed[idx])
				)
				mm.set_instance_color(mm_i, COLOR_CHARRED)
			if _embers.size() < 36 and burned_now % 2 == 0:
				_spawn_ember(_blade_x[idx], GrowthSize.SHORT, true)
			burned_now += 1
			burned_x_sum += global_position.x + _blade_x[idx]
		else:
			next_burning.append(idx)
			if mm != null:
				if b < 0.45:
					mm.set_instance_color(mm_i, COLOR_FLAME_HOT)
				else:
					var t := clampf((b - 0.45) / 0.55, 0.0, 1.0)
					mm.set_instance_color(mm_i, COLOR_EMBER_MID.lerp(COLOR_CHARRED, t))
			if _embers.size() < 36 and randf() < dt * 2.2:
				_spawn_ember(_blade_x[idx], int(_blade_size[idx]), b > 0.65)

	_burning_list = next_burning

	# Trigger spread after finishing iteration over current _burning_list.
	var fire_src := _last_fire_source.get_ref() as Node if _last_fire_source != null else null
	for req in spread_targets:
		ignite_at_world_x(float(req[0]), fire_spread_radius, fire_src, int(req[1]))

	if burned_now > 0:
		var center := Vector2(burned_x_sum / float(burned_now), global_position.y - 4.0)
		blades_burned.emit(burned_now, center, fire_src)


func _spawn_ember(local_x: float, sz: int, is_smoke: bool) -> void:
	var h := 16.0 if sz >= GrowthSize.TALL else (10.0 if sz == GrowthSize.MEDIUM else 5.0)
	var col := Color(0.26, 0.24, 0.23, 0.68) if is_smoke else (
		Color(1.0, 0.88, 0.34, 0.95) if randf() < 0.5 else Color(1.0, 0.44, 0.12, 0.95)
	)
	_embers.append({
		"pos": Vector2(local_x + randf_range(-4.0, 4.0), -randf_range(2.0, h)),
		"vel": Vector2(randf_range(-14.0, 14.0), randf_range(-34.0, -14.0)),
		"life": 0.0,
		"max_life": randf_range(0.45, 0.85),
		"size": Vector2(3.0, 3.0) if is_smoke else Vector2(2.0, 2.0),
		"color": col,
		"seed": randf_range(0.0, TAU),
	})


# Single Packed 72x112 Atlas Texture Builder (Headless-Safe, Non-Static) -----

func _build_atlas_texture() -> void:
	var all_patterns: Array = [
		[PAT_CUT_0, PAT_CUT_1, PAT_CUT_2],
		[PAT_SHORT_0, PAT_SHORT_1, PAT_SHORT_2],
		[PAT_MEDIUM_0, PAT_MEDIUM_1, PAT_MEDIUM_2],
		[PAT_TALL_0, PAT_TALL_1, PAT_TALL_2],
	]
	var atlas_w := ATLAS_COLS * CELL_W
	var atlas_h := ATLAS_ROWS * CELL_H
	var diffuse_img := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	diffuse_img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var normal_img: Image = null
	if use_normal_map:
		normal_img = Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
		normal_img.fill(Color(0.5, 0.5, 1.0, 0.0))

	for row_idx in range(ATLAS_ROWS):
		var row_list: Array = all_patterns[row_idx]
		for col_idx in range(ATLAS_COLS):
			var pat: PackedStringArray = row_list[col_idx]
			var ph := pat.size()
			var pw := pat[0].length() if ph > 0 else 1
			var ox := col_idx * CELL_W + int((CELL_W - pw) / 2)
			var oy := row_idx * CELL_H + (CELL_H - ph)
			var denom_x := maxf(float(pw - 1), 1.0)
			var denom_y := maxf(float(ph - 1), 1.0)

			for py in range(ph):
				var line := pat[py]
				for px in range(mini(pw, line.length())):
					var ch := line.substr(px, 1)
					if ch == "." or not PALETTE_LIGHT_MEADOW.has(ch):
						continue
					var dx := ox + px
					var dy := oy + py
					if dx < 0 or dx >= atlas_w or dy < 0 or dy >= atlas_h:
						continue
					diffuse_img.set_pixel(dx, dy, PALETTE_LIGHT_MEADOW[ch] as Color)
					if normal_img != null:
						var nx := lerpf(-0.35, 0.35, float(px) / denom_x)
						var ny := lerpf(-0.55, 0.25, float(py) / denom_y)
						if ch == "T" or ch == "H":
							ny -= 0.14
						var nz := sqrt(maxf(1.0 - nx * nx - ny * ny, 0.20))
						var n := Vector3(nx, ny, nz).normalized()
						normal_img.set_pixel(
							dx,
							dy,
							Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0)
						)

	var diffuse_tex := ImageTexture.create_from_image(diffuse_img)
	if not use_normal_map or normal_img == null:
		_atlas_texture = diffuse_tex
		return

	var normal_tex := ImageTexture.create_from_image(normal_img)
	var canvas_tex := CanvasTexture.new()
	canvas_tex.diffuse_texture = diffuse_tex
	canvas_tex.normal_texture = normal_tex
	_atlas_texture = canvas_tex
