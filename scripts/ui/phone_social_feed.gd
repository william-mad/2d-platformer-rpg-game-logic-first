@tool
class_name PhoneSocialFeed extends Control

signal post_liked(index: int)
signal current_post_changed(index: int)

const SIDE := 248.0
const PLACEHOLDER_COLORS: Array[Color] = [Color("4a6570"), Color("79606c"), Color("626e58")]

@export_group("Content")
## Drop future artwork here in feed order. Cover mode fills the square edge to
## edge; a non-square image is center-cropped, never stretched or letterboxed.
@export var images: Array[Texture2D] = []:
	set(value):
		images = value
		_liked_posts.clear()
		_kill_snap_back()
		scroll_offset = clampf(scroll_offset, 0.0, get_max_scroll())
		_refresh_posts()
@export_range(1, 20, 1) var placeholder_count := 3:
	set(value):
		placeholder_count = value
		_refresh_posts()
@export_group("Controls and Timing")
@export var up_action: StringName = &"up"
@export var down_action: StringName = &"crouch"
@export var like_action: StringName = &"attack"
@export_range(60.0, 900.0, 10.0, "suffix:px/s") var scroll_speed := 360.0
@export_range(0.0, 3.0, 0.05, "suffix:s") var fade_seconds := 0.7
@export var active_on_start := true
@export_range(32.0, 140.0, 2.0, "suffix:px") var bottom_overscroll_max := 76.0
@export_range(0.08, 0.6, 0.02, "suffix:s") var overscroll_snap_back_seconds := 0.28
@export_range(0.2, 1.0, 0.05) var overscroll_resistance := 0.55

@export_group("Faint Edge Shine")
@export_range(0.0, 0.35, 0.01) var shine_strength := 0.14:
	set(value):
		shine_strength = value
		queue_redraw()
@export_range(0, 20, 1, "suffix:px") var shine_radius := 10:
	set(value):
		shine_radius = value
		queue_redraw()
@export var shine_color := Color(0.8, 0.9, 1.0, 1.0):
	set(value):
		shine_color = value
		queue_redraw()

@onready var content: Control = $Content
@onready var first_post: TextureRect = $Content/FirstPost
@onready var second_post: TextureRect = $Content/SecondPost
@onready var heart: AnimatedSprite2D = $Content/Heart
@onready var heart_burst_fx: PixelHeartBurstFX = get_node_or_null("Content/HeartBurstFX") as PixelHeartBurstFX
var scroll_offset := 0.0
var _active := false
var _like_armed := true
var _liked_posts: Dictionary = {}
var _last_reported_post: int = -1
var _fade_tween: Tween
var _heart_tween: Tween
var _snap_back_tween: Tween
var _loading_indicator: _BottomLoadingIndicator
var _touch_index: int = -1
var _touch_start_pos: Vector2 = Vector2.ZERO
var _touch_last_y: float = 0.0
var _touch_dragged: bool = false
const TOUCH_DRAG_THRESHOLD := 10.0


func _ready() -> void:
	# Only the image/heart window clips. The root may draw a faint exterior glow
	# without adding margins to the 248px content or letting posts escape it.
	clip_contents = false
	content.clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.hide()
	_ensure_loading_indicator()
	if heart_burst_fx != null:
		heart_burst_fx.auto_process = false
		heart_burst_fx.clear()
	_refresh_posts()
	if Engine.is_editor_hint():
		set_process(false)
		set_process_input(false)
	else:
		_active = active_on_start
		_like_armed = not Input.is_action_pressed(like_action)
		visible = active_on_start
		modulate.a = 1.0 if active_on_start else 0.0
		set_process(_active)


func activate() -> void:
	if not is_node_ready():
		return
	_kill_fade()
	visible = true
	_active = true
	_like_armed = not Input.is_action_pressed(like_action)
	set_process(true)
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_fade_tween.tween_property(self, "modulate:a", 1.0, fade_seconds)
	_last_reported_post = get_current_post()
	current_post_changed.emit(_last_reported_post)


func deactivate() -> void:
	_active = false
	_touch_index = -1
	_touch_dragged = false
	_last_reported_post = -1
	set_process(false)
	_stop_heart()
	_kill_snap_back()
	_kill_fade()
	_fade_tween = create_tween()
	# Input processing is already stopped, but its dismissal still needs to
	# animate. Pause with the tree, not with this inactive feed's process flag.
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_fade_tween.tween_property(self, "modulate:a", 0.0, fade_seconds)
	_fade_tween.tween_callback(hide)


func get_post_count() -> int:
	return images.size() if not images.is_empty() else maxi(placeholder_count, 1)


func get_current_post() -> int:
	return clampi(roundi(scroll_offset / SIDE), 0, get_post_count() - 1)


func is_post_liked(index: int) -> bool:
	return bool(_liked_posts.get(index, false))


func _process(delta: float) -> void:
	if not _can_interact():
		return
	var direction := Input.get_axis(up_action, down_action)
	if not is_zero_approx(direction):
		scroll_by(direction * scroll_speed * delta, direction > 0.0 or get_bottom_overscroll() > 0.0)
	elif get_bottom_overscroll() > 0.0 and _touch_index < 0:
		if _snap_back_tween == null or not _snap_back_tween.is_valid():
			_start_overscroll_snap_back()
	if _loading_indicator != null and _loading_indicator.visible:
		_loading_indicator.spinner_angle = fmod(_loading_indicator.spinner_angle + delta * 6.5, TAU)
		_loading_indicator.queue_redraw()


func _input(event: InputEvent) -> void:
	if not _can_interact():
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if _touch_index < 0 and get_global_rect().has_point(touch.position):
				_touch_index = touch.index
				_touch_start_pos = touch.position
				_touch_last_y = touch.position.y
				_touch_dragged = false
				get_viewport().set_input_as_handled()
		elif touch.index == _touch_index:
			var was_tap := not _touch_dragged
			_touch_index = -1
			_touch_dragged = false
			if was_tap and get_global_rect().has_point(touch.position):
				like_current_post()
			elif get_bottom_overscroll() > 0.0:
				_start_overscroll_snap_back()
			get_viewport().set_input_as_handled()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _touch_index:
		var delta_y := drag.position.y - _touch_last_y
		_touch_last_y = drag.position.y
		if drag.position.distance_to(_touch_start_pos) >= TOUCH_DRAG_THRESHOLD:
			_touch_dragged = true
		scroll_by(-delta_y, true)
		get_viewport().set_input_as_handled()
		return
	if event.is_action(like_action):
		get_viewport().set_input_as_handled()
		if event.is_action_released(like_action):
			_like_armed = true
		elif event.is_action_pressed(like_action) and _like_armed and not event.is_echo():
			_like_armed = false
			like_current_post()
	elif event.is_action(up_action) or event.is_action(down_action):
		get_viewport().set_input_as_handled()


func _can_interact() -> bool:
	if not _active or not is_inside_tree() or not is_visible_in_tree() or get_tree().paused:
		return false
	# The interlude intentionally holds world time. Only a real dialogue/modal
	# owns these keys over the feed; a story clock/world hold alone must not block it.
	var dialogue := get_node_or_null("/root/DialogueController")
	return dialogue == null or not dialogue.is_dialogue_active()


func get_max_scroll() -> float:
	return SIDE * (get_post_count() - 1)


func get_bottom_overscroll() -> float:
	return maxf(scroll_offset - get_max_scroll(), 0.0)


func scroll_by(pixels: float, allow_overscroll: bool = false) -> void:
	_kill_snap_back()
	var max_scroll := get_max_scroll()
	var max_limit := max_scroll + bottom_overscroll_max if allow_overscroll else max_scroll
	var applied := pixels
	if allow_overscroll and pixels > 0.0 and scroll_offset >= max_scroll:
		applied *= overscroll_resistance
	var next := clampf(scroll_offset + applied, 0.0, max_limit)
	if is_equal_approx(next, scroll_offset):
		return
	scroll_offset = next
	_stop_heart()
	_refresh_posts()
	var current_post := get_current_post()
	if current_post != _last_reported_post:
		_last_reported_post = current_post
		current_post_changed.emit(current_post)


func like_current_post() -> void:
	if not _can_interact():
		return
	var post_index := get_current_post()
	_liked_posts[post_index] = true
	_refresh_posts()
	_stop_heart()
	heart.show()
	heart.modulate.a = 1.0
	heart.scale = Vector2.ONE
	heart.position = get_heart_position(post_index)
	heart.frame = 0
	heart.frame_progress = 0.0
	heart.play(&"like")
	# Keep all six frames at native size. Center on the selected scrolling post,
	# not the fixed window, and clamp the full animation inside the frame edges.
	_heart_tween = create_tween().set_parallel(true)
	if heart_burst_fx != null:
		heart_burst_fx.play_insta_like(heart.position)
		_heart_tween.tween_method(heart_burst_fx.set_elapsed, 0.0, 0.78, 0.78)
	_heart_tween.tween_property(heart, "modulate:a", 0.0, 0.3).set_delay(0.48)
	_heart_tween.chain().tween_callback(_finish_heart)
	post_liked.emit(post_index)


func get_heart_position(post_index: int) -> Vector2:
	# Size the safe inset using every frame, not only the current pose: animation
	# must never clip a larger frame when a post's center is near the top/bottom.
	var half_size := Vector2.ZERO
	for frame in range(heart.sprite_frames.get_frame_count(&"like")):
		var texture := heart.sprite_frames.get_frame_texture(&"like", frame)
		if texture != null:
			half_size = half_size.max(texture.get_size() * 0.5)
	var image_center := Vector2(SIDE * 0.5, post_index * SIDE - scroll_offset + SIDE * 0.5)
	return image_center.clamp(half_size, Vector2.ONE * SIDE - half_size).round()


func _draw() -> void:
	# Quiet, static falloff outside the square. No added image border, pulse or
	# per-frame processing: Inspector edits redraw it, and the feed's fade owns it.
	for radius in range(shine_radius, 0, -1):
		var falloff := float(shine_radius - radius + 1) / maxf(shine_radius, 1.0)
		var color := shine_color
		color.a *= shine_strength * falloff * falloff
		draw_rect(Rect2(Vector2.ZERO, Vector2.ONE * SIDE).grow(radius), color, false, 1.0)


func _refresh_posts() -> void:
	if not is_inside_tree() or not is_node_ready():
		return
	var max_scroll := get_max_scroll()
	scroll_offset = clampf(scroll_offset, 0.0, max_scroll + bottom_overscroll_max)
	var overscroll := get_bottom_overscroll()
	if overscroll > 0.0:
		_set_post(first_post, get_post_count() - 1, -overscroll)
		second_post.visible = false
	else:
		var first_index := floori(scroll_offset / SIDE)
		var y := -fmod(scroll_offset, SIDE)
		# Virtualize the strip: just two full-bleed image nodes regardless of how
		# many images are authored, with no margins or blank gaps during scrolling.
		_set_post(first_post, first_index, y)
		_set_post(second_post, first_index + 1, y + SIDE)
	_update_loading_indicator(overscroll)


func _ensure_loading_indicator() -> void:
	if _loading_indicator != null and is_instance_valid(_loading_indicator):
		return
	_loading_indicator = _BottomLoadingIndicator.new()
	_loading_indicator.name = "BottomLoadingIndicator"
	_loading_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_indicator.visible = false
	content.add_child(_loading_indicator)
	var heart_index := heart.get_index()
	if heart_index >= 0:
		content.move_child(_loading_indicator, heart_index)


func _update_loading_indicator(overscroll: float) -> void:
	if _loading_indicator == null or not is_instance_valid(_loading_indicator):
		return
	var visible_now := overscroll > 0.5
	_loading_indicator.visible = visible_now
	if not visible_now:
		return
	var strip_height := ceilf(overscroll)
	_loading_indicator.position = Vector2(0.0, SIDE - strip_height)
	_loading_indicator.size = Vector2(SIDE, strip_height)
	_loading_indicator.reveal_ratio = clampf(overscroll / 32.0, 0.0, 1.0)
	_loading_indicator.queue_redraw()


func _start_overscroll_snap_back() -> void:
	_kill_snap_back()
	var max_scroll := get_max_scroll()
	if scroll_offset <= max_scroll:
		return
	_snap_back_tween = create_tween()
	_snap_back_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_snap_back_tween.set_trans(Tween.TRANS_CUBIC)
	_snap_back_tween.set_ease(Tween.EASE_OUT)
	_snap_back_tween.tween_method(_set_scroll_offset_from_tween, scroll_offset, max_scroll, overscroll_snap_back_seconds)


func _set_scroll_offset_from_tween(value: float) -> void:
	scroll_offset = value
	_refresh_posts()


func _kill_snap_back() -> void:
	if _snap_back_tween != null and _snap_back_tween.is_valid():
		_snap_back_tween.kill()


func _set_post(post: TextureRect, index: int, y: float) -> void:
	post.visible = index < get_post_count()
	if not post.visible:
		return
	post.position = Vector2(0.0, roundf(y))
	post.size = Vector2.ONE * SIDE
	post.texture = images[index] if not images.is_empty() else null
	var placeholder := post.get_node("Placeholder") as ColorRect
	placeholder.visible = post.texture == null
	placeholder.color = PLACEHOLDER_COLORS[index % PLACEHOLDER_COLORS.size()]
	placeholder.get_node("Label").text = "IMAGE %02d\nArtwork to come" % (index + 1)
	var liked_heart := post.get_node_or_null("LikedHeart") as TextureRect
	if liked_heart != null:
		liked_heart.visible = post.texture != null and bool(_liked_posts.get(index, false))


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()


func _finish_heart() -> void:
	if is_instance_valid(heart):
		heart.stop()
		heart.hide()
	if heart_burst_fx != null and is_instance_valid(heart_burst_fx):
		heart_burst_fx.clear()


func _stop_heart() -> void:
	if _heart_tween != null and _heart_tween.is_valid():
		_heart_tween.kill()
	_finish_heart()


func _exit_tree() -> void:
	_active = false
	_kill_snap_back()
	_kill_fade()
	_stop_heart()

class _BottomLoadingIndicator extends Control:
	var spinner_angle := 0.0
	var reveal_ratio := 0.0

	func _draw() -> void:
		if size.y <= 1.0 or reveal_ratio <= 0.01:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.08, 0.92 * reveal_ratio), true)
		var center := size * 0.5
		var outer_r := minf(12.0, maxf(size.y * 0.32, 6.0))
		var inner_r := outer_r * 0.52
		var spoke_count := 12
		for i in range(spoke_count):
			var frac := float(i) / float(spoke_count)
			var angle := spinner_angle + frac * TAU
			var dir := Vector2(cos(angle), sin(angle))
			var alpha := (0.22 + 0.78 * frac) * reveal_ratio
			draw_line(center + dir * inner_r, center + dir * outer_r, Color(0.92, 0.94, 0.98, alpha), 2.0, true)

