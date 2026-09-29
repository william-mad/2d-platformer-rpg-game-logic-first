extends SceneTree
class Stub extends CharacterBody2D:
	func _init() -> void:
		add_to_group("player")
		collision_layer = 2
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 10.0
		shape.shape = circle
		add_child(shape)
	func take_damage(_a: float, _p: Vector2, _s: Node, _k: float) -> void:
		pass
	func get_current_health() -> float:
		return 200.0

func _initialize() -> void:
	_run()

func _run() -> void:
	RenderingServer.set_default_clear_color(Color(0.24, 0.32, 0.22))
	var world := Node2D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4000, 100)
	shape.shape = rect
	floor_body.add_child(shape)
	world.add_child(floor_body)
	floor_body.global_position = Vector2(0, 450)

	var scene: PackedScene = load("res://scenes/creatures/dad_npc.tscn")
	var dad = scene.instantiate()
	world.add_child(dad)
	dad.global_position = Vector2(300, 450)
	var stub := Stub.new()
	world.add_child(stub)
	stub.global_position = Vector2(400, 450)
	await physics_frame

	var fight = dad.get_node("NpcStateMachine").get_state(&"Fight")
	fight.fight_target = stub
	fight.combat_phase = NpcStateDadFight.CombatPhase.JUMP_WINDUP
	fight.phase_timer = 0.14
	fight.combo_direction = 1.0
	fight.jump_landing_x = 420.0
	face_dir(dad, 1.0)

	var captured := 0
	var drive_delta := 1.0 / 60.0
	for frame in 300:
		await physics_frame
		fight._tick_combat_phase(drive_delta)
		face_dir(dad, 1.0)
		var in_swing: bool = fight.combat_phase == NpcStateDadFight.CombatPhase.SWING and fight.swing_step == NpcStateDadFight.SwingStep.ACTIVE and fight.swing_index == 0
		if in_swing and captured == 0:
			var img := root.get_texture().get_image()
			DirAccess.make_dir_recursive_absolute("res://test_artifacts/dad_capture")
			var f := FileAccess.open("res://test_artifacts/dad_capture/.gdignore", FileAccess.WRITE)
			f.close()
			img.save_png("res://test_artifacts/dad_capture/dad_slash_sweep.png")
			captured = 1
			print("slash captured f", frame)
		if captured == 1 and frame > 0 and fight.combat_phase == NpcStateDadFight.CombatPhase.SWING and fight.swing_step == NpcStateDadFight.SwingStep.ACTIVE and fight.swing_index == 2:
			var img2 := root.get_texture().get_image()
			img2.save_png("res://test_artifacts/dad_capture/dad_slash_sweep3.png")
			print("third swing captured f", frame)
			break
	quit(0)

func face_dir(dad, dir: float) -> void:
	var controller = dad.get_node("NpcAnimationController")
	if controller.has_method("face_x_direction"):
		controller.call("face_x_direction", dir)
