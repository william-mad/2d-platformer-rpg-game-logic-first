extends SceneTree

const BOSS_SCENE := preload("res://scenes/monsters/slime_boss.tscn")
const BODY_SHADER_PATH := "res://shaders/slime_boss_body.gdshader"
const APPENDAGES_SHADER_PATH := "res://shaders/slime_boss_appendages.gdshader"


class MockTarget extends CharacterBody2D:
	var hp: float = 50.0
	var hits: int = 0
	var last_damage: float = 0.0
	var body_shape: CollisionShape2D

	func take_damage(amount: float, _src_pos: Vector2, _src: Node = null, _ko: float = 0.0) -> void:
		hits += 1
		last_damage = amount
		hp = maxf(hp - amount, 0.0)
		# Mirror Player.enter_downed_state() toggling CollisionShape2D.disabled synchronously
		# during take_damage so any un-deferred Area2D body_entered hit triggers a C++ error!
		if body_shape != null:
			body_shape.disabled = true
			body_shape.disabled = false


func _initialize() -> void:
	call_deferred("_run_checks")


func _fail(message: String) -> void:
	push_error("TEST_SLIME_BOSS_FAIL: " + message)
	quit(1)


func _add_static_box(parent: Node2D, center: Vector2, size: Vector2, layer: int = 1, one_way: bool = false) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = center
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	col.shape = rect
	col.one_way_collision = one_way
	body.add_child(col)
	parent.add_child(body)
	return body


func _add_mock_player(parent: Node2D, pos: Vector2) -> MockTarget:
	var target := MockTarget.new()
	target.add_to_group(&"player")
	target.add_to_group(&"attack_target")
	target.collision_layer = 2
	target.collision_mask = 1
	target.position = pos
	var col := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 12.0
	cap.height = 62.0
	col.shape = cap
	col.position = Vector2(0.0, -31.0)
	target.body_shape = col
	target.add_child(col)
	parent.add_child(target)
	return target


func _run_checks() -> void:
	# 1. Shaders load cleanly.
	var body_shader := ResourceLoader.load(BODY_SHADER_PATH, "Shader") as Shader
	var app_shader := ResourceLoader.load(APPENDAGES_SHADER_PATH, "Shader") as Shader
	if body_shader == null or body_shader.code.is_empty():
		_fail("Failed to load slime_boss_body.gdshader.")
	if app_shader == null or app_shader.code.is_empty():
		_fail("Failed to load slime_boss_appendages.gdshader.")

	# Build a boxed test arena: floor (y=0), right wall (x=220), ceiling (y=-260).
	var root := Node2D.new()
	self.root.add_child(root)
	_add_static_box(root, Vector2(0.0, 20.0), Vector2(1400.0, 40.0), 1)
	_add_static_box(root, Vector2(240.0, -140.0), Vector2(40.0, 320.0), 1)
	_add_static_box(root, Vector2(0.0, -280.0), Vector2(1400.0, 40.0), 1)
	var one_way_plat := _add_static_box(root, Vector2(-360.0, -90.0), Vector2(140.0, 16.0), 1, true)

	var player := _add_mock_player(root, Vector2(-180.0, 0.0))

	# 2. Instantiate two bosses to verify Monster inheritance, groups, heavy rope weight & unique ShaderMaterials.
	var boss := BOSS_SCENE.instantiate() as SlimeBoss
	var boss_b := BOSS_SCENE.instantiate() as SlimeBoss
	if boss == null or boss_b == null:
		_fail("Failed to instantiate SlimeBoss scenes.")
	if not (boss is Monster):
		_fail("SlimeBoss must extend Monster.")

	boss.position = Vector2(0.0, 0.0)
	boss_b.position = Vector2(-500.0, 0.0)
	boss_b.set_physics_process(false)
	root.add_child(boss)
	root.add_child(boss_b)

	await process_frame
	await physics_frame

	for req_group in ["attack_target", "enemy", "enemies", "monster", "monsters", "rope_attachable", "boss", "slime_boss"]:
		if not boss.is_in_group(req_group):
			_fail("SlimeBoss missing required group: " + req_group)
	if boss.rope_weight < 12.0:
		_fail("Expected heavy boss rope_weight >= 12.0; got %.2f" % boss.rope_weight)
		return
	if boss.max_hp < 1200.0:
		_fail("Expected boss max_hp >= 1200.0 (20x upgrade); got %.1f" % boss.max_hp)
		return
	if boss.collision_layer != 4:
		_fail("Expected boss collision_layer == 4; got %d" % boss.collision_layer)
		return

	var mat_a := (boss.get_node("BodyVisual/BodySprite") as CanvasItem).material as ShaderMaterial
	var mat_b := (boss_b.get_node("BodyVisual/BodySprite") as CanvasItem).material as ShaderMaterial
	if mat_a == null or mat_b == null or mat_a == mat_b:
		_fail("SlimeBoss instances must have unique local ShaderMaterials.")

	# Verify terrain-only cling filter rejects CharacterBody2D/player and one-way platforms.
	if boss._is_valid_cling_surface_collider(player):
		_fail("Terrain cling filter must reject Player CharacterBody2D.")
	if boss._is_valid_cling_surface_collider(boss_b):
		_fail("Terrain cling filter must reject Monster CharacterBody2D.")
	if boss._is_valid_cling_surface_collider(one_way_plat):
		_fail("Terrain cling filter must reject one-way platforms.")

	# Hitboxes must be disabled by default.
	if boss.tentacle_hitbox.monitoring or not boss.tentacle_hitbox_shape.disabled:
		_fail("TentacleHitbox must start disabled.")
	if boss.bite_hitbox.monitoring or not boss.bite_hitbox_shape.disabled:
		_fail("BiteHitbox must start disabled.")

	# 3. Verify multicolor telegraph uniform updates across all 4 attack intents.
	boss.focus_target = player
	var intent_checks := [
		[SlimeBoss.State.SLIME_LAUNCHER, boss.launcher_telegraph_color],
		[SlimeBoss.State.BITE_LUNGE, boss.bite_telegraph_color],
		[SlimeBoss.State.TENTACLE_ATTACK, boss.tentacle_telegraph_color],
		[SlimeBoss.State.SPIDER_SKITTER, boss.spider_telegraph_color],
	]
	for pair in intent_checks:
		boss._enter_state(pair[0])
		for _f in range(10):
			boss._update_visuals(0.05)
		var tg_col: Color = mat_a.get_shader_parameter(&"telegraph_color")
		var tg_glow: float = float(mat_a.get_shader_parameter(&"telegraph_glow"))
		var expected_col: Color = pair[1]
		if tg_glow <= 0.4:
			_fail("Expected telegraph_glow > 0.4 for state %d; got %.2f" % [int(pair[0]), tg_glow])
		var col_dist := Vector3(tg_col.r - expected_col.r, tg_col.g - expected_col.g, tg_col.b - expected_col.b).length()
		if col_dist > 0.25:
			_fail("Expected telegraph_color near %s for state %d; got %s" % [str(expected_col), int(pair[0]), str(tg_col)])

	# 4. Verify TENTACLE_ATTACK player-aimed seamless whip + deferred-safe hitbox toggle.
	boss.position = Vector2(0.0, 0.0)
	player.position = Vector2(130.0, -90.0)
	boss._enter_state(SlimeBoss.State.TENTACLE_ATTACK)
	boss.tentacle_style = SlimeBoss.TentacleStyle.WHIP
	await physics_frame
	if boss.is_tentacle_hitbox_active() or boss.tentacle_hitbox.monitoring:
		_fail("TentacleHitbox must remain disabled during WINDUP.")
		return
	boss._phase_timer = 0.005
	boss._physics_process(0.016)
	await physics_frame
	if boss.attack_phase != SlimeBoss.AttackPhase.ACTIVE or not boss.is_tentacle_hitbox_active() or not boss.tentacle_hitbox.monitoring or boss.tentacle_hitbox_shape.disabled:
		_fail("TentacleHitbox must be active during ACTIVE strike frames.")
		return
	if boss._tentacle_aim_dir.y >= -0.15:
		_fail("Expected whip aim direction to track elevated player upward; got %s" % [str(boss._tentacle_aim_dir)])
		return
	if float(mat_a.get_shader_parameter(&"whip_active")) < 0.9:
		_fail("Expected seamless body shader whip_active >= 0.9 during active whip crack.")
		return
	boss._phase_timer = 0.005
	boss._physics_process(0.016)
	await physics_frame
	if boss.is_tentacle_hitbox_active() or boss.tentacle_hitbox.monitoring or not boss.tentacle_hitbox_shape.disabled:
		_fail("TentacleHitbox must disable immediately on RECOVER.")
		return

	# 5. Verify BITE_LUNGE deferred-safe hitbox toggle + maw_open opens.
	boss.position = Vector2(0.0, 0.0)
	player.position = Vector2(95.0, 0.0)
	boss._enter_state(SlimeBoss.State.BITE_LUNGE)
	boss._physics_process(0.016)
	await physics_frame
	if boss.is_bite_hitbox_active() or boss.bite_hitbox.monitoring:
		_fail("BiteHitbox must remain disabled during WINDUP.")
		return
	if float(mat_a.get_shader_parameter(&"maw_open")) <= 0.1:
		_fail("Expected Bite Maw to open during BITE_LUNGE windup.")
		return
	boss._phase_timer = 0.005
	boss._physics_process(0.016)
	await physics_frame
	if boss.attack_phase != SlimeBoss.AttackPhase.ACTIVE or not boss.is_bite_hitbox_active() or not boss.bite_hitbox.monitoring or boss.bite_hitbox_shape.disabled:
		_fail("BiteHitbox must be active during ACTIVE chomp frames.")
		return
	boss._phase_timer = 0.005
	boss._physics_process(0.016)
	await physics_frame
	if boss.is_bite_hitbox_active() or boss.bite_hitbox.monitoring or not boss.bite_hitbox_shape.disabled:
		_fail("BiteHitbox must disable immediately on RECOVER.")
		return

	# 5b. Verify ZERO C++ flushing-queries errors when Area2D.area_entered triggers STAGGER / Phase 2!
	var probe_attack := Area2D.new()
	probe_attack.collision_layer = 0
	probe_attack.collision_mask = 128
	var probe_col := CollisionShape2D.new()
	var probe_circle := CircleShape2D.new()
	probe_circle.radius = 24.0
	probe_col.shape = probe_circle
	probe_attack.add_child(probe_col)
	var area_hit_state := [false]
	probe_attack.area_entered.connect(func(other: Area2D) -> void:
		if other.get_parent() == boss and not bool(area_hit_state[0]):
			area_hit_state[0] = true
			# Deal enough damage inside physics area_entered callback to trigger STAGGER immediately!
			boss.take_damage(boss.stagger_damage_threshold + 10.0, probe_attack.global_position, player, 0.0)
	)
	probe_attack.position = boss.get_body_center()
	root.add_child(probe_attack)
	await physics_frame
	await physics_frame
	if not bool(area_hit_state[0]) or boss.state != SlimeBoss.State.STAGGER:
		_fail("Expected live Area2D.area_entered callback to trigger STAGGER without flushing-queries error.")
		return
	probe_attack.queue_free()
	await physics_frame

	# 6. Verify SLIME_LAUNCHER ballistic aiming and max_active_minions cap (Slimes -> Globs).
	boss.position = Vector2(0.0, 0.0)
	player.position = Vector2(-240.0, 0.0)
	boss.max_active_minions = 2
	var ballistic := boss.compute_ballistic_launch_velocity(Vector2(0.0, -80.0), Vector2(-240.0, -28.0), Vector2.ZERO, 1500.0)
	if ballistic.x >= -100.0 or ballistic.y >= 0.0:
		_fail("Expected ballistic arc velocity aiming left & upward toward player; got %s" % [str(ballistic)])

	boss._enter_state(SlimeBoss.State.SLIME_LAUNCHER)
	for _f in range(8):
		boss._update_visuals(0.04)
	if float(mat_a.get_shader_parameter(&"cannon_extend")) <= 0.5:
		_fail("Expected procedural cannon_extend > 0.5 during SLIME_LAUNCHER.")

	var shot1 := boss._fire_slime_launcher_shot()
	var shot2 := boss._fire_slime_launcher_shot()
	var shot3 := boss._fire_slime_launcher_shot()
	if not (shot1 is Slime) or not (shot2 is Slime):
		_fail("Expected first two launcher shots under cap=2 to spawn Slime minions.")
	if boss.get_active_minion_count() != 2:
		_fail("Expected active minion count == 2; got %d" % boss.get_active_minion_count())
	if not (shot3 is SlimeBossGlob):
		_fail("Expected third launcher shot at max_active_minions cap to fire a SlimeBossGlob fallback projectile.")
		return

	# 6b. Verify SlimeBossGlob delivers damage deferred out of body_entered so synchronous
	#     CollisionShape2D toggling inside Player.take_damage -> enter_downed_state causes ZERO C++ errors!
	var test_glob := shot3 as SlimeBossGlob
	var hits_before := player.hits
	test_glob.global_position = player.global_position + Vector2(0.0, -30.0)
	test_glob.velocity = Vector2.ZERO
	await physics_frame
	await physics_frame
	await process_frame
	if player.hits <= hits_before:
		_fail("Expected SlimeBossGlob deferred hit delivery to damage MockTarget without flushing-queries error.")
		return

	# 7. Verify SPIDER_SKITTER wall & ceiling surface-normal detection + clean release on STAGGER.
	boss.position = Vector2(165.0, 0.0)
	boss.velocity = Vector2.ZERO
	boss._enter_state(SlimeBoss.State.SPIDER_SKITTER)
	boss._spider_tangent_sign = 1.0
	var latched_wall := false
	var latched_ceiling := false
	for _step in range(130):
		boss._physics_process(0.016)
		if boss.is_clinging_surface and boss.surface_normal.x < -0.65:
			latched_wall = true
		if boss.is_clinging_surface and boss.surface_normal.y > 0.65:
			latched_ceiling = true
			break
	if not latched_wall:
		_fail("Expected SPIDER_SKITTER to detect and latch onto right terrain wall (normal.x < -0.65).")
	if not latched_ceiling:
		_fail("Expected SPIDER_SKITTER to climb wall and latch onto terrain ceiling (normal.y > 0.65).")

	# Verify STAGGER immediately releases surface cling and disables hitboxes.
	boss._enter_state(SlimeBoss.State.STAGGER)
	if boss.is_clinging_surface or boss.surface_normal != Vector2.UP:
		_fail("Expected STAGGER to immediately release surface cling.")

	# 8. Verify Phase 2 transition below 50% HP and phase2_amount shader update.
	boss.phase2_active = false
	boss.hp = boss.max_hp
	boss.take_damage(boss.max_hp * 0.55, player.global_position, player, 10.0)
	if not boss.phase2_active:
		_fail("Expected Phase 2 to activate when HP drops below 50%.")
	if boss.state != SlimeBoss.State.STAGGER:
		_fail("Expected Phase 2 transition to trigger STAGGER burst.")
	for _f in range(15):
		boss._update_visuals(0.05)
	if float(mat_a.get_shader_parameter(&"phase2_amount")) <= 0.5:
		_fail("Expected phase2_amount shader uniform to ramp up in Phase 2.")

	# 9. Verify clinging death immediately releases cling, drops to floor, melts cleanly, and emits died.
	boss.position = Vector2(100.0, -190.0)
	boss.is_clinging_surface = true
	boss.surface_normal = Vector2.DOWN
	var died_state := [false]
	boss.died.connect(func(_m: Node) -> void:
		died_state[0] = true
	)
	boss.take_damage(boss.max_hp + 50.0, player.global_position, player, 0.0)
	await physics_frame
	if not bool(died_state[0]) or not boss.dead:
		_fail("Expected SlimeBoss.died signal and dead=true on lethal damage.")
		return
	if boss.is_clinging_surface:
		_fail("Expected death to immediately release ceiling/wall cling.")
		return
	if boss.is_tentacle_hitbox_active() or boss.is_bite_hitbox_active() or boss.tentacle_hitbox.monitoring or boss.bite_hitbox.monitoring:
		_fail("Expected all attack hitboxes disabled on death.")
		return

	# Step death drop + melt in _process cleanly.
	for _f in range(80):
		if is_instance_valid(boss):
			boss._process(0.02)
	if is_instance_valid(boss):
		if absf(boss.global_position.y) > 4.0:
			_fail("Expected dying ceiling boss to drop down to floor (y=0); got y=%.1f" % boss.global_position.y)
			return
		if float(mat_a.get_shader_parameter(&"melt_amount")) <= 0.3:
			_fail("Expected melt_amount to advance after boss hits the floor.")
			return

	root.queue_free()
	await process_frame
	print("SLIME_BOSS_RUNTIME_OK")
	quit(0)
