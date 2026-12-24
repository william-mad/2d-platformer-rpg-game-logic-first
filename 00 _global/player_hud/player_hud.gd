extends CanvasLayer

@onready var hpbar: PlayerStatBar = $Control/Vitals/HealthBar
@onready var mana_bar: PlayerStatBar = $Control/Vitals/ManaBar
@onready var mana_2_bar: Range = $Control/Vitals/ManaBar/Reserve
@onready var control_root: Control = $Control
@onready var knockout_icon: TextureRect = $Control/KnockoutIcon
@onready var inventory_screen: PlayerInventoryScreen = $PlayerInventoryScreen
@onready var trade_screen: TradeScreen = $TradeScreen

const INVENTORY_ACTION: StringName = &"inventory"

const LEVEL_LABEL_SIZE := Vector2(48.0, 18.0)
const LEVEL_LABEL_POSITION := Vector2(304.0, 7.0)
const LEVEL_XP_BAR_HEIGHT := 3.0
const NEED_BAR_X := 336.0
const NEED_BAR_SIZE := Vector2(118.0, 6.0)
const NEED_ROW_GAP := 21.0
const KNOCKOUT_BAR_X := 54.0
const KNOCKOUT_BAR_Y := 98.0
const KNOCKOUT_BAR_SIZE := Vector2(218.0, 6.0)
const MANA_ATTACK_NORMAL_COLOR := Color(0.28, 0.62, 1.0, 1.0)
const MANA_ATTACK_SPECIAL_1_COLOR := Color(0.14, 0.92, 0.72, 1.0)
const MANA_ATTACK_SPECIAL_2_COLOR := Color(1.0, 0.72, 0.18, 1.0)
const MANA_ATTACK_SPECIAL_3_COLOR := Color(1.0, 0.22, 0.58, 1.0)
const MANA_FIRE_SPECIAL_1_COLOR := Color(1.0, 0.76, 0.22, 1.0)
const MANA_FIRE_SPECIAL_2_COLOR := Color(1.0, 0.44, 0.14, 1.0)
const MANA_FIRE_SPECIAL_3_COLOR := Color(1.0, 0.18, 0.16, 1.0)
const MANA_HYBRID_SPECIAL_1_COLOR := Color(0.24, 0.88, 0.96, 1.0)
const MANA_HYBRID_SPECIAL_2_COLOR := Color(0.68, 0.46, 0.98, 1.0)
const MANA_HYBRID_SPECIAL_3_COLOR := Color(0.98, 0.30, 0.82, 1.0)
const MANA_ARCANE_SPECIAL_1_COLOR := Color(0.32, 0.90, 0.94, 1.0)
const MANA_ARCANE_SPECIAL_2_COLOR := Color(0.38, 0.72, 1.0, 1.0)
const MANA_ARCANE_SPECIAL_3_COLOR := Color(0.76, 0.56, 1.0, 1.0)
const NOTICE_AWAKENING_ACCENT := Color(0.28, 0.92, 0.80, 1.0)
const NOTICE_BOOK_ACCENT := Color(0.95, 0.78, 0.36, 1.0)
const NOTICE_CLONE_ACCENT := Color(0.38, 0.86, 0.94, 1.0)
const MOTHER_CARE_WIDGET_SCRIPT := preload("res://scripts/ui/mother_care_hud_widget.gd")
const MANA_CLONE_WIDGET_SCRIPT := preload("res://scripts/ui/mana_clone_hud_widget.gd")
const MAGIC_LOADOUT_WIDGET_SCRIPT := preload("res://scripts/ui/magic_loadout_hud_widget.gd")

var hunger_bar: TextureProgressBar
var sleep_need_bar: TextureProgressBar
var knockout_bar: TextureProgressBar
var level_label: Label
var level_xp_back: ColorRect
var level_xp_fill: ColorRect
var progression_notice_panel: PanelContainer
var progression_notice_heading: Label
var progression_notice_detail: Label
var mother_care_widget: Control
var mana_clone_widget: Control
var magic_loadout_widget: Control
var _progression_notice_remaining: float = 0.0
var _last_progression_notice: Dictionary = {}
var current_mana_attack_tier := -1
var current_mana_element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH
var inventory_previous_pause_state: bool = false
var inventory_return_to_pause_menu: bool = false
var bound_player_inventory: InventoryModel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_input(true)
	set_process(false)
	_ensure_progression_widgets()
	_ensure_progression_notice_widget()
	_ensure_mother_care_widget()
	_ensure_mana_clone_widget()
	_ensure_magic_loadout_widget()
	_connect_progression_system()
	_connect_player_clone_system()
	_refresh_progression_widgets()
	_sync_mana_lock_from_progression(false)
	_update_mana_attack_color(mana_bar.value)
	inventory_screen.close_requested.connect(close_inventory)
	trade_screen.close_requested.connect(close_trade_screen)


func _process(delta: float) -> void:
	if progression_notice_panel == null or not is_instance_valid(progression_notice_panel):
		set_process(false)
		return
	if _progression_notice_remaining <= 0.0:
		progression_notice_panel.visible = false
		set_process(false)
		return
	if not get_tree().paused:
		_progression_notice_remaining = maxf(0.0, _progression_notice_remaining - delta)
	progression_notice_panel.visible = _progression_notice_remaining > 0.0
	if not progression_notice_panel.visible:
		set_process(false)


func _exit_tree() -> void:
	bound_player_inventory = null


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(INVENTORY_ACTION):
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if _is_game_over_active():
		return
	if inventory_screen.is_open():
		get_viewport().set_input_as_handled()
		close_inventory()
		return
	if trade_screen.is_open():
		return
	# A pre-existing pause belongs to another modal owner.
	if get_tree().paused or not inventory_screen.has_bound_inventory():
		return
	get_viewport().set_input_as_handled()
	open_inventory()


func bind_player_inventory(inventory: InventoryModel, player_owner: Node2D = null) -> void:
	bound_player_inventory = inventory
	inventory_screen.bind_inventory(inventory, player_owner)


func unbind_player_inventory(inventory: InventoryModel) -> void:
	if not inventory_screen.is_bound_to(inventory):
		return
	if inventory_screen.is_open():
		close_inventory(false)
	if trade_screen.is_open():
		close_trade_screen()
	inventory_screen.unbind_inventory(inventory)
	bound_player_inventory = null


func is_inventory_available() -> bool:
	return (
		inventory_screen.has_bound_inventory()
		and not inventory_screen.is_open()
		and not trade_screen.is_open()
		and not _is_game_over_active()
	)


func open_inventory(from_pause_menu: bool = false) -> void:
	if not is_inventory_available():
		return
	var pause_system := get_node_or_null("/root/PauseSystem")
	if from_pause_menu:
		if pause_system == null or not bool(pause_system.call("is_pause_menu_open")):
			return
	elif get_tree().paused:
		return
	inventory_previous_pause_state = get_tree().paused
	inventory_return_to_pause_menu = from_pause_menu
	inventory_screen.open_screen(from_pause_menu)
	# Keep the existing pause lock while replacing the menu with inventory.
	_set_inventory_pause(true)


func close_inventory(return_to_menu: bool = true) -> void:
	if not inventory_screen.is_open():
		return
	inventory_screen.close_screen()
	var show_menu := inventory_return_to_pause_menu and return_to_menu
	var restore_pause := inventory_previous_pause_state
	if inventory_return_to_pause_menu and not return_to_menu:
		# Player teardown must not restore a menu for the departing scene.
		restore_pause = false
	inventory_return_to_pause_menu = false
	_set_inventory_pause(restore_pause, show_menu)


func open_trade_screen(merchant: MerchantComponent) -> bool:
	if get_tree().paused or trade_screen.is_open() or inventory_screen.is_open() or bound_player_inventory == null:
		return false
	inventory_previous_pause_state = get_tree().paused
	if not trade_screen.open_screen(bound_player_inventory, merchant):
		merchant.clear_trade_player()
		return false
	_set_inventory_pause(true)
	return true


func close_trade_screen() -> void:
	if not trade_screen.is_open():
		return
	trade_screen.close_screen()
	_set_inventory_pause(inventory_previous_pause_state)


func _set_inventory_pause(should_pause: bool, show_menu: bool = false) -> void:
	var pause_system := get_node_or_null("/root/PauseSystem")
	if pause_system != null and pause_system.has_method("set_paused"):
		pause_system.call("set_paused", should_pause, show_menu)
	else:
		get_tree().paused = should_pause


func _is_game_over_active() -> bool:
	var game_over_screen := get_node_or_null("/root/GameOverScreen")
	return (
		game_over_screen != null
		and game_over_screen.has_method("is_game_over_active")
		and bool(game_over_screen.call("is_game_over_active"))
	)


func setup_hp(max_hp: float, current_hp: float) -> void:
	hpbar.max_value = max_hp
	set_hp(current_hp)


func set_hp(current_hp: float) -> void:
	var next_value := clampf(current_hp, 0.0, hpbar.max_value)
	if is_equal_approx(hpbar.value, next_value):
		return

	hpbar.value = next_value


func setup_knockout(
	max_knockout: float,
	current_knockout: float,
	active: bool = false,
	downed: bool = false
) -> void:
	_ensure_knockout_bar()
	knockout_bar.max_value = maxf(max_knockout, 1.0)
	set_knockout(current_knockout, active, downed)


func set_knockout(current_knockout: float, active: bool = true, downed: bool = false) -> void:
	_ensure_knockout_bar()
	knockout_bar.value = clampf(current_knockout, 0.0, knockout_bar.max_value)
	knockout_bar.visible = active and knockout_bar.value > 0.0
	knockout_icon.visible = downed


func is_mana_locked() -> bool:
	return mana_bar != null and mana_bar.is_fully_locked()


func get_mana_unlocked_ratio() -> float:
	return mana_bar.unlocked_ratio if mana_bar != null else 0.0


func set_mana_locked(is_locked: bool, play_feedback: bool = false) -> void:
	if mana_bar == null:
		return
	var was_locked := mana_bar.locked
	mana_bar.locked = is_locked
	if is_locked:
		mana_bar.set_unlocked_ratio(0.0, false)
		mana_bar.value = 0.0
		mana_2_bar.value = 0.0
		current_mana_attack_tier = -1
		_update_mana_attack_color(0.0)
		return
	var target_ratio := _compute_progression_mana_unlocked_ratio()
	if target_ratio <= 0.0:
		target_ratio = 1.0
	mana_bar.set_unlocked_ratio(target_ratio, play_feedback)
	if play_feedback and was_locked:
		mana_bar.play_unseal_flash()
		show_progression_notice(
			"MANA AWAKENED",
			"Mana channels unsealed! Open Pause -> Abilities.",
			NOTICE_AWAKENING_ACCENT,
			4.0
		)
	_update_mana_attack_color(mana_bar.value)


func show_progression_notice(
	heading_text: String,
	detail_text: String,
	accent_color: Color = NOTICE_AWAKENING_ACCENT,
	duration_seconds: float = 3.8
) -> void:
	_ensure_progression_notice_widget()
	var style := progression_notice_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.border_color = accent_color
	progression_notice_heading.add_theme_color_override("font_color", accent_color.lightened(0.2))
	progression_notice_heading.text = heading_text
	progression_notice_detail.text = detail_text
	_progression_notice_remaining = maxf(duration_seconds, 0.5)
	_last_progression_notice = {
		"heading": heading_text,
		"detail": detail_text,
	}
	progression_notice_panel.visible = true
	set_process(true)


func clear_progression_notice() -> void:
	_progression_notice_remaining = 0.0
	if progression_notice_panel != null and is_instance_valid(progression_notice_panel):
		progression_notice_panel.visible = false
	set_process(false)


func get_last_progression_notice() -> Dictionary:
	return _last_progression_notice.duplicate(true)


func get_mother_care_widget() -> Control:
	_ensure_mother_care_widget()
	return mother_care_widget


func get_mother_care_hud_state() -> Dictionary:
	_ensure_mother_care_widget()
	if mother_care_widget != null and is_instance_valid(mother_care_widget) and mother_care_widget.has_method("get_hud_state"):
		return mother_care_widget.call("get_hud_state")
	return {}


func get_mana_clone_widget() -> Control:
	_ensure_mana_clone_widget()
	return mana_clone_widget


func get_mana_clone_hud_state() -> Dictionary:
	_ensure_mana_clone_widget()
	if mana_clone_widget != null and is_instance_valid(mana_clone_widget) and mana_clone_widget.has_method("get_hud_state"):
		return mana_clone_widget.call("get_hud_state")
	return {}


func get_magic_loadout_widget() -> Control:
	_ensure_magic_loadout_widget()
	return magic_loadout_widget


func get_magic_loadout_hud_state() -> Dictionary:
	_ensure_magic_loadout_widget()
	if magic_loadout_widget != null and is_instance_valid(magic_loadout_widget) and magic_loadout_widget.has_method("get_hud_state"):
		return magic_loadout_widget.call("get_hud_state")
	return {}


func notify_magic_loadout_switched(slot_index: int, loadout: Dictionary = {}) -> void:
	_ensure_magic_loadout_widget()
	if magic_loadout_widget != null and is_instance_valid(magic_loadout_widget) and magic_loadout_widget.has_method("trigger_switch_flash"):
		magic_loadout_widget.call("trigger_switch_flash", slot_index, loadout)
	current_mana_attack_tier = -1
	_update_mana_attack_color(mana_bar.value if mana_bar != null else 0.0)


func _ensure_magic_loadout_widget() -> void:
	if magic_loadout_widget != null and is_instance_valid(magic_loadout_widget):
		return
	if control_root == null:
		return
	var existing := control_root.get_node_or_null("MagicLoadoutHudWidget") as Control
	if existing != null:
		magic_loadout_widget = existing
		return
	magic_loadout_widget = MAGIC_LOADOUT_WIDGET_SCRIPT.new() as Control
	control_root.add_child(magic_loadout_widget)


func _ensure_mana_clone_widget() -> void:
	if mana_clone_widget != null and is_instance_valid(mana_clone_widget):
		return
	if control_root == null:
		return
	var existing := control_root.get_node_or_null("ManaCloneHudWidget") as Control
	if existing != null:
		mana_clone_widget = existing
		return
	mana_clone_widget = MANA_CLONE_WIDGET_SCRIPT.new() as Control
	control_root.add_child(mana_clone_widget)


func _ensure_mother_care_widget() -> void:
	if mother_care_widget != null and is_instance_valid(mother_care_widget):
		return
	if control_root == null:
		return
	var existing := control_root.get_node_or_null("MotherCareHudWidget") as Control
	if existing != null:
		mother_care_widget = existing
		return
	mother_care_widget = MOTHER_CARE_WIDGET_SCRIPT.new() as Control
	control_root.add_child(mother_care_widget)


func setup_mana(
	max_mana: float,
	current_mana: float,
	current_mana_2: float,
	max_reserve: float = -1.0,
	reserved_clone_mana: float = 0.0,
	reserved_clone_slots: int = 0
) -> void:
	mana_bar.max_value = max_mana
	var effective_reserve_max := max_reserve if max_reserve >= 0.0 else max_mana
	mana_2_bar.max_value = effective_reserve_max
	set_mana_clone_reserved(
		reserved_clone_mana,
		reserved_clone_slots,
		effective_reserve_max + maxf(reserved_clone_mana, 0.0)
	)
	if is_mana_locked():
		mana_bar.value = 0.0
		mana_2_bar.value = 0.0
		_update_mana_attack_color(0.0)
		return
	set_mana(current_mana)
	set_mana_2(current_mana_2)
	_update_mana_attack_color(mana_bar.value)


func set_mana_clone_reserved(amount: float, slots: int, total_unreserved_max: float = 0.0) -> void:
	if mana_bar != null and mana_bar.has_method("set_reserved_clone_mana"):
		mana_bar.call("set_reserved_clone_mana", amount, slots, total_unreserved_max)


func get_mana_bar_reserved_state() -> Dictionary:
	if mana_bar == null:
		return {"amount": 0.0, "slots": 0, "ratio": 0.0, "rect": Rect2()}
	return {
		"amount": mana_bar.get_reserved_clone_amount() if mana_bar.has_method("get_reserved_clone_amount") else 0.0,
		"slots": mana_bar.get_reserved_clone_slots() if mana_bar.has_method("get_reserved_clone_slots") else 0,
		"ratio": mana_bar.get_reserved_clone_ratio() if mana_bar.has_method("get_reserved_clone_ratio") else 0.0,
		"rect": mana_bar.get_reserved_clone_track_rect() if mana_bar.has_method("get_reserved_clone_track_rect") else Rect2(),
	}


func set_mana(current_mana: float) -> void:
	if is_mana_locked():
		mana_bar.value = 0.0
		_update_mana_attack_color(0.0)
		return
	var next_value := clampf(current_mana, 0.0, mana_bar.max_value)
	if is_equal_approx(mana_bar.value, next_value):
		_update_mana_attack_color(next_value)
		return

	mana_bar.value = next_value
	_update_mana_attack_color(next_value)


func set_mana_2(current_mana_2: float) -> void:
	if is_mana_locked():
		mana_2_bar.value = 0.0
		return
	var next_value := clampf(current_mana_2, 0.0, mana_2_bar.max_value)
	if is_equal_approx(mana_2_bar.value, next_value):
		return

	mana_2_bar.value = next_value


func _update_mana_attack_color(current_mana: float) -> void:
	var next_tier := _get_mana_attack_tier(current_mana)
	var next_element := _get_active_magic_element()
	if magic_loadout_widget != null and is_instance_valid(magic_loadout_widget):
		if magic_loadout_widget.has_method("set_charging_mana"):
			magic_loadout_widget.call("set_charging_mana", current_mana > 0.01 and not is_mana_locked(), next_tier)
		elif magic_loadout_widget.has_method("set_charge_tier"):
			magic_loadout_widget.call("set_charge_tier", next_tier)
	if current_mana_attack_tier == next_tier and current_mana_element == next_element:
		return

	current_mana_attack_tier = next_tier
	current_mana_element = next_element
	mana_bar.fill_color = _get_mana_attack_color(next_tier, next_element)


func _get_active_magic_element() -> StringName:
	var progression := get_node_or_null("/root/ProgressionSystem") as GameProgressionSystem
	if progression == null:
		return ProgressionIds.MAGIC_ELEMENT_EARTH
	return StringName(progression.get_active_magic_loadout().get("element_id", ProgressionIds.MAGIC_ELEMENT_EARTH))


func _get_mana_attack_tier(current_mana: float) -> int:
	var max_mana := mana_bar.max_value
	if max_mana <= 0.0:
		return 0

	var one_third_mana := max_mana / 3.0
	var two_thirds_mana := one_third_mana * 2.0

	if current_mana >= max_mana:
		return 3
	if current_mana >= two_thirds_mana:
		return 2
	if current_mana >= one_third_mana:
		return 1
	return 0


func _get_mana_attack_color(tier: int, element: StringName = ProgressionIds.MAGIC_ELEMENT_EARTH) -> Color:
	if element == ProgressionIds.MAGIC_ELEMENT_FIRE:
		match tier:
			1:
				return MANA_FIRE_SPECIAL_1_COLOR
			2:
				return MANA_FIRE_SPECIAL_2_COLOR
			3:
				return MANA_FIRE_SPECIAL_3_COLOR
			_:
				return MANA_ATTACK_NORMAL_COLOR
	if element == ProgressionIds.MAGIC_ELEMENT_HYBRID:
		match tier:
			1:
				return MANA_HYBRID_SPECIAL_1_COLOR
			2:
				return MANA_HYBRID_SPECIAL_2_COLOR
			3:
				return MANA_HYBRID_SPECIAL_3_COLOR
			_:
				return MANA_ATTACK_NORMAL_COLOR
	if element == ProgressionIds.MAGIC_ELEMENT_ARCANE:
		match tier:
			1:
				return MANA_ARCANE_SPECIAL_1_COLOR
			2:
				return MANA_ARCANE_SPECIAL_2_COLOR
			3:
				return MANA_ARCANE_SPECIAL_3_COLOR
			_:
				return MANA_ATTACK_NORMAL_COLOR
	match tier:
		1:
			return MANA_ATTACK_SPECIAL_1_COLOR
		2:
			return MANA_ATTACK_SPECIAL_2_COLOR
		3:
			return MANA_ATTACK_SPECIAL_3_COLOR
		_:
			return MANA_ATTACK_NORMAL_COLOR


func setup_needs(max_need: float, current_hunger: float, current_sleep_need: float) -> void:
	_ensure_need_bars()
	hunger_bar.max_value = max_need
	sleep_need_bar.max_value = max_need
	set_hunger(current_hunger)
	set_sleep_need(current_sleep_need)


func set_hunger(current_hunger: float) -> void:
	_ensure_need_bars()
	hunger_bar.value = clampf(current_hunger, 0.0, hunger_bar.max_value)


func set_sleep_need(current_sleep_need: float) -> void:
	_ensure_need_bars()
	sleep_need_bar.value = clampf(current_sleep_need, 0.0, sleep_need_bar.max_value)


func _ensure_need_bars() -> void:
	if hunger_bar != null and is_instance_valid(hunger_bar):
		return

	var top_offset := 39.0
	hunger_bar = _create_need_bar(
		"HungerNeedBar",
		top_offset,
		Color(1.0, 0.57, 0.16, 1.0)
	)
	sleep_need_bar = _create_need_bar(
		"SleepNeedBar",
		top_offset + NEED_ROW_GAP,
		Color(0.42, 0.55, 1.0, 1.0)
	)


func _create_need_bar(
	bar_name: String,
	y_offset: float,
	fill_color: Color
) -> TextureProgressBar:
	var bar := TextureProgressBar.new()
	bar.name = bar_name
	bar.position = Vector2(NEED_BAR_X, y_offset)
	bar.size = NEED_BAR_SIZE
	bar.custom_minimum_size = NEED_BAR_SIZE
	bar.max_value = 100.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.rounded = true
	bar.texture_under = _make_need_texture(
		Color(0.015, 0.014, 0.018, 0.86),
		Color(0.08, 0.075, 0.09, 0.86)
	)
	bar.texture_progress = _make_need_texture(
		fill_color.darkened(0.16),
		fill_color.lerp(Color.WHITE, 0.30)
	)
	control_root.add_child(bar)
	return bar


func _ensure_knockout_bar() -> void:
	if knockout_bar != null and is_instance_valid(knockout_bar):
		return

	knockout_bar = TextureProgressBar.new()
	knockout_bar.name = "KnockoutBar"
	knockout_bar.position = Vector2(KNOCKOUT_BAR_X, KNOCKOUT_BAR_Y)
	knockout_bar.size = KNOCKOUT_BAR_SIZE
	knockout_bar.custom_minimum_size = KNOCKOUT_BAR_SIZE
	knockout_bar.max_value = 100.0
	knockout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knockout_bar.rounded = true
	knockout_bar.texture_under = _make_status_texture(
		KNOCKOUT_BAR_SIZE,
		Color(0.015, 0.014, 0.018, 0.86),
		Color(0.08, 0.075, 0.09, 0.86)
	)
	knockout_bar.texture_progress = _make_status_texture(
		KNOCKOUT_BAR_SIZE,
		Color(1.0, 0.48, 0.14, 1.0),
		Color(1.0, 0.91, 0.24, 1.0)
	)
	knockout_bar.visible = false
	control_root.add_child(knockout_bar)


func _make_need_texture(left_color: Color, right_color: Color) -> GradientTexture2D:
	return _make_status_texture(NEED_BAR_SIZE, left_color, right_color)


func _make_status_texture(size: Vector2, left_color: Color, right_color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([left_color, right_color])

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = int(size.x)
	texture.height = int(size.y)
	texture.fill_from = Vector2(0.0, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


func _ensure_progression_widgets() -> void:
	if level_label != null and is_instance_valid(level_label):
		return

	level_label = Label.new()
	level_label.name = "LevelLabel"
	level_label.position = LEVEL_LABEL_POSITION
	level_label.size = LEVEL_LABEL_SIZE
	level_label.text = "Lv 1"
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.add_theme_font_size_override("font_size", 12)
	level_label.add_theme_color_override("font_color", Color(0.92, 0.78, 1.0, 1.0))
	level_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	level_label.add_theme_constant_override("shadow_offset_x", 1)
	level_label.add_theme_constant_override("shadow_offset_y", 1)
	control_root.add_child(level_label)

	level_xp_back = ColorRect.new()
	level_xp_back.name = "LevelXPBarBack"
	level_xp_back.anchor_right = 1.0
	level_xp_back.anchor_top = 1.0
	level_xp_back.anchor_bottom = 1.0
	level_xp_back.offset_left = -control_root.offset_left
	level_xp_back.offset_top = -LEVEL_XP_BAR_HEIGHT - control_root.offset_bottom
	level_xp_back.offset_right = -control_root.offset_right
	level_xp_back.offset_bottom = -control_root.offset_bottom
	level_xp_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_xp_back.color = Color(0.08, 0.02, 0.12, 0.82)
	control_root.add_child(level_xp_back)

	level_xp_fill = ColorRect.new()
	level_xp_fill.name = "LevelXPBarFill"
	level_xp_fill.anchor_bottom = 1.0
	level_xp_fill.offset_bottom = 0.0
	level_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_xp_fill.color = Color(0.66, 0.18, 1.0, 0.95)
	level_xp_back.add_child(level_xp_fill)


func _ensure_progression_notice_widget() -> void:
	if progression_notice_panel != null and is_instance_valid(progression_notice_panel):
		return

	progression_notice_panel = PanelContainer.new()
	progression_notice_panel.name = "ProgressionNotice"
	progression_notice_panel.visible = false
	progression_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progression_notice_panel.anchor_left = 1.0
	progression_notice_panel.anchor_top = 0.0
	progression_notice_panel.anchor_right = 1.0
	progression_notice_panel.anchor_bottom = 0.0
	progression_notice_panel.offset_left = -286.0
	progression_notice_panel.offset_top = 18.0
	progression_notice_panel.offset_right = -24.0
	progression_notice_panel.offset_bottom = 66.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.115, 0.92)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = NOTICE_AWAKENING_ACCENT
	style.set_corner_radius_all(3)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	progression_notice_panel.add_theme_stylebox_override("panel", style)

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 2)
	progression_notice_panel.add_child(rows)

	progression_notice_heading = Label.new()
	progression_notice_heading.name = "Heading"
	progression_notice_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progression_notice_heading.add_theme_font_size_override("font_size", 12)
	progression_notice_heading.add_theme_color_override("font_color", NOTICE_AWAKENING_ACCENT.lightened(0.2))
	rows.add_child(progression_notice_heading)

	progression_notice_detail = Label.new()
	progression_notice_detail.name = "Detail"
	progression_notice_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progression_notice_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progression_notice_detail.add_theme_font_size_override("font_size", 11)
	progression_notice_detail.add_theme_color_override("font_color", Color(0.90, 0.90, 0.86, 1.0))
	rows.add_child(progression_notice_detail)

	control_root.add_child(progression_notice_panel)


func _connect_progression_system() -> void:
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null:
		return

	var xp_callback := Callable(self, "_on_progression_xp_changed")
	if progression.has_signal(&"global_xp_changed") and not progression.is_connected(&"global_xp_changed", xp_callback):
		progression.connect(&"global_xp_changed", xp_callback)

	var level_callback := Callable(self, "_on_progression_level_changed")
	if progression.has_signal(&"global_level_changed") and not progression.is_connected(&"global_level_changed", level_callback):
		progression.connect(&"global_level_changed", level_callback)

	var ability_callback := Callable(self, "_on_progression_ability_unlocked")
	if progression.has_signal(&"ability_unlocked") and not progression.is_connected(&"ability_unlocked", ability_callback):
		progression.connect(&"ability_unlocked", ability_callback)

	var book_callback := Callable(self, "_on_progression_book_discovered")
	if progression.has_signal(&"book_discovered") and not progression.is_connected(&"book_discovered", book_callback):
		progression.connect(&"book_discovered", book_callback)

	var restored_callback := Callable(self, "_on_progression_restored")
	if progression.has_signal(&"progression_restored") and not progression.is_connected(&"progression_restored", restored_callback):
		progression.connect(&"progression_restored", restored_callback)

	var loadout_callback := Callable(self, "_on_active_magic_loadout_changed")
	if progression.has_signal(&"active_magic_loadout_changed") and not progression.is_connected(&"active_magic_loadout_changed", loadout_callback):
		progression.connect(&"active_magic_loadout_changed", loadout_callback)


func _on_active_magic_loadout_changed(_slot_index: int, _loadout: Dictionary) -> void:
	current_mana_attack_tier = -1
	_update_mana_attack_color(mana_bar.value if mana_bar != null else 0.0)


func _connect_player_clone_system() -> void:
	var clone_sys := get_node_or_null("/root/PlayerCloneSystem")
	if clone_sys == null:
		return
	var expired_cb := Callable(self, "_on_player_clone_expired")
	if clone_sys.has_signal(&"clone_expired") and not clone_sys.is_connected(&"clone_expired", expired_cb):
		clone_sys.connect(&"clone_expired", expired_cb)
	var state_cb := Callable(self, "_on_player_clone_state_changed")
	if clone_sys.has_signal(&"clone_state_changed") and not clone_sys.is_connected(&"clone_state_changed", state_cb):
		clone_sys.connect(&"clone_state_changed", state_cb)


func _on_player_clone_state_changed(snapshot: Dictionary) -> void:
	var is_active := bool(snapshot.get("active", false))
	var reserved := maxf(float(snapshot.get("mana_reserve_cost", 0.0)), 0.0) if is_active else 0.0
	var slots := int(snapshot.get("mana_reserve_slots", 0)) if is_active else 0
	var total_unreserved := (mana_2_bar.max_value + reserved) if mana_2_bar != null else (300.0 + reserved)
	set_mana_clone_reserved(reserved, slots, total_unreserved)


func _on_player_clone_expired(_snapshot: Dictionary) -> void:
	show_progression_notice(
		"MANA CLONE DISPERSED",
		"Your clone dispersed! Reserved mana has been restored.",
		NOTICE_CLONE_ACCENT,
		4.0
	)


func _on_progression_xp_changed(
	_current_xp: int,
	_delta: int,
	_source_id: StringName,
	_context: Dictionary
) -> void:
	_refresh_progression_widgets()


func _on_progression_level_changed(_current_level: int, _previous_level: int) -> void:
	_refresh_progression_widgets()


func _on_progression_ability_unlocked(ability_id: StringName, definition: Resource) -> void:
	if ability_id == ProgressionIds.ABILITY_BASIC_MAGIC:
		set_mana_locked(false, true)
		return
	var ability_def := definition as AbilityDefinition
	var expands_mana := (
		ability_id == ProgressionIds.ABILITY_MANA_UNLOCK_2
		or ability_id == ProgressionIds.ABILITY_MANA_UNLOCK_3
		or (ability_def != null and ability_def.spell_tier > 0)
	)
	if expands_mana and mana_bar != null:
		var target_ratio := _compute_progression_mana_unlocked_ratio()
		mana_bar.set_unlocked_ratio(target_ratio, true)


func _on_progression_book_discovered(book_id: StringName) -> void:
	var progression := get_node_or_null("/root/ProgressionSystem")
	var book_title := String(book_id)
	if progression != null and progression.has_method("get_book_display_name"):
		book_title = String(progression.call("get_book_display_name", book_id))
	show_progression_notice(
		"SPELL TOME DISCOVERED",
		"%s — Spell node unsealed in Abilities!" % book_title,
		NOTICE_BOOK_ACCENT,
		4.0
	)


func _on_progression_restored() -> void:
	clear_progression_notice()
	_refresh_progression_widgets()
	_sync_mana_lock_from_progression(false)


func _sync_mana_lock_from_progression(play_feedback: bool = false) -> void:
	var ratio := _compute_progression_mana_unlocked_ratio()
	var locked_state := ratio <= 0.0
	set_mana_locked(locked_state, play_feedback)
	if not locked_state and mana_bar != null:
		mana_bar.set_unlocked_ratio(ratio, play_feedback)


func _compute_progression_mana_unlocked_ratio() -> float:
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null or not progression.has_method("is_mana_awakened"):
		return 0.0
	if not bool(progression.call("is_mana_awakened")):
		return 0.0
	var vessel_tier := 1
	if progression.has_method("get_mana_vessel_tier"):
		vessel_tier = int(progression.call("get_mana_vessel_tier"))
	var spell_tier := 0
	if progression.has_method("get_max_unlocked_spell_tier"):
		spell_tier = int(progression.call("get_max_unlocked_spell_tier"))
	if vessel_tier >= 3 or spell_tier >= 3:
		return 1.0
	if vessel_tier >= 2 or spell_tier >= 2:
		return 2.0 / 3.0
	if spell_tier >= 1:
		return 1.0 / 3.0
	return 0.28


func _refresh_progression_widgets() -> void:
	_ensure_progression_widgets()

	var level := 1
	var progress_ratio := 0.0
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression != null:
		level = int(progression.call("get_global_level"))
		var current_xp := int(progression.call("get_global_xp"))
		var current_level_xp := int(progression.call("get_xp_required_for_level", level))
		var next_level_xp := int(progression.call("get_xp_required_for_level", level + 1))
		if next_level_xp > current_level_xp:
			progress_ratio = clampf(
				float(current_xp - current_level_xp) / float(next_level_xp - current_level_xp),
				0.0,
				1.0
			)
		else:
			progress_ratio = 1.0

	level_label.text = "Lv %d" % level
	level_xp_fill.anchor_right = progress_ratio
	level_xp_fill.offset_right = 0.0
