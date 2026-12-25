class_name PlayerStateCrouch extends PlayerState

@export var deceleration_rate : float = 10

func init() -> void:
	
	pass



func enter() -> void:
	player.set_collider_disabled(player.ledgegrabcolider, true)
	# Recover from a low punch/landing without standing up to crouch again.
	var already_low := player.previous_state == crouch_attack or player.previous_state == fall or player.previous_state == roll
	player.animation_player.play(&"crouch_hold" if already_low else &"crouch")
	player.animation_player.advance(0.0)
	player.set_collider_disabled(player.colider_stand, true)
	player.set_collider_disabled(player.colider_crouch, false)
	pass



func exit() -> void:
	player.set_collider_disabled(player.colider_stand, false)
	player.set_collider_disabled(player.colider_crouch, true)
	pass


func handle_input(_event : InputEvent) -> PlayerState:
	if _event.is_action_released("attack"):
		return get_crouch_attack_release_state()
	
	if _event.is_action_released("crouch"):
		if player.is_on_floor():
			return idle
		else:
			return fall
	elif _event.is_action_pressed("jump"):
		var drop_distance := _resolve_one_way_drop_distance()
		if drop_distance > 0.0:
			player.position.y += drop_distance
			player.velocity.y = maxf(player.velocity.y, 40.0)
			return fall
	return next_state


func _resolve_one_way_drop_distance() -> float:
	var one_way_margin := _find_supporting_one_way_margin()
	if one_way_margin >= 0.0:
		# Clear both thin one-way strips and thicker margins (e.g. eaves) cleanly.
		return maxf(4.0, one_way_margin + 3.0)
	if player.small_platform_detection != null and not player.small_platform_detection.is_colliding():
		return 4.0
	return 0.0


func _find_supporting_one_way_margin() -> float:
	var max_margin := -1.0
	var found_non_one_way := false
	for i in range(player.get_slide_collision_count()):
		var col := player.get_slide_collision(i)
		if col == null or col.get_normal().y > -0.5:
			continue
		var margin := _get_collision_one_way_margin(col)
		if margin >= 0.0:
			max_margin = maxf(max_margin, margin)
		else:
			found_non_one_way = true

	if max_margin >= 0.0 and not found_non_one_way:
		return max_margin

	var probe := KinematicCollision2D.new()
	if player.test_move(player.global_transform, Vector2.DOWN * 3.0, probe):
		var probe_margin := _get_collision_one_way_margin(probe)
		if probe_margin >= 0.0:
			return probe_margin
		return -1.0
	return max_margin if not found_non_one_way else -1.0


func _get_collision_one_way_margin(collision: KinematicCollision2D) -> float:
	if collision == null:
		return -1.0
	var collider := collision.get_collider()
	if collider is CollisionObject2D:
		var col_obj := collider as CollisionObject2D
		var owner_id := col_obj.shape_find_owner(collision.get_collider_shape_index())
		if owner_id >= 0 and col_obj.is_shape_owner_one_way_collision_enabled(owner_id):
			return maxf(col_obj.get_shape_owner_one_way_collision_margin(owner_id), 1.0)
	if collider is Node and (collider as Node).is_in_group(&"one_way_platform"):
		return 2.0
	return -1.0


func process(_delta: float) -> PlayerState:
	if not player.is_on_floor():
		return fall

	return next_state
	

func physics_process(_delta: float) -> PlayerState:
	player.velocity.x -= player.velocity.x * deceleration_rate *_delta
	return next_state
	#player on the floor, is idle:
