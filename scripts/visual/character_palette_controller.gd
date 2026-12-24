class_name CharacterPaletteController
extends Node

## Reusable palette, light-consistent shadow harmony, & animated color-FX
## controller component. Owns a single shared ShaderMaterial using
## character_palette_fx.gdshader, binds it cleanly across all character
## Sprite2D/AnimatedSprite2D layers, reacts live to CharacterPaletteSystem edits
## and WorldTime lighting shifts, and exposes animatable FX properties/helpers.

const PALETTE_FX_SHADER: Shader = preload("res://scripts/visual/character_palette_fx.gdshader")
const PALETTE_SYSTEM_PATH := "/root/CharacterPaletteSystem"
const WORLD_TIME_PATH := "/root/WorldTime"
const DEFAULT_EXCLUDED_NAMES: Array[StringName] = [
	&"Special1EffectSprite",
	&"CenterGradient",
	&"HorizontalVisibilityOverlay",
]

@export var character_id: StringName = &"player":
	set(value):
		if character_id == value:
			return
		character_id = value
		_sync_profile_and_state()

@export var auto_discover_sprites: bool = true
@export var target_sprite_paths: Array[NodePath] = []
@export var excluded_sprite_names: Array[StringName] = []
## Keep false on world characters so unmodified idle characters carry zero shader
## overhead and keep material == null until a custom palette, custom shadow, or FX activates.
## Set true on UI preview rigs if you want the material permanently attached.
@export var always_attach_material: bool = false:
	set(value):
		always_attach_material = value
		_sync_material_attachment()

@export_group("Light & Shadow Harmony")
## When true, syncs light_key_color automatically with WorldTime (day/dusk/night)
## so Light-Synced shadows stay consistent with the world's lighting at all hours.
@export var sync_light_with_world_time: bool = true
@export var light_key_color: Color = CharacterPaletteProfile.DEFAULT_LIGHT_KEY_COLOR:
	set(value):
		light_key_color = Color(value.r, value.g, value.b, 1.0)
		_push_fx_uniform(&"light_key_color", light_key_color)

@export_group("Animated Color-FX Uniforms")
@export_range(0.0, 1.0, 0.01) var flash_amount: float = 0.0:
	set(value):
		flash_amount = clampf(value, 0.0, 1.0)
		_push_fx_uniform(&"flash_amount", flash_amount)
		_sync_material_attachment()

@export var flash_color: Color = Color(1.0, 0.14, 0.08, 1.0):
	set(value):
		flash_color = value
		_push_fx_uniform(&"flash_color", flash_color)

@export_range(0.0, 1.0, 0.01) var fx_aura_amount: float = 0.0:
	set(value):
		fx_aura_amount = clampf(value, 0.0, 1.0)
		_push_fx_uniform(&"fx_aura_amount", fx_aura_amount)
		_sync_material_attachment()

@export var fx_aura_color: Color = Color(0.14, 0.92, 0.72, 1.0):
	set(value):
		fx_aura_color = value
		_push_fx_uniform(&"fx_aura_color", fx_aura_color)

@export_range(0.0, 1.0, 0.01) var fx_element_tint_amount: float = 0.0:
	set(value):
		fx_element_tint_amount = clampf(value, 0.0, 1.0)
		_push_fx_uniform(&"fx_element_tint_amount", fx_element_tint_amount)
		_sync_material_attachment()

@export var fx_element_color: Color = Color(1.0, 0.56, 0.16, 1.0):
	set(value):
		fx_element_color = value
		_push_fx_uniform(&"fx_element_color", fx_element_color)

@export_range(0.0, 1.0, 0.01) var fx_shimmer_amount: float = 0.0:
	set(value):
		fx_shimmer_amount = clampf(value, 0.0, 1.0)
		_push_fx_uniform(&"fx_shimmer_amount", fx_shimmer_amount)
		_sync_material_attachment()

@export_range(0.1, 12.0, 0.1) var fx_shimmer_speed: float = 3.2:
	set(value):
		fx_shimmer_speed = clampf(value, 0.1, 12.0)
		_push_fx_uniform(&"fx_shimmer_speed", fx_shimmer_speed)

@export_range(0.0, 1.0, 0.01) var fx_ghost_amount: float = 0.0:
	set(value):
		fx_ghost_amount = clampf(value, 0.0, 1.0)
		_push_fx_uniform(&"fx_ghost_amount", fx_ghost_amount)
		_sync_material_attachment()

@export var fx_ghost_color: Color = Color(0.46, 0.88, 1.0, 1.0):
	set(value):
		fx_ghost_color = value
		_push_fx_uniform(&"fx_ghost_color", fx_ghost_color)

var _shader_material: ShaderMaterial
var _profile: CharacterPaletteProfile
var _palette_state: Dictionary = {}
var _has_custom_palette: bool = false
var _bound_sprites: Array[WeakRef] = []
var _connected_system: WeakRef = null
var _connected_world_time: WeakRef = null

# Active timed FX pulses (stepped cleanly in _process without orphan Tweens).
var _element_pulse_peak: float = 0.0
var _element_pulse_hold: float = 0.0
var _element_pulse_fade: float = 0.0
var _element_pulse_elapsed: float = 0.0
var _element_pulse_active: bool = false

var _shimmer_pulse_peak: float = 0.0
var _shimmer_pulse_duration: float = 0.0
var _shimmer_pulse_elapsed: float = 0.0
var _shimmer_pulse_active: bool = false


func _ready() -> void:
	set_process(false)
	_ensure_shader_material()
	refresh_sprite_targets()
	_connect_palette_system()
	if sync_light_with_world_time:
		_connect_world_time()
		_sync_light_from_world_time()
	_sync_profile_and_state()


func _exit_tree() -> void:
	_disconnect_palette_system()
	_disconnect_world_time()
	_element_pulse_active = false
	_shimmer_pulse_active = false
	set_process(false)
	_detach_material_from_sprites()
	_bound_sprites.clear()
	_profile = null
	_palette_state.clear()
	_shader_material = null


func _process(delta: float) -> void:
	var safe_delta := maxf(delta, 0.0)
	var still_running := false

	if _element_pulse_active:
		_element_pulse_elapsed += safe_delta
		var total_element := _element_pulse_hold + _element_pulse_fade
		if _element_pulse_elapsed >= total_element:
			_element_pulse_active = false
			fx_element_tint_amount = 0.0
		elif _element_pulse_elapsed <= _element_pulse_hold:
			fx_element_tint_amount = _element_pulse_peak
			still_running = true
		else:
			var t := clampf((_element_pulse_elapsed - _element_pulse_hold) / maxf(_element_pulse_fade, 0.001), 0.0, 1.0)
			fx_element_tint_amount = _element_pulse_peak * (1.0 - t) * (1.0 - t)
			still_running = true

	if _shimmer_pulse_active:
		_shimmer_pulse_elapsed += safe_delta
		if _shimmer_pulse_elapsed >= _shimmer_pulse_duration:
			_shimmer_pulse_active = false
			fx_shimmer_amount = 0.0
		else:
			var ratio := clampf(_shimmer_pulse_elapsed / maxf(_shimmer_pulse_duration, 0.001), 0.0, 1.0)
			# Smooth rise-and-fade envelope so shimmer sweeps naturally.
			var envelope := sin(ratio * PI) if ratio < 0.25 else (1.0 - ((ratio - 0.25) / 0.75))
			fx_shimmer_amount = _shimmer_pulse_peak * clampf(envelope, 0.0, 1.0)
			still_running = true

	if not still_running:
		set_process(false)


func get_shader_material() -> ShaderMaterial:
	_ensure_shader_material()
	return _shader_material


func get_bound_sprites() -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	for ref: WeakRef in _bound_sprites:
		if ref == null:
			continue
		var item := ref.get_ref() as CanvasItem
		if item != null and is_instance_valid(item) and not result.has(item):
			result.append(item)
	return result


func has_custom_palette() -> bool:
	return _has_custom_palette


func has_active_fx() -> bool:
	return (
		flash_amount > 0.001
		or fx_aura_amount > 0.001
		or fx_element_tint_amount > 0.001
		or fx_shimmer_amount > 0.001
		or fx_ghost_amount > 0.001
	)


func is_material_attached() -> bool:
	return always_attach_material or _has_custom_palette or has_active_fx()


func set_explicit_sprites(sprites: Array[CanvasItem]) -> void:
	_detach_material_from_sprites()
	_bound_sprites.clear()
	for sprite: CanvasItem in sprites:
		if sprite != null and is_instance_valid(sprite):
			_bound_sprites.append(weakref(sprite))
	_sync_material_attachment()


func refresh_sprite_targets() -> void:
	_bound_sprites.clear()
	var host := get_parent()
	if host == null or not is_instance_valid(host):
		return

	if not target_sprite_paths.is_empty():
		for path: NodePath in target_sprite_paths:
			var node := host.get_node_or_null(path) as CanvasItem
			if node != null and is_instance_valid(node):
				_bound_sprites.append(weakref(node))
		_sync_material_attachment()
		return

	if not auto_discover_sprites:
		return

	var discovered: Array[CanvasItem] = []
	_collect_character_sprites(host, discovered, 0)
	for item: CanvasItem in discovered:
		_bound_sprites.append(weakref(item))
	_sync_material_attachment()


func apply_profile_and_state(profile: CharacterPaletteProfile, state: Dictionary) -> void:
	_ensure_shader_material()
	_profile = profile
	_palette_state = state.duplicate(true)
	_upload_palette_uniforms()
	_sync_material_attachment()


func set_light_key_color(color: Color) -> void:
	light_key_color = color


func set_damage_flash(amount: float, color: Color) -> void:
	flash_color = color
	flash_amount = amount


func clear_damage_flash() -> void:
	flash_amount = 0.0


func set_mana_aura(amount: float, color: Color) -> void:
	fx_aura_color = color
	fx_aura_amount = amount


func clear_mana_aura() -> void:
	fx_aura_amount = 0.0


func pulse_element_tint(
	color: Color,
	peak_amount: float = 0.78,
	hold_seconds: float = 0.08,
	fade_seconds: float = 0.34
) -> void:
	fx_element_color = color
	_element_pulse_peak = clampf(peak_amount, 0.0, 1.0)
	_element_pulse_hold = maxf(hold_seconds, 0.0)
	_element_pulse_fade = maxf(fade_seconds, 0.04)
	_element_pulse_elapsed = 0.0
	_element_pulse_active = _element_pulse_peak > 0.001
	fx_element_tint_amount = _element_pulse_peak
	if _element_pulse_active:
		set_process(true)


func trigger_shimmer_sweep(
	peak_amount: float = 0.88,
	duration_seconds: float = 0.90,
	speed: float = 4.2
) -> void:
	fx_shimmer_speed = clampf(speed, 0.1, 12.0)
	_shimmer_pulse_peak = clampf(peak_amount, 0.0, 1.0)
	_shimmer_pulse_duration = maxf(duration_seconds, 0.08)
	_shimmer_pulse_elapsed = 0.0
	_shimmer_pulse_active = _shimmer_pulse_peak > 0.001
	fx_shimmer_amount = _shimmer_pulse_peak
	if _shimmer_pulse_active:
		set_process(true)


func set_ghost_effect(
	amount: float,
	color: Color = Color(0.46, 0.88, 1.0, 1.0)
) -> void:
	fx_ghost_color = color
	fx_ghost_amount = amount


func clear_all_fx() -> void:
	_element_pulse_active = false
	_shimmer_pulse_active = false
	set_process(false)
	flash_amount = 0.0
	fx_aura_amount = 0.0
	fx_element_tint_amount = 0.0
	fx_shimmer_amount = 0.0
	fx_ghost_amount = 0.0


static func compute_world_key_light_for_hour(hour: float) -> Color:
	var h := fposmod(hour, 24.0)
	var day_col := Color("#FFF6E2")
	var dusk_col := Color("#FFB27A")
	var night_col := Color("#8AB2FF")
	if h >= 8.0 and h <= 16.5:
		return day_col
	if h > 16.5 and h < 19.5:
		var t := clampf((h - 16.5) / 3.0, 0.0, 1.0)
		return day_col.lerp(dusk_col, t) if t < 0.5 else dusk_col.lerp(night_col, (t - 0.5) * 2.0)
	if h >= 5.0 and h < 8.0:
		var t := clampf((h - 5.0) / 3.0, 0.0, 1.0)
		return night_col.lerp(dusk_col, t * 2.0) if t < 0.5 else dusk_col.lerp(day_col, (t - 0.5) * 2.0)
	return night_col


func _ensure_shader_material() -> void:
	if _shader_material != null:
		return
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = PALETTE_FX_SHADER
	_push_all_fx_uniforms()


func _push_all_fx_uniforms() -> void:
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"light_key_color", light_key_color)
	_shader_material.set_shader_parameter(&"flash_amount", flash_amount)
	_shader_material.set_shader_parameter(&"flash_color", flash_color)
	_shader_material.set_shader_parameter(&"fx_aura_amount", fx_aura_amount)
	_shader_material.set_shader_parameter(&"fx_aura_color", fx_aura_color)
	_shader_material.set_shader_parameter(&"fx_element_tint_amount", fx_element_tint_amount)
	_shader_material.set_shader_parameter(&"fx_element_color", fx_element_color)
	_shader_material.set_shader_parameter(&"fx_shimmer_amount", fx_shimmer_amount)
	_shader_material.set_shader_parameter(&"fx_shimmer_speed", fx_shimmer_speed)
	_shader_material.set_shader_parameter(&"fx_ghost_amount", fx_ghost_amount)
	_shader_material.set_shader_parameter(&"fx_ghost_color", fx_ghost_color)


func _push_fx_uniform(param_name: StringName, value: Variant) -> void:
	if _shader_material != null:
		_shader_material.set_shader_parameter(param_name, value)


func _sync_profile_and_state() -> void:
	_ensure_shader_material()
	var sys := _get_palette_system()
	if sys != null:
		_profile = sys.call("get_profile", character_id) as CharacterPaletteProfile
		var state_val: Variant = sys.call("get_character_state", character_id)
		_palette_state = state_val if state_val is Dictionary else {}
	else:
		var builtins := CharacterPaletteProfile.build_builtin_profiles()
		_profile = builtins.get(character_id, null) as CharacterPaletteProfile
		_palette_state = _profile.build_default_state() if _profile != null else {}
	_upload_palette_uniforms()
	_sync_material_attachment()


func _upload_palette_uniforms() -> void:
	if _shader_material == null:
		return
	var tolerances := Vector4(0.068, 0.068, 0.068, 0.058)
	var any_zone_modified := false
	var state_zones: Dictionary = _palette_state.get("zones", {})

	for z_idx in range(CharacterPaletteProfile.MAX_ZONES):
		var zone_def: Dictionary = _profile.get_zone_by_index(z_idx) if _profile != null else {}
		var src_colors: Array = zone_def.get("source_colors", [])
		var tol := float(zone_def.get("tolerance", 0.065))
		match z_idx:
			0:
				tolerances.x = tol
			1:
				tolerances.y = tol
			2:
				tolerances.z = tol
			3:
				tolerances.w = tol

		for s_idx in range(CharacterPaletteProfile.MAX_SOURCE_COLORS_PER_ZONE):
			var param_name := StringName("zone%d_src%d" % [z_idx, s_idx])
			if s_idx < src_colors.size() and src_colors[s_idx] is Color:
				var c: Color = src_colors[s_idx] as Color
				_shader_material.set_shader_parameter(param_name, Color(c.r, c.g, c.b, 1.0))
			else:
				_shader_material.set_shader_parameter(param_name, Color(0.0, 0.0, 0.0, 0.0))

		var ref_col := CharacterPaletteProfile.get_zone_ref_color(zone_def)
		var luma_bounds := CharacterPaletteProfile.get_zone_luma_bounds(zone_def)
		_shader_material.set_shader_parameter(StringName("zone%d_ref" % z_idx), Color(ref_col.r, ref_col.g, ref_col.b, 1.0))
		_shader_material.set_shader_parameter(StringName("zone%d_luma" % z_idx), luma_bounds)

		var zone_id := String(zone_def.get("id", ""))
		var raw_zone = state_zones.get(zone_id, {})
		var norm := CharacterPaletteProfile.normalize_zone_state(raw_zone if raw_zone is Dictionary else {})
		var mode := int(norm.get("mode", CharacterPaletteProfile.MODE_OFF))
		if mode != CharacterPaletteProfile.MODE_OFF:
			any_zone_modified = true

		var hsv_vec := Vector4(
			float(norm.get("hue", 0.0)),
			float(norm.get("saturation", 0.0)),
			float(norm.get("brightness", 0.0)),
			float(mode)
		)
		var target_col: Color = norm.get("target_color", Color(0.0, 0.0, 0.0, 0.0)) as Color
		_shader_material.set_shader_parameter(StringName("zone%d_hsv" % z_idx), hsv_vec)
		_shader_material.set_shader_parameter(StringName("zone%d_target" % z_idx), target_col)

	_shader_material.set_shader_parameter(&"zone_tolerances", tolerances)

	# Upload consistent / player-controlled shadow uniforms.
	var raw_shadow = _palette_state.get("shadow", {})
	var norm_shadow := CharacterPaletteProfile.normalize_shadow_state(
		raw_shadow if raw_shadow is Dictionary else {}
	)
	var shadow_modified := CharacterPaletteProfile.is_shadow_state_modified(norm_shadow)
	var s_mode := int(norm_shadow.get("mode", CharacterPaletteProfile.SHADOW_MODE_LIGHT_SYNC))
	var s_col: Color = norm_shadow.get("color", CharacterPaletteProfile.DEFAULT_SHADOW_COLOR) as Color
	var s_strength := float(norm_shadow.get("strength", CharacterPaletteProfile.DEFAULT_SHADOW_STRENGTH))
	var s_tuning := Vector2(
		float(norm_shadow.get("hue", 0.0)),
		float(norm_shadow.get("saturation", 0.0))
	)
	_has_custom_palette = any_zone_modified or shadow_modified
	# On unmodified Classic/Default palettes, keep shadow_mode=OFF so the shader
	# is a 100% lossless identity pass (Mirror preview, FX pulses, and in-game
	# sprites look pixel-identical on Classic).
	var effective_shadow_mode := s_mode if _has_custom_palette else CharacterPaletteProfile.SHADOW_MODE_OFF
	_shader_material.set_shader_parameter(&"shadow_mode", float(effective_shadow_mode))
	_shader_material.set_shader_parameter(&"shadow_color", Color(s_col.r, s_col.g, s_col.b, 1.0))
	_shader_material.set_shader_parameter(&"shadow_strength", s_strength)
	_shader_material.set_shader_parameter(&"shadow_tuning", s_tuning)
	_shader_material.set_shader_parameter(&"light_key_color", light_key_color)


func _sync_material_attachment() -> void:
	_ensure_shader_material()
	var should_attach := is_material_attached()
	for ref: WeakRef in _bound_sprites:
		if ref == null:
			continue
		var sprite := ref.get_ref() as CanvasItem
		if sprite == null or not is_instance_valid(sprite):
			continue
		if should_attach:
			# Attach our unified material unless an external cinematic shader already owns it.
			if sprite.material == null or sprite.material == _shader_material:
				sprite.material = _shader_material
		else:
			if sprite.material == _shader_material:
				sprite.material = null


func _detach_material_from_sprites() -> void:
	if _shader_material == null:
		return
	for ref: WeakRef in _bound_sprites:
		if ref == null:
			continue
		var sprite := ref.get_ref() as CanvasItem
		if sprite != null and is_instance_valid(sprite) and sprite.material == _shader_material:
			sprite.material = null


func _collect_character_sprites(node: Node, out: Array[CanvasItem], depth: int) -> void:
	if depth > 2:
		return
	for child in node.get_children():
		if child == self:
			continue
		if _is_excluded_node(child):
			continue
		if child is Sprite2D or child is AnimatedSprite2D:
			var item := child as CanvasItem
			if not out.has(item):
				out.append(item)
			# Also cover nested overlays like Mom's Sprite2D/TopOverlaySprite2D.
			_collect_character_sprites(child, out, depth + 1)
		elif child.name == &"BodyVisual":
			# Cover Dad's BodyVisual/DadSprite hierarchy.
			_collect_character_sprites(child, out, depth + 1)


func _is_excluded_node(node: Node) -> bool:
	if node == null:
		return true
	if node.has_meta(&"ignore_character_palette") and bool(node.get_meta(&"ignore_character_palette")):
		return true
	var n := StringName(node.name)
	if DEFAULT_EXCLUDED_NAMES.has(n) or excluded_sprite_names.has(n):
		return true
	return false


func _get_palette_system() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(PALETTE_SYSTEM_PATH)


func _connect_palette_system() -> void:
	var sys := _get_palette_system()
	if sys == null:
		return
	_connected_system = weakref(sys)
	var cb := Callable(self, "_on_palette_changed")
	if sys.has_signal(&"palette_changed") and not sys.is_connected(&"palette_changed", cb):
		sys.connect(&"palette_changed", cb)
	var restored_cb := Callable(self, "_on_palettes_restored")
	if sys.has_signal(&"palettes_restored") and not sys.is_connected(&"palettes_restored", restored_cb):
		sys.connect(&"palettes_restored", restored_cb)


func _disconnect_palette_system() -> void:
	var sys: Node = null
	if _connected_system != null:
		sys = _connected_system.get_ref() as Node
	if sys == null or not is_instance_valid(sys):
		sys = _get_palette_system()
	_connected_system = null
	if sys == null or not is_instance_valid(sys):
		return
	var cb := Callable(self, "_on_palette_changed")
	if sys.has_signal(&"palette_changed") and sys.is_connected(&"palette_changed", cb):
		sys.disconnect(&"palette_changed", cb)
	var restored_cb := Callable(self, "_on_palettes_restored")
	if sys.has_signal(&"palettes_restored") and sys.is_connected(&"palettes_restored", restored_cb):
		sys.disconnect(&"palettes_restored", restored_cb)


func _connect_world_time() -> void:
	if not is_inside_tree():
		return
	var wt := get_node_or_null(WORLD_TIME_PATH)
	if wt == null:
		return
	_connected_world_time = weakref(wt)
	var cb := Callable(self, "_on_world_time_changed")
	if wt.has_signal(&"time_changed") and not wt.is_connected(&"time_changed", cb):
		wt.connect(&"time_changed", cb)
	var hour_cb := Callable(self, "_on_world_hour_changed")
	if wt.has_signal(&"hour_changed") and not wt.is_connected(&"hour_changed", hour_cb):
		wt.connect(&"hour_changed", hour_cb)
	var period_cb := Callable(self, "_on_world_period_changed")
	if wt.has_signal(&"period_changed") and not wt.is_connected(&"period_changed", period_cb):
		wt.connect(&"period_changed", period_cb)


func _disconnect_world_time() -> void:
	var wt: Node = null
	if _connected_world_time != null:
		wt = _connected_world_time.get_ref() as Node
	if wt == null or not is_instance_valid(wt):
		wt = get_node_or_null(WORLD_TIME_PATH) if is_inside_tree() else null
	_connected_world_time = null
	if wt == null or not is_instance_valid(wt):
		return
	var cb := Callable(self, "_on_world_time_changed")
	if wt.has_signal(&"time_changed") and wt.is_connected(&"time_changed", cb):
		wt.disconnect(&"time_changed", cb)
	var hour_cb := Callable(self, "_on_world_hour_changed")
	if wt.has_signal(&"hour_changed") and wt.is_connected(&"hour_changed", hour_cb):
		wt.disconnect(&"hour_changed", hour_cb)
	var period_cb := Callable(self, "_on_world_period_changed")
	if wt.has_signal(&"period_changed") and wt.is_connected(&"period_changed", period_cb):
		wt.disconnect(&"period_changed", period_cb)


func _sync_light_from_world_time() -> void:
	if not sync_light_with_world_time or not is_inside_tree():
		return
	var wt := get_node_or_null(WORLD_TIME_PATH)
	if wt == null or not wt.has_method("get_snapshot"):
		return
	var snap: Variant = wt.call("get_snapshot")
	if snap is Dictionary:
		var hour := float((snap as Dictionary).get("time_of_day_hours", 12.0))
		light_key_color = compute_world_key_light_for_hour(hour)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	if not sync_light_with_world_time:
		return
	var hour := float(snapshot.get("time_of_day_hours", 12.0))
	light_key_color = compute_world_key_light_for_hour(hour)


func _on_world_hour_changed(_hour: int, snapshot: Dictionary) -> void:
	_on_world_time_changed(snapshot)


func _on_world_period_changed(_period: StringName, snapshot: Dictionary) -> void:
	_on_world_time_changed(snapshot)


func _on_palette_changed(changed_id: StringName, new_state: Dictionary) -> void:
	if changed_id != character_id:
		return
	_palette_state = new_state.duplicate(true)
	_upload_palette_uniforms()
	_sync_material_attachment()


func _on_palettes_restored() -> void:
	_sync_profile_and_state()
