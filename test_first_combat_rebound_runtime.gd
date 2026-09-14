extends SceneTree

## Focused physical spacing integration: the saved first lesson must distinguish
## a clean retreat from getting knocked over and then simply walking away.
const PLAYER := preload("res://player/player.tscn")
const DUMMY := preload("res://scenes/instances/practice_dummy.tscn")
const LESSON := preload("res://scenes/instances/first_combat_tutorial.tscn")

var failures: Array[String] = []
var fixture: Node2D
var player: Player
var dummy: PracticeDummy
var lesson: Node2D
var saves: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func(): quit(2))
	saves = root.get_node("SaveSystem")
	saves.global_values.clear()
	saves.set_value(&"first_combat_tutorial_phase", &"make_space")
	saves.set_value(&"first_combat_tutorial_hits", 3)
	saves.set_value(&"first_combat_tutorial_spacing_retry", false)
	saves.set_value(&"dummy_practice_total_hits", 250)
	saves.set_value(&"dummy_practice_dad_witnessed_hits", 200)
	var progression := root.get_node("ProgressionSystem")
	progression.reset_progression(true)
	progression.add_global_xp(7, &"rebound_fixture")
	var clock := root.get_node("WorldTime")
	clock.set_time(0, 7.0 + 40.0 / 60.0 + 0.00000001)
	fixture = Node2D.new()
	fixture.name = "FirstCombatReboundFixture"
	root.add_child(fixture)
	current_scene = fixture
	_make_floor()
	player = PLAYER.instantiate() as Player
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	dummy = DUMMY.instantiate() as PracticeDummy
	dummy.name = "PracticeDummy"
	fixture.add_child(dummy)
	dummy.set_process(false)
	dummy.set_physics_process(false)
	lesson = LESSON.instantiate() as Node2D
	lesson.dummy_path = NodePath("../PracticeDummy")
	fixture.add_child(lesson)
	lesson.set_process(false)
	await process_frame
	lesson._restore()
	_expect(not clock.is_clock_advancing(), "saved spacing lesson owns the 7:40 clock hold")

	# A clean retreat is not complete while the target is still physically moving.
	await _place_grounded(-48.0)
	_strike(1.0, [&"melee"])
	await _place_grounded(-200.0)
	_tick_lesson()
	_expect(lesson._phase() == lesson.SPACE, "grounded safe distance cannot skip an active rebound")
	dummy._physics_process(4.0)
	_tick_lesson()
	_expect(lesson._phase() == lesson.REPORT, "remaining outside reach through the whole rebound completes spacing")

	# Re-enter only the spacing fixture, then let the actual moving dummy catch
	# the real standing player. Do not simulate the signal or toggle Downed here.
	saves.set_value(lesson.SAVE_KEY, lesson.SPACE)
	saves.set_value(lesson.RETRY_KEY, false)
	dummy.reset_dummy()
	await _place_grounded(-48.0)
	_strike(1.0, [&"melee"])
	dummy._physics_process(1.10)
	_expect(player.is_downed, "real rebound collision knocks down the first-lesson player")
	_expect(bool(saves.get_value(lesson.RETRY_KEY, false)), "being caught records a saved spacing retry")
	_expect(lesson.presentation.objective_label.text.contains("caught"), "banner explains the caught rebound and retry")
	var ko_bar: Control = root.get_node("PlayerHud").knockout_bar
	_expect(not lesson.presentation.objective_panel.get_global_rect().intersects(ko_bar.get_global_rect()), "retry banner leaves the original PC knockdown meter readable")
	var counted_hits := dummy.get_player_practice_hits_total()
	dummy._physics_process(4.0)
	await _place_grounded(-200.0)
	# Isolate the Downed gate from the saved retry gate.
	saves.set_value(lesson.RETRY_KEY, false)
	_tick_lesson()
	_expect(lesson._phase() == lesson.SPACE, "knockdown outside reach cannot satisfy clean spacing")
	saves.set_value(lesson.RETRY_KEY, true)
	player.update_knockout(100.0)
	_tick_lesson()
	_expect(lesson._phase() == lesson.SPACE, "recovering and walking away does not erase the failed rebound")
	_expect(dummy.get_player_practice_hits_total() == counted_hits and int(saves.get_value(lesson.HITS_KEY, 0)) == 3, "a caught attempt keeps legitimate hits and completed three-hit instruction")

	# Use the same value encoders as save slots; no real user slot is written.
	var saved_values: Dictionary = bytes_to_var(var_to_bytes(saves._encode_value(saves.global_values)))
	saves.global_values = saves._decode_value(saved_values)
	saves.load_finished.emit(true, "first_combat_rebound_fixture")
	_tick_lesson()
	_expect(bool(saves.get_value(lesson.RETRY_KEY, false)) and lesson._phase() == lesson.SPACE, "saved retry survives load even though transient recoil is cleared")
	_expect(not clock.is_clock_advancing(), "load restores the unfinished lesson's clock ownership")
	_expect(int(saves.get_value(&"dummy_practice_total_hits", 0)) == 250 and int(saves.get_value(&"dummy_practice_dad_witnessed_hits", 0)) == 200, "retry/save handling preserves lifetime and witnessed practice totals")
	_expect(progression.get_global_xp() == 7, "a failed rebound never removes earned XP")

	# Invalid contacts do not clear the saved obligation; only a new damaging
	# melee hit followed by another safe rebound can finish this instruction.
	dummy.reset_dummy()
	await _place_grounded(-48.0)
	_strike(0.0, [&"melee"])
	_strike(1.0, [&"spell"])
	_expect(bool(saves.get_value(lesson.RETRY_KEY, false)), "zero-damage and non-melee contacts cannot clear a spacing retry")
	var flow := root.get_node("GameplayFlow")
	var lock: int = flow.acquire_world_progression_lock(self, &"rebound_retry_fixture")
	_strike(1.0, [&"melee"])
	flow.release_world_progression_lock(lock, self)
	_expect(bool(saves.get_value(lesson.RETRY_KEY, false)), "modal-locked contact cannot clear a spacing retry")
	dummy.reset_dummy()
	_strike(1.0, [&"melee"])
	_expect(not bool(saves.get_value(lesson.RETRY_KEY, true)) and dummy.is_swinging(), "fresh damaging melee contact starts the clean retry attempt")
	_expect(int(saves.get_value(lesson.HITS_KEY, 0)) == 3, "retry does not reset or inflate the original hit requirement")
	await _place_grounded(-200.0)
	_tick_lesson()
	_expect(lesson._phase() == lesson.SPACE, "fresh retry still waits for its own rebound to settle")
	dummy._physics_process(4.0)
	player.dead = true
	_tick_lesson()
	_expect(lesson._phase() == lesson.SPACE, "a defeated player cannot complete spacing at a safe position")
	player.dead = false
	player.global_position = Vector2(-200, -200)
	player.velocity = Vector2.ZERO
	player.move_and_slide()
	_tick_lesson()
	_expect(lesson._phase() == lesson.SPACE, "airborne distance alone still cannot complete the first spacing lesson")
	await _place_grounded(-200.0)
	_tick_lesson()
	_expect(not player.is_downed and lesson._phase() == lesson.REPORT, "a fresh hit and clean grounded retreat finally unlock Dad's conclusion")
	_expect(progression.get_global_xp() == 7, "spacing success itself does not duplicate Dad's completion reward")
	fixture.queue_free()
	await process_frame
	await process_frame
	_expect(clock.is_clock_advancing(), "removing the unfinished lesson releases its owned clock hold")
	if failures.is_empty():
		print("FIRST_COMBAT_REBOUND_RUNTIME_OK")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _make_floor() -> void:
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	floor_body.position = Vector2(0, 10)
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(2000, 20)
	collision.shape = shape
	floor_body.add_child(collision)
	fixture.add_child(floor_body)


func _place_grounded(x: float) -> void:
	player.global_position = Vector2(x, -2)
	player.velocity = Vector2.ZERO
	await physics_frame
	await process_frame
	# move_and_slide uses the engine frame delta, which can be very short in an
	# uncapped headless fixture. Allow real contact to settle over bounded frames.
	for _step in range(16):
		player.velocity = Vector2(0, 240)
		player.move_and_slide()
		if player.is_on_floor():
			break
		await physics_frame
		await process_frame
	player.velocity = Vector2.ZERO
	_expect(player.is_on_floor(), "fixture resolves the real player's grounded contact")
	await physics_frame
	await process_frame


func _strike(damage: float, tags: Array[StringName]) -> void:
	dummy.set_last_damage_tags(tags)
	dummy.take_damage(damage, player.global_position, player)


func _tick_lesson() -> void:
	lesson._refresh_elapsed = 1.0
	lesson._process(0.2)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
