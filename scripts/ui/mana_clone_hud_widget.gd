class_name ManaCloneHudWidget
extends Control

## Unobtrusive RPG HUD status pill displayed in PlayerHud while the player's
## Mana Clone is active. Shows remaining duration, reserved mana, and whether
## the clone is currently covering Mom at home or helping with a chore.

const PLAYER_CLONE_PATH: String = "/root/PlayerCloneSystem"
const MOTHER_CARE_PATH: String = "/root/MotherCareSystem"
const CLONE_ICON_PATH: String = "res://images/system/ui/skill_icons/mana_clone.png"
const PIXEL_FONT_PATH: String = "res://ui/fonts/PixelifySans-Variable.ttf"

const COLOR_PANEL_BG := Color(0.08, 0.11, 0.145, 0.90)
const COLOR_ACCENT_COVERING := Color(0.32, 0.88, 0.84, 1.0)
const COLOR_ACCENT_ACTIVE := Color(0.46, 0.72, 0.96, 1.0)
const COLOR_ACCENT_WARNING := Color(0.92, 0.56, 0.24, 1.0)
const COLOR_TEXT_LIGHT := Color(0.95, 0.97, 0.98, 1.0)
const COLOR_TEXT_MUTED := Color(0.76, 0.86, 0.90, 0.92)

const WIDGET_WIDTH: float = 236.0
const WIDGET_HEIGHT: float = 34.0

var _panel: PanelContainer
var _panel_style: StyleBoxFlat
var _icon_rect: TextureRect
var _title_label: Label
var _detail_label: Label
var _duration_track: ColorRect
var _duration_fill: ColorRect
var _connected_system: Node
var _font: Font
var _icon_texture: Texture2D
var _last_snapshot: Dictionary = {}


func _ready() -> void:
	name = "ManaCloneHudWidget"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = 18.0
	offset_top = 104.0
	offset_right = 18.0 + WIDGET_WIDTH
	offset_bottom = 104.0 + WIDGET_HEIGHT

	if ResourceLoader.exists(PIXEL_FONT_PATH):
		_font = load(PIXEL_FONT_PATH) as Font
	if ResourceLoader.exists(CLONE_ICON_PATH):
		_icon_texture = load(CLONE_ICON_PATH) as Texture2D

	_build_ui()
	_ensure_connected()
	refresh_now()


func _exit_tree() -> void:
	_disconnect_system()


func _process(_delta: float) -> void:
	if _connected_system == null or not is_instance_valid(_connected_system):
		_ensure_connected()
	if _connected_system != null and _connected_system.has_method("is_active") and bool(_connected_system.call("is_active")):
		refresh_now()


func refresh_now() -> void:
	_ensure_connected()
	if _connected_system == null or not _connected_system.has_method("get_snapshot"):
		visible = false
		return
	var snap: Dictionary = _connected_system.call("get_snapshot")
	_apply_snapshot(snap)


func get_hud_state() -> Dictionary:
	return {
		"visible": visible,
		"active": bool(_last_snapshot.get("active", false)),
		"covering_home": bool(_last_snapshot.get("covering_home", false)),
		"remaining_duration_game_hours": float(_last_snapshot.get("remaining_duration_game_hours", 0.0)),
		"mana_reserve_cost": float(_last_snapshot.get("mana_reserve_cost", 0.0)),
		"mana_reserve_slots": int(_last_snapshot.get("mana_reserve_slots", 0)),
		"clone_hp": float(_last_snapshot.get("clone_hp", 0.0)),
		"clone_max_hp": float(_last_snapshot.get("clone_max_hp", 0.0)),
		"in_combat": bool(_last_snapshot.get("in_combat", false)),
		"swap_unlocked": bool(_last_snapshot.get("swap_unlocked", false)),
		"swap_cooldown_remaining": float(_last_snapshot.get("swap_cooldown_remaining", 0.0)),
		"title_text": _title_label.text if _title_label != null else "",
		"detail_text": _detail_label.text if _detail_label != null else "",
	}


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "CloneCard"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = COLOR_PANEL_BG
	_panel_style.border_width_left = 3
	_panel_style.border_width_top = 1
	_panel_style.border_width_right = 1
	_panel_style.border_width_bottom = 1
	_panel_style.border_color = COLOR_ACCENT_COVERING
	_panel_style.set_corner_radius_all(3)
	_panel_style.content_margin_left = 6.0
	_panel_style.content_margin_right = 6.0
	_panel_style.content_margin_top = 3.0
	_panel_style.content_margin_bottom = 3.0
	_panel.add_theme_stylebox_override("panel", _panel_style)
	add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 6)
	_panel.add_child(hbox)

	_icon_rect = TextureRect.new()
	_icon_rect.name = "CloneIcon"
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.custom_minimum_size = Vector2(22.0, 22.0)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_rect.texture = _icon_texture
	hbox.add_child(_icon_rect)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 1)
	hbox.add_child(vbox)

	_title_label = Label.new()
	_title_label.name = "CloneTitle"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		_title_label.add_theme_font_override("font", _font)
	_title_label.add_theme_font_size_override("font_size", 10)
	_title_label.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	_title_label.text = "CLONE · 4.0h · -100 MP"
	vbox.add_child(_title_label)

	_detail_label = Label.new()
	_detail_label.name = "CloneDetail"
	_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		_detail_label.add_theme_font_override("font", _font)
	_detail_label.add_theme_font_size_override("font_size", 9)
	_detail_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_detail_label.clip_text = true
	_detail_label.text = "Covering Home"
	vbox.add_child(_detail_label)

	_duration_track = ColorRect.new()
	_duration_track.name = "DurationTrack"
	_duration_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duration_track.custom_minimum_size = Vector2(0.0, 3.0)
	_duration_track.color = Color(0.16, 0.22, 0.28, 0.90)
	vbox.add_child(_duration_track)

	_duration_fill = ColorRect.new()
	_duration_fill.name = "DurationFill"
	_duration_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duration_fill.anchor_bottom = 1.0
	_duration_fill.anchor_right = 1.0
	_duration_fill.color = COLOR_ACCENT_COVERING
	_duration_track.add_child(_duration_fill)


func _ensure_connected() -> void:
	var sys := get_node_or_null(PLAYER_CLONE_PATH)
	if sys == null or sys == _connected_system:
		return
	_disconnect_system()
	_connected_system = sys
	var cb := Callable(self, "_on_clone_state_changed")
	if sys.has_signal(&"clone_state_changed") and not sys.is_connected(&"clone_state_changed", cb):
		sys.connect(&"clone_state_changed", cb)


func _disconnect_system() -> void:
	if _connected_system == null or not is_instance_valid(_connected_system):
		_connected_system = null
		return
	var cb := Callable(self, "_on_clone_state_changed")
	if _connected_system.has_signal(&"clone_state_changed") and _connected_system.is_connected(&"clone_state_changed", cb):
		_connected_system.disconnect(&"clone_state_changed", cb)
	_connected_system = null


func _on_clone_state_changed(snapshot: Dictionary) -> void:
	_apply_snapshot(snapshot)


func _apply_snapshot(snapshot: Dictionary) -> void:
	_last_snapshot = snapshot.duplicate(true)
	var is_active := bool(snapshot.get("active", false))
	visible = is_active
	if not is_active:
		return

	var rem_h := maxf(float(snapshot.get("remaining_duration_game_hours", 0.0)), 0.0)
	var ratio := clampf(float(snapshot.get("duration_ratio", 0.0)), 0.0, 1.0)
	var reserve := roundi(float(snapshot.get("mana_reserve_cost", 0.0)))
	var slots := int(snapshot.get("mana_reserve_slots", 1))
	var swap_unlocked := bool(snapshot.get("swap_unlocked", false))
	var swap_cd := maxf(float(snapshot.get("swap_cooldown_remaining", 0.0)), 0.0)
	var is_live := bool(snapshot.get("is_live", false))
	var in_combat := bool(snapshot.get("in_combat", false))
	var hp_now := ceili(maxf(float(snapshot.get("clone_hp", 3.0)), 0.0))
	var hp_max := maxi(ceili(float(snapshot.get("clone_max_hp", 3.0))), 1)
	var covering := bool(snapshot.get("covering_home", false))
	var task_label := String(snapshot.get("assigned_task_label", "")).strip_edges()

	var curfew_blocking := false
	var mother_care := get_node_or_null(MOTHER_CARE_PATH)
	if mother_care != null and mother_care.has_method("is_curfew_active") and bool(mother_care.call("is_curfew_active")):
		var cfg = mother_care.call("get_config") if mother_care.has_method("get_config") else null
		if cfg != null and not bool(cfg.get("clone_fools_mom_past_curfew")):
			curfew_blocking = true

	var accent := COLOR_ACCENT_WARNING if (in_combat or curfew_blocking or rem_h <= 0.5 or hp_now <= 1) else (COLOR_ACCENT_COVERING if covering else COLOR_ACCENT_ACTIVE)
	if _panel_style != null:
		_panel_style.border_color = accent
	if _duration_fill != null:
		_duration_fill.color = accent
		_duration_fill.anchor_right = ratio
		_duration_fill.offset_right = 0.0

	if _title_label != null:
		var slot_tag := "%d Slot" % slots if slots == 1 else "%d Slots" % slots
		var hp_tag := " · HP %d/%d" % [hp_now, hp_max] if (in_combat or hp_now < hp_max) else ""
		_title_label.text = "CLONE · %.1fh · -%d MP (%s)%s" % [rem_h, reserve, slot_tag, hp_tag]
	if _detail_label != null:
		var swap_prefix := ""
		if swap_unlocked:
			var swap_key := _resolve_swap_key_label()
			if not is_live:
				swap_prefix = "Other Area · "
			elif swap_cd > 0.05:
				swap_prefix = "Swap %.1fs · " % swap_cd
			else:
				swap_prefix = "[%s] Swap · " % swap_key
		if in_combat:
			_detail_label.text = "%sFighting Monster · HP %d/%d" % [swap_prefix, hp_now, hp_max]
		elif curfew_blocking:
			_detail_label.text = "%sCurfew — Mom won't be fooled!" % swap_prefix
		elif covering:
			_detail_label.text = (
				"%sCovering Home · %s" % [swap_prefix, task_label]
				if not task_label.is_empty()
				else "%sCovering Home · Assisting Mom" % swap_prefix
			)
		else:
			_detail_label.text = (
				"%sActive · %s" % [swap_prefix, task_label]
				if not task_label.is_empty()
				else "%sActive · Away from Home" % swap_prefix
			)


func _resolve_swap_key_label() -> String:
	if InputMap.has_action(&"swap_mana_clone"):
		var events := InputMap.action_get_events(&"swap_mana_clone")
		if not events.is_empty():
			var label := GameSettingsSystem.format_event_short_label_static(events[0])
			if not label.is_empty():
				return label
	return "F"
