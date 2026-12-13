extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	var yard := load("res://scenes/testscenes/realtest1.tscn").instantiate() as Node2D
	root.add_child(yard)
	current_scene = yard
	await process_frame
	await process_frame

	var house := yard.get_node_or_null("HouseExterior") as Sprite2D
	var bell := yard.get_node_or_null("MonsterBell") as Node2D
	var dummy := yard.get_node_or_null("PracticeDummy") as Node2D
	var dad_spot := yard.get_node_or_null("DadTrainingSpot") as Node2D
	var bench := yard.get_node_or_null("OutsideRestSpot") as NpcBenchRestSpot
	var player := yard.get_node_or_null("Player") as Player
	var sim := root.get_node_or_null("NpcWorldSimulation")

	_expect(house != null and bell != null and dummy != null and dad_spot != null and bench != null and player != null, "required yard nodes exist")
	if house == null or bell == null or dummy == null or dad_spot == null or bench == null or player == null:
		_finish(yard)
		return

	# 1. Verify house is unobstructed horizontally.
	var house_half_w := house.texture.get_size().x * 0.5 * house.scale.x
	var house_left := house.global_position.x - house_half_w
	var house_right := house.global_position.x + house_half_w
	_expect(bell.global_position.x < dummy.global_position.x - 400.0, "MonsterBell is moved well left near the bush, clear of the scarecrow")
	_expect(dummy.global_position.x < house_left - 40.0, "PracticeDummy is well left of HouseExterior")
	_expect(dad_spot.global_position.x < house_left, "DadTrainingSpot is left of HouseExterior")
	_expect(bench.global_position.x - 71.0 > house_right + 20.0, "Bench sits cleanly right of HouseExterior")

	# 2. Verify bench is divided into 3 independent Rest seats.
	var seats := bench.get_seats()
	_expect(seats.size() == 3, "bench has 3 seat rest spots")
	_expect(not bench.is_in_group("npc_casual_spot"), "bench root is not a single casual spot")
	for seat in seats:
		_expect(seat.is_in_group("npc_casual_spot"), "each seat registers as an npc_casual_spot")
		_expect(seat.reservation_capacity == 1, "each seat has capacity 1")
		_expect(seat.activity_state_name == &"Rest", "each seat serves Rest")
		_expect(not seat.is_occupied(), "each seat starts unoccupied")

	# 3. Player approaches from left, center, and right and sits on nearest seat.
	var probe_offsets := [
		{"offset_x": -52.0, "expected_index": 0},
		{"offset_x": -2.0, "expected_index": 1},
		{"offset_x": 52.0, "expected_index": 2},
	]
	for probe in probe_offsets:
		player.global_position = Vector2(bench.global_position.x + float(probe["offset_x"]), 385.0)
		player.velocity = Vector2.ZERO
		await physics_frame
		await process_frame
		_expect(bench.can_interact(player), "player can interact with bench at offset %s" % probe["offset_x"])
		var sat := bench.interact(player)
		_expect(sat, "player successfully sits via interact at offset %s" % probe["offset_x"])
		await process_frame
		var expected_index := int(probe["expected_index"])
		_expect(player.is_sitting_on_bench(), "player enters Sit state")
		_expect(player.sit_sprite != null and player.sit_sprite.visible, "SitSprite becomes visible while seated")
		_expect(bench.is_seat_occupied(expected_index), "chosen seat %d is marked occupied" % expected_index)
		_expect(bench.get_free_seat_count() == 2, "two seats remain free while player sits")
		_expect(absf(player.global_position.x - seats[expected_index].global_position.x) < 0.5, "player snaps to seat %d x position" % expected_index)

		var dummy_npc := Node2D.new()
		dummy_npc.name = "ProbeNpc"
		_expect(not seats[expected_index].can_serve_npc_casual_activity(dummy_npc, &"Rest"), "NPC cannot take player-occupied seat %d" % expected_index)
		var other_index := (expected_index + 1) % 3
		_expect(seats[other_index].can_serve_npc_casual_activity(dummy_npc, &"Rest"), "other bench seat %d stays open for NPCs" % other_index)
		dummy_npc.free()

		# Stand up via bench toggle.
		var stood := bench.interact(player)
		_expect(stood, "interacting again stands player up")
		await process_frame
		_expect(not player.is_sitting_on_bench(), "player leaves Sit state")
		_expect(not bench.is_seat_occupied(expected_index), "seat %d is unmarked when player stands up" % expected_index)
		_expect(bench.get_free_seat_count() == 3, "all 3 seats are free again")

	# 4. NPC reservation on nearest seat causes player to pick next nearest unoccupied seat.
	if sim != null:
		var claim0: Dictionary = sim.call("try_claim_spot", &"mom", "test_bench_session_0", seats[0].get_persistent_spot_id(), &"activity")
		_expect(bool(claim0.get("accepted", false)), "NPC can reserve LeftSeat")
		player.global_position = Vector2(seats[0].global_position.x, 385.0)
		await physics_frame
		await process_frame
		_expect(bench.is_seat_occupied(0), "reserved LeftSeat counts as occupied")
		_expect(bench.interact(player), "player can still sit when LeftSeat is taken")
		await process_frame
		_expect(bench.is_seat_occupied(1), "player takes CenterSeat (nearest free) instead of occupied LeftSeat")
		player.stand_up_from_bench()
		await process_frame

		# Reserve remaining 2 seats too -> bench full!
		var claim1: Dictionary = sim.call("try_claim_spot", &"dad", "test_bench_session_1", seats[1].get_persistent_spot_id(), &"activity")
		var claim2: Dictionary = sim.call("try_claim_spot", &"maid", "test_bench_session_2", seats[2].get_persistent_spot_id(), &"activity")
		_expect(bool(claim1.get("accepted", false)) and bool(claim2.get("accepted", false)), "other two seats reserve cleanly")
		_expect(bench.get_free_seat_count() == 0, "all 3 seats report occupied")
		_expect(not bench.can_interact(player), "player cannot sit when all 3 seats are occupied")

		sim.call("release_session_spot_reservations", &"mom", "test_bench_session_0")
		sim.call("release_session_spot_reservations", &"dad", "test_bench_session_1")
		sim.call("release_session_spot_reservations", &"maid", "test_bench_session_2")

	_finish(yard)


func _finish(yard: Node) -> void:
	if current_scene == yard:
		current_scene = null
	if yard != null and is_instance_valid(yard):
		yard.free()
	await process_frame
	await process_frame
	if failures.is_empty():
		print("BENCH_THREE_SEATS_RUNTIME_OK")
		quit(0)
	else:
		quit(1)
