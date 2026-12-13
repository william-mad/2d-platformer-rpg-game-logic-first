extends SceneTree

## Runtime verification for animated pixel-art key prompts and removal of
## placeholder square doors, shape-made signs, and NPC sight cone visuals.

const PromptCatalog := preload(
	"res://scripts/ui/interaction_key_prompt_catalog.gd"
)
const PromptScene := preload(
	"res://scenes/ui/interaction_key_prompt.tscn"
)
const PromptVisual := preload(
	"res://scripts/ui/interaction_key_prompt.gd"
)
const PromptController := preload(
	"res://player/scripts/player_interaction_prompt.gd"
)

const REALTEST1_SCENE := "res://scenes/testscenes/realtest1.tscn"
const REALHOMETEST_SCENE := "res://scenes/testscenes/realhometest.tscn"
const REALTEST2_SCENE := "res://scenes/testscenes/realtest2.tscn"
const PATH_TO_JUNGLE_SCENE := "res://scenes/testscenes/path_to_jungle.tscn"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_test_catalog_and_animation()
	await _test_realtest1_prompts_and_cleanup()
	await _test_realhometest_prompts_and_cleanup()
	_test_village_routes_and_signs_cleanup()
	_finish()


func _test_catalog_and_animation() -> void:
	var charm_spec: Dictionary = PromptCatalog.resolve_action_key_spec(&"charm")
	_expect(
		StringName(charm_spec.get("glyph_key", &"")) == &"c" and not bool(charm_spec.get("wide", true)),
		"charm action resolves to standard 'C' pixel key glyph"
	)
	var up_spec: Dictionary = PromptCatalog.resolve_action_key_spec(&"up")
	_expect(
		StringName(up_spec.get("glyph_key", &"")) == &"up" and not bool(up_spec.get("wide", true)),
		"up action resolves to standard Up-arrow pixel glyph"
	)
	var jump_spec: Dictionary = PromptCatalog.resolve_action_key_spec(&"jump")
	_expect(
		StringName(jump_spec.get("glyph_key", &"")) == &"space" and bool(jump_spec.get("wide", false)),
		"jump action resolves to wide Space keycap glyph"
	)

	var visual := PromptScene.instantiate() as PromptVisual
	_expect(visual != null, "InteractionKeyPrompt scene instantiates")
	if visual == null:
		return
	root.add_child(visual)
	await process_frame

	_expect(not visual.is_prompt_visible(), "InteractionKeyPrompt starts hidden")
	visual.show_for_action(&"up", Vector2(120.4, -84.6), true)
	_expect(visual.is_prompt_visible(), "show_for_action reveals prompt")
	_expect(visual.get_active_glyph_key() == &"up", "shows Up glyph for 'up' action")
	_expect(visual.global_position == Vector2(120.0, -85.0), "rounds prompt coordinates to integer pixels")
	_expect(visual.get_press_frame_index() == 0, "starts cycle on raised frame 0")
	_expect(is_equal_approx(visual.get_glyph_press_offset_y(), 0.0), "glyph starts at 0px vertical press offset")
	_expect(
		is_equal_approx(visual.glyph_pivot.position.y, -2.0),
		"GlyphPivot starts at base y=-2 on raised keycap"
	)

	visual.advance_animation_for_test(0.58)
	_expect(visual.get_press_frame_index() == 1, "advances to half-pressed frame 1")
	_expect(is_equal_approx(visual.get_glyph_press_offset_y(), 1.0), "glyph shifts +1px on frame 1")
	_expect(
		is_equal_approx(visual.glyph_pivot.position.y, -1.0),
		"GlyphPivot sits at y=-1 on frame 1"
	)

	visual.advance_animation_for_test(0.06)
	_expect(visual.get_press_frame_index() == 2, "advances to fully-pressed frame 2")
	_expect(is_equal_approx(visual.get_glyph_press_offset_y(), 3.0), "glyph shifts +3px on frame 2")
	_expect(
		is_equal_approx(visual.glyph_pivot.position.y, 1.0),
		"GlyphPivot sits at y=+1 in lockstep on frame 2"
	)

	visual.advance_animation_for_test(0.25)
	_expect(visual.get_press_frame_index() == 1, "returns through rebound frame 1")

	visual.advance_animation_for_test(0.07)
	_expect(visual.get_press_frame_index() == 0, "completes loop back to raised frame 0")

	visual.hide_prompt()
	_expect(not visual.is_prompt_visible(), "hide_prompt hides visual cleanly")
	visual.queue_free()
	await process_frame


func _test_realtest1_prompts_and_cleanup() -> void:
	var packed := load(REALTEST1_SCENE) as PackedScene
	_expect(packed != null, "realtest1 scene loads")
	if packed == null:
		return
	var yard := packed.instantiate()
	yard.name = "KeyPromptRealTest1"
	root.add_child(yard)
	await physics_frame
	await physics_frame

	for sign_name in ["DadWorkExitSign", "PathToJungleEdgeSign", "RealTest2EdgeSign"]:
		_expect(
			yard.get_node_or_null(sign_name) == null,
			"realtest1 removed placeholder shape sign %s" % sign_name
		)

	_expect(
		yard.get_node_or_null("OutsideRestSpot/SeatIndicators") == null,
		"Bench SeatIndicators polygon boxes are removed"
	)

	for npc_name in ["MomNpc", "DadNpc", "MaidNpc", "BobNpc", "PinkGirlNpc"]:
		var npc := yard.get_node_or_null(npc_name)
		_expect(npc != null, "%s exists in realtest1" % npc_name)
		if npc == null:
			continue
		_expect(
			npc.get_node_or_null("SightPivot/SightConeVisual") == null,
			"%s has no SightConeVisual polygon" % npc_name
		)
		_expect(
			npc.get_node_or_null("SightPivot/SightArea") is Area2D,
			"%s retains functional SightArea" % npc_name
		)

	var player := yard.get_node_or_null("Player") as CharacterBody2D
	var bench := yard.get_node_or_null("OutsideRestSpot") as Node2D
	var hidden_bush := yard.get_node_or_null("FixedHiddenSpot") as Node2D
	var home_door := yard.get_node_or_null("RealHomeDoor") as Area2D
	var prompt_ctrl := player.get_node_or_null("InteractionKeyPromptController") as PromptController
	_expect(player != null and bench != null and hidden_bush != null and home_door != null and prompt_ctrl != null, "realtest1 player, bench, hidden spot, door, and prompt controller exist")
	if player == null or bench == null or hidden_bush == null or home_door == null or prompt_ctrl == null:
		yard.queue_free()
		await process_frame
		return

	_expect(home_door.get_node_or_null("DoorVisual") == null and home_door.get_node_or_null("DoorKnob") == null, "RealHomeDoor has no square DoorVisual/DoorKnob shapes")

	var visual: PromptVisual = prompt_ctrl.get_visual_node()
	_expect(visual != null, "InteractionKeyPromptController attached InteractionKeyPromptVisual")
	if visual == null:
		yard.queue_free()
		await process_frame
		return

	# Away from any interactable: prompt stays hidden.
	await _move_player_to(player, Vector2(-900.0, 385.0))
	_expect(not visual.is_prompt_visible(), "Prompt stays hidden away from doors and interactables")

	# Over OutsideRestSpot bench: animated C prompt appears, shape indicators and label stay hidden.
	await _move_player_to(player, Vector2(bench.global_position.x, 385.0))
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"c" and prompt_ctrl.get_active_target() == bench,
		"Standing at OutsideRestSpot bench displays animated 'C' prompt"
	)
	_expect(
		not (bench.get_node("PromptLabel") as CanvasItem).visible,
		"Bench text PromptLabel stays hidden"
	)

	# Over FixedHiddenSpot bush: animated C prompt appears.
	await _move_player_to(player, Vector2(hidden_bush.global_position.x, 385.0))
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"c" and prompt_ctrl.get_active_target() == hidden_bush,
		"Standing over FixedHiddenSpot displays animated 'C' prompt"
	)

	# In front of RealHomeDoor: animated Up-arrow prompt appears.
	await _move_player_to(player, Vector2(home_door.global_position.x, 385.0))
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"up" and prompt_ctrl.get_active_target() == home_door,
		"Standing at RealHomeDoor displays animated Up-arrow prompt"
	)

	# Stepping away hides the prompt again.
	await _move_player_to(player, Vector2(-900.0, 385.0))
	_expect(not visual.is_prompt_visible(), "Moving away from RealHomeDoor hides prompt")

	yard.queue_free()
	await _step_physics(2)


func _test_realhometest_prompts_and_cleanup() -> void:
	var packed := load(REALHOMETEST_SCENE) as PackedScene
	_expect(packed != null, "realhometest scene loads")
	if packed == null:
		return
	var home := packed.instantiate()
	home.name = "KeyPromptRealHomeTest"
	root.add_child(home)
	await physics_frame
	await physics_frame

	var hall_bath_door := home.get_node_or_null("HallBathroomInteriorDoor") as Node2D
	var bedroom_door := home.get_node_or_null("BedroomClassroomInteriorDoor") as Node2D
	var outside_door := home.get_node_or_null("OutsideDoor") as Node2D
	var mom_bedroom_door := home.get_node_or_null("MomBedroomDoor") as Node2D
	var kitchen_stove := home.get_node_or_null("KitchenStove") as Area2D
	var sleep_spot := home.get_node_or_null("PlayerSleepSpot") as Area2D
	var player := home.get_node_or_null("Player") as CharacterBody2D
	var prompt_ctrl := player.get_node_or_null("InteractionKeyPromptController") as PromptController
	_expect(
		hall_bath_door != null
		and bedroom_door != null
		and outside_door != null
		and mom_bedroom_door != null
		and kitchen_stove != null
		and sleep_spot != null
		and player != null
		and prompt_ctrl != null,
		"realhometest doors, stove, sleep spot, player, and prompt controller exist"
	)
	if (
		hall_bath_door == null
		or bedroom_door == null
		or outside_door == null
		or mom_bedroom_door == null
		or kitchen_stove == null
		or sleep_spot == null
		or player == null
		or prompt_ctrl == null
	):
		home.queue_free()
		await process_frame
		return

	for int_door in [hall_bath_door, bedroom_door]:
		_expect(
			int_door.get_node_or_null("VisualRoot/DoorFrame") == null
			and int_door.get_node_or_null("VisualRoot/DoorPanel") == null,
			"%s has no placeholder DoorFrame/DoorPanel shapes" % int_door.name
		)
	for ext_door in [outside_door, mom_bedroom_door]:
		_expect(
			ext_door.get_node_or_null("DoorVisual") == null
			and ext_door.get_node_or_null("DoorKnob") == null,
			"%s has no placeholder DoorVisual/DoorKnob shapes" % ext_door.name
		)
	_expect(sleep_spot.get_node_or_null("ZoneVisual") == null, "PlayerSleepSpot has no ZoneVisual polygon")

	var visual: PromptVisual = prompt_ctrl.get_visual_node()
	_expect(visual != null, "realhometest player has InteractionKeyPromptVisual")
	if visual == null:
		home.queue_free()
		await process_frame
		return

	# Player starts right next to HallBathroomInteriorDoor -> shows Up prompt.
	await _step_physics(4)
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"up" and prompt_ctrl.get_active_target() == hall_bath_door,
		"HallBathroomInteriorDoor displays animated Up-arrow prompt"
	)

	# OutsideDoor -> shows Up prompt.
	await _move_player_to(player, Vector2(outside_door.global_position.x, 374.0))
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"up" and prompt_ctrl.get_active_target() == outside_door,
		"OutsideDoor displays animated Up-arrow prompt"
	)

	# KitchenStove -> shows C prompt.
	await _move_player_to(player, Vector2(kitchen_stove.global_position.x, 374.0))
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"c" and prompt_ctrl.get_active_target() == kitchen_stove,
		"KitchenStove displays animated 'C' prompt"
	)

	# PlayerSleepSpot (when sleepy) -> shows C prompt without ZoneVisual/Label.
	player.set("sleep_need", 40.0)
	await _move_player_to(player, Vector2(sleep_spot.global_position.x, 374.0))
	_expect(
		visual.is_prompt_visible() and visual.get_active_glyph_key() == &"c" and prompt_ctrl.get_active_target() == sleep_spot,
		"PlayerSleepSpot displays animated 'C' prompt when player can sleep"
	)
	_expect(
		not (sleep_spot.get_node("Label") as CanvasItem).visible,
		"PlayerSleepSpot idle text label stays hidden"
	)

	home.queue_free()
	await _step_physics(2)


func _test_village_routes_and_signs_cleanup() -> void:
	for scene_path in [REALTEST2_SCENE, PATH_TO_JUNGLE_SCENE]:
		var packed := load(scene_path) as PackedScene
		_expect(packed != null, "%s loads" % scene_path.get_file())
		if packed == null:
			continue
		var scene_inst := packed.instantiate()
		_expect(
			scene_inst.get_node_or_null("RealTest1EdgeSign") == null,
			"%s removed placeholder RealTest1EdgeSign" % scene_path.get_file()
		)
		_expect(
			not _tree_has_node_named(scene_inst, "SightConeVisual"),
			"%s contains no SightConeVisual nodes" % scene_path.get_file()
		)
		scene_inst.free()


func _tree_has_node_named(node: Node, target_name: String) -> bool:
	if node.name == target_name:
		return true
	for child in node.get_children():
		if _tree_has_node_named(child, target_name):
			return true
	return false


func _move_player_to(player: CharacterBody2D, target_pos: Vector2) -> void:
	player.global_position = target_pos
	player.velocity = Vector2.ZERO
	for _i in range(12):
		await physics_frame
		if player.is_on_floor() and _i >= 2:
			break
	if player.has_method("refresh_interaction_candidate"):
		player.call("refresh_interaction_candidate")
	var ctrl := player.get_node_or_null("InteractionKeyPromptController")
	if ctrl != null:
		ctrl.call("refresh_now")
	await process_frame


func _step_physics(frames: int) -> void:
	for _i in range(frames):
		await physics_frame
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	var lingering := current_scene
	current_scene = null
	if lingering != null and is_instance_valid(lingering):
		lingering.free()
	if _failures.is_empty():
		print("INTERACTION_KEY_PROMPTS_RUNTIME_OK")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)
