class_name NpcBenchRestSpot extends Node2D

signal seat_occupancy_changed(seat_index: int, occupied: bool, occupant_id: StringName)

@export_group("Activity")
@export var activity_state_name: StringName = &"Rest"

@export_group("Reservation")
@export var spot_id: StringName = &""
@export_range(0, 32, 1) var reservation_capacity: int = 3

@export_group("Serving")
@export var owner_npc_ids: Array[StringName] = []
@export var required_npc_tags: Array[StringName] = []

@export_group("Preference")
@export_range(0.0, 100.0, 0.1) var default_preference_weight: float = 1.0
@export var npc_preference_weights: Dictionary = {}

@export_group("Player Sitting")
@export var player_group: StringName = &"player"
@export var interaction_action: StringName = &"charm"
@export var interaction_priority: int = 95
@export_range(0.0, 100.0, 0.5, "suffix:/h") var rest_sleep_need_recovery_per_game_hour: float = 12.0
@export_range(0.0, 100.0, 0.5) var rest_sleep_need_floor: float = 20.0

@onready var bench_visual: Node2D = get_node_or_null("Bench") as Node2D
@onready var player_sit_area: Area2D = get_node_or_null("PlayerSitArea") as Area2D
@onready var prompt_label: Label = get_node_or_null("PromptLabel") as Label
@onready var seat_indicators_root: Node2D = get_node_or_null("SeatIndicators") as Node2D

var _seats: Array[NpcBenchRestSeat] = []
var _nearby_players: Array[Node2D] = []
var _interaction_focused: bool = false
var _last_occupied_mask: int = -1
var _last_nearest_free_index: int = -2
var _visual_poll_elapsed: float = 0.0


func _ready() -> void:
	_collect_seats()
	for seat in _seats:
		configure_seat(seat)
	if player_sit_area != null:
		player_sit_area.body_entered.connect(_on_sit_area_body_entered)
		player_sit_area.body_exited.connect(_on_sit_area_body_exited)
	_refresh_visuals()
	set_process(false)


func _process(delta: float) -> void:
	_visual_poll_elapsed += delta
	if _visual_poll_elapsed < 0.12:
		return
	_visual_poll_elapsed = 0.0
	_refresh_visuals()


func _collect_seats() -> void:
	_seats.clear()
	for child in get_children():
		var seat := child as NpcBenchRestSeat
		if seat != null:
			_seats.append(seat)
	_seats.sort_custom(func(a: NpcBenchRestSeat, b: NpcBenchRestSeat) -> bool:
		return a.seat_index < b.seat_index
	)


func configure_seat(seat: NpcBenchRestSeat) -> void:
	if seat == null:
		return
	seat.activity_state_name = activity_state_name
	seat.reservation_capacity = 1
	seat.owner_npc_ids = owner_npc_ids.duplicate()
	seat.required_npc_tags = required_npc_tags.duplicate()
	seat.default_preference_weight = default_preference_weight
	seat.npc_preference_weights = npc_preference_weights.duplicate()
	seat.spot_id = get_seat_spot_id(seat.seat_index, seat.seat_name)


func get_seat_spot_id(seat_index: int, seat_name: StringName = &"") -> StringName:
	if spot_id != &"":
		var suffix := String(seat_name) if seat_name != &"" else str(seat_index)
		return StringName("%s:%s" % [String(spot_id), suffix])
	return &""


func get_seats() -> Array[NpcBenchRestSeat]:
	if _seats.is_empty():
		_collect_seats()
	return _seats.duplicate()


func get_seat(seat_index: int) -> NpcBenchRestSeat:
	for seat in get_seats():
		if seat.seat_index == seat_index:
			return seat
	return null


func is_seat_occupied(seat_index: int) -> bool:
	var seat := get_seat(seat_index)
	return seat != null and seat.is_occupied()


func get_occupied_seat_count() -> int:
	var count := 0
	for seat in get_seats():
		if seat.is_occupied():
			count += 1
	return count


func get_free_seat_count() -> int:
	return get_seats().size() - get_occupied_seat_count()


func get_seat_states() -> Array[Dictionary]:
	var states: Array[Dictionary] = []
	for seat in get_seats():
		states.append({
			"index": seat.seat_index,
			"name": seat.seat_name,
			"occupied": seat.is_occupied(),
			"occupant_id": seat.get_occupant_id(),
			"global_position": seat.global_position,
		})
	return states


func find_nearest_free_seat(world_x: float) -> NpcBenchRestSeat:
	var best_seat: NpcBenchRestSeat = null
	var best_distance := INF
	for seat in get_seats():
		if seat.is_occupied():
			continue
		var dist := absf(world_x - seat.global_position.x)
		if dist < best_distance:
			best_distance = dist
			best_seat = seat
	return best_seat


func get_player_seated_seat(player: Node) -> NpcBenchRestSeat:
	if player == null or not is_instance_valid(player):
		return null
	for seat in get_seats():
		if seat.occupied_by_player == player:
			return seat
	return null


func _is_player_within_sit_area(player: Node2D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if _nearby_players.has(player):
		return true
	if player_sit_area == null:
		return false
	if player_sit_area.overlaps_body(player):
		return true
	# Geometric fallback for same-frame or single-physics-step teleports before Area2D broadphase syncs.
	var shape_node := player_sit_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null or shape_node.disabled:
		return false
	var rect_shape := shape_node.shape as RectangleShape2D
	if rect_shape == null:
		return false
	var half_extents := rect_shape.size * 0.5
	var body_center := player.global_position + Vector2(0.0, -31.0)
	for sample_pos in [player.global_position, body_center]:
		var local_pos := shape_node.to_local(sample_pos)
		if absf(local_pos.x) <= half_extents.x and absf(local_pos.y) <= half_extents.y:
			return true
	return false


func can_interact(actor: Node) -> bool:
	var player := actor as Node2D
	if player == null or not is_instance_valid(player):
		return false
	if get_player_seated_seat(player) != null:
		return true
	if not _is_player_within_sit_area(player):
		return false
	if player.has_method("is_movement_locked") and bool(player.call("is_movement_locked")):
		return false
	if player.has_method("is_sitting_on_bench") and bool(player.call("is_sitting_on_bench")):
		return false
	if bool(player.get("dead")) or bool(player.get("is_downed")):
		return false
	var body := player as CharacterBody2D
	if body != null and not body.is_on_floor():
		return false
	return find_nearest_free_seat(player.global_position.x) != null


func interact(actor: Node) -> bool:
	var player := actor as Node2D
	if player == null or not is_instance_valid(player):
		return false
	var current_seat := get_player_seated_seat(player)
	if current_seat != null:
		if player.has_method("stand_up_from_bench"):
			player.call("stand_up_from_bench")
		else:
			current_seat.release_player(player)
		_refresh_visuals()
		_notify_player_candidate_changed(player)
		return true

	if not can_interact(player):
		_refresh_visuals()
		return false

	var seat := find_nearest_free_seat(player.global_position.x)
	if seat == null:
		_refresh_visuals()
		return false

	if not seat.occupy_by_player(player):
		_refresh_visuals()
		return false

	if (
		player.has_method("sit_on_bench_seat")
		and bool(player.call("sit_on_bench_seat", seat, _get_bench_sprite_center_y(), self))
	):
		_refresh_visuals()
		_notify_player_candidate_changed(player)
		return true

	seat.release_player(player)
	_refresh_visuals()
	return false


func get_interaction_action(_actor: Node) -> StringName:
	return interaction_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(actor: Node) -> String:
	if get_player_seated_seat(actor) != null:
		return "Stand"
	var free_count := get_free_seat_count()
	if free_count <= 0:
		return "Bench Full"
	return "Sit (%d/3)" % free_count


func set_interaction_focused(_actor: Node, focused: bool) -> void:
	_interaction_focused = focused
	_refresh_visuals()


func _get_bench_sprite_center_y() -> float:
	if bench_visual != null:
		var sprite := bench_visual.get_node_or_null("Sprite2D") as Node2D
		if sprite != null:
			return sprite.global_position.y
		return bench_visual.global_position.y - 50.0
	return global_position.y - 33.0


func _on_seat_occupancy_changed(seat: NpcBenchRestSeat) -> void:
	seat_occupancy_changed.emit(seat.seat_index, seat.is_occupied(), seat.get_occupant_id())
	if not is_inside_tree():
		return
	for player in _nearby_players:
		_notify_player_candidate_changed(player)
	_update_processing_state()
	_refresh_visuals()


func _on_sit_area_body_entered(body: Node2D) -> void:
	if body == null or not body.is_in_group(String(player_group)):
		return
	if not _nearby_players.has(body):
		_nearby_players.append(body)
	if body.has_method("register_interaction_candidate"):
		body.call("register_interaction_candidate", self)
	_update_processing_state()
	_refresh_visuals()


func _on_sit_area_body_exited(body: Node2D) -> void:
	_nearby_players.erase(body)
	if body != null and body.has_method("unregister_interaction_candidate"):
		body.call("unregister_interaction_candidate", self)
	_update_processing_state()
	_refresh_visuals()


func _notify_player_candidate_changed(player: Node) -> void:
	if player != null and is_instance_valid(player) and player.has_method("refresh_interaction_candidate"):
		player.call("refresh_interaction_candidate", self)


func _update_processing_state() -> void:
	var should_process := not _nearby_players.is_empty() or get_occupied_seat_count() > 0
	set_process(should_process)


func _refresh_visuals() -> void:
	_prune_invalid_players()
	var seats := get_seats()
	var nearest_free_index := -1
	var any_player_seated := false
	for player in _nearby_players:
		if get_player_seated_seat(player) != null:
			any_player_seated = true
			break
	if not _nearby_players.is_empty() and not any_player_seated:
		var nearest := find_nearest_free_seat(_nearby_players[0].global_position.x)
		if nearest != null:
			nearest_free_index = nearest.seat_index

	var occupied_mask := 0
	for seat in seats:
		if seat.is_occupied():
			occupied_mask |= (1 << seat.seat_index)

	var player_near := not _nearby_players.is_empty()
	var show_markers := player_near or _interaction_focused or occupied_mask != 0

	if seat_indicators_root != null:
		seat_indicators_root.visible = show_markers
		for seat in seats:
			var marker := seat_indicators_root.get_node_or_null("Seat%d" % seat.seat_index) as Node2D
			if marker == null:
				continue
			var fill := marker.get_node_or_null("Fill") as Polygon2D
			if fill == null:
				continue
			if seat.is_occupied():
				fill.color = Color(0.92, 0.28, 0.22, 0.95)
			elif seat.seat_index == nearest_free_index and player_near:
				fill.color = Color(0.98, 0.85, 0.28, 0.95)
			else:
				fill.color = Color(0.45, 0.78, 0.45, 0.8)

	if prompt_label != null:
		var free_count := seats.size() - _bit_count(occupied_mask)
		if any_player_seated:
			prompt_label.visible = true
			prompt_label.text = "C: Stand"
		elif player_near and free_count <= 0:
			prompt_label.visible = true
			prompt_label.text = "Bench Full (3/3)"
		elif _interaction_focused and player_near:
			prompt_label.visible = true
			prompt_label.text = "C: Sit (%d/3)" % free_count
		else:
			prompt_label.visible = false

	if occupied_mask != _last_occupied_mask or nearest_free_index != _last_nearest_free_index:
		_last_occupied_mask = occupied_mask
		_last_nearest_free_index = nearest_free_index
		for player in _nearby_players:
			_notify_player_candidate_changed(player)


func _prune_invalid_players() -> void:
	for i in range(_nearby_players.size() - 1, -1, -1):
		var player := _nearby_players[i]
		if player == null or not is_instance_valid(player):
			_nearby_players.remove_at(i)


static func _bit_count(mask: int) -> int:
	var count := 0
	var v := mask
	while v != 0:
		count += v & 1
		v >>= 1
	return count
