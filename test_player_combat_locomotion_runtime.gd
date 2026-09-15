extends SceneTree

const PlayerScene := preload("res://player/player.tscn")

var failures: Array[String] = []
var player: Player
var walk: PlayerStateWalk
var run: PlayerStateRun
var idle: PlayerStateIdle
var jump: PlayerStateJump


func _initialize() -> void:
	await process_frame
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 10)
	floor_body.collision_layer = 1
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(2000, 20)
	collision.shape = rectangle
	floor_body.add_child(collision)
	world.add_child(floor_body)
	player = PlayerScene.instantiate() as Player
	player.position = Vector2(0, -30)
	world.add_child(player)
	for step in range(120):
		await physics_frame
		await process_frame
		if player.is_on_floor():
			break
	_expect(player.is_on_floor(), "fixture reaches the floor")
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	walk = player.get_node("States/Walk") as PlayerStateWalk
	run = player.get_node("States/Run") as PlayerStateRun
	idle = player.get_node("States/Idle") as PlayerStateIdle
	jump = player.get_node("States/Jump") as PlayerStateJump
	player.direction = Vector2.RIGHT
	player.change_state(walk)
	_expect(is_equal_approx(walk.walk_speed, player.get_run_speed() * 0.9), "default walk is 90 percent of current run")
	walk.physics_update_before_move(0.016)
	_expect(is_equal_approx(player.velocity.x, walk.walk_speed), "ground movement uses live walk speed")
	player.level_one_run_speed = 350.0
	walk.physics_update_before_move(0.016)
	_expect(is_equal_approx(player.velocity.x, 315.0), "changing run's starting speed immediately changes walk")
	player.run_speed_max_level = 1
	player.move_speed = 600.0
	walk.physics_update_before_move(0.016)
	_expect(is_equal_approx(player.velocity.x, 540.0), "walk follows a runtime change to maximum run speed")
	walk.walk_run_speed_ratio = 0.95
	walk.physics_update_before_move(0.016)
	_expect(is_equal_approx(player.velocity.x, 570.0), "Inspector ratio changes ground walking without editing a second speed")
	_expect(is_equal_approx(walk.get_profile_movement_speed(false), 120.0), "PC walking jump and air profile retain their original speed")
	walk.walk_run_speed_ratio = 4.0
	_expect(walk.walk_speed < player.get_run_speed(), "out-of-range scripted ratio cannot make walk faster than run")
	player.move_speed = -20.0
	_expect(is_zero_approx(walk.walk_speed), "invalid negative run speed cannot reverse walking")
	player.move_speed = 520.0
	player.level_one_run_speed = 260.0
	player.run_speed_max_level = 10
	walk.walk_run_speed_ratio = 0.9

	# Walk and run retain different horizontal air control, but every ordinary
	# jump launches with the current run-profile height.
	player.change_state(walk)
	player.change_state(jump)
	var walk_jump_velocity := jump.active_jump_velocity
	_expect(not jump.is_using_running_profile() and is_equal_approx(jump.air_movement_speed, walk.air_profile_speed), "walk jump keeps its horizontal air-control profile")
	player.change_state(run)
	player.change_state(jump)
	_expect(jump.is_using_running_profile() and is_equal_approx(jump.air_movement_speed, player.get_run_speed()), "run jump keeps its horizontal air-control profile")
	_expect(is_equal_approx(jump.active_jump_velocity, walk_jump_velocity), "walk and run now use one constant run-profile jump height")
	var expected_run_jump := clampf(jump.maximum_jump_velocity * sqrt(player.get_run_speed() / player.move_speed), jump.minimum_jump_velocity, jump.maximum_jump_velocity)
	_expect(is_equal_approx(jump.active_jump_velocity, expected_run_jump), "shared jump height is derived from the current run profile")
	player.change_state(walk)

	# Exercise real attack entry/recovery, not a simulated preference flag alone.
	var attack_release := InputEventAction.new()
	attack_release.action = &"attack"
	attack_release.pressed = false
	player.mana_amount = 0.0
	_start_walking()
	var first_attack := walk.handle_input(attack_release)
	_expect(first_attack == player.get_node("States/Attack1"), "uncharged walk attack keeps the normal input route")
	player.change_state(first_attack)
	_expect(run.is_running and player.current_state == first_attack, "attack selects run without replacing its own state")
	_expect(first_attack.process(0.01) == null, "run preference does not skip attack windup")

	for state_name in ["Attack1", "Attack2", "Attack3", "CrouchAttack", "SpecialAttack1", "SpecialAttack2", "SpecialAttack3"]:
		_start_walking()
		var attack := player.get_node("States/" + state_name) as PlayerState
		player.change_state(attack)
		_expect(run.is_running and run.idle_to_walk_at_msec == 0, state_name + " readies run and cancels old idle reset")
		var recovery := _finish_attack(attack)
		_expect(recovery == run, state_name + " moving recovery selects Run")
		player.change_state(recovery)
		_expect(player.current_state == run, state_name + " enters Run only after recovery")
		run.physics_update_before_move(0.016)
		_expect(is_equal_approx(player.velocity.x, player.get_run_speed()), state_name + " recovery uses the current run speed")
		_start_walking()
		player.direction = Vector2.ZERO
		player.change_state(attack)
		_expect(_finish_attack(attack) == idle, state_name + " stationary recovery stays Idle")

	# Low attacks keep their held-crouch exit, while standing afterward can run.
	_start_walking()
	Input.action_press(&"crouch")
	var low_attack := player.get_node("States/CrouchAttack") as PlayerState
	player.change_state(low_attack)
	_expect(_finish_attack(low_attack) == player.get_node("States/Crouch"), "held crouch still wins over automatic run")
	Input.action_release(&"crouch")

	# Existing idle timeout remains the way to deliberately return to walking.
	player.direction = Vector2.ZERO
	player.change_state(idle)
	_expect(idle.process(0.016) == null, "combat readiness never moves a stationary player")
	_expect(run.is_running and run.idle_to_walk_at_msec > 0, "stationary recovery starts the existing idle reset")
	run.idle_to_walk_at_msec = Time.get_ticks_msec() - 1
	idle.process(0.016)
	_expect(not run.is_running, "waiting idle still returns locomotion to walk")
	player.direction = Vector2.RIGHT
	_expect(idle.process(0.016) == walk, "movement after the idle reset chooses walk again")

	# An airborne attack must not lose the selected run mode on its Fall exit.
	for state_name in ["Attack1", "SpecialAttack1"]:
		_start_walking()
		player.change_state(player.get_node("States/" + state_name) as PlayerState)
		var fall := player.get_node("States/Fall") as PlayerStateFall
		player.change_state(fall)
		_expect(fall.is_using_running_profile(), state_name + " carries combat-ready run into its landing profile")
		_expect(fall.get_ground_movement_state_for_profile(fall.is_using_running_profile()) == run, state_name + " cannot revert to walk on landing")

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("PLAYER_COMBAT_LOCOMOTION_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _start_walking() -> void:
	player.change_state(idle)
	player.direction = Vector2.RIGHT
	player.change_state(walk)
	_expect(not run.is_running, "entering walk still explicitly clears run preference")


func _finish_attack(attack: PlayerState) -> PlayerState:
	var next: PlayerState
	for step in range(8):
		next = attack.process(0.5)
		if next != null:
			return next
	_expect(false, String(attack.name) + " finishes within its normal attack timeline")
	return null


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
