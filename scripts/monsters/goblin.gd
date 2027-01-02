class_name Goblin
extends Monster

## Smart, cunning goblin skirmisher built logic-first with readable placeholder
## visuals (weapon, scrap buckler, rock toss, state cues) ready for sprite swaps.
##
## Tactical capabilities:
## - Line-of-sight + close hearing + last-known-position memory (INVESTIGATE)
## - Fair cooldown-gated threat reading: backstep EVADE (with whiff-punish) & directional GUARD
## - Directional Scrap Buckler blocking: blocks frontal hits, bypassed from behind or Rope yank,
##   broken by heavy/KO strikes into a vulnerable STAGGERED window
## - Multi-tool combat: Quick Dagger Slash (optional 2-hit follow-up / hit-and-run disengage),
##   Ballistic Lunge Ambush, and velocity-leading parabolic Rock Throw
## - Terrain intelligence: obstacle vaulting, platform climbing, safe gap leaps, lethal-ledge safety
## - Pack coordination: war-cry alert propagation, pincer flanking, vanguard/ranged slot rotation,
##   and low-HP solo retreat vs pack courage

signal guard_blocked(attacker: Node, blocked_damage: float)
signal guard_broken(attacker: Node)
signal sneak_ambush_warning(goblin: Goblin, target: Node2D)
signal state_changed(previous_state: State, new_state: State)

const GOBLIN_ROCK_SCENE: PackedScene = preload("res://scenes/monsters/goblin_rock.tscn")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

enum State {
	PATROL,
	ALERT,
	INVESTIGATE,
	SNEAK_STALK,
	SNEAK_AMBUSH,
	SKIRMISH,
	MELEE_SLASH,
	LUNGE_SLASH,
	ROCK_THROW,
	EVADE,
	GUARD,
	RETREAT,
	STAGGERED,
	HURT,
	DEAD
}

enum AttackSubPhase {
	WINDUP,
	ACTIVE,
	RECOVER
}

@export_group("Senses & Memory")
@export_range(80.0, 900.0, 10.0, "suffix:px") var detection_radius: float = 460.0
@export_range(40.0, 260.0, 5.0, "suffix:px") var proximity_sense_radius: float = 115.0
@export_range(120.0, 1000.0, 10.0, "suffix:px") var disengage_radius: float = 640.0
@export_range(0.5, 10.0, 0.25, "suffix:s") var memory_seconds: float = 4.0
@export_range(0.3, 4.0, 0.1, "suffix:s") var search_pause_seconds: float = 1.4
@export_range(0.1, 1.0, 0.02, "suffix:s") var alert_reaction_seconds: float = 0.26
@export_range(80.0, 700.0, 10.0, "suffix:px") var ally_alert_radius: float = 360.0

@export_group("Sneak Attack")
@export var sneak_attack_enabled: bool = true
@export_range(40.0, 220.0, 5.0, "suffix:px/s") var sneak_stalk_speed: float = 96.0
@export_range(60.0, 220.0, 5.0, "suffix:px") var sneak_trigger_range: float = 128.0
@export_range(120.0, 520.0, 10.0, "suffix:px") var sneak_max_start_distance: float = 340.0
@export_range(0.15, 0.9, 0.02, "suffix:s") var sneak_warning_seconds: float = 0.38
@export_range(220.0, 580.0, 10.0, "suffix:px/s") var sneak_leap_horizontal_speed: float = 395.0
@export_range(180.0, 520.0, 10.0, "suffix:px/s") var sneak_leap_vertical_speed: float = 285.0
@export var sneak_damage: float = 2.5
@export var sneak_knockout_damage: float = 20.0
@export_range(0.15, 1.0, 0.02, "suffix:s") var sneak_recover_seconds: float = 0.42
@export_range(1.5, 12.0, 0.25, "suffix:s") var sneak_cooldown_seconds: float = 5.5
@export_range(0.0, 1.0, 0.05) var sneak_midfight_chance: float = 0.42

@export_group("Movement & Terrain")
@export var gravity: float = 1500.0
@export_range(40.0, 320.0, 5.0, "suffix:px/s") var patrol_speed: float = 82.0
@export_range(60.0, 320.0, 5.0, "suffix:px/s") var investigate_speed: float = 115.0
@export_range(100.0, 420.0, 5.0, "suffix:px/s") var skirmish_speed: float = 185.0
@export_range(100.0, 420.0, 5.0, "suffix:px/s") var retreat_speed: float = 205.0
@export_range(300.0, 2400.0, 50.0, "suffix:px/s²") var ground_acceleration: float = 1200.0
@export_range(120.0, 1400.0, 25.0, "suffix:px/s²") var air_acceleration: float = 480.0
@export_range(40.0, 420.0, 10.0, "suffix:px") var patrol_radius: float = 180.0
@export_range(240.0, 720.0, 10.0, "suffix:px/s") var obstacle_jump_speed: float = 430.0
@export_range(320.0, 760.0, 10.0, "suffix:px/s") var platform_jump_speed: float = 550.0
@export_range(160.0, 420.0, 10.0, "suffix:px/s") var gap_jump_horizontal_speed: float = 250.0
@export_range(300.0, 680.0, 10.0, "suffix:px/s") var gap_jump_vertical_speed: float = 450.0

@export_group("Tactical Spacing & Pack")
@export_range(50.0, 160.0, 5.0, "suffix:px") var melee_range: float = 78.0
@export_range(80.0, 260.0, 5.0, "suffix:px") var preferred_min_distance: float = 112.0
@export_range(120.0, 340.0, 5.0, "suffix:px") var preferred_max_distance: float = 190.0
@export_range(150.0, 520.0, 10.0, "suffix:px") var rock_min_range: float = 165.0
@export_range(240.0, 720.0, 10.0, "suffix:px") var rock_max_range: float = 430.0
@export_range(120.0, 640.0, 10.0, "suffix:px") var pack_coordination_radius: float = 420.0
@export_range(1, 5, 1) var max_melee_vanguard: int = 2
@export_range(0.05, 0.7, 0.05) var retreat_hp_ratio: float = 0.30

@export_group("Melee & Lunge")
@export var melee_damage: float = 1.5
@export var melee_knockout_damage: float = 12.0
@export_range(0.08, 0.8, 0.02, "suffix:s") var melee_windup_seconds: float = 0.24
@export_range(0.05, 0.4, 0.01, "suffix:s") var melee_active_seconds: float = 0.12
@export_range(0.08, 0.8, 0.02, "suffix:s") var melee_recover_seconds: float = 0.24
@export_range(0.2, 3.0, 0.05, "suffix:s") var melee_cooldown_seconds: float = 0.85
@export_range(0.0, 1.0, 0.05) var combo_followup_chance: float = 0.38
@export var lunge_damage: float = 2.0
@export var lunge_knockout_damage: float = 16.0
@export_range(0.12, 0.9, 0.02, "suffix:s") var lunge_windup_seconds: float = 0.34
@export_range(160.0, 520.0, 10.0, "suffix:px/s") var lunge_horizontal_speed: float = 340.0
@export_range(160.0, 560.0, 10.0, "suffix:px/s") var lunge_vertical_speed: float = 310.0
@export_range(0.1, 0.8, 0.02, "suffix:s") var lunge_recover_seconds: float = 0.30
@export_range(0.5, 5.0, 0.1, "suffix:s") var lunge_cooldown_seconds: float = 2.1

@export_group("Rock Throw")
@export var rock_projectile_scene: PackedScene = GOBLIN_ROCK_SCENE
@export var rock_damage: float = 1.0
@export var rock_knockout_damage: float = 10.0
@export_range(0.15, 1.0, 0.02, "suffix:s") var rock_windup_seconds: float = 0.40
@export_range(0.1, 0.8, 0.02, "suffix:s") var rock_recover_seconds: float = 0.28
@export_range(0.6, 5.0, 0.1, "suffix:s") var rock_cooldown_seconds: float = 2.2
@export_range(0.0, 1.0, 0.05) var throw_lead_accuracy: float = 0.65

@export_group("Defense & Reactions")
@export_range(60.0, 220.0, 5.0, "suffix:px") var melee_threat_range: float = 118.0
@export_range(140.0, 420.0, 10.0, "suffix:px/s") var evade_horizontal_speed: float = 265.0
@export_range(100.0, 360.0, 10.0, "suffix:px/s") var evade_vertical_speed: float = 185.0
@export_range(0.15, 0.6, 0.02, "suffix:s") var evade_duration_seconds: float = 0.28
@export_range(0.6, 6.0, 0.1, "suffix:s") var evade_cooldown_seconds: float = 2.3
@export_range(0.25, 1.5, 0.05, "suffix:s") var guard_duration_seconds: float = 0.65
@export_range(0.8, 6.0, 0.1, "suffix:s") var guard_cooldown_seconds: float = 2.5
@export_range(1.0, 20.0, 0.5) var guard_max_poise: float = 5.5
@export_range(5.0, 40.0, 1.0) var guard_break_knockout_threshold: float = 18.0
@export_range(0.4, 2.5, 0.05, "suffix:s") var staggered_seconds: float = 1.15
@export_range(1.0, 2.0, 0.05) var stagger_damage_multiplier: float = 1.35
@export_range(0.08, 0.6, 0.02, "suffix:s") var hurt_stagger_seconds: float = 0.22

@export_group("Death Cleanup")
@export_range(0.0, 4.0, 0.05, "suffix:s") var death_fade_delay_seconds: float = 0.45
@export_range(0.05, 4.0, 0.05, "suffix:s") var death_fade_seconds: float = 0.55

@onready var body_visual: Node2D = get_node_or_null("BodyVisual") as Node2D
@onready var visual_rig: Node2D = get_node_or_null("BodyVisual/Rig") as Node2D
@onready var shadow_polygon: Polygon2D = get_node_or_null("BodyVisual/Shadow") as Polygon2D
@onready var torso_polygon: Polygon2D = get_node_or_null("BodyVisual/Rig/Torso") as Polygon2D
@onready var head_polygon: Polygon2D = get_node_or_null("BodyVisual/Rig/Head") as Polygon2D
@onready var weapon_pivot: Node2D = get_node_or_null("BodyVisual/Rig/WeaponPivot") as Node2D
@onready var slash_arc: Polygon2D = get_node_or_null("BodyVisual/Rig/WeaponPivot/SlashArc") as Polygon2D
@onready var warning_glint: Polygon2D = get_node_or_null("BodyVisual/Rig/WarningGlint") as Polygon2D
@onready var shield_visual: Node2D = get_node_or_null("BodyVisual/Rig/ShieldVisual") as Node2D
@onready var shield_fill: Polygon2D = get_node_or_null("BodyVisual/Rig/ShieldVisual/Fill") as Polygon2D
@onready var rock_visual: Node2D = get_node_or_null("BodyVisual/Rig/RockVisual") as Node2D
@onready var melee_hitbox: Area2D = get_node_or_null("MeleeHitbox") as Area2D
@onready var threat_sensor: Area2D = get_node_or_null("ThreatSensor") as Area2D
@onready var throw_origin: Marker2D = get_node_or_null("ThrowOrigin") as Marker2D
@onready var state_label: Label = get_node_or_null("StateLabel") as Label
@onready var alert_label: Label = get_node_or_null("AlertLabel") as Label

const COLOR_BODY_IDLE := Color(0.35, 0.58, 0.28, 1.0)
const COLOR_BODY_ALERT := Color(0.42, 0.66, 0.28, 1.0)
const COLOR_BODY_WINDUP := Color(0.84, 0.62, 0.24, 1.0)
const COLOR_BODY_RETREAT := Color(0.48, 0.52, 0.34, 1.0)
const COLOR_BODY_STAGGER := Color(0.76, 0.68, 0.30, 1.0)
const COLOR_BODY_HURT := Color(0.98, 0.32, 0.24, 1.0)
const COLOR_BODY_DEAD := Color(0.32, 0.35, 0.30, 0.85)
const COLOR_SHIELD_IDLE := Color(0.50, 0.44, 0.34, 1.0)
const COLOR_SHIELD_BLOCK := Color(0.98, 0.92, 0.64, 1.0)

var state: State = State.PATROL
var attack_sub_phase: AttackSubPhase = AttackSubPhase.WINDUP
var focus_target: Node2D = null
var home_anchor: Vector2 = Vector2.ZERO
var last_known_target_pos: Vector2 = Vector2.ZERO
var has_last_known_pos: bool = false
var facing_dir: float = 1.0

var rng := RandomNumberGenerator.new()
var death_tween: Tween

# Tactical timers & state memory
var _decision_timer: float = 0.0
var _state_timer: float = 0.0
var _sub_phase_timer: float = 0.0
var _memory_timer: float = 0.0
var _patrol_pause_timer: float = 0.0
var _patrol_direction: float = 1.0
var _search_look_timer: float = 0.0
var _melee_cooldown: float = 0.0
var _lunge_cooldown: float = 0.0
var _rock_cooldown: float = 0.0
var _sneak_cooldown: float = 0.0
var _evade_cooldown: float = 0.0
var _guard_cooldown: float = 0.0
var _jump_cooldown: float = 0.0
var _post_attack_disengage_timer: float = 0.0
var _whiff_punish_window: float = 0.0
var _alert_cue_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _guard_flash_timer: float = 0.0
var _frenzy_buff_timer: float = 0.0
var _player_head_bounce_cooldown: float = 0.0

var _guard_poise: float = 5.5
var _combo_step: int = 0
var _swing_hit_ids: Dictionary = {}
var _pending_lunge_velocity: Vector2 = Vector2.ZERO
var _lunge_has_launched: bool = false
var _rock_released: bool = false
var _investigate_searching: bool = false
var _sneak_has_leapt: bool = false
var _sneak_pending_velocity: Vector2 = Vector2.ZERO
var _pack_flank_side: float = 1.0
var _pack_is_ranged_support: bool = false
var _pack_ally_count: int = 0
var _run_bob_phase: float = 0.0
var _alert_cue_text: String = ""


func _ready() -> void:
	super._ready()
	if progression_kill_reward_id == &"":
		progression_kill_reward_id = &"enemy_kill.goblin"
	add_to_group(&"goblin")
	add_to_group(&"rope_attachable")
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	home_anchor = global_position
	_patrol_direction = -1.0 if rng.randf() < 0.5 else 1.0
	facing_dir = _patrol_direction
	_guard_poise = guard_max_poise
	if melee_hitbox != null:
		melee_hitbox.monitoring = false
		melee_hitbox.monitorable = false
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_set_state(State.PATROL, true)
	_update_placeholder_visuals(0.0)


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_update_debug_labels()


func set_home_anchor(anchor: Vector2) -> void:
	home_anchor = anchor


## External pack alert hook called by nearby goblins when spotting or engaging a target.
func alert_from_ally(target: Node2D, target_pos: Vector2) -> void:
	if dead or state == State.DEAD:
		return
	if target == null or not is_instance_valid(target) or not is_valid_target(target):
		return
	if state in [
		State.ALERT,
		State.SNEAK_STALK,
		State.SNEAK_AMBUSH,
		State.SKIRMISH,
		State.MELEE_SLASH,
		State.LUNGE_SLASH,
		State.ROCK_THROW,
		State.EVADE,
		State.GUARD,
		State.RETREAT,
	]:
		return
	focus_target = target
	last_known_target_pos = target_pos
	has_last_known_pos = true
	_memory_timer = maxf(memory_seconds, 1.0)
	_enter_alert_attention(target, false)


func apply_mage_buff(heal_amount: float, duration: float) -> void:
	if dead:
		return
	if heal_amount > 0.0:
		heal(heal_amount)
	_frenzy_buff_timer = maxf(_frenzy_buff_timer, maxf(duration, 0.5))
	_show_alert_cue("BUFF!", 0.65)


func is_mage_buffed() -> bool:
	return _frenzy_buff_timer > 0.0 and not dead


func is_guarding() -> bool:
	return state == State.GUARD and not dead


func is_staggered() -> bool:
	return state == State.STAGGERED and not dead


func is_melee_vanguard() -> bool:
	return not _pack_is_ranged_support


func _get_effective_speed(base_speed: float) -> float:
	return base_speed * (1.22 if _frenzy_buff_timer > 0.0 else 1.0)


## Overridden to implement directional Scrap Buckler blocking, backstab bypass,
## rope guard-break, and staggered bonus punish damage.
func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	if dead or amount <= 0.0:
		return

	var incoming_amount := amount
	var rope_yanked := not Rope.get_attached_ropes_for_body(self).is_empty()

	if state == State.GUARD:
		var from_front := _is_position_in_front(damage_source_position)
		if rope_yanked:
			_trigger_guard_break(damage_source, damage_source_position)
			super.take_damage(incoming_amount, damage_source_position, damage_source, knockout_damage)
			return

		if from_front:
			var poise_damage := maxf(incoming_amount, 1.0) + maxf(knockout_damage, 0.0) * 0.14
			_guard_poise -= poise_damage
			if knockout_damage >= guard_break_knockout_threshold or _guard_poise <= 0.0:
				_trigger_guard_break(damage_source, damage_source_position)
				var break_damage := maxf(incoming_amount * 0.5, 0.5)
				super.take_damage(break_damage, damage_source_position, damage_source, 0.0)
				return

			# Clean frontal block with scrap buckler!
			_guard_flash_timer = 0.18
			_whiff_punish_window = 0.50
			var away_dir := -signf(facing_dir)
			if not is_zero_approx(damage_source_position.x - global_position.x):
				away_dir = signf(global_position.x - damage_source_position.x)
			velocity.x = away_dir * 110.0
			_show_alert_cue("BLOCK", 0.45)
			guard_blocked.emit(damage_source, incoming_amount)
			_register_attacker_awareness(damage_source, damage_source_position)
			if incoming_amount > 2.5:
				# Minor chip damage on very strong frontal hits that don't break poise.
				var chip := incoming_amount * 0.2
				hp = maxf(hp - chip, 1.0)
				_update_hp_bar()
			return
		else:
			# Flanked / attacked from behind: bypasses the shield cleanly!
			_show_alert_cue("FLANK!", 0.6)
			_set_state(State.HURT)
			super.take_damage(incoming_amount, damage_source_position, damage_source, knockout_damage)
			return

	if state == State.STAGGERED:
		incoming_amount *= maxf(stagger_damage_multiplier, 1.0)

	super.take_damage(incoming_amount, damage_source_position, damage_source, knockout_damage)


func _physics_process(delta: float) -> void:
	if dead or state == State.DEAD:
		return

	_tick_timers(delta)
	apply_gravity(delta, gravity)
	var velocity_after_gravity := velocity

	# Being lassoed while holding guard pulls the buckler open immediately!
	if state == State.GUARD and not Rope.get_attached_ropes_for_body(self).is_empty():
		_trigger_guard_break(focus_target, focus_target.global_position if focus_target != null else global_position)

	if state not in [State.GUARD, State.STAGGERED, State.HURT, State.EVADE, State.SNEAK_STALK]:
		process_touch_damage(delta)

	match state:
		State.PATROL:
			_process_patrol(delta)
		State.ALERT:
			_process_alert(delta)
		State.INVESTIGATE:
			_process_investigate(delta)
		State.SNEAK_STALK:
			_process_sneak_stalk(delta)
		State.SNEAK_AMBUSH:
			_process_sneak_ambush(delta)
		State.SKIRMISH:
			_process_skirmish(delta)
		State.MELEE_SLASH:
			_process_melee_slash(delta)
		State.LUNGE_SLASH:
			_process_lunge_slash(delta)
		State.ROCK_THROW:
			_process_rock_throw(delta)
		State.EVADE:
			_process_evade(delta)
		State.GUARD:
			_process_guard(delta)
		State.RETREAT:
			_process_retreat(delta)
		State.STAGGERED:
			_process_staggered(delta)
		State.HURT:
			_process_hurt(delta)

	_move_and_slide_with_rope(delta, velocity_after_gravity)
	_update_placeholder_visuals(delta)


func _tick_timers(delta: float) -> void:
	_decision_timer = maxf(_decision_timer - delta, 0.0)
	_state_timer = maxf(_state_timer - delta, 0.0)
	_sub_phase_timer = maxf(_sub_phase_timer - delta, 0.0)
	_memory_timer = maxf(_memory_timer - delta, 0.0)
	_patrol_pause_timer = maxf(_patrol_pause_timer - delta, 0.0)
	_search_look_timer = maxf(_search_look_timer - delta, 0.0)
	var cd_rate := 1.25 if _frenzy_buff_timer > 0.0 else 1.0
	_melee_cooldown = maxf(_melee_cooldown - delta * cd_rate, 0.0)
	_lunge_cooldown = maxf(_lunge_cooldown - delta * cd_rate, 0.0)
	_rock_cooldown = maxf(_rock_cooldown - delta * cd_rate, 0.0)
	_sneak_cooldown = maxf(_sneak_cooldown - delta, 0.0)
	_evade_cooldown = maxf(_evade_cooldown - delta * cd_rate, 0.0)
	_guard_cooldown = maxf(_guard_cooldown - delta * cd_rate, 0.0)
	_jump_cooldown = maxf(_jump_cooldown - delta, 0.0)
	_post_attack_disengage_timer = maxf(_post_attack_disengage_timer - delta, 0.0)
	_whiff_punish_window = maxf(_whiff_punish_window - delta, 0.0)
	_alert_cue_timer = maxf(_alert_cue_timer - delta, 0.0)
	_hurt_flash_timer = maxf(_hurt_flash_timer - delta, 0.0)
	_guard_flash_timer = maxf(_guard_flash_timer - delta, 0.0)
	_frenzy_buff_timer = maxf(_frenzy_buff_timer - delta, 0.0)
	_player_head_bounce_cooldown = maxf(_player_head_bounce_cooldown - delta, 0.0)
	if state != State.GUARD:
		_guard_poise = minf(_guard_poise + delta * 1.1, guard_max_poise)


func _move_and_slide_with_rope(delta: float, velocity_after_gravity: Vector2) -> void:
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_after_gravity,
		delta
	)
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
		velocity = Vector2(away * 195.0, -260.0)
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
	velocity = Vector2(away * 195.0, -260.0)
	_player_head_bounce_cooldown = 0.22


# =============================================================================
# SENSES, STEALTH & MEMORY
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
	var from_pos := global_position + Vector2(0.0, -30.0)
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

	# Try acquiring another valid visible target.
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


func _register_attacker_awareness(attacker: Node, source_pos: Vector2) -> void:
	var actor := CombatLayers.resolve_combat_actor(attacker) as Node2D
	if actor != null and is_instance_valid(actor) and is_valid_target(actor):
		focus_target = actor
		last_known_target_pos = actor.global_position
		has_last_known_pos = true
		_memory_timer = maxf(memory_seconds, 1.0)
		_alert_nearby_allies(actor)
	elif source_pos != Vector2.ZERO:
		last_known_target_pos = source_pos
		has_last_known_pos = true
		_memory_timer = maxf(memory_seconds, 1.0)


# =============================================================================
# THREAT READING & PACK COORDINATION
# =============================================================================

func _detect_incoming_threat() -> Dictionary:
	var result := {"detected": false, "is_ranged": false, "direction": facing_dir, "source_pos": global_position}

	# 1. Check active player/target melee swing or spell cast state.
	if focus_target != null and is_instance_valid(focus_target):
		var dx := focus_target.global_position.x - global_position.x
		var dy := absf(focus_target.global_position.y - global_position.y)
		var dist := global_position.distance_to(focus_target.global_position)
		if dist <= melee_threat_range and dy <= 64.0 and _is_target_actively_attacking(focus_target):
			if _is_target_facing_me(focus_target):
				result["detected"] = true
				result["is_ranged"] = _is_target_casting_spell(focus_target)
				result["direction"] = signf(dx) if not is_zero_approx(dx) else facing_dir
				result["source_pos"] = focus_target.global_position
				return result

	# 2. Check ThreatSensor for incoming spell projectiles or active attack hitboxes.
	if threat_sensor != null and threat_sensor.monitoring:
		for area in threat_sensor.get_overlapping_areas():
			if area == null or not is_instance_valid(area) or _is_self_or_child(area):
				continue
			if area.is_in_group("enemy_projectile") or area.is_in_group("goblin_rock"):
				continue
			var area_source := CombatLayers.resolve_combat_actor(area)
			if area_source != null and area_source.is_in_group("monster"):
				continue
			var dx := area.global_position.x - global_position.x
			# Only react to projectiles/hitboxes approaching or overlapping in front/nearby.
			var proj_vel = area.get("velocity")
			if proj_vel is Vector2 and (proj_vel as Vector2).length_squared() > 100.0:
				var to_me := global_position - area.global_position
				if (proj_vel as Vector2).dot(to_me) <= 0.0:
					continue
				result["is_ranged"] = true
			result["detected"] = true
			result["direction"] = signf(dx) if not is_zero_approx(dx) else facing_dir
			result["source_pos"] = area.global_position
			return result

	return result


func _is_target_actively_attacking(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method("is_attacking") and bool(target.call("is_attacking")):
		return true
	if bool(target.get_meta("attacking", false)):
		return true
	var hitbox := target.get("attack_hitbox") as Area2D
	if hitbox != null and is_instance_valid(hitbox) and hitbox.monitoring:
		return true
	var current_state = target.get("current_state")
	if current_state != null and current_state is Object:
		if current_state is PlayerComboAttackState or current_state is PlayerSpecialAttack:
			return true
		var state_name_str := String(current_state.get("name")) if current_state is Node else ""
		if state_name_str.begins_with("Attack") or state_name_str.contains("Special"):
			return true
	return false


func _is_target_casting_spell(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if bool(target.get_meta("casting_spell", false)):
		return true
	var current_state = target.get("current_state")
	return current_state != null and current_state is PlayerSpecialAttack


func _is_target_facing_me(target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var dx := global_position.x - target.global_position.x
	if absf(dx) <= 18.0:
		return true
	var sprite := target.get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null:
		var target_facing := -1.0 if sprite.flip_h else 1.0
		return signf(dx) == target_facing
	var facing_val = target.get("facing_dir")
	if typeof(facing_val) == TYPE_FLOAT or typeof(facing_val) == TYPE_INT:
		return signf(dx) == signf(float(facing_val))
	return true


func _is_position_in_front(world_pos: Vector2) -> bool:
	var dx := world_pos.x - global_position.x
	if absf(dx) <= 8.0:
		return true
	return signf(dx) == signf(facing_dir)


func _evaluate_pack_tactics() -> void:
	_pack_ally_count = 0
	_pack_is_ranged_support = false
	if focus_target == null or not is_instance_valid(focus_target) or not is_inside_tree():
		return

	var target_x := focus_target.global_position.x
	var my_side := -1.0 if global_position.x < target_x else 1.0
	var left_allies := 0
	var right_allies := 0
	var closer_combatants := 0
	var my_dist_sq := global_position.distance_squared_to(focus_target.global_position)
	var coord_r_sq := pack_coordination_radius * pack_coordination_radius

	for node in get_tree().get_nodes_in_group("goblin"):
		if node == self or not (node is Node2D):
			continue
		if bool(node.get("dead")):
			continue
		var ally_node := node as Node2D
		if global_position.distance_squared_to(ally_node.global_position) > coord_r_sq:
			continue
		_pack_ally_count += 1
		if ally_node.get("focus_target") != focus_target:
			continue
		# Backline goblin mages boost morale but never steal melee vanguard or flank slots.
		if ally_node.has_method("is_backline_caster") and bool(ally_node.call("is_backline_caster")):
			continue
		if ally_node.global_position.x < target_x:
			left_allies += 1
		else:
			right_allies += 1
		var ally_dist_sq := ally_node.global_position.distance_squared_to(focus_target.global_position)
		if ally_dist_sq < my_dist_sq or (is_equal_approx(ally_dist_sq, my_dist_sq) and ally_node.get_instance_id() < get_instance_id()):
			closer_combatants += 1

	# Pincer flanking: if allies crowd my side while the other flank is lighter, pick the open flank!
	if my_side < 0.0:
		_pack_flank_side = 1.0 if (left_allies > right_allies) else -1.0
	else:
		_pack_flank_side = -1.0 if (right_allies > left_allies) else 1.0

	# Attacker slot rotation: cap active melee vanguard so extra goblins skirmish with rocks.
	_pack_is_ranged_support = closer_combatants >= maxi(max_melee_vanguard, 1)


func _should_retreat_from_low_hp() -> bool:
	var hp_ratio := hp / maxf(max_hp, 1.0)
	return hp_ratio <= retreat_hp_ratio and _pack_ally_count == 0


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
			if _can_start_sneak_attack_on(spotted):
				_start_sneak_stalk(spotted)
			else:
				_enter_alert_attention(spotted, true)
			return

	if _patrol_pause_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
		if _search_look_timer <= 0.0:
			facing_dir = -facing_dir
			_search_look_timer = 0.65
		return

	var offset_from_home := global_position.x - home_anchor.x
	if absf(offset_from_home) > patrol_radius and signf(offset_from_home) == signf(_patrol_direction):
		_patrol_direction = -_patrol_direction
		_patrol_pause_timer = rng.randf_range(0.7, 1.5)
		_search_look_timer = 0.45
		return

	if is_on_floor():
		if not has_safe_floor_ahead(_patrol_direction, 18.0):
			_patrol_direction = -_patrol_direction
			_patrol_pause_timer = rng.randf_range(0.5, 1.1)
			velocity.x = 0.0
			return
		if _is_wall_ahead(_patrol_direction):
			if not _try_jump_obstacle(_patrol_direction, patrol_speed):
				_patrol_direction = -_patrol_direction
				_patrol_pause_timer = rng.randf_range(0.5, 1.0)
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
			_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)
		elif has_last_known_pos and _memory_timer > 0.0:
			_set_state(State.INVESTIGATE)
		else:
			_set_state(State.PATROL)


func _can_start_sneak_attack_on(target: Node2D) -> bool:
	if not sneak_attack_enabled or _sneak_cooldown > 0.0:
		return false
	if target == null or not is_instance_valid(target) or not is_valid_target(target):
		return false
	var dist := global_position.distance_to(target.global_position)
	var dy := absf(target.global_position.y - global_position.y)
	if dist > sneak_max_start_distance or dy > 78.0:
		return false
	# Sneak attack opens whenever the player's back is turned!
	return not _is_target_facing_me(target)


func _start_sneak_stalk(target: Node2D) -> void:
	focus_target = target
	last_known_target_pos = target.global_position
	has_last_known_pos = true
	_memory_timer = maxf(memory_seconds, 1.0)
	_state_timer = 3.2
	_show_alert_cue("...", 0.65)
	_set_state(State.SNEAK_STALK)


func _process_sneak_stalk(delta: float) -> void:
	if _decision_timer <= 0.0:
		_decision_timer = 0.09
		if not _update_target_awareness():
			_set_state(State.INVESTIGATE if has_last_known_pos else State.PATROL)
			return

	if focus_target == null or not is_instance_valid(focus_target):
		_set_state(State.PATROL)
		return

	var to_target := focus_target.global_position - global_position
	var abs_dx := absf(to_target.x)
	var dy := absf(to_target.y)
	var dir := signf(to_target.x) if abs_dx > 4.0 else facing_dir
	facing_dir = dir

	# Close enough for the close-range sneak ambush leap!
	if is_on_floor() and abs_dx <= sneak_trigger_range and dy <= 64.0:
		if _try_start_sneak_ambush(dir):
			return

	# If the player turns around and catches the goblin stalking before ambush range: busted!
	if _is_target_facing_me(focus_target) and abs_dx > sneak_trigger_range * 0.85 and abs_dx < 260.0:
		_sneak_cooldown = maxf(sneak_cooldown_seconds * 0.5, 1.8)
		_show_alert_cue("!?", 0.55)
		_alert_nearby_allies(focus_target)
		_set_state(State.SKIRMISH)
		return

	if _state_timer <= 0.0 or abs_dx > sneak_max_start_distance * 1.2:
		_set_state(State.SKIRMISH)
		return

	# Creep quietly closer while respecting ledges and small obstacles.
	_move_tactically_toward(focus_target.global_position.x - dir * (sneak_trigger_range * 0.65), focus_target.global_position.y, _get_effective_speed(sneak_stalk_speed), delta)


func _try_start_sneak_ambush(dir: float) -> bool:
	var leap_dir := signf(dir) if not is_zero_approx(dir) else facing_dir
	var desired := Vector2(leap_dir * sneak_leap_horizontal_speed, -sneak_leap_vertical_speed)
	var safe_leap := find_safe_jump_velocity(desired, gravity, false)
	if safe_leap == Vector2.ZERO:
		# Allow a shorter close pounce if full leap overshoots a ledge.
		safe_leap = find_safe_jump_velocity(Vector2(leap_dir * 220.0, -240.0), gravity, false)
	if safe_leap == Vector2.ZERO:
		return false

	_sneak_pending_velocity = safe_leap
	_sneak_has_leapt = false
	_swing_hit_ids.clear()
	facing_dir = signf(safe_leap.x) if not is_zero_approx(safe_leap.x) else leap_dir
	attack_sub_phase = AttackSubPhase.WINDUP
	_sub_phase_timer = maxf(sneak_warning_seconds, 0.22)
	_show_alert_cue("!!", _sub_phase_timer + 0.15)
	sneak_ambush_warning.emit(self, focus_target)
	_set_state(State.SNEAK_AMBUSH)
	return true


func _process_sneak_ambush(delta: float) -> void:
	match attack_sub_phase:
		AttackSubPhase.WINDUP:
			# Crisp little warning pause crouched low with bright blade glint before leaping!
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			if focus_target != null and is_instance_valid(focus_target):
				var dx := focus_target.global_position.x - global_position.x
				if absf(dx) > 4.0:
					facing_dir = signf(dx)
			if _sub_phase_timer <= 0.0:
				var aim_vx := facing_dir * absf(_sneak_pending_velocity.x)
				var verified := find_safe_jump_velocity(Vector2(aim_vx, _sneak_pending_velocity.y), gravity, false)
				if verified == Vector2.ZERO:
					_sneak_cooldown = sneak_cooldown_seconds * 0.45
					_set_state(State.SKIRMISH)
					return
				velocity = verified
				_sneak_has_leapt = true
				attack_sub_phase = AttackSubPhase.ACTIVE
				_sub_phase_timer = 0.58
				_set_melee_hitbox_active(true)

		AttackSubPhase.ACTIVE:
			_apply_melee_hitbox_damage(sneak_damage, sneak_knockout_damage)
			if _sneak_has_leapt and ((is_on_floor() and velocity.y >= 0.0) or _sub_phase_timer <= 0.0):
				_set_melee_hitbox_active(false)
				attack_sub_phase = AttackSubPhase.RECOVER
				_sub_phase_timer = sneak_recover_seconds
				velocity.x *= 0.25

		AttackSubPhase.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			if _sub_phase_timer <= 0.0:
				_sneak_cooldown = sneak_cooldown_seconds
				_post_attack_disengage_timer = 0.30
				if focus_target != null and is_instance_valid(focus_target):
					_alert_nearby_allies(focus_target)
				_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _process_investigate(delta: float) -> void:
	if _decision_timer <= 0.0:
		_decision_timer = 0.12
		if _update_target_awareness():
			_show_alert_cue("!", 0.6)
			_set_state(State.SKIRMISH)
			return

	if not has_last_known_pos or _memory_timer <= 0.0:
		has_last_known_pos = false
		_set_state(State.PATROL)
		return

	var dx := last_known_target_pos.x - global_position.x
	if absf(dx) <= 28.0:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
		if not _investigate_searching:
			_investigate_searching = true
			_state_timer = maxf(search_pause_seconds, 0.25)
			_search_look_timer = 0.45
			_show_alert_cue("?", _state_timer)
		if _search_look_timer <= 0.0:
			facing_dir = -facing_dir
			_search_look_timer = 0.55
		if _state_timer <= 0.0:
			_investigate_searching = false
			has_last_known_pos = false
			_set_state(State.PATROL)
		return

	var move_dir := signf(dx)
	facing_dir = move_dir
	if is_on_floor():
		if not has_safe_floor_ahead(move_dir, 16.0):
			# Reached a ledge blocking further search: pause and look across.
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
		if _is_wall_ahead(move_dir):
			if not _try_jump_obstacle(move_dir, investigate_speed):
				_investigate_searching = false
				has_last_known_pos = false
				_set_state(State.PATROL)
				return

	velocity.x = move_toward(velocity.x, move_dir * investigate_speed, ground_acceleration * delta)


func _process_skirmish(delta: float) -> void:
	# Instant defensive threat check every physics tick so reactions feel sharp!
	var threat := _detect_incoming_threat()
	if bool(threat["detected"]) and _try_defensive_reaction(threat):
		return

	if _decision_timer <= 0.0:
		_decision_timer = 0.11
		if not _update_target_awareness():
			if has_last_known_pos and _memory_timer > 0.0:
				_show_alert_cue("?", 0.85)
				_set_state(State.INVESTIGATE)
			else:
				_set_state(State.PATROL)
			return
		_evaluate_pack_tactics()
		if _should_retreat_from_low_hp():
			_show_alert_cue("!", 0.45)
			_set_state(State.RETREAT)
			return

	if focus_target == null or not is_instance_valid(focus_target):
		_set_state(State.INVESTIGATE if has_last_known_pos else State.PATROL)
		return

	var to_target := focus_target.global_position - global_position
	var abs_dx := absf(to_target.x)
	var dy := to_target.y
	var dir_to_target := signf(to_target.x) if abs_dx > 4.0 else facing_dir
	facing_dir = dir_to_target

	# Check opportunistic attacks before walking.
	if is_on_floor():
		if _try_select_combat_action(to_target, abs_dx, dy, dir_to_target):
			return

	# Tactical spacing & flank positioning.
	var desired_x := focus_target.global_position.x
	if _post_attack_disengage_timer > 0.0:
		# Hit-and-run step back after landing a slash.
		desired_x = focus_target.global_position.x - dir_to_target * preferred_max_distance
	elif _pack_is_ranged_support:
		# Ranged packmate holds comfortable rock-throwing distance.
		desired_x = focus_target.global_position.x + _pack_flank_side * 240.0
	else:
		# Vanguard moves toward its assigned flank side around the player.
		var my_side := -1.0 if global_position.x < focus_target.global_position.x else 1.0
		if _pack_ally_count > 0 and my_side != _pack_flank_side and abs_dx < 115.0 and absf(dy) < 52.0:
			# Agile vault leap OVER the player to take the opposite flank!
			if _try_flank_vault_over_target(dir_to_target):
				return
		var target_standoff := melee_range * 0.82 if _melee_cooldown <= 0.15 else preferred_min_distance
		desired_x = focus_target.global_position.x + _pack_flank_side * target_standoff

	_move_tactically_toward(desired_x, focus_target.global_position.y, _get_effective_speed(skirmish_speed), delta)


func _try_defensive_reaction(threat: Dictionary) -> bool:
	if not is_on_floor():
		return false
	var threat_dir: float = float(threat["direction"])
	var is_ranged: bool = bool(threat["is_ranged"])
	facing_dir = signf(threat_dir) if not is_zero_approx(threat_dir) else facing_dir

	# Against ranged spells/projectiles, favor raising the buckler first.
	if is_ranged:
		if _guard_cooldown <= 0.0:
			_start_guard()
			return true
		if _evade_cooldown <= 0.0 and _try_start_evade(-facing_dir):
			return true
		return false

	# Against close melee swings: agile backstep if room behind, else buckler guard!
	if _evade_cooldown <= 0.0 and _try_start_evade(-facing_dir):
		return true
	if _guard_cooldown <= 0.0:
		_start_guard()
		return true
	return false


func _try_select_combat_action(to_target: Vector2, abs_dx: float, dy: float, dir_to_target: float) -> bool:
	# 0. Opportunistic Sneak Ambush from behind during flanking / distracted combat!
	var target_back_turned := not _is_target_facing_me(focus_target)
	if (
		sneak_attack_enabled
		and _sneak_cooldown <= 0.0
		and target_back_turned
		and abs_dx <= sneak_trigger_range
		and absf(dy) <= 64.0
		and rng.randf() < sneak_midfight_chance
	):
		if _try_start_sneak_ambush(dir_to_target):
			return true

	# 1. Whiff-punish counter lunge right after evading/blocking!
	if _whiff_punish_window > 0.0 and abs_dx <= 195.0 and absf(dy) <= 72.0:
		if abs_dx <= melee_range and _melee_cooldown <= 0.0:
			_start_melee_slash(0)
			_whiff_punish_window = 0.0
			return true
		if _lunge_cooldown <= 0.0 and _try_start_lunge(dir_to_target):
			_whiff_punish_window = 0.0
			return true

	# 2. Close melee dagger slash.
	if abs_dx <= melee_range and absf(dy) <= 54.0 and _melee_cooldown <= 0.0:
		_start_melee_slash(0)
		return true

	# 3. Mid-range ambush lunge (vanguard or opening when target's back is turned).
	if (not _pack_is_ranged_support or target_back_turned) and _lunge_cooldown <= 0.0:
		if abs_dx >= 82.0 and abs_dx <= 195.0 and absf(dy) <= 76.0:
			if _try_start_lunge(dir_to_target):
				return true

	# 4. Predictive ballistic rock throw (at range, vertical elevation gap, or ranged pack role).
	var elevation_advantage := absf(dy) >= 56.0 and abs_dx <= rock_max_range
	var in_rock_band := abs_dx >= rock_min_range and abs_dx <= rock_max_range
	if _rock_cooldown <= 0.0 and (in_rock_band or elevation_advantage or (_pack_is_ranged_support and abs_dx >= 115.0)):
		if _has_line_of_sight_to(focus_target):
			_start_rock_throw()
			return true

	return false


func _start_melee_slash(step: int) -> void:
	_combo_step = step
	_swing_hit_ids.clear()
	attack_sub_phase = AttackSubPhase.WINDUP
	_sub_phase_timer = melee_windup_seconds * (0.72 if step > 0 else 1.0)
	_set_state(State.MELEE_SLASH)


func _process_melee_slash(delta: float) -> void:
	match attack_sub_phase:
		AttackSubPhase.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			if focus_target != null and is_instance_valid(focus_target):
				var dx := focus_target.global_position.x - global_position.x
				if absf(dx) > 6.0:
					facing_dir = signf(dx)
			if _sub_phase_timer <= 0.0:
				attack_sub_phase = AttackSubPhase.ACTIVE
				_sub_phase_timer = melee_active_seconds
				if has_safe_floor_ahead(facing_dir, 14.0):
					velocity.x = facing_dir * 165.0
				_set_melee_hitbox_active(true)

		AttackSubPhase.ACTIVE:
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * 0.7 * delta)
			_apply_melee_hitbox_damage(melee_damage, melee_knockout_damage)
			if _sub_phase_timer <= 0.0:
				_set_melee_hitbox_active(false)
				attack_sub_phase = AttackSubPhase.RECOVER
				_sub_phase_timer = melee_recover_seconds

		AttackSubPhase.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			if _sub_phase_timer <= 0.0:
				# Optional quick 2nd slash if target stayed right in front and goblin is healthy!
				var can_chain := (
					_combo_step == 0
					and focus_target != null
					and is_instance_valid(focus_target)
					and absf(focus_target.global_position.x - global_position.x) <= melee_range * 1.05
					and absf(focus_target.global_position.y - global_position.y) <= 52.0
					and hp / maxf(max_hp, 1.0) > 0.45
					and rng.randf() < combo_followup_chance
				)
				if can_chain:
					_start_melee_slash(1)
					return
				_melee_cooldown = melee_cooldown_seconds
				_post_attack_disengage_timer = rng.randf_range(0.32, 0.52)
				_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _try_start_lunge(dir: float) -> bool:
	var desired := Vector2(dir * lunge_horizontal_speed, -lunge_vertical_speed)
	var safe_jump := find_safe_jump_velocity(desired, gravity, false)
	if safe_jump == Vector2.ZERO:
		return false
	_pending_lunge_velocity = safe_jump
	_lunge_has_launched = false
	_swing_hit_ids.clear()
	facing_dir = signf(safe_jump.x) if not is_zero_approx(safe_jump.x) else dir
	attack_sub_phase = AttackSubPhase.WINDUP
	_sub_phase_timer = lunge_windup_seconds
	_set_state(State.LUNGE_SLASH)
	return true


func _process_lunge_slash(delta: float) -> void:
	match attack_sub_phase:
		AttackSubPhase.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			if focus_target != null and is_instance_valid(focus_target):
				var dx := focus_target.global_position.x - global_position.x
				if absf(dx) > 6.0:
					facing_dir = signf(dx)
			if _sub_phase_timer <= 0.0:
				var verified := find_safe_jump_velocity(
					Vector2(facing_dir * absf(_pending_lunge_velocity.x), _pending_lunge_velocity.y),
					gravity,
					false
				)
				if verified == Vector2.ZERO:
					_lunge_cooldown = lunge_cooldown_seconds * 0.4
					_set_state(State.SKIRMISH)
					return
				velocity = verified
				_lunge_has_launched = true
				attack_sub_phase = AttackSubPhase.ACTIVE
				_sub_phase_timer = 0.65
				_set_melee_hitbox_active(true)

		AttackSubPhase.ACTIVE:
			_apply_melee_hitbox_damage(lunge_damage, lunge_knockout_damage)
			if _lunge_has_launched and ((is_on_floor() and velocity.y >= 0.0) or _sub_phase_timer <= 0.0):
				_set_melee_hitbox_active(false)
				attack_sub_phase = AttackSubPhase.RECOVER
				_sub_phase_timer = lunge_recover_seconds
				velocity.x *= 0.35

		AttackSubPhase.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			if _sub_phase_timer <= 0.0:
				_lunge_cooldown = lunge_cooldown_seconds
				_post_attack_disengage_timer = 0.35
				_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _start_rock_throw() -> void:
	_rock_released = false
	attack_sub_phase = AttackSubPhase.WINDUP
	_sub_phase_timer = rock_windup_seconds
	_set_state(State.ROCK_THROW)


func _process_rock_throw(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	match attack_sub_phase:
		AttackSubPhase.WINDUP:
			if focus_target != null and is_instance_valid(focus_target):
				var dx := focus_target.global_position.x - global_position.x
				if absf(dx) > 4.0:
					facing_dir = signf(dx)
			if _sub_phase_timer <= 0.0:
				if not _rock_released:
					_release_rock_projectile()
					_rock_released = true
				attack_sub_phase = AttackSubPhase.RECOVER
				_sub_phase_timer = rock_recover_seconds

		AttackSubPhase.RECOVER, AttackSubPhase.ACTIVE:
			if _sub_phase_timer <= 0.0:
				_rock_cooldown = rock_cooldown_seconds
				_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _release_rock_projectile() -> GoblinRockProjectile:
	if rock_projectile_scene == null or not is_inside_tree():
		return null
	var rock := rock_projectile_scene.instantiate() as GoblinRockProjectile
	if rock == null:
		return null
	var spawn_parent := get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
	if spawn_parent == null:
		rock.queue_free()
		return null
	var start_pos := _get_throw_origin_world()
	rock.damage = rock_damage
	rock.knockout_damage = rock_knockout_damage
	spawn_parent.add_child(rock)
	rock.global_position = start_pos
	var launch_vel := _compute_rock_throw_velocity(start_pos, focus_target, rock.gravity_acceleration)
	rock.launch(launch_vel, self)
	return rock


func _compute_rock_throw_velocity(start_pos: Vector2, target: Node2D, proj_gravity: float) -> Vector2:
	var target_pos := start_pos + Vector2(facing_dir * 220.0, -16.0)
	var target_vel := Vector2.ZERO
	if target != null and is_instance_valid(target):
		target_pos = _get_target_aim_point(target)
		if target is CharacterBody2D:
			target_vel = (target as CharacterBody2D).velocity

	var dist := start_pos.distance_to(target_pos)
	var flight_time := clampf(dist / 360.0, 0.28, 0.85)
	var predicted_pos := target_pos + target_vel * (flight_time * clampf(throw_lead_accuracy, 0.0, 1.0))
	var vx := clampf((predicted_pos.x - start_pos.x) / flight_time, -540.0, 540.0)
	var vy := (predicted_pos.y - start_pos.y - 0.5 * proj_gravity * flight_time * flight_time) / flight_time
	vy = clampf(vy, -620.0, 240.0)
	return Vector2(vx, vy)


func _get_throw_origin_world() -> Vector2:
	if throw_origin != null:
		return global_position + Vector2(absf(throw_origin.position.x) * facing_dir, throw_origin.position.y)
	return global_position + Vector2(12.0 * facing_dir, -32.0)


func _try_start_evade(away_dir: float) -> bool:
	var dir := signf(away_dir)
	if is_zero_approx(dir):
		dir = -facing_dir
	var hop := Vector2(dir * evade_horizontal_speed, -evade_vertical_speed)
	var safe_hop := find_safe_jump_velocity(hop, gravity, false)
	if safe_hop == Vector2.ZERO:
		return false
	velocity = safe_hop
	_evade_cooldown = evade_cooldown_seconds
	_state_timer = evade_duration_seconds
	_whiff_punish_window = 0.65
	_show_alert_cue("DODGE", 0.35)
	_set_state(State.EVADE)
	return true


func _process_evade(delta: float) -> void:
	if is_on_floor() and velocity.y >= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * 0.8 * delta)
	if _state_timer <= 0.0:
		_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _start_guard() -> void:
	_guard_poise = maxf(_guard_poise, guard_max_poise * 0.65)
	_state_timer = guard_duration_seconds
	_guard_cooldown = guard_cooldown_seconds
	velocity.x *= 0.25
	_show_alert_cue("GUARD", guard_duration_seconds)
	_set_state(State.GUARD)


func _process_guard(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
	# Slow tracking: keeps facing front threats, but player rolling/dashing behind
	# still beats the guard turn speed and lands a clean flank backstab!
	if focus_target != null and is_instance_valid(focus_target):
		var dx := focus_target.global_position.x - global_position.x
		if absf(dx) > 42.0 and _state_timer > guard_duration_seconds * 0.7:
			facing_dir = signf(dx)
	if _state_timer <= 0.0:
		_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _trigger_guard_break(attacker: Node, source_pos: Vector2) -> void:
	_guard_poise = 0.0
	_state_timer = staggered_seconds
	_show_alert_cue("BREAK!", staggered_seconds)
	var away := signf(global_position.x - source_pos.x)
	if is_zero_approx(away):
		away = -facing_dir
	velocity = Vector2(away * 145.0, -110.0)
	guard_broken.emit(attacker)
	_set_state(State.STAGGERED)


func _process_retreat(delta: float) -> void:
	var threat := _detect_incoming_threat()
	if bool(threat["detected"]) and _try_defensive_reaction(threat):
		return

	if _decision_timer <= 0.0:
		_decision_timer = 0.14
		if not _update_target_awareness():
			_set_state(State.INVESTIGATE if has_last_known_pos else State.PATROL)
			return
		_evaluate_pack_tactics()
		# Pack allies arrived -> rally courage back into full skirmish!
		if not _should_retreat_from_low_hp():
			_show_alert_cue("RALLY!", 0.5)
			_set_state(State.SKIRMISH)
			return

	if focus_target == null or not is_instance_valid(focus_target):
		_set_state(State.PATROL)
		return

	var to_target := focus_target.global_position - global_position
	var abs_dx := absf(to_target.x)
	var dir_to_target := signf(to_target.x) if abs_dx > 4.0 else facing_dir
	var away_dir := -dir_to_target
	facing_dir = dir_to_target

	# Kite with rocks when safely out of melee reach!
	if is_on_floor() and _rock_cooldown <= 0.0 and abs_dx >= 135.0 and abs_dx <= rock_max_range:
		if _has_line_of_sight_to(focus_target):
			_start_rock_throw()
			return

	# Check if cornered against a wall or lethal ledge while player closes in!
	var can_back_up := has_safe_floor_ahead(away_dir, 18.0) and not _is_wall_ahead(away_dir)
	if not can_back_up and abs_dx <= 105.0 and is_on_floor():
		# Cornered! Desperate vault over the player or quick slash!
		if _try_flank_vault_over_target(dir_to_target):
			return
		if _melee_cooldown <= 0.0:
			_start_melee_slash(0)
			return

	if abs_dx < 260.0 and can_back_up:
		velocity.x = move_toward(velocity.x, away_dir * _get_effective_speed(retreat_speed), ground_acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)


func _process_staggered(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * 0.65 * delta)
	if _state_timer <= 0.0:
		_guard_poise = guard_max_poise
		_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)


func _process_hurt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * 0.75 * delta)
	if _state_timer <= 0.0:
		if focus_target != null and is_instance_valid(focus_target):
			_set_state(State.RETREAT if _should_retreat_from_low_hp() else State.SKIRMISH)
		elif has_last_known_pos and _memory_timer > 0.0:
			_set_state(State.INVESTIGATE)
		else:
			_set_state(State.PATROL)


# =============================================================================
# TERRAIN INTELLIGENCE (OBSTACLE VAULT, PLATFORM CLIMB, SAFE GAP JUMP)
# =============================================================================

func _move_tactically_toward(target_x: float, target_y: float, max_speed: float, delta: float) -> void:
	var dx := target_x - global_position.x
	if absf(dx) <= 10.0:
		velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
		if is_on_floor() and target_y < global_position.y - 46.0:
			_try_platform_climb(facing_dir, target_y)
		return

	var move_dir := signf(dx)
	if is_on_floor():
		# 1. Climb up onto elevated platform when target is above.
		if target_y < global_position.y - 46.0 and absf(dx) <= 170.0:
			if _try_platform_climb(move_dir, target_y):
				return

		# 2. Vault low wall/step obstacle in our path.
		if _is_wall_ahead(move_dir):
			if _try_jump_obstacle(move_dir, max_speed):
				return
			velocity.x = move_toward(velocity.x, 0.0, ground_acceleration * delta)
			return

		# 3. Handle ledges: leap across small SAFE gaps, never walk off lethal cliffs!
		if not has_safe_floor_ahead(move_dir, 16.0):
			if _try_gap_jump(move_dir):
				return
			velocity.x = 0.0
			return

		velocity.x = move_toward(velocity.x, move_dir * max_speed, ground_acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, move_dir * max_speed, air_acceleration * delta)


func _is_wall_ahead(dir: float) -> bool:
	if is_zero_approx(dir) or not is_inside_tree():
		return false
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return false
	var d := signf(dir)
	var foot_probe := PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0.0, -14.0),
		global_position + Vector2(d * 26.0, -14.0),
		ledge_terrain_mask
	)
	foot_probe.collide_with_areas = false
	foot_probe.collide_with_bodies = true
	foot_probe.exclude = [get_rid()]
	var hit := world_2d.direct_space_state.intersect_ray(foot_probe)
	if hit.is_empty():
		return false
	return not _is_one_way_collider(hit.get("collider") as Node)


func _try_jump_obstacle(dir: float, speed_x: float) -> bool:
	if _jump_cooldown > 0.0 or not is_on_floor() or not is_inside_tree():
		return false
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return false
	var d := signf(dir)
	# Only vault if head-clearance above the obstacle is open (not a tall solid wall).
	var head_probe := PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0.0, -56.0),
		global_position + Vector2(d * 34.0, -56.0),
		ledge_terrain_mask
	)
	head_probe.collide_with_areas = false
	head_probe.collide_with_bodies = true
	head_probe.exclude = [get_rid()]
	if not world_2d.direct_space_state.intersect_ray(head_probe).is_empty():
		return false

	var hop := Vector2(d * maxf(speed_x, 140.0), -obstacle_jump_speed)
	var safe := find_safe_jump_velocity(hop, gravity, false)
	if safe == Vector2.ZERO:
		return false
	velocity = safe
	_jump_cooldown = 0.45
	return true


func _try_platform_climb(dir: float, target_y: float) -> bool:
	if _jump_cooldown > 0.0 or not is_on_floor():
		return false
	var height_needed := global_position.y - target_y
	if height_needed < 42.0 or height_needed > 175.0:
		return false
	var jump_vy := -clampf(sqrt(2.0 * gravity * (height_needed + 34.0)), 360.0, platform_jump_speed)
	var jump_vel := Vector2(signf(dir) * 165.0, jump_vy)
	if is_jump_landing_safe(jump_vel, gravity):
		velocity = jump_vel
		_jump_cooldown = 0.55
		return true
	return false


func _try_gap_jump(dir: float) -> bool:
	if _jump_cooldown > 0.0 or not is_on_floor():
		return false
	var hop := Vector2(signf(dir) * gap_jump_horizontal_speed, -gap_jump_vertical_speed)
	var safe := find_safe_jump_velocity(hop, gravity, false)
	if safe == Vector2.ZERO or absf(safe.x) < 60.0:
		return false
	velocity = safe
	_jump_cooldown = 0.55
	return true


func _try_flank_vault_over_target(dir_toward_target: float) -> bool:
	if _jump_cooldown > 0.0 or not is_on_floor():
		return false
	var vault := Vector2(signf(dir_toward_target) * 265.0, -415.0)
	if not is_jump_landing_safe(vault, gravity):
		return false
	velocity = vault
	_jump_cooldown = 1.1
	_show_alert_cue("FLANK", 0.35)
	return true


# =============================================================================
# MELEE HITBOX & DAMAGE CALLBACKS
# =============================================================================

func _set_melee_hitbox_active(enabled: bool) -> void:
	if melee_hitbox == null:
		return
	melee_hitbox.position.x = absf(melee_hitbox.position.x) * facing_dir
	melee_hitbox.monitoring = enabled


func _apply_melee_hitbox_damage(dmg: float, ko_dmg: float) -> void:
	if melee_hitbox == null or not melee_hitbox.monitoring:
		return
	melee_hitbox.position.x = absf(melee_hitbox.position.x) * facing_dir
	for body in melee_hitbox.get_overlapping_bodies():
		_try_melee_hit(body, dmg, ko_dmg)
	for area in melee_hitbox.get_overlapping_areas():
		_try_melee_hit(area, dmg, ko_dmg)
	# Direct space sweep ensures frame-1 melee hits register reliably before Area2D signal latency.
	if is_inside_tree():
		var world_2d := get_world_2d()
		var shape_node := melee_hitbox.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if world_2d != null and world_2d.direct_space_state != null and shape_node != null and shape_node.shape != null:
			var params := PhysicsShapeQueryParameters2D.new()
			params.shape = shape_node.shape
			params.transform = shape_node.global_transform
			params.collision_mask = melee_hitbox.collision_mask
			params.collide_with_bodies = true
			params.collide_with_areas = true
			params.exclude = [get_rid()]
			for hit in world_2d.direct_space_state.intersect_shape(params, 12):
				_try_melee_hit(hit.get("collider") as Node, dmg, ko_dmg)


func _try_melee_hit(hit_node: Node, dmg: float, ko_dmg: float) -> void:
	var target := _resolve_touch_damage_target(hit_node)
	if not is_valid_target(target):
		return
	var target_id := target.get_instance_id()
	if _swing_hit_ids.has(target_id):
		return
	_swing_hit_ids[target_id] = true
	target.call("take_damage", dmg, global_position, self, ko_dmg)
	focus_target = target
	last_known_target_pos = target.global_position
	has_last_known_pos = true
	_memory_timer = maxf(memory_seconds, 1.0)


func _on_damaged(
	_damage_taken: float,
	damage_source_position: Vector2,
	damage_source: Node,
	knockout_damage: float
) -> void:
	_set_melee_hitbox_active(false)
	_hurt_flash_timer = 0.16
	_register_attacker_awareness(damage_source, damage_source_position)
	apply_knockback_from(damage_source_position)
	if state == State.STAGGERED:
		return
	if knockout_damage >= 26.0:
		_state_timer = staggered_seconds * 0.75
		_show_alert_cue("STUN!", _state_timer)
		_set_state(State.STAGGERED)
		return
	_state_timer = maxf(hurt_stagger_seconds, 0.08)
	_set_state(State.HURT)


func _on_died() -> void:
	_set_melee_hitbox_active(false)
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
	death_tween.tween_property(
		self,
		"modulate",
		Color(modulate.r, modulate.g, modulate.b, 0.0),
		maxf(death_fade_seconds, 0.05)
	)
	if body_visual != null:
		death_tween.parallel().tween_property(
			body_visual,
			"scale",
			Vector2(1.25, 0.28),
			maxf(death_fade_seconds, 0.05)
		)
	death_tween.tween_callback(Callable(self, "queue_free"))


func _set_state(new_state: State, force: bool = false) -> void:
	if not force and state == new_state:
		return
	var previous := state
	if previous in [State.MELEE_SLASH, State.LUNGE_SLASH, State.SNEAK_AMBUSH]:
		_set_melee_hitbox_active(false)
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
		State.SNEAK_STALK: return "sneak"
		State.SNEAK_AMBUSH: return "AMBUSH!"
		State.SKIRMISH: return "ranged" if _pack_is_ranged_support else "skirmish"
		State.MELEE_SLASH: return "slash"
		State.LUNGE_SLASH: return "lunge"
		State.ROCK_THROW: return "throw"
		State.EVADE: return "evade"
		State.GUARD: return "guard"
		State.RETREAT: return "retreat"
		State.STAGGERED: return "BREAK!"
		State.HURT: return "hurt"
		State.DEAD: return "dead"
		_: return "goblin"


func _update_placeholder_visuals(delta: float) -> void:
	_update_debug_labels()
	if visual_rig == null:
		return

	var sign_face := -1.0 if facing_dir < 0.0 else 1.0
	visual_rig.scale.x = sign_face

	# Subtle lively motion bob & crouch/lean poses so every AI state is readable at a glance.
	var speed_ratio := clampf(absf(velocity.x) / maxf(skirmish_speed, 1.0), 0.0, 1.2)
	if is_on_floor() and speed_ratio > 0.08:
		_run_bob_phase += delta * (10.0 + 6.0 * speed_ratio)
	else:
		_run_bob_phase = move_toward(_run_bob_phase, 0.0, delta * 8.0)

	var target_scale_y := 1.0
	var target_tilt := clampf(velocity.x / 900.0, -0.18, 0.18) * sign_face
	var body_color := COLOR_BODY_IDLE

	match state:
		State.PATROL, State.INVESTIGATE:
			body_color = COLOR_BODY_IDLE
		State.ALERT:
			body_color = COLOR_BODY_ALERT.lightened(0.12)
			target_scale_y = 1.08
		State.SNEAK_STALK:
			body_color = Color(0.24, 0.42, 0.22, 1.0)
			target_scale_y = 0.78
			target_tilt = 0.16
		State.SNEAK_AMBUSH:
			body_color = Color(0.98, 0.34, 0.22, 1.0) if attack_sub_phase == AttackSubPhase.WINDUP else Color(1.0, 0.24, 0.18, 1.0)
			target_scale_y = 0.68 if attack_sub_phase == AttackSubPhase.WINDUP else 1.18
			target_tilt = 0.24 if attack_sub_phase == AttackSubPhase.WINDUP else 0.12
		State.SKIRMISH:
			body_color = COLOR_BODY_ALERT
		State.MELEE_SLASH:
			body_color = COLOR_BODY_WINDUP if attack_sub_phase == AttackSubPhase.WINDUP else COLOR_BODY_ALERT
			target_scale_y = 0.88 if attack_sub_phase == AttackSubPhase.WINDUP else 1.06
		State.LUNGE_SLASH:
			body_color = COLOR_BODY_WINDUP if attack_sub_phase == AttackSubPhase.WINDUP else Color(0.92, 0.42, 0.24, 1.0)
			target_scale_y = 0.78 if attack_sub_phase == AttackSubPhase.WINDUP else 1.12
		State.ROCK_THROW:
			body_color = COLOR_BODY_WINDUP if attack_sub_phase == AttackSubPhase.WINDUP else COLOR_BODY_ALERT
		State.EVADE:
			body_color = Color(0.45, 0.78, 0.56, 1.0)
			target_tilt = -0.22
		State.GUARD:
			body_color = Color(0.36, 0.56, 0.46, 1.0)
			target_scale_y = 0.90
		State.RETREAT:
			body_color = COLOR_BODY_RETREAT
		State.STAGGERED:
			body_color = COLOR_BODY_STAGGER
			target_scale_y = 0.84
			target_tilt = -0.26 + sin(Time.get_ticks_msec() * 0.03) * 0.08
		State.HURT:
			body_color = COLOR_BODY_HURT
			target_tilt = -0.24
		State.DEAD:
			body_color = COLOR_BODY_DEAD
			target_scale_y = 0.45

	if _frenzy_buff_timer > 0.0 and state != State.DEAD:
		body_color = body_color.lerp(Color(0.62, 0.98, 0.48, 1.0), 0.32)
	if _hurt_flash_timer > 0.0:
		body_color = COLOR_BODY_HURT

	var bob_y := -absf(sin(_run_bob_phase)) * 3.0 if is_on_floor() else 0.0
	visual_rig.position.y = lerpf(visual_rig.position.y, bob_y, clampf(delta * 18.0, 0.0, 1.0)) if delta > 0.0 else bob_y
	visual_rig.scale.y = lerpf(visual_rig.scale.y, target_scale_y, clampf(delta * 16.0, 0.0, 1.0)) if delta > 0.0 else target_scale_y
	visual_rig.rotation = lerpf(visual_rig.rotation, target_tilt, clampf(delta * 14.0, 0.0, 1.0)) if delta > 0.0 else target_tilt

	if torso_polygon != null:
		torso_polygon.color = body_color
	if head_polygon != null:
		head_polygon.color = body_color.lightened(0.10)

	# Weapon pose & slash / sneak-warning telegraph
	if weapon_pivot != null:
		var target_w_rot := 0.15
		if state in [State.MELEE_SLASH, State.LUNGE_SLASH, State.SNEAK_AMBUSH]:
			if attack_sub_phase == AttackSubPhase.WINDUP:
				target_w_rot = -1.75 if state == State.SNEAK_AMBUSH else -1.45
			elif attack_sub_phase == AttackSubPhase.ACTIVE:
				target_w_rot = 1.12
			else:
				target_w_rot = 0.45
		elif state == State.SNEAK_STALK:
			target_w_rot = -0.55
		elif state == State.GUARD:
			target_w_rot = -0.75
		elif state == State.STAGGERED:
			target_w_rot = 1.35
		weapon_pivot.rotation = lerpf(weapon_pivot.rotation, target_w_rot, clampf(delta * 24.0, 0.0, 1.0)) if delta > 0.0 else target_w_rot

	if slash_arc != null:
		slash_arc.visible = state in [State.MELEE_SLASH, State.LUNGE_SLASH, State.SNEAK_AMBUSH] and attack_sub_phase == AttackSubPhase.ACTIVE

	if warning_glint != null:
		var show_glint := state == State.SNEAK_AMBUSH and attack_sub_phase == AttackSubPhase.WINDUP
		warning_glint.visible = show_glint
		if show_glint:
			var pulse := 0.85 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.032))
			warning_glint.scale = Vector2(pulse, pulse)

	# Scrap buckler shield pose
	if shield_visual != null:
		var shield_raised := state == State.GUARD
		shield_visual.position = Vector2(14.0, -21.0) if shield_raised else Vector2(-9.0, -17.0)
		shield_visual.scale = Vector2(1.25, 1.25) if shield_raised else Vector2(0.85, 0.85)
		shield_visual.visible = state != State.STAGGERED and state != State.DEAD
	if shield_fill != null:
		shield_fill.color = COLOR_SHIELD_BLOCK if (_guard_flash_timer > 0.0 or state == State.GUARD) else COLOR_SHIELD_IDLE

	# Raised rock overhead during throw windup
	if rock_visual != null:
		rock_visual.visible = state == State.ROCK_THROW and attack_sub_phase == AttackSubPhase.WINDUP

	if shadow_polygon != null:
		shadow_polygon.scale = Vector2(1.0, 1.0) if is_on_floor() else Vector2(0.65, 0.65)
		shadow_polygon.color.a = 0.24 if is_on_floor() else 0.12
