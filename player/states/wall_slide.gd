class_name PlayerStateWallSlide extends PlayerState

# Optional, self-contained state: only Fall offers entry (see
# Fall.physics_update_after_move) and Jump only reads it for the reduced
# wall-jump strength. Deleting the WallSlide node from player.tscn disables the
# whole behaviour; every reference to this state stays null-safe without it.
@export_group("Wall Slide")
@export var enabled: bool = true
@export_range(0.0, 5.0, 0.05) var slide_gravity_multiplier: float = 0.4
@export_range(0.0, 2000.0, 5.0, "suffix:px/s") var max_slide_fall_speed: float = 150.0
@export_range(0.0, 500.0, 5.0, "suffix:px/s") var wall_press_speed: float = 60.0
@export_range(1.0, 32.0, 0.5, "suffix:px") var wall_probe_distance: float = 6.0
@export_range(0.0, 12.0, 0.5, "suffix:px") var wall_contact_vertical_inset: float = 3.0
@export_range(0.5, 16.0, 0.5, "suffix:px") var wall_contact_alignment_tolerance: float = 4.0

@export_group("Wall Jump")
@export var wall_jump_enabled: bool = true

const _WALL_SLIDE_EXCLUDED_GROUPS: Array[StringName] = [
	&"one_way_platform",
]

var using_running_profile: bool = false
# Side the grabbed wall is on (-1 left / +1 right), captured at latch time so a
# neutral input keeps the slide instead of silently detaching.
var wall_side: float = 0.0
var _relatch_cooldown_timer: float = 0.0


func init() -> void:
	pass


func _physics_process(delta: float) -> void:
	if _relatch_cooldown_timer <= 0.0:
		return
	if player != null and not player.is_physics_processing():
		return
	_relatch_cooldown_timer = maxf(_relatch_cooldown_timer - maxf(delta, 0.0), 0.0)


func start_relatch_cooldown(duration: float) -> void:
	_relatch_cooldown_timer = maxf(_relatch_cooldown_timer, maxf(duration, 0.0))


func clear_relatch_cooldown() -> void:
	_relatch_cooldown_timer = 0.0


func is_relatch_on_cooldown() -> bool:
	return _relatch_cooldown_timer > 0.0


func enter() -> void:
	var previous_fall := player.previous_state as PlayerStateFall
	if previous_fall != null:
		using_running_profile = previous_fall.using_running_profile
	else:
		using_running_profile = not player.use_walk_locomotion
	wall_side = signf(player.direction.x)
	if is_zero_approx(wall_side):
		wall_side = -1.0 if player.sprite_2d.flip_h else 1.0
	player.gravity_multiplier = slide_gravity_multiplier
	player.animation_player.play(&"wall_slide")
	next_state = null


func exit() -> void:
	# Restore normal gravity unless a handler already set an explicit value
	# (crouch fast-fall transitioning into Fall must survive this exit).
	if is_equal_approx(player.gravity_multiplier, slide_gravity_multiplier):
		player.gravity_multiplier = 1.0
	player.set_collider_disabled(player.ledgegrabcolider, true)


func handle_input(event: InputEvent) -> PlayerState:
	# Mirror Fall's aerial inputs so wall sliding never eats an action falling allowed.
	var requested_dash := get_dash_state_from_input(event)
	if requested_dash != null:
		return requested_dash

	if event.is_action_released("attack"):
		return get_attack_release_state()

	if event.is_action_pressed("jump") and _can_wall_jump():
		return jump

	if event.is_action_pressed("crouch"):
		# Fast-fall off the wall exactly like Fall's accelerated drop.
		player.gravity_multiplier = fall.fall_gravity_multiplier * 5.0
		player.ledgedetec.enabled = false
		return fall

	if event.is_action_released("crouch"):
		player.ledgedetec.enabled = true
		return fall

	return next_state


func physics_update_before_move(_delta: float) -> void:
	# Same terrain-filtered ledge-grip maintenance as Fall so ledges at wall tops keep working.
	update_ledge_grab_collider()
	if player.rope.active:
		# Rope swing control only drives Jump/Fall; hand control back instead of fighting it.
		return
	# Keep pressing toward the grabbed wall so the slide stays in real contact
	# with it, even while the player is not holding any movement input.
	if signf(player.direction.x) == -wall_side:
		player.velocity.x = 0.0
	else:
		player.velocity.x = wall_side * wall_press_speed
	player.velocity.y = minf(player.velocity.y, max_slide_fall_speed)


func physics_update_after_move(_delta: float) -> PlayerState:
	if player.is_on_floor():
		if (
			Input.is_action_pressed("crouch")
			and not player.is_rope_pay_out_control_active()
		):
			return crouch
		if can_enter_ledge_grab():
			return ledge_grab
		return get_ground_movement_state_for_profile(using_running_profile)
	if player.rope.active or not _slide_still_valid():
		return fall
	return next_state


# Called by Fall while airborne; returns this state when the fall should latch on.
func try_enter_from_fall() -> PlayerState:
	if not enabled or player.rope.active or _relatch_cooldown_timer > 0.0:
		return null
	if player.is_on_floor() or player.velocity.y <= 0.0:
		return null
	var press := signf(player.direction.x)
	if press == 0.0:
		return null
	# Latch on real full-height contact with the pressed side; reject monsters/NPCs/characters.
	if not player.is_on_wall():
		return null
	if not _has_slideable_wall_collision(press):
		return null
	if not _has_full_hitbox_wall_contact(press):
		return null
	return self


func _slide_still_valid() -> bool:
	if not enabled:
		return false
	if player.velocity.y < 0.0:
		return false
	# Neutral input stays attached; only actively steering away lets go.
	if signf(player.direction.x) == -wall_side:
		return false
	if not (_has_slideable_wall_collision(wall_side) or _wall_is_at(wall_side)):
		return false
	return _has_full_hitbox_wall_contact(wall_side)


func _has_full_hitbox_wall_contact(side: float) -> bool:
	var dir := signf(side)
	if dir == 0.0 or player == null or not player.is_inside_tree():
		return false
	var world_2d := player.get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return false

	var hitbox := _get_standing_hitbox_extents()
	var center: Vector2 = hitbox["center"]
	var half_width: float = float(hitbox["half_width"])
	var half_height: float = float(hitbox["half_height"])
	var top_y := center.y - half_height
	var bottom_y := center.y + half_height
	var inset := clampf(wall_contact_vertical_inset, 0.0, maxf(half_height - 1.0, 0.0))
	var probe_ys: Array[float] = [
		top_y + inset,
		center.y,
		bottom_y - inset,
	]
	var probe_length := half_width + maxf(wall_probe_distance, 1.0)
	var space_state := world_2d.direct_space_state
	var exclude := [player.get_rid()]
	var first_hit_x := NAN

	for probe_y: float in probe_ys:
		var from := Vector2(center.x, probe_y)
		var to := Vector2(center.x + dir * probe_length, probe_y)
		var query := PhysicsRayQueryParameters2D.create(from, to, player.collision_mask, exclude)
		query.hit_from_inside = false
		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		var collider: Object = hit.get("collider")
		if not _is_slideable_wall_collider(collider):
			return false
		if _is_one_way_collider_shape(collider, int(hit.get("shape", -1))):
			return false
		var normal: Vector2 = hit.get("normal", Vector2.ZERO)
		if normal.x * dir >= -0.5:
			return false
		var hit_x: float = (hit.get("position", Vector2.ZERO) as Vector2).x
		if is_nan(first_hit_x):
			first_hit_x = hit_x
		elif absf(hit_x - first_hit_x) > wall_contact_alignment_tolerance:
			return false

	return true


func _get_standing_hitbox_extents() -> Dictionary:
	var default_center := player.global_position + Vector2(0.0, -31.0)
	var default_half_width := 11.0
	var default_half_height := 31.0
	var shape_node: CollisionShape2D = player.colider_stand
	if shape_node == null or not is_instance_valid(shape_node) or shape_node.shape == null:
		return {
			"center": default_center,
			"half_width": default_half_width,
			"half_height": default_half_height,
		}
	var center := shape_node.global_position
	var scale_abs := shape_node.global_scale.abs()
	var shape := shape_node.shape
	var half_width := default_half_width
	var half_height := default_half_height
	if shape is CapsuleShape2D:
		var capsule := shape as CapsuleShape2D
		half_width = capsule.radius * scale_abs.x
		half_height = maxf(capsule.height * 0.5, capsule.radius) * scale_abs.y
	elif shape is RectangleShape2D:
		var rect := shape as RectangleShape2D
		half_width = rect.size.x * 0.5 * scale_abs.x
		half_height = rect.size.y * 0.5 * scale_abs.y
	elif shape is CircleShape2D:
		var circle := shape as CircleShape2D
		half_width = circle.radius * scale_abs.x
		half_height = circle.radius * scale_abs.y
	return {
		"center": center,
		"half_width": maxf(half_width, 1.0),
		"half_height": maxf(half_height, 1.0),
	}


func _wall_is_at(side: float) -> bool:
	var dir := signf(side)
	if dir == 0.0:
		return false
	var collision := KinematicCollision2D.new()
	if not player.test_move(
		player.global_transform,
		Vector2.RIGHT * dir * wall_probe_distance,
		collision
	):
		return false
	return _is_slideable_wall_collision(collision)


func _has_slideable_wall_collision(side: float) -> bool:
	var dir := signf(side)
	if dir == 0.0:
		return false
	for i in range(player.get_slide_collision_count()):
		var col := player.get_slide_collision(i)
		if col == null:
			continue
		if col.get_normal().x * dir < -0.5 and _is_slideable_wall_collision(col):
			return true
	return false


func _is_slideable_wall_collision(collision: KinematicCollision2D) -> bool:
	if collision == null:
		return false
	var collider := collision.get_collider()
	if not _is_slideable_wall_collider(collider):
		return false
	return not _is_one_way_collider_shape(collider, collision.get_collider_shape_index())


func _is_one_way_collider_shape(collider: Object, shape_index: int) -> bool:
	if shape_index < 0 or not (collider is CollisionObject2D):
		return false
	var col_obj := collider as CollisionObject2D
	var owner_id := col_obj.shape_find_owner(shape_index)
	return owner_id >= 0 and col_obj.is_shape_owner_one_way_collision_enabled(owner_id)


func _is_slideable_wall_collider(collider: Object) -> bool:
	if not is_valid_climb_surface_collider(collider):
		return false
	if collider is Node:
		var walker: Node = collider as Node
		while walker != null and is_instance_valid(walker):
			for group_name: StringName in _WALL_SLIDE_EXCLUDED_GROUPS:
				if walker.is_in_group(group_name):
					return false
			walker = walker.get_parent()
	return true


func _can_wall_jump() -> bool:
	return wall_jump_enabled and player.is_player_ability_unlocked(ProgressionIds.ABILITY_WALL_JUMP)
