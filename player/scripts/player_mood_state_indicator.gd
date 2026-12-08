class_name PlayerMoodStateIndicator extends Node

## World-space mood/state emote balloon attached to the Player.
## Surfaces downed, sleeping, resting/sitting, eating, and high hunger/sleep needs.

const MoodIcons = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_mood_state_icons.gd"
)
const BadgeVisualScene = preload(
	"res://scripts/systems/npc_behavior/feedback/character_mood_badge_visual.tscn"
)
const BadgeVisual = preload(
	"res://scripts/systems/npc_behavior/feedback/character_mood_badge_visual.gd"
)

@export var indicator_enabled: bool = true:
	set(next):
		indicator_enabled = next
		refresh_now()
@export_range(0.0, 100.0, 1.0) var hunger_mood_threshold: float = 75.0
@export_range(0.0, 100.0, 1.0) var sleep_mood_threshold: float = 75.0
@export_range(0.05, 1.0, 0.05, "suffix:s") var poll_interval_seconds: float = 0.25

var _player: Node2D
var _visual: BadgeVisual
var _poll_elapsed: float = 0.0

var _burst_remaining: float = 0.0
var _burst_duration_total: float = 0.0
var _burst_icon_key: StringName = &""
var _burst_tone: StringName = &"neutral"
var _burst_motion_style: StringName = &"pulse"
var _burst_reason: StringName = &""

var _active_badge: Dictionary = {}
var _visual_visible: bool = false
var _visual_attach_pending: bool = false


func _ready() -> void:
	_bind_parent_player()


func _enter_tree() -> void:
	if _player != null and is_instance_valid(_player):
		_attach_visual_if_needed()
		refresh_now()


func _exit_tree() -> void:
	_unbind_player_signals()
	if _visual != null and is_instance_valid(_visual):
		_visual.clear_badge()
		_visual.queue_free()
	_visual = null
	_visual_visible = false
	_active_badge = {}
	set_process(false)


func trigger_temporary_badge(
	icon_key: StringName,
	duration_seconds: float = 2.4,
	tone: StringName = &"",
	motion_style: StringName = &"pulse",
	reason: StringName = &"manual"
) -> void:
	if icon_key == &"" or MoodIcons.get_icon_frames(icon_key).is_empty():
		return
	var clamped_duration := maxf(duration_seconds, 0.1)
	_burst_icon_key = icon_key
	_burst_duration_total = clamped_duration
	_burst_remaining = clamped_duration
	_burst_tone = tone if tone != &"" else MoodIcons.get_default_tone_for_icon(icon_key)
	_burst_motion_style = motion_style if motion_style != &"" else &"pulse"
	_burst_reason = reason
	refresh_now()


func refresh_now() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_attach_visual_if_needed()
	_apply_desired_badge()


func get_active_badge_descriptor() -> Dictionary:
	if not _visual_visible or _active_badge.is_empty():
		return {}
	var copy := _active_badge.duplicate(true)
	copy["visible"] = true
	if _visual != null and is_instance_valid(_visual):
		copy["opacity"] = _visual.modulate.a
		copy["anchor_position"] = _visual.position
	return copy


func get_visual_node() -> BadgeVisual:
	return _visual


func _process(delta: float) -> void:
	if not indicator_enabled or _player == null or not is_instance_valid(_player):
		set_process(false)
		return

	var needs_apply: bool = false
	if _burst_remaining > 0.0:
		_burst_remaining = maxf(_burst_remaining - delta, 0.0)
		if _burst_remaining <= 0.0:
			_burst_icon_key = &""
			needs_apply = true
		elif (
			_visual != null
			and is_instance_valid(_visual)
			and _visual_visible
			and StringName(_active_badge.get("reason", &"")) == _burst_reason
		):
			_visual.set_badge_opacity(_compute_burst_fade_alpha())

	if _visual != null and is_instance_valid(_visual) and _visual_visible:
		_visual.position = MoodIcons.resolve_collision_free_badge_anchor(
			_player,
			_visual.get_active_frame_style(),
			true
		)

	_poll_elapsed += delta
	if _poll_elapsed >= poll_interval_seconds or needs_apply:
		_poll_elapsed = 0.0
		_apply_desired_badge()


func _bind_parent_player() -> void:
	var candidate := get_parent() as Node2D
	if candidate == null:
		set_process(false)
		return
	_player = candidate
	if _player.has_signal(&"hunger_changed"):
		var cb := Callable(self, "_on_player_hunger_changed")
		if not _player.is_connected(&"hunger_changed", cb):
			_player.connect(&"hunger_changed", cb)
	_attach_visual_if_needed()
	_apply_desired_badge()
	set_process(indicator_enabled)


func _unbind_player_signals() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _player.has_signal(&"hunger_changed"):
		var cb := Callable(self, "_on_player_hunger_changed")
		if _player.is_connected(&"hunger_changed", cb):
			_player.disconnect(&"hunger_changed", cb)


func _on_player_hunger_changed(_current_hunger: float, _changed_by: float) -> void:
	refresh_now()


func _attach_visual_if_needed() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var anchor := MoodIcons.resolve_character_head_anchor(_player, true)
	if _visual != null and is_instance_valid(_visual):
		if _visual.get_parent() == _player:
			_visual.position = anchor
			return
		_visual.queue_free()
		_visual = null

	var existing := _player.get_node_or_null("CharacterMoodBadgeVisual") as BadgeVisual
	if existing != null and is_instance_valid(existing):
		_visual = existing
		_visual.position = anchor
		return

	if not _player.is_node_ready():
		if not _visual_attach_pending:
			_visual_attach_pending = true
			call_deferred("_deferred_attach_visual", _player.get_instance_id())
		return

	_create_and_attach_visual(anchor)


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
	_create_and_attach_visual(MoodIcons.resolve_character_head_anchor(_player, true))
	_apply_desired_badge()


func _create_and_attach_visual(anchor: Vector2) -> void:
	_visual_attach_pending = false
	if _player == null or not is_instance_valid(_player):
		return
	var visual_instance := BadgeVisualScene.instantiate() as BadgeVisual
	if visual_instance == null:
		return
	visual_instance.name = "CharacterMoodBadgeVisual"
	visual_instance.position = anchor
	_player.add_child(visual_instance)
	_visual = visual_instance


func _resolve_desired_badge() -> Dictionary:
	if (
		not indicator_enabled
		or not is_inside_tree()
		or _player == null
		or not is_instance_valid(_player)
		or not _player.is_inside_tree()
	):
		return {}

	if bool(_player.get("dead")):
		return {}

	var state_name := _resolve_player_state_name()
	if state_name == &"Hidden":
		return {}

	var dialogue := get_node_or_null("/root/DialogueController") if is_inside_tree() else null
	if (
		dialogue != null
		and dialogue.has_method("is_dialogue_active")
		and bool(dialogue.call("is_dialogue_active"))
	):
		return {}

	if bool(_player.get("is_downed")) or state_name == &"Downed":
		return {
			"icon_key": &"downed",
			"tone": &"neutral",
			"motion_style": &"orbit",
			"reason": &"player_downed",
		}

	if _burst_remaining > 0.0 and _burst_icon_key != &"":
		return {
			"icon_key": _burst_icon_key,
			"tone": _burst_tone,
			"motion_style": _burst_motion_style,
			"reason": _burst_reason,
			"alpha": _compute_burst_fade_alpha(),
		}

	var spot_action: StringName = StringName(_player.get("active_spot_action"))
	if spot_action == &"sleep":
		return {
			"icon_key": &"sleep",
			"tone": &"calm",
			"motion_style": &"bob",
			"reason": &"player_sleep",
		}
	if spot_action == &"rest" or state_name == &"Sit":
		return {
			"icon_key": &"rest",
			"tone": &"calm",
			"motion_style": &"bob",
			"reason": &"player_rest",
		}
	if spot_action == &"eat":
		return {
			"icon_key": &"eating",
			"tone": &"neutral",
			"motion_style": &"bob",
			"reason": &"player_eat",
		}

	var hunger_value: float = float(_player.get("hunger"))
	if hunger_value >= hunger_mood_threshold:
		return {
			"icon_key": &"hunger",
			"tone": &"neutral",
			"motion_style": &"bob",
			"reason": &"player_hunger",
		}

	var sleep_value: float = float(_player.get("sleep_need"))
	if sleep_value >= sleep_mood_threshold:
		return {
			"icon_key": &"sleepy",
			"tone": &"calm",
			"motion_style": &"bob",
			"reason": &"player_sleepy",
		}

	return {}


func _apply_desired_badge() -> void:
	set_process(indicator_enabled and _player != null and is_instance_valid(_player))
	if _visual == null or not is_instance_valid(_visual):
		_visual_visible = false
		_active_badge = {}
		return

	var desired := _resolve_desired_badge()
	if desired.is_empty():
		if _visual_visible or _visual.visible:
			_visual.clear_badge()
		_visual_visible = false
		_active_badge = {}
		return

	var next_key := StringName(desired.get("icon_key", &""))
	var next_tone := StringName(desired.get("tone", &""))
	var next_motion := StringName(desired.get("motion_style", &"bob"))
	var next_frame_style := StringName(
		desired.get("frame_style", MoodIcons.get_default_frame_style_for_icon(next_key))
	)
	var next_alpha := float(desired.get("alpha", 1.0))

	_visual.position = MoodIcons.resolve_collision_free_badge_anchor(
		_player,
		next_frame_style,
		true
	)
	if (
		not _visual_visible
		or _visual.get_active_icon_key() != next_key
		or _visual.get_active_tone() != next_tone
		or _visual.get_active_frame_style() != next_frame_style
	):
		_visual.show_badge(next_key, next_tone, next_motion, false, next_frame_style)
	_visual.set_badge_opacity(next_alpha)
	_visual_visible = _visual.visible
	_active_badge = desired.duplicate(true)
	_active_badge["frame_style"] = next_frame_style


func _resolve_player_state_name() -> StringName:
	if _player == null:
		return &""
	var states_variant: Variant = _player.get("states")
	if states_variant is Array and not (states_variant as Array).is_empty():
		var current_node: Variant = _player.get("current_state")
		if current_node is Node and is_instance_valid(current_node):
			return StringName((current_node as Node).name)
	return &""


func _compute_burst_fade_alpha() -> float:
	var fade_seconds := minf(0.3, _burst_duration_total)
	if fade_seconds <= 0.0 or _burst_remaining >= fade_seconds:
		return 1.0
	return clampf(_burst_remaining / fade_seconds, 0.0, 1.0)
