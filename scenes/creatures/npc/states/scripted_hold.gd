class_name NpcStateScriptedHold extends NpcState

var scripted_velocity_x: float = 0.0
var use_fixed_animation: bool = false


func enter() -> void:
	begin_enter_without_animation()
	if is_zero_approx(scripted_velocity_x):
		stop_horizontal()
	if machine == null:
		return
	var hold_animation := machine.get_scripted_hold_animation()
	if hold_animation != &"":
		if use_fixed_animation:
			machine.play_fixed_animation(hold_animation)
		else:
			play_animation(hold_animation)


func exit() -> void:
	scripted_velocity_x = 0.0
	use_fixed_animation = false
	stop_horizontal()


func physics_process(_delta: float) -> NpcState:
	if machine == null or npc == null:
		return null
	if not is_zero_approx(scripted_velocity_x):
		npc.velocity.x = scripted_velocity_x
		face_x_direction(signf(scripted_velocity_x))
		return null
	stop_horizontal()
	var facing_target := machine.get_scripted_facing_target() as Node2D
	if facing_target != null and is_instance_valid(facing_target):
		face_x_direction(facing_target.global_position.x - npc.global_position.x)
	return null
