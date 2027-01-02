class_name GoblinMage
extends Monster

## Cunning backline Goblin Mage variant built logic-first with readable
## placeholder visuals (hooded robe, arcane staff orb, buff beam, state cues).
##
## Tactical capabilities:
## - Idle/Patrol -> ALERT attention beat -> tactical backline POSITION & kiting
## - Line-of-sight + stealth memory (INVESTIGATE last-known spot -> PATROL)
## - 3 distinct arcane spells:
##     1. Guided Arcane Bolt (velocity-led with gentle dodgeable homing)
##     2. Predictive Ground Rune Trap (snapped to predicted floor position)
##     3. Pack Rally / Heal Buff (interruptible emerald-gold tether healing & buffing Goblin allies)
## - Reactive Arcane Blink Escape when rushed in melee or threatened by spells
##   (verifies safe floor landing; blinks behind the player if cornered against a wall/cliff!)

signal spell_cast(spell_name: StringName)
signal blinked(from_pos: Vector2, to_pos: Vector2)
signal state_changed(previous_state: State, new_state: State)

const MAGIC_BOLT_SCENE: PackedScene = preload("res://scenes/monsters/goblin_magic_bolt.tscn")
const RUNE_TRAP_SCENE: PackedScene = preload("res://scenes/monsters/goblin_rune_trap.tscn")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

enum State {
	PATROL,
	ALERT,
	INVESTIGATE,
	POSITION,
	CAST_BOLT,
	CAST_RUNE_TRAP,
	CAST_BUFF,
	BLINK_ESCAPE,
	HURT,
	DEAD
}

@export_group("Senses & Memory")
@export_range(120.0, 960.0, 10.0, "suffix:px") var detection_radius: float = 520.0
@export_range(40.0, 260.0, 5.0, "suffix:px") var proximity_sense_radius: float = 125.0
@export_range(200.0, 1100.0, 10.0, "suffix:px") var disengage_radius: float = 700.0
@export_range(0.5, 10.0, 0.25, "suffix:s") var memory_seconds: float = 4.2
@export_range(0.3, 4.0, 0.1, "suffix:s") var search_pause_seconds: float = 1.4
@export_range(0.1, 1.0, 0.02, "suffix:s") var alert_reaction_seconds: float = 0.28
@export_range(100.0, 720.0, 10.0, "suffix:px") var ally_alert_radius: float = 400.0

@export_group("Movement & Backline Spacing")
@export var gravity: float = 1500.0
@export_range(40.0, 260.0, 5.0, "suffix:px/s") var patrol_speed: float = 68.0
@export_range(60.0, 280.0, 5.0, "suffix:px/s") var kite_speed: float = 148.0
@export_range(300.0, 2200.0, 50.0, "suffix:px/s²") var ground_acceleration: float = 1050.0
@export_range(40.0, 380.0, 10.0, "suffix:px") var patrol_radius: float = 150.0
@export_range(140.0, 340.0, 10.0, "suffix:px") var preferred_min_range: float = 205.0
@export_range(240.0, 520.0, 10.0, "suffix:px") var preferred_max_range: float = 365.0
@export_range(60.0, 180.0, 5.0, "suffix:px") var danger_close_radius: float = 105.0

@export_group("Arcane Spells")
@export var bolt_scene: PackedScene = MAGIC_BOLT_SCENE
@export var rune_trap_scene: PackedScene = RUNE_TRAP_SCENE
@export var bolt_damage: float = 1.5
@export var bolt_knockout_damage: float = 12.0
@export_range(0.2, 1.2, 0.02, "suffix:s") var bolt_cast_seconds: float = 0.46
@export_range(0.6, 5.0, 0.1, "suffix:s") var bolt_cooldown_seconds: float = 2.0
@export var rune_damage: float = 2.0
@export var rune_knockout_damage: float = 16.0
@export_range(0.2, 1.2, 0.02, "suffix:s") var rune_cast_seconds: float = 0.50
@export_range(1.5, 8.0, 0.25, "suffix:s") var rune_cooldown_seconds: float = 4.2
@export_range(120.0, 520.0, 10.0, "suffix:px") var buff_ally_radius: float = 380.0
@export var buff_heal_amount: float = 3.0
@export_range(2.0, 12.0, 0.5, "suffix:s") var buff_duration_seconds: float = 6.5
@export_range(0.25, 1.2, 0.02, "suffix:s") var buff_cast_seconds: float = 0.55
@export_range(2.5, 12.0, 0.25, "suffix:s") var buff_cooldown_seconds: float = 6.5
@export_range(0.15, 0.8, 0.02, "suffix:s") var post_cast_recover_seconds: float = 0.30

@export_group("Arcane Blink Escape")
@export_range(0.08, 0.5, 0.02, "suffix:s") var blink_telegraph_seconds: float = 0.18
@export_range(100.0, 320.0, 10.0, "suffix:px") var blink_distance: float = 185.0
@export_range(1.5, 10.0, 0.25, "suffix:s") var blink_cooldown_seconds: float = 4.2
@export_range(0.1, 0.6, 0.02, "suffix:s") var hurt_stagger_seconds: float = 0.26

@export_group("Death Cleanup")
@export_range(0.0, 4.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.45
@export_range(0.05, 4.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.55

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var visual_rig: Node2D = get_node_or_null("BodyVisual/Rig") as Node2D
@onready var shadow_polygon: Polygon2D = get_node_or_null("BodyVisual/Shadow") as Polygon2D
@onready var robe_polygon: Polygon2D = get_node_or_null("BodyVisual/Rig/Robe") as Polygon2D
@onready var hood_polygon: Polygon2D = get_node_or_null("BodyVisual/Rig/Hood") as Polygon2D
@onready var staff_pivot: Node2D = get_node_or_null("BodyVisual/Rig/StaffPivot") as Node2D
@onready var staff_orb: Polygon2D = get_node_or_null("BodyVisual/Rig/StaffPivot/Orb") as Polygon2D
@onready var cast_origin: Marker2D = get_node_or_null("CastOrigin") as Marker2D
@onready var buff_beam: Line2D = get_node_or_null("BuffBeam") as Line2D
@onready var threat_sensor: Area2D = get_node_or_null("ThreatSensor") as Area2D
@onready var state_label: Label = get_node_or_null("StateLabel") as Label
@onready var alert_label: Label = get_node_or_null("AlertLabel") as Label

const COLOR_ROBE_IDLE := Color(0.28, 0.20, 0.44, 1.0)
const COLOR_ROBE_CAST := Color(0.40, 0.24, 0.58, 1.0)
const COLOR_ROBE_BLINK := Color(0.44, 0.84, 0.98, 0.72)
const COLOR_ROBE_HURT := Color(0.98, 0.34, 0.28, 1.0)
const COLOR_ORB_IDLE := Color(0.68, 0.34, 0.98, 1.0)
const COLOR_ORB_BOLT := Color(0.84, 0.42, 1.0, 1.0)
const COLOR_ORB_RUNE := Color(1.0, 0.26, 0.64, 1.0)
const COLOR_ORB_BUFF := Color(0.42, 0.98, 0.56, 1.0)
const COLOR_ORB_BLINK := Color(0.48, 0.96, 1.0, 1.0)

var state: State = State.PATROL
var focus_target: Node2D = null
var home_anchor: Vector2 = Vector2.ZERO
var last_known_target_pos: Vector2 = Vector2.ZERO
var has_last_known_pos: bool = false
var facing_dir: float = 1.0

var rng := RandomNumberGenerator.new()
var death_tween: Tween

var _decision_timer: float = 0.0
var _state_timer: float = 0.0
var _memory_timer: float = 0.0
var _patrol_pause_timer: float = 0.0
var _patrol_direction: float = 1.0
var _search_look_timer: float = 0.0
var _investigate_searching: bool = false
var _bolt_cooldown: float = 0.0
var _rune_cooldown: float = 0.0
var _buff_cooldown: float = 0.0
var _blink_cooldown: float = 0.0
var _cast_recover_timer: float = 0.0
var _alert_cue_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _player_head_bounce_cooldown: float = 0.0
var _spell_released: bool = false
var _buff_target: Node2D = null
var _blink_destination: Vector2 = Vector2.ZERO
var _alert_cue_text: String = ""
var _orb_pulse_phase: float = 0.0


func _ready() -> void:
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.goblin_mage"
	add_to_group(&"goblin")
	add_to_group(&"goblin_mage")
	add_to_group(&"rope_attachable")
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	home_anchor = global_position
	_patrol_direction = -1.0 if rng.randf() < 0.5 else 1.0
	facing_dir = _patrol_direction
	if buff_beam != null:
		buff_beam.visible = false
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_set_state(State.PATROL, true)
	_update_placeholder_visuals(0.0)


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_update_debug_labels()


func set_home_anchor(anchor: Vector2) -> void:
	home_anchor = anchor


func is_backline_caster() -> bool:
	return true


func is_melee_vanguard() -> bool:
	return false


func alert_from_ally(target: Node2D, target_pos: Vector2) -> void:
	if dead or state == State.DEAD:
		return
	if target == null or not is_instance_valid(target) or not is_valid_target(target):
		return
	if state in [State.ALERT, State.POSITION, State.CAST_BOLT, State.CAST_RUNE_TRAP, State.CAST_BUFF, State.BLINK_ESCAPE]:
		return
	focus_target = target
	last_known_target_pos = target_pos
	has_last_known_pos = true
	_memory_timer = maxf(memory_seconds, 1.0)
	_enter_alert_attention(target, false)


func _physics_process(delta: float) -> void:
	if dead or state == State.DEAD:
		return

	_tick_timers(delta)
	apply_gravity(delta, gravity)
	var velocity_after_gravity := velocity

	if state not in [State.BLINK_ESCAPE, State.HURT]:
		process_touch_damage(delta)

	match state:
		State.PATROL:
			_process_patrol(delta)
		State.ALERT:
			_process_alert(delta)
		State.INVESTIGATE:
			_process_investigate(delta)
		State.POSITION:
			_process_position(delta)
		State.CAST_BOLT:
			_process_cast_bolt(delta)
		State.CAST_RUNE_TRAP:
			_process_cast_rune_trap(delta)
		State.CAST_BUFF:
			_process_cast_buff(delta)
		State.BLINK_ESCAPE:
			_process_blink_escape(delta)
		State.HURT:
			_process_hurt(delta)

	_move_and_slide_with_rope(delta, velocity_after_gravity)
	_update_placeholder_visuals(delta)


func _tick_timers(delta: float) -> void:
	_decision_timer = maxf(_decision_timer - delta, 0.0)
	_state_timer = maxf(_state_timer - delta, 0.0)
	_memory_timer = maxf(_memory_timer - delta, 0.0)
	_patrol_pause_timer = maxf(_patrol_pause_timer - delta, 0.0)
	_search_look_timer = maxf(_search_look_timer - delta, 0.0)
	_bolt_cooldown = maxf(_bolt_cooldown - delta, 0.0)
	_rune_cooldown = maxf(_rune_cooldown - delta, 0.0)
	_buff_cooldown = maxf(_buff_cooldown - delta, 0.0)
	_blink_cooldown = maxf(_blink_cooldown - delta, 0.0)
	_cast_recover_timer = maxf(_cast_recover_timer - delta, 0.0)
	_alert_cue_timer = maxf(_alert_cue_timer - delta, 0.0)
	_hurt_flash_timer = maxf(_hurt_flash_timer - delta, 0.0)
	_player_head_bounce_cooldown = maxf(_player_head_bounce_cooldown - delta, 0.0)


func _move_and_slide_with_rope(delta: float, velocity_after_gravity: Vector2) -> void:
	velocity = Rope.finalize_attached_body_velocity(self, velocity, velocity_after_gravity, delta)
	move_and_slide()
	_prevent_standing_on_player_head()


func _prevent_standing_on_player_head() -> void:
	if dead or _player_head_bounce_cooldown > 0.0:
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		if collision.get_normal().y > -0.55:
			continue
		var collider := collision.get_collider() as Node
		if collider == null or not collider.is_in_group("player"):
			continue
		var away := signf(global_position.x - (collider as Node2D).global_position.x)
		if is_zero_approx(away):
			away = -facing_dir if not is_zero_approx(facing_dir) else 1.0
		velocity = Vector2(away * 185.0, -250.0)
		_player_head_bounce_cooldown = 0.22
		return


func bump_away_from_player(player: Node) -> void:
	if dead or _player_head_bounce_cooldown > 0.0:
		return
	var away := -facing_dir
	if player is Node2D:
		var dx := global_position.x - (player as Node2D).global_position.x
		if absf(dx) > 2.0:
			away = signf(dx)
	velocity = Vector2(away * 185.0, -250.0)
	_player_head_bounce_cooldown = 0.22


# =============================================================================
# SENSES, MEMORY & PACK HELPERS
# =============================================================================

func _scan_for_visible_target() -> Node2D:
	if not is_inside_tree():
		return null
	var closest: Node2D = null
	var closest_dist_sq := INF
	var max_dist_sq := detection_radius * detection_radius
	for group_name in target_groups:
		for node in get_tree().get_nodes_in_group(String(group_name)):
			var candidate := node as Node2D
			if not is_valid_target(candidate):
				continue
			var dist_sq := global_position.distance_squared_to(candidate.global_position)
			if dist_sq > max_dist_sq or dist_sq >= closest_dist_sq:
				continue
			if not _can_sense_target(candidate):
				continue
			closest_dist_sq = dist_sq
			closest = candidate
	return closest


func _can_sense_target(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not is_valid_target(target):
		return false
	var dist := global_position.distance_to(target.global_position)
	if dist > disengage_radius:
		return false
	if dist <= proximity_sense_radius:
		return _has_line_of_sight_to(target) or dist <= 56.0
	if dist > detection_radius and target != focus_target:
		return false
	return _has_line_of_sight_to(target)


func _has_line_of_sight_to(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return false
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return true
	var from_pos := global_position + Vector2(0.0, -32.0)
	var to_pos := _get_target_aim_point(target)
	var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, ledge_terrain_mask)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	var hit := world_2d.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider := hit.get("collider") as Node
	return collider != null and (collider == target or _is_one_way_collider(collider))


func _get_target_aim_point(target: Node2D) -> Vector2:
	if target == null or not is_instance_valid(target):
		return global_position
	if target.has_method("get_attack_aim_position"):
		return target.call("get_attack_aim_position") as Vector2
	return target.global_position + Vector2(0.0, -30.0)


func _update_target_awareness() -> bool:
	if focus_target != null and _can_sense_target(focus_target):
		last_known_target_pos = focus_target.global_position
		has_last_known_pos = true
		_memory_timer = maxf(memory_seconds, 1.0)
		return true
	var spotted := _scan_for_visible_target()
	if spotted != null:
		focus_target = spotted
		last_known_target_pos = spotted.global_position
		has_last_known_pos = true
		_memory_timer = maxf(memory_seconds, 1.0)
		return true
	focus_target = null
	return false


func _alert_nearby_allies(target: Node2D) -> void:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return
	var r_sq := ally_alert_radius * ally_alert_radius
	for node in get_tree().get_nodes_in_group("goblin"):
		if node == self or not (node is Node2D):
			continue
		if bool(node.get("dead")) or not node.has_method("alert_from_ally"):
			continue
		if global_position.distance_squared_to((node as Node2D).global_position) > r_sq:
			continue
		node.call("alert_from_ally", target, target.global_position)


func _find_ally_needing_buff() -> Node2D:
	if not is_inside_tree():
		return null
	var best_ally: Node2D = null
	var best_priority := -1.0
	var r_sq := buff_ally_radius * buff_ally_radius
	for node in get_tree().get_nodes_in_group("goblin"):
		if node == self or not (node is Node2D):
			continue
		if bool(node.get("dead")) or not node.has_method("apply_mage_buff"):
			continue
		var ally := node as Node2D
		if global_position.distance_squared_to(ally.global_position) > r_sq:
			continue
		var ally_hp := float(ally.get("hp"))
		var ally_max := maxf(float(ally.get("max_hp")), 1.0)
		var hp_ratio := ally_hp / ally_max
		var already_buffed := ally.has_method("is_mage_buffed") and bool(ally.call("is_mage_buffed"))
		if already_buffed and hp_ratio > 0.75:
			continue
		var priority := (1.0 - hp_ratio) * 2.0 + (0.0 if already_buffed else 0.75)
		if priority > best_priority:
			best_priority = priority
			best_ally = ally
	return best_ally


func _has_incoming_projectile_threat() -> bool:
	if threat_sensor == null or not threat_sensor.monitoring:
		return false
	for area in threat_sensor.get_overlapping_areas():
		if area == null or not is_instance_valid(area) or _is_self_or_child(area):
			continue
		if area.is_in_group("enemy_projectile") or area.is_in_group("goblin_magic_bolt") or area.is_in_group("goblin_rune_trap"):
			continue
		var src := CombatLayers.resolve_combat_actor(area)
		if src != null and src.is_in_group("monster"):
			continue
		var proj_vel = area.get("velocity")
		if proj_vel is Vector2 and (proj_vel as Vector2).length_squared() > 100.0:
			if (proj_vel as Vector2).dot(global_position - area.global_position) <= 0.0:
				continue
		return true
	return false


# =============================================================================
# STATE HANDLERS
# =============================================================================

func _process_patrol(delta: float) -> void:
	if _decision_timer <= 0.0:
		_decision_timer = 0.14
		var spotted := _scan_for_visible_target()
		if spotted != null:
			focus_target = spotted
			last_known_target_pos = spotted.global_position
			has_last_known_pos = true
			_memory_timer = maxf(memory_seconds, 1.0)
			_enter_alert_attention(spotted, true)
			return

	if _patrol_pause_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
		if _search_look_timer <= 0.0:
			facing_dir = -facing_dir
			_search_look_timer = 0.7
		return

	var offset_from_home := global_position.x - home_anchor.x
	if absf(offset_from_home) > patrol_radius and signf(offset_from_home) == signf(_patrol_direction):
		_patrol_direction = -_patrol_direction
		_patrol_pause_timer = rng.randf_range(0.9, 1.7)
		_search_look_timer = 0.5
		return

	if is_on_floor():
		if not has_safe_floor_ahead(_patrol_direction, 18.0) or _is_wall_ahead(_patrol_direction):
			_patrol_direction = -_patrol_direction
			_patrol_pause_timer = rng.randf_range(0.6, 1.2)
			velocity.x = 0.0
			return

	facing_dir = _patrol_direction
	velocity.x = move_toward(velocity.x, _patrol_direction * patrol_speed, ground_acceleration * delta)


func _enter_alert_attention(target: Node2D, notify_allies: bool) -> void:
	if target != null and is_instance_valid(target):
		var dx := target.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing_dir = signf(dx)
	_state_timer = maxf(alert_reaction_seconds, 0.12)
	_show_alert_cue("!", maxf(alert_reaction_seconds + 0.45, 0.65))
	if notify_allies and target != null:
		_alert_nearby_allies(target)
	_set_state(State.ALERT)


func _process_alert(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	if focus_target != null and is_instance_valid(focus_target):
		var dx := focus_target.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing_dir = signf(dx)
	if _state_timer <= 0.0:
		if focus_target != null and _can_sense_target(focus_target):
			_set_state(State.POSITION)
		elif has_last_known_pos and _memory_timer > 0.0:
			_set_state(State.INVESTIGATE)
		else:
			_set_state(State.PATROL)


func _process_investigate(delta: float) -> void:
	if _decision_timer <= 0.0:
		_decision_timer = 0.12
		if _update_target_awareness():
			_show_alert_cue("!", 0.55)
			_set_state(State.POSITION)
			return

	if not has_last_known_pos or _memory_timer <= 0.0:
		has_last_known_pos = false
		_set_state(State.PATROL)
		return

	var dx := last_known_target_pos.x - global_position.x
	if absf(dx) <= 44.0:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
		if not _investigate_searching:
			_investigate_searching = true
			_state_timer = maxf(search_pause_seconds, 0.25)
			_search_look_timer = 0.5
			_show_alert_cue("?", _state_timer)
		if _search_look_timer <= 0.0:
			facing_dir = -facing_dir
			_search_look_timer = 0.6
		if _state_timer <= 0.0:
			_investigate_searching = false
			has_last_known_pos = false
			_set_state(State.PATROL)
		return

	var move_dir := signf(dx)
	facing_dir = move_dir
	if is_on_floor():
		if not has_safe_floor_ahead(move_dir, 16.0) or _is_wall_ahead(move_dir):
			velocity.x = 0.0
			if not _investigate_searching:
				_investigate_searching = true
				_state_timer = maxf(search_pause_seconds * 0.75, 0.25)
				_show_alert_cue("?", _state_timer)
			elif _state_timer <= 0.0:
				_investigate_searching = false
				has_last_known_pos = false
				_set_state(State.PATROL)
			return

	velocity.x = move_toward(velocity.x, move_dir * (patrol_speed * 1.25), ground_acceleration * delta)


func _process_position(delta: float) -> void:
	if _decision_timer <= 0.0:
		_decision_timer = 0.12
		if not _update_target_awareness():
			if has_last_known_pos and _memory_timer > 0.0:
				_show_alert_cue("?", 0.8)
				_set_state(State.INVESTIGATE)
			else:
				_set_state(State.PATROL)
			return

	if focus_target == null or not is_instance_valid(focus_target):
		_set_state(State.PATROL)
		return

	var to_target := focus_target.global_position - global_position
	var dist := to_target.length()
	var abs_dx := absf(to_target.x)
	var dir_to_target := signf(to_target.x) if abs_dx > 4.0 else facing_dir
	facing_dir = dir_to_target

	# 1. Reactive Arcane Blink Escape when rushed up close or facing incoming spell!
	if is_on_floor() and _blink_cooldown <= 0.0:
		if dist <= danger_close_radius or _has_incoming_projectile_threat():
			if _try_start_blink_escape(-dir_to_target):
				return

	# 2. Choose smartest spell when off post-cast recovery.
	if is_on_floor() and _cast_recover_timer <= 0.0:
		# Priority A: Heal / Frenzy-Buff an injured or unbuffed Goblin ally!
		if _buff_cooldown <= 0.0 and dist > danger_close_radius * 0.85:
			var ally := _find_ally_needing_buff()
			if ally != null:
				_start_cast_buff(ally)
				return

		# Priority B: Predictive Ground Rune Trap to zone/flush the player!
		if _rune_cooldown <= 0.0 and abs_dx <= preferred_max_range * 1.15 and absf(to_target.y) <= 180.0:
			_start_cast_rune_trap()
			return

		# Priority C: Guided Arcane Bolt when target is in clear LOS!
		if _bolt_cooldown <= 0.0 and dist <= detection_radius and _has_line_of_sight_to(focus_target):
			_start_cast_bolt()
			return

	# 3. Backline kiting: stay comfortably between preferred_min_range and preferred_max_range.
	var move_dir := 0.0
	if abs_dx < preferred_min_range:
		move_dir = -dir_to_target
	elif abs_dx > preferred_max_range:
		move_dir = dir_to_target

	if not is_zero_approx(move_dir) and is_on_floor():
		if not has_safe_floor_ahead(move_dir, 18.0) or _is_wall_ahead(move_dir):
			move_dir = 0.0

	velocity.x = move_toward(velocity.x, move_dir * kite_speed, ground_acceleration * delta)


func _start_cast_bolt() -> void:
	_spell_released = false
	_state_timer = maxf(bolt_cast_seconds, 0.2)
	_show_alert_cue("BOLT", _state_timer)
	_set_state(State.CAST_BOLT)


func _process_cast_bolt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	if focus_target != null and is_instance_valid(focus_target):
		var dx := focus_target.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing_dir = signf(dx)
	if _state_timer <= 0.0:
		if not _spell_released:
			_spawn_magic_bolt()
			_spell_released = true
		_bolt_cooldown = bolt_cooldown_seconds
		_cast_recover_timer = post_cast_recover_seconds
		_set_state(State.POSITION)


func _spawn_magic_bolt() -> GoblinMagicBolt:
	if bolt_scene == null or not is_inside_tree():
		return null
	var bolt := bolt_scene.instantiate() as GoblinMagicBolt
	if bolt == null:
		return null
	var parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
	if parent == null:
		bolt.queue_free()
		return null
	var origin := _get_cast_origin_world()
	var aim_pos := origin + Vector2(facing_dir * 220.0, 0.0)
	if focus_target != null and is_instance_valid(focus_target):
		aim_pos = _get_target_aim_point(focus_target)
		if focus_target is CharacterBody2D:
			var lead_t := clampf(origin.distance_to(aim_pos) / maxf(bolt.speed, 120.0), 0.1, 0.45)
			aim_pos += (focus_target as CharacterBody2D).velocity * (lead_t * 0.35)
	bolt.damage = bolt_damage
	bolt.knockout_damage = bolt_knockout_damage
	parent.add_child(bolt)
	bolt.global_position = origin
	bolt.launch(aim_pos - origin, self, focus_target)
	spell_cast.emit(&"bolt")
	return bolt


func _start_cast_rune_trap() -> void:
	_spell_released = false
	_state_timer = maxf(rune_cast_seconds, 0.25)
	_show_alert_cue("RUNE", _state_timer)
	_set_state(State.CAST_RUNE_TRAP)


func _process_cast_rune_trap(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	if focus_target != null and is_instance_valid(focus_target):
		var dx := focus_target.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing_dir = signf(dx)
	if _state_timer <= 0.0:
		if not _spell_released:
			_spawn_rune_trap()
			_spell_released = true
		_rune_cooldown = rune_cooldown_seconds
		_cast_recover_timer = post_cast_recover_seconds
		_set_state(State.POSITION)


func _spawn_rune_trap() -> GoblinRuneTrap:
	if rune_trap_scene == null or not is_inside_tree():
		return null
	var trap := rune_trap_scene.instantiate() as GoblinRuneTrap
	if trap == null:
		return null
	var parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
	if parent == null:
		trap.queue_free()
		return null

	var target_pos := global_position + Vector2(facing_dir * 160.0, 0.0)
	if focus_target != null and is_instance_valid(focus_target):
		target_pos = focus_target.global_position
		if focus_target is CharacterBody2D:
			var vel := (focus_target as CharacterBody2D).velocity
			target_pos.x += clampf(vel.x * 0.42, -95.0, 95.0)
	var floor_pos := _snap_point_to_floor(target_pos)

	trap.damage = rune_damage
	trap.knockout_damage = rune_knockout_damage
	trap.setup(self)
	parent.add_child(trap)
	trap.global_position = floor_pos
	spell_cast.emit(&"rune_trap")
	return trap


func _snap_point_to_floor(world_pos: Vector2) -> Vector2:
	if not is_inside_tree():
		return world_pos
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return world_pos
	var query := PhysicsRayQueryParameters2D.create(
		Vector2(world_pos.x, world_pos.y - 48.0),
		Vector2(world_pos.x, world_pos.y + 180.0),
		ledge_terrain_mask
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	var hit := world_2d.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return hit.get("position", world_pos) as Vector2
	return world_pos


func _start_cast_buff(ally: Node2D) -> void:
	_buff_target = ally
	_spell_released = false
	_state_timer = maxf(buff_cast_seconds, 0.3)
	_show_alert_cue("RALLY", _state_timer)
	_set_state(State.CAST_BUFF)


func _process_cast_buff(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	if _buff_target == null or not is_instance_valid(_buff_target) or bool(_buff_target.get("dead")):
		_buff_target = null
		_set_state(State.POSITION)
		return
	var dx := _buff_target.global_position.x - global_position.x
	if absf(dx) > 4.0:
		facing_dir = signf(dx)
	if _state_timer <= 0.0:
		if not _spell_released and _buff_target.has_method("apply_mage_buff"):
			_buff_target.call("apply_mage_buff", buff_heal_amount, buff_duration_seconds)
			_spell_released = true
			spell_cast.emit(&"buff")
		_buff_target = null
		_buff_cooldown = buff_cooldown_seconds
		_cast_recover_timer = post_cast_recover_seconds
		_set_state(State.POSITION)


func _try_start_blink_escape(preferred_away_dir: float) -> bool:
	var dest := _find_safe_blink_destination(preferred_away_dir)
	if dest.distance_to(global_position) < 48.0:
		return false
	_blink_destination = dest
	_state_timer = maxf(blink_telegraph_seconds, 0.1)
	_blink_cooldown = blink_cooldown_seconds
	velocity.x = 0.0
	_show_alert_cue("BLINK!", _state_timer + 0.15)
	_set_state(State.BLINK_ESCAPE)
	return true


func _process_blink_escape(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	if _state_timer <= 0.0:
		var from_pos := global_position
		_spawn_blink_poof(from_pos)
		global_position = _blink_destination
		velocity = Vector2.ZERO
		_spawn_blink_poof(global_position)
		if focus_target != null and is_instance_valid(focus_target):
			var dx := focus_target.global_position.x - global_position.x
			if absf(dx) > 4.0:
				facing_dir = signf(dx)
		blinked.emit(from_pos, global_position)
		_set_state(State.POSITION)


func _find_safe_blink_destination(preferred_away_dir: float) -> Vector2:
	var dir := signf(preferred_away_dir)
	if is_zero_approx(dir):
		dir = -facing_dir if not is_zero_approx(facing_dir) else 1.0
	# Try retreating backward first; if cornered by wall/cliff, blink cleanly behind the player!
	var candidate_offsets: Array[float] = [
		dir * blink_distance,
		dir * (blink_distance * 0.72),
		dir * (blink_distance * 0.48),
		-dir * blink_distance,
		-dir * (blink_distance * 0.75),
	]
	for dx in candidate_offsets:
		var test_x := global_position.x + dx
		if _is_blink_spot_clear_and_grounded(test_x, global_position.y):
			return _snap_point_to_floor(Vector2(test_x, global_position.y))
	return global_position


func _is_blink_spot_clear_and_grounded(target_x: float, ref_y: float) -> bool:
	if not has_safe_ground_at(target_x, ref_y, 72.0):
		return false
	if not has_safe_ground_at(target_x - 12.0, ref_y, 72.0) or not has_safe_ground_at(target_x + 12.0, ref_y, 72.0):
		return false
	if not is_inside_tree():
		return true
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return true
	# Ensure destination isn't inside a solid wall.
	var body_check := PhysicsRayQueryParameters2D.create(
		Vector2(target_x, ref_y - 42.0),
		Vector2(target_x, ref_y - 8.0),
		ledge_terrain_mask
	)
	body_check.collide_with_areas = false
	body_check.collide_with_bodies = true
	body_check.exclude = [get_rid()]
	if not world_2d.direct_space_state.intersect_ray(body_check).is_empty():
		return false
	# Ensure no solid wall cuts straight through the blink path (allows blinking past player).
	var path_check := PhysicsRayQueryParameters2D.create(
		Vector2(global_position.x, ref_y - 24.0),
		Vector2(target_x, ref_y - 24.0),
		ledge_terrain_mask
	)
	path_check.collide_with_areas = false
	path_check.collide_with_bodies = true
	path_check.exclude = [get_rid()]
	var hit := world_2d.direct_space_state.intersect_ray(path_check)
	if not hit.is_empty() and not _is_one_way_collider(hit.get("collider") as Node):
		return false
	return true


func _spawn_blink_poof(world_pos: Vector2) -> void:
	if not is_inside_tree() or not PIXEL_FX_SCRIPT.has_effect(&"spawn/poof"):
		return
	var fx_parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
	if fx_parent == null:
		return
	PIXEL_FX_SCRIPT.spawn(fx_parent, &"spawn/poof", world_pos + Vector2(0.0, -22.0), {
		"loop": false,
		"auto_free": true,
		"scale": 0.34,
		"speed_scale": 1.8,
		"unshaded": true,
		"z_index": 16,
		"modulate": Color(0.56, 0.90, 1.0, 0.85),
	})


func _is_wall_ahead(dir: float) -> bool:
	if is_zero_approx(dir) or not is_inside_tree():
		return false
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return false
	var probe := PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0.0, -16.0),
		global_position + Vector2(signf(dir) * 26.0, -16.0),
		ledge_terrain_mask
	)
	probe.collide_with_areas = false
	probe.collide_with_bodies = true
	probe.exclude = [get_rid()]
	var hit := world_2d.direct_space_state.intersect_ray(probe)
	return not hit.is_empty() and not _is_one_way_collider(hit.get("collider") as Node)


func _get_cast_origin_world() -> Vector2:
	if cast_origin != null:
		return global_position + Vector2(absf(cast_origin.position.x) * facing_dir, cast_origin.position.y)
	return global_position + Vector2(18.0 * facing_dir, -36.0)


func _process_hurt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * 0.75 * delta)
	if _state_timer <= 0.0:
		if focus_target != null and is_instance_valid(focus_target):
			_set_state(State.POSITION)
		elif has_last_known_pos and _memory_timer > 0.0:
			_set_state(State.INVESTIGATE)
		else:
			_set_state(State.PATROL)


func _on_damaged(
	_damage_taken: float,
	damage_source_position: Vector2,
	damage_source: Node,
	_knockout_damage: float
) -> void:
	# Interrupt channeled spells cleanly when struck!
	_buff_target = null
	_hurt_flash_timer = 0.18
	var actor := CombatLayers.resolve_combat_actor(damage_source) as Node2D
	if actor != null and is_instance_valid(actor) and is_valid_target(actor):
		focus_target = actor
		last_known_target_pos = actor.global_position
		has_last_known_pos = true
		_memory_timer = maxf(memory_seconds, 1.0)
		_alert_nearby_allies(actor)
	apply_knockback_from(damage_source_position)
	_state_timer = maxf(hurt_stagger_seconds, 0.1)
	_set_state(State.HURT)


func _on_died() -> void:
	_buff_target = null
	if buff_beam != null:
		buff_beam.visible = false
	if threat_sensor != null:
		threat_sensor.set_deferred("monitoring", false)
	_set_state(State.DEAD, true)
	set_physics_process(false)
	_update_placeholder_visuals(0.0)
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
	if body_visual != null:
		death_tween.parallel().tween_property(body_visual, "scale", Vector2(1.2, 0.25), maxf(death_fade_seconds, 0.05))
	death_tween.tween_callback(Callable(self, "queue_free"))


func _set_state(new_state: State, force: bool = false) -> void:
	if not force and state == new_state:
		return
	var previous := state
	if new_state == State.INVESTIGATE:
		_investigate_searching = false
	state = new_state
	_update_debug_labels()
	state_changed.emit(previous, new_state)


# =============================================================================
# PLACEHOLDER VISUALS (CLEANLY ISOLATED FOR FUTURE SPRITE SWAP)
# =============================================================================

func _show_alert_cue(text: String, duration: float) -> void:
	_alert_cue_text = text
	_alert_cue_timer = maxf(duration, 0.1)
	_update_debug_labels()


func _update_debug_labels() -> void:
	var clean_active := CleanModeSystem.is_clean_active(self)
	if state_label != null:
		state_label.visible = not clean_active and state != State.DEAD
		state_label.text = _get_state_name()
	if alert_label != null:
		alert_label.visible = not clean_active and _alert_cue_timer > 0.0 and state != State.DEAD
		alert_label.text = _alert_cue_text


func _get_state_name() -> String:
	match state:
		State.PATROL: return "patrol"
		State.ALERT: return "alert!"
		State.INVESTIGATE: return "search"
		State.POSITION: return "kite"
		State.CAST_BOLT: return "bolt"
		State.CAST_RUNE_TRAP: return "rune"
		State.CAST_BUFF: return "rally"
		State.BLINK_ESCAPE: return "blink"
		State.HURT: return "hurt"
		State.DEAD: return "dead"
		_: return "mage"


func _update_placeholder_visuals(delta: float) -> void:
	_update_debug_labels()
	if visual_rig == null:
		return

	_orb_pulse_phase += delta * 9.0
	visual_rig.scale.x = -1.0 if facing_dir < 0.0 else 1.0

	var robe_col := COLOR_ROBE_IDLE
	var orb_col := COLOR_ORB_IDLE
	var staff_rot := 0.10
	var orb_scale := 1.0 + 0.12 * sin(_orb_pulse_phase)

	match state:
		State.ALERT:
			robe_col = COLOR_ROBE_CAST
			staff_rot = -0.35
		State.CAST_BOLT:
			robe_col = COLOR_ROBE_CAST
			orb_col = COLOR_ORB_BOLT
			staff_rot = 0.55
			orb_scale = 1.45 + 0.25 * sin(_orb_pulse_phase * 2.5)
		State.CAST_RUNE_TRAP:
			robe_col = COLOR_ROBE_CAST
			orb_col = COLOR_ORB_RUNE
			staff_rot = -0.65
			orb_scale = 1.50 + 0.25 * sin(_orb_pulse_phase * 2.8)
		State.CAST_BUFF:
			robe_col = COLOR_ROBE_CAST
			orb_col = COLOR_ORB_BUFF
			staff_rot = -0.85
			orb_scale = 1.55 + 0.22 * sin(_orb_pulse_phase * 2.2)
		State.BLINK_ESCAPE:
			robe_col = COLOR_ROBE_BLINK
			orb_col = COLOR_ORB_BLINK
			orb_scale = 1.8
		State.HURT:
			robe_col = COLOR_ROBE_HURT
		State.DEAD:
			robe_col = Color(0.24, 0.22, 0.28, 0.75)

	if _hurt_flash_timer > 0.0:
		robe_col = COLOR_ROBE_HURT

	if robe_polygon != null:
		robe_polygon.color = robe_col
	if hood_polygon != null:
		hood_polygon.color = robe_col.lightened(0.08)
	if staff_pivot != null:
		staff_pivot.rotation = lerpf(staff_pivot.rotation, staff_rot, clampf(delta * 16.0, 0.0, 1.0)) if delta > 0.0 else staff_rot
	if staff_orb != null:
		staff_orb.color = orb_col
		staff_orb.scale = Vector2(orb_scale, orb_scale)

	# Live channeling tether beam to the ally being healed/buffed!
	if buff_beam != null:
		var show_beam := state == State.CAST_BUFF and _buff_target != null and is_instance_valid(_buff_target)
		buff_beam.visible = show_beam
		if show_beam:
			var from_local := to_local(_get_cast_origin_world())
			var to_local_pos := to_local(_buff_target.global_position + Vector2(0.0, -24.0))
			buff_beam.points = PackedVector2Array([from_local, to_local_pos])

	if shadow_polygon != null:
		shadow_polygon.scale = Vector2(1.0, 1.0) if is_on_floor() else Vector2(0.65, 0.65)
		shadow_polygon.color.a = 0.24 if is_on_floor() else 0.12
