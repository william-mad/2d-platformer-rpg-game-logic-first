extends SceneTree

const TEST_NPC_ID := "test_dad_cross_scene"
const ORIGIN_SCENE_PATH := "res://cross_scene_origin_test.tscn"
const DEST_SCENE_PATH := "res://scenes/testscenes/realhometest.tscn"


class TestNpc:
	extends CharacterBody2D

	var npc_id_value: String = TEST_NPC_ID
	var display_name_value: String = "Dad"
	var home_position := Vector2.ZERO
	var social_events: Array[Dictionary] = []

	func get_npc_location_id() -> StringName:
		return StringName(npc_id_value)

	func get_display_name() -> String:
		return display_name_value

	func set_npc_location_position(spawn_position: Vector2) -> void:
		global_position = spawn_position
		home_position = spawn_position

	func apply_social_event(
		delta: Dictionary,
		player: Node = null,
		allow_feedback: bool = false
	) -> void:
		social_events.append({
			"delta": delta.duplicate(true),
			"player": player,
			"allow_feedback": allow_feedback,
		})


class TestPlayer:
	extends CharacterBody2D

	var begin_count: int = 0
	var end_count: int = 0
	var control_claim_reject_reason: String = ""

	func get_display_name() -> String:
		return "Hero"

	func begin_spot_action(_owner: Node, _action: StringName) -> void:
		begin_count += 1

	func end_spot_action(_owner: Node, _action: StringName, _completed: bool) -> void:
		end_count += 1

	func begin_movement_lock(_owner: Node, _action: StringName) -> void:
		begin_count += 1

	func end_movement_lock(_owner: Node, _action: StringName, _completed: bool) -> void:
		end_count += 1

	func can_accept_player_control_claim(control_mode: StringName) -> Dictionary:
		if control_mode != &"ui_only":
			return {"accepted": false, "reason": "unknown_control_mode"}
		if not control_claim_reject_reason.is_empty():
			return {"accepted": false, "reason": control_claim_reject_reason}
		return {"accepted": true, "reason": ""}


class TestRemoteInvitation:
	extends CrossSceneRemoteInvitation

	var travel_called: bool = false
	var transfer_committed_before_travel: bool = false

	func _move_player_to_destination_scene(_player: Node2D) -> bool:
		travel_called = true
		var locations := get_node_or_null("/root/NpcLocations")
		if locations != null:
			var record: Dictionary = locations.call("get_record_snapshot", active_npc_id)
			var activity = record.get("activity", {})
			transfer_committed_before_travel = (
				activity is Dictionary
				and String(activity.get("interaction_phase", "")) == "handoff"
				and String(record.get("scene_path", "")) == destination_scene_path
			)
		return true


class TestSparringSpot:
	extends CrossSceneInteractionSpot

	var prepared_count: int = 0
	var begun_count: int = 0
	var process_ticks: int = 0
	var finished_count: int = 0
	var cancelled_count: int = 0
	var finalized_result: Dictionary = {}

	func _prepare_destination_interaction(
		_npc: Node2D,
		_player: Node2D,
		_expected_session_id: String
	) -> Dictionary:
		prepared_count += 1
		return {"accepted": true}

	func _begin_destination_interaction(
		npc: Node2D,
		player: Node2D,
		expected_session_id: String
	) -> Dictionary:
		begun_count += 1
		return super._begin_destination_interaction(npc, player, expected_session_id)

	func _process_destination_interaction(_delta: float) -> void:
		process_ticks += 1

	func _finish_destination_interaction(_reason: StringName) -> Dictionary:
		finished_count += 1
		return {"rounds": process_ticks}

	func _finalize_destination_result(
		npc: Node2D,
		player: Node2D,
		destination_result: Dictionary
	) -> void:
		super._finalize_destination_result(npc, player, destination_result)
		finalized_result = last_interaction_result.duplicate(true)

	func _cancel_destination_interaction(_reason: StringName) -> void:
		cancelled_count += 1


var _failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var locations := root.get_node_or_null("NpcLocations")
	var simulator := root.get_node_or_null("NpcWorldSimulation")
	var gameplay_flow := root.get_node_or_null("GameplayFlow")
	var dialogue_controller := root.get_node_or_null("DialogueController")
	if locations == null or simulator == null or gameplay_flow == null or dialogue_controller == null:
		push_error("Cross-scene interaction test requires core autoloads.")
		quit(1)
		return

	var original_records: Dictionary = locations.npc_records.duplicate(true)
	var original_live_npcs: Dictionary = locations.live_npcs.duplicate()
	var original_active_scene_path: String = locations.active_scene_path
	var original_reservations: Dictionary = simulator.spot_reservations.duplicate(true)
	var original_live_spots: Dictionary = simulator.live_spots.duplicate()
	var original_definitions: Dictionary = simulator.spot_definitions.duplicate()
	var original_runtime_states: Dictionary = simulator.spot_runtime_states.duplicate(true)
	var original_scene := current_scene
	var simulator_was_processing := simulator.is_processing()
	simulator.set_process(false)

	var test_scene := Node2D.new()
	test_scene.name = "CrossSceneInteractionTest"
	test_scene.scene_file_path = ORIGIN_SCENE_PATH
	root.add_child(test_scene)
	current_scene = test_scene
	locations.active_scene_path = ORIGIN_SCENE_PATH

	_test_config_zero_scrape_and_debug_scope(test_scene, simulator)
	_test_custom_interaction_lifecycle(test_scene, locations, simulator, dialogue_controller)
	_test_cross_scene_dialogue_spot_e2e(test_scene, locations, simulator, gameplay_flow, dialogue_controller)
	_test_decline_and_cancel_paths(test_scene, locations, simulator, dialogue_controller)

	if dialogue_controller.has_method("is_dialogue_active") and bool(dialogue_controller.call("is_dialogue_active")):
		dialogue_controller.call("cancel_dialogue", "test_cleanup")
	locations.npc_records = original_records
	locations.live_npcs = original_live_npcs
	locations.active_scene_path = original_active_scene_path
	simulator.spot_definitions = original_definitions
	simulator.spot_reservations = original_reservations
	simulator.live_spots = original_live_spots
	simulator.spot_runtime_states = original_runtime_states
	simulator.call("_sync_spot_claim_count_cache")
	simulator.set_process(simulator_was_processing)
	current_scene = original_scene
	test_scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("Cross-scene interaction runtime tests passed.")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	quit(1)


func _test_config_zero_scrape_and_debug_scope(test_scene: Node2D, simulator: Node) -> void:
	var invite_dialogue := _make_two_choice_dialogue(&"dad_sparring_invite", &"npc", &"spar_yes", "Spar", "Later", "Ready to spar in the yard?")
	var config := CrossSceneInvitationConfig.new()
	config.enabled = true
	config.prompt_title = "Spar with Dad in the yard?"
	config.prompt_options = PackedStringArray(["Let's spar", "Later"])
	config.invitation_dialogue_definition = invite_dialogue
	config.invitation_accept_choice_id = &"spar_yes"
	config.invitation_portrait_expression = &"determined"
	config.prompt_timeout_seconds = 14.0
	config.mark_spot_unavailable_after_attempt = true
	config.use_npc_arrival_position = true
	config.npc_arrival_position = Vector2(120.0, 240.0)
	config.player_arrival_spawn_id = &"dad_yard_spar"

	var definition := _make_invite_definition(&"dad_sparring_invite", &"dad", DEST_SCENE_PATH, Vector2(64.0, 128.0))
	definition.invitation_config = config

	var remote := CrossSceneRemoteInvitation.new()
	remote.name = "ZeroScrapeRemoteProbe"
	test_scene.add_child(remote)
	remote.configure(definition, {})
	_expect(
		remote._scene_spot_config_load_count == 0,
		"CrossSceneRemoteInvitation skips .tscn scraping when invitation_config is present"
	)
	_expect(
		remote.prompt_title == "Spar with Dad in the yard?"
		and remote.invitation_dialogue_definition == invite_dialogue
		and remote.invitation_accept_choice_id == &"spar_yes"
		and remote.invitation_portrait_expression == &"determined"
		and is_equal_approx(remote.prompt_timeout_seconds, 14.0)
		and remote.has_npc_destination_position
		and remote.npc_destination_position == Vector2(120.0, 240.0)
		and remote.player_arrival_spawn_id == &"dad_yard_spar",
		"CrossSceneInvitationConfig populates all remote invitation fields"
	)
	remote.free()

	_expect(
		not bool(simulator.call("_debug_definition_disabled", definition)),
		"NpcWorldSimulation does not treat non-Mom InvitePlayer spot as magic lesson debug disabled"
	)
	var sparring_probe := CrossSceneInteractionSpot.new()
	sparring_probe.spot_id = &"dad_sparring_invite"
	_expect(
		not sparring_probe._is_magic_lesson_spot_id()
		and not sparring_probe._is_debug_disabled_for_spot(),
		"CrossSceneInteractionSpot scopes magic lesson debug check strictly to mom_magic_lesson"
	)
	sparring_probe.free()
	var mom_probe := CrossSceneInteractionSpot.new()
	mom_probe.spot_id = &"mom_magic_lesson"
	_expect(
		mom_probe._is_magic_lesson_spot_id(),
		"CrossSceneInteractionSpot recognizes mom_magic_lesson for debug gating"
	)
	mom_probe.free()


func _test_custom_interaction_lifecycle(
	test_scene: Node2D,
	locations: Node,
	simulator: Node,
	dialogue_controller: Node
) -> void:
	var spot_id := &"dad_sparring_lifecycle"
	var session_id := "dad-spar-session-1"
	var invite_dialogue := _make_two_choice_dialogue(&"dad_sparring_invite_dlg", &"npc", &"spar_yes", "Spar", "No", "Meet me in the hall?")
	var config := CrossSceneInvitationConfig.new()
	config.prompt_title = "Meet me in the hall?"
	config.invitation_dialogue_definition = invite_dialogue
	config.invitation_accept_choice_id = &"spar_yes"
	config.use_npc_arrival_position = true
	config.npc_arrival_position = Vector2(210.0, 320.0)
	config.player_arrival_spawn_id = &"dad_hall_spar"

	var definition := _make_invite_definition(spot_id, StringName(TEST_NPC_ID), DEST_SCENE_PATH, Vector2(200.0, 320.0))
	definition.invitation_config = config
	simulator.spot_definitions[spot_id] = definition
	simulator.call("set_spot_value", spot_id, 1.0, false)

	var npc := TestNpc.new()
	npc.name = "OriginDad"
	var machine := _make_machine_with_invite_and_idle()
	npc.add_child(machine)
	test_scene.add_child(npc)

	var player := TestPlayer.new()
	player.name = "OriginHero"
	player.add_to_group("player")
	test_scene.add_child(player)

	var claim: Dictionary = simulator.call("try_claim_spot", StringName(TEST_NPC_ID), session_id, spot_id, &"activity")
	var reservation_id := String(claim.get("reservation_id", ""))
	var activity := _make_activity(session_id, spot_id, ORIGIN_SCENE_PATH, "inviting", reservation_id)
	var session := NpcActionSession.create(TEST_NPC_ID, &"InvitePlayer", &"schedule", null, activity)
	session.status = NpcActionSession.Status.ACTIVE
	machine.active_action = session
	_install_npc_record(locations, TEST_NPC_ID, ORIGIN_SCENE_PATH, npc, activity, session)

	var remote := TestRemoteInvitation.new()
	remote.name = "CustomRemoteInvitation"
	test_scene.add_child(remote)
	remote.configure(definition, activity)

	_expect(remote.begin_invitation(npc, player), "custom remote invitation opens modal dialogue")
	_expect(
		bool(dialogue_controller.call("is_dialogue_active"))
		and remote.is_invitation_modal_dialogue_active(),
		"custom remote invitation holds active modal dialogue"
	)
	_expect(bool(dialogue_controller.call("choose", &"spar_yes")), "accepting custom invitation succeeds")
	_expect(remote.travel_called and remote.transfer_committed_before_travel, "custom invitation commits handoff before scene change")

	var handoff_record: Dictionary = locations.get_record_snapshot(TEST_NPC_ID)
	var handoff_activity: Dictionary = handoff_record.get("activity", {})
	_expect(
		String(handoff_activity.get("interaction_phase", "")) == "handoff"
		and String(handoff_record.get("scene_path", "")) == DEST_SCENE_PATH
		and handoff_record.get("last_position", Vector2.ZERO) == Vector2(210.0, 320.0),
		"custom handoff transitions interaction_phase and relocates NPC record"
	)

	test_scene.scene_file_path = DEST_SCENE_PATH
	locations.active_scene_path = DEST_SCENE_PATH
	var dest_npc := TestNpc.new()
	dest_npc.name = "DestDad"
	dest_npc.home_position = Vector2(50.0, 60.0)
	var dest_machine := _make_machine_with_invite_and_idle()
	dest_npc.add_child(dest_machine)
	test_scene.add_child(dest_npc)
	var dest_action := NpcActionSession.create(TEST_NPC_ID, &"InvitePlayer", &"schedule", null, handoff_record.get("action", {}))
	dest_action.status = NpcActionSession.Status.ACTIVE
	dest_machine.active_action = dest_action
	locations.live_npcs[TEST_NPC_ID] = dest_npc

	var sparring_spot := TestSparringSpot.new()
	sparring_spot.name = "TestSparringSpot"
	sparring_spot.spot_id = spot_id
	sparring_spot.world_definition = definition
	sparring_spot.lock_player_during_interaction = true
	sparring_spot.player_reward_meta = &"combat_xp"
	sparring_spot.player_reward_amount = 3.5
	sparring_spot.npc_reward_delta = {"trust": 4.0}
	var npc_marker := Marker2D.new()
	npc_marker.name = "NpcPosition"
	npc_marker.position = Vector2(400.0, 120.0)
	sparring_spot.add_child(npc_marker)
	test_scene.add_child(sparring_spot)

	var start_result: Dictionary = sparring_spot.start_interaction(dest_npc, player, session_id)
	_expect(bool(start_result.get("accepted", false)), "custom destination spot starts interaction cleanly")
	_expect(
		sparring_spot.prepared_count == 1
		and sparring_spot.begun_count == 1
		and sparring_spot.get_interaction_state() == &"running"
		and dest_npc.global_position == Vector2(400.0, 120.0)
		and dest_npc.home_position == Vector2(50.0, 60.0),
		"custom destination spot runs prepare/begin hooks and stages NPC without overwriting home"
	)
	_expect(
		String((locations.get_record_snapshot(TEST_NPC_ID).get("activity", {}) as Dictionary).get("interaction_phase", "")) == "running",
		"custom destination spot persists running interaction_phase"
	)
	sparring_spot._process(0.016)
	sparring_spot._process(0.016)
	_expect(sparring_spot.process_ticks == 2, "custom destination spot ticks _process_destination_interaction")

	_expect(sparring_spot.complete_interaction(session_id), "custom destination spot completes interaction")
	_expect(
		sparring_spot.finished_count == 1
		and int((sparring_spot.finalized_result.get("result", {}) as Dictionary).get("rounds", 0)) == 2
		and is_equal_approx(float(player.get_meta("combat_xp", 0.0)), 3.5)
		and dest_npc.social_events.size() == 1
		and is_equal_approx(float((dest_npc.social_events[0].get("delta", {}) as Dictionary).get("trust", 0.0)), 4.0)
		and float(simulator.call("get_spot_value", spot_id, 1.0)) <= 0.0
		and int(simulator.spot_claim_counts.get(spot_id, 0)) == 0
		and (locations.get_record_snapshot(TEST_NPC_ID).get("activity", {}) as Dictionary).is_empty(),
		"custom completion runs finish hook, applies rewards, consumes availability, and clears persistent state"
	)

	test_scene.scene_file_path = ORIGIN_SCENE_PATH
	locations.active_scene_path = ORIGIN_SCENE_PATH
	sparring_spot.free()
	dest_npc.free()
	npc.free()
	player.free()
	if is_instance_valid(remote):
		remote.free()
	simulator.spot_definitions.erase(spot_id)
	simulator.live_spots.erase(spot_id)
	simulator.spot_runtime_states.erase(String(spot_id))


func _test_cross_scene_dialogue_spot_e2e(
	test_scene: Node2D,
	locations: Node,
	simulator: Node,
	gameplay_flow: Node,
	dialogue_controller: Node
) -> void:
	var spot_id := &"dad_dialogue_spot_e2e"
	var session_id := "dad-dialogue-session-1"
	var dest_dialogue := _make_two_choice_dialogue(&"dad_talk_cutscene", &"npc", &"done", "Thanks, Dad!", "Bye", "You did great today.")
	var definition := _make_invite_definition(spot_id, StringName(TEST_NPC_ID), ORIGIN_SCENE_PATH, Vector2(80.0, 90.0))
	simulator.spot_definitions[spot_id] = definition
	simulator.call("set_spot_value", spot_id, 1.0, false)

	var npc := TestNpc.new()
	npc.name = "DialogueDad"
	var machine := _make_machine_with_invite_and_idle()
	npc.add_child(machine)
	test_scene.add_child(npc)

	var player := TestPlayer.new()
	player.name = "DialogueHero"
	player.add_to_group("player")
	test_scene.add_child(player)

	var dialogue_spot := CrossSceneDialogueSpot.new()
	dialogue_spot.name = "DialogueSpot"
	dialogue_spot.spot_id = spot_id
	dialogue_spot.world_definition = definition
	dialogue_spot.destination_dialogue_definition = dest_dialogue
	dialogue_spot.player_reward_meta = &"story_progress"
	dialogue_spot.player_reward_amount = 1.0
	dialogue_spot.npc_reward_delta = {"trust": 1.5}
	test_scene.add_child(dialogue_spot)

	player.control_claim_reject_reason = "player_not_grounded"
	var defer_check := dialogue_spot.can_defer_interaction_start_for_player(player)
	_expect(
		bool(defer_check.get("deferred", false))
		and String(defer_check.get("reason", "")) == "player_not_grounded",
		"CrossSceneDialogueSpot defers startup while player is not grounded"
	)

	var claim: Dictionary = simulator.call("try_claim_spot", StringName(TEST_NPC_ID), session_id, spot_id, &"activity")
	var reservation_id := String(claim.get("reservation_id", ""))
	var activity := _make_activity(session_id, spot_id, ORIGIN_SCENE_PATH, "handoff", reservation_id)
	var session := NpcActionSession.create(TEST_NPC_ID, &"InvitePlayer", &"schedule", dialogue_spot, activity)
	session.status = NpcActionSession.Status.ACTIVE
	machine.active_action = session
	_install_npc_record(locations, TEST_NPC_ID, ORIGIN_SCENE_PATH, npc, activity, session)

	player.control_claim_reject_reason = ""
	var resume_result: Dictionary = simulator.call(
		"_resume_accepted_invitation_activity",
		StringName(TEST_NPC_ID),
		npc,
		definition,
		dialogue_spot,
		activity
	)
	_expect(
		bool(resume_result.get("handled", false))
		and bool(resume_result.get("accepted", false))
		and dialogue_spot.get_interaction_state() == &"running"
		and bool(dialogue_controller.call("is_dialogue_active"))
		and gameplay_flow.is_player_control_claimed(player)
		and gameplay_flow.is_world_progression_locked(),
		"CrossSceneDialogueSpot starts modal destination dialogue and locks player once grounded"
	)

	_expect(bool(dialogue_controller.call("choose", &"done")), "completing destination dialogue choice succeeds")
	_expect(
		dialogue_spot.get_interaction_state() == &"completed"
		and not bool(dialogue_controller.call("is_dialogue_active"))
		and not gameplay_flow.is_player_control_claimed(player)
		and not gameplay_flow.is_world_progression_locked()
		and is_equal_approx(float(player.get_meta("story_progress", 0.0)), 1.0)
		and npc.social_events.size() == 1
		and (locations.get_record_snapshot(TEST_NPC_ID).get("activity", {}) as Dictionary).is_empty(),
		"CrossSceneDialogueSpot finishes interaction, grants rewards, and unlocks player on completion"
	)

	dialogue_spot.free()
	npc.free()
	player.free()
	simulator.spot_definitions.erase(spot_id)
	simulator.live_spots.erase(spot_id)
	simulator.spot_runtime_states.erase(String(spot_id))


func _test_decline_and_cancel_paths(
	test_scene: Node2D,
	locations: Node,
	simulator: Node,
	dialogue_controller: Node
) -> void:
	var decline_spot_id := &"dad_decline_path"
	var decline_session_id := "dad-decline-session"
	var decline_definition := _make_invite_definition(decline_spot_id, StringName(TEST_NPC_ID), DEST_SCENE_PATH, Vector2(30.0, 40.0))
	var decline_config := CrossSceneInvitationConfig.new()
	decline_config.prompt_title = "Declinable invite?"
	decline_config.mark_spot_unavailable_after_attempt = true
	decline_definition.invitation_config = decline_config
	simulator.spot_definitions[decline_spot_id] = decline_definition
	simulator.call("set_spot_value", decline_spot_id, 1.0, false)

	var npc := TestNpc.new()
	npc.name = "DeclineDad"
	var machine := _make_machine_with_invite_and_idle()
	npc.add_child(machine)
	test_scene.add_child(npc)

	var player := TestPlayer.new()
	player.name = "DeclineHero"
	player.global_position = Vector2(15.0, 25.0)
	player.add_to_group("player")
	test_scene.add_child(player)

	var claim: Dictionary = simulator.call("try_claim_spot", StringName(TEST_NPC_ID), decline_session_id, decline_spot_id, &"activity")
	var reservation_id := String(claim.get("reservation_id", ""))
	var activity := _make_activity(decline_session_id, decline_spot_id, ORIGIN_SCENE_PATH, "inviting", reservation_id)
	var session := NpcActionSession.create(TEST_NPC_ID, &"InvitePlayer", &"schedule", null, activity)
	session.status = NpcActionSession.Status.ACTIVE
	machine.active_action = session
	_install_npc_record(locations, TEST_NPC_ID, ORIGIN_SCENE_PATH, npc, activity, session)

	var remote := TestRemoteInvitation.new()
	remote.name = "DeclineRemote"
	test_scene.add_child(remote)
	remote.configure(decline_definition, activity)
	_expect(remote.begin_invitation(npc, player), "decline test opens invitation dialogue")
	_expect(bool(dialogue_controller.call("choose", &"decline")), "declining remote invitation succeeds")
	_expect(
		remote.state == &"declined"
		and not remote.travel_called
		and player.global_position == Vector2(15.0, 25.0)
		and float(simulator.call("get_spot_value", decline_spot_id, 1.0)) <= 0.0
		and (locations.get_record_snapshot(TEST_NPC_ID).get("activity", {}) as Dictionary).is_empty(),
		"declining keeps player in place, consumes spot availability, and clears activity"
	)

	var cancel_spot_id := &"dad_cancel_path"
	var cancel_session_id := "dad-cancel-session"
	var cancel_definition := _make_invite_definition(cancel_spot_id, StringName(TEST_NPC_ID), ORIGIN_SCENE_PATH, Vector2(60.0, 70.0))
	simulator.spot_definitions[cancel_spot_id] = cancel_definition
	simulator.call("set_spot_value", cancel_spot_id, 1.0, false)

	var cancel_spot := TestSparringSpot.new()
	cancel_spot.name = "CancelSparringSpot"
	cancel_spot.spot_id = cancel_spot_id
	cancel_spot.world_definition = cancel_definition
	cancel_spot.lock_player_during_interaction = true
	test_scene.add_child(cancel_spot)

	var cancel_claim: Dictionary = simulator.call("try_claim_spot", StringName(TEST_NPC_ID), cancel_session_id, cancel_spot_id, &"activity")
	var cancel_res_id := String(cancel_claim.get("reservation_id", ""))
	var cancel_activity := _make_activity(cancel_session_id, cancel_spot_id, ORIGIN_SCENE_PATH, "handoff", cancel_res_id)
	var cancel_session := NpcActionSession.create(TEST_NPC_ID, &"InvitePlayer", &"schedule", cancel_spot, cancel_activity)
	cancel_session.status = NpcActionSession.Status.ACTIVE
	machine.active_action = cancel_session
	_install_npc_record(locations, TEST_NPC_ID, ORIGIN_SCENE_PATH, npc, cancel_activity, cancel_session)

	var start_res: Dictionary = cancel_spot.start_interaction(npc, player, cancel_session_id)
	_expect(bool(start_res.get("accepted", false)), "cancel path starts running interaction")
	var end_before_cancel := player.end_count
	_expect(cancel_spot.cancel_interaction(&"test_abort", cancel_session_id), "mid-running cancel succeeds")
	_expect(
		cancel_spot.cancelled_count == 1
		and cancel_spot.get_interaction_state() == &"cancelled"
		and player.end_count == end_before_cancel + 1
		and int(simulator.spot_claim_counts.get(cancel_spot_id, 0)) == 0
		and (locations.get_record_snapshot(TEST_NPC_ID).get("activity", {}) as Dictionary).is_empty(),
		"mid-running cancel invokes cancel hook, unlocks player, and clears activity/reservation"
	)

	cancel_spot.free()
	if is_instance_valid(remote):
		remote.free()
	npc.free()
	player.free()
	simulator.spot_definitions.erase(decline_spot_id)
	simulator.spot_runtime_states.erase(String(decline_spot_id))
	simulator.spot_definitions.erase(cancel_spot_id)
	simulator.live_spots.erase(cancel_spot_id)
	simulator.spot_runtime_states.erase(String(cancel_spot_id))


func _make_two_choice_dialogue(
	dialogue_id: StringName,
	speaker_id: StringName,
	accept_id: StringName,
	accept_text: String,
	decline_text: String,
	prompt: String
) -> DialogueDefinition:
	var c_accept := DialogueChoice.new()
	c_accept.choice_id = accept_id
	c_accept.text = accept_text
	c_accept.terminal = true

	var c_decline := DialogueChoice.new()
	c_decline.choice_id = &"decline"
	c_decline.text = decline_text
	c_decline.terminal = true

	var node := DialogueNode.new()
	node.node_id = &"entry"
	node.speaker_id = speaker_id
	node.speaker_text = prompt
	node.choices = [c_accept, c_decline]

	var def := DialogueDefinition.new()
	def.dialogue_id = dialogue_id
	def.entry_node_id = &"entry"
	def.nodes = [node]
	return def


func _make_invite_definition(
	spot_id: StringName,
	npc_id: StringName,
	dest_scene_path: String,
	dest_pos: Vector2
) -> NpcSpotDefinition:
	var definition := NpcSpotDefinition.new()
	definition.spot_id = spot_id
	definition.state_name = &"InvitePlayer"
	definition.scene_path = dest_scene_path
	definition.position = dest_pos
	definition.owner_ids.assign([npc_id, &"player"])
	definition.spot_value_name = &"available"
	definition.spot_value_initial = 1.0
	definition.spot_value_minimum = 0.0
	definition.spot_value_maximum = 1.0
	definition.spot_value_done_threshold = 0.0
	return definition


func _make_machine_with_invite_and_idle() -> NpcStateMachine:
	var machine := NpcStateMachine.new()
	machine.name = "NpcStateMachine"
	machine.active = false
	var invite_state := NpcStateInvitePlayer.new()
	invite_state.name = "InvitePlayer"
	machine.add_child(invite_state)
	var idle_state := NpcStateIdle.new()
	idle_state.name = "Idle"
	machine.add_child(idle_state)
	return machine


func _make_activity(
	session_id: String,
	spot_id: StringName,
	scene_path: String,
	phase: String,
	reservation_id: String
) -> Dictionary:
	return {
		"session_id": session_id,
		"action_session_id": session_id,
		"activity_id": session_id,
		"state_name": "InvitePlayer",
		"source": "schedule",
		"priority": 40,
		"status": "active",
		"spot_id": String(spot_id),
		"interaction_phase": phase,
		"lesson_phase": phase,
		"target_scene_path": scene_path,
		"target_position": Vector2.ZERO,
		"return_scene_path": scene_path,
		"return_position": Vector2.ZERO,
		"reservation_ids": [reservation_id],
	}


func _install_npc_record(
	locations: Node,
	npc_id: String,
	scene_path: String,
	npc: Node2D,
	activity: Dictionary,
	session: NpcActionSession
) -> void:
	locations.npc_records[npc_id] = {
		"npc_id": npc_id,
		"scene_path": scene_path,
		"home_scene_path": scene_path,
		"home_position": npc.global_position,
		"last_position": npc.global_position,
		"activity": activity.duplicate(true),
		"action": session.to_descriptor(),
		"pending_travel": {},
		"node_state": {},
		"inventory": {},
	}
	locations.live_npcs[npc_id] = npc


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
