class_name PlayerComboAttackState
extends PlayerState

@export var combo_definition: ComboDefinition
@export var attack_index: int = 0
@export_enum("standing", "crouch") var moveset_slot: String = "standing"

var attack_timer: float = 0.0
var combo_requested: bool = false
var current_attack: AttackDefinition
var facing_x: float = 1.0
var _strike_started: bool = false
var attack_rate: float = 1.0
var _restart_buffer: float = 0.0
var _jump_buffer: float = 0.0
var _dash_buffer: float = 0.0
var _dash_direction: float = 1.0


func init() -> void:
	var progression := get_node("/root/ProgressionSystem")
	var flow := get_node("/root/GameplayFlow")
	if not progression.progression_restored.is_connected(_clear_recovery_buffers):
		progression.progression_restored.connect(_clear_recovery_buffers)
	if not flow.world_progression_lock_changed.is_connected(_on_world_lock_changed):
		flow.world_progression_lock_changed.connect(_on_world_lock_changed)


func _on_world_lock_changed(locked: bool) -> void:
	if locked:
		_clear_recovery_buffers()


func enter() -> void:
	# Committing a strike readies running after recovery. Do not skip the attack
	# state itself; stationary attacks still recover to Idle, and crouch is honored.
	run.enable_running()
	current_attack = _get_current_attack()
	# Snapshot once. A rank gained on contact only accelerates the NEXT strike.
	# This clock drives both the authored poses and contact/cancel windows.
	attack_rate = player.get_attack_mastery_rate(current_attack)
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
	_clear_recovery_buffers()
	attack_rate = 1.0


func handle_input(event: InputEvent) -> PlayerState:
	if current_attack == null:
		return null
	if event.is_action_pressed("attack"):
		# A fresh hold belongs to the existing mana-charge path, not an old tap.
		combo_requested = false
		_restart_buffer = 0.0
	if event.is_action_released("attack"):
		var special_state := get_special_attack_release_state()
		if special_state != null:
			return special_state
		# One completed tap queues one follow-up, including taps during startup.
		combo_requested = current_attack != null
		_restart_buffer = current_attack.recovery_input_buffer_seconds

	# Detect the normal double tap even just before recovery. Suppress its facing
	# side effect until the strike is harmless; mana and rope handlers are untouched.
	var requested_dash: PlayerState = dash_state.get_dash_state_from_input(event, false)
	if requested_dash == dash_state:
		_dash_direction = dash_state.dash_direction
		if _has_reached_recovery():
			player.apply_facing_left(_dash_direction < 0.0)
			return dash_state
		_dash_buffer = current_attack.recovery_input_buffer_seconds
	if event.is_action_pressed("jump") and not event.is_echo():
		if _has_reached_recovery() and current_attack.allow_ground_jump_cancel and player.is_on_floor():
			return jump
		_jump_buffer = current_attack.recovery_input_buffer_seconds
	return _consume_recovery_exit()


func process(delta: float) -> PlayerState:
	_restart_buffer = maxf(0.0, _restart_buffer - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_dash_buffer = maxf(0.0, _dash_buffer - delta)
	attack_timer -= delta * attack_rate
	_update_attack_timeline()
	if current_attack == null:
		return null
	var recovery_exit := _consume_recovery_exit()
	if recovery_exit != null:
		return recovery_exit

	if combo_requested and _is_combo_window_open():
		var next_combo_state := _get_next_combo_state()
		if next_combo_state != null:
			combo_requested = false
			return next_combo_state

	# A finisher cannot skip recovery, but its final completed tap can start a new
	# sequence. This is one input, never held-Z auto-attacking or an unbounded queue.
	if attack_timer <= 0.0 and _restart_buffer > 0.0:
		var restart: PlayerState = crouch_attack if (
			player.is_on_floor() and Input.is_action_pressed("crouch") and not player.is_rope_pay_out_control_active()
		) else attack_1
		if restart == self:
			exit()
			enter()
			return null
		return restart

	# Held movement is already an input buffer. Free the last sliver of recovery
	# only when no follow-up is pending; do not interrupt startup/contact or crouch.
	if _has_reached_recovery() and not combo_requested and _jump_buffer <= 0.0 and player.is_on_floor():
		if attack_timer <= current_attack.movement_exit_seconds * attack_rate and not is_zero_approx(player.direction.x):
			if not Input.is_action_pressed("crouch"):
				return get_ground_movement_state()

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


func _consume_recovery_exit() -> PlayerState:
	if not _has_reached_recovery():
		return null
	if _dash_buffer > 0.0 and Time.get_ticks_msec() >= dash_state.cooldown_end_msec:
		dash_state.dash_direction = _dash_direction
		player.apply_facing_left(_dash_direction < 0.0)
		return dash_state
	if _jump_buffer > 0.0 and player.is_on_floor():
		if current_attack.allow_ground_jump_cancel or attack_timer <= 0.0:
			return jump
	return null


func _clear_recovery_buffers() -> void:
	combo_requested = false
	_restart_buffer = 0.0
	_jump_buffer = 0.0
	_dash_buffer = 0.0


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
		if current_attack == null:
			return
	if elapsed >= current_attack.startup_seconds + current_attack.active_seconds:
		if player.attack_hitbox.active_definition != null:
			player.attack_hitbox.cancel()


func _has_reached_recovery() -> bool:
	return current_attack != null and (
		current_attack.state_duration - attack_timer
		>= current_attack.startup_seconds + current_attack.active_seconds
	)


func _get_current_attack() -> AttackDefinition:
	var selected_combo := player.get_attack_combo(combo_definition, StringName(moveset_slot))
	if selected_combo == null:
		return null

	return selected_combo.get_attack(attack_index)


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
		if combo_state.moveset_slot == moveset_slot and combo_state.combo_definition == combo_definition and combo_state.attack_index == attack_index + 1 and combo_state._get_current_attack() != null:
			return combo_state

	return null
