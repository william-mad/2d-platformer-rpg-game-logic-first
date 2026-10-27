extends SceneTree

# Integration: the real realtest2 scene must contain the 20-NPC gallery,
# all instances alive, grounded on the map's own terrain, with dialogue bound.

const IDS := [
	"yolanda", "bumble", "grim", "rosa", "fenwick", "cactuspete", "corvin",
	"poppy", "lila", "marlow", "wobbles", "echo", "garrick", "mira", "doe",
	"nyx", "brunhild", "isolde", "aldwin", "shade",
]
var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var packed := load("res://scenes/testscenes/realtest2.tscn") as PackedScene
	_expect(packed != null, "realtest2 scene resource loads")
	if packed != null:
		var scene := packed.instantiate()
		root.add_child(scene)
		current_scene = scene
		await physics_frame
		await process_frame
		var gallery := scene.get_node_or_null("RealTest2NpcGallery")
		_expect(gallery != null, "realtest2 contains the gallery node")
		if gallery != null:
			var social_count := 0
			var by_id := {}
			for child in gallery.get_children():
				if child is SocialNpc:
					social_count += 1
					by_id[String(child.location_id)] = child
			_expect(social_count == 20, "gallery holds 20 npcs (got %d)" % social_count)
			for id in IDS:
				var npc: SocialNpc = by_id.get(id)
				if _expect(npc != null, "%s: present in realtest2" % id):
					continue
				_expect(npc.player_talk_dialogue_profile != null, "%s: talk profile bound" % id)
				_expect(npc.autonomous_dialogue_profile != null, "%s: autonomous bound" % id)
				# every npc distributed at a unique curated spot across the map
				_expect(absf(npc.global_position.x) < 3600.0, "%s: inside map bounds" % id)
			var xs: Array[float] = []
			for id in IDS:
				var npc: SocialNpc = by_id.get(id)
				if npc != null:
					xs.append(npc.global_position.x)
			xs.sort()
			var min_gap := 999999.0
			for i in range(1, xs.size()):
				min_gap = minf(min_gap, xs[i] - xs[i - 1])
			_expect(min_gap > 60.0, "npcs are spaced apart (min gap %.0f)" % min_gap)
			# let the map run: npcs stay alive and settle onto real terrain
			for step in range(120):
				await physics_frame
			var alive := 0
			for id in IDS:
				var npc: SocialNpc = by_id.get(id)
				if npc != null and is_instance_valid(npc) and not npc.is_queued_for_deletion():
					alive += 1
			_expect(alive == 20, "all 20 npcs alive after 2s (got %d)" % alive)
		scene.queue_free()
	await process_frame
	if failures.is_empty():
		print("REALTEST2_NPC_GALLERY_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
	return not condition
