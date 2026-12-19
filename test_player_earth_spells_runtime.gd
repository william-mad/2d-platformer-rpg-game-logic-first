extends SceneTree

const PlayerScene := preload("res://player/player.tscn")
const Impact := preload("res://player/scripts/earth_spell_impact.gd")
const CameraShake := preload("res://player/scripts/earth_spell_camera_shake.gd")
var failures: Array[String] = []
var world: Node2D
var player: Player


class Victim:
	extends CharacterBody2D
	var hits: int = 0
	var total_damage: float = 0.0
	var last_source: Node
	var last_knockout: float = 0.0
	var tags: Array[StringName] = []

	func set_last_damage_tags(value: Array[StringName]) -> void:
		tags = value

	func take_damage(amount: float, _point: Vector2, source: Node, knockout: float) -> void:
		hits += 1
		total_damage += amount
		last_source = source
		last_knockout = knockout


func _initialize() -> void:
	await process_frame
	var pauses := root.get_node("PauseSystem")
	var hit_stop_enabled: bool = pauses.hit_stop_enabled
	# Manually advance the spell clock. Pause ownership itself has a separate suite.
	pauses.hit_stop_enabled = false
	world = Node2D.new()
	root.add_child(world)
	current_scene = world
	player = PlayerScene.instantiate()
	player.position = Vector2(2000, 0)
	world.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var source := Node2D.new()
	world.add_child(source)
	var target := _victim(Vector2(70, -30))
	var outside := _victim(Vector2(450, -30))
	await physics_frame
	await process_frame

	# Real movement and overlap callbacks, including a second hurtbox on one actor.
	var rock := PlayerSpecialAttackProjectile.new()
	world.add_child(rock)
	rock.launch(Vector2(0, -30), Vector2.RIGHT, source, 15, 560, 1.1, 17, 128, 7)
	await create_timer(0.20).timeout
	_expect(not is_instance_valid(rock) and target.hits == 1, "moving rock contacts a hurtbox exactly once")
	_expect(target.last_source == source and target.last_knockout == 7 and &"magic" in target.tags, "rock preserves source, knockout and magic detection")
	var effects := _effects()
	_expect(effects.size() == 1 and effects[0].global_position.x >= 57, "rock impact is on the target surface")
	if not effects.is_empty():
		_expect(effects[0].scale.x > 0, "right rock shards travel right")
	await create_timer(0.28).timeout
	_expect(_effects().is_empty(), "rock shards finish and clean up")

	var obstacle := StaticBody2D.new()
	obstacle.position = Vector2(-70, -30)
	obstacle.collision_layer = 1
	obstacle.collision_mask = 0
	_shape(obstacle, Vector2(14, 60))
	world.add_child(obstacle)
	rock = PlayerSpecialAttackProjectile.new()
	world.add_child(rock)
	rock.launch(Vector2(0, -30), Vector2.LEFT, source)
	for step in range(14):
		await physics_frame
		await process_frame
		if not is_instance_valid(rock):
			break

	_expect(not is_instance_valid(rock) and target.hits == 1, "left rock shatters on terrain without damaging an actor")
	effects = _effects()
	_expect(effects.size() == 1 and effects[0].scale.x < 0, "terrain impact mirrors left")
	obstacle.queue_free()
	await create_timer(0.28).timeout

	var wall := PlayerSpecialAttackWall.new()
	world.add_child(wall)
	wall.launch(Vector2.ZERO, Vector2.RIGHT, source, 25, 320, 0.9, 0.35, Vector2(17, 35), Vector2(68, 140), 460, 128, 9)
	await create_timer(0.40).timeout
	_expect(target.hits == 2 and target.total_damage == 40, "moving wall damages once despite persistent and duplicate overlaps")
	_expect(target.velocity.x >= 460 and target.last_knockout == 9, "wall retains its push and knockout")
	_expect(wall.current_size.is_equal_approx(Vector2(68, 140)), "wall reaches its original full collision size")
	wall._try_hit(target.get_child(0))
	_expect(target.hits == 2, "repeated wall callbacks cannot stack damage")
	wall._finish_wall(false)
	await create_timer(0.30).timeout
	_expect(_effects().is_empty(), "wall expiry debris cleans up")

	wall = PlayerSpecialAttackWall.new()
	world.add_child(wall)
	wall.launch(Vector2.ZERO, Vector2.LEFT, source, 25, 0)
	wall.set_physics_process(false)
	wall.elapsed = 0.35
	wall._update_growth()
	var shape := wall._get_collision_shape()
	_expect(shape.position.x == -34 and shape.position.y == -70, "left wall stays grounded with a mirrored collision envelope")
	wall._try_hit(target)
	_expect(target.velocity.x <= -460, "left wall pushes left")
	wall._finish_wall(true)
	var before_stale := target.hits
	wall._try_hit(target)
	_expect(target.hits == before_stale, "stopped wall ignores queued callbacks")
	await create_timer(0.30).timeout

	# A grounded wall may skim the floor, but must stop at a solid obstacle.
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0, 10)
	floor_body.collision_layer = 1
	_shape(floor_body, Vector2(1000, 20))
	world.add_child(floor_body)
	obstacle = StaticBody2D.new()
	obstacle.position = Vector2(-120, -70)
	obstacle.collision_layer = 1
	_shape(obstacle, Vector2(14, 140))
	world.add_child(obstacle)
	await physics_frame
	await process_frame
	wall = PlayerSpecialAttackWall.new()
	world.add_child(wall)
	wall.launch(Vector2.ZERO, Vector2.LEFT, source)
	await create_timer(0.08).timeout
	_expect(is_instance_valid(wall), "wall can rise and move along a floor")
	await create_timer(0.30).timeout
	_expect(not is_instance_valid(wall), "moving wall breaks on a solid obstacle")
	floor_body.queue_free()
	obstacle.queue_free()
	await create_timer(0.3).timeout

	var quake := PlayerSpecialAttackBurst.new()
	world.add_child(quake)
	quake.set_process(false)
	var before_quake := target.hits
	quake.launch(Vector2.ZERO, source, 15, 360, 2, 0.16, 0.58, 128, 0, 0, 11)
	_expect(target.hits == before_quake + 1 and outside.hits == 0, "quake hits inside the existing radius once per victim")
	_expect(target.last_knockout == 11 and &"magic" in target.tags, "quake retains knockout and magic attribution")
	quake._process(0.10)
	_expect(target.hits == before_quake + 1, "second quake pulse waits for its deadline")
	quake._process(0.20)
	_expect(target.hits == before_quake + 2 and quake.pulses_done == 2, "slow frame preserves the second pulse without double damage per hurtbox")
	effects = _effects()
	_expect(effects.size() == 2 and is_equal_approx(effects[0].rotation, -PI / 2), "quake hit debris points upward")
	quake._process(1.0)
	await process_frame
	_expect(not is_instance_valid(quake), "quake finishes after both pulse visuals")

	# Camera refreshes use one additive owner, and must restore an external baseline.
	var camera := Camera2D.new()
	world.add_child(camera)
	camera.offset = Vector2(7, -3)
	CameraShake.play(camera, 8, 0.28)
	var impulse := camera.get_node("EarthSpellCameraShake")
	impulse.set_process(false)
	impulse._process(0.04)
	CameraShake.play(camera, 8, 0.28)
	impulse.set_process(false)
	camera.offset += Vector2(2, 1)
	impulse._process(0.4)
	_expect(camera.get_child_count() == 1 and camera.offset == Vector2(9, -2), "repeated shake keeps one owner and restores the camera without drift")
	camera.queue_free()

	# The original one-third/two-thirds/full charge choices still reach each spell once awakened and learned.
	var progression := root.get_node_or_null("ProgressionSystem") as GameProgressionSystem
	if progression != null:
		progression.unlock_magic_for_testing(true)
	var idle := player.get_node("States/Idle") as PlayerState
	for tier in range(1, 4):
		player.mana_2_amount = player.max_mana
		player.mana_amount = player.max_mana * float(tier) / 3.0
		var picked := idle.get_special_attack_release_state()
		_expect(picked == player.get_node("States/SpecialAttack%d" % tier), "charge selects tier %d" % tier)
		_expect(is_equal_approx(player.mana_2_amount, player.max_mana * (1.0 - float(tier) / 3.0)), "tier %d keeps its mana cost" % tier)

	var special1_sprite := player.get_node("Special1Sprite") as Sprite2D
	var cast := _start_cast(1)
	cast.process(0.25)
	_expect(not cast.special_effect_spawned and special1_sprite.frame == 0, "rock windup has no projectile")
	Input.action_press(&"left")
	player.update_direction()
	cast.process(0.03)
	_expect(cast.special_effect_spawned and special1_sprite.frame == 1, "rock releases on its contact pose")
	_expect(cast.get_facing_x() == 1 and not special1_sprite.flip_h, "reversing during a cast does not send the spell behind the hands")
	Input.action_release(&"left")
	player.change_state(idle)
	cast = _start_cast(2, true)
	cast.process(0.3)
	_expect(cast.special_effect_spawned and player.cast_sprite.frame == 8, "slow wall release shows the two-handed contact pose")
	_expect(cast.get_facing_x() == -1 and player.cast_sprite.flip_h, "wall cast faces left")
	player.change_state(idle)
	cast = _start_cast(3)
	_expect(cast.tier_3_phase == PlayerSpecialAttack.Tier3Phase.SLAM and player.cast_sprite.frame == 13, "air quake uses its raised-fist slam pose")
	cast.begin_tier_3_ground_windup()
	cast.process(0.23)
	_expect(not cast.special_effect_spawned, "ground slam respects anticipation")
	cast.process(0.02)
	_expect(cast.special_effect_spawned and player.cast_sprite.frame == 14, "quake begins when the fists strike the ground")
	player._play_damage_feedback()
	_expect(player.cast_sprite.material is ShaderMaterial, "damage flash includes casting poses")
	player._stop_damage_flash()
	player.change_state(idle)
	_expect(player.idle_sprite.visible and not player.cast_sprite.visible, "leaving a cast restores the normal player sprite")
	cast = _start_cast(1)
	player.change_state(idle)
	await create_timer(0.25).timeout
	_expect(not cast.special_effect_spawned, "interrupting windup leaves no delayed spell")

	world.queue_free()
	await process_frame
	pauses.hit_stop_enabled = hit_stop_enabled
	if failures.is_empty():
		print("PLAYER_EARTH_SPELLS_RUNTIME_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _start_cast(tier: int, left: bool = false) -> PlayerSpecialAttack:
	player.apply_facing_left(left)
	player.direction = Vector2.ZERO
	var cast := player.get_node("States/SpecialAttack%d" % tier) as PlayerSpecialAttack
	player.change_state(cast)
	return cast


func _victim(point: Vector2) -> Victim:
	var victim := Victim.new()
	victim.position = point
	victim.collision_layer = 0
	victim.collision_mask = 0
	for i in range(2):
		var hurtbox := Damage_Area.new()
		hurtbox.hit_sound_enabled = false
		hurtbox.collision_layer = 128
		hurtbox.collision_mask = 0
		_shape(hurtbox, Vector2(24, 60))
		victim.add_child(hurtbox)
	world.add_child(victim)
	return victim


func _shape(parent: Node, size: Vector2) -> void:
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	collision.shape = rectangle
	parent.add_child(collision)


func _effects() -> Array[Sprite2D]:
	var effects: Array[Sprite2D] = []
	for child in world.get_children():
		if child.get_script() == Impact and not child.is_queued_for_deletion():
			effects.append(child)
	return effects


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
