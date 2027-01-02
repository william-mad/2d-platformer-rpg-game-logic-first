class_name AnchoredBlobVisual
extends Sprite2D

## Pixel-art visual node that binds an AnchoredBlobPhysics simulation component
## to res://shaders/anchored_blob.gdshader using nearest filtering and an
## isolated per-instance ShaderMaterial.

const DEFAULT_SHADER_PATH := "res://shaders/anchored_blob.gdshader"
const DEFAULT_TEXTURE_PATH := "res://images/sprites/assets/anchored_blob_24x24.png"

const FALLBACK_BLOB_ROWS: PackedStringArray = [
	"........................",
	"........................",
	"........................",
	"........................",
	".....AAAAOO.............",
	"....AALLLMMOO...........",
	"....ALLLHHLLMO..........",
	"....ALLHHLLLLMO.........",
	"....ALLLHLLLLMMO........",
	"....ALLLLMMMMMMO........",
	"....ALLLMMMMMMMSO.......",
	".....OMMMMMMMMSSO.......",
	".....OMMMMMMMSSSO.......",
	"......OMMMMMSSDSO.......",
	"......OMMMMSSSDO........",
	".......OMMSSSDO.........",
	"........OSSSDO..........",
	".........OOOO...........",
	"........................",
	"........................",
	"........................",
	"........................",
	"........................",
	"........................",
]

@export_group("Bindings")
## Path to the AnchoredBlobPhysics component driving this renderer.
## Auto-resolves a sibling AnchoredBlobPhysics if left empty.
@export var physics_path: NodePath
@export_file("*.gdshader") var shader_path: String = DEFAULT_SHADER_PATH

@export_group("Anchor & Pixel Shading")
## Attachment point in normalized UV coordinates (default: upper-back/top seam of the 24x24 blob).
@export var anchor_uv: Vector2 = Vector2(6.5 / 24.0, 6.5 / 24.0):
	set(value):
		anchor_uv = value
		_align_sprite_to_anchor()
		_sync_static_uniforms()
## Guaranteed zero-displacement radius around anchor_uv in pixels.
@export_range(0.0, 12.0, 0.25, "suffix:px") var anchor_pin_radius_px: float = 2.0:
	set(value):
		anchor_pin_radius_px = value
		_sync_static_uniforms()
## Distance in pixels from the pinned edge to full deformation weight (1.0).
@export_range(1.0, 64.0, 0.5, "suffix:px") var free_span_px: float = 11.5:
	set(value):
		free_span_px = value
		_sync_static_uniforms()
## Uniform pixel-grid-snapped visual size scale around anchor_uv.
@export_range(0.5, 2.0, 0.05, "suffix:x") var size_scale: float = 1.0:
	set(value):
		size_scale = clampf(value, 0.35, 2.5)
		_sync_static_uniforms()
## Pins the entire top horizontal edge along anchor_uv.y instead of a single radial point.
@export var top_edge_pin: bool = false:
	set(value):
		top_edge_pin = value
		_sync_static_uniforms()
## Pins the vertical chest-wall back edge along anchor_uv.x (ideal for side-profile overlays).
@export var back_edge_pin: bool = false:
	set(value):
		back_edge_pin = value
		_sync_static_uniforms()
## Keeps dark pixel-art outlines strictly 1px wide across all size_scale values (filling interior area when upscaling).
@export var preserve_1px_outline: bool = true:
	set(value):
		preserve_1px_outline = value
		_sync_static_uniforms()
## Smooth uneven-capsule balloon expansion profile (0=Legacy, 1=Side, 2=FrontLeft, 3=FrontRight, 4=3/4 Near, 5=3/4 Far, 6=ClothedSide).
@export_enum("Legacy:0", "Side:1", "FrontLeft:2", "FrontRight:3", "ThreeQuarterNear:4", "ThreeQuarterFar:5", "ClothedSide:6") var balloon_shape_mode: int = 0:
	set(value):
		balloon_shape_mode = clampi(value, 0, 6)
		_sync_static_uniforms()
## Intensity of the 1px interior highlight/shadow shading shift.
@export_range(0.0, 1.0, 0.05) var shade_shift_strength: float = 0.0:
	set(value):
		shade_shift_strength = value
		_sync_static_uniforms()
## Pixels darker than this luminance are treated as 1px outline and kept intact.
@export_range(0.0, 0.5, 0.01) var outline_luma_threshold: float = 0.24:
	set(value):
		outline_luma_threshold = value
		_sync_static_uniforms()
## Aligns Sprite2D local position (when centered = false) so anchor_uv sits at local (0, 0).
@export var auto_align_to_anchor: bool = true

var _physics: AnchoredBlobPhysics
var _blob_material: ShaderMaterial
var _partner_offset_px: Vector2 = Vector2.ZERO
var _hit_flash: float = 0.0
var _hit_flash_decay_rate: float = 8.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = false
	_ensure_texture()
	_align_sprite_to_anchor()
	_init_shader_material()
	_bind_physics()
	_sync_static_uniforms()
	sync_from_physics()


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - maxf(delta, 0.0) * _hit_flash_decay_rate, 0.0)
	sync_from_physics()


func _exit_tree() -> void:
	if _physics != null and is_instance_valid(_physics):
		if _physics.state_updated.is_connected(sync_from_physics):
			_physics.state_updated.disconnect(sync_from_physics)


## Assigns or switches the driving AnchoredBlobPhysics instance at runtime.
func set_physics_component(component: AnchoredBlobPhysics) -> void:
	if _physics != null and is_instance_valid(_physics):
		if _physics.state_updated.is_connected(sync_from_physics):
			_physics.state_updated.disconnect(sync_from_physics)
	_physics = component
	if _physics != null and is_instance_valid(_physics):
		if not _physics.state_updated.is_connected(sync_from_physics):
			_physics.state_updated.connect(sync_from_physics)
	sync_from_physics()


func get_physics_component() -> AnchoredBlobPhysics:
	return _physics


func get_blob_material() -> ShaderMaterial:
	return _blob_material


## Triggers a brief subtle highlight pulse on impact.
func trigger_hit_flash(duration: float = 0.12) -> void:
	_hit_flash = 1.0
	_hit_flash_decay_rate = 1.0 / maxf(duration, 0.02)
	if _blob_material != null:
		_blob_material.set_shader_parameter(&"hit_flash", _hit_flash)


## Returns the world-space coordinates of the pinned anchor_uv seam.
func get_anchor_world_position() -> Vector2:
	var tex_size := texture.get_size() if texture != null else Vector2(24.0, 24.0)
	var effective_uv := Vector2(1.0 - anchor_uv.x, anchor_uv.y) if flip_h else anchor_uv
	var local_anchor := effective_uv * tex_size
	if centered:
		local_anchor -= tex_size * 0.5
	return to_global(local_anchor)


## Updates flip_h and re-aligns the sprite so anchor_uv stays pinned to local (0, 0).
func set_flipped_h(flipped: bool) -> void:
	flip_h = flipped
	_align_sprite_to_anchor()


## Feeds a paired partner lobe's displacement (px) so front-view center dividers bend smoothly.
func set_partner_offset_px(partner_offset: Vector2) -> void:
	_partner_offset_px = partner_offset
	if _blob_material != null:
		_blob_material.set_shader_parameter(&"partner_offset_px", _partner_offset_px)


## Pushes the latest simulation metrics from AnchoredBlobPhysics to shader uniforms.
func sync_from_physics() -> void:
	if _blob_material == null:
		return
	if _physics == null or not is_instance_valid(_physics):
		_blob_material.set_shader_parameter(&"offset_px", Vector2.ZERO)
		_blob_material.set_shader_parameter(&"squash_stretch", Vector2.ONE)
		_blob_material.set_shader_parameter(&"bend_shear_px", Vector2.ZERO)
		_blob_material.set_shader_parameter(&"horizontal_shear_px", 0.0)
		_blob_material.set_shader_parameter(&"shade_shift_px", Vector2.ZERO)
		_blob_material.set_shader_parameter(&"squishiness", 1.0)
		_blob_material.set_shader_parameter(&"pull_factor", 0.0)
		_blob_material.set_shader_parameter(&"partner_offset_px", _partner_offset_px)
		_blob_material.set_shader_parameter(&"hit_flash", _hit_flash)
		return

	var state := _physics.get_deformation_state()
	_blob_material.set_shader_parameter(&"offset_px", state.get("offset_px", Vector2.ZERO))
	_blob_material.set_shader_parameter(&"squash_stretch", state.get("squash_stretch", Vector2.ONE))
	_blob_material.set_shader_parameter(&"bend_shear_px", state.get("bend_shear_px", Vector2.ZERO))
	_blob_material.set_shader_parameter(&"horizontal_shear_px", float(state.get("horizontal_shear_px", 0.0)))
	_blob_material.set_shader_parameter(&"shade_shift_px", state.get("shade_shift_px", Vector2.ZERO))
	_blob_material.set_shader_parameter(&"squishiness", float(state.get("squishiness", 1.0)))
	_blob_material.set_shader_parameter(&"pull_factor", float(state.get("pull_factor", 0.0)))
	_blob_material.set_shader_parameter(&"partner_offset_px", _partner_offset_px)
	_blob_material.set_shader_parameter(&"snap_to_pixels", bool(state.get("snap_to_pixels", true)))
	_blob_material.set_shader_parameter(&"hit_flash", _hit_flash)


## Builds the crisp 24x24 placeholder pixel-art blob texture procedurally if needed.
static func build_placeholder_blob_texture() -> ImageTexture:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	var palette := {
		".": Color(0.0, 0.0, 0.0, 0.0),
		"O": Color.html("#3b222c"),
		"A": Color.html("#784952"),
		"H": Color.html("#fff0e6"),
		"L": Color.html("#f6c4b0"),
		"M": Color.html("#df9684"),
		"S": Color.html("#ad635f"),
		"D": Color.html("#854549"),
	}
	for y in range(24):
		var row := FALLBACK_BLOB_ROWS[y]
		for x in range(24):
			var key := row.substr(x, 1)
			img.set_pixel(x, y, palette.get(key, Color(0.0, 0.0, 0.0, 0.0)))
	return ImageTexture.create_from_image(img)


func _ensure_texture() -> void:
	if texture != null:
		return
	if ResourceLoader.exists(DEFAULT_TEXTURE_PATH):
		var loaded := ResourceLoader.load(DEFAULT_TEXTURE_PATH) as Texture2D
		if loaded != null:
			texture = loaded
			return
	texture = build_placeholder_blob_texture()


func _align_sprite_to_anchor() -> void:
	if not auto_align_to_anchor or centered:
		return
	var tex_size := texture.get_size() if texture != null else Vector2(24.0, 24.0)
	var effective_uv := Vector2(1.0 - anchor_uv.x, anchor_uv.y) if flip_h else anchor_uv
	position = -(effective_uv * tex_size).floor()


func _init_shader_material() -> void:
	var existing := material as ShaderMaterial
	if existing != null and existing.shader != null:
		_blob_material = existing.duplicate() as ShaderMaterial
	else:
		var resolved_path := shader_path if not shader_path.is_empty() else DEFAULT_SHADER_PATH
		var shader := ResourceLoader.load(resolved_path, "Shader") as Shader
		if shader == null:
			push_warning("AnchoredBlobVisual: Could not load shader at %s" % resolved_path)
			return
		_blob_material = ShaderMaterial.new()
		_blob_material.shader = shader
	_blob_material.resource_local_to_scene = true
	material = _blob_material


func _sync_static_uniforms() -> void:
	if _blob_material == null:
		return
	_blob_material.set_shader_parameter(&"size_scale", size_scale)
	_blob_material.set_shader_parameter(&"anchor_uv", anchor_uv)
	_blob_material.set_shader_parameter(&"anchor_pin_radius_px", anchor_pin_radius_px)
	_blob_material.set_shader_parameter(&"free_span_px", free_span_px)
	_blob_material.set_shader_parameter(&"top_edge_pin", top_edge_pin)
	_blob_material.set_shader_parameter(&"back_edge_pin", back_edge_pin)
	_blob_material.set_shader_parameter(&"preserve_1px_outline", preserve_1px_outline)
	_blob_material.set_shader_parameter(&"balloon_shape_mode", balloon_shape_mode)
	_blob_material.set_shader_parameter(&"shade_shift_strength", shade_shift_strength)
	_blob_material.set_shader_parameter(&"outline_luma_threshold", outline_luma_threshold)


func _bind_physics() -> void:
	var found: AnchoredBlobPhysics = null
	if not physics_path.is_empty():
		found = get_node_or_null(physics_path) as AnchoredBlobPhysics
	if found == null:
		var parent := get_parent()
		if parent != null:
			for sibling in parent.get_children():
				if sibling is AnchoredBlobPhysics:
					found = sibling as AnchoredBlobPhysics
					break
	if found == null:
		for child in get_children():
			if child is AnchoredBlobPhysics:
				found = child as AnchoredBlobPhysics
				break
	if found != null:
		set_physics_component(found)
