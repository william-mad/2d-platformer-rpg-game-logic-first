extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _assert_spot_debug_visuals_hidden(spot: Node, spot_label: String, phase_label: String) -> void:
	_expect(spot != null, "%s exists (%s)" % [spot_label, phase_label])
	if spot == null:
		return
	var zone_visual := spot.get_node_or_null("ZoneVisual") as CanvasItem
	if spot is NpcMealPhaseSpot:
		_expect(zone_visual == null or not zone_visual.visible, "%s has no visible ZoneVisual (%s)" % [spot_label, phase_label])
	else:
		_expect(zone_visual != null and not zone_visual.visible, "%s keeps ZoneVisual node hidden (%s)" % [spot_label, phase_label])
	var debug_label := spot.get_node_or_null("Label") as CanvasItem
	_expect(debug_label == null or not debug_label.visible, "%s Label is hidden (%s)" % [spot_label, phase_label])


func _focus_player_at_spot(player: Node2D, spot: Node2D) -> Node:
	player.global_position = Vector2(spot.global_position.x, 373.0)
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO
	for _step in range(5):
		await physics_frame
		await process_frame
	var router := player.get_node_or_null("InteractionRouter")
	if router != null and router.has_method("get_focused_interactable"):
		router.call("get_focused_interactable")
	var prompt_ctrl := player.get_node_or_null("InteractionKeyPromptController")
	if prompt_ctrl != null and prompt_ctrl.has_method("refresh_now"):
		prompt_ctrl.call("refresh_now")
	await process_frame
	return prompt_ctrl


func _run() -> void:
	var home := load("res://scenes/testscenes/realhometest.tscn").instantiate() as Node2D
	root.add_child(home)
	current_scene = home
	await physics_frame
	await process_frame
	await process_frame

	var world_time := root.get_node_or_null("WorldTime")
	if world_time != null and world_time.has_method("set_time_of_day_hours"):
		world_time.call("set_time_of_day_hours", 11.0)
	var sim := root.get_node_or_null("NpcWorldSimulation")
	if sim != null and sim.has_method("simulate_now"):
		sim.call("simulate_now")
	if sim != null:
		sim.set_process(false)

	var player := home.get_node_or_null("Player") as Node2D
	_expect(player != null, "realhometest Player loaded")

	var kitchen_spot := home.get_node_or_null("MomMealCycleSpot") as NpcWorkSpot
	var mom_seat := home.get_node_or_null("MomMealSeat") as NpcMealPhaseSpot
	var dad_seat := home.get_node_or_null("DadMealSeat") as NpcMealPhaseSpot
	var maid_seat := home.get_node_or_null("MaidMealSeat") as NpcMealPhaseSpot
	var player_seat := home.get_node_or_null("PlayerMealSeat") as NpcMealPhaseSpot
	var cleanup_spot := home.get_node_or_null("MealTableCleanupSpot") as NpcMealPhaseSpot

	var house_spots := {
		"MomMealCycleSpot": kitchen_spot,
		"MomMealSeat": mom_seat,
		"DadMealSeat": dad_seat,
		"MaidMealSeat": maid_seat,
		"PlayerMealSeat": player_seat,
		"MealTableCleanupSpot": cleanup_spot,
	}

	if sim != null and kitchen_spot != null and kitchen_spot.world_definition != null and world_time != null:
		sim._start_meal_cycle_prep(kitchen_spot.world_definition, "lunch", world_time.get_total_hours())
	await physics_frame
	await process_frame

	if kitchen_spot != null:
		_expect(not kitchen_spot.show_debug_visual, "MomMealCycleSpot has show_debug_visual=false")
		kitchen_spot._update_visual()

	for seat in [mom_seat, dad_seat, maid_seat, player_seat, cleanup_spot]:
		if seat != null:
			_expect(not seat.show_debug_visual, "%s has show_debug_visual=false" % seat.name)
			_expect(seat.get_node_or_null("ZoneVisual") == null, "%s removed ZoneVisual polygon" % seat.name)
			seat._update_visual()

	for spot_name in house_spots.keys():
		_assert_spot_debug_visuals_hidden(house_spots[spot_name], spot_name, "prep_work")

	if player != null and kitchen_spot != null:
		var prompt_ctrl := await _focus_player_at_spot(player, kitchen_spot)
		_expect(kitchen_spot.can_interact(player), "Player can interact with MomMealCycleSpot during prep_work")
		_expect(prompt_ctrl != null and prompt_ctrl.get_active_target() == kitchen_spot, "Prompt targets MomMealCycleSpot in prep_work")
		var visual: Node = prompt_ctrl.get_visual_node() if prompt_ctrl != null else null
		_expect(visual != null and visual.is_prompt_visible(), "Interaction key prompt shows at kitchen during prep_work")

	# Switch meal cycle to food phase via NpcWorldSimulation and verify hidden visuals + dining prompt.
	if sim != null and sim.has_method("prepare_first_breakfast"):
		sim.call("prepare_first_breakfast")
	await physics_frame
	await process_frame

	for spot_name in house_spots.keys():
		var spot := house_spots[spot_name] as NpcWorkSpot
		if spot != null:
			spot._update_visual()
		_assert_spot_debug_visuals_hidden(spot, spot_name, "food")

	if player != null and player_seat != null:
		player.hunger = 80.0
		var prompt_ctrl := await _focus_player_at_spot(player, player_seat)
		_expect(player_seat.can_interact(player), "Player can interact with PlayerMealSeat during food")
		_expect(prompt_ctrl != null and prompt_ctrl.get_active_target() == player_seat, "Prompt targets PlayerMealSeat during food")
		var visual: Node = prompt_ctrl.get_visual_node() if prompt_ctrl != null else null
		_expect(visual != null and visual.is_prompt_visible(), "Interaction key prompt shows at dining chair during food")

	# Switch meal cycle to cleanup phase via NpcWorldSimulation and re-check visibility + cleanup prompt.
	if sim != null and kitchen_spot != null and kitchen_spot.world_definition != null and world_time != null:
		sim._start_meal_cycle_cleanup(kitchen_spot.world_definition, "lunch", world_time.get_total_hours())
	await physics_frame
	await process_frame

	for spot_name in house_spots.keys():
		var spot := house_spots[spot_name] as NpcWorkSpot
		if spot != null:
			spot._update_visual()
		_assert_spot_debug_visuals_hidden(spot, spot_name, "cleanup_work")

	if player != null and cleanup_spot != null:
		var prompt_ctrl := await _focus_player_at_spot(player, cleanup_spot)
		_expect(cleanup_spot.can_interact(player), "Player can interact with MealTableCleanupSpot during cleanup_work")
		_expect(prompt_ctrl != null and prompt_ctrl.get_active_target() == cleanup_spot, "Prompt targets MealTableCleanupSpot during cleanup_work")
		var visual: Node = prompt_ctrl.get_visual_node() if prompt_ctrl != null else null
		_expect(visual != null and visual.is_prompt_visible(), "Interaction key prompt shows at dining table during cleanup_work")

	home.queue_free()
	await process_frame

	# Verify spots without dedicated art/animation in realtest1 still display their area graphics.
	var village := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	root.add_child(village)
	current_scene = village
	await physics_frame
	await process_frame
	await process_frame

	for outdoor_name in ["MomWorkNeedSpot", "GardenRecreationSpot", "YardRecreationSpot", "SaveSpot"]:
		var outdoor_spot := village.get_node_or_null(outdoor_name)
		_expect(outdoor_spot != null, "realtest1 %s exists" % outdoor_name)
		if outdoor_spot != null:
			var outdoor_zone := outdoor_spot.get_node_or_null("ZoneVisual") as CanvasItem
			_expect(outdoor_zone != null and outdoor_zone.visible, "realtest1 %s keeps visible ZoneVisual" % outdoor_name)

	if failures.is_empty():
		print("CHAIR_KITCHEN_AREA_VISUALS_HIDDEN_RUNTIME_OK")
		quit(0)
	else:
		print("CHAIR_KITCHEN_AREA_VISUALS_HIDDEN_RUNTIME_FAILED count=%d" % failures.size())
		quit(1)
