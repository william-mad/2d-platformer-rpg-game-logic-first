class_name Snapvine extends BeastMonster

## Rooted ambusher plant. Cannot move: it punishes standing near it with a
## tongue lash or a grabbing pull that drags prey into its jaws, and spits
## seed volleys at range. Its windups are long and loudly telegraphed, so the
## fight is about spacing, not reflexes.

const Lash := &"lash"
const Grab := &"grab"
const Spit := &"spit"

@export_range(24.0, 300.0, 1.0, "suffix:px") var lash_range: float = 92.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var lash_windup_seconds: float = 0.5
@export var lash_damage: float = 1.5
@export_range(24.0, 300.0, 1.0, "suffix:px") var grab_range: float = 150.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var grab_windup_seconds: float = 0.7
@export var grab_damage: float = 1.0
@export var grab_pull_speed: float = 420.0
@export_range(24.0, 600.0, 1.0, "suffix:px") var spit_min_range: float = 110.0
@export_range(24.0, 700.0, 1.0, "suffix:px") var spit_max_range: float = 420.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var spit_windup_seconds: float = 0.6
@export var spit_seed_count: int = 3
@export var spit_seed_damage: float = 0.75
@export_range(200.0, 900.0, 10.0, "suffix:px/s²") var seed_gravity: float = 900.0


func _beast_ready() -> void:
	max_hp = 10.0
	chase_walk_speed = 0.0
	alert_radius = 460.0
	chase_radius = 220.0
	touch_damage = 0.5
	touch_damage_enabled = true


func _process_beast_movement(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, walk_acceleration * delta)
	# Writhe in place so it never reads as frozen.
	if attack_phase == AttackPhase.NONE:
		squash(1.0 + 0.04 * sin(Time.get_ticks_msec() / 240.0), 1.0 - 0.04 * sin(Time.get_ticks_msec() / 240.0))


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF:
		return
	if distance <= lash_range * 0.7 and cooldown_ready(Lash):
		start_attack(Lash, lash_windup_seconds)
	elif distance <= grab_range and cooldown_ready(Grab) and not cooldown_ready(Lash):
		start_attack(Grab, grab_windup_seconds)
	elif distance >= spit_min_range and distance <= spit_max_range and cooldown_ready(Spit):
		start_attack(Spit, spit_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	var windup_total := _get_current_windup_seconds()
	var elapsed := maxf(windup_total - attack_phase_timer, 0.0)
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU / 0.22)
	squash(lerpf(1.0, 0.84, pulse), lerpf(1.0, 1.2, pulse))


func _get_current_windup_seconds() -> float:
	match attack_id:
		Lash:
			return lash_windup_seconds
		Grab:
			return grab_windup_seconds
		_:
			return spit_windup_seconds


func _release_attack() -> void:
	face_towards(direction_to_target())
	match attack_id:
		Lash:
			enter_active(0.2)
		Grab:
			_fire_grab()
		Spit:
			_fire_seeds()


func _process_attack_active(_delta: float) -> bool:
	if attack_id == Lash and attack_phase_timer > 0.16 and focus_target != null and is_instance_valid(focus_target):
		# The lash lands mid-swing on everything in front of the maw.
		if global_position.distance_to(focus_target.global_position) <= lash_range + 24.0:
			focus_target.call("take_damage", lash_damage, global_position, self, 10.0)
	return true


func _fire_grab() -> void:
	if focus_target == null or not is_instance_valid(focus_target):
		enter_recover(0.4)
		return
	var muzzle := global_position + Vector2(idle_direction * 16.0, -30.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target.has_method("get_attack_aim_position") else focus_target.global_position
	var bolt_velocity := solve_arc_velocity(muzzle, aim, 0.42, seed_gravity * 0.4)
	spawn_bolt(
		Vector2(idle_direction * 16.0, -30.0),
		bolt_velocity,
		grab_damage,
		10.0,
		{
			"gravity": seed_gravity * 0.4,
			"pull": grab_pull_speed,
			"color": Color(0.55, 0.85, 0.35, 1.0),
			"lifetime": 0.9,
		}
	)
	enter_recover(0.55)
	set_cooldown(Grab, 3.2)


func _fire_seeds() -> void:
	var muzzle := global_position + Vector2(idle_direction * 14.0, -26.0)
	var aim: Vector2 = focus_target.get_attack_aim_position() if focus_target != null and is_instance_valid(focus_target) and focus_target.has_method("get_attack_aim_position") else global_position + Vector2(idle_direction * 200.0, -20.0)
	var bolt_velocity := solve_arc_velocity(muzzle, aim, 0.6, seed_gravity)
	for index in range(spit_seed_count):
		var spread := Vector2(0.0, (float(index) - float(spit_seed_count - 1) / 2.0) * 46.0)
		spawn_bolt(
			Vector2(idle_direction * 14.0, -26.0),
			bolt_velocity + spread,
			spit_seed_damage,
			6.0,
			{
				"gravity": seed_gravity,
				"color": Color(0.45, 0.72, 0.3, 1.0),
				"lifetime": 1.1,
				"spin": 7.0,
			}
		)
	enter_recover(0.45)
	set_cooldown(Spit, 2.4)
