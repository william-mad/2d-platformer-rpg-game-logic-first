class_name FavorVariabilityReferenceTable extends Resource

## Reference samples and favor anchor are editable independently for each profile.
@export var table_id: StringName = &"neutral"
@export var favor_anchor: float = 50.0
@export var values: Array[float] = []


func is_valid_for_window(window_size: int) -> bool:
	if table_id == &"" or values.size() < 2:
		return false
	if values.size() != maxi(window_size, 2):
		return false
	for value in values:
		if not is_finite(value):
			return false
	return true
