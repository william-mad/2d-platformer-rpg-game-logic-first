class_name MotherCareConfig
extends Resource

## Data-driven configuration for the standalone "Nurturing Mother" Anxiety &
## Curfew system. Kept strictly decoupled from the generic social NPC planner.

const TIER_CALM: StringName = &"CALM"
const TIER_CONCERNED: StringName = &"CONCERNED"
const TIER_WORRIED: StringName = &"WORRIED"
const TIER_SEARCHING: StringName = &"SEARCHING"

const ZONE_HOME: StringName = &"home"
const ZONE_VILLAGE_SAFE: StringName = &"village_safe"
const ZONE_OUTSKIRTS: StringName = &"outskirts"
const ZONE_DANGER: StringName = &"danger"

@export_group("Anxiety Meter")
@export_range(0.0, 100.0, 0.5) var min_anxiety: float = 0.0
@export_range(1.0, 100.0, 0.5) var max_anxiety: float = 100.0
@export_range(1.0, 99.0, 0.5) var concerned_threshold: float = 30.0
@export_range(1.0, 99.0, 0.5) var worried_threshold: float = 60.0
@export_range(1.0, 100.0, 0.5) var searching_threshold: float = 85.0
@export_range(0.0, 15.0, 0.5) var tier_hysteresis: float = 4.0

@export_group("Zone Risk Profiles")
## Fallback zone used when a scene does not match any explicit path/tag rule.
@export var default_zone_id: StringName = &"village_safe"
## Anxiety change per in-game hour by zone id (negative = calming, positive = rising).
@export var zone_risk_rates: Dictionary = {
	"home": -42.0,
	"village_safe": 18.0,
	"outskirts": 42.0,
	"danger": 75.0,
}
## Human-readable short labels for HUD and diagnostics.
@export var zone_labels: Dictionary = {
	"home": "Home",
	"village_safe": "Village",
	"outskirts": "Outskirts",
	"danger": "Danger",
}
## Exact scene path -> zone id overrides.
@export var scene_zone_overrides: Dictionary = {
	"res://scenes/testscenes/realhometest.tscn": "home",
	"res://scenes/testscenes/mom_bedroom.tscn": "home",
	"res://scenes/testscenes/realtest1.tscn": "village_safe",
	"res://scenes/testscenes/realtest2.tscn": "village_safe",
	"res://scenes/testscenes/path_to_jungle.tscn": "outskirts",
	"res://scenes/levels/procedural_expedition.tscn": "outskirts",
}
## Case-insensitive substring fallback rules matched against the scene path.
@export var scene_path_keyword_zones: Dictionary = {
	"home": "home",
	"bedroom": "home",
	"house": "home",
	"jungle": "outskirts",
	"expedition": "outskirts",
	"forest": "outskirts",
	"woods": "outskirts",
	"cave": "danger",
	"dungeon": "danger",
	"boss": "danger",
	"combat": "danger",
}
## Menu/intro scenes where anxiety and curfew do not tick or present notices.
@export var excluded_scene_paths: PackedStringArray = PackedStringArray([
	"res://scenes/levels/title_screen.tscn",
	"res://scenes/levels/start_game_intro.tscn",
	"res://scenes/levels/intro_walk_interlude.tscn",
	"res://scenes/ui/ui_theme_showcase.tscn",
])
## Seconds after combat damage involving the player where risk escalates to danger.
@export_range(0.5, 60.0, 0.5, "suffix:s") var combat_danger_duration_seconds: float = 8.0
## Distance in pixels within which live hostile enemies outside home elevate risk to danger.
@export_range(0.0, 1024.0, 8.0, "suffix:px") var hostile_enemy_proximity_distance: float = 280.0

@export_group("Time-of-Day Multipliers")
@export_range(0.1, 5.0, 0.05) var day_multiplier: float = 1.0
@export_range(0.0, 24.0, 0.25, "suffix:h") var evening_start_hour: float = 18.0
@export_range(0.1, 6.0, 0.05) var evening_multiplier: float = 1.8
@export_range(0.0, 24.0, 0.25, "suffix:h") var late_evening_start_hour: float = 20.0
@export_range(0.1, 6.0, 0.05) var late_evening_multiplier: float = 2.6
@export_range(0.1, 8.0, 0.05) var curfew_outside_multiplier: float = 5.0

@export_group("Mom Presence & Search")
@export var mom_npc_id: StringName = &"mom"
@export var mom_scene_path: String = "res://scenes/creatures/mom_npc.tscn"
@export_range(32.0, 640.0, 8.0, "suffix:px") var near_mom_distance: float = 220.0
@export_range(32.0, 320.0, 8.0, "suffix:px") var search_reunion_distance: float = 150.0
@export_range(-200.0, 0.0, 1.0) var near_mom_calm_rate_per_game_hour: float = -72.0
## Immediate anxiety drop when stepping into Mom's relax radius (when not being scolded/searched).
@export_range(0.0, 100.0, 1.0) var relax_radius_enter_calm_amount: float = 18.0
## Continuous real-time anxiety reduction per second while standing inside Mom's relax radius.
@export_range(0.0, 100.0, 0.5, "suffix:/s") var relax_radius_calm_per_real_second: float = 16.0
## Anxiety threshold at which Mom breaks into a full sprint chasing the player.
@export_range(50.0, 100.0, 1.0) var chase_run_anxiety_threshold: float = 100.0
## Horizontal sprint speed (px/s) when Mom runs after the player at max anxiety (above run_enter_speed = 200).
@export_range(120.0, 420.0, 5.0, "suffix:px/s") var chase_run_speed: float = 235.0
@export_range(0.0, 100.0, 1.0) var talk_with_mom_calm_amount: float = 30.0
@export_range(0.0, 100.0, 1.0) var search_reunion_target_anxiety: float = 15.0
@export_range(0.0, 100.0, 1.0) var sleep_reset_anxiety: float = 0.0
@export_range(0.0, 12.0, 0.1, "suffix:h") var search_cooldown_game_hours: float = 1.0
@export_range(0.0, 4.0, 0.05, "suffix:h") var curfew_warning_cooldown_game_hours: float = 0.25
@export_range(0.0, 100.0, 1.0) var curfew_warning_post_anxiety: float = 58.0

@export_group("Piggyback Return Home")
## When true, catching the player outside home at or above piggyback_anxiety_threshold
## has Mom carry them piggyback for a few seconds, fade out, and drop them in front of the house.
@export var piggyback_on_max_anxiety_enabled: bool = true
## Minimum anxiety reached during Mom's search to trigger non-curfew piggyback home
## (defaults to searching_threshold = 85 so natural outdoor catches don't miss piggyback before hitting 100).
@export_range(50.0, 100.0, 1.0) var piggyback_anxiety_threshold: float = 85.0
## When true, catching the player past curfew (before forced morning sleep) has Mom
## carry them piggyback for a few seconds and fade out before waking up in the morning.
@export var piggyback_on_curfew_enabled: bool = true
@export_range(60.0, 260.0, 5.0, "suffix:px/s") var piggyback_walk_speed: float = 135.0
## Real seconds Mom visibly carries the player piggyback on non-curfew max-anxiety catch
## before fading out to the house-front drop-off.
@export_range(0.5, 15.0, 0.25, "suffix:s") var piggyback_outside_walk_seconds: float = 2.2
## Real seconds Mom visibly carries the player piggyback on curfew catch before
## fading out to wake up in the morning.
@export_range(0.5, 15.0, 0.25, "suffix:s") var piggyback_curfew_walk_seconds: float = 2.2
## Destination scene for non-curfew piggyback fade-in (default: realtest1 in front of the house).
@export var piggyback_dropoff_scene_path: String = "res://scenes/testscenes/realtest1.tscn"
## Spawn marker ID used when transitioning to piggyback_dropoff_scene_path.
@export var piggyback_dropoff_spawn_id: StringName = &"from_realhometest"
## Optional placement override for non-curfew piggyback fade-in. When false, drops off
## at RealHomeDoor / PlayerSpawnFromHome in front of the house.
@export var piggyback_use_custom_dropoff_placement: bool = false
@export var piggyback_custom_dropoff_position: Vector2 = Vector2(-318.0, 384.0)
## Optional placement override for curfew piggyback morning wake-up. When false, wakes up
## in the player's bedroom bed inside home_scene_path.
@export var piggyback_curfew_use_custom_placement: bool = false
@export var piggyback_curfew_wake_scene_path: String = "res://scenes/testscenes/realhometest.tscn"
@export var piggyback_curfew_wake_position: Vector2 = Vector2(-916.0, 368.0)

@export_group("Hiding From Mom")
## If Mom is within this distance (and facing or standing still) when the player dives into a
## hiding spot, she saw it happen and the hide does not fool her.
@export_range(0.0, 640.0, 8.0, "suffix:px") var hide_spotted_distance: float = 240.0
## Real seconds Mom spends searching around the last-seen spot before she loses track.
@export_range(0.5, 30.0, 0.25, "suffix:s") var hide_lose_track_seconds: float = 5.0
## Horizontal distance from the last-seen spot that counts as "Mom searching the area".
@export_range(16.0, 480.0, 8.0, "suffix:px") var hide_search_radius: float = 180.0
## How far left/right of the last-seen spot Mom paces while looking for a hidden player.
@export_range(32.0, 480.0, 8.0, "suffix:px") var hide_search_pace_distance: float = 150.0
## Game hours before Mom sets out searching again after losing track of a hidden player.
@export_range(0.0, 12.0, 0.05, "suffix:h") var hide_lost_track_cooldown_game_hours: float = 0.5

@export_group("Curfew & Bedtime")
@export_range(0.0, 24.0, 0.25, "suffix:h") var curfew_start_hour: float = 22.0
@export_range(0.0, 24.0, 0.25, "suffix:h") var curfew_first_warning_hour: float = 23.0
@export_range(0.0, 24.0, 0.25, "suffix:h") var curfew_end_hour: float = 6.0
@export_range(0.0, 24.0, 0.25, "suffix:h") var late_night_sleep_hour: float = 23.5
## Continuous real-time awake seconds past late_night_sleep_hour before drowsiness triggers.
@export_range(0.0, 30.0, 0.1, "suffix:s") var drowsiness_grace_seconds: float = 1.8
## Brief visible beat in the bedroom after teleporting before fading out to sleep.
@export_range(0.0, 3.0, 0.05, "suffix:s") var teleport_sleep_beat_seconds: float = 0.35
@export var home_scene_path: String = "res://scenes/testscenes/realhometest.tscn"
@export var bedroom_spawn_id: StringName = &"curfew_bed"
@export var bedroom_door_id: StringName = &"bedroom_classroom"
@export var bedroom_door_x: float = -561.5
## Whether the bedroom lies on the negative-X side of the bedroom interior door.
@export var bedroom_is_negative_x: bool = true

@export_group("Mana Clone Cover")
## By default, a Mana Clone cannot fool Mom past the 22:00 curfew; toggle to tune or upgrade later.
@export var clone_fools_mom_past_curfew: bool = false
## Anxiety change per in-game hour while an active Mana Clone is covering Mom at home.
@export_range(-200.0, 0.0, 1.0) var clone_cover_calm_rate_per_game_hour: float = -42.0
## Immediate anxiety bump when the Mana Clone disperses while the player is still outside home.
@export_range(0.0, 100.0, 1.0) var clone_expired_outside_worry_bump: float = 20.0

@export_group("Narrative & Presentation")
@export var mom_profile: Resource
@export var search_checkin_dialogue: Resource
@export var bedtime_reminder_dialogue: Resource
@export var curfew_door_blocked_dialogue: Resource
@export var late_night_drowsy_dialogue: Resource
@export var curfew_first_warning_dialogue: Resource
@export var curfew_second_catch_dialogue: Resource


func is_scene_excluded(scene_path: String) -> bool:
	var normalized := scene_path.strip_edges()
	if normalized.is_empty():
		return false
	for excluded in excluded_scene_paths:
		if normalized == String(excluded).strip_edges():
			return true
	return false


func resolve_zone_for_scene(scene_path: String, scene_node: Node = null) -> StringName:
	if scene_node != null and is_instance_valid(scene_node):
		if scene_node.has_meta(&"mother_care_zone"):
			var meta_zone := StringName(String(scene_node.get_meta(&"mother_care_zone")).strip_edges())
			if meta_zone != &"":
				return meta_zone
		for group_name in scene_node.get_groups():
			var group_text := String(group_name)
			if group_text.begins_with("mother_care_zone:"):
				var tagged := StringName(group_text.substr("mother_care_zone:".length()).strip_edges())
				if tagged != &"":
					return tagged

	var normalized := scene_path.strip_edges()
	if not normalized.is_empty():
		if scene_zone_overrides.has(normalized):
			var override_zone := StringName(String(scene_zone_overrides[normalized]).strip_edges())
			if override_zone != &"":
				return override_zone
		var lowered := normalized.to_lower()
		for keyword_key in scene_path_keyword_zones.keys():
			var keyword := String(keyword_key).strip_edges().to_lower()
			if not keyword.is_empty() and lowered.find(keyword) != -1:
				var matched_zone := StringName(String(scene_path_keyword_zones[keyword_key]).strip_edges())
				if matched_zone != &"":
					return matched_zone

	return default_zone_id if default_zone_id != &"" else ZONE_VILLAGE_SAFE


func get_zone_base_rate(zone_id: StringName) -> float:
	var key := String(zone_id)
	if zone_risk_rates.has(key):
		return float(zone_risk_rates[key])
	if zone_risk_rates.has(zone_id):
		return float(zone_risk_rates[zone_id])
	return float(zone_risk_rates.get(String(default_zone_id), 4.5))


func get_zone_label(zone_id: StringName) -> String:
	var key := String(zone_id)
	if zone_labels.has(key):
		return String(zone_labels[key])
	if zone_labels.has(zone_id):
		return String(zone_labels[zone_id])
	return key.replace("_", " ").capitalize()


func is_curfew_hour(hour: float) -> bool:
	var normalized := fposmod(hour, 24.0)
	var start_hour := fposmod(curfew_start_hour, 24.0)
	var end_hour := fposmod(curfew_end_hour, 24.0)
	if is_equal_approx(start_hour, end_hour):
		return false
	if start_hour > end_hour:
		return normalized >= start_hour or normalized < end_hour
	return normalized >= start_hour and normalized < end_hour


func is_curfew_first_warning_hour(hour: float) -> bool:
	if not is_curfew_hour(hour):
		return false
	var start_hour := fposmod(curfew_start_hour, 24.0)
	var normalized := fposmod(hour, 24.0)
	var warning_hour := fposmod(curfew_first_warning_hour, 24.0)
	var elapsed_since_curfew := fposmod(normalized - start_hour, 24.0)
	var warning_offset := fposmod(warning_hour - start_hour, 24.0)
	return elapsed_since_curfew >= warning_offset


func is_late_night_drowsy_hour(hour: float) -> bool:
	if not is_curfew_hour(hour):
		return false
	var start_hour := fposmod(curfew_start_hour, 24.0)
	var normalized := fposmod(hour, 24.0)
	var drowsy_hour := fposmod(late_night_sleep_hour, 24.0)
	var elapsed_since_curfew := fposmod(normalized - start_hour, 24.0)
	var drowsy_offset := fposmod(drowsy_hour - start_hour, 24.0)
	return elapsed_since_curfew >= drowsy_offset


func get_time_multiplier(hour: float, zone_id: StringName) -> float:
	if zone_id == ZONE_HOME:
		return 1.0
	if is_curfew_hour(hour):
		return maxf(curfew_outside_multiplier, 0.1)
	var normalized := fposmod(hour, 24.0)
	if normalized >= late_evening_start_hour:
		return maxf(late_evening_multiplier, 0.1)
	if normalized >= evening_start_hour:
		return maxf(evening_multiplier, 0.1)
	return maxf(day_multiplier, 0.1)


func compute_tier(anxiety_value: float, current_tier: StringName = &"") -> StringName:
	var clamped := clampf(anxiety_value, min_anxiety, max_anxiety)
	var hysteresis := maxf(tier_hysteresis, 0.0)

	if clamped >= searching_threshold:
		return TIER_SEARCHING
	if current_tier == TIER_SEARCHING and clamped >= maxf(searching_threshold - hysteresis, worried_threshold):
		return TIER_SEARCHING

	if clamped >= worried_threshold:
		return TIER_WORRIED
	if current_tier == TIER_WORRIED and clamped >= maxf(worried_threshold - hysteresis, concerned_threshold):
		return TIER_WORRIED

	if clamped >= concerned_threshold:
		return TIER_CONCERNED
	if current_tier == TIER_CONCERNED and clamped >= maxf(concerned_threshold - hysteresis, min_anxiety):
		return TIER_CONCERNED

	return TIER_CALM


static func get_tier_rank(tier: StringName) -> int:
	match tier:
		TIER_CONCERNED:
			return 1
		TIER_WORRIED:
			return 2
		TIER_SEARCHING:
			return 3
		_:
			return 0
