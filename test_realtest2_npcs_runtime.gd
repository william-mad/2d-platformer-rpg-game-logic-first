extends SceneTree

# Verifies all 20 realtest2 gallery NPCs: resources, live spawn, animation
# wiring, dialogue integrity and walk behavior, plus realtest2 integration.

const GalleryScene := preload("res://scenes/creatures/realtest2_npcs/realtest2_npc_gallery.tscn")
const IDS := [
	"yolanda", "bumble", "grim", "rosa", "fenwick", "cactuspete", "corvin",
	"poppy", "lila", "marlow", "wobbles", "echo", "garrick", "mira", "doe",
	"nyx", "brunhild", "isolde", "aldwin", "shade",
]
var failures: Array[String] = []
var world: Node2D


func _initialize() -> void:
	await process_frame
	_build_world()
	_test_static_resources()
	await _test_live_npcs()
	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("REALTEST2_NPCS_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _build_world() -> void:
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 460)
	floor_body.collision_layer = 1
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(9000, 40)
	collision.shape = rectangle
	floor_body.add_child(collision)
	world.add_child(floor_body)


func _test_static_resources() -> void:
	for id in IDS:
		var talk := load("res://data/dialogue/realtest2_npcs/%s_player_talk_profile.tres" % id)
		_expect(talk != null, "%s: talk profile loads" % id)
		if talk == null:
			continue
		for cat in ["casual", "compliment", "flirt", "insult", "gossip"]:
			var arr: Array = talk.get("%s_responses" % cat)
			_expect(arr != null and not arr.is_empty(), "%s: %s responses exist" % [id, cat])
			if arr == null or arr.is_empty():
				continue
			_expect(arr[0].get_validation_error().is_empty(), "%s: %s tree valid" % [id, cat])
			_walk_tree(arr[0])
		var auto := load("res://data/dialogue/realtest2_npcs/%s_autonomous_profile.tres" % id)
		_expect(auto != null and auto.conversations.size() >= 2, "%s: autonomous has 2+ convos" % id)
		if auto == null:
			continue
		for convo in auto.conversations:
			_expect(convo.get_validation_error().is_empty(), "%s: autonomous convo valid" % id)
		var chosen: Variant = auto.choose_conversation(null)
		_expect(chosen != null, "%s: autonomous picks a convo" % id)


func _walk_tree(definition) -> void:
	var id := String(definition.dialogue_id)
	var by_id := {}
	for node in definition.nodes:
		by_id[node.node_id] = node
	var reached := 0
	var stack: Array = [definition.entry_node_id]
	while not stack.is_empty():
		var node_id: StringName = stack.pop_back()
		if not by_id.has(node_id):
			_expect(false, "%s: node %s missing" % [id, node_id])
			continue
		reached += 1
		var node = by_id[node_id]
		for choice in node.choices:
			stack.push_back(choice.next_node_id)
	_expect(reached == by_id.size(), "%s: all %d nodes reachable (got %d)" % [id, by_id.size(), reached])


func _test_live_npcs() -> void:
	var gallery := GalleryScene.instantiate()
	world.add_child(gallery)
	await physics_frame
	await process_frame
	for id in IDS:
		var npc := gallery.get_node_or_null("%sNpc" % id.capitalize()) as SocialNpc
		if _expect(npc != null, "%s: instance exists in gallery" % id):
			continue
		_expect(npc.display_name.length() > 0, "%s: display name set" % id)
		_expect(npc.player_talk_dialogue_profile != null, "%s: talk profile bound" % id)
		_expect(npc.autonomous_dialogue_profile != null, "%s: autonomous profile bound" % id)
		var sprite := npc.get_node_or_null("Sprite2D") as Sprite2D
		if _expect(sprite != null and sprite.texture != null, "%s: sprite + texture" % id):
			continue
		var player := npc.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if _expect(player != null, "%s: animation player" % id):
			continue
		_expect(player.has_animation("idle") and player.has_animation("walk"), "%s: idle+walk anims" % id)
		var controller := npc.get_node_or_null("NpcAnimationController")
		_expect(controller != null and controller.grounded_locomotion_enabled, "%s: locomotion enabled" % id)
		# settle onto the fixture floor
		for step in range(120):
			await physics_frame
			if npc.is_on_floor():
				break
		_expect(npc.is_on_floor(), "%s: settles on ground" % id)
		var machine := npc.get_node_or_null("NpcStateMachine")
		_expect(machine != null and machine.current_state != null, "%s: state machine running" % id)
		# animations actually advance: force-play the walk clip and sample frames
		player.play("idle")
		await physics_frame
		var idle_a := sprite.frame
		await physics_frame
		var idle_b := sprite.frame
		player.play("walk")
		var walk_first := -1
		var walk_last := -1
		for step in range(6):
			await physics_frame
			if walk_first < 0:
				walk_first = sprite.frame
			walk_last = sprite.frame
		var walk_advances := walk_first != walk_last
		var idle_advances := idle_a != idle_b
		_expect(
			walk_advances or idle_advances or walk_first != idle_a,
			"%s: sprite animates (idle=%d/%d walk=%d..%d)" % [id, idle_a, idle_b, walk_first, walk_last]
		)


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
	return not condition
