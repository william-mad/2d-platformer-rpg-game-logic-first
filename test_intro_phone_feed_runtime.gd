extends SceneTree

const FEED := preload("res://scenes/ui/phone_social_feed.tscn")
const INTRO := preload("res://scenes/levels/intro_walk_interlude.tscn")
var failures: Array[String] = []
var likes := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if "--pc-capture" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(754, 496)
		root.content_scale_size = root.size
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var feed: PhoneSocialFeed = FEED.instantiate()
	root.add_child(feed)
	feed.set_process(false)
	feed.post_liked.connect(func(_index: int): likes += 1)
	_expect(feed.size == Vector2(248, 248) and feed.content.size == feed.size and feed.content.clip_contents, "standalone content is still a clipped, marginless 248px square")
	_expect(not feed.clip_contents and feed.shine_strength > 0.0 and feed.shine_strength < 0.2, "only the faint shine can draw outside the image window")
	_expect(feed.get_post_count() == 3 and feed.first_post.get_node("Placeholder").visible, "future artwork has three visible placeholders")
	Input.action_press(&"crouch")
	feed._process(0.5)
	Input.action_release(&"crouch")
	_expect(feed.scroll_offset == 180.0, "held Down scrolls through the image roll")
	_expect(feed.first_post.position.y == -180.0 and feed.second_post.position.y == 68.0, "images touch edge to edge during scrolling")
	Input.action_press(&"up")
	feed._process(0.25)
	Input.action_release(&"up")
	_expect(feed.scroll_offset == 90.0, "Up scrolls back")
	feed.scroll_by(-10000)
	_expect(feed.scroll_offset == 0.0, "scroll clamps at first image")
	feed.scroll_by(10000)
	_expect(feed.scroll_offset == 496.0 and not feed.second_post.visible, "scroll clamps at last image without a blank page")
	feed.scroll_by(120.0, true)
	_expect(feed.get_bottom_overscroll() > 0.0 and feed._loading_indicator.visible, "scrolling past the last image reveals the bottom loading indicator")
	feed._start_overscroll_snap_back()
	feed._snap_back_tween.custom_step(feed.overscroll_snap_back_seconds + 0.05)
	_expect(is_equal_approx(feed.scroll_offset, 496.0) and not feed._loading_indicator.visible, "releasing overscroll snaps smoothly back up to the last image")
	feed._input(_like_event(true))
	feed._input(_like_event(true))
	_expect(likes == 1 and feed.heart.visible and feed.heart.is_playing(), "Z starts one big-heart animation per fresh press")
	_expect(feed.heart.sprite_frames.get_frame_count(&"like") == 6, "like uses the existing six-frame large heart")
	feed._heart_tween.custom_step(0.24)
	_expect(feed.heart.scale == Vector2.ONE, "heart stays native size throughout the animation")
	feed._input(_like_event(false))
	feed._input(_like_event(true))
	_expect(likes == 2, "release rearms another like")
	feed.scroll_by(-20)
	_expect(not feed.heart.visible, "scrolling dismisses a heart rather than attaching it to a different image")
	# The selected image is the most visible post. Its own center moves with
	# the roll; clamp only when the full 64px heart would cross a window edge.
	for sample: Vector2 in [Vector2(80, 44), Vector2(120, 32), Vector2(128, 216), Vector2(168, 204)]:
		feed.scroll_by(sample.x - feed.scroll_offset)
		feed.like_current_post()
		_expect(feed.heart.position == Vector2(124, sample.y), "heart follows the current image center at offset %d" % sample.x)
		var heart_bounds := Rect2(feed.heart.position - Vector2(32, 32), Vector2(64, 64))
		_expect(Rect2(Vector2.ZERO, feed.size).encloses(heart_bounds), "whole native heart stays inside the frame at offset %d" % sample.x)
	var likes_before_pause := likes
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	feed.images = [texture]
	_expect(feed.first_post.texture == texture and not feed.first_post.get_node("Placeholder").visible, "authored textures replace placeholders directly")
	_expect(feed.first_post.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED and feed.scroll_offset == 0.0, "art fills the square and content replacement clamps scroll")
	paused = true
	feed.like_current_post()
	_expect(likes == likes_before_pause, "pause blocks feed interactions")
	paused = false
	feed.fade_seconds = 0.01
	feed.deactivate()
	feed.like_current_post()
	_expect(likes == likes_before_pause, "deactivating blocks likes immediately during fade-out")
	await create_timer(0.04).timeout
	await process_frame
	await process_frame
	_expect(not feed.visible, "feed fades out and hides")
	feed.free()

	var intro: IntroWalkInterlude = INTRO.instantiate()
	intro.next_scene_path = ""
	intro.phone_feed_delay_seconds = 2.0
	root.add_child(intro)
	current_scene = intro
	intro.set_process(false)
	intro.player.set_process(false)
	intro.player.set_physics_process(false)
	var walk := intro.player.get_node("States/Walk") as PlayerStateWalk
	_expect(is_equal_approx(walk.walk_speed, 60.0), "only this intro player walks at the slower authored 60px/s")
	intro.player.direction = Vector2.RIGHT
	walk.physics_update_before_move(0.016)
	_expect(is_equal_approx(intro.player.velocity.x, 60.0), "actual walk physics uses the slower intro pace")
	_expect(not intro.phone_feed.visible, "feed starts hidden after the phone-call handoff")
	_expect(intro.phone_feed.anchor_left == 0.0 and intro.phone_feed.offset_left == 32.0 and intro.phone_feed.offset_top == 46.0, "feed sits on the left side so the player can scroll with the left thumb and walk with the right")
	intro._process(1.0)
	_expect(not intro.phone_feed.visible, "feed waits for its authored post-call delay")
	intro._process(1.1)
	_expect(intro.phone_feed.visible and intro.phone_feed._active, "feed fades in during the post-call walk")
	if "--pc-capture" in OS.get_cmdline_user_args():
		await create_timer(0.8).timeout
		intro.phone_feed.scroll_by(80)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/pc-phone-feed-scroll.png")
		intro.phone_feed.like_current_post()
		intro.phone_feed._heart_tween.custom_step(0.24)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/pc-phone-feed-like.png")
	intro._begin_scripted_approach()
	_expect(not intro.phone_feed._active, "headlight sequence disables and fades the feed")
	intro._restore_player_and_hud_profile()
	_expect(is_equal_approx(walk.walk_run_speed_ratio, 0.9), "leaving the intro restores the normal walk configuration")
	intro.queue_free()
	await process_frame
	await process_frame
	if failures.is_empty(): print("INTRO_PHONE_FEED_RUNTIME_OK")
	quit(0 if failures.is_empty() else 1)

func _like_event(pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"attack"
	event.pressed = pressed
	return event

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
