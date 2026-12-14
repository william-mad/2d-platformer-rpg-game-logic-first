class_name SpriteNormalMapBinder extends RefCounted

## Automatically wraps Texture2D resources on Sprite2D nodes and AnimationPlayer
## texture tracks with CanvasTextures pointing to companion `<stem>_n.png` normal
## maps so 2D PointLight2D lighting reacts to pixel depth.

static var _canvas_texture_cache: Dictionary = {}
static var _missing_normal_paths: Dictionary = {}


static func apply_to_subtree(root_node: Node) -> void:
	if root_node == null:
		return
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var current := stack.pop_back() as Node
		if current is Sprite2D:
			_apply_to_sprite(current as Sprite2D)
		elif current is AnimatedSprite2D:
			_apply_to_animated_sprite(current as AnimatedSprite2D)
		elif current is AnimationPlayer:
			_apply_to_animation_player(current as AnimationPlayer)
		for child in current.get_children():
			stack.append(child)


static func wrap_texture(source: Texture2D) -> Texture2D:
	if source == null:
		return null
	if source is AtlasTexture:
		var atlas_tex := source as AtlasTexture
		if atlas_tex.atlas == null:
			return atlas_tex
		var wrapped_atlas := wrap_texture(atlas_tex.atlas)
		if wrapped_atlas == atlas_tex.atlas:
			return atlas_tex
		var cloned_atlas := atlas_tex.duplicate() as AtlasTexture
		cloned_atlas.atlas = wrapped_atlas
		return cloned_atlas
	if source is CanvasTexture:
		var existing := source as CanvasTexture
		if existing.normal_texture != null or existing.diffuse_texture == null:
			return existing
		source = existing.diffuse_texture

	var path := source.resource_path
	if path.is_empty():
		return source
	if _canvas_texture_cache.has(path):
		return _canvas_texture_cache[path] as Texture2D
	if _missing_normal_paths.has(path):
		return source

	var normal_path := normal_map_path_for(path)
	if normal_path.is_empty() or not ResourceLoader.exists(normal_path):
		_missing_normal_paths[path] = true
		return source

	var normal_tex := ResourceLoader.load(normal_path, "Texture2D") as Texture2D
	if normal_tex == null:
		return source

	var canvas_tex := CanvasTexture.new()
	canvas_tex.diffuse_texture = source
	canvas_tex.normal_texture = normal_tex
	_canvas_texture_cache[path] = canvas_tex
	return canvas_tex


static func normal_map_path_for(diffuse_path: String) -> String:
	if diffuse_path.is_empty():
		return ""
	var extension := diffuse_path.get_extension().to_lower()
	if extension != "png" and extension != "webp" and extension != "jpg":
		return ""
	var base := diffuse_path.get_basename()
	if base.ends_with("_n"):
		return ""
	return "%s_n.png" % base


static func _apply_to_sprite(sprite: Sprite2D) -> void:
	if sprite == null or sprite.texture == null:
		return
	var wrapped := wrap_texture(sprite.texture)
	if wrapped != null and wrapped != sprite.texture:
		sprite.texture = wrapped


static func _apply_to_animated_sprite(anim_sprite: AnimatedSprite2D) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var frames := anim_sprite.sprite_frames
	var needs_wrap := false
	for anim_name in frames.get_animation_names():
		for frame_idx in frames.get_frame_count(anim_name):
			var frame_tex := frames.get_frame_texture(anim_name, frame_idx)
			if frame_tex != null and wrap_texture(frame_tex) != frame_tex:
				needs_wrap = true
				break
		if needs_wrap:
			break
	if not needs_wrap:
		return
	var cloned_frames := frames.duplicate(true) as SpriteFrames
	for anim_name in cloned_frames.get_animation_names():
		for frame_idx in cloned_frames.get_frame_count(anim_name):
			var frame_tex := cloned_frames.get_frame_texture(anim_name, frame_idx)
			if frame_tex != null:
				var wrapped := wrap_texture(frame_tex)
				if wrapped != frame_tex:
					var dur := cloned_frames.get_frame_duration(anim_name, frame_idx)
					cloned_frames.set_frame(anim_name, frame_idx, wrapped, dur)
	anim_sprite.sprite_frames = cloned_frames


static func _apply_to_animation_player(anim_player: AnimationPlayer) -> void:
	if anim_player == null:
		return
	var library_names := anim_player.get_animation_library_list()
	if library_names.is_empty():
		return

	var current_anim := anim_player.current_animation
	var assigned_anim := anim_player.assigned_animation
	var current_pos := anim_player.current_animation_position if not String(assigned_anim).is_empty() else 0.0
	var was_playing := anim_player.is_playing()
	var any_replaced := false

	for lib_name in library_names:
		var lib := anim_player.get_animation_library(lib_name)
		if lib == null or not _library_needs_normal_wrapping(lib):
			continue
		var cloned_lib := lib.duplicate(true) as AnimationLibrary
		_wrap_library_texture_tracks(cloned_lib)
		anim_player.remove_animation_library(lib_name)
		anim_player.add_animation_library(lib_name, cloned_lib)
		any_replaced = true

	if any_replaced and not String(assigned_anim).is_empty() and anim_player.has_animation(assigned_anim):
		anim_player.play(assigned_anim)
		anim_player.seek(current_pos, true)
		if not was_playing:
			anim_player.pause()
	elif any_replaced and not String(current_anim).is_empty() and anim_player.has_animation(current_anim):
		anim_player.play(current_anim)
		anim_player.seek(current_pos, true)


static func _library_needs_normal_wrapping(lib: AnimationLibrary) -> bool:
	for anim_name in lib.get_animation_list():
		var anim := lib.get_animation(anim_name)
		if anim == null:
			continue
		for track_idx in anim.get_track_count():
			if anim.track_get_type(track_idx) != Animation.TYPE_VALUE:
				continue
			if not String(anim.track_get_path(track_idx)).ends_with(":texture"):
				continue
			for key_idx in anim.track_get_key_count(track_idx):
				var value = anim.track_get_key_value(track_idx, key_idx)
				if value is Texture2D and wrap_texture(value as Texture2D) != value:
					return true
	return false


static func _wrap_library_texture_tracks(lib: AnimationLibrary) -> void:
	for anim_name in lib.get_animation_list():
		var anim := lib.get_animation(anim_name)
		if anim == null:
			continue
		for track_idx in anim.get_track_count():
			if anim.track_get_type(track_idx) != Animation.TYPE_VALUE:
				continue
			if not String(anim.track_get_path(track_idx)).ends_with(":texture"):
				continue
			for key_idx in anim.track_get_key_count(track_idx):
				var value = anim.track_get_key_value(track_idx, key_idx)
				if value is Texture2D:
					var wrapped := wrap_texture(value as Texture2D)
					if wrapped != value:
						anim.track_set_key_value(track_idx, key_idx, wrapped)


static func release_shared_resources() -> void:
	_canvas_texture_cache.clear()
	_missing_normal_paths.clear()
