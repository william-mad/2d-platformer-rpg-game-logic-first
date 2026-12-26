class_name PlayerClone
extends CharacterBody2D

## Self-contained Mana Clone actor that reuses PlayerVisualRig (identical sprites
## & AnimationLibrary as Player) with an arcane shimmer, lives strictly in group
## &"player_clone" on non-blocking Layer 13, calms Mom via MomRelaxRadius, helps
## with chores/tasks, and engages nearby monsters in full melee combat using its
## learned CloneBattleMove repertoire with a small fragile HP pool.

signal dispersed(clone: PlayerClone)
signal task_work_stepped(task_id: StringName, work_done: float, remaining_work: float)
signal task_completed(task_id: StringName)
signal combat_engaged(target: Node2D)
signal combat_attack_landed(target: Node2D, move_id: StringName, attack_id: StringName, damage: float)
signal damaged(amount: float, remaining_hp: float, source: Node)
signal defeated(clone: PlayerClone)

enum State {
	FOLLOW_OR_ASSIST_MOM,
	MOVE_TO_TASK,
	PERFORM_TASK,
	FIGHT_MONSTER,
	DISPERSE,
}

const CLONE_GROUP: StringName = &"player_clone"
const CLONE_COLLISION_LAYER: int = 4096 # Layer 13 (non-blocking player clone)
const CLONE_COLLISION_MASK: int = 513 # Layer 1 terrain + Layer 10 one-way platform
const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const PLAYER_CLONE_SYSTEM_PATH: String = "/root/PlayerCloneSystem"
const FALLBACK_UNARMED_MOVE: CloneBattleMove = preload("res://data/combat/clone_moves/clone_unarmed_combo.tres")
const PUNCH_IMPACT_SCRIPT: Script = preload("res://player/scripts/punch_impact.gd")
const MONSTER_GROUPS: Array[StringName] = [&"monster", &"monsters", &"enemy", &"enemies"]

@export_group("Locomotion & Domestic AI")
@export_range(40.0, 260.0, 2.0, "suffix:px/s") var walk_speed: float = 128.0
@export_range(0.0, 3000.0, 10.0, "suffix:px/s²") var gravity: float = 1500.0
@export_range(24.0, 180.0, 2.0, "suffix:px") var mom_follow_min_distance: float = 54.0
@export_range(40.0, 220.0, 2.0, "suffix:px") var mom_follow_max_distance: float = 112.0
@export_range(6.0, 48.0, 1.0, "suffix:px") var task_arrival_tolerance: float = 18.0
@export_range(0.25, 2.0, 0.05) var work_speed_multiplier: float = 0.85
@export_range(0.1, 2.0, 0.05, "suffix:s") var task_scan_interval: float = 0.45

@export_group("Melee Combat & Fragile HP")
@export var combat_enabled: bool = true
@export_range(1.0, 20.0, 0.5) var max_hp: float = 3.0
@export_range(80.0, 600.0, 8.0, "suffix:px") var monster_detect_radius: float = 320.0
@export_range(120.0, 800.0, 8.0, "suffix:px") var monster_leash_radius: float = 440.0
@export_range(40.0, 300.0, 4.0, "suffix:px") var monster_vertical_tolerance: float = 180.0
@export_range(80.0, 360.0, 4.0, "suffix:px/s") var combat_run_speed: float = 215.0
@export_range(0.05, 1.0, 0.05, "suffix:s") var monster_scan_interval: float = 0.2
@export_range(0.05, 1.5, 0.05, "suffix:s") var hurt_invulnerability_seconds: float = 0.45
@export_range(0.0, 0.8, 0.02, "suffix:s") var hurt_stagger_seconds: float = 0.18
@export var hurt_knockback_force: Vector2 = Vector2(160.0, -110.0)

@onready var visual_rig: PlayerVisualRig = $PlayerVisualRig
@onready var damage_area: Area2D = get_node_or_null("Damage_Area") as Area2D
@onready var hp_bar: CreatureHpBar = get_node_or_null("HPBar") as CreatureHpBar

var ai_state: State = State.FOLLOW_OR_ASSIST_MOM
var assigned_task_id: StringName = &""
var hp: float = 3.0
var dead: bool = false

var _active_task_target: Node2D = null
var _task_scan_cooldown: float = 0.0
var _position_sync_elapsed: float = 0.0
var _dispersing: bool = false
var _work_anim_timer: float = 0.0
var _facing_left: bool = false

# Combat runtime state
var _combat_target: Node2D = null
var _combat_scan_cooldown: float = 0.0
var _active_move: CloneBattleMove = null
var _active_attack: AttackDefinition = null
var _combo_step_index: int = -1
var _attack_elapsed: float = 0.0
var _attack_hit_ids: Dictionary = {}
var _attack_cooldown: float = 0.0
var _hurt_invuln_timer: float = 0.0
var _hurt_stagger_timer: float = 0.0
var _last_executed_move_id: StringName = &""


func _ready() -> void:
	if not is_in_group(String(CLONE_GROUP)):
		add_to_group(CLONE_GROUP)
	if is_in_group("player"):
		remove_from_group("player")
	collision_layer = CLONE_COLLISION_LAYER
	collision_mask = CLONE_COLLISION_MASK
	z_index = 0
	hp = clampf(hp if hp > 0.0 else max_hp, 0.0, maxf(max_hp, 1.0))
	dead = hp <= 0.0
	_setup_hp_bar()
	if visual_rig != null:
		visual_rig.set_arcane_shimmer(true)
		visual_rig.apply_facing_left(_facing_left)
		visual_rig.play_animation(&"idle")
		visual_rig.play_summon_flourish(0.36)


func _exit_tree() -> void:
	_release_active_task_target()


func configure_from_system(
	spawn_pos: Vector2,
	initial_facing_left: bool,
	task_id: StringName = &"",
	play_summon_fx: bool = true,
	initial_hp: float = -1.0,
	initial_max_hp: float = -1.0
) -> void:
	global_position = spawn_pos
	_facing_left = initial_facing_left
	assigned_task_id = task_id
	ai_state = State.FOLLOW_OR_ASSIST_MOM
	_dispersing = false
	dead = false
	if initial_max_hp > 0.0:
		max_hp = maxf(initial_max_hp, 1.0)
	hp = clampf(initial_hp if initial_hp > 0.0 else max_hp, 1.0, maxf(max_hp, 1.0))
	_active_task_target = null
	_task_scan_cooldown = 0.0
	_clear_combat_state()
	_hurt_invuln_timer = 0.0
	_hurt_stagger_timer = 0.0
	_set_damage_area_enabled(true)
	_setup_hp_bar()
	if visual_rig != null:
		visual_rig.set_arcane_shimmer(true)
		visual_rig.apply_facing_left(_facing_left)
		visual_rig.play_animation(&"idle")
		if play_summon_fx:
			visual_rig.play_summon_flourish(0.36)


func set_assigned_task_id(task_id: StringName) -> void:
	if assigned_task_id == task_id and _active_task_target != null and is_instance_valid(_active_task_target):
		return
	_release_active_task_target()
	assigned_task_id = task_id
	_task_scan_cooldown = 0.0
	if ai_state != State.DISPERSE and ai_state != State.FIGHT_MONSTER:
		ai_state = State.FOLLOW_OR_ASSIST_MOM


func assign_task_target(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not _target_can_clone_perform(target):
		return false
	_release_active_task_target()
	_active_task_target = target
	assigned_task_id = _resolve_target_task_id(target)
	if ai_state != State.DISPERSE and ai_state != State.FIGHT_MONSTER:
		ai_state = State.MOVE_TO_TASK
	return true


func begin_disperse(immediate: bool = false) -> void:
	if _dispersing:
		return
	_dispersing = true
	dead = true
	ai_state = State.DISPERSE
	velocity.x = 0.0
	_clear_combat_state()
	_set_damage_area_enabled(false)
	_release_active_task_target()
	if immediate or visual_rig == null:
		_finish_disperse()
		return
	visual_rig.play_animation(&"idle")
	visual_rig.play_disperse_flourish(0.32, Callable(self, "_finish_disperse"))


func is_dispersing() -> bool:
	return _dispersing or ai_state == State.DISPERSE


func is_working() -> bool:
	return ai_state == State.PERFORM_TASK and _active_task_target != null and is_instance_valid(_active_task_target)


func is_in_combat() -> bool:
	return ai_state == State.FIGHT_MONSTER and _is_valid_monster_target(_combat_target)


func get_combat_target() -> Node2D:
	return _combat_target if _is_valid_monster_target(_combat_target) else null


func get_last_executed_move_id() -> StringName:
	return _last_executed_move_id


func get_current_health() -> float:
	return hp


func get_max_health() -> float:
	return max_hp


func get_hp() -> float:
	return hp


func can_be_targeted_by_monster() -> bool:
	return not _dispersing and not dead and hp > 0.0


func get_learned_battle_moves() -> Array[CloneBattleMove]:
	var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
	if clone_sys != null and clone_sys.has_method("get_available_battle_moves"):
		var raw_moves: Array = clone_sys.call("get_available_battle_moves")
		var typed: Array[CloneBattleMove] = []
		for item in raw_moves:
			var move := item as CloneBattleMove
			if move != null and move.is_valid_move():
				typed.append(move)
		if not typed.is_empty():
			return typed
	return [FALLBACK_UNARMED_MOVE] if FALLBACK_UNARMED_MOVE != null else []


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	_knockout_damage: float = 0.0
) -> void:
	if _dispersing or dead or hp <= 0.0 or amount <= 0.0:
		return
	if _hurt_invuln_timer > 0.0:
		return
	if CombatLayers.is_combat_immune_pair(damage_source, self):
		return

	var prev_hp := hp
	hp = maxf(hp - amount, 0.0)
	var dealt := prev_hp - hp
	_hurt_invuln_timer = maxf(hurt_invulnerability_seconds, 0.05)
	_update_hp_bar()

	var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
	if clone_sys != null and clone_sys.has_method("update_live_clone_hp"):
		clone_sys.call("update_live_clone_hp", self, hp, max_hp)

	var damage_events := get_node_or_null("/root/DamageEvents")
	if damage_events != null and damage_events.has_method("emit_damage_dealt"):
		damage_events.call("emit_damage_dealt", dealt, damage_source, self)

	damaged.emit(dealt, hp, damage_source)

	if hp <= 0.0:
		dead = true
		defeated.emit(self)
		if clone_sys != null and clone_sys.has_method("on_live_clone_defeated"):
			clone_sys.call("on_live_clone_defeated", self)
		if not _dispersing:
			begin_disperse(false)
		return

	# Non-lethal hit: arcane flash, light knockback, and immediately fight back!
	if visual_rig != null:
		visual_rig.play_hit_flash(0.22)
	var kb_dir := signf(global_position.x - damage_source_position.x)
	if is_zero_approx(kb_dir):
		kb_dir = 1.0 if _facing_left else -1.0
	velocity = Vector2(hurt_knockback_force.x * kb_dir, hurt_knockback_force.y)
	_hurt_stagger_timer = maxf(hurt_stagger_seconds, 0.0)

	if combat_enabled and damage_source != null:
		var attacker := CombatLayers.resolve_combat_actor(damage_source) as Node2D
		if _is_valid_monster_target(attacker):
			_engage_monster(attacker)


func get_ai_state() -> State:
	return ai_state


func get_ai_state_name() -> StringName:
	match ai_state:
		State.FOLLOW_OR_ASSIST_MOM:
			return &"FOLLOW_OR_ASSIST_MOM"
		State.MOVE_TO_TASK:
			return &"MOVE_TO_TASK"
		State.PERFORM_TASK:
			return &"PERFORM_TASK"
		State.FIGHT_MONSTER:
			return &"FIGHT_MONSTER"
		State.DISPERSE:
			return &"DISPERSE"
		_:
			return &"UNKNOWN"


func get_active_task_target() -> Node2D:
	if _active_task_target != null and is_instance_valid(_active_task_target):
		return _active_task_target
	return null


func get_current_animation() -> StringName:
	return visual_rig.get_current_animation() if visual_rig != null else &""


func get_active_visual_sprite() -> Sprite2D:
	return visual_rig.get_active_visual_sprite() if visual_rig != null else null


func apply_facing_left(is_left: bool) -> void:
	_facing_left = is_left
	if visual_rig != null:
		visual_rig.apply_facing_left(is_left)


func on_swapped_to_position(new_pos: Vector2, play_fx: bool = true) -> void:
	global_position = new_pos
	velocity = Vector2.ZERO
	_reset_active_attack()
	# Preserve active task assignment so the clone smoothly resumes walking back
	# to its chore or Mom from the player's old position.
	if ai_state == State.PERFORM_TASK:
		if _active_task_target != null and is_instance_valid(_active_task_target):
			if _active_task_target.has_method("end_clone_work"):
				_active_task_target.call("end_clone_work", self)
			elif _active_task_target.has_method("unregister_active_worker"):
				_active_task_target.call("unregister_active_worker", self)
			ai_state = State.MOVE_TO_TASK
		else:
			ai_state = State.FOLLOW_OR_ASSIST_MOM
	_position_sync_elapsed = 0.0
	var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
	if clone_sys != null and clone_sys.has_method("update_live_clone_pose"):
		clone_sys.call("update_live_clone_pose", self, global_position, _facing_left)
	if play_fx and visual_rig != null:
		visual_rig.play_swap_flourish(0.30)


func _physics_process(delta: float) -> void:
	var safe_delta := clampf(delta, 0.0, 0.05)
	_hurt_invuln_timer = maxf(_hurt_invuln_timer - safe_delta, 0.0)
	_attack_cooldown = maxf(_attack_cooldown - safe_delta, 0.0)

	if not is_on_floor():
		velocity.y += gravity * safe_delta
	else:
		velocity.y = maxf(velocity.y, 0.0)

	if _hurt_stagger_timer > 0.0 and ai_state != State.DISPERSE:
		_hurt_stagger_timer = maxf(_hurt_stagger_timer - safe_delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * safe_delta)
		move_and_slide()
		_update_locomotion_animation()
		_sync_live_pose_to_system(safe_delta)
		return

	if combat_enabled and ai_state != State.DISPERSE and ai_state != State.FIGHT_MONSTER:
		_combat_scan_cooldown = maxf(_combat_scan_cooldown - safe_delta, 0.0)
		if _combat_scan_cooldown <= 0.0:
			_combat_scan_cooldown = maxf(monster_scan_interval, 0.05)
			var spotted := _find_nearest_monster(monster_detect_radius)
			if spotted != null:
				_engage_monster(spotted)

	match ai_state:
		State.DISPERSE:
			velocity.x = 0.0
		State.FIGHT_MONSTER:
			_step_fight_monster(safe_delta)
		State.FOLLOW_OR_ASSIST_MOM:
			_step_follow_or_assist_mom(safe_delta)
		State.MOVE_TO_TASK:
			_step_move_to_task(safe_delta)
		State.PERFORM_TASK:
			_step_perform_task(safe_delta)

	move_and_slide()
	_update_locomotion_animation()
	_sync_live_pose_to_system(safe_delta)


func _engage_monster(target: Node2D) -> void:
	if not _is_valid_monster_target(target) or ai_state == State.DISPERSE:
		return
	# Pause active chore without clearing assigned_task_id so the clone resumes after battle.
	if ai_state == State.PERFORM_TASK and _active_task_target != null and is_instance_valid(_active_task_target):
		if _active_task_target.has_method("end_clone_work"):
			_active_task_target.call("end_clone_work", self)
		elif _active_task_target.has_method("unregister_active_worker"):
			_active_task_target.call("unregister_active_worker", self)
	var changed := _combat_target != target or ai_state != State.FIGHT_MONSTER
	_combat_target = target
	ai_state = State.FIGHT_MONSTER
	if changed:
		combat_engaged.emit(target)


func _step_fight_monster(delta: float) -> void:
	if _active_attack != null and _active_move != null:
		_step_active_melee_attack(delta)
		return

	if not _is_valid_monster_target(_combat_target) or not _is_monster_within_radius(_combat_target, monster_leash_radius):
		var next_target := _find_nearest_monster(monster_detect_radius)
		if next_target != null:
			_engage_monster(next_target)
		else:
			_exit_combat_to_previous_duty()
			return

	var target_pos := _get_monster_aim_position(_combat_target)
	var dx := target_pos.x - global_position.x
	var abs_dx := absf(dx)
	if abs_dx > 4.0:
		apply_facing_left(dx < 0.0)

	var move := _select_battle_move(abs_dx)
	if move == null:
		_exit_combat_to_previous_duty()
		return

	if abs_dx > move.engage_range:
		var dir_x := -1.0 if dx < 0.0 else 1.0
		velocity.x = dir_x * combat_run_speed
		return

	velocity.x = 0.0
	if _attack_cooldown <= 0.0:
		_begin_battle_move(move, 0)


func _begin_battle_move(move: CloneBattleMove, step_index: int) -> void:
	if move == null or not move.is_valid_move():
		_reset_active_attack()
		return
	var attack_def := move.get_attack(step_index)
	if attack_def == null:
		_finish_battle_move_combo(move)
		return
	_active_move = move
	_active_attack = attack_def
	_combo_step_index = step_index
	_attack_elapsed = 0.0
	_attack_hit_ids.clear()
	_last_executed_move_id = move.move_id

	if _combat_target != null and is_instance_valid(_combat_target):
		var dx := _get_monster_aim_position(_combat_target).x - global_position.x
		if absf(dx) > 2.0:
			apply_facing_left(dx < 0.0)

	if visual_rig != null:
		visual_rig.play_animation(attack_def.animation_name, 1.0, true)


func _step_active_melee_attack(delta: float) -> void:
	_attack_elapsed += delta
	var attack_def := _active_attack
	var move := _active_move
	if attack_def == null or move == null:
		_reset_active_attack()
		return

	var facing_dir := -1.0 if _facing_left else 1.0
	var active_start := maxf(attack_def.startup_seconds, 0.0)
	var active_end := active_start + maxf(attack_def.active_seconds, 0.04)
	var total_duration := maxf(attack_def.state_duration, active_end + 0.05)

	# Forward step momentum during startup / active frames, decelerating during recovery.
	if _attack_elapsed <= active_end:
		var mult := maxf(attack_def.move_speed_multiplier, 0.15)
		velocity.x = facing_dir * move.lunge_speed * mult
	else:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)

	if _attack_elapsed >= active_start and _attack_elapsed <= active_end:
		_apply_melee_strike_hits(move, attack_def)

	if _attack_elapsed >= total_duration:
		var next_step := _combo_step_index + 1
		if (
			next_step < move.get_attack_count()
			and _is_valid_monster_target(_combat_target)
			and absf(_get_monster_aim_position(_combat_target).x - global_position.x) <= move.engage_range + 30.0
		):
			_begin_battle_move(move, next_step)
		else:
			_finish_battle_move_combo(move)


func _apply_melee_strike_hits(move: CloneBattleMove, attack_def: AttackDefinition) -> void:
	var facing_dir := -1.0 if _facing_left else 1.0
	var strike_center := global_position + Vector2(attack_def.hitbox_offset.x * facing_dir, attack_def.hitbox_offset.y)
	# Slightly generous strike envelope so melee punches/slashes reliably hit both ground slimes and hovering foes.
	var half_w := maxf(attack_def.hitbox_size.x * 0.5, 22.0) + 18.0
	var half_h := maxf(attack_def.hitbox_size.y * 0.5, 22.0) + 26.0
	var strike_rect := Rect2(strike_center - Vector2(half_w, half_h), Vector2(half_w * 2.0, half_h * 2.0))

	var damage_scale := move.damage_multiplier * _resolve_player_damage_multiplier()
	var dealt_damage := maxf(attack_def.damage * damage_scale, 0.5)
	var ko_damage := maxf(attack_def.knockout_damage * 0.75, 0.0)

	var tags: Array[StringName] = [&"melee", &"clone_attack"]
	for raw_tag: StringName in move.tags:
		if raw_tag != &"" and not tags.has(raw_tag):
			tags.append(raw_tag)
	for raw_tag: StringName in attack_def.tags:
		if raw_tag != &"" and not tags.has(raw_tag):
			tags.append(raw_tag)

	var candidates := _collect_nearby_monsters(monster_leash_radius)
	for monster: Node2D in candidates:
		var monster_id := monster.get_instance_id()
		if _attack_hit_ids.has(monster_id):
			continue
		if CombatLayers.is_combat_immune_pair(self, monster):
			continue
		var aim_pos := _get_monster_aim_position(monster)
		var foot_pos := monster.global_position
		if not strike_rect.has_point(aim_pos) and not strike_rect.has_point(foot_pos):
			continue

		_attack_hit_ids[monster_id] = true
		if monster.has_method("set_last_damage_tags"):
			monster.call("set_last_damage_tags", tags)
		monster.call("take_damage", dealt_damage, global_position, self, ko_damage)
		combat_attack_landed.emit(monster, move.move_id, attack_def.attack_id, dealt_damage)
		if attack_def.show_contact_effect:
			_spawn_contact_impact(strike_center.lerp(aim_pos, 0.5), facing_dir)


func _finish_battle_move_combo(move: CloneBattleMove) -> void:
	_reset_active_attack()
	_attack_cooldown = maxf(move.cooldown_seconds if move != null else 0.7, 0.15)


func _reset_active_attack() -> void:
	_active_move = null
	_active_attack = null
	_combo_step_index = -1
	_attack_elapsed = 0.0
	_attack_hit_ids.clear()


func _clear_combat_state() -> void:
	_combat_target = null
	_combat_scan_cooldown = 0.0
	_attack_cooldown = 0.0
	_reset_active_attack()


func _exit_combat_to_previous_duty() -> void:
	_clear_combat_state()
	velocity.x = 0.0
	if _active_task_target != null and is_instance_valid(_active_task_target) and _target_can_clone_perform(_active_task_target):
		ai_state = State.MOVE_TO_TASK
	elif assigned_task_id != &"":
		_task_scan_cooldown = 0.0
		ai_state = State.FOLLOW_OR_ASSIST_MOM
	else:
		ai_state = State.FOLLOW_OR_ASSIST_MOM


func _select_battle_move(_distance_x: float) -> CloneBattleMove:
	var moves := get_learned_battle_moves()
	if moves.is_empty():
		return FALLBACK_UNARMED_MOVE
	var best: CloneBattleMove = null
	var best_weight := -INF
	for move: CloneBattleMove in moves:
		if move == null or not move.is_valid_move():
			continue
		if move.priority_weight > best_weight:
			best_weight = move.priority_weight
			best = move
	return best if best != null else moves[0]


func _resolve_player_damage_multiplier() -> float:
	if not is_inside_tree():
		return 1.0
	for candidate in get_tree().get_nodes_in_group("player"):
		if candidate != null and is_instance_valid(candidate) and candidate.has_method("get_level_damage_multiplier"):
			var mult := float(candidate.call("get_level_damage_multiplier"))
			if is_finite(mult) and mult > 0.0:
				return mult
	return 1.0


func _spawn_contact_impact(world_pos: Vector2, facing_dir: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var host := get_parent()
	if host == null:
		return
	var fx := PUNCH_IMPACT_SCRIPT.new() as Sprite2D
	if fx == null:
		return
	fx.global_position = world_pos
	fx.modulate = Color(0.72, 0.94, 1.0, 0.92)
	if fx.has_method("configure"):
		fx.call("configure", facing_dir)
	host.add_child(fx)


func _find_nearest_monster(max_radius: float) -> Node2D:
	var candidates := _collect_nearby_monsters(max_radius)
	var best: Node2D = null
	var best_dist_sq := max_radius * max_radius
	for monster: Node2D in candidates:
		var d_sq := global_position.distance_squared_to(monster.global_position)
		if d_sq <= best_dist_sq:
			best_dist_sq = d_sq
			best = monster
	return best


func _collect_nearby_monsters(max_radius: float) -> Array[Node2D]:
	var found: Array[Node2D] = []
	if not is_inside_tree():
		return found
	var seen_ids: Dictionary = {}
	var max_dist_sq := max_radius * max_radius
	for group_name: StringName in MONSTER_GROUPS:
		for node in get_tree().get_nodes_in_group(String(group_name)):
			var monster := node as Node2D
			if monster == null or not is_instance_valid(monster):
				continue
			var id := monster.get_instance_id()
			if seen_ids.has(id):
				continue
			seen_ids[id] = true
			if not _is_valid_monster_target(monster):
				continue
			if global_position.distance_squared_to(monster.global_position) > max_dist_sq:
				continue
			if absf(monster.global_position.y - global_position.y) > monster_vertical_tolerance:
				continue
			found.append(monster)
	return found


func _is_valid_monster_target(candidate: Node2D) -> bool:
	if candidate == null or not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.is_queued_for_deletion():
		return false
	if candidate == self or candidate.is_in_group("player") or candidate.is_in_group("npc") or candidate.is_in_group("player_clone"):
		return false
	if candidate.is_in_group("training_dummy"):
		return false
	if not candidate.visible:
		return false
	if not candidate.has_method("take_damage"):
		return false
	var is_monster := false
	for group_name: StringName in MONSTER_GROUPS:
		if candidate.is_in_group(String(group_name)):
			is_monster = true
			break
	if not is_monster:
		return false
	var dead_flag = candidate.get("dead")
	if dead_flag is bool and dead_flag:
		return false
	if candidate.has_method("get_current_health") and float(candidate.call("get_current_health")) <= 0.0:
		return false
	var hp_val = candidate.get("hp")
	if (typeof(hp_val) == TYPE_FLOAT or typeof(hp_val) == TYPE_INT) and float(hp_val) <= 0.0:
		return false
	if CombatLayers.is_combat_immune_pair(self, candidate):
		return false
	return true


func _is_monster_within_radius(monster: Node2D, max_radius: float) -> bool:
	if monster == null or not is_instance_valid(monster):
		return false
	return (
		global_position.distance_to(monster.global_position) <= max_radius
		and absf(monster.global_position.y - global_position.y) <= monster_vertical_tolerance
	)


func _get_monster_aim_position(monster: Node2D) -> Vector2:
	if monster == null or not is_instance_valid(monster):
		return global_position
	if monster.has_method("get_attack_aim_position"):
		return Vector2(monster.call("get_attack_aim_position"))
	return monster.global_position


func _step_follow_or_assist_mom(delta: float) -> void:
	_task_scan_cooldown = maxf(_task_scan_cooldown - delta, 0.0)
	if _task_scan_cooldown <= 0.0:
		_task_scan_cooldown = task_scan_interval
		var candidate := _find_task_target()
		if candidate != null:
			_active_task_target = candidate
			ai_state = State.MOVE_TO_TASK
			return

	var mom := _find_live_mom()
	if mom == null:
		velocity.x = 0.0
		return

	var dx := mom.global_position.x - global_position.x
	var abs_dx := absf(dx)
	if abs_dx > mom_follow_max_distance:
		var dir_x := -1.0 if dx < 0.0 else 1.0
		velocity.x = dir_x * walk_speed
		apply_facing_left(dir_x < 0.0)
	elif abs_dx < mom_follow_min_distance * 0.45:
		# Step slightly aside so the clone never stacks directly on top of Mom.
		var away_x := 1.0 if dx <= 0.0 else -1.0
		velocity.x = away_x * (walk_speed * 0.65)
		apply_facing_left(away_x < 0.0)
	else:
		velocity.x = 0.0
		if abs_dx > 8.0:
			apply_facing_left(dx < 0.0)


func _step_move_to_task(_delta: float) -> void:
	if _active_task_target == null or not is_instance_valid(_active_task_target) or not _target_can_clone_perform(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		velocity.x = 0.0
		return

	var target_pos := _get_target_work_position(_active_task_target)
	var dx := target_pos.x - global_position.x
	if absf(dx) <= task_arrival_tolerance:
		velocity.x = 0.0
		_work_anim_timer = 0.0
		ai_state = State.PERFORM_TASK
		return

	var dir_x := -1.0 if dx < 0.0 else 1.0
	velocity.x = dir_x * walk_speed
	apply_facing_left(dir_x < 0.0)


func _step_perform_task(delta: float) -> void:
	velocity.x = 0.0
	if _active_task_target == null or not is_instance_valid(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		return

	var task_id := _resolve_target_task_id(_active_task_target)
	if not _target_can_clone_perform(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		task_completed.emit(task_id)
		var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
		if clone_sys != null and clone_sys.has_method("on_live_task_completed"):
			clone_sys.call("on_live_task_completed", task_id)
		return

	_work_anim_timer += delta
	var work_done := 0.0
	if _active_task_target.has_method("step_clone_work"):
		work_done = float(_active_task_target.call("step_clone_work", delta, self, work_speed_multiplier))
	elif _active_task_target.has_method("apply_worker_work_progress"):
		work_done = absf(float(_active_task_target.call("apply_worker_work_progress", self, delta, work_speed_multiplier)))

	var remaining := 0.0
	if _active_task_target.has_method("get_work_needed"):
		remaining = float(_active_task_target.call("get_work_needed"))
	if work_done > 0.0:
		task_work_stepped.emit(task_id, work_done, remaining)
		var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
		if clone_sys != null and clone_sys.has_method("on_live_task_progress"):
			clone_sys.call("on_live_task_progress", task_id, work_done, remaining, _active_task_target)

	if not _target_can_clone_perform(_active_task_target):
		_release_active_task_target()
		ai_state = State.FOLLOW_OR_ASSIST_MOM
		task_completed.emit(task_id)
		var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
		if clone_sys != null and clone_sys.has_method("on_live_task_completed"):
			clone_sys.call("on_live_task_completed", task_id)


func _update_locomotion_animation() -> void:
	if visual_rig == null:
		return
	if ai_state == State.DISPERSE:
		visual_rig.play_animation(&"idle")
		return
	if ai_state == State.FIGHT_MONSTER and _active_attack != null:
		# Keep the active combo strike animation playing undisturbed.
		return
	if not is_on_floor() and velocity.y > 40.0:
		visual_rig.play_animation(&"fall")
		return
	if ai_state == State.PERFORM_TASK:
		var work_anim := &"crouch"
		if _active_task_target != null and is_instance_valid(_active_task_target):
			if _active_task_target.has_method("get_clone_work_animation"):
				var custom_anim := StringName(String(_active_task_target.call("get_clone_work_animation")))
				if custom_anim != &"" and visual_rig.has_animation(custom_anim):
					work_anim = custom_anim
			elif _active_task_target.has_method("is_table_eat_seat") and bool(_active_task_target.call("is_table_eat_seat")):
				work_anim = &"sit"
		visual_rig.play_animation(work_anim)
		return
	if absf(velocity.x) > 155.0 and visual_rig.has_animation(&"run"):
		visual_rig.play_animation(&"run")
	elif absf(velocity.x) > 8.0:
		visual_rig.play_animation(&"walk")
	else:
		visual_rig.play_animation(&"idle")


func _setup_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.setup_hp(maxf(max_hp, 1.0), hp)


func _update_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.set_hp(hp)


func _set_damage_area_enabled(enabled: bool) -> void:
	if damage_area == null or not is_instance_valid(damage_area):
		return
	damage_area.set_deferred("monitoring", enabled)
	damage_area.set_deferred("monitorable", enabled)
	for child in damage_area.get_children():
		var col := child as CollisionShape2D
		if col != null:
			col.set_deferred("disabled", not enabled)


func _find_task_target() -> Node2D:
	var candidates: Array[Node2D] = []
	for group_name in ["clone_task_target", "npc_work_spot"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var node_2d := node as Node2D
			if node_2d == null or not is_instance_valid(node_2d) or candidates.has(node_2d):
				continue
			if not _target_can_clone_perform(node_2d):
				continue
			candidates.append(node_2d)

	if candidates.is_empty():
		return null

	if assigned_task_id != &"":
		for candidate: Node2D in candidates:
			if _resolve_target_task_id(candidate) == assigned_task_id:
				return candidate
		return null

	var best: Node2D = null
	var best_dist := INF
	for candidate: Node2D in candidates:
		var dist := global_position.distance_to(_get_target_work_position(candidate))
		if dist < best_dist:
			best_dist = dist
			best = candidate
	return best


func _target_can_clone_perform(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return false
	if target.has_method("can_clone_perform"):
		return bool(target.call("can_clone_perform", self))
	if target.has_method("can_player_work"):
		return bool(target.call("can_player_work", self))
	return false


func _get_target_work_position(target: Node2D) -> Vector2:
	if target == null or not is_instance_valid(target):
		return global_position
	if target.has_method("get_clone_work_position"):
		return Vector2(target.call("get_clone_work_position", self))
	if target.has_method("get_worker_target_global_position"):
		return Vector2(target.call("get_worker_target_global_position", self))
	return target.global_position


func _resolve_target_task_id(target: Node2D) -> StringName:
	if target == null or not is_instance_valid(target):
		return &""
	if target.has_method("get_clone_task_id"):
		var id := StringName(String(target.call("get_clone_task_id")))
		if id != &"":
			return id
	var raw_spot_id = target.get("spot_id")
	if raw_spot_id != null and not String(raw_spot_id).strip_edges().is_empty():
		return StringName(String(raw_spot_id).strip_edges())
	return StringName(target.name)


func _release_active_task_target() -> void:
	if _active_task_target != null and is_instance_valid(_active_task_target):
		if _active_task_target.has_method("end_clone_work"):
			_active_task_target.call("end_clone_work", self)
		elif _active_task_target.has_method("unregister_active_worker"):
			_active_task_target.call("unregister_active_worker", self)
	_active_task_target = null


func _find_live_mom() -> Node2D:
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	if mother_care != null and mother_care.has_method("get_npc_bridge"):
		var bridge := mother_care.call("get_npc_bridge") as Node
		if bridge != null and bridge.has_method("find_live_mom"):
			var live_mom := bridge.call("find_live_mom") as Node2D
			if live_mom != null and is_instance_valid(live_mom):
				return live_mom
	for candidate in get_tree().get_nodes_in_group("npc"):
		var npc_2d := candidate as Node2D
		if npc_2d == null or not is_instance_valid(npc_2d):
			continue
		if npc_2d.get_node_or_null("MomRelaxRadius") != null:
			return npc_2d
		if String(npc_2d.name).to_lower().contains("mom"):
			return npc_2d
	return null


func _sync_live_pose_to_system(delta: float) -> void:
	_position_sync_elapsed += delta
	if _position_sync_elapsed < 0.15:
		return
	_position_sync_elapsed = 0.0
	var clone_sys := get_node_or_null(PLAYER_CLONE_SYSTEM_PATH)
	if clone_sys != null and clone_sys.has_method("update_live_clone_pose"):
		clone_sys.call("update_live_clone_pose", self, global_position, _facing_left)


func _finish_disperse() -> void:
	dispersed.emit(self)
	if is_inside_tree():
		queue_free()
