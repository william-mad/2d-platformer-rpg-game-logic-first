extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
const DoorScene := preload("res://scenes/things/interior_door.tscn")
const ControlsClass := preload("res://scripts/ui/mobile_gameplay_controls.gd")

var failures: Array[String] = []
var world: Node2D
var player: Player
var controls: MobileGameplayControls


func _initialize() -> void:
	await process_frame
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 10)
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(2000, 20)
	collision.shape = rectangle
	floor_body.add_child(collision)
	world.add_child(floor_body)
	player = PlayerScene.instantiate()
	player.force_mobile_gameplay = true
	player.position = Vector2(0, -30)
	world.add_child(player)
	for step in range(90):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			break
	_expect(player.is_on_floor(), "fixture reaches a real floor")
	player.set_process(false)
	player.set_physics_process(false)
	controls = ControlsClass.new()
	controls.force_enabled = true
	controls.size = Vector2(1188, 496)
	world.add_child(controls)
	await process_frame
	var pad := controls.get_joystick_center()
	var idle := player.get_node("States/Idle") as PlayerState
	var jump := player.get_node("States/Jump") as PlayerStateJump
	var fall := player.get_node("States/Fall") as PlayerStateFall
	player.change_state(idle)

	# Route real touch-generated action events through Player and its router.
	var door := DoorScene.instantiate() as InteriorDoor
	door.position = Vector2(40, 0)
	world.add_child(door)
	door._on_request_area_body_entered(player)
	controls._input(_touch(1, pad + Vector2(0, -60), true))
	await process_frame
	_expect(player.current_state == jump and not door.is_actor_granted(player), "upper pad jumps without opening an overlapping door")
	controls._input(_touch(1, pad, false))
	await process_frame
	player.change_state(idle)
	player.velocity = Vector2.ZERO
	controls._input(_touch(2, controls.get_action_button_center(&"up"), true))
	await process_frame
	_expect(door.is_actor_granted(player) and player.current_state == idle, "DOOR grants real passage without jumping")
	controls._input(_touch(2, Vector2.ZERO, false))
	door._on_request_area_body_exited(player)
	door.queue_free()
	await process_frame

	# A reversal and dash can arrive in the same frame in either direction.
	var dash := player.get_node("States/Dash") as PlayerStateDash
	for sign_x in [-1.0, 1.0]:
		player.change_state(idle)
		player.direction.x = -sign_x
		dash.cooldown_end_msec = 0
		controls._input(_touch(1, pad + Vector2(sign_x * 60, 0), true))
		controls._input(_touch(2, controls.get_action_button_center(&"dash"), true))
		await process_frame
		_expect(player.current_state == dash and dash.dash_direction == sign_x, "same-frame dash follows the latest thumb direction: %s" % sign_x)
		controls._release_all_actions()
		await process_frame
	player.change_state(idle)

	# Canceled charge must not cast a spell or fire a punch on resume.
	for cancel_kind in [&"touch", &"focus", &"scene"]:
		controls._input(_touch(3, controls.get_action_button_center(&"attack"), true))
		player.charge_mana(player.max_mana)
		match cancel_kind:
			&"touch":
				var canceled := _touch(3, Vector2.ZERO, false)
				canceled.canceled = true
				controls._input(canceled)
			&"focus": controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			&"scene": controls._on_scene_load_started("res://next.tscn")
		_expect(player.current_state == idle and is_zero_approx(player.mana_amount), "%s cancels charge without attacking" % cancel_kind)
		_expect(not Input.is_action_pressed(&"attack"), "canceled charge leaves attack released")

	# Dialogue ownership releases held buttons and permits a fresh gesture after.
	var flow := root.get_node("GameplayFlow")
	controls._input(_touch(1, pad + Vector2(60, 0), true))
	controls._input(_touch(3, controls.get_action_button_center(&"attack"), true))
	player.charge_mana(player.max_mana)
	var claim_token: int = flow.acquire_player_control_claim(self, player, &"touch_test")
	_expect(claim_token != 0 and controls._player_input_claimed, "dialogue claim blocks gameplay touches")
	_expect(not Input.is_action_pressed(&"right") and not Input.is_action_pressed(&"attack"), "dialogue clears both held thumbs")
	controls._on_player_control_claim_changed(player, false, claim_token + 100)
	_expect(controls._player_input_claimed, "a stale claim callback cannot enable gameplay under dialogue")
	flow.release_player_control_claim(claim_token, self)
	await process_frame
	await process_frame
	controls._input(_touch(5, pad + Vector2(-60, 0), true))
	_expect(Input.is_action_pressed(&"left") and not controls._player_input_claimed, "new movement works after dialogue closes")
	controls._release_all_actions()

	# Hit-stop retains held movement; a full menu pause cancels it immediately.
	var pause_system := root.get_node("PauseSystem")
	controls._input(_touch(1, pad + Vector2(60, 0), true))
	_expect(pause_system.request_hit_stop(0.045, player), "hit-stop fixture starts")
	_expect(Input.is_action_pressed(&"right") and not controls._world_input_blocked, "transient hit-stop preserves joystick ownership")
	await create_timer(0.08, true, false, true).timeout
	_expect(not paused and Input.is_action_pressed(&"right"), "the held pad survives hit-stop completion")
	pause_system.request_hit_stop(0.045, player)
	pause_system.open_pause_menu()
	_expect(paused and not Input.is_action_pressed(&"right"), "opening a menu during hit-stop clears held controls")
	pause_system.close_pause_menu()
	controls._input(_drag(1, pad + Vector2(60, 0)))
	_expect(not Input.is_action_pressed(&"right"), "the old thumb cannot reactivate movement after the menu")

	# Real floor contact consumes an early gesture once, including short swipes.
	for short_swipe in [false, true]:
		await _prepare_fall()
		controls._input(_touch(4, pad + Vector2(0, -60), true))
		await process_frame
		_expect(player.current_state == fall and fall.jump_buffer_timer > 0.0, "early jump waits for landing instead of double-jumping")
		if short_swipe:
			controls._input(_touch(4, pad, false))
			await process_frame
		for step in range(12):
			player._process(1.0 / 60.0)
			player._physics_process(1.0 / 60.0)
			if player.current_state == jump:
				break
			await physics_frame
			await process_frame
		_expect(player.current_state == jump, "gesture just before landing launches on contact")
		var expected_velocity := -jump.active_jump_velocity * (0.5 if short_swipe else 1.0)
		_expect(is_equal_approx(player.velocity.y, expected_velocity), "buffered jump respects release/hold height")
		_expect(fall.jump_buffer_timer == 0.0 and not player.air_sprite.is_landing(), "buffer is consumed once and landing cannot cover a new jump")
		controls._release_all_actions()

	await _prepare_fall()
	controls._input(_touch(4, pad + Vector2(0, -60), true))
	await process_frame
	fall.process(0.20)
	_expect(fall.jump_buffer_timer == 0.0, "an old jump gesture expires")
	player.change_state(idle)
	player.change_state(fall)
	_expect(fall.jump_buffer_timer == 0.0, "interruptions discard pending landing jumps")
	controls._release_all_actions()
	player.force_mobile_gameplay = false
	fall.handle_input(_action(&"jump", true))
	_expect(fall.jump_buffer_timer == 0.0, "desktop fall input keeps its original timing")
	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("MOBILE_CONTROLS_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _prepare_fall() -> void:
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.position = Vector2(0, -22)
	player.velocity = Vector2(0, 220)
	player.change_state(player.get_node("States/Fall") as PlayerState)
	player._physics_process(1.0 / 60.0)
	await physics_frame
	await process_frame
	_expect(not player.is_on_floor(), "landing buffer fixture begins airborne")


func _touch(index: int, position: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


func _drag(index: int, position: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	return event


func _action(action: StringName, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
