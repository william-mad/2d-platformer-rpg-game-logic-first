class_name FavorVariabilityBehaviorGate extends Resource

enum TDirection {
	ANY,
	POSITIVE,
	NEGATIVE,
}

@export var behavior_id: StringName = &""
@export var enabled: bool = true
@export var minimum_favor: float = 0.0
@export var maximum_favor: float = 100.0
@export var minimum_absolute_t: float = 0.0
@export_range(0.0, 1.0, 0.001) var maximum_p_value: float = 1.0
@export var t_direction: TDirection = TDirection.ANY
@export var required_table_id: StringName = &""
