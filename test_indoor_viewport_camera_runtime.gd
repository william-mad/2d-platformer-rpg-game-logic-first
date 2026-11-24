extends "res://test/native_scene_tree_test.gd"

const REALHOMETEST_SCENE: PackedScene = preload("res://scenes/testscenes/realhometest.tscn")
const REALTEST1_SCENE: PackedScene = preload("res://scenes/testscenes/realtest1.tscn")


func before_each() -> void:
	root.size = Vector2i(754, 496)
	root.content_scale_size = Vector2i(754, 496)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER


func after_each() -> void:
	before_each()


func test_realhometest_applies_2x_zoom_and_sideways_integer_expansion_and_restores_on_exit() -> void:
	var home := add_child_autofree(REALHOMETEST_SCENE.instantiate())
	var indoor_ctrl := home.get_node_or_null("IndoorViewportCamera") as IndoorViewportCamera
	assert_true(indoor_ctrl != null, "realhometest includes IndoorViewportCamera")
	assert_true(indoor_ctrl.is_active_for_scene(), "realhometest is a designated indoor scene")

	var cam := home.get_node("Player/Camera2D") as Camera2D
	assert_eq(cam.zoom, Vector2(2.0, 2.0), "house scene sets Player/Camera2D zoom to 2x")
	assert_eq(cam.position, Vector2(0.0, -110.0), "house scene frames player cleanly at 2x zoom")
	assert_eq(cam.limit_left, -991, "house scene clamps limit_left to left wooden wall edge")
	assert_eq(cam.limit_top, -97, "house scene clamps limit_top to top wooden roof beam")
	assert_eq(cam.limit_right, 922, "house scene clamps limit_right to right wooden wall edge")
	assert_eq(cam.limit_bottom, 388, "house scene clamps limit_bottom to bottom wooden floor beam")

	assert_eq(root.content_scale_size, Vector2i(754, 496), "754x496 window keeps base 754x496 viewport")

	for case_data in [
		{"win": Vector2i(1920, 1080), "expected_vp": Vector2i(960, 496), "expected_scale": 2.0},
		{"win": Vector2i(2560, 1440), "expected_vp": Vector2i(1280, 496), "expected_scale": 2.0},
		{"win": Vector2i(1366, 768), "expected_vp": Vector2i(1366, 496), "expected_scale": 1.0},
		{"win": Vector2i(1280, 720), "expected_vp": Vector2i(1280, 496), "expected_scale": 1.0},
		{"win": Vector2i(754, 496), "expected_vp": Vector2i(754, 496), "expected_scale": 1.0},
	]:
		var win_sz: Vector2i = case_data["win"]
		var expected_vp: Vector2i = case_data["expected_vp"]
		var expected_scale: float = case_data["expected_scale"]
		root.size = win_sz
		var computed := indoor_ctrl.compute_expanded_viewport_size(win_sz)
		assert_eq(computed, expected_vp, "expanded viewport matches %s cleanly without distortion" % str(win_sz))
		assert_eq(root.content_scale_mode, Window.CONTENT_SCALE_MODE_VIEWPORT, "keeps VIEWPORT stretch mode")
		assert_eq(root.content_scale_stretch, Window.CONTENT_SCALE_STRETCH_INTEGER, "keeps INTEGER stretch scale_mode")
		assert_eq(root.content_scale_aspect, Window.CONTENT_SCALE_ASPECT_KEEP, "keeps integer aspect alignment")
		assert_eq(
			int(round(expected_vp.x * expected_scale)) <= win_sz.x and int(round(expected_vp.y * expected_scale)) <= win_sz.y,
			true,
			"integer scaled viewport fits inside %s" % str(win_sz)
		)

	root.size = Vector2i(1920, 1080)
	indoor_ctrl._sync_viewport_to_window()
	assert_eq(root.content_scale_size, Vector2i(960, 496), "sync applies 960x496 on 1920x1080 inside house")

	root.remove_child(home)
	_autofree_nodes.erase(home)
	home.free()

	assert_eq(root.content_scale_size, Vector2i(754, 496), "exiting house restores 754x496 viewport")
	assert_eq(root.content_scale_aspect, Window.CONTENT_SCALE_ASPECT_KEEP, "exiting house restores KEEP aspect")

	var outside := add_child_autofree(REALTEST1_SCENE.instantiate())
	var outside_cam := outside.get_node("Player/Camera2D") as Camera2D
	assert_eq(outside_cam.zoom, Vector2.ONE, "outdoor scene stays at 1x zoom")


func test_non_designated_scene_is_not_affected_by_indoor_controller() -> void:
	var outside := add_child_autofree(REALTEST1_SCENE.instantiate())
	root.size = Vector2i(1920, 1080)
	var outside_cam := outside.get_node("Player/Camera2D") as Camera2D
	var ctrl := IndoorViewportCamera.new()
	ctrl.camera_path = NodePath("../Player/Camera2D")
	outside.add_child(ctrl)
	assert_false(ctrl.is_active_for_scene(), "non-designated outdoor scene rejects indoor zoom/expansion")
	assert_eq(outside_cam.zoom, Vector2.ONE, "outdoor Camera2D zoom remains 1x")
	assert_eq(root.content_scale_size, Vector2i(754, 496), "outdoor scene does not expand viewport")
