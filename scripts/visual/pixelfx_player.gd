class_name PixelFxPlayer
extends Node2D

## Reusable sprite-sheet player for imported patch-gg/pixelfx effects.
## Reads metadata from res://images/sprites/effects/pixelfx/index.json and
## slices transparent PNG sheets with exact pivot alignment.

signal effect_finished(effect_id: StringName)

const CATALOG_PATH := "res://images/sprites/effects/pixelfx/index.json"
const BASE_DIR := "res://images/sprites/effects/pixelfx/"

static var _catalog_loaded: bool = false
static var _catalog: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _categories: Array[String] = []
static var _texture_cache: Dictionary = {}
static var _unshaded_material: CanvasItemMaterial
static var _additive_material: CanvasItemMaterial

var current_effect_id: StringName = &""

var _sprite: Sprite2D
var _frame_size: Vector2i = Vector2i(32, 32)
var _pivot: Vector2 = Vector2(16.0, 16.0)
var _columns: int = 1
var _frame_count: int = 1
var _start_frame: int = 0
var _end_frame: int = 1
var _fade_out_frames: int = 0
var _crop_top_px: int = 0
var _crop_bottom_px: int = 0
var _base_modulate: Color = Color.WHITE
var _fps: float = 30.0
var _speed_scale: float = 1.0
var _loop: bool = false
var _auto_free: bool = true
var _flip_h: bool = false
var _playing: bool = false
var _elapsed: float = 0.0
var _current_frame: int = -1


static func reload_catalog() -> void:
	_catalog_loaded = false
	_catalog.clear()
	_by_id.clear()
	_categories.clear()
	_ensure_catalog_loaded()


static func get_catalog() -> Array[Dictionary]:
	_ensure_catalog_loaded()
	return _catalog


static func get_categories() -> Array[String]:
	_ensure_catalog_loaded()
	return _categories


static func get_entry(effect_id: StringName) -> Dictionary:
	_ensure_catalog_loaded()
	return _by_id.get(effect_id, {})


static func has_effect(effect_id: StringName) -> bool:
	_ensure_catalog_loaded()
	return _by_id.has(effect_id)


static func get_texture(effect_id: StringName) -> Texture2D:
	var entry := get_entry(effect_id)
	if entry.is_empty():
		return null
	var image_rel := String(entry.get("image", ""))
	if image_rel.is_empty():
		return null
	var full_path := BASE_DIR + image_rel
	if _texture_cache.has(full_path):
		return _texture_cache[full_path] as Texture2D
	if not ResourceLoader.exists(full_path):
		return null
	var tex := ResourceLoader.load(full_path) as Texture2D
	if tex != null:
		_texture_cache[full_path] = tex
	return tex


## Spawns a one-shot (or looping) pixelfx effect into `parent` at `world_pos`.
static func spawn(
	parent: Node,
	effect_id: StringName,
	world_pos: Vector2,
	opts: Dictionary = {}
) -> PixelFxPlayer:
	if parent == null or not has_effect(effect_id):
		return null
	var fx := PixelFxPlayer.new()
	parent.add_child(fx)
	fx.global_position = world_pos
	if not fx.play(effect_id, opts):
		fx.queue_free()
		return null
	return fx


static func _ensure_catalog_loaded() -> void:
	if _catalog_loaded:
		return
	_catalog_loaded = true
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Array):
		return

	var seen_cats: Dictionary = {}
	for raw_item in parsed:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = (raw_item as Dictionary).duplicate(true)
		var id_str := String(item.get("id", ""))
		if id_str.is_empty():
			continue
		var cat := id_str.get_slice("/", 0)
		item["category"] = cat
		item["id_name"] = StringName(id_str)
		_catalog.append(item)
		_by_id[StringName(id_str)] = item
		if not seen_cats.has(cat):
			seen_cats[cat] = true
			_categories.append(cat)


static func _get_unshaded_material() -> CanvasItemMaterial:
	if _unshaded_material == null:
		_unshaded_material = CanvasItemMaterial.new()
		_unshaded_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_unshaded_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	return _unshaded_material


static func _get_additive_material() -> CanvasItemMaterial:
	if _additive_material == null:
		_additive_material = CanvasItemMaterial.new()
		_additive_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive_material


func _ready() -> void:
	_ensure_sprite()
	set_process(_playing)


func _process(delta: float) -> void:
	if not _playing:
		set_process(false)
		return
	_elapsed += maxf(delta, 0.0) * _speed_scale
	var active_len := maxi(_end_frame - _start_frame, 1)
	var raw_offset := int(floor(_elapsed * _fps))
	if _loop:
		var wrapped := _start_frame + (raw_offset % active_len)
		if wrapped != _current_frame:
			_apply_frame(wrapped)
		return

	if raw_offset >= active_len:
		_playing = false
		set_process(false)
		effect_finished.emit(current_effect_id)
		if _auto_free:
			queue_free()
		return

	var target_frame := _start_frame + raw_offset
	if target_frame != _current_frame:
		_apply_frame(target_frame)
	_apply_fade_modulate(raw_offset, active_len)


## Configures and starts playback of `effect_id` on this player instance.
func play(effect_id: StringName, opts: Dictionary = {}) -> bool:
	var entry := get_entry(effect_id)
	if entry.is_empty():
		return false
	var tex := get_texture(effect_id)
	if tex == null:
		return false

	_ensure_sprite()
	current_effect_id = effect_id

	var fs: Array = entry.get("frameSize", [32, 32])
	var pv: Array = entry.get("pivot", [16, 16])
	_frame_size = Vector2i(maxi(int(fs[0]), 1), maxi(int(fs[1]), 1))
	_pivot = Vector2(float(pv[0]), float(pv[1]))
	_columns = maxi(int(entry.get("columns", 1)), 1)
	_frame_count = maxi(int(entry.get("frames", 1)), 1)
	_start_frame = clampi(int(opts.get("start_frame", 0)), 0, maxi(_frame_count - 1, 0))
	var opt_max_frame := int(opts.get("max_frame", -1))
	if opt_max_frame > 0:
		_end_frame = clampi(opt_max_frame, _start_frame + 1, _frame_count)
	else:
		_end_frame = _frame_count
	_fade_out_frames = maxi(int(opts.get("fade_out_frames", 0)), 0)
	_crop_top_px = clampi(int(opts.get("crop_top_px", 0)), 0, maxi(_frame_size.y - 2, 0))
	_crop_bottom_px = clampi(int(opts.get("crop_bottom_px", 0)), 0, maxi(_frame_size.y - _crop_top_px - 2, 0))
	_fps = maxf(float(entry.get("fps", 30.0)), 1.0)

	var default_loop := bool(entry.get("loop", false))
	_loop = bool(opts.get("loop", default_loop))
	_auto_free = bool(opts.get("auto_free", not _loop))
	_speed_scale = maxf(float(opts.get("speed_scale", 1.0)), 0.05)
	_flip_h = bool(opts.get("flip_h", false))

	var opt_scale: Variant = opts.get("scale", 1.0)
	if opt_scale is Vector2:
		scale = opt_scale
	else:
		var s := maxf(float(opt_scale), 0.05)
		scale = Vector2(s, s)

	if opts.has("rotation"):
		rotation = float(opts["rotation"])

	if opts.has("z_index"):
		z_index = int(opts["z_index"])
	elif z_index == 0:
		z_index = 20

	var unshaded := bool(opts.get("unshaded", true))
	var additive := bool(opts.get("additive", false))
	if additive:
		_sprite.material = _get_additive_material()
	elif unshaded:
		_sprite.material = _get_unshaded_material()
	else:
		_sprite.material = null

	_base_modulate = opts.get("modulate", Color.WHITE) as Color
	_sprite.modulate = _base_modulate
	_sprite.texture = tex
	_sprite.flip_h = _flip_h
	_sprite.offset = (
		Vector2(-(float(_frame_size.x) - _pivot.x), -_pivot.y + float(_crop_top_px))
		if _flip_h
		else Vector2(-_pivot.x, -_pivot.y + float(_crop_top_px))
	)

	_elapsed = 0.0
	_current_frame = -1
	_playing = true
	_apply_frame(_start_frame)
	set_process(true)
	return true


func replay() -> void:
	if current_effect_id == &"":
		return
	_elapsed = 0.0
	_current_frame = -1
	_playing = true
	_sprite.modulate = _base_modulate
	_apply_frame(_start_frame)
	set_process(true)


func get_frame_size() -> Vector2i:
	return _frame_size


func get_pivot() -> Vector2:
	return _pivot


func get_current_frame() -> int:
	return _current_frame


func get_sprite() -> Sprite2D:
	_ensure_sprite()
	return _sprite


func _ensure_sprite() -> void:
	if _sprite != null and is_instance_valid(_sprite):
		return
	_sprite = Sprite2D.new()
	_sprite.name = "FxSprite"
	_sprite.centered = false
	_sprite.region_enabled = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)


func _apply_frame(frame_index: int) -> void:
	_current_frame = clampi(frame_index, 0, maxi(_frame_count - 1, 0))
	var col := _current_frame % _columns
	@warning_ignore("integer_division")
	var row := _current_frame / _columns
	var visible_h := maxi(_frame_size.y - _crop_top_px - _crop_bottom_px, 1)
	_sprite.region_rect = Rect2(
		float(col * _frame_size.x),
		float(row * _frame_size.y + _crop_top_px),
		float(_frame_size.x),
		float(visible_h)
	)


func _apply_fade_modulate(raw_offset: int, active_len: int) -> void:
	if _fade_out_frames <= 0 or _sprite == null:
		return
	var fade_start := maxi(active_len - _fade_out_frames, 0)
	if raw_offset < fade_start:
		_sprite.modulate = _base_modulate
		return
	var frac := clampf(
		(_elapsed * _fps - float(fade_start)) / float(maxi(_fade_out_frames, 1)),
		0.0,
		1.0
	)
	var col := _base_modulate
	col.a = _base_modulate.a * (1.0 - frac)
	_sprite.modulate = col


static func release_shared_resources() -> void:
	_texture_cache.clear()
	_unshaded_material = null
	_additive_material = null
