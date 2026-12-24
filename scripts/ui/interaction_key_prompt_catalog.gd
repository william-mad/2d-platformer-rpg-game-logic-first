class_name InteractionKeyPromptCatalog extends RefCounted

## Central registry for animated pixel-art keycap frames, key glyphs,
## InputMap action-to-key resolution, and world-space prompt placement.

const KEYCAP_STD_0: Texture2D = preload(
	"res://images/system/ui/key_prompts/keycap_std_0.png"
)
const KEYCAP_STD_1: Texture2D = preload(
	"res://images/system/ui/key_prompts/keycap_std_1.png"
)
const KEYCAP_STD_2: Texture2D = preload(
	"res://images/system/ui/key_prompts/keycap_std_2.png"
)

const KEYCAP_WIDE_0: Texture2D = preload(
	"res://images/system/ui/key_prompts/keycap_wide_0.png"
)
const KEYCAP_WIDE_1: Texture2D = preload(
	"res://images/system/ui/key_prompts/keycap_wide_1.png"
)
const KEYCAP_WIDE_2: Texture2D = preload(
	"res://images/system/ui/key_prompts/keycap_wide_2.png"
)

const GLYPH_UP: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_up.png"
)
const GLYPH_DOOR: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_door.png"
)
const GLYPH_DOWN: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_down.png"
)
const GLYPH_LEFT: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_left.png"
)
const GLYPH_RIGHT: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_right.png"
)
const GLYPH_C: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_c.png"
)
const GLYPH_E: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_e.png"
)
const GLYPH_F: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_f.png"
)
const GLYPH_S: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_s.png"
)
const GLYPH_I: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_i.png"
)
const GLYPH_M: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_m.png"
)
const GLYPH_X: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_x.png"
)
const GLYPH_Z: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_z.png"
)
const GLYPH_W: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_w.png"
)
const GLYPH_A: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_a.png"
)
const GLYPH_D: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_d.png"
)
const GLYPH_Q: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_q.png"
)
const GLYPH_R: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_r.png"
)
const GLYPH_SPACE: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_space.png"
)
const GLYPH_ENTER: Texture2D = preload(
	"res://images/system/ui/key_prompts/glyph_enter.png"
)


static func get_keycap_frames(wide: bool = false) -> Array[Texture2D]:
	if wide:
		return [KEYCAP_WIDE_0, KEYCAP_WIDE_1, KEYCAP_WIDE_2]
	return [KEYCAP_STD_0, KEYCAP_STD_1, KEYCAP_STD_2]


static func get_glyph_texture(glyph_key: StringName) -> Texture2D:
	match glyph_key:
		&"up":
			return GLYPH_UP
		&"door":
			return GLYPH_DOOR
		&"down":
			return GLYPH_DOWN
		&"left":
			return GLYPH_LEFT
		&"right":
			return GLYPH_RIGHT
		&"c":
			return GLYPH_C
		&"e":
			return GLYPH_E
		&"f":
			return GLYPH_F
		&"s":
			return GLYPH_S
		&"i":
			return GLYPH_I
		&"m":
			return GLYPH_M
		&"x":
			return GLYPH_X
		&"z":
			return GLYPH_Z
		&"w":
			return GLYPH_W
		&"a":
			return GLYPH_A
		&"d":
			return GLYPH_D
		&"q":
			return GLYPH_Q
		&"r":
			return GLYPH_R
		&"space":
			return GLYPH_SPACE
		&"enter":
			return GLYPH_ENTER
		_:
			return null


static func resolve_action_key_spec(action_name: StringName) -> Dictionary:
	if action_name == &"up" and OS.has_feature("mobile"):
		return {"glyph_key": &"door", "fallback_text": "DOOR", "wide": false}
	var primary_event := _resolve_action_primary_event(action_name)
	if primary_event != null and not (primary_event is InputEventKey):
		var short_text := GameSettingsSystem.format_event_short_label_static(primary_event).strip_edges().to_upper()
		if not short_text.is_empty():
			if short_text.length() > 4:
				short_text = short_text.substr(0, 4)
			return {
				"glyph_key": &"",
				"fallback_text": short_text,
				"wide": short_text.length() > 2,
			}
	var keycode: Key = _resolve_action_keycode(action_name)
	match keycode:
		KEY_UP:
			return {"glyph_key": &"up", "fallback_text": "UP", "wide": false}
		KEY_DOWN:
			return {"glyph_key": &"down", "fallback_text": "DN", "wide": false}
		KEY_LEFT:
			return {"glyph_key": &"left", "fallback_text": "<", "wide": false}
		KEY_RIGHT:
			return {"glyph_key": &"right", "fallback_text": ">", "wide": false}
		KEY_SPACE:
			return {"glyph_key": &"space", "fallback_text": "SPC", "wide": true}
		KEY_ENTER, KEY_KP_ENTER:
			return {"glyph_key": &"enter", "fallback_text": "ENT", "wide": true}
		KEY_C:
			return {"glyph_key": &"c", "fallback_text": "C", "wide": false}
		KEY_E:
			return {"glyph_key": &"e", "fallback_text": "E", "wide": false}
		KEY_F:
			return {"glyph_key": &"f", "fallback_text": "F", "wide": false}
		KEY_S:
			return {"glyph_key": &"s", "fallback_text": "S", "wide": false}
		KEY_I:
			return {"glyph_key": &"i", "fallback_text": "I", "wide": false}
		KEY_M:
			return {"glyph_key": &"m", "fallback_text": "M", "wide": false}
		KEY_X:
			return {"glyph_key": &"x", "fallback_text": "X", "wide": false}
		KEY_Z:
			return {"glyph_key": &"z", "fallback_text": "Z", "wide": false}
		KEY_W:
			return {"glyph_key": &"w", "fallback_text": "W", "wide": false}
		KEY_A:
			return {"glyph_key": &"a", "fallback_text": "A", "wide": false}
		KEY_D:
			return {"glyph_key": &"d", "fallback_text": "D", "wide": false}
		KEY_Q:
			return {"glyph_key": &"q", "fallback_text": "Q", "wide": false}
		KEY_R:
			return {"glyph_key": &"r", "fallback_text": "R", "wide": false}
		KEY_NONE:
			return _fallback_spec_for_action_name(action_name)
		_:
			var key_text: String = OS.get_keycode_string(keycode).strip_edges().to_upper()
			if key_text.is_empty():
				return _fallback_spec_for_action_name(action_name)
			var wide: bool = key_text.length() > 2
			if key_text.length() > 4:
				key_text = key_text.substr(0, 4)
			return {
				"glyph_key": &"",
				"fallback_text": key_text,
				"wide": wide,
			}


static func resolve_interactable_prompt_position(interactable: Node, actor: Node) -> Vector2:
	if interactable != null and is_instance_valid(interactable):
		if interactable.has_method("get_interaction_prompt_position"):
			var explicit_pos: Variant = interactable.call("get_interaction_prompt_position", actor)
			if explicit_pos is Vector2:
				return explicit_pos as Vector2

		var node_2d := interactable as Node2D
		if node_2d != null:
			var shape_node := node_2d.get_node_or_null("CollisionShape2D") as CollisionShape2D
			if shape_node == null:
				shape_node = node_2d.get_node_or_null("RequestArea/CollisionShape2D") as CollisionShape2D
			if shape_node != null and shape_node.shape != null:
				var half_height := _get_shape_half_height(shape_node.shape)
				if half_height > 0.0:
					return shape_node.global_position + Vector2(0.0, -(half_height + 16.0))
			return node_2d.global_position + Vector2(0.0, -84.0)

		if interactable.has_method("get_interaction_position"):
			var req_pos: Variant = interactable.call("get_interaction_position", actor)
			if req_pos is Vector2:
				return (req_pos as Vector2) + Vector2(0.0, -88.0)

	var actor_2d := actor as Node2D
	if actor_2d != null and is_instance_valid(actor_2d):
		return actor_2d.global_position + Vector2(0.0, -96.0)
	return Vector2.ZERO


static func _resolve_action_primary_event(action_name: StringName) -> InputEvent:
	if action_name != &"" and InputMap.has_action(action_name):
		var events: Array[InputEvent] = InputMap.action_get_events(action_name)
		if not events.is_empty():
			return events[0]
	return null


static func _resolve_action_keycode(action_name: StringName) -> Key:
	if action_name != &"" and InputMap.has_action(action_name):
		var events: Array[InputEvent] = InputMap.action_get_events(action_name)
		for event in events:
			var key_event := event as InputEventKey
			if key_event == null:
				continue
			if key_event.physical_keycode != KEY_NONE:
				return key_event.physical_keycode
			if key_event.keycode != KEY_NONE:
				return key_event.keycode
	return _default_keycode_for_action(action_name)


static func _default_keycode_for_action(action_name: StringName) -> Key:
	match action_name:
		&"up":
			return KEY_UP
		&"charm":
			return KEY_C
		&"crouch":
			return KEY_DOWN
		&"jump":
			return KEY_SPACE
		&"left":
			return KEY_LEFT
		&"right":
			return KEY_RIGHT
		&"attach_rope_npc":
			return KEY_S
		&"inventory":
			return KEY_I
		&"map":
			return KEY_M
		_:
			return KEY_NONE


static func _fallback_spec_for_action_name(action_name: StringName) -> Dictionary:
	var fallback_key: Key = _default_keycode_for_action(action_name)
	if fallback_key != KEY_NONE:
		match fallback_key:
			KEY_UP:
				return {"glyph_key": &"up", "fallback_text": "UP", "wide": false}
			KEY_C:
				return {"glyph_key": &"c", "fallback_text": "C", "wide": false}
	return {"glyph_key": &"c", "fallback_text": "C", "wide": false}


static func _get_shape_half_height(shape: Shape2D) -> float:
	if shape is RectangleShape2D:
		return (shape as RectangleShape2D).size.y * 0.5
	if shape is CapsuleShape2D:
		return (shape as CapsuleShape2D).height * 0.5
	if shape is CircleShape2D:
		return (shape as CircleShape2D).radius
	return 0.0
