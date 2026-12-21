class_name CharacterDamageFlash extends RefCounted

const UNIFIED_PALETTE_FX_SHADER_PATH := "res://scripts/visual/character_palette_fx.gdshader"
const LEGACY_DAMAGE_FLASH_SHADER_PATH := "res://scripts/visual/character_damage_flash.gdshader"

var _tween: Tween
var _entries: Array[Dictionary] = []
var _controller_ref: WeakRef = null


func play(
	host: Node,
	visuals: Array[CanvasItem],
	peak_color: Color,
	fade_color: Color,
	peak_seconds: float,
	fade_seconds: float,
	palette_controller: CharacterPaletteController = null
) -> void:
	stop()
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return

	var resolved_controller := palette_controller
	if resolved_controller == null:
		resolved_controller = host.get_node_or_null("CharacterPaletteController") as CharacterPaletteController

	var managed_visuals: Array[CanvasItem] = []
	if resolved_controller != null and is_instance_valid(resolved_controller):
		_controller_ref = weakref(resolved_controller)
		managed_visuals = resolved_controller.get_bound_sprites()

	var fallback_shader: Shader = null
	for visual: CanvasItem in visuals:
		if visual == null or not is_instance_valid(visual):
			continue
		if managed_visuals.has(visual):
			# Driven directly through CharacterPaletteController's unified ShaderMaterial.
			continue
		var existing_shader_mat := visual.material as ShaderMaterial
		if existing_shader_mat != null and _is_unified_palette_shader(existing_shader_mat.shader):
			_entries.append({
				"visual": weakref(visual),
				"original_material": visual.material,
				"flash_material": existing_shader_mat,
				"owns_material": false,
				"amount_param": &"flash_amount",
			})
			continue

		if fallback_shader == null:
			fallback_shader = load(UNIFIED_PALETTE_FX_SHADER_PATH) as Shader
			if fallback_shader == null:
				fallback_shader = load(LEGACY_DAMAGE_FLASH_SHADER_PATH) as Shader
		var flash_material := ShaderMaterial.new()
		flash_material.shader = fallback_shader
		var amount_param := &"flash_amount" if _is_unified_palette_shader(fallback_shader) else &"flash_strength"
		_entries.append({
			"visual": weakref(visual),
			"original_material": visual.material,
			"flash_material": flash_material,
			"owns_material": true,
			"amount_param": amount_param,
		})
		visual.material = flash_material

	if _controller_ref == null and _entries.is_empty():
		return

	_set_color(peak_color)
	_set_strength(1.0)
	_tween = host.create_tween()
	_tween.tween_method(
		Callable(self, "_set_color"),
		peak_color,
		fade_color,
		maxf(peak_seconds, 0.01)
	)
	_tween.tween_method(
		Callable(self, "_set_strength"),
		1.0,
		0.0,
		maxf(fade_seconds, 0.01)
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(Callable(self, "_finish"))


func stop() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	_restore_materials()


func _set_color(color: Color) -> void:
	var controller := _get_controller()
	if controller != null:
		controller.flash_color = color
	for entry: Dictionary in _entries:
		var flash_material := entry.get("flash_material") as ShaderMaterial
		if flash_material != null:
			flash_material.set_shader_parameter(&"flash_color", color)


func _set_strength(strength: float) -> void:
	var clamped := clampf(strength, 0.0, 1.0)
	var controller := _get_controller()
	if controller != null:
		controller.flash_amount = clamped
	for entry: Dictionary in _entries:
		var flash_material := entry.get("flash_material") as ShaderMaterial
		if flash_material != null:
			var param_name := StringName(entry.get("amount_param", &"flash_amount"))
			flash_material.set_shader_parameter(param_name, clamped)


func _finish() -> void:
	_tween = null
	_restore_materials()


func _restore_materials() -> void:
	var controller := _get_controller()
	if controller != null:
		controller.clear_damage_flash()
	_controller_ref = null

	for entry: Dictionary in _entries:
		var visual_reference := entry.get("visual") as WeakRef
		var visual := visual_reference.get_ref() as CanvasItem if visual_reference != null else null
		var flash_material := entry.get("flash_material") as ShaderMaterial
		var owns_material := bool(entry.get("owns_material", true))
		if owns_material:
			if (
				visual != null
				and is_instance_valid(visual)
				and visual.material == flash_material
			):
				visual.material = entry.get("original_material") as Material
		elif flash_material != null:
			var param_name := StringName(entry.get("amount_param", &"flash_amount"))
			flash_material.set_shader_parameter(param_name, 0.0)
	_entries.clear()


func _get_controller() -> CharacterPaletteController:
	if _controller_ref == null:
		return null
	var ctrl := _controller_ref.get_ref() as CharacterPaletteController
	if ctrl != null and is_instance_valid(ctrl):
		return ctrl
	return null


static func _is_unified_palette_shader(shader: Shader) -> bool:
	if shader == null:
		return false
	return shader.resource_path == UNIFIED_PALETTE_FX_SHADER_PATH
