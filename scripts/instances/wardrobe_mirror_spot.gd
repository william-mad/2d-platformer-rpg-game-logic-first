class_name WardrobeMirrorSpot
extends Area2D

## Bedroom standing mirror / wardrobe interactable spot that opens the
## Character Style & Palette customization screen directly from the game world.

signal style_menu_opened(actor: Node, character_id: StringName)

@export var player_group: StringName = &"player"
@export var interaction_action: StringName = &"charm"
@export var interaction_priority: int = 75
@export var interaction_prompt: String = "Style Mirror"
@export var default_character_id: StringName = &"player"
@export var show_mirror_visual: bool = true

var _nearby_players: Array[Node2D] = []
var _interaction_focused: bool = false
var _glint_time: float = 0.0


func _ready() -> void:
	add_to_group("wardrobe_mirror_spot")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	call_deferred("_refresh_overlapping_players")
	set_process(show_mirror_visual)
	queue_redraw()


func _exit_tree() -> void:
	for player in _nearby_players:
		if player != null and is_instance_valid(player) and player.has_method("unregister_interaction_candidate"):
			player.call("unregister_interaction_candidate", self)
	_nearby_players.clear()
	_interaction_focused = false


func _process(delta: float) -> void:
	if not show_mirror_visual:
		set_process(false)
		return
	if _interaction_focused or not _nearby_players.is_empty():
		_glint_time += maxf(delta, 0.0)
		queue_redraw()


func _draw() -> void:
	if not show_mirror_visual:
		return
	# Pixel-crisp standing wooden bedroom mirror resting on floor (local y = 6).
	var wood_dark := Color(0.24, 0.145, 0.09, 1.0)
	var wood_mid := Color(0.41, 0.255, 0.155, 1.0)
	var wood_hi := Color(0.58, 0.39, 0.24, 1.0)
	var brass := Color(0.84, 0.69, 0.34, 1.0)
	var glass_base := Color(0.56, 0.72, 0.80, 0.88)
	var glass_deep := Color(0.38, 0.52, 0.62, 0.90)
	var glint_alpha := 0.28 + (0.28 * (0.5 + 0.5 * sin(_glint_time * 3.8)) if _interaction_focused else 0.0)
	var glass_sheen := Color(0.95, 0.98, 1.0, glint_alpha)

	# Stand feet & side posts
	draw_rect(Rect2(-16.0, 2.0, 32.0, 4.0), wood_dark)
	draw_rect(Rect2(-14.0, 1.0, 28.0, 2.0), wood_mid)
	draw_rect(Rect2(-15.0, -48.0, 3.0, 50.0), wood_dark)
	draw_rect(Rect2(12.0, -48.0, 3.0, 50.0), wood_dark)
	draw_rect(Rect2(-14.0, -47.0, 1.0, 48.0), wood_hi)
	draw_rect(Rect2(13.0, -47.0, 1.0, 48.0), wood_mid)

	# Brass tilt knobs
	draw_rect(Rect2(-16.0, -28.0, 2.0, 3.0), brass)
	draw_rect(Rect2(14.0, -28.0, 2.0, 3.0), brass)

	# Framed mirror body
	draw_rect(Rect2(-12.0, -56.0, 24.0, 52.0), wood_dark)
	draw_rect(Rect2(-11.0, -55.0, 22.0, 50.0), wood_mid)
	draw_rect(Rect2(-11.0, -55.0, 22.0, 2.0), wood_hi)
	# Crest accent
	draw_rect(Rect2(-6.0, -58.0, 12.0, 3.0), wood_mid)
	draw_rect(Rect2(-4.0, -57.0, 8.0, 1.0), brass)

	# Glass surface
	draw_rect(Rect2(-9.0, -52.0, 18.0, 44.0), glass_deep)
	draw_rect(Rect2(-8.0, -51.0, 16.0, 42.0), glass_base)

	# Diagonal pixel shimmer streaks
	draw_line(Vector2(-7.0, -40.0), Vector2(4.0, -50.0), glass_sheen, 2.0)
	draw_line(Vector2(-7.0, -24.0), Vector2(7.0, -38.0), Color(0.95, 0.98, 1.0, glint_alpha * 0.65), 1.0)
	if _interaction_focused:
		# Subtle warm golden highlight border when player is in interaction range.
		draw_rect(Rect2(-12.0, -56.0, 24.0, 52.0), Color(0.98, 0.86, 0.48, 0.55), false, 1.0)


func can_interact(actor: Node) -> bool:
	if not monitoring or actor == null or not is_instance_valid(actor):
		return false
	var player := actor as Node2D
	if player == null or not player.is_in_group(String(player_group)):
		return false
	if not _nearby_players.has(player) and not get_overlapping_bodies().has(player):
		return false
	if get_tree() != null and get_tree().paused:
		return false
	var pause_system := get_node_or_null("/root/PauseSystem")
	if pause_system == null or not pause_system.has_method("open_style_menu"):
		return false
	if pause_system.has_method("is_pause_menu_open") and bool(pause_system.call("is_pause_menu_open")):
		return false
	return true


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	var pause_system := get_node_or_null("/root/PauseSystem")
	if pause_system == null or not pause_system.has_method("open_style_menu"):
		return false
	pause_system.call("open_style_menu", default_character_id)
	var opened := (
		pause_system.has_method("is_pause_menu_open")
		and bool(pause_system.call("is_pause_menu_open"))
	)
	if opened:
		style_menu_opened.emit(actor, default_character_id)
	return opened


func get_interaction_action(_actor: Node) -> StringName:
	return interaction_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return interaction_prompt


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + Vector2(0.0, -76.0)


func set_interaction_focused(_actor: Node, focused: bool) -> void:
	if _interaction_focused == focused:
		return
	_interaction_focused = focused
	queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if body == null or not body.is_in_group(String(player_group)):
		return
	if not _nearby_players.has(body):
		_nearby_players.append(body)
	if body.has_method("register_interaction_candidate"):
		body.call("register_interaction_candidate", self)
	queue_redraw()


func _on_body_exited(body: Node2D) -> void:
	if body == null:
		return
	_nearby_players.erase(body)
	if body.has_method("unregister_interaction_candidate"):
		body.call("unregister_interaction_candidate", self)
	if _nearby_players.is_empty():
		_interaction_focused = false
	queue_redraw()


func _refresh_overlapping_players() -> void:
	if not is_inside_tree():
		return
	for body in get_overlapping_bodies():
		var body_2d := body as Node2D
		if body_2d != null and body_2d.is_in_group(String(player_group)):
			_on_body_entered(body_2d)
