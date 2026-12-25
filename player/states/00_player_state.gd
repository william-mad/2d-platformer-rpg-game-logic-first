class_name PlayerState extends Node

const SPECIAL_MANA_THRESHOLD_MARGIN_RATIO := 0.001
const SPECIAL_MANA_MIN_THRESHOLD_MARGIN := 0.01

var player : Player
var next_state : PlayerState
var _legacy_physics_transition: PlayerState = null

#state references
@onready var idle: PlayerStateIdle = %Idle
@onready var walk: PlayerStateWalk = %Walk
@onready var run: PlayerStateRun = %Run
@onready var jump: PlayerStateJump = %Jump
@onready var fall: PlayerStateFall = %Fall
@onready var crouch: PlayerStateCrouch = %Crouch
@onready var hidden: PlayerStateHidden = %Hidden
@onready var attack_3: PlayerComboAttackState = %Attack3
@onready var attack_2: PlayerComboAttackState = %Attack2
@onready var attack_1: PlayerComboAttackState = %Attack1
@onready var crouch_attack: PlayerComboAttackState = %CrouchAttack
@onready var dash_state = %Dash
@onready var roll: PlayerStateRoll = %Roll
@onready var special_attack_3: PlayerState = %SpecialAttack3
@onready var special_attack_2: PlayerState = %SpecialAttack2
@onready var special_attack_1: PlayerState = %SpecialAttack1
@onready var ledge_grab: PlayerStateLedgeGrab = %LedgeGrab
@onready var downed: PlayerStateDowned = %Downed
# Optional state: scenes without the WallSlide node simply resolve to null.
@onready var wall_slide: PlayerStateWallSlide = get_node_or_null("%WallSlide") as PlayerStateWallSlide




# what happens when state initialized:
func init() -> void:
	pass


#entering state:
func enter() -> void:
	pass


#exiting state:
func exit() -> void:
	pass


func handle_input(_event : InputEvent) -> PlayerState:
	return next_state


func process(_delta: float) -> PlayerState:
	return next_state


func physics_process(_delta: float) -> PlayerState:
	return next_state


func physics_update_before_move(delta: float) -> void:
	_legacy_physics_transition = physics_process(delta)


func physics_update_after_move(_delta: float) -> PlayerState:
	var transition := _legacy_physics_transition
	_legacy_physics_transition = null
	if transition != null:
		return transition
	return next_state


func can_hide() -> bool:
	var spot := get_current_hidden_spot()
	if spot == null:
		return false
	if spot.has_method("bypasses_hide_skill_requirement") and bool(spot.call("bypasses_hide_skill_requirement")):
		return true
	if player != null and not player.is_player_ability_unlocked(ProgressionIds.ABILITY_HIDE_IN_BUSHES):
		return false
	return true


func can_hide_airborne() -> bool:
	if not can_hide():
		return false
	var spot := get_current_hidden_spot()
	return (
		spot != null
		and spot.has_method("allows_airborne_hide")
		and bool(spot.call("allows_airborne_hide"))
	)


func get_dash_state_from_input(_event: InputEvent) -> PlayerState:
	return dash_state.get_dash_state_from_input(_event)


func get_ground_movement_state() -> PlayerState:
	# Gameplay movement always resumes in Run. Walk remains available as an
	# explicitly enabled scene override for scripted scenes and special occasions.
	return get_ground_movement_state_for_profile(not player.use_walk_locomotion)


func get_ground_movement_state_for_profile(use_running_profile: bool) -> PlayerState:
	if is_zero_approx(player.direction.x):
		return idle
	if use_running_profile:
		return run
	return walk


func get_profile_movement_speed(_use_running_profile: bool) -> float:
	# Keep horizontal air control identical to the player's live run speed,
	# including when a scene explicitly places the player in Walk.
	return player.get_run_speed()


func is_valid_climb_surface_collider(collider: Object) -> bool:
	if player == null:
		return false
	return player.is_valid_climb_surface_collider(collider)


func update_ledge_grab_collider() -> void:
	if player == null or player.ledgegrabcolider == null:
		return
	var can_arm := (
		player.ledgedetec != null
		and player.ledgedetec.enabled
		and player.ledgedetec.is_colliding()
		and is_valid_climb_surface_collider(player.ledgedetec.get_collider())
	)
	var disable_grip := not can_arm
	if player.ledgegrabcolider.disabled != disable_grip:
		player.set_collider_disabled(player.ledgegrabcolider, disable_grip)


func has_valid_ledge_floor_collision() -> bool:
	if player == null:
		return false
	for i in range(player.get_slide_collision_count()):
		var col := player.get_slide_collision(i)
		if col == null:
			continue
		if col.get_normal().y < -0.5 and is_valid_climb_surface_collider(col.get_collider()):
			return true
	return false


func can_enter_ledge_grab() -> bool:
	if player == null or not player.is_on_floor():
		return false
	if player.ongrounddetection != null and player.ongrounddetection.is_colliding():
		return false
	if player.ledgegrabcolider == null or player.ledgegrabcolider.disabled:
		return false
	return has_valid_ledge_floor_collision()


func get_attack_release_state() -> PlayerState:
	var special_state := get_special_attack_release_state()

	if special_state != null:
		return special_state

	return attack_1


func get_crouch_attack_release_state() -> PlayerState:
	var special_state := get_special_attack_release_state()

	if special_state != null:
		return special_state

	return crouch_attack


func get_special_attack_release_state() -> PlayerState:
	if not player.is_mana_awakened() or player.get_mana_charge_max() <= 0.0:
		clear_attack_charge()
		return null

	var base_max := player.get_mana_charge_max()
	var one_third_mana := base_max / 3.0
	var two_thirds_mana := one_third_mana * 2.0
	var full_mana := base_max
	var current_mana := player.mana_amount
	var cost_multiplier := player.get_spell_cost_multiplier()

	if _is_special_tier_unlocked(3, special_attack_3) and has_mana_for_special(current_mana, full_mana):
		return use_special_attack(full_mana * cost_multiplier, special_attack_3)

	if _is_special_tier_unlocked(2, special_attack_2) and has_mana_for_special(current_mana, two_thirds_mana):
		return use_special_attack(two_thirds_mana * cost_multiplier, special_attack_2)

	if _is_special_tier_unlocked(1, special_attack_1) and has_mana_for_special(current_mana, one_third_mana):
		var tier_1_cost := one_third_mana * cost_multiplier
		if special_attack_1.has_method("get_spell_ability_id") and special_attack_1.call("get_spell_ability_id") == ProgressionIds.ABILITY_MANA_CLONE:
			# Mana Clone reserves 100 Max Mana while active instead of burning extra reserve on cast/dismiss.
			tier_1_cost = 0.0
		return use_special_attack(tier_1_cost, special_attack_1)

	clear_attack_charge()
	return null


func _is_special_tier_unlocked(tier: int, special_state: PlayerState) -> bool:
	if special_state != null and special_state.has_method("is_spell_unlocked"):
		return bool(special_state.call("is_spell_unlocked"))
	return player.is_spell_tier_unlocked(tier)


func has_mana_for_special(current_mana: float, required_mana: float) -> bool:
	if current_mana >= required_mana or is_equal_approx(current_mana, required_mana):
		return true

	return required_mana - current_mana <= get_special_mana_threshold_margin(required_mana)


func get_special_mana_threshold_margin(required_mana: float) -> float:
	return maxf(required_mana * SPECIAL_MANA_THRESHOLD_MARGIN_RATIO, SPECIAL_MANA_MIN_THRESHOLD_MARGIN)


func clear_attack_charge() -> void:
	player.clear_mana_charge()


func use_special_attack(mana_cost: float, special_state: PlayerState) -> PlayerState:
	player.spend_mana_2(mana_cost)
	clear_attack_charge()
	return special_state


func get_current_hidden_spot() -> Node2D:
	var closest: Node2D = null
	var closest_distance := INF

	for hidden_spot in get_tree().get_nodes_in_group("hidden_spot"):
		var hidden_spot_node := hidden_spot as Node2D

		if hidden_spot_node == null:
			continue

		if not can_hide_in_spot(hidden_spot_node):
			continue

		var distance := player.global_position.distance_to(hidden_spot_node.global_position)

		if distance < closest_distance:
			closest_distance = distance
			closest = hidden_spot_node

	return closest


func can_hide_in_spot(hidden_spot: Node2D) -> bool:
	if hidden_spot.has_method("contains_player"):
		return bool(hidden_spot.call("contains_player", player))

	var hidden_spot_area := hidden_spot as Area2D

	if hidden_spot_area == null:
		return false

	return hidden_spot_area.get_overlapping_bodies().has(player)
