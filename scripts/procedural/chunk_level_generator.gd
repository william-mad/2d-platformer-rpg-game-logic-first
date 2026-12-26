class_name ChunkLevelGenerator
extends Node2D

## Deterministic Seeded Chunk-Stitching Level Generator (Spelunky / Dead Cells style).
##
## Stitches [START] + N weighted MID chunks (avoiding immediate back-to-back repeats)
## + [END] by snapping each chunk's EntrySocket to the previous chunk's ExitSocket.
## Populates weighted monsters, loot/spell books, optional rope anchors, outer
## containment bounds, pit-fall recovery, and Player Camera2D limits.

signal level_generated(report: Dictionary)

const DEFAULT_START_CHUNK: PackedScene = preload("res://scenes/procedural/chunks/start_clearing.tscn")
const DEFAULT_END_CHUNK: PackedScene = preload("res://scenes/procedural/chunks/end_shrine.tscn")
const DEFAULT_MID_CHUNKS: Array[PackedScene] = [
	preload("res://scenes/procedural/chunks/mid_open_trail_breather.tscn"),
	preload("res://scenes/procedural/chunks/mid_stepped_ledges.tscn"),
	preload("res://scenes/procedural/chunks/mid_split_high_low.tscn"),
	preload("res://scenes/procedural/chunks/mid_bat_canopy_gallery.tscn"),
	preload("res://scenes/procedural/chunks/mid_rocket_runway.tscn"),
	preload("res://scenes/procedural/chunks/mid_rope_chasm.tscn"),
	preload("res://scenes/procedural/chunks/mid_vertical_climb.tscn"),
	preload("res://scenes/procedural/chunks/mid_dash_tunnel.tscn"),
	preload("res://scenes/procedural/chunks/mid_combat_arena.tscn"),
	preload("res://scenes/procedural/chunks/mid_secret_alcove.tscn"),
	preload("res://scenes/procedural/chunks/mid_descent_cascade.tscn"),
	preload("res://scenes/procedural/chunks/mid_ruin_pillars.tscn"),
]

const OVERHEAD_ROPE_ANCHOR_SCENE: PackedScene = preload("res://scenes/procedural/props/overhead_rope_anchor.tscn")
const SWINGING_VINE_SCENE_PATH: String = "res://scenes/things/swinging_vine.tscn"
const WORLD_LOOT_SCENE: PackedScene = preload("res://scenes/items/world_loot_container.tscn")
const SPELL_BOOK_SCENE: PackedScene = preload("res://scenes/instances/spell_book_pickup.tscn")
const BAT_SCENE: PackedScene = preload("res://scenes/monsters/bat.tscn")
const SPORE_ROCKET_SCENE: PackedScene = preload("res://scenes/monsters/spore_rocket.tscn")

const MONSTER_POOL: Array[Dictionary] = [
	{
		"id": &"slime",
		"scene": preload("res://scenes/monsters/slime.tscn"),
		"base_weight": 3.2,
		"min_tier": 1,
	},
	{
		"id": &"sporeling",
		"scene": preload("res://scenes/monsters/sporeling.tscn"),
		"base_weight": 2.8,
		"min_tier": 1,
	},
	{
		"id": &"puffshroom",
		"scene": preload("res://scenes/monsters/puffshroom.tscn"),
		"base_weight": 2.2,
		"min_tier": 1,
	},
	{
		"id": &"spore_rocket",
		"scene": preload("res://scenes/monsters/spore_rocket.tscn"),
		"base_weight": 1.8,
		"min_tier": 2,
	},
]

const SPELL_BOOK_ITEMS: Array[Resource] = [
	preload("res://data/items/books/tome_earth_projectile.tres"),
	preload("res://data/items/books/tome_earth_burst.tres"),
	preload("res://data/items/books/tome_earth_wall.tres"),
	preload("res://data/items/books/tome_fire_1.tres"),
	preload("res://data/items/books/tome_fire_2.tres"),
	preload("res://data/items/books/tome_fire_3.tres"),
]

const LOOT_CACHE_TABLE: Array[Dictionary] = [
	{"item_id": &"gold_coin", "min_qty": 6, "max_qty": 16, "weight": 4.0},
	{"item_id": &"smoke_bomb", "min_qty": 1, "max_qty": 2, "weight": 2.0},
	{"item_id": &"cooked_slime_meat", "min_qty": 1, "max_qty": 2, "weight": 2.2},
	{"item_id": &"slime_gel", "min_qty": 2, "max_qty": 4, "weight": 1.8},
	{"item_id": &"sporeling_cap", "min_qty": 1, "max_qty": 3, "weight": 1.6},
	{"item_id": &"toxic_puff_sac", "min_qty": 1, "max_qty": 2, "weight": 1.2},
]

const MIN_CAMERA_SPAN := Vector2(754.0, 496.0)
const WALL_THICKNESS: float = 64.0

@export_group("Seed & Structure")
## 0 auto-rolls a fresh non-zero seed on each entry / generation.
@export var run_seed: int = 0
@export_range(1, 24, 1) var mid_chunk_count: int = 10
@export_range(1, 99, 1) var depth: int = 1
@export var auto_generate_on_ready: bool = true
## When true, chunks whose main path requires specific abilities (e.g., bottomless
## rope chasms) only enter the pool once the player has unlocked those abilities.
## Chunks with optional skill-gated alternative routes are always eligible.
@export var respect_ability_requirements: bool = true
@export var start_chunk_scene: PackedScene
@export var end_chunk_scene: PackedScene
@export var mid_chunk_scenes: Array[PackedScene] = []

@export_group("Spawning & Difficulty Scaling")
@export var spawn_monsters: bool = true
@export var spawn_roosting_bats: bool = true
@export var spawn_rocket_lines: bool = true
@export var spawn_loot: bool = true
@export var spawn_optional_rope_anchors: bool = false
@export_range(0.0, 1.0, 0.05) var monster_spawn_chance: float = 0.65
@export_range(0.0, 1.0, 0.05) var bat_roost_spawn_chance: float = 0.62
@export_range(0.0, 1.0, 0.05) var loot_spawn_chance: float = 0.56
@export_range(0.0, 1.0, 0.05) var optional_rope_anchor_chance: float = 0.55
## Additional HP multiplier per difficulty step as the player moves deeper into the level / depths.
@export_range(0.0, 1.0, 0.05) var progressive_hp_scale_per_tier: float = 0.16

@export_group("Bounds & Pit Safety")
@export var player_path: NodePath = NodePath("../Player")
@export_range(0.0, 20.0, 0.5) var pit_damage: float = 2.0
@export_range(32.0, 640.0, 8.0, "suffix:px") var pit_fall_margin: float = 72.0
@export_range(128.0, 960.0, 16.0, "suffix:px") var ceiling_margin: float = 360.0
@export var camera_padding: Vector2 = Vector2(36.0, 72.0)

var active_seed: int = 0
var spawned_chunks: Array[LevelChunk] = []
var spawned_monsters: Array[Node2D] = []
var spawned_bats: Array[Node2D] = []
var spawned_rocket_lines: Array[Dictionary] = []
var spawned_loot: Array[Node2D] = []
var spawned_optional_anchors: Array[Node2D] = []
var reward_or_trap_spots: Array[Vector2] = []
var world_bounds: Rect2 = Rect2()
var last_generation_report: Dictionary = {}

var _generated_root: Node2D
var _chunks_container: Node2D
var _bounds_container: Node2D
var _monsters_container: Node2D
var _loot_container: Node2D
var _anchors_container: Node2D
var _pit_hazard_area: Area2D
var _mid_catalog_cache: Array[Dictionary] = []
var _last_safe_player_pos: Vector2 = Vector2.ZERO
var _has_safe_player_pos: bool = false
var _pit_recovery_cooldown: float = 0.0
var _roll_nonce: int = 0


func _enter_tree() -> void:
	add_to_group(&"chunk_level_generator")


func _ready() -> void:
	# Run after Player._physics_process (priority 0) so is_on_floor() and global_position
	# reflect the current tick's move_and_slide() before recording safe respawn spots.
	process_physics_priority = 10
	_ensure_default_chunk_pool()
	_ensure_generated_containers()
	if auto_generate_on_ready:
		generate_level(run_seed)
		call_deferred("_post_ready_sync_player_and_camera")
	set_physics_process(true)


func _exit_tree() -> void:
	clear_generated_level(false)


func _physics_process(delta: float) -> void:
	if _pit_recovery_cooldown > 0.0:
		_pit_recovery_cooldown = maxf(_pit_recovery_cooldown - delta, 0.0)

	if world_bounds.size.x <= 0.0 or spawned_chunks.is_empty():
		return

	var player := _resolve_player()
	if player != null and is_instance_valid(player) and player is CharacterBody2D:
		var body := player as CharacterBody2D
		if not bool(body.get("dead")):
			var pit_trigger_y := get_pit_trigger_y_at_x(body.global_position.x)
			if body.global_position.y >= pit_trigger_y:
				if _pit_recovery_cooldown <= 0.0:
					recover_player_from_pit(body)
				return
			if body.is_on_floor():
				var safe_snap := _probe_solid_safe_respawn_point(body.global_position)
				if safe_snap.get("valid", false):
					_last_safe_player_pos = safe_snap["position"] as Vector2
					_has_safe_player_pos = true

	# Clean up any monsters that fall below their chunk's pit plane.
	for i in range(spawned_monsters.size() - 1, -1, -1):
		var m := spawned_monsters[i]
		if m == null or not is_instance_valid(m):
			spawned_monsters.remove_at(i)
			continue
		if m.global_position.y >= get_pit_trigger_y_at_x(m.global_position.x):
			spawned_monsters.remove_at(i)
			m.queue_free()


# Public API ------------------------------------------------------------------

func generate_level(seed_override: int = -1, mid_count_override: int = -1) -> Dictionary:
	_ensure_default_chunk_pool()
	_ensure_generated_containers()

	var player := _resolve_player()
	_prepare_player_before_rebuild(player)
	clear_generated_level(not Engine.is_in_physics_frame())

	var target_mid_count := mid_chunk_count if mid_count_override < 0 else maxi(mid_count_override, 0)
	active_seed = _resolve_seed(seed_override)

	var rng := RandomNumberGenerator.new()
	rng.seed = active_seed

	var selected_scenes := _select_chunk_scenes(rng, target_mid_count)
	var chunk_records: Array[Dictionary] = []
	var prev_exit_world := Vector2.ZERO
	var bounds_initialized := false
	world_bounds = Rect2()

	for index in range(selected_scenes.size()):
		var packed := selected_scenes[index]
		if packed == null:
			continue
		var instance := packed.instantiate()
		var chunk := instance as LevelChunk
		if chunk == null:
			if instance != null:
				instance.free()
			continue

		chunk.name = "%02d_%s" % [index, String(chunk.get_chunk_id())]
		_chunks_container.add_child(chunk)
		if index == 0:
			chunk.align_entry_to_world_position(Vector2.ZERO)
		else:
			chunk.align_entry_to_world_position(prev_exit_world)

		var entry_world := chunk.get_entry_world_position()
		var exit_world := chunk.get_exit_world_position()
		prev_exit_world = exit_world
		spawned_chunks.append(chunk)

		var chunk_world_bounds := chunk.get_world_bounds()
		if not bounds_initialized:
			world_bounds = chunk_world_bounds
			bounds_initialized = true
		else:
			world_bounds = world_bounds.merge(chunk_world_bounds)

		var chunk_progress := _compute_chunk_progress(index, selected_scenes.size())
		var chunk_difficulty := compute_progressive_difficulty(chunk_progress, depth)
		chunk_records.append({
			"index": index,
			"chunk_id": chunk.get_chunk_id(),
			"display_name": chunk.get_display_name(),
			"role": chunk.get_chunk_role(),
			"difficulty_tier": chunk.get_difficulty_tier(),
			"level_progress": chunk_progress,
			"difficulty_score": chunk_difficulty,
			"tags": chunk.get_tags(),
			"global_position": chunk.global_position,
			"entry_world": entry_world,
			"exit_world": exit_world,
		})
		for spot in chunk.get_reward_or_trap_markers():
			var spot_pos := spot.global_position if spot.is_inside_tree() else chunk.global_position + spot.position
			reward_or_trap_spots.append(spot_pos)

	_build_outer_bounds_and_pit()
	var spawned_monster_records: Array[Dictionary] = _populate_monsters(rng) if spawn_monsters else ([] as Array[Dictionary])
	var spawned_bat_records: Array[Dictionary] = _populate_roosting_bats(rng) if (spawn_monsters and spawn_roosting_bats) else ([] as Array[Dictionary])
	var spawned_rocket_line_records: Array[Dictionary] = _populate_rocket_lines(rng) if (spawn_monsters and spawn_rocket_lines) else ([] as Array[Dictionary])
	var spawned_loot_records: Array[Dictionary] = _populate_loot(rng) if spawn_loot else ([] as Array[Dictionary])
	var spawned_anchor_positions: Array[Vector2] = _populate_optional_rope_anchors(rng) if spawn_optional_rope_anchors else ([] as Array[Vector2])

	_has_safe_player_pos = false
	var start_spawn_pos := get_start_spawn_world_position()
	_last_safe_player_pos = start_spawn_pos
	_has_safe_player_pos = true

	if player != null and is_instance_valid(player) and player.is_node_ready():
		_place_player_at_start(player, true)
		apply_camera_limits(player)

	var chunk_ids: Array[StringName] = []
	for rec in chunk_records:
		chunk_ids.append(rec["chunk_id"] as StringName)

	last_generation_report = {
		"seed": active_seed,
		"depth": depth,
		"mid_chunk_count": target_mid_count,
		"chunk_count": spawned_chunks.size(),
		"chunk_ids": chunk_ids,
		"chunks": chunk_records,
		"world_bounds": world_bounds,
		"start_spawn_position": start_spawn_pos,
		"monsters": spawned_monster_records,
		"bats": spawned_bat_records,
		"rocket_lines": spawned_rocket_line_records,
		"loot": spawned_loot_records,
		"reward_or_trap_spots": reward_or_trap_spots.duplicate(),
		"optional_anchors": spawned_anchor_positions,
	}
	level_generated.emit(last_generation_report)
	return last_generation_report


func reroll_seed(advance_depth: bool = false) -> Dictionary:
	if advance_depth:
		depth += 1
	var next_seed := _roll_fresh_seed(active_seed)
	run_seed = next_seed
	return generate_level(next_seed)


func set_and_generate_seed(new_seed: int) -> Dictionary:
	run_seed = maxi(new_seed, 0)
	return generate_level(run_seed)


func clear_generated_level(immediate_free: bool = false) -> void:
	spawned_chunks.clear()
	spawned_monsters.clear()
	spawned_bats.clear()
	spawned_rocket_lines.clear()
	spawned_loot.clear()
	spawned_optional_anchors.clear()
	reward_or_trap_spots.clear()
	_pit_hazard_area = null
	world_bounds = Rect2()

	if _generated_root == null or not is_instance_valid(_generated_root):
		return

	for container: Node in [
		_monsters_container,
		_loot_container,
		_anchors_container,
		_bounds_container,
		_chunks_container,
	]:
		if container == null or not is_instance_valid(container):
			continue
		var children := container.get_children()
		for child in children:
			container.remove_child(child)
			if immediate_free:
				child.free()
			else:
				child.queue_free()


func get_start_chunk() -> LevelChunk:
	return spawned_chunks[0] if not spawned_chunks.is_empty() else null


func get_end_chunk() -> LevelChunk:
	return spawned_chunks[spawned_chunks.size() - 1] if not spawned_chunks.is_empty() else null


func get_start_spawn_world_position() -> Vector2:
	var start_chunk := get_start_chunk()
	if start_chunk == null:
		return global_position + Vector2(240.0, -8.0)
	var marker := start_chunk.get_player_spawn_marker(&"from_path_to_jungle")
	if marker != null:
		return marker.global_position if marker.is_inside_tree() else start_chunk.global_position + marker.position
	return start_chunk.get_entry_world_position() + Vector2(240.0, -8.0)


func get_chunk_sequence_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for chunk in spawned_chunks:
		if chunk != null and is_instance_valid(chunk):
			ids.append(chunk.get_chunk_id())
	return ids


func get_pit_hazard_area() -> Area2D:
	return _pit_hazard_area


func get_chunk_at_x(world_x: float) -> LevelChunk:
	for chunk in spawned_chunks:
		if chunk == null or not is_instance_valid(chunk):
			continue
		var wb := chunk.get_world_bounds()
		if world_x >= wb.position.x - 1.0 and world_x <= wb.end.x + 1.0:
			return chunk
	return null


func get_pit_trigger_y_at_x(world_x: float) -> float:
	var chunk := get_chunk_at_x(world_x)
	if chunk != null:
		return chunk.get_world_bounds().end.y + pit_fall_margin
	return world_bounds.end.y + pit_fall_margin


func apply_camera_limits(player: Node = null) -> Dictionary:
	var target_player := player if player != null else _resolve_player()
	if target_player == null or not is_instance_valid(target_player):
		return {}
	var camera := _resolve_player_camera(target_player)
	if camera == null:
		return {}

	var left := floorf(world_bounds.position.x - camera_padding.x)
	var right := ceilf(world_bounds.end.x + camera_padding.x)
	var top := floorf(world_bounds.position.y - camera_padding.y)
	var bottom := ceilf(world_bounds.end.y + camera_padding.y)

	if right - left < MIN_CAMERA_SPAN.x:
		var extra_x := (MIN_CAMERA_SPAN.x - (right - left)) * 0.5
		left -= extra_x
		right += extra_x
	if bottom - top < MIN_CAMERA_SPAN.y:
		var extra_y := (MIN_CAMERA_SPAN.y - (bottom - top)) * 0.5
		top -= extra_y
		bottom += extra_y

	camera.limit_left = int(floorf(left))
	camera.limit_right = int(ceilf(right))
	camera.limit_top = int(floorf(top))
	camera.limit_bottom = int(ceilf(bottom))

	if target_player.has_method("reset_camera_smoothing"):
		target_player.call("reset_camera_smoothing")
	else:
		camera.reset_smoothing()
		camera.force_update_scroll()

	return {
		"limit_left": camera.limit_left,
		"limit_right": camera.limit_right,
		"limit_top": camera.limit_top,
		"limit_bottom": camera.limit_bottom,
	}


func recover_player_from_pit(player: Node2D) -> Vector2:
	if player == null or not is_instance_valid(player):
		return Vector2.ZERO
	if _pit_recovery_cooldown > 0.0:
		return player.global_position
	_pit_recovery_cooldown = 0.25

	if "rope" in player:
		var rope_node: Node = player.get("rope") as Node
		if rope_node != null:
			if rope_node.has_method("cancel_pending_throw"):
				rope_node.call("cancel_pending_throw")
			if rope_node.has_method("detach"):
				rope_node.call("detach")

	if pit_damage > 0.0 and player.has_method("take_damage") and not bool(player.get("dead")):
		player.call("take_damage", pit_damage, player.global_position + Vector2(0.0, 48.0), _pit_hazard_area, 0.0)

	if bool(player.get("dead")):
		return player.global_position

	var safe_pos := _resolve_nearest_safe_respawn(player.global_position)
	player.global_position = safe_pos
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO
	if player.has_method("clear_wall_jump_momentum"):
		player.call("clear_wall_jump_momentum")
	if "gravity_multiplier" in player:
		player.set("gravity_multiplier", 1.0)
	var idle_state := player.get_node_or_null("States/Idle")
	if idle_state != null and player.has_method("change_state"):
		player.call("change_state", idle_state)
	if player.has_method("reset_camera_smoothing"):
		player.call("reset_camera_smoothing")
	return safe_pos


# Internal Generation Steps ---------------------------------------------------

func _post_ready_sync_player_and_camera() -> void:
	var player := _resolve_player()
	if player == null or not is_instance_valid(player):
		return
	var start_chunk := get_start_chunk()
	var needs_placement := true
	if start_chunk != null:
		var start_rect := start_chunk.get_world_bounds().grow(64.0)
		if start_rect.has_point(player.global_position):
			needs_placement = false
	if needs_placement:
		_place_player_at_start(player, false)
	apply_camera_limits(player)


func _prepare_player_before_rebuild(player: Node) -> void:
	if player == null or not is_instance_valid(player):
		return
	if "rope" in player:
		var rope_node: Node = player.get("rope") as Node
		if rope_node != null and rope_node.has_method("detach"):
			rope_node.call("detach")
	if "interaction_router" in player:
		var router: Node = player.get("interaction_router") as Node
		if router != null and router.has_method("clear_candidates"):
			router.call("clear_candidates")


func _place_player_at_start(player: Node, reset_velocity: bool) -> void:
	if not (player is Node2D):
		return
	var spawn_pos := get_start_spawn_world_position()
	(player as Node2D).global_position = spawn_pos
	if reset_velocity and player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO
	if player.has_method("apply_facing_left"):
		player.call("apply_facing_left", false)


func _resolve_seed(seed_override: int) -> int:
	if seed_override > 0:
		return seed_override
	if seed_override == 0:
		return _roll_fresh_seed(active_seed)
	if run_seed > 0:
		return run_seed
	return _roll_fresh_seed(active_seed)


func _roll_fresh_seed(avoid_seed: int = 0) -> int:
	_roll_nonce += 1
	var entropy := RandomNumberGenerator.new()
	entropy.randomize()
	var candidate := int(abs((entropy.randi() ^ int(Time.get_ticks_usec()) ^ (_roll_nonce * 2654435761)) & 0x7FFFFFFF))
	if candidate <= 0:
		candidate = 10007 + _roll_nonce
	if candidate == avoid_seed:
		candidate = ((candidate + 7919) & 0x7FFFFFFF)
		if candidate <= 0:
			candidate = 7919
	return candidate


func _ensure_default_chunk_pool() -> void:
	if start_chunk_scene == null:
		start_chunk_scene = DEFAULT_START_CHUNK
	if end_chunk_scene == null:
		end_chunk_scene = DEFAULT_END_CHUNK
	if mid_chunk_scenes.is_empty():
		mid_chunk_scenes = DEFAULT_MID_CHUNKS.duplicate()
	_rebuild_mid_catalog_cache()


func _rebuild_mid_catalog_cache() -> void:
	_mid_catalog_cache.clear()
	for scene in mid_chunk_scenes:
		if scene == null:
			continue
		var probe := scene.instantiate() as LevelChunk
		if probe == null:
			continue
		_mid_catalog_cache.append({
			"scene": scene,
			"chunk_id": probe.get_chunk_id(),
			"weight": probe.get_weight(),
			"difficulty_tier": probe.get_difficulty_tier(),
			"elevation_delta": probe.get_elevation_delta(),
			"tags": probe.get_tags(),
			"required_abilities": probe.get_required_abilities(),
			"skill_route_abilities": probe.get_skill_route_abilities(),
			"allow_consecutive_repeat": probe.allows_consecutive_repeat(),
		})
		probe.free()


func compute_progressive_difficulty(level_progress: float, run_depth: int = -1) -> float:
	var resolved_depth := depth if run_depth < 0 else maxi(run_depth, 1)
	var clamped_progress := clampf(level_progress, 0.0, 1.0)
	# Monotonically scales from 1.0 at start of depth 1 up through 3.0+ at late run / higher depths.
	return 1.0 + clamped_progress * 2.0 + float(maxi(resolved_depth - 1, 0)) * 0.85


func _compute_chunk_progress(chunk_index: int, total_chunks: int) -> float:
	if total_chunks <= 2:
		return 0.0
	var mid_total := maxi(total_chunks - 2, 1)
	var mid_slot := clampi(chunk_index - 1, 0, mid_total - 1)
	if mid_total <= 1:
		return 0.5
	return float(mid_slot) / float(mid_total - 1)


func _entry_meets_ability_requirements(entry: Dictionary) -> bool:
	if not respect_ability_requirements:
		return true
	var required: Array = entry.get("required_abilities", [])
	if required.is_empty():
		return true
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null or not progression.has_method("is_ability_unlocked"):
		return false
	for ability_variant in required:
		var ability_id := StringName(ability_variant)
		if ability_id != &"" and not bool(progression.call("is_ability_unlocked", ability_id)):
			return false
	return true


func _select_chunk_scenes(rng: RandomNumberGenerator, count: int) -> Array[PackedScene]:
	var sequence: Array[PackedScene] = []
	if start_chunk_scene != null:
		sequence.append(start_chunk_scene)

	var eligible_pool: Array[Dictionary] = []
	for entry in _mid_catalog_cache:
		if _entry_meets_ability_requirements(entry):
			eligible_pool.append(entry)
	if eligible_pool.is_empty():
		eligible_pool = _mid_catalog_cache.duplicate()

	var prev_chunk_id: StringName = &""
	var prev_was_breather: bool = false
	var chunks_since_breather: int = 0
	var usage_counts: Dictionary = {}
	var cumulative_y: float = 0.0

	for slot in range(count):
		if eligible_pool.is_empty():
			break
		var candidates: Array[Dictionary] = []
		for entry in eligible_pool:
			var cid: StringName = entry["chunk_id"]
			if cid == prev_chunk_id and not bool(entry["allow_consecutive_repeat"]) and eligible_pool.size() > 1:
				continue
			candidates.append(entry)
		if candidates.is_empty():
			candidates = eligible_pool.duplicate()

		var weights: Array[float] = []
		var total_weight := 0.0
		var slot_progress := float(slot) / float(maxi(count - 1, 1))
		var target_difficulty := compute_progressive_difficulty(slot_progress, depth)

		for entry in candidates:
			var w := float(entry["weight"])
			var cid: StringName = entry["chunk_id"]
			var entry_tags: Array = entry.get("tags", [])
			var is_breather := entry_tags.has(&"breather") or entry_tags.has(&"flat_ground")
			var used := int(usage_counts.get(cid, 0))
			# Encourage rich variety before repeating chunks in long levels.
			w *= pow(0.42, float(used))

			# Progressive difficulty curve: early slots favor Tier 1, late slots / deeper runs favor Tier 2-3!
			var tier := float(int(entry["difficulty_tier"]))
			var tier_distance := absf(tier - clampf(target_difficulty, 1.0, 3.0))
			w *= clampf(1.55 - tier_distance * 0.55, 0.22, 1.65)
			if slot_progress < 0.25 and int(entry["difficulty_tier"]) >= 3 and depth <= 1:
				w *= 0.20
			elif slot_progress >= 0.65 and int(entry["difficulty_tier"]) >= 2:
				w *= 1.45

			# Pacing rhythm: interleave open straight-ground breather/runner stretches periodically
			# so bigger levels breathe and provide natural staging zones for rewards/traps.
			if is_breather:
				if prev_was_breather:
					w *= 0.18
				elif chunks_since_breather >= 2:
					w *= 2.35
				elif slot == 0:
					w *= 1.4

			# Gentle elevation balancing so stacked vertical chunks stay readable.
			var dy := float(entry["elevation_delta"])
			if cumulative_y <= -240.0:
				if dy > 0.0:
					w *= 2.0
				elif dy < 0.0:
					w *= 0.3
			elif cumulative_y >= 240.0:
				if dy < 0.0:
					w *= 2.0
				elif dy > 0.0:
					w *= 0.3

			w = maxf(w, 0.02)
			weights.append(w)
			total_weight += w

		var roll := rng.randf() * total_weight
		var chosen := candidates[candidates.size() - 1]
		var running := 0.0
		for i in range(candidates.size()):
			running += weights[i]
			if roll <= running:
				chosen = candidates[i]
				break

		sequence.append(chosen["scene"] as PackedScene)
		prev_chunk_id = chosen["chunk_id"] as StringName
		var chosen_tags: Array = chosen.get("tags", [])
		prev_was_breather = chosen_tags.has(&"breather") or chosen_tags.has(&"flat_ground")
		chunks_since_breather = 0 if prev_was_breather else (chunks_since_breather + 1)
		usage_counts[prev_chunk_id] = int(usage_counts.get(prev_chunk_id, 0)) + 1
		cumulative_y += float(chosen["elevation_delta"])

	if end_chunk_scene != null:
		sequence.append(end_chunk_scene)
	return sequence


func _ensure_generated_containers() -> void:
	if _generated_root != null and is_instance_valid(_generated_root):
		return
	_generated_root = get_node_or_null("GeneratedRoot") as Node2D
	if _generated_root == null:
		_generated_root = Node2D.new()
		_generated_root.name = "GeneratedRoot"
		add_child(_generated_root)

	_chunks_container = _ensure_child_node2d(_generated_root, "Chunks")
	_bounds_container = _ensure_child_node2d(_generated_root, "OuterBounds")
	_anchors_container = _ensure_child_node2d(_generated_root, "OptionalRopeAnchors")
	_monsters_container = _ensure_child_node2d(_generated_root, "SpawnedMonsters")
	_loot_container = _ensure_child_node2d(_generated_root, "SpawnedLoot")


func _ensure_child_node2d(parent: Node, child_name: String) -> Node2D:
	var existing := parent.get_node_or_null(child_name) as Node2D
	if existing != null:
		return existing
	var created := Node2D.new()
	created.name = child_name
	parent.add_child(created)
	return created


func _build_outer_bounds_and_pit() -> void:
	if world_bounds.size.x <= 1.0 or world_bounds.size.y <= 1.0:
		return

	var top_y := world_bounds.position.y - ceiling_margin
	var pit_y := world_bounds.end.y + pit_fall_margin
	var total_height := (pit_y + 256.0) - (top_y - 128.0)
	var mid_y := (top_y - 128.0) + total_height * 0.5
	var total_width := world_bounds.size.x + 512.0
	var mid_x := world_bounds.position.x + world_bounds.size.x * 0.5

	# Left outer containment wall (placed just past ReturnToJungleBoundary trigger)
	_create_wall_body(
		"LeftBoundaryWall",
		Vector2(world_bounds.position.x - WALL_THICKNESS * 0.5 - 16.0, mid_y),
		Vector2(WALL_THICKNESS, total_height)
	)
	# Right outer containment wall
	_create_wall_body(
		"RightBoundaryWall",
		Vector2(world_bounds.end.x + WALL_THICKNESS * 0.5, mid_y),
		Vector2(WALL_THICKNESS, total_height)
	)
	# Ceiling containment wall
	_create_wall_body(
		"CeilingBoundaryWall",
		Vector2(mid_x, top_y - WALL_THICKNESS * 0.5),
		Vector2(total_width, WALL_THICKNESS)
	)

	# Per-chunk subtle abyss warning guide lines right below each chunk's terrain bottom
	for chunk_idx in range(spawned_chunks.size()):
		var chunk := spawned_chunks[chunk_idx]
		if chunk == null or not is_instance_valid(chunk):
			continue
		var cwb := chunk.get_world_bounds()
		var chunk_line := Line2D.new()
		chunk_line.name = "PitHazardLine_%02d" % chunk_idx
		chunk_line.width = 3.0
		chunk_line.default_color = Color(0.88, 0.28, 0.22, 0.42)
		chunk_line.points = PackedVector2Array([
			Vector2(cwb.position.x, cwb.end.y + 24.0),
			Vector2(cwb.end.x, cwb.end.y + 24.0),
		])
		_bounds_container.add_child(chunk_line)

	# Per-chunk pit fall / recovery hazard Area2D (matches each chunk's actual bottom
	# so elevated chunks never let the player fall hundreds of pixels underneath the level,
	# and includes Layer 12 so rolling players are detected alongside Layer 2/3 bodies).
	_pit_hazard_area = Area2D.new()
	_pit_hazard_area.name = "PitHazardPlane"
	_pit_hazard_area.add_to_group(&"pit_hazard_plane")
	_pit_hazard_area.collision_layer = 0
	_pit_hazard_area.collision_mask = 2 | 4 | (1 << 11) # Player (2) + Enemies (3) + PlayerRoll (12)
	_pit_hazard_area.monitorable = false
	_pit_hazard_area.position = Vector2.ZERO

	const PIT_BAND_HEIGHT := 192.0
	for chunk_idx in range(spawned_chunks.size()):
		var chunk := spawned_chunks[chunk_idx]
		if chunk == null or not is_instance_valid(chunk):
			continue
		var cwb := chunk.get_world_bounds()
		var chunk_pit_top := cwb.end.y + pit_fall_margin
		var chunk_shape := CollisionShape2D.new()
		chunk_shape.name = "PitShape_%02d" % chunk_idx
		var chunk_rect := RectangleShape2D.new()
		chunk_rect.size = Vector2(cwb.size.x + 8.0, PIT_BAND_HEIGHT)
		chunk_shape.shape = chunk_rect
		chunk_shape.position = Vector2(cwb.position.x + cwb.size.x * 0.5, chunk_pit_top + PIT_BAND_HEIGHT * 0.5)
		_pit_hazard_area.add_child(chunk_shape)

	# Full-width global catch-all below the deepest point of the entire stitched world.
	var global_shape := CollisionShape2D.new()
	global_shape.name = "PitShapeGlobal"
	var pit_rect := RectangleShape2D.new()
	pit_rect.size = Vector2(total_width + 512.0, PIT_BAND_HEIGHT)
	global_shape.shape = pit_rect
	global_shape.position = Vector2(mid_x, pit_y + PIT_BAND_HEIGHT * 0.5)
	_pit_hazard_area.add_child(global_shape)

	_pit_hazard_area.body_entered.connect(_on_pit_hazard_body_entered)
	_bounds_container.add_child(_pit_hazard_area)


func _create_wall_body(wall_name: String, center: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = wall_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center

	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape_node.shape = rect
	body.add_child(shape_node)
	_bounds_container.add_child(body)
	return body


func _on_pit_hazard_body_entered(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.is_in_group(&"player"):
		call_deferred("recover_player_from_pit", body)
		return
	if body.is_in_group(&"monster") or body is Monster:
		body.queue_free()


func _populate_monsters(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var total_chunks := spawned_chunks.size()
	for chunk_idx in range(total_chunks):
		var chunk := spawned_chunks[chunk_idx]
		var markers := chunk.get_monster_spawn_markers()
		if markers.is_empty():
			continue

		var progress := _compute_chunk_progress(chunk_idx, total_chunks)
		var diff_score := compute_progressive_difficulty(progress, depth)
		var tier := int(round(maxf(float(chunk.get_difficulty_tier()), diff_score)))
		var is_arena := chunk.has_tag(&"combat_arena")
		var is_breather := chunk.has_tag(&"breather")
		var progress_bonus := lerpf(-0.14, 0.24, progress) + float(maxi(depth - 1, 0)) * 0.06
		var effective_chance := clampf(
			monster_spawn_chance + progress_bonus + (0.18 if is_arena else 0.0) - (0.25 if is_breather else 0.0),
			0.15,
			0.96
		)

		for m_idx in range(markers.size()):
			var marker := markers[m_idx]
			if rng.randf() > effective_chance:
				continue
			var chosen_entry := _pick_weighted_monster(rng, tier, progress)
			if chosen_entry.is_empty():
				continue
			var scene := chosen_entry["scene"] as PackedScene
			if scene == null:
				continue
			var monster := scene.instantiate() as Node2D
			if monster == null:
				continue
			var spawn_pos := marker.global_position if marker.is_inside_tree() else chunk.global_position + marker.position
			monster.name = "Monster_%02d_%d_%s" % [chunk_idx, m_idx, String(chosen_entry["id"])]
			_apply_progressive_monster_scaling(monster, diff_score)
			_monsters_container.add_child(monster)
			monster.global_position = spawn_pos
			spawned_monsters.append(monster)
			records.append({
				"id": chosen_entry["id"],
				"chunk_index": chunk_idx,
				"difficulty_score": diff_score,
				"position": spawn_pos,
			})
	return records


func _populate_roosting_bats(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var total_chunks := spawned_chunks.size()
	for chunk_idx in range(total_chunks):
		var chunk := spawned_chunks[chunk_idx]
		var markers := chunk.get_bat_roost_markers()
		if markers.is_empty():
			continue

		var progress := _compute_chunk_progress(chunk_idx, total_chunks)
		var diff_score := compute_progressive_difficulty(progress, depth)
		var is_bat_gallery := chunk.has_tag(&"bat_roosts")
		var effective_chance := clampf(
			bat_roost_spawn_chance + lerpf(-0.12, 0.26, progress) + float(maxi(depth - 1, 0)) * 0.08 + (0.22 if is_bat_gallery else 0.0),
			0.20,
			0.96
		)

		for b_idx in range(markers.size()):
			var marker := markers[b_idx]
			var guaranteed := bool(marker.get_meta(&"guaranteed", false))
			if not guaranteed and rng.randf() > effective_chance:
				continue
			var bat := BAT_SCENE.instantiate() as Bat
			if bat == null:
				continue
			var world_pos := marker.global_position if marker.is_inside_tree() else chunk.global_position + marker.position
			bat.name = "RoostBat_%02d_%d" % [chunk_idx, b_idx]
			bat.start_roosted = true
			bat.nocturnal_only = false
			var dusk_chance := clampf(lerpf(0.10, 0.72, progress) + float(maxi(depth - 1, 0)) * 0.15, 0.0, 0.90)
			bat.variant = Bat.Variant.DUSK if rng.randf() < dusk_chance else Bat.Variant.SHADOW
			_apply_progressive_monster_scaling(bat, diff_score)
			_monsters_container.add_child(bat)
			bat.global_position = world_pos
			bat.set_home_anchor(world_pos)
			spawned_monsters.append(bat)
			spawned_bats.append(bat)
			records.append({
				"chunk_index": chunk_idx,
				"variant": &"dusk" if bat.variant == Bat.Variant.DUSK else &"shadow",
				"difficulty_score": diff_score,
				"position": world_pos,
			})
	return records


func _populate_rocket_lines(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var total_chunks := spawned_chunks.size()
	for chunk_idx in range(total_chunks):
		var chunk := spawned_chunks[chunk_idx]
		var markers := chunk.get_rocket_line_markers()
		if markers.is_empty():
			continue

		var progress := _compute_chunk_progress(chunk_idx, total_chunks)
		var diff_score := compute_progressive_difficulty(progress, depth)

		for r_idx in range(markers.size()):
			var marker := markers[r_idx]
			var base_chance := float(marker.get_meta(&"line_chance", 0.55))
			var effective_chance := clampf(base_chance + progress * 0.18 + float(maxi(depth - 1, 0)) * 0.06, 0.0, 0.98)
			if rng.randf() > effective_chance:
				continue

			var line_length := maxf(float(marker.get_meta(&"line_length", 560.0)), 180.0)
			var min_count := maxi(int(marker.get_meta(&"min_count", 3)), 2)
			var max_count := maxi(int(marker.get_meta(&"max_count", 5)), min_count)
			# Scale rocket count upward as level progress / depth climbs!
			var scaled_min := mini(min_count + (1 if diff_score >= 2.2 else 0), max_count + 1)
			var scaled_max := max_count + (1 if diff_score >= 2.5 else 0)
			var count := rng.randi_range(scaled_min, scaled_max)
			var start_pos := marker.global_position if marker.is_inside_tree() else chunk.global_position + marker.position
			var spacing := line_length / float(maxi(count - 1, 1))
			var positions: Array[Vector2] = []

			for i in range(count):
				var rocket := SPORE_ROCKET_SCENE.instantiate() as SporeRocket
				if rocket == null:
					continue
				var spawn_pos := start_pos + Vector2(float(i) * spacing, 0.0)
				rocket.name = "RocketLine_%02d_%d_%d" % [chunk_idx, r_idx, i]
				_apply_progressive_monster_scaling(rocket, diff_score)
				_monsters_container.add_child(rocket)
				rocket.global_position = spawn_pos
				spawned_monsters.append(rocket)
				positions.append(spawn_pos)

			var line_rec := {
				"chunk_index": chunk_idx,
				"count": positions.size(),
				"spacing": spacing,
				"difficulty_score": diff_score,
				"positions": positions,
			}
			spawned_rocket_lines.append(line_rec)
			records.append(line_rec)
	return records


func _apply_progressive_monster_scaling(monster: Node, diff_score: float) -> void:
	if not (monster is Monster):
		return
	var m := monster as Monster
	var steps := maxf(diff_score - 1.0, 0.0)
	if steps <= 0.05 or progressive_hp_scale_per_tier <= 0.0:
		return
	var hp_mult := 1.0 + steps * progressive_hp_scale_per_tier
	m.max_hp = roundf(m.max_hp * hp_mult)


func _pick_weighted_monster(rng: RandomNumberGenerator, effective_tier: int, level_progress: float = 0.5) -> Dictionary:
	var eligible: Array[Dictionary] = []
	var weights: Array[float] = []
	var total := 0.0
	for entry in MONSTER_POOL:
		var min_tier := int(entry.get("min_tier", 1))
		if effective_tier < min_tier:
			continue
		var w := float(entry.get("base_weight", 1.0))
		if min_tier >= 2:
			w *= lerpf(0.85, 1.85, level_progress) * (1.0 + float(maxi(depth - 1, 0)) * 0.15)
		elif entry["id"] == &"slime" and level_progress >= 0.65:
			w *= 0.65
		eligible.append(entry)
		weights.append(w)
		total += w
	if eligible.is_empty():
		return MONSTER_POOL[0]
	var roll := rng.randf() * total
	var acc := 0.0
	for i in range(eligible.size()):
		acc += weights[i]
		if roll <= acc:
			return eligible[i]
	return eligible[eligible.size() - 1]


func _populate_loot(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var spawned_book_ids: Dictionary = {}

	for chunk_idx in range(spawned_chunks.size()):
		var chunk := spawned_chunks[chunk_idx]
		var markers := chunk.get_loot_spawn_markers()
		for l_idx in range(markers.size()):
			var marker := markers[l_idx]
			var guaranteed := bool(marker.get_meta(&"guaranteed", false))
			var prefer_book := bool(marker.get_meta(&"prefer_book", false))
			var roll := rng.randf()
			if not guaranteed and roll > loot_spawn_chance:
				continue

			var spawn_pos := marker.global_position if marker.is_inside_tree() else chunk.global_position + marker.position
			var book_roll := rng.randf()
			var book_item: Resource = null
			if prefer_book or book_roll < 0.25:
				book_item = _pick_undiscovered_book(rng, spawned_book_ids)

			if book_item != null:
				var pickup := SPELL_BOOK_SCENE.instantiate() as SpellBookPickup
				if pickup != null:
					var book_id: StringName = book_item.get("spell_book_id")
					pickup.name = "Tome_%02d_%d_%s" % [chunk_idx, l_idx, String(book_id)]
					pickup.book_id = book_id
					pickup.item_definition = book_item
					_loot_container.add_child(pickup)
					pickup.global_position = spawn_pos
					spawned_loot.append(pickup)
					spawned_book_ids[book_id] = true
					records.append({
						"kind": &"spell_book",
						"item_id": book_id,
						"chunk_index": chunk_idx,
						"position": spawn_pos,
					})
					continue

			var loot_entry := _pick_weighted_loot_cache(rng)
			var item_id: StringName = loot_entry["item_id"]
			var min_qty := int(loot_entry["min_qty"])
			var max_qty := int(loot_entry["max_qty"])
			var qty := rng.randi_range(min_qty, max_qty)
			if guaranteed:
				qty = maxi(qty, max_qty)
			var bag := WORLD_LOOT_SCENE.instantiate() as WorldLootContainer
			if bag != null:
				bag.name = "Loot_%02d_%d_%s" % [chunk_idx, l_idx, String(item_id)]
				bag.authored_item_id = item_id
				bag.authored_quantity = qty
				_loot_container.add_child(bag)
				bag.global_position = spawn_pos
				spawned_loot.append(bag)
				records.append({
					"kind": &"loot_bag",
					"item_id": item_id,
					"quantity": qty,
					"chunk_index": chunk_idx,
					"position": spawn_pos,
				})
	return records


func _pick_undiscovered_book(rng: RandomNumberGenerator, already_placed: Dictionary) -> Resource:
	var progression := get_node_or_null("/root/ProgressionSystem")
	var candidates: Array[Resource] = []
	for item in SPELL_BOOK_ITEMS:
		if item == null:
			continue
		var book_id: StringName = item.get("spell_book_id")
		if book_id == &"" or already_placed.has(book_id):
			continue
		if (
			progression != null
			and progression.has_method("has_discovered_book")
			and bool(progression.call("has_discovered_book", book_id))
		):
			continue
		candidates.append(item)
	if candidates.is_empty():
		return null
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func _pick_weighted_loot_cache(rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for entry in LOOT_CACHE_TABLE:
		total += float(entry["weight"])
	var roll := rng.randf() * total
	var acc := 0.0
	for entry in LOOT_CACHE_TABLE:
		acc += float(entry["weight"])
		if roll <= acc:
			return entry
	return LOOT_CACHE_TABLE[0]


func _populate_optional_rope_anchors(rng: RandomNumberGenerator) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var vine_scene: PackedScene = (
		load(SWINGING_VINE_SCENE_PATH) as PackedScene
		if ResourceLoader.exists(SWINGING_VINE_SCENE_PATH, "PackedScene")
		else null
	)
	for chunk_idx in range(spawned_chunks.size()):
		var chunk := spawned_chunks[chunk_idx]
		var markers := chunk.get_rope_anchor_markers()
		for r_idx in range(markers.size()):
			if rng.randf() > optional_rope_anchor_chance:
				continue
			var marker := markers[r_idx]
			var use_vine := vine_scene != null and rng.randf() < 0.45
			var anchor: Node2D = null
			if use_vine:
				anchor = vine_scene.instantiate() as Node2D
				if anchor != null and "vine_length" in anchor:
					anchor.set("vine_length", 136.0)
			else:
				anchor = OVERHEAD_ROPE_ANCHOR_SCENE.instantiate() as Node2D
			if anchor == null:
				continue
			var world_pos := marker.global_position if marker.is_inside_tree() else chunk.global_position + marker.position
			anchor.name = "OptRopeAnchor_%02d_%d" % [chunk_idx, r_idx]
			_anchors_container.add_child(anchor)
			anchor.global_position = world_pos
			spawned_optional_anchors.append(anchor)
			positions.append(world_pos)
	return positions


func _resolve_nearest_safe_respawn(from_pos: Vector2) -> Vector2:
	# Always prefer the player's last verified solid-ground position (never a one-way platform,
	# cliff lip, or no_safe_respawn vault floor) if it is still valid and within reach.
	if _has_safe_player_pos and world_bounds.grow(64.0).has_point(_last_safe_player_pos):
		var recorded_probe := _probe_solid_safe_respawn_point(_last_safe_player_pos)
		if recorded_probe.get("valid", false):
			var snapped_recorded := recorded_probe["position"] as Vector2
			if from_pos.distance_to(snapped_recorded) <= 1200.0:
				return snapped_recorded

	# Otherwise choose the nearest valid solid SafeRespawn marker at or behind the fall X
	# (prevents skipping forward across gorges), falling back to nearest valid overall.
	var best_behind_pos := Vector2.ZERO
	var best_behind_dist_sq := INF
	var best_any_pos := get_start_spawn_world_position()
	var best_any_dist_sq := INF

	for chunk in spawned_chunks:
		if chunk == null or not is_instance_valid(chunk):
			continue
		for marker in chunk.get_safe_respawn_markers():
			var pos := marker.global_position if marker.is_inside_tree() else chunk.global_position + marker.position
			var probe := _probe_solid_safe_respawn_point(pos)
			if not probe.get("valid", false):
				continue
			var snapped_pos := probe["position"] as Vector2
			var dist_sq := from_pos.distance_squared_to(snapped_pos)
			if dist_sq < best_any_dist_sq:
				best_any_dist_sq = dist_sq
				best_any_pos = snapped_pos
			if snapped_pos.x <= from_pos.x + 64.0 and dist_sq < best_behind_dist_sq:
				best_behind_dist_sq = dist_sq
				best_behind_pos = snapped_pos

	if best_behind_dist_sq < INF:
		return best_behind_pos
	return best_any_pos


func _probe_solid_safe_respawn_point(candidate_pos: Vector2) -> Dictionary:
	if not is_inside_tree() or get_world_2d() == null:
		return {"valid": false, "position": candidate_pos}
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return {"valid": false, "position": candidate_pos}

	# Require solid non-one-way terrain supporting BOTH sides of the player's capsule (radius 11px)
	# so we never record/respawn on a one-way platform, a cliff edge, or mid-air drop-through.
	const FOOT_HALF_SPAN := 10.0
	var left_hit := space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
		candidate_pos + Vector2(-FOOT_HALF_SPAN, -8.0),
		candidate_pos + Vector2(-FOOT_HALF_SPAN, 16.0),
		1
	))
	var right_hit := space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
		candidate_pos + Vector2(FOOT_HALF_SPAN, -8.0),
		candidate_pos + Vector2(FOOT_HALF_SPAN, 16.0),
		1
	))
	if left_hit.is_empty() or right_hit.is_empty():
		return {"valid": false, "position": candidate_pos}
	if not _is_solid_respawn_surface_hit(left_hit) or not _is_solid_respawn_surface_hit(right_hit):
		return {"valid": false, "position": candidate_pos}

	var left_y := float((left_hit["position"] as Vector2).y)
	var right_y := float((right_hit["position"] as Vector2).y)
	if absf(left_y - right_y) > 4.0:
		return {"valid": false, "position": candidate_pos}

	var floor_y := minf(left_y, right_y)
	if absf(floor_y - candidate_pos.y) > 14.0:
		return {"valid": false, "position": candidate_pos}

	# Verify standing headroom above the floor is unobstructed by solid terrain.
	var headroom_hit := space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
		Vector2(candidate_pos.x, floor_y - 4.0),
		Vector2(candidate_pos.x, floor_y - 58.0),
		1
	))
	if not headroom_hit.is_empty() and not _is_one_way_surface_hit(headroom_hit):
		return {"valid": false, "position": candidate_pos}

	return {
		"valid": true,
		"position": Vector2(candidate_pos.x, floor_y - 2.0),
	}


func _is_solid_respawn_surface_hit(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	if _is_one_way_surface_hit(hit):
		return false
	var collider: Object = hit.get("collider", null)
	if collider is Node and (collider as Node).is_in_group(&"no_safe_respawn"):
		return false
	return true


func _is_one_way_surface_hit(hit: Dictionary) -> bool:
	var collider: Object = hit.get("collider", null)
	if collider is Node and (collider as Node).is_in_group(&"one_way_platform"):
		return true
	if collider is CollisionObject2D:
		var col_obj := collider as CollisionObject2D
		var shape_idx := int(hit.get("shape", -1))
		if shape_idx >= 0:
			var owner_id := col_obj.shape_find_owner(shape_idx)
			if owner_id >= 0 and col_obj.is_shape_owner_one_way_collision_enabled(owner_id):
				return true
	return false


func _resolve_player() -> Node:
	if not String(player_path).is_empty():
		var by_path := get_node_or_null(player_path)
		if by_path != null:
			return by_path
	if is_inside_tree():
		return get_tree().get_first_node_in_group(&"player")
	return null


func _resolve_player_camera(player: Node) -> Camera2D:
	if player.has_method("get_player_camera"):
		return player.call("get_player_camera") as Camera2D
	var cam := player.get_node_or_null("Camera2D") as Camera2D
	if cam != null:
		return cam
	for child in player.get_children():
		if child is Camera2D:
			return child as Camera2D
	return null
