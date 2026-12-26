class_name PlayerCloneManager
extends Node

## Standalone autoload owning the Mana Clone's lifecycle, dual on-screen and
## off-screen simulation, mana reservation, home cover status, chore tracking,
## and save/load persistence. Strictly decoupled from npc_world_simulation.gd
## and npc_social_planner.gd.

signal clone_summoned(snapshot: Dictionary)
signal clone_dismissed(reason: StringName, snapshot: Dictionary)
signal clone_expired(snapshot: Dictionary)
signal clone_state_changed(snapshot: Dictionary)
signal clone_task_assigned(task_id: StringName, snapshot: Dictionary)
signal clone_task_completed(task_id: StringName, work_done: float, snapshot: Dictionary)
signal clone_swapped(player_old_pos: Vector2, clone_old_pos: Vector2, snapshot: Dictionary)
signal clone_swap_rejected(reason: StringName, message: String, snapshot: Dictionary)
signal clone_battle_move_learned(move_id: StringName, move: CloneBattleMove)
signal clone_defeated(snapshot: Dictionary)

const CLONE_SCENE_PATH: String = "res://scenes/creatures/player_clone.tscn"
const CLONE_MOVES_DIR: String = "res://data/combat/clone_moves"
const DEFAULT_BATTLE_MOVE_ID: StringName = &"unarmed_combo"
const DEFAULT_CLONE_MAX_HP: float = 3.0
const WORLD_TIME_PATH: String = "/root/WorldTime"
const SCENE_LOADER_PATH: String = "/root/SceneLoader"
const PROGRESSION_PATH: String = "/root/ProgressionSystem"
const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const DIALOGUE_CONTROLLER_PATH: String = "/root/DialogueController"
const PLAYER_HUD_PATH: String = "/root/PlayerHud"
const DEFAULT_HOME_SCENE_PATH: String = "res://scenes/testscenes/realhometest.tscn"

const MANA_SLOT_VALUE: float = 100.0
const BASE_CLONE_MANA_SLOTS: int = 1
const SWAP_UPGRADE_MANA_SLOTS: int = 2

const DEFAULT_DURATION_GAME_HOURS: float = 4.0
const DEFAULT_MANA_RESERVE_COST: float = 100.0
const DEFAULT_MIN_REMAINING_MAX_MANA: float = 100.0
const DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR: float = 50.0
const DEFAULT_WORK_XP_PER_WORK_UNIT: float = 0.25
const MAX_FRAME_DELTA_SECONDS: float = 0.05

const SWAP_COOLDOWN_SECONDS: float = 1.5
const SWAP_INVULNERABILITY_SECONDS: float = 0.25
const SWAP_TEST_CAPSULE_RADIUS: float = 9.5
const SWAP_TEST_CAPSULE_HEIGHT: float = 58.0
const SWAP_TEST_CAPSULE_CENTER_OFFSET := Vector2(0.0, -31.0)
const SWAP_TERRAIN_COLLISION_MASK: int = 1
const SWAP_FLOOR_SNAP_MASK: int = 513
const SWAP_FLOOR_SNAP_DISTANCE: float = 14.0
const SWAP_CLEARANCE_OFFSETS: Array[Vector2] = [
	Vector2.ZERO,
	Vector2(0.0, -6.0),
	Vector2(0.0, -14.0),
	Vector2(-10.0, -4.0),
	Vector2(10.0, -4.0),
	Vector2(0.0, -24.0),
]

var active: bool = false
var home_scene_path: String = DEFAULT_HOME_SCENE_PATH
var spawn_position: Vector2 = Vector2.ZERO
var remaining_duration_game_hours: float = 0.0
var max_duration_game_hours: float = DEFAULT_DURATION_GAME_HOURS
var mana_reserve_cost: float = DEFAULT_MANA_RESERVE_COST
var assigned_task_id: StringName = &""
var assigned_task_label: String = ""
var task_progress: float = 0.0
var last_known_scene: String = ""
var facing_left: bool = false

var offscreen_work_remaining: float = 0.0
var offscreen_work_rate_per_game_hour: float = DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR
var pending_offscreen_work_by_spot: Dictionary = {}
var total_work_completed: float = 0.0
var total_tasks_completed: int = 0

var clone_max_hp: float = DEFAULT_CLONE_MAX_HP
var clone_hp: float = DEFAULT_CLONE_MAX_HP
var learned_battle_move_ids: Array[StringName] = [DEFAULT_BATTLE_MOVE_ID]

var _battle_move_catalog: Dictionary = {}
var _live_clone: WeakRef = null
var _last_observed_scene_key: String = ""
var _pending_offscreen_xp_remainder: float = 0.0
var _is_applying_save_data: bool = false
var _swap_cooldown_remaining: float = 0.0
var _swap_cooldown_hud_accum: float = 0.0


func _ready() -> void:
	_load_battle_move_catalog()
	_ensure_default_battle_move()
	_connect_external_systems()
	_last_observed_scene_key = _resolve_current_scene_key()


func _exit_tree() -> void:
	_disconnect_external_systems()
	CloneSwapVfx.clear_cached_audio()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var safe_delta := clampf(delta, 0.0, MAX_FRAME_DELTA_SECONDS)
	if _swap_cooldown_remaining > 0.0:
		_swap_cooldown_remaining = maxf(_swap_cooldown_remaining - safe_delta, 0.0)
		_swap_cooldown_hud_accum += safe_delta
		if _swap_cooldown_remaining <= 0.001 or _swap_cooldown_hud_accum >= 0.1:
			_swap_cooldown_hud_accum = 0.0
			if active:
				clone_state_changed.emit(get_snapshot())

	var observed_scene := _resolve_current_scene_key()
	if observed_scene != _last_observed_scene_key:
		_on_active_scene_changed(observed_scene)

	if not active:
		return

	# Ensure the live clone exists if we are currently in its scene.
	if _is_in_clone_scene(observed_scene) and get_live_clone() == null:
		sync_live_clone_for_current_scene(false)

	if not _is_world_clock_advancing():
		return
	var game_hours := _real_seconds_to_game_hours(safe_delta)
	if game_hours > 0.0:
		step_simulation(safe_delta, game_hours)


func is_active() -> bool:
	return active and remaining_duration_game_hours > 0.0


func has_clone_swap_upgrade() -> bool:
	var progression := get_node_or_null(PROGRESSION_PATH) as GameProgressionSystem
	if progression == null:
		return false
	return progression.is_ability_unlocked(ProgressionIds.ABILITY_CLONE_SWAP)


func get_required_mana_slots() -> int:
	return SWAP_UPGRADE_MANA_SLOTS if has_clone_swap_upgrade() else BASE_CLONE_MANA_SLOTS


func get_required_mana_reserve_cost() -> float:
	return float(get_required_mana_slots()) * MANA_SLOT_VALUE


func get_active_mana_reserve_slots() -> int:
	if not active:
		return 0
	var cost := get_active_mana_reserve_cost()
	if cost <= 0.0:
		return 0
	return maxi(int(round(cost / MANA_SLOT_VALUE)), 1)


func get_swap_cooldown_remaining() -> float:
	return maxf(_swap_cooldown_remaining, 0.0)


func is_swap_on_cooldown() -> bool:
	return _swap_cooldown_remaining > 0.001


func get_live_clone() -> PlayerClone:
	if _live_clone == null:
		return null
	var ref := _live_clone.get_ref() as PlayerClone
	if ref != null and is_instance_valid(ref) and ref.is_inside_tree() and not ref.is_queued_for_deletion():
		return ref
	_live_clone = null
	return null


func get_active_mana_reserve_cost() -> float:
	return maxf(mana_reserve_cost, 0.0) if active else 0.0


func sync_mana_reservation_with_progression(notify_on_change: bool = false) -> void:
	var required_cost := get_required_mana_reserve_cost()
	if not active:
		mana_reserve_cost = required_cost
		return

	var resolved_player := _find_live_player()
	var previous_cost := mana_reserve_cost
	if is_equal_approx(previous_cost, required_cost):
		_sync_live_player_stats(resolved_player)
		clone_state_changed.emit(get_snapshot())
		return

	var unreserved_max := -1.0
	if resolved_player != null and resolved_player.has_method("get_effective_max_mana"):
		unreserved_max = float(resolved_player.call("get_effective_max_mana")) + maxf(previous_cost, 0.0)

	mana_reserve_cost = required_cost
	if unreserved_max >= 0.0 and unreserved_max - mana_reserve_cost < DEFAULT_MIN_REMAINING_MAX_MANA:
		var needed_total := int(round(mana_reserve_cost + DEFAULT_MIN_REMAINING_MAX_MANA))
		var msg := "Clone dispersed — need %d max mana for 2-slot tether." % needed_total
		if notify_on_change:
			if resolved_player != null:
				FloatingPlayerFeedback.show(resolved_player, msg, Vector2(0.0, -142.0), Vector2(260.0, 32.0))
			_show_hud_notice("MANA CLONE DISPERSED", msg, Color(0.95, 0.56, 0.44, 1.0), 3.0)
		dismiss_clone(&"insufficient_mana", false)
		return

	_sync_live_player_stats(resolved_player)
	var snap := get_snapshot()
	clone_state_changed.emit(snap)
	if notify_on_change:
		var slots := get_active_mana_reserve_slots()
		_show_hud_notice(
			"CLONE TETHER UPGRADED",
			"Active clone now holds %d mana slots (-%d MP). Press F to swap." % [slots, int(round(mana_reserve_cost))],
			Color(0.36, 0.90, 1.0, 1.0),
			3.2
		)


func can_summon_clone(player: Node2D = null, reserve_cost_override: float = -1.0) -> Dictionary:
	var progression := get_node_or_null(PROGRESSION_PATH) as GameProgressionSystem
	if progression != null:
		if not progression.is_mana_awakened():
			return {"allowed": false, "reason": "Mana is sealed.", "code": &"mana_sealed"}
		if not progression.is_ability_unlocked(ProgressionIds.ABILITY_MANA_CLONE):
			return {"allowed": false, "reason": "Unlock Mana Clone in the Ability Tree first.", "code": &"ability_locked"}

	var cost := get_required_mana_reserve_cost() if reserve_cost_override < 0.0 else maxf(reserve_cost_override, 0.0)
	var slots := maxi(int(round(cost / MANA_SLOT_VALUE)), 1) if cost > 0.0 else 0
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	if resolved_player != null and resolved_player.has_method("get_effective_max_mana"):
		var current_effective := float(resolved_player.call("get_effective_max_mana"))
		var unreserved_max := current_effective + get_active_mana_reserve_cost()
		if unreserved_max - cost < DEFAULT_MIN_REMAINING_MAX_MANA:
			var required_total := int(round(cost + DEFAULT_MIN_REMAINING_MAX_MANA))
			return {
				"allowed": false,
				"reason": "Need %d max mana to sustain a %d-slot Mana Clone." % [required_total, slots],
				"code": &"insufficient_max_mana",
			}
	return {"allowed": true, "reason": "", "code": &""}


func toggle_or_cast_clone(player: Node2D = null, reposition_if_active: bool = false, options: Dictionary = {}) -> bool:
	if active:
		if reposition_if_active:
			return reposition_clone(player, options)
		return dismiss_clone(&"manual", false)
	return summon_clone(player, options)


func summon_clone(player: Node2D = null, options: Dictionary = {}) -> bool:
	var reserve_cost := float(options.get("mana_reserve_cost", get_required_mana_reserve_cost()))
	var duration_hours := float(options.get("duration_game_hours", DEFAULT_DURATION_GAME_HOURS))
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var check := can_summon_clone(resolved_player, reserve_cost)
	if not bool(check.get("allowed", false)):
		if bool(options.get("show_feedback", true)):
			var reason_text := String(check.get("reason", ""))
			var code := StringName(check.get("code", &""))
			if resolved_player != null and not reason_text.is_empty():
				FloatingPlayerFeedback.show(
					resolved_player,
					reason_text,
					Vector2(0.0, -142.0),
					Vector2(260.0, 32.0),
					Color(1.0, 0.72, 0.44, 1.0),
					1.25,
					0.35,
					26.0
				)
			if code == &"insufficient_max_mana":
				_show_hud_notice("NOT ENOUGH MAX MANA", reason_text, Color(0.96, 0.56, 0.44, 1.0), 2.8)
		return false

	if active:
		dismiss_clone(&"repositioned", true)
	var current_scene_key := _resolve_current_scene_key()
	var override_scene := String(options.get("scene_path", "")).strip_edges()
	var target_scene := override_scene if not override_scene.is_empty() else current_scene_key
	if target_scene.is_empty():
		target_scene = DEFAULT_HOME_SCENE_PATH

	var summon_pos := Vector2.ZERO
	var summon_facing_left := false
	if options.has("spawn_position") and options["spawn_position"] is Vector2:
		summon_pos = Vector2(options["spawn_position"])
	elif resolved_player != null:
		summon_facing_left = _resolve_player_facing_left(resolved_player)
		var side_offset := 28.0 if summon_facing_left else -28.0
		summon_pos = resolved_player.global_position + Vector2(side_offset, 0.0)

	if options.has("facing_left"):
		summon_facing_left = bool(options["facing_left"])

	active = true
	last_known_scene = target_scene
	if _is_home_scene_path(target_scene):
		home_scene_path = target_scene
	elif options.has("home_scene_path") and not String(options["home_scene_path"]).strip_edges().is_empty():
		home_scene_path = String(options["home_scene_path"]).strip_edges()
	else:
		home_scene_path = _get_configured_home_scene_path()

	spawn_position = summon_pos
	facing_left = summon_facing_left
	mana_reserve_cost = maxf(reserve_cost, 0.0)
	max_duration_game_hours = maxf(duration_hours, 0.1)
	remaining_duration_game_hours = max_duration_game_hours
	clone_max_hp = maxf(float(options.get("max_hp", DEFAULT_CLONE_MAX_HP)), 1.0)
	clone_hp = clampf(float(options.get("hp", clone_max_hp)), 1.0, clone_max_hp)
	assigned_task_id = StringName(String(options.get("assigned_task_id", "")))
	assigned_task_label = String(options.get("assigned_task_label", ""))
	task_progress = 0.0
	offscreen_work_remaining = float(options.get("offscreen_work_remaining", 0.0))
	offscreen_work_rate_per_game_hour = maxf(
		float(options.get("offscreen_work_rate_per_game_hour", DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR)),
		1.0
	)
	_pending_offscreen_xp_remainder = 0.0
	_last_observed_scene_key = current_scene_key

	if assigned_task_id == &"" and resolved_player != null and bool(options.get("auto_assign_nearby_task", true)):
		var nearby_task := _find_nearby_clone_task(resolved_player.global_position, 96.0)
		if nearby_task != null:
			_record_task_metadata_from_node(nearby_task)

	if _is_in_clone_scene(current_scene_key):
		sync_live_clone_for_current_scene(true)

	_sync_live_player_stats(resolved_player)
	var snap := get_snapshot()
	clone_summoned.emit(snap)
	clone_state_changed.emit(snap)
	return true


func reposition_clone(player: Node2D = null, options: Dictionary = {}) -> bool:
	var merged := options.duplicate(true)
	if not merged.has("duration_game_hours") and active and remaining_duration_game_hours > 0.0:
		merged["duration_game_hours"] = maxf(remaining_duration_game_hours, 1.0)
	return summon_clone(player, merged)


func dismiss_clone(reason: StringName = &"manual", immediate_visual: bool = false) -> bool:
	if not active:
		return false

	var live := get_live_clone()
	if live != null:
		spawn_position = live.global_position
		live.begin_disperse(immediate_visual)
	_live_clone = null

	var was_covering_home := is_clone_covering_home()
	var prev_snapshot := get_snapshot()
	prev_snapshot["was_covering_home"] = was_covering_home
	prev_snapshot["dismiss_reason"] = reason

	active = false
	remaining_duration_game_hours = 0.0
	assigned_task_id = &""
	assigned_task_label = ""
	offscreen_work_remaining = 0.0

	_sync_live_player_stats()
	var snap := get_snapshot()
	snap["was_covering_home"] = was_covering_home
	snap["dismiss_reason"] = reason
	if reason == &"expired":
		clone_expired.emit(snap)
	clone_dismissed.emit(reason, snap)
	clone_state_changed.emit(snap)
	return true


func can_swap_with_clone(player: Node2D = null) -> Dictionary:
	if not has_clone_swap_upgrade():
		return {
			"allowed": false,
			"reason": &"not_unlocked",
			"message": "Unlock Clone Swap in the Ability Tree first.",
		}
	if not is_active():
		return {
			"allowed": false,
			"reason": &"no_active_clone",
			"message": "No active Mana Clone to swap with.",
		}
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	if resolved_player == null or not resolved_player.is_inside_tree():
		return {
			"allowed": false,
			"reason": &"no_player",
			"message": "",
		}
	if bool(resolved_player.get("dead")) or bool(resolved_player.get("is_downed")):
		return {
			"allowed": false,
			"reason": &"player_incapacitated",
			"message": "Cannot swap right now.",
		}
	if _is_dialogue_active():
		return {
			"allowed": false,
			"reason": &"dialogue_active",
			"message": "Cannot swap during dialogue.",
		}
	if _is_scene_transition_in_progress():
		return {
			"allowed": false,
			"reason": &"scene_transition",
			"message": "Cannot swap during scene transition.",
		}
	if (
		(resolved_player.has_method("is_gameplay_control_claimed") and bool(resolved_player.call("is_gameplay_control_claimed")))
		or (resolved_player.has_method("is_movement_locked") and bool(resolved_player.call("is_movement_locked")))
		or StringName(resolved_player.get("active_spot_action")) != &""
		or resolved_player.get("active_spot") != null
	):
		return {
			"allowed": false,
			"reason": &"player_busy",
			"message": "Cannot swap right now.",
		}

	var current_scene_key := _resolve_current_scene_key()
	var live_clone := get_live_clone()
	var current_scene_root := get_tree().current_scene if is_inside_tree() else null
	var clone_in_current_scene := (
		_is_in_clone_scene(current_scene_key)
		and live_clone != null
		and (current_scene_root == null or current_scene_root.is_ancestor_of(live_clone))
	)
	if not clone_in_current_scene:
		return {
			"allowed": false,
			"reason": &"different_scene",
			"message": "Clone is in another area — cannot swap",
		}

	var curfew_blocker := _find_curfew_blocking_controller(resolved_player.global_position, live_clone.global_position)
	if curfew_blocker != null:
		return {
			"allowed": false,
			"reason": &"curfew_bedroom_lock",
			"message": "Curfew lock blocks swapping outside!",
			"controller": curfew_blocker,
		}

	if is_swap_on_cooldown():
		return {
			"allowed": false,
			"reason": &"cooldown",
			"message": "Clone Swap recharging (%.1fs)" % _swap_cooldown_remaining,
		}

	var player_dest_info := _resolve_safe_swap_position(resolved_player, live_clone.global_position, [resolved_player, live_clone])
	var clone_dest_info := _resolve_safe_swap_position(live_clone, resolved_player.global_position, [resolved_player, live_clone])
	if not bool(player_dest_info.get("safe", false)) or not bool(clone_dest_info.get("safe", false)):
		return {
			"allowed": false,
			"reason": &"unsafe_destination",
			"message": "Swap destination is blocked!",
		}

	return {
		"allowed": true,
		"reason": &"",
		"message": "",
		"player": resolved_player,
		"clone": live_clone,
		"player_dest": player_dest_info["position"],
		"clone_dest": clone_dest_info["position"],
	}


func try_swap_with_clone(player: Node2D = null, options: Dictionary = {}) -> Dictionary:
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var check := can_swap_with_clone(resolved_player)
	var show_feedback := bool(options.get("show_feedback", true))
	if not bool(check.get("allowed", false)):
		var reason := StringName(check.get("reason", &"blocked"))
		var message := String(check.get("message", ""))
		if show_feedback:
			_present_swap_rejection_feedback(resolved_player, reason, message, check.get("controller"))
		clone_swap_rejected.emit(reason, message, get_snapshot())
		return {
			"swapped": false,
			"reason": reason,
			"message": message,
			"player_old_pos": Vector2.ZERO,
			"clone_old_pos": Vector2.ZERO,
		}

	var target_player := check["player"] as Node2D
	var live_clone := check["clone"] as PlayerClone
	var player_old_pos := target_player.global_position
	var clone_old_pos := live_clone.global_position
	var player_dest := Vector2(check["player_dest"])
	var clone_dest := Vector2(check["clone_dest"])

	# Detach any active rope cleanly so swapping never snaps or stretches the tether.
	var player_rope = target_player.get("rope")
	if player_rope != null and is_instance_valid(player_rope):
		if player_rope.has_method("cancel_pending_throw"):
			player_rope.call("cancel_pending_throw")
		if bool(player_rope.get("active")) and player_rope.has_method("detach"):
			player_rope.call("detach")

	target_player.global_position = player_dest
	if target_player is CharacterBody2D:
		var body := target_player as CharacterBody2D
		# Clamp horizontal carryover and zero vertical fall speed so mid-air swaps land cleanly.
		body.velocity = Vector2(clampf(body.velocity.x * 0.35, -180.0, 180.0), 0.0)
	if target_player.has_method("start_damage_invulnerability"):
		target_player.call("start_damage_invulnerability", SWAP_INVULNERABILITY_SECONDS)

	live_clone.on_swapped_to_position(clone_dest, true)
	spawn_position = live_clone.global_position
	_swap_cooldown_remaining = SWAP_COOLDOWN_SECONDS
	_swap_cooldown_hud_accum = 0.0

	var vfx_host := _get_spawn_parent()
	if vfx_host != null:
		CloneSwapVfx.spawn_swap_effect(vfx_host, player_old_pos, clone_old_pos)
	_play_player_swap_pulse(target_player, true)

	var snap := get_snapshot()
	clone_swapped.emit(player_old_pos, clone_old_pos, snap)
	clone_state_changed.emit(snap)
	return {
		"swapped": true,
		"reason": &"",
		"message": "",
		"player_old_pos": player_old_pos,
		"clone_old_pos": clone_old_pos,
		"player_new_pos": target_player.global_position,
		"clone_new_pos": live_clone.global_position,
	}


func assign_task(task_id: StringName, task_meta: Dictionary = {}) -> bool:
	if not active or task_id == &"":
		return false
	assigned_task_id = task_id
	assigned_task_label = String(task_meta.get("label", String(task_id).replace("_", " ").capitalize()))
	task_progress = maxf(float(task_meta.get("initial_progress", 0.0)), 0.0)
	offscreen_work_remaining = maxf(float(task_meta.get("work_remaining", 100.0)), 0.0)
	offscreen_work_rate_per_game_hour = maxf(
		float(task_meta.get("work_rate_per_game_hour", DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR)),
		1.0
	)
	var live := get_live_clone()
	if live != null:
		live.set_assigned_task_id(assigned_task_id)
	var snap := get_snapshot()
	clone_task_assigned.emit(assigned_task_id, snap)
	clone_state_changed.emit(snap)
	return true


func assign_task_node(target: Node2D) -> bool:
	if not active or target == null or not is_instance_valid(target):
		return false
	if target.has_method("can_clone_perform") and not bool(target.call("can_clone_perform", get_live_clone())):
		return false
	_record_task_metadata_from_node(target)
	var live := get_live_clone()
	if live != null:
		live.assign_task_target(target)
	var snap := get_snapshot()
	clone_task_assigned.emit(assigned_task_id, snap)
	clone_state_changed.emit(snap)
	return true


func clear_assigned_task() -> void:
	assigned_task_id = &""
	assigned_task_label = ""
	offscreen_work_remaining = 0.0
	var live := get_live_clone()
	if live != null:
		live.set_assigned_task_id(&"")
	clone_state_changed.emit(get_snapshot())


func is_clone_covering_home(scene_path_override: String = "", hour_override: float = -1.0) -> bool:
	if not active or remaining_duration_game_hours <= 0.0:
		return false

	var clone_scene := scene_path_override.strip_edges() if not scene_path_override.strip_edges().is_empty() else last_known_scene
	if not _is_home_scene_path(clone_scene):
		return false

	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	var allows_past_curfew := false
	var in_curfew := false
	if mother_care != null:
		var cfg = mother_care.call("get_config") if mother_care.has_method("get_config") else null
		if cfg != null:
			var flag = cfg.get("clone_fools_mom_past_curfew")
			if flag != null:
				allows_past_curfew = bool(flag)
			if hour_override >= 0.0 and cfg.has_method("is_curfew_hour"):
				in_curfew = bool(cfg.call("is_curfew_hour", hour_override))
			elif mother_care.has_method("is_curfew_active"):
				in_curfew = bool(mother_care.call("is_curfew_active"))
	elif hour_override >= 0.0:
		var norm_hour := fposmod(hour_override, 24.0)
		in_curfew = norm_hour >= 22.0 or norm_hour < 6.0

	if in_curfew and not allows_past_curfew:
		return false
	return true


func step_simulation(delta_seconds: float, game_hours_override: float = -1.0) -> Dictionary:
	if not active:
		return get_snapshot()

	var safe_delta := maxf(delta_seconds, 0.0)
	var game_hours := game_hours_override if game_hours_override >= 0.0 else _real_seconds_to_game_hours(safe_delta)
	if game_hours <= 0.0:
		return get_snapshot()

	var effective_hours := minf(game_hours, remaining_duration_game_hours)
	remaining_duration_game_hours = maxf(remaining_duration_game_hours - game_hours, 0.0)

	# Off-screen chore progress runs whenever the clone is active outside the current scene.
	var live := get_live_clone()
	if live == null and effective_hours > 0.0:
		_step_offscreen_task(effective_hours)

	if remaining_duration_game_hours <= 0.0:
		dismiss_clone(&"expired", false)
		return get_snapshot()

	var snap := get_snapshot()
	clone_state_changed.emit(snap)
	return snap


func sync_live_clone_for_current_scene(play_summon_fx: bool = false) -> PlayerClone:
	var observed_scene := _resolve_current_scene_key()
	_last_observed_scene_key = observed_scene
	if not active:
		return null

	_apply_pending_offscreen_work_to_scene()
	if not _is_in_clone_scene(observed_scene):
		return null

	var existing := get_live_clone()
	if existing != null:
		return existing

	var host := _get_spawn_parent()
	if host == null:
		return null

	if not ResourceLoader.exists(CLONE_SCENE_PATH):
		return null
	var packed := ResourceLoader.load(CLONE_SCENE_PATH, "PackedScene") as PackedScene
	if packed == null:
		return null
	var clone := packed.instantiate() as PlayerClone
	if clone == null:
		return null

	host.add_child(clone)
	clone.configure_from_system(spawn_position, facing_left, assigned_task_id, play_summon_fx, clone_hp, clone_max_hp)
	_live_clone = weakref(clone)
	clone_state_changed.emit(get_snapshot())
	return clone


func update_live_clone_hp(clone: Node2D, current_hp: float, current_max_hp: float) -> void:
	if not active or clone == null or not is_instance_valid(clone):
		return
	if get_live_clone() != clone:
		return
	clone_max_hp = maxf(current_max_hp, 1.0)
	clone_hp = clampf(current_hp, 0.0, clone_max_hp)
	clone_state_changed.emit(get_snapshot())


func on_live_clone_defeated(clone: Node2D) -> void:
	if not active:
		return
	if clone != null and is_instance_valid(clone) and get_live_clone() != null and get_live_clone() != clone:
		return
	clone_hp = 0.0
	var pre_snap := get_snapshot()
	clone_defeated.emit(pre_snap)
	_show_hud_notice(
		"MANA CLONE SHATTERED",
		"Your Mana Clone took too much damage and dispersed.",
		Color(0.96, 0.50, 0.44, 1.0),
		3.0
	)
	dismiss_clone(&"defeated", false)


func register_battle_move(move: CloneBattleMove) -> bool:
	if move == null or not move.is_valid_move():
		return false
	_battle_move_catalog[String(move.move_id)] = move
	return true


func teach_battle_move(move_id: StringName, show_notice: bool = true) -> bool:
	if move_id == &"":
		return false
	if _battle_move_catalog.is_empty():
		_load_battle_move_catalog()
	var move := get_battle_move_definition(move_id)
	if move == null:
		return false
	if learned_battle_move_ids.has(move_id):
		return false
	learned_battle_move_ids.append(move_id)
	clone_battle_move_learned.emit(move_id, move)
	clone_state_changed.emit(get_snapshot())
	if show_notice and not _is_applying_save_data:
		var label := move.display_name if not move.display_name.is_empty() else String(move_id)
		_show_hud_notice(
			"CLONE LEARNED MOVE",
			"Your Mana Clone can now use %s in battle." % label,
			Color(0.42, 0.92, 1.0, 1.0),
			3.2
		)
	return true


func teach_battle_move_resource(move: CloneBattleMove, show_notice: bool = true) -> bool:
	if not register_battle_move(move):
		return false
	return teach_battle_move(move.move_id, show_notice)


func has_learned_battle_move(move_id: StringName) -> bool:
	return learned_battle_move_ids.has(move_id)


func get_learned_battle_move_ids() -> Array[StringName]:
	_ensure_default_battle_move()
	return learned_battle_move_ids.duplicate()


func get_battle_move_definition(move_id: StringName) -> CloneBattleMove:
	if _battle_move_catalog.is_empty():
		_load_battle_move_catalog()
	return _battle_move_catalog.get(String(move_id), null) as CloneBattleMove


func get_available_battle_moves(player: Node2D = null) -> Array[CloneBattleMove]:
	if _battle_move_catalog.is_empty():
		_load_battle_move_catalog()
	_ensure_default_battle_move()
	var resolved_player := player if player != null and is_instance_valid(player) else _find_live_player()
	var progression := get_node_or_null(PROGRESSION_PATH) as GameProgressionSystem
	var available: Array[CloneBattleMove] = []
	for move_id: StringName in learned_battle_move_ids:
		var move := get_battle_move_definition(move_id)
		if move == null or not move.is_valid_move():
			continue
		if move.requires_ability_id != &"" and (progression == null or not progression.is_ability_unlocked(move.requires_ability_id)):
			continue
		if move.requires_equipped_weapon_tag != &"" and not _player_has_equipped_weapon_tag(resolved_player, move.requires_equipped_weapon_tag):
			continue
		available.append(move)
	if available.is_empty():
		var fallback := get_battle_move_definition(DEFAULT_BATTLE_MOVE_ID)
		if fallback != null and fallback.is_valid_move():
			available.append(fallback)
	return available


func _load_battle_move_catalog() -> void:
	var dir := DirAccess.open(CLONE_MOVES_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var res := ResourceLoader.load(CLONE_MOVES_DIR.path_join(file_name)) as CloneBattleMove
			if res != null and res.is_valid_move():
				_battle_move_catalog[String(res.move_id)] = res
		file_name = dir.get_next()
	dir.list_dir_end()


func _ensure_default_battle_move() -> void:
	if not learned_battle_move_ids.has(DEFAULT_BATTLE_MOVE_ID):
		learned_battle_move_ids.insert(0, DEFAULT_BATTLE_MOVE_ID)


func _player_has_equipped_weapon_tag(player: Node2D, required_tag: StringName) -> bool:
	if required_tag == &"":
		return true
	if player == null or not is_instance_valid(player):
		return false
	if not player.has_method("get_equipped_item_id"):
		return false
	var weapon_id := StringName(player.call("get_equipped_item_id", &"weapon"))
	if weapon_id == &"":
		return false
	var req_lower := String(required_tag).to_lower()
	if String(weapon_id).to_lower().contains(req_lower):
		return true
	var equip = player.get("player_equipment")
	if equip != null and equip.has_method("get_equipped_profile"):
		var profile = equip.call("get_equipped_profile", &"weapon")
		if profile != null:
			var prof_tags = profile.get("tags")
			if prof_tags is Array and prof_tags.has(required_tag):
				return true
	return false


func on_live_task_progress(
	task_id: StringName,
	work_done: float,
	remaining_work: float,
	target_node: Node2D = null
) -> void:
	if not active or work_done <= 0.0:
		return
	if assigned_task_id == &"" and task_id != &"":
		assigned_task_id = task_id
	if target_node != null and is_instance_valid(target_node):
		if assigned_task_label.is_empty() and target_node.has_method("get_clone_task_label"):
			assigned_task_label = String(target_node.call("get_clone_task_label"))
		var spot_rate := _extract_spot_hourly_work_rate(target_node)
		if spot_rate > 0.0:
			offscreen_work_rate_per_game_hour = spot_rate
	task_progress += work_done
	total_work_completed += work_done
	offscreen_work_remaining = maxf(remaining_work, 0.0)


func on_live_task_completed(task_id: StringName) -> void:
	if not active:
		return
	total_tasks_completed += 1
	var completed_progress := task_progress
	if assigned_task_id == task_id:
		assigned_task_id = &""
		assigned_task_label = ""
		offscreen_work_remaining = 0.0
	var snap := get_snapshot()
	clone_task_completed.emit(task_id, completed_progress, snap)
	clone_state_changed.emit(snap)


func update_live_clone_pose(clone: Node2D, world_pos: Vector2, is_facing_left: bool) -> void:
	if not active or clone == null or not is_instance_valid(clone):
		return
	if get_live_clone() != clone:
		return
	spawn_position = world_pos
	facing_left = is_facing_left


func reset_state(emit_changes: bool = false) -> void:
	var live := get_live_clone()
	if live != null:
		live.begin_disperse(true)
	_live_clone = null
	var was_active := active
	active = false
	home_scene_path = _get_configured_home_scene_path()
	spawn_position = Vector2.ZERO
	remaining_duration_game_hours = 0.0
	max_duration_game_hours = DEFAULT_DURATION_GAME_HOURS
	mana_reserve_cost = get_required_mana_reserve_cost()
	assigned_task_id = &""
	assigned_task_label = ""
	task_progress = 0.0
	last_known_scene = ""
	facing_left = false
	offscreen_work_remaining = 0.0
	offscreen_work_rate_per_game_hour = DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR
	pending_offscreen_work_by_spot.clear()
	total_work_completed = 0.0
	total_tasks_completed = 0
	clone_max_hp = DEFAULT_CLONE_MAX_HP
	clone_hp = DEFAULT_CLONE_MAX_HP
	learned_battle_move_ids = [DEFAULT_BATTLE_MOVE_ID]
	_pending_offscreen_xp_remainder = 0.0
	_swap_cooldown_remaining = 0.0
	_swap_cooldown_hud_accum = 0.0
	_sync_live_player_stats()
	if emit_changes and was_active:
		var snap := get_snapshot()
		clone_dismissed.emit(&"reset", snap)
		clone_state_changed.emit(snap)


func get_snapshot() -> Dictionary:
	var live := get_live_clone()
	var learned_strings: Array[String] = []
	for mid: StringName in get_learned_battle_move_ids():
		learned_strings.append(String(mid))
	return {
		"active": active,
		"is_live": live != null,
		"ai_state": live.get_ai_state_name() if live != null else (&"OFFSCREEN" if active else &"INACTIVE"),
		"in_combat": live.is_in_combat() if live != null else false,
		"clone_hp": live.get_current_health() if live != null else clone_hp,
		"clone_max_hp": live.get_max_health() if live != null else clone_max_hp,
		"learned_battle_move_ids": learned_strings,
		"home_scene_path": home_scene_path,
		"last_known_scene": last_known_scene,
		"spawn_position": spawn_position,
		"facing_left": facing_left,
		"remaining_duration_game_hours": remaining_duration_game_hours,
		"max_duration_game_hours": max_duration_game_hours,
		"duration_ratio": clampf(remaining_duration_game_hours / maxf(max_duration_game_hours, 0.001), 0.0, 1.0) if active else 0.0,
		"mana_reserve_cost": get_active_mana_reserve_cost(),
		"mana_reserve_slots": get_active_mana_reserve_slots(),
		"required_mana_slots": get_required_mana_slots(),
		"configured_mana_reserve_cost": mana_reserve_cost,
		"swap_unlocked": has_clone_swap_upgrade(),
		"swap_cooldown_remaining": get_swap_cooldown_remaining(),
		"assigned_task_id": assigned_task_id,
		"assigned_task_label": assigned_task_label,
		"task_progress": task_progress,
		"offscreen_work_remaining": offscreen_work_remaining,
		"total_work_completed": total_work_completed,
		"total_tasks_completed": total_tasks_completed,
		"covering_home": is_clone_covering_home(),
	}


func get_save_data() -> Dictionary:
	var live := get_live_clone()
	if live != null:
		spawn_position = live.global_position
		clone_hp = live.get_current_health()
		clone_max_hp = live.get_max_health()
	var saved_moves: Array[String] = []
	for mid: StringName in get_learned_battle_move_ids():
		saved_moves.append(String(mid))
	return {
		"version": 3,
		"active": active,
		"home_scene_path": home_scene_path,
		"last_known_scene": last_known_scene,
		"spawn_position": spawn_position,
		"facing_left": facing_left,
		"remaining_duration_game_hours": remaining_duration_game_hours,
		"max_duration_game_hours": max_duration_game_hours,
		"mana_reserve_cost": mana_reserve_cost,
		"mana_reserve_slots": get_active_mana_reserve_slots(),
		"clone_hp": clone_hp,
		"clone_max_hp": clone_max_hp,
		"learned_battle_move_ids": saved_moves,
		"assigned_task_id": String(assigned_task_id),
		"assigned_task_label": assigned_task_label,
		"task_progress": task_progress,
		"offscreen_work_remaining": offscreen_work_remaining,
		"offscreen_work_rate_per_game_hour": offscreen_work_rate_per_game_hour,
		"pending_offscreen_work_by_spot": pending_offscreen_work_by_spot.duplicate(true),
		"total_work_completed": total_work_completed,
		"total_tasks_completed": total_tasks_completed,
	}


func apply_save_data(data: Dictionary) -> void:
	if data.is_empty():
		reset_state(false)
		return
	_is_applying_save_data = true
	var existing := get_live_clone()
	if existing != null:
		existing.begin_disperse(true)
	_live_clone = null

	active = bool(data.get("active", false))
	home_scene_path = String(data.get("home_scene_path", _get_configured_home_scene_path())).strip_edges()
	last_known_scene = String(data.get("last_known_scene", "")).strip_edges()
	var saved_pos = data.get("spawn_position", Vector2.ZERO)
	if saved_pos is Vector2:
		spawn_position = saved_pos
	else:
		spawn_position = Vector2.ZERO
	facing_left = bool(data.get("facing_left", false))
	max_duration_game_hours = maxf(float(data.get("max_duration_game_hours", DEFAULT_DURATION_GAME_HOURS)), 0.1)
	remaining_duration_game_hours = clampf(float(data.get("remaining_duration_game_hours", 0.0)), 0.0, max_duration_game_hours)
	mana_reserve_cost = maxf(float(data.get("mana_reserve_cost", get_required_mana_reserve_cost())), 0.0)
	if active and has_clone_swap_upgrade() and mana_reserve_cost < get_required_mana_reserve_cost():
		mana_reserve_cost = get_required_mana_reserve_cost()
	assigned_task_id = StringName(String(data.get("assigned_task_id", "")).strip_edges())
	assigned_task_label = String(data.get("assigned_task_label", ""))
	task_progress = maxf(float(data.get("task_progress", 0.0)), 0.0)
	offscreen_work_remaining = maxf(float(data.get("offscreen_work_remaining", 0.0)), 0.0)
	offscreen_work_rate_per_game_hour = maxf(
		float(data.get("offscreen_work_rate_per_game_hour", DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR)),
		1.0
	)
	pending_offscreen_work_by_spot.clear()
	var saved_pending = data.get("pending_offscreen_work_by_spot", {})
	if saved_pending is Dictionary:
		for raw_k in saved_pending.keys():
			var amount := maxf(float(saved_pending[raw_k]), 0.0)
			if amount > 0.0:
				pending_offscreen_work_by_spot[String(raw_k)] = amount
	total_work_completed = maxf(float(data.get("total_work_completed", 0.0)), 0.0)
	total_tasks_completed = maxi(int(data.get("total_tasks_completed", 0)), 0)
	clone_max_hp = maxf(float(data.get("clone_max_hp", DEFAULT_CLONE_MAX_HP)), 1.0)
	clone_hp = clampf(float(data.get("clone_hp", clone_max_hp)), 0.0, clone_max_hp)
	learned_battle_move_ids.clear()
	var saved_moves = data.get("learned_battle_move_ids", [String(DEFAULT_BATTLE_MOVE_ID)])
	if saved_moves is Array:
		for raw_move in saved_moves:
			var mid := StringName(String(raw_move).strip_edges())
			if mid != &"" and not learned_battle_move_ids.has(mid):
				learned_battle_move_ids.append(mid)
	_ensure_default_battle_move()
	_pending_offscreen_xp_remainder = 0.0
	_swap_cooldown_remaining = 0.0
	_swap_cooldown_hud_accum = 0.0
	if active and (remaining_duration_game_hours <= 0.0 or clone_hp <= 0.0):
		active = false
	_is_applying_save_data = false
	_sync_live_player_stats()
	clone_state_changed.emit(get_snapshot())


func _step_offscreen_task(game_hours: float) -> void:
	if game_hours <= 0.0:
		return
	if assigned_task_id == &"" and offscreen_work_remaining <= 0.0:
		return
	var target_remaining := offscreen_work_remaining
	if target_remaining <= 0.0 and assigned_task_id != &"":
		target_remaining = 100.0
		offscreen_work_remaining = target_remaining

	var work_delta := minf(offscreen_work_rate_per_game_hour * game_hours, target_remaining)
	if work_delta <= 0.0:
		return

	task_progress += work_delta
	total_work_completed += work_delta
	offscreen_work_remaining = maxf(offscreen_work_remaining - work_delta, 0.0)

	var task_key := String(assigned_task_id)
	if not task_key.is_empty():
		pending_offscreen_work_by_spot[task_key] = float(pending_offscreen_work_by_spot.get(task_key, 0.0)) + work_delta

	_award_offscreen_work_xp(work_delta, assigned_task_id)

	if offscreen_work_remaining <= 0.001:
		var completed_id := assigned_task_id
		var completed_progress := task_progress
		total_tasks_completed += 1
		assigned_task_id = &""
		assigned_task_label = ""
		offscreen_work_remaining = 0.0
		clone_task_completed.emit(completed_id, completed_progress, get_snapshot())


func _award_offscreen_work_xp(work_delta: float, task_id: StringName) -> void:
	if work_delta <= 0.0:
		return
	_pending_offscreen_xp_remainder += work_delta * DEFAULT_WORK_XP_PER_WORK_UNIT
	var xp_to_award := int(floor(_pending_offscreen_xp_remainder))
	if xp_to_award <= 0:
		return
	_pending_offscreen_xp_remainder -= float(xp_to_award)
	var progression := get_node_or_null(PROGRESSION_PATH)
	if progression != null and progression.has_method("add_skill_xp"):
		progression.call("add_skill_xp", ProgressionIds.DOMAIN_WORK, xp_to_award, &"clone_offscreen_work", {
			"task_id": String(task_id),
			"work_done": work_delta,
		})


func _apply_pending_offscreen_work_to_scene() -> void:
	if pending_offscreen_work_by_spot.is_empty() or not is_inside_tree():
		return
	var applied_keys: Array[String] = []
	for group_name in ["clone_task_target", "npc_work_spot"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node == null or not is_instance_valid(node):
				continue
			var spot_key := _resolve_node_task_key(node)
			if spot_key.is_empty() or not pending_offscreen_work_by_spot.has(spot_key):
				continue
			var amount := maxf(float(pending_offscreen_work_by_spot[spot_key]), 0.0)
			if amount > 0.0 and node.has_method("apply_work_needed_delta"):
				node.call("apply_work_needed_delta", -amount)
			applied_keys.append(spot_key)
	for key in applied_keys:
		pending_offscreen_work_by_spot.erase(key)


func _connect_external_systems() -> void:
	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader != null and scene_loader.has_signal(&"scene_load_finished"):
		var cb := Callable(self, "_on_scene_load_finished")
		if not scene_loader.is_connected(&"scene_load_finished", cb):
			scene_loader.connect(&"scene_load_finished", cb)
	var progression := get_node_or_null(PROGRESSION_PATH)
	if progression != null:
		if progression.has_signal(&"ability_unlocked"):
			var unlock_cb := Callable(self, "_on_progression_ability_unlocked")
			if not progression.is_connected(&"ability_unlocked", unlock_cb):
				progression.connect(&"ability_unlocked", unlock_cb)
		if progression.has_signal(&"progression_restored"):
			var restore_cb := Callable(self, "_on_progression_restored")
			if not progression.is_connected(&"progression_restored", restore_cb):
				progression.connect(&"progression_restored", restore_cb)


func _disconnect_external_systems() -> void:
	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader != null and scene_loader.has_signal(&"scene_load_finished"):
		var cb := Callable(self, "_on_scene_load_finished")
		if scene_loader.is_connected(&"scene_load_finished", cb):
			scene_loader.disconnect(&"scene_load_finished", cb)
	var progression := get_node_or_null(PROGRESSION_PATH)
	if progression != null:
		if progression.has_signal(&"ability_unlocked"):
			var unlock_cb := Callable(self, "_on_progression_ability_unlocked")
			if progression.is_connected(&"ability_unlocked", unlock_cb):
				progression.disconnect(&"ability_unlocked", unlock_cb)
		if progression.has_signal(&"progression_restored"):
			var restore_cb := Callable(self, "_on_progression_restored")
			if progression.is_connected(&"progression_restored", restore_cb):
				progression.disconnect(&"progression_restored", restore_cb)


func _on_progression_ability_unlocked(ability_id: StringName, _definition: Resource) -> void:
	if ability_id == ProgressionIds.ABILITY_CLONE_SWAP:
		sync_mana_reservation_with_progression(true)


func _on_progression_restored() -> void:
	if _is_applying_save_data:
		return
	sync_mana_reservation_with_progression(false)


func _on_scene_load_finished(success: bool, scene_path: String) -> void:
	if not success:
		return
	_on_active_scene_changed(scene_path.strip_edges())


func _on_active_scene_changed(next_scene_key: String) -> void:
	_last_observed_scene_key = next_scene_key
	if not active:
		return
	if _is_in_clone_scene(next_scene_key):
		call_deferred("sync_live_clone_for_current_scene", false)
	else:
		# Clone stays active off-screen; if the live instance was on a previous scene it will free with that scene.
		var live := get_live_clone()
		if live != null:
			spawn_position = live.global_position
			var current := get_tree().current_scene
			if current == null or not current.is_ancestor_of(live):
				_live_clone = null
		clone_state_changed.emit(get_snapshot())


func _is_in_clone_scene(observed_scene_key: String) -> bool:
	if last_known_scene.is_empty():
		return false
	return observed_scene_key == last_known_scene


func _resolve_current_scene_key() -> String:
	if not is_inside_tree():
		return ""
	var current := get_tree().current_scene
	if current == null or not is_instance_valid(current):
		return ""
	if not current.scene_file_path.is_empty():
		return current.scene_file_path.strip_edges()
	if current.has_meta(&"clone_scene_path"):
		return String(current.get_meta(&"clone_scene_path")).strip_edges()
	return "__node__:%d" % current.get_instance_id()


func _get_spawn_parent() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().current_scene


func _is_home_scene_path(scene_path: String) -> bool:
	var cleaned := scene_path.strip_edges()
	if cleaned.is_empty():
		return false
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	if mother_care != null and mother_care.has_method("get_config"):
		var cfg = mother_care.call("get_config")
		if cfg != null:
			if cleaned == String(cfg.get("home_scene_path")).strip_edges():
				return true
			if cfg.has_method("resolve_zone_for_scene"):
				var resolved := StringName(cfg.call("resolve_zone_for_scene", cleaned, null))
				if resolved == &"home":
					return true
	var lower := cleaned.to_lower()
	return cleaned == DEFAULT_HOME_SCENE_PATH or lower.contains("home") or lower.contains("bedroom") or lower.contains("house")


func _get_configured_home_scene_path() -> String:
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	if mother_care != null and mother_care.has_method("get_config"):
		var cfg = mother_care.call("get_config")
		if cfg != null:
			var configured := String(cfg.get("home_scene_path")).strip_edges()
			if not configured.is_empty():
				return configured
	return DEFAULT_HOME_SCENE_PATH


func _is_world_clock_advancing() -> bool:
	var clock := get_node_or_null(WORLD_TIME_PATH)
	if clock == null:
		return false
	if clock.has_method("is_clock_advancing"):
		return bool(clock.call("is_clock_advancing"))
	return true


func _real_seconds_to_game_hours(delta_seconds: float) -> float:
	var clock := get_node_or_null(WORLD_TIME_PATH)
	if clock == null:
		return 0.0
	var real_seconds_per_day = clock.get("real_seconds_per_day")
	if (typeof(real_seconds_per_day) == TYPE_FLOAT or typeof(real_seconds_per_day) == TYPE_INT) and float(real_seconds_per_day) > 0.0:
		return (maxf(delta_seconds, 0.0) / float(real_seconds_per_day)) * 24.0
	return 0.0


func _find_live_player() -> Node2D:
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group("player"):
		var node_2d := node as Node2D
		if node_2d != null and is_instance_valid(node_2d) and node_2d.is_inside_tree():
			return node_2d
	return null


func _resolve_player_facing_left(player: Node2D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var sprite = player.get("sprite_2d")
	if sprite is Sprite2D:
		return (sprite as Sprite2D).flip_h
	return false


func _sync_live_player_stats(player: Node2D = null) -> void:
	var resolved := player if player != null and is_instance_valid(player) else _find_live_player()
	if resolved != null and resolved.has_method("sync_stats_to_hud"):
		resolved.call("sync_stats_to_hud")


func _find_nearby_clone_task(origin: Vector2, max_distance: float) -> Node2D:
	if not is_inside_tree():
		return null
	var best: Node2D = null
	var best_dist := max_distance
	for group_name in ["clone_task_target", "npc_work_spot"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var node_2d := node as Node2D
			if node_2d == null or not is_instance_valid(node_2d):
				continue
			if node_2d.has_method("can_clone_perform") and not bool(node_2d.call("can_clone_perform", null)):
				continue
			var d := origin.distance_to(node_2d.global_position)
			if d <= best_dist:
				best_dist = d
				best = node_2d
	return best


func _record_task_metadata_from_node(target: Node2D) -> void:
	assigned_task_id = StringName(_resolve_node_task_key(target))
	if target.has_method("get_clone_task_label"):
		assigned_task_label = String(target.call("get_clone_task_label"))
	else:
		assigned_task_label = String(assigned_task_id).replace("_", " ").capitalize()
	if target.has_method("get_work_needed"):
		offscreen_work_remaining = maxf(float(target.call("get_work_needed")), 0.0)
	else:
		offscreen_work_remaining = 100.0
	var rate := _extract_spot_hourly_work_rate(target)
	offscreen_work_rate_per_game_hour = rate if rate > 0.0 else DEFAULT_OFFSCREEN_WORK_RATE_PER_GAME_HOUR


func _resolve_node_task_key(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.has_method("get_clone_task_id"):
		var id := String(node.call("get_clone_task_id")).strip_edges()
		if not id.is_empty():
			return id
	var raw_spot_id = node.get("spot_id")
	if raw_spot_id != null and not String(raw_spot_id).strip_edges().is_empty():
		return String(raw_spot_id).strip_edges()
	return String(node.name)


func _extract_spot_hourly_work_rate(node: Node) -> float:
	if node == null or not is_instance_valid(node):
		return -1.0
	if node.has_method("get_full_work_game_hours") and node.has_method("get_work_needed_capacity"):
		var hours := float(node.call("get_full_work_game_hours"))
		var cap := float(node.call("get_work_needed_capacity"))
		if hours > 0.0 and cap > 0.0:
			return cap / hours
	return -1.0


func _is_dialogue_active() -> bool:
	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	return (
		dialogue != null
		and dialogue.has_method("is_dialogue_active")
		and bool(dialogue.call("is_dialogue_active"))
	)


func _is_scene_transition_in_progress() -> bool:
	var scene_loader := get_node_or_null(SCENE_LOADER_PATH)
	if scene_loader == null:
		return false
	if scene_loader.has_method("is_scene_transition_in_progress"):
		return bool(scene_loader.call("is_scene_transition_in_progress"))
	return bool(scene_loader.get("loading_in_progress"))


func _find_curfew_blocking_controller(from_pos: Vector2, to_pos: Vector2) -> Node:
	if not is_inside_tree():
		return null
	var current_scene_root := get_tree().current_scene
	for node in get_tree().get_nodes_in_group("bedroom_curfew_door_controller"):
		if node == null or not is_instance_valid(node):
			continue
		if current_scene_root != null and not current_scene_root.is_ancestor_of(node):
			continue
		if node.has_method("would_teleport_bypass_curfew_lock") and bool(node.call("would_teleport_bypass_curfew_lock", from_pos, to_pos)):
			return node
	return null


func _resolve_safe_swap_position(actor: Node2D, desired_pos: Vector2, exclude_nodes: Array = []) -> Dictionary:
	if actor == null or not is_instance_valid(actor) or not actor.is_inside_tree():
		return {"safe": true, "position": desired_pos}
	var world_2d := actor.get_world_2d()
	if world_2d == null:
		return {"safe": true, "position": desired_pos}
	var space := world_2d.direct_space_state
	if space == null:
		return {"safe": true, "position": desired_pos}

	var exclude_rids: Array[RID] = []
	for node_var in exclude_nodes:
		if node_var is CollisionObject2D and is_instance_valid(node_var):
			exclude_rids.append((node_var as CollisionObject2D).get_rid())

	var capsule := CapsuleShape2D.new()
	capsule.radius = SWAP_TEST_CAPSULE_RADIUS
	capsule.height = SWAP_TEST_CAPSULE_HEIGHT

	for offset: Vector2 in SWAP_CLEARANCE_OFFSETS:
		var candidate := desired_pos + offset
		if not _is_capsule_clear_of_terrain(space, capsule, candidate, exclude_rids):
			continue
		# Gentle downward snap onto nearby floor/platform so swapped actor never hovers awkwardly.
		var ray_from := candidate + Vector2(0.0, -4.0)
		var ray_to := candidate + Vector2(0.0, SWAP_FLOOR_SNAP_DISTANCE)
		var ray := PhysicsRayQueryParameters2D.create(ray_from, ray_to, SWAP_FLOOR_SNAP_MASK)
		ray.exclude = exclude_rids
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			var snapped_pos := Vector2(candidate.x, float(hit["position"].y))
			if _is_capsule_clear_of_terrain(space, capsule, snapped_pos, exclude_rids):
				candidate = snapped_pos
		return {"safe": true, "position": candidate}

	return {"safe": false, "position": desired_pos}


func _is_capsule_clear_of_terrain(
	space: PhysicsDirectSpaceState2D,
	capsule: CapsuleShape2D,
	feet_pos: Vector2,
	exclude_rids: Array[RID]
) -> bool:
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = capsule
	params.transform = Transform2D(0.0, feet_pos + SWAP_TEST_CAPSULE_CENTER_OFFSET)
	params.collision_mask = SWAP_TERRAIN_COLLISION_MASK
	params.exclude = exclude_rids
	params.collide_with_areas = false
	params.collide_with_bodies = true
	return space.intersect_shape(params, 1).is_empty()


func _present_swap_rejection_feedback(
	player: Node2D,
	reason: StringName,
	message: String,
	blocker_controller: Variant = null
) -> void:
	if reason == &"different_scene" or reason == &"curfew_bedroom_lock" or reason == &"unsafe_destination":
		if player != null and is_instance_valid(player):
			var host := _get_spawn_parent()
			if host != null:
				CloneSwapVfx.spawn_fizzle_effect(host, player.global_position)
			_play_player_swap_pulse(player, false)
			if not message.is_empty():
				FloatingPlayerFeedback.show(
					player,
					message,
					Vector2(0.0, -142.0),
					Vector2(270.0, 32.0),
					Color(1.0, 0.62, 0.66, 1.0),
					1.35,
					0.45,
					28.0
				)
		if reason == &"curfew_bedroom_lock" and blocker_controller is Object and is_instance_valid(blocker_controller):
			if blocker_controller.has_method("bump_curfew_cue"):
				blocker_controller.call("bump_curfew_cue")
		if reason == &"different_scene" or reason == &"curfew_bedroom_lock":
			_show_hud_notice("CLONE SWAP BLOCKED", message, Color(0.96, 0.52, 0.56, 1.0), 2.4)
	elif reason == &"cooldown" or reason == &"no_active_clone":
		if player != null and is_instance_valid(player) and not message.is_empty():
			FloatingPlayerFeedback.show(
				player,
				message,
				Vector2(0.0, -138.0),
				Vector2(230.0, 28.0),
				Color(0.68, 0.88, 1.0, 1.0),
				0.85,
				0.20,
				22.0
			)


func _play_player_swap_pulse(player: Node2D, succeeded: bool) -> void:
	if player == null or not is_instance_valid(player):
		return
	var palette = player.get("palette_controller")
	if palette == null and player.has_method("get_palette_controller"):
		palette = player.call("get_palette_controller")
	if palette != null and is_instance_valid(palette):
		if succeeded:
			if palette.has_method("pulse_element_tint"):
				palette.call("pulse_element_tint", Color(0.38, 0.92, 1.0, 1.0), 0.82, 0.05, 0.28)
			if palette.has_method("trigger_shimmer_sweep"):
				palette.call("trigger_shimmer_sweep", 0.88, 0.42, 5.4)
		else:
			if palette.has_method("pulse_element_tint"):
				palette.call("pulse_element_tint", Color(0.95, 0.44, 0.52, 1.0), 0.56, 0.05, 0.22)


func _show_hud_notice(heading: String, detail: String, accent: Color, duration: float = 2.8) -> void:
	var hud := get_node_or_null(PLAYER_HUD_PATH)
	if hud != null and hud.has_method("show_progression_notice"):
		hud.call("show_progression_notice", heading, detail, accent, duration)
