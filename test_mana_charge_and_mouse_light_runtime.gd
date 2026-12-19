extends SceneTree

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const MOUSE_LIGHT_SCRIPT: Script = preload("res://scripts/instances/intro_mouse_test_light.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var errors: Array[String] = []
	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	if progression != null:
		progression.unlock_magic_for_testing(true)
	await _test_mouse_light_exit_tree(errors)
	await _test_scene_transition_clears_transient_mana_charge(errors)
	await _test_stuck_attack_charge_clears_on_claim_and_focus_out(errors)
	await _test_manual_mana_assignment_preserved(errors)

	if errors.is_empty():
		print("PASS: test_mana_charge_and_mouse_light_runtime")
		quit(0)
		return

	for err in errors:
		push_error("FAIL: %s" % err)
	quit(1)


func _test_mouse_light_exit_tree(errors: Array[String]) -> void:
	var host := Node2D.new()
	root.add_child(host)
	var light := PointLight2D.new()
	light.set_script(MOUSE_LIGHT_SCRIPT)
	host.add_child(light)
	await process_frame
	if light.texture == null:
		errors.append("IntroMouseTestLight should initialize its PointLight2D texture.")
	host.remove_child(light)
	if light.enabled:
		errors.append("IntroMouseTestLight._exit_tree should disable light instead of clearing texture.")
	light.free()
	host.queue_free()
	await process_frame


func _test_scene_transition_clears_transient_mana_charge(errors: Array[String]) -> void:
	var runtime := root.get_node_or_null("PlayerRuntime")
	if runtime == null:
		errors.append("PlayerRuntime autoload is missing.")
		return

	var host := Node2D.new()
	root.add_child(host)
	var p1 := PLAYER_SCENE.instantiate()
	host.add_child(p1)
	await process_frame

	p1.mana_2_amount = 300.0
	p1.mana_amount = 300.0
	runtime.capture_player(p1)

	var p2 := PLAYER_SCENE.instantiate()
	host.add_child(p2)
	await process_frame
	runtime.apply_to_player(p2)

	if not is_zero_approx(float(p2.mana_amount)):
		errors.append("Scene transition leaked active mana_amount=%.1f into spawned player." % float(p2.mana_amount))
	if not is_equal_approx(float(p2.mana_2_amount), 300.0):
		errors.append("Scene transition should preserve reserve mana_2_amount=300.0 (got %.1f)." % float(p2.mana_2_amount))

	host.queue_free()
	await process_frame


func _test_stuck_attack_charge_clears_on_claim_and_focus_out(errors: Array[String]) -> void:
	var host := Node2D.new()
	root.add_child(host)
	var player := PLAYER_SCENE.instantiate()
	host.add_child(player)
	await process_frame

	player.mana_2_amount = 300.0
	player.clear_mana_charge()

	# Simulate holding Z (attack) to charge mana, then releasing while locked/unnoticed.
	Input.action_press("attack")
	player.update_mana_charge(1.0)
	if float(player.mana_amount) <= 0.0:
		errors.append("Holding attack should charge mana_amount.")

	Input.action_release("attack")
	player.update_mana_charge(0.016)
	if not is_zero_approx(float(player.mana_amount)):
		errors.append("Releasing attack outside handle_input left mana_amount stuck at %.1f." % float(player.mana_amount))

	# Simulate focus-out while charging.
	Input.action_press("attack")
	player.update_mana_charge(1.0)
	player.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	Input.action_release("attack")
	if not is_zero_approx(float(player.mana_amount)):
		errors.append("Window focus out should clear active mana_amount (got %.1f)." % float(player.mana_amount))

	# Simulate reset_transient_input_state (used by intro_bed_arrival restore).
	Input.action_press("attack")
	player.update_mana_charge(1.0)
	player.reset_transient_input_state()
	if not is_zero_approx(float(player.mana_amount)):
		errors.append("reset_transient_input_state should clear mana_amount (got %.1f)." % float(player.mana_amount))
	Input.action_release("attack")

	host.queue_free()
	await process_frame


func _test_manual_mana_assignment_preserved(errors: Array[String]) -> void:
	var host := Node2D.new()
	root.add_child(host)
	var player := PLAYER_SCENE.instantiate()
	host.add_child(player)
	await process_frame

	player.mana_2_amount = 300.0
	player.mana_amount = 300.0
	player.update_mana_charge(0.016)
	if not is_equal_approx(float(player.mana_amount), 300.0):
		errors.append("Manual mana_amount assignment for unit tests was unexpectedly cleared (got %.1f)." % float(player.mana_amount))

	host.queue_free()
	await process_frame
