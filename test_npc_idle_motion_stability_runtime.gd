extends "res://test/native_scene_tree_test.gd"

const MomScene: PackedScene = preload("res://scenes/creatures/mom_npc.tscn")


func test_canceled_talk_overlay_clears_idle_wander_and_reanchors_home() -> void:
	var mom := _spawn_mom(Vector2(0.0, 0.0))
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var idle := machine.get_state(&"Idle") as NpcStateIdle
	var talk := machine.get_state(&"Talk") as NpcStateTalk
	var partner := CharacterBody2D.new()
	partner.name = "TalkPartner"
	partner.global_position = Vector2(20.0, 0.0)
	add_child_autofree(partner)

	idle.idle_wander_enabled = true
	idle.home_x = 0.0
	idle.wander_target_x = 24.0
	idle.is_wandering = true
	idle.wander_timer = 0.0

	var started := machine.request_talk(partner)
	assert_true(started, "Talk overlay starts over Idle")
	assert_eq(machine.interaction_overlay, talk, "Talk attaches as overlay")

	# Simulate Talk moving the NPC away from its old idle home, then cancelling.
	machine._physics_process(0.05)
	assert_false(idle.is_wandering, "Talk overlay clears active idle wander")
	mom.global_position.x = 180.0
	machine.cancel_talk_with(partner, "test_cancelled")
	assert_null(machine.interaction_overlay, "Talk overlay removed on cancel")
	assert_false(idle.is_wandering, "Idle remains non-wandering after canceled Talk")
	assert_true(
		is_equal_approx(idle.home_x, 180.0),
		"Idle re-anchors home_x to post-Talk position"
	)
	assert_true(idle.wander_timer > 0.5, "Idle resets wander timer after canceled Talk")

	machine._physics_process(0.05)
	assert_eq(mom.velocity.x, 0.0, "NPC stays completely still in Idle after canceled Talk")
	assert_false(idle.is_wandering, "NPC does not resume stale wander after canceled Talk")


func test_damage_hop_in_idle_clears_wander_and_reanchors_home() -> void:
	var mom := _spawn_mom(Vector2(0.0, 0.0))
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var idle := machine.get_state(&"Idle") as NpcStateIdle
	idle.idle_wander_enabled = true
	idle.home_x = 0.0
	idle.wander_target_x = 24.0
	idle.is_wandering = true

	mom.start_damage_hop(Vector2(100.0, 0.0))
	for _step in 20:
		machine._physics_process(0.02)

	assert_false(idle.is_wandering, "Idle cancels pre-hit wander after damage hop ends")
	assert_eq(mom.velocity.x, 0.0, "Horizontal velocity zeroes after damage hop ends in Idle")
	assert_true(
		is_equal_approx(idle.home_x, mom.global_position.x),
		"Idle re-anchors home_x to post-damage-hop position"
	)
	var x_after_hop := mom.global_position.x
	machine._physics_process(0.05)
	assert_eq(mom.velocity.x, 0.0, "NPC does not drift or walk back after damage hop")
	assert_true(
		is_equal_approx(mom.global_position.x, x_after_hop),
		"NPC stays at post-hop position while Idle"
	)


func test_stalled_idle_wander_aborts_and_restores_idle_animation() -> void:
	var mom := _spawn_mom(Vector2(0.0, 0.0))
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	machine.auto_move_and_slide = false
	var idle := machine.get_state(&"Idle") as NpcStateIdle
	idle.idle_wander_enabled = true
	idle.idle_wander_stall_timeout_seconds = 0.2
	idle.home_x = 0.0
	idle.wander_target_x = 28.0
	idle.is_wandering = true
	idle._last_wander_x = 0.0
	idle._wander_elapsed = 0.0
	idle._wander_stall_elapsed = 0.0

	# Position stays blocked at x=0 while attempting to wander.
	for _step in 6:
		machine._physics_process(0.05)

	assert_false(idle.is_wandering, "Blocked idle wander aborts after stall timeout")
	assert_eq(mom.velocity.x, 0.0, "Aborted idle wander zeroes horizontal velocity")


func test_react_to_event_recoil_requests_walk_and_clears_velocity_on_exit() -> void:
	var mom := _spawn_mom(Vector2(0.0, 0.0))
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	var anim_controller := mom.get_node("NpcAnimationController") as NpcAnimationController
	var attacker := Node2D.new()
	attacker.global_position = Vector2(60.0, 0.0)
	add_child_autofree(attacker)

	machine.last_changed_values = {"favor": -10.0}
	var entered := machine.request_state(&"ReactToEvent", attacker, "test_recoil", 50)
	assert_true(entered, "ReactToEvent enters on negative favor event")
	assert_eq(
		anim_controller.get_latest_requested_animation(),
		&"walk",
		"Negative-favor ReactToEvent recoil requests walk animation instead of sliding in idle"
	)

	var react := machine.get_state(&"ReactToEvent") as NpcStateReactToEvent
	react.reaction_timer = 0.0
	machine._physics_process(0.02)
	assert_true(machine.is_primary_state(&"Idle"), "ReactToEvent returns to Idle when finished")
	assert_eq(mom.velocity.x, 0.0, "Exiting ReactToEvent zeroes horizontal velocity")


func _spawn_mom(spawn_pos: Vector2) -> SocialNpc:
	var mom := MomScene.instantiate() as SocialNpc
	mom.location_id = &""
	mom.relationship_id = &""
	mom.global_position = spawn_pos
	add_child_autofree(mom)
	var machine := mom.get_node("NpcStateMachine") as NpcStateMachine
	machine.set_physics_process(false)
	machine.value_reactions_enabled = false
	machine.passive_needs_enabled = false
	machine.request_state(&"Idle", null, "test_init")
	return mom
