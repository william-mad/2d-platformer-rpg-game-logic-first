class_name MotherCareHudWidget
extends Control

## Handcrafted, low-profile RPG HUD widget for the "Nurturing Mother" Anxiety
## & Curfew system. Integrated into PlayerHud's bottom-left corner so it stays
## legible at a glance without overlapping vitals, needs, or dialogue overlays.

const MotherCareConfigScript = preload("res://scripts/resources/mother_care_config.gd")
const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const DIALOGUE_CONTROLLER_PATH: String = "/root/DialogueController"
const MOM_PROFILE_PATH: String = "res://data/character_profiles/mom.tres"
const PIXEL_FONT_PATH: String = "res://ui/fonts/PixelifySans-Variable.ttf"

const PORTRAIT_WARM_PATH: String = "res://images/dialog/portraits/expressions/mom_standard/mom_standard_r3c4_12.png"
const PORTRAIT_WORRIED_PATH: String = "res://images/dialog/portraits/expressions/mom_standard/mom_standard_r2c1_05.png"
const PORTRAIT_ANXIOUS_PATH: String = "res://images/dialog/portraits/expressions/mom_elaborate/mom_elaborate_r3c1_09.png"
const PORTRAIT_TIRED_PATH: String = "res://images/dialog/portraits/expressions/mom_standard/mom_standard_r3c1_09.png"
const PORTRAIT_STERN_PATH: String = "res://images/dialog/portraits/expressions/mom_standard/mom_standard_r2c2_06.png"

const COLOR_PANEL_BG := Color(0.115, 0.095, 0.075, 0.90)
const COLOR_PANEL_CURFEW_BG := Color(0.095, 0.105, 0.175, 0.92)
const COLOR_CALM := Color(0.45, 0.64, 0.45, 1.0)
const COLOR_CONCERNED := Color(0.90, 0.70, 0.30, 1.0)
const COLOR_WORRIED := Color(0.86, 0.44, 0.25, 1.0)
const COLOR_SEARCHING := Color(0.84, 0.30, 0.30, 1.0)
const COLOR_CURFEW := Color(0.64, 0.72, 0.96, 1.0)
const COLOR_CURFEW_GOLD := Color(0.95, 0.82, 0.46, 1.0)
const COLOR_TEXT_CREAM := Color(1.0, 0.945, 0.824, 1.0)
const COLOR_TEXT_MUTED := Color(0.84, 0.78, 0.66, 0.92)

const NOTICE_DURATION_SECONDS: float = 4.2
const WIDGET_WIDTH_COMPACT: float = 166.0
const WIDGET_WIDTH_EXPANDED: float = 228.0
const WIDGET_HEIGHT: float = 42.0

var _card_panel: PanelContainer
var _card_style: StyleBoxFlat
var _portrait_frame: PanelContainer
var _portrait_frame_style: StyleBoxFlat
var _portrait_rect: TextureRect
var _status_label: Label
var _substatus_label: Label
var _meter_track: ColorRect
var _meter_fill: ColorRect
var _curfew_badge_panel: PanelContainer
var _curfew_badge_style: StyleBoxFlat
var _curfew_badge_label: Label
var _curfew_moon_icon: _MoonEmblemControl
var _status_pip: _StatusPipControl

var _notice_panel: PanelContainer
var _notice_style: StyleBoxFlat
var _notice_heading: Label
var _notice_detail: Label
var _notice_remaining: float = 0.0
var _last_notice: Dictionary = {}

var _textures: Dictionary = {}
var _font: Font
var _connected_system: Node
var _current_tier: StringName = MotherCareConfigScript.TIER_CALM
var _current_anxiety: float = 0.0
var _displayed_ratio: float = 0.0
var _target_ratio: float = 0.0
var _curfew_active: bool = false
var _is_searching: bool = false
var _sprint_chase_active: bool = false
var _curfew_strikes: int = 0
var _excluded_scene: bool = false
var _current_expression: StringName = &"warm"
var _current_accent: Color = COLOR_CALM
var _pulse_time: float = 0.0


func _ready() -> void:
	name = "MotherCareHudWidget"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchor cleanly at bottom-left inside PlayerHud/Control (accounting for Control's +8 offset).
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 12.0
	offset_right = 12.0 + WIDGET_WIDTH_EXPANDED
	offset_top = -104.0
	offset_bottom = -20.0

	_load_assets()
	_build_ui()
	_ensure_connected()
	_refresh_from_system()


func _exit_tree() -> void:
	_disconnect_system()
	if _portrait_rect != null and is_instance_valid(_portrait_rect):
		_portrait_rect.texture = null
	_textures.clear()
	_font = null


func _process(delta: float) -> void:
	if _connected_system == null or not is_instance_valid(_connected_system):
		_ensure_connected()

	var safe_delta := maxf(delta, 0.0)
	_pulse_time += safe_delta
	_displayed_ratio = lerpf(_displayed_ratio, _target_ratio, clampf(safe_delta * 10.0, 0.0, 1.0))
	if _meter_fill != null:
		_meter_fill.anchor_right = clampf(_displayed_ratio, 0.0, 1.0)

	_update_visibility()
	_update_pulse_visuals()
	_update_notice_timer(safe_delta)


func refresh_now() -> void:
	_ensure_connected()
	_refresh_from_system()
	_displayed_ratio = _target_ratio
	if _meter_fill != null:
		_meter_fill.anchor_right = clampf(_displayed_ratio, 0.0, 1.0)
	_update_visibility()


func show_care_notice(heading: String, detail: String, accent_color: Color = COLOR_CONCERNED, duration: float = NOTICE_DURATION_SECONDS) -> void:
	if _notice_panel == null or not is_instance_valid(_notice_panel):
		return
	_notice_style.border_color = accent_color
	_notice_heading.text = heading
	_notice_heading.add_theme_color_override("font_color", accent_color.lightened(0.22))
	_notice_detail.text = detail
	_notice_remaining = maxf(duration, 0.5)
	_last_notice = {
		"heading": heading,
		"detail": detail,
		"accent_color": accent_color,
	}
	_notice_panel.visible = true
	_notice_panel.modulate.a = 1.0


func clear_care_notice() -> void:
	_notice_remaining = 0.0
	if _notice_panel != null and is_instance_valid(_notice_panel):
		_notice_panel.visible = false
	_update_visibility()


func get_hud_state() -> Dictionary:
	return {
		"visible": visible,
		"card_visible": _card_panel != null and _card_panel.visible,
		"tier": _current_tier,
		"anxiety": _current_anxiety,
		"anxiety_ratio": _target_ratio,
		"status_text": _status_label.text if _status_label != null else "",
		"substatus_text": _substatus_label.text if _substatus_label != null else "",
		"curfew_active": _curfew_active,
		"curfew_badge_visible": _curfew_badge_panel != null and _curfew_badge_panel.visible,
		"curfew_badge_text": _curfew_badge_label.text if _curfew_badge_label != null else "",
		"portrait_expression": _current_expression,
		"portrait_loaded": _portrait_rect != null and _portrait_rect.texture != null,
		"notice_visible": _notice_panel != null and _notice_panel.visible,
		"last_notice": _last_notice.duplicate(true),
		"accent_color": _current_accent,
		"card_rect": _card_panel.get_global_rect() if _card_panel != null else Rect2(),
	}


func _load_assets() -> void:
	for entry in [
		[&"warm", PORTRAIT_WARM_PATH],
		[&"worried", PORTRAIT_WORRIED_PATH],
		[&"anxious", PORTRAIT_ANXIOUS_PATH],
		[&"tired", PORTRAIT_TIRED_PATH],
		[&"stern", PORTRAIT_STERN_PATH],
	]:
		var key: StringName = entry[0]
		var path: String = entry[1]
		if ResourceLoader.exists(path):
			_textures[key] = load(path) as Texture2D

	if ResourceLoader.exists(MOM_PROFILE_PATH):
		var profile = load(MOM_PROFILE_PATH)
		if profile != null:
			var fallback_tex = profile.get("portrait")
			if fallback_tex is Texture2D:
				_textures[&"fallback"] = fallback_tex

	if ResourceLoader.exists(PIXEL_FONT_PATH):
		_font = load(PIXEL_FONT_PATH) as Font


func _build_ui() -> void:
	# 1. Diegetic care notification toast positioned directly above the Mom status pill.
	_notice_panel = PanelContainer.new()
	_notice_panel.name = "MotherCareNotice"
	_notice_panel.visible = false
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.anchor_left = 0.0
	_notice_panel.anchor_right = 0.0
	_notice_panel.anchor_top = 0.0
	_notice_panel.anchor_bottom = 0.0
	_notice_panel.offset_left = 0.0
	_notice_panel.offset_top = -12.0
	_notice_panel.offset_right = 248.0
	_notice_panel.offset_bottom = 34.0

	_notice_style = StyleBoxFlat.new()
	_notice_style.bg_color = Color(0.10, 0.088, 0.072, 0.93)
	_notice_style.border_width_left = 3
	_notice_style.border_width_top = 1
	_notice_style.border_width_right = 1
	_notice_style.border_width_bottom = 1
	_notice_style.border_color = COLOR_CONCERNED
	_notice_style.set_corner_radius_all(3)
	_notice_style.content_margin_left = 8.0
	_notice_style.content_margin_right = 8.0
	_notice_style.content_margin_top = 4.0
	_notice_style.content_margin_bottom = 4.0
	_notice_panel.add_theme_stylebox_override("panel", _notice_style)
	add_child(_notice_panel)

	var notice_rows := VBoxContainer.new()
	notice_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_rows.add_theme_constant_override("separation", 1)
	_notice_panel.add_child(notice_rows)

	_notice_heading = Label.new()
	_notice_heading.name = "NoticeHeading"
	_notice_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		_notice_heading.add_theme_font_override("font", _font)
	_notice_heading.add_theme_font_size_override("font_size", 11)
	_notice_heading.add_theme_color_override("font_color", COLOR_TEXT_CREAM)
	notice_rows.add_child(_notice_heading)

	_notice_detail = Label.new()
	_notice_detail.name = "NoticeDetail"
	_notice_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font != null:
		_notice_detail.add_theme_font_override("font", _font)
	_notice_detail.add_theme_font_size_override("font_size", 10)
	_notice_detail.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	notice_rows.add_child(_notice_detail)

	# 2. Main compact Mom care card anchored at the bottom of this container.
	_card_panel = PanelContainer.new()
	_card_panel.name = "MotherCareCard"
	_card_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_panel.anchor_left = 0.0
	_card_panel.anchor_right = 0.0
	_card_panel.anchor_top = 1.0
	_card_panel.anchor_bottom = 1.0
	_card_panel.offset_left = 0.0
	_card_panel.offset_top = -WIDGET_HEIGHT
	_card_panel.offset_right = WIDGET_WIDTH_COMPACT
	_card_panel.offset_bottom = 0.0

	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = COLOR_PANEL_BG
	_card_style.border_width_left = 2
	_card_style.border_width_top = 1
	_card_style.border_width_right = 1
	_card_style.border_width_bottom = 1
	_card_style.border_color = COLOR_CALM
	_card_style.set_corner_radius_all(4)
	_card_style.content_margin_left = 5.0
	_card_style.content_margin_right = 7.0
	_card_style.content_margin_top = 4.0
	_card_style.content_margin_bottom = 4.0
	_card_panel.add_theme_stylebox_override("panel", _card_style)
	add_child(_card_panel)

	var card_vbox := VBoxContainer.new()
	card_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_theme_constant_override("separation", 3)
	_card_panel.add_child(card_vbox)

	var content_row := HBoxContainer.new()
	content_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_row.add_theme_constant_override("separation", 6)
	card_vbox.add_child(content_row)

	# Portrait frame with Mom's expression texture.
	_portrait_frame = PanelContainer.new()
	_portrait_frame.name = "PortraitFrame"
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.custom_minimum_size = Vector2(30.0, 30.0)
	_portrait_frame_style = StyleBoxFlat.new()
	_portrait_frame_style.bg_color = Color(0.18, 0.14, 0.11, 1.0)
	_portrait_frame_style.set_border_width_all(1)
	_portrait_frame_style.border_color = Color(0.86, 0.56, 0.24, 0.92)
	_portrait_frame_style.set_corner_radius_all(3)
	_portrait_frame_style.set_content_margin_all(1.0)
	_portrait_frame.add_theme_stylebox_override("panel", _portrait_frame_style)
	content_row.add_child(_portrait_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.name = "MomPortrait"
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.custom_minimum_size = Vector2(26.0, 26.0)
	_portrait_frame.add_child(_portrait_rect)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 0)
	content_row.add_child(text_col)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 4)
	text_col.add_child(header_row)

	_status_pip = _StatusPipControl.new()
	_status_pip.name = "StatusPip"
	_status_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pip.custom_minimum_size = Vector2(8.0, 12.0)
	header_row.add_child(_status_pip)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	if _font != null:
		_status_label.add_theme_font_override("font", _font)
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", COLOR_TEXT_CREAM)
	_status_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	_status_label.add_theme_constant_override("shadow_offset_x", 1)
	_status_label.add_theme_constant_override("shadow_offset_y", 1)
	header_row.add_child(_status_label)

	_substatus_label = Label.new()
	_substatus_label.name = "SubstatusLabel"
	_substatus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_substatus_label.clip_text = true
	if _font != null:
		_substatus_label.add_theme_font_override("font", _font)
	_substatus_label.add_theme_font_size_override("font_size", 9)
	_substatus_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	text_col.add_child(_substatus_label)

	# Integrated sleek hairline anxiety ribbon along the bottom of the card.
	_meter_track = ColorRect.new()
	_meter_track.name = "AnxietyRibbonTrack"
	_meter_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_track.custom_minimum_size = Vector2(0.0, 3.0)
	_meter_track.color = Color(0.06, 0.05, 0.04, 0.85)
	card_vbox.add_child(_meter_track)

	_meter_fill = ColorRect.new()
	_meter_fill.name = "AnxietyRibbonFill"
	_meter_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_fill.anchor_left = 0.0
	_meter_fill.anchor_top = 0.0
	_meter_fill.anchor_right = 0.0
	_meter_fill.anchor_bottom = 1.0
	_meter_fill.offset_left = 0.0
	_meter_fill.offset_top = 0.0
	_meter_fill.offset_right = 0.0
	_meter_fill.offset_bottom = 0.0
	_meter_fill.color = COLOR_CALM
	_meter_track.add_child(_meter_fill)

	# 3. Moonlit Curfew Badge tucked beside the right edge of the main card after 22:00.
	_curfew_badge_panel = PanelContainer.new()
	_curfew_badge_panel.name = "CurfewBadge"
	_curfew_badge_panel.visible = false
	_curfew_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curfew_badge_panel.anchor_left = 0.0
	_curfew_badge_panel.anchor_right = 0.0
	_curfew_badge_panel.anchor_top = 1.0
	_curfew_badge_panel.anchor_bottom = 1.0
	_curfew_badge_panel.offset_left = WIDGET_WIDTH_COMPACT + 6.0
	_curfew_badge_panel.offset_top = -24.0
	_curfew_badge_panel.offset_right = WIDGET_WIDTH_COMPACT + 100.0
	_curfew_badge_panel.offset_bottom = -2.0

	_curfew_badge_style = StyleBoxFlat.new()
	_curfew_badge_style.bg_color = Color(0.10, 0.115, 0.21, 0.94)
	_curfew_badge_style.set_border_width_all(1)
	_curfew_badge_style.border_color = COLOR_CURFEW_GOLD
	_curfew_badge_style.set_corner_radius_all(3)
	_curfew_badge_style.content_margin_left = 6.0
	_curfew_badge_style.content_margin_right = 6.0
	_curfew_badge_style.content_margin_top = 2.0
	_curfew_badge_style.content_margin_bottom = 2.0
	_curfew_badge_panel.add_theme_stylebox_override("panel", _curfew_badge_style)
	add_child(_curfew_badge_panel)

	var badge_row := HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_theme_constant_override("separation", 4)
	_curfew_badge_panel.add_child(badge_row)

	_curfew_moon_icon = _MoonEmblemControl.new()
	_curfew_moon_icon.name = "MoonIcon"
	_curfew_moon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curfew_moon_icon.custom_minimum_size = Vector2(10.0, 12.0)
	badge_row.add_child(_curfew_moon_icon)

	_curfew_badge_label = Label.new()
	_curfew_badge_label.name = "CurfewLabel"
	_curfew_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curfew_badge_label.text = "CURFEW · 06:00"
	if _font != null:
		_curfew_badge_label.add_theme_font_override("font", _font)
	_curfew_badge_label.add_theme_font_size_override("font_size", 9)
	_curfew_badge_label.add_theme_color_override("font_color", COLOR_CURFEW_GOLD)
	badge_row.add_child(_curfew_badge_label)


func _ensure_connected() -> void:
	var system := get_node_or_null(MOTHER_CARE_PATH)
	if system == null or system == _connected_system:
		return
	_disconnect_system()
	_connected_system = system
	_connect_signal(system, &"anxiety_changed", "_on_anxiety_changed")
	_connect_signal(system, &"anxiety_tier_changed", "_on_anxiety_tier_changed")
	_connect_signal(system, &"mom_search_requested", "_on_mom_search_requested")
	_connect_signal(system, &"mom_search_resolved", "_on_mom_search_resolved")
	_connect_signal(system, &"curfew_state_changed", "_on_curfew_state_changed")
	_connect_signal(system, &"curfew_warning_triggered", "_on_curfew_warning_triggered")
	_connect_signal(system, &"sleep_required_triggered", "_on_sleep_required_triggered")
	_connect_signal(system, &"care_notice_requested", "_on_care_notice_requested")
	_connect_signal(system, &"player_hide_state_changed", "_on_player_hide_state_changed")
	_connect_signal(system, &"mom_lost_track_of_player", "_on_mom_lost_track_of_player")
	_refresh_from_system()


func _disconnect_system() -> void:
	if _connected_system == null or not is_instance_valid(_connected_system):
		_connected_system = null
		return
	for pair in [
		[&"anxiety_changed", "_on_anxiety_changed"],
		[&"anxiety_tier_changed", "_on_anxiety_tier_changed"],
		[&"mom_search_requested", "_on_mom_search_requested"],
		[&"mom_search_resolved", "_on_mom_search_resolved"],
		[&"curfew_state_changed", "_on_curfew_state_changed"],
		[&"curfew_warning_triggered", "_on_curfew_warning_triggered"],
		[&"sleep_required_triggered", "_on_sleep_required_triggered"],
		[&"care_notice_requested", "_on_care_notice_requested"],
		[&"player_hide_state_changed", "_on_player_hide_state_changed"],
		[&"mom_lost_track_of_player", "_on_mom_lost_track_of_player"],
	]:
		var sig: StringName = pair[0]
		var cb := Callable(self, pair[1])
		if _connected_system.has_signal(sig) and _connected_system.is_connected(sig, cb):
			_connected_system.disconnect(sig, cb)
	_connected_system = null


func _connect_signal(source: Node, signal_name: StringName, method_name: String) -> void:
	var cb := Callable(self, method_name)
	if source.has_signal(signal_name) and not source.is_connected(signal_name, cb):
		source.connect(signal_name, cb)


func _on_anxiety_changed(_anxiety: float, _previous: float, _zone_id: StringName) -> void:
	_refresh_from_system()


func _on_anxiety_tier_changed(_tier: StringName, _previous_tier: StringName, _anxiety: float) -> void:
	_refresh_from_system()


func _on_mom_search_requested(_target_scene_path: String, _anxiety: float) -> void:
	_refresh_from_system()


func _on_mom_search_resolved(_reason: StringName, _anxiety: float) -> void:
	_refresh_from_system()


func _on_curfew_state_changed(_active: bool, _snapshot: Dictionary) -> void:
	_refresh_from_system()


func _on_curfew_warning_triggered(_strike_count: int, _snapshot: Dictionary) -> void:
	_refresh_from_system()


func _on_sleep_required_triggered(_reason: StringName, _snapshot: Dictionary) -> void:
	_refresh_from_system()


func _on_player_hide_state_changed(_hidden_from_mom: bool, _spotted: bool, _last_seen_position: Vector2) -> void:
	_refresh_from_system()


func _on_mom_lost_track_of_player(_last_seen_position: Vector2) -> void:
	_refresh_from_system()


func _on_care_notice_requested(notice: Dictionary) -> void:
	var heading := String(notice.get("heading", "Mom"))
	var detail := String(notice.get("detail", ""))
	var accent: Variant = notice.get("accent_color", COLOR_CONCERNED)
	var accent_color: Color = accent if accent is Color else COLOR_CONCERNED
	show_care_notice(heading, detail, accent_color)
	_refresh_from_system()


func _refresh_from_system() -> void:
	if _connected_system == null or not is_instance_valid(_connected_system) or not _connected_system.has_method("get_snapshot"):
		return
	var snapshot: Dictionary = _connected_system.call("get_snapshot")
	_current_anxiety = float(snapshot.get("anxiety", 0.0))
	_target_ratio = clampf(float(snapshot.get("anxiety_ratio", 0.0)), 0.0, 1.0)
	_current_tier = StringName(String(snapshot.get("tier", "CALM")))
	_curfew_active = bool(snapshot.get("curfew_active", false))
	_excluded_scene = bool(snapshot.get("excluded_scene", false))
	var zone_label := String(snapshot.get("zone_label", "Home"))
	var is_searching := bool(snapshot.get("is_searching", false))
	var sprint_chase := bool(snapshot.get("sprint_chase_active", false))
	var curfew_strikes := int(snapshot.get("curfew_catch_count", 0))
	_is_searching = is_searching
	_sprint_chase_active = sprint_chase
	_curfew_strikes = curfew_strikes

	var status_text := "Mom · Calm"
	var sub_text := "At ease · %s" % zone_label
	var accent := COLOR_CALM
	var expression := &"warm"
	var card_width := WIDGET_WIDTH_COMPACT
	var card_alpha := 0.80

	match _current_tier:
		MotherCareConfigScript.TIER_CONCERNED:
			status_text = "Mom is checking in"
			sub_text = "Watching the clock · %s" % zone_label
			accent = COLOR_CONCERNED
			expression = &"worried"
			card_width = 196.0
			card_alpha = 0.94
		MotherCareConfigScript.TIER_WORRIED:
			status_text = "Mom is worried"
			sub_text = "Stop by home soon · %s" % zone_label
			accent = COLOR_WORRIED
			expression = &"anxious"
			card_width = 204.0
			card_alpha = 0.98
		MotherCareConfigScript.TIER_SEARCHING:
			status_text = "Mom is looking for you"
			sub_text = "She's running right after you!" if sprint_chase else "She came out to find you"
			accent = COLOR_SEARCHING
			expression = &"anxious"
			card_width = WIDGET_WIDTH_EXPANDED
			card_alpha = 1.0
		_:
			if _curfew_active:
				status_text = "Bedtime · 22:00"
				sub_text = "Rest in your room until 06:00"
				accent = COLOR_CURFEW
				expression = &"tired"
				card_width = 202.0
				card_alpha = 0.96

	if is_searching and _current_tier != MotherCareConfigScript.TIER_SEARCHING:
		status_text = "Mom is looking for you"
		sub_text = "She came out to find you"
		accent = COLOR_SEARCHING
		expression = &"anxious"
		card_width = WIDGET_WIDTH_EXPANDED
		card_alpha = 1.0

	if _curfew_active and curfew_strikes >= 1:
		status_text = "Mom's final warning" if not is_searching else "Mom is coming for you!"
		sub_text = "Go to sleep right now!"
		accent = COLOR_SEARCHING
		expression = &"stern"
		card_width = WIDGET_WIDTH_EXPANDED
		card_alpha = 1.0

	if is_searching and bool(snapshot.get("player_hidden_from_mom", false)):
		status_text = "Mom is searching nearby"
		sub_text = "She can't see you · stay hidden"
		accent = COLOR_WORRIED
		expression = &"anxious"
		card_width = WIDGET_WIDTH_EXPANDED
		card_alpha = 1.0

	_current_accent = accent
	_current_expression = expression

	if _status_label != null:
		_status_label.text = status_text
	if _substatus_label != null:
		_substatus_label.text = sub_text
	if _portrait_rect != null:
		var tex: Texture2D = _textures.get(expression, _textures.get(&"fallback", null)) as Texture2D
		_portrait_rect.texture = tex
	if _card_panel != null:
		_card_panel.offset_right = card_width
		_card_panel.modulate.a = card_alpha
	if _card_style != null:
		_card_style.bg_color = COLOR_PANEL_CURFEW_BG if _curfew_active and _current_tier == MotherCareConfigScript.TIER_CALM else COLOR_PANEL_BG
		_card_style.border_color = accent
	if _portrait_frame_style != null:
		_portrait_frame_style.border_color = COLOR_CURFEW_GOLD if _curfew_active and _current_tier == MotherCareConfigScript.TIER_CALM else accent
	if _meter_fill != null:
		_meter_fill.color = accent
	if _status_pip != null:
		_status_pip.pip_color = accent
		_status_pip.queue_redraw()
	if _curfew_badge_panel != null:
		_curfew_badge_panel.visible = _curfew_active
		_curfew_badge_panel.offset_left = card_width + 6.0
		_curfew_badge_panel.offset_right = card_width + 100.0
		if _curfew_badge_label != null:
			_curfew_badge_label.text = "CURFEW · 06:00"

	_update_visibility()


func _update_visibility() -> void:
	var dialogue := get_node_or_null(DIALOGUE_CONTROLLER_PATH)
	var dialogue_active := (
		dialogue != null
		and dialogue.has_method("is_dialogue_active")
		and bool(dialogue.call("is_dialogue_active"))
	)
	var show_card := (
		_current_tier != MotherCareConfigScript.TIER_CALM
		or _curfew_active
		or _is_searching
		or _curfew_strikes >= 1
	)
	if _card_panel != null and is_instance_valid(_card_panel):
		_card_panel.visible = show_card
	if _curfew_badge_panel != null and is_instance_valid(_curfew_badge_panel):
		_curfew_badge_panel.visible = show_card and _curfew_active
	var has_notice := _notice_panel != null and is_instance_valid(_notice_panel) and _notice_panel.visible
	visible = not _excluded_scene and not dialogue_active and (show_card or has_notice)


func _update_pulse_visuals() -> void:
	if not visible or _card_style == null:
		return
	var rank := MotherCareConfigScript.get_tier_rank(_current_tier)
	if rank >= 2:
		var speed := 5.2 if rank >= 3 else 2.8
		var wave := 0.5 + 0.5 * sin(_pulse_time * speed)
		_card_style.border_color = _current_accent.lerp(Color(1.0, 0.90, 0.72, 1.0), wave * (0.48 if rank >= 3 else 0.25))
		if _status_pip != null:
			_status_pip.pulse_scale = 0.85 + wave * 0.35
			_status_pip.queue_redraw()
	elif _curfew_active:
		var wave := 0.5 + 0.5 * sin(_pulse_time * 2.0)
		if _curfew_badge_style != null:
			_curfew_badge_style.border_color = COLOR_CURFEW_GOLD.lerp(Color.WHITE, wave * 0.22)
		if _status_pip != null:
			_status_pip.pulse_scale = 1.0
			_status_pip.queue_redraw()
	else:
		if _status_pip != null and not is_equal_approx(_status_pip.pulse_scale, 1.0):
			_status_pip.pulse_scale = 1.0
			_status_pip.queue_redraw()


func _update_notice_timer(delta: float) -> void:
	if _notice_panel == null or not is_instance_valid(_notice_panel) or not _notice_panel.visible:
		return
	if not get_tree().paused:
		_notice_remaining = maxf(0.0, _notice_remaining - delta)
	if _notice_remaining <= 0.0:
		_notice_panel.visible = false
		return
	if _notice_remaining < 0.65:
		_notice_panel.modulate.a = clampf(_notice_remaining / 0.65, 0.0, 1.0)
	else:
		_notice_panel.modulate.a = 1.0


class _StatusPipControl extends Control:
	var pip_color: Color = Color(0.45, 0.64, 0.45, 1.0)
	var pulse_scale: float = 1.0

	func _draw() -> void:
		var center := size * 0.5
		var radius := 2.8 * pulse_scale
		draw_circle(center, radius + 1.2, Color(pip_color.r, pip_color.g, pip_color.b, 0.26))
		draw_circle(center, radius, pip_color)


class _MoonEmblemControl extends Control:
	func _draw() -> void:
		var center := size * 0.5
		draw_circle(center, 4.2, Color(0.98, 0.86, 0.50, 0.98))
		draw_circle(center + Vector2(2.3, -1.2), 3.3, Color(0.10, 0.115, 0.21, 1.0))
