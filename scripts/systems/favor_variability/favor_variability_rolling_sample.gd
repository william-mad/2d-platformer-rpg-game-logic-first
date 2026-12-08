class_name FavorVariabilityRollingSample extends RefCounted
## Fixed-size FIFO window. New interactions replace the oldest sample.

var window_size: int = 30
var _values: Array[float] = []


func _init(initial_values: Array = [], max_window_size: int = 30) -> void:
	setup(initial_values, max_window_size)


func setup(initial_values: Array, max_window_size: int) -> void:
	window_size = maxi(max_window_size, 1)
	_values.clear()
	for value in initial_values:
		var numeric := float(value)
		if is_finite(numeric):
			_values.append(numeric)
	while _values.size() > window_size:
		_values.pop_front()


func push(value: float) -> float:
	var evicted := value
	if _values.size() >= window_size:
		evicted = _values.pop_front()
	_values.append(value)
	return evicted


func size() -> int:
	return _values.size()


func is_full() -> bool:
	return _values.size() >= window_size


func snapshot() -> Array[float]:
	return _values.duplicate()


func clear() -> void:
	_values.clear()
