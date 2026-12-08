extends SceneTree

const HOME := "res://scenes/testscenes/realhometest.tscn"
const YARD := "res://scenes/testscenes/realtest1.tscn"
const TRAINING: NpcSpotDefinition = preload("res://data/npc_spots/dad_training.tres")

var failures: Array[String] = []
var _load_completed := false
var _load_succeeded := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(55.0).timeout.connect(func():
		push_error("Breakfast-to-training transition test timed out.")
		quit(2)
	)
	var saves := root.get_node("SaveSystem")
	var clock := root.get_node("WorldTime")
	var locations := root.get_node("NpcLocations")
	var world := root.get_node("NpcWorldSimulation")
	var dialogue := root.get_node("DialogueController")
	var flow := root.get_node("GameplayFlow")
	saves.global_values.clear()
	saves.load_finished.connect(_on_load_finished)
	# A unique nonstandard slot never overwrites player slots, even when this
	# probe is launched directly. The standard runner additionally isolates user://.
	var slot := "runtime_breakfast_training_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var home: Node = load(HOME).instantiate()
	var player: Player = home.get_node("Player")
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
	arrival.mom_wakeup_visit_enabled = false
	root.add_child(home)
	current_scene = home
	await create_timer(0.3).timeout
	var opening := home.get_node("FirstBreakfast")
	_expect(opening.is_active(), "new intro activates breakfast")
	_expect(clock.get_hour() == 7 and clock.get_minute() == 0, "breakfast starts at 07:00")
	player.global_position = opening.global_position
	_expect(opening.interact(player), "player joins first breakfast dialogue")
	_complete_dialogue(dialogue)
	_expect(opening._phase() == opening.DEPARTING, "first dialogue reaches Dad's 07:20 departure")
	_expect(clock.get_hour() == 7 and clock.get_minute() == 20, "first course advances to 07:20")
	var first_hunger := player.hunger
	var departing_dad := locations.get_live_npc("dad") as Node2D
	var dad_start_x := departing_dad.global_position.x
	await create_timer(0.25).timeout
	departing_dad = locations.get_live_npc("dad") as Node2D
	_expect(departing_dad == null or departing_dad.global_position.x < dad_start_x, "Dad walks to the existing door instead of disappearing from his seat")
	for _tick in range(200):
		if opening._phase() == opening.AFTER_DAD and dialogue.is_dialogue_active():
			break
		await create_timer(0.025).timeout
	_expect(opening._phase() == opening.AFTER_DAD, "the second conversation waits for Dad's departure")
	_expect(locations.get_live_npc("dad") == null, "Dad is no longer a live home actor")
	var departed: Dictionary = locations.get_record_snapshot("dad")
	_expect(String(departed.get("scene_path", "")) == YARD, "departure is tracked in the real location system")
	_expect(departed.get("last_position", Vector2.ZERO) == TRAINING.position, "the unseen yard walk ends beside the existing dummy")
	dialogue.cancel_dialogue("test_save_after_dad_left")
	var food_before_save: float = world.get_meal_cycle_state(&"mom_eat_prep").get("food_value", -1.0)
	var home_id := home.get_instance_id()
	_expect(saves.save_game(slot), "a real serialized save is written after Dad has left")
	_expect(FileAccess.file_exists(saves.get_save_path(slot)), "the transition probe exercises a disk save, not only an emitted load signal")
	if not await _load_slot(saves, slot):
		_finish()
		return
	home = current_scene
	_expect(home.scene_file_path == HOME and home.get_instance_id() != home_id, "loading reconstructs the real home scene")
	await create_timer(0.2).timeout
	opening = home.get_node("FirstBreakfast")
	player = home.get_node("Player")
	_expect(opening._phase() == opening.AFTER_DAD, "saved second-course phase survives scene reconstruction")
	_expect(locations.get_live_npc("dad") == null, "loading second-course breakfast never reseats Dad")
	_expect(String(locations.get_record_snapshot("dad").get("scene_path", "")) == YARD, "Dad's unloaded yard location survives JSON serialization")
	_expect(is_equal_approx(player.hunger, first_hunger), "loading does not consume the first course twice")
	_expect(is_equal_approx(float(world.get_meal_cycle_state(&"mom_eat_prep").get("food_value", -1.0)), food_before_save), "loading preserves actual shared food")
	_expect(clock.get_hour() == 7 and clock.get_minute() == 20 and not clock.is_clock_advancing(), "the second course restores its 07:20 clock hold")
	_expect(opening._npc_tokens.size() == 2, "only Mom and the maid are held at the table after load")
	player.global_position = opening.global_position
	_expect(opening.interact(player), "the saved second conversation remains playable")
	_complete_dialogue(dialogue)
	await create_timer(0.2).timeout
	_expect(not opening.is_active(), "finishing the second conversation completes breakfast")
	_expect(player.hunger < first_hunger, "second course lowers hunger again")
	_expect(clock.get_hour() == 7 and clock.get_minute() == 40 and not clock.is_clock_advancing(), "combat tutorial inherits exactly 07:40")
	_expect(not flow.is_world_progression_locked(), "the tutorial clock hold leaves normal travel and scheduling available")
	var departure_door := home.get_node("OutsideDoor") as NpcTravelDoor
	player.global_position = Vector2(departure_door.global_position.x, 376.0)
	for _frame in range(4):
		await physics_frame
	_expect(departure_door.can_interact(player), "the existing home door detects the player normally")
	_expect(departure_door.interact(player), "the normal door starts a real SceneLoader player transaction")
	if not await _wait_for_scene(YARD):
		_finish()
		return
	await create_timer(0.5).timeout
	_verify_waiting_dad(clock, locations)
	var yard := current_scene
	var lesson := yard.get_node("FirstCombatTutorial")
	_expect(lesson.is_active(), "the destination scene restores the first-combat objective")
	_expect(lesson.presentation.objective_panel.visible, "the yard shows the talk-to-Dad banner")
	_expect(lesson._dad == locations.get_live_npc("dad"), "tutorial targets the authoritative Dad, not a duplicate")
	_expect(lesson._dummy == yard.get_node("PracticeDummy"), "tutorial targets the existing dummy")
	_expect(root.get_node("SceneLoader").active_player_transition.is_empty(), "successful travel releases its control transaction")
	_expect(not flow.is_world_progression_locked(), "no scene-loader world lock leaks into the tutorial")
	# Exercise the other persistence boundary: Dad now has a live scheduled action,
	# and the yard owns the clock hold instead of the breakfast scene.
	var yard_id := yard.get_instance_id()
	_expect(saves.save_game(slot), "save the ordinary live training appointment")
	if not await _load_slot(saves, slot):
		_finish()
		return
	await create_timer(0.5).timeout
	_expect(current_scene.scene_file_path == YARD and current_scene.get_instance_id() != yard_id, "saved training reconstructs the yard scene")
	_verify_waiting_dad(clock, locations)
	lesson = current_scene.get_node("FirstCombatTutorial")
	player = current_scene.get_node("Player")
	player.global_position = TRAINING.position + Vector2(60.0, 0.0)
	await create_timer(0.2).timeout
	_expect(lesson.can_interact(player), "loaded daily-routine Dad can still start the combat dialogue")
	_expect(lesson.interact(player), "talking to scheduled Dad starts the proper fight lesson")
	_complete_dialogue(dialogue)
	_expect(lesson._phase() == lesson.HITS, "Dad's dialogue advances the real tutorial to dummy strikes")
	_expect(not clock.is_clock_advancing(), "time remains frozen while the player practices")
	_verify_waiting_dad(clock, locations)
	_finish()


func _verify_waiting_dad(clock: Node, locations: Node) -> void:
	_expect(clock.get_hour() == 7 and clock.get_minute() == 40, "travel/load does not advance the scripted 07:40 clock")
	_expect(not clock.is_clock_advancing(), "the destination owns its tutorial clock hold")
	var dad := locations.get_live_npc("dad") as Node2D
	_expect(dad != null, "Dad is present in the actual yard")
	if dad == null:
		return
	_expect(absf(dad.global_position.x - TRAINING.position.x) <= 12.0, "Dad waits beside the dummy instead of the yard's old placeholder spawn")
	var machine := dad.get_node("NpcStateMachine") as NpcStateMachine
	_expect(not machine.has_scripted_control_claim(), "permanent coaching is not implemented as a tutorial-owned scripted hold")
	_expect(machine.current_state.name == &"RoutineTask", "Dad waits in the standard daily RoutineTask state")
	var action: Dictionary = machine.get_active_action_descriptor()
	_expect(String(action.get("source", "")) == "schedule", "the normal scheduler owns Dad's coaching action")
	_expect(String(action.get("spot_id", "")) == "dad_training", "Dad retains the intended scheduled training spot")
	_expect(machine.get_routine_task_target() == current_scene.get_node("DadTrainingSpot"), "live action binds the authored training spot")


func _complete_dialogue(dialogue: Node) -> void:
	for _line in range(24):
		if not dialogue.is_dialogue_active():
			return
		dialogue.advance()
	_expect(not dialogue.is_dialogue_active(), "authored conversation finishes within its expected line count")


func _load_slot(saves: Node, slot: String) -> bool:
	_load_completed = false
	_load_succeeded = false
	if not saves.load_game(slot):
		_expect(false, "serialized save load is accepted")
		return false
	for _tick in range(600):
		if _load_completed:
			break
		await create_timer(0.025).timeout
	_expect(_load_completed and _load_succeeded, "serialized save load finishes successfully")
	return _load_completed and _load_succeeded


func _on_load_finished(success: bool, _path: String) -> void:
	_load_completed = true
	_load_succeeded = success


func _wait_for_scene(scene_path: String) -> bool:
	for _tick in range(600):
		if current_scene != null and current_scene.scene_file_path == scene_path and not root.get_node("SceneLoader").is_scene_transition_in_progress():
			return true
		await create_timer(0.025).timeout
	_expect(false, "actual player travel reaches %s" % scene_path)
	return false


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _finish() -> void:
	if failures.is_empty():
		print("PASS: serialized second-course save, real home-to-yard travel, saved daily Dad training and tutorial handoff")
	quit(0 if failures.is_empty() else 1)
