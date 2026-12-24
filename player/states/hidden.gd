class_name PlayerStateHidden extends PlayerState

const PLAYER_LAYER := 2
const HIDDEN_LAYER := 4

@export var hidden_move_speed: float = 100.0

var previous_collision_layer: int = 0
var previous_gravity_multiplier: float = 1.0
var hidden_spot: Node2D = null
var pending_hidden_spot: Node2D = null


func init() -> void:
	pass


func get_active_hidden_spot() -> Node2D:
	if hidden_spot != null and is_instance_valid(hidden_spot):
		return hidden_spot
	return null


func enter() -> void:
	if pending_hidden_spot != null and is_instance_valid(pending_hidden_spot):
		hidden_spot = pending_hidden_spot
	else:
		hidden_spot = get_current_hidden_spot()
	pending_hidden_spot = null
	if hidden_spot != null and is_instance_valid(hidden_spot) and hidden_spot.has_method("start_hidden_control"):
		hidden_spot.call("start_hidden_control", player)
	previous_collision_layer = player.collision_layer
	previous_gravity_multiplier = player.gravity_multiplier
	player.set_collision_layer_value(PLAYER_LAYER, false)
	player.set_collision_layer_value(HIDDEN_LAYER, true)
	player.velocity.x = 0.0
	if _should_suspend_gravity():
		if player.rope != null and player.rope.active:
			player.rope.detach()
		if player.has_method("set_camera_smoothing_speed"):
			player.set_camera_smoothing_speed(player.camera_settle_smoothing_speed)
		player.gravity_multiplier = 0.0
		player.velocity = Vector2.ZERO
		sync_player_to_hidden_spot()
	player.set_collider_disabled(player.ledgegrabcolider, true)
	player.set_collider_disabled(player.colider_stand, true)
	player.set_collider_disabled(player.colider_crouch, false)
	player.sprite_2d.visible = false
	player.animation_player.play("crouch")
	if player.has_method("_sync_player_animation_visual"):
		player.call("_sync_player_animation_visual", &"crouch")
	pass


func exit() -> void:
	if hidden_spot != null and is_instance_valid(hidden_spot) and hidden_spot.has_method("stop_hidden_control"):
		hidden_spot.call("stop_hidden_control")

	player.collision_layer = previous_collision_layer
	player.gravity_multiplier = previous_gravity_multiplier
	if player.has_method("restore_default_camera_smoothing"):
		player.restore_default_camera_smoothing()
	player.set_collider_disabled(player.colider_stand, false)
	player.set_collider_disabled(player.colider_crouch, true)
	player.sprite_2d.visible = true
	hidden_spot = null
	pending_hidden_spot = null
	pass


func handle_input(_event: InputEvent) -> PlayerState:
	if _event.is_action_released("attack"):
		clear_attack_charge()
		return next_state

	if _event.is_action_pressed("charm"):
		if player.is_on_floor():
			return get_floor_exit_state()
		if _allows_airborne_hide():
			return fall

	if _event.is_action_pressed("jump") and (player.is_on_floor() or _allows_airborne_hide()):
		return jump

	return next_state


func process(_delta: float) -> PlayerState:
	if _is_hidden_spot_lost():
		if player.is_on_floor():
			return get_floor_exit_state()
		return fall

	return next_state


func physics_process(_delta: float) -> PlayerState:
	if _is_hidden_spot_lost():
		if player.is_on_floor():
			return get_floor_exit_state()
		return fall

	if _should_suspend_gravity():
		player.velocity = Vector2.ZERO
		sync_player_to_hidden_spot()
		return next_state

	var sneak_mult := 1.0
	if player != null and player.has_method("get_ability_passive_bonuses"):
		sneak_mult = maxf(float(player.get_ability_passive_bonuses().get("hidden_move_speed_mult", 1.0)), 0.25)
	var move_velocity_x := player.direction.x * hidden_move_speed * sneak_mult

	if should_move_with_hidden_spot():
		if hidden_spot != null and is_instance_valid(hidden_spot) and hidden_spot.has_method("set_hidden_move_velocity_x"):
			player.velocity.x = 0.0
			hidden_spot.call("set_hidden_move_velocity_x", move_velocity_x)
			sync_player_to_hidden_spot()
		else:
			player.velocity.x = move_velocity_x
			hidden_spot.global_position.x = player.global_position.x
	elif _allows_free_movement_in_spot():
		player.velocity.x = move_velocity_x
	else:
		player.velocity.x = 0.0

	return next_state


func physics_update_after_move(delta: float) -> PlayerState:
	var transition := super.physics_update_after_move(delta)
	if transition != null:
		return transition
	if _is_hidden_spot_lost():
		if player.is_on_floor():
			return get_floor_exit_state()
		return fall
	return next_state


func _is_hidden_spot_lost() -> bool:
	if hidden_spot == null or not is_instance_valid(hidden_spot) or not hidden_spot.is_inside_tree():
		return true
	if hidden_spot.has_method("is_expired") and bool(hidden_spot.call("is_expired")):
		return true
	if _allows_free_movement_in_spot() and hidden_spot.has_method("contains_player"):
		if not bool(hidden_spot.call("contains_player", player)):
			return true
	return false


func _allows_free_movement_in_spot() -> bool:
	return (
		hidden_spot != null
		and is_instance_valid(hidden_spot)
		and hidden_spot.has_method("allows_free_movement_while_hidden")
		and bool(hidden_spot.call("allows_free_movement_while_hidden"))
	)


func _allows_airborne_hide() -> bool:
	return (
		hidden_spot != null
		and is_instance_valid(hidden_spot)
		and hidden_spot.has_method("allows_airborne_hide")
		and bool(hidden_spot.call("allows_airborne_hide"))
	)


func _should_suspend_gravity() -> bool:
	return (
		hidden_spot != null
		and is_instance_valid(hidden_spot)
		and hidden_spot.has_method("suspends_gravity_while_hidden")
		and bool(hidden_spot.call("suspends_gravity_while_hidden"))
	)


func get_floor_exit_state() -> PlayerState:
	return get_ground_movement_state()


func should_move_with_hidden_spot() -> bool:
	if hidden_spot == null or not is_instance_valid(hidden_spot):
		return false

	if hidden_spot.has_method("should_move_with_player_while_hidden"):
		return bool(hidden_spot.call("should_move_with_player_while_hidden"))

	return true


func sync_player_to_hidden_spot() -> void:
	if hidden_spot == null or not is_instance_valid(hidden_spot):
		return

	if hidden_spot.has_method("get_hidden_player_position"):
		var hidden_player_position: Vector2 = hidden_spot.call("get_hidden_player_position")
		player.global_position = hidden_player_position
