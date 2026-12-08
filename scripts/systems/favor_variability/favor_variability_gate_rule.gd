class_name FavorVariabilityGateRule extends Resource

enum Direction {
	AT_OR_ABOVE,
	AT_OR_BELOW,
}

@export var rule_id: StringName = &""
@export var enabled: bool = true
@export var direction: Direction = Direction.AT_OR_ABOVE
@export var favor_threshold: float = 60.0
## A gate re-arms only after Favor moves this far past its threshold.
@export_range(0.0, 25.0, 0.1) var rearm_margin: float = 0.0
@export var target_table_id: StringName = &""
## Optional extra behavior. The copied analyzer only switches tables, so this
## stays off by default and never rewrites Favor just because a gate fired.
@export var set_favor_to_table_anchor: bool = false
## Optional evidence gates for the crossing event; disabled by default.
@export var require_statistical_gate: bool = false
@export_range(0.0, 100.0, 0.01) var minimum_absolute_t: float = 0.0
@export_range(0.0, 1.0, 0.001) var maximum_p_value: float = 0.05
