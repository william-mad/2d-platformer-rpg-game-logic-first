class_name PlayerInteractionPrompt extends Node

## World-space controller that displays an animated key-press prompt above the
## player's currently focused InteractionRouter target or overlapping hidden spot.

const PromptCatalog = preload(
	"res://scripts/ui/interaction_key_prompt_catalog.gd"
)
const PromptScene = preload(
	"res://scenes/ui/interaction_key_prompt.tscn"
)
const PromptVisual = preload(
	"res://scripts/ui/interaction_key_prompt.gd"
)

@export var prompt_enabled: bool = true:
	set(next):
		prompt_enabled = next
		refresh_now()

@export_range(0.02, 0.5, 0.01, "suffix:s") var refresh_interval_seconds: float = 0.05

var _player: Node2D
var _router: InteractionRouter
var _visual: PromptVisual
var _active_target: Node
var _active_action: StringName = &""
var _visual_attach_pending: bool = false
var _refresh_elapsed: float = 0.0
var _connected_settings: Node


func _ready() -> void:
	_bind_parent_player()
	_connect_game_settings()


func _enter_tree() -> void:
	if _player != null and is_instance_valid(_player):
		_attach_visual_if_needed()
		refresh_now()


func _exit_tree() -> void:
	_unbind_router_signals()
	_disconnect_game_settings()
	if _visual != null and is_instance_valid(_visual):
		_visual.hide_prompt()
		_visual.queue_free()
	_visual = null
	_active_target = null
	_active_action = &""
	set_process(false)


func _process(delta: float) -> void:
	if not prompt_enabled or _player == null or not is_instance_valid(_player):
		set_process(false)
		return

	_refresh_elapsed += delta
	if _refresh_elapsed >= refresh_interval_seconds or (
		_visual != null and _visual.is_prompt_visible()
	):
		_refresh_elapsed = 0.0
		_apply_desired_prompt()


func refresh_now() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_attach_visual_if_needed()
	_apply_desired_prompt()


func get_visual_node() -> PromptVisual:
	return _visual


func get_active_target() -> Node:
	return _active_target if is_instance_valid(_active_target) else null


func get_active_action() -> StringName:
	return _active_action


func _bind_parent_player() -> void:
	var candidate := get_parent() as Node2D
	if candidate == null:
		set_process(false)
		return
	_player = candidate
	_router = _player.get_node_or_null("InteractionRouter") as InteractionRouter
	if _router != null and not _router.focused_interactable_changed.is_connected(
		_on_focused_interactable_changed
	):
		_router.focused_interactable_changed.connect(_on_focused_interactable_changed)
	_attach_visual_if_needed()
	_apply_desired_prompt()
	set_process(prompt_enabled)


func _unbind_router_signals() -> void:
	if _router != null and is_instance_valid(_router):
		if _router.focused_interactable_changed.is_connected(_on_focused_interactable_changed):
			_router.focused_interactable_changed.disconnect(_on_focused_interactable_changed)
	_router = null


func _on_focused_interactable_changed(_previous: Node, _current: Node) -> void:
	refresh_now()


func _connect_game_settings() -> void:
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null or settings == _connected_settings:
		return
	_disconnect_game_settings()
	_connected_settings = settings
	var cb := Callable(self, "_on_input_bindings_changed")
	if settings.has_signal(&"input_bindings_changed") and not settings.is_connected(&"input_bindings_changed", cb):
		settings.connect(&"input_bindings_changed", cb)


func _disconnect_game_settings() -> void:
	if _connected_settings == null or not is_instance_valid(_connected_settings):
		_connected_settings = null
		return
	var cb := Callable(self, "_on_input_bindings_changed")
	if _connected_settings.has_signal(&"input_bindings_changed") and _connected_settings.is_connected(&"input_bindings_changed", cb):
		_connected_settings.disconnect(&"input_bindings_changed", cb)
	_connected_settings = null


func _on_input_bindings_changed(action_name: StringName) -> void:
	if _visual != null and is_instance_valid(_visual) and _visual.is_prompt_visible():
		if action_name == &"" or action_name == _active_action:
			_visual.refresh_binding_visual()


func _attach_visual_if_needed() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _visual != null and is_instance_valid(_visual):
		if _visual.get_parent() == _player:
			return
		_visual.queue_free()
		_visual = null

	var existing := _player.get_node_or_null("InteractionKeyPrompt") as PromptVisual
	if existing != null and is_instance_valid(existing):
		_visual = existing
		return

	if not _player.is_node_ready():
		if not _visual_attach_pending:
			_visual_attach_pending = true
			call_deferred("_deferred_attach_visual", _player.get_instance_id())
		return

	_create_and_attach_visual()


func _deferred_attach_visual(expected_player_instance_id: int) -> void:
	_visual_attach_pending = false
	if (
		_player == null
		or not is_instance_valid(_player)
		or _player.get_instance_id() != expected_player_instance_id
		or not _player.is_inside_tree()
	):
		return
	if _visual != null and is_instance_valid(_visual) and _visual.get_parent() == _player:
		return
	_create_and_attach_visual()
	_apply_desired_prompt()


func _create_and_attach_visual() -> void:
	_visual_attach_pending = false
	if _player == null or not is_instance_valid(_player):
		return
	var visual_instance := PromptScene.instantiate() as PromptVisual
	if visual_instance == null:
		return
	visual_instance.name = "InteractionKeyPrompt"
	_player.add_child(visual_instance)
	_visual = visual_instance


func _resolve_desired_prompt() -> Dictionary:
	if (
		not prompt_enabled
		or _player == null
		or not is_instance_valid(_player)
		or not _player.is_inside_tree()
	):
		return {}

	if bool(_player.get("dead")) or bool(_player.get("is_downed")):
		return {}

	if _router == null or not _router.enabled:
		return {}

	var state_name := _resolve_player_state_name()
	if state_name in [&"Hidden", &"Sit", &"Downed"]:
		return {}

	var dialogue := get_node_or_null("/root/DialogueController")
	if (
		dialogue != null
		and dialogue.has_method("is_dialogue_active")
		and bool(dialogue.call("is_dialogue_active"))
	):
		return {}

	var focused := _router.get_focused_interactable()
	if focused != null and is_instance_valid(focused):
		if _is_hard_player_block():
			return {}
		var action_name := _resolve_candidate_action(focused)
		var prompt_pos := PromptCatalog.resolve_interactable_prompt_position(focused, _player)
		return {
			"target": focused,
			"action": action_name,
			"position": prompt_pos,
		}

	var block_reason := _get_player_world_interaction_block_reason()
	if (
		(block_reason == &"" or block_reason == &"player_not_grounded")
		and state_name in [&"Idle", &"Run", &"Walk", &"Jump", &"Fall"]
	):
		var airborne := (
			state_name in [&"Jump", &"Fall"]
			or block_reason == &"player_not_grounded"
		)
		var hidden_spot := _find_closest_overlapping_hidden_spot(airborne)
		if hidden_spot != null:
			var hide_pos := hidden_spot.global_position + Vector2(0.0, -64.0)
			if hidden_spot.has_method("get_interaction_prompt_position"):
				var explicit_pos: Variant = hidden_spot.call(
					"get_interaction_prompt_position", _player
				)
				if explicit_pos is Vector2:
					hide_pos = explicit_pos as Vector2
			return {
				"target": hidden_spot,
				"action": &"charm",
				"position": hide_pos,
			}

	return {}


func _apply_desired_prompt() -> void:
	set_process(prompt_enabled and _player != null and is_instance_valid(_player))
	if _visual == null or not is_instance_valid(_visual):
		_active_target = null
		_active_action = &""
		return

	var desired := _resolve_desired_prompt()
	if desired.is_empty():
		if _visual.is_prompt_visible() or _active_target != null:
			_visual.hide_prompt()
		_active_target = null
		_active_action = &""
		return

	var next_target := desired.get("target") as Node
	var next_action := StringName(desired.get("action", &"charm"))
	var next_pos: Vector2 = desired.get("position", Vector2.ZERO)

	_active_target = next_target
	_active_action = next_action
	_visual.show_for_action(next_action, next_pos)


func _resolve_candidate_action(interactable: Node) -> StringName:
	if interactable != null and interactable.has_method("get_interaction_action"):
		var raw_action: Variant = interactable.call("get_interaction_action", _player)
		var action := StringName(String(raw_action))
		if action != &"":
			return action
	return _router.interaction_action if _router != null else &"charm"


func _is_hard_player_block() -> bool:
	var reason := _get_player_world_interaction_block_reason()
	return reason in [
		&"player_control_claimed",
		&"player_downed",
		&"player_dead_or_game_over",
		&"player_movement_locked",
		&"player_spot_action_active",
		&"scene_transition_in_progress",
		&"interaction_ui_open",
	]


func _get_player_world_interaction_block_reason() -> StringName:
	if _player != null and _player.has_method("get_world_interaction_block_reason"):
		return StringName(_player.call("get_world_interaction_block_reason"))
	return &""


func _resolve_player_state_name() -> StringName:
	if _player == null:
		return &""
	var states_variant: Variant = _player.get("states")
	if states_variant is Array and not (states_variant as Array).is_empty():
		var current_node: Variant = _player.get("current_state")
		if current_node is Node and is_instance_valid(current_node):
			return StringName((current_node as Node).name)
	return &""


func _find_closest_overlapping_hidden_spot(airborne_only: bool = false) -> Node2D:
	if _player == null or not _player.is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var closest: Node2D = null
	var closest_distance_sq := INF
	for candidate in tree.get_nodes_in_group("hidden_spot"):
		var spot := candidate as Node2D
		if spot == null or not is_instance_valid(spot) or not spot.is_visible_in_tree():
			continue
		if airborne_only:
			if not spot.has_method("allows_airborne_hide") or not bool(spot.call("allows_airborne_hide")):
				continue
		if not _player_overlaps_hidden_spot(spot):
			continue
		var dist_sq := _player.global_position.distance_squared_to(spot.global_position)
		if dist_sq < closest_distance_sq:
			closest_distance_sq = dist_sq
			closest = spot
	return closest


func _player_overlaps_hidden_spot(spot: Node2D) -> bool:
	if spot.has_method("contains_player"):
		return bool(spot.call("contains_player", _player))
	var area := spot as Area2D
	if area == null or not area.monitoring:
		return false
	return area.overlaps_body(_player) or area.get_overlapping_bodies().has(_player)
