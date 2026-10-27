extends SceneTree

# Monster-pack verification: every roster enemy instantiates, locks onto a
# stub target, fires its signature attack (windup -> release), and dies
# cleanly. Roster specials (mudspawn split, bones reassembly, wisp phase,
# bombshroom blast) get dedicated checks. Scene files must parse and contain
# their spawner blocks.

const PACK_SCENE_ROOT := "res://scenes/monsters/pack/"
const CASES := [
	{"name": "briar_beetle", "distance": 90.0},
	{"name": "thornhound", "distance": 120.0},
	{"name": "snapvine", "distance": 60.0},
	{"name": "pufftoad", "distance": 90.0},
	{"name": "venomsprig", "distance": 200.0},
	{"name": "mudspawn", "distance": 40.0},
	{"name": "mosstitan", "distance": 80.0},
	{"name": "gloomshade", "distance": 50.0},
	{"name": "duneskimmer", "distance": 60.0},
	{"name": "stormrooster", "distance": 50.0},
	{"name": "bombshroom", "distance": 50.0},
	{"name": "emberimp", "distance": 250.0},
	{"name": "duskbat", "distance": 200.0},
	{"name": "frostsprite", "distance": 250.0},
	{"name": "staticwisp", "distance": 200.0},
	{"name": "hollowsquire", "distance": 50.0},
	{"name": "boglurker", "distance": 100.0},
	{"name": "cinderhopper", "distance": 200.0},
	{"name": "stonesentinel", "distance": 250.0},
	{"name": "rattlingbones", "distance": 250.0},
]

var failures: Array[String] = []
var world: Node2D
var dummy: DummyTarget


class DummyTarget extends CharacterBody2D:
	var hp: float = 100.0
	var dead_flag: bool = false
	var hit_count: int = 0

	func _ready() -> void:
		collision_layer = 2
		collision_mask = 0
		var shape := CollisionShape2D.new()
		var capsule := CapsuleShape2D.new()
		capsule.radius = 9.0
		capsule.height = 30.0
		shape.shape = capsule
		shape.position = Vector2(0, -15)
		add_child(shape)

	func take_damage(amount: float, _source_position: Vector2 = Vector2.ZERO, _source: Node = null, _knockout: float = 0.0) -> void:
		hp -= amount
		hit_count += 1

	func get_attack_aim_position() -> Vector2:
		return global_position

	func can_be_targeted_by_monster() -> bool:
		return not dead_flag


func _initialize() -> void:
	await process_frame
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 40)
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(4000, 40)
	floor_shape.shape = rectangle
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)

	for case in CASES:
		await _run_case(case)
		await process_frame

	# Scene files: parse + spawner presence.
	for scene_path in ["res://scenes/testscenes/path_to_jungle.tscn", "res://scenes/testscenes/realtest2.tscn"]:
		var packed: PackedScene = load(scene_path)
		_expect(packed != null, "scene parses: %s" % scene_path)
		if packed == null:
			continue
		var state := packed.get_state()
		var spawner_nodes := 0
		for node_index in range(state.get_node_count()):
			if String(state.get_node_name(node_index)).contains("PackSpawner"):
				spawner_nodes += 1
		var expected := 11 if scene_path.contains("jungle") else 9
		_expect(spawner_nodes == expected, "%s contains %d pack spawners (found %d)" % [scene_path, expected, spawner_nodes])

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("MONSTER_PACK_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _run_case(case: Dictionary) -> void:
	var monster_name: String = case["name"]
	var distance: float = case["distance"]
	dummy = DummyTarget.new()
	dummy.add_to_group("attack_target")
	dummy.add_to_group("npc")
	world.add_child(dummy)

	var packed: PackedScene = load(PACK_SCENE_ROOT + monster_name + ".tscn")
	_expect(packed != null, "%s scene loads" % monster_name)
	if packed == null:
		dummy.queue_free()
		return
	var monster = packed.instantiate()
	_expect(monster is BeastMonster, "%s extends BeastMonster" % monster_name)
	_expect(monster is Monster, "%s extends Monster" % monster_name)
	world.add_child(monster)
	if not is_instance_valid(monster):
		_expect(false, "%s stayed alive after add_child" % monster_name)
		dummy.queue_free()
		return
	_expect(monster.is_in_group("monster"), "%s joins monster group" % monster_name)
	_expect(monster.is_in_group("attack_target"), "%s is attackable" % monster_name)
	_expect(monster.get_current_health() > 0.0, "%s spawned with hp" % monster_name)

	monster.global_position = Vector2(0, 0)
	dummy.global_position = Vector2(distance, 0)

	# Let senses/decisions run until the signature attack fires.
	var saw_windup := false
	var saw_recovery := false
	for step in range(600):
		await physics_frame
		await process_frame
		if not is_instance_valid(monster) or not is_instance_valid(dummy):
			break
		if monster.attack_phase != 0:
			saw_windup = saw_windup or monster.attack_phase == 1
			saw_recovery = saw_recovery or monster.attack_phase == 3
		if saw_recovery:
			break
	_expect(saw_windup, "%s entered an attack windup" % monster_name)
	if monster_name == "bombshroom":
		_expect(is_instance_valid(monster) == false or monster.dead, "bombshroom fuse ends in its blast")
	else:
		_expect(saw_recovery or (is_instance_valid(monster) and monster.attack_phase == 3), "%s finished an attack through recovery" % monster_name)
	# Bolts need flight time; count hits after a settle window.
	await create_timer(1.2).timeout
	var dummy_was_hit: bool = dummy.hit_count > 0
	_expect(dummy_was_hit or monster_name in ["duskbat", "mosstitan", "stonesentinel", "boglurker", "gloomshade"], "%s connected with its target (hits=%d)" % [monster_name, dummy.hit_count])

	# Death cleanup.
	if is_instance_valid(monster):
		monster.take_damage(9999.0, Vector2(-30, 0), dummy, 5.0)
		if monster_name != "rattlingbones":
			_expect(monster.dead, "%s dies from lethal damage" % monster_name)
	if monster_name == "mudspawn":
		# Split spawns two minis carrying the family group.
		var minis := 0
		for node in get_nodes_in_group("mudspawn"):
			if is_instance_valid(node) and node != monster and node.is_mini:
				minis += 1
		_expect(minis == 2, "mudspawn split into two minis (found %d)" % minis)
	if monster_name == "rattlingbones":
		_expect(is_instance_valid(monster) and not monster.dead, "rattlingbones reassembles after its first death")
		if is_instance_valid(monster):
			await create_timer(2.0).timeout
			if is_instance_valid(monster):
				monster.take_damage(9999.0, Vector2(-30, 0), dummy, 5.0)
				_expect(monster.dead, "rattlingbones second death is final")
	if monster_name == "staticwisp":
		# A fresh wisp phases after a hit; a hit inside the phase is ignored.
		var fresh = load(PACK_SCENE_ROOT + "staticwisp.tscn").instantiate()
		world.add_child(fresh)
		await physics_frame
		var hp_before: float = fresh.get_current_health()
		fresh.take_damage(3.0, Vector2(-10, 0), dummy, 1.0)
		var hp_after_first: float = fresh.get_current_health()
		fresh.take_damage(3.0, Vector2(-10, 0), dummy, 1.0)
		_expect(
			hp_before - hp_after_first > 0.0 and is_equal_approx(hp_after_first, fresh.get_current_health()),
			"staticwisp phases out against rapid hits"
		)
		fresh.queue_free()
	if monster_name == "boglurker":
		# A fresh lurker starts buried and immune.
		var fresh = load(PACK_SCENE_ROOT + "boglurker.tscn").instantiate()
		world.add_child(fresh)
		await physics_frame
		var buried_before: bool = fresh.buried
		var hp_before: float = fresh.get_current_health()
		fresh.take_damage(5.0, Vector2(-10, 0), dummy, 1.0)
		_expect(
			buried_before and is_equal_approx(hp_before, fresh.get_current_health()),
			"boglurker is untouchable while buried"
		)
		fresh.queue_free()

	dummy.queue_free()
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)
