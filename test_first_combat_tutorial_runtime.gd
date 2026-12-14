extends SceneTree

## End-to-end lesson coverage using the real yard, scheduler, dialogue, player
## attack state, dummy damage observation, save codecs and progression system.
const YARD := "res://scenes/testscenes/realtest1.tscn"
const TRAINING := preload("res://data/npc_spots/dad_training.tres")
var failures: Array[String] = []
var capture := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(60.0).timeout.connect(func(): quit(2))
	capture = OS.get_cmdline_user_args().has("--pc-capture")
	if capture:
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var saves := root.get_node("SaveSystem")
	var clock := root.get_node("WorldTime")
	var flow := root.get_node("GameplayFlow")
	var locations := root.get_node("NpcLocations")
	var world := root.get_node("NpcWorldSimulation")
	var progression := root.get_node("ProgressionSystem")
	var dialogue := root.get_node("DialogueController")
	saves.global_values.clear()
	progression.reset_progression(true)
	progression.add_global_xp(7, &"test_existing_xp")
	saves.set_value(&"first_combat_tutorial_phase", &"talk_to_dad")
	saves.set_value(&"first_combat_tutorial_hits", 0)
	clock.set_time(0, 7.0 + 40.0 / 60.0 + 0.00000001)
	var yard: Node = load(YARD).instantiate()
	root.add_child(yard)
	current_scene = yard
	var lesson := yard.get_node("FirstCombatTutorial")
	_expect(not clock.is_clock_advancing(), "lesson acquires its hold during scene readiness")
	locations.apply_simulated_record("dad", {
		"npc_id": "dad", "node_name": "DadNpc",
		"npc_scene_path": "res://scenes/creatures/dad_npc.tscn",
		"scene_path": TRAINING.scene_path, "home_scene_path": "res://scenes/testscenes/realhometest.tscn",
		"last_position": TRAINING.position, "home_position": Vector2(357, 376),
		"spawn_random": false, "last_simulated_total_hours": clock.get_total_hours(),
	})
	world.simulate_now(PackedStringArray(["dad"]))
	await create_timer(0.3).timeout
	var dad: Node2D = locations.get_live_npc("dad")
	_expect(is_instance_valid(dad), "ordinary location tracker spawns Dad at the daily training spot")
	if not is_instance_valid(dad):
		_finish(yard)
		return
	var player: Player = yard.get_node("Player")
	var dummy: PracticeDummy = yard.get_node("PracticeDummy")
	player.global_position = dad.global_position + Vector2(50, -4)
	await create_timer(0.25).timeout
	_expect(lesson.is_active() and lesson.can_interact(player), "Dad can be approached normally at 7:40")
	_expect(lesson.presentation.objective_panel.visible, "talk-to-Dad objective is visible")
	_expect(lesson.presentation.highlight.get_highlight_rect().has_area(), "Dad receives a world highlight")
	_expect(not yard.get_node("RealHomeDoor")._has_player_story_lock(), "returning home remains available during the lesson")
	var dad_outline: Rect2 = lesson.presentation.highlight.get_highlight_rect()
	_expect(dad_outline.has_area() and dad_outline.size.x < 140.0, "Dad cue excludes the NPC's large debug sight polygons")
	await _capture("pc-combat-talk")
	_strike(dummy, player, 1.0, [&"melee"])
	_expect(int(saves.get_value(lesson.HITS_KEY, 0)) == 0, "pre-lesson contact does not skip instruction")
	_expect(lesson.interact(player), "player starts Dad's fight dialogue")
	_expect(not lesson.presentation.visible, "dialogue hides tutorial overlays")
	dialogue.cancel_dialogue("test_retry")
	_expect(lesson._phase() == lesson.TALK and lesson.can_interact(player), "cancelled lesson remains retryable")
	_expect(lesson.interact(player), "player can restart cancelled instruction")
	_finish_dialogue(dialogue)
	_expect(lesson._phase() == lesson.HITS, "completed instruction enables practice contacts")
	await _capture("pc-combat-hits")
	_strike(dummy, dad, 1.0, [&"melee"])
	_strike(dummy, player, 0.0, [&"melee"])
	_strike(dummy, player, 1.0, [&"spell"])
	_expect(int(saves.get_value(lesson.HITS_KEY, 0)) == 0, "NPC hits, zero damage and non-melee damage do not count")
	var lock: int = flow.acquire_world_progression_lock(self, &"test_modal")
	_strike(dummy, player, 1.0, [&"melee"])
	flow.release_world_progression_lock(lock, self)
	_expect(int(saves.get_value(lesson.HITS_KEY, 0)) == 0, "modal-locked contact cannot progress practice")
	# At least one hit goes through the real melee state and collision query,
	# ensuring the dummy receives the actual player's source/tags, not just signals.
	player.global_position = dummy.global_position + Vector2(-38, 0)
	player.velocity = Vector2.ZERO
	player.apply_facing_left(false)
	player.set_physics_process(false)
	player.set_process(false)
	await physics_frame
	await process_frame
	var attack := player.get_node("States/Attack1") as PlayerComboAttackState
	player.change_state(attack)
	attack.process(0.10)
	await create_timer(0.12, true, false, true).timeout
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.set_physics_process(true)
	player.set_process(true)
	_expect(int(saves.get_value(lesson.HITS_KEY, 0)) == 1, "real player punch collision counts one practice contact")
	# Round-trip the same encoders/restorers used by saves; never write user slots.
	var saved: Dictionary = bytes_to_var(var_to_bytes(saves._build_save_data()))
	root.remove_child(yard)
	_expect(not saves.load_finished.is_connected(lesson._on_load_finished), "removed tutorial disconnects load callbacks")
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
	lesson = yard.get_node("FirstCombatTutorial")
	player = yard.get_node("Player")
	dummy = yard.get_node("PracticeDummy")
	await process_frame
	saves._apply_save_data_to_current_scene(saved)
	saves.load_finished.emit(true, "combat_runtime_test")
	world.simulate_now(PackedStringArray(["dad"]))
	await create_timer(0.2).timeout
	_expect(lesson._phase() == lesson.HITS and int(saves.get_value(lesson.HITS_KEY, 0)) == 1, "save/reload restores both practice phase and confirmed hits")
	_expect(not clock.is_clock_advancing(), "saved unfinished practice restores the clock hold")
	player.global_position = dummy.global_position + Vector2(-38, 0)
	await physics_frame
	_strike(dummy, player, 1.0, [&"melee"])
	_strike(dummy, player, 1.0, [&"melee"])
	_expect(lesson._phase() == lesson.SPACE, "three damaging contacts advance to spacing")
	_strike(dummy, player, 1.0, [&"melee"])
	_expect(int(saves.get_value(lesson.HITS_KEY, 0)) == 3, "extra hits cannot farm progress after the practice stage")
	# Store/restore the spacing phase too: loading must not replay the lesson.
	var space_values: Dictionary = bytes_to_var(var_to_bytes(saves._encode_value(saves.global_values)))
	saves.global_values = saves._decode_value(space_values)
	saves.load_finished.emit(true, "spacing_runtime_test")
	await create_timer(0.2).timeout
	_expect(lesson._phase() == lesson.SPACE, "spacing survives load notification while still in melee range")
	player.global_position = dummy.global_position + Vector2(-lesson.retreat_distance - 20.0, -200)
	player.velocity = Vector2.ZERO
	# Teleporting a fixture does not itself refresh CharacterBody floor contact.
	# Resolve it before the controller runs, just as normal movement does.
	player.move_and_slide()
	lesson._refresh_elapsed = 1.0
	lesson._process(0.2)
	_expect(lesson._phase() == lesson.SPACE, "airborne distance alone does not satisfy grounded retreat")
	player.global_position = dummy.global_position + Vector2(-lesson.retreat_distance - 20.0, -2)
	player.velocity = Vector2.ZERO
	for tick in range(40):
		if lesson._phase() == lesson.REPORT:
			break
		await create_timer(0.025).timeout
	_expect(lesson._phase() == lesson.REPORT, "grounded retreat outside reach completes the spacing demonstration")
	dad = locations.get_live_npc("dad")
	_expect(is_instance_valid(dad), "Dad is still waiting after saved practice")
	if not is_instance_valid(dad):
		_finish(yard)
		return
	player.global_position = dad.global_position + Vector2(50, -2)
	await create_timer(0.2).timeout
	_expect(dialogue.is_dialogue_active() or lesson.interact(player), "player returns to Dad for the conclusion")
	dialogue.cancel_dialogue("test_reward_retry")
	_expect(lesson._phase() == lesson.REPORT and progression.get_global_xp() == 7, "cancelled conclusion does not award XP")
	_expect(lesson.interact(player), "conclusion can be retried")
	_finish_dialogue(dialogue)
	var level_two_xp: int = progression.get_xp_required_for_level(2)
	_expect(lesson._phase() == lesson.COMPLETE and progression.get_global_level() == 2, "finished lesson advances the player to level 2")
	_expect(progression.get_global_xp() == level_two_xp, "reward tops existing XP up to the exact level-2 threshold")
	_expect(clock.is_clock_advancing(), "completing the lesson releases only its clock hold")
	_expect(lesson.presentation.reward_panel.visible and lesson.presentation.reward_label.text.contains("Level 2"), "reward visibly announces level 2")
	await _capture("pc-combat-reward")
	lesson._complete_lesson()
	_strike(dummy, player, 1.0, [&"melee"])
	saves.load_finished.emit(true, "completed_runtime_test")
	await process_frame
	_expect(not lesson.is_active() and progression.get_global_xp() == level_two_xp, "completion, repeated hits and reload cannot duplicate XP")
	_expect(not lesson.presentation.reward_panel.visible, "loading clears transient reward presentation")
	# An advanced save may reach this optional lesson without losing earned XP.
	progression.add_global_xp(1000, &"advanced_fixture")
	var advanced_xp: int = progression.get_global_xp()
	var advanced_level: int = progression.get_global_level()
	saves.set_value(lesson.SAVE_KEY, lesson.REPORT)
	lesson._restore()
	lesson._complete_lesson()
	_expect(progression.get_global_xp() == advanced_xp and progression.get_global_level() == advanced_level, "already advanced players are never reset or given repeat catch-up XP")
	_finish(yard)


func _strike(dummy: PracticeDummy, source: Node2D, damage: float, tags: Array[StringName]) -> void:
	dummy.set_last_damage_tags(tags)
	dummy.take_damage(damage, source.global_position, source)


func _finish_dialogue(dialogue: Node) -> void:
	for line in range(30):
		if not dialogue.is_dialogue_active():
			return
		dialogue.advance()
	_expect(not dialogue.is_dialogue_active(), "authored combat dialogue has a finite conclusion")


func _capture(name: String) -> void:
	if not capture:
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png("res://.godot/%s.png" % name)
	_expect(error == OK, "saved visual capture: %s" % name)


func _finish(yard: Node) -> void:
	if current_scene == yard:
		current_scene = null
	if is_instance_valid(yard):
		yard.free()
	await process_frame
	await process_frame
	if failures.is_empty():
		print("PASS: first combat lesson, real melee contact, saves, spacing and one-time level 2")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
