class_name SocialNpc extends CharacterBody2D

const Personality = preload("res://scripts/systems/npc_behavior/npc_personality_policy.gd")

const SocialWriteRouter = preload(
	"res://scripts/systems/npc_social_write_router.gd"
)
const PlayerRelationshipPresentation = preload(
	"res://scripts/systems/npc_player_relationship_presentation.gd"
)
const DamageFlash := preload("res://scripts/visual/character_damage_flash.gd")
const PaletteControllerScript := preload("res://scripts/visual/character_palette_controller.gd")
const ReprimandCoordinator := preload(
	"res://scripts/creatures/npc_reprimand_coordinator.gd"
)
const CombatSocialPolicy := preload(
	"res://scripts/systems/npc_behavior/npc_combat_social_policy.gd"
)

const STORED_ONLY_STAT_KEYS := {
	"curiosity": true,
	"sadness": true,
	"energy": true,
	"suspicion": true,
}
const DEPRECATED_GLOBAL_STAT_KEYS := {
	"fear": true,
}

signal target_seen(target: Node2D)
signal target_lost(target: Node2D)
signal social_stats_changed(stats: Dictionary)
## Roped means attached. Dragged means at least one attached rope is taut/load-bearing.
## Emitted only when either aggregate status changes; it does not select an NPC state.
signal rope_status_changed(is_roped: bool, is_being_dragged: bool)

const STAT_KEY_ALIASES := {
	"sleepiness": "sleep_need",
	"work_need": "boredom",
	"talk_interest": "talk_need",
}

@export_group("Movement")
@export var gravity: float = 1200.0
@export var walk_speed: float = 120.0
@export var patrol_range: float = 240.0
@export var starts_moving_right: bool = true

@export_group("Rope")
@export_range(0.01, 1000.0, 0.01) var rope_weight: float = 2.0
## A future roped/struggle state can call try_break_free_from_rope().
@export var can_break_free_from_rope: bool = false

@export_group("Personality")
## sociability, diligence and risk_tolerance range from -1 to 1; missing is neutral.
@export var personality_traits: Dictionary = {}

@export_group("Social Stats")
@export var favor_min: float = 0.0
@export var favor_max: float = 100.0
@export var favor_bar_visible_distance: float = 180.0
@export var social_stats: Dictionary = {
	"favor": 50.0,
	"love": 0.0,
	"trust": 50.0,
	"anger": 0.0,
	"hunger": 25.0,
	"energy": 100.0,
	"sleep_need": 0.0,
	"tired": 0.0,
	"boredom": 0.0,
	"bored": 0.0,
	"talk_need": 0.0,
	"lonely": 0.0,
	"sadness": 0.0,
	"suspicion": 0.0,
	"curiosity": 0.0,
	"hp": 100.0,
	"knockout": 0.0,
	"disabled": 0.0
}

@export_group("Identity")
@export var display_name: String = ""
@export var character_profile: NpcCharacterProfile
@export var npc_tags: Array[StringName] = []
@export var show_name_tag: bool = true
@export var show_location_id_in_name_tag: bool = true

@export_group("Relationships")
@export var use_relationships: bool = true
@export var relationship_id: StringName = &""
@export var default_relationship_favor: float = 50.0
@export var meet_relationship_favor_delta: float = 0.0
@export var relationship_target_groups: Array[StringName] = [&"npc"]

@export_group("Location")
@export var use_npc_location_tracking: bool = true
# Travelling NPCs need a stable id and source scene path so the tracker can move one copy between scenes.
@export var location_id: StringName = &""
@export_file("*.tscn") var npc_scene_path: String = ""

@export_group("Health")
@export var max_hp: float = 100.0
@export var damage_fear_multiplier: float = 4.0
@export var damage_anger_multiplier: float = 4.0
@export_range(0.0, 100.0, 0.1, "suffix:%") var damage_fear_health_threshold_percent: float = 50.0
@export var low_health_fear_min_scale: float = 1.0
@export var low_health_fear_max_scale: float = 2.0
@export var damage_favor_penalty: float = 2.0
@export_range(0.0, 100.0, 0.1) var npc_relationship_fight_anger_threshold: float = 100.0
@export_range(0.0, 100.0, 0.1) var npc_relationship_flee_fear_threshold: float = 70.0
@export var monster_damage_groups: Array[StringName] = [&"monster", &"monsters", &"enemy", &"enemies"]

@export_group("Knockout")
@export var max_knockout: float = 100.0
@export var knockout_decay_per_second: float = 55.0
@export var downed_decay_per_second: float = 32.0
@export_range(0.05, 0.5, 0.05, "suffix:s") var knockout_recovery_notify_seconds: float = 0.2

@export_group("Damage Hop")
@export var damage_hop_enabled: bool = true
@export_range(0.0, 600.0, 1.0, "suffix:px/s") var damage_hop_horizontal_speed: float = 140.0
@export_range(0.0, 600.0, 1.0, "suffix:px/s") var damage_hop_vertical_speed: float = 180.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var damage_hop_duration: float = 0.22
@export_range(0.0, 3000.0, 10.0, "suffix:px/s^2") var damage_hop_horizontal_deceleration: float = 650.0

@export_group("Damage Feedback")
@export var damage_flash_enabled: bool = true
@export var damage_flash_peak_color: Color = Color(1.0, 0.86, 0.72, 1.0)
@export var damage_flash_fade_color: Color = Color(1.0, 0.12, 0.06, 1.0)
@export_range(0.01, 0.5, 0.01, "suffix:s") var damage_flash_peak_seconds: float = 0.04
@export_range(0.01, 1.0, 0.01, "suffix:s") var damage_flash_fade_seconds: float = 0.16

@export_group("Event Bus")
@export var listen_to_event_bus: bool = true
@export var listen_to_npc_event_bus_only: bool = true
# Reaction rule scopes: "seen", "local", "scene", or "global".
@export var event_bus_reactions: Dictionary = {
	"damage_dealt": {
		"scope": "local",
		"radius": 320.0,
		"ignore_self_as_actor": true,
		"ignore_self_as_target": true,
		"stat_delta": {
			"trust": -4.0
		},
		"state_request": "ReactToEvent",
		"priority": 45
	}
}

@export_group("Reactions")
@export var reaction_pause_time: float = 0.6
@export var negative_reaction_speed_multiplier: float = 1.5

@export_group("State Machine")
@export var use_state_machine_when_available: bool = true

@export_group("Autonomous Dialogue")
@export var autonomous_dialogue_profile: NpcAutonomousDialogueProfile

@export_group("Player Talk Dialogue")
@export var player_talk_dialogue_profile: NpcPlayerTalkDialogueProfile

@onready var body_visual: Polygon2D = %BodyVisual
@onready var sight_pivot: Node2D = %SightPivot
@onready var sight_area: Area2D = %SightArea
@onready var favor_bar: ProgressBar = %FavorBar
@onready var hp_bar: CreatureHpBar = get_node_or_null("HPBar") as CreatureHpBar
@onready var knockout_bar: ProgressBar = get_node_or_null("KnockoutBar") as ProgressBar
@onready var rope_attach_point: Marker2D = get_node_or_null("RopeAttachPoint") as Marker2D
@onready var name_label: Label = get_node_or_null("NameLabel") as Label
@onready var npc_inventory: NpcInventoryComponent = get_node_or_null("NpcInventory") as NpcInventoryComponent
@onready var npc_inventory_drop: NpcInventoryDropComponent = get_node_or_null("NpcInventoryDrop") as NpcInventoryDropComponent
@onready var merchant_component: MerchantComponent = get_node_or_null("Merchant") as MerchantComponent
@onready var npc_animation_controller: NpcAnimationController = (
	get_node_or_null("NpcAnimationController") as NpcAnimationController
)
# Optional child component. If present, social values can drive the reusable NPC states.
@onready var npc_state_machine: NpcStateMachine = get_node_or_null("NpcStateMachine") as NpcStateMachine
@onready var palette_controller: CharacterPaletteController = get_node_or_null("CharacterPaletteController") as CharacterPaletteController

var home_position: Vector2
var direction: int = 1
var reaction_timer: float = 0.0
var reaction_velocity_x: float = 0.0
var damage_hop_timer: float = 0.0
var seen_targets: Array[Node2D] = []
var syncing_state_machine_values: bool = false
var perception_enabled: bool = true
var sight_pivot_visible_before_sleep: bool = true
var sight_area_monitoring_before_sleep: bool = true
var knockout_bar_active: bool = false
var knockout_recovery_elapsed: float = 0.0
var knockout_recovery_pending_delta: float = 0.0
var is_downed: bool = false
# Cached player reference so _update_favor_bar_visibility() does not scan the player
# group on every NPC every physics frame. Refreshed lazily when it becomes invalid.
var cached_player: Node2D
var player_relationship_presentation := PlayerRelationshipPresentation.new()
var _relationship_identity_initialized: bool = false
var neutral_body_color: Color = Color.WHITE
var _reported_is_roped: bool = false
var _reported_is_being_dragged: bool = false
var _damage_flash := DamageFlash.new()
var _autonomous_dialogue_rng := RandomNumberGenerator.new()
var _last_autonomous_dialogue_id: StringName = &""
var _active_autonomous_dialogue_session_id: StringName = &""
var _active_autonomous_talk_session_id: String = ""
var _active_autonomous_talk_ref: WeakRef
var _active_autonomous_player_ref: WeakRef
var _reprimand_coordinator: NpcReprimandCoordinator


func _ready() -> void:
	add_to_group("npc")
	add_to_group("social_npc")
	_configure_nonblocking_actor_collisions()

	if not _setup_location_tracking():
		return

	home_position = global_position
	direction = 1 if starts_moving_right else -1

	_ensure_social_stats()
	setup_hp_bar()
	setup_knockout_bar()
	_update_facing()
	if body_visual != null:
		neutral_body_color = body_visual.color
	_setup_relationship_identity()
	_update_favor_bar()
	_update_favor_bar_visibility()
	_update_visual_mood()
	_setup_npc_tags()
	_ensure_palette_controller()
	_update_name_tag()
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)

	sight_area.body_entered.connect(_on_sight_area_body_entered)
	sight_area.body_exited.connect(_on_sight_area_body_exited)
	_setup_state_machine()
	_setup_reprimands()
	_setup_event_bus()
	_setup_autonomous_dialogue()


func _configure_nonblocking_actor_collisions() -> void:
	# Preserve NPC layers for sight, talk, damage, and rope sensors; only the
	# CharacterBody pair is exempted so people never physically block each other
	# or the player. Reciprocal exceptions also cover whichever body moves first.
	if not is_inside_tree():
		return
	for group_name in [&"npc", &"player"]:
		for candidate in get_tree().get_nodes_in_group(group_name):
			var other_body := candidate as PhysicsBody2D
			if other_body == null or other_body == self:
				continue
			add_collision_exception_with(other_body)
			other_body.add_collision_exception_with(self)


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	if _reprimand_coordinator != null:
		_reprimand_coordinator.shutdown()
	_cancel_active_autonomous_dialogue("npc_exit")
	_stop_damage_flash()
	_unregister_location_tracking()
	_disconnect_event_bus()
	player_relationship_presentation.unbind()


func on_npc_talk_started(
	partner: Node2D,
	talk_state: NpcStateTalk,
	_action_name: StringName
) -> void:
	if (
		_reprimand_coordinator != null
		and _reprimand_coordinator.handle_talk_started(partner, talk_state)
	):
		return
	if autonomous_dialogue_profile == null:
		return
	# Player-selected Talk content is presented by PlayerNpcTalkInteractor. This
	# hook only owns conversations initiated by the autonomous social AI.
	if talk_state != null and talk_state.terminal_source != "social_ai":
		return
	if partner == null or not is_instance_valid(partner) or not partner.is_in_group("player"):
		return
	if talk_state == null or not talk_state.is_talking_with(partner):
		return
	if _active_autonomous_dialogue_session_id != &"":
		if _active_autonomous_talk_ref != null and _active_autonomous_talk_ref.get_ref() == talk_state:
			return
		talk_state.cancel_talk_session("autonomous_dialogue_already_active")
		return

	var profile_error := autonomous_dialogue_profile.get_validation_error()
	if not profile_error.is_empty():
		push_warning("Autonomous dialogue profile rejected for %s: %s" % [name, profile_error])
		talk_state.cancel_talk_session("autonomous_dialogue_profile_invalid")
		return
	var definition := autonomous_dialogue_profile.choose_conversation(
		_autonomous_dialogue_rng,
		_last_autonomous_dialogue_id
	)
	if definition == null:
		talk_state.cancel_talk_session("autonomous_dialogue_unavailable")
		return

	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if (
		dialogue_controller == null
		or not dialogue_controller.has_method("begin_autonomous_talk_dialogue")
	):
		talk_state.cancel_talk_session("autonomous_dialogue_controller_missing")
		return
	var result: Dictionary = dialogue_controller.call(
		"begin_autonomous_talk_dialogue",
		talk_state,
		partner,
		self,
		definition,
		autonomous_dialogue_profile.get_speaker_names(),
		autonomous_dialogue_profile.get_portrait_presentation()
	)
	if not bool(result.get("accepted", false)):
		talk_state.cancel_talk_session(
			"autonomous_dialogue_start_%s" % String(result.get("reason", "rejected"))
		)
		return

	_active_autonomous_dialogue_session_id = StringName(result.get("session_id", &""))
	_active_autonomous_talk_session_id = talk_state.terminal_session_id
	_active_autonomous_talk_ref = weakref(talk_state)
	_active_autonomous_player_ref = weakref(partner)
	_last_autonomous_dialogue_id = definition.dialogue_id
	if talk_state.wait_for_external_completion():
		return

	dialogue_controller.call(
		"cancel_dialogue_session",
		_active_autonomous_dialogue_session_id,
		"talk_wait_rejected"
	)


func on_npc_talk_cancelled(
	_partner: Node2D,
	talk_state: NpcStateTalk,
	reason: String
) -> void:
	if _reprimand_coordinator != null:
		_reprimand_coordinator.handle_talk_cancelled(talk_state, reason)
	if _active_autonomous_dialogue_session_id == &"":
		return
	if _active_autonomous_talk_ref == null or _active_autonomous_talk_ref.get_ref() != talk_state:
		return
	_cancel_active_autonomous_dialogue("talk_cancelled_%s" % reason)


func _setup_autonomous_dialogue() -> void:
	_autonomous_dialogue_rng.randomize()
	if autonomous_dialogue_profile == null:
		return
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller == null:
		return
	var callback := Callable(self, "_on_autonomous_dialogue_session_finished")
	if not dialogue_controller.dialogue_session_finished.is_connected(callback):
		dialogue_controller.dialogue_session_finished.connect(callback)


func _on_autonomous_dialogue_session_finished(result: Dictionary) -> void:
	if (
		_active_autonomous_dialogue_session_id == &""
		or StringName(result.get("session_id", &""))
			!= _active_autonomous_dialogue_session_id
	):
		return

	var talk_state := (
		_active_autonomous_talk_ref.get_ref() as NpcStateTalk
		if _active_autonomous_talk_ref != null
		else null
	)
	var player := (
		_active_autonomous_player_ref.get_ref() as Node2D
		if _active_autonomous_player_ref != null
		else null
	)
	var talk_session_matches := (
		talk_state != null
		and is_instance_valid(talk_state)
		and talk_state.terminal_session_id == _active_autonomous_talk_session_id
	)
	_clear_active_autonomous_dialogue()
	if not talk_session_matches or player == null or not is_instance_valid(player):
		return
	if bool(result.get("completed", false)):
		talk_state.complete_talk_with(player, "dialogue_completed")
		return
	talk_state.cancel_talk_session(
		"dialogue_%s" % String(result.get("reason", "cancelled"))
	)


func _cancel_active_autonomous_dialogue(reason: String) -> void:
	if _active_autonomous_dialogue_session_id == &"":
		return
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	if dialogue_controller == null or not dialogue_controller.has_method("cancel_dialogue_session"):
		_clear_active_autonomous_dialogue()
		return
	var cancelled := bool(dialogue_controller.call(
		"cancel_dialogue_session",
		_active_autonomous_dialogue_session_id,
		reason
	))
	if not cancelled:
		_clear_active_autonomous_dialogue()


func _clear_active_autonomous_dialogue() -> void:
	_active_autonomous_dialogue_session_id = &""
	_active_autonomous_talk_session_id = ""
	_active_autonomous_talk_ref = null
	_active_autonomous_player_ref = null


func _physics_process(delta: float) -> void:
	if _state_machine_active():
		# When the reusable machine is active, it owns movement and move_and_slide().
		_process_knockout_recovery(delta)
		_update_favor_bar_visibility()
		return

	_apply_gravity(delta)
	var velocity_after_gravity := velocity
	_process_knockout_recovery(delta)

	if is_downed:
		velocity.x = 0.0
		_update_favor_bar_visibility()
		_move_and_slide_with_rope(delta, velocity_after_gravity)
		return

	if process_damage_hop(delta):
		pass
	elif reaction_timer > 0.0:
		reaction_timer -= delta
		velocity.x = reaction_velocity_x
	else:
		_process_patrol()

	_update_favor_bar_visibility()
	_move_and_slide_with_rope(delta, velocity_after_gravity)


func _move_and_slide_with_rope(
	delta: float,
	velocity_after_gravity: Vector2
) -> void:
	velocity = Rope.finalize_attached_body_velocity(
		self,
		velocity,
		velocity_after_gravity,
		delta
	)
	move_and_slide()


func get_rope_attach_point() -> Node2D:
	if rope_attach_point != null:
		return rope_attach_point
	return self


func get_rope_weight() -> float:
	return rope_weight


func is_rope_immovable() -> bool:
	return false


func get_rope_status() -> Dictionary:
	return Rope.get_body_rope_status(self)


func get_attached_ropes() -> Array[Rope]:
	return Rope.get_attached_ropes_for_body(self)


func is_roped() -> bool:
	return bool(get_rope_status().get("is_roped", false))


func is_being_dragged_by_rope() -> bool:
	return bool(get_rope_status().get("is_being_dragged", false))


func try_break_free_from_rope() -> bool:
	if not can_break_free_from_rope:
		return false
	return Rope.detach_all_from_body(self) > 0


## Optional Rope callback. NPC behavior remains entirely owned by its current/future state.
func receive_rope_state(
	_source_rope: Rope,
	_reason: StringName = &"updated"
) -> void:
	var status := get_rope_status()
	var next_is_roped := bool(status.get("is_roped", false))
	var next_is_being_dragged := bool(
		status.get("is_being_dragged", false)
	)
	if (
		next_is_roped == _reported_is_roped
		and next_is_being_dragged == _reported_is_being_dragged
	):
		return

	_reported_is_roped = next_is_roped
	_reported_is_being_dragged = next_is_being_dragged
	rope_status_changed.emit(
		_reported_is_roped,
		_reported_is_being_dragged
	)


func can_see(target: Node2D) -> bool:
	if not perception_enabled or target == null or not is_instance_valid(target):
		return false

	return sight_area.get_overlapping_bodies().has(target)


func set_npc_perception_enabled(enabled: bool) -> void:
	# Sleep can suspend sight without permanently changing this NPC's authored vision setup.
	if perception_enabled == enabled:
		return

	perception_enabled = enabled
	if not enabled:
		sight_pivot_visible_before_sleep = sight_pivot.visible
		sight_area_monitoring_before_sleep = sight_area.monitoring
		sight_pivot.visible = false
		sight_area.set_deferred("monitoring", false)
		seen_targets.clear()
		return

	sight_pivot.visible = sight_pivot_visible_before_sleep
	sight_area.set_deferred("monitoring", sight_area_monitoring_before_sleep)


func is_npc_perception_enabled() -> bool:
	return perception_enabled


func apply_social_event(
	stat_delta: Dictionary,
	actor: Node2D = null,
	requires_actor_visibility: bool = true,
	event_reason: String = "social_event",
	event_context: Dictionary = {}
) -> bool:
	if requires_actor_visibility and actor != null and not can_see(actor):
		return false

	if _state_machine_active():
		# Keep one routing boundary: the active machine owns value mutation and
		# preserves its established reaction priority without duplicating writes.
		return npc_state_machine.apply_social_event(
			stat_delta,
			actor,
			false,
			event_reason,
			event_context
		)

	var route_context := event_context.duplicate(true)
	if not route_context.has("source"):
		route_context["source"] = "social_npc"
	var routed := SocialWriteRouter.route_delta(
		self,
		actor,
		stat_delta,
		_get_relationship_system(),
		event_reason,
		route_context
	)
	var directed_changes: Dictionary = routed.get("directed_changes", {})
	var directed_applied := bool(routed.get("directed_applied", false))
	var normalized_delta := _normalize_stat_delta(
		routed.get("local_values", {})
	)
	_remove_stored_only_stats(normalized_delta)
	if normalized_delta.is_empty():
		if directed_applied:
			_react_to_event(
				actor,
				float(directed_changes.get("favor", 0.0))
			)
		return directed_applied

	var favor_delta := float(normalized_delta.get("favor", 0.0))
	if directed_applied:
		favor_delta += float(directed_changes.get("favor", 0.0))
	var changed_stats: Dictionary = {}

	for stat_key in normalized_delta.keys():
		var key := String(stat_key)
		var current_value := float(social_stats.get(key, 0.0))
		var next_value := current_value + float(normalized_delta[stat_key])
		var max_value := _get_stat_max_value(key)
		social_stats[key] = clampf(next_value, 0.0, max_value)

		var actual_delta := float(social_stats[key]) - current_value
		if not is_equal_approx(actual_delta, 0.0):
			changed_stats[key] = actual_delta

	update_hp_bar()
	if changed_stats.has("knockout") and get_knockout() > 0.0:
		knockout_bar_active = true
	update_knockout_bar()
	_update_knockout_state()
	_update_favor_bar()
	_update_visual_mood()

	_react_to_event(actor, favor_delta)

	social_stats_changed.emit(social_stats.duplicate())
	return true


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	if CombatLayers.is_combat_immune_pair(damage_source, self):
		return
	if amount <= 0.0 or get_hp() <= 0.0:
		return

	var previous_hp := get_hp()
	var damage_actor := damage_source as Node2D
	var damage_came_from_monster := _is_monster_damage_source(damage_source)
	var damage_came_from_player := (
		damage_actor != null
		and damage_actor.is_in_group("player")
		and not damage_came_from_monster
	)
	var damage_came_from_npc := (
		damage_actor != null
		and damage_actor.is_in_group("npc")
		and not damage_came_from_monster
	)
	var damage_has_relationship_actor := damage_came_from_player or damage_came_from_npc
	var emotion_stats := _get_damage_emotion_stats(amount, previous_hp)
	if damage_came_from_monster:
		emotion_stats.clear()
	var relationship_anger_delta := 0.0
	var relationship_fear_delta := 0.0
	if damage_has_relationship_actor and emotion_stats.has("anger"):
		relationship_anger_delta = float(emotion_stats.get("anger", 0.0))
		emotion_stats.erase("anger")
	if damage_has_relationship_actor and emotion_stats.has("fear"):
		relationship_fear_delta = float(emotion_stats.get("fear", 0.0))
		emotion_stats.erase("fear")
	else:
		# Fear is directed relationship data. Environment and unknown-source
		# damage must not recreate the removed global fear value.
		emotion_stats.erase("fear")

	var damage_stats := {
		"hp": -amount,
	}
	var directed_damage_opinion: Dictionary = {}
	var damage_relationship_reason := "damage"
	if damage_has_relationship_actor:
		damage_relationship_reason = (
			"damaged_by_player" if damage_came_from_player else "damaged_by_npc"
		)
		var expected_damage_taken := minf(amount, previous_hp)
		directed_damage_opinion["favor"] = (
			-expected_damage_taken * damage_favor_penalty
		)
		if not is_zero_approx(relationship_anger_delta):
			directed_damage_opinion["anger"] = relationship_anger_delta
		if not is_zero_approx(relationship_fear_delta):
			directed_damage_opinion["fear"] = relationship_fear_delta
	damage_stats.merge(emotion_stats, true)

	# HP and source-less broad mood reactions stay on the NPC. Opinions about a
	# known attacker are stored together in one relationship transaction. Keeping
	# favor, anger, and fear in one routed event avoids three synchronous identity,
	# signal, EventBus, and presentation passes for a single hit. Unknown/environment
	# damage never spends an ambiguous global favor balance.
	# Add hurt animations here later:
	# if animation_player != null:
	# 	animation_player.play("hurt")
	var damage_context := {"source": "damage", "damage_amount": amount}
	var damage_social_result: Dictionary = {}
	if (
		_state_machine_active()
		and npc_state_machine.has_method("apply_explicit_directed_social_event")
	):
		var evaluate_damage_reactions := not (
			_reprimand_coordinator != null
			and _reprimand_coordinator.has_active_reprimand()
		)
		damage_social_result = npc_state_machine.call(
			"apply_explicit_directed_social_event",
			damage_stats,
			directed_damage_opinion,
			damage_actor,
			false,
			damage_relationship_reason,
			damage_context,
			evaluate_damage_reactions
		)
	else:
		apply_social_event(
			damage_stats,
			damage_actor,
			false,
			damage_relationship_reason,
			damage_context
		)
		damage_social_result = SocialWriteRouter.route_explicit_directed_delta(
			self,
			damage_actor,
			{},
			directed_damage_opinion,
			_get_relationship_system(),
			damage_relationship_reason,
			damage_context
		)
		var fallback_directed_changes: Dictionary = damage_social_result.get(
			"directed_changes", {}
		)
		if bool(damage_social_result.get("directed_applied", false)):
			_react_to_event(
				damage_actor,
				float(fallback_directed_changes.get("favor", 0.0))
			)

	var damage_taken := previous_hp - get_hp()
	if damage_taken > 0.0:
		_play_damage_feedback()
	if damage_has_relationship_actor and damage_taken > 0.0:
		var relationship_snapshot = damage_social_result.get("relationship", {})
		if not (relationship_snapshot is Dictionary):
			relationship_snapshot = {}
		var confrontation_handled := false
		if damage_came_from_player and _reprimand_coordinator != null:
			var confrontation_result := _reprimand_coordinator.consider_direct_damage(
				damage_taken,
				damage_actor,
				get_hp(),
				max_hp
			)
			confrontation_handled = bool(confrontation_result.get("handled", false))
		var relationship_anger := float(relationship_snapshot.get("anger", 0.0))
		if (
			not confrontation_handled
			and npc_state_machine != null
			and get_hp() > 0.0
			and relationship_anger_delta > 0.0
			and relationship_anger >= npc_relationship_fight_anger_threshold
			and not npc_state_machine.is_primary_state(&"Fight")
			and npc_state_machine.can_start_fight_with(damage_actor)
			and npc_state_machine.can_transition_to_state(&"Fight", 94)
		):
			npc_state_machine.request_state(
				&"Fight",
				damage_actor,
				"npc_relationship_anger",
				94
			)
		var relationship_fear := float(relationship_snapshot.get("fear", 0.0))
		if (
			not confrontation_handled
			and npc_state_machine != null
			and get_hp() > 0.0
			and relationship_fear_delta > 0.0
			and relationship_fear >= npc_relationship_flee_fear_threshold
			and relationship_anger < npc_relationship_fight_anger_threshold
			and not npc_state_machine.is_primary_state(&"Flee")
			and npc_state_machine.can_transition_to_state(&"Flee", 90)
		):
			npc_state_machine.request_state(
				&"Flee",
				damage_actor,
				"npc_relationship_fear",
				90
			)

	if damage_taken > 0.0 and get_hp() > 0.0:
		apply_knockout(knockout_damage, damage_actor, true)
		if not _is_in_downed_recovery():
			start_damage_hop(damage_source_position)
	var damage_events := get_node_or_null("/root/DamageEvents")
	if damage_events != null and damage_events.has_method("emit_damage_dealt"):
		damage_events.call("emit_damage_dealt", damage_taken, damage_source, self)

	if get_hp() <= 0.0:
		die()


func _ensure_palette_controller() -> void:
	if palette_controller == null or not is_instance_valid(palette_controller):
		palette_controller = get_node_or_null("CharacterPaletteController") as CharacterPaletteController
	if palette_controller == null:
		var palette_sys := get_node_or_null("/root/CharacterPaletteSystem")
		var resolved_id := location_id
		if resolved_id == &"" and not display_name.is_empty():
			resolved_id = StringName(display_name.to_lower())
		var supported := (
			palette_sys != null
			and palette_sys.has_method("get_profile")
			and palette_sys.call("get_profile", resolved_id) != null
		)
		if supported:
			palette_controller = PaletteControllerScript.new()
			palette_controller.name = "CharacterPaletteController"
			palette_controller.character_id = resolved_id
			add_child(palette_controller)


func get_palette_controller() -> CharacterPaletteController:
	_ensure_palette_controller()
	return palette_controller


func _play_damage_feedback() -> void:
	if not damage_flash_enabled:
		return
	_damage_flash.play(
		self,
		_get_damage_flash_visuals(),
		damage_flash_peak_color,
		damage_flash_fade_color,
		damage_flash_peak_seconds,
		damage_flash_fade_seconds,
		palette_controller
	)


func _stop_damage_flash() -> void:
	_damage_flash.stop()


func _get_damage_flash_visuals() -> Array[CanvasItem]:
	var visuals: Array[CanvasItem] = []
	if body_visual != null:
		visuals.append(body_visual)

	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null and not visuals.has(sprite):
		visuals.append(sprite)
	var animated_sprite := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if animated_sprite != null and not visuals.has(animated_sprite):
		visuals.append(animated_sprite)
	if palette_controller != null and is_instance_valid(palette_controller):
		for bound: CanvasItem in palette_controller.get_bound_sprites():
			if bound != null and is_instance_valid(bound) and not visuals.has(bound):
				visuals.append(bound)
	return visuals


func start_damage_hop(damage_source_position: Vector2) -> void:
	if not damage_hop_enabled or damage_hop_duration <= 0.0:
		return

	var away_direction := signf(global_position.x - damage_source_position.x)
	if is_zero_approx(away_direction):
		away_direction = -1.0 if direction >= 0 else 1.0

	damage_hop_timer = damage_hop_duration
	velocity.x = away_direction * damage_hop_horizontal_speed
	velocity.y = -damage_hop_vertical_speed


func process_damage_hop(delta: float) -> bool:
	# The state machine calls this before its active state, preventing state movement
	# from replacing the short hit impulse while still allowing normal gravity.
	if damage_hop_timer <= 0.0:
		return false

	damage_hop_timer = maxf(damage_hop_timer - maxf(delta, 0.0), 0.0)
	velocity.x = move_toward(
		velocity.x,
		0.0,
		damage_hop_horizontal_deceleration * maxf(delta, 0.0)
	)
	return true


func _get_damage_emotion_stats(amount: float, previous_hp: float) -> Dictionary:
	# Above the danger threshold, hits annoy the NPC; below it, fear joins that anger.
	var next_hp := clampf(previous_hp - amount, 0.0, max_hp)
	var damage_taken := maxf(previous_hp - next_hp, 0.0)
	var health_percent := _get_health_percent(next_hp)
	var emotion_stats := {
		"anger": damage_taken * damage_anger_multiplier,
	}
	if health_percent >= damage_fear_health_threshold_percent:
		return emotion_stats

	var danger_ratio := _get_low_health_danger_ratio(health_percent)
	var fear_scale := lerpf(
		low_health_fear_min_scale,
		maxf(low_health_fear_max_scale, low_health_fear_min_scale),
		danger_ratio
	)
	emotion_stats["fear"] = damage_taken * damage_fear_multiplier * fear_scale
	return emotion_stats


func _get_health_percent(hp_value: float) -> float:
	if max_hp <= 0.0:
		return 0.0

	return (clampf(hp_value, 0.0, max_hp) / max_hp) * 100.0


func _get_low_health_danger_ratio(health_percent: float) -> float:
	var threshold := clampf(damage_fear_health_threshold_percent, 0.0, 100.0)
	if threshold <= 0.0:
		return 1.0

	return clampf((threshold - health_percent) / threshold, 0.0, 1.0)


func heal(amount: float) -> void:
	if amount <= 0.0 or get_hp() <= 0.0:
		return

	apply_social_event({"hp": amount}, null, false)


func die() -> void:
	if float(social_stats.get("disabled", 0.0)) >= 1.0:
		return

	if npc_inventory_drop == null:
		push_error("Definitively dead NPC '%s' is missing its NpcInventoryDrop component." % String(get_npc_location_id()))
	elif not npc_inventory_drop.drop_inventory_on_death():
		push_warning("Definitive death inventory drop failed for NPC '%s'; live inventory was preserved." % String(get_npc_location_id()))

	social_stats["disabled"] = 1.0
	knockout_bar_active = false
	is_downed = false
	update_hp_bar()
	update_knockout_bar()
	social_stats_changed.emit(social_stats.duplicate())

	# Add disabled/death animations here later:
	# if animation_player != null:
	# 	animation_player.play("disabled")
	if npc_state_machine != null:
		syncing_state_machine_values = true
		npc_state_machine.replace_values(social_stats, null, {"disabled": 1.0}, false)
		syncing_state_machine_values = false
		npc_state_machine.disable("dead")
	else:
		velocity = Vector2.ZERO
		set_physics_process(false)


func drop_inventory_on_definitive_death() -> bool:
	if npc_inventory_drop == null:
		push_error("NPC '%s' is missing its NpcInventoryDrop component." % String(get_npc_location_id()))
		return false
	return npc_inventory_drop.drop_inventory_on_death()


func get_favor() -> float:
	return float(social_stats.get("favor", 0.0))


func get_relationship_id() -> StringName:
	if relationship_id != &"":
		return relationship_id

	if location_id != &"":
		return location_id

	if is_inside_tree():
		return StringName(String(get_path()))

	return StringName("npc:%s" % get_instance_id())


func get_npc_location_id() -> StringName:
	if location_id != &"":
		return location_id

	if relationship_id != &"":
		return relationship_id

	if is_inside_tree():
		return StringName(String(get_path()))

	return StringName("npc:%s" % get_instance_id())


func get_npc_scene_path() -> String:
	if not npc_scene_path.is_empty():
		return npc_scene_path

	if not scene_file_path.is_empty():
		return scene_file_path

	return ""


func _resolve_npc_inventory() -> NpcInventoryComponent:
	if (
		npc_inventory != null
		and is_instance_valid(npc_inventory)
		and not npc_inventory.is_queued_for_deletion()
	):
		return npc_inventory
	var candidate := get_node_or_null("NpcInventory") as NpcInventoryComponent
	if (
		candidate != null
		and is_instance_valid(candidate)
		and not candidate.is_queued_for_deletion()
	):
		npc_inventory = candidate
		return candidate
	return null


func get_inventory() -> InventoryModel:
	var inventory_component := _resolve_npc_inventory()
	if inventory_component == null:
		push_error("Persistent SocialNpc '%s' is missing its NpcInventory component." % name)
		return null
	return inventory_component.get_inventory()


func has_available_inventory_food() -> bool:
	var inventory_component := _resolve_npc_inventory()
	return inventory_component != null and inventory_component.has_available_food()


func get_best_available_inventory_food() -> StringName:
	var inventory_component := _resolve_npc_inventory()
	return inventory_component.get_best_available_food() if inventory_component != null else &""


func get_inventory_save_data() -> Dictionary:
	var inventory_component := _resolve_npc_inventory()
	if inventory_component == null:
		push_error("Persistent SocialNpc '%s' cannot serialize inventory: component is missing." % name)
		return {}
	return inventory_component.get_save_data()


func apply_inventory_save_data(data: Dictionary) -> InventoryResult:
	var inventory_component := _resolve_npc_inventory()
	if inventory_component == null:
		return InventoryResult.failed(
			InventoryResult.Code.INVALID_SAVE_DATA,
			"Persistent SocialNpc '%s' is missing its NpcInventory component." % name
		)
	return inventory_component.apply_save_data(data)


func reset_inventory() -> void:
	var inventory_component := _resolve_npc_inventory()
	if inventory_component == null:
		push_error("Persistent SocialNpc '%s' cannot reset inventory: component is missing." % name)
		return
	inventory_component.reset_inventory()


func initialize_merchant_starting_inventory() -> InventoryResult:
	if merchant_component == null:
		return InventoryResult.succeeded("NPC is not configured as a merchant.")
	return merchant_component.initialize_starting_inventory()


func try_open_trade(_player: Node) -> bool:
	if not can_trade_with_player(_player):
		return false
	var hud := get_node_or_null("/root/PlayerHud")
	if hud == null or not hud.has_method("open_trade_screen"):
		return false
	merchant_component.bind_trade_player(_player)
	return bool(hud.call("open_trade_screen", merchant_component))


func can_trade_with_player(_player: Node = null) -> bool:
	if merchant_component == null or float(social_stats.get("disabled", 0.0)) >= 1.0 or get_inventory() == null:
		return false
	var locations := get_node_or_null("/root/NpcLocations")
	return locations != null and locations.call("get_live_npc", String(get_npc_location_id())) == self


func can_travel_with_player(player: Node = null) -> bool:
	return get_travel_unavailable_reason(player).is_empty()


func get_travel_unavailable_reason(player: Node = null) -> String:
	var component := get_node_or_null("TravelCompanion") as TravelCompanionComponent
	if component == null:
		return "This NPC is not configured for travel."
	var locations := get_node_or_null("/root/NpcLocations")
	if locations != null and locations.has_method("get_live_npc"):
		if locations.call("get_live_npc", String(get_npc_location_id())) != self:
			return "This is not the active NPC instance."
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime == null:
		return "Travel runtime unavailable."
	if runtime.call("is_travel_active") and not runtime.call("is_active_companion", self):
		return "Another companion is already traveling."
	return component.get_unavailable_reason(self, player)


func try_toggle_travel_with_player(player: Node) -> Dictionary:
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime == null:
		return {"success": false, "reason": "Travel runtime unavailable."}
	if runtime.call("is_active_companion", self):
		return runtime.call("request_stop_travel", self)
	var reason := get_travel_unavailable_reason(player)
	if not reason.is_empty():
		return {"success": false, "reason": reason}
	var component := get_node_or_null("TravelCompanion") as TravelCompanionComponent
	return runtime.call("start_travel", self, player, component.travel_policy)


func get_personality_traits() -> Dictionary:
	return Personality.normalize(personality_traits)


func get_npc_location_save_data() -> Dictionary:
	return {
		"social_stats": social_stats.duplicate(true),
		"world_simulation_profile": _get_world_simulation_profile(),
		"starts_moving_right": starts_moving_right,
		"patrol_range": patrol_range,
		"walk_speed": walk_speed,
		"use_state_machine_when_available": use_state_machine_when_available,
		"relationship_id": String(get_relationship_id()),
		"location_id": String(location_id),
	}


func _get_world_simulation_profile() -> Dictionary:
	# Off-screen simulation reads the same per-NPC rates configured on this machine instance.
	if npc_state_machine == null:
		return {}

	var tired_rest_threshold := 50.0
	var tired_rest_rule = npc_state_machine.value_state_rules.get("tired_rest", {})
	if tired_rest_rule is Dictionary:
		tired_rest_threshold = float(tired_rest_rule.get("at_least", tired_rest_threshold))
	var tired_rest_floor := 40.0
	var rest_state := npc_state_machine.get_state(&"Rest")
	if rest_state != null and rest_state.has_method("get_tired_floor"):
		tired_rest_floor = float(rest_state.call("get_tired_floor"))

	var talk_interval_minutes := maxf(
		float(npc_state_machine.talk_need_growth_interval_game_minutes),
		0.001
	)
	return {
		"personality": get_personality_traits(),
		"goal_utility": npc_state_machine.get_goal_utility_settings(),
		"passive_needs_enabled": npc_state_machine.passive_needs_enabled,
		"passive_healing_per_game_day": npc_state_machine.passive_healing_per_game_day,
		"starvation_damage_per_game_day": npc_state_machine.starvation_damage_per_game_day,
		"max_hp": max_hp,
		"rates_per_game_hour": {
			"sleep_need": npc_state_machine.sleep_need_growth_per_game_hour,
			"hunger": npc_state_machine.hunger_growth_per_game_hour,
			"boredom": npc_state_machine.boredom_growth_per_game_hour,
			"talk_need": (
				npc_state_machine.talk_need_growth_per_interval
				* (60.0 / talk_interval_minutes)
			),
		},
		"tired": {
			"enabled": npc_state_machine.tired_enabled,
			"value_name": String(npc_state_machine.tired_value_name),
			"idle_growth_per_game_hour": npc_state_machine.tired_growth_per_idle_game_hour,
			"action_growth_per_game_hour": npc_state_machine.tired_growth_per_action_game_hour,
			"fight_growth_per_game_hour": npc_state_machine.tired_growth_per_fight_game_hour,
			"rest_recovery_per_game_hour": npc_state_machine.tired_recovery_per_rest_game_hour,
			"rest_threshold": tired_rest_threshold,
			"rest_floor": tired_rest_floor,
			"inactive_states": npc_state_machine.tired_inactive_states.duplicate(),
		},
		"loneliness_recovery": {
			"enabled": npc_state_machine.loneliness_recovery_enabled,
			"value_name": String(npc_state_machine.loneliness_value_name),
			"talk_need_below": npc_state_machine.loneliness_recovery_talk_need_below,
			"full_recovery_game_hours": npc_state_machine.loneliness_full_recovery_game_hours,
		},
		"social_acceptance": {
			"minimum_favor": npc_state_machine.npc_social_acceptance_minimum_favor,
			"maximum_anger": npc_state_machine.npc_social_acceptance_maximum_anger,
			"maximum_fear": npc_state_machine.npc_social_acceptance_maximum_fear,
		},
		"memory": {
			"recent_refusal_retry_delay_game_hours": npc_state_machine.recent_refusal_retry_delay_game_hours,
			"recent_harm_social_delay_game_hours": npc_state_machine.recent_harm_social_delay_game_hours,
			"recent_conversation_repeat_delay_game_hours": npc_state_machine.recent_conversation_repeat_delay_game_hours,
			"target_unavailable_retry_hours": npc_state_machine.target_unavailable_retry_game_hours,
			"movement_failed_retry_hours": npc_state_machine.movement_failed_retry_game_hours,
			"intention_target_lost_retry_hours": npc_state_machine.intention_target_lost_retry_game_hours,
		},
		"social_seeking": {
			"enabled": npc_state_machine.world_social_seeking_enabled,
			"talk_need_threshold": npc_state_machine.cross_scene_talk_need_threshold,
			"priority": npc_state_machine.cross_scene_talk_priority,
			"minimum_npc_favor": npc_state_machine.cross_scene_minimum_npc_favor,
		},
		"anger_decay": {
			"enabled": npc_state_machine.anger_decay_enabled,
			"value_name": String(npc_state_machine.anger_decay_value_name),
			"full_decay_game_hours": npc_state_machine.anger_full_decay_game_hours,
		},
		"fear_decay": {
			"enabled": npc_state_machine.fear_decay_enabled,
			"panic_floor": npc_state_machine.fear_panic_floor,
			"panic_cooldown_game_hours": (
				npc_state_machine.fear_panic_cooldown_game_minutes / 60.0
			),
			"slow_decay_per_game_hour": npc_state_machine.fear_slow_decay_per_game_hour,
			"stop_value": maxf(
				npc_state_machine.get_flee_fear_threshold()
					- npc_state_machine.fear_decay_stop_below_flee_threshold_by,
				0.0
			),
		},
	}


func apply_npc_location_save_data(data: Dictionary) -> void:
	var saved_profile = data.get("world_simulation_profile", {})
	if saved_profile is Dictionary and saved_profile.has("personality"):
		personality_traits = Personality.normalize(saved_profile.personality)
	var identity_changed := false
	if data.has("social_stats") and data["social_stats"] is Dictionary:
		social_stats = _normalize_stat_values(data["social_stats"])
	if data.has("starts_moving_right"):
		starts_moving_right = bool(data["starts_moving_right"])
	if data.has("patrol_range"):
		patrol_range = float(data["patrol_range"])
	if data.has("walk_speed"):
		walk_speed = float(data["walk_speed"])
	if data.has("use_state_machine_when_available"):
		use_state_machine_when_available = bool(data["use_state_machine_when_available"])
	if data.has("relationship_id"):
		var next_relationship_id := StringName(String(data["relationship_id"]))
		identity_changed = identity_changed or next_relationship_id != relationship_id
		relationship_id = next_relationship_id
	if data.has("location_id"):
		var next_location_id := StringName(String(data["location_id"]))
		identity_changed = identity_changed or next_location_id != location_id
		location_id = next_location_id
	if identity_changed and _relationship_identity_initialized:
		_setup_relationship_identity()

	_ensure_social_stats()
	if hp_bar != null:
		update_hp_bar()
	if favor_bar != null:
		_update_favor_bar()
	if body_visual != null:
		_update_visual_mood()
	if name_label != null:
		_update_name_tag()

	if npc_state_machine != null:
		syncing_state_machine_values = true
		npc_state_machine.replace_values(social_stats, null, {}, false)
		syncing_state_machine_values = false
		npc_state_machine.evaluate_persistent_combat_reactions()


func set_npc_location_position(spawn_position: Vector2) -> void:
	global_position = spawn_position
	home_position = spawn_position


func get_relationship_favor_for(other: Node, fallback: float = -1.0) -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("get_favor"):
		return default_relationship_favor if fallback < 0.0 else fallback

	var default_favor := default_relationship_favor if fallback < 0.0 else fallback
	return float(relationships.call("get_favor", self, other, default_favor))


func change_relationship_favor_for(other: Node, delta: float, reason: String = "manual") -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("change_favor"):
		return default_relationship_favor

	return float(relationships.call("change_favor", self, other, delta, reason))


func set_relationship_favor_for(other: Node, value: float, reason: String = "manual") -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("set_favor"):
		return value

	return float(relationships.call("set_favor", self, other, value, reason))


func get_relationship_anger_for(other: Node, fallback: float = 0.0) -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("get_anger"):
		return fallback

	return float(relationships.call("get_anger", self, other, fallback))


func change_relationship_anger_for(other: Node, delta: float, reason: String = "manual") -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("change_anger"):
		return 0.0

	return float(relationships.call("change_anger", self, other, delta, reason))


func decay_relationship_anger(game_hours: float, full_decay_game_hours: float) -> void:
	if game_hours <= 0.0 or full_decay_game_hours <= 0.0:
		return

	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("decay_anger_for"):
		return

	var decay_amount := (100.0 / full_decay_game_hours) * game_hours
	relationships.call("decay_anger_for", self, decay_amount)


func get_relationship_fear_for(other: Node, fallback: float = 0.0) -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("get_fear"):
		return fallback

	return float(relationships.call("get_fear", self, other, fallback))


func change_relationship_fear_for(other: Node, delta: float, reason: String = "manual") -> float:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("change_fear"):
		return 0.0

	return float(relationships.call("change_fear", self, other, delta, reason))


func should_flee_from_npc(other: Node) -> bool:
	return (
		other != null
		and other.is_in_group("npc")
		and should_flee_from_actor(other)
	)


func should_flee_from_actor(other: Node) -> bool:
	return (
		other != null
		and is_instance_valid(other)
		and get_relationship_anger_for(other, 0.0) < npc_relationship_fight_anger_threshold
		and get_relationship_fear_for(other, 0.0) >= npc_relationship_flee_fear_threshold
	)


func get_relationship_flee_fear_threshold() -> float:
	return npc_relationship_flee_fear_threshold


func should_fight_npc(other: Node) -> bool:
	return (
		other != null
		and other.is_in_group("npc")
		and should_fight_actor(other)
	)


func should_fight_actor(other: Node) -> bool:
	return (
		other != null
		and is_instance_valid(other)
		and (other.is_in_group("player") or other.is_in_group("npc"))
		and get_relationship_anger_for(other, 0.0)
			>= npc_relationship_fight_anger_threshold
	)


func decay_relationship_fear(
	game_hours: float,
	panic_floor: float,
	panic_cooldown_game_hours: float,
	slow_decay_per_game_hour: float,
	stop_value: float
) -> void:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("decay_fear_for"):
		return

	relationships.call(
		"decay_fear_for",
		self,
		game_hours,
		panic_floor,
		panic_cooldown_game_hours,
		slow_decay_per_game_hour,
		stop_value
	)


func has_met_npc(other: Node) -> bool:
	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("has_met"):
		return false

	return bool(relationships.call("has_met", self, other))


func get_hp() -> float:
	return clampf(float(social_stats.get("hp", max_hp)), 0.0, max_hp)


func get_max_hp() -> float:
	return max_hp


func get_knockout() -> float:
	return clampf(float(social_stats.get("knockout", 0.0)), 0.0, max_knockout)


func get_display_name() -> String:
	if character_profile != null:
		var profile_name := character_profile.display_name.strip_edges()
		if not profile_name.is_empty():
			return profile_name
	return _get_legacy_display_name()


func get_character_profile_snapshot() -> Dictionary:
	var snapshot := {
		"display_name": "",
		"subtitle": "",
		"description": "",
		"portrait_path": "",
		"accent_color": Color(0.31, 0.62, 0.72, 1.0),
	}
	if character_profile != null:
		snapshot.merge(character_profile.get_snapshot(), true)
	if String(snapshot.get("display_name", "")).strip_edges().is_empty():
		snapshot["display_name"] = _get_legacy_display_name()
	return snapshot.duplicate(true)


func _get_legacy_display_name() -> String:
	# Keeps authored scenes and old saves unchanged when no profile is assigned.
	if not display_name.is_empty():
		return display_name

	if relationship_id != &"":
		return String(relationship_id).capitalize()

	if location_id != &"":
		return String(location_id).capitalize()

	return String(name)


func setup_hp_bar() -> void:
	if hp_bar == null:
		return

	hp_bar.setup_hp(max_hp, get_hp())


func update_hp_bar() -> void:
	if hp_bar == null:
		return

	hp_bar.set_hp(get_hp())


func setup_knockout_bar() -> void:
	if knockout_bar == null:
		knockout_bar = ProgressBar.new()
		knockout_bar.name = "KnockoutBar"
		knockout_bar.offset_left = -36.0
		knockout_bar.offset_top = -109.0
		knockout_bar.offset_right = 36.0
		knockout_bar.offset_bottom = -105.0
		knockout_bar.show_percentage = false
		add_child(knockout_bar)

	knockout_bar.min_value = 0.0
	knockout_bar.max_value = maxf(max_knockout, 1.0)
	update_knockout_bar()


func update_knockout_bar() -> void:
	if knockout_bar == null:
		return

	var current_knockout := get_knockout()
	knockout_bar.max_value = maxf(max_knockout, 1.0)
	knockout_bar.value = current_knockout
	knockout_bar.visible = knockout_bar_active and current_knockout > 0.0


func apply_knockout(amount: float, actor: Node2D = null, evaluate_reactions: bool = true) -> void:
	if amount <= 0.0 or get_hp() <= 0.0 or max_knockout <= 0.0:
		return

	knockout_bar_active = true
	_set_knockout(get_knockout() + amount, actor, evaluate_reactions)


func _process_knockout_recovery(delta: float) -> void:
	if not knockout_bar_active:
		knockout_recovery_elapsed = 0.0
		knockout_recovery_pending_delta = 0.0
		return

	var current_knockout := get_knockout()
	if current_knockout <= 0.0:
		knockout_bar_active = false
		is_downed = false
		knockout_recovery_elapsed = 0.0
		knockout_recovery_pending_delta = 0.0
		update_knockout_bar()
		return

	var decay_rate := downed_decay_per_second if _is_in_downed_recovery() else knockout_decay_per_second
	var next_knockout := move_toward(
		current_knockout, 0.0, maxf(decay_rate, 0.0) * maxf(delta, 0.0)
	)
	if is_equal_approx(current_knockout, next_knockout):
		return

	# Keep authoritative numbers exact for damage, saves and Downed. Only the
	# routine notification/presentation work is batched; zero is published now.
	social_stats["knockout"] = next_knockout
	_update_knockout_state()
	knockout_recovery_elapsed += maxf(delta, 0.0)
	knockout_recovery_pending_delta += next_knockout - current_knockout
	var publish_recovery := (
		next_knockout <= 0.0
		or knockout_recovery_elapsed >= maxf(knockout_recovery_notify_seconds, 0.05)
	)
	var published_delta := knockout_recovery_pending_delta if publish_recovery else 0.0
	if publish_recovery:
		knockout_recovery_elapsed = 0.0
		knockout_recovery_pending_delta = 0.0
		knockout_bar_active = next_knockout > 0.0
		update_knockout_bar()
	if _state_machine_active():
		syncing_state_machine_values = true
		npc_state_machine.sync_knockout_recovery(next_knockout, published_delta)
		syncing_state_machine_values = false
	if publish_recovery:
		social_stats_changed.emit(social_stats.duplicate())


func _set_knockout(next_value: float, actor: Node2D = null, evaluate_reactions: bool = true) -> void:
	var previous_value := get_knockout()
	var clamped_value := clampf(next_value, 0.0, maxf(max_knockout, 1.0))
	if is_equal_approx(previous_value, clamped_value):
		update_knockout_bar()
		return

	social_stats["knockout"] = clamped_value
	knockout_recovery_elapsed = 0.0
	knockout_recovery_pending_delta = 0.0
	var changed_stats := {"knockout": clamped_value - previous_value}
	_update_knockout_state()
	update_knockout_bar()

	if _state_machine_active():
		syncing_state_machine_values = true
		npc_state_machine.replace_values(social_stats, actor, changed_stats, evaluate_reactions)
		syncing_state_machine_values = false

	social_stats_changed.emit(social_stats.duplicate())


func _update_knockout_state() -> void:
	var current_knockout := get_knockout()
	if current_knockout >= maxf(max_knockout, 1.0):
		is_downed = true
	elif current_knockout <= 0.0:
		is_downed = false


func _is_in_downed_recovery() -> bool:
	if is_downed:
		return true

	return npc_state_machine != null and npc_state_machine.is_in_state(&"Downed")


func _ensure_social_stats() -> void:
	var default_stats := {
		"favor": 50.0,
		"love": 0.0,
		"trust": 50.0,
		"anger": 0.0,
		"hunger": 25.0,
		"energy": 100.0,
		"sleep_need": 0.0,
		"tired": 0.0,
		"boredom": 0.0,
		"bored": 0.0,
		"talk_need": 0.0,
		"lonely": 0.0,
		"sadness": 0.0,
		"suspicion": 0.0,
		"curiosity": 0.0,
		"hp": 100.0,
		"knockout": 0.0,
		"disabled": 0.0
	}

	social_stats = _normalize_stat_values(social_stats)

	for stat_key in default_stats.keys():
		if not social_stats.has(stat_key):
			social_stats[stat_key] = default_stats[stat_key]

	social_stats["hp"] = clampf(float(social_stats.get("hp", max_hp)), 0.0, max_hp)
	social_stats["knockout"] = clampf(float(social_stats.get("knockout", 0.0)), 0.0, max_knockout)
	knockout_bar_active = get_knockout() > 0.0
	_update_knockout_state()


func _get_stat_max_value(stat_key: String) -> float:
	if stat_key == "hp":
		return max_hp
	if stat_key == "knockout":
		return maxf(max_knockout, 1.0)

	return 100.0


func _normalize_stat_values(values: Dictionary) -> Dictionary:
	var normalized := values.duplicate(true)
	for old_key in STAT_KEY_ALIASES.keys():
		if not normalized.has(old_key):
			continue

		var new_key := String(STAT_KEY_ALIASES[old_key])
		if not normalized.has(new_key):
			normalized[new_key] = normalized[old_key]
		normalized.erase(old_key)
	for deprecated_key in DEPRECATED_GLOBAL_STAT_KEYS:
		normalized.erase(deprecated_key)

	return normalized


func _normalize_stat_delta(stat_delta: Dictionary) -> Dictionary:
	var normalized := {}
	for stat_key in stat_delta.keys():
		var key := _canonical_stat_key(stat_key)
		if DEPRECATED_GLOBAL_STAT_KEYS.has(key):
			continue
		normalized[key] = float(normalized.get(key, 0.0)) + float(stat_delta[stat_key])

	return normalized


func _canonical_stat_key(stat_key) -> String:
	var key := String(stat_key)
	if STAT_KEY_ALIASES.has(key):
		return String(STAT_KEY_ALIASES[key])

	return key


func _remove_stored_only_stats(stat_changes: Dictionary) -> void:
	for stat_key in stat_changes.keys():
		if STORED_ONLY_STAT_KEYS.has(_canonical_stat_key(stat_key)):
			stat_changes.erase(stat_key)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	elif velocity.y > 0.0:
		velocity.y = 0.0


func _process_patrol() -> void:
	if global_position.x > home_position.x + patrol_range:
		direction = -1
	elif global_position.x < home_position.x - patrol_range:
		direction = 1

	velocity.x = direction * walk_speed
	_update_facing()


func _react_to_event(actor: Node2D, favor_delta: float) -> void:
	reaction_timer = reaction_pause_time
	reaction_velocity_x = 0.0

	if actor == null or not is_instance_valid(actor):
		return

	var actor_direction := signf(actor.global_position.x - global_position.x)
	if actor_direction == 0.0:
		return

	if favor_delta < 0.0:
		direction = int(-actor_direction)
		reaction_velocity_x = direction * walk_speed * negative_reaction_speed_multiplier
	else:
		direction = int(actor_direction)

	_update_facing()


func _update_facing() -> void:
	if direction == 0:
		direction = 1
	if (
		npc_animation_controller != null
		and npc_animation_controller.face_x_direction(float(direction))
	):
		return

	sight_pivot.scale.x = direction


func _update_favor_bar(presentation: Dictionary = {}) -> void:
	if favor_bar == null:
		return
	favor_bar.min_value = favor_min
	favor_bar.max_value = favor_max
	var current_presentation := presentation
	if current_presentation.is_empty():
		current_presentation = (
			_get_compact_player_relationship_presentation_snapshot()
		)
	if not bool(current_presentation.get("available", false)):
		favor_bar.value = favor_min
		favor_bar.visible = false
		return
	favor_bar.value = clampf(
		float(current_presentation.get("favor", favor_min)),
		favor_min,
		favor_max
	)


func get_player_relationship_presentation_snapshot() -> Dictionary:
	return player_relationship_presentation.get_opinion_snapshot(
		_get_player()
	)


func _get_compact_player_relationship_presentation_snapshot() -> Dictionary:
	return player_relationship_presentation.get_opinion_snapshot(
		_get_player(),
		false
	)


func get_player_favor_for_presentation():
	var presentation := (
		_get_compact_player_relationship_presentation_snapshot()
	)
	if not bool(presentation.get("available", false)):
		return null
	return float(presentation.get("favor", 0.0))


func refresh_player_relationship_presentation(
	presentation: Dictionary = {}
) -> void:
	var current_presentation := presentation
	if current_presentation.is_empty():
		current_presentation = (
			_get_compact_player_relationship_presentation_snapshot()
		)
	_update_favor_bar(current_presentation)
	_update_visual_mood(current_presentation)
	_update_favor_bar_visibility(current_presentation)


func _update_favor_bar_visibility(presentation: Dictionary = {}) -> void:
	if favor_bar == null:
		return
	if CleanModeSystem.is_clean_active(self):
		favor_bar.visible = false
		return
	var had_cached_player := (
		cached_player != null and is_instance_valid(cached_player)
	)
	var player := _get_player()
	if player == null:
		favor_bar.visible = false
		return
	var current_presentation := presentation
	if current_presentation.is_empty():
		current_presentation = (
			_get_compact_player_relationship_presentation_snapshot()
		)
	if not had_cached_player:
		_update_favor_bar(current_presentation)
		_update_visual_mood(current_presentation)
	if not bool(current_presentation.get("available", false)):
		favor_bar.visible = false
		return

	favor_bar.visible = global_position.distance_to(player.global_position) <= favor_bar_visible_distance


func _get_player() -> Node2D:
	# Returns the cached player when still valid; otherwise re-scans the group once.
	if cached_player != null and is_instance_valid(cached_player):
		return cached_player

	cached_player = get_tree().get_first_node_in_group("player") as Node2D
	return cached_player


func _update_visual_mood(presentation: Dictionary = {}) -> void:
	if body_visual == null:
		return
	var current_presentation := presentation
	if current_presentation.is_empty():
		current_presentation = (
			_get_compact_player_relationship_presentation_snapshot()
		)
	if not bool(current_presentation.get("available", false)):
		body_visual.color = neutral_body_color
		return
	var favor_ratio := inverse_lerp(
		favor_min,
		favor_max,
		float(current_presentation.get("favor", favor_min))
	)
	favor_ratio = clampf(favor_ratio, 0.0, 1.0)

	if favor_ratio < 0.34:
		body_visual.color = Color(0.85, 0.18, 0.14, 1.0)
	elif favor_ratio < 0.67:
		body_visual.color = Color(0.9, 0.78, 0.25, 1.0)
	else:
		body_visual.color = Color(0.25, 0.75, 0.35, 1.0)


func _on_sight_area_body_entered(body: Node2D) -> void:
	if not perception_enabled:
		return
	if body == self:
		return
	if seen_targets.has(body):
		return

	seen_targets.append(body)
	_try_meet_relationship_target(body)

	var defer_player_colliders := body.has_method("set_defer_collider_changes")
	if defer_player_colliders:
		body.call("set_defer_collider_changes", true)
	if npc_state_machine != null:
		npc_state_machine.notify_target_seen(body)
	target_seen.emit(body)
	if defer_player_colliders and is_instance_valid(body):
		body.call("set_defer_collider_changes", false)


func _on_sight_area_body_exited(body: Node2D) -> void:
	if body == self:
		return
	seen_targets.erase(body)
	if not perception_enabled:
		return
	if npc_state_machine != null:
		npc_state_machine.notify_target_lost(body)
	target_lost.emit(body)


func _setup_state_machine() -> void:
	if npc_state_machine == null:
		return

	# The same SocialNpc scene still works without this child; this path opts into state behavior.
	npc_state_machine.bind_npc(self)

	var values_changed_callback := Callable(self, "_on_npc_state_machine_values_changed")
	if not npc_state_machine.values_changed.is_connected(values_changed_callback):
		npc_state_machine.values_changed.connect(values_changed_callback)

	var values_replaced_callback := Callable(self, "_on_npc_state_machine_values_replaced")
	if not npc_state_machine.values_replaced.is_connected(values_replaced_callback):
		npc_state_machine.values_replaced.connect(values_replaced_callback)

	syncing_state_machine_values = true
	npc_state_machine.replace_values(social_stats)
	syncing_state_machine_values = false


func _setup_relationship_identity() -> void:
	var resolved_id := get_relationship_id()
	var relationships := _get_relationship_system()
	if (
		relationships != null
		and relationships.has_method("register_actor_identity")
	):
		var registered_id := String(
			relationships.call("register_actor_identity", self)
		).strip_edges()
		if not registered_id.is_empty():
			resolved_id = StringName(registered_id)
	if resolved_id == &"":
		return

	set_meta("relationship_id", String(resolved_id))
	player_relationship_presentation.bind(
		self, relationships
	)
	_relationship_identity_initialized = true


func _setup_npc_tags() -> void:
	# Stores tags as metadata and Godot groups so spots/interactions can gate on them.
	set_meta("npc_tags", npc_tags.duplicate())

	for npc_tag in npc_tags:
		var tag_text := String(npc_tag)
		if tag_text.is_empty():
			continue

		add_to_group(tag_text)


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_update_name_tag()
	_update_favor_bar_visibility()


func _update_name_tag() -> void:
	# Refreshes the visible name label, optionally including the stable location id.
	if name_label == null:
		return

	var should_show := show_name_tag and not CleanModeSystem.is_clean_active(self)
	name_label.visible = should_show
	if not should_show:
		return

	var label_text := get_display_name()
	var location_text := String(get_npc_location_id())
	if show_location_id_in_name_tag and not location_text.is_empty() and location_text != label_text:
		label_text = "%s [%s]" % [label_text, location_text]

	name_label.text = label_text


func _setup_location_tracking() -> bool:
	if not use_npc_location_tracking:
		return true

	var tracker := _get_npc_location_tracker()
	if tracker == null or not tracker.has_method("register_npc"):
		return true

	if not bool(tracker.call("register_npc", self)):
		queue_free()
		return false

	set_meta("npc_location_id", String(get_npc_location_id()))
	return true


func _unregister_location_tracking() -> void:
	if not use_npc_location_tracking:
		return

	var tracker := _get_npc_location_tracker()
	if tracker == null or not tracker.has_method("unregister_npc"):
		return

	tracker.call("unregister_npc", self)


func _try_meet_relationship_target(target: Node2D) -> void:
	if not use_relationships or target == null or target == self:
		return

	if not _is_relationship_target(target):
		return

	var relationships := _get_relationship_system()
	if relationships == null or not relationships.has_method("meet"):
		return

	# Relationship favor is per other NPC, separate from the broad social_stats favor value.
	relationships.call("meet", self, target, default_relationship_favor, meet_relationship_favor_delta, {
		"reason": "seen",
		"scope": "sight",
	})


func _is_relationship_target(target: Node) -> bool:
	for group_name in relationship_target_groups:
		if target.is_in_group(String(group_name)):
			return true

	return false


func _get_relationship_system() -> Node:
	return get_node_or_null("/root/Relationships")


func _get_npc_location_tracker() -> Node:
	return get_node_or_null("/root/NpcLocations")


func _setup_event_bus() -> void:
	if not listen_to_event_bus:
		return

	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus == null:
		return

	var callback := Callable(self, "_on_event_bus_event")
	if listen_to_npc_event_bus_only and event_bus.has_signal(&"npc_event_emitted"):
		if not event_bus.is_connected(&"npc_event_emitted", callback):
			event_bus.connect(&"npc_event_emitted", callback)
	elif not event_bus.is_connected(&"event_emitted", callback):
		event_bus.connect(&"event_emitted", callback)


func _disconnect_event_bus() -> void:
	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus == null:
		return

	var callback := Callable(self, "_on_event_bus_event")
	if event_bus.has_signal(&"npc_event_emitted") and event_bus.is_connected(&"npc_event_emitted", callback):
		event_bus.disconnect(&"npc_event_emitted", callback)
	if event_bus.is_connected(&"event_emitted", callback):
		event_bus.disconnect(&"event_emitted", callback)


func _on_event_bus_event(event_name: StringName, payload: Dictionary) -> void:
	# Sleeping NPCs ignore ambient/observed events; direct damage still reaches take_damage().
	if npc_state_machine != null and npc_state_machine.is_in_state(&"Sleep"):
		return

	var reaction_rule := _get_event_reaction_rule(event_name)
	if reaction_rule.is_empty():
		reaction_rule = _get_payload_reaction_rule(payload)

	if reaction_rule.is_empty():
		return

	if not _event_reaction_matches(reaction_rule, payload):
		return
	if event_name == &"monster_bell_rung":
		_handle_monster_bell_event(reaction_rule, payload)
		return

	var actor := _get_event_actor(payload)
	var stat_delta := _get_rule_dictionary(reaction_rule, "stat_delta")
	var local_stat_delta := _get_rule_dictionary(reaction_rule, "local_stat_delta")
	var directed_opinion_delta := _get_rule_dictionary(
		reaction_rule, "directed_opinion_delta"
	)
	var state_name := _get_rule_state_name(reaction_rule)
	var apply_witness_consequences := (
		event_name != &"damage_dealt"
		or CombatSocialPolicy.allows_witness_consequences(
			_get_payload_node(payload, "target"), monster_damage_groups
		)
	)
	if not apply_witness_consequences:
		# Hearing combat may still request attention. It must not spend opinions
		# or spread broad anger merely because someone hurt a monster.
		stat_delta = {}
		local_stat_delta = {}
		directed_opinion_delta = {}

	# Event reactions are one-shot value changes, so they stay responsive without frame polling.
	if not local_stat_delta.is_empty() or not directed_opinion_delta.is_empty():
		_apply_explicit_event_deltas(
			local_stat_delta,
			directed_opinion_delta,
			actor,
			event_name,
			state_name == &""
		)
	elif not stat_delta.is_empty():
		apply_social_event(
			stat_delta,
			actor,
			bool(reaction_rule.get("requires_actor_visibility", false)),
			"event_bus:%s" % String(event_name),
			{"source": "event_bus", "event_name": String(event_name)}
		)

	if (
		state_name != &""
		and npc_state_machine != null
		and not _event_reaction_state_is_redundant_during_fight(state_name)
	):
		npc_state_machine.request_state(
			state_name,
			actor,
			"event_bus:%s" % String(event_name),
			int(reaction_rule.get("priority", 0))
		)
	if (
		event_name == &"damage_dealt"
		and apply_witness_consequences
		and _reprimand_coordinator != null
	):
		_reprimand_coordinator.consider_witnessed_damage(payload)


func _handle_monster_bell_event(
	reaction_rule: Dictionary,
	payload: Dictionary
) -> void:
	var monster := _find_monster_for_bell(payload)
	if monster != null:
		if npc_state_machine != null:
			npc_state_machine.request_monster_reaction(
				monster,
				"event_bus:monster_bell_rung",
				int(reaction_rule.get("priority", 94))
			)
		return

	# A false alarm first gets the ordinary brief sound reaction. The reprimand
	# coordinator waits for ReactToEvent to finish before its existing Talk state
	# approaches the responsible Player.
	var reaction_target := _get_payload_node(payload, "source") as Node2D
	if reaction_target == null:
		reaction_target = _get_payload_node(payload, "target") as Node2D
	var state_name := _get_rule_state_name(reaction_rule)
	if (
		state_name != &""
		and npc_state_machine != null
		and not _event_reaction_state_is_redundant_during_fight(state_name)
	):
		npc_state_machine.request_state(
			state_name,
			reaction_target,
			"event_bus:monster_bell_false_alarm",
			int(payload.get("false_alarm_reaction_priority", 45))
		)

	var actor := _get_payload_node(payload, "actor") as Node2D
	if actor == null or not actor.is_in_group("player"):
		return
	var opinion_delta := _get_rule_dictionary(
		reaction_rule, "false_alarm_directed_opinion_delta"
	)
	if opinion_delta.is_empty():
		opinion_delta = _get_rule_dictionary(
			payload, "false_alarm_directed_opinion_delta"
		)
	_apply_explicit_event_deltas(
		{}, opinion_delta, actor, &"monster_bell_false_alarm", false
	)
	if _reprimand_coordinator != null:
		_reprimand_coordinator.consider_false_monster_alarm(payload)


func _event_reaction_state_is_redundant_during_fight(
	state_name: StringName
) -> bool:
	# Fight already owns movement, facing, and interruption policy. Keep processing
	# the event and its social consequences, but do not build a transient reaction
	# intent which Fight cannot use and would ordinarily reject.
	return (
		state_name == &"ReactToEvent"
		and npc_state_machine != null
		and npc_state_machine.is_primary_state(&"Fight")
	)


func _find_monster_for_bell(payload: Dictionary) -> Node2D:
	var event_actor := _get_payload_node(payload, "actor") as Node2D
	if _is_live_monster_for_bell(event_actor):
		return event_actor
	if npc_state_machine == null or get_tree() == null:
		return null

	var event_position := global_position
	var position_value = payload.get("position", null)
	if position_value is Vector2:
		event_position = position_value
	var closest: Node2D
	var closest_distance_squared := INF
	var considered: Dictionary = {}
	for group_name in npc_state_machine.monster_target_groups:
		for candidate_value in get_tree().get_nodes_in_group(String(group_name)):
			var candidate := candidate_value as Node2D
			if candidate == null or considered.has(candidate.get_instance_id()):
				continue
			considered[candidate.get_instance_id()] = true
			if not _is_live_monster_for_bell(candidate):
				continue
			var distance_squared := event_position.distance_squared_to(
				candidate.global_position
			)
			if distance_squared < closest_distance_squared:
				closest_distance_squared = distance_squared
				closest = candidate
	return closest


func _is_live_monster_for_bell(candidate: Node2D) -> bool:
	if (
		candidate == null
		or not is_instance_valid(candidate)
		or candidate.is_queued_for_deletion()
		or npc_state_machine == null
		or not npc_state_machine.is_monster_target(candidate)
	):
		return false
	var scene_root := get_tree().current_scene if get_tree() != null else null
	if scene_root != null and candidate != scene_root and not scene_root.is_ancestor_of(candidate):
		return false
	if candidate.has_method("get_current_health"):
		return float(candidate.call("get_current_health")) > 0.0
	return true


func _apply_explicit_event_deltas(
	local_stat_delta: Dictionary,
	directed_opinion_delta: Dictionary,
	actor: Node2D,
	event_name: StringName,
	evaluate_reactions: bool
) -> void:
	var safe_directed_delta := (
		directed_opinion_delta if actor != null else {}
	)
	var reason := "event_bus:%s" % String(event_name)
	var context := {"source": "event_bus", "event_name": String(event_name)}
	if (
		_state_machine_active()
		and npc_state_machine.has_method("apply_explicit_directed_social_event")
	):
		npc_state_machine.call(
			"apply_explicit_directed_social_event",
			local_stat_delta,
			safe_directed_delta,
			actor,
			false,
			reason,
			context,
			evaluate_reactions
		)
		return

	if not local_stat_delta.is_empty():
		apply_social_event(local_stat_delta, actor, false, reason, context)
	if safe_directed_delta.is_empty():
		return
	var routed := SocialWriteRouter.route_explicit_directed_delta(
		self,
		actor,
		{},
		safe_directed_delta,
		_get_relationship_system(),
		reason,
		context
	)
	if evaluate_reactions and bool(routed.get("directed_applied", false)):
		var changes: Dictionary = routed.get("directed_changes", {})
		_react_to_event(actor, float(changes.get("favor", 0.0)))


func _setup_reprimands() -> void:
	_reprimand_coordinator = ReprimandCoordinator.new()
	_reprimand_coordinator.bind(self, npc_state_machine, player_talk_dialogue_profile)


func _try_begin_pending_reprimand() -> void:
	if _reprimand_coordinator != null:
		_reprimand_coordinator.try_begin_pending_reprimand()


func get_reprimand_context() -> Dictionary:
	return (
		_reprimand_coordinator.get_active_context()
		if _reprimand_coordinator != null
		else {}
	)


func _is_monster_damage_source(source: Node) -> bool:
	return CombatSocialPolicy.is_monster(source, monster_damage_groups)


func _get_event_reaction_rule(event_name: StringName) -> Dictionary:
	if event_bus_reactions.has(event_name) and event_bus_reactions[event_name] is Dictionary:
		return event_bus_reactions[event_name]

	var event_key := String(event_name)
	if event_bus_reactions.has(event_key) and event_bus_reactions[event_key] is Dictionary:
		return event_bus_reactions[event_key]

	return {}


func _get_payload_reaction_rule(payload: Dictionary) -> Dictionary:
	if not bool(payload.get("npc_event", false)):
		return {}

	var reaction_rule := {
		"scope": payload.get("scope", "global"),
		"radius": float(payload.get("radius", 0.0)),
		"stat_delta": _get_rule_dictionary(payload, "stat_delta"),
		"local_stat_delta": _get_rule_dictionary(payload, "local_stat_delta"),
		"directed_opinion_delta": _get_rule_dictionary(
			payload, "directed_opinion_delta"
		),
		"false_alarm_directed_opinion_delta": _get_rule_dictionary(
			payload, "false_alarm_directed_opinion_delta"
		),
		"state_request": payload.get("state_request", &""),
		"priority": int(payload.get("priority", 0)),
		"required_tags": payload.get("required_tags", []),
		"requires_actor_visibility": bool(payload.get("requires_actor_visibility", false)),
		"ignore_self_as_actor": bool(payload.get("ignore_self_as_actor", false)),
		"ignore_self_as_target": bool(payload.get("ignore_self_as_target", false)),
	}

	if (
		_get_rule_dictionary(reaction_rule, "stat_delta").is_empty()
		and _get_rule_dictionary(reaction_rule, "local_stat_delta").is_empty()
		and _get_rule_dictionary(reaction_rule, "directed_opinion_delta").is_empty()
		and _get_rule_dictionary(
			reaction_rule, "false_alarm_directed_opinion_delta"
		).is_empty()
		and _get_rule_state_name(reaction_rule) == &""
	):
		return {}

	return reaction_rule


func _event_reaction_matches(reaction_rule: Dictionary, payload: Dictionary) -> bool:
	if not _event_scope_allowed_by_rule(reaction_rule, payload):
		return false

	if not _event_scope_reaches_this_npc(reaction_rule, payload):
		return false

	if bool(reaction_rule.get("ignore_self_as_actor", false)):
		var actor_node := _get_payload_node(payload, "actor")
		if actor_node == self:
			return false

	if bool(reaction_rule.get("ignore_self_as_target", false)):
		var target_node := _get_payload_node(payload, "target")
		if target_node == self:
			return false

	return _event_has_required_tags(payload, reaction_rule.get("required_tags", []))


func _event_scope_allowed_by_rule(reaction_rule: Dictionary, payload: Dictionary) -> bool:
	var event_scope := _get_payload_scope(payload)

	if reaction_rule.has("scope"):
		return _scope_values_match(reaction_rule["scope"], event_scope)

	if reaction_rule.has("scopes"):
		var allowed_scopes = reaction_rule["scopes"]
		if not (allowed_scopes is Array):
			return false

		for allowed_scope in allowed_scopes:
			if _scope_values_match(allowed_scope, event_scope):
				return true

		return false

	return true


func _event_scope_reaches_this_npc(reaction_rule: Dictionary, payload: Dictionary) -> bool:
	match _get_payload_scope(payload):
		&"seen":
			return _can_see_event_payload(payload)
		&"local":
			return _is_inside_event_radius(reaction_rule, payload)
		&"scene":
			return _is_inside_event_scene(payload)
		&"global":
			return true

	return false


func _can_see_event_payload(payload: Dictionary) -> bool:
	var seen_target := _get_payload_node(payload, "seen_target") as Node2D
	if _can_see_event_node(seen_target):
		return true

	var target := _get_payload_node(payload, "target") as Node2D
	if _can_see_event_node(target):
		return true

	var source := _get_payload_node(payload, "source") as Node2D
	if _can_see_event_node(source):
		return true

	var actor := _get_payload_node(payload, "actor") as Node2D
	return _can_see_event_node(actor)


func _can_see_event_node(event_node: Node2D) -> bool:
	if event_node == null or event_node == self:
		return false

	return can_see(event_node)


func _is_inside_event_radius(reaction_rule: Dictionary, payload: Dictionary) -> bool:
	# The emitter owns how far this occurrence travels. A receiver-authored radius
	# remains a compatibility cap, rather than replacing the emitted sound radius.
	var radius := float(payload.get("radius", 0.0))
	if reaction_rule.has("radius"):
		var receiver_radius := float(reaction_rule.get("radius", 0.0))
		if radius <= 0.0:
			radius = receiver_radius
		elif receiver_radius > 0.0:
			radius = minf(radius, receiver_radius)
	if radius <= 0.0:
		return false

	if not bool(payload.get("has_position", false)):
		return false

	var position_value = payload.get("position", null)
	if not (position_value is Vector2):
		return false

	var event_position: Vector2 = position_value
	return global_position.distance_to(event_position) <= radius


func _is_inside_event_scene(payload: Dictionary) -> bool:
	var scene_root := _get_payload_node(payload, "scene_root")
	if scene_root == null:
		return false

	return scene_root == get_tree().current_scene or scene_root.is_ancestor_of(self)


func _get_payload_scope(payload: Dictionary) -> StringName:
	return StringName(String(payload.get("scope", "global")))


func _scope_values_match(first_scope, second_scope) -> bool:
	return String(first_scope) == String(second_scope)


func _event_has_required_tags(payload: Dictionary, required_tags) -> bool:
	if not (required_tags is Array) or required_tags.is_empty():
		return true

	var event_tags = payload.get("tags", [])
	if not (event_tags is Array):
		return false

	for required_tag in required_tags:
		if event_tags.has(required_tag):
			continue

		var required_text := String(required_tag)
		if event_tags.has(required_text) or event_tags.has(StringName(required_text)):
			continue

		return false

	return true


func _get_event_actor(payload: Dictionary) -> Node2D:
	var actor := _get_payload_node(payload, "actor") as Node2D
	if actor != null:
		return actor

	return _get_payload_node(payload, "source") as Node2D


func _get_payload_node(payload: Dictionary, key: String) -> Node:
	var node := payload.get(key, null) as Node
	if node != null and is_instance_valid(node):
		return node

	return null


func _get_rule_dictionary(reaction_rule: Dictionary, key: String) -> Dictionary:
	var value = reaction_rule.get(key, {})
	if value is Dictionary:
		return value

	return {}


func _get_rule_state_name(reaction_rule: Dictionary) -> StringName:
	var value = reaction_rule.get("state_request", &"")
	var state_name := String(value)
	if state_name.is_empty():
		return &""

	return StringName(state_name)


func _state_machine_active() -> bool:
	return use_state_machine_when_available and npc_state_machine != null and npc_state_machine.active


func _on_npc_state_machine_values_changed(
	changed_values: Dictionary,
	_actor: Node2D
) -> void:
	if syncing_state_machine_values:
		return

	var synchronized_keys: Dictionary = {}
	if not _synchronize_social_stat_changes_in_place(changed_values, synchronized_keys):
		return

	_update_synchronized_social_stat_presentation(synchronized_keys)


func _on_npc_state_machine_values_replaced(
	values_snapshot: Dictionary,
	_actor: Node2D
) -> void:
	if syncing_state_machine_values:
		return

	var synchronized_keys: Dictionary = {}
	if not _synchronize_social_stats_in_place(values_snapshot, synchronized_keys):
		return

	_update_synchronized_social_stat_presentation(synchronized_keys)


func _update_synchronized_social_stat_presentation(synchronized_keys: Dictionary) -> void:
	if synchronized_keys.has("hp"):
		update_hp_bar()
	if synchronized_keys.has("knockout"):
		knockout_recovery_elapsed = 0.0
		knockout_recovery_pending_delta = 0.0
		if social_stats.has("knockout"):
			knockout_bar_active = knockout_bar_active or get_knockout() > 0.0
		_update_knockout_state()
		update_knockout_bar()
	if synchronized_keys.has("favor"):
		_update_favor_bar()
		_update_visual_mood()

	social_stats_changed.emit(social_stats.duplicate())


func _synchronize_social_stat_changes_in_place(
	changed_values: Dictionary,
	synchronized_keys: Dictionary
) -> bool:
	var stats_changed := false

	for stat_key in changed_values.keys():
		var value = changed_values[stat_key]
		if not social_stats.has(stat_key) or social_stats[stat_key] != value:
			social_stats[stat_key] = value
			synchronized_keys[stat_key] = true
			stats_changed = true

	return stats_changed


func _synchronize_social_stats_in_place(
	values_snapshot: Dictionary,
	synchronized_keys: Dictionary
) -> bool:
	var stats_changed := false

	if social_stats == values_snapshot:
		return false

	for stat_key in social_stats.keys():
		if not values_snapshot.has(stat_key):
			social_stats.erase(stat_key)
			synchronized_keys[stat_key] = true
			stats_changed = true

	for stat_key in values_snapshot.keys():
		var value = values_snapshot[stat_key]
		if not social_stats.has(stat_key) or social_stats[stat_key] != value:
			social_stats[stat_key] = value
			synchronized_keys[stat_key] = true
			stats_changed = true

	return stats_changed
