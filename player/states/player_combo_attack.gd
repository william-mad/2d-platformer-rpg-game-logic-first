class_name PlayerComboAttackState
extends PlayerState

@export var combo_definition: ComboDefinition
@export var attack_index: int = 0

var attack_timer: float = 0.0
var combo_requested: bool = false
var current_attack: AttackDefinition
var facing_x: float = 1.0
var _strike_started: bool = false


func enter() -> void:
	# Committing a strike readies running after recovery. Do not skip the attack
	# state itself; stationary attacks still recover to Idle, and crouch is honored.
	run.enable_running()
	current_attack = _get_current_attack()
	attack_timer = current_attack.state_duration if current_attack != null else 0.0
	combo_requested = false
	_strike_started = false
	next_state = null
	if not is_zero_approx(player.direction.x):
		player.apply_facing_left(player.direction.x < 0.0)
	facing_x = -1.0 if player.sprite_2d.flip_h else 1.0
	player.velocity.x = 0.0
	if current_attack != null and current_attack.return_to_crouch_if_held:
		player.colider_stand.disabled = true
		player.colider_crouch.disabled = false
	_do_attack()


func exit() -> void:
	if player != null and player.attack_hitbox != null:
		player.attack_hitbox.cancel()
	if current_attack != null and current_attack.return_to_crouch_if_held:
		player.colider_stand.disabled = false
		player.colider_crouch.disabled = true
	attack_timer = 0.0
	combo_requested = false
	current_attack = null


func handle_input(event: InputEvent) -> PlayerState:
	if event.is_action_released("attack"):
		var special_state := get_special_attack_release_state()
		if special_state != null:
			return special_state
		# One completed tap queues one follow-up, including taps during startup.
		combo_requested = current_attack != null

	if _has_reached_recovery():
		var requested_dash := get_dash_state_from_input(event)
		if requested_dash != null:
			return requested_dash
		if event.is_action_pressed("jump") and current_attack.allow_ground_jump_cancel and player.is_on_floor():
			return jump

	return null


func process(delta: float) -> PlayerState:
	attack_timer -= delta
	_update_attack_timeline()

	if combo_requested and _is_combo_window_open():
		var next_combo_state := _get_next_combo_state()
		if next_combo_state != null:
			combo_requested = false
			return next_combo_state

	if attack_timer > 0.0:
		return null

	combo_requested = false

	if player.is_on_floor():
		if (
			Input.is_action_pressed("crouch")
			and not player.is_rope_pay_out_control_active()
		):
			return crouch
		if Input.is_action_pressed("jump"):
			return jump
		return get_ground_movement_state()

	return fall


func physics_process(_delta: float) -> PlayerState:
	if current_attack == null:
		player.velocity.x = 0.0
		return null

	# Plant the feet on recovery; reverse input cannot turn an extended fist.
	var forward_input := maxf(player.direction.x * facing_x, 0.0)
	player.velocity.x = 0.0 if _has_reached_recovery() else (
		facing_x * forward_input * player.get_run_speed() * current_attack.move_speed_multiplier
	)
	return null


func _do_attack() -> void:
	if current_attack == null:
		return

	if current_attack.animation_name != &"":
		player.animation_player.play(String(current_attack.animation_name))
		# One clock drives the pose, damage window and combo recovery, including
		# frame-rate dips and gameplay control pauses.
		player.animation_player.pause()
		player.seek_animation_pose(0.0)
	_update_attack_timeline()


func _update_attack_timeline() -> void:
	if current_attack == null:
		return
	var elapsed := maxf(current_attack.state_duration - attack_timer, 0.0)
	player.seek_animation_pose(minf(elapsed, current_attack.state_duration))
	if not _strike_started and elapsed >= current_attack.startup_seconds:
		_strike_started = true
		# The activation samples overlaps immediately, so a slow frame that spans
		# the entire contact window still resolves a single strike.
		player.attack_hitbox.activate(current_attack, player, facing_x, false)
	if elapsed >= current_attack.startup_seconds + current_attack.active_seconds:
		if player.attack_hitbox.active_definition != null:
			player.attack_hitbox.cancel()


func _has_reached_recovery() -> bool:
	return current_attack != null and (
		current_attack.state_duration - attack_timer
		>= current_attack.startup_seconds + current_attack.active_seconds
	)


func _get_current_attack() -> AttackDefinition:
	if combo_definition == null:
		return null

	return combo_definition.get_attack(attack_index)


func _is_combo_window_open() -> bool:
	if current_attack == null:
		return false

	return current_attack.combo_window_seconds > 0.0 and _has_reached_recovery() and attack_timer <= current_attack.combo_window_seconds


func _get_next_combo_state() -> PlayerComboAttackState:
	var states_node := get_parent()
	if states_node == null:
		return null

	for child in states_node.get_children():
		var combo_state := child as PlayerComboAttackState
		if combo_state == null or combo_state == self:
			continue
		if combo_state.combo_definition == combo_definition and combo_state.attack_index == attack_index + 1:
			return combo_state

	return null
