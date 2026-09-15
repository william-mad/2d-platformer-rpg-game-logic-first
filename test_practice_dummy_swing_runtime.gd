extends SceneTree

## Exercise the real player body/Downed state, without depending on keyboard or
## frame timing. Story-time holds must not turn this physical spacing drill off.
const PLAYER := preload("res://player/player.tscn")
const DUMMY := preload("res://scenes/instances/practice_dummy.tscn")

var failures: Array[String] = []
var knockouts := 0
var fixture: Node2D
var player: Player
var dummy: PracticeDummy


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func(): quit(2))
	fixture = Node2D.new()
	fixture.name = "DummySwingFixture"
	root.add_child(fixture)
	current_scene = fixture
	player = PLAYER.instantiate() as Player
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	dummy = DUMMY.instantiate() as PracticeDummy
	fixture.add_child(dummy)
	dummy.set_process(false)
	dummy.set_physics_process(false)
	dummy.player_knocked_out.connect(func(_victim: Player): knockouts += 1)
	var saves := root.get_node("SaveSystem")
	var flow := root.get_node("GameplayFlow")
	var clock := root.get_node("WorldTime")
	var rest_visual := dummy.body_visual.transform
	var damage_area := dummy.get_node("Damage_Area") as Area2D
	var rest_damage := damage_area.transform
	var base := dummy.body_visual.get_node("Base") as Node2D
	var rest_base := base.global_transform
	var initial_hp := player.hp
	var initial_rope_active: bool = player.rope.active
	var initial_rope_script := player.rope.get_script() as Script

	await _place_player(Vector2(-48, 0))
	_strike(0.0)
	_expect(not dummy.is_swinging() and dummy.get_player_practice_hits_total() == 0, "zero damage cannot start a swing or count practice")
	_strike(1.0)
	_expect(dummy.is_swinging(), "a damaging player hit starts the recoil")
	_expect(absf(dummy.get_swing_angle()) >= deg_to_rad(7.0), "contact immediately kicks the body before the next physics tick")
	_expect(dummy.swing_angle_degrees > 44.0 and dummy.swing_period_seconds < 1.6, "retuned default is wider and quicker than the original rebound")
	dummy._physics_process(0.10)
	_expect(dummy.body_visual.position.x > rest_visual.origin.x + 1.0, "first lobe recoils away from a left-side hitter")
	_expect(not player.is_downed and knockouts == 0, "outbound wind-up gives the hitter time to retreat")
	_expect(absf(dummy.get_swing_angle()) > 0.01, "swing exposes its real animated angle")
	_expect(damage_area.transform.origin.distance_to(dummy.body_visual.transform.origin) < 0.01, "existing hittable body follows the visible body center")
	_expect(is_equal_approx(damage_area.rotation, dummy.body_visual.rotation), "hittable body and visible body rotate together")
	_expect(base.global_transform.is_equal_approx(rest_base), "planted dummy base stays fixed while its body swings")
	_expect(dummy.get_attack_aim_position().distance_to(damage_area.global_position) < 0.01, "attack aim tracks the moving body")
	_expect(dummy.get_swing_danger_radius() >= 100.0, "reported safe retreat distance covers the physical recoil")

	# Neither pauses nor silent modals may advance the pose or telegraph timer.
	var frozen_angle := dummy.get_swing_angle()
	var frozen_pose := dummy.body_visual.transform
	paused = true
	dummy._physics_process(0.6)
	_expect(is_equal_approx(dummy.get_swing_angle(), frozen_angle) and dummy.body_visual.transform.is_equal_approx(frozen_pose), "full pause freezes recoil even if stepped explicitly")
	paused = false
	var lock: int = flow.acquire_world_progression_lock(self, &"dummy_swing_test")
	dummy._physics_process(0.6)
	_expect(is_equal_approx(dummy.get_swing_angle(), frozen_angle) and knockouts == 0, "modal world lock freezes recoil and contact")
	flow.release_world_progression_lock(lock, self)
	var hold: int = clock.acquire_clock_hold(self)
	var story_hour: float = clock.get_total_hours()
	dummy._physics_process(0.10)
	_expect(not is_equal_approx(dummy.get_swing_angle(), frozen_angle), "a story-clock hold still allows physical recoil")
	_expect(is_equal_approx(clock.get_total_hours(), story_hour), "advancing recoil does not advance the story clock")
	clock.release_clock_hold(hold, self)

	# Repeated punches cannot restart the safe wind-up and stunlock the hazard.
	var found_return := false
	for tick in range(120):
		if tick % 3 == 0:
			_strike(0.01)
		dummy._physics_process(1.0 / 120.0)
		found_return = found_return or dummy.body_visual.position.x < rest_visual.origin.x - 1.0
		if player.is_downed:
			break
	_expect(found_return, "body swings back toward the hitter after the first lobe")
	_expect(player.is_downed and knockouts == 1, "remaining in the returning body's path enters the real Downed state")
	_expect(is_equal_approx(player.hp, initial_hp) and not player.dead, "practice knockdown causes no health damage or defeat")
	_expect(player.current_state is PlayerStateDowned, "practice uses the existing player recovery state")
	_expect(player.rope.active == initial_rope_active and player.rope.get_script() == initial_rope_script, "practice leaves rope activation and implementation unchanged")
	_expect(player.idle_sprite.material is ShaderMaterial and player.combat_sprite.material is ShaderMaterial, "practice impact flashes both recovery and attack visuals")
	player._damage_flash._tween.custom_step(player.damage_flash_peak_seconds + 0.001)
	var flash := player.idle_sprite.material as ShaderMaterial
	if flash != null:
		var flash_color: Color = flash.get_shader_parameter("flash_color")
		_expect(flash_color.r > 0.9 and flash_color.g < 0.2 and flash_color.b < 0.2, "practice flash visibly fades red")
	_expect(player.velocity.x < 0.0 and player.velocity.y < 0.0 and player.knockback_timer > 0.0, "left-side impact recoils upward and away despite Downed entry")
	var before_recoil := player.global_position
	player._physics_process(1.0 / 60.0)
	_expect(player.global_position.x < before_recoil.x and player.global_position.y < before_recoil.y, "normal physics actually moves the knocked-down body")
	player._stop_damage_flash()
	_expect(player.idle_sprite.material == null and player.combat_sprite.material == null, "ending practice flash restores original materials")
	_recover_player()
	for tick in range(480):
		dummy._physics_process(1.0 / 120.0)
	_expect(knockouts == 1 and not player.is_downed, "the same swing cannot repeatedly knock down a recovered player")
	_expect(not dummy.is_swinging(), "recoil settles after its bounded duration")
	_expect(dummy.body_visual.transform.is_equal_approx(rest_visual) and damage_area.transform.is_equal_approx(rest_damage), "settling restores the original PC visual and damage transforms")
	dummy.reset_dummy()
	await _place_player(Vector2(-dummy.get_swing_danger_radius() - 40.0, 0))
	_strike(dummy.max_health)
	dummy._physics_process(2.05)
	var pose_before_health_reset := dummy.body_visual.transform
	dummy._process(2.05)
	_expect(is_equal_approx(dummy.current_health, dummy.max_health) and not dummy.is_knocked_down(), "ordinary reset replenishes a depleted target's health")
	_expect(dummy.is_swinging() and dummy.body_visual.transform.is_equal_approx(pose_before_health_reset), "ordinary health reset neither cancels recoil nor snaps its current pose")
	dummy._physics_process(2.0)
	_expect(not dummy.is_swinging(), "health-refreshed recoil still settles at its authored duration")

	# A genuinely new hit creates a new attempt. Large frame deltas still test
	# the path in between visible poses instead of tunnelling through the player.
	dummy.reset_dummy()
	await _place_player(Vector2(-48, 0))
	_strike(1.0)
	dummy._physics_process(1.10)
	_expect(player.is_downed and knockouts == 2, "swept return contact survives a long frame without tunnelling")
	_recover_player()
	dummy.reset_dummy()
	_expect(not dummy.is_swinging() and dummy.body_visual.transform.is_equal_approx(rest_visual), "reset immediately cancels a pending hazard and restores rest")

	# The same knockdown path works from either side; stepping outside the reach
	# before the return avoids it even while the tutorial clock remains held.
	await _place_player(Vector2(48, 0))
	_strike(1.0)
	dummy._physics_process(0.10)
	_expect(dummy.body_visual.position.x < rest_visual.origin.x - 1.0, "right-side hit mirrors the initial recoil")
	dummy._physics_process(1.0)
	_expect(player.is_downed and knockouts == 3, "mirrored return can knock down a right-side player")
	_expect(player.velocity.x > 0.0 and player.velocity.y < 0.0, "right-side impact mirrors the physical recoil")
	_recover_player()
	dummy.reset_dummy()
	await _place_player(Vector2(-48, 0))
	_strike(1.0)
	dummy._physics_process(0.15)
	await _place_player(Vector2(-dummy.get_swing_danger_radius() - 40.0, 0))
	hold = clock.acquire_clock_hold(self)
	for tick in range(480):
		dummy._physics_process(1.0 / 120.0)
	clock.release_clock_hold(hold, self)
	_expect(knockouts == 3 and not player.is_downed, "retreat beyond the moving body avoids the entire return arc")
	dummy.reset_dummy()
	await _place_player(Vector2(-48, -250))
	_strike(1.0)
	dummy._physics_process(1.10)
	_expect(knockouts == 3 and not player.is_downed, "matching horizontal range alone cannot hit a player above the physical arc")

	# A missed first return is consumed, not saved for a later oscillation.
	# Test both mirrored sides, re-hits and a long frame through residual motion.
	for side: float in [-1.0, 1.0]:
		dummy.reset_dummy()
		await _place_player(Vector2(side * 200.0, 0))
		_strike(1.0)
		dummy._physics_process(dummy.swing_period_seconds * 0.8)
		_expect(dummy.is_swinging(), "dummy still animates after its first return expires")
		await _place_player(Vector2(side * 24.0, 0))
		_strike(1.0)
		dummy._physics_process(0.1)
		_expect(knockouts == 3 and not player.is_downed, "re-entering the arc after a miss cannot trigger a late knockdown")
		_strike(1.0)
		dummy._physics_process(dummy.swing_duration_seconds)
		_expect(knockouts == 3 and not player.is_downed, "re-hits and long frames cannot rearm residual oscillations")

	# Depleted contacts neither inflate practice totals nor prolong a reaction.
	dummy.reset_dummy()
	dummy.take_damage(dummy.max_health, player.global_position, player)
	var counted_hits := dummy.get_player_practice_hits_total()
	var reset_before: float = dummy._reset_timer
	dummy._process(0.1)
	var reset_after_tick: float = dummy._reset_timer
	_strike(5.0)
	_expect(dummy.get_player_practice_hits_total() == counted_hits, "a depleted dummy cannot farm counted hits")
	_expect(dummy._reset_timer < reset_before and is_equal_approx(dummy._reset_timer, reset_after_tick), "depleted contacts cannot postpone the normal reset timer")
	saves.load_finished.emit(false, "dummy_swing_failed_load_fixture")
	_expect(dummy.is_swinging(), "a failed load does not mutate the running practice")
	saves.load_finished.emit(true, "dummy_swing_runtime_fixture")
	_expect(not dummy.is_swinging() and dummy.body_visual.transform.is_equal_approx(rest_visual), "loading clears transient swing and visual feedback")
	_expect(damage_area.transform.is_equal_approx(rest_damage), "loading also restores the hittable body's original pose")
	_expect(knockouts == 3, "loading cannot replay an old contact")
	dummy.reset_dummy()
	await _place_player(Vector2(-48, 0))
	_strike(1.0)
	_expect(dummy.is_swinging(), "new practice can start after loading")
	dummy._physics_process(1.1)
	_expect(knockouts == 4 and player.is_downed, "a genuinely new cycle rearms the first return after earlier misses")
	fixture.remove_child(dummy)
	_expect(not dummy.is_swinging(), "scene exit clears transient recoil before reuse")
	dummy.free()
	fixture.queue_free()
	await process_frame
	await process_frame
	if failures.is_empty():
		print("PRACTICE_DUMMY_SWING_RUNTIME_OK")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _place_player(position: Vector2) -> void:
	player.global_position = position
	player.velocity = Vector2.ZERO
	await physics_frame
	await process_frame


func _strike(damage: float) -> void:
	dummy.set_last_damage_tags([&"melee"])
	dummy.take_damage(damage, player.global_position, player)


func _recover_player() -> void:
	player.update_knockout(100.0)
	_expect(not player.is_downed and is_zero_approx(player.knockout_amount), "existing recovery naturally clears practice knockout")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
