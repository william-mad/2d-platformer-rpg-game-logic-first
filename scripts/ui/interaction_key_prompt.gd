class_name InteractionKeyPromptVisual extends Node2D

## World-space animated pixel-art pressing keycap prompt with modular glyph overlay.

const PromptCatalog = preload(
	"res://scripts/ui/interaction_key_prompt_catalog.gd"
)

const POP_IN_SECONDS: float = 0.12
const GLYPH_BASE_Y: float = -2.0
const CYCLE_FRAMES: Array[int] = [0, 1, 2, 1]
const CYCLE_DURATIONS: Array[float] = [0.56, 0.06, 0.24, 0.06]
const FRAME_PRESS_Y_OFFSETS: Array[float] = [0.0, 1.0, 3.0]

@onready var pivot: Node2D = %Pivot
@onready var keycap_sprite: Sprite2D = %KeycapSprite
@onready var glyph_pivot: Node2D = %GlyphPivot
@onready var glyph_sprite: Sprite2D = %GlyphSprite
@onready var fallback_label: Label = %FallbackLabel

var _active_action: StringName = &""
var _active_glyph_key: StringName = &""
var _active_fallback_text: String = ""
var _active_wide: bool = false
var _keycap_frames: Array[Texture2D] = []

var _cycle_step: int = 0
var _step_elapsed: float = 0.0
var _pop_elapsed: float = 0.0
var _connected_settings: Node


func _ready() -> void:
	top_level = true
	visible = false
	set_process(false)
	_connect_game_settings()


func _exit_tree() -> void:
	_disconnect_game_settings()


func show_for_action(
	action_name: StringName,
	world_position: Vector2,
	immediate: bool = false
) -> void:
	var resolved_action: StringName = action_name if action_name != &"" else &"charm"
	var spec: Dictionary = PromptCatalog.resolve_action_key_spec(resolved_action)
	var next_glyph_key := StringName(spec.get("glyph_key", &""))
	var next_fallback := String(spec.get("fallback_text", "C"))
	var next_wide := bool(spec.get("wide", false))

	var spec_changed: bool = (
		not visible
		or resolved_action != _active_action
		or next_glyph_key != _active_glyph_key
		or next_fallback != _active_fallback_text
		or next_wide != _active_wide
	)

	_active_action = resolved_action
	_active_glyph_key = next_glyph_key
	_active_fallback_text = next_fallback
	_active_wide = next_wide
	_keycap_frames = PromptCatalog.get_keycap_frames(_active_wide)

	update_world_position(world_position)

	if spec_changed:
		_cycle_step = 0
		_step_elapsed = 0.0
		_pop_elapsed = POP_IN_SECONDS if immediate else 0.0
		_apply_glyph_visual()

	visible = true
	modulate.a = 1.0
	set_process(true)
	_apply_press_pose()
	_apply_pop_scale()


func update_world_position(world_position: Vector2) -> void:
	global_position = Vector2(roundf(world_position.x), roundf(world_position.y))


func hide_prompt() -> void:
	_active_action = &""
	_active_glyph_key = &""
	_active_fallback_text = ""
	_active_wide = false
	_keycap_frames = []
	_cycle_step = 0
	_step_elapsed = 0.0
	_pop_elapsed = 0.0
	visible = false
	modulate.a = 1.0
	if pivot != null:
		pivot.scale = Vector2.ONE
		pivot.position = Vector2.ZERO
	if glyph_pivot != null:
		glyph_pivot.position = Vector2(0.0, GLYPH_BASE_Y)
	set_process(false)


func is_prompt_visible() -> bool:
	return visible


func get_active_action() -> StringName:
	return _active_action


func get_active_glyph_key() -> StringName:
	return _active_glyph_key


func get_active_fallback_text() -> String:
	return _active_fallback_text


func refresh_binding_visual() -> void:
	if not visible or _active_action == &"":
		return
	var spec: Dictionary = PromptCatalog.resolve_action_key_spec(_active_action)
	_active_glyph_key = StringName(spec.get("glyph_key", &""))
	_active_fallback_text = String(spec.get("fallback_text", "C"))
	_active_wide = bool(spec.get("wide", false))
	_keycap_frames = PromptCatalog.get_keycap_frames(_active_wide)
	_apply_glyph_visual()
	_apply_press_pose()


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
	if not visible or _active_action == &"":
		return
	if action_name == &"" or action_name == _active_action:
		refresh_binding_visual()


func get_press_frame_index() -> int:
	if _cycle_step < 0 or _cycle_step >= CYCLE_FRAMES.size():
		return 0
	return CYCLE_FRAMES[_cycle_step]


func get_glyph_press_offset_y() -> float:
	var frame := get_press_frame_index()
	if frame < 0 or frame >= FRAME_PRESS_Y_OFFSETS.size():
		return 0.0
	return FRAME_PRESS_Y_OFFSETS[frame]


func advance_animation_for_test(delta: float) -> void:
	_step_animation(delta)


func _process(delta: float) -> void:
	if not visible or _keycap_frames.is_empty():
		return
	_step_animation(delta)


func _step_animation(delta: float) -> void:
	if delta <= 0.0:
		return
	_pop_elapsed = minf(_pop_elapsed + delta, POP_IN_SECONDS)
	_step_elapsed += delta
	var step_count := CYCLE_FRAMES.size()
	while step_count > 0:
		var duration: float = CYCLE_DURATIONS[_cycle_step]
		if _step_elapsed < duration:
			break
		_step_elapsed -= duration
		_cycle_step = (_cycle_step + 1) % step_count

	_apply_press_pose()
	_apply_pop_scale()


func _apply_glyph_visual() -> void:
	var glyph_tex := PromptCatalog.get_glyph_texture(_active_glyph_key)
	if glyph_sprite != null:
		glyph_sprite.texture = glyph_tex
		glyph_sprite.visible = glyph_tex != null
	if fallback_label != null:
		fallback_label.text = _active_fallback_text
		fallback_label.visible = glyph_tex == null


func _apply_press_pose() -> void:
	var frame := get_press_frame_index()
	if keycap_sprite != null and frame >= 0 and frame < _keycap_frames.size():
		keycap_sprite.texture = _keycap_frames[frame]
	if glyph_pivot != null:
		glyph_pivot.position = Vector2(0.0, GLYPH_BASE_Y + get_glyph_press_offset_y())


func _apply_pop_scale() -> void:
	if pivot == null:
		return
	var pop_scale: float = 1.0
	if _pop_elapsed < POP_IN_SECONDS:
		var t: float = clampf(_pop_elapsed / POP_IN_SECONDS, 0.0, 1.0)
		if t < 0.65:
			pop_scale = lerpf(0.72, 1.08, t / 0.65)
		else:
			pop_scale = lerpf(1.08, 1.0, (t - 0.65) / 0.35)
	pivot.scale = Vector2.ONE * pop_scale
