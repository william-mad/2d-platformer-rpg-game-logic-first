class_name NpcMealPhaseSpot extends NpcWorkSpot

@export_group("Table Seat Alignment")
@export var table_seat_enabled: bool = true
@export var npc_eat_sprite_center_offset: Vector2 = Vector2(0.0, -34.0)
@export var player_sit_top_offset: Vector2 = Vector2(-10.0, -58.0)


func is_table_eat_seat() -> bool:
	return table_seat_enabled and _configured_stage() == MEAL_STAGE_FOOD


func get_eat_sprite_center_global_position() -> Vector2:
	return global_position + npc_eat_sprite_center_offset


func get_player_table_sit_top_left_global_position() -> Vector2:
	return Vector2(
		roundf(global_position.x + player_sit_top_offset.x),
		roundf(global_position.y + player_sit_top_offset.y)
	)


func _apply_world_definition() -> void:
	super._apply_world_definition()
	if world_definition == null:
		return
	if String(world_definition.meal_cycle_stage) == MEAL_STAGE_FOOD:
		eat_world_definition = world_definition


func _setup_world_work_state() -> bool:
	# Linked meal spots mirror the controller; they must not register an independent work meter.
	return true


func apply_world_spot_value(changed_spot_id: StringName, new_value: float) -> void:
	if _configured_stage() != MEAL_STAGE_FOOD or changed_spot_id != spot_id:
		super.apply_world_spot_value(changed_spot_id, new_value)
		return
	food_available = clampf(new_value, _get_food_floor(), _get_food_ceiling())
	_sync_meal_cycle_state_from_world()
	_queue_visual_update()
	_queue_request_check()


func _publish_world_work_state() -> void:
	if _configured_stage() == MEAL_STAGE_FOOD:
		return
	super._publish_world_work_state()


func is_work_spot() -> bool:
	return _configured_stage() == MEAL_STAGE_CLEANUP_WORK


func has_work_needed() -> bool:
	return (
		_configured_stage() == MEAL_STAGE_CLEANUP_WORK
		and meal_cycle_stage == MEAL_STAGE_CLEANUP_WORK
		and super.has_work_needed()
	)


func can_player_work(player: Node2D) -> bool:
	if _configured_stage() != MEAL_STAGE_CLEANUP_WORK:
		return false
	return super.can_player_work(player)


func has_food_available() -> bool:
	if _configured_stage() != MEAL_STAGE_FOOD:
		return false
	return super.has_food_available()


func _player_can_eat(player: Node2D) -> bool:
	if _configured_stage() != MEAL_STAGE_FOOD:
		return false
	return super._player_can_eat(player)


func can_serve_npc_need(
	npc_node: Node2D,
	requested_state_name: StringName,
	requested_value_name: StringName = &""
) -> bool:
	var configured_stage := _configured_stage()
	if configured_stage == MEAL_STAGE_FOOD:
		if String(requested_state_name) != "Eat":
			return false
	elif configured_stage == MEAL_STAGE_CLEANUP_WORK:
		if String(requested_state_name) != "Work":
			return false
	else:
		return false
	return super.can_serve_npc_need(npc_node, requested_state_name, requested_value_name)


func _player_can_supply_meal_ingredients(_player: Node2D) -> bool:
	return false


func _update_meal_cycle_visual() -> void:
	var phase_is_active := _configured_stage() == meal_cycle_stage and _should_show_debug_visual()
	if zone_visual != null:
		zone_visual.visible = phase_is_active
	if label != null:
		label.visible = phase_is_active
	if phase_is_active:
		super._update_meal_cycle_visual()


func _configured_stage() -> String:
	if world_definition == null:
		return ""
	return String(world_definition.meal_cycle_stage)
