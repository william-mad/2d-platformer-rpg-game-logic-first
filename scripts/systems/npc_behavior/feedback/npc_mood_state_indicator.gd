class_name NpcMoodStateIndicator extends Node

## World-space mood and state badge controller for NPCs.
## Displays animated pixel-art emote balloons for ongoing states (Talk, Sleep, Rest,
## Eat, Work, Recreation, Flee, Downed), timed bursts (entering Fight for ~2.4s,
## anger spikes), and ambient high needs/moods (anger, hunger, sleepiness, tired, bored).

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
		_refresh_indicator()
@export var require_nearby_player: bool = true
@export_range(32.0, 1024.0, 1.0, "suffix:px") var visibility_distance: float = 340.0
@export_range(0.05, 1.0, 0.05, "suffix:s") var visibility_check_interval_seconds: float = 0.25

@export_group("Timed Cues")
@export_range(0.5, 10.0, 0.1, "suffix:s") var fight_entry_duration_seconds: float = 2.4
@export_range(0.0, 2.0, 0.05, "suffix:s") var fight_fade_out_seconds: float = 0.35
@export_range(0.5, 10.0, 0.1, "suffix:s") var anger_burst_duration_seconds: float = 2.4
@export_range(1.0, 100.0, 1.0) var anger_spike_minimum_delta: float = 5.0
@export_range(0.0, 100.0, 1.0) var anger_spike_minimum_value: float = 25.0

@export_group("Ambient Mood Thresholds")
@export_range(0.0, 100.0, 1.0) var anger_mood_threshold: float = 55.0
@export_range(0.0, 100.0, 1.0) var hunger_mood_threshold: float = 70.0
@export_range(0.0, 100.0, 1.0) var sleep_mood_threshold: float = 75.0
@export_range(0.0, 100.0, 1.0) var tired_mood_threshold: float = 50.0
@export_range(0.0, 100.0, 1.0) var boredom_mood_threshold: float = 70.0
@export_range(0.0, 100.0, 1.0) var fear_mood_threshold: float = 60.0

@export_group("Layout")
@export var use_dynamic_head_anchor: bool = true
@export var anchor_offset_adjustment: Vector2 = Vector2.ZERO

var _machine: NpcStateMachine
var _presenter: Node
var _npc: Node2D
var _talk_state: Node
var _visual: BadgeVisual
var _player_ref: WeakRef
var _relationships_ref: WeakRef
var _gameplay_flow_ref: WeakRef

var _fight_entry_remaining: float = 0.0
var _burst_remaining: float = 0.0
var _burst_duration_total: float = 0.0
var _burst_icon_key: StringName = &""
var _burst_tone: StringName = &"alert"
var _burst_motion_style: StringName = &"pulse"
var _burst_reason: StringName = &""

var _last_known_broad_anger: float = 0.0
var _directed_anger_peak: float = 0.0
var _directed_fear_peak: float = 0.0
var _visibility_poll_elapsed: float = 0.0

var _desired_badge: Dictionary = {}
var _active_badge: Dictionary = {}
var _visual_visible: bool = false
var _visual_attach_pending: bool = false


func _ready() -> void:
	set_process(false)


func _enter_tree() -> void:
	_bind_autoload_signals()
	if _machine != null and is_instance_valid(_machine):
		_attach_visual_if_needed()
		_refresh_directed_relationship_peaks()
		_refresh_indicator()


func _exit_tree() -> void:
	_unbind_autoload_signals()
	if _visual != null and is_instance_valid(_visual):
		_visual.clear_badge()
		_visual.queue_free()
	_visual = null
	if _talk_state != null and is_instance_valid(_talk_state):
		_disconnect_talk_signals(_talk_state)
	_talk_state = null
	_visual_visible = false
	_active_badge = {}
	set_process(false)


func bind(machine: NpcStateMachine, presenter: Node = null) -> void:
	var previous_machine := _machine
	if previous_machine != null and is_instance_valid(previous_machine) and previous_machine != machine:
		_disconnect_machine_signals(previous_machine)
	if _talk_state != null and is_instance_valid(_talk_state):
		_disconnect_talk_signals(_talk_state)
	_talk_state = null

	var previous_presenter := _presenter
	if previous_presenter != null and is_instance_valid(previous_presenter) and previous_presenter != presenter:
		_disconnect_presenter_signals(previous_presenter)

	_machine = machine
	_presenter = presenter
	var next_npc: Node2D = machine.npc if machine != null else null
	if next_npc != _npc:
		if _visual != null and is_instance_valid(_visual):
			_visual.clear_badge()
			_visual.queue_free()
		_visual = null
		_visual_visible = false
		_active_badge = {}
		_player_ref = null

	_npc = next_npc
	_visual_attach_pending = false
	_fight_entry_remaining = 0.0
	_burst_remaining = 0.0
	_burst_icon_key = &""
	_directed_anger_peak = 0.0
	_directed_fear_peak = 0.0

	if _machine != null:
		_connect_machine_signals(_machine)
		_last_known_broad_anger = _get_machine_value(&"anger")
		_talk_state = _machine.get_state(&"Talk")
		if _talk_state != null:
			_connect_talk_signals(_talk_state)
	if _presenter != null:
		_connect_presenter_signals(_presenter)

	_bind_autoload_signals()
	_refresh_directed_relationship_peaks()
	_attach_visual_if_needed()
	_refresh_indicator()


func refresh_now() -> void:
	_refresh_directed_relationship_peaks()
	_refresh_indicator()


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
	_refresh_indicator()


func get_active_badge_descriptor() -> Dictionary:
	if not _visual_visible or _active_badge.is_empty():
		return {}
	var copy := _active_badge.duplicate(true)
	copy["visible"] = true
	copy["fight_entry_remaining_seconds"] = _fight_entry_remaining
	copy["burst_remaining_seconds"] = _burst_remaining
	if _visual != null and is_instance_valid(_visual):
		copy["opacity"] = _visual.modulate.a
		copy["anchor_position"] = _visual.position
	return copy


func get_visual_node() -> BadgeVisual:
	return _visual


func _process(delta: float) -> void:
	var needs_refresh: bool = false

	if _fight_entry_remaining > 0.0:
		_fight_entry_remaining = maxf(_fight_entry_remaining - delta, 0.0)
		if _fight_entry_remaining <= 0.0:
			needs_refresh = true
		elif _visual != null and is_instance_valid(_visual) and _visual_visible and StringName(_active_badge.get("reason", &"")) == &"fight_entry":
			_visual.set_badge_opacity(_compute_fight_fade_alpha())

	if _burst_remaining > 0.0:
		_burst_remaining = maxf(_burst_remaining - delta, 0.0)
		if _burst_remaining <= 0.0:
			_burst_icon_key = &""
			needs_refresh = true
		elif _visual != null and is_instance_valid(_visual) and _visual_visible and StringName(_active_badge.get("reason", &"")) == _burst_reason:
			_visual.set_badge_opacity(_compute_burst_fade_alpha())

	if needs_refresh:
		_refresh_indicator()
		return

	var active_icon := StringName(_desired_badge.get("icon_key", &""))
	if active_icon in [&"talking_approach", &"talking"]:
		var expected_key := &"talking_approach" if _is_talk_state_approaching() else &"talking"
		var overlay_name := _get_overlay_state_name()
		var primary_name := _get_primary_state_name()
		if (
			(primary_name == &"Talk" or overlay_name == &"Talk")
			and active_icon != expected_key
		):
			_refresh_indicator()
			return

	if not _desired_badge.is_empty() and require_nearby_player:
		_visibility_poll_elapsed += delta
		if _visibility_poll_elapsed >= visibility_check_interval_seconds:
			_visibility_poll_elapsed = 0.0
			_apply_resolved_badge()


func _attach_visual_if_needed() -> void:
	if _npc == null or not is_instance_valid(_npc):
		return
	var anchor := _compute_anchor_offset()
	if _visual != null and is_instance_valid(_visual):
		if _visual.get_parent() == _npc:
			_visual.position = anchor
			return
		_visual.queue_free()
		_visual = null

	var existing := _npc.get_node_or_null("CharacterMoodBadgeVisual") as BadgeVisual
	if existing != null and is_instance_valid(existing):
		_visual = existing
		_visual.position = anchor
		return

	if not _npc.is_node_ready():
		if not _visual_attach_pending:
			_visual_attach_pending = true
			call_deferred("_deferred_attach_visual", _npc.get_instance_id())
		return

	_create_and_attach_visual(anchor)


func _deferred_attach_visual(expected_npc_instance_id: int) -> void:
	_visual_attach_pending = false
	if (
		_npc == null
		or not is_instance_valid(_npc)
		or _npc.get_instance_id() != expected_npc_instance_id
		or not _npc.is_inside_tree()
	):
		return
	if _visual != null and is_instance_valid(_visual) and _visual.get_parent() == _npc:
		return
	_create_and_attach_visual(_compute_anchor_offset())
	_apply_resolved_badge()


func _create_and_attach_visual(anchor: Vector2) -> void:
	_visual_attach_pending = false
	if _npc == null or not is_instance_valid(_npc):
		return
	var visual_instance := BadgeVisualScene.instantiate() as BadgeVisual
	if visual_instance == null:
		return
	visual_instance.name = "CharacterMoodBadgeVisual"
	visual_instance.position = anchor
	_npc.add_child(visual_instance)
	_visual = visual_instance


func _compute_anchor_offset() -> Vector2:
	if not use_dynamic_head_anchor:
		return Vector2(0.0, -82.0) + anchor_offset_adjustment
	return MoodIcons.resolve_character_head_anchor(_npc, true) + anchor_offset_adjustment


func _connect_machine_signals(machine: NpcStateMachine) -> void:
	var state_cb := Callable(self, "_on_state_changed")
	if not machine.state_changed.is_connected(state_cb):
		machine.state_changed.connect(state_cb)
	var values_cb := Callable(self, "_on_values_changed")
	if not machine.values_changed.is_connected(values_cb):
		machine.values_changed.connect(values_cb)
	var replaced_cb := Callable(self, "_on_values_replaced")
	if not machine.values_replaced.is_connected(replaced_cb):
		machine.values_replaced.connect(replaced_cb)


func _disconnect_machine_signals(machine: NpcStateMachine) -> void:
	var state_cb := Callable(self, "_on_state_changed")
	if machine.state_changed.is_connected(state_cb):
		machine.state_changed.disconnect(state_cb)
	var values_cb := Callable(self, "_on_values_changed")
	if machine.values_changed.is_connected(values_cb):
		machine.values_changed.disconnect(values_cb)
	var replaced_cb := Callable(self, "_on_values_replaced")
	if machine.values_replaced.is_connected(replaced_cb):
		machine.values_replaced.disconnect(replaced_cb)


func _connect_talk_signals(talk_state: Node) -> void:
	if talk_state.has_signal(&"talk_started"):
		var cb := Callable(self, "_on_talk_started")
		if not talk_state.is_connected(&"talk_started", cb):
			talk_state.connect(&"talk_started", cb)


func _disconnect_talk_signals(talk_state: Node) -> void:
	if talk_state.has_signal(&"talk_started"):
		var cb := Callable(self, "_on_talk_started")
		if talk_state.is_connected(&"talk_started", cb):
			talk_state.disconnect(&"talk_started", cb)


func _on_talk_started(_talker: Node2D, _partner: Node2D) -> void:
	_refresh_indicator()


func _connect_presenter_signals(presenter: Node) -> void:
	if presenter.has_signal(&"cue_visibility_changed"):
		var cb := Callable(self, "_on_presenter_cue_visibility_changed")
		if not presenter.is_connected(&"cue_visibility_changed", cb):
			presenter.connect(&"cue_visibility_changed", cb)


func _disconnect_presenter_signals(presenter: Node) -> void:
	if presenter.has_signal(&"cue_visibility_changed"):
		var cb := Callable(self, "_on_presenter_cue_visibility_changed")
		if presenter.is_connected(&"cue_visibility_changed", cb):
			presenter.disconnect(&"cue_visibility_changed", cb)


func _bind_autoload_signals() -> void:
	if not is_inside_tree():
		return
	var relationships := get_node_or_null("/root/Relationships")
	if relationships != null and relationships.has_signal(&"relationship_changed"):
		_relationships_ref = weakref(relationships)
		var rel_cb := Callable(self, "_on_relationship_changed")
		if not relationships.is_connected(&"relationship_changed", rel_cb):
			relationships.connect(&"relationship_changed", rel_cb)

	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow != null and gameplay_flow.has_signal(&"npc_control_claim_changed"):
		_gameplay_flow_ref = weakref(gameplay_flow)
		var claim_cb := Callable(self, "_on_npc_control_claim_changed")
		if not gameplay_flow.is_connected(&"npc_control_claim_changed", claim_cb):
			gameplay_flow.connect(&"npc_control_claim_changed", claim_cb)


func _unbind_autoload_signals() -> void:
	var relationships: Object = (
		_relationships_ref.get_ref() as Object
		if _relationships_ref != null
		else null
	)
	if relationships != null and is_instance_valid(relationships):
		var rel_cb := Callable(self, "_on_relationship_changed")
		if relationships.has_signal(&"relationship_changed") and relationships.is_connected(&"relationship_changed", rel_cb):
			relationships.disconnect(&"relationship_changed", rel_cb)
	_relationships_ref = null

	var gameplay_flow: Object = (
		_gameplay_flow_ref.get_ref() as Object
		if _gameplay_flow_ref != null
		else null
	)
	if gameplay_flow != null and is_instance_valid(gameplay_flow):
		var claim_cb := Callable(self, "_on_npc_control_claim_changed")
		if gameplay_flow.has_signal(&"npc_control_claim_changed") and gameplay_flow.is_connected(&"npc_control_claim_changed", claim_cb):
			gameplay_flow.disconnect(&"npc_control_claim_changed", claim_cb)
	_gameplay_flow_ref = null


func _on_state_changed(
	state_name: StringName,
	previous_state_name: StringName
) -> void:
	if state_name == &"Fight" and previous_state_name != &"Fight":
		_fight_entry_remaining = maxf(fight_entry_duration_seconds, 0.0)
		_burst_remaining = 0.0
		_burst_icon_key = &""
	elif state_name != &"Fight":
		_fight_entry_remaining = 0.0
	_refresh_indicator()


func _on_values_changed(
	changed_values: Dictionary,
	_actor: Node2D
) -> void:
	if changed_values.has("anger") or changed_values.has(&"anger"):
		var current_anger := _get_machine_value(&"anger")
		var anger_delta: float = current_anger - _last_known_broad_anger
		if _machine != null and (_machine.last_changed_values.has("anger") or _machine.last_changed_values.has(&"anger")):
			anger_delta = maxf(
				anger_delta,
				float(_machine.last_changed_values.get("anger", _machine.last_changed_values.get(&"anger", 0.0)))
			)
		_last_known_broad_anger = current_anger
		if (
			anger_delta >= anger_spike_minimum_delta
			and current_anger >= anger_spike_minimum_value
			and _get_primary_state_name() != &"Fight"
		):
			trigger_temporary_badge(
				&"anger",
				anger_burst_duration_seconds,
				&"alert",
				&"pulse",
				&"anger_spike"
			)
			return
		elif _burst_icon_key == &"anger" and maxf(current_anger, _directed_anger_peak) < anger_spike_minimum_value:
			_burst_remaining = 0.0
			_burst_icon_key = &""
	_refresh_indicator()


func _on_values_replaced(
	_values_snapshot: Dictionary,
	_actor: Node2D
) -> void:
	_last_known_broad_anger = _get_machine_value(&"anger")
	_refresh_directed_relationship_peaks()
	_refresh_indicator()


func _on_relationship_changed(
	relationship_owner: Node,
	_other: Node,
	changed_values: Dictionary,
	relationship: Dictionary
) -> void:
	if not _is_relationship_for_this_npc(relationship_owner, relationship):
		return
	_refresh_directed_relationship_peaks(relationship)
	var anger_delta := float(changed_values.get("anger", changed_values.get(&"anger", 0.0)))
	var new_rel_anger := float(relationship.get("anger", 0.0))
	if (
		anger_delta >= anger_spike_minimum_delta
		and new_rel_anger >= anger_spike_minimum_value
		and _get_primary_state_name() != &"Fight"
	):
		trigger_temporary_badge(
			&"anger",
			anger_burst_duration_seconds,
			&"alert",
			&"pulse",
			&"directed_anger_spike"
		)
		return
	_refresh_indicator()


func _on_presenter_cue_visibility_changed(
	_descriptor: Dictionary,
	_cue_visible: bool
) -> void:
	_apply_resolved_badge()


func _on_npc_control_claim_changed(
	claimed_npc: Node,
	_claimed: bool,
	_token_id: int
) -> void:
	if _machine == null or claimed_npc != _machine.npc:
		return
	_refresh_indicator()


func _refresh_indicator() -> void:
	if _npc != null and is_instance_valid(_npc):
		_attach_visual_if_needed()
	_desired_badge = _resolve_desired_badge()
	_visibility_poll_elapsed = 0.0
	_apply_resolved_badge()
	var active_icon := StringName(_desired_badge.get("icon_key", &""))
	var needs_tick := (
		_fight_entry_remaining > 0.0
		or _burst_remaining > 0.0
		or active_icon in [&"talking_approach", &"talking"]
		or (not _desired_badge.is_empty() and require_nearby_player)
	)
	set_process(needs_tick)


func _resolve_desired_badge() -> Dictionary:
	if (
		not indicator_enabled
		or not is_inside_tree()
		or _machine == null
		or _npc == null
		or not is_instance_valid(_npc)
		or not _npc.is_inside_tree()
	):
		return {}

	var primary_name := _get_primary_state_name()
	if primary_name == &"DisabledDead" or _machine.scripted_control_claim_token != 0:
		return {}

	var scene_loader := get_node_or_null("/root/SceneLoader") if is_inside_tree() else null
	if scene_loader != null and bool(scene_loader.get("loading_in_progress")):
		return {}

	if primary_name == &"Fight":
		if _fight_entry_remaining > 0.0:
			return {
				"icon_key": &"fighting",
				"tone": &"alert",
				"motion_style": &"pulse",
				"reason": &"fight_entry",
				"alpha": _compute_fight_fade_alpha(),
				"bypass_presenter_yield": true,
			}
		return {}

	if primary_name in [&"Downed", &"Collapse"]:
		return {
			"icon_key": &"downed",
			"tone": &"neutral",
			"motion_style": &"orbit",
			"reason": &"state_downed",
		}

	if primary_name == &"Flee":
		return {
			"icon_key": &"fear",
			"tone": &"alert",
			"motion_style": &"shiver",
			"reason": &"state_flee",
		}

	var overlay_name := _get_overlay_state_name()
	if primary_name == &"Talk" or overlay_name == &"Talk":
		if _is_talk_state_approaching():
			return {
				"icon_key": &"talking_approach",
				"tone": &"social",
				"motion_style": &"bob",
				"reason": &"state_talk_approach",
				"allow_during_dialogue": true,
			}
		return {
			"icon_key": &"talking",
			"tone": &"social",
			"motion_style": &"bob",
			"reason": &"state_talk",
			"allow_during_dialogue": true,
		}

	if _burst_remaining > 0.0 and _burst_icon_key != &"" and primary_name != &"Sleep":
		return {
			"icon_key": _burst_icon_key,
			"tone": _burst_tone,
			"motion_style": _burst_motion_style,
			"reason": _burst_reason,
			"alpha": _compute_burst_fade_alpha(),
			"bypass_presenter_yield": _burst_icon_key == &"anger",
		}

	if primary_name == &"ReactToEvent":
		return {
			"icon_key": &"emergency",
			"tone": &"alert",
			"motion_style": &"pulse",
			"reason": &"state_react",
		}

	match primary_name:
		&"Sleep":
			return {
				"icon_key": &"sleep",
				"tone": &"calm",
				"motion_style": &"bob",
				"reason": &"state_sleep",
			}
		&"Rest":
			return {
				"icon_key": &"rest",
				"tone": &"calm",
				"motion_style": &"bob",
				"reason": &"state_rest",
			}
		&"Eat":
			return {
				"icon_key": &"eating",
				"tone": &"neutral",
				"motion_style": &"bob",
				"reason": &"state_eat",
			}
		&"Work", &"RoutineTask":
			return {
				"icon_key": &"work",
				"tone": &"neutral",
				"motion_style": &"bob",
				"reason": &"state_work",
			}
		&"Recreation":
			return {
				"icon_key": &"recreation",
				"tone": &"neutral",
				"motion_style": &"bob",
				"reason": &"state_recreation",
			}
		&"LookForTalkTarget", &"InvitePlayer":
			return {
				"icon_key": &"talking_approach",
				"tone": &"social",
				"motion_style": &"bob",
				"reason": &"state_talk_approach",
			}
		&"MoveToTarget":
			if _machine.state_after_move in [&"Talk", &"LookForTalkTarget", &"InvitePlayer"]:
				return {
					"icon_key": &"talking_approach",
					"tone": &"social",
					"motion_style": &"bob",
					"reason": &"state_talk_approach",
				}

	var effective_anger: float = maxf(_get_machine_value(&"anger"), _directed_anger_peak)
	if effective_anger >= anger_mood_threshold:
		return {
			"icon_key": &"anger",
			"tone": &"alert",
			"motion_style": &"pulse",
			"reason": &"mood_anger",
		}

	if _get_machine_value(&"hunger") >= hunger_mood_threshold:
		return {
			"icon_key": &"hunger",
			"tone": &"neutral",
			"motion_style": &"bob",
			"reason": &"mood_hunger",
		}

	if _get_machine_value(&"sleep_need") >= sleep_mood_threshold:
		return {
			"icon_key": &"sleepy",
			"tone": &"calm",
			"motion_style": &"bob",
			"reason": &"mood_sleepy",
		}

	if _get_machine_value(&"tired") >= tired_mood_threshold:
		return {
			"icon_key": &"tired",
			"tone": &"calm",
			"motion_style": &"bob",
			"reason": &"mood_tired",
		}

	if _directed_fear_peak >= fear_mood_threshold:
		return {
			"icon_key": &"fear",
			"tone": &"alert",
			"motion_style": &"shiver",
			"reason": &"mood_fear",
		}

	if (
		_get_machine_value(&"boredom") >= boredom_mood_threshold
		or _get_machine_value(&"bored") >= 50.0
	):
		return {
			"icon_key": &"bored",
			"tone": &"calm",
			"motion_style": &"bob",
			"reason": &"mood_bored",
		}

	return {}


func _apply_resolved_badge() -> void:
	if _visual == null or not is_instance_valid(_visual):
		_visual_visible = false
		_active_badge = {}
		return

	if _desired_badge.is_empty() or not _can_display_desired(_desired_badge):
		if _visual_visible or _visual.visible:
			_visual.clear_badge()
		_visual_visible = false
		_active_badge = {}
		return

	var next_key: StringName = StringName(_desired_badge.get("icon_key", &""))
	var next_tone: StringName = StringName(_desired_badge.get("tone", &""))
	var next_motion: StringName = StringName(_desired_badge.get("motion_style", &"bob"))
	var next_frame_style: StringName = StringName(
		_desired_badge.get("frame_style", MoodIcons.get_default_frame_style_for_icon(next_key))
	)
	var next_alpha: float = float(_desired_badge.get("alpha", 1.0))

	_visual.position = _compute_anchor_offset()
	if (
		not _visual_visible
		or _visual.get_active_icon_key() != next_key
		or _visual.get_active_tone() != next_tone
		or _visual.get_active_frame_style() != next_frame_style
	):
		_visual.show_badge(next_key, next_tone, next_motion, false, next_frame_style)
	_visual.set_badge_opacity(next_alpha)
	_visual_visible = _visual.visible
	_active_badge = _desired_badge.duplicate(true)
	_active_badge["frame_style"] = next_frame_style


func _can_display_desired(desired: Dictionary) -> bool:
	if (
		not is_inside_tree()
		or _npc == null
		or not is_instance_valid(_npc)
		or not _npc.is_inside_tree()
	):
		return false

	var dialogue := get_node_or_null("/root/DialogueController") if is_inside_tree() else null
	if (
		not bool(desired.get("allow_during_dialogue", false))
		and dialogue != null
		and dialogue.has_method("is_dialogue_active")
		and bool(dialogue.call("is_dialogue_active"))
	):
		return false

	if (
		not bool(desired.get("bypass_presenter_yield", false))
		and _presenter != null
		and is_instance_valid(_presenter)
		and _presenter.has_method("is_visual_currently_visible")
		and bool(_presenter.call("is_visual_currently_visible"))
	):
		return false

	if not require_nearby_player:
		return true

	var player := _get_live_player()
	if player == null:
		return false
	var current_scene := _npc.get_tree().current_scene
	if (
		current_scene != null
		and (
			not current_scene.is_ancestor_of(_npc)
			or not current_scene.is_ancestor_of(player)
		)
	):
		return false
	return _npc.global_position.distance_to(player.global_position) <= visibility_distance


func _get_live_player() -> Node2D:
	if _player_ref != null:
		var cached = _player_ref.get_ref()
		if cached is Node2D and is_instance_valid(cached) and cached.is_inside_tree():
			return cached
	if _npc == null or not _npc.is_inside_tree():
		return null
	var player := _npc.get_tree().get_first_node_in_group("player") as Node2D
	_player_ref = weakref(player) if player != null else null
	return player


func _get_primary_state_name() -> StringName:
	if _machine == null or _machine.current_state == null:
		return &""
	return StringName(_machine.current_state.name)


func _get_overlay_state_name() -> StringName:
	if (
		_machine == null
		or _machine.interaction_overlay == null
		or not is_instance_valid(_machine.interaction_overlay)
	):
		return &""
	return StringName(_machine.interaction_overlay.name)


func _is_talk_state_approaching() -> bool:
	if _machine == null:
		return false
	var talk_node: Node = null
	if (
		_machine.interaction_overlay != null
		and is_instance_valid(_machine.interaction_overlay)
		and StringName(_machine.interaction_overlay.name) == &"Talk"
	):
		talk_node = _machine.interaction_overlay
	elif (
		_machine.current_state != null
		and StringName(_machine.current_state.name) == &"Talk"
	):
		talk_node = _machine.current_state
	else:
		talk_node = _machine.get_state(&"Talk")
	if talk_node == null or not is_instance_valid(talk_node):
		return false
	if bool(talk_node.get("approaching_partner")):
		return true
	if (
		bool(talk_node.get("require_talk_partner"))
		and talk_node.get("talk_partner") != null
		and not bool(talk_node.get("talk_started_handled"))
		and talk_node.has_method("_needs_talk_approach")
	):
		return bool(talk_node.call("_needs_talk_approach"))
	return false


func _get_machine_value(value_name: StringName) -> float:
	if _machine == null:
		return 0.0
	return float(_machine.get_value(value_name, 0.0))


func _compute_fight_fade_alpha() -> float:
	var fade_seconds := minf(maxf(fight_fade_out_seconds, 0.0), fight_entry_duration_seconds)
	if fade_seconds <= 0.0 or _fight_entry_remaining >= fade_seconds:
		return 1.0
	return clampf(_fight_entry_remaining / fade_seconds, 0.0, 1.0)


func _compute_burst_fade_alpha() -> float:
	var fade_seconds := minf(0.3, _burst_duration_total)
	if fade_seconds <= 0.0 or _burst_remaining >= fade_seconds:
		return 1.0
	return clampf(_burst_remaining / fade_seconds, 0.0, 1.0)


func _is_relationship_for_this_npc(
	relationship_owner: Node,
	relationship: Dictionary
) -> bool:
	if _npc == null or not is_instance_valid(_npc):
		return false
	if relationship_owner == _npc:
		return true
	var npc_id := NpcIdentity.get_stable_actor_id(_npc)
	if npc_id.is_empty():
		return false
	var owner_id := (
		NpcIdentity.get_stable_actor_id(relationship_owner)
		if relationship_owner != null and is_instance_valid(relationship_owner)
		else String(relationship.get("owner_id", "")).strip_edges()
	)
	return owner_id == npc_id


func _refresh_directed_relationship_peaks(latest_relationship: Dictionary = {}) -> void:
	_directed_anger_peak = 0.0
	_directed_fear_peak = 0.0
	if _npc == null or not is_instance_valid(_npc):
		return

	var relationships := get_node_or_null("/root/Relationships") if is_inside_tree() else null
	var owner_id := NpcIdentity.get_stable_actor_id(_npc)
	if (
		relationships != null
		and not owner_id.is_empty()
		and relationships.has_method("get_relationships_for_id")
	):
		var by_other: Variant = relationships.call("get_relationships_for_id", owner_id)
		if by_other is Dictionary:
			for rel_val in (by_other as Dictionary).values():
				if not (rel_val is Dictionary):
					continue
				var rel_dict := rel_val as Dictionary
				_directed_anger_peak = maxf(_directed_anger_peak, float(rel_dict.get("anger", 0.0)))
				_directed_fear_peak = maxf(_directed_fear_peak, float(rel_dict.get("fear", 0.0)))

	if not latest_relationship.is_empty():
		_directed_anger_peak = maxf(_directed_anger_peak, float(latest_relationship.get("anger", 0.0)))
		_directed_fear_peak = maxf(_directed_fear_peak, float(latest_relationship.get("fear", 0.0)))
