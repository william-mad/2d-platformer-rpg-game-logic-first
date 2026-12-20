extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
const ImpactScript := preload("res://player/scripts/punch_impact.gd")

var failures: Array[String] = []
var stop_count: int = 0
var player: Player


class WorldProbe:
	extends Node
	var updates: int = 0
	var physics_updates: int = 0
	func _process(_delta: float) -> void:
		updates += 1
	func _physics_process(_delta: float) -> void:
		physics_updates += 1


class Target:
	extends StaticBody2D
	var hits: int = 0
	var turn_attacker: bool = false
	func take_damage(_amount: float, _point: Vector2, source: Node, _knockout: float) -> void:
		hits += 1
		if turn_attacker:
			(source as Player).apply_facing_left(false)


func _initialize() -> void:
	var previous_fps := Engine.max_fps
	Engine.max_fps = 120
	await process_frame
	var pause_system := root.get_node("PauseSystem")
	var world_time := root.get_node("WorldTime")
	var flow := root.get_node("GameplayFlow")
	var progression := root.get_node_or_null("ProgressionSystem")
	if progression != null and progression.has_method("unlock_field_abilities_for_testing"):
		progression.call("unlock_field_abilities_for_testing")
	pause_system.hit_stop_started.connect(func(_seconds: float) -> void: stop_count += 1)
	player = PlayerScene.instantiate() as Player
	root.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var probe := WorldProbe.new()
	probe.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(probe)
	var targets: Array[Target] = [_target(35.0), _target(38.0)]
	await physics_frame
	await process_frame
	Input.action_press(&"right")
	var cross := _start("Attack2")
	cross.process(0.12)
	_expect(paused and pause_system.is_hit_stop_only(), "confirmed contact freezes the world")
	_expect(stop_count == 1 and targets[0].hits == 1 and targets[1].hits == 1, "two victims receive damage but share one stop per swing")
	_expect(_impacts().size() == 2 and not _impacts()[0].flip_h, "right-facing contacts each get a right-directed burst")
	_expect(player.combat_sprite.frame == 8, "the contact pose is held during the stop")
	var frozen_time: float = world_time.get_total_hours()
	var frozen_updates := probe.updates
	var frozen_physics := probe.physics_updates
	_expect(Input.is_action_pressed(&"right"), "hit-stop does not release a held desktop direction")
	# PC integration: route keyboard events through the same paused input buffer.
	var press := InputEventKey.new()
	press.physical_keycode = KEY_Z
	press.pressed = true
	pause_system._unhandled_input(press)
	var release := InputEventKey.new()
	release.physical_keycode = KEY_Z
	pause_system._unhandled_input(release)
	_expect(not cross.combo_requested, "paused combat input waits for resume")
	await process_frame
	_expect(paused and world_time.get_total_hours() == frozen_time, "the world clock remains frozen for the displayed contact")
	_expect(probe.updates == frozen_updates and probe.physics_updates == frozen_physics, "world processing and physics stop together")
	_expect(_impacts()[0].frame == 0, "contact art holds its first frame with the world")
	await create_timer(0.08, true, false, true).timeout
	_expect(not paused and not pause_system.is_hit_stop_active(), "unscaled real time ends the stop")
	_expect(cross.combo_requested, "a desktop attack tap during the stop reaches the combo buffer")
	_expect(probe.updates > frozen_updates and probe.physics_updates > frozen_physics, "world processing and physics resume")
	_expect(world_time.get_total_hours() > frozen_time, "the clock resumes without changing auto-advance")
	Input.action_release(&"right")

	# PC integration: neither endpoint may lose a key-up while impact freezes
	# the player. Exercise the real unchanged rope handler through pause replay.
	player.change_state(player.get_node("States/Idle") as PlayerState)
	for keycode in [KEY_X, KEY_S]:
		var rope_press := InputEventKey.new()
		rope_press.physical_keycode = keycode
		rope_press.pressed = true
		pause_system.request_hit_stop(0.045, player)
		pause_system._unhandled_input(rope_press)
		_expect(not player.rope.has_pending_throw(), "rope press waits for impact to resume")
		await create_timer(0.08, true, false, true).timeout
		var endpoint := Rope.END_X if keycode == KEY_X else Rope.END_S
		_expect(player.rope.is_throw_charging() and player.rope.get_pending_endpoint() == endpoint, "buffered PC key activates its original rope endpoint")
		var rope_release := InputEventKey.new()
		rope_release.physical_keycode = keycode
		pause_system.request_hit_stop(0.045, player)
		pause_system._unhandled_input(rope_release)
		_expect(player.rope.is_throw_charging(), "rope release waits while the world is paused")
		await create_timer(0.08, true, false, true).timeout
		_expect(not player.rope.is_throw_charging(), "buffered PC key-up ends the rope gesture")
		player.rope.cancel_pending_throw()

	# Capture direction before damage callbacks; do not read the turned player later.
	player.change_state(player.get_node("States/Idle") as PlayerState)
	for target in targets:
		target.position.x *= -1.0
		target.turn_attacker = true
	await physics_frame
	await process_frame
	var jab := _start("Attack1", true)
	jab.process(0.10)
	var effects := _impacts()
	_expect(effects[-1].flip_h and not player.combat_sprite.flip_h, "left effect keeps the strike direction even if damage callbacks turn the player")
	_expect(effects[-1].global_position.x < 0.0, "left burst is placed at the left-side contact")
	await create_timer(0.07, true, false, true).timeout
	var before_miss := stop_count
	jab = _start("Attack1")
	jab.process(0.10)
	_expect(not paused and stop_count == before_miss, "a miss neither freezes the world nor starts another impact")

	# Opening Escape during a hit owns a real menu pause, not a timer-owned pause.
	pause_system.request_hit_stop(0.045, player)
	var pause_event := InputEventAction.new()
	pause_event.action = &"pause"
	pause_event.pressed = true
	pause_system._unhandled_input(pause_event)
	_expect(pause_system.is_pause_menu_open() and paused, "Escape can open the menu during hit-stop")
	await create_timer(0.08, true, false, true).timeout
	_expect(paused and not pause_system.is_hit_stop_active(), "the expired effect cannot resume behind the menu")
	pause_system.close_pause_menu()
	_expect(not paused, "closing the menu restores normal play")

	# A silent modal and an independent tutorial clock lock retain their ownership.
	var lock_token: int = flow.acquire_world_progression_lock(probe, &"hit_stop_test")
	jab = _start("Attack1")
	pause_system.request_hit_stop(0.045, player)
	pause_system._unhandled_input(release)
	pause_system.set_paused(true, false)
	await create_timer(0.07, true, false, true).timeout
	_expect(paused and not jab.combo_requested, "a modal takes the pause and discards buffered combat taps")
	pause_system.set_paused(false, false)
	_expect(not paused and flow.is_world_progression_locked(), "resuming does not release another system's clock lock")
	flow.release_world_progression_lock(lock_token, probe)
	paused = true
	_expect(not pause_system.request_hit_stop(0.025, player), "an unrelated existing pause cannot be claimed by hit-stop")
	paused = false

	pause_system.request_hit_stop(0.045, player)
	pause_system._on_hit_stop_scene_change("")
	_expect(not paused and not pause_system.is_hit_stop_active(), "scene transition cancels transient pause immediately")
	pause_system.request_hit_stop(0.045, player)
	player.queue_free()
	await create_timer(0.08, true, false, true).timeout
	_expect(not paused and not pause_system.is_hit_stop_active(), "removing the attacker cannot leave the world frozen")
	for target in targets:
		target.queue_free()
	probe.queue_free()
	await create_timer(0.2, true, false, true).timeout
	_expect(_impacts().is_empty(), "all four-frame impacts clean up")
	Engine.max_fps = previous_fps
	if failures.is_empty():
		print("PLAYER_HIT_STOP_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _target(x: float) -> Target:
	var target := Target.new()
	target.position = Vector2(x, -35)
	target.collision_layer = 128
	target.collision_mask = 0
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(14, 52)
	collision.shape = rectangle
	target.add_child(collision)
	root.add_child(target)
	return target


func _start(state_name: String, left: bool = false) -> PlayerComboAttackState:
	player.change_state(player.get_node("States/Idle") as PlayerState)
	player.direction = Vector2.ZERO
	player.apply_facing_left(left)
	var state := player.get_node("States/" + state_name) as PlayerComboAttackState
	player.change_state(state)
	return state


func _impacts() -> Array[Sprite2D]:
	var result: Array[Sprite2D] = []
	for child in root.get_children():
		if child.get_script() == ImpactScript:
			result.append(child as Sprite2D)
	return result


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
