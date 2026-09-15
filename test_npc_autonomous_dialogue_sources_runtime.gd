extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	root.get_node("NpcWorldSimulation").set_process(false)
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(800.0, 20.0)
	collision.shape = shape
	collision.position.y = 10.0
	floor_body.add_child(collision)
	world.add_child(floor_body)
	var player := load("res://player/player.tscn").instantiate() as CharacterBody2D
	player.position = Vector2(0.0, -8.0)
	world.add_child(player)
	for frame in range(120):
		await physics_frame
		if player.is_on_floor():
			break
	_expect(player.is_on_floor(), "real player is grounded before opening dialogue")
	var controller := root.get_node("DialogueController")
	for npc_name in ["dad", "bob", "maid", "mom"]:
		var npc := _spawn_npc(world, npc_name)
		_test_seen_player_rule(npc, player, controller)
		npc.queue_free()
		await process_frame
	var legacy_npc := _spawn_npc(world, "dad")
	var legacy_machine := legacy_npc.npc_state_machine
	# Saved/renamed rules must work without inspecting hard-coded rule names.
	legacy_machine.value_state_rules = {"old_saved_greeting": {
		"value": "talk_need", "at_least": 50.0, "priority": 60,
		"requires_target": true, "state": "Talk", "target_groups": [&"player"],
	}}
	_test_seen_player_rule(legacy_npc, player, controller)
	_test_legacy_search_rule(legacy_npc, player, controller)
	legacy_npc.queue_free()
	await process_frame
	if _failures.is_empty():
		print("NPC_AUTONOMOUS_DIALOGUE_SOURCES_RUNTIME_OK (4 NPCs + legacy rules)")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _spawn_npc(world: Node2D, npc_name: String) -> SocialNpc:
	var npc := load("res://scenes/creatures/%s_npc.tscn" % npc_name).instantiate() as SocialNpc
	npc.use_npc_location_tracking = false
	npc.listen_to_event_bus = false
	npc.position = Vector2(24.0, 0.0)
	var machine := npc.get_node("NpcStateMachine") as NpcStateMachine
	machine.value_reactions_enabled = false
	machine.passive_needs_enabled = false
	world.add_child(npc)
	machine.set_physics_process(false)
	machine._commit_state_change(machine.get_state(&"Idle"), "dialogue_regression_setup", 10000)
	var talk := machine.get_state(&"Talk") as NpcStateTalk
	talk.talk_range = 100.0
	talk.talk_duration = 0.05
	talk.show_talk_limits = false
	return npc


func _test_seen_player_rule(npc: SocialNpc, player: Node2D, controller: Node) -> void:
	var machine := npc.npc_state_machine
	var talk := machine.get_state(&"Talk") as NpcStateTalk
	for value_name in ["hunger", "tired", "sleep_need", "knockout", "anger"]:
		machine.set_value(StringName(value_name), 0.0, null, false)
	# Below the search threshold: exercise the actual seen-target rule, which
	# previously inferred "player" from the recipient and ran a silent timer.
	machine.set_value(&"talk_need", 55.0, null, false)
	machine.value_reactions_enabled = true
	_expect(machine.evaluate_value_reactions(player, {}), "%s accepts seen-player Talk" % npc.name)
	machine.value_reactions_enabled = false
	_assert_visible_autonomous_talk(npc, controller)
	var before := machine.get_value(&"talk_need")
	talk.physics_process(1.0)
	_expect(not talk.talk_completed_successfully and machine.get_value(&"talk_need") == before,
		"%s cannot award Talk relief through an invisible timer" % npc.name)
	if bool(controller.call("is_dialogue_active")):
		_complete_dialogue(controller)
		_expect(talk.talk_completed_successfully, "%s completes Talk only after dialogue" % npc.name)
		_expect(is_equal_approx(machine.get_value(&"talk_need"), before - 40.0),
			"%s grants the normal one-time Talk relief" % npc.name)
	else:
		talk.cancel_talk_session("regression_cleanup")
	machine._physics_process(0.01)
	_expect(machine.interaction_overlay == null, "%s releases its Talk overlay" % npc.name)


func _test_legacy_search_rule(npc: SocialNpc, player: Node2D, controller: Node) -> void:
	var machine := npc.npc_state_machine
	machine.value_state_rules = {"old_saved_search": {
		"value": "talk_need", "at_least": 70.0, "priority": 60,
		"requires_idle": true, "state": "LookForTalkTarget", "target_groups": [&"player"],
	}}
	machine.set_value(&"talk_need", 80.0, null, false)
	machine.value_reactions_enabled = true
	_expect(machine.evaluate_value_reactions(player, {}), "legacy search rule starts")
	machine.value_reactions_enabled = false
	machine._physics_process(0.01)
	_assert_visible_autonomous_talk(npc, controller)
	controller.call("cancel_dialogue", "regression_cancel")
	machine._physics_process(0.01)
	_expect(machine.get_value(&"talk_need") == 80.0, "cancelled search dialogue grants no relief")
	_expect(machine.interaction_overlay == null, "cancelled search dialogue cleans up Talk")


func _assert_visible_autonomous_talk(npc: SocialNpc, controller: Node) -> void:
	var machine := npc.npc_state_machine
	var talk := machine.get_state(&"Talk") as NpcStateTalk
	_expect(machine.get_active_interaction_source() == &"social_ai",
		"%s NPC-initiated Talk remains social_ai even with a Player recipient" % npc.name)
	_expect(bool(controller.call("is_dialogue_active")), "%s opens dialogue" % npc.name)
	_expect(talk.is_waiting_for_external_completion(), "%s waits for visible dialogue completion" % npc.name)
	if not bool(controller.call("is_dialogue_active")):
		return
	var report: Dictionary = controller.call("dump_active_dialogue")
	_expect(StringName(report.get("session_mode", &"")) == &"autonomous_talk", "correct dialogue owner")
	var ui := controller.get_node("ModalDialogueUI") as ModalDialogueUI
	_expect(ui.visible and ui.input_enabled, "dialogue UI is visible and interactive")
	var node := controller.get("current_node") as DialogueNode
	_expect(node != null and not node.speaker_text.strip_edges().is_empty(), "dialogue has non-empty text")


func _complete_dialogue(controller: Node) -> void:
	for step in range(20):
		if not bool(controller.call("is_dialogue_active")):
			return
		var node := controller.get("current_node") as DialogueNode
		if not node.choices.is_empty():
			controller.call("choose", node.choices[0].choice_id)
		else:
			controller.call("advance")
	_expect(false, "dialogue reaches its ending")
	controller.call("cancel_dialogue", "regression_loop_guard")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
