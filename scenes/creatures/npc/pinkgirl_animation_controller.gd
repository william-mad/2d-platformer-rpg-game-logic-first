class_name PinkGirlAnimationController
extends NpcAirborneAnimationController


func _post_movement_animation_update(delta: float) -> void:
	# Her attack sheet already contains the jump arc; let that authored strike
	# finish before the generic airborne frames take over during its hop.
	if get_latest_requested_animation() == &"attack":
		return
	super._post_movement_animation_update(delta)
