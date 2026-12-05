class_name NpcBenchRestSeat extends NpcCasualSpot

signal occupancy_changed(seat: NpcBenchRestSeat)

@export_group("Bench Seat")
@export_range(0, 2, 1) var seat_index: int = 0
@export var seat_name: StringName = &"seat"

var occupied_by_player: Node2D = null


func _ready() -> void:
	var bench := get_parent()
	if bench != null and bench.has_method("configure_seat"):
		bench.call("configure_seat", self)
	reservation_capacity = 1
	activity_state_name = &"Rest"
	super._ready()


func get_persistent_spot_id() -> StringName:
	if spot_id != &"":
		return spot_id
	var bench := get_parent()
	if bench != null and bench.has_method("get_seat_spot_id"):
		var derived := StringName(String(bench.call("get_seat_spot_id", seat_index, seat_name)))
		if derived != &"":
			return derived
	return super.get_persistent_spot_id()


func is_occupied_by_player() -> bool:
	if occupied_by_player == null:
		return false
	if not is_instance_valid(occupied_by_player) or not occupied_by_player.is_inside_tree():
		occupied_by_player = null
		return false
	return true


func is_reserved_by_npc() -> bool:
	if not is_inside_tree():
		return false
	var effective_spot_id := get_persistent_spot_id()
	if effective_spot_id == &"":
		return false
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if simulator == null or not simulator.has_method("get_spot_reservations"):
		return false
	var reservations: Array = simulator.call("get_spot_reservations", effective_spot_id)
	return not reservations.is_empty()


func is_occupied() -> bool:
	return is_occupied_by_player() or is_reserved_by_npc()


func get_occupant_id() -> StringName:
	if is_occupied_by_player():
		return &"player"
	if not is_inside_tree():
		return &""
	var effective_spot_id := get_persistent_spot_id()
	var simulator := get_node_or_null("/root/NpcWorldSimulation")
	if effective_spot_id != &"" and simulator != null and simulator.has_method("get_spot_reservations"):
		var reservations: Array = simulator.call("get_spot_reservations", effective_spot_id)
		for reservation in reservations:
			if reservation is Dictionary:
				var npc_id := String(reservation.get("npc_id", "")).strip_edges()
				if not npc_id.is_empty():
					return StringName(npc_id)
	return &""


func occupy_by_player(player: Node2D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if is_occupied_by_player():
		return occupied_by_player == player
	if is_reserved_by_npc():
		return false
	occupied_by_player = player
	_emit_occupancy_changed()
	return true


func release_player(player: Node2D = null) -> void:
	if occupied_by_player == null:
		return
	if player != null and occupied_by_player != player:
		return
	occupied_by_player = null
	_emit_occupancy_changed()


func can_serve_npc_casual_activity(
	npc_node: Node2D,
	requested_state_name: StringName
) -> bool:
	if is_occupied_by_player():
		return false
	return super.can_serve_npc_casual_activity(npc_node, requested_state_name)


func get_bench_sprite_center_y() -> float:
	var bench := get_parent()
	if bench != null and bench.has_method("_get_bench_sprite_center_y"):
		return float(bench.call("_get_bench_sprite_center_y"))
	return global_position.y - 33.0


func _emit_occupancy_changed() -> void:
	occupancy_changed.emit(self)
	var bench := get_parent()
	if bench != null and bench.has_method("_on_seat_occupancy_changed"):
		bench.call("_on_seat_occupancy_changed", self)
