class_name BogLurker extends BeastMonster

## Swamburied ambush predator. Waits underground, indistinguishable from
## terrain and untouchable, until prey walks over it — then erupts with dust
## and a claw flurry. Badly hurt, it sinks back down once to lick its wounds.
## Careful steps and watching the mud are the price of passage.

const Erupt := &"erupt"
const Swipe1 := &"swipe1"
const Swipe2 := &"swipe2"

@export var walk_speed: float = 76.0
@export_range(24.0, 400.0, 1.0, "suffix:px") var ambush_trigger_distance: float = 120.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var erupt_windup_seconds: float = 0.5
@export var erupt_damage: float = 1.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var swipe_range: float = 74.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var swipe_windup_seconds: float = 0.32
@export var swipe_damage: float = 1.25
@export_range(0.0, 1.0, 0.05) var reburrow_health_ratio: float = 0.3
@export var reburrow_heal: float = 4.0
@export_range(0.5, 6.0, 0.1, "suffix:s") var reburrow_seconds: float = 3.0

var buried: bool = true
var _buried_timer: float = 0.0
var _has_reburrowed: bool = false
var _combo_step: int = 0


func _beast_ready() -> void:
	max_hp = 14.0
	alert_radius = 300.0
	chase_radius = 260.0
	chase_walk_speed = walk_speed
	touch_damage = 0.5
	touch_damage_enabled = false
	buried = true


func _ready() -> void:
	super._ready()
	if buried:
		_enter_buried_visual()


func _enter_buried_visual() -> void:
	if beast_sprite != null:
		beast_sprite.play(&"special")
		beast_sprite.modulate = Color(1.0, 1.0, 1.0, 0.16)
	squash(1.0, 0.55)


func _process_beast_movement(delta: float) -> void:
	if buried:
		_buried_timer = maxf(_buried_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
		if _buried_timer <= 0.0 and _has_reburrowed == false:
			pass
		# While buried: slow repositioning crawl toward the target's x.
		if focus_target != null and is_instance_valid(focus_target) and not _has_reburrowed:
			var toward := signf(focus_target.global_position.x - global_position.x)
			velocity.x = move_toward(velocity.x, toward * 24.0, walk_acceleration * delta)
		return
	if beast_state == BeastState.IDLE:
		velocity.x = move_toward(velocity.x, idle_direction * 26.0, walk_acceleration * delta)
		if is_on_wall():
			idle_direction *= -1.0
		return
	face_towards(direction_to_target())
	velocity.x = move_toward(velocity.x, direction_to_target() * chase_walk_speed * _current_speed_mult(), walk_acceleration * delta)


func _beast_physics(_delta: float) -> void:
	if buried:
		if _buried_timer > 0.0:
			heal(reburrow_heal * _delta / maxf(reburrow_seconds, 0.1))
			return
		var ambush_distance := distance_to_target()
		if ambush_distance != INF and ambush_distance <= ambush_trigger_distance:
			buried = false
			if beast_sprite != null:
				beast_sprite.modulate = Color.WHITE
			touch_damage_enabled = true
			start_attack(Erupt, erupt_windup_seconds)
			_play_beast_animation(&"attack", true)
		return
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= swipe_range and cooldown_ready(Swipe1) and _combo_step == 0:
		start_attack(Swipe1, swipe_windup_seconds)
	elif distance <= swipe_range and _combo_step == 1 and cooldown_ready(Swipe2):
		start_attack(Swipe2, swipe_windup_seconds * 0.85)
	elif not _has_reburrowed and hp <= max_hp * reburrow_health_ratio:
		_reburrow()


func _reburrow() -> void:
	_has_reburrowed = true
	buried = true
	_buried_timer = reburrow_seconds
	touch_damage_enabled = false
	velocity.x = 0.0
	_enter_buried_visual()
	_play_beast_animation(&"special", true)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.2)
	squash(lerpf(1.0, 0.86, pulse), lerpf(1.0, 1.16, pulse))


func _get_current_windup_seconds() -> float:
	return erupt_windup_seconds if attack_id == Erupt else swipe_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	if attack_id == Erupt:
		enter_active(0.25)
	else:
		enter_active(0.16)


func _process_attack_active(_delta: float) -> bool:
	if focus_target == null or not is_instance_valid(focus_target):
		return true
	var distance := global_position.distance_to(focus_target.global_position)
	match attack_id:
		Erupt:
			if attack_phase_timer > 0.12 and distance <= ambush_trigger_distance + 30.0:
				focus_target.call("take_damage", erupt_damage, global_position, self, 14.0)
		Swipe1:
			if attack_phase_timer > 0.06 and distance <= swipe_range + 28.0:
				focus_target.call("take_damage", swipe_damage, global_position, self, 12.0)
				_combo_step = 1
		Swipe2:
			if attack_phase_timer > 0.06 and distance <= swipe_range + 28.0:
				focus_target.call("take_damage", swipe_damage * 0.9, global_position, self, 12.0)
				_combo_step = 2
	return true


func _finish_attack() -> void:
	if _combo_step >= 2:
		_combo_step = 0
		set_cooldown(Swipe1, 1.1)
	super._finish_attack()


func _beast_immune_to_damage() -> bool:
	return buried


func is_attack_committed() -> bool:
	return attack_id == Erupt and attack_phase != AttackPhase.NONE
