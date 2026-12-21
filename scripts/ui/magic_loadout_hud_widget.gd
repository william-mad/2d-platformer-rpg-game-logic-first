class_name MagicLoadoutHudWidget
extends Control

## Compact RPG bottom-right HUD dock showing the player's 4 Magical Skillset
## Loadouts ([1] [2] [3] [4] + [Q] cycle hint) and the active loadout's I/II/III
## charge-tier spells. Appears once Mana is awakened.

const PROGRESSION_PATH: String = "/root/ProgressionSystem"
const PIXEL_FONT_PATH: String = "res://fonts/theme_showcase/PixelifySans-Variable.ttf"

const COLOR_PANEL_BG := Color(0.08, 0.10, 0.125, 0.90)
const COLOR_SLOT_BG := Color(0.11, 0.135, 0.165, 0.92)
const COLOR_SLOT_EMPTY_BG := Color(0.08, 0.095, 0.115, 0.78)
const COLOR_BORDER_MUTED := Color(0.32, 0.36, 0.42, 0.85)
const COLOR_TEXT_LIGHT := Color(0.96, 0.96, 0.92, 1.0)
const COLOR_TEXT_MUTED := Color(0.68, 0.74, 0.80, 0.88)
const COLOR_TIER_CHARGED := Color(1.0, 0.92, 0.56, 1.0)

const WIDGET_WIDTH: float = 186.0
const WIDGET_HEIGHT: float = 64.0
const SWITCH_FLASH_SECONDS: float = 0.42
const DEFAULT_AUTO_HIDE_DELAY_SECONDS: float = 3.0
const DEFAULT_FADE_OUT_SECONDS: float = 0.55

@export var auto_hide_enabled: bool = true
@export_range(0.5, 15.0, 0.1) var auto_hide_delay_seconds: float = DEFAULT_AUTO_HIDE_DELAY_SECONDS
@export_range(0.1, 3.0, 0.05) var fade_out_seconds: float = DEFAULT_FADE_OUT_SECONDS

var _root_vbox: VBoxContainer
var _header_panel: PanelContainer
var _header_style: StyleBoxFlat
var _active_label: Label
var _tier_boxes: Array[Dictionary] = []
var _slot_cards: Array[Dictionary] = []
var _cycle_hint_panel: PanelContainer
var _cycle_key_label: Label
var _font: Font
var _connected_progression: Node
var _connected_settings: Node

var _active_slot_index: int = 0
var _active_loadout: Dictionary = {}
var _all_loadouts: Array[Dictionary] = []
var _charge_tier: int = 0
var _charging_active: bool = false
var _flash_remaining: float = 0.0
var _flash_accent: Color = Color(0.42, 0.78, 0.44, 1.0)
var _idle_visible_remaining: float = 0.0
var _fade_remaining: float = 0.0
var _is_revealed: bool = false


func _ready() -> void:
	name = "MagicLoadoutHudWidget"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -(WIDGET_WIDTH + 24.0)
	offset_right = -24.0
	offset_top = -(WIDGET_HEIGHT + 20.0)
	offset_bottom = -20.0

	if ResourceLoader.exists(PIXEL_FONT_PATH):
		_font = load(PIXEL_FONT_PATH) as Font

	_build_ui()
	_ensure_connected()
	_hide_immediately()
	refresh_now(false)


func _exit_tree() -> void:
	_disconnect_progression()
	_disconnect_settings()


func _process(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	var needs_tick := false
	if _flash_remaining > 0.0:
		_flash_remaining = maxf(0.0, _flash_remaining - dt)
		_refresh_visual_styles()
		if _flash_remaining > 0.0:
			needs_tick = true

	if auto_hide_enabled and _is_revealed:
		if _charging_active:
			_idle_visible_remaining = maxf(auto_hide_delay_seconds, 0.1)
			_fade_remaining = maxf(fade_out_seconds, 0.05)
			modulate.a = 1.0
			needs_tick = true
		elif _idle_visible_remaining > 0.0:
			_idle_visible_remaining = maxf(0.0, _idle_visible_remaining - dt)
			modulate.a = 1.0
			needs_tick = true
		elif _fade_remaining > 0.0:
			_fade_remaining = maxf(0.0, _fade_remaining - dt)
			var fade_den := maxf(fade_out_seconds, 0.05)
			modulate.a = clampf(_fade_remaining / fade_den, 0.0, 1.0)
			if _fade_remaining <= 0.0:
				_hide_immediately()
			else:
				needs_tick = true
		else:
			_hide_immediately()

	if not needs_tick:
		set_process(false)


func refresh_now(reveal: bool = false) -> void:
	_ensure_connected()
	var progression := _connected_progression as GameProgressionSystem
	if progression == null or not progression.is_mana_awakened():
		_hide_immediately()
		_active_loadout = {}
		_all_loadouts.clear()
		return

	_active_slot_index = progression.get_active_magic_loadout_index()
	_all_loadouts = progression.get_all_magic_loadouts()
	_active_loadout = progression.get_active_magic_loadout()
	_apply_loadout_data(progression)
	if reveal or not auto_hide_enabled:
		reveal_temporarily(auto_hide_delay_seconds)
	elif not _is_revealed:
		visible = false


func reveal_temporarily(duration_seconds: float = -1.0) -> void:
	_ensure_connected()
	var progression := _connected_progression as GameProgressionSystem
	if progression == null or not progression.is_mana_awakened():
		_hide_immediately()
		return
	var hold := auto_hide_delay_seconds if duration_seconds < 0.0 else duration_seconds
	_is_revealed = true
	_idle_visible_remaining = maxf(hold, 0.1)
	_fade_remaining = maxf(fade_out_seconds, 0.05)
	modulate.a = 1.0
	visible = true
	if auto_hide_enabled or _flash_remaining > 0.0:
		set_process(true)


func _hide_immediately() -> void:
	_is_revealed = false
	_idle_visible_remaining = 0.0
	_fade_remaining = 0.0
	_flash_remaining = 0.0
	modulate.a = 0.0
	visible = false
	set_process(false)


func set_charging_mana(is_charging: bool, tier: int = 0) -> void:
	var was_charging := _charging_active
	_charging_active = is_charging
	var clamped := clampi(tier, 0, 3)
	var tier_changed := clamped != _charge_tier
	_charge_tier = clamped
	if _charging_active:
		reveal_temporarily(auto_hide_delay_seconds)
	elif was_charging and _is_revealed:
		_idle_visible_remaining = maxf(auto_hide_delay_seconds, 0.1)
		_fade_remaining = maxf(fade_out_seconds, 0.05)
		set_process(true)
	if tier_changed:
		_refresh_visual_styles()


func set_charge_tier(tier: int) -> void:
	var clamped := clampi(tier, 0, 3)
	if clamped == _charge_tier:
		return
	_charge_tier = clamped
	if clamped > 0:
		reveal_temporarily(auto_hide_delay_seconds)
	_refresh_visual_styles()


func trigger_switch_flash(slot_index: int, loadout: Dictionary = {}) -> void:
	_active_slot_index = clampi(slot_index, 0, ProgressionIds.MAGIC_LOADOUT_SLOT_COUNT - 1)
	if not loadout.is_empty():
		_active_loadout = loadout.duplicate(true)
	_flash_accent = _active_loadout.get("accent_color", Color(0.42, 0.78, 0.44, 1.0)) as Color
	_flash_remaining = SWITCH_FLASH_SECONDS
	refresh_now(true)
	set_process(true)


func get_hud_state() -> Dictionary:
	var slot_summaries: Array[Dictionary] = []
	for item in _all_loadouts:
		slot_summaries.append({
			"slot_index": int(item.get("slot_index", 0)),
			"hotkey_label": String(item.get("hotkey_label", "")),
			"display_name": String(item.get("display_name", "")),
			"element_id": StringName(item.get("element_id", &"empty")),
			"has_any_spell": bool(item.get("has_any_spell", false)),
			"max_tier": int(item.get("max_tier", 0)),
			"is_active": bool(item.get("is_active", false)),
		})
	return {
		"visible": visible,
		"modulate_alpha": modulate.a,
		"auto_hide_enabled": auto_hide_enabled,
		"idle_remaining": _idle_visible_remaining,
		"charging_active": _charging_active,
		"active_slot_index": _active_slot_index,
		"active_hotkey": String(_active_loadout.get("hotkey_label", str(_active_slot_index + 1))),
		"active_display_name": String(_active_loadout.get("display_name", "")),
		"active_element_id": StringName(_active_loadout.get("element_id", &"empty")),
		"active_label_text": _active_label.text if _active_label != null else "",
		"charge_tier": _charge_tier,
		"flash_active": _flash_remaining > 0.0,
		"slots": slot_summaries,
	}


func _build_ui() -> void:
	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "LoadoutDockVBox"
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.add_theme_constant_override("separation", 3)
	add_child(_root_vbox)

	# Top compact strip: active school name + I / II / III spell preview sockets.
	_header_panel = PanelContainer.new()
	_header_panel.name = "ActiveLoadoutHeader"
	_header_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_panel.custom_minimum_size = Vector2(0.0, 24.0)
	_header_style = StyleBoxFlat.new()
	_header_style.bg_color = COLOR_PANEL_BG
	_header_style.border_width_left = 3
	_header_style.border_width_top = 1
	_header_style.border_width_right = 1
	_header_style.border_width_bottom = 1
	_header_style.border_color = COLOR_BORDER_MUTED
	_header_style.set_corner_radius_all(3)
	_header_style.content_margin_left = 6.0
	_header_style.content_margin_right = 5.0
	_header_style.content_margin_top = 2.0
	_header_style.content_margin_bottom = 2.0
	_header_panel.add_theme_stylebox_override("panel", _header_style)
	_root_vbox.add_child(_header_panel)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 4)
	_header_panel.add_child(header_row)

	_active_label = Label.new()
	_active_label.name = "ActiveSchoolLabel"
	_active_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_active_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_active_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_active_label.clip_text = true
	if _font != null:
		_active_label.add_theme_font_override("font", _font)
	_active_label.add_theme_font_size_override("font_size", 10)
	_active_label.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	_active_label.text = "[1] EARTH"
	header_row.add_child(_active_label)

	var tier_romans := ["I", "II", "III"]
	_tier_boxes.clear()
	for idx in range(3):
		var tier_panel := PanelContainer.new()
		tier_panel.name = "TierPip_%d" % (idx + 1)
		tier_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tier_panel.custom_minimum_size = Vector2(20.0, 20.0)
		var t_style := StyleBoxFlat.new()
		t_style.bg_color = COLOR_SLOT_EMPTY_BG
		t_style.border_color = COLOR_BORDER_MUTED
		t_style.set_border_width_all(1)
		t_style.set_corner_radius_all(2)
		t_style.content_margin_left = 1.0
		t_style.content_margin_right = 1.0
		t_style.content_margin_top = 1.0
		t_style.content_margin_bottom = 1.0
		tier_panel.add_theme_stylebox_override("panel", t_style)

		var t_icon := TextureRect.new()
		t_icon.name = "Icon"
		t_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t_icon.custom_minimum_size = Vector2(16.0, 16.0)
		t_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tier_panel.add_child(t_icon)

		var t_lbl := Label.new()
		t_lbl.name = "Roman"
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _font != null:
			t_lbl.add_theme_font_override("font", _font)
		t_lbl.add_theme_font_size_override("font_size", 8)
		t_lbl.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
		t_lbl.text = tier_romans[idx]
		tier_panel.add_child(t_lbl)

		header_row.add_child(tier_panel)
		_tier_boxes.append({
			"tier": idx + 1,
			"panel": tier_panel,
			"style": t_style,
			"icon": t_icon,
			"label": t_lbl,
			"filled": false,
		})

	# Bottom row: 4 hotkey slot tiles [1] [2] [3] [4] + [Q] cycle hint badge.
	var slots_row := HBoxContainer.new()
	slots_row.name = "LoadoutSlotsRow"
	slots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_row.add_theme_constant_override("separation", 4)
	_root_vbox.add_child(slots_row)

	_slot_cards.clear()
	for slot_idx in range(ProgressionIds.MAGIC_LOADOUT_SLOT_COUNT):
		var card := Panel.new()
		card.name = "LoadoutSlot_%d" % (slot_idx + 1)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size = Vector2(36.0, 34.0)
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = COLOR_SLOT_BG
		card_style.border_color = COLOR_BORDER_MUTED
		card_style.set_border_width_all(1)
		card_style.set_corner_radius_all(3)
		card.add_theme_stylebox_override("panel", card_style)

		var elem_bar := ColorRect.new()
		elem_bar.name = "ElementStrip"
		elem_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elem_bar.anchor_left = 0.0
		elem_bar.anchor_right = 1.0
		elem_bar.anchor_top = 1.0
		elem_bar.anchor_bottom = 1.0
		elem_bar.offset_left = 2.0
		elem_bar.offset_right = -2.0
		elem_bar.offset_top = -4.0
		elem_bar.offset_bottom = -1.0
		elem_bar.color = COLOR_BORDER_MUTED
		card.add_child(elem_bar)

		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.position = Vector2(7.0, 4.0)
		icon.size = Vector2(22.0, 22.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.add_child(icon)

		var empty_dot := Label.new()
		empty_dot.name = "EmptyDot"
		empty_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_dot.position = Vector2(0.0, 3.0)
		empty_dot.size = Vector2(36.0, 24.0)
		empty_dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _font != null:
			empty_dot.add_theme_font_override("font", _font)
		empty_dot.add_theme_font_size_override("font_size", 11)
		empty_dot.add_theme_color_override("font_color", Color(0.45, 0.50, 0.56, 0.65))
		empty_dot.text = "·"
		card.add_child(empty_dot)

		var key_bg := ColorRect.new()
		key_bg.name = "KeycapBg"
		key_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_bg.position = Vector2(2.0, 2.0)
		key_bg.size = Vector2(10.0, 10.0)
		key_bg.color = Color(0.05, 0.07, 0.09, 0.90)
		card.add_child(key_bg)

		var key_lbl := Label.new()
		key_lbl.name = "KeycapLabel"
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_lbl.position = Vector2(1.0, 0.0)
		key_lbl.size = Vector2(12.0, 12.0)
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _font != null:
			key_lbl.add_theme_font_override("font", _font)
		key_lbl.add_theme_font_size_override("font_size", 8)
		key_lbl.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
		key_lbl.text = str(slot_idx + 1)
		card.add_child(key_lbl)

		slots_row.add_child(card)
		_slot_cards.append({
			"slot_index": slot_idx,
			"card": card,
			"style": card_style,
			"elem_bar": elem_bar,
			"icon": icon,
			"empty_dot": empty_dot,
			"key_bg": key_bg,
			"key_lbl": key_lbl,
			"accent": COLOR_BORDER_MUTED,
			"has_spell": false,
		})

	# Tiny [Q] cycle key hint tile at the right end of the dock.
	_cycle_hint_panel = PanelContainer.new()
	_cycle_hint_panel.name = "CycleKeyHint"
	_cycle_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cycle_hint_panel.custom_minimum_size = Vector2(24.0, 34.0)
	var q_style := StyleBoxFlat.new()
	q_style.bg_color = Color(0.07, 0.09, 0.11, 0.84)
	q_style.border_color = Color(0.38, 0.44, 0.50, 0.72)
	q_style.set_border_width_all(1)
	q_style.set_corner_radius_all(3)
	q_style.content_margin_left = 2.0
	q_style.content_margin_right = 2.0
	q_style.content_margin_top = 2.0
	q_style.content_margin_bottom = 2.0
	_cycle_hint_panel.add_theme_stylebox_override("panel", q_style)
	slots_row.add_child(_cycle_hint_panel)

	var q_vbox := VBoxContainer.new()
	q_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	q_vbox.add_theme_constant_override("separation", 0)
	_cycle_hint_panel.add_child(q_vbox)

	_cycle_key_label = Label.new()
	_cycle_key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cycle_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font != null:
		_cycle_key_label.add_theme_font_override("font", _font)
	_cycle_key_label.add_theme_font_size_override("font_size", 10)
	_cycle_key_label.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
	_cycle_key_label.text = _resolve_action_short_label(&"cycle_magic_loadout", "Q")
	q_vbox.add_child(_cycle_key_label)

	var q_sub := Label.new()
	q_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font != null:
		q_sub.add_theme_font_override("font", _font)
	q_sub.add_theme_font_size_override("font_size", 7)
	q_sub.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	q_sub.text = "⇄"
	q_vbox.add_child(q_sub)


func _apply_loadout_data(progression: GameProgressionSystem) -> void:
	var active_name := String(_active_loadout.get("display_name", "EMPTY"))
	var active_key := String(_active_loadout.get("hotkey_label", str(_active_slot_index + 1)))
	if _active_label != null:
		_active_label.text = "[%s] %s" % [active_key, active_name]
	if _cycle_key_label != null:
		_cycle_key_label.text = _resolve_action_short_label(&"cycle_magic_loadout", "Q")

	# Populate I / II / III tier preview icons for the active loadout.
	var active_tiers: Dictionary = _active_loadout.get("tiers", {})
	for t_info in _tier_boxes:
		var tier_num := int(t_info["tier"])
		var spell_id := StringName(active_tiers.get(tier_num, &""))
		var def := progression.get_ability_definition(spell_id) if spell_id != &"" else null
		var icon_rect := t_info["icon"] as TextureRect
		var lbl := t_info["label"] as Label
		t_info["filled"] = def != null
		if def != null and def.icon != null:
			icon_rect.texture = def.icon
			icon_rect.visible = true
			lbl.visible = false
		else:
			icon_rect.texture = null
			icon_rect.visible = false
			lbl.visible = true

	# Populate the 4 slot cards.
	for card_info in _slot_cards:
		var s_idx := int(card_info["slot_index"])
		var loadout := _all_loadouts[s_idx] if s_idx < _all_loadouts.size() else {}
		var primary_id := StringName(loadout.get("primary_ability_id", &""))
		var def := progression.get_ability_definition(primary_id) if primary_id != &"" else null
		var has_spell := bool(loadout.get("has_any_spell", false))
		var accent: Color = loadout.get("accent_color", COLOR_BORDER_MUTED) as Color
		card_info["has_spell"] = has_spell
		card_info["accent"] = accent

		var icon_rect := card_info["icon"] as TextureRect
		var empty_dot := card_info["empty_dot"] as Label
		var key_lbl := card_info["key_lbl"] as Label
		var key_bg := card_info["key_bg"] as ColorRect
		var slot_key := String(loadout.get("hotkey_label", str(s_idx + 1)))
		if key_lbl != null:
			key_lbl.text = slot_key
			var badge_w := 10.0 if slot_key.length() <= 1 else (16.0 if slot_key.length() == 2 else 22.0)
			key_lbl.size.x = badge_w + 2.0
			if key_bg != null:
				key_bg.size.x = badge_w
		if def != null and def.icon != null:
			icon_rect.texture = def.icon
			icon_rect.visible = true
			empty_dot.visible = false
		else:
			icon_rect.texture = null
			icon_rect.visible = false
			empty_dot.visible = true

	_refresh_visual_styles()


func _refresh_visual_styles() -> void:
	var active_accent: Color = _active_loadout.get("accent_color", COLOR_BORDER_MUTED) as Color
	var flash_ratio := clampf(_flash_remaining / SWITCH_FLASH_SECONDS, 0.0, 1.0)
	var header_border := active_accent.lerp(Color.WHITE, flash_ratio * 0.65)
	if _header_style != null:
		_header_style.border_color = header_border
		_header_style.bg_color = COLOR_PANEL_BG.lerp(active_accent.darkened(0.68), flash_ratio * 0.55)
	if _active_label != null:
		_active_label.add_theme_color_override("font_color", active_accent.lightened(0.45).lerp(Color.WHITE, flash_ratio * 0.5))

	for t_info in _tier_boxes:
		var tier_num := int(t_info["tier"])
		var filled := bool(t_info["filled"])
		var t_style := t_info["style"] as StyleBoxFlat
		var t_icon := t_info["icon"] as TextureRect
		var charged := filled and _charge_tier >= tier_num
		var exact_charged := filled and _charge_tier == tier_num
		if exact_charged:
			t_style.bg_color = active_accent.darkened(0.35)
			t_style.border_color = COLOR_TIER_CHARGED
			t_style.set_border_width_all(2)
		elif charged:
			t_style.bg_color = active_accent.darkened(0.55)
			t_style.border_color = active_accent.lightened(0.25)
			t_style.set_border_width_all(1)
		elif filled:
			t_style.bg_color = COLOR_SLOT_BG
			t_style.border_color = active_accent.darkened(0.15)
			t_style.set_border_width_all(1)
		else:
			t_style.bg_color = COLOR_SLOT_EMPTY_BG
			t_style.border_color = Color(0.24, 0.28, 0.32, 0.72)
			t_style.set_border_width_all(1)
		if t_icon != null:
			t_icon.modulate = Color(1.0, 1.0, 1.0, 1.0) if (charged or filled) else Color(0.6, 0.6, 0.6, 0.5)

	for card_info in _slot_cards:
		var s_idx := int(card_info["slot_index"])
		var is_active := s_idx == _active_slot_index
		var has_spell := bool(card_info["has_spell"])
		var accent: Color = card_info["accent"] as Color
		var style := card_info["style"] as StyleBoxFlat
		var elem_bar := card_info["elem_bar"] as ColorRect
		var icon_rect := card_info["icon"] as TextureRect
		var key_bg := card_info["key_bg"] as ColorRect
		var key_lbl := card_info["key_lbl"] as Label

		if is_active:
			var border_col := accent.lightened(0.20).lerp(Color.WHITE, flash_ratio * 0.7)
			style.bg_color = accent.darkened(0.62).lerp(accent.darkened(0.28), flash_ratio)
			style.border_color = border_col
			style.set_border_width_all(2)
			elem_bar.color = border_col
			key_bg.color = accent.darkened(0.15)
			key_lbl.add_theme_color_override("font_color", Color.WHITE)
			if icon_rect != null:
				icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
		elif has_spell:
			style.bg_color = COLOR_SLOT_BG
			style.border_color = accent.darkened(0.32)
			style.set_border_width_all(1)
			elem_bar.color = accent.darkened(0.15)
			key_bg.color = Color(0.06, 0.08, 0.10, 0.90)
			key_lbl.add_theme_color_override("font_color", COLOR_TEXT_LIGHT)
			if icon_rect != null:
				icon_rect.modulate = Color(0.84, 0.86, 0.88, 0.86)
		else:
			style.bg_color = COLOR_SLOT_EMPTY_BG
			style.border_color = Color(0.24, 0.28, 0.32, 0.72)
			style.set_border_width_all(1)
			elem_bar.color = Color(0.22, 0.26, 0.30, 0.55)
			key_bg.color = Color(0.05, 0.07, 0.09, 0.78)
			key_lbl.add_theme_color_override("font_color", COLOR_TEXT_MUTED)


func _ensure_connected() -> void:
	_connect_settings()
	var prog := get_node_or_null(PROGRESSION_PATH)
	if prog == null or prog == _connected_progression:
		return
	_disconnect_progression()
	_connected_progression = prog
	var active_cb := Callable(self, "_on_active_loadout_changed")
	if prog.has_signal(&"active_magic_loadout_changed") and not prog.is_connected(&"active_magic_loadout_changed", active_cb):
		prog.connect(&"active_magic_loadout_changed", active_cb)
	var updated_cb := Callable(self, "_on_loadout_updated")
	if prog.has_signal(&"magic_loadout_updated") and not prog.is_connected(&"magic_loadout_updated", updated_cb):
		prog.connect(&"magic_loadout_updated", updated_cb)
	var ability_cb := Callable(self, "_on_progression_changed")
	if prog.has_signal(&"ability_unlocked") and not prog.is_connected(&"ability_unlocked", ability_cb):
		prog.connect(&"ability_unlocked", ability_cb)
	var restored_cb := Callable(self, "_on_progression_restored")
	if prog.has_signal(&"progression_restored") and not prog.is_connected(&"progression_restored", restored_cb):
		prog.connect(&"progression_restored", restored_cb)


func _disconnect_progression() -> void:
	if _connected_progression == null or not is_instance_valid(_connected_progression):
		_connected_progression = null
		return
	for pair in [
		[&"active_magic_loadout_changed", "_on_active_loadout_changed"],
		[&"magic_loadout_updated", "_on_loadout_updated"],
		[&"ability_unlocked", "_on_progression_changed"],
		[&"progression_restored", "_on_progression_restored"],
	]:
		var sig_name: StringName = pair[0]
		var cb := Callable(self, String(pair[1]))
		if _connected_progression.has_signal(sig_name) and _connected_progression.is_connected(sig_name, cb):
			_connected_progression.disconnect(sig_name, cb)
	_connected_progression = null


func _on_active_loadout_changed(slot_index: int, loadout: Dictionary) -> void:
	trigger_switch_flash(slot_index, loadout)


func _on_loadout_updated(_slot_index: int, _loadout: Dictionary) -> void:
	refresh_now(true)


func _on_progression_changed(ability_id: StringName, def: Resource) -> void:
	var ability_def := def as AbilityDefinition
	var should_reveal := (
		ability_id == ProgressionIds.ABILITY_BASIC_MAGIC
		or (ability_def != null and ability_def.spell_tier > 0)
	)
	refresh_now(should_reveal)


func _on_progression_restored() -> void:
	_charging_active = false
	_charge_tier = 0
	_hide_immediately()
	refresh_now(false)


func _connect_settings() -> void:
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null or settings == _connected_settings:
		return
	_disconnect_settings()
	_connected_settings = settings
	var cb := Callable(self, "_on_input_bindings_changed")
	if settings.has_signal(&"input_bindings_changed") and not settings.is_connected(&"input_bindings_changed", cb):
		settings.connect(&"input_bindings_changed", cb)


func _disconnect_settings() -> void:
	if _connected_settings == null or not is_instance_valid(_connected_settings):
		_connected_settings = null
		return
	var cb := Callable(self, "_on_input_bindings_changed")
	if _connected_settings.has_signal(&"input_bindings_changed") and _connected_settings.is_connected(&"input_bindings_changed", cb):
		_connected_settings.disconnect(&"input_bindings_changed", cb)
	_connected_settings = null


func _on_input_bindings_changed(action_name: StringName) -> void:
	if action_name == &"" or action_name in [
		&"magic_loadout_1",
		&"magic_loadout_2",
		&"magic_loadout_3",
		&"magic_loadout_4",
		&"cycle_magic_loadout",
	]:
		refresh_now()


func _resolve_action_short_label(action_name: StringName, fallback: String) -> String:
	if InputMap.has_action(action_name):
		var events := InputMap.action_get_events(action_name)
		if not events.is_empty():
			var label := GameSettingsSystem.format_event_short_label_static(events[0])
			if not label.is_empty():
				return label
	return fallback
