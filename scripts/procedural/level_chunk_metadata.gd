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
@export var allow_consecutive_repeat: bool = false
