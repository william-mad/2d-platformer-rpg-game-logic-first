extends SceneTree

const DIALOGUE_CONTROLLER_SCRIPT := preload("res://scripts/systems/dialogue_controller.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(30.0).timeout.connect(func(): quit(2))
	var clock := root.get_node("WorldTime")
	var flow := root.get_node("GameplayFlow")
	var saves := root.get_node("SaveSystem")
	var locations := root.get_node("NpcLocations")
	var world := root.get_node("NpcWorldSimulation")
	saves.global_values.clear()
	var home: Node = load("res://scenes/testscenes/realhometest.tscn").instantiate()
	var player: Player = home.get_node("Player")
	player.global_position = home.get_node("PlayerSpawnIntroBed").global_position
	player.set_meta(&"arrival_spawn_id", &"intro_bed")
	var arrival := home.get_node("IntroBedArrival")
	arrival.room_fade_seconds = 0.01
	arrival.player_fade_delay_seconds = 0.0
	arrival.player_fade_seconds = 0.01
	arrival.wakeup_lead_in_seconds = 0.0
	arrival.wakeup_chars_per_second = 2000.0
	arrival.wakeup_line_hold_seconds = 0.01
	arrival.wakeup_line_fade_seconds = 0.01
	arrival.wakeup_line_gap_seconds = 0.0
	root.add_child(home)
	current_scene = home
	var bed_overlay := home.get_node("HouseInteractable2/PlayerBedOverlay") as Sprite2D
	var window_overlay := home.get_node("HouseInteractable1/BedroomWindowOverlay") as Sprite2D
	var player_idle_sprite := player.get_node("IdleSprite") as Sprite2D
	_expect(
		bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_ASLEEP
		and is_zero_approx(player_idle_sprite.modulate.a),
		"intro starts with the sleeping player sprite in bed (frame 3) and standing body hidden"
	)
	_expect(
		window_overlay.frame == RealHomeHouseLayers.WINDOW_FRAME_DAY,
		"intro 07:00 morning uses bright daytime bedroom window (frame 0)"
	)
	var opening := home.get_node("FirstBreakfast")
	var dialogue := root.get_node("DialogueController")
	# Wait for wakeup thoughts to finish and Mom to walk into the bedroom and start talking.
	for _tick in range(260):
		if arrival.current_phase == IntroBedArrival.WakeupPhase.MOM_TALKING and dialogue.is_dialogue_active():
			break
		await create_timer(0.025).timeout
	_expect(not player.is_physics_processing(), "player cannot move during wakeup thoughts or Mom's bedroom visit")
	_expect(not opening._banner.visible, "breakfast objective stays hidden until Mom finishes waking the player")
	_expect(
		arrival.wakeup_caption.get_played_lines() == PackedStringArray([
			"I wonder why I feel so weird",
			"I must have had a weird dream",
			"Breakfast smells nice",
		]),
		"wakeup thoughts play in order before Mom enters"
	)
	_expect(
		arrival.current_phase == IntroBedArrival.WakeupPhase.MOM_TALKING and dialogue.is_dialogue_active(),
		"Mom walks into the bedroom and starts her wakeup lines"
	)
	var visiting_mom: Node2D = locations.get_live_npc("mom")
	_expect(
		visiting_mom != null
		and visiting_mom.global_position.x > -798.0
		and visiting_mom.global_position.x < home.get_node("BedroomClassroomInteriorDoor").global_position.x,
		"Mom actually entered inside the bedroom doorway and stands cleanly past the bed footboard"
	)
	_expect(
		bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_AWAKE
		and is_zero_approx(player_idle_sprite.modulate.a),
		"player is wide awake in bed (frame 1) during Mom's wakeup visit"
	)
	for _line in range(8):
		if not dialogue.is_dialogue_active():
			break
		dialogue.advance()
	_expect(arrival.current_phase == IntroBedArrival.WakeupPhase.MOM_LEAVING, "Mom turns to leave the room after her wakeup lines")
	_expect(not player.is_physics_processing(), "player remains unable to move while Mom exits the room")
	for _tick in range(260):
		if arrival.current_phase == IntroBedArrival.WakeupPhase.DONE:
			break
		await create_timer(0.025).timeout
	_expect(arrival.current_phase == IntroBedArrival.WakeupPhase.DONE, "Mom finishes leaving for breakfast")
	_expect(
		home.get_node_or_null("MemoryPortraitLayer") == null,
		"Fantasy Mom's legacy full-height first-contact portrait layer is removed"
	)
	var _unused_opening_check := opening != null
	_expect(opening.is_active(), "intro starts the saved breakfast phase")
	_expect(clock.get_hour() == 7 and clock.get_minute() == 0, "new intro starts at 7:00 before the scripted jumps")
	_expect(not clock.is_clock_advancing(), "opening holds the clock")
	_expect(not flow.is_world_progression_locked(), "walking is not blocked by a modal world lock")
	_expect(player.is_physics_processing(), "arrival restores player control")
	var walk_state: PlayerStateWalk = player.get_node("States/Walk")
	var run_state: PlayerStateRun = player.get_node("States/Run")
	var idle_state: PlayerStateIdle = player.get_node("States/Idle")
	var dash_state: PlayerStateDash = player.get_node("States/Dash")
	_expect(player.use_walk_locomotion, "intro breakfast forces walk locomotion after wakeup")
	_expect(is_equal_approx(walk_state.walk_speed, opening.forced_walk_speed), "intro breakfast walks at indoor pace")
	player.direction = Vector2.RIGHT
	_expect(idle_state.process(0.016) == walk_state, "moving during intro breakfast enters Walk instead of Run")
	_expect(run_state.process(0.016) == walk_state, "Run redirects to Walk while intro breakfast walk lock is active")
	var tap_right := InputEventAction.new()
	tap_right.action = &"right"
	tap_right.pressed = true
	dash_state.get_dash_state_from_input(tap_right)
	_expect(dash_state.get_dash_state_from_input(tap_right) == null, "double-tapping cannot dash or trigger Run during intro breakfast")
	player.direction = Vector2.ZERO
	_expect(
		bed_overlay.frame == RealHomeHouseLayers.BED_FRAME_EMPTY
		and is_equal_approx(player_idle_sprite.modulate.a, 1.0),
		"finishing intro wakeup returns bed to empty (frame 0) and restores standing player sprites"
	)
	_expect(opening._banner.visible, "objective survives the arrival fade")
	_expect(opening._banner.size.y <= 80.0, "objective remains a compact strip after text wrapping")
	_expect(opening._label.size.y <= 60.0, "objective text does not inherit a tall minimum height")
	_expect(opening._label.get_rect().end.y <= opening._banner.size.y, "objective text fits inside the banner")
	_expect(bool(world.get_meal_cycle_state(&"mom_eat_prep").get("food_available", false)), "real breakfast food is prepared")
	_expect(not home.get_node("OutsideDoor").load_target_scene(), "outside exit is gated")
	for npc_id in opening.FAMILY:
		var npc: Node = locations.get_live_npc(npc_id)
		_expect(npc != null, "%s is spawned once by its stable identity" % npc_id)
		if npc == null:
			continue
		var npc_machine := npc.get_node("NpcStateMachine")
		_expect(npc_machine.current_state.name == &"ScriptedHold", "%s stays at breakfast" % npc_id)
		_expect(absf(npc.global_position.x - opening._seat_position(npc_id).x) < 1.0, "%s is at its seat" % npc_id)
		var before: Dictionary = npc_machine.values.duplicate(true)
		npc_machine._physics_process(30.0)
		npc_machine._update_passive_needs(30.0)
		_expect(npc_machine.values == before, "%s needs do not change while held" % npc_id)
	var hunger := player.hunger
	var sleep_need := player.sleep_need
	var time_before: float = clock.get_total_hours()
	clock._process(30.0)
	player.update_player_needs(30.0)
	_expect(is_equal_approx(clock.get_total_hours(), time_before), "waiting does not advance time")
	_expect(player.hunger == hunger and player.sleep_need == sleep_need, "player passive needs do not grow")
	root.get_node("PauseSystem").set_paused(true, false)
	_expect(not opening._banner.visible, "pause hides the objective")
	root.get_node("PauseSystem").set_paused(false, false)
	_expect(not clock.is_clock_advancing() and opening._banner.visible, "unpausing preserves the story hold")
	# Exercise the same saved data encoders and restorers as a load, without touching user slots.
	var saved: Dictionary = bytes_to_var(var_to_bytes(saves._build_save_data()))
	# Keep the removed scene alive to reproduce stale autoload callbacks during transitions.
	root.remove_child(home)
	_expect(not opening.is_active(), "detached tutorial is inactive without accessing autoload paths")
	_expect(not flow.world_progression_lock_changed.is_connected(opening._on_world_lock_changed), "detached tutorial disconnects world callbacks")
	_expect(not saves.load_finished.is_connected(opening._on_load_finished), "detached tutorial disconnects save callbacks")
	var transition_lock: int = flow.acquire_world_progression_lock(self, &"test_scene_transition")
	flow.release_world_progression_lock(transition_lock, self)
	_expect(StringName(saves.get_value(opening.SAVE_KEY)) == opening.ACTIVE, "scene removal preserves tutorial progress")
	home.free()
	await process_frame
	saves.global_values = saves._decode_value(saved.global_values)
	saves._apply_system_save_data(saves.WORLD_TIME_PATH, saved.world_time)
	saves._apply_system_save_data(saves.NPC_WORLD_SIMULATION_PATH, saved.npc_world_simulation)
	saves._apply_system_save_data(saves.NPC_LOCATIONS_PATH, saved.npc_locations)
	home = load("res://scenes/testscenes/realhometest.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	opening = home.get_node("FirstBreakfast")
	player = home.get_node("Player")
	await process_frame
	saves._apply_save_data_to_current_scene(saved)
	saves.load_finished.emit(true, "runtime_test")
	await create_timer(0.15).timeout
	_expect(opening.is_active() and not clock.is_clock_advancing(), "saved opening restores its owned holds")
	_expect(opening._npc_tokens.size() == 3, "restore claims all three family members")
	walk_state = player.get_node("States/Walk")
	_expect(player.use_walk_locomotion, "reloading a mid-breakfast save keeps forced walk active")
	_expect(is_equal_approx(walk_state.walk_speed, opening.forced_walk_speed), "reloaded mid-breakfast save preserves indoor walk speed")
	player.global_position = opening.global_position
	_expect(opening.interact(player), "normal interaction joins breakfast")
	_expect(not opening._banner.visible, "dialogue hides the objective")
	dialogue.cancel_dialogue("test_retry")
	_expect(opening.is_active() and opening._banner.visible, "cancelled conversation remains retryable")
	_expect(opening.interact(player), "breakfast can be retried")
	var meal_hunger_before := player.hunger
	var first_food: float = world.get_meal_cycle_state(&"mom_eat_prep").get("food_value", 0.0)
	for index in range(12):
		if not dialogue.is_dialogue_active():
			break
		dialogue.advance()
	_expect(opening._phase() == opening.DEPARTING, "first dialogue advances only to Dad's departure")
	_expect(clock.get_hour() == 7 and clock.get_minute() == 20, "first meal jumps to 7:20")
	_expect(player.hunger < meal_hunger_before, "first meal explicitly reduces hunger despite clock hold")
	_expect(float(world.get_meal_cycle_state(&"mom_eat_prep").get("food_value", 0.0)) < first_food, "scripted eating debits the real shared meal")
	var hunger_after_first := player.hunger
	var dad_start: Vector2 = locations.get_live_npc("dad").global_position
	await create_timer(0.4).timeout
	var walking_dad: Node2D = locations.get_live_npc("dad")
	_expect(walking_dad == null or walking_dad.global_position.x < dad_start.x, "Dad visibly walks toward the house exit")
	# Mid-departure restoration must not reseat Dad or consume the same course.
	saves.load_finished.emit(true, "mid_departure")
	await process_frame
	_expect(player.hunger == hunger_after_first, "restoring a completed course does not eat twice")
	for tick in range(180):
		if dialogue.is_dialogue_active():
			break
		await create_timer(0.025).timeout
	_expect(opening._phase() == opening.AFTER_DAD, "Dad leaves before the second conversation")
	_expect(player.use_walk_locomotion, "forced walk stays active until the final breakfast course ends")
	_expect(String(locations.get_record_snapshot("dad").get("scene_path", "")) == "res://scenes/testscenes/realtest1.tscn", "Dad travels through the location tracker")
	_expect(dialogue.is_dialogue_active(), "Mom and maid continue breakfast after Dad leaves")
	dialogue.cancel_dialogue("retry_second_course")
	player.global_position = opening.global_position
	_expect(opening.interact(player), "second conversation is retryable")
	for index in range(10):
		if not dialogue.is_dialogue_active():
			break
		dialogue.advance()
	_expect(not opening.is_active(), "completed breakfast clears the objective")
	_expect(is_equal_approx(walk_state.walk_run_speed_ratio, 0.9), "completing breakfast restores the default walk speed ratio")
	_expect(player.is_day1_run_locked() and player.use_walk_locomotion, "Day 1 combat tutorial handoff keeps run locked until unlocked")
	saves.set_value(player.DAY1_RUN_UNLOCKED_KEY, true)
	player.sync_story_run_unlock()
	_expect(not player.use_walk_locomotion, "unlocking Day 1 run restores normal run locomotion")
	var reloaded_idle: PlayerStateIdle = player.get_node("States/Idle")
	var reloaded_run: PlayerStateRun = player.get_node("States/Run")
	player.direction = Vector2.RIGHT
	_expect(reloaded_idle.process(0.016) == reloaded_run, "moving after Day 1 run unlock enters Run again")
	player.direction = Vector2.ZERO
	saves.set_value(player.DAY1_RUN_UNLOCKED_KEY, false)
	player.sync_story_run_unlock()
	_expect(clock.get_hour() == 7 and clock.get_minute() == 40, "second course jumps to 7:40")
	_expect(player.hunger < hunger_after_first, "final course reduces hunger again")
	_expect(not clock.is_clock_advancing(), "combat tutorial inherits the 7:40 clock hold")
	var lesson := home.get_node("FirstCombatTutorial")
	_expect(lesson.is_active(), "breakfast activates the saved first combat lesson")
	_expect(lesson.presentation.objective_panel.visible, "go-outside objective is visible")
	_expect(not home.get_node("OutsideDoor")._has_player_story_lock(), "completion opens travel")
	for npc_id in opening.FAMILY:
		var npc: Node = locations.get_live_npc(npc_id)
		if npc != null:
			_expect(npc.get_node("NpcStateMachine").scripted_control_claim_token == 0, "%s returns to ordinary AI" % npc_id)
	var completed_time: float = clock.get_total_hours()
	saves.load_finished.emit(true, "runtime_test")
	await process_frame
	_expect(not opening.is_active() and clock.get_total_hours() >= completed_time, "completed saves do not restart or rewind breakfast")
	_expect(not clock.is_clock_advancing(), "loading the training handoff keeps 7:40 frozen")
	# Isolate ordinary eating checks from the separate lesson's legitimate hold.
	saves.set_value(lesson.SAVE_KEY, lesson.COMPLETE)
	lesson._restore()
	# Clock holds also protect ordinary NPC activities, outside the scripted family.
	var mom: Node = locations.get_live_npc("mom")
	if mom == null:
		push_error("Mom missing after handoff: %s" % str(locations.get_record_snapshot("mom")))
		quit(1)
		return
	var machine := mom.get_node("NpcStateMachine")
	machine.set_value(&"hunger", 45.0, null, false)
	machine.assign_eat_target(home.get_node("MomMealSeat"))
	_expect(machine.current_state.name == &"Eat", "handoff uses the ordinary Eat state")
	var owner_a := Node.new()
	var owner_b := Node.new()
	root.add_child(owner_a)
	root.add_child(owner_b)
	var token: int = clock.acquire_clock_hold(owner_a)
	var values_before: Dictionary = machine.values.duplicate(true)
	var food_before: Dictionary = world.get_meal_cycle_state(&"mom_eat_prep")
	machine._physics_process(30.0)
	_expect(machine.values == values_before, "ordinary activity needs freeze with clock")
	_expect(world.get_meal_cycle_state(&"mom_eat_prep").get("food_value") == food_before.get("food_value"), "held eating does not consume food")
	clock.release_clock_hold(token, owner_b)
	_expect(not clock.is_clock_advancing(), "another owner cannot release a clock hold")
	owner_a.free()
	_expect(clock.is_clock_advancing(), "orphaned clock holds cannot softlock the world")
	machine._physics_process(1.0)
	_expect(float(machine.values.hunger) < float(values_before.hunger), "ordinary eating progresses again after the clock resumes")
	owner_b.free()
	home.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: first breakfast, save/resume, clock ownership and needs")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
