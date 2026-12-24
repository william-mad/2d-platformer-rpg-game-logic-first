class_name LanternTorchFlame
extends Node2D

## Living pixel-art fire inside lanterns, street lamps, and wall sconces,
## extracted directly from patch-gg/pixelfx fire/torch.png.
## Automatically syncs with WorldTime and NightPointLight so flames ONLY burn
## when the lanterns are lit (off in daylight, smoothly igniting at dusk/night).

const TORCH_SHEET_PATH := "res://images/sprites/effects/pixelfx/fire/torch.png"
const FLAME_SHADER_PATH := "res://scripts/visual/lantern_torch_flame.gdshader"

const TORCH_CELL_W := 72
const TORCH_CELL_H := 120
const TORCH_COLS := 7
const TORCH_FRAMES := 30
const TORCH_FPS := 15.0

# Exact pure-flame crop inside each 72x120 fire/torch.png frame (above wrap/bracket, no wall halo/smoke)
const CROP_X0 := 26
const CROP_Y0 := 52
const FLAME_W := 20
const FLAME_H := 24

enum LanternMode {
	GLASS_CAGE = 0,
	PAPER_RIBBED = 1,
}

static var _flame_atlas: ImageTexture
static var _frame_energy: PackedFloat32Array = PackedFloat32Array()

@export_group("Lantern Chamber")
@export var cage_size: Vector2 = Vector2(12.0, 10.0)
@export var flame_scale: Vector2 = Vector2(0.76, 0.56)
@export var wick_offset_y: float = 0.0
@export var lantern_mode: LanternMode = LanternMode.GLASS_CAGE
@export_range(0.0, 1.2, 0.02) var glow_strength: float = 0.42
@export_range(0.4, 2.0, 0.05) var speed_scale: float = 1.0

@export_group("Schedule & Linked Lights")
@export_range(0.0, 1.0, 0.01) var turn_on_brightness: float = 0.65
@export_range(0.0, 1.0, 0.01) var full_night_brightness: float = 0.15
@export var linked_light_path: NodePath = NodePath("")
@export var linked_ground_light_path: NodePath = NodePath("")
@export_range(0.0, 0.25, 0.01) var light_flicker_amount: float = 0.07

var _rect: ColorRect
var _mat: ShaderMaterial
var _elapsed: float = 0.0
var _phase_offset: float = 0.0
var _flip_x: float = 0.0
var _night_factor: float = 0.0
var _lit: bool = false
var _linked_light: NightPointLight
var _linked_ground_light: NightPointLight


func _ready() -> void:
	add_to_group(NightPointLight.NIGHT_LIGHTS_GROUP)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_flame_atlas()
	_init_phase()
	_build_visual()
	_resolve_linked_lights()
	_connect_world_time()
	apply_from_current_time()


func is_lit() -> bool:
	return _lit


func apply_from_current_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null:
		apply_for_hour(12.0)
		return
	var snapshot: Dictionary = world_time.call("get_snapshot")
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


func apply_time_of_day(hour: float) -> void:
	apply_for_hour(hour)


func apply_for_hour(hour: float) -> void:
	var brightness := RealTest1HandmadeBackground.brightness_for_hour(hour)
	apply_for_brightness(brightness)


func apply_for_brightness(brightness: float) -> void:
	_night_factor = NightPointLight.night_factor_for_brightness(
		brightness,
		full_night_brightness,
		turn_on_brightness
	)
	_lit = _night_factor > 0.005
	visible = _lit
	set_process(_lit)
	if _mat != null:
		_mat.set_shader_parameter("night_alpha", _night_factor)
	if _lit:
		_update_frame_uniforms()


func _process(delta: float) -> void:
	if not _lit:
		set_process(false)
		return
	_elapsed += clampf(delta, 0.0, 0.05) * speed_scale
	_update_frame_uniforms()


func _update_frame_uniforms() -> void:
	var raw_f := int(floor((_elapsed + _phase_offset) * TORCH_FPS))
	var f_idx := posmod(raw_f, TORCH_FRAMES)
	var energy := _frame_energy[f_idx] if f_idx < _frame_energy.size() else 1.0
	if _mat != null:
		_mat.set_shader_parameter("frame_index", float(f_idx))
		_mat.set_shader_parameter("flicker_boost", energy)

	# Subtly breathe linked NightPointLights in sync with the dancing flame
	if light_flicker_amount > 0.001:
		var flicker_mult := 1.0 + (energy - 1.0) * (light_flicker_amount * 2.4)
		if is_instance_valid(_linked_light) and _linked_light.enabled:
			_linked_light.energy = _linked_light.night_energy * _night_factor * flicker_mult
		if is_instance_valid(_linked_ground_light) and _linked_ground_light.enabled:
			_linked_ground_light.energy = _linked_ground_light.night_energy * _night_factor * (0.5 + 0.5 * flicker_mult)


func _init_phase() -> void:
	var h := int(abs(round(global_position.x * 13.0 + global_position.y * 7.0))) & 0x7fffffff
	_phase_offset = float(h % 200) * 0.01
	@warning_ignore("integer_division")
	_flip_x = 1.0 if ((h / 7) & 1) == 1 else 0.0


func _build_visual() -> void:
	_rect = ColorRect.new()
	_rect.name = "FlameQuad"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.color = Color.WHITE
	_rect.position = -cage_size * 0.5
	_rect.size = cage_size

	_mat = ShaderMaterial.new()
	_mat.shader = load(FLAME_SHADER_PATH) as Shader
	_mat.set_shader_parameter("flame_atlas", _flame_atlas)
	_mat.set_shader_parameter("frame_index", 0.0)
	_mat.set_shader_parameter("frame_count", float(TORCH_FRAMES))
	_mat.set_shader_parameter("cell_size", Vector2(float(FLAME_W), float(FLAME_H)))
	_mat.set_shader_parameter("cage_size", cage_size)
	_mat.set_shader_parameter("flame_scale", flame_scale)
	_mat.set_shader_parameter("wick_offset_y", wick_offset_y)
	_mat.set_shader_parameter("lantern_mode", int(lantern_mode))
	_mat.set_shader_parameter("night_alpha", 0.0)
	_mat.set_shader_parameter("flip_x", _flip_x)
	_mat.set_shader_parameter("glow_strength", glow_strength)
	_mat.set_shader_parameter("flicker_boost", 1.0)
	_rect.material = _mat
	add_child(_rect)


func _resolve_linked_lights() -> void:
	if not linked_light_path.is_empty():
		_linked_light = get_node_or_null(linked_light_path) as NightPointLight
	if not linked_ground_light_path.is_empty():
		_linked_ground_light = get_node_or_null(linked_ground_light_path) as NightPointLight


func _connect_world_time() -> void:
	var world_time := get_node_or_null("/root/WorldTime")
	if world_time == null or not world_time.has_signal("time_changed"):
		return
	var callback := Callable(self, "_on_world_time_changed")
	if not world_time.is_connected("time_changed", callback):
		world_time.connect("time_changed", callback)


func _on_world_time_changed(snapshot: Dictionary) -> void:
	apply_for_hour(float(snapshot.get("time_of_day_hours", 12.0)))


static func _ensure_flame_atlas() -> void:
	if _flame_atlas != null and _frame_energy.size() == TORCH_FRAMES:
		return
	var src_tex := ResourceLoader.load(TORCH_SHEET_PATH) as Texture2D
	var out_img := Image.create(FLAME_W * TORCH_FRAMES, FLAME_H, false, Image.FORMAT_RGBA8)
	out_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_frame_energy.resize(TORCH_FRAMES)
	_frame_energy.fill(1.0)

	if src_tex != null:
		var src_img := src_tex.get_image()
		if src_img != null:
			if src_img.is_compressed():
				src_img.decompress()
			var raw_sums := PackedFloat32Array()
			raw_sums.resize(TORCH_FRAMES)
			var total_sum := 0.0
			for f in range(TORCH_FRAMES):
				var cell_x0 := (f % TORCH_COLS) * TORCH_CELL_W
				@warning_ignore("integer_division")
				var cell_y0 := int(f / TORCH_COLS) * TORCH_CELL_H
				var out_x0 := f * FLAME_W
				var frame_lum := 0.0
				for y in range(FLAME_H):
					var sy := cell_y0 + CROP_Y0 + y
					for x in range(FLAME_W):
						var sx := cell_x0 + CROP_X0 + x
						var c := src_img.get_pixel(sx, sy)
						# Surgical extraction of pure fire/torch flame pixels:
						# keeps white-hot core + yellow/orange/crimson tongues, strips grey wall-glow halo & dark smoke
						var is_flame := c.a >= 0.78 and c.r >= 0.64 and (c.r > c.b + 0.08 or (c.r > 0.92 and c.g > 0.88))
						if is_flame:
							out_img.set_pixel(out_x0 + x, y, Color(c.r, c.g, c.b, 1.0))
							frame_lum += c.r + c.g * 0.8 + c.b * 0.4
				raw_sums[f] = frame_lum
				total_sum += frame_lum
			var avg_lum := maxf(total_sum / float(TORCH_FRAMES), 1.0)
			for f in range(TORCH_FRAMES):
				_frame_energy[f] = clampf(raw_sums[f] / avg_lum, 0.78, 1.22)

	_flame_atlas = ImageTexture.create_from_image(out_img)


static func release_shared_resources() -> void:
	_flame_atlas = null
	_frame_energy.clear()
