extends SceneTree

const REALTEST1_SCENE := "res://scenes/testscenes/realtest1.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"
const REALTEST2_SCENE := "res://scenes/testscenes/realtest2.tscn"
const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"

var _failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var routes := root.get_node_or_null("NpcSceneRoutes")
	_expect(routes != null, "NpcSceneRoutes autoload is present")
	if routes != null:
		_test_route_planning(routes)
		_test_edge_doors_and_scenes(routes)
	_test_ambient_audio_scenes()
	await _test_live_edge_transitions()
	_finish()


func _test_route_planning(routes: Node) -> void:
	var to_jungle := routes.call("plan_route", REALTEST1_SCENE, PATH_TO_JUNGLE_SCENE, &"mom") as Dictionary
	_expect(bool(to_jungle.get("accepted", false)) and int(to_jungle.get("hop_count", -1)) == 1, "Mom can route from realtest1 to path_to_jungle in 1 hop")

	var from_jungle := routes.call("plan_route", PATH_TO_JUNGLE_SCENE, REALTEST1_SCENE, &"dad") as Dictionary
	_expect(bool(from_jungle.get("accepted", false)) and int(from_jungle.get("hop_count", -1)) == 1, "Dad can route from path_to_jungle to realtest1 in 1 hop")

	var to_rt2 := routes.call("plan_route", REALTEST1_SCENE, REALTEST2_SCENE, &"maid") as Dictionary
	_expect(bool(to_rt2.get("accepted", false)) and int(to_rt2.get("hop_count", -1)) == 1, "Maid can route from realtest1 to realtest2 in 1 hop")

	var from_rt2 := routes.call("plan_route", REALTEST2_SCENE, REALTEST1_SCENE, &"bob") as Dictionary
	_expect(bool(from_rt2.get("accepted", false)) and int(from_rt2.get("hop_count", -1)) == 1, "Bob can route from realtest2 to realtest1 in 1 hop")

	var cross_village := routes.call("plan_route", PATH_TO_JUNGLE_SCENE, REALTEST2_SCENE, &"mom") as Dictionary
	_expect(
		bool(cross_village.get("accepted", false)) and int(cross_village.get("hop_count", -1)) == 2,
		"Cross-village route from path_to_jungle to realtest2 spans 2 hops through realtest1"
	)

	var home_to_rt2 := routes.call("plan_route", REALHOMETEST_SCENE, REALTEST2_SCENE, &"mom") as Dictionary
	_expect(
		bool(home_to_rt2.get("accepted", false)) and int(home_to_rt2.get("hop_count", -1)) == 2,
		"Route from realhometest to realtest2 spans 2 hops through realtest1"
	)


func _test_edge_doors_and_scenes(_routes: Node) -> void:
	var rt1 := _instantiate(REALTEST1_SCENE)
	var jungle := _instantiate(PATH_TO_JUNGLE_SCENE)
	var rt2 := _instantiate(REALTEST2_SCENE)
	if rt1 == null or jungle == null or rt2 == null:
		return

	# Check open-space consistency (HandmadeBackground, ground, Player/Camera2D, CharacterStatsOverlay, NpcLocationScene)
	for pair in [
		["realtest1", rt1, REALTEST1_SCENE],
		["path_to_jungle", jungle, PATH_TO_JUNGLE_SCENE],
		["realtest2", rt2, REALTEST2_SCENE],
	]:
		var label: String = pair[0]
		var scene_node: Node = pair[1]
		var expected_path: String = pair[2]
		_expect(scene_node.get_node_or_null("HandmadeBackground") != null, "%s has HandmadeBackground" % label)
		_expect(scene_node.get_node_or_null("ground") is TileMapLayer, "%s has ground TileMapLayer" % label)
		_expect(scene_node.get_node_or_null("Player/Camera2D") is Camera2D, "%s has Player/Camera2D" % label)
		_expect(scene_node.get_node_or_null("CharacterStatsOverlay") != null, "%s has CharacterStatsOverlay" % label)
		var loc := scene_node.get_node_or_null("NpcLocationScene")
		_expect(loc != null and String(loc.get("scene_path")) == expected_path, "%s NpcLocationScene tracks %s" % [label, expected_path])

	# Check edge doors & auto_trigger_for_player
	var rt1_to_jungle := rt1.get_node_or_null("PathToJungleEdgeDoor") as NpcTravelDoor
	var rt1_to_rt2 := rt1.get_node_or_null("RealTest2EdgeDoor") as NpcTravelDoor
	var jungle_to_rt1 := jungle.get_node_or_null("RealTest1EdgeDoor") as NpcTravelDoor
	var rt2_to_rt1 := rt2.get_node_or_null("RealTest1EdgeDoor") as NpcTravelDoor

	_expect(rt1_to_jungle != null and rt1_to_jungle.auto_trigger_for_player, "realtest1 left edge door auto-triggers for player")
	_expect(rt1_to_rt2 != null and rt1_to_rt2.auto_trigger_for_player, "realtest1 right edge door auto-triggers for player")
	_expect(jungle_to_rt1 != null and jungle_to_rt1.auto_trigger_for_player, "path_to_jungle right edge door auto-triggers for player")
	_expect(rt2_to_rt1 != null and rt2_to_rt1.auto_trigger_for_player, "realtest2 left edge door auto-triggers for player")

	# Check spawn alignment with route edges
	var spawn_in_jungle := jungle.get_node_or_null("PlayerSpawnFromRealTest1") as Node2D
	var spawn_in_rt1_from_jungle := rt1.get_node_or_null("PlayerSpawnFromPathToJungle") as Node2D
	var spawn_in_rt2 := rt2.get_node_or_null("PlayerSpawnFromRealTest1") as Node2D
	var spawn_in_rt1_from_rt2 := rt1.get_node_or_null("PlayerSpawnFromRealTest2") as Node2D

	_expect(
		rt1_to_jungle != null and rt1_to_jungle.route_edge != null and spawn_in_jungle != null
		and rt1_to_jungle.route_edge.target_arrival_position == spawn_in_jungle.position,
		"realtest1 -> path_to_jungle edge arrival matches PlayerSpawnFromRealTest1"
	)
	_expect(
		jungle_to_rt1 != null and jungle_to_rt1.route_edge != null and spawn_in_rt1_from_jungle != null
		and jungle_to_rt1.route_edge.target_arrival_position == spawn_in_rt1_from_jungle.position,
		"path_to_jungle -> realtest1 edge arrival matches PlayerSpawnFromPathToJungle"
	)
	_expect(
		rt1_to_rt2 != null and rt1_to_rt2.route_edge != null and spawn_in_rt2 != null
		and rt1_to_rt2.route_edge.target_arrival_position == spawn_in_rt2.position,
		"realtest1 -> realtest2 edge arrival matches PlayerSpawnFromRealTest1"
	)
	_expect(
		rt2_to_rt1 != null and rt2_to_rt1.route_edge != null and spawn_in_rt1_from_rt2 != null
		and rt2_to_rt1.route_edge.target_arrival_position == spawn_in_rt1_from_rt2.position,
		"realtest2 -> realtest1 edge arrival matches PlayerSpawnFromRealTest2"
	)

	# Check 6 spots (3N / 3S) in path_to_jungle
	for spot_name in [
		"JungleNorthForageWorkSpot",
		"JungleNorthLookoutRestSpot",
		"JungleNorthCanopyRecreationSpot",
		"JungleSouthTimberWorkSpot",
		"JungleSouthCampRestSpot",
		"JungleSouthGroveRecreationSpot",
	]:
		_expect(jungle.get_node_or_null(spot_name) != null, "path_to_jungle contains authored spot %s" % spot_name)

	# Check spots and neighbor doors in realtest2
	for node_name in [
		"Neighbor2Door",
		"Neighbor3Door",
		"TransitWestBenchRestSpot",
		"TransitCentralMarketWorkSpot",
		"TransitPlazaRecreationSpot",
		"TransitEastBenchRestSpot",
		"TransitEastCargoWorkSpot",
	]:
		_expect(rt2.get_node_or_null(node_name) != null, "realtest2 contains authored node %s" % node_name)

	rt1.free()
	jungle.free()
	rt2.free()


func _test_ambient_audio_scenes() -> void:
	for audio_path in [
		"res://scenes/instances/morning_birds.tscn",
		"res://scenes/instances/night_crickets.tscn",
	]:
		var packed := load(audio_path) as PackedScene
		_expect(packed != null, "%s loads" % audio_path.get_file())
		if packed == null:
			continue
		var instance := packed.instantiate()
		var allowed: PackedStringArray = instance.get("allowed_scene_paths")
		_expect(allowed.has(PATH_TO_JUNGLE_SCENE), "%s allows path_to_jungle.tscn" % audio_path.get_file())
		_expect(allowed.has(REALTEST2_SCENE), "%s allows realtest2.tscn" % audio_path.get_file())
		instance.free()


func _test_live_edge_transitions() -> void:
	var loader := root.get_node_or_null("SceneLoader")
	if loader != null:
		loader.use_threaded_loading = false
		loader.show_loading_overlay = false
	var err := change_scene_to_file(REALTEST1_SCENE)
	_expect(err == OK, "loads realtest1 as active scene")
	for _i in range(6):
		await process_frame

	# 1. Trigger left edge of realtest1 -> path_to_jungle
	var rt1 := current_scene
	var left_door := rt1.get_node_or_null("PathToJungleEdgeDoor") as NpcTravelDoor if rt1 != null else null
	var player := rt1.get_node_or_null("Player") as Node2D if rt1 != null else null
	_expect(left_door != null and player != null, "realtest1 has PathToJungleEdgeDoor and Player")
	if left_door != null and player != null:
		left_door._on_body_entered(player)
		for _i in range(6):
			await process_frame
		_expect(
			current_scene != null and current_scene.scene_file_path == PATH_TO_JUNGLE_SCENE,
			"reaching left edge of realtest1 transitions player to path_to_jungle"
		)

	# 2. Trigger right edge of path_to_jungle -> realtest1
	var jungle := current_scene
	var jungle_return_door := jungle.get_node_or_null("RealTest1EdgeDoor") as NpcTravelDoor if jungle != null else null
	var jungle_player := jungle.get_node_or_null("Player") as Node2D if jungle != null else null
	if jungle_return_door != null and jungle_player != null:
		jungle_return_door._on_body_entered(jungle_player)
		for _i in range(6):
			await process_frame
		_expect(
			current_scene != null and current_scene.scene_file_path == REALTEST1_SCENE,
			"reaching right edge of path_to_jungle transitions player back to realtest1"
		)

	# 3. Trigger right edge of realtest1 -> realtest2
	rt1 = current_scene
	var right_door := rt1.get_node_or_null("RealTest2EdgeDoor") as NpcTravelDoor if rt1 != null else null
	player = rt1.get_node_or_null("Player") as Node2D if rt1 != null else null
	if right_door != null and player != null:
		right_door._on_body_entered(player)
		for _i in range(6):
			await process_frame
		_expect(
			current_scene != null and current_scene.scene_file_path == REALTEST2_SCENE,
			"reaching right edge of realtest1 transitions player to realtest2"
		)

	# 4. Trigger left edge of realtest2 -> realtest1
	var rt2 := current_scene
	var rt2_return_door := rt2.get_node_or_null("RealTest1EdgeDoor") as NpcTravelDoor if rt2 != null else null
	var rt2_player := rt2.get_node_or_null("Player") as Node2D if rt2 != null else null
	if rt2_return_door != null and rt2_player != null:
		rt2_return_door._on_body_entered(rt2_player)
		for _i in range(6):
			await process_frame
		_expect(
			current_scene != null and current_scene.scene_file_path == REALTEST1_SCENE,
			"reaching left edge of realtest2 transitions player back to realtest1"
		)


func _instantiate(path: String) -> Node:
	var packed := load(path) as PackedScene
	_expect(packed != null, "%s loads" % path)
	if packed == null:
		return null
	var instance := packed.instantiate()
	_expect(instance != null, "%s instantiates" % path)
	return instance


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("NEW_VILLAGE_SCENES_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)
