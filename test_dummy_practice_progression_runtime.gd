extends SceneTree

## Real scheduler/XP/dialogue/save integration. Swing collision itself has its
## own test; emitting confirmed contacts here keeps 500 hits deterministic.
const YARD := "res://scenes/testscenes/realtest1.tscn"
const TRAINING := preload("res://data/npc_spots/dad_training.tres")
const PRACTICE := preload("res://scenes/instances/dummy_practice_progression.tscn")
const MELEE_TAGS: Array[StringName] = [&"melee"]
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(50.0).timeout.connect(func(): quit(2))
	var saves := root.get_node("SaveSystem")
	var clock := root.get_node("WorldTime")
	var flow := root.get_node("GameplayFlow")
	var locations := root.get_node("NpcLocations")
	var world := root.get_node("NpcWorldSimulation")
	var progression := root.get_node("ProgressionSystem")
	var dialogue := root.get_node("DialogueController")
	saves.global_values.clear()
	progression.reset_progression(true)
	saves.set_value(&"first_combat_tutorial_phase", &"complete")
	clock.set_time(0, 8.0)
	var clock_hold: int = clock.acquire_clock_hold(self)
	var yard: Node = load(YARD).instantiate()
	root.add_child(yard)
	current_scene = yard
	var practice := yard.get_node_or_null("DummyPracticeProgression")
	if practice == null:
		practice = PRACTICE.instantiate()
		practice.dummy_path = NodePath("../PracticeDummy")
		practice.training_spot_path = NodePath("../DadTrainingSpot")
		yard.add_child(practice)
	locations.apply_simulated_record("dad", {
		"npc_id": "dad", "node_name": "DadNpc",
		"npc_scene_path": "res://scenes/creatures/dad_npc.tscn",
		"scene_path": TRAINING.scene_path, "home_scene_path": "res://scenes/testscenes/realhometest.tscn",
		"last_position": TRAINING.position, "home_position": Vector2(357, 376),
		"spawn_random": false, "last_simulated_total_hours": clock.get_total_hours(),
	})
	world.simulate_now(PackedStringArray(["dad"]))
	await create_timer(0.4).timeout
	var dad := locations.get_live_npc("dad") as SocialNpc
	var player := yard.get_node("Player") as Player
	var dummy := yard.get_node("PracticeDummy") as PracticeDummy
	dummy.swing_enabled = false
	_expect(is_instance_valid(dad), "ordinary scheduler spawns the real daily coach")
	if not is_instance_valid(dad):
		_finish(yard, clock, clock_hold)
		return
	player.global_position = dad.global_position + Vector2(50, -4)
	await create_timer(0.2).timeout
	_expect(practice.is_dad_watching(), "Dad counts hits only while executing his scheduled coaching task")
	for definition in practice.DIALOGUES:
		_expect(definition.get_validation_error().is_empty(), "each milestone dialogue is valid authored content")
	# Existing real damage path still reaches this observer exactly once.
	dummy.set_last_damage_tags([&"melee"])
	dummy.take_damage(1.0, player.global_position, player)
	_expect(practice.get_total_hits() == 1 and practice.get_witnessed_hits() == 1, "one actual damaging player strike updates both saved totals")
	_expect(practice.presentation.objective_label.text.begins_with("Training session:"), "watched practice is named Training session")
	_expect(not practice.hit_count.visible, "watched practice does not duplicate the hit counter")
	for hit in range(8):
		dummy.player_struck.emit(1.0, MELEE_TAGS)
	_expect(progression.get_global_xp() == 0, "nine contacts do not pay the ten-hit reward early")
	dummy.player_struck.emit(1.0, MELEE_TAGS)
	_expect(progression.get_global_xp() == 1, "the tenth confirmed contact earns one small XP reward")
	_expect(practice.presentation.reward_label.text.contains("+1 XP"), "small practice rewards have visible feedback")
	dummy.player_struck.emit(0.0, MELEE_TAGS)
	dummy.player_struck.emit(-1.0, MELEE_TAGS)
	var lock: int = flow.acquire_world_progression_lock(self, &"practice_test_modal")
	dummy.player_struck.emit(1.0, MELEE_TAGS)
	_expect(not practice.is_dad_watching(), "modal world locks suppress live witnessing")
	flow.release_world_progression_lock(lock, self)
	_expect(practice.get_total_hits() == 10 and practice.get_witnessed_hits() == 10, "zero, negative and modal-locked contacts never count")
	# Proximity alone must not turn an interrupted/off-duty NPC into a witness.
	var dad_position := dad.global_position
	dad.global_position += Vector2(500, 0)
	for hit in range(10):
		dummy.player_struck.emit(1.0, MELEE_TAGS)
	_expect(not practice.presentation.objective_panel.visible, "solo hits do not show a full objective banner")
	_expect(practice.hit_count.is_visible_in_tree() and practice.hit_count.text == "20 hits", "solo practice shows only the compact lifetime hit count")
	var solo_lock: int = flow.acquire_world_progression_lock(self, &"solo_feedback_test")
	_expect(not practice.hit_count.is_visible_in_tree(), "world locks hide the compact counter with other practice feedback")
	flow.release_world_progression_lock(solo_lock, self)
	var player_position := player.global_position
	player.global_position = dummy.global_position + Vector2(500, 0)
	practice._refresh_presentation()
	_expect(not practice.hit_count.visible, "walking away dismisses the compact counter")
	player.global_position = player_position
	dummy.player_practice_active = false
	practice._refresh_presentation()
	_expect(not practice.hit_count.visible, "the dummy's inactivity timeout also dismisses the counter")
	dummy.player_practice_active = true
	dad.global_position = dad_position
	practice._refresh_presentation()
	_expect(not practice.hit_count.visible and practice.presentation.objective_label.text.begins_with("Training session:"), "returning to coached practice replaces the counter with Training session")
	_expect(practice.get_total_hits() == 20 and practice.get_witnessed_hits() == 10, "unsupervised practice pays XP without adding unseen hits")
	_expect(progression.get_global_xp() == 3, "20 hits award another 2 XP, totaling 3 even without Dad")
	_expect(practice.presentation.reward_label.text.contains("+2 XP"), "reward feedback shows the escalating amount")
	var claim: int = flow.acquire_npc_control_claim(self, dad, &"practice_test_interruption", false)
	_expect(claim != 0 and not practice.is_dad_watching(), "scripted control ownership interrupts witnessing")
	flow.release_npc_control_claim(claim, self)
	# Releasing a script claim intentionally reconciles the old action. Let the
	# ordinary scheduler re-own coaching before testing later observed contacts.
	world.simulate_now(PackedStringArray(["dad"]))
	await create_timer(0.2).timeout
	_expect(practice.is_dad_watching(), "normal scheduling restores coaching after an interruption")
	var machine := dad.get_node("NpcStateMachine") as NpcStateMachine
	var previous_knockout := machine.get_value(&"knockout", 0.0)
	machine.values["knockout"] = 100.0
	_expect(not practice.is_dad_watching(), "a knocked-out Dad cannot witness a strike")
	machine.values["knockout"] = previous_knockout
	dad.is_downed = true
	_expect(not practice.is_dad_watching(), "downed presentation is also excluded from witnessing")
	dad.is_downed = false
	# Reach a milestone during the first tutorial without opening a competing UI.
	saves.set_value(&"first_combat_tutorial_phase", &"hit_dummy")
	for hit in range(90):
		dummy.player_struck.emit(1.0, MELEE_TAGS)
		if practice.get_total_hits() == 29:
			_expect(progression.get_global_xp() == 3, "no extra reward between ten-hit boundaries")
		if practice.get_total_hits() == 30:
			_expect(progression.get_global_xp() == 6, "30 hits award another 3 XP, totaling 6")
	_expect(practice.get_pending_milestone() == 100, "the first 100 witnessed hits queue the first conversation")
	_expect(not practice.can_interact(player) and not practice.presentation.visible, "first lesson retains interaction and presentation priority")
	dad.global_position += Vector2(500, 0)
	practice._refresh_presentation()
	_expect(not practice.hit_count.is_visible_in_tree(), "solo counter also yields to the first lesson")
	dad.global_position = dad_position
	saves.set_value(&"first_combat_tutorial_phase", &"complete")
	practice._refresh_presentation()
	_expect(practice.can_interact(player), "owed milestone is available after the first tutorial")
	_expect(practice.presentation.objective_panel.visible and practice.presentation.highlight.get_highlight_rect().has_area(), "Dad receives a banner and focused highlight")
	_expect(practice.presentation.objective_label.text.begins_with("Training session"), "ready milestone lessons retain the Training session heading")
	var xp_before_talk: int = progression.get_global_xp()
	_expect(practice.interact(player), "player manually starts the 100-hit conversation")
	_expect(flow.is_world_progression_locked() and not flow.get_player_control_claim(player).is_empty(), "dialogue owns the normal world lock and player UI-only claim")
	_expect(not practice.presentation.visible, "milestone presentation hides during dialogue")
	dialogue.cancel_dialogue("test_cancelled_milestone")
	_expect(practice.get_pending_milestone() == 100 and progression.get_global_xp() == xp_before_talk, "cancelled milestone gives no XP and remains retryable")
	_expect(practice.interact(player), "cancelled milestone can be reopened")
	var completed_session: StringName = dialogue.current_session_id
	_complete_dialogue(dialogue)
	_expect(practice.get_pending_milestone() == 0 and progression.get_global_xp() == xp_before_talk + 10, "completing a witnessed milestone pays its once-only talk XP")
	practice._on_dialogue_finished({"session_id": completed_session, "completed": true})
	_expect(progression.get_global_xp() == xp_before_talk + 10, "duplicate completion signals cannot repeat a reward")
	# Cross a day boundary with 50 hits toward the next lesson, then reload the
	# scene from the real save encoders. Neither cadence nor witnessed total resets.
	for hit in range(50):
		dummy.player_struck.emit(1.0, MELEE_TAGS)
	clock.set_time(0, 9.5)
	_expect(not practice.is_dad_watching() and not practice.can_interact(player), "09:30 ends daily witnessing and coaching interactions")
	clock.set_time(1, 8.0)
	world.simulate_now(PackedStringArray(["dad"]))
	await create_timer(0.25).timeout
	_expect(practice.get_witnessed_hits() == 150, "new lessons never reset carried witnessed hits")
	var saved: Dictionary = bytes_to_var(var_to_bytes(saves._build_save_data()))
	root.remove_child(yard)
	_expect(not saves.load_finished.is_connected(practice._on_load_finished), "scene removal disconnects global callbacks")
	yard.free()
	await process_frame
	saves.global_values = saves._decode_value(saved.global_values)
	saves._apply_system_save_data(saves.WORLD_TIME_PATH, saved.world_time)
	saves._apply_system_save_data(saves.PROGRESSION_PATH, saved.progression)
	saves._apply_system_save_data(saves.NPC_WORLD_SIMULATION_PATH, saved.npc_world_simulation)
	saves._apply_system_save_data(saves.NPC_LOCATIONS_PATH, saved.npc_locations)
	yard = load(YARD).instantiate()
	root.add_child(yard)
	current_scene = yard
	practice = yard.get_node_or_null("DummyPracticeProgression")
	if practice == null:
		practice = PRACTICE.instantiate()
		practice.dummy_path = NodePath("../PracticeDummy")
		practice.training_spot_path = NodePath("../DadTrainingSpot")
		yard.add_child(practice)
	await process_frame
	saves._apply_save_data_to_current_scene(saved)
	saves.load_finished.emit(true, "practice_runtime_test")
	world.simulate_now(PackedStringArray(["dad"]))
	await create_timer(0.4).timeout
	dad = locations.get_live_npc("dad") as SocialNpc
	player = yard.get_node("Player") as Player
	dummy = yard.get_node("PracticeDummy") as PracticeDummy
	dummy.swing_enabled = false
	_expect(is_instance_valid(dad), "saved coaching is restored on the next lesson")
	if not is_instance_valid(dad):
		_finish(yard, clock, clock_hold)
		return
	player.global_position = dad.global_position + Vector2(50, -4)
	await create_timer(0.2).timeout
	_expect(practice.get_total_hits() == 160 and practice.get_witnessed_hits() == 150, "save/reload retains separate lifetime and witnessed counts")
	_expect(practice.is_dad_watching(), "next day's ordinary scheduler resumes live witnessing")
	var xp_after_load: int = progression.get_global_xp()
	saves.load_finished.emit(true, "practice_repeat_load")
	_expect(progression.get_global_xp() == xp_after_load and practice.get_pending_milestone() == 0, "load notifications do not re-award ten-hit or claimed talk XP")
	# Owed later conversations remain ordered and auto-start at their witnessed milestones.
	for hit in range(50):
		dummy.player_struck.emit(1.0, MELEE_TAGS)
		if practice.get_total_hits() == 170:
			_expect(progression.get_global_xp() == xp_after_load + 17, "next day's 170-hit milestone continues at +17 XP after save/reload")
	_expect(practice.get_witnessed_hits() == 200 and practice.get_pending_milestone() == 200, "200 witnessed hits queues the 200-hit conversation")
	_expect(dialogue.is_dialogue_active() and String(dialogue.current_definition.dialogue_id) == "dad_practice_200", "200-hit milestone auto-starts dad_practice_200")
	dialogue.cancel_dialogue("test_retry_200")
	_expect(practice.get_pending_milestone() == 200 and practice.interact(player), "cancelled 200-hit dialogue remains manually retryable")
	_expect(String(dialogue.current_definition.dialogue_id) == "dad_practice_200", "retry opens dad_practice_200")
	_complete_dialogue(dialogue)
	for milestone in [300, 400, 500]:
		for hit in range(100):
			dummy.player_struck.emit(1.0, MELEE_TAGS)
		_expect(practice.get_pending_milestone() == milestone, "owed milestone order is %d" % milestone)
		_expect(dialogue.is_dialogue_active(), "%d-hit milestone auto-starts" % milestone)
		_expect(String(dialogue.current_definition.dialogue_id) == "dad_practice_%d" % milestone, "each threshold uses its own authored dialogue")
		_complete_dialogue(dialogue)
	for hit in range(100):
		dummy.player_struck.emit(1.0, MELEE_TAGS)
	_expect(practice.get_witnessed_hits() == 600, "witness counter continues after the authored first 500")
	_expect(practice.get_pending_milestone() == 0 and not practice.can_interact(player) and not dialogue.is_dialogue_active(), "exactly five authored milestone talks; no accidental 600-hit sixth talk")
	_expect(progression.get_global_xp() == 1941, "610 total hits pay 1+2+...+61 = 1891 XP plus five unchanged 10-XP talks")
	var claimed: Array = saves.get_value(practice.CLAIMED_MILESTONES_KEY, [])
	_expect(claimed == [100, 200, 300, 400, 500], "all five claimed milestones persist independently")
	_finish(yard, clock, clock_hold)


func _complete_dialogue(dialogue: Node) -> void:
	for line in range(24):
		if not dialogue.is_dialogue_active():
			return
		dialogue.advance()
	_expect(not dialogue.is_dialogue_active(), "milestone dialogue terminates")


func _finish(yard: Node, clock: Node, hold: int) -> void:
	clock.release_clock_hold(hold, self)
	if current_scene == yard:
		current_scene = null
	if is_instance_valid(yard):
		yard.free()
	await process_frame
	await process_frame
	if failures.is_empty():
		print("PASS: compact solo hits, Training session feedback, persistent cadence, daily witnessed milestones, ordered dialogs, cancellation, saves and once-only XP")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
