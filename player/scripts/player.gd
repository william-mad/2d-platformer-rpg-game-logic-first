class_name Player extends CharacterBody2D

# Emitted when hp hits 0. GameOverScreen (autoload) listens and shows the game-over flow.
signal player_defeated
signal hunger_changed(current_hunger: float, changed_by: float)
signal smoke_bomb_deployed(cloud: SmokeCloudHiddenSpot)

const MOVEMENT_ANIMATIONS: Array[StringName] = [
	&"walk",
	&"run",
	&"jump",
	&"fall",
	&"slide",
	&"ledge_grab",
	&"ledge_hold",
	&"wall_slide",
]
const GAMEPLAY_CONTROL_UI_ONLY: StringName = &"ui_only"
const DamageFlash := preload("res://scripts/visual/character_damage_flash.gd")
const PaletteControllerScript := preload("res://scripts/visual/character_palette_controller.gd")
const SMOKE_CLOUD_SCENE: PackedScene = preload("res://scenes/things/smoke_cloud_hidden_spot.tscn")
const SMOKE_BOMB_ITEM_ID: StringName = &"smoke_bomb"
const CLAIM_SUPPRESSED_ACTIONS: Array[StringName] = [
	&"attack",
	&"jump",
	&"crouch",
	&"charm",
	&"attach_rope",
	&"attach_rope_npc",
]
const NON_CLIMB_SURFACE_GROUPS: Array[StringName] = [
	&"monster",
	&"monsters",
	&"enemy",
	&"enemies",
	&"npc",
	&"player",
	&"player_clone",
	&"attack_target",
	&"training_dummy",
]

#region //onready variables:
@onready var sprite_2d: Sprite2D = $Sprite2D
@onready var movement_sprite: Sprite2D = $MovementSprite
@onready var idle_sprite: Sprite2D = $IdleSprite
@onready var combat_sprite: Sprite2D = $CombatSprite
@onready var sword_sprite: Sprite2D = $SwordSprite
@onready var cast_sprite: Sprite2D = $CastSprite
@onready var special1_sprite: Sprite2D = $Special1Sprite
@onready var special1_effect_sprite: Sprite2D = $Special1EffectSprite
@onready var stance_sprite: Sprite2D = $StanceSprite
@onready var sit_sprite: Sprite2D = get_node_or_null("SitSprite") as Sprite2D
@onready var player_fall_sprite: Sprite2D = get_node_or_null("PlayerFallSprite") as Sprite2D
@onready var swing_pivot: Node2D = get_node_or_null("SwingPivot") as Node2D
@onready var swing_sprite: Sprite2D = get_node_or_null("SwingPivot/SwingSprite") as Sprite2D
@onready var sit_state: PlayerState = get_node_or_null("%Sit") as PlayerState

# PC integration: import the authored animation poses at the existing player
# scale; movement, collisions and rope physics retain their desktop contracts.
# Manually driven animations contain discrete sprite poses. Cache their keys so
# a held pose does not repeatedly evaluate AnimationPlayer's property tracks.
var _sampled_animation: Animation
var _pose_key_times := PackedFloat64Array()
var _pose_key_index: int = -1
var _pose_sprite: Sprite2D
@onready var colider_stand: CollisionShape2D = $colider_stand
@onready var colider_crouch: CollisionShape2D = $colider_crouch
@onready var colider_downed: CollisionShape2D = get_node_or_null("colider_downed") as CollisionShape2D
@onready var ongrounddetection: ShapeCast2D = $ongrounddetection
@onready var small_platform_detection: RayCast2D = $"small platform detection"
@onready var ledgegrabcolider: CollisionShape2D = %ledgegrabcolider
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var attack_hitbox: PlayerAttackHitbox = %AttackHitbox
@onready var ledgedetec: RayCast2D = %ledgedetec
@onready var player_inventory: PlayerInventoryComponent = get_node_or_null("PlayerInventory") as PlayerInventoryComponent
@onready var player_equipment: PlayerEquipmentComponent = get_node_or_null("PlayerEquipment") as PlayerEquipmentComponent
@onready var interaction_router: InteractionRouter = get_node_or_null("InteractionRouter") as InteractionRouter
@onready var progression_system: GameProgressionSystem = get_node_or_null("/root/ProgressionSystem") as GameProgressionSystem
@onready var palette_controller: CharacterPaletteController = get_node_or_null("CharacterPaletteController") as CharacterPaletteController

#endregion


#region //rope mechanics:
@onready var rope: Rope = $rope
@onready var rope_detector: Area2D = %RopeDetector
@onready var rope_origin: Marker2D = %RopeOrigin
@export_range(0.01, 1000.0, 0.01) var rope_weight: float = 1.0
#endregion

#region //export variables
@export var move_speed : float = 520
@export var level_one_run_speed: float = 260.0
@export_range(1, 999, 1) var run_speed_max_level: int = 10
@export var knockback_force: Vector2 = Vector2(220, -160)
@export var knockback_time: float = 0.15
@export_group("Run Animation Playback")
@export_range(0.01, 4.0, 0.01) var run_animation_start_speed_scale: float = 0.65
@export_range(0.01, 4.0, 0.01) var run_animation_min_speed_scale: float = 0.55
@export_range(0.01, 4.0, 0.01) var run_animation_max_speed_scale: float = 1.65
@export_range(0.01, 10.0, 0.01, "suffix:scale/s") var run_animation_acceleration: float = 1.8
@export_range(0.01, 10.0, 0.01, "suffix:scale/s") var run_animation_deceleration: float = 3.5
@export_group("Swing Visual")
@export var swing_sprite_texture: Texture2D:
	set(value):
		swing_sprite_texture = value
		if is_inside_tree():
			_apply_swing_sprite_texture()
@export_range(1.0, 60.0, 0.5) var swing_rotation_smooth_speed: float = 18.0
@export_range(0.0, 45.0, 0.5, "suffix:deg") var swing_angle_step_degrees: float = 0.0
@export_range(0.0, 300.0, 5.0, "suffix:px/s") var swing_facing_speed_deadzone: float = 45.0
@export_range(1.0, 40.0, 0.5) var swing_release_righting_speed: float = 14.0
@export_range(0.02, 1.0, 0.01, "suffix:s") var swing_release_max_duration: float = 0.25
@export_group("Damage Feedback")
@export var damage_flash_enabled: bool = true
@export var damage_flash_peak_color: Color = Color(1.0, 0.86, 0.72, 1.0)
@export var damage_flash_fade_color: Color = Color(1.0, 0.12, 0.06, 1.0)
@export_range(0.01, 0.5, 0.01, "suffix:s") var damage_flash_peak_seconds: float = 0.04
@export_range(0.01, 1.0, 0.01, "suffix:s") var damage_flash_fade_seconds: float = 0.16
@export_group("Damage Protection")
@export_range(0.0, 2.0, 0.05, "suffix:s") var post_hit_invulnerability_seconds: float = 0.5
@export_range(0.02, 0.25, 0.01, "suffix:s") var damage_blink_interval_seconds: float = 0.08
@export_range(0.0, 1.0, 0.05) var damage_blink_alpha: float = 0.2
@export_group("Knockout")
@export var max_knockout: float = 100.0
@export var knockout_decay_per_second: float = 55.0
@export var downed_decay_per_second: float = 32.0
@export var charged_mana_damage_causes_knockout: bool = true
@export_range(0.0, 1.0, 0.01) var charged_mana_knockout_threshold_ratio: float = 0.3334
@export_group("Defeat")
@export_range(0.0, 5.0, 0.05, "suffix:s") var defeat_game_over_delay_seconds: float = 1.15
@export_range(0.05, 5.0, 0.05, "suffix:s") var defeat_screen_fade_seconds: float = 0.9
@export_range(0, 200, 1) var defeat_screen_fade_layer: int = 110
@export var defeat_screen_fade_color: Color = Color(0.0, 0.0, 0.0, 1.0)
@export_range(0, 256, 1) var defeat_particle_amount: int = 42
@export var defeat_particle_color: Color = Color(0.9, 0.04, 0.02, 0.9)
#endregion

#region //playerstats:
@export var max_hp : float = 20
@export_range(1.0, 100.0, 0.1, "suffix:hp/day") var passive_healing_per_game_day: float = 10.0
var hp : float = 20
var mana_charge_rate : float = 100
var max_mana : float = 300
var mana_amount: float = 0.0
@export var mana_2_starts_full: bool = true
@export var mana_2_charge_rate: float = 50.0
var mana_2_amount: float = 0.0
@export_group("Scene Locomotion")
@export var use_walk_locomotion: bool = false
@export_group("Camera Smoothing")
@export var camera_smoothing_enabled: bool = true
@export_range(0.5, 30.0, 0.25) var camera_smoothing_speed: float = 6.5
@export_range(0.5, 20.0, 0.25) var camera_settle_smoothing_speed: float = 3.5
@export_group("Needs")
@export var player_needs_enabled: bool = true
@export_range(0.0, 100.0, 0.1) var hunger: float = 20.0
@export_range(0.0, 100.0, 0.1) var sleep_need: float = 10.0
@export_range(0.0, 100.0, 0.1, "suffix:/h") var hunger_growth_per_game_hour: float = 7.0
@export_range(0.0, 100.0, 0.1, "suffix:/h") var sleep_need_growth_per_game_hour: float = 5.1
@export_group("Smoke Bomb")
@export_range(0.0, 60.0, 0.5, "suffix:s") var smoke_bomb_cooldown_seconds: float = 9.0
@export_range(0.0, 300.0, 5.0) var smoke_bomb_mana_cost: float = 0.0
@export_range(0.5, 20.0, 0.5, "suffix:s") var smoke_bomb_duration_seconds: float = 5.0
@export_range(36.0, 160.0, 4.0) var smoke_bomb_cloud_radius: float = 84.0
@export_range(0.2, 5.0, 0.1, "suffix:s") var smoke_bomb_fade_out_seconds: float = 1.0
@export var smoke_bomb_allow_airborne_hide: bool = false
var _smoke_bomb_cooldown_remaining: float = 0.0
var dash: bool = false
var double_jump: bool = false
var ground_slam: bool = false
var transformation: bool = false
# Set to true once hp reaches 0 so the player stops acting and take_damage becomes a no-op.
var dead: bool = false
var knockout_amount: float = 0.0
var knockout_active: bool = false
var is_downed: bool = false
var active_spot_action: StringName = &""
var active_spot: Node
var _table_eat_seat: Node2D = null
var _table_eat_active: bool = false
var movement_lock_source: Node
var movement_lock_action: StringName = &""
#endregion

#region //save system:
@export var save_id: String = "player"
# Add variable names here in the Inspector when a new simple player value should save automatically.
@export var extra_saved_value_names: Array[StringName] = []
#endregion





#state machine variables
var states : Array[ PlayerState ]
var current_state : PlayerState : 
	get : return states.front()
var previous_state : PlayerState:
	get : return states [ 1 ]

#standard variables
var direction : Vector2 = Vector2.ZERO
var gravity : float = 1500.0
var gravity_multiplier : float = 1.0
var knockback_timer: float = 0.0
var damage_invulnerability_timer: float = 0.0
var _damage_blink_elapsed: float = 0.0
var _damage_blink_active: bool = false
var _damage_blink_visible: bool = true
var _damage_blink_original_alpha: float = 1.0
var _trampoline_bounce_pending_state_frame: bool = false
var gameplay_control_claim_token: int = 0
var gameplay_control_claim_owner: WeakRef
var gameplay_control_claim_reason: StringName = &""
var gameplay_control_mode: StringName = &""
var _gameplay_input_resume_frame: int = 0
var _claim_suppressed_actions: Dictionary = {}
var _mana_charge_input_active: bool = false
var _last_mana_charge_audio_tier: int = 0
var _mana_charge_start_audio_played: bool = false
var _damage_flash := DamageFlash.new()
var _defer_collider_changes: bool = false
var _camera_smooth_initialized: bool = false
var _camera_smooth_world_pos: Vector2 = Vector2.ZERO
var _camera_applied_lag_offset: Vector2 = Vector2.ZERO
var _active_camera_smoothing_speed: float = 6.5
var _debug_label_hidden_by_clean_mode: bool = false
var _base_rope_max_throw_speed: float = -1.0
var _base_rope_max_tension: float = -1.0
var _wall_jump_dir: float = 0.0
var _wall_jump_target_speed: float = 0.0
var _wall_jump_forward_accel: float = 0.0
var _wall_jump_lock_timer: float = 0.0
var _wall_jump_blend_timer: float = 0.0
var _wall_jump_blend_duration: float = 0.0
var _swing_visual_active: bool = false
var _swing_righting_active: bool = false
var _swing_righting_elapsed: float = 0.0
var _swing_tracked_angle: float = 0.0
var _swing_angular_velocity: float = 0.0
var _swing_facing_left: bool = false
var _swing_sprite_base_offset: Vector2 = Vector2(-5.0, 26.0)
var player_hud

func _ready() -> void:
	add_to_group(&"saveable")
	_register_relationship_identity()
	_configure_swing_visual()
	SpriteNormalMapBinder.apply_to_subtree(self)
	_ensure_palette_controller()
	player_hud = get_node_or_null("/root/PlayerHud")
	var animation_callback := Callable(self, "_on_player_animation_started")
	if not animation_player.animation_started.is_connected(animation_callback):
		animation_player.animation_started.connect(animation_callback)
	animation_player.animation_finished.connect(_on_player_animation_finished)
	_sync_player_animation_visual(animation_player.current_animation)
	# PC integration: keep the original rope detector, charge/tap activation and
	# payout path. New sprite animations do not select a mobile movement profile.
	rope.configure(self, rope_origin, rope_detector)
	if rope != null:
		_base_rope_max_throw_speed = rope.maximum_throw_speed
		_base_rope_max_tension = rope.maximum_tension
	_configure_player_camera(true)
	if player_hud != null:
		player_hud.visible = true
	hp = max_hp
	knockout_amount = 0.0
	knockout_active = false
	is_downed = false
	_connect_progression_signals()
	mana_amount = 0.0
	mana_2_amount = get_effective_max_mana() if (mana_2_starts_full and is_mana_awakened()) else 0.0
	sync_stats_to_hud()
	#initialize states
	initialize_states()
	_configure_nonblocking_npc_collisions()
	if player_equipment != null:
		player_equipment.bind_inventory(get_inventory())
		player_equipment.equipment_changed.connect(_on_equipment_moveset_changed)
	_apply_pending_runtime_state()
	_bind_gameplay_control_claim_notifications()
	if player_hud != null and player_hud.has_method("bind_player_inventory"):
		player_hud.call("bind_player_inventory", get_inventory(), self)
	_scene_forced_walk_locomotion = use_walk_locomotion
	_bind_story_run_unlock_signals()
	sync_story_run_unlock()
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_sync_debug_state_label()


func _configure_nonblocking_npc_collisions() -> void:
	# Keep NPC collision layers active for their sensors and combat hurtboxes;
	# only their solid bodies are exempt from colliding with this player body.
	if not is_inside_tree():
		return
	for candidate in get_tree().get_nodes_in_group(&"npc"):
		var npc_body := candidate as PhysicsBody2D
		if npc_body == null or npc_body == self:
			continue
		add_collision_exception_with(npc_body)
		npc_body.add_collision_exception_with(self)


func _register_relationship_identity() -> void:
	var relationships := get_node_or_null("/root/Relationships")
	if (
		relationships != null
		and relationships.has_method("register_actor_identity")
	):
		relationships.call("register_actor_identity", self)


func _exit_tree() -> void:
	_disconnect_progression_signals()
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)
	if not states.is_empty() and sit_state != null and current_state == sit_state:
		sit_state.exit()
	_stop_damage_flash()
	if player_hud != null and player_hud.has_method("unbind_player_inventory"):
		player_hud.call("unbind_player_inventory", get_inventory())


func get_save_id() -> String:
	return save_id


func get_save_data() -> Dictionary:
	# SaveSystem calls this when SaveSystem.save_game() runs.
	# Add stable keys here for important player data that needs special restore behavior.
	var data := {
		"global_position": global_position,
		"hp": hp,
		"max_hp": max_hp,
		"mana_amount": mana_amount,
		"mana_2_amount": mana_2_amount,
		"max_mana": max_mana,
		"hunger": hunger,
		"sleep_need": sleep_need,
		"dash": dash,
		"double_jump": double_jump,
		"ground_slam": ground_slam,
		"transformation": transformation,
		"facing_left": sprite_2d.flip_h,
		"extra_values": _collect_extra_save_values(),
	}
	data["inventory"] = get_inventory_save_data()
	data["equipment"] = player_equipment.get_save_data() if player_equipment != null else {}
	return data


func apply_save_data(data: Dictionary) -> void:
	# SaveSystem calls this after the saved scene finishes loading.
	# Keep this forgiving so older save files can still load after you add new values.
	if data.has("global_position") and data["global_position"] is Vector2:
		global_position = data["global_position"]
		reset_camera_smoothing()

	max_hp = float(data.get("max_hp", max_hp))
	var saved_hp := float(data.get("hp", hp))

	max_mana = float(data.get("max_mana", max_mana))
	var saved_mana_amount := float(data.get("mana_amount", mana_amount))
	var saved_mana_2_amount := float(data.get("mana_2_amount", mana_2_amount))
	hunger = clampf(float(data.get("hunger", hunger)), 0.0, 100.0)
	sleep_need = clampf(float(data.get("sleep_need", sleep_need)), 0.0, 100.0)

	dash = bool(data.get("dash", dash))
	double_jump = bool(data.get("double_jump", double_jump))
	ground_slam = bool(data.get("ground_slam", ground_slam))
	transformation = bool(data.get("transformation", transformation))

	if data.has("facing_left"):
		apply_facing_left(bool(data["facing_left"]))

	if data.has("inventory"):
		var inventory_data = data["inventory"]
		var inventory_result: InventoryResult
		if inventory_data is Dictionary:
			inventory_result = apply_inventory_save_data(inventory_data)
		else:
			inventory_result = InventoryResult.failed(
				InventoryResult.Code.INVALID_SAVE_DATA,
				"Player inventory save data must be a dictionary."
			)
		if not inventory_result.success:
			push_warning(
				"Player inventory restore failed (code %s): %s Existing live inventory was preserved."
				% [str(inventory_result.code), inventory_result.message]
			)
	else:
		# Inventory was optional in older player save blocks.
		reset_inventory()

	if player_equipment != null:
		var equipment_data = data.get("equipment", {})
		var equipment_result := player_equipment.apply_save_data(
			equipment_data if equipment_data is Dictionary else {}
		)
		if not bool(equipment_result.get("success", false)):
			push_warning("Player equipment restore failed: %s" % String(equipment_result.get("message", "Unknown error.")))

	hp = clampf(saved_hp, 0.0, get_effective_max_hp())
	if is_mana_awakened():
		mana_amount = clampf(saved_mana_amount, 0.0, get_mana_charge_max())
		mana_2_amount = clampf(saved_mana_2_amount, 0.0, get_effective_max_mana())
	else:
		mana_amount = 0.0
		mana_2_amount = 0.0

	var extra_values = data.get("extra_values", {})
	if extra_values is Dictionary:
		_apply_extra_save_values(extra_values)

	velocity = Vector2.ZERO
	clear_wall_jump_momentum()
	knockback_timer = 0.0
	_smoke_bomb_cooldown_remaining = 0.0
	knockout_amount = 0.0
	knockout_active = false
	is_downed = false
	# A freshly loaded player is alive and responsive even if the previous run ended in defeat.
	dead = false
	set_physics_process(true)
	set_process(true)
	set_process_unhandled_input(true)
	sync_stats_to_hud()


func get_inventory() -> InventoryModel:
	if player_inventory == null:
		push_error("Player is missing its required PlayerInventory component.")
		return null
	return player_inventory.get_inventory()


func get_inventory_save_data() -> Dictionary:
	if player_inventory == null:
		push_error("Player cannot serialize inventory: PlayerInventory component is missing.")
		return InventoryModel.get_empty_save_data()
	return player_inventory.get_save_data()


func apply_inventory_save_data(data: Dictionary) -> InventoryResult:
	if player_inventory == null:
		return InventoryResult.failed(
			InventoryResult.Code.INVALID_SAVE_DATA,
			"Player is missing its required PlayerInventory component."
		)
	return player_inventory.apply_save_data(data)


func reset_inventory() -> void:
	if player_inventory == null:
		push_error("Player cannot reset inventory: PlayerInventory component is missing.")
		return
	player_inventory.reset_inventory()


func get_equipped_item_id(slot_id: StringName) -> StringName:
	return player_equipment.get_equipped_item_id(slot_id) if player_equipment != null else &""


func get_equipment_stat_bonuses() -> Dictionary:
	if player_equipment == null:
		return {
			"max_hp_bonus": 0.0,
			"max_mana_bonus": 0.0,
			"defense": 0.0,
			"move_speed_bonus": 0.0,
			"mana_charge_bonus": 0.0,
			"knockout_resistance": 0.0,
		}
	return player_equipment.get_total_stat_bonuses()


func get_ability_passive_bonuses() -> Dictionary:
	var progression := _get_progression_system()
	if progression == null:
		return {
			"max_mana_bonus": 0.0,
			"mana_charge_rate_mult": 1.0,
			"mana_regen_mult": 1.0,
			"spell_cost_reduction": 0.0,
			"max_hp_bonus": 0.0,
			"defense_bonus": 0.0,
			"move_speed_bonus": 0.0,
			"hidden_move_speed_mult": 1.0,
			"rope_throw_speed_mult": 1.0,
			"rope_tension_bonus": 0.0,
			"trade_buy_discount": 0.0,
			"trade_sell_bonus": 0.0,
			"trade_favor_bonus": 0.0,
		}
	return progression.get_ability_passive_bonuses()


func get_mana_charge_max() -> float:
	return maxf(max_mana, 1.0)


func get_effective_max_hp() -> float:
	var equip_bonus := float(get_equipment_stat_bonuses().get("max_hp_bonus", 0.0))
	var ability_bonus := float(get_ability_passive_bonuses().get("max_hp_bonus", 0.0))
	return maxf(max_hp + equip_bonus + ability_bonus, 1.0)


func get_active_clone_mana_reserve_cost() -> float:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys != null and clone_sys.has_method("get_active_mana_reserve_cost"):
		return maxf(float(clone_sys.call("get_active_mana_reserve_cost")), 0.0)
	return 0.0


func get_active_clone_mana_reserve_slots() -> int:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys != null and clone_sys.has_method("get_active_mana_reserve_slots"):
		return maxi(int(clone_sys.call("get_active_mana_reserve_slots")), 0)
	return 0


func get_effective_max_mana() -> float:
	var equipment_bonus := float(get_equipment_stat_bonuses().get("max_mana_bonus", 0.0))
	var progression := _get_progression_system()
	var level_bonus := float(progression.get_max_mana_bonus()) if progression != null else 0.0
	var ability_bonus := float(get_ability_passive_bonuses().get("max_mana_bonus", 0.0))
	var clone_reserve := get_active_clone_mana_reserve_cost()
	return maxf(max_mana + equipment_bonus + level_bonus + ability_bonus - clone_reserve, 1.0)


func can_cast_mana_clone() -> bool:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys == null or not clone_sys.has_method("can_summon_clone"):
		return false
	var result: Dictionary = clone_sys.call("can_summon_clone", self)
	return bool(result.get("allowed", false))


func try_cast_or_dismiss_mana_clone(reposition_if_active: bool = false, options: Dictionary = {}) -> bool:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys == null or not clone_sys.has_method("toggle_or_cast_clone"):
		return false
	var succeeded := bool(clone_sys.call("toggle_or_cast_clone", self, reposition_if_active, options))
	if succeeded:
		trigger_spell_cast_fx(ProgressionIds.MAGIC_ELEMENT_ARCANE, 1, true)
	return succeeded


func can_swap_with_mana_clone() -> bool:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys == null or not clone_sys.has_method("can_swap_with_clone"):
		return false
	var result: Dictionary = clone_sys.call("can_swap_with_clone", self)
	return bool(result.get("allowed", false))


func try_swap_with_mana_clone(options: Dictionary = {}) -> Dictionary:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys == null or not clone_sys.has_method("try_swap_with_clone"):
		return {"swapped": false, "reason": &"missing_system", "message": ""}
	var result: Dictionary = clone_sys.call("try_swap_with_clone", self, options)
	return result


func get_effective_mana_charge_rate() -> float:
	var equipment_bonus := float(get_equipment_stat_bonuses().get("mana_charge_bonus", 0.0))
	var ability_mult := float(get_ability_passive_bonuses().get("mana_charge_rate_mult", 1.0))
	return maxf((mana_charge_rate + equipment_bonus) * ability_mult, 0.0)


func get_effective_mana_regen_rate() -> float:
	var ability_mult := float(get_ability_passive_bonuses().get("mana_regen_mult", 1.0))
	return maxf(mana_2_charge_rate * ability_mult, 0.0)


func get_spell_cost_multiplier() -> float:
	var reduction := clampf(float(get_ability_passive_bonuses().get("spell_cost_reduction", 0.0)), 0.0, 0.75)
	return maxf(1.0 - reduction, 0.25)


func is_mana_awakened() -> bool:
	var progression := _get_progression_system()
	if progression == null:
		return false
	return progression.is_mana_awakened()


func is_spell_tier_unlocked(tier: int) -> bool:
	var progression := _get_progression_system()
	if progression == null:
		return false
	return progression.is_spell_tier_unlocked(tier)


func get_max_unlocked_spell_tier() -> int:
	var progression := _get_progression_system()
	if progression == null:
		return 0
	return progression.get_max_unlocked_spell_tier()


func get_active_magic_loadout_index() -> int:
	var progression := _get_progression_system()
	if progression == null:
		return 0
	return progression.get_active_magic_loadout_index()


func get_active_magic_loadout() -> Dictionary:
	var progression := _get_progression_system()
	if progression == null:
		return {}
	return progression.get_active_magic_loadout()


func get_equipped_spell_for_tier(tier: int) -> AbilityDefinition:
	var progression := _get_progression_system()
	if progression == null:
		return null
	return progression.get_equipped_spell_for_tier(tier)


func get_active_loadout_max_spell_tier() -> int:
	var progression := _get_progression_system()
	if progression == null:
		return 0
	return progression.get_active_loadout_max_spell_tier()


func select_magic_loadout(slot_index: int, show_cue: bool = true) -> bool:
	if not is_mana_awakened():
		return false
	var progression := _get_progression_system()
	if progression == null:
		return false
	if slot_index < 0 or slot_index >= progression.get_magic_loadout_count():
		return false
	var changed := progression.set_active_magic_loadout(slot_index)
	var loadout := progression.get_active_magic_loadout()
	_clamp_active_mana_charge_to_loadout()
	if show_cue:
		_spawn_magic_loadout_switch_cue(loadout)
		if player_hud != null and player_hud.has_method("notify_magic_loadout_switched"):
			player_hud.call("notify_magic_loadout_switched", slot_index, loadout)
	return changed or true


func cycle_magic_loadout(step: int = 1, show_cue: bool = true) -> int:
	if not is_mana_awakened():
		return 0
	var progression := _get_progression_system()
	if progression == null:
		return 0
	var next_slot := progression.cycle_magic_loadout(step)
	var loadout := progression.get_active_magic_loadout()
	_clamp_active_mana_charge_to_loadout()
	if show_cue:
		_spawn_magic_loadout_switch_cue(loadout)
		if player_hud != null and player_hud.has_method("notify_magic_loadout_switched"):
			player_hud.call("notify_magic_loadout_switched", next_slot, loadout)
	return next_slot


func get_max_chargeable_mana() -> float:
	if not is_mana_awakened():
		return 0.0
	var base_max := get_mana_charge_max()
	var max_tier := get_active_loadout_max_spell_tier()
	if max_tier <= 0:
		# Awakened mana can be felt when holding Z, while staying capped below Tier 1 until a spell is equipped.
		return base_max * 0.28
	return base_max * clampf(float(max_tier) / 3.0, 0.0, 1.0)


func _get_progression_system() -> GameProgressionSystem:
	if progression_system == null or not is_instance_valid(progression_system):
		progression_system = get_node_or_null("/root/ProgressionSystem") as GameProgressionSystem
	return progression_system


func _connect_progression_signals() -> void:
	var progression := _get_progression_system()
	if progression == null:
		return
	if not progression.ability_unlocked.is_connected(_on_progression_ability_unlocked):
		progression.ability_unlocked.connect(_on_progression_ability_unlocked)
	if not progression.global_level_changed.is_connected(_on_progression_level_changed):
		progression.global_level_changed.connect(_on_progression_level_changed)
	if not progression.progression_restored.is_connected(_on_progression_restored):
		progression.progression_restored.connect(_on_progression_restored)
	if not progression.active_magic_loadout_changed.is_connected(_on_active_magic_loadout_changed):
		progression.active_magic_loadout_changed.connect(_on_active_magic_loadout_changed)
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys != null:
		var clone_cb := Callable(self, "_on_player_clone_state_changed")
		if clone_sys.has_signal(&"clone_summoned") and not clone_sys.is_connected(&"clone_summoned", clone_cb):
			clone_sys.connect(&"clone_summoned", clone_cb)
		if clone_sys.has_signal(&"clone_dismissed"):
			var dismiss_cb := Callable(self, "_on_player_clone_dismissed")
			if not clone_sys.is_connected(&"clone_dismissed", dismiss_cb):
				clone_sys.connect(&"clone_dismissed", dismiss_cb)


func _disconnect_progression_signals() -> void:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys != null:
		var clone_cb := Callable(self, "_on_player_clone_state_changed")
		if clone_sys.has_signal(&"clone_summoned") and clone_sys.is_connected(&"clone_summoned", clone_cb):
			clone_sys.disconnect(&"clone_summoned", clone_cb)
		if clone_sys.has_signal(&"clone_dismissed"):
			var dismiss_cb := Callable(self, "_on_player_clone_dismissed")
			if clone_sys.is_connected(&"clone_dismissed", dismiss_cb):
				clone_sys.disconnect(&"clone_dismissed", dismiss_cb)
	if progression_system == null or not is_instance_valid(progression_system):
		return
	if progression_system.ability_unlocked.is_connected(_on_progression_ability_unlocked):
		progression_system.ability_unlocked.disconnect(_on_progression_ability_unlocked)
	if progression_system.global_level_changed.is_connected(_on_progression_level_changed):
		progression_system.global_level_changed.disconnect(_on_progression_level_changed)
	if progression_system.progression_restored.is_connected(_on_progression_restored):
		progression_system.progression_restored.disconnect(_on_progression_restored)
	if progression_system.active_magic_loadout_changed.is_connected(_on_active_magic_loadout_changed):
		progression_system.active_magic_loadout_changed.disconnect(_on_active_magic_loadout_changed)


func _on_player_clone_state_changed(_snapshot: Dictionary) -> void:
	sync_stats_to_hud()


func _on_player_clone_dismissed(_reason: StringName, _snapshot: Dictionary) -> void:
	sync_stats_to_hud()


func _on_progression_ability_unlocked(ability_id: StringName, _definition: AbilityDefinition) -> void:
	if ability_id == ProgressionIds.ABILITY_BASIC_MAGIC:
		# Player starts with no mana; awakening opens the bar so reserve fills naturally from 0.
		if player_hud != null and player_hud.has_method("set_mana_locked"):
			player_hud.call("set_mana_locked", false, true)
		trigger_celebration_shimmer(Color(0.28, 0.92, 0.80, 1.0), 1.15)
	elif ability_id == ProgressionIds.ABILITY_MANA_UNLOCK_2 or ability_id == ProgressionIds.ABILITY_MANA_UNLOCK_3:
		trigger_celebration_shimmer(Color(0.36, 0.84, 1.0, 1.0), 0.95)
	elif ability_id == ProgressionIds.ABILITY_CLONE_SWAP:
		trigger_celebration_shimmer(Color(0.42, 0.94, 1.0, 1.0), 1.0)
	sync_stats_to_hud()


func _on_progression_level_changed(current_level: int, previous_level: int) -> void:
	sync_stats_to_hud()
	if current_level > previous_level:
		trigger_celebration_shimmer(Color(1.0, 0.84, 0.34, 1.0), 1.05)


func _on_progression_restored() -> void:
	if not is_mana_awakened():
		mana_amount = 0.0
		mana_2_amount = 0.0
	sync_stats_to_hud()


func _on_active_magic_loadout_changed(_slot_index: int, _loadout: Dictionary) -> void:
	_clamp_active_mana_charge_to_loadout()
	_sync_mana_charge_shader_fx()


func _clamp_active_mana_charge_to_loadout() -> void:
	var cap := minf(get_max_chargeable_mana(), mana_2_amount)
	if mana_amount > cap:
		mana_amount = cap
		if player_hud != null:
			player_hud.set_mana(mana_amount)
	_sync_mana_charge_shader_fx()


func get_equipment_defense() -> float:
	var equip_defense := maxf(float(get_equipment_stat_bonuses().get("defense", 0.0)), 0.0)
	var ability_defense := maxf(float(get_ability_passive_bonuses().get("defense_bonus", 0.0)), 0.0)
	return equip_defense + ability_defense


func get_equipment_knockout_resistance() -> float:
	return clampf(float(get_equipment_stat_bonuses().get("knockout_resistance", 0.0)), 0.0, 0.9)


func get_player_level() -> int:
	if progression_system == null:
		return 1
	return maxi(progression_system.get_global_level(), 1)


func is_player_ability_unlocked(ability_id: StringName) -> bool:
	if progression_system == null:
		return false
	return progression_system.is_ability_unlocked(ability_id)


func get_run_speed() -> float:
	var speed_bonus := maxf(float(get_equipment_stat_bonuses().get("move_speed_bonus", 0.0)), 0.0)
	speed_bonus += maxf(float(get_ability_passive_bonuses().get("move_speed_bonus", 0.0)), 0.0)
	var maximum_speed := maxf(move_speed, 0.0)
	var starting_speed := clampf(level_one_run_speed, 0.0, maximum_speed)
	var maximum_speed_level := maxi(run_speed_max_level, 1)
	if maximum_speed_level == 1:
		return maximum_speed + speed_bonus

	var speed_level := clampi(get_player_level(), 1, maximum_speed_level)
	var level_progress := float(speed_level - 1) / float(maximum_speed_level - 1)
	return lerpf(starting_speed, maximum_speed, level_progress) + speed_bonus






func get_level_damage_multiplier() -> float:
	if progression_system == null:
		return 1.0
	var multiplier := progression_system.get_damage_multiplier()
	return multiplier if is_finite(multiplier) and multiplier >= 0.0 else 1.0


func get_scaled_attack_damage(base_damage: float) -> float:
	return maxf(base_damage, 0.0) * get_level_damage_multiplier()


func get_attack_mastery_rate(definition: AttackDefinition) -> float:
	if definition == null or progression_system == null:
		return 1.0
	return progression_system.get_attack_rate(definition.discipline_id)


func get_attack_combo(fallback: ComboDefinition, slot: StringName = &"standing") -> ComboDefinition:
	if player_equipment != null:
		var profile := player_equipment.get_equipped_profile(&"weapon")
		if profile != null and profile.moveset != null:
			var equipped_combo := profile.moveset.get_combo(slot)
			if equipped_combo != null and equipped_combo.has_attack(0):
				return equipped_combo
	return fallback


func _on_equipment_moveset_changed(slot: StringName, _previous: StringName, _next: StringName) -> void:
	# Inventory can be opened during recovery. End only the old melee strike when
	# the weapon slot changes so switching/unequipping cannot leave a sword hitbox
	# or buffered combo behind. Non-weapon slots only refresh stat ceilings.
	if slot == PlayerEquipmentComponent.WEAPON_SLOT and not states.is_empty() and current_state is PlayerComboAttackState:
		var recovery: PlayerState = current_state.fall
		if is_on_floor():
			recovery = current_state.idle
		change_state(recovery)
	sync_stats_to_hud()


func get_attack_equipment_modifiers(attack_definition: AttackDefinition) -> Dictionary:
	var modifiers := {
		"damage_multiplier": get_level_damage_multiplier(),
		"knockout_multiplier": 1.0,
	}
	if attack_definition == null or player_equipment == null:
		return modifiers
	var equipment_modifiers := player_equipment.get_attack_modifiers(attack_definition.tags)
	modifiers["damage_multiplier"] = (
		float(modifiers["damage_multiplier"]) * float(equipment_modifiers.get("damage_multiplier", 1.0))
	)
	modifiers["knockout_multiplier"] = float(equipment_modifiers.get("knockout_multiplier", 1.0))
	return modifiers


func _apply_pending_runtime_state() -> void:
	var runtime := get_node_or_null("/root/PlayerRuntime")
	if runtime != null and runtime.has_method("apply_to_player"):
		runtime.call("apply_to_player", self)


func sync_stats_to_hud() -> void:
	var effective_max_hp := get_effective_max_hp()
	var effective_max_mana := get_effective_max_mana()
	var charge_max_mana := get_mana_charge_max()
	var awakened := is_mana_awakened()
	hp = clampf(hp, 0.0, effective_max_hp)
	if awakened:
		mana_amount = clampf(mana_amount, 0.0, charge_max_mana)
		mana_2_amount = clampf(mana_2_amount, 0.0, effective_max_mana)
	else:
		mana_amount = 0.0
		mana_2_amount = 0.0
	hunger = clampf(hunger, 0.0, 100.0)
	sleep_need = clampf(sleep_need, 0.0, 100.0)
	_sync_rope_ability_bonuses()

	if player_hud == null:
		return
	player_hud.setup_hp(effective_max_hp, hp)
	if player_hud.has_method("set_mana_locked"):
		player_hud.call("set_mana_locked", not awakened, false)
	player_hud.setup_mana(
		charge_max_mana,
		mana_amount,
		mana_2_amount,
		effective_max_mana,
		get_active_clone_mana_reserve_cost(),
		get_active_clone_mana_reserve_slots()
	)
	if player_hud.has_method("setup_knockout"):
		player_hud.call(
			"setup_knockout",
			max_knockout,
			knockout_amount,
			knockout_active,
			is_downed
		)
	if player_hud.has_method("setup_needs"):
		player_hud.call("setup_needs", 100.0, hunger, sleep_need)
	_sync_mana_charge_shader_fx()


func _collect_extra_save_values() -> Dictionary:
	var values := {}
	for value_name in extra_saved_value_names:
		# This keeps experimentation safe: a typo is skipped instead of breaking the save.
		if _has_player_property(value_name):
			values[String(value_name)] = get(value_name)

	return values


func _apply_extra_save_values(values: Dictionary) -> void:
	for value_name in extra_saved_value_names:
		var key := String(value_name)
		if values.has(key) and _has_player_property(value_name):
			set(value_name, values[key])


func _has_player_property(property_name: StringName) -> bool:
	for property in get_property_list():
		if String(property.get("name", "")) == String(property_name):
			return true

	return false
	
func _unhandled_input( event: InputEvent) -> void:
	if _consume_claim_suppressed_action(event):
		return
	if interaction_router != null and interaction_router.route_input(event):
		get_viewport().set_input_as_handled()
		return
	if is_gameplay_control_claimed() or _gameplay_input_release_is_pending():
		return
	if is_downed or is_movement_locked():
		return

	if _consume_rope_pay_out_input(event):
		return
	if _handle_rope_input(event):
		return
	if _handle_mana_clone_input(event):
		get_viewport().set_input_as_handled()
		return
	if _handle_smoke_bomb_input(event):
		get_viewport().set_input_as_handled()
		return
	if _handle_magic_loadout_input(event):
		get_viewport().set_input_as_handled()
		return
	change_state(current_state.handle_input( event ))

	
	pass


func _process(_delta: float) -> void:
	# Keep protection on the same gameplay clock as roll and hit reactions.
	damage_invulnerability_timer = maxf(damage_invulnerability_timer - _delta, 0.0)
	_smoke_bomb_cooldown_remaining = maxf(_smoke_bomb_cooldown_remaining - _delta, 0.0)
	_update_damage_blink(_delta)
	if is_gameplay_control_claimed() or _gameplay_input_release_is_pending():
		if _mana_charge_input_active:
			clear_mana_charge()
		direction = Vector2.ZERO
		velocity.x = 0.0
		update_knockout(_delta)
		update_mana_2_charge(_delta)
		update_player_needs(_delta)
		update_passive_healing(_delta)
		_update_smooth_camera(_delta)
		return

	_refresh_claim_suppressed_actions()
	if is_movement_locked():
		if _mana_charge_input_active:
			clear_mana_charge()
		direction = Vector2.ZERO
		velocity.x = 0.0
		update_knockout(_delta)
		update_mana_2_charge(_delta)
		update_player_needs(_delta)
		update_passive_healing(_delta)
		_update_smooth_camera(_delta)
		return

	update_direction()
	update_knockout(_delta)
	update_mana_2_charge(_delta)
	if not _claim_suppressed_actions.has(&"attack"):
		update_mana_charge(_delta)
	update_player_needs(_delta)
	update_passive_healing(_delta)
	change_state(current_state.process(_delta))
	_update_smooth_camera(_delta)
	
	
func _physics_process(_delta: float) -> void:
	if rope != null and (dead or is_downed):
		rope.cancel_pending_throw()
	if rope != null and rope.is_throw_charging():
		rope.set_throw_facing(_get_rope_facing_direction())
	velocity.y += gravity * _delta * gravity_multiplier
	var velocity_before_state_update := velocity

	if is_gameplay_control_claimed() or _gameplay_input_release_is_pending():
		rope.cancel_pending_throw()
		velocity.x = 0.0
		if knockback_timer > 0.0:
			knockback_timer = maxf(knockback_timer - _delta, 0.0)
		_move_and_slide_with_rope(_delta)
		_update_swing_visual(_delta)
		return

	if is_movement_locked():
		rope.cancel_pending_throw()
		velocity.x = 0.0
		if knockback_timer > 0.0:
			knockback_timer = maxf(knockback_timer - _delta, 0.0)
		_move_and_slide_with_rope(_delta)
		_update_swing_visual(_delta)
		return

	if knockback_timer > 0.0:
		rope.cancel_pending_throw()
		knockback_timer -= _delta
		_move_and_slide_with_rope(_delta)
		_update_swing_visual(_delta)
		return

	if rope.active:
		# Up always reels in. Down pays out only while the player holds one end.
		var reel_input := Input.is_action_pressed("up")
		if (
			reel_input
			and interaction_router != null
			and interaction_router.is_interaction_action_held(&"up")
		):
			reel_input = false
		rope.adjust_length(
			reel_input,
			Input.is_action_pressed("crouch"),
			_delta
		)
	current_state.physics_update_before_move(_delta)
	if (
		current_state is PlayerStateJump
		or current_state is PlayerStateFall
	):
		velocity = rope.apply_anchored_swing_control(
			self,
			velocity,
			velocity_before_state_update,
			direction.x,
			_delta
		)
	_move_and_slide_with_rope(_delta)
	var bounced_on_trampoline := _trampoline_bounce_pending_state_frame
	if bounced_on_trampoline:
		# Keep the airborne state selected by the trampoline instead of letting
		# this same contact frame immediately classify the player as grounded.
		_trampoline_bounce_pending_state_frame = false
	else:
		change_state(current_state.physics_update_after_move(_delta))
	_update_swing_visual(_delta)
	pass


func _move_and_slide_with_rope(delta: float) -> void:
	velocity = Rope.constrain_attached_velocity(self, velocity, delta)
	var incoming_velocity := velocity
	move_and_slide()
	if incoming_velocity.y > 0.0:
		_check_sporeling_trampoline_contact()
	elif incoming_velocity.y < 0.0:
		_notify_sporeling_head_contact()
	if _table_eat_active:
		_sync_table_eat_seat()
	_update_run_animation_playback(delta)


func _check_sporeling_trampoline_contact() -> void:
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		if collision.get_normal().y > -0.65:
			continue
		var collider := collision.get_collider() as Node
		if collider == null or not collider.has_method("bounce_player_from_cap"):
			continue
		if bool(collider.call("bounce_player_from_cap", self)):
			return


func _notify_sporeling_head_contact() -> void:
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		if collision.get_normal().y < 0.65:
			continue
		var collider := collision.get_collider() as Node
		if collider != null and collider.has_method("bump_away_from_player"):
			collider.call("bump_away_from_player", self)


func launch_from_trampoline(upward_speed: float) -> bool:
	if (
		dead
		or is_downed
		or is_movement_locked()
		or is_gameplay_control_claimed()
		or knockback_timer > 0.0
	):
		return false

	# An active rope limits the bounce through the normal rope solver; it should
	# not silently cancel the mushroom's launch before that solver can respond.
	clear_wall_jump_momentum()
	velocity.y = -absf(upward_speed)
	if not states.is_empty():
		change_state(current_state.fall)
	_trampoline_bounce_pending_state_frame = true
	return true


func get_rope_weight() -> float:
	return rope_weight


func is_rope_immovable() -> bool:
	return false


func set_collider_disabled(col: CollisionShape2D, disabled: bool) -> void:
	if col == null or col.disabled == disabled:
		return
	if _defer_collider_changes:
		col.set_deferred(&"disabled", disabled)
	else:
		col.disabled = disabled


func set_defer_collider_changes(enabled: bool) -> void:
	_defer_collider_changes = enabled


func get_player_camera() -> Camera2D:
	var direct := get_node_or_null("Camera2D") as Camera2D
	if direct != null:
		return direct
	for child in get_children():
		if child is Camera2D:
			return child as Camera2D
	return null


func _configure_player_camera(snap_to_current: bool = false) -> void:
	_active_camera_smoothing_speed = maxf(camera_smoothing_speed, 0.1)
	var camera := get_player_camera()
	if camera == null:
		return
	# Drive integer-pixel-snapped smoothing ourselves so viewport-stretched pixel art
	# glides smoothly without subpixel 1px jitter while centering on the player.
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	camera.position_smoothing_enabled = false
	if snap_to_current or not _camera_smooth_initialized:
		reset_camera_smoothing()


func set_camera_smoothing_speed(speed: float) -> void:
	_active_camera_smoothing_speed = maxf(speed, 0.1)


func restore_default_camera_smoothing() -> void:
	_active_camera_smoothing_speed = maxf(camera_smoothing_speed, 0.1)


func get_active_camera_smoothing_speed() -> float:
	return _active_camera_smoothing_speed


func reset_camera_smoothing() -> void:
	var camera := get_player_camera()
	if camera == null:
		_camera_smooth_world_pos = global_position
		_camera_smooth_initialized = true
		_camera_applied_lag_offset = Vector2.ZERO
		return
	var raw_center := camera.global_position if camera.is_inside_tree() else (global_position + camera.position)
	_camera_smooth_world_pos = _clamp_camera_center_to_limits(camera, raw_center)
	_camera_smooth_initialized = true
	camera.offset -= _camera_applied_lag_offset
	_camera_applied_lag_offset = Vector2.ZERO
	camera.reset_smoothing()
	camera.force_update_scroll()


func _clamp_camera_center_to_limits(camera: Camera2D, raw_center: Vector2) -> Vector2:
	var viewport := camera.get_viewport()
	if viewport == null:
		return raw_center
	var zoom_x := maxf(camera.zoom.x, 0.001)
	var zoom_y := maxf(camera.zoom.y, 0.001)
	var half_view := (viewport.get_visible_rect().size * 0.5) / Vector2(zoom_x, zoom_y)
	var clamped := raw_center
	# Match Godot Camera2D's exact limit clamp order (right->left, bottom->top)
	# so offset-based smoothing can never push the view outside scene limits.
	if clamped.x + half_view.x > float(camera.limit_right):
		clamped.x = float(camera.limit_right) - half_view.x
	if clamped.x - half_view.x < float(camera.limit_left):
		clamped.x = float(camera.limit_left) + half_view.x
	if clamped.y + half_view.y > float(camera.limit_bottom):
		clamped.y = float(camera.limit_bottom) - half_view.y
	if clamped.y - half_view.y < float(camera.limit_top):
		clamped.y = float(camera.limit_top) + half_view.y
	return clamped


func _update_smooth_camera(delta: float) -> void:
	var camera := get_player_camera()
	if camera == null:
		return
	var raw_center := camera.global_position if camera.is_inside_tree() else (global_position + camera.position)
	var target_center := _clamp_camera_center_to_limits(camera, raw_center)
	if not camera_smoothing_enabled:
		if _camera_applied_lag_offset != Vector2.ZERO:
			camera.offset -= _camera_applied_lag_offset
			_camera_applied_lag_offset = Vector2.ZERO
		if camera.is_inside_tree():
			camera.force_update_scroll()
		_camera_smooth_world_pos = target_center
		_camera_smooth_initialized = true
		return
	if not _camera_smooth_initialized:
		_camera_smooth_world_pos = target_center
		_camera_smooth_initialized = true

	var speed := maxf(_active_camera_smoothing_speed, 0.1)
	var alpha := 1.0 - exp(-speed * maxf(delta, 0.0))
	_camera_smooth_world_pos = _camera_smooth_world_pos.lerp(target_center, alpha)
	_camera_smooth_world_pos = _clamp_camera_center_to_limits(camera, _camera_smooth_world_pos)

	var zoom_x := maxf(camera.zoom.x, 0.001)
	var zoom_y := maxf(camera.zoom.y, 0.001)
	var settle_eps := 0.25 / maxf(zoom_x, zoom_y)
	if _camera_smooth_world_pos.distance_to(target_center) <= settle_eps:
		_camera_smooth_world_pos = target_center

	var snapped_center := Vector2(
		roundf(_camera_smooth_world_pos.x * zoom_x) / zoom_x,
		roundf(_camera_smooth_world_pos.y * zoom_y) / zoom_y
	)
	snapped_center = _clamp_camera_center_to_limits(camera, snapped_center)
	var next_lag := snapped_center - target_center
	var base_offset := camera.offset - _camera_applied_lag_offset
	var desired_offset := base_offset + next_lag
	_camera_applied_lag_offset = next_lag
	if camera.offset != desired_offset:
		camera.offset = desired_offset
	if camera.is_inside_tree():
		camera.force_update_scroll()


func initialize_states () -> void:
	states = []
	for c in $States.get_children():
		if c is PlayerState:
			states.append(c)
			c.player = self
			
		pass
	if states.size() == 0:
		return
		
	
	
	for state in states:
		state.init()
		
	change_state(current_state)
	current_state.enter()
	$Label.text = current_state.name
	_sync_debug_state_label()
	pass


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_sync_debug_state_label()


func _sync_debug_state_label() -> void:
	var state_label := get_node_or_null("Label") as CanvasItem
	if state_label == null:
		return
	if CleanModeSystem.is_clean_active(self):
		if state_label.visible:
			_debug_label_hidden_by_clean_mode = true
		state_label.visible = false
	elif _debug_label_hidden_by_clean_mode:
		_debug_label_hidden_by_clean_mode = false
		state_label.visible = true
	

func change_state( new_state : PlayerState ) -> void:
	if new_state == null:
		return

	elif new_state == current_state:
		return

	if current_state:
		current_state.exit()

	if not (new_state is PlayerStateJump or new_state is PlayerStateFall):
		clear_wall_jump_momentum()
		_cancel_swing_visual()

	states.push_front(new_state)
	current_state.enter()
	states.resize( 3 )
	$Label.text = current_state.name
	pass


func is_valid_climb_surface_collider(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider):
		return false
	if collider is CharacterBody2D:
		return false
	if collider is Node:
		var node := collider as Node
		var actor := CombatLayers.resolve_combat_actor(node)
		var candidates: Array[Node] = []
		var walker: Node = node
		while walker != null and is_instance_valid(walker):
			candidates.append(walker)
			walker = walker.get_parent()
		if actor != null and is_instance_valid(actor) and not candidates.has(actor):
			candidates.append(actor)
		for candidate: Node in candidates:
			if not is_instance_valid(candidate):
				continue
			if candidate is CharacterBody2D:
				return false
			for group_name: StringName in NON_CLIMB_SURFACE_GROUPS:
				if candidate.is_in_group(group_name):
					return false
	return true


func start_wall_jump_momentum(
	launch_dir: float,
	target_speed: float,
	forward_accel: float,
	control_lock_time: float,
	air_control_blend_time: float
) -> void:
	var dir := signf(launch_dir)
	if is_zero_approx(dir):
		clear_wall_jump_momentum()
		return
	_wall_jump_dir = dir
	_wall_jump_target_speed = maxf(target_speed, 0.0)
	_wall_jump_forward_accel = maxf(forward_accel, 0.0)
	_wall_jump_lock_timer = maxf(control_lock_time, 0.0)
	_wall_jump_blend_duration = maxf(air_control_blend_time, 0.0)
	_wall_jump_blend_timer = _wall_jump_blend_duration


func clear_wall_jump_momentum() -> void:
	_wall_jump_dir = 0.0
	_wall_jump_target_speed = 0.0
	_wall_jump_forward_accel = 0.0
	_wall_jump_lock_timer = 0.0
	_wall_jump_blend_timer = 0.0
	_wall_jump_blend_duration = 0.0


func is_wall_jump_control_locked() -> bool:
	return _wall_jump_lock_timer > 0.0 and not is_zero_approx(_wall_jump_dir)


func get_wall_jump_dir() -> float:
	return _wall_jump_dir


func apply_air_horizontal_velocity(delta: float, air_movement_speed: float) -> void:
	if rope != null and rope.active:
		clear_wall_jump_momentum()
		velocity.x = direction.x * air_movement_speed
		return
	if knockback_timer > 0.0:
		clear_wall_jump_momentum()
		return
	var step_delta := maxf(delta, 0.0)
	if _wall_jump_lock_timer > 0.0 and not is_zero_approx(_wall_jump_dir):
		var target_speed := maxf(_wall_jump_target_speed, air_movement_speed * 1.15)
		var desired_vx := _wall_jump_dir * target_speed
		velocity.x = move_toward(
			velocity.x,
			desired_vx,
			maxf(_wall_jump_forward_accel, 0.0) * step_delta
		)
		_wall_jump_lock_timer = maxf(_wall_jump_lock_timer - step_delta, 0.0)
		if _wall_jump_lock_timer <= 0.0 and _wall_jump_blend_timer <= 0.0:
			_wall_jump_dir = 0.0
		return
	if _wall_jump_blend_timer > 0.0 and not is_zero_approx(_wall_jump_dir):
		var target_vx := direction.x * air_movement_speed
		var blend_duration := maxf(_wall_jump_blend_duration, 0.001)
		var blend_accel := (maxf(_wall_jump_target_speed, air_movement_speed) + air_movement_speed) / blend_duration
		velocity.x = move_toward(velocity.x, target_vx, blend_accel * step_delta)
		_wall_jump_blend_timer = maxf(_wall_jump_blend_timer - step_delta, 0.0)
		if _wall_jump_blend_timer <= 0.0:
			_wall_jump_dir = 0.0
		return
	velocity.x = direction.x * air_movement_speed
		


func update_direction()->void:
	
	var previous_direction: Vector2 = direction
	
	
	var x_axis= Input.get_axis("left", "right")
	var y_axis= Input.get_axis("jump", "crouch")
	direction = Vector2(x_axis, y_axis)
	if (
		current_state is PlayerComboAttackState
		or current_state is PlayerSpecialAttack
		or current_state is PlayerStateLedgeGrab
		or is_wall_jump_control_locked()
	):
		return
	
	if previous_direction.x != direction.x or (direction.x != 0.0 and sprite_2d.flip_h != (direction.x < 0.0)):
		if direction.x < 0:
			apply_facing_left(true)
		elif direction.x > 0:
			apply_facing_left(false)
			
	pass
	

func apply_facing_left(is_facing_left: bool) -> void:
	var direction_x := -1.0 if is_facing_left else 1.0

	sprite_2d.flip_h = is_facing_left
	movement_sprite.flip_h = _resolved_movement_sprite_flip_h(is_facing_left)
	idle_sprite.flip_h = is_facing_left
	combat_sprite.flip_h = is_facing_left
	sword_sprite.flip_h = is_facing_left
	cast_sprite.flip_h = is_facing_left
	special1_sprite.flip_h = is_facing_left
	special1_effect_sprite.flip_h = is_facing_left
	stance_sprite.flip_h = is_facing_left
	if player_fall_sprite != null:
		player_fall_sprite.flip_h = is_facing_left
	if not _swing_visual_active:
		_swing_facing_left = is_facing_left
		_apply_swing_sprite_facing()
	ledgedetec.position.x = abs(ledgedetec.position.x) * direction_x
	ledgedetec.target_position.x = abs(ledgedetec.target_position.x) * direction_x
	ledgegrabcolider.scale.x = direction_x


func _resolved_movement_sprite_flip_h(
	facing_left: bool, animation_name: StringName = &""
) -> bool:
	var active_animation := animation_name
	if active_animation == &"" and animation_player != null:
		active_animation = animation_player.current_animation
	var active_state: PlayerState = null if states.is_empty() else current_state
	# Frame 23 braces back/hand against a left wall while facing right; mirror against right walls.
	if active_animation == &"wall_slide" or active_state is PlayerStateWallSlide:
		var wall_slide_state := active_state as PlayerStateWallSlide
		if wall_slide_state != null and not is_zero_approx(wall_slide_state.wall_side):
			return wall_slide_state.wall_side > 0.0
		return not facing_left
	return facing_left


func get_active_visual_sprite() -> Sprite2D:
	if swing_sprite != null and swing_sprite.visible:
		return swing_sprite
	if player_fall_sprite != null and player_fall_sprite.visible:
		return player_fall_sprite
	if sit_sprite != null and sit_sprite.visible:
		return sit_sprite
	if sword_sprite != null and sword_sprite.visible:
		return sword_sprite
	if special1_sprite != null and special1_sprite.visible:
		return special1_sprite
	if stance_sprite != null and stance_sprite.visible:
		return stance_sprite
	if cast_sprite != null and cast_sprite.visible:
		return cast_sprite
	if combat_sprite != null and combat_sprite.visible:
		return combat_sprite
	if idle_sprite != null and idle_sprite.visible:
		return idle_sprite
	if movement_sprite != null and movement_sprite.visible:
		return movement_sprite
	return sprite_2d


func _on_player_animation_started(animation_name: StringName) -> void:
	_sampled_animation = null
	_pose_key_index = -1
	_sync_player_animation_visual(animation_name)
	if animation_name == &"run":
		animation_player.speed_scale = clampf(
			run_animation_start_speed_scale,
			minf(run_animation_min_speed_scale, run_animation_max_speed_scale),
			maxf(run_animation_min_speed_scale, run_animation_max_speed_scale)
		)
	else:
		animation_player.speed_scale = 1.0
	animation_player.advance(0.0)


func _on_player_animation_finished(animation_name: StringName) -> void:
	if animation_name == &"crouch" and current_state is PlayerStateCrouch:
		animation_player.play(&"crouch_hold")
	elif animation_name == &"ledge_grab" and current_state is PlayerStateLedgeGrab:
		animation_player.play(&"ledge_hold")


func seek_animation_pose(time: float) -> void:
	var animation := animation_player.get_animation(animation_player.assigned_animation)
	if animation != _sampled_animation:
		_sampled_animation = animation
		_pose_key_index = -1
		_pose_key_times.clear()
		_pose_sprite = null
		# Only optimize single, discrete frame tracks. Future method/audio/multi-
		# track animations retain normal seek semantics instead of losing events.
		if (
			animation != null and animation.get_track_count() == 1
			and animation.loop_mode == Animation.LOOP_NONE
			and animation.track_get_type(0) == Animation.TYPE_VALUE
			and animation.track_is_enabled(0)
			and animation.track_get_path(0).get_concatenated_subnames() == "frame"
			and animation.value_track_get_update_mode(0) == Animation.UPDATE_DISCRETE
		):
			var animation_root := animation_player.get_node(animation_player.root_node)
			var sprite_path := NodePath(animation.track_get_path(0).get_concatenated_names())
			_pose_sprite = animation_root.get_node_or_null(sprite_path) as Sprite2D
			if _pose_sprite != null:
				for key in range(animation.track_get_key_count(0)):
					_pose_key_times.append(animation.track_get_key_time(0, key))
	if _pose_key_times.is_empty():
		animation_player.seek(time, true)
		return
	var key_index := _pose_key_times.size() - 1
	# Animation keys are stored as float32; exact contact times may arrive as
	# float64, so compare them with the same small tolerance as other timing code.
	while key_index > 0 and time < _pose_key_times[key_index] and not is_equal_approx(time, _pose_key_times[key_index]):
		key_index -= 1
	if key_index != _pose_key_index:
		# Assign the authored discrete value directly: backward seeks (jump cuts,
		# rope motion) must not sample a neighboring pose through track traversal.
		_pose_sprite.frame = int(animation.track_get_key_value(0, key_index))
		animation_player.seek(_pose_key_times[key_index], false)
		_pose_key_index = key_index


func _update_run_animation_playback(delta: float) -> void:
	if animation_player == null or animation_player.current_animation != &"run":
		return
	var target_scale := _get_run_animation_target_scale(absf(get_real_velocity().x))
	if is_equal_approx(animation_player.speed_scale, target_scale):
		return
	var adjustment_rate := (
		run_animation_acceleration
		if target_scale > animation_player.speed_scale
		else run_animation_deceleration
	)
	animation_player.speed_scale = move_toward(
		animation_player.speed_scale,
		target_scale,
		maxf(adjustment_rate, 0.01) * maxf(delta, 0.0)
	)


func _get_run_animation_target_scale(actual_horizontal_speed: float) -> float:
	var minimum_scale := minf(run_animation_min_speed_scale, run_animation_max_speed_scale)
	var maximum_scale := maxf(run_animation_min_speed_scale, run_animation_max_speed_scale)
	return clampf(
		maxf(actual_horizontal_speed, 0.0) / maxf(level_one_run_speed, 0.001),
		minimum_scale,
		maximum_scale
	)


func _get_current_visual_animation_name() -> StringName:
	if animation_player == null:
		return &""
	var anim_name := animation_player.current_animation
	if anim_name == &"":
		anim_name = animation_player.assigned_animation
	return anim_name


func _sync_player_animation_visual(animation_name: StringName) -> void:
	if animation_name == &"" and animation_player != null:
		animation_name = animation_player.assigned_animation
	if _table_eat_active:
		animation_name = &"sit"
	var visual_hidden := _player_visual_is_hidden()
	var uses_swing_sprite := (
		swing_sprite != null
		and is_swing_visual_active()
		and not _table_eat_active
		and not visual_hidden
	)
	var uses_movement_sprite := not uses_swing_sprite and MOVEMENT_ANIMATIONS.has(animation_name)
	var uses_idle_sprite := not uses_swing_sprite and animation_name == &"idle"
	var uses_combat_sprite := not uses_swing_sprite and animation_name in [&"attack_1", &"attack_2", &"attack_3", &"crouch_attack"]
	# A padded canvas gives the blade room without scaling or moving PC body art.
	var uses_sword_sprite := not uses_swing_sprite and animation_name in [&"sword_slash", &"sword_overhead", &"sword_thrust"]
	var uses_cast_sprite := not uses_swing_sprite and animation_name in [&"cast_rock", &"cast_wall", &"cast_quake"]
	var uses_special1_sprite := not uses_swing_sprite and animation_name == &"player_special1"
	var uses_stance_sprite := not uses_swing_sprite and animation_name in [&"crouch", &"crouch_hold"]
	var uses_sit_sprite := not uses_swing_sprite and animation_name == &"sit"
	var uses_player_fall_sprite := not uses_swing_sprite and animation_name == &"player_fall"
	if swing_sprite != null:
		swing_sprite.visible = uses_swing_sprite
	if player_fall_sprite != null:
		player_fall_sprite.visible = uses_player_fall_sprite and not visual_hidden
	if sit_sprite != null:
		sit_sprite.visible = uses_sit_sprite and not visual_hidden
	stance_sprite.visible = uses_stance_sprite and not visual_hidden
	special1_sprite.visible = uses_special1_sprite and not visual_hidden
	special1_effect_sprite.visible = uses_special1_sprite and not visual_hidden
	cast_sprite.visible = uses_cast_sprite and not visual_hidden
	movement_sprite.flip_h = _resolved_movement_sprite_flip_h(sprite_2d.flip_h, animation_name)
	movement_sprite.visible = uses_movement_sprite and not visual_hidden
	idle_sprite.visible = uses_idle_sprite and not visual_hidden
	combat_sprite.visible = uses_combat_sprite and not visual_hidden
	sword_sprite.visible = uses_sword_sprite and not visual_hidden
	sprite_2d.visible = (
		not uses_swing_sprite
		and not uses_movement_sprite and not uses_idle_sprite and not uses_combat_sprite
		and not uses_sword_sprite and not uses_cast_sprite and not uses_special1_sprite
		and not uses_stance_sprite and not uses_sit_sprite and not uses_player_fall_sprite
		and not visual_hidden
	)


func is_swing_visual_active() -> bool:
	return _swing_visual_active or _swing_righting_active


func is_swing_righting_active() -> bool:
	return _swing_righting_active


func get_swing_tracked_angle() -> float:
	return _swing_tracked_angle


func get_swing_facing_left() -> bool:
	return _swing_facing_left


func _configure_swing_visual() -> void:
	if swing_pivot != null and rope_origin != null:
		swing_pivot.position = rope_origin.position
		swing_pivot.rotation = 0.0
	if swing_sprite != null:
		_swing_sprite_base_offset = swing_sprite.offset
		swing_sprite.visible = false
		_apply_swing_sprite_texture()
		_apply_swing_sprite_facing()


func _apply_swing_sprite_texture() -> void:
	if swing_sprite == null or swing_sprite_texture == null:
		return
	var wrapped := SpriteNormalMapBinder.wrap_texture(swing_sprite_texture)
	swing_sprite.texture = wrapped if wrapped != null else swing_sprite_texture
	swing_sprite.region_enabled = false
	swing_sprite.hframes = 1
	swing_sprite.vframes = 1
	swing_sprite.frame = 0


func _apply_swing_sprite_facing() -> void:
	if swing_sprite == null:
		return
	swing_sprite.flip_h = _swing_facing_left
	swing_sprite.offset = Vector2(
		-_swing_sprite_base_offset.x if _swing_facing_left else _swing_sprite_base_offset.x,
		_swing_sprite_base_offset.y
	)


func _apply_swing_pivot_rotation() -> void:
	if swing_pivot == null:
		return
	if swing_angle_step_degrees > 0.0:
		var step_rad := deg_to_rad(swing_angle_step_degrees)
		swing_pivot.rotation = snappedf(_swing_tracked_angle, step_rad)
	else:
		swing_pivot.rotation = _swing_tracked_angle


func _cancel_swing_visual() -> void:
	var needs_visual_sync := (
		is_swing_visual_active()
		or (swing_sprite != null and swing_sprite.visible)
	)
	_swing_visual_active = false
	_swing_righting_active = false
	_swing_righting_elapsed = 0.0
	_swing_tracked_angle = 0.0
	_swing_angular_velocity = 0.0
	if swing_pivot != null:
		swing_pivot.rotation = 0.0
	if swing_sprite != null:
		swing_sprite.visible = false
	if needs_visual_sync and animation_player != null:
		_sync_player_animation_visual(_get_current_visual_animation_name())


func _update_swing_visual(delta: float) -> void:
	if swing_pivot == null or swing_sprite == null or rope_origin == null:
		return
	swing_pivot.position = rope_origin.position

	var in_air_state := (
		not states.is_empty()
		and (current_state is PlayerStateJump or current_state is PlayerStateFall)
	)
	var allowed := (
		in_air_state
		and not is_on_floor()
		and not dead
		and not is_downed
		and not _player_visual_is_hidden()
		and not _table_eat_active
	)
	if not allowed:
		if is_swing_visual_active() or not is_zero_approx(swing_pivot.rotation):
			_cancel_swing_visual()
		return

	var is_swinging_now := rope != null and rope.is_player_swinging(self)
	if is_swinging_now:
		var was_showing := is_swing_visual_active()
		var anchor_pos := rope.get_swing_anchor_global_position(self)
		var to_anchor := anchor_pos - rope_origin.global_position
		var anchor_dist := to_anchor.length()
		if not _swing_visual_active:
			if not _swing_righting_active:
				_swing_facing_left = sprite_2d.flip_h
				_swing_tracked_angle = wrapf(swing_pivot.rotation, -PI, PI)
			_swing_visual_active = true
			_swing_righting_active = false
			_swing_righting_elapsed = 0.0
			_swing_angular_velocity = 0.0

		if to_anchor.length_squared() > 1.0:
			var target_angle := wrapf(to_anchor.angle() + PI * 0.5, -PI, PI)
			var prev_angle := _swing_tracked_angle
			var blend := 1.0 - exp(-maxf(swing_rotation_smooth_speed, 0.01) * maxf(delta, 0.0))
			_swing_tracked_angle = wrapf(
				lerp_angle(_swing_tracked_angle, target_angle, blend),
				-PI,
				PI
			)
			if delta > 0.0001:
				_swing_angular_velocity = angle_difference(prev_angle, _swing_tracked_angle) / delta

		if not is_zero_approx(direction.x):
			_swing_facing_left = direction.x < 0.0
		elif anchor_dist > 1.0:
			var tangential_speed := to_anchor.cross(velocity) / anchor_dist
			var deadzone := maxf(swing_facing_speed_deadzone, 0.0)
			if tangential_speed > deadzone:
				_swing_facing_left = false
			elif tangential_speed < -deadzone:
				_swing_facing_left = true

		_apply_swing_pivot_rotation()
		_apply_swing_sprite_facing()
		if not was_showing or not swing_sprite.visible:
			_sync_player_animation_visual(_get_current_visual_animation_name())
		return

	if _swing_visual_active:
		_swing_visual_active = false
		apply_facing_left(_swing_facing_left)
		var release_angle := wrapf(_swing_tracked_angle, -PI, PI)
		if (
			absf(release_angle) > deg_to_rad(8.0)
			and swing_release_max_duration > 0.0
		):
			_swing_righting_active = true
			_swing_righting_elapsed = 0.0
		else:
			_cancel_swing_visual()
			return

	if _swing_righting_active:
		_swing_righting_elapsed += maxf(delta, 0.0)
		var wrapped := wrapf(_swing_tracked_angle, -PI, PI)
		if absf(wrapped) > PI * 0.78 and absf(_swing_angular_velocity) > 0.25:
			var spin_rate := maxf(
				absf(_swing_angular_velocity),
				maxf(swing_release_righting_speed, 1.0) * 0.85
			)
			_swing_tracked_angle = wrapf(
				_swing_tracked_angle + signf(_swing_angular_velocity) * spin_rate * maxf(delta, 0.0),
				-PI,
				PI
			)
		else:
			var right_blend := 1.0 - exp(-maxf(swing_release_righting_speed, 0.01) * maxf(delta, 0.0))
			_swing_tracked_angle = wrapf(
				lerp_angle(_swing_tracked_angle, 0.0, right_blend),
				-PI,
				PI
			)
		_apply_swing_pivot_rotation()
		_apply_swing_sprite_facing()
		if (
			absf(wrapf(_swing_tracked_angle, -PI, PI)) <= deg_to_rad(3.0)
			or _swing_righting_elapsed >= maxf(swing_release_max_duration, 0.01)
		):
			_cancel_swing_visual()
		elif not swing_sprite.visible:
			_sync_player_animation_visual(_get_current_visual_animation_name())


func _player_visual_is_hidden() -> bool:
	return not states.is_empty() and current_state is PlayerStateHidden


func is_hidden_from_monsters() -> bool:
	return _player_visual_is_hidden()


func can_be_targeted_by_monster() -> bool:
	return not is_hidden_from_monsters()


func _handle_rope_input(event: InputEvent) -> bool:
	var end_id: StringName = &""
	if (
		event.is_action_pressed("attach_rope")
		or event.is_action_released("attach_rope")
	):
		end_id = Rope.END_X
	elif (
		event.is_action_pressed("attach_rope_npc")
		or event.is_action_released("attach_rope_npc")
	):
		end_id = Rope.END_S
	else:
		return false

	if (
		not event.is_action_pressed(
			"attach_rope" if end_id == Rope.END_X else "attach_rope_npc"
		)
		and not event.is_action_released(
			"attach_rope" if end_id == Rope.END_X else "attach_rope_npc"
		)
	):
		return false
	if event is InputEventKey and (event as InputEventKey).echo:
		return true
	if (
		rope.has_pending_throw()
		and rope.get_pending_endpoint() != end_id
	):
		return true

	var action_name := (
		&"attach_rope" if end_id == Rope.END_X else &"attach_rope_npc"
	)
	if event.is_action_pressed(action_name):
		if rope.endpoint_is_attached(end_id):
			rope.undo_from_endpoint_input(end_id)
		elif rope.has_pending_throw():
			rope.cancel_pending_throw()
		else:
			if not is_player_ability_unlocked(ProgressionIds.ABILITY_ROPE_USE):
				return false
			var allow_toss := is_player_ability_unlocked(ProgressionIds.ABILITY_ROPE_TOSS)
			rope.begin_endpoint_gesture(
				end_id,
				_get_rope_facing_direction(),
				allow_toss
			)
		return true

	if not rope.has_pending_throw() and not is_player_ability_unlocked(ProgressionIds.ABILITY_ROPE_USE):
		return false
	rope.set_throw_facing(_get_rope_facing_direction())
	rope.release_endpoint_gesture(end_id)
	return true


func _handle_mana_clone_input(event: InputEvent) -> bool:
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	if dead or is_downed:
		return false
	if InputMap.has_action(&"swap_mana_clone") and event.is_action_pressed(&"swap_mana_clone"):
		var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
		if clone_sys == null:
			return false
		if clone_sys.has_method("has_clone_swap_upgrade") and not bool(clone_sys.call("has_clone_swap_upgrade")):
			return false
		var swap_result := try_swap_with_mana_clone()
		return bool(swap_result.get("swapped", false)) or StringName(swap_result.get("reason", &"")) in [
			&"different_scene",
			&"curfew_bedroom_lock",
			&"cooldown",
			&"unsafe_destination",
			&"no_active_clone",
		]
	if not InputMap.has_action(&"cast_mana_clone") or not event.is_action_pressed(&"cast_mana_clone"):
		return false
	var shift_held := event is InputEventKey and (event as InputEventKey).shift_pressed
	return try_cast_or_dismiss_mana_clone(shift_held)


func get_smoke_bomb_cooldown_remaining() -> float:
	return maxf(_smoke_bomb_cooldown_remaining, 0.0)


func is_smoke_bomb_on_cooldown() -> bool:
	return _smoke_bomb_cooldown_remaining > 0.001


func reset_smoke_bomb_cooldown() -> void:
	_smoke_bomb_cooldown_remaining = 0.0


func get_active_hidden_spot() -> Node2D:
	if states.is_empty() or not (current_state is PlayerStateHidden):
		return null
	var hidden_state := current_state as PlayerStateHidden
	return hidden_state.get_active_hidden_spot()


func is_hiding_in_smoke_cloud() -> bool:
	return get_active_hidden_spot() is SmokeCloudHiddenSpot


func enter_hidden_in_spot(spot: Node2D) -> bool:
	if spot == null or not is_instance_valid(spot) or states.is_empty():
		return false
	if dead or is_downed:
		return false
	var hidden_state := get_node_or_null("States/Hidden") as PlayerStateHidden
	if hidden_state == null:
		return false
	hidden_state.pending_hidden_spot = spot
	change_state(hidden_state)
	if current_state != hidden_state:
		hidden_state.pending_hidden_spot = null
		return false
	_notify_mother_care_hide_update()
	return true


func exit_hidden_state_from_spot(spot: Node2D = null) -> bool:
	if states.is_empty() or not (current_state is PlayerStateHidden):
		return false
	var hidden_state := current_state as PlayerStateHidden
	if spot != null and hidden_state.hidden_spot != spot:
		return false
	var exit_state: PlayerState = hidden_state.get_floor_exit_state() if _has_ground_support_below_feet() else hidden_state.fall
	if exit_state == null:
		exit_state = get_node_or_null("States/Idle") as PlayerState
	if exit_state == null:
		return false
	change_state(exit_state)
	_notify_mother_care_hide_update()
	return not (current_state is PlayerStateHidden)


func can_use_smoke_bomb(allow_consumable_item: bool = true, prefer_consumable_item: bool = false) -> Dictionary:
	if dead or is_downed:
		return {"allowed": false, "source": &"", "reason": &"player_incapacitated", "message": "Cannot use Smoke Bomb right now."}
	if _is_dialogue_active():
		return {"allowed": false, "source": &"", "reason": &"dialogue_active", "message": "Cannot use Smoke Bomb during dialogue."}
	if _is_scene_transition_in_progress():
		return {"allowed": false, "source": &"", "reason": &"scene_transition", "message": "Cannot use Smoke Bomb during scene transition."}
	if is_gameplay_control_claimed() or is_movement_locked() or active_spot_action != &"" or active_spot != null or _is_talk_interaction_menu_open():
		return {"allowed": false, "source": &"", "reason": &"player_busy", "message": "Cannot use Smoke Bomb right now."}
	if is_hiding_in_smoke_cloud():
		return {"allowed": false, "source": &"", "reason": &"already_in_smoke", "message": "Already concealed in smoke!"}

	var has_ability := is_player_ability_unlocked(ProgressionIds.ABILITY_SMOKE_BOMB)
	var inv := get_inventory()
	var has_item := allow_consumable_item and inv != null and inv.get_available_quantity(SMOKE_BOMB_ITEM_ID) > 0
	var source: StringName = &""
	if prefer_consumable_item and has_item:
		source = &"item"
	elif has_ability:
		source = &"ability"
	elif has_item:
		source = &"item"
	else:
		return {"allowed": false, "source": &"", "reason": &"not_unlocked", "message": "Unlock Smoke Bomb in Abilities or carry a Smoke Bomb."}

	if is_smoke_bomb_on_cooldown():
		return {
			"allowed": false,
			"source": source,
			"reason": &"cooldown",
			"message": "Smoke Bomb recharging (%.1fs)" % _smoke_bomb_cooldown_remaining,
		}

	if source == &"ability" and smoke_bomb_mana_cost > 0.0:
		if not is_mana_awakened():
			return {"allowed": false, "source": source, "reason": &"mana_sealed", "message": "Mana is sealed."}
		if mana_2_amount + 0.001 < smoke_bomb_mana_cost:
			return {
				"allowed": false,
				"source": source,
				"reason": &"insufficient_mana",
				"message": "Need %d mana for Smoke Bomb." % int(ceil(smoke_bomb_mana_cost)),
			}

	return {"allowed": true, "source": source, "reason": &"", "message": ""}


func try_use_smoke_bomb(options: Dictionary = {}) -> Dictionary:
	var allow_item := bool(options.get("allow_consumable_item", true))
	var prefer_item := bool(options.get("prefer_consumable_item", false))
	var show_feedback := bool(options.get("show_feedback", true))
	var check := can_use_smoke_bomb(allow_item, prefer_item)
	if not bool(check.get("allowed", false)):
		var reason := StringName(check.get("reason", &"blocked"))
		var message := String(check.get("message", ""))
		if show_feedback and not message.is_empty() and reason in [&"cooldown", &"insufficient_mana", &"mana_sealed", &"already_in_smoke"]:
			FloatingPlayerFeedback.show(
				self,
				message,
				Vector2(0.0, -138.0),
				Vector2(240.0, 28.0),
				Color(0.82, 0.84, 0.96, 1.0),
				0.95,
				0.25,
				22.0
			)
		return {"used": false, "cloud": null, "source": &"", "auto_hidden": false, "reason": reason, "message": message}

	var host: Node = get_parent()
	if host == null and is_inside_tree():
		host = get_tree().current_scene
	if host == null:
		return {"used": false, "cloud": null, "source": &"", "auto_hidden": false, "reason": &"no_host", "message": ""}

	var source := StringName(check.get("source", &"ability"))
	if source == &"item":
		var inv := get_inventory()
		if inv == null or not inv.remove(SMOKE_BOMB_ITEM_ID, 1).success:
			return {"used": false, "cloud": null, "source": &"", "auto_hidden": false, "reason": &"item_consume_failed", "message": ""}
	elif smoke_bomb_mana_cost > 0.0:
		spend_mana_2(smoke_bomb_mana_cost)

	clear_mana_charge()
	var cloud := SMOKE_CLOUD_SCENE.instantiate() as SmokeCloudHiddenSpot
	if cloud == null:
		return {"used": false, "cloud": null, "source": source, "auto_hidden": false, "reason": &"spawn_failed", "message": ""}

	var dur := float(options.get("duration_seconds", smoke_bomb_duration_seconds))
	var rad := float(options.get("cloud_radius", smoke_bomb_cloud_radius))
	var fade := float(options.get("fade_out_seconds", smoke_bomb_fade_out_seconds))
	var airborne := bool(options.get("allow_airborne_hide", smoke_bomb_allow_airborne_hide))
	cloud.configure(dur, rad, fade, airborne)
	cloud.global_position = global_position
	host.add_child(cloud)

	_smoke_bomb_cooldown_remaining = maxf(smoke_bomb_cooldown_seconds, 0.0)
	var auto_hidden := false
	if _has_ground_support_below_feet() or cloud.allows_airborne_hide():
		auto_hidden = enter_hidden_in_spot(cloud)

	if palette_controller != null and is_instance_valid(palette_controller):
		palette_controller.pulse_element_tint(Color(0.62, 0.66, 0.80, 1.0), 0.52, 0.05, 0.24)

	smoke_bomb_deployed.emit(cloud)
	return {
		"used": true,
		"cloud": cloud,
		"source": source,
		"auto_hidden": auto_hidden,
		"reason": &"",
		"message": "",
	}


func _handle_smoke_bomb_input(event: InputEvent) -> bool:
	if not InputMap.has_action(&"use_smoke_bomb") or not event.is_action_pressed(&"use_smoke_bomb"):
		return false
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	if dead or is_downed:
		return false
	var res := try_use_smoke_bomb()
	return bool(res.get("used", false)) or StringName(res.get("reason", &"")) in [
		&"cooldown",
		&"insufficient_mana",
		&"mana_sealed",
		&"already_in_smoke",
	]


func _has_ground_support_below_feet() -> bool:
	if is_on_floor():
		return true
	if ongrounddetection != null and is_instance_valid(ongrounddetection) and ongrounddetection.is_colliding():
		return true
	if not is_inside_tree():
		return false
	var world_2d := get_world_2d()
	if world_2d == null or world_2d.direct_space_state == null:
		return false
	var ray := PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0.0, -4.0),
		global_position + Vector2(0.0, 8.0),
		513
	)
	ray.exclude = [get_rid()]
	return not world_2d.direct_space_state.intersect_ray(ray).is_empty()


func _notify_mother_care_hide_update() -> void:
	var mother_care := get_node_or_null("/root/MotherCareSystem")
	if mother_care != null and mother_care.has_method("update_hide_tracking"):
		mother_care.call("update_hide_tracking", self)


func _handle_magic_loadout_input(event: InputEvent) -> bool:
	if dead or is_downed or not is_mana_awakened():
		return false
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	if _is_talk_interaction_menu_open():
		return false
	for idx in range(MAGIC_LOADOUT_ACTIONS.size()):
		var action_name := MAGIC_LOADOUT_ACTIONS[idx]
		if InputMap.has_action(action_name) and event.is_action_pressed(action_name):
			return select_magic_loadout(idx, true)
	if InputMap.has_action(&"cycle_magic_loadout") and event.is_action_pressed(&"cycle_magic_loadout"):
		var step := -1 if (event is InputEventKey and (event as InputEventKey).shift_pressed) else 1
		cycle_magic_loadout(step, true)
		return true
	return false


func _is_talk_interaction_menu_open() -> bool:
	var talk_interactor := get_node_or_null("NpcTalkInteractor")
	return (
		talk_interactor != null
		and talk_interactor.has_method("is_world_interaction_ui_open")
		and bool(talk_interactor.call("is_world_interaction_ui_open"))
	)


func _spawn_magic_loadout_switch_cue(loadout: Dictionary) -> void:
	if not is_inside_tree():
		return
	var existing := get_node_or_null("MagicLoadoutSwitchCue")
	if existing != null and is_instance_valid(existing):
		existing.queue_free()
	var primary_icon: Texture2D = null
	var primary_id := StringName(loadout.get("primary_ability_id", &""))
	var progression := _get_progression_system()
	if progression != null and primary_id != &"":
		var def := progression.get_ability_definition(primary_id)
		if def != null:
			primary_icon = def.icon
	var cue := MAGIC_LOADOUT_SWITCH_CUE_SCRIPT.new()
	cue.setup(loadout, primary_icon)
	add_child(cue)


func _sync_rope_ability_bonuses() -> void:
	if rope == null or _base_rope_max_throw_speed <= 0.0 or _base_rope_max_tension <= 0.0:
		return
	var bonuses := get_ability_passive_bonuses()
	var throw_mult := maxf(float(bonuses.get("rope_throw_speed_mult", 1.0)), 0.5)
	var tension_bonus := maxf(float(bonuses.get("rope_tension_bonus", 0.0)), 0.0)
	rope.maximum_throw_speed = _base_rope_max_throw_speed * throw_mult
	rope.maximum_tension = _base_rope_max_tension * (1.0 + tension_bonus)


func _consume_rope_pay_out_input(event: InputEvent) -> bool:
	return (
		rope != null
		and rope.can_pay_out()
		and event.is_action_pressed("crouch")
	)


func is_rope_pay_out_control_active() -> bool:
	return rope != null and rope.can_pay_out()


func _get_rope_facing_direction() -> float:
	return -1.0 if sprite_2d.flip_h else 1.0


func prepare_for_external_activity(_reason: StringName) -> Dictionary:
	rope.cancel_pending_throw()
	if rope != null and rope.active:
		rope.detach()
	clear_mana_charge()
	clear_wall_jump_momentum()
	direction = Vector2.ZERO
	velocity.x = 0.0
	return {"accepted": true, "reason": ""}


func take_damage(
	amount: float,
	damage_source_position: Vector2 = Vector2.ZERO,
	damage_source: Node = null,
	knockout_damage: float = 0.0
) -> void:
	if CombatLayers.is_combat_immune_pair(damage_source, self):
		return
	# A defeated player ignores further damage so the death overlay is the only reaction.
	if dead or damage_invulnerability_timer > 0.0:
		return

	var effective_amount := amount
	var defense := get_equipment_defense()
	if defense > 0.0 and effective_amount > 0.0:
		effective_amount = maxf(effective_amount - defense, 0.5)
	var previous_hp := hp
	hp = maxf(hp - effective_amount, 0.0)
	var damage_taken := previous_hp - hp
	var damage_events := get_node_or_null("/root/DamageEvents")
	if damage_events != null and damage_events.has_method("emit_damage_dealt"):
		damage_events.call("emit_damage_dealt", damage_taken, damage_source, self)
	if player_hud != null:
		player_hud.set_hp(hp)
	if damage_taken > 0.0:
		if hp > 0.0:
			start_damage_invulnerability(post_hit_invulnerability_seconds)
			_start_damage_blink()
		_play_damage_feedback()

	if hp <= 0:
		_defeat()
		return

	if damage_taken > 0.0 and apply_charged_mana_damage_penalty():
		return

	var effective_knockout := knockout_damage * (1.0 - get_equipment_knockout_resistance())
	apply_knockout(effective_knockout)
	if not is_downed:
		apply_knockback(damage_source_position)


func start_damage_invulnerability(duration: float) -> void:
	# Dash and roll may extend protection, while a hit never shortens an active window.
	damage_invulnerability_timer = maxf(damage_invulnerability_timer, maxf(duration, 0.0))


func _start_damage_blink() -> void:
	if not _damage_blink_active:
		_damage_blink_original_alpha = modulate.a
	_damage_blink_active = true
	_damage_blink_elapsed = 0.0
	_damage_blink_visible = false
	_apply_damage_blink_alpha()


func _update_damage_blink(delta: float) -> void:
	if not _damage_blink_active:
		return
	if damage_invulnerability_timer <= 0.0:
		_stop_damage_blink()
		return

	_damage_blink_elapsed += delta
	var interval := maxf(damage_blink_interval_seconds, 0.02)
	while _damage_blink_elapsed >= interval:
		_damage_blink_elapsed -= interval
		_damage_blink_visible = not _damage_blink_visible
		_apply_damage_blink_alpha()


func _apply_damage_blink_alpha() -> void:
	var blink_modulate := modulate
	blink_modulate.a = _damage_blink_original_alpha * (
		1.0 if _damage_blink_visible else clampf(damage_blink_alpha, 0.0, 1.0)
	)
	modulate = blink_modulate


func _stop_damage_blink() -> void:
	if not _damage_blink_active:
		return
	_damage_blink_active = false
	_damage_blink_elapsed = 0.0
	_damage_blink_visible = true
	var restored_modulate := modulate
	restored_modulate.a = _damage_blink_original_alpha
	modulate = restored_modulate


func receive_practice_knockdown(source_position: Vector2) -> void:
	if dead or is_downed or max_knockout <= 0.0:
		return
	# Training should visibly land like a hit, without HP damage, mana penalties
	# or artificial damage events. Reuse the bright impact/red fade on every pose.
	apply_knockout(max_knockout)
	_play_damage_feedback()
	# Downed entry clears velocity: apply recoil afterwards so the ordinary
	# knockback physics moves the body before recovery, keeping rope constraints.
	apply_knockback(source_position)


func _play_damage_feedback() -> void:
	if not damage_flash_enabled:
		return
	var visuals: Array[CanvasItem] = [sprite_2d, movement_sprite, idle_sprite, combat_sprite, sword_sprite, cast_sprite, stance_sprite, special1_sprite]
	if sit_sprite != null:
		visuals.append(sit_sprite)
	if player_fall_sprite != null:
		visuals.append(player_fall_sprite)
	if swing_sprite != null:
		visuals.append(swing_sprite)
	_damage_flash.play(
		self,
		visuals,
		damage_flash_peak_color,
		damage_flash_fade_color,
		damage_flash_peak_seconds,
		damage_flash_fade_seconds,
		palette_controller
	)


func _ensure_palette_controller() -> void:
	if palette_controller == null or not is_instance_valid(palette_controller):
		palette_controller = get_node_or_null("CharacterPaletteController") as CharacterPaletteController
	if palette_controller == null:
		palette_controller = PaletteControllerScript.new()
		palette_controller.name = "CharacterPaletteController"
		palette_controller.character_id = &"player"
		add_child(palette_controller)
	palette_controller.set_explicit_sprites(_get_palette_sprites())


func _get_palette_sprites() -> Array[CanvasItem]:
	var sprites: Array[CanvasItem] = []
	for candidate: CanvasItem in [
		sprite_2d,
		movement_sprite,
		idle_sprite,
		combat_sprite,
		sword_sprite,
		cast_sprite,
		stance_sprite,
		special1_sprite,
		sit_sprite,
		player_fall_sprite,
		swing_sprite,
	]:
		if candidate != null and is_instance_valid(candidate):
			sprites.append(candidate)
	return sprites


func get_palette_controller() -> CharacterPaletteController:
	_ensure_palette_controller()
	return palette_controller


func trigger_spell_cast_fx(
	element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH,
	tier: int = 1,
	is_release: bool = false
) -> void:
	var clamped_tier := clampi(tier, 1, 3)
	_play_spell_cast_audio(element, clamped_tier, is_release)
	if palette_controller == null or not is_instance_valid(palette_controller):
		return
	var elem_color := _resolve_spell_fx_color(element, clamped_tier)
	if is_release:
		var tint_peak := lerpf(0.74, 0.94, float(clamped_tier - 1) * 0.5)
		palette_controller.pulse_element_tint(elem_color, tint_peak, 0.09, 0.36)
		var shimmer_peak := lerpf(0.55, 0.92, float(clamped_tier - 1) * 0.5)
		palette_controller.trigger_shimmer_sweep(shimmer_peak, 0.42 + 0.14 * float(clamped_tier), 4.6 + float(clamped_tier) * 0.8)
	else:
		var windup_peak := lerpf(0.46, 0.70, float(clamped_tier - 1) * 0.5)
		palette_controller.pulse_element_tint(elem_color, windup_peak, 0.14, 0.24)


func _play_spell_cast_audio(
	element: StringName,
	clamped_tier: int,
	is_release: bool
) -> void:
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director == null or not audio_director.has_method("play_sfx_2d"):
		return
	if not is_release:
		audio_director.call("play_sfx_2d", &"sfx.spell_cast", global_position, 0.05, 0.0)
		return
	var cue_id := &"sfx.spell_release_earth"
	if element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		cue_id = &"sfx.spell_release_fire"
	elif element == ProgressionIds.MAGIC_ELEMENT_ARCANE:
		cue_id = &"sfx.spell_release_arcane"
	audio_director.call("play_sfx_2d", cue_id, global_position, 0.06, float(clamped_tier - 1) * 1.0)


func trigger_celebration_shimmer(
	accent_color: Color = Color(0.28, 0.92, 0.80, 1.0),
	duration: float = 1.05
) -> void:
	if palette_controller == null or not is_instance_valid(palette_controller):
		return
	palette_controller.pulse_element_tint(accent_color, 0.56, 0.14, 0.46)
	palette_controller.trigger_shimmer_sweep(0.92, maxf(duration, 0.4), 4.8)


func _sync_mana_charge_shader_fx() -> void:
	if palette_controller == null or not is_instance_valid(palette_controller):
		return
	var charge_max := get_mana_charge_max()
	if not is_mana_awakened() or mana_amount <= 0.01 or charge_max <= 0.0:
		palette_controller.clear_mana_aura()
		return
	var ratio := clampf(mana_amount / charge_max, 0.0, 1.0)
	var tier := 0
	if ratio >= 0.999:
		tier = 3
	elif ratio >= (2.0 / 3.0) - 0.0001:
		tier = 2
	elif ratio >= (1.0 / 3.0) - 0.0001:
		tier = 1
	var element := _get_active_magic_element_for_fx()
	var aura_color := _resolve_mana_aura_color(tier, element)
	var aura_amount: float
	match tier:
		3:
			aura_amount = 1.0
		2:
			var t2 := clampf((ratio - (2.0 / 3.0)) * 3.0, 0.0, 1.0)
			aura_amount = lerpf(0.74, 0.92, t2)
		1:
			var t1 := clampf((ratio - (1.0 / 3.0)) * 3.0, 0.0, 1.0)
			aura_amount = lerpf(0.50, 0.70, t1)
		_:
			var t0 := clampf(ratio * 3.0, 0.0, 1.0)
			aura_amount = lerpf(0.16, 0.44, t0)
	palette_controller.set_mana_aura(aura_amount, aura_color)


func _get_active_magic_element_for_fx() -> StringName:
	var progression := _get_progression_system()
	if progression == null:
		return ProgressionIds.MAGIC_ELEMENT_EARTH
	return StringName(progression.get_active_magic_loadout().get("element_id", ProgressionIds.MAGIC_ELEMENT_EARTH))


func _resolve_mana_aura_color(tier: int, element: StringName) -> Color:
	if player_hud != null and player_hud.has_method("_get_mana_attack_color"):
		return player_hud.call("_get_mana_attack_color", tier, element) as Color
	if element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		match tier:
			1:
				return Color(1.0, 0.76, 0.22, 1.0)
			2:
				return Color(1.0, 0.44, 0.14, 1.0)
			3:
				return Color(1.0, 0.18, 0.16, 1.0)
			_:
				return Color(0.28, 0.62, 1.0, 1.0)
	if element == ProgressionIds.MAGIC_ELEMENT_HYBRID:
		match tier:
			1:
				return Color(0.24, 0.88, 0.96, 1.0)
			2:
				return Color(0.68, 0.46, 0.98, 1.0)
			3:
				return Color(0.98, 0.30, 0.82, 1.0)
			_:
				return Color(0.28, 0.62, 1.0, 1.0)
	if element == ProgressionIds.MAGIC_ELEMENT_ARCANE:
		match tier:
			1:
				return Color(0.32, 0.90, 0.94, 1.0)
			2:
				return Color(0.38, 0.72, 1.0, 1.0)
			3:
				return Color(0.76, 0.56, 1.0, 1.0)
			_:
				return Color(0.28, 0.62, 1.0, 1.0)
	match tier:
		1:
			return Color(0.14, 0.92, 0.72, 1.0)
		2:
			return Color(1.0, 0.72, 0.18, 1.0)
		3:
			return Color(1.0, 0.22, 0.58, 1.0)
		_:
			return Color(0.28, 0.62, 1.0, 1.0)


func _resolve_spell_fx_color(element: StringName, tier: int) -> Color:
	if element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		return Color(1.0, 0.28, 0.12, 1.0) if tier >= 3 else Color(1.0, 0.48, 0.16, 1.0)
	if element == ProgressionIds.MAGIC_ELEMENT_ARCANE:
		return Color(0.36, 0.90, 1.0, 1.0)
	if element == ProgressionIds.MAGIC_ELEMENT_HYBRID:
		return Color(0.78, 0.46, 1.0, 1.0)
	# Earth spells: emerald glow for Tier 1, rich amber-gold for Tier 2/3.
	return Color(0.20, 0.90, 0.64, 1.0) if tier <= 1 else Color(1.0, 0.72, 0.20, 1.0)


func _stop_damage_flash() -> void:
	_damage_flash.stop()


func _defeat() -> void:
	# Called once when hp hits 0. Stops movement, freezes input, then lets GameOverScreen react.
	if dead:
		return

	dead = true
	_stop_damage_blink()
	if rope != null:
		rope.cancel_pending_throw()
	velocity = Vector2.ZERO
	clear_wall_jump_momentum()
	knockback_timer = 0.0
	set_physics_process(false)
	set_process(false)
	set_process_unhandled_input(false)
	_start_defeat_transition()


func _start_defeat_transition() -> void:
	_spawn_defeat_particles()
	_fade_defeat_screen()

	if not is_inside_tree() or defeat_game_over_delay_seconds <= 0.0:
		player_defeated.emit()
		return

	await get_tree().create_timer(defeat_game_over_delay_seconds).timeout
	player_defeated.emit()


func heal(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	hp = minf(hp + amount, get_effective_max_hp())
	if player_hud != null:
		player_hud.set_hp(hp)


func restore_full_health() -> void:
	if dead:
		return
	heal(get_effective_max_hp() - hp)


func apply_knockout(amount: float) -> void:
	if dead or amount <= 0.0 or max_knockout <= 0.0:
		return

	knockout_amount = clampf(knockout_amount + amount, 0.0, max_knockout)
	knockout_active = knockout_amount > 0.0
	sync_knockout_bar()

	if knockout_amount >= max_knockout:
		enter_downed_state()


func has_dangerous_mana_charge() -> bool:
	if max_mana <= 0.0:
		return false

	return mana_amount > max_mana * charged_mana_knockout_threshold_ratio


func apply_charged_mana_damage_penalty() -> bool:
	if not charged_mana_damage_causes_knockout:
		return false
	if not has_dangerous_mana_charge():
		return false

	var charged_mana_lost := mana_amount
	clear_mana_charge()
	spend_mana_2(charged_mana_lost)

	if is_downed:
		return false

	knockout_amount = maxf(max_knockout, 0.0)
	knockout_active = knockout_amount > 0.0
	sync_knockout_bar()
	enter_downed_state()
	return true


func update_knockout(delta: float) -> void:
	if not knockout_active:
		return

	var decay_rate := downed_decay_per_second if is_downed else knockout_decay_per_second
	knockout_amount = move_toward(knockout_amount, 0.0, maxf(decay_rate, 0.0) * maxf(delta, 0.0))
	sync_knockout_bar()

	if knockout_amount > 0.0:
		return

	knockout_active = false
	if is_downed:
		exit_downed_state()
	sync_knockout_bar()


func enter_downed_state() -> void:
	if is_downed:
		return

	is_downed = true
	if rope != null:
		rope.cancel_pending_throw()
	clear_wall_jump_momentum()
	knockback_timer = 0.0
	velocity.x = 0.0
	var downed_state := $States.get_node_or_null("Downed") as PlayerState
	if downed_state != null:
		change_state(downed_state)
	sync_knockout_bar()


func exit_downed_state() -> void:
	is_downed = false
	if current_state is PlayerStateDowned:
		if is_on_floor():
			change_state($States/Idle)
		else:
			change_state($States/Fall)


func sync_knockout_bar() -> void:
	if player_hud != null and player_hud.has_method("set_knockout"):
		player_hud.call("set_knockout", knockout_amount, knockout_active, is_downed)


func update_player_needs(delta: float) -> void:
	if _is_world_progression_locked():
		return
	if not player_needs_enabled:
		return

	var game_hours := _get_game_hours_for_real_seconds(delta)
	if game_hours <= 0.0:
		return

	if active_spot_action != &"eat":
		apply_hunger_delta(hunger_growth_per_game_hour * game_hours)
	if active_spot_action != &"sleep" and active_spot_action != &"rest":
		apply_sleep_need_delta(sleep_need_growth_per_game_hour * game_hours)


func update_passive_healing(delta: float) -> void:
	if _is_world_progression_locked():
		return
	if passive_healing_per_game_day <= 0.0 or hp <= 0.0 or hp >= get_effective_max_hp():
		return

	var game_hours := _get_game_hours_for_real_seconds(delta)
	if game_hours <= 0.0:
		return

	heal((passive_healing_per_game_day / 24.0) * game_hours)


func apply_hunger_delta(delta: float) -> float:
	var previous_value := hunger
	hunger = clampf(hunger + delta, 0.0, 100.0)
	var changed_by := hunger - previous_value
	if player_hud != null and player_hud.has_method("set_hunger"):
		player_hud.call("set_hunger", hunger)
	if not is_zero_approx(changed_by):
		hunger_changed.emit(hunger, changed_by)
	return changed_by


func apply_sleep_need_delta(delta: float) -> float:
	var previous_value := sleep_need
	sleep_need = clampf(sleep_need + delta, 0.0, 100.0)
	if player_hud != null and player_hud.has_method("set_sleep_need"):
		player_hud.call("set_sleep_need", sleep_need)
	return sleep_need - previous_value


func can_eat() -> bool:
	return hunger > 0.0


func can_sleep() -> bool:
	return sleep_need > 0.0


func is_sitting_on_bench() -> bool:
	return not states.is_empty() and sit_state != null and current_state == sit_state


func is_seated_at_table() -> bool:
	return _table_eat_active and _table_eat_seat != null and is_instance_valid(_table_eat_seat)


func begin_table_eat_seat(seat: Node2D) -> bool:
	if seat == null or not is_instance_valid(seat) or dead or is_downed:
		return false
	_table_eat_seat = seat
	_table_eat_active = true
	velocity.x = 0.0
	direction = Vector2.ZERO
	_sync_table_eat_seat()
	if animation_player != null and animation_player.has_animation(&"sit"):
		animation_player.play(&"sit")
		animation_player.advance(0.0)
	_sync_player_animation_visual(&"sit")
	_refresh_mood_state_indicator()
	return true


func end_table_eat_seat() -> void:
	if not _table_eat_active and _table_eat_seat == null:
		return
	_table_eat_active = false
	_table_eat_seat = null
	if sit_sprite != null:
		sit_sprite.position = Vector2(-10.0, -71.0)
	if animation_player != null:
		if not is_sitting_on_bench() and animation_player.current_animation == &"sit" and animation_player.has_animation(&"idle"):
			animation_player.play(&"idle")
			animation_player.advance(0.0)
		_sync_player_animation_visual(animation_player.current_animation)
	_refresh_mood_state_indicator()


func _refresh_mood_state_indicator() -> void:
	var indicator := get_node_or_null("PlayerMoodStateIndicator")
	if indicator != null and indicator.has_method("refresh_now"):
		indicator.call("refresh_now")


func _sync_table_eat_seat() -> void:
	if not _table_eat_active:
		return
	if _table_eat_seat == null or not is_instance_valid(_table_eat_seat):
		end_table_eat_seat()
		return
	velocity.x = 0.0
	direction = Vector2.ZERO
	global_position.x = roundf(_table_eat_seat.global_position.x)
	if sit_sprite != null:
		sit_sprite.centered = false
		sit_sprite.flip_h = false
		if _table_eat_seat.has_method("get_player_table_sit_top_left_global_position"):
			sit_sprite.global_position = _table_eat_seat.call("get_player_table_sit_top_left_global_position") as Vector2
		else:
			sit_sprite.global_position = Vector2(
				roundf(_table_eat_seat.global_position.x - 10.0),
				roundf(_table_eat_seat.global_position.y - 58.0)
			)
	_sync_player_animation_visual(&"sit")


func sit_on_bench_seat(
	seat: NpcBenchRestSeat,
	bench_sprite_center_y: float = NAN,
	bench_spot: NpcBenchRestSpot = null
) -> bool:
	if (
		seat == null
		or not is_instance_valid(seat)
		or sit_state == null
		or dead
		or is_downed
		or is_movement_locked()
		or is_gameplay_control_claimed()
		or not is_on_floor()
	):
		return false
	var sit_handler := sit_state as PlayerStateSit
	if sit_handler == null:
		return false
	sit_handler.bench_seat = seat
	sit_handler.bench_spot = bench_spot
	sit_handler.bench_sprite_center_y = bench_sprite_center_y
	change_state(sit_handler)
	return current_state == sit_handler


func stand_up_from_bench() -> void:
	if not is_sitting_on_bench() or states.is_empty():
		return
	var idle_state := get_node_or_null("%Idle") as PlayerState
	if idle_state != null:
		change_state(idle_state)


func begin_spot_action(spot: Node, action_name: StringName) -> void:
	active_spot = spot
	active_spot_action = action_name
	_on_spot_action_started(spot, action_name)


func end_spot_action(spot: Node, action_name: StringName, completed: bool) -> void:
	if active_spot != spot or active_spot_action != action_name:
		return

	_on_spot_action_finished(spot, action_name, completed)
	active_spot = null
	active_spot_action = &""


func begin_movement_lock(source: Node, action_name: StringName) -> void:
	if source == null or not is_instance_valid(source):
		return

	movement_lock_source = source
	movement_lock_action = action_name
	direction = Vector2.ZERO
	velocity.x = 0.0
	begin_spot_action(source, action_name)


func end_movement_lock(
	source: Node,
	action_name: StringName = &"",
	completed: bool = true
) -> void:
	if movement_lock_source != source:
		return
	if action_name != &"" and action_name != movement_lock_action:
		return

	var finished_action := movement_lock_action
	movement_lock_source = null
	movement_lock_action = &""
	direction = Vector2.ZERO
	velocity.x = 0.0
	end_spot_action(source, finished_action, completed)


func is_movement_locked() -> bool:
	if typeof(movement_lock_source) == TYPE_OBJECT and not is_instance_valid(movement_lock_source):
		var stale_action := movement_lock_action
		movement_lock_source = null
		movement_lock_action = &""
		if (
			(typeof(active_spot) == TYPE_OBJECT and not is_instance_valid(active_spot))
			or (stale_action != &"" and active_spot_action == stale_action)
			or active_spot_action == &"magic_lesson"
		):
			active_spot = null
			active_spot_action = &""

	return movement_lock_source != null


func register_interaction_candidate(candidate: Node) -> bool:
	return interaction_router != null and interaction_router.register_candidate(candidate)


func unregister_interaction_candidate(candidate: Node) -> void:
	if interaction_router != null:
		interaction_router.unregister_candidate(candidate)


func refresh_interaction_candidate(candidate: Node = null) -> void:
	if interaction_router != null:
		interaction_router.notify_candidate_changed(candidate)


func get_focused_interactable() -> Node:
	return interaction_router.get_focused_interactable() if interaction_router != null else null


func get_interaction_prompt() -> String:
	return interaction_router.get_interaction_prompt() if interaction_router != null else ""


func get_interaction_debug_snapshot() -> Dictionary:
	return interaction_router.get_debug_snapshot() if interaction_router != null else {
		"enabled": false,
		"current_block_reason": &"interaction_router_missing",
	}


func is_interaction_action_pressed() -> bool:
	return interaction_router != null and interaction_router.is_interaction_action_pressed()


func consume_owned_interaction_input() -> bool:
	var talk_interactor := get_node_or_null("NpcTalkInteractor")
	if (
		talk_interactor != null
		and talk_interactor.has_method("consume_player_interaction_input")
		and bool(talk_interactor.call("consume_player_interaction_input", self))
	):
		return true

	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow == null or not gameplay_flow.has_method("get_player_control_claim"):
		return false
	var claim: Dictionary = gameplay_flow.call("get_player_control_claim", self)
	var owner_ref := claim.get("owner") as WeakRef
	var claim_owner: Object = owner_ref.get_ref() if owner_ref != null else null
	return (
		claim_owner != null
		and claim_owner.has_method("consume_player_interaction_input")
		and bool(claim_owner.call("consume_player_interaction_input", self))
	)


func get_world_interaction_block_reason() -> StringName:
	if is_gameplay_control_claimed():
		return &"player_control_claimed"
	if is_downed or (not states.is_empty() and current_state is PlayerStateDowned):
		return &"player_downed"
	if dead or _is_game_over_handling_active():
		return &"player_dead_or_game_over"
	if is_movement_locked():
		return &"player_movement_locked"
	if active_spot_action != &"" or active_spot != null:
		return &"player_spot_action_active"
	if _is_scene_transition_in_progress():
		return &"scene_transition_in_progress"
	var talk_interactor := get_node_or_null("NpcTalkInteractor")
	if (
		talk_interactor != null
		and talk_interactor.has_method("is_world_interaction_ui_open")
		and bool(talk_interactor.call("is_world_interaction_ui_open"))
	):
		return &"interaction_ui_open"
	if not is_on_floor():
		return &"player_not_grounded"
	return &""


func can_accept_player_control_claim(control_mode: StringName) -> Dictionary:
	if control_mode != GAMEPLAY_CONTROL_UI_ONLY:
		return {"accepted": false, "reason": "unknown_control_mode"}
	if is_gameplay_control_claimed():
		return {"accepted": false, "reason": "already_control_claimed"}
	if is_downed or (not states.is_empty() and current_state is PlayerStateDowned):
		return {"accepted": false, "reason": "player_downed"}
	if dead or _is_game_over_handling_active():
		return {"accepted": false, "reason": "player_dead_or_game_over"}
	if is_movement_locked():
		return {"accepted": false, "reason": "player_movement_locked"}
	if active_spot_action != &"" or active_spot != null:
		return {"accepted": false, "reason": "player_spot_action_active"}
	if _is_scene_transition_in_progress():
		return {"accepted": false, "reason": "scene_transition_in_progress"}
	if not is_on_floor():
		return {"accepted": false, "reason": "player_not_grounded"}
	return {"accepted": true, "reason": ""}


func is_gameplay_control_claimed() -> bool:
	return gameplay_control_claim_token != 0


func get_gameplay_control_mode() -> StringName:
	return gameplay_control_mode if is_gameplay_control_claimed() else &""


func _bind_gameplay_control_claim_notifications() -> void:
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow == null or not gameplay_flow.has_signal(&"player_control_claim_changed"):
		return
	var callback := Callable(self, "_on_player_control_claim_changed")
	if not gameplay_flow.is_connected(&"player_control_claim_changed", callback):
		gameplay_flow.connect(&"player_control_claim_changed", callback)
	if gameplay_flow.has_method("get_player_control_claim"):
		var claim: Dictionary = gameplay_flow.call("get_player_control_claim", self)
		if not claim.is_empty():
			_apply_gameplay_control_claim(claim)


func _on_player_control_claim_changed(
	claimed_player: Node,
	claimed: bool,
	token_id: int
) -> void:
	if claimed_player != self:
		return
	if claimed:
		var gameplay_flow := get_node_or_null("/root/GameplayFlow")
		if gameplay_flow == null or not gameplay_flow.has_method("get_player_control_claim"):
			return
		var claim: Dictionary = gameplay_flow.call("get_player_control_claim", self)
		if int(claim.get("token_id", 0)) == token_id:
			_apply_gameplay_control_claim(claim)
		return
	_release_gameplay_control_claim(token_id)


func _apply_gameplay_control_claim(claim: Dictionary) -> void:
	var player_ref := claim.get("player") as WeakRef
	if player_ref == null or player_ref.get_ref() != self:
		return
	var token_id := int(claim.get("token_id", 0))
	var control_mode := StringName(claim.get("control_mode", &""))
	if token_id == 0 or control_mode != GAMEPLAY_CONTROL_UI_ONLY:
		return

	gameplay_control_claim_token = token_id
	gameplay_control_claim_owner = claim.get("owner") as WeakRef
	gameplay_control_claim_reason = StringName(claim.get("reason", &""))
	gameplay_control_mode = control_mode
	_gameplay_input_resume_frame = 0
	_claim_suppressed_actions.clear()
	clear_mana_charge()
	direction = Vector2.ZERO
	velocity.x = 0.0
	_enter_idle_for_gameplay_control_claim()
	var talk_interactor := get_node_or_null("NpcTalkInteractor")
	if talk_interactor != null and talk_interactor.has_method("close_for_scripted_handoff"):
		talk_interactor.call("close_for_scripted_handoff")


func _release_gameplay_control_claim(token_id: int) -> void:
	if token_id == 0 or token_id != gameplay_control_claim_token:
		return
	clear_mana_charge()
	_capture_claim_suppressed_actions()
	gameplay_control_claim_token = 0
	gameplay_control_claim_owner = null
	gameplay_control_claim_reason = &""
	gameplay_control_mode = &""
	_gameplay_input_resume_frame = Engine.get_process_frames() + 1
	direction = Vector2.ZERO
	velocity.x = 0.0
	_enter_idle_for_gameplay_control_claim()


func _enter_idle_for_gameplay_control_claim() -> void:
	if dead or is_downed or not is_on_floor() or states.is_empty():
		return
	var idle_state := $States.get_node_or_null("Idle") as PlayerState
	if idle_state != null and current_state != idle_state:
		change_state(idle_state)


func _gameplay_input_release_is_pending() -> bool:
	return Engine.get_process_frames() < _gameplay_input_resume_frame


func _capture_claim_suppressed_actions() -> void:
	_claim_suppressed_actions.clear()
	for action in CLAIM_SUPPRESSED_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			_claim_suppressed_actions[action] = true


func _refresh_claim_suppressed_actions() -> void:
	for action in _claim_suppressed_actions.keys():
		if not Input.is_action_pressed(StringName(action)):
			_claim_suppressed_actions.erase(action)


func _consume_claim_suppressed_action(event: InputEvent) -> bool:
	for action in _claim_suppressed_actions.keys():
		var action_name := StringName(action)
		if event.is_action_released(action_name):
			_claim_suppressed_actions.erase(action)
			return true
		if event.is_action_pressed(action_name):
			return true
	return false


func _is_scene_transition_in_progress() -> bool:
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader == null:
		return false
	if scene_loader.has_method("is_scene_transition_in_progress"):
		return bool(scene_loader.call("is_scene_transition_in_progress"))
	return bool(scene_loader.get("loading_in_progress"))


func _is_game_over_handling_active() -> bool:
	var game_over_screen := get_node_or_null("/root/GameOverScreen")
	return (
		game_over_screen != null
		and game_over_screen.has_method("is_game_over_active")
		and bool(game_over_screen.call("is_game_over_active"))
	)


func _on_spot_action_started(spot: Node, action_name: StringName) -> void:
	if (
		action_name == &"eat"
		and spot is Node2D
		and spot.has_method("is_table_eat_seat")
		and bool(spot.call("is_table_eat_seat"))
	):
		begin_table_eat_seat(spot as Node2D)


func _on_spot_action_finished(spot: Node, action_name: StringName, _completed: bool) -> void:
	if action_name == &"eat" or (_table_eat_active and _table_eat_seat == spot):
		end_table_eat_seat()


func _get_game_hours_for_real_seconds(real_seconds: float) -> float:
	var world_time := get_tree().root.get_node_or_null("WorldTime")
	if world_time == null:
		return 0.0
	if not world_time.is_clock_advancing():
		return 0.0

	var real_seconds_per_day := float(world_time.get("real_seconds_per_day"))
	if real_seconds_per_day <= 0.0:
		return 0.0

	return (maxf(real_seconds, 0.0) / real_seconds_per_day) * 24.0


func _is_world_progression_locked() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	var gameplay_flow := get_tree().root.get_node_or_null("GameplayFlow")
	return (
		gameplay_flow != null
		and gameplay_flow.has_method("is_world_progression_locked")
		and bool(gameplay_flow.call("is_world_progression_locked"))
	)


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
		or what == NOTIFICATION_APPLICATION_FOCUS_OUT
	):
		clear_mana_charge()


func reset_transient_input_state() -> void:
	clear_mana_charge()
	_capture_claim_suppressed_actions()


func _is_dialogue_active() -> bool:
	var dialogue_controller := get_node_or_null("/root/DialogueController")
	return (
		dialogue_controller != null
		and dialogue_controller.has_method("is_dialogue_active")
		and bool(dialogue_controller.call("is_dialogue_active"))
	)


func update_mana_charge(delta: float) -> void:
	if not is_mana_awakened():
		if _mana_charge_input_active:
			clear_mana_charge()
		return

	if is_downed or _is_dialogue_active() or _is_scene_transition_in_progress():
		if _mana_charge_input_active:
			clear_mana_charge()
		return

	if current_state is PlayerComboAttackState or current_state is PlayerSpecialAttack:
		return

	if Input.is_action_pressed("attack"):
		_mana_charge_input_active = true
		charge_mana(get_effective_mana_charge_rate() * delta)
	elif _mana_charge_input_active:
		clear_mana_charge()


func charge_mana(amount: float) -> void:
	if not is_mana_awakened():
		return
	var previous_mana := mana_amount
	var charge_cap := minf(get_max_chargeable_mana(), mana_2_amount)
	mana_amount = minf(mana_amount + maxf(amount, 0.0), charge_cap)
	if player_hud != null:
		player_hud.set_mana(mana_amount)
	_sync_mana_charge_audio(previous_mana)
	_sync_mana_charge_shader_fx()


func _sync_mana_charge_audio(previous_mana: float) -> void:
	var charge_max := get_mana_charge_max()
	if charge_max <= 0.0 or mana_amount <= 0.01:
		return
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director == null or not audio_director.has_method("play_sfx_2d"):
		return
	if previous_mana <= 0.01 and not _mana_charge_start_audio_played:
		_mana_charge_start_audio_played = true
		audio_director.call("play_sfx_2d", &"sfx.spell_charge_start", global_position, 0.04, 0.0)
	var ratio := clampf(mana_amount / charge_max, 0.0, 1.0)
	var tier := 0
	if ratio >= 0.999:
		tier = 3
	elif ratio >= (2.0 / 3.0) - 0.0001:
		tier = 2
	elif ratio >= (1.0 / 3.0) - 0.0001:
		tier = 1
	if tier > _last_mana_charge_audio_tier:
		_last_mana_charge_audio_tier = tier
		audio_director.call("play_sfx_2d", &"sfx.spell_charge_tier", global_position, 0.02, float(tier - 1) * 0.8)


func update_mana_2_charge(delta: float) -> void:
	if not is_mana_awakened():
		return
	var effective_max_mana := get_effective_max_mana()
	if mana_2_amount > effective_max_mana:
		mana_2_amount = effective_max_mana
		sync_mana_2_bar()
		return

	if is_equal_approx(mana_2_amount, effective_max_mana):
		if mana_2_amount != effective_max_mana:
			mana_2_amount = effective_max_mana
			sync_mana_2_bar()
		return

	mana_2_amount = move_toward(mana_2_amount, effective_max_mana, get_effective_mana_regen_rate() * delta)
	sync_mana_2_bar()


func sync_mana_2_bar() -> void:
	mana_2_amount = clampf(mana_2_amount, 0.0, get_effective_max_mana())

	if mana_amount > mana_2_amount:
		mana_amount = mana_2_amount

	if player_hud != null:
		player_hud.set_mana_2(mana_2_amount)
		player_hud.set_mana(mana_amount)
	_sync_mana_charge_shader_fx()


func spend_mana_2(amount: float) -> void:
	mana_2_amount = maxf(mana_2_amount - amount, 0.0)
	sync_mana_2_bar()


func clear_mana_charge() -> void:
	_mana_charge_input_active = false
	_last_mana_charge_audio_tier = 0
	_mana_charge_start_audio_played = false
	mana_amount = 0.0
	if player_hud != null:
		player_hud.set_mana(mana_amount)
	_sync_mana_charge_shader_fx()


func _fade_defeat_screen() -> void:
	if not is_inside_tree():
		return

	var fade_layer := CanvasLayer.new()
	fade_layer.name = "DefeatScreenFade"
	fade_layer.layer = defeat_screen_fade_layer
	add_child(fade_layer)

	var fade_rect := ColorRect.new()
	fade_rect.name = "Fade"
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var start_color := defeat_screen_fade_color
	start_color.a = 0.0
	fade_rect.color = start_color
	fade_layer.add_child(fade_rect)

	var target_color := defeat_screen_fade_color
	target_color.a = clampf(target_color.a, 0.0, 1.0)
	var fade_seconds := maxf(defeat_screen_fade_seconds, 0.05)
	var tween := fade_rect.create_tween()
	tween.tween_property(fade_rect, "color", target_color, fade_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _spawn_defeat_particles() -> void:
	if defeat_particle_amount <= 0 or sprite_2d == null or not is_inside_tree():
		return

	var particles := CPUParticles2D.new()
	particles.name = "DefeatParticles"
	particles.position = sprite_2d.position
	particles.z_index = sprite_2d.z_index + 2
	particles.amount = defeat_particle_amount
	particles.lifetime = maxf(defeat_game_over_delay_seconds, 0.4)
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.randomness = 0.48
	particles.direction = Vector2.UP
	particles.spread = 82.0
	particles.gravity = Vector2(0.0, -120.0)
	particles.initial_velocity_min = 55.0
	particles.initial_velocity_max = 180.0
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 5.0
	particles.color = defeat_particle_color
	particles.texture = _create_defeat_particle_texture()
	add_child(particles)
	particles.emitting = true

	var cleanup := particles.create_tween()
	cleanup.tween_interval(particles.lifetime + 0.1)
	cleanup.tween_callback(particles.queue_free)


func _create_defeat_particle_texture() -> Texture2D:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in range(8):
		for x in range(8):
			var point := Vector2(float(x) - 3.5, float(y) - 3.5)
			var distance := point.length()
			var alpha := clampf(1.0 - (distance / 4.0), 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))

	return ImageTexture.create_from_image(image)


func apply_knockback(damage_source_position: Vector2) -> void:
	var knockback_direction := signf(global_position.x - damage_source_position.x)
	if knockback_direction == 0.0:
		knockback_direction = -1.0 if sprite_2d.flip_h else 1.0

	clear_wall_jump_momentum()
	velocity = Vector2(knockback_force.x * knockback_direction, knockback_force.y)
	knockback_timer = knockback_time


func force_flee_from(threat: Node2D, duration: float = 1.2, speed: float = 700.0) -> void:
	if dead or CombatLayers.is_combat_immune_pair(threat, self):
		return

	var threat_position := global_position
	if threat != null and is_instance_valid(threat):
		threat_position = threat.global_position

	var flee_direction := signf(global_position.x - threat_position.x)
	if flee_direction == 0.0:
		flee_direction = -1.0 if sprite_2d.flip_h else 1.0

	clear_wall_jump_momentum()
	apply_facing_left(flee_direction < 0.0)
	velocity.x = flee_direction * maxf(speed, 0.0)
	knockback_timer = maxf(knockback_timer, maxf(duration, 0.0))

const MAGIC_LOADOUT_SWITCH_CUE_SCRIPT := preload("res://player/scripts/magic_loadout_switch_cue.gd")
const MAGIC_LOADOUT_ACTIONS: Array[StringName] = [
	&"magic_loadout_1",
	&"magic_loadout_2",
	&"magic_loadout_3",
	&"magic_loadout_4",
]
const DAY1_RUN_UNLOCKED_KEY: StringName = &"day1_run_unlocked"
var _scene_forced_walk_locomotion: bool = false


func is_day1_run_locked() -> bool:
	var saves := get_node_or_null("/root/SaveSystem")
	var world_time := get_node_or_null("/root/WorldTime")
	if saves == null or world_time == null:
		return false
	if int(world_time.get("day")) > 0:
		return false
	if bool(saves.call("get_value", DAY1_RUN_UNLOCKED_KEY, false)):
		return false
	var breakfast_phase := StringName(saves.call("get_value", &"first_breakfast_phase", &""))
	var combat_phase := StringName(saves.call("get_value", &"first_combat_tutorial_phase", &""))
	return breakfast_phase != &"" or combat_phase != &""


func sync_story_run_unlock() -> void:
	if _scene_forced_walk_locomotion:
		return
	var should_walk := is_day1_run_locked()
	use_walk_locomotion = should_walk
	if states.is_empty():
		return
	var walk_state := get_node_or_null("States/Walk") as PlayerStateWalk
	var run_state := get_node_or_null("States/Run") as PlayerStateRun
	if should_walk and run_state != null and walk_state != null and current_state == run_state:
		change_state(walk_state)
	elif (
		not should_walk
		and walk_state != null
		and run_state != null
		and current_state == walk_state
		and not is_zero_approx(direction.x)
	):
		change_state(run_state)


func _bind_story_run_unlock_signals() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if (
		world_time != null
		and world_time.has_signal(&"day_changed")
		and not world_time.is_connected(&"day_changed", _on_world_day_changed_for_run_unlock)
	):
		world_time.connect(&"day_changed", _on_world_day_changed_for_run_unlock)
	var saves := get_node_or_null("/root/SaveSystem")
	if (
		saves != null
		and saves.has_signal(&"load_finished")
		and not saves.is_connected(&"load_finished", _on_save_loaded_for_run_unlock)
	):
		saves.connect(&"load_finished", _on_save_loaded_for_run_unlock)


func _on_world_day_changed_for_run_unlock(_new_day: int, _snapshot: Dictionary) -> void:
	sync_story_run_unlock()


func _on_save_loaded_for_run_unlock(success: bool, _path: String) -> void:
	if success:
		sync_story_run_unlock()
