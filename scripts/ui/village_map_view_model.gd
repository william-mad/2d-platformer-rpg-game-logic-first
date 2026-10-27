class_name VillageMapViewModel extends RefCounted

const Identity = preload("res://scripts/systems/npc_identity.gd")

const PLAYER_ID := "__player__"

const CHARACTER_ACCENTS := {
	"__player__": Color(0.76, 0.38, 0.25, 1.0),
	"mom": Color(0.72, 0.31, 0.40, 1.0),
	"dad": Color(0.24, 0.40, 0.56, 1.0),
	"maid": Color(0.25, 0.48, 0.42, 1.0),
	"bob": Color(0.62, 0.44, 0.16, 1.0),
}
const DEFAULT_CHARACTER_ACCENT := Color(0.42, 0.48, 0.36, 1.0)

const MAP_NODES: Array[Dictionary] = [
	{
		"node_id": "1",
		"index": 1,
		"title": "REALHOMETEST",
		"short_title": "REALHOMETEST",
		"subtitle": "Family Home",
		"zone_type": "residential",
		"zone_label": "Household Interior",
		"primary_scene_path": "res://scenes/testscenes/realhometest.tscn",
		"scene_paths": [
			"res://scenes/testscenes/realhometest.tscn",
			"res://scenes/testscenes/mom_bedroom.tscn",
			"res://scenes/simulated/maid_room.tscn",
			"res://scenes/levels/home 1.tscn",
		],
		"authored_spots": 3,
		"spot_summary": "3 Spots (Dining/Kitchen, Mom's Bedroom, Maid's Room)",
		"rect": Rect2(94.0, 102.0, 68.0, 50.0),
		"pins": [
			Vector2(110.0, 89.0),
			Vector2(128.0, 89.0),
			Vector2(146.0, 89.0),
		],
		"pin_anchor": "top",
	},
	{
		"node_id": "2",
		"index": 2,
		"title": "REALTEST",
		"short_title": "REALTEST",
		"subtitle": "Exterior Road",
		"zone_type": "road",
		"zone_label": "Exterior Road",
		"primary_scene_path": "res://scenes/testscenes/realtest1.tscn",
		"scene_paths": [
			"res://scenes/testscenes/realtest1.tscn",
			"res://scenes/levels/level_1.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "Exterior Road • YardSpots & Underground Exit",
		"rect": Rect2(96.0, 166.0, 132.0, 56.0),
		"pins": [],
		"pin_anchor": "none",
	},
	{
		"node_id": "3",
		"index": 3,
		"title": "NEIGHBOR 1",
		"short_title": "NEIGHBOR 1",
		"subtitle": "Dad's Workplace",
		"zone_type": "residential",
		"zone_label": "Neighbor 1 • Simulated Workplace",
		"primary_scene_path": "res://scenes/simulated/dad_workplace.tscn",
		"scene_paths": [
			"res://scenes/simulated/dad_workplace.tscn",
			"res://scenes/testscenes/neighbor_1.tscn",
			"res://scenes/neighbor_1.tscn",
		],
		"authored_spots": 2,
		"spot_summary": "2 Spots • Dad's Simulated Workplace",
		"rect": Rect2(166.0, 102.0, 64.0, 50.0),
		"pins": [
			Vector2(186.0, 89.0),
			Vector2(210.0, 89.0),
		],
		"pin_anchor": "top",
	},
	{
		"node_id": "4",
		"index": 4,
		"title": "REALTEST 2",
		"short_title": "REALTEST 2",
		"subtitle": "Exterior Road",
		"zone_type": "road",
		"zone_label": "Exterior Road • Transit Street",
		"primary_scene_path": "res://scenes/testscenes/realtest2.tscn",
		"scene_paths": [
			"res://scenes/testscenes/realtest2.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "Transit Street • 5 Street Routine Spots",
		"rect": Rect2(236.0, 166.0, 96.0, 56.0),
		"pins": [],
		"pin_anchor": "none",
	},
	{
		"node_id": "5",
		"index": 5,
		"title": "PATH TO JUNGLE",
		"short_title": "PATH TO JUNGLE",
		"subtitle": "Natural Zone",
		"zone_type": "natural",
		"zone_label": "Natural Zone",
		"primary_scene_path": "res://scenes/testscenes/path_to_jungle.tscn",
		"scene_paths": [
			"res://scenes/testscenes/path_to_jungle.tscn",
		],
		"authored_spots": 6,
		"spot_summary": "6 Spots [3N / 3S] • Jungle Exit",
		"rect": Rect2(6.0, 166.0, 82.0, 56.0),
		"pins": [
			Vector2(24.0, 153.0),
			Vector2(47.0, 153.0),
			Vector2(70.0, 153.0),
			Vector2(24.0, 235.0),
			Vector2(47.0, 235.0),
			Vector2(70.0, 235.0),
		],
		"pin_anchor": "top_bottom",
	},
	{
		"node_id": "6",
		"index": 6,
		"title": "NEIGHBOR 2",
		"short_title": "NEIGHBOR 2",
		"subtitle": "Cottage",
		"zone_type": "residential",
		"zone_label": "Residential Cottage",
		"primary_scene_path": "res://scenes/testscenes/neighbor_2.tscn",
		"scene_paths": [
			"res://scenes/testscenes/neighbor_2.tscn",
			"res://scenes/neighbor_2.tscn",
		],
		"authored_spots": 1,
		"spot_summary": "1 Spot",
		"rect": Rect2(236.0, 102.0, 46.0, 50.0),
		"pins": [
			Vector2(259.0, 89.0),
		],
		"pin_anchor": "top",
	},
	{
		"node_id": "7",
		"index": 7,
		"title": "NEIGHBOR 3",
		"short_title": "NEIGHBOR 3",
		"subtitle": "Townhouse",
		"zone_type": "residential",
		"zone_label": "Residential Townhouse",
		"primary_scene_path": "res://scenes/testscenes/neighbor_3.tscn",
		"scene_paths": [
			"res://scenes/testscenes/neighbor_3.tscn",
			"res://scenes/neighbor_3.tscn",
		],
		"authored_spots": 2,
		"spot_summary": "2 Spots",
		"rect": Rect2(286.0, 102.0, 46.0, 50.0),
		"pins": [
			Vector2(300.0, 89.0),
			Vector2(318.0, 89.0),
		],
		"pin_anchor": "top",
	},
	{
		"node_id": "8",
		"index": 8,
		"title": "VILLAGE SQUARE",
		"short_title": "VILLAGE SQ.",
		"subtitle": "Civic Hub",
		"zone_type": "civic",
		"zone_label": "Civic Hub • Central Junction",
		"primary_scene_path": "res://scenes/village_square.tscn",
		"scene_paths": [
			"res://scenes/village_square.tscn",
			"res://scenes/testscenes/village_square.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "Central Junction",
		"rect": Rect2(340.0, 166.0, 86.0, 56.0),
		"pins": [],
		"pin_anchor": "none",
	},
	{
		"node_id": "9",
		"index": 9,
		"title": "MAIN SQUARE",
		"short_title": "MAIN SQUARE",
		"subtitle": "Civic Hub",
		"zone_type": "civic",
		"zone_label": "Civic Hub",
		"primary_scene_path": "res://scenes/main_square.tscn",
		"scene_paths": [
			"res://scenes/main_square.tscn",
			"res://scenes/testscenes/main_square.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "Civic Hub",
		"rect": Rect2(340.0, 102.0, 86.0, 50.0),
		"pins": [],
		"pin_anchor": "none",
	},
	{
		"node_id": "10",
		"index": 10,
		"title": "STORE 1",
		"short_title": "STORE 1",
		"subtitle": "Storefront",
		"zone_type": "commercial",
		"zone_label": "Storefront",
		"primary_scene_path": "res://scenes/store_1.tscn",
		"scene_paths": [
			"res://scenes/store_1.tscn",
			"res://scenes/testscenes/store_1.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "Storefront",
		"rect": Rect2(336.0, 52.0, 43.0, 38.0),
		"pins": [],
		"pin_anchor": "none",
	},
	{
		"node_id": "11",
		"index": 11,
		"title": "INN",
		"short_title": "INN",
		"subtitle": "Inn (1F)",
		"zone_type": "commercial",
		"zone_label": "Inn (1F)",
		"primary_scene_path": "res://scenes/inn.tscn",
		"scene_paths": [
			"res://scenes/inn.tscn",
			"res://scenes/testscenes/inn.tscn",
		],
		"authored_spots": 2,
		"spot_summary": "2 Spots",
		"rect": Rect2(383.0, 52.0, 43.0, 38.0),
		"pins": [
			Vector2(436.0, 63.0),
			Vector2(436.0, 79.0),
		],
		"pin_anchor": "right",
	},
	{
		"node_id": "12",
		"index": 12,
		"title": "INN 2 (2F)",
		"short_title": "INN 2 (2F)",
		"subtitle": "Upper Floor",
		"zone_type": "commercial",
		"zone_label": "Inn 2 (2F)",
		"primary_scene_path": "res://scenes/inn_2.tscn",
		"scene_paths": [
			"res://scenes/inn_2.tscn",
			"res://scenes/testscenes/inn_2.tscn",
		],
		"authored_spots": 2,
		"spot_summary": "2 Spots",
		"rect": Rect2(374.0, 12.0, 56.0, 30.0),
		"pins": [
			Vector2(393.0, 4.0),
			Vector2(411.0, 4.0),
		],
		"pin_anchor": "top",
	},
	{
		"node_id": "13",
		"index": 13,
		"title": "POND",
		"short_title": "POND",
		"subtitle": "Natural Zone",
		"zone_type": "natural",
		"zone_label": "Natural Zone • Mountain Exit",
		"primary_scene_path": "res://scenes/pond.tscn",
		"scene_paths": [
			"res://scenes/pond.tscn",
			"res://scenes/testscenes/pond.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "Mountain Exit",
		"rect": Rect2(436.0, 102.0, 82.0, 50.0),
		"pins": [],
		"pin_anchor": "none",
	},
	{
		"node_id": "14",
		"index": 14,
		"title": "ROAD PATH",
		"short_title": "ROAD PATH",
		"subtitle": "Exterior Road",
		"zone_type": "road",
		"zone_label": "Exterior Road • City Road Exit",
		"primary_scene_path": "res://scenes/road_path.tscn",
		"scene_paths": [
			"res://scenes/road_path.tscn",
			"res://scenes/testscenes/road_path.tscn",
		],
		"authored_spots": 0,
		"spot_summary": "City Road Exit",
		"rect": Rect2(436.0, 166.0, 82.0, 56.0),
		"pins": [],
		"pin_anchor": "none",
	},
]

const CORRIDORS: Array[Dictionary] = [
	{"from": "5", "to": "2", "from_point": Vector2(88.0, 194.0), "to_point": Vector2(96.0, 194.0)},
	{"from": "1", "to": "2", "from_point": Vector2(128.0, 152.0), "to_point": Vector2(128.0, 166.0)},
	{"from": "3", "to": "2", "from_point": Vector2(198.0, 152.0), "to_point": Vector2(198.0, 166.0)},
	{"from": "2", "to": "4", "from_point": Vector2(228.0, 194.0), "to_point": Vector2(236.0, 194.0)},
	{"from": "6", "to": "4", "from_point": Vector2(259.0, 152.0), "to_point": Vector2(259.0, 166.0)},
	{"from": "7", "to": "4", "from_point": Vector2(309.0, 152.0), "to_point": Vector2(309.0, 166.0)},
	{"from": "4", "to": "8", "from_point": Vector2(332.0, 194.0), "to_point": Vector2(340.0, 194.0)},
	{"from": "9", "to": "8", "from_point": Vector2(383.0, 152.0), "to_point": Vector2(383.0, 166.0)},
	{"from": "10", "to": "9", "from_point": Vector2(357.0, 90.0), "to_point": Vector2(357.0, 102.0)},
	{"from": "11", "to": "9", "from_point": Vector2(404.0, 90.0), "to_point": Vector2(404.0, 102.0)},
	{"from": "12", "to": "11", "from_point": Vector2(404.0, 42.0), "to_point": Vector2(404.0, 52.0)},
	{"from": "9", "to": "13", "from_point": Vector2(426.0, 127.0), "to_point": Vector2(436.0, 127.0)},
	{"from": "8", "to": "14", "from_point": Vector2(426.0, 194.0), "to_point": Vector2(436.0, 194.0)},
	{"from": "13", "to": "14", "from_point": Vector2(477.0, 152.0), "to_point": Vector2(477.0, 166.0)},
]

const EXIT_MARKERS: Array[Dictionary] = [
	{
		"exit_id": "jungle",
		"label": "← JUNGLE",
		"from_node": "5",
		"line_from": Vector2(28.0, 166.0),
		"line_to": Vector2(28.0, 136.0),
		"badge_rect": Rect2(6.0, 118.0, 62.0, 17.0),
		"color": Color(0.28, 0.64, 0.44, 1.0),
	},
	{
		"exit_id": "underground",
		"label": "↓ UNDERGROUND",
		"from_node": "2",
		"line_from": Vector2(162.0, 222.0),
		"line_to": Vector2(162.0, 234.0),
		"badge_rect": Rect2(120.0, 234.0, 84.0, 17.0),
		"color": Color(0.68, 0.36, 0.64, 1.0),
	},
	{
		"exit_id": "mountain",
		"label": "↑ MOUNTAIN",
		"from_node": "13",
		"line_from": Vector2(477.0, 102.0),
		"line_to": Vector2(477.0, 82.0),
		"badge_rect": Rect2(441.0, 64.0, 72.0, 17.0),
		"color": Color(0.34, 0.58, 0.78, 1.0),
	},
	{
		"exit_id": "city_road",
		"label": "CITY ROAD →",
		"from_node": "14",
		"line_from": Vector2(477.0, 222.0),
		"line_to": Vector2(477.0, 234.0),
		"badge_rect": Rect2(441.0, 234.0, 74.0, 17.0),
		"color": Color(0.78, 0.56, 0.22, 1.0),
	},
]

var _locations: Object
var _world_simulation: Object
var _relationships: Object
var _player_runtime: Object
var _world_time: Object
var _scene_routes: Object
var _current_scene_path_override: String = ""

var _nodes_by_id: Dictionary = {}
var _characters: Array[Dictionary] = []
var _characters_by_id: Dictionary = {}
var _characters_by_node_id: Dictionary = {}
var _active_corridor_keys: Dictionary = {}
var _player_node_id: String = "2"
var _player_scene_path: String = ""


func _init() -> void:
	for node_def in MAP_NODES:
		_nodes_by_id[String(node_def["node_id"])] = node_def.duplicate(true)


func configure(
	locations: Object = null,
	world_simulation: Object = null,
	relationships: Object = null,
	player_runtime: Object = null,
	world_time: Object = null,
	scene_routes: Object = null
) -> void:
	_locations = locations
	_world_simulation = world_simulation
	_relationships = relationships
	_player_runtime = player_runtime
	_world_time = world_time
	_scene_routes = scene_routes
	refresh()


func set_current_scene_path_for_testing(scene_path: String) -> void:
	_current_scene_path_override = scene_path.strip_edges()


func refresh(scene_tree: SceneTree = null) -> void:
	if _locations != null and _locations.has_method("synchronize_live_records"):
		_locations.call("synchronize_live_records")

	_characters.clear()
	_characters_by_id.clear()
	_characters_by_node_id.clear()
	_active_corridor_keys.clear()
	for node_def in MAP_NODES:
		_characters_by_node_id[String(node_def["node_id"])] = []

	_player_scene_path = _resolve_player_scene_path(scene_tree)
	_player_node_id = resolve_node_id_for_scene_path(_player_scene_path)

	var player_entry := _build_player_entry(_player_scene_path, _player_node_id, scene_tree)
	_register_character_entry(player_entry)

	var records := _get_records_snapshot()
	var actor_ids: Array[String] = []
	for raw_id in records.keys():
		var clean_id := String(raw_id).strip_edges()
		if not clean_id.is_empty() and not Identity.is_player_id(clean_id):
			actor_ids.append(clean_id)
	actor_ids.sort()

	for actor_id in actor_ids:
		var record_val = records.get(actor_id, {})
		if not (record_val is Dictionary):
			continue
		var entry := _build_npc_entry(actor_id, record_val as Dictionary)
		_register_character_entry(entry)


func get_map_nodes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for node_def in MAP_NODES:
		var copy := node_def.duplicate(true)
		var node_id := String(copy["node_id"])
		copy["is_player_here"] = (node_id == _player_node_id)
		copy["is_playable"] = ResourceLoader.exists(String(copy["primary_scene_path"]), "PackedScene")
		var chars_here: Array = _characters_by_node_id.get(node_id, [])
		copy["character_count"] = chars_here.size()
		copy["active_spot_count"] = _count_active_spots_for_node(node_id, chars_here)
		result.append(copy)
	return result


func get_map_node(node_id: String) -> Dictionary:
	var clean_id := node_id.strip_edges()
	if not _nodes_by_id.has(clean_id):
		return {}
	var copy := (_nodes_by_id[clean_id] as Dictionary).duplicate(true)
	copy["is_player_here"] = (clean_id == _player_node_id)
	copy["is_playable"] = ResourceLoader.exists(String(copy["primary_scene_path"]), "PackedScene")
	var chars_here: Array = _characters_by_node_id.get(clean_id, [])
	copy["character_count"] = chars_here.size()
	copy["active_spot_count"] = _count_active_spots_for_node(clean_id, chars_here)
	return copy


func get_corridors() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for corridor in CORRIDORS:
		var copy := corridor.duplicate(true)
		var from_id := String(copy["from"])
		var to_id := String(copy["to"])
		copy["is_travelling"] = (
			_active_corridor_keys.has(_corridor_key(from_id, to_id))
		)
		result.append(copy)
	return result


func get_exit_markers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for marker in EXIT_MARKERS:
		result.append(marker.duplicate(true))
	return result


func get_all_characters() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _characters:
		result.append(entry.duplicate(true))
	return result


func get_character(actor_id: String) -> Dictionary:
	var clean_id := actor_id.strip_edges()
	if not _characters_by_id.has(clean_id):
		return {}
	return (_characters_by_id[clean_id] as Dictionary).duplicate(true)


func get_characters_in_node(node_id: String) -> Array[Dictionary]:
	var clean_id := node_id.strip_edges()
	var result: Array[Dictionary] = []
	var list: Array = _characters_by_node_id.get(clean_id, [])
	for item in list:
		if item is Dictionary:
			result.append((item as Dictionary).duplicate(true))
	return result


func get_player_node_id() -> String:
	return _player_node_id


func get_player_scene_path() -> String:
	return _player_scene_path


func get_world_clock_summary() -> String:
	if _world_time == null or not _world_time.has_method("get_snapshot"):
		return "Village 1"
	var snapshot = _world_time.call("get_snapshot")
	if not (snapshot is Dictionary):
		return "Village 1"
	var day := int(snapshot.get("day", 1))
	var formatted := String(snapshot.get("formatted_time", "")).strip_edges()
	if formatted.is_empty():
		var hours := float(snapshot.get("time_of_day_hours", snapshot.get("hour", 8.0)))
		var h := int(floor(hours)) % 24
		var m := int(round((hours - floor(hours)) * 60.0)) % 60
		formatted = "%02d:%02d" % [h, m]
	return "Day %d • %s" % [day, formatted]


func resolve_node_id_for_scene_path(scene_path: String) -> String:
	var clean_path := scene_path.strip_edges()
	if clean_path.is_empty():
		return "2"

	for node_def in MAP_NODES:
		var paths: Array = node_def.get("scene_paths", [])
		for candidate in paths:
			if String(candidate) == clean_path:
				return String(node_def["node_id"])

	# Check simulated location definitions if present in NpcWorldSimulation.
	var sim_defs := _get_simulated_location_definitions()
	for loc_key in sim_defs.keys():
		var def_obj = sim_defs[loc_key]
		if def_obj == null:
			continue
		var def_scene := String(def_obj.get("scene_path")) if def_obj is Object else ""
		if def_scene == clean_path:
			var loc_id := String(def_obj.get("location_id")) if def_obj is Object else String(loc_key)
			if loc_id.contains("dad_workplace") or loc_id.contains("neighbor_1"):
				return "3"
			if loc_id.contains("maid_room") or loc_id.contains("home"):
				return "1"
			var origins = def_obj.get("expected_origin_scene_paths") if def_obj is Object else []
			if origins is Array and not origins.is_empty():
				return resolve_node_id_for_scene_path(String(origins[0]))

	var base := clean_path.get_file().get_basename().to_lower()
	if base.contains("realhometest") or base.contains("mom_bedroom") or base.contains("maid_room") or base.contains("home"):
		return "1"
	if base == "realtest1" or base == "realtest" or base == "level_1":
		return "2"
	if base.contains("dad_workplace") or base.contains("neighbor_1") or base.contains("neighbor1"):
		return "3"
	if base.contains("realtest2"):
		return "4"
	if base.contains("path_to_jungle") or base.contains("jungle"):
		return "5"
	if base.contains("neighbor_2") or base.contains("neighbor2"):
		return "6"
	if base.contains("neighbor_3") or base.contains("neighbor3"):
		return "7"
	if base.contains("village_square"):
		return "8"
	if base.contains("main_square"):
		return "9"
	if base.contains("store_1") or base.contains("store1"):
		return "10"
	if base.contains("inn_2") or base.contains("inn2"):
		return "12"
	if base.contains("inn"):
		return "11"
	if base.contains("pond"):
		return "13"
	if base.contains("road_path"):
		return "14"
	return "2"


func format_sub_location_label(scene_path: String, node_id: String) -> String:
	var clean_path := scene_path.strip_edges()
	var base := clean_path.get_file().get_basename().to_lower()
	match base:
		"mom_bedroom":
			return "Mom's Bedroom"
		"maid_room":
			return "Maid's Room (Simulated)"
		"dad_workplace":
			return "Dad's Workplace (Simulated)"
		"realhometest":
			return "Main House Interior"
		"realtest1":
			return "Yard & Exterior Road"
		"realtest2":
			return "Transit Street"
		"path_to_jungle":
			return "Jungle Trail [3N / 3S]"
		"level_1":
			return "Companion Route / Underground"
	var node_info := (_nodes_by_id.get(node_id, {}) as Dictionary)
	return String(node_info.get("zone_label", "Village 1"))


func _resolve_player_scene_path(scene_tree: SceneTree) -> String:
	if not _current_scene_path_override.is_empty():
		return _current_scene_path_override
	if _locations != null:
		var active_path := String(_locations.get("active_scene_path") if _locations.get("active_scene_path") != null else "").strip_edges()
		if not active_path.is_empty():
			return active_path
		if _locations.has_method("get_current_scene_path"):
			var current_path := String(_locations.call("get_current_scene_path")).strip_edges()
			if not current_path.is_empty():
				return current_path
	if scene_tree != null and scene_tree.current_scene != null:
		var tree_path := String(scene_tree.current_scene.scene_file_path).strip_edges()
		if not tree_path.is_empty():
			return tree_path
	return "res://scenes/testscenes/realtest1.tscn"


func _build_player_entry(scene_path: String, node_id: String, scene_tree: SceneTree) -> Dictionary:
	var state_name := "Active"
	if scene_tree != null:
		var player := scene_tree.get_first_node_in_group("player")
		if player != null and is_instance_valid(player):
			var state_node = player.get("current_state")
			if state_node is Node:
				state_name = String((state_node as Node).name)
	var node_info: Dictionary = _nodes_by_id.get(node_id, {})
	var node_title := "[%s] %s" % [node_id, String(node_info.get("title", "REALTEST"))]
	var sub_loc := format_sub_location_label(scene_path, node_id)
	return {
		"actor_id": PLAYER_ID,
		"display_name": "Player",
		"subtitle": "You",
		"button_label": "YOU",
		"node_id": node_id,
		"node_title": node_title,
		"scene_path": scene_path,
		"sub_location_label": sub_loc,
		"is_player": true,
		"is_live": true,
		"is_simulated_location": false,
		"is_companion": false,
		"is_travelling": false,
		"target_node_id": "",
		"target_scene_path": "",
		"state_name": state_name,
		"spot_id": "",
		"status_badge": "PLAYER • LIVE",
		"activity_summary": "Current Location: %s (%s)" % [node_title, sub_loc],
		"is_known_to_player": false,
		"accent_color": CHARACTER_ACCENTS[PLAYER_ID],
	}


func _build_npc_entry(actor_id: String, record: Dictionary) -> Dictionary:
	var is_companion := _is_active_companion(actor_id)
	var raw_scene_path := String(record.get("scene_path", "")).strip_edges()
	if is_companion and not _player_scene_path.is_empty():
		raw_scene_path = _player_scene_path
	if raw_scene_path.is_empty():
		raw_scene_path = _player_scene_path

	var node_id := resolve_node_id_for_scene_path(raw_scene_path)
	var node_info: Dictionary = _nodes_by_id.get(node_id, {})
	var node_title := "[%s] %s" % [node_id, String(node_info.get("title", "VILLAGE"))]
	var sub_loc := format_sub_location_label(raw_scene_path, node_id)

	var is_live := _is_npc_live(actor_id)
	var is_sim_loc := _is_simulated_scene_path(raw_scene_path)

	var activity: Dictionary = {}
	var activity_val = record.get("activity", {})
	if activity_val is Dictionary:
		activity = activity_val

	var pending: Dictionary = {}
	var pending_val = record.get("pending_travel", {})
	if pending_val is Dictionary:
		pending = pending_val

	var node_state: Dictionary = {}
	var node_state_val = record.get("node_state", {})
	if node_state_val is Dictionary:
		node_state = node_state_val

	var state_name := "Idle"
	var spot_id := ""
	var is_travelling := false
	var target_scene_path := ""
	var target_node_id := ""

	if is_companion:
		state_name = "Follow"
	elif not pending.is_empty():
		is_travelling = true
		target_scene_path = String(pending.get("target_scene_path", "")).strip_edges()
		var next_hop := String(pending.get("next_hop_scene_path", "")).strip_edges()
		var hop_or_target := target_scene_path if not target_scene_path.is_empty() else next_hop
		if not hop_or_target.is_empty():
			target_node_id = resolve_node_id_for_scene_path(hop_or_target)
			if target_node_id != node_id:
				_mark_active_corridor(node_id, target_node_id)
		var pending_activity = pending.get("activity", {})
		if pending_activity is Dictionary and not pending_activity.is_empty():
			state_name = String(pending_activity.get("state_name", "Travel"))
			spot_id = String(pending_activity.get("spot_id", ""))
		else:
			state_name = String(pending.get("requested_state_name", "Travel"))
			spot_id = String(pending.get("spot_id", ""))
	elif not activity.is_empty():
		state_name = String(activity.get("state_name", "Active"))
		spot_id = String(activity.get("spot_id", ""))
		var act_target_scene := String(activity.get("target_scene_path", "")).strip_edges()
		if not act_target_scene.is_empty() and act_target_scene != raw_scene_path:
			is_travelling = true
			target_scene_path = act_target_scene
			target_node_id = resolve_node_id_for_scene_path(act_target_scene)
			if target_node_id != node_id:
				_mark_active_corridor(node_id, target_node_id)
	else:
		state_name = String(node_state.get("current_state_name", node_state.get("state_name", "Idle")))

	var display_name := _resolve_display_name(actor_id, record)
	var subtitle := _resolve_subtitle(actor_id, record)
	var short_label := _build_button_label(actor_id, display_name, is_travelling)
	var status_badge := _build_status_badge(is_live, is_sim_loc, is_travelling, is_companion)
	var activity_summary := _build_activity_summary(
		state_name,
		spot_id,
		sub_loc,
		is_travelling,
		target_node_id,
		is_companion
	)
	var accent := _resolve_accent_color(actor_id, record)

	return {
		"actor_id": actor_id,
		"display_name": display_name,
		"subtitle": subtitle,
		"button_label": short_label,
		"node_id": node_id,
		"node_title": node_title,
		"scene_path": raw_scene_path,
		"sub_location_label": sub_loc,
		"is_player": false,
		"is_live": is_live,
		"is_simulated_location": is_sim_loc,
		"is_companion": is_companion,
		"is_travelling": is_travelling,
		"target_node_id": target_node_id,
		"target_scene_path": target_scene_path,
		"state_name": state_name,
		"spot_id": spot_id,
		"status_badge": status_badge,
		"activity_summary": activity_summary,
		"is_known_to_player": _is_known_to_player(actor_id),
		"accent_color": accent,
	}


func _register_character_entry(entry: Dictionary) -> void:
	var actor_id := String(entry.get("actor_id", ""))
	var node_id := String(entry.get("node_id", "2"))
	_characters.append(entry)
	_characters_by_id[actor_id] = entry
	if not _characters_by_node_id.has(node_id):
		_characters_by_node_id[node_id] = []
	(_characters_by_node_id[node_id] as Array).append(entry)


func _count_active_spots_for_node(node_id: String, chars_here: Array) -> int:
	var active := 0
	for item in chars_here:
		if item is Dictionary and not String((item as Dictionary).get("spot_id", "")).is_empty():
			active += 1
	var node_def: Dictionary = _nodes_by_id.get(node_id, {})
	var pins: Array = node_def.get("pins", [])
	return mini(active, pins.size())


func _resolve_display_name(actor_id: String, record: Dictionary) -> String:
	var profile = record.get("character_profile", {})
	if profile is Dictionary:
		var prof_name := String((profile as Dictionary).get("display_name", "")).strip_edges()
		if not prof_name.is_empty():
			return prof_name
	var node_name := String(record.get("node_name", "")).strip_edges()
	if not node_name.is_empty():
		return node_name.trim_suffix("Npc").capitalize()
	return actor_id.replace("_", " ").capitalize()


func _resolve_subtitle(actor_id: String, record: Dictionary) -> String:
	var profile = record.get("character_profile", {})
	if profile is Dictionary:
		var sub := String((profile as Dictionary).get("subtitle", "")).strip_edges()
		if not sub.is_empty():
			return sub
	match actor_id.to_lower():
		"mom":
			return "Mother • Household"
		"dad":
			return "Father • Household"
		"maid":
			return "Household Maid"
		"bob":
			return "Village Neighbor"
	return "Village Resident"


func _build_button_label(actor_id: String, display_name: String, is_travelling: bool) -> String:
	var clean_id := actor_id.to_lower()
	var base := ""
	match clean_id:
		"__player__":
			base = "YOU"
		"mom":
			base = "MOM"
		"dad":
			base = "DAD"
		"maid":
			base = "MAID"
		"bob":
			base = "BOB"
		_:
			base = display_name.to_upper().substr(0, 5)
	if is_travelling:
		return "%s→" % base
	return base


func _build_status_badge(
	is_live: bool,
	is_sim_loc: bool,
	is_travelling: bool,
	is_companion: bool
) -> String:
	if is_companion:
		return "COMPANION • LIVE"
	if is_travelling:
		return "TRAVELLING • LIVE" if is_live else "TRAVELLING • SIMULATED"
	if is_sim_loc:
		return "SIMULATED LOCATION"
	return "LIVE IN SCENE" if is_live else "OFFSCREEN • SIMULATED"


func _build_activity_summary(
	state_name: String,
	spot_id: String,
	sub_loc: String,
	is_travelling: bool,
	target_node_id: String,
	is_companion: bool
) -> String:
	if is_companion:
		return "Following Player (%s)" % sub_loc
	if is_travelling:
		var dest_title := ""
		if not target_node_id.is_empty() and _nodes_by_id.has(target_node_id):
			var target_info: Dictionary = _nodes_by_id[target_node_id]
			dest_title = "[%s] %s" % [target_node_id, String(target_info.get("title", ""))]
		if not spot_id.is_empty() and not dest_title.is_empty():
			return "Travelling → %s (%s • %s)" % [dest_title, state_name, _humanize_spot(spot_id)]
		if not dest_title.is_empty():
			return "Travelling → %s (%s)" % [dest_title, state_name]
		return "Travelling (%s)" % state_name
	if not spot_id.is_empty():
		return "%s • %s (%s)" % [state_name, _humanize_spot(spot_id), sub_loc]
	return "%s (%s)" % [state_name, sub_loc]


func _humanize_spot(spot_id: String) -> String:
	return spot_id.replace("_", " ").capitalize()


func _resolve_accent_color(actor_id: String, record: Dictionary) -> Color:
	var key := actor_id.to_lower()
	if CHARACTER_ACCENTS.has(key):
		return CHARACTER_ACCENTS[key]
	var profile = record.get("character_profile", {})
	if profile is Dictionary:
		var col = (profile as Dictionary).get("accent_color", null)
		if col is Color:
			return (col as Color).darkened(0.22)
	return DEFAULT_CHARACTER_ACCENT


func _get_records_snapshot() -> Dictionary:
	if _locations == null or not _locations.has_method("get_records_snapshot"):
		return {}
	var res = _locations.call("get_records_snapshot")
	return res.duplicate(true) if res is Dictionary else {}


func _get_simulated_location_definitions() -> Dictionary:
	if _world_simulation == null:
		return {}
	var defs = _world_simulation.get("simulated_location_definitions")
	return defs if defs is Dictionary else {}


func _is_simulated_scene_path(scene_path: String) -> bool:
	var clean := scene_path.strip_edges()
	if clean.begins_with("res://scenes/simulated/"):
		return true
	var defs := _get_simulated_location_definitions()
	for loc_key in defs.keys():
		var def_obj = defs[loc_key]
		if def_obj is Object and String(def_obj.get("scene_path")) == clean:
			return true
	return false


func _is_npc_live(actor_id: String) -> bool:
	return (
		_locations != null
		and _locations.has_method("is_npc_live")
		and bool(_locations.call("is_npc_live", actor_id))
	)


func _is_active_companion(actor_id: String) -> bool:
	return (
		_player_runtime != null
		and _player_runtime.has_method("is_active_companion")
		and bool(_player_runtime.call("is_active_companion", actor_id))
	)


func _is_known_to_player(actor_id: String) -> bool:
	if _relationships == null:
		return false
	if _relationships.has_method("get_known_character_ids_snapshot"):
		var ids = _relationships.call("get_known_character_ids_snapshot", PLAYER_ID, false)
		if ids is PackedStringArray or ids is Array:
			for id_val in ids:
				if String(id_val).strip_edges() == actor_id:
					return true
	if _relationships.has_method("get_relationship_by_id"):
		var forward = _relationships.call("get_relationship_by_id", PLAYER_ID, actor_id)
		if forward is Dictionary and bool((forward as Dictionary).get("met", false)):
			return true
		var reverse = _relationships.call("get_relationship_by_id", actor_id, PLAYER_ID)
		if reverse is Dictionary and bool((reverse as Dictionary).get("met", false)):
			return true
	return false


func _mark_active_corridor(from_node_id: String, to_node_id: String) -> void:
	_active_corridor_keys[_corridor_key(from_node_id, to_node_id)] = true


func _corridor_key(first: String, second: String) -> String:
	return "%s:%s" % [first, second] if first < second else "%s:%s" % [second, first]
