@tool
class_name LevelChunk
extends Node2D

## Base contract for hand-crafted greybox / art-ready procedural level chunks.
##
## Every chunk exposes an `EntrySocket` (Marker2D on its left edge) and an
## `ExitSocket` (Marker2D on its right edge) so `ChunkLevelGenerator` can snap
## any two chunks together cleanly without gaps or overlapping geometry.

const MetadataScript := preload("res://scripts/procedural/level_chunk_metadata.gd")

const ROLE_START: int = LevelChunkMetadata.ChunkRole.START
const ROLE_MID: int = LevelChunkMetadata.ChunkRole.MID
const ROLE_END: int = LevelChunkMetadata.ChunkRole.END

const GROUP_MONSTER_SPAWN: StringName = &"chunk_monster_spawn"
const GROUP_LOOT_SPAWN: StringName = &"chunk_loot_spawn"
const GROUP_ROPE_ANCHOR: StringName = &"chunk_rope_anchor"
const GROUP_SAFE_RESPAWN: StringName = &"chunk_safe_respawn"
const GROUP_BAT_ROOST: StringName = &"chunk_bat_roost"
const GROUP_ROCKET_LINE: StringName = &"chunk_rocket_line"
const GROUP_REWARD_OR_TRAP: StringName = &"chunk_reward_or_trap"

@export_group("Chunk Contract")
@export var metadata: LevelChunkMetadata
## Fallback inline properties used when `metadata` is not assigned.
@export var chunk_id: StringName = &""
@export var display_name: String = ""
@export var chunk_role: LevelChunkMetadata.ChunkRole = LevelChunkMetadata.ChunkRole.MID
@export_range(0.05, 10.0, 0.05) var weight: float = 1.0
@export_range(1, 10, 1) var difficulty_tier: int = 1
@export var tags: Array[StringName] = []
@export var structure_categories: Array[StringName] = []
@export var required_abilities: Array[StringName] = []
@export var skill_route_abilities: Array[StringName] = []

@export_group("Layout & Greybox")
## Authored local bounding box covering this chunk's walkable geometry and headroom.
@export var local_bounds: Rect2 = Rect2(0.0, -384.0, 1024.0, 576.0)
@export var show_greybox_grid: bool = true
@export var grid_cell_size: float = 64.0
@export var grid_line_color: Color = Color(0.76, 0.84, 0.88, 0.09)
@export var grid_major_line_color: Color = Color(0.84, 0.90, 0.94, 0.16)
@export var show_socket_guides: bool = true

var _grid_visible_clean_override: bool = true


func _ready() -> void:
	add_to_group(&"level_chunk")
	if not Engine.is_editor_hint():
		CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
		_grid_visible_clean_override = not CleanModeSystem.is_clean_active(self)
	queue_redraw()


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func _on_clean_mode_changed(clean_enabled: bool) -> void:
	_grid_visible_clean_override = not clean_enabled
	queue_redraw()


func _draw() -> void:
	var bounds := get_local_bounds()
	if show_greybox_grid and grid_cell_size >= 8.0:
		var start_x := floorf(bounds.position.x / grid_cell_size) * grid_cell_size
		var end_x := bounds.end.x
		var start_y := floorf(bounds.position.y / grid_cell_size) * grid_cell_size
		var end_y := bounds.end.y

		var x := start_x
		while x <= end_x + 0.5:
			var is_major := is_zero_approx(fposmod(absf(x), grid_cell_size * 4.0))
			draw_line(
				Vector2(x, bounds.position.y),
				Vector2(x, end_y),
				grid_major_line_color if is_major else grid_line_color,
				1.0
			)
			x += grid_cell_size

		var y := start_y
		while y <= end_y + 0.5:
			var is_major_y := is_zero_approx(fposmod(absf(y), grid_cell_size * 4.0))
			draw_line(
				Vector2(bounds.position.x, y),
				Vector2(end_x, y),
				grid_major_line_color if is_major_y else grid_line_color,
				1.0
			)
			y += grid_cell_size

	if show_socket_guides and (Engine.is_editor_hint() or _grid_visible_clean_override):
		var entry := get_entry_socket()
		var exit_sock := get_exit_socket()
		if entry != null:
			_draw_socket_diamond(entry.position, Color(0.32, 0.88, 0.62, 0.65))
		if exit_sock != null:
			_draw_socket_diamond(exit_sock.position, Color(0.95, 0.72, 0.28, 0.65))


func _draw_socket_diamond(center: Vector2, color: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -8.0),
		center + Vector2(8.0, 0.0),
		center + Vector2(0.0, 8.0),
		center + Vector2(-8.0, 0.0),
		center + Vector2(0.0, -8.0),
	])
	draw_polyline(pts, color, 2.0)


# Metadata Getters ------------------------------------------------------------

func get_chunk_id() -> StringName:
	if metadata != null and metadata.chunk_id != &"":
		return metadata.chunk_id
	if chunk_id != &"":
		return chunk_id
	return StringName(name.to_snake_case())


func get_display_name() -> String:
	if metadata != null and not metadata.display_name.strip_edges().is_empty():
		return metadata.display_name.strip_edges()
	if not display_name.strip_edges().is_empty():
		return display_name.strip_edges()
	return String(get_chunk_id()).replace("_", " ").capitalize()


func get_chunk_role() -> int:
	if metadata != null:
		return int(metadata.chunk_role)
	return int(chunk_role)


func get_weight() -> float:
	if metadata != null:
		return maxf(metadata.weight, 0.01)
	return maxf(weight, 0.01)


func get_difficulty_tier() -> int:
	if metadata != null:
		return maxi(metadata.difficulty_tier, 1)
	return maxi(difficulty_tier, 1)


func get_tags() -> Array[StringName]:
	if metadata != null and not metadata.tags.is_empty():
		return metadata.tags.duplicate()
	return tags.duplicate()


func has_tag(tag: StringName) -> bool:
	return get_tags().has(tag)


func get_structure_categories() -> Array[StringName]:
	if metadata != null and not metadata.structure_categories.is_empty():
		return metadata.structure_categories.duplicate()
	return structure_categories.duplicate()


func has_structure_category(category: StringName) -> bool:
	return get_structure_categories().has(category)


func get_required_abilities() -> Array[StringName]:
	if metadata != null and not metadata.required_abilities.is_empty():
		return metadata.required_abilities.duplicate()
	return required_abilities.duplicate()


func get_skill_route_abilities() -> Array[StringName]:
	if metadata != null and not metadata.skill_route_abilities.is_empty():
		return metadata.skill_route_abilities.duplicate()
	return skill_route_abilities.duplicate()


func allows_consecutive_repeat() -> bool:
	if metadata != null:
		return metadata.allow_consecutive_repeat
	return false


# Socket & Bounds Contract ----------------------------------------------------

func get_entry_socket() -> Marker2D:
	return get_node_or_null("EntrySocket") as Marker2D


func get_exit_socket() -> Marker2D:
	return get_node_or_null("ExitSocket") as Marker2D


func get_entry_local_position() -> Vector2:
	var entry := get_entry_socket()
	return entry.position if entry != null else Vector2.ZERO


func get_exit_local_position() -> Vector2:
	var exit_sock := get_exit_socket()
	return exit_sock.position if exit_sock != null else Vector2(local_bounds.size.x, 0.0)


func get_entry_world_position() -> Vector2:
	var entry := get_entry_socket()
	if entry != null:
		return entry.global_position if entry.is_inside_tree() else global_position + entry.position
	return global_position


func get_exit_world_position() -> Vector2:
	var exit_sock := get_exit_socket()
	if exit_sock != null:
		return exit_sock.global_position if exit_sock.is_inside_tree() else global_position + exit_sock.position
	return global_position + Vector2(local_bounds.size.x, 0.0)


func get_elevation_delta() -> float:
	return get_exit_local_position().y - get_entry_local_position().y


func get_horizontal_span() -> float:
	return absf(get_exit_local_position().x - get_entry_local_position().x)


func align_entry_to_world_position(target_world_pos: Vector2) -> void:
	var entry_local := get_entry_local_position()
	global_position = target_world_pos - entry_local


func get_local_bounds() -> Rect2:
	var rect := local_bounds
	var entry := get_entry_socket()
	var exit_sock := get_exit_socket()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		var left := entry.position.x if entry != null else 0.0
		var right := exit_sock.position.x if exit_sock != null else 1024.0
		var top := minf(entry.position.y if entry != null else 0.0, exit_sock.position.y if exit_sock != null else 0.0) - 360.0
		var bottom := maxf(entry.position.y if entry != null else 0.0, exit_sock.position.y if exit_sock != null else 0.0) + 192.0
		rect = Rect2(Vector2(minf(left, right), top), Vector2(maxf(absf(right - left), 256.0), bottom - top))
	else:
		if entry != null:
			rect = rect.expand(entry.position)
		if exit_sock != null:
			rect = rect.expand(exit_sock.position)
	return rect


func get_world_bounds() -> Rect2:
	var rect := get_local_bounds()
	return Rect2(global_position + rect.position, rect.size)


# Spawn & Anchor Discovery ----------------------------------------------------

func get_monster_spawn_markers() -> Array[Marker2D]:
	return _collect_markers("Markers/MonsterSpawns", GROUP_MONSTER_SPAWN, "MonsterSpawn")


func get_loot_spawn_markers() -> Array[Marker2D]:
	return _collect_markers("Markers/LootSpawns", GROUP_LOOT_SPAWN, "LootOrBookSpawn")


func get_rope_anchor_markers() -> Array[Marker2D]:
	return _collect_markers("Markers/RopeAnchors", GROUP_ROPE_ANCHOR, "RopeOrVineAnchor")


func get_bat_roost_markers() -> Array[Marker2D]:
	return _collect_markers("Markers/BatRoosts", GROUP_BAT_ROOST, "BatRoost")


func get_rocket_line_markers() -> Array[Marker2D]:
	return _collect_markers("Markers/RocketLines", GROUP_ROCKET_LINE, "RocketLine")


func get_reward_or_trap_markers() -> Array[Marker2D]:
	return _collect_markers("Markers/RewardOrTrapSpots", GROUP_REWARD_OR_TRAP, "RewardOrTrapSpot")


func get_safe_respawn_markers() -> Array[Marker2D]:
	var found := _collect_markers("Markers/SafeRespawns", GROUP_SAFE_RESPAWN, "SafeRespawn")
	if found.is_empty():
		var entry := get_entry_socket()
		if entry != null:
			found.append(entry)
	return found


func get_player_spawn_marker(spawn_id: StringName = &"") -> Marker2D:
	var fallback: Marker2D = null
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
			var marker := child as Marker2D
			if marker == null:
				continue
			if marker.is_in_group(&"player_spawn") or marker is PlayerSpawn:
				if fallback == null:
					fallback = marker
				if spawn_id != &"" and marker.has_method("get_spawn_id"):
					if StringName(marker.call("get_spawn_id")) == spawn_id:
						return marker
	return fallback


func _collect_markers(container_path: String, group_name: StringName, name_prefix: String) -> Array[Marker2D]:
	var markers: Array[Marker2D] = []
	var seen: Dictionary = {}

	var container := get_node_or_null(container_path)
	if container != null:
		for child in container.get_children():
			var marker := child as Marker2D
			if marker != null and not seen.has(marker.get_instance_id()):
				seen[marker.get_instance_id()] = true
				markers.append(marker)

	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
			var marker := child as Marker2D
			if marker == null or seen.has(marker.get_instance_id()):
				continue
			if marker.is_in_group(group_name) or marker.name.begins_with(name_prefix):
				seen[marker.get_instance_id()] = true
				markers.append(marker)

	return markers
