class_name BootIntroSplash
extends Control

const TITLE_SCENE_PATH := "res://scenes/levels/title_screen.tscn"
const SKIP_GRACE_SECONDS := 0.45

@onready var video_player: VideoStreamPlayer = %IntroVideoPlayer

var _elapsed: float = 0.0
var _transitioning: bool = false


func _ready() -> void:
	var player_hud := get_node_or_null("/root/PlayerHud")
	if player_hud != null:
		player_hud.visible = false
	ResourceLoader.load_threaded_request(TITLE_SCENE_PATH)
	if video_player != null:
		video_player.finished.connect(_go_to_title_screen)
		if not video_player.is_playing():
			video_player.play()
	set_process(true)
	set_process_input(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if not _transitioning and video_player != null and not video_player.is_playing() and _elapsed > 1.0:
		_go_to_title_screen()


func _input(event: InputEvent) -> void:
	if _transitioning or _elapsed < SKIP_GRACE_SECONDS:
		return
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		get_viewport().set_input_as_handled()
		_go_to_title_screen()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		get_viewport().set_input_as_handled()
		_go_to_title_screen()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		get_viewport().set_input_as_handled()
		_go_to_title_screen()


func _go_to_title_screen() -> void:
	if _transitioning:
		return
	_transitioning = true
	if video_player != null and video_player.is_playing():
		video_player.stop()
	var packed := ResourceLoader.load_threaded_get(TITLE_SCENE_PATH) as PackedScene
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(TITLE_SCENE_PATH)
