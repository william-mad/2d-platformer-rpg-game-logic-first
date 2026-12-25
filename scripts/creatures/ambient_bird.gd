class_name AmbientBird
extends Node2D

## Lightweight non-hostile wildlife critter. Perches on fences, trees, or
## ground during daylight, hops occasionally, and flutters away into the sky
## in a small flock when the player runs or swings nearby. No combat damage,
## no enemy group, and zero blocking collision.

const BLUEBIRD_FRAMES: SpriteFrames = preload("res://images/sprites/creatures/ambient_bird_blue_frames.tres")
const SPARROW_FRAMES: SpriteFrames = preload("res://images/sprites/creatures/ambient_bird_sparrow_frames.tres")

enum Variant {
	BLUEBIRD,
	SPARROW,
}

enum State {
	PERCH,
	HOP,
	FLY_AWAY,
	GONE,
}

@export_group("Appearance")
@export var variant: Variant = Variant.BLUEBIRD:
	set = set_variant
@export var daytime_only: bool = true
@export var flying_z_index: int = 4

@export_group("Behavior")
@export_range(24.0, 400.0, 1.0, "suffix:px") var spook_radius: float = 108.0
@export_range(0.0, 400.0, 1.0, "suffix:px/s") var spook_player_speed_threshold: float = 20.0
@export_range(0.0, 400.0, 1.0, "suffix:px") var flock_spook_radius: float = 135.0
@export_range(0.0, 120.0, 1.0, "suffix:s") var return_after_seconds: float = 18.0
@export_range(0.5, 12.0, 0.1, "suffix:s") var hop_interval_min_seconds: float = 2.2
@export_range(0.5, 16.0, 0.1, "suffix:s") var hop_interval_max_seconds: float = 5.4
@export_range(2.0, 28.0, 1.0, "suffix:px") var hop_radius: float = 12.0
@export_range(2.0, 16.0, 1.0, "suffix:px") var hop_height: float = 6.0
@export var fly_speed_range: Vector2 = Vector2(150.0, 210.0)
@export_range(0.2, 6.0, 0.1, "suffix:s") var max_flight_seconds: float = 3.2

@onready var bird_sprite: AnimatedSprite2D = get_node_or_null("BirdSprite") as AnimatedSprite2D
@onready var spook_area: Area2D = get_node_or_null("SpookArea") as Area2D

var state: State = State.PERCH
var perch_anchor: Vector2 = Vector2.ZERO
var _anchor_initialized: bool = false
var _perched_z_index: int = 0
var _hop_timer: float = 0.0
var _hop_progress: float = 0.0
var _hop_start: Vector2 = Vector2.ZERO
var _hop_end: Vector2 = Vector2.ZERO
var _flight_velocity: Vector2 = Vector2.ZERO
var _flight_elapsed: float = 0.0
var _gone_timer: float = 0.0
var _spook_delay_timer: float = -1.0
var _pending_spook_source: Vector2 = Vector2.ZERO
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = Time.get_ticks_usec() + get_instance_id()
	_perched_z_index = z_index
	add_to_group(&"ambient_bird")
	_apply_variant_visuals()
	_reset_hop_timer()
	if spook_area != null:
		spook_area.area_entered.connect(_on_spook_area_entered)
		spook_area.body_entered.connect(_on_spook_body_entered)
	_set_state(State.PERCH, true)


func set_variant(new_variant: Variant) -> void:
	variant = new_variant
	_apply_variant_visuals()


func get_active_frames() -> SpriteFrames:
	return SPARROW_FRAMES if variant == Variant.SPARROW else BLUEBIRD_FRAMES


func spook_from(source_position: Vector2, propagate_flock: bool = true) -> void:
	if state == State.FLY_AWAY or state == State.GONE:
		return

	_spook_delay_timer = -1.0
	var away_x := signf(global_position.x - source_position.x)
	if is_zero_approx(away_x):
		away_x = -1.0 if rng.randf() < 0.5 else 1.0
	var speed := rng.randf_range(minf(fly_speed_range.x, fly_speed_range.y), maxf(fly_speed_range.x, fly_speed_range.y))
	var climb_angle := rng.randf_range(0.55, 0.95)
	_flight_velocity = Vector2(away_x * cos(climb_angle), -sin(climb_angle)) * speed
	_flight_elapsed = 0.0
	_set_state(State.FLY_AWAY, true)

	if propagate_flock and is_inside_tree() and flock_spook_radius > 0.0:
		var radius_sq := flock_spook_radius * flock_spook_radius
		for candidate in get_tree().get_nodes_in_group("ambient_bird"):
			var sibling := candidate as AmbientBird
			if sibling == null or sibling == self or not is_instance_valid(sibling):
				continue
			if sibling.state == State.FLY_AWAY or sibling.state == State.GONE:
				continue
			if sibling._spook_delay_timer >= 0.0:
				continue
			if global_position.distance_squared_to(sibling.global_position) <= radius_sq:
				sibling._queue_flock_spook(source_position, rng.randf_range(0.05, 0.22))


func _queue_flock_spook(source_position: Vector2, delay_seconds: float) -> void:
	_pending_spook_source = source_position
	_spook_delay_timer = maxf(delay_seconds, 0.01)


func _process(delta: float) -> void:
	if not _anchor_initialized:
		perch_anchor = global_position
		_anchor_initialized = true

	if daytime_only and not _is_daytime_now() and state != State.FLY_AWAY:
		visible = false
		return
	elif state != State.GONE:
		visible = true

	if _spook_delay_timer >= 0.0:
		_spook_delay_timer -= delta
		if _spook_delay_timer <= 0.0:
			spook_from(_pending_spook_source, false)
			return

	match state:
		State.PERCH:
			_process_perch(delta)
		State.HOP:
			_process_hop(delta)
		State.FLY_AWAY:
			_process_fly_away(delta)
		State.GONE:
			_process_gone(delta)


func _process_perch(delta: float) -> void:
	if _check_nearby_player_spook():
		return

	_hop_timer -= delta
	if _hop_timer <= 0.0:
		_hop_start = global_position
		var offset_x := rng.randf_range(-hop_radius, hop_radius)
		_hop_end = Vector2(
			clampf(perch_anchor.x + offset_x, perch_anchor.x - hop_radius, perch_anchor.x + hop_radius),
			perch_anchor.y
		)
		_hop_progress = 0.0
		_set_state(State.HOP, true)


func _process_hop(delta: float) -> void:
	if _check_nearby_player_spook():
		return

	_hop_progress = minf(_hop_progress + delta / 0.28, 1.0)
	var pos := _hop_start.lerp(_hop_end, _hop_progress)
	pos.y -= sin(_hop_progress * PI) * hop_height
	global_position = pos
	if _hop_progress >= 1.0:
		global_position = _hop_end
		_reset_hop_timer()
		_set_state(State.PERCH, true)


func _process_fly_away(delta: float) -> void:
	_flight_elapsed += delta
	global_position += _flight_velocity * delta
	# Slight upward acceleration so they clear canopies cleanly.
	_flight_velocity.y -= 35.0 * delta
	if bird_sprite != null:
		bird_sprite.flip_h = _flight_velocity.x > 0.0
	if _flight_elapsed >= max_flight_seconds:
		visible = false
		_gone_timer = return_after_seconds
		_set_state(State.GONE, true)


func _process_gone(delta: float) -> void:
	if return_after_seconds <= 0.0:
		return
	_gone_timer -= delta
	if _gone_timer > 0.0:
		return
	if _is_player_within(spook_radius * 1.6):
		_gone_timer = 2.0
		return
	global_position = perch_anchor
	visible = not daytime_only or _is_daytime_now()
	_reset_hop_timer()
	_set_state(State.PERCH, true)


func _check_nearby_player_spook() -> bool:
	if not is_inside_tree():
		return false
	for candidate in get_tree().get_nodes_in_group("player"):
		var player_node := candidate as Node2D
		if player_node == null or not is_instance_valid(player_node):
			continue
		var dist := global_position.distance_to(player_node.global_position)
		if dist > spook_radius:
			continue
		var moving_fast := false
		if player_node is CharacterBody2D:
			moving_fast = (player_node as CharacterBody2D).velocity.length() >= spook_player_speed_threshold
		if moving_fast or dist <= spook_radius * 0.62:
			spook_from(player_node.global_position, true)
			return true
	return false


func _is_player_within(radius: float) -> bool:
	if not is_inside_tree():
		return false
	var radius_sq := radius * radius
	for candidate in get_tree().get_nodes_in_group("player"):
		var player_node := candidate as Node2D
		if player_node != null and is_instance_valid(player_node):
			if perch_anchor.distance_squared_to(player_node.global_position) <= radius_sq:
				return true
	return false


func _on_spook_area_entered(area: Area2D) -> void:
	if area != null:
		spook_from(area.global_position, true)


func _on_spook_body_entered(body: Node2D) -> void:
	if body != null and body.is_in_group("player"):
		spook_from(body.global_position, true)


func _set_state(new_state: State, force: bool = false) -> void:
	if not force and state == new_state:
		return
	state = new_state
	if bird_sprite == null:
		return
	match state:
		State.FLY_AWAY:
			z_index = maxi(_perched_z_index, flying_z_index)
			bird_sprite.flip_h = _flight_velocity.x > 0.0
			if bird_sprite.sprite_frames != null and bird_sprite.sprite_frames.has_animation(&"fly"):
				bird_sprite.play(&"fly")
		State.PERCH, State.HOP:
			z_index = _perched_z_index
			bird_sprite.flip_h = false
			if bird_sprite.sprite_frames != null and bird_sprite.sprite_frames.has_animation(&"perch"):
				bird_sprite.play(&"perch")


func _apply_variant_visuals() -> void:
	if bird_sprite == null:
		return
	var target_frames := get_active_frames()
	if bird_sprite.sprite_frames != target_frames:
		bird_sprite.sprite_frames = target_frames
	bird_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_set_state(state, true)


func _reset_hop_timer() -> void:
	var lo := minf(hop_interval_min_seconds, hop_interval_max_seconds)
	var hi := maxf(hop_interval_min_seconds, hop_interval_max_seconds)
	_hop_timer = rng.randf_range(maxf(lo, 0.2), maxf(hi, 0.25))


func _is_daytime_now() -> bool:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time != null and world_time.has_method("is_daylight"):
		return bool(world_time.call("is_daylight"))
	return true
