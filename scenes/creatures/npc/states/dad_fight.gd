class_name NpcStateDadFight
extends NpcStateFight

## Dad's melee mid-range fight brain, replacing the default run-and-throw-stone
## attack for his scene. He stalks at arm's length, then alternates between
## two committed patterns:
##
##   jump combo : hop toward the target -> three fast swings -> hop back
##   dash strike: dash forward -> one heavy swing -> dash back
##
## Both patterns end behind spacing distance, so the fight breathes. Every
## attack has a visible telegraph placeholder (range wedge, blade path, landing
## marker, dash ghosts) grouped under DadCombatVisual. That subtree is kept
## independent from the sprite transform so authored Dad animations can replace
## each placeholder without affecting collision, size, or movement. Requested
## animation slots are jump, swing_1..3, heavy_swing, and dash.

enum CombatPhase {
	STALK,
	JUMP_WINDUP,
	JUMP_IN,
	SWING,
	JUMP_BACK,
	DASH_WINDUP,
	DASH_IN,
	HEAVY_SWING,
	DASH_BACK,
}

enum SwingStep {
	WINDUP,
	ACTIVE,
	RECOVER,
}

enum HeavyStep {
	WINDUP,
	ACTIVE,
}

@export_group("Spacing")
@export_range(40.0, 600.0, 1.0, "suffix:px") var stalk_min_distance: float = 175.0
@export_range(40.0, 800.0, 1.0, "suffix:px") var stalk_max_distance: float = 265.0
@export_range(0.2, 6.0, 0.1, "suffix:s") var pattern_cooldown_seconds: float = 1.3
@export_range(80.0, 400.0, 5.0, "suffix:px") var jump_pattern_min_distance: float = 185.0
@export_range(80.0, 600.0, 5.0, "suffix:px") var jump_pattern_max_distance: float = 340.0

@export_group("Jump Combo")
@export var jump_in_horizontal_speed: float = 300.0
@export var jump_vertical_speed: float = 400.0
@export_range(0.05, 1.0, 0.01, "suffix:s") var jump_windup_seconds: float = 0.14
@export var jump_back_horizontal_speed: float = 300.0
@export var jump_back_vertical_speed: float = 340.0

@export_group("Swings")
@export var swing_damage: float = 1.5
@export var swing_knockout_damage: float = 12.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var swing_range: float = 92.0
@export_range(10.0, 180.0, 5.0, "suffix:deg") var swing_half_angle_degrees: float = 70.0
@export_range(0.05, 1.0, 0.01, "suffix:s") var swing_windup_seconds: float = 0.12
@export_range(0.05, 1.0, 0.01, "suffix:s") var swing_active_seconds: float = 0.13
@export_range(0.0, 1.0, 0.01, "suffix:s") var swing_recover_seconds: float = 0.06
@export_range(1, 5, 1) var swing_count: int = 3

@export_group("Dash Strike")
@export var dash_speed: float = 620.0
@export_range(0.05, 1.0, 0.05, "suffix:s") var dash_windup_seconds: float = 0.22
@export_range(0.05, 1.0, 0.05, "suffix:s") var dash_in_seconds: float = 0.22
@export_range(0.05, 1.0, 0.05, "suffix:s") var dash_back_seconds: float = 0.26
@export var heavy_swing_damage: float = 2.5
@export var heavy_swing_knockout_damage: float = 20.0
@export_range(24.0, 300.0, 1.0, "suffix:px") var heavy_swing_range: float = 105.0
@export_range(0.05, 1.0, 0.01, "suffix:s") var heavy_swing_windup_seconds: float = 0.26
@export_range(0.05, 1.0, 0.01, "suffix:s") var heavy_swing_active_seconds: float = 0.16

@export_group("Visuals")
@export var swing_arc_color: Color = Color(0.95, 0.8, 0.45, 1.0)
@export var heavy_arc_color: Color = Color(0.95, 0.55, 0.3, 1.0)
@export var landing_marker_color: Color = Color(0.95, 0.8, 0.45, 0.55)
@export var ghost_color: Color = Color(0.75, 0.82, 1.0, 0.4)
@export var swing_arc_y_offset: float = -62.0

var combat_phase: CombatPhase = CombatPhase.STALK
var phase_timer: float = 0.0
var swing_index: int = 0
var swing_step: SwingStep = SwingStep.WINDUP
var heavy_step: HeavyStep = HeavyStep.WINDUP
var pattern_cooldown_timer: float = 0.0
var pattern_jump_next: bool = true
var combo_direction: float = 1.0
var jump_landing_x: float = 0.0
var dash_trail_timer: float = 0.0
var _combat_visuals: Node2D
var _swing_zone: Polygon2D
var _swing_reach: Line2D
var _slash_swing_glow: Line2D
var _slash_swing: Line2D
var _heavy_zone: Polygon2D
var _heavy_reach: Line2D
var _slash_heavy_glow: Line2D
var _slash_heavy: Line2D
var _landing_marker: Line2D
var _animation_controller: Node
const _PUNCH_IMPACT_SCRIPT := preload("res://player/scripts/punch_impact.gd")


func enter() -> void:
	super.enter()
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	_ensure_combat_visuals()
	combat_phase = CombatPhase.STALK
	pattern_cooldown_timer = 0.7
	_hide_arcs()
	_landing_marker.visible = false


func exit() -> void:
	combat_phase = CombatPhase.STALK
	_hide_arcs()
	_landing_marker.visible = false
	_set_backward_locomotion_playback(false)
	super.exit()


func _update_chase() -> void:
	# STALK keeps the mid-range band; every other phase drives the body itself.
	if combat_phase != CombatPhase.STALK:
		chase_destination_active = false
		return

	if npc == null or fight_target == null:
		return

	var x_distance := fight_target.global_position.x - npc.global_position.x
	var distance := absf(x_distance)
	face_x_direction(signf(x_distance))

	if distance < stalk_min_distance:
		# Retreat by walking toward a point behind Dad: the machine keeps the
		# walk locomotion alive, and the playback fixup below plays it
		# backward while Dad stays facing the threat.
		var retreat_direction := signf(npc.global_position.x - fight_target.global_position.x)
		var retreat_x := npc.global_position.x + retreat_direction * 50.0
		move_toward_position(Vector2(retreat_x, npc.global_position.y), machine.get_effective_walk_speed(), 4.0)
		return
	if distance > stalk_max_distance:
		var desired_x := fight_target.global_position.x - signf(x_distance) * (stalk_max_distance - 25.0)
		move_toward_position(Vector2(desired_x, npc.global_position.y), machine.get_effective_run_speed(), 14.0)
		return

	stop_horizontal()


func _update_attack(delta: float) -> void:
	_tick_combat_phase(delta)
	_update_combat_facing_and_playback()


func _update_combat_facing_and_playback() -> void:
	# Dad faces the threat independently of his movement. During stalking retreats
	# the walk cycle reverses, so he backs away instead of turning his back.
	if npc == null or fight_target == null or not is_instance_valid(fight_target):
		_set_backward_locomotion_playback(false)
		return
	var threat_direction := signf(fight_target.global_position.x - npc.global_position.x)
	face_x_direction(threat_direction)
	var controller := _get_animation_controller()
	if controller == null:
		_set_backward_locomotion_playback(false)
		return
	var moving_away := (
		absf(npc.velocity.x) > 8.0
		and signf(npc.velocity.x) == -threat_direction
	)
	var stalking := combat_phase == CombatPhase.STALK and absf(npc.velocity.x) > 8.0
	_set_backward_locomotion_playback(stalking and moving_away)
	if stalking and controller.has_method("request_animation"):
		# Keep the walk intent active while easing between forward/backward steps.
		controller.call("request_animation", &"walk", false)


func _set_backward_locomotion_playback(enabled: bool) -> void:
	var controller := _get_animation_controller()
	if controller != null and _object_has_property(controller, &"backward_locomotion_playback"):
		controller.set("backward_locomotion_playback", enabled)


func _object_has_property(object: Object, property_name: StringName) -> bool:
	for property in object.get_property_list():
		if StringName(property.get("name", &"")) == property_name:
			return true
	return false


func _get_animation_controller() -> Node:
	if _animation_controller == null and npc != null:
		_animation_controller = npc.get_node_or_null("NpcAnimationController")
	return _animation_controller


# Phase machine ---------------------------------------------------------------

func _tick_combat_phase(delta: float) -> void:
	match combat_phase:
		CombatPhase.STALK:
			_tick_stalk(delta)
		CombatPhase.JUMP_WINDUP:
			phase_timer = maxf(phase_timer - delta, 0.0)
			_show_landing_marker()
			if phase_timer <= 0.0:
				_begin_jump_in()
		CombatPhase.JUMP_IN:
			_tick_jump_in()
		CombatPhase.SWING:
			_tick_swing(delta)
		CombatPhase.JUMP_BACK:
			_tick_jump_back()
		CombatPhase.DASH_WINDUP:
			phase_timer = maxf(phase_timer - delta, 0.0)
			_spawn_windup_ghosts(delta)
			if phase_timer <= 0.0:
				_begin_dash_in()
		CombatPhase.DASH_IN:
			_tick_dash_in(delta)
		CombatPhase.HEAVY_SWING:
			_tick_heavy_swing(delta)
		CombatPhase.DASH_BACK:
			_tick_dash_back(delta)


func _tick_stalk(delta: float) -> void:
	pattern_cooldown_timer = maxf(pattern_cooldown_timer - delta, 0.0)
	if pattern_cooldown_timer > 0.0 or fight_target == null or not is_instance_valid(fight_target):
		return

	var distance := absf(fight_target.global_position.x - npc.global_position.x)
	if distance > jump_pattern_max_distance:
		return  # too far: the stalk chase closes the gap first
	if distance <= 110.0:
		_enter_jump_back()
		return
	if distance <= 150.0:
		_enter_dash_windup()
		return
	if distance <= jump_pattern_max_distance:
		if pattern_jump_next or distance >= 260.0:
			_enter_jump_windup()
		else:
			_enter_dash_windup()


func _enter_jump_windup() -> void:
	combat_phase = CombatPhase.JUMP_WINDUP
	phase_timer = maxf(jump_windup_seconds, 0.05)
	combo_direction = _target_direction()
	jump_landing_x = _predict_jump_landing_x(combo_direction)
	chase_destination_active = false
	_play_combat_animation(&"jump")
	_show_landing_marker()


func _begin_jump_in() -> void:
	combat_phase = CombatPhase.JUMP_IN
	_landing_marker.visible = false
	npc.velocity = Vector2(combo_direction * jump_in_horizontal_speed, -jump_vertical_speed)
	_face_jump_direction()


func _tick_jump_in() -> void:
	# Locked horizontal velocity mid-air: the jump is committed and dodgeable.
	npc.velocity.x = combo_direction * jump_in_horizontal_speed
	_show_landing_marker()
	if npc.is_on_floor() and npc.velocity.y >= 0.0:
		_land_from_jump()
	elif npc.is_on_wall():
		_land_from_jump()


func _land_from_jump() -> void:
	npc.velocity.x = 0.0
	stop_horizontal()
	_landing_marker.visible = false
	swing_index = 0
	swing_step = SwingStep.WINDUP
	phase_timer = maxf(swing_windup_seconds, 0.05)
	combat_phase = CombatPhase.SWING
	_face_target()


func _tick_swing(delta: float) -> void:
	npc.velocity.x = move_toward(npc.velocity.x, 0.0, 800.0 * delta)
	_face_target()
	match swing_step:
		SwingStep.WINDUP:
			_show_swing_telegraph(1.0 - phase_timer / maxf(swing_windup_seconds, 0.01))
			phase_timer = maxf(phase_timer - delta, 0.0)
			if phase_timer <= 0.0:
				swing_step = SwingStep.ACTIVE
				phase_timer = maxf(swing_active_seconds, 0.05)
				_play_combat_animation(StringName("swing_%d" % (swing_index + 1)))
				_apply_swing_damage(swing_damage, swing_knockout_damage, swing_range)
		SwingStep.ACTIVE:
			_show_swing_slash(1.0 - phase_timer / maxf(swing_active_seconds, 0.05))
			phase_timer = maxf(phase_timer - delta, 0.0)
			if phase_timer <= 0.0:
				swing_step = SwingStep.RECOVER
				phase_timer = maxf(swing_recover_seconds, 0.02)
				_hide_arcs()
		SwingStep.RECOVER:
			_show_swing_slash(1.0)
			phase_timer = maxf(phase_timer - delta, 0.0)
			if phase_timer <= 0.0:
				swing_index += 1
				if swing_index >= swing_count:
					_enter_jump_back()
					return
				swing_step = SwingStep.WINDUP
				phase_timer = maxf(swing_windup_seconds, 0.05)


func _enter_jump_back() -> void:
	combat_phase = CombatPhase.JUMP_BACK
	_hide_arcs()
	var away := -_target_direction()
	npc.velocity = Vector2(away * jump_back_horizontal_speed, -jump_back_vertical_speed)
	_play_combat_animation(&"jump")


func _tick_jump_back() -> void:
	npc.velocity.x = -_target_direction() * jump_back_horizontal_speed
	if npc.is_on_floor() and npc.velocity.y >= 0.0:
		_finish_pattern()


func _enter_dash_windup() -> void:
	combat_phase = CombatPhase.DASH_WINDUP
	phase_timer = maxf(dash_windup_seconds, 0.05)
	heavy_step = HeavyStep.WINDUP
	combo_direction = _target_direction()
	chase_destination_active = false


func _spawn_windup_ghosts(delta: float) -> void:
	dash_trail_timer -= delta
	if dash_trail_timer <= 0.0:
		dash_trail_timer = 0.07
		_spawn_dash_ghost()


func _begin_dash_in() -> void:
	combat_phase = CombatPhase.DASH_IN
	phase_timer = maxf(dash_in_seconds, 0.05)
	dash_trail_timer = 0.0
	_play_combat_animation(&"dash")


func _tick_dash_in(delta: float) -> void:
	npc.velocity.x = combo_direction * dash_speed
	_face_jump_direction()
	dash_trail_timer -= delta
	if dash_trail_timer <= 0.0:
		dash_trail_timer = 0.045
		_spawn_dash_ghost()
	phase_timer = maxf(phase_timer - delta, 0.0)
	if phase_timer <= 0.0:
		npc.velocity.x = 0.0
		stop_horizontal()
		combat_phase = CombatPhase.HEAVY_SWING
		phase_timer = maxf(heavy_swing_windup_seconds, 0.05)
		_face_target()


func _tick_heavy_swing(delta: float) -> void:
	npc.velocity.x = move_toward(npc.velocity.x, 0.0, 900.0 * delta)
	_face_target()
	if heavy_step == HeavyStep.WINDUP:
		_show_heavy_telegraph(1.0 - phase_timer / maxf(heavy_swing_windup_seconds, 0.01))
		phase_timer = maxf(phase_timer - delta, 0.0)
		if phase_timer <= 0.0:
			heavy_step = HeavyStep.ACTIVE
			phase_timer = maxf(heavy_swing_active_seconds, 0.05)
			_play_combat_animation(&"heavy_swing")
			_apply_swing_damage(heavy_swing_damage, heavy_swing_knockout_damage, heavy_swing_range)
	elif heavy_step == HeavyStep.ACTIVE:
		_show_heavy_slash(1.0 - phase_timer / maxf(heavy_swing_active_seconds, 0.05))
		phase_timer = maxf(phase_timer - delta, 0.0)
		if phase_timer <= 0.0:
			_enter_dash_back()


func _enter_dash_back() -> void:
	combat_phase = CombatPhase.DASH_BACK
	_hide_arcs()
	phase_timer = maxf(dash_back_seconds, 0.05)
	_play_combat_animation(&"dash")


func _tick_dash_back(delta: float) -> void:
	npc.velocity.x = -combo_direction * dash_speed * 0.8
	dash_trail_timer -= delta
	if dash_trail_timer <= 0.0:
		dash_trail_timer = 0.05
		_spawn_dash_ghost()
	phase_timer = maxf(phase_timer - delta, 0.0)
	if phase_timer <= 0.0:
		npc.velocity.x = 0.0
		_finish_pattern()


func _finish_pattern() -> void:
	combat_phase = CombatPhase.STALK
	pattern_cooldown_timer = rng.randf_range(pattern_cooldown_seconds * 0.8, pattern_cooldown_seconds * 1.3)
	pattern_jump_next = not pattern_jump_next
	_hide_arcs()
	_landing_marker.visible = false


func _apply_swing_damage(damage: float, knockout: float, reach: float) -> void:
	if fight_target == null or not is_instance_valid(fight_target) or npc == null:
		return
	if CombatLayers.is_combat_immune_pair(npc, fight_target):
		return
	var to_target := fight_target.global_position - npc.global_position
	if absf(to_target.x) > reach or absf(to_target.y) > reach * 0.9:
		return
	if signf(to_target.x) != combo_direction and not is_zero_approx(to_target.x):
		return
	fight_target.call("take_damage", damage, npc.global_position, npc, knockout)
	_spawn_hit_spark(fight_target)


func _spawn_hit_spark(target: Node2D) -> void:
	if npc == null or not is_instance_valid(target):
		return
	var spark := _PUNCH_IMPACT_SCRIPT.new()
	var parent := npc.get_tree().current_scene
	if parent == null:
		return
	parent.add_child(spark)
	spark.global_position = target.global_position + Vector2(combo_direction * 12.0, -34.0)
	spark.configure(combo_direction)


# Helpers ---------------------------------------------------------------------

func _target_direction() -> float:
	if fight_target == null or not is_instance_valid(fight_target) or npc == null:
		return 1.0
	var direction := signf(fight_target.global_position.x - npc.global_position.x)
	return direction if direction != 0.0 else 1.0


func _face_target() -> void:
	if fight_target != null and is_instance_valid(fight_target) and npc != null:
		face_x_direction(signf(fight_target.global_position.x - npc.global_position.x))


func _face_jump_direction() -> void:
	face_x_direction(combo_direction)


func _predict_jump_landing_x(direction: float) -> float:
	var airtime := 2.0 * jump_vertical_speed / maxf(gravity_estimate(), 1.0)
	var travel := jump_in_horizontal_speed * airtime
	var landing_x := npc.global_position.x + direction * clampf(travel, 60.0, 320.0)
	if fight_target != null and is_instance_valid(fight_target):
		landing_x = lerpf(landing_x, fight_target.global_position.x, 0.45)
	return landing_x


func gravity_estimate() -> float:
	return machine.gravity if machine != null else 1200.0


func _spawn_dash_ghost() -> void:
	if npc == null:
		return
	var sprite := npc.get_node_or_null(sprite_node_path()) as Sprite2D
	if sprite == null:
		return
	var ghost_parent: Node = npc.get_tree().current_scene
	if ghost_parent == null or ghost_parent == npc or npc.is_ancestor_of(ghost_parent):
		ghost_parent = npc.get_tree().root
	if ghost_parent == null:
		return
	NpcCombatVisuals.spawn_sprite_ghost(
		sprite,
		Vector2.ZERO,
		Color(ghost_color.r, ghost_color.g, ghost_color.b, ghost_color.a),
		0.28,
		ghost_parent
	)


func sprite_node_path() -> NodePath:
	return ^"BodyVisual/DadSprite"


# Combat visuals --------------------------------------------------------------

func _ensure_combat_visuals() -> void:
	if _combat_visuals != null and is_instance_valid(_combat_visuals):
		return
	if npc == null:
		return

	_combat_visuals = Node2D.new()
	_combat_visuals.name = "DadCombatVisual"
	_combat_visuals.z_index = 10
	npc.add_child(_combat_visuals)

	# Keep overlays independent from BodyVisual so tuning attacks can never resize
	# Dad's sprite. These nodes are replaceable by authored art later.
	_swing_zone = _make_attack_zone(swing_range, swing_half_angle_degrees, swing_arc_color)
	_combat_visuals.add_child(_swing_zone)
	_swing_reach = _make_arc_line(swing_half_angle_degrees, swing_range, 5.0, swing_arc_color, 0.3)
	_swing_reach.position.y = swing_arc_y_offset
	_combat_visuals.add_child(_swing_reach)

	_slash_swing_glow = _make_slash_line(swing_range, 13.0, swing_arc_color, 0.32)
	_slash_swing_glow.position.y = swing_arc_y_offset
	_combat_visuals.add_child(_slash_swing_glow)
	_slash_swing = _make_slash_line(swing_range, 5.0, swing_arc_color.lightened(0.35), 1.0)
	_slash_swing.position.y = swing_arc_y_offset
	_combat_visuals.add_child(_slash_swing)

	_heavy_zone = _make_attack_zone(heavy_swing_range, swing_half_angle_degrees + 15.0, heavy_arc_color)
	_combat_visuals.add_child(_heavy_zone)
	_heavy_reach = _make_arc_line(swing_half_angle_degrees + 15.0, heavy_swing_range, 6.0, heavy_arc_color, 0.3)
	_heavy_reach.position.y = swing_arc_y_offset
	_combat_visuals.add_child(_heavy_reach)

	_slash_heavy_glow = _make_slash_line(heavy_swing_range, 19.0, heavy_arc_color, 0.4)
	_slash_heavy_glow.position.y = swing_arc_y_offset
	_combat_visuals.add_child(_slash_heavy_glow)
	_slash_heavy = _make_slash_line(heavy_swing_range, 7.0, heavy_arc_color.lightened(0.35), 1.0)
	_slash_heavy.position.y = swing_arc_y_offset
	_combat_visuals.add_child(_slash_heavy)

	_landing_marker = Line2D.new()
	_landing_marker.points = NpcCombatVisuals.build_ellipse_points(46.0, 12.0)
	_landing_marker.width = 3.0
	_landing_marker.default_color = landing_marker_color
	_landing_marker.closed = true
	_landing_marker.visible = false
	_combat_visuals.add_child(_landing_marker)


func _make_attack_zone(radius: float, half_angle_degrees: float, color: Color) -> Polygon2D:
	var zone := Polygon2D.new()
	zone.polygon = _build_sector_points(radius, half_angle_degrees, 18)
	zone.color = Color(color.r, color.g, color.b, 0.12)
	zone.position.y = swing_arc_y_offset
	zone.visible = false
	return zone


func _build_sector_points(radius: float, half_angle_degrees: float, arc_steps: int) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2.ZERO])
	for index in arc_steps + 1:
		var angle := deg_to_rad(lerpf(
			-half_angle_degrees,
			half_angle_degrees,
			float(index) / float(arc_steps)
		))
		points.append(Vector2.RIGHT.rotated(angle) * radius)
	return points


func _make_arc_line(half_angle_degrees: float, radius: float, width: float, color: Color, alpha: float) -> Line2D:
	var line := Line2D.new()
	line.points = NpcCombatVisuals.build_arc_line_points(half_angle_degrees, radius, 14)
	line.width = width
	line.default_color = Color(color.r, color.g, color.b, alpha)
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.visible = false
	return line


func _make_slash_line(reach: float, width: float, color: Color, alpha: float) -> Line2D:
	var line := Line2D.new()
	line.points = PackedVector2Array([
		Vector2(reach * 0.10, 24.0),
		Vector2(reach * 0.31, 16.0),
		Vector2(reach * 0.54, 6.0),
		Vector2(reach * 0.76, -8.0),
		Vector2(reach * 0.93, -25.0),
	])
	line.width = width
	line.default_color = Color(color.r, color.g, color.b, alpha)
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.visible = false
	return line


func _show_swing_telegraph(ramp: float) -> void:
	_ensure_combat_visuals()
	var facing_rotation := _attack_facing_rotation()
	if _swing_zone != null:
		_swing_zone.visible = true
		_swing_zone.rotation = facing_rotation
		_swing_zone.modulate.a = clampf(0.45 + 0.45 * ramp, 0.0, 1.0)
	if _swing_reach != null:
		_swing_reach.visible = true
		_swing_reach.rotation = facing_rotation
		_swing_reach.modulate.a = clampf(0.25 + 0.35 * ramp, 0.0, 1.0)
	if _slash_swing_glow != null:
		_slash_swing_glow.visible = true
		_slash_swing_glow.rotation = facing_rotation - _sweep_span() * combo_direction
		_slash_swing_glow.modulate.a = clampf(0.12 + 0.16 * ramp, 0.0, 1.0)
	if _slash_swing != null:
		_slash_swing.visible = true
		_slash_swing.rotation = facing_rotation - _sweep_span() * combo_direction
		_slash_swing.modulate.a = clampf(0.18 + 0.2 * ramp, 0.0, 1.0)


func _show_swing_slash(progress: float) -> void:
	_ensure_combat_visuals()
	var facing_rotation := _attack_facing_rotation()
	if _swing_zone != null:
		_swing_zone.visible = true
		_swing_zone.rotation = facing_rotation
		_swing_zone.modulate.a = clampf(0.5 * (1.0 - progress), 0.0, 1.0)
	if _swing_reach != null:
		_swing_reach.rotation = facing_rotation
		_swing_reach.modulate.a = clampf(0.35 * (1.0 - progress), 0.0, 1.0)
	var slash_rotation := facing_rotation + lerpf(-_sweep_span(), _sweep_span(), clampf(progress, 0.0, 1.0)) * combo_direction
	if _slash_swing_glow != null:
		_slash_swing_glow.visible = true
		_slash_swing_glow.rotation = slash_rotation
		_slash_swing_glow.modulate.a = clampf(0.8 - 0.35 * progress, 0.0, 1.0)
	if _slash_swing != null:
		_slash_swing.visible = true
		_slash_swing.rotation = slash_rotation
		_slash_swing.modulate.a = clampf(1.0 - 0.3 * progress, 0.0, 1.0)


func _sweep_span() -> float:
	# Node2D.rotation is radians; converting here avoids multi-turn slashes.
	return deg_to_rad(maxf(swing_half_angle_degrees * 0.45, 10.0))


func _show_heavy_telegraph(ramp: float) -> void:
	_ensure_combat_visuals()
	var facing_rotation := _attack_facing_rotation()
	if _heavy_zone != null:
		_heavy_zone.visible = true
		_heavy_zone.rotation = facing_rotation
		_heavy_zone.modulate.a = clampf(0.45 + 0.45 * ramp, 0.0, 1.0)
	if _heavy_reach != null:
		_heavy_reach.visible = true
		_heavy_reach.rotation = facing_rotation
		_heavy_reach.modulate.a = clampf(0.25 + 0.35 * ramp, 0.0, 1.0)
	if _slash_heavy_glow != null:
		_slash_heavy_glow.visible = true
		_slash_heavy_glow.rotation = facing_rotation - _heavy_sweep_span() * combo_direction
		_slash_heavy_glow.modulate.a = clampf(0.16 + 0.18 * ramp, 0.0, 1.0)
	if _slash_heavy != null:
		_slash_heavy.visible = true
		_slash_heavy.rotation = facing_rotation - _heavy_sweep_span() * combo_direction
		_slash_heavy.modulate.a = clampf(0.2 + 0.25 * ramp, 0.0, 1.0)


func _show_heavy_slash(progress: float) -> void:
	_ensure_combat_visuals()
	var facing_rotation := _attack_facing_rotation()
	if _heavy_zone != null:
		_heavy_zone.visible = true
		_heavy_zone.rotation = facing_rotation
		_heavy_zone.modulate.a = clampf(0.5 * (1.0 - progress), 0.0, 1.0)
	if _heavy_reach != null:
		_heavy_reach.rotation = facing_rotation
		_heavy_reach.modulate.a = clampf(0.35 * (1.0 - progress), 0.0, 1.0)
	var slash_rotation := facing_rotation + lerpf(-_heavy_sweep_span(), _heavy_sweep_span(), clampf(progress, 0.0, 1.0)) * combo_direction
	if _slash_heavy_glow != null:
		_slash_heavy_glow.visible = true
		_slash_heavy_glow.rotation = slash_rotation
		_slash_heavy_glow.modulate.a = clampf(0.85 - 0.35 * progress, 0.0, 1.0)
	if _slash_heavy != null:
		_slash_heavy.visible = true
		_slash_heavy.rotation = slash_rotation
		_slash_heavy.modulate.a = clampf(1.0 - 0.3 * progress, 0.0, 1.0)


func _heavy_sweep_span() -> float:
	return deg_to_rad(maxf((swing_half_angle_degrees + 15.0) * 0.45, 10.0))


func _attack_facing_rotation() -> float:
	return 0.0 if combo_direction >= 0.0 else PI


func _show_landing_marker() -> void:
	_ensure_combat_visuals()
	if _landing_marker == null:
		return
	_landing_marker.visible = true
	_landing_marker.position = Vector2(jump_landing_x - npc.global_position.x, 0.0)


func _hide_arcs() -> void:
	if _swing_zone != null:
		_swing_zone.visible = false
	if _swing_reach != null:
		_swing_reach.visible = false
	if _slash_swing_glow != null:
		_slash_swing_glow.visible = false
	if _slash_swing != null:
		_slash_swing.visible = false
	if _heavy_zone != null:
		_heavy_zone.visible = false
	if _heavy_reach != null:
		_heavy_reach.visible = false
	if _slash_heavy_glow != null:
		_slash_heavy_glow.visible = false
	if _slash_heavy != null:
		_slash_heavy.visible = false


func _play_combat_animation(combat_animation_name: StringName) -> void:
	if _animation_controller == null and npc != null:
		_animation_controller = npc.get_node_or_null("NpcAnimationController")
	if _animation_controller == null:
		return
	if _animation_controller.has_method("resolve_animation_name"):
		if StringName(_animation_controller.call("resolve_animation_name", combat_animation_name)) == &"":
			# Optional art slots do not exist yet; don't clear the active walk intent.
			return
	if _animation_controller.has_method("request_animation"):
		_animation_controller.call("request_animation", combat_animation_name, false)
