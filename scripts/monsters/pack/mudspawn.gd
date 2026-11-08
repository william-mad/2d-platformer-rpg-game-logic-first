class_name Mudspawn extends BeastMonster

## Swamp vermin that fights in numbers. Individually tiny: a quick hop-bite and
## not much else. The twist is on death — the first one to fall splits into two
## minis (unless it was already a mini), so a careless pack sweep can end with
## more mouths than it started with.

const Bite := &"bite"

@export_range(0.4, 1.0, 0.05) var mini_scale: float = 0.6
@export var mini_hp: float = 2.0
@export_range(0.4, 1.2, 0.05, "suffix:px") var bite_range: float = 52.0
@export_range(0.05, 2.0, 0.05, "suffix:s") var bite_windup_seconds: float = 0.3
@export var bite_damage: float = 0.75

var is_mini: bool = false


func _beast_ready() -> void:
	max_hp = 4.0
	alert_radius = 460.0
	chase_radius = 300.0
	chase_walk_speed = 0.0
	touch_damage = 0.5
	if is_mini:
		max_hp = mini_hp
		_visual_scale_mult = mini_scale
		chase_hop_interval_seconds = 1.3
	else:
		progression_kill_reward_id = &"enemy_kill.pack"


func _process_beast_movement(delta: float) -> void:
	_process_hop_cycle(delta, 0.22)


func _get_hop_velocity() -> Vector2:
	match beast_state:
		BeastState.CHASE:
			return Vector2(240.0 * direction_to_target(), -350.0) * (mini_scale if is_mini else 1.0)
		BeastState.ALERT:
			return Vector2(150.0 * direction_to_target(), -300.0)
		_:
			if is_on_wall() or rng.randf() < 0.3:
				idle_direction *= -1.0
			return Vector2(60.0 * idle_direction, -200.0)


func _beast_physics(_delta: float) -> void:
	if attack_phase != AttackPhase.NONE:
		return
	var distance := distance_to_target()
	if distance == INF or not is_on_floor():
		return
	if distance <= bite_range and cooldown_ready(Bite):
		start_attack(Bite, bite_windup_seconds)


func _process_attack_windup(_delta: float) -> void:
	velocity.x = 0.0
	squash(1.2, 0.8)


func _release_attack() -> void:
	face_towards(direction_to_target())
	velocity = Vector2(direction_to_target() * 220.0, -260.0)
	enter_active(0.5)


func _process_attack_active(_delta: float) -> bool:
	if focus_target != null and is_instance_valid(focus_target):
		if global_position.distance_to(focus_target.global_position) <= bite_range + 14.0:
			focus_target.call("take_damage", bite_damage, global_position, self, 6.0)
			set_cooldown(Bite, 1.2)
			enter_recover(0.25)
			return true
	if is_on_floor() and velocity.y >= 0.0:
		enter_recover(0.3)
		return true
	return false


func _on_died() -> void:
	# The split happens before the base death cleanup; minis are final.
	if not is_mini and is_inside_tree():
		_spawn_minis()
	super._on_died()


func _spawn_minis() -> void:
	var scene: PackedScene = load("res://scenes/monsters/pack/mudspawn.tscn")
	if scene == null:
		return
	for side in [-1.0, 1.0]:
		var mini_spawn := scene.instantiate() as Mudspawn
		if mini_spawn == null:
			continue
		mini_spawn.is_mini = true
		var parent := get_tree().current_scene if get_tree() != null else get_parent()
		parent.add_child(mini_spawn)
		mini_spawn.global_position = global_position + Vector2(side * 14.0, -12.0)
		mini_spawn.velocity = Vector2(side * 120.0, -180.0)
		mini_spawn.idle_direction = side
