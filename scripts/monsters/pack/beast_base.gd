class_name BeastMonster extends Monster

## Shared kit for the monster-pack roster. Layers the proven Monster systems
## (touch damage, rope, loot, death) with the roster's common combat grammar:
## a four-state senses/decision machine, committed attack phases whose windups
## are cancelable by hits, hop/walk locomotion, hurt stagger, sprite helpers and
## a shared bolt spawner. Each pack monster layers its unique behavior on top
## by overriding the documented hooks. Pack monsters never fight each other.

enum BeastState {
	IDLE,
	ALERT,
	CHASE,
	DEAD,
}

enum AttackPhase {
	NONE,
	WINDUP,
	ACTIVE,
	RECOVER,
}

const BOLT_SCENE := preload("res://scenes/monsters/pack/beast_bolt.tscn")

@export_group("Senses")
@export_range(24.0, 1600.0, 1.0, "suffix:px") var alert_radius: float = 520.0
@export_range(24.0, 1600.0, 1.0, "suffix:px") var chase_radius: float = 280.0
@export_range(0.1, 30.0, 0.1, "suffix:s") var focus_refresh_seconds: float = 2.5

@export_group("Decision Timing")
@export_range(0.05, 5.0, 0.05, "suffix:s") var decision_interval_seconds: float = 0.4
@export_range(0.0, 5.0, 0.05, "suffix:s") var state_commit_seconds: float = 0.7
@export_range(0.0, 10.0, 0.1, "suffix:s") var minimum_state_seconds: float = 1.0
@export_range(0.0, 1.0, 0.01) var idle_turn_chance_per_decision: float = 0.12

@export_group("Locomotion")
@export var gravity: float = 1500.0
## Flight-style beasts (imps, wisps, bats) disable gravity and manage altitude.
@export var gravity_enabled: bool = true
## Walk profile: 0 speed means the beast stands still and only hops.
@export var chase_walk_speed: float = 0.0
@export var walk_acceleration: float = 1400.0
@export var idle_hop_interval_seconds: float = 3.4
@export var alert_hop_interval_seconds: float = 2.2
@export var chase_hop_interval_seconds: float = 1.6
@export var hop_timing_jitter_ratio: float = 0.3
@export_range(0.0, 1.0, 0.01) var landing_horizontal_retention: float = 0.1
@export var landing_deceleration: float = 1600.0

@export_group("Hurt")
@export_range(0.0, 2.0, 0.01, "suffix:s") var hurt_stagger_seconds: float = 0.28
@export var hurt_stagger_deceleration: float = 900.0
@export_range(0.05, 0.5, 0.01, "suffix:s") var damage_flash_seconds: float = 0.11
@export_range(0.1, 1.0, 0.01, "suffix:s") var damage_flash_cooldown_seconds: float = 0.3

@export_group("Death Cleanup")
@export_range(0.0, 5.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.5
@export_range(0.05, 5.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.65
@export var death_sink_pixels: float = 12.0

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var beast_sprite: AnimatedSprite2D = get_node_or_null("BodyVisual/BeastSprite") as AnimatedSprite2D

var beast_state: BeastState = BeastState.IDLE
var attack_id: StringName = &""
var attack_phase: AttackPhase = AttackPhase.NONE
var attack_phase_timer: float = 0.0
var focus_target: Node2D
var focus_refresh_timer: float = 0.0
var decision_timer: float = 0.0
var state_elapsed_seconds: float = 0.0
var pending_state: BeastState = BeastState.IDLE
var pending_state_timer: float = 0.0
var has_pending_state: bool = false
var hop_timer: float = 0.0
var hop_windup_timer: float = 0.0
var landing_recovery_timer: float = 0.0
var state_transition_timer: float = 0.0
var hurt_stagger_timer: float = 0.0
var damage_flash_timer: float = 0.0
var damage_flash_cooldown_timer: float = 0.0
var idle_direction: float = 1.0
var airborne_from_hop: bool = false
var _visual_scale_mult: float = 1.0
var _speed_buff_timer: float = 0.0
var _speed_buff_mult: float = 1.0
var rng := RandomNumberGenerator.new()
var death_tween: Tween
var _attack_cooldowns: Dictionary = {}


func _ready() -> void:
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.pack"
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	# Subclass config (hp, radii, speeds) must land before Monster seeds hp.
	_beast_ready()
	super._ready()
	add_to_group(&"beast_pack")
	idle_direction = -1.0 if rng.randf() < 0.5 else 1.0
	if beast_sprite != null:
		beast_sprite.play(&"idle")
		beast_sprite.animation_finished.connect(_on_beast_animation_finished)
	_set_beast_state(BeastState.IDLE, true)
	decision_timer = rng.randf_range(0.0, maxf(decision_interval_seconds, 0.05))
	hop_timer = _jittered(idle_hop_interval_seconds)
	_beast_ready()


## Subclass one-time setup (runs after the base is fully initialized).
func _beast_ready() -> void:
	pass


## Subclass per-frame behavior. Runs after senses/decisions, before movement.
func _beast_physics(_delta: float) -> void:
	pass


## Subclass movement between decisions: implement hops, walks, flight...
func _process_beast_movement(_delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * _delta)


## Windup telegraph each frame (squash, pulse, color). Call-super optional.
func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.24)
	squash(lerpf(1.0, 1.16, pulse), lerpf(1.0, 0.84, pulse))


## Called when the windup elapses: commit the attack (fire, dash, jump...).
func _release_attack() -> void:
	pass


## Active-phase frame update; return true when the attack is done.
func _process_attack_active(_delta: float) -> bool:
	return true


## Post-attack recover telegraph.
func _process_attack_recover(_delta: float) -> void:
	squash(1.08, 0.92)


## Subclasses declare committed attacks that survive being hit mid-flight.
func is_attack_committed() -> bool:
	return false


## Extra behavior when damaged (before stagger/knockback applies).
func _on_beast_damaged(_damage_taken: float, _source_position: Vector2, _source: Node) -> void:
	pass


## Extra cleanup when the attack finishes/cancels.
func _on_attack_finished() -> void:
	pass


func _physics_process(delta: float) -> void:
	if dead or beast_state == BeastState.DEAD:
		return

	if gravity_enabled:
		apply_gravity(delta, gravity)
	else:
		velocity.y = move_toward(velocity.y, 0.0, gravity * delta)
	var velocity_after_gravity := velocity
	process_touch_damage(delta)
	_speed_buff_timer = maxf(_speed_buff_timer - delta, 0.0)
	_tick_hurt_stagger(delta)
	damage_flash_timer = maxf(damage_flash_timer - delta, 0.0)
	damage_flash_cooldown_timer = maxf(damage_flash_cooldown_timer - delta, 0.0)
	_update_hurt_tint()
	_tick_cooldowns(delta)

	if hurt_stagger_timer <= 0.0:
		_refresh_focus_target(delta)
		_process_behavior_decision(delta)
		_beast_physics(delta)
		_process_attack_pipeline(delta)
		if attack_phase == AttackPhase.NONE:
			_process_beast_movement(delta)
	_process_beast_motion(delta, velocity_after_gravity)


## Senses ---------------------------------------------------------------------

func _refresh_focus_target(delta: float) -> void:
	focus_refresh_timer = maxf(focus_refresh_timer - delta, 0.0)
	if focus_target != null and (
		not is_instance_valid(focus_target)
		or not is_valid_target(focus_target)
		or global_position.distance_to(focus_target.global_position) > alert_radius * 1.25
	):
		focus_target = null

	if focus_refresh_timer > 0.0:
		return

	focus_refresh_timer = maxf(focus_refresh_seconds, 0.05)
	if focus_target == null:
		focus_target = get_closest_target(alert_radius)


func _process_behavior_decision(delta: float) -> void:
	if attack_phase != AttackPhase.NONE and is_attack_committed():
		return
	if attack_phase == AttackPhase.WINDUP:
		return

	state_elapsed_seconds += delta
	decision_timer = maxf(decision_timer - delta, 0.0)
	if has_pending_state:
		pending_state_timer = maxf(pending_state_timer - delta, 0.0)
	if decision_timer > 0.0:
		return

	decision_timer = maxf(decision_interval_seconds, 0.05)
	var desired := _get_desired_beast_state()
	if desired == beast_state:
		_clear_pending_state()
		if beast_state == BeastState.IDLE and rng.randf() < idle_turn_chance_per_decision:
			idle_direction *= -1.0
		return

	if not has_pending_state or pending_state != desired:
		pending_state = desired
		pending_state_timer = maxf(state_commit_seconds, 0.0)
		has_pending_state = true
		return

	if pending_state_timer > 0.0 or state_elapsed_seconds < minimum_state_seconds:
		return

	_set_beast_state(desired)


func _get_desired_beast_state() -> BeastState:
	if focus_target == null or not is_instance_valid(focus_target):
		return BeastState.IDLE
	var distance := global_position.distance_to(focus_target.global_position)
	if distance <= chase_radius:
		return BeastState.CHASE
	if distance <= alert_radius:
		return BeastState.ALERT
	return BeastState.IDLE


func _set_beast_state(new_state: BeastState, force: bool = false) -> void:
	if not force and beast_state == new_state:
		return
	beast_state = new_state
	state_elapsed_seconds = 0.0
	_clear_pending_state()
	if beast_state != BeastState.DEAD:
		state_transition_timer = 0.25
		hop_timer = minf(hop_timer, _jittered(_get_hop_interval()))
	_play_beast_animation(_get_state_animation())
	_on_beast_state_changed()


func _on_beast_state_changed() -> void:
	pass


func _clear_pending_state() -> void:
	has_pending_state = false
	pending_state = beast_state
	pending_state_timer = 0.0


func is_valid_combat_target(candidate: Node2D) -> bool:
	return _is_valid_combat_target(candidate)


func _get_hop_interval() -> float:
	match beast_state:
		BeastState.ALERT:
			return alert_hop_interval_seconds
		BeastState.CHASE:
			return chase_hop_interval_seconds
		_:
			return idle_hop_interval_seconds


## Attacks --------------------------------------------------------------------

func start_attack(id: StringName, windup_seconds: float) -> bool:
	if attack_phase != AttackPhase.NONE or id == &"":
		return false
	attack_id = id
	attack_phase = AttackPhase.WINDUP
	attack_phase_timer = maxf(windup_seconds, 0.05)
	_play_beast_animation(&"attack", true)
	return true


func _process_attack_pipeline(delta: float) -> void:
	match attack_phase:
		AttackPhase.WINDUP:
			attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
			velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
			_process_attack_windup(delta)
			if attack_phase_timer <= 0.0:
				_release_attack()
		AttackPhase.ACTIVE:
			if _process_attack_active(delta):
				enter_recover()
		AttackPhase.RECOVER:
			attack_phase_timer = maxf(attack_phase_timer - delta, 0.0)
			velocity.x = move_toward(velocity.x, 0.0, landing_deceleration * delta)
			_process_attack_recover(delta)
			if attack_phase_timer <= 0.0:
				_finish_attack()
		_:
			pass


func enter_active(seconds: float) -> void:
	attack_phase = AttackPhase.ACTIVE
	attack_phase_timer = maxf(seconds, 0.0)


func enter_recover(seconds: float = 0.4) -> void:
	attack_phase = AttackPhase.RECOVER
	attack_phase_timer = maxf(seconds, 0.0)
	_on_attack_finished()


func _finish_attack() -> void:
	attack_id = &""
	attack_phase = AttackPhase.NONE
	attack_phase_timer = 0.0
	_play_beast_animation(_get_state_animation())


func cancel_windup() -> void:
	if attack_phase != AttackPhase.WINDUP:
		return
	attack_id = &""
	attack_phase = AttackPhase.NONE
	attack_phase_timer = 0.0
	_on_attack_finished()
	_play_beast_animation(_get_state_animation())


func set_cooldown(id: StringName, seconds: float) -> void:
	_attack_cooldowns[id] = maxf(seconds, 0.0)


func cooldown_ready(id: StringName) -> bool:
	return float(_attack_cooldowns.get(id, 0.0)) <= 0.0


func _tick_cooldowns(delta: float) -> void:
	for key in _attack_cooldowns.keys():
		_attack_cooldowns[key] = maxf(float(_attack_cooldowns[key]) - delta, 0.0)


func _get_current_windup_seconds() -> float:
	return 0.3


## Targeting helpers ----------------------------------------------------------

func distance_to_target() -> float:
	if focus_target == null or not is_instance_valid(focus_target):
		return INF
	return global_position.distance_to(focus_target.global_position)


func direction_to_target() -> float:
	if focus_target != null and is_instance_valid(focus_target):
		var direction := signf(focus_target.global_position.x - global_position.x)
		if not is_zero_approx(direction):
			return direction
	return idle_direction


func face_towards(direction_x: float) -> void:
	if not is_zero_approx(direction_x):
		idle_direction = signf(direction_x)
		if beast_sprite != null:
			beast_sprite.flip_h = idle_direction < 0.0


## Locomotion ----------------------------------------------------------------

## Generic hop profile: (horizontal, vertical) per state; override to restyle.
func _get_hop_velocity() -> Vector2:
	var direction := direction_to_target()
	match beast_state:
		BeastState.ALERT:
			return Vector2(200.0 * direction, -360.0)
		BeastState.CHASE:
			return Vector2(380.0 * direction, -480.0)
		_:
			if is_on_wall() or rng.randf() < 0.2:
				idle_direction *= -1.0
			return Vector2(80.0 * idle_direction, -210.0)


## Shared hop cycle with windup/landing recovery. Walk-style beasts override
## _process_beast_movement and never call this.
func _process_hop_cycle(delta: float, _windup_seconds: float) -> void:
	if state_transition_timer > 0.0:
		state_transition_timer = maxf(state_transition_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		return

	if not is_on_floor():
		airborne_from_hop = true
		return

	if airborne_from_hop:
		airborne_from_hop = false
		velocity.x *= clampf(landing_horizontal_retention, 0.0, 1.0)
		landing_recovery_timer = maxf(0.22, 0.0)

	if landing_recovery_timer > 0.0:
		landing_recovery_timer = maxf(landing_recovery_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, landing_deceleration * delta)
		return

	if hop_windup_timer > 0.0:
		hop_windup_timer = maxf(hop_windup_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		squash(1.14, 0.86)
		if hop_windup_timer <= 0.0:
			var hop := _get_hop_velocity()
			velocity = hop
			face_towards(hop.x)
			_play_beast_animation(&"walk")
		return

	hop_timer = maxf(hop_timer - delta, 0.0)
	if hop_timer <= 0.0:
		hop_windup_timer = maxf(0.3, 0.0)
		return


func _tick_hurt_stagger(delta: float) -> void:
	if hurt_stagger_timer <= 0.0:
		return
	hurt_stagger_timer = maxf(hurt_stagger_timer - delta, 0.0)
	velocity.x = move_toward(velocity.x, 0.0, hurt_stagger_deceleration * delta)
	if hurt_stagger_timer <= 0.0:
		squash(1.0, 1.0)


## Motion + rope --------------------------------------------------------------

func _process_beast_motion(delta: float, velocity_after_gravity: Vector2) -> void:
	velocity = Rope.finalize_attached_body_velocity(self, velocity, velocity_after_gravity, delta)
	move_and_slide()


## Damage / death -------------------------------------------------------------

## Subclasses gate incoming damage here (guards, curls, glides, hards).
func _incoming_damage_multiplier(_amount: float, _damage_source_position: Vector2, _source: Node) -> float:
	return 1.0


## Subclasses return true while untouchable (buried, phased).
func _beast_immune_to_damage() -> bool:
	return false


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	if _beast_immune_to_damage():
		return
	super.take_damage(
		amount * _incoming_damage_multiplier(amount, damage_source_position, damage_source),
		damage_source_position,
		damage_source,
		knockout_damage
	)


## Rooster-style morale buffs: multiplies hop/walk speeds while active.
func apply_speed_buff(multiplier: float, seconds: float) -> void:
	_speed_buff_mult = maxf(multiplier, 0.1)
	_speed_buff_timer = maxf(seconds, 0.1)


func _current_speed_mult() -> float:
	return _speed_buff_mult if _speed_buff_timer > 0.0 else 1.0

func _on_damaged(
	damage_taken: float,
	damage_source_position: Vector2,
	damage_source: Node,
	_knockout_damage: float
) -> void:
	_on_beast_damaged(damage_taken, damage_source_position, damage_source)
	if damage_flash_cooldown_timer <= 0.0:
		damage_flash_timer = maxf(damage_flash_seconds, 0.05)
		damage_flash_cooldown_timer = maxf(damage_flash_cooldown_seconds, damage_flash_timer)
	_update_hurt_tint()
	if is_attack_committed():
		return
	if hurt_stagger_timer <= 0.0:
		apply_knockback_from(damage_source_position)
	hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)
	cancel_windup()
	_play_beast_animation(&"idle")


func _update_hurt_tint() -> void:
	if beast_sprite == null:
		return
	beast_sprite.modulate = Color(1.0, 0.25, 0.2, 1.0) if damage_flash_timer > 0.0 else Color.WHITE


func _on_died() -> void:
	beast_state = BeastState.DEAD
	attack_id = &""
	attack_phase = AttackPhase.NONE
	squash(1.25, 0.4)
	_play_beast_animation(&"idle")
	set_physics_process(false)
	_start_death_cleanup()


func _start_death_cleanup() -> void:
	if death_tween != null and death_tween.is_valid():
		death_tween.kill()
	if not is_inside_tree():
		queue_free()
		return
	death_tween = create_tween()
	death_tween.tween_interval(maxf(death_fade_delay_seconds, 0.0))
	death_tween.tween_property(self, "modulate", Color(modulate.r, modulate.g, modulate.b, 0.0), maxf(death_fade_seconds, 0.05))
	death_tween.parallel().tween_property(self, "position:y", position.y + death_sink_pixels, maxf(death_fade_seconds, 0.05))
	death_tween.tween_callback(Callable(self, "queue_free"))


## Visual helpers -------------------------------------------------------------

## Grounded pivot squash: scales the visual toward/away from its base.
func squash(scale_x: float, scale_y: float) -> void:
	if body_visual != null:
		body_visual.scale = Vector2(scale_x, scale_y) * _visual_scale_mult


func _jittered(base_seconds: float) -> float:
	var safe_base := maxf(base_seconds, 0.05)
	var jitter := safe_base * clampf(hop_timing_jitter_ratio, 0.0, 1.0)
	return rng.randf_range(safe_base - jitter, safe_base + jitter)


func _play_beast_animation(animation_name: StringName, restart: bool = false) -> void:
	if beast_sprite == null or beast_sprite.sprite_frames == null:
		return
	if not beast_sprite.sprite_frames.has_animation(animation_name):
		return
	if beast_sprite.animation == animation_name and beast_sprite.is_playing() and not restart:
		return
	beast_sprite.play(animation_name)


func _on_beast_animation_finished() -> void:
	if beast_sprite == null or attack_phase != AttackPhase.NONE:
		return
	_play_beast_animation(&"idle")


func _get_state_animation() -> StringName:
	match beast_state:
		BeastState.CHASE:
			return &"walk"
		BeastState.ALERT:
			return &"walk"
		_:
			return &"idle"


## Bolts -----------------------------------------------------------------------

## Shared ranged attack: fires a beast_bolt with arc or straight flight.
func spawn_bolt(
	muzzle_offset: Vector2,
	bolt_velocity: Vector2,
	damage: float,
	knockout_damage: float,
	options: Dictionary = {}
) -> BeastBolt:
	var bolt := BOLT_SCENE.instantiate() as BeastBolt
	if bolt == null:
		return null
	bolt.damage = damage
	bolt.knockout_damage = knockout_damage
	bolt.gravity_acceleration = float(options.get("gravity", 0.0))
	bolt.lifetime_seconds = float(options.get("lifetime", 1.6))
	bolt.spin_speed = float(options.get("spin", 0.0))
	bolt.bolt_scale = float(options.get("scale", 1.0))
	bolt.bolt_color = options.get("color", Color(1.0, 0.9, 0.5, 1.0))
	bolt.hit_monsters = bool(options.get("hit_monsters", false))
	bolt.burst_radius = float(options.get("burst_radius", 0.0))
	bolt.burst_damage = float(options.get("burst_damage", 0.0))
	bolt.burst_knockout = float(options.get("burst_knockout", 0.0))
	bolt.burst_color = options.get("burst_color", Color(1.0, 0.6, 0.2, 0.7))
	bolt.pull_strength = float(options.get("pull", 0.0))
	bolt.boomerang_return_delay = float(options.get("boomerang_delay", 0.0))
	bolt.source = self
	var parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
	parent.add_child(bolt)
	bolt.global_position = global_position + muzzle_offset
	bolt.launch(bolt_velocity, self)
	return bolt


## Ballistic solve: initial velocity to land at target_offset after flight_time.
func solve_arc_velocity(from: Vector2, to: Vector2, flight_time: float, gravity_value: float) -> Vector2:
	var safe_time := maxf(flight_time, 0.05)
	var safe_gravity := maxf(gravity_value, 1.0)
	return Vector2(
		(to.x - from.x) / safe_time,
		(to.y - from.y - 0.5 * safe_gravity * safe_time * safe_time) / safe_time
	)
