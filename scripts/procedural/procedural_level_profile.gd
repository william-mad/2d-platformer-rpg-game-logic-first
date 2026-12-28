@tool
class_name ProceduralLevelProfile
extends Resource

## Editable generation profile for `ChunkLevelGenerator`.
## Controls level size, complexity scaling, allowed structure categories,
## skill-responsive filtering, and allowed monster types / encounter waves.

enum SkillStructureMode {
	## Automatically unlocks required-skill structures and boosts optional skill
	## routes matching the player's currently unlocked ProgressionSystem skills.
	AUTO_FROM_PLAYER_SKILLS = 0,
	## Includes all enabled structure categories whose main path is safe, without
	## biasing weights by optional skill routes.
	INCLUDE_ALL_SAFE = 1,
	## Excludes skill-gated structures (dash/wall-jump/rope/clone) for basic runs.
	BASIC_ONLY = 2,
}

const CAT_STRAIGHT_FLAT: StringName = &"straight_flat"
const CAT_LOW_ELEVATION: StringName = &"low_elevation"
const CAT_PLATFORMING: StringName = &"platforming"
const CAT_VERTICAL_CLIMB: StringName = &"vertical_climb"
const CAT_OVERHEAD_CANOPY: StringName = &"overhead_canopy"
const CAT_ROCKET_RUNWAY: StringName = &"rocket_runway"
const CAT_COMBAT_ARENA: StringName = &"combat_arena"
const CAT_SECRET_ALCOVE: StringName = &"secret_alcove"
const CAT_SKILL_DASH: StringName = &"skill_dash"
const CAT_SKILL_WALL_JUMP: StringName = &"skill_wall_jump"
const CAT_SKILL_ROPE: StringName = &"skill_rope"
const CAT_SKILL_CLONE: StringName = &"skill_clone"

const ALL_STRUCTURE_CATEGORIES: Array[StringName] = [
	CAT_STRAIGHT_FLAT,
	CAT_LOW_ELEVATION,
	CAT_PLATFORMING,
	CAT_VERTICAL_CLIMB,
	CAT_OVERHEAD_CANOPY,
	CAT_ROCKET_RUNWAY,
	CAT_COMBAT_ARENA,
	CAT_SECRET_ALCOVE,
	CAT_SKILL_DASH,
	CAT_SKILL_WALL_JUMP,
	CAT_SKILL_ROPE,
	CAT_SKILL_CLONE,
]

const SKILL_STRUCTURE_CATEGORIES: Array[StringName] = [
	CAT_SKILL_DASH,
	CAT_SKILL_WALL_JUMP,
	CAT_SKILL_ROPE,
	CAT_SKILL_CLONE,
]

const STRUCTURE_CATEGORY_LABELS: Dictionary = {
	CAT_STRAIGHT_FLAT: "Straight Flat",
	CAT_LOW_ELEVATION: "Low Elevation",
	CAT_PLATFORMING: "Platforming",
	CAT_VERTICAL_CLIMB: "Vertical Climb",
	CAT_OVERHEAD_CANOPY: "Bat Canopy",
	CAT_ROCKET_RUNWAY: "Rocket Runway",
	CAT_COMBAT_ARENA: "Combat Arena",
	CAT_SECRET_ALCOVE: "Secret Alcove",
	CAT_SKILL_DASH: "Dash",
	CAT_SKILL_WALL_JUMP: "Wall Jump",
	CAT_SKILL_ROPE: "Rope / Vine",
	CAT_SKILL_CLONE: "Clone Swap",
}

const ALL_MONSTER_IDS: Array[StringName] = [
	&"slime",
	&"sporeling",
	&"puffshroom",
	&"spore_rocket",
]

@export_group("Identity")
@export var profile_id: StringName = &"custom"
@export var display_name: String = "Custom Profile"
@export_multiline var description: String = ""

@export_group("Size & Complexity Scaling")
@export_range(1, 24, 1) var mid_chunk_count: int = 10
@export_range(1, 4, 1) var min_complexity_tier: int = 1
@export_range(1, 4, 1) var max_complexity_tier: int = 4
## Controls how steeply structure and encounter complexity escalate across a run and across depths.
@export_range(0.0, 2.0, 0.05) var complexity_ramp_strength: float = 1.0
## Maximum times any single MID chunk may appear before all other eligible chunks are used.
@export_range(1, 6, 1) var max_chunk_repeats_per_run: int = 1
## Periodic breather rhythm (0 disables breather boost).
@export_range(0, 8, 1) var breather_interval: int = 3

@export_group("Structures & Skill Response")
@export var allowed_structure_categories: Array[StringName] = [
	CAT_STRAIGHT_FLAT,
	CAT_LOW_ELEVATION,
	CAT_PLATFORMING,
	CAT_VERTICAL_CLIMB,
	CAT_OVERHEAD_CANOPY,
	CAT_ROCKET_RUNWAY,
	CAT_COMBAT_ARENA,
	CAT_SECRET_ALCOVE,
	CAT_SKILL_DASH,
	CAT_SKILL_WALL_JUMP,
	CAT_SKILL_ROPE,
	CAT_SKILL_CLONE,
]
## When true, every selected MID chunk must ALSO be flat straight ground with zero pits.
@export var require_no_platforming_flat_only: bool = false
@export var skill_structure_mode: SkillStructureMode = SkillStructureMode.AUTO_FROM_PLAYER_SKILLS

@export_group("Monsters & Encounters")
@export var allow_slime: bool = true
@export var allow_sporeling: bool = true
@export var allow_puffshroom: bool = true
@export var allow_spore_rocket: bool = true
@export var allow_roosting_bats: bool = true
@export var allow_rocket_lines: bool = true
@export var allow_rotten_vines: bool = true
@export var vine_variety_enabled: bool = true
@export_range(0.0, 1.0, 0.05) var monster_spawn_chance: float = 0.65
@export_range(0.0, 1.0, 0.05) var bat_roost_spawn_chance: float = 0.62
@export_range(0.0, 2.0, 0.05) var rocket_line_chance_scale: float = 1.0
@export_range(0.0, 1.0, 0.05) var loot_spawn_chance: float = 0.56


func get_allowed_monster_ids() -> Array[StringName]:
	var allowed: Array[StringName] = []
	if allow_slime:
		allowed.append(&"slime")
	if allow_sporeling:
		allowed.append(&"sporeling")
	if allow_puffshroom:
		allowed.append(&"puffshroom")
	if allow_spore_rocket:
		allowed.append(&"spore_rocket")
	return allowed


func is_monster_allowed(monster_id: StringName) -> bool:
	match monster_id:
		&"slime":
			return allow_slime
		&"sporeling":
			return allow_sporeling
		&"puffshroom":
			return allow_puffshroom
		&"spore_rocket":
			return allow_spore_rocket
		_:
			return true


func is_category_allowed(category: StringName) -> bool:
	return allowed_structure_categories.has(category)


func set_category_allowed(category: StringName, enabled: bool) -> void:
	if enabled:
		if not allowed_structure_categories.has(category):
			allowed_structure_categories.append(category)
	else:
		allowed_structure_categories.erase(category)


func duplicate_editable() -> ProceduralLevelProfile:
	var copy := duplicate(true) as ProceduralLevelProfile
	if copy == null:
		copy = ProceduralLevelProfile.new()
	copy.allowed_structure_categories = allowed_structure_categories.duplicate()
	return copy


static func get_category_label(category: StringName) -> String:
	return String(STRUCTURE_CATEGORY_LABELS.get(category, String(category).replace("_", " ").capitalize()))
