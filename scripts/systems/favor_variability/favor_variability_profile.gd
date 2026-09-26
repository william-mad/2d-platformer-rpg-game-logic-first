class_name FavorVariabilityProfile extends Resource

## Runtime policy for one character's directed opinions. A different profile can
## be assigned to each owner, or overridden for a specific owner/subject pair.
@export var profile_id: StringName = &"default"
@export var owner_actor_ids: PackedStringArray = PackedStringArray()
@export var enabled: bool = true
@export_range(2, 120, 1) var window_size: int = 30
@export_range(2, 120, 1) var minimum_sample_count: int = 2
@export var starting_reference_table_id: StringName = &"neutral"
@export var reference_tables: Array[FavorVariabilityReferenceTable] = []
@export var gate_rules: Array[FavorVariabilityGateRule] = []
@export var behavior_gates: Array[FavorVariabilityBehaviorGate] = []

@export_group("T-Test Favor Adjustment")
@export var favor_per_t: float = 1.0
## Zero means uncapped, matching the Statistics Test tool's Favor += t behavior.
@export_range(0.0, 100.0, 0.1) var maximum_absolute_favor_adjustment: float = 0.0
@export var require_statistical_significance: bool = false
@export_range(0.0, 1.0, 0.001) var maximum_p_value: float = 0.05
@export_range(0.0, 100.0, 0.01) var minimum_absolute_t: float = 0.0


func get_reference_table(table_id: StringName) -> FavorVariabilityReferenceTable:
	for table in reference_tables:
		if table != null and table.table_id == table_id:
			return table
	return null


func get_starting_reference_table() -> FavorVariabilityReferenceTable:
	var starting := get_reference_table(starting_reference_table_id)
	if starting != null:
		return starting
	return reference_tables[0] if not reference_tables.is_empty() else null
