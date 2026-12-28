class_name LevelChunkMetadata
extends Resource

## Data-driven metadata describing a procedural level chunk's role, weight,
## difficulty tier, and gameplay tags for the Seeded Chunk-Stitching Generator.

enum ChunkRole {
	START = 0,
	MID = 1,
	END = 2,
}

@export var chunk_id: StringName = &""
@export var display_name: String = ""
@export var chunk_role: ChunkRole = ChunkRole.MID
@export_range(0.05, 10.0, 0.05) var weight: float = 1.0
@export_range(1, 10, 1) var difficulty_tier: int = 1
@export var tags: Array[StringName] = []
## High-level structure categories used by ProceduralLevelProfile filtering.
@export var structure_categories: Array[StringName] = []
## Abilities strictly required to traverse this chunk's main path (empty = base jump path exists).
@export var required_abilities: Array[StringName] = []
## Abilities that unlock exclusive skill-gated alternative routes or vaults inside this chunk.
@export var skill_route_abilities: Array[StringName] = []
@export var allow_consecutive_repeat: bool = false
