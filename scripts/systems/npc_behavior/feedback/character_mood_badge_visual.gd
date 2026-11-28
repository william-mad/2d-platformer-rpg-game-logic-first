class_name CharacterMoodBadgeVisual extends Node2D

## Animated world-space mood/state emote balloon positioned near a character's head.

const MoodIcons = preload(
	"res://scripts/systems/npc_behavior/feedback/npc_mood_state_icons.gd"
)

const POP_IN_SECONDS: float = 0.16
const ICON_OFFSET_BUBBLE: Vector2 = Vector2(0.0, -2.0)
const ICON_OFFSET_SQUARE: Vector2 = Vector2(0.0, -1.0)

@onready var pivot: Node2D = %Pivot
@onready var bubble_sprite: Sprite2D = %BubbleSprite
@onready var icon_sprite: Sprite2D = %IconSprite

var _active_icon_key: StringName = &""
var _active_tone: StringName = &"neutral"
var _active_frame_style: StringName = MoodIcons.FRAME_STYLE_BUBBLE
var _motion_style: StringName = &"bob"
var _frames: Array[Texture2D] = []
var _frame_index: int = 0
var _elapsed: float = 0.0
var _frame_elapsed: float = 0.0
var _pop_elapsed: float = 0.0


func _ready() -> void:
	if material == null:
		material = MoodIcons.get_unshaded_material()
	visible = false
	set_process(false)


func show_badge(
	icon_key: StringName,
	tone: StringName = &"",
	motion_style: StringName = &"bob",
	immediate: bool = false,
	frame_style: StringName = &""
) -> void:
	var frames := MoodIcons.get_icon_frames(icon_key)
	if frames.is_empty():
		clear_badge()
		return

	var resolved_tone := (
		tone
		if tone != &""
		else MoodIcons.get_default_tone_for_icon(icon_key)
	)
	var resolved_frame_style := (
		frame_style
		if frame_style != &""
		else MoodIcons.get_default_frame_style_for_icon(icon_key)
	)
	var icon_changed := icon_key != _active_icon_key or not visible
	_active_icon_key = icon_key
	_active_tone = resolved_tone
	_active_frame_style = resolved_frame_style
	_motion_style = motion_style if motion_style != &"" else &"bob"
	_frames = frames

	if bubble_sprite != null:
		bubble_sprite.texture = MoodIcons.get_backdrop_texture(
			_active_tone,
			_active_frame_style
		)
	if icon_sprite != null:
		icon_sprite.position = (
			ICON_OFFSET_SQUARE
			if _active_frame_style == MoodIcons.FRAME_STYLE_SQUARE
			else ICON_OFFSET_BUBBLE
		)
	if icon_changed:
		_frame_index = 0
		_frame_elapsed = 0.0
		_elapsed = 0.0
		_pop_elapsed = POP_IN_SECONDS if immediate else 0.0
		if icon_sprite != null:
			icon_sprite.texture = _frames[0]
	visible = true
	modulate.a = 1.0
	set_process(true)
	_apply_pivot_transform()


func set_badge_opacity(alpha: float) -> void:
	modulate.a = clampf(alpha, 0.0, 1.0)


func clear_badge() -> void:
	_active_icon_key = &""
	_active_tone = &"neutral"
	_active_frame_style = MoodIcons.FRAME_STYLE_BUBBLE
	_motion_style = &"bob"
	_frames = []
	_frame_index = 0
	_elapsed = 0.0
	_frame_elapsed = 0.0
	_pop_elapsed = 0.0
	visible = false
	modulate.a = 1.0
	if pivot != null:
		pivot.position = Vector2.ZERO
		pivot.scale = Vector2.ONE
	if icon_sprite != null:
		icon_sprite.texture = null
		icon_sprite.position = ICON_OFFSET_BUBBLE
	set_process(false)


func get_active_icon_key() -> StringName:
	return _active_icon_key


func get_current_frame_index() -> int:
	return _frame_index


func get_active_tone() -> StringName:
	return _active_tone


func get_active_frame_style() -> StringName:
	return _active_frame_style


func _process(delta: float) -> void:
	if not visible or _frames.is_empty():
		return
	_elapsed += delta
	_frame_elapsed += delta
	_pop_elapsed = minf(_pop_elapsed + delta, POP_IN_SECONDS)

	var frame_period: float = 0.22 if _motion_style in [&"pulse", &"shiver", &"orbit"] else 0.36
	if _frames.size() > 1 and _frame_elapsed >= frame_period:
		_frame_elapsed = fposmod(_frame_elapsed, frame_period)
		_frame_index = (_frame_index + 1) % _frames.size()
		if icon_sprite != null:
			icon_sprite.texture = _frames[_frame_index]

	_apply_pivot_transform()


func _apply_pivot_transform() -> void:
	if pivot == null:
		return
	var pop_scale: float = 1.0
	if _pop_elapsed < POP_IN_SECONDS:
		var t: float = clampf(_pop_elapsed / POP_IN_SECONDS, 0.0, 1.0)
		if t < 0.65:
			pop_scale = lerpf(0.65, 1.08, t / 0.65)
		else:
			pop_scale = lerpf(1.08, 1.0, (t - 0.65) / 0.35)

	var offset := Vector2.ZERO
	var style_scale: float = 1.0
	match _motion_style:
		&"pulse":
			style_scale = 1.0 + sin(_elapsed * 7.5) * 0.06
			offset = Vector2(sin(_elapsed * 28.0) * 0.7, cos(_elapsed * 22.0) * 0.5)
		&"shiver":
			offset = Vector2(sin(_elapsed * 34.0) * 1.2, 0.0)
		&"orbit":
			offset = Vector2(cos(_elapsed * 4.5) * 1.2, sin(_elapsed * 4.5) * 1.0)
		_:
			offset = Vector2(0.0, sin(_elapsed * 3.2) * 1.5)

	pivot.position = offset
	pivot.scale = Vector2.ONE * (pop_scale * style_scale)
