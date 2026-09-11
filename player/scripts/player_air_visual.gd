class_name PlayerAirVisual extends Sprite2D

signal landing_finished

const LANDING_FRAME := 7
@export_range(0.0, 0.2, 0.01, "suffix:s") var landing_pose_seconds: float = 0.08
var landing_time_left: float = 0.0


func _ready() -> void:
	set_process(false)


func show_landing() -> void:
	landing_time_left = landing_pose_seconds
	if is_landing():
		frame = LANDING_FRAME
		set_process(true)


func is_landing() -> bool:
	return landing_time_left > 0.0


func cancel_landing() -> void:
	landing_time_left = 0.0
	set_process(false)


func _process(delta: float) -> void:
	landing_time_left = maxf(landing_time_left - delta, 0.0)
	if not is_landing():
		set_process(false)
		landing_finished.emit()
