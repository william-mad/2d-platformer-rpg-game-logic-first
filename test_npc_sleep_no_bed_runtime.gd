extends SceneTree

const BOB_SCENE = preload("res://scenes/creatures/bob_npc.tscn")

var _failures: Array[String] = []
var _guard_frame: int = -1
var _transitions_this_frame: int = 0
var _loop_detected: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Keep the real NPC/need rules, but isolate them from offscreen schedules.
	root.get_node("NpcWorldSimulation").set_process(false)
	var clock := root.get_node("WorldTime")
	clock.set_time(0, 22.15)
	clock.auto_advance = false
	await _test_no_bed_and_direct_sleep_failure()
	await _test_configured_bed()
	await _test_bed_eligibility_and_assigned_target()
	await _test_collapse_without_bed()
	_expect(not _loop_detected, "no NPC repeats state changes within one frame")
	if _failures.is_empty():
		print("NPC nighttime sleep regression passed (4 cases).")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _make_bob() -> SocialNpc:
	var bob := BOB_SCENE.instantiate() as SocialNpc
	var machine := bob.get_node("NpcStateMachine") as NpcStateMachine
	machine.passive_needs_enabled = false
	machine.auto_move_and_slide = false
	# A regression must fail instead of hanging the entire test process. Godot
	# drains deferred calls in the same frame, so catch the original retry loop.
	machine.state_changed.connect(func(_next: StringName, _previous: StringName):
		var frame := Engine.get_process_frames()
		if frame != _guard_frame:
			_guard_frame = frame
			_transitions_this_frame = 0
		_transitions_this_frame += 1
		if _transitions_this_frame >= 24:
			_loop_detected = true
			machine.value_reactions_enabled = false
			machine.active = false
	)
	root.add_child(bob)
	return bob


func _test_no_bed_and_direct_sleep_failure() -> void:
	var bob := _make_bob()
	var machine := bob.get_node("NpcStateMachine") as NpcStateMachine
	var sleep := machine.get_state(&"Sleep") as NpcStateSleep
	_expect(not bool(machine.value_state_rules["sleep_bed"].get("requires_need_spot", false)),
		"fixture reproduces the legacy sleep rule with no explicit bed gate")
	machine.set_value(&"hp", 50.0, null, false)
	machine.set_value(&"tired", 40.0, null, false)
	machine.set_value(&"sleep_need", 82.0, null, true)
	var clock := root.get_node("WorldTime")
	var before: float = clock.get_total_hours()
	clock.auto_advance = true
	await create_timer(0.15).timeout
	_expect(clock.get_total_hours() > before, "clock/frames keep advancing without a bed")
	_expect(not sleep.has_available_sleep_target(), "missing bed is detected before need selection")
	_expect(machine.current_state.name == &"Idle", "unfulfillable sleep need does not enter Sleep")
	_expect(machine.get_value(&"sleep_need") == 82.0, "missing bed does not satisfy sleep need")
	if not _loop_detected:
		# Direct/scripted requests bypass the need-rule preflight. Their failure
		# must return on a physics step, not enqueue an endless deferred retry.
		machine.request_state(&"Sleep", null, "regression_missing_bed", 20)
		_expect(machine.active_action != null and machine.active_action.reason == "missing_sleep_spot",
			"direct sleep reports an unavailable bed instead of completing successfully")
		await create_timer(0.1).timeout
		_expect(machine.current_state.name == &"Idle", "direct missing-bed sleep safely returns to Idle")
		_expect(machine.get_value(&"hp") == 50.0 and machine.get_value(&"tired") == 40.0,
			"failed sleep does not grant healing or clear fatigue")
		var fallback := NpcState.new()
		fallback.name = "TestOtherNeed"
		machine.add_child(fallback)
		machine.initialize_states()
		machine.value_state_rules["test_other_need"] = {
			"value": "sleep_need", "at_least": 1.0,
			"state": "TestOtherNeed", "priority": 1, "requires_idle": true,
		}
		# Query selection directly: the deliberate failed action above may still
		# have a short behavioral commitment, independent of need eligibility.
		var selected: Dictionary = machine._find_best_matching_rule({})
		_expect(String(selected.get("state", "")) == "TestOtherNeed",
			"impossible Sleep does not starve lower-priority needs")
	bob.queue_free()
	await process_frame


func _test_configured_bed() -> void:
	var bob := _make_bob()
	var machine := bob.get_node("NpcStateMachine") as NpcStateMachine
	var sleep := machine.get_state(&"Sleep") as NpcStateSleep
	var bed := Marker2D.new()
	bed.name = "AuthoredBed"
	bob.add_child(bed)
	sleep.sleep_target_path = NodePath("AuthoredBed")
	sleep.sleep_duration = 60.0
	sleep.sleep_progress_tick_seconds = 0.0
	_expect(sleep.has_available_sleep_target(), "authored NodePath beds remain eligible without a spot group")
	_expect(machine.get_sleep_target() == null, "preflight does not assign targets or claim reservations")
	machine.set_value(&"sleep_need", 82.0, null, true)
	await create_timer(0.1).timeout
	_expect(machine.current_state == sleep and sleep.active_sleep_target == bed,
		"available configured bed starts normal Sleep")
	_expect(machine.get_value(&"sleep_need") < 82.0, "normal sleep still restores sleep need")
	bob.queue_free()
	await process_frame


func _test_bed_eligibility_and_assigned_target() -> void:
	var bob := _make_bob()
	var machine := bob.get_node("NpcStateMachine") as NpcStateMachine
	var sleep := machine.get_state(&"Sleep") as NpcStateSleep
	var bed := NpcNeedSpot.new()
	bed.spot_id = &"night_regression_bed"
	bed.value_name = &"sleep_need"
	bed.request_state_name = &"Sleep"
	bed.auto_request_when_idle = false
	bed.show_owner_debug_label = false
	bed.owner_ids = [&"somebody_else"]
	root.add_child(bed)
	_expect(not sleep.has_available_sleep_target(), "another NPC's bed is unavailable")
	bed.owner_ids = [&"bob"]
	bed.active_time_windows = [{"start_hour": 8.0, "end_hour": 10.0}]
	_expect(not sleep.has_available_sleep_target(), "closed bed window is unavailable")
	bed.active_time_windows = [{"start_hour": 22.0, "end_hour": 6.0}]
	_expect(sleep.has_available_sleep_target(), "matching open overnight bed is available")
	var assigned := Marker2D.new()
	bob.add_child(assigned)
	machine.set_value(&"sleep_need", 82.0, null, false)
	_expect(machine.assign_sleep_target(assigned), "explicitly assigned bed remains supported")
	_expect(sleep.active_sleep_target == assigned, "assigned bed takes priority over nearby grouped beds")
	await create_timer(0.05).timeout
	_expect(machine.current_state == sleep, "assigned bed does not enter a retry loop")
	_expect(machine.assign_sleep_target(bed, 40), "grouped bed can still be assigned directly")
	var simulation := root.get_node("NpcWorldSimulation")
	_expect(sleep.active_sleep_target == bed, "assigned grouped bed is used for Sleep")
	_expect(int(simulation.spot_claim_counts.get(bed.spot_id, 0)) == 1,
		"resolving an already-assigned bed preserves its reservation")
	_expect(sleep.has_available_sleep_target(), "preflight sees the already-assigned bed")
	_expect(int(simulation.spot_claim_counts.get(bed.spot_id, 0)) == 1,
		"read-only preflight does not alter the existing reservation")
	bob.queue_free()
	bed.queue_free()
	await process_frame


func _test_collapse_without_bed() -> void:
	var bob := _make_bob()
	var machine := bob.get_node("NpcStateMachine") as NpcStateMachine
	machine.set_value(&"sleep_need", 100.0, null, true)
	await create_timer(0.05).timeout
	_expect(machine.current_state is NpcStateCollapse, "exhaustion still forces Collapse without a bed")
	_expect(machine.get_value(&"sleep_need") < 100.0, "collapse still provides in-place recovery")
	bob.queue_free()
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
