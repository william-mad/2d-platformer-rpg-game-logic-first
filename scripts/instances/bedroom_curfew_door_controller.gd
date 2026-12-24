class_name BedroomCurfewDoorController
extends Node

## Sibling curfew controller for the player's bedroom InteriorDoor.
## Keeps InteriorDoor cleanly decoupled from MotherCareSystem and DialogueController:
## - Locks the bedroom door for the player once inside during curfew (22:00-06:00).
## - Keeps the door openable from the outside so the player can return to bed.
## - Intercepts exit attempts from inside during curfew and triggers "I need some sleep."
## - Displays a tasteful diegetic moonlit curfew badge above the door while active.

signal curfew_exit_blocked(actor: Node)

const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const PIXEL_FONT_PATH: String = "res://ui/fonts/PixelifySans-Variable.ttf"

@export var bedroom_door_path: NodePath = NodePath("../BedroomClassroomInteriorDoor")
@export var player_group: StringName = &"player"
@export var bedroom_is_negative_x: bool = true
@export var interaction_action: StringName = &"up"
@export var interaction_priority: int = 45
@export var curfew_prompt_text: String = "Bedtime curfew — sleep until 06:00"
@export var cue_offset: Vector2 = Vector2(-28.0, -136.0)

var _bedroom_door: InteriorDoor
var _request_area: Area2D
var _scene_root: Node
var _tracked_players: Dictionary = {}
var _cue_root: Node2D
var _cue_badge: _CurfewDoorCueBadge
var _cue_pulse_elapsed: float = 0.0
var _cue_bump_remaining: float = 0.0
var _reconcile_queued: bool = false
var _last_locked_state: bool = false


func _ready() -> void:
	if not is_in_group(&"bedroom_curfew_door_controller"):
		add_to_group(&"bedroom_curfew_door_controller")
	_scene_root = get_parent()
	_bedroom_door = get_node_or_null(bedroom_door_path) as InteriorDoor
	if _bedroom_door == null:
		push_warning("BedroomCurfewDoorController requires a bedroom InteriorDoor.")
		return

	_request_area = _bedroom_door.get_node_or_null("RequestArea") as Area2D
	if _request_area != null:
		_request_area.body_entered.connect(_on_request_area_body_entered)
		_request_area.body_exited.connect(_on_request_area_body_exited)

	_bedroom_door.passage_completed.connect(_on_door_passage_completed)
	_bedroom_door.door_opened.connect(_on_door_opened)
	_bedroom_door.door_closed.connect(_on_door_closed)

	var mother_care := _get_mother_care()
	if mother_care != null and mother_care.has_signal(&"curfew_state_changed"):
		var cb := Callable(self, "_on_curfew_state_changed")
		if not mother_care.is_connected(&"curfew_state_changed", cb):
			mother_care.connect(&"curfew_state_changed", cb)

	_build_curfew_cue()
	call_deferred("_sync_overlapping_players")
	_queue_reconcile()


func _exit_tree() -> void:
	for player_ref_value in _tracked_players.values():
		var player_ref := player_ref_value as WeakRef
		var player := player_ref.get_ref() as Node if player_ref != null else null
		if player != null and is_instance_valid(player) and player.has_method("unregister_interaction_candidate"):
			player.call("unregister_interaction_candidate", self)
	_tracked_players.clear()

	var mother_care := _get_mother_care()
	if mother_care != null and mother_care.has_signal(&"curfew_state_changed"):
		var cb := Callable(self, "_on_curfew_state_changed")
		if mother_care.is_connected(&"curfew_state_changed", cb):
			mother_care.disconnect(&"curfew_state_changed", cb)

	if _cue_root != null and is_instance_valid(_cue_root):
		_cue_root.queue_free()
	_cue_root = null
	_cue_badge = null


func _physics_process(delta: float) -> void:
	var curfew_now := _is_curfew_active()
	if curfew_now or _last_locked_state:
		reconcile_lock_state()
	_update_cue_animation(delta)


func reconcile_lock_state() -> void:
	_reconcile_queued = false
	if _bedroom_door == null or not is_instance_valid(_bedroom_door):
		return

	var curfew_now := _is_curfew_active()
	var player := _find_live_player()
	var player_inside := player != null and _is_on_bedroom_side(player)
	var should_lock := curfew_now and player_inside

	if should_lock:
		if not _bedroom_door.is_open():
			_set_door_allow_player(false)
		else:
			_set_door_allow_player(true)
	else:
		_set_door_allow_player(true)

	_last_locked_state = should_lock and not _bedroom_door.allow_player
	_update_curfew_cue_visibility(should_lock, player)


func can_interact(actor: Node) -> bool:
	if not _is_tracked_player(actor):
		return false
	return _is_curfew_blocking_actor(actor)


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	var actor_2d := actor as Node2D
	if actor_2d == null:
		return false
	curfew_exit_blocked.emit(actor)
	_cue_bump_remaining = 0.55
	var mother_care := _get_mother_care()
	if mother_care != null and mother_care.has_method("trigger_curfew_door_blocked_dialogue"):
		mother_care.call("trigger_curfew_door_blocked_dialogue", actor_2d)
	return true


func get_interaction_action(_actor: Node) -> StringName:
	return interaction_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return curfew_prompt_text


func get_interaction_position(_actor: Node) -> Vector2:
	return _bedroom_door.global_position if _bedroom_door != null else Vector2.ZERO


func get_interaction_prompt_position(actor: Node) -> Vector2:
	return get_interaction_position(actor) + Vector2(0.0, -104.0)


func is_curfew_cue_visible() -> bool:
	return _cue_root != null and is_instance_valid(_cue_root) and _cue_root.visible


func bump_curfew_cue() -> void:
	_cue_bump_remaining = 0.55


func would_teleport_bypass_curfew_lock(from_pos: Vector2, to_pos: Vector2) -> bool:
	if _bedroom_door == null or not is_instance_valid(_bedroom_door):
		return false
	if _bedroom_door.is_open():
		return false
	if not _is_curfew_active():
		return false
	var from_inside := _is_position_on_bedroom_side(from_pos)
	var to_inside := _is_position_on_bedroom_side(to_pos)
	# Block escaping out of the locked bedroom during curfew via clone transposition.
	return from_inside and not to_inside


func _is_position_on_bedroom_side(world_pos: Vector2) -> bool:
	if _bedroom_door == null or not is_instance_valid(_bedroom_door):
		return false
	if bedroom_is_negative_x:
		return world_pos.x < _bedroom_door.global_position.x
	return world_pos.x > _bedroom_door.global_position.x


func get_curfew_door_state() -> Dictionary:
	return {
		"curfew_active": _is_curfew_active(),
		"door_allow_player": _bedroom_door.allow_player if _bedroom_door != null else true,
		"cue_visible": is_curfew_cue_visible(),
		"cue_text": _cue_badge.status_text if _cue_badge != null else "",
	}


func _on_curfew_state_changed(_active: bool, _snapshot: Dictionary) -> void:
	reconcile_lock_state()


func _on_door_passage_completed(actor: Node, completed_door_id: StringName) -> void:
	if _bedroom_door == null or completed_door_id != _bedroom_door.door_id:
		return
	if actor != null and actor.is_in_group(String(player_group)):
		reconcile_lock_state()


func _on_door_opened(opened_door_id: StringName) -> void:
	if _bedroom_door == null or opened_door_id != _bedroom_door.door_id:
		return
	_set_door_allow_player(true)


func _on_door_closed(closed_door_id: StringName) -> void:
	if _bedroom_door == null or closed_door_id != _bedroom_door.door_id:
		return
	reconcile_lock_state()


func _sync_overlapping_players() -> void:
	if _request_area == null or not is_instance_valid(_request_area):
		return
	for body in _request_area.get_overlapping_bodies():
		_on_request_area_body_entered(body)


func _on_request_area_body_entered(body: Node2D) -> void:
	if body == null or not body.is_in_group(String(player_group)):
		return
	var body_id := int(body.get_instance_id())
	var existing_ref := _tracked_players.get(body_id) as WeakRef
	if existing_ref == null or existing_ref.get_ref() != body:
		_tracked_players[body_id] = weakref(body)
		if body.has_method("register_interaction_candidate"):
			body.call("register_interaction_candidate", self)
	reconcile_lock_state()


func _on_request_area_body_exited(body: Node2D) -> void:
	if body == null or not body.is_in_group(String(player_group)):
		return
	if body.has_method("unregister_interaction_candidate"):
		body.call("unregister_interaction_candidate", self)
	_tracked_players.erase(int(body.get_instance_id()))
	reconcile_lock_state()


func _set_door_allow_player(allowed: bool) -> void:
	if _bedroom_door == null or not is_instance_valid(_bedroom_door):
		return
	var previous := _bedroom_door.allow_player
	_bedroom_door.allow_player = allowed
	if _bedroom_door.allow_player != previous:
		var player := _find_live_player()
		if player != null and player.has_method("refresh_interaction_candidate"):
			player.call("refresh_interaction_candidate")


func _is_curfew_blocking_actor(actor: Node) -> bool:
	if _bedroom_door == null or not is_instance_valid(_bedroom_door):
		return false
	if _bedroom_door.is_open():
		return false
	if not _is_curfew_active():
		return false
	var actor_2d := actor as Node2D
	if actor_2d == null or not _is_on_bedroom_side(actor_2d):
		return false
	return not _bedroom_door.can_actor_use(actor)


func _is_tracked_player(actor: Node) -> bool:
	if actor == null or not is_instance_valid(actor):
		return false
	var actor_ref := _tracked_players.get(int(actor.get_instance_id())) as WeakRef
	return actor_ref != null and actor_ref.get_ref() == actor


func _is_curfew_active() -> bool:
	var mother_care := _get_mother_care()
	if mother_care != null and mother_care.has_method("is_curfew_active"):
		return bool(mother_care.call("is_curfew_active"))
	return false


func _get_mother_care() -> Node:
	return get_node_or_null(MOTHER_CARE_PATH)


func _find_live_player() -> Node2D:
	if not is_inside_tree():
		return null
	for candidate in get_tree().get_nodes_in_group(String(player_group)):
		if candidate is Node2D and _belongs_to_scene(candidate):
			return candidate as Node2D
	return null


func _belongs_to_scene(node: Node) -> bool:
	return (
		_scene_root != null
		and is_instance_valid(_scene_root)
		and (node == _scene_root or _scene_root.is_ancestor_of(node))
	)


func _is_on_bedroom_side(actor: Node2D) -> bool:
	if _bedroom_door == null or actor == null:
		return false
	if bedroom_is_negative_x:
		return actor.global_position.x < _bedroom_door.global_position.x
	return actor.global_position.x > _bedroom_door.global_position.x


func _queue_reconcile() -> void:
	if _reconcile_queued or not is_inside_tree():
		return
	_reconcile_queued = true
	call_deferred("reconcile_lock_state")


func _build_curfew_cue() -> void:
	if _scene_root == null or _bedroom_door == null:
		return
	_cue_root = Node2D.new()
	_cue_root.name = "BedroomCurfewDoorCue"
	_cue_root.z_index = 42
	_cue_root.visible = false
	_cue_root.position = _bedroom_door.position + cue_offset

	_cue_badge = _CurfewDoorCueBadge.new()
	_cue_badge.name = "Badge"
	_cue_root.add_child(_cue_badge)
	_scene_root.add_child.call_deferred(_cue_root)


func _update_curfew_cue_visibility(should_lock: bool, player: Node2D) -> void:
	if _cue_root == null or not is_instance_valid(_cue_root):
		return
	var dialogue := get_node_or_null("/root/DialogueController")
	var dialogue_active := (
		dialogue != null
		and dialogue.has_method("is_dialogue_active")
		and bool(dialogue.call("is_dialogue_active"))
	)
	var show_cue := should_lock and not dialogue_active and not _is_window_peek_active()
	_cue_root.visible = show_cue
	if not show_cue or _cue_badge == null:
		return
	var player_at_door := player != null and _is_tracked_player(player)
	var next_text := "SLEEP UNTIL 06:00" if player_at_door else "CURFEW · 06:00"
	if _cue_badge.status_text != next_text or _cue_badge.highlighted != player_at_door:
		_cue_badge.status_text = next_text
		_cue_badge.highlighted = player_at_door
		_cue_badge.queue_redraw()


func _update_cue_animation(delta: float) -> void:
	if _cue_root == null or not is_instance_valid(_cue_root) or not _cue_root.visible:
		return
	_cue_pulse_elapsed += maxf(delta, 0.0)
	if _cue_bump_remaining > 0.0:
		_cue_bump_remaining = maxf(0.0, _cue_bump_remaining - maxf(delta, 0.0))
	var bob := sin(_cue_pulse_elapsed * 2.4) * 1.5
	var shake := sin(_cue_bump_remaining * 34.0) * 2.5 * (_cue_bump_remaining / 0.55) if _cue_bump_remaining > 0.0 else 0.0
	_cue_root.position = _bedroom_door.position + cue_offset + Vector2(shake, bob)
	if _cue_badge != null:
		_cue_badge.pulse_phase = _cue_pulse_elapsed
		_cue_badge.queue_redraw()


func _is_window_peek_active() -> bool:
	if _scene_root == null or not is_instance_valid(_scene_root):
		return false
	var peek := _scene_root.get_node_or_null("WindowPeekController")
	if peek != null and peek.has_method("is_peeking"):
		return bool(peek.call("is_peeking"))
	return false


class _CurfewDoorCueBadge extends Node2D:
	var status_text: String = "CURFEW · 06:00"
	var highlighted: bool = false
	var pulse_phase: float = 0.0
	var _font: Font

	func _ready() -> void:
		if ResourceLoader.exists(PIXEL_FONT_PATH):
			_font = load(PIXEL_FONT_PATH) as Font

	func _draw() -> void:
		var glow := 0.5 + 0.5 * sin(pulse_phase * 2.8)
		var width := 104.0 if highlighted else 92.0
		var height := 20.0
		var rect := Rect2(-width * 0.5, -height * 0.5, width, height)

		var bg := Color(0.11, 0.125, 0.21, 0.92) if highlighted else Color(0.10, 0.11, 0.18, 0.84)
		var border := Color(0.92, 0.78, 0.44, 0.95) if highlighted else Color(0.68, 0.72, 0.90, 0.72 + glow * 0.18)

		draw_rect(rect, bg, true)
		draw_rect(rect, border, false, 1.0)

		# Small golden crescent moon emblem on the left.
		var moon_center := Vector2(rect.position.x + 11.0, 0.0)
		var moon_color := Color(0.98, 0.86, 0.52, 0.92 + glow * 0.08)
		draw_circle(moon_center, 4.5, moon_color)
		draw_circle(moon_center + Vector2(2.4, -1.2), 3.6, bg)

		var draw_font := _font if _font != null else ThemeDB.fallback_font
		if draw_font != null:
			var text_pos := Vector2(rect.position.x + 20.0, 3.5)
			var text_color := Color(1.0, 0.95, 0.82, 0.98) if highlighted else Color(0.88, 0.90, 0.98, 0.92)
			draw_string(draw_font, text_pos, status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, text_color)
