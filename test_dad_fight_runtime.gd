extends SceneTree

## Runtime coverage for Dad's fight behaviour: physical-deflect blink (no
## damage, repositions, angers, escalates to Fight), magic damage still lands,
## and the melee pressure loop (jump-in -> three swings -> jump-back spacing)
## runs through his overridden Fight state.

var failures: Array[String] = []


func _initialize() -> void:
	await process_frame
	var world := Node2D.new()
	world.name = "DadFightRuntimeWorld"
	root.add_child(world)
	current_scene = world
	_add_floor(world)

	await _test_identity_and_wiring(world)
	await _test_physical_deflect_blink(world)
	await _test_magic_damage_still_lands(world)
	await _test_untagged_damage_still_lands(world)
	await _test_melee_pressure_loop(world)

	world.queue_free()
	await process_frame
	_finish()


func _test_identity_and_wiring(world: Node2D) -> void:
	var dad := _spawn_dad(world, Vector2(1000, 0))
	await process_frame
	_expect(dad is DadNpc, "dad root uses the DadNpc script")
	_expect(dad is SocialNpc, "DadNpc extends SocialNpc so every NPC system keeps working")
	var machine := dad.get_node("NpcStateMachine") as NpcStateMachine
	var fight := machine.get_state(&"Fight")
	_expect(fight is NpcStateDadFight, "Dad's Fight state is his custom melee brain")
	_expect(fight.swing_count == 3, "the jump combo carries three swings")
	dad.queue_free()
	await process_frame


func _test_physical_deflect_blink(world: Node2D) -> void:
	var dad := _spawn_dad(world, Vector2(1200, 0))
	var attacker := _spawn_stub_target(world, Vector2(1240, 0))
	await process_frame
	_configure_delivery_context(&"unarmed")

	var hp_before: float = dad.get_hp()
	var start_x := dad.global_position.x

	dad.take_damage(2.0, attacker.global_position, attacker, 15.0)
	await process_frame

	_expect(is_equal_approx(dad.get_hp(), hp_before), "physical damage never lands on Dad")
	_expect(absf(dad.global_position.x - start_x) >= 40.0, "Dad blinks backward away from the attacker")
	_expect(dad.last_blink_ghost_count >= 1, "the blink leaves placeholder afterimages")
	var ghosts_toward_threat := 0
	for candidate in world.get_tree().get_nodes_in_group(&"npc_combat_afterimage"):
		var ghost := candidate as Sprite2D
		if ghost != null and ghost.global_position.x > dad.global_position.x:
			ghosts_toward_threat += 1
	_expect(
		ghosts_toward_threat == dad.last_blink_ghost_count,
		"blink afterimages stay behind Dad toward the attacker"
	)
	var anger := _get_opinion(dad, attacker, &"anger", 0.0)
	_expect(anger >= 80.0, "deflecting enrages Dad toward the attacker")
	var machine := dad.get_node("NpcStateMachine") as NpcStateMachine
	var escalated := await _await_until(func() -> bool: return machine.is_primary_state(&"Fight"), 400)
	_expect(escalated, "deflecting escalates Dad into his Fight state")

	# A second immediate physical hit is still fully deflected (cooldown only
	# gates the blink motion, never the immunity).
	var hp_after_blink: float = dad.get_hp()
	dad.take_damage(2.0, attacker.global_position, attacker, 15.0)
	await process_frame
	_expect(is_equal_approx(dad.get_hp(), hp_after_blink), "Dad stays immune during the blink cooldown")
	_cleanup_nodes([dad, attacker])
	await process_frame


func _test_magic_damage_still_lands(world: Node2D) -> void:
	var dad := _spawn_dad(world, Vector2(1600, 0))
	var attacker := _spawn_stub_target(world, Vector2(1640, 0))
	clear_delivery_context()
	await process_frame
	_configure_delivery_context(&"magic")

	var hp_before: float = dad.get_hp()
	dad.take_damage(2.0, attacker.global_position, attacker, 0.0)
	await process_frame
	_expect(dad.get_hp() < hp_before, "magic damage hurts Dad normally")
	_expect(dad.last_blink_ghost_count == 0, "magic damage does not blink Dad")
	_cleanup_nodes([dad, attacker])
	await process_frame


func _test_untagged_damage_still_lands(world: Node2D) -> void:
	var dad := _spawn_dad(world, Vector2(2000, 0))
	var attacker := _spawn_stub_target(world, Vector2(2040, 0))
	clear_delivery_context()
	await process_frame

	var hp_before: float = dad.get_hp()
	dad.take_damage(1.0, attacker.global_position, attacker, 0.0)
	await process_frame
	_expect(dad.get_hp() < hp_before, "untagged damage (monster contact, blasts) hurts Dad")
	_expect(dad.last_blink_ghost_count == 0, "untagged damage does not blink Dad")
	_cleanup_nodes([dad, attacker])
	await process_frame


func _test_melee_pressure_loop(world: Node2D) -> void:
	var dad := _spawn_dad(world, Vector2(2400, 0))
	var target := _spawn_stub_target(world, Vector2(2700, 0))
	await process_frame
	var machine := dad.get_node("NpcStateMachine") as NpcStateMachine
	var fight := machine.get_state(&"Fight") as NpcStateDadFight
	_expect(fight != null, "Dad exposes his custom Fight state")
	_set_opinion(dad, target, &"anger", 100.0)
	var in_fight := false
	for attempt in 40:
		machine.call("_commit_state_change", fight, "dad_fight_test", 10000)
		if await _await_until(func() -> bool: return machine.is_primary_state(&"Fight"), 20):
			in_fight = true
			break
	_expect(in_fight, "Dad enters his Fight state for the test")

	# Let the pressure loop run: stalk, jump-in, three swings, jump-back.
	var phases_seen := {}
	var swing_hits := 0
	var distance_after_combo := -1.0
	var combo_count := 0
	var saw_jump_back := false
	for frame in 900:
		await physics_frame
		phases_seen[fight.combat_phase] = true
		if target.hits.size() > swing_hits:
			swing_hits = target.hits.size()
		if fight.combat_phase == NpcStateDadFight.CombatPhase.JUMP_BACK:
			saw_jump_back = true
		if fight.combat_phase == NpcStateDadFight.CombatPhase.STALK and saw_jump_back:
			# The jump-back has landed: this is the post-pattern spacing.
			if combo_count == 0:
				combo_count = 1
				distance_after_combo = dad.global_position.distance_to(target.global_position)
			break

	_expect(phases_seen.has(NpcStateDadFight.CombatPhase.JUMP_WINDUP) or phases_seen.has(NpcStateDadFight.CombatPhase.DASH_WINDUP), "Dad telegraphs his attack pattern")
	_expect(phases_seen.has(NpcStateDadFight.CombatPhase.JUMP_IN) or phases_seen.has(NpcStateDadFight.CombatPhase.DASH_IN), "Dad closes distance with a committed movement")
	_expect(phases_seen.has(NpcStateDadFight.CombatPhase.SWING) or phases_seen.has(NpcStateDadFight.CombatPhase.HEAVY_SWING), "Dad delivers his melee swings")
	_expect(swing_hits >= 1, "the swings connect on a standing target")
	_expect(saw_jump_back, "Dad jumps back for spacing after the pattern")
	_expect(
		distance_after_combo > 140.0,
		"the pattern ends behind spacing distance"
	)
	var body_visual := dad.get_node("BodyVisual") as Node2D
	_expect(
		body_visual.scale.is_equal_approx(Vector2.ONE),
		"Dad's sprite scale stays unchanged throughout combat"
	)

	# Swings are heavy: each landed swing hurts more than a slime touch.
	if target.hits.size() > 0:
		var heaviest := 0.0
		for hit in target.hits:
			heaviest = maxf(heaviest, float(hit[0]))
		_expect(heaviest >= 1.5, "Dad's swings hit heavy")

	# During a fight Dad always faces the threat, and backing away plays the
	# walk animation backward instead of flipping the sprite.
	var sprite := dad.get_node("BodyVisual/DadSprite") as Sprite2D
	var threat_from_left := target.global_position.x < dad.global_position.x
	_expect(sprite.flip_h == threat_from_left, "Dad keeps facing the threat")
	var controller := dad.get_node("NpcAnimationController")
	var anim_player = controller.get("animation_player")
	_expect(anim_player is AnimationPlayer, "Dad exposes his animation player for combat playback")

	# The range wedge and blade path must mirror the attack direction, with a
	# bounded radian sweep rather than interpreting degree values as radians.
	fight.combo_direction = -1.0
	fight._show_swing_telegraph(0.5)
	var swing_zone := fight.get("_swing_zone") as Polygon2D
	_expect(
		swing_zone != null and is_equal_approx(swing_zone.rotation, PI),
		"Dad's attack range indicator faces left for a leftward attack"
	)
	fight._show_swing_slash(0.5)
	var slash := fight.get("_slash_swing") as Line2D
	_expect(
		slash != null and is_equal_approx(slash.rotation, PI),
		"the slash uses a single, bounded sweep in radians"
	)
	fight._hide_arcs()

	# Retreat away from the threat, then confirm the state preserves facing and
	# reverses the walk cycle.
	var threat_direction := signf(target.global_position.x - dad.global_position.x)
	var retreat_x := dad.global_position.x - threat_direction * 60.0
	fight.move_toward_position(Vector2(retreat_x, dad.global_position.y), machine.get_effective_walk_speed(), 4.0)
	fight._update_combat_facing_and_playback()
	await _step_frames(2)
	fight._update_combat_facing_and_playback()
	_expect(
		anim_player.current_animation == "walk" and float(anim_player.speed_scale) < 0.0,
		"Dad keeps facing the threat and reverses his walk cycle when retreating"
	)

	# Closing distance returns the walk to forward playback.
	fight.move_toward_position(target.global_position, machine.get_effective_walk_speed(), 8.0)
	fight._update_combat_facing_and_playback()
	await _step_frames(2)
	fight._update_combat_facing_and_playback()
	_expect(
		float(anim_player.speed_scale) > 0.0,
		"closing distance plays the walk animation forward again"
	)
	dad.velocity.x = 0.0
	_cleanup_nodes([dad, target])
	await process_frame


# Helpers ---------------------------------------------------------------------

func _configure_delivery_context(discipline: StringName) -> void:
	var damage_events := root.get_node("DamageEvents")
	damage_events.begin_attack_delivery(null, null, {"discipline_id": discipline, "attack_id": &"test_attack"})


func clear_delivery_context() -> void:
	# Drain any leaked deliveries so later tests start from an empty stack.
	var damage_events := root.get_node("DamageEvents")
	while not damage_events.get_current_attack_context().is_empty():
		damage_events.end_attack_delivery()


func _spawn_dad(world: Node2D, spawn_position: Vector2) -> DadNpc:
	var scene: PackedScene = load("res://scenes/creatures/dad_npc.tscn")
	var dad := scene.instantiate() as DadNpc
	world.add_child(dad)
	dad.global_position = spawn_position
	return dad


func _spawn_stub_target(world: Node2D, spawn_position: Vector2) -> StubDadTarget:
	var target := StubDadTarget.new()
	world.add_child(target)
	target.global_position = spawn_position
	return target


func _add_floor(world: Node2D) -> void:
	var floor_body := StaticBody2D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(12000, 100)
	shape.shape = rectangle
	floor_body.add_child(shape)
	world.add_child(floor_body)
	floor_body.global_position = Vector2(0, 50)


func _set_opinion(owner: Node, other: Node, metric: StringName, value: float) -> void:
	root.get_node("Relationships").call(
		"set_opinion_metric", owner, other, metric, value, "dad_fight_test"
	)


func _get_opinion(owner: Node, other: Node, metric: StringName, fallback: float) -> float:
	return float(root.get_node("Relationships").call(
		"get_opinion_metric", owner, other, metric, fallback
	))


func _step_frames(frame_count: int) -> void:
	for index in frame_count:
		await physics_frame


func _await_until(predicate: Callable, max_frames: int) -> bool:
	for index in max_frames:
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()


func _cleanup_nodes(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("DAD_FIGHT_RUNTIME_OK")
	else:
		for failure in failures:
			push_error("DAD FIGHT TEST FAILURE: " + failure)
		print("DAD_FIGHT_RUNTIME_FAILED (%d)" % failures.size())
	quit(1 if not failures.is_empty() else 0)


class StubDadTarget extends CharacterBody2D:
	var hits: Array = []

	func _init() -> void:
		add_to_group("player")
		collision_layer = 2
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 10.0
		shape.shape = circle
		add_child(shape)

	func take_damage(amount: float, _source_position: Vector2, source: Node, _knockout: float) -> void:
		hits.append([amount, source])

	func get_current_health() -> float:
		return 200.0
