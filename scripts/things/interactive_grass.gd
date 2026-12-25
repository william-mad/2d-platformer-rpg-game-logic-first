@tool
class_name InteractiveGrass extends Node2D

## Reusable chunky pixel-art grass patch that sways in ambient wind and bends,
## parts, squashes, and rustles smoothly in response to player, NPC, and monster
## footsteps, dashes, jumps, and landings.
##
## Features:
## - 5 chunky dark-outlined pixel-art tuft variants (with optional tangent-space
##   normal maps for 2D lighting) built per-instance with zero static RID leaks.
## - Optional two-layer depth (BackTufts behind boots, FrontTufts in front of boots).
## - Per-tuft damped harmonic spring physics driven by a non-blocking StepSensor
##   Area2D (detects player, NPCs, monsters, rolls, and clones; never blocks walking).
## - Crisp root-pinned bending (skew + subtle rotation + landing squash) + lightweight
##   pixel grass flecks drawn directly in _draw().

enum BiomeStyle {
	MEADOW,
	JUNGLE,
	AUTUMN,
}

# Variant 0 (16x18): Chunky 3-blade arching crown tuft with pointed tips
const TUFT_CROWN: PackedStringArray = [
	"........O.......",
	".......OHO......",
	".O.....OLHO...O.",
	"OHO...OMLO...OHO",
	"OLHO..OMMO..OHLO",
	".OMLO.OMMO.OLMO.",
	"..OMLOOMMOOLMO..",
	"..OMMOMMMOMMMO..",
	"...ODMOMMOMDO...",
	"O..ODMMMMMMDO..O",
	"HO.ODMMMDMMDO.OH",
	"LMOODMMMMMMDOOML",
	".OMODMMMDMMDOMO.",
	"..ODMMMDMMMDDO..",
	".OODDDMMMMDDDDO.",
	".ODDDDDMMDDDDDO.",
	".ODDDDDDDDDDDDO.",
	"..DDDDDDDDDDDD..",
]

# Variant 1 (18x22): Tall sweeping meadow blades curving outward
const TUFT_TALL: PackedStringArray = [
	".........O........",
	"........OHO.......",
	".......OHLO....O..",
	".O.....OLMO...OHO.",
	"OHO....OMLO..OHLO.",
	"OLHO...OMMO..OLMO.",
	".OMLO..OMMO.OMLO..",
	"..OMLO.OMMO.OMMO..",
	"..OMMOOMMMOOMMO...",
	"...OMMOMMMOMMO...O",
	"O..ODMOMMMMDO...OH",
	"HO.ODMMMMMMDO..OLM",
	"LMOODMMMDMMDO.OMLO",
	".OMODMMMMMMDOOMMO.",
	"..OMODMDMMMDOMDO..",
	"..ODMMMMMDMMMMDO..",
	".OODMMMDMMMMDDDO..",
	".ODDDMMMMMMDDDDO..",
	".ODDDDDMMDDDDDDO..",
	".ODDDDDDDDDDDDDO..",
	"..ODDDDDDDDDDDO...",
	"...DDDDDDDDDDD....",
]

# Variant 2 (14x13): Compact thick pointed turf clump
const TUFT_LOW: PackedStringArray = [
	".....O........",
	"....OHO....O..",
	".O..OLMO..OHO.",
	"OHO.OMLO.OHLO.",
	"OLMOOMMO.OLMO.",
	".OMMOMMOOMMO..",
	".ODMMOMMMMDO..",
	"OODMMMMMMMDOO.",
	"ODMMMDMMMMDDO.",
	"ODDDDMMMMDDDO.",
	"ODDDDDDDDDDDO.",
	".ODDDDDDDDDO..",
	"..DDDDDDDDD...",
]

# Variant 3 (16x20): Wildflower meadow tuft with slender stems & pointed blades
const TUFT_FLOWER: PackedStringArray = [
	"....OO..........",
	"...OWYO....OO...",
	"...OYYRO..OYWO..",
	"....OMO...OYYRO.",
	".O..OMO..O.OMO..",
	"OHO.OMO.OHOOMO..",
	"OLHOOMOOLMOOMO.O",
	".OMLOMMOMMOMLOOH",
	"..OMMOMMOMMOMLMO",
	"..ODMOMMOMMMMDO.",
	".OODMMMMMMMMDOO.",
	"OHOOMMDMMMDMOHO.",
	"OLMODMMMMMDOMLO.",
	".OMODMMMDMDOMO..",
	"..ODMMMDMMMMDO..",
	".OODDDMMMMDDDDO.",
	".ODDDDMMMMDDDDO.",
	".ODDDDDDDDDDDDO.",
	"..ODDDDDDDDDDO..",
	"...DDDDDDDDDD...",
]

# Variant 4 (16x17): Broad arching jungle fern blades
const TUFT_FERN: PackedStringArray = [
	".......OO.......",
	"......OHLO......",
	".OO...OLMO...OO.",
	"OHLO..OMLO..OLHO",
	"OLMHO.OMMO.OHMLO",
	".OMMLOOMMOOLMMO.",
	"..OMMMOMMOMMMO..",
	"O..OMMOMMOMDO..O",
	"HO.ODMMMMMMDO.OH",
	"LMOODMMMDMMDOOML",
	".OMMODMMMMDOMMO.",
	"..OMODMMMMDOMO..",
	"..ODMMMMMDMMDO..",
	".ODDDMMMMDDDDDO.",
	".ODDDDDDDDDDDDO.",
	"..ODDDDDDDDDDO..",
	"...DDDDDDDDDD...",
]

@export_category("Patch Layout")
@export_range(16.0, 1200.0, 4.0, "suffix:px") var patch_width: float = 160.0:
	set(value):
		patch_width = clampf(value, 16.0, 1200.0)
		if is_inside_tree():
			_rebuild_patch()

@export_range(6.0, 32.0, 1.0, "suffix:px") var tuft_spacing: float = 13.0:
	set(value):
		tuft_spacing = clampf(value, 6.0, 32.0)
		if is_inside_tree():
			_rebuild_patch()

@export var two_layer_depth: bool = true:
	set(value):
		two_layer_depth = value
		if is_inside_tree():
			_rebuild_patch()

@export_range(0.5, 2.0, 0.05) var height_scale: float = 1.0:
	set(value):
		height_scale = clampf(value, 0.5, 2.0)
		if is_inside_tree():
			_rebuild_patch()

@export_range(0.0, 1.0, 0.05) var flower_chance: float = 0.22:
	set(value):
		flower_chance = clampf(value, 0.0, 1.0)
		if is_inside_tree():
			_rebuild_patch()

@export var random_seed: int = 0:
	set(value):
		random_seed = value
		if is_inside_tree():
			_rebuild_patch()

@export_category("Visual Style")
@export var biome_style: BiomeStyle = BiomeStyle.MEADOW:
	set(value):
		biome_style = value
		if is_inside_tree():
			_build_procedural_textures()
			_rebuild_patch()

@export var tint_color: Color = Color.WHITE:
	set(value):
		tint_color = value
		if is_inside_tree():
			_apply_tint()

@export var back_row_tint: Color = Color(0.80, 0.88, 0.82, 1.0):
	set(value):
		back_row_tint = value
		if is_inside_tree():
			_apply_tint()

@export var use_normal_map: bool = true:
	set(value):
		use_normal_map = value
		if is_inside_tree():
			_build_procedural_textures()
			_apply_textures_to_tufts()

@export_category("Step & Wind Physics")
@export_range(0.0, 3.0, 0.05) var wind_strength: float = 1.0
@export_range(0.0, 3.0, 0.05) var step_reactivity: float = 1.0
@export_range(12.0, 72.0, 2.0, "suffix:px") var step_influence_radius: float = 34.0
@export_range(20.0, 260.0, 5.0) var spring_stiffness: float = 115.0
@export_range(2.0, 24.0, 0.5) var spring_damping: float = 8.8
@export_range(0.2, 1.2, 0.05, "suffix:rad") var max_bend_angle: float = 0.88
@export var step_flecks_enabled: bool = true

var _back_tufts_root: Node2D
var _front_tufts_root: Node2D
var _step_sensor: Area2D
var _sensor_shape: CollisionShape2D

var _tufts: Array[Dictionary] = []
var _tracked_bodies: Dictionary = {}
var _flecks: Array[Dictionary] = []
var _elapsed_time: float = 0.0
var _fleck_cooldown: float = 0.0

# Per-instance textures (never cached in static vars so headless exit never leaks RIDs).
var _tuft_textures: Array[Texture2D] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_scene_nodes()
	_build_procedural_textures()
	_rebuild_patch()
	var is_runtime := not Engine.is_editor_hint()
	set_physics_process(is_runtime)
	if is_runtime:
		_connect_sensor()


func _exit_tree() -> void:
	_disconnect_sensor()
	_tracked_bodies.clear()
	_tufts.clear()
	_flecks.clear()
	_tuft_textures.clear()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	step_physics(delta)


func _draw() -> void:
	if _flecks.is_empty():
		return
	for fleck in _flecks:
		var life := float(fleck["life"])
		var max_life := maxf(float(fleck["max_life"]), 0.01)
		var alpha := clampf(1.0 - (life / max_life), 0.0, 1.0)
		var col: Color = fleck["color"]
		col.a = alpha
		var pos: Vector2 = fleck["pos"]
		var sz := float(fleck["size"])
		draw_rect(Rect2(pos.round(), Vector2(sz, sz)), col, true)


func step_physics(delta: float) -> void:
	if delta <= 0.0 or _tufts.is_empty():
		return

	var dt := clampf(delta, 0.001, 1.0 / 30.0)
	_elapsed_time += dt
	if _fleck_cooldown > 0.0:
		_fleck_cooldown = maxf(_fleck_cooldown - dt, 0.0)

	# 1. Sample overlapping walkers (Player, NPCs, Monsters, Clones) and apply step forces.
	_poll_tracked_bodies(dt)

	# 2. Integrate per-tuft damped harmonic springs toward ambient wind target.
	var wind_clock := _sample_wind_clock()
	var weather_mult := _sample_weather_wind_multiplier()
	var patch_world_x := global_position.x
	var max_bend := maxf(max_bend_angle, 0.15)

	for entry in _tufts:
		var sprite := entry["sprite"] as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue

		var tuft_world_x := patch_world_x + float(entry["local_x"])
		var wind_target := _compute_wind_bend(
			tuft_world_x,
			wind_clock,
			float(entry["phase"]),
			weather_mult
		)
		var target_bend := clampf(
			wind_target + float(entry["hold_part"]),
			-max_bend,
			max_bend
		)
		# Decay stationary hold-part smoothly each frame (re-applied if body still stands there).
		entry["hold_part"] = 0.0

		var bend := float(entry["bend"])
		var bend_vel := float(entry["bend_vel"])
		var k := float(entry["stiffness"])
		var c := float(entry["damping"])
		var accel := (target_bend - bend) * k - bend_vel * c
		bend_vel += accel * dt
		bend += bend_vel * dt
		if not is_finite(bend) or not is_finite(bend_vel):
			bend = 0.0
			bend_vel = 0.0
		bend = clampf(bend, -max_bend * 1.15, max_bend * 1.15)
		entry["bend"] = bend
		entry["bend_vel"] = bend_vel

		var squash := float(entry["squash"])
		var squash_vel := float(entry["squash_vel"])
		var sq_accel := -squash * (k * 1.35) - squash_vel * (c * 1.15)
		squash_vel += sq_accel * dt
		squash = clampf(squash + squash_vel * dt, -0.08, 0.42)
		if not is_finite(squash) or not is_finite(squash_vel):
			squash = 0.0
			squash_vel = 0.0
		entry["squash"] = squash
		entry["squash_vel"] = squash_vel

		var base_sx := float(entry["base_sx"])
		var base_sy := float(entry["base_sy"])
		var bend_squish := minf(absf(bend) * 0.16, 0.20)
		var sy_factor := clampf(1.0 - bend_squish - maxf(squash, 0.0), 0.52, 1.08)
		var sx_factor := clampf(1.0 + maxf(squash, 0.0) * 0.28, 0.92, 1.18)

		# Skew bends the top of the chunky pixel-art tuft cleanly while keeping
		# its entire root base flat and anchored on y = 0!
		sprite.skew = bend * 0.86
		sprite.rotation = bend * 0.14
		sprite.scale = Vector2(base_sx * sx_factor, base_sy * sy_factor)

	# 3. Advance lightweight pixel grass flecks.
	if not _flecks.is_empty():
		var alive: Array[Dictionary] = []
		for fleck in _flecks:
			var life := float(fleck["life"]) + dt
			if life >= float(fleck["max_life"]):
				continue
			var vel: Vector2 = fleck["vel"]
			vel.y += 280.0 * dt
			vel.x *= pow(0.92, dt * 60.0)
			fleck["vel"] = vel
			fleck["pos"] = (fleck["pos"] as Vector2) + vel * dt
			fleck["life"] = life
			alive.append(fleck)
		_flecks = alive
		queue_redraw()


# Public API -----------------------------------------------------------------

func get_tuft_count() -> int:
	return _tufts.size()


func get_tuft_sprites() -> Array[Sprite2D]:
	var result: Array[Sprite2D] = []
	for entry in _tufts:
		var sprite := entry.get("sprite") as Sprite2D
		if sprite != null and is_instance_valid(sprite):
			result.append(sprite)
	return result


func get_tuft_bend(index: int) -> float:
	if index < 0 or index >= _tufts.size():
		return 0.0
	return float(_tufts[index]["bend"])


func get_max_abs_bend() -> float:
	var best := 0.0
	for entry in _tufts:
		best = maxf(best, absf(float(entry["bend"])))
	return best


func get_step_sensor() -> Area2D:
	return _step_sensor


func apply_step_impulse(
	world_pos: Vector2,
	body_velocity: Vector2,
	radius_override: float = -1.0
) -> void:
	if _tufts.is_empty() or step_reactivity <= 0.0:
		return

	var radius := (
		radius_override
		if radius_override > 0.0
		else maxf(step_influence_radius, 12.0)
	)
	var dy := world_pos.y - global_position.y
	if dy < -46.0 or dy > 22.0:
		return

	var vx := body_velocity.x
	var vy := body_velocity.y
	var speed_x := absf(vx)
	var move_dir := signf(vx)
	var speed_scale := clampf(speed_x / 240.0, 0.25, 2.2)
	var landing_burst := clampf((vy - 120.0) / 360.0, 0.0, 1.6)
	var react := maxf(step_reactivity, 0.0)

	var any_strong_hit := false
	for entry in _tufts:
		var tuft_world_x := global_position.x + float(entry["local_x"])
		var dx := tuft_world_x - world_pos.x
		var abs_dx := absf(dx)
		if abs_dx >= radius:
			continue
		var t := 1.0 - (abs_dx / radius)
		var falloff := t * t
		var outward := signf(dx)
		if is_zero_approx(outward):
			outward = move_dir if not is_zero_approx(move_dir) else (1.0 if int(entry["index"]) % 2 == 0 else -1.0)

		if speed_x > 12.0:
			# Brushing forward in step direction + parting slightly around boots.
			var sweep := (move_dir * 0.72 + outward * 0.34) * speed_scale * falloff * 5.8 * react
			entry["bend_vel"] = float(entry["bend_vel"]) + sweep
			entry["hold_part"] = float(entry["hold_part"]) + (move_dir * 0.45 + outward * 0.30) * falloff * 0.65 * react
			entry["squash_vel"] = float(entry["squash_vel"]) + falloff * speed_scale * 1.1 * react
			if speed_x > 130.0 and falloff > 0.45:
				any_strong_hit = true
		else:
			# Standing calmly in the grass parts nearby blades outward around boots.
			entry["hold_part"] = float(entry["hold_part"]) + outward * 0.48 * falloff * react

		if landing_burst > 0.05:
			var stomp_kick := outward * landing_burst * falloff * 9.5 * react
			entry["bend_vel"] = float(entry["bend_vel"]) + stomp_kick
			entry["squash_vel"] = float(entry["squash_vel"]) + landing_burst * falloff * 4.2 * react
			any_strong_hit = true

	if any_strong_hit and step_flecks_enabled and _fleck_cooldown <= 0.0:
		_spawn_step_flecks(to_local(world_pos), body_velocity)
		_fleck_cooldown = 0.16


func apply_footfall_pulse(
	world_pos: Vector2,
	move_dir: float,
	intensity: float = 1.0
) -> void:
	if _tufts.is_empty() or step_reactivity <= 0.0:
		return
	var radius := maxf(step_influence_radius * 0.95, 12.0)
	var react := maxf(step_reactivity, 0.0) * clampf(intensity, 0.2, 2.0)
	for entry in _tufts:
		var tuft_world_x := global_position.x + float(entry["local_x"])
		var dx := tuft_world_x - world_pos.x
		var abs_dx := absf(dx)
		if abs_dx >= radius:
			continue
		var falloff := pow(1.0 - abs_dx / radius, 1.8)
		var outward := signf(dx)
		if is_zero_approx(outward):
			outward = move_dir if not is_zero_approx(move_dir) else 1.0
		var kick := (move_dir * 0.65 + outward * 0.55) * falloff * 6.2 * react
		entry["bend_vel"] = float(entry["bend_vel"]) + kick
		entry["squash_vel"] = float(entry["squash_vel"]) + falloff * 2.4 * react


# Internal Setup & Building --------------------------------------------------

func _ensure_scene_nodes() -> void:
	_back_tufts_root = get_node_or_null("BackTufts") as Node2D
	if _back_tufts_root == null:
		_back_tufts_root = Node2D.new()
		_back_tufts_root.name = "BackTufts"
		add_child(_back_tufts_root)

	_front_tufts_root = get_node_or_null("FrontTufts") as Node2D
	if _front_tufts_root == null:
		_front_tufts_root = Node2D.new()
		_front_tufts_root.name = "FrontTufts"
		add_child(_front_tufts_root)

	_step_sensor = get_node_or_null("StepSensor") as Area2D
	if _step_sensor == null:
		_step_sensor = Area2D.new()
		_step_sensor.name = "StepSensor"
		add_child(_step_sensor)

	_sensor_shape = _step_sensor.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _sensor_shape == null:
		_sensor_shape = CollisionShape2D.new()
		_sensor_shape.name = "CollisionShape2D"
		_step_sensor.add_child(_sensor_shape)

	_back_tufts_root.z_index = -1
	_front_tufts_root.z_index = 1
	_step_sensor.collision_layer = 0
	# Detect Player (2), NPCs/Monsters (4), Player Roll (2048), Player Clone (4096)
	_step_sensor.collision_mask = 2 | 4 | 2048 | 4096
	_step_sensor.monitorable = false
	_step_sensor.monitoring = true


func _rebuild_patch() -> void:
	_ensure_scene_nodes()
	_clear_tuft_children(_back_tufts_root)
	_clear_tuft_children(_front_tufts_root)
	_tufts.clear()

	if _tuft_textures.is_empty():
		_build_procedural_textures()

	_update_sensor_shape()

	var rng := RandomNumberGenerator.new()
	if random_seed != 0:
		rng.seed = random_seed
	else:
		rng.seed = int(hash("interactive_grass:%d:%d:%d" % [
			int(round(position.x)),
			int(round(position.y)),
			int(round(patch_width)),
		]))

	var spacing := maxf(tuft_spacing, 6.0)
	var half_w := patch_width * 0.5
	var front_count := maxi(int(round(patch_width / spacing)), 1)
	var tuft_idx := 0

	# Back row (slightly darker & taller behind player's boots for layered depth).
	if two_layer_depth:
		var back_count := maxi(int(round(patch_width / (spacing * 1.18))), 1)
		for i in range(back_count):
			var u := 0.5 if back_count == 1 else float(i) / float(back_count - 1)
			var jitter := rng.randf_range(-spacing * 0.35, spacing * 0.35) if back_count > 1 else 0.0
			var local_x := clampf(lerpf(-half_w, half_w, u) + jitter, -half_w, half_w)
			_spawn_tuft(tuft_idx, local_x, true, rng)
			tuft_idx += 1

	# Front row (brighter foreground tufts that part right across the player's boots).
	for i in range(front_count):
		var u := 0.5 if front_count == 1 else float(i) / float(front_count - 1)
		var jitter := rng.randf_range(-spacing * 0.32, spacing * 0.32) if front_count > 1 else 0.0
		var local_x := clampf(lerpf(-half_w, half_w, u) + jitter, -half_w, half_w)
		_spawn_tuft(tuft_idx, local_x, false, rng)
		tuft_idx += 1

	_apply_tint()


func _spawn_tuft(
	index: int,
	local_x: float,
	is_back_row: bool,
	rng: RandomNumberGenerator
) -> void:
	var variant := _pick_tuft_variant(is_back_row, rng)
	var tex := _tuft_textures[variant % _tuft_textures.size()]
	var tex_w := float(tex.get_width())
	var tex_h := float(tex.get_height())

	var sprite := Sprite2D.new()
	sprite.name = "%sTuft_%d" % ["Back" if is_back_row else "Front", index]
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = tex
	sprite.centered = false
	# Anchor bottom-center of sprite cleanly at local (0, 0) so skew pivots from dirt root!
	sprite.offset = Vector2(-tex_w * 0.5, -tex_h + 1.0)
	sprite.flip_h = rng.randf() < 0.5

	var height_var := rng.randf_range(0.88, 1.18) if is_back_row else rng.randf_range(0.84, 1.12)
	var width_var := rng.randf_range(0.92, 1.10)
	var base_sx := width_var
	var base_sy := height_scale * height_var * (1.08 if is_back_row else 1.0)
	sprite.scale = Vector2(base_sx, base_sy)
	sprite.position = Vector2(local_x, 0.0 if not is_back_row else -0.5)

	var parent_root := _back_tufts_root if is_back_row else _front_tufts_root
	parent_root.add_child(sprite)

	_tufts.append({
		"index": index,
		"sprite": sprite,
		"variant": variant,
		"is_back": is_back_row,
		"local_x": local_x,
		"base_sx": base_sx,
		"base_sy": base_sy,
		"bend": 0.0,
		"bend_vel": 0.0,
		"hold_part": 0.0,
		"squash": 0.0,
		"squash_vel": 0.0,
		"stiffness": spring_stiffness * rng.randf_range(0.86, 1.18),
		"damping": spring_damping * rng.randf_range(0.88, 1.16),
		"phase": rng.randf_range(0.0, TAU),
	})


func _pick_tuft_variant(is_back_row: bool, rng: RandomNumberGenerator) -> int:
	if rng.randf() < flower_chance:
		return 3
	if biome_style == BiomeStyle.JUNGLE and rng.randf() < 0.38:
		return 4
	if is_back_row:
		var roll := rng.randf()
		if roll < 0.48:
			return 1
		if roll < 0.80:
			return 0
		return 4
	var front_roll := rng.randf()
	if front_roll < 0.38:
		return 0
	if front_roll < 0.66:
		return 2
	if front_roll < 0.86:
		return 1
	return 4


func _update_sensor_shape() -> void:
	if _sensor_shape == null:
		return
	var rect := _sensor_shape.shape as RectangleShape2D
	if rect == null:
		rect = RectangleShape2D.new()
		_sensor_shape.shape = rect
	var sense_w := patch_width + step_influence_radius * 2.0
	var sense_h := maxf(34.0 * height_scale, 28.0)
	rect.size = Vector2(sense_w, sense_h)
	_sensor_shape.position = Vector2(0.0, -sense_h * 0.5 + 4.0)


func _clear_tuft_children(container: Node2D) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.free()


func _apply_tint() -> void:
	for entry in _tufts:
		var sprite := entry.get("sprite") as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue
		var is_back := bool(entry.get("is_back", false))
		sprite.modulate = (back_row_tint * tint_color) if is_back else tint_color


func _apply_textures_to_tufts() -> void:
	if _tuft_textures.is_empty():
		return
	for entry in _tufts:
		var sprite := entry.get("sprite") as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue
		var variant := int(entry.get("variant", 0))
		sprite.texture = _tuft_textures[variant % _tuft_textures.size()]


# Step Sensor Tracking -------------------------------------------------------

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
	var vel := _read_body_velocity(body)
	apply_step_impulse(body.global_position, vel)


func _on_step_body_exited(body: Node2D) -> void:
	if body == null:
		return
	var body_id := body.get_instance_id()
	if _tracked_bodies.has(body_id):
		if is_instance_valid(body):
			var vel := _read_body_velocity(body)
			if vel.y < -140.0 or absf(vel.x) > 80.0:
				apply_step_impulse(body.global_position, vel)
		_tracked_bodies.erase(body_id)


func _register_body(body: Node2D) -> void:
	var body_id := body.get_instance_id()
	if _tracked_bodies.has(body_id):
		return
	var vel := _read_body_velocity(body)
	_tracked_bodies[body_id] = {
		"ref": weakref(body),
		"last_pos": body.global_position,
		"last_vy": vel.y,
		"step_accum": 0.0,
	}


func _poll_tracked_bodies(dt: float) -> void:
	# Also pick up any bodies currently overlapping the sensor (handles test teleports/spawns).
	if _step_sensor != null and is_instance_valid(_step_sensor) and _step_sensor.monitoring:
		for body in _step_sensor.get_overlapping_bodies():
			if body is Node2D:
				_register_body(body as Node2D)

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
		var derived_vel := (pos - last_pos) / maxf(dt, 0.001)
		var vel := _read_body_velocity(body)
		if vel.length_squared() < 1.0 and derived_vel.length_squared() > 1.0:
			vel = derived_vel

		var prev_vy := float(state["last_vy"])
		# Detect a landing stomp inside the grass (fast fall suddenly stops at ground).
		var effective_vel := vel
		if prev_vy > 150.0 and vel.y <= 40.0:
			effective_vel.y = prev_vy

		apply_step_impulse(pos, effective_vel)

		# Rhythmic footfall rustle every ~26 px walked across the grass.
		var dx_step := absf(pos.x - last_pos.x)
		if absf(vel.x) > 35.0 and dx_step > 0.01:
			var accum := float(state["step_accum"]) + dx_step
			if accum >= 26.0:
				accum = fmod(accum, 26.0)
				apply_footfall_pulse(
					pos,
					signf(vel.x),
					clampf(absf(vel.x) / 220.0, 0.45, 1.5)
				)
			state["step_accum"] = accum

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


# Ambient Wind & Pixel Step Flecks -------------------------------------------

func _sample_wind_clock() -> float:
	if not Engine.is_editor_hint() and is_inside_tree():
		var weather := get_node_or_null("/root/WeatherSystem")
		if weather != null and weather.has_method("get_weather_clock"):
			var clock := float(weather.call("get_weather_clock"))
			if clock > 0.0:
				return clock
	return _elapsed_time


func _sample_weather_wind_multiplier() -> float:
	if Engine.is_editor_hint() or not is_inside_tree():
		return 1.0
	var weather := get_node_or_null("/root/WeatherSystem")
	if weather == null or not weather.has_method("get_active_weather"):
		return 1.0
	var weather_id := StringName(weather.call("get_active_weather"))
	match weather_id:
		&"weather/storm", &"weather/storm-1to1", &"weather/blizzard":
			return 1.85
		&"weather/rain", &"weather/rain-1to1":
			return 1.35
		_:
			return 1.0


func _compute_wind_bend(
	world_x: float,
	wind_clock: float,
	phase: float,
	weather_mult: float
) -> float:
	var strength := maxf(wind_strength, 0.0) * weather_mult
	if strength <= 0.0:
		return 0.0
	var gust := 0.62 + 0.38 * sin(wind_clock * 0.42 + world_x * 0.0045)
	var primary := sin(wind_clock * 1.55 + world_x * 0.024 + phase * 0.25)
	var ripple := 0.30 * sin(wind_clock * 2.95 + world_x * 0.055 + phase * 0.7)
	return (primary + ripple) * gust * 0.11 * strength


func _spawn_step_flecks(local_origin: Vector2, body_velocity: Vector2) -> void:
	if _flecks.size() >= 24:
		return
	var pal := _get_biome_palette()
	var base_dir := signf(body_velocity.x)
	for i in range(3):
		var spread_x := (
			base_dir * randf_range(18.0, 62.0) + randf_range(-24.0, 24.0)
			if not is_zero_approx(base_dir)
			else randf_range(-52.0, 52.0)
		)
		var col: Color = pal["H"] if i == 0 else (pal["L"] if i == 1 else pal["M"])
		_flecks.append({
			"pos": Vector2(local_origin.x + randf_range(-8.0, 8.0), randf_range(-10.0, -3.0)),
			"vel": Vector2(spread_x, randf_range(-95.0, -48.0)),
			"life": 0.0,
			"max_life": randf_range(0.24, 0.40),
			"size": 2.0 if i < 2 else 1.0,
			"color": col * tint_color,
		})
	queue_redraw()


# Procedural Pixel-Art Texture Builders (Headless-Safe, Non-Static) ----------

func _build_procedural_textures() -> void:
	var pal := _get_biome_palette()
	_tuft_textures = [
		_make_pixel_texture(TUFT_CROWN, pal, use_normal_map),
		_make_pixel_texture(TUFT_TALL, pal, use_normal_map),
		_make_pixel_texture(TUFT_LOW, pal, use_normal_map),
		_make_pixel_texture(TUFT_FLOWER, pal, use_normal_map),
		_make_pixel_texture(TUFT_FERN, pal, use_normal_map),
	]


func _get_biome_palette() -> Dictionary:
	match biome_style:
		BiomeStyle.JUNGLE:
			return {
				"O": Color(0.075, 0.145, 0.075, 1.0),
				"D": Color(0.118, 0.265, 0.125, 1.0),
				"M": Color(0.195, 0.435, 0.175, 1.0),
				"L": Color(0.345, 0.630, 0.220, 1.0),
				"H": Color(0.565, 0.820, 0.305, 1.0),
				"Y": Color(0.960, 0.720, 0.180, 1.0),
				"W": Color(1.000, 0.945, 0.680, 1.0),
				"R": Color(0.910, 0.380, 0.180, 1.0),
			}
		BiomeStyle.AUTUMN:
			return {
				"O": Color(0.165, 0.125, 0.065, 1.0),
				"D": Color(0.325, 0.255, 0.110, 1.0),
				"M": Color(0.515, 0.430, 0.155, 1.0),
				"L": Color(0.715, 0.610, 0.220, 1.0),
				"H": Color(0.895, 0.790, 0.350, 1.0),
				"Y": Color(0.955, 0.630, 0.195, 1.0),
				"W": Color(0.990, 0.935, 0.720, 1.0),
				"R": Color(0.815, 0.325, 0.155, 1.0),
			}
		_:
			# MEADOW: harmonized with weeds.png, tall_meadow_grass_strip.png, and tileset 1.png
			return {
				"O": Color(0.086, 0.161, 0.078, 1.0),
				"D": Color(0.145, 0.294, 0.118, 1.0),
				"M": Color(0.235, 0.459, 0.157, 1.0),
				"L": Color(0.388, 0.639, 0.204, 1.0),
				"H": Color(0.588, 0.812, 0.294, 1.0),
				"Y": Color(0.955, 0.722, 0.180, 1.0),
				"W": Color(1.000, 0.953, 0.690, 1.0),
				"R": Color(0.878, 0.416, 0.169, 1.0),
			}


func _make_pixel_texture(
	pattern: PackedStringArray,
	palette: Dictionary,
	include_normal: bool
) -> Texture2D:
	var height := pattern.size()
	var width := pattern[0].length() if height > 0 else 1
	var diffuse_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	diffuse_img.fill(Color(0.0, 0.0, 0.0, 0.0))

	for y in range(height):
		var row := pattern[y]
		for x in range(mini(width, row.length())):
			var ch := row.substr(x, 1)
			if ch == "." or not palette.has(ch):
				continue
			diffuse_img.set_pixel(x, y, palette[ch] as Color)

	var diffuse_tex := ImageTexture.create_from_image(diffuse_img)
	if not include_normal:
		return diffuse_tex

	var normal_img := _build_normal_image(pattern)
	var normal_tex := ImageTexture.create_from_image(normal_img)
	var canvas_tex := CanvasTexture.new()
	canvas_tex.diffuse_texture = diffuse_tex
	canvas_tex.normal_texture = normal_tex
	return canvas_tex


func _build_normal_image(pattern: PackedStringArray) -> Image:
	var height := pattern.size()
	var width := pattern[0].length() if height > 0 else 1
	var normal_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	normal_img.fill(Color(0.5, 0.5, 1.0, 0.0))

	var denom_x := maxf(float(width - 1), 1.0)
	var denom_y := maxf(float(height - 1), 1.0)
	for y in range(height):
		var row := pattern[y]
		for x in range(mini(width, row.length())):
			var ch := row.substr(x, 1)
			if ch == ".":
				continue
			var nx := lerpf(-0.48, 0.48, float(x) / denom_x)
			var ny := lerpf(-0.55, 0.35, float(y) / denom_y)
			if ch == "H" or ch == "W" or ch == "Y":
				ny -= 0.16
			elif ch == "D" or ch == "O":
				ny += 0.14
			var nz := sqrt(maxf(1.0 - nx * nx - ny * ny, 0.15))
			var n := Vector3(nx, ny, nz).normalized()
			normal_img.set_pixel(
				x,
				y,
				Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0)
			)
	return normal_img
