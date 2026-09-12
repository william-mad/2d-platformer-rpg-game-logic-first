class_name NpcActivityStage extends Resource
## One timed stage at an already reserved routine spot. No item or work effects.

@export var stage_id: StringName = &""
@export var animation_name: StringName = &""
@export_range(0.1, 1440.0, 0.1, "suffix:min") var game_minutes: float = 10.0
## Continuous personal recovery only. Inventory, meals and work use their services.
@export var value_deltas_per_game_hour: Dictionary = {}


func get_validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if String(stage_id).strip_edges().is_empty():
		errors.append("stage_id is empty")
	if not is_finite(game_minutes) or game_minutes <= 0.0 or game_minutes > 1440.0:
		errors.append("stage duration must be finite and between 0 and 1440 minutes")
	for key in value_deltas_per_game_hour:
		if String(key) not in ["tired", "boredom"]:
			errors.append("stage effects support tired and boredom only: %s" % String(key))
		var rate = value_deltas_per_game_hour[key]
		if not (rate is float or rate is int) or not is_finite(float(rate)) or float(rate) < -100.0 or float(rate) > 0.0:
			errors.append("stage effect rate must be finite and within -100..0")
	return errors
