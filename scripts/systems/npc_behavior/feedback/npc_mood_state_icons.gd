class_name NpcMoodStateIcons extends RefCounted

## Central registry for pixel-art mood/state UI icon frames, emote bubble backdrops,
## unshaded material sharing, and character head-anchor layout calculations.

const FRAME_STYLE_BUBBLE: StringName = &"bubble"
const FRAME_STYLE_SQUARE: StringName = &"square"

const BUBBLE_NEUTRAL: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/bubble_neutral.png"
)
const BUBBLE_ALERT: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/bubble_alert.png"
)
const BUBBLE_CALM: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/bubble_calm.png"
)
const BUBBLE_SOCIAL: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/bubble_social.png"
)
const SQUARE_NEUTRAL: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/square_neutral.png"
)
const SQUARE_ALERT: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/square_alert.png"
)
const SQUARE_CALM: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/square_calm.png"
)
const SQUARE_SOCIAL: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/square_social.png"
)

const ICON_ANGER_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/anger_1.png"
)
const ICON_ANGER_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/anger_2.png"
)
const ICON_FIGHTING_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/fighting_1.png"
)
const ICON_FIGHTING_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/fighting_2.png"
)
const ICON_TALKING_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/talking_1.png"
)
const ICON_TALKING_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/talking_2.png"
)
const ICON_TALKING_3: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/talking_3.png"
)
const ICON_TALKING_APPROACH_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/talking_approach_1.png"
)
const ICON_TALKING_APPROACH_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/talking_approach_2.png"
)
const ICON_TALKING_APPROACH_3: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/talking_approach_3.png"
)
const ICON_SLEEP_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/sleep_1.png"
)
const ICON_SLEEP_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/sleep_2.png"
)
const ICON_SLEEP_3: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/sleep_3.png"
)
const ICON_SLEEPY_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/sleepy_1.png"
)
const ICON_SLEEPY_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/sleepy_2.png"
)
const ICON_REST_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/rest_1.png"
)
const ICON_REST_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/rest_2.png"
)
const ICON_HUNGER_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/hunger_1.png"
)
const ICON_HUNGER_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/hunger_2.png"
)
const ICON_EATING_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/eating_1.png"
)
const ICON_EATING_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/eating_2.png"
)
const ICON_TIRED_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/tired_1.png"
)
const ICON_TIRED_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/tired_2.png"
)
const ICON_WORK_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/work_1.png"
)
const ICON_WORK_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/work_2.png"
)
const ICON_RECREATION_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/recreation_1.png"
)
const ICON_RECREATION_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/recreation_2.png"
)
const ICON_BORED_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/bored_1.png"
)
const ICON_BORED_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/bored_2.png"
)
const ICON_SOCIAL_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/social_1.png"
)
const ICON_SOCIAL_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/social_2.png"
)
const ICON_FEAR_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/fear_1.png"
)
const ICON_FEAR_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/fear_2.png"
)
const ICON_EMERGENCY_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/emergency_1.png"
)
const ICON_EMERGENCY_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/emergency_2.png"
)
const ICON_DOWNED_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/downed_1.png"
)
const ICON_DOWNED_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/downed_2.png"
)
const ICON_UPSET_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/upset_1.png"
)
const ICON_UPSET_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/upset_2.png"
)
const ICON_SCHEDULE_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/schedule_1.png"
)
const ICON_SCHEDULE_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/schedule_2.png"
)
const ICON_PROBLEM_1: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/problem_1.png"
)
const ICON_PROBLEM_2: Texture2D = preload(
	"res://images/system/ui/mood_state_icons/problem_2.png"
)


static func get_icon_frames(icon_key: StringName) -> Array[Texture2D]:
	var canonical := _canonical_icon_key(icon_key)
	match canonical:
		&"anger":
			return [ICON_ANGER_1, ICON_ANGER_2]
		&"fighting":
			return [ICON_FIGHTING_1, ICON_FIGHTING_2]
		&"talking":
			return [ICON_TALKING_1, ICON_TALKING_2, ICON_TALKING_3]
		&"talking_approach":
			return [
				ICON_TALKING_APPROACH_1,
				ICON_TALKING_APPROACH_2,
				ICON_TALKING_APPROACH_3,
			]
		&"sleep":
			return [ICON_SLEEP_1, ICON_SLEEP_2, ICON_SLEEP_3]
		&"sleepy":
			return [ICON_SLEEPY_1, ICON_SLEEPY_2]
		&"rest":
			return [ICON_REST_1, ICON_REST_2]
		&"hunger":
			return [ICON_HUNGER_1, ICON_HUNGER_2]
		&"eating":
			return [ICON_EATING_1, ICON_EATING_2]
		&"tired":
			return [ICON_TIRED_1, ICON_TIRED_2]
		&"work":
			return [ICON_WORK_1, ICON_WORK_2]
		&"recreation":
			return [ICON_RECREATION_1, ICON_RECREATION_2]
		&"bored":
			return [ICON_BORED_1, ICON_BORED_2]
		&"social":
			return [ICON_SOCIAL_1, ICON_SOCIAL_2]
		&"fear":
			return [ICON_FEAR_1, ICON_FEAR_2]
		&"emergency":
			return [ICON_EMERGENCY_1, ICON_EMERGENCY_2]
		&"downed":
			return [ICON_DOWNED_1, ICON_DOWNED_2]
		&"upset":
			return [ICON_UPSET_1, ICON_UPSET_2]
		&"schedule":
			return [ICON_SCHEDULE_1, ICON_SCHEDULE_2]
		&"problem":
			return [ICON_PROBLEM_1, ICON_PROBLEM_2]
	return []


static func get_icon_texture(icon_key: StringName) -> Texture2D:
	var frames := get_icon_frames(icon_key)
	return frames[0] if not frames.is_empty() else null


static func get_bubble_texture(tone: StringName) -> Texture2D:
	match tone:
		&"alert":
			return BUBBLE_ALERT
		&"calm":
			return BUBBLE_CALM
		&"social":
			return BUBBLE_SOCIAL
		_:
			return BUBBLE_NEUTRAL


static func get_square_texture(tone: StringName) -> Texture2D:
	match tone:
		&"alert":
			return SQUARE_ALERT
		&"calm":
			return SQUARE_CALM
		&"social":
			return SQUARE_SOCIAL
		_:
			return SQUARE_NEUTRAL


static func get_backdrop_texture(
	tone: StringName,
	frame_style: StringName = FRAME_STYLE_BUBBLE
) -> Texture2D:
	if frame_style == FRAME_STYLE_SQUARE:
		return get_square_texture(tone)
	return get_bubble_texture(tone)


static func get_default_frame_style_for_icon(icon_key: StringName) -> StringName:
	var canonical := _canonical_icon_key(icon_key)
	if canonical in [
		&"rest",
		&"eating",
		&"work",
		&"recreation",
		&"fighting",
		&"downed",
		&"schedule",
	]:
		return FRAME_STYLE_SQUARE
	return FRAME_STYLE_BUBBLE


static func get_default_tone_for_icon(icon_key: StringName) -> StringName:
	var canonical := _canonical_icon_key(icon_key)
	if canonical in [&"fighting", &"anger", &"emergency", &"fear", &"upset"]:
		return &"alert"
	if canonical in [&"sleep", &"sleepy", &"rest", &"tired", &"bored"]:
		return &"calm"
	if canonical in [&"talking", &"talking_approach", &"social"]:
		return &"social"
	return &"neutral"


static func get_default_feedback_icon_map() -> Dictionary:
	return {
		"anger": ICON_ANGER_1,
		"fighting": ICON_FIGHTING_1,
		"talking": ICON_TALKING_1,
		"talking_approach": ICON_TALKING_APPROACH_1,
		"sleep": ICON_SLEEP_1,
		"sleepy": ICON_SLEEPY_1,
		"rest": ICON_REST_1,
		"hunger": ICON_HUNGER_1,
		"eating": ICON_EATING_1,
		"tired": ICON_TIRED_1,
		"work": ICON_WORK_1,
		"recreation": ICON_RECREATION_1,
		"bored": ICON_BORED_1,
		"social": ICON_SOCIAL_1,
		"social_problem": ICON_UPSET_1,
		"harm_memory": ICON_UPSET_1,
		"schedule_late": ICON_SCHEDULE_1,
		"schedule_overtime": ICON_SCHEDULE_1,
		"schedule": ICON_SCHEDULE_1,
		"target_problem": ICON_PROBLEM_1,
		"movement_problem": ICON_PROBLEM_1,
		"social_wait": ICON_PROBLEM_1,
		"target_wait": ICON_PROBLEM_1,
		"target_retry": ICON_PROBLEM_1,
		"emergency": ICON_EMERGENCY_1,
		"fear": ICON_FEAR_1,
		"downed": ICON_DOWNED_1,
		"upset": ICON_UPSET_1,
		"problem": ICON_PROBLEM_1,
	}


static func get_unshaded_material() -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return mat


static func resolve_character_head_anchor(
	actor: Node2D,
	_prefer_side_when_bars_close: bool = false
) -> Vector2:
	if actor == null or not is_instance_valid(actor):
		return Vector2(0.0, -82.0)

	var head_top_y: float = -64.0
	var col: CollisionShape2D = actor.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = actor.get_node_or_null("colider_stand") as CollisionShape2D
	if col != null and col.shape != null:
		if col.shape is CapsuleShape2D:
			var capsule := col.shape as CapsuleShape2D
			head_top_y = col.position.y - (capsule.height * 0.5)
		elif col.shape is RectangleShape2D:
			var rect := col.shape as RectangleShape2D
			head_top_y = col.position.y - (rect.size.y * 0.5)
		elif col.shape is CircleShape2D:
			var circle := col.shape as CircleShape2D
			head_top_y = col.position.y - circle.radius

	var sit_sprite := actor.get_node_or_null("SitSprite") as Sprite2D
	if sit_sprite != null and sit_sprite.visible:
		var sit_top_y := (
			sit_sprite.global_position.y - actor.global_position.y
			if actor.is_inside_tree() and sit_sprite.is_inside_tree()
			else sit_sprite.position.y
		)
		head_top_y = minf(head_top_y, sit_top_y)

	return Vector2(0.0, roundf(head_top_y - 18.0))


static func resolve_visual_head_top_y(actor: Node2D) -> float:
	if actor == null or not is_instance_valid(actor):
		return -64.0
	var sit_sprite := actor.get_node_or_null("SitSprite") as Sprite2D
	if sit_sprite != null and sit_sprite.visible:
		return (
			sit_sprite.global_position.y - actor.global_position.y
			if actor.is_inside_tree() and sit_sprite.is_inside_tree()
			else sit_sprite.position.y
		)
	var idle_sprite := actor.get_node_or_null("IdleSprite") as Sprite2D
	if idle_sprite != null and idle_sprite.visible:
		return idle_sprite.position.y - 18.0
	var movement_sprite := actor.get_node_or_null("MovementSprite") as Sprite2D
	if movement_sprite != null and movement_sprite.visible:
		return movement_sprite.position.y - 15.0
	var fallback := resolve_character_head_anchor(actor, false)
	return fallback.y + 18.0


static func resolve_collision_free_badge_anchor(
	actor: Node2D,
	frame_style: StringName = FRAME_STYLE_BUBBLE,
	prefer_side_when_bars_close: bool = false
) -> Vector2:
	var anchor := resolve_character_head_anchor(actor, prefer_side_when_bars_close)
	if actor == null or not is_instance_valid(actor):
		return anchor
	var visual_head_top_y := resolve_visual_head_top_y(actor)
	var badge_bottom_reach := 14.0 if frame_style == FRAME_STYLE_SQUARE else 16.0
	var min_clearance := 6.0
	var max_safe_anchor_y := roundf(visual_head_top_y - (badge_bottom_reach + min_clearance))
	if anchor.y > max_safe_anchor_y:
		anchor.y = max_safe_anchor_y
	return anchor


static func _canonical_icon_key(icon_key: StringName) -> StringName:
	match icon_key:
		&"social_problem", &"harm_memory":
			return &"upset"
		&"schedule_late", &"schedule_overtime":
			return &"schedule"
		&"target_problem", &"movement_problem", &"social_wait", &"target_wait", &"target_retry":
			return &"problem"
		_:
			return icon_key
