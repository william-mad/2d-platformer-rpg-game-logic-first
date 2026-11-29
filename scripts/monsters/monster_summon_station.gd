class_name MonsterSummonStation
extends Area2D

## Joint clickable and walk-up monster summon station.
## Replaces individual per-monster debug summon zones with a unified picker UI
## covering all core and monster-pack enemies.

const UI_THEME := preload("res://ui/themes/sunlit_village_theme.tres")
const PIXEL_FX_SCRIPT := preload("res://scripts/visual/pixelfx_player.gd")

const MONSTER_CATALOG: Array[Dictionary] = [
	{"id": &"slime", "name": "Slime", "category": &"core", "scene_path": "res://scenes/monsters/slime.tscn"},
	{"id": &"sporeling", "name": "Sporeling", "category": &"core", "scene_path": "res://scenes/monsters/sporeling.tscn"},
	{"id": &"puffshroom", "name": "Puffshroom", "category": &"core", "scene_path": "res://scenes/monsters/puffshroom.tscn"},
	{"id": &"spore_rocket", "name": "Spore Rocket", "category": &"core", "scene_path": "res://scenes/monsters/spore_rocket.tscn"},
	{"id": &"boglurker", "name": "Boglurker", "category": &"pack", "scene_path": "res://scenes/monsters/pack/boglurker.tscn"},
	{"id": &"bombshroom", "name": "Bombshroom", "category": &"pack", "scene_path": "res://scenes/monsters/pack/bombshroom.tscn"},
	{"id": &"briar_beetle", "name": "Briar Beetle", "category": &"pack", "scene_path": "res://scenes/monsters/pack/briar_beetle.tscn"},
	{"id": &"cinderhopper", "name": "Cinderhopper", "category": &"pack", "scene_path": "res://scenes/monsters/pack/cinderhopper.tscn"},
	{"id": &"duneskimmer", "name": "Duneskimmer", "category": &"pack", "scene_path": "res://scenes/monsters/pack/duneskimmer.tscn"},
	{"id": &"duskbat", "name": "Duskbat", "category": &"pack", "scene_path": "res://scenes/monsters/pack/duskbat.tscn"},
	{"id": &"emberimp", "name": "Emberimp", "category": &"pack", "scene_path": "res://scenes/monsters/pack/emberimp.tscn"},
	{"id": &"frostsprite", "name": "Frostsprite", "category": &"pack", "scene_path": "res://scenes/monsters/pack/frostsprite.tscn"},
	{"id": &"gloomshade", "name": "Gloomshade", "category": &"pack", "scene_path": "res://scenes/monsters/pack/gloomshade.tscn"},
	{"id": &"hollowsquire", "name": "Hollowsquire", "category": &"pack", "scene_path": "res://scenes/monsters/pack/hollowsquire.tscn"},
	{"id": &"mosstitan", "name": "Mosstitan", "category": &"pack", "scene_path": "res://scenes/monsters/pack/mosstitan.tscn"},
	{"id": &"mudspawn", "name": "Mudspawn", "category": &"pack", "scene_path": "res://scenes/monsters/pack/mudspawn.tscn"},
	{"id": &"pufftoad", "name": "Pufftoad", "category": &"pack", "scene_path": "res://scenes/monsters/pack/pufftoad.tscn"},
	{"id": &"rattlingbones", "name": "Rattlingbones", "category": &"pack", "scene_path": "res://scenes/monsters/pack/rattlingbones.tscn"},
	{"id": &"snapvine", "name": "Snapvine", "category": &"pack", "scene_path": "res://scenes/monsters/pack/snapvine.tscn"},
	{"id": &"staticwisp", "name": "Staticwisp", "category": &"pack", "scene_path": "res://scenes/monsters/pack/staticwisp.tscn"},
	{"id": &"stonesentinel", "name": "Stonesentinel", "category": &"pack", "scene_path": "res://scenes/monsters/pack/stonesentinel.tscn"},
	{"id": &"stormrooster", "name": "Stormrooster", "category": &"pack", "scene_path": "res://scenes/monsters/pack/stormrooster.tscn"},
	{"id": &"thornhound", "name": "Thornhound", "category": &"pack", "scene_path": "res://scenes/monsters/pack/thornhound.tscn"},
	{"id": &"venomsprig", "name": "Venomsprig", "category": &"pack", "scene_path": "res://scenes/monsters/pack/venomsprig.tscn"},
]

const ORB_IDLE_COLOR := Color(0.28, 0.82, 0.72, 0.92)
const ORB_HOVER_COLOR := Color(0.55, 0.96, 0.82, 1.0)
const ORB_FLASH_COLOR := Color(0.98, 0.84, 0.38, 1.0)
const SPAWN_IDLE_COLOR := Color(0.35, 0.85, 0.68, 0.45)
const SPAWN_FLASH_COLOR := Color(0.98, 0.84, 0.38, 0.78)

@export var interact_action: StringName = &"charm"
@export var ready_text: String = "CLICK / C: SUMMON"
@export var spawn_offset: Vector2 = Vector2(-520.0, 0.0)
@export var click_rect: Rect2 = Rect2(-38.0, -78.0, 76.0, 92.0)
@export var spawn_parent_path: NodePath
@export var interaction_priority: int = 20
@export var show_spawn_marker: bool = true
@export var summon_fx_id: StringName = &"spawn/spawn-portal"

@onready var label: Label = get_node_or_null("%Label") as Label
@onready var orb_visual: Polygon2D = get_node_or_null("%OrbVisual") as Polygon2D
@onready var spawn_point: Node2D = get_node_or_null("%SpawnPoint") as Node2D
@onready var spawn_visual: Polygon2D = get_node_or_null("%SpawnVisual") as Polygon2D
@onready var spawn_link: Line2D = get_node_or_null("%SpawnLink") as Line2D

var player_inside: bool = false
var active_player: Node2D
var interaction_focused: bool = false
var is_mouse_hovered: bool = false
var menu_open: bool = false
var keep_menu_open: bool = false
var feedback_timer: float = 0.0
var player_control_claim_token: int = 0

var _active_category: StringName = &"all"
var _scene_cache: Dictionary = {}
var _summoned_monsters: Array[Node] = []

var _menu_layer: CanvasLayer
var _filter_buttons: Dictionary = {}
var _monster_grid: GridContainer
var _status_label: Label
var _keep_open_toggle: CheckButton
var _close_button: Button


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_refresh_spawn_point_visual()
	_update_world_visuals(ready_text)
	set_process(false)
	call_deferred("_refresh_player_inside")


func _process(delta: float) -> void:
	if feedback_timer > 0.0:
		feedback_timer = maxf(feedback_timer - delta, 0.0)
		if feedback_timer <= 0.0:
			_update_world_visuals(ready_text)

	if menu_open and _is_cancel_pressed():
		close_menu()
		return

	if feedback_timer <= 0.0 and not menu_open:
		set_process(false)


func _input(event: InputEvent) -> void:
	if menu_open:
		if _is_cancel_event(event):
			close_menu()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var hovered := _is_mouse_event_over_pedestal(event as InputEventMouse)
		if hovered != is_mouse_hovered:
			is_mouse_hovered = hovered
			_refresh_orb_and_label_state()


func _unhandled_input(event: InputEvent) -> void:
	if menu_open or not is_inside_tree() or get_tree().paused:
		return

	var mb := event as InputEventMouseButton
	if (
		mb != null
		and mb.button_index == MOUSE_BUTTON_LEFT
		and mb.pressed
		and not mb.is_echo()
		and _is_mouse_event_over_pedestal(mb)
	):
		if open_menu(_resolve_player()) and get_viewport() != null:
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_release_player_control_claim()


func can_interact(actor: Node) -> bool:
	return actor == active_player and player_inside and not menu_open


func get_interaction_action(_actor: Node) -> StringName:
	return interact_action


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return open_menu(actor as Node2D)


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	return ready_text


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + Vector2(0.0, -90.0)


func set_interaction_focused(_actor: Node, focused: bool) -> void:
	interaction_focused = focused
	_refresh_orb_and_label_state()


## Opens the summon picker modal for the given player (or active scene player).
func open_menu(player: Node2D = null) -> bool:
	if menu_open:
		return true
	var claim_target := player if player != null else _resolve_player()
	if not _acquire_player_control_claim(claim_target):
		return false

	_ensure_menu()
	_refresh_filter_buttons()
	_rebuild_monster_grid()
	_update_status("Click a monster to summon at marker")
	menu_open = true
	is_mouse_hovered = false
	_menu_layer.visible = true
	set_process(true)
	_refresh_orb_and_label_state()
	_focus_first_monster_button()
	return true


## Closes the summon picker modal and releases any held player control claim.
func close_menu() -> void:
	if _menu_layer != null:
		_menu_layer.visible = false
	menu_open = false
	_release_player_control_claim()
	_refresh_orb_and_label_state()
	if feedback_timer <= 0.0:
		set_process(false)


## Spawns the monster matching `monster_id` at the station's spawn marker.
func summon_monster(monster_id: StringName) -> Node:
	var entry := _find_catalog_entry(monster_id)
	if entry.is_empty():
		return null

	var monster_scene := _get_monster_scene(entry)
	if monster_scene == null:
		return null

	var monster := monster_scene.instantiate()
	if monster == null:
		return null

	var parent := _get_spawn_parent()
	if parent == null:
		monster.queue_free()
		return null

	parent.add_child(monster)
	var spawn_pos := _get_spawn_position()
	if monster is Node2D:
		(monster as Node2D).global_position = spawn_pos

	if summon_fx_id != &"" and PIXEL_FX_SCRIPT.has_effect(summon_fx_id):
		PIXEL_FX_SCRIPT.spawn(parent, summon_fx_id, spawn_pos, {
			"loop": false,
			"auto_free": true,
			"unshaded": true,
			"z_index": 18,
		})

	_summoned_monsters.append(monster)
	_prune_summoned_monsters()
	_trigger_summon_feedback(String(entry.get("name", "Monster")))
	if not keep_menu_open and menu_open:
		close_menu()
	return monster


## Frees all live monsters previously spawned by this station.
func clear_summoned_monsters() -> int:
	var cleared := 0
	for monster in _summoned_monsters:
		if monster != null and is_instance_valid(monster):
			monster.queue_free()
			cleared += 1
	_summoned_monsters.clear()
	_update_status("Cleared %d summoned monster(s)" % cleared)
	return cleared


func get_live_summoned_count() -> int:
	_prune_summoned_monsters()
	return _summoned_monsters.size()


func set_category_filter(category: StringName) -> void:
	if _active_category == category:
		return
	_active_category = category
	_refresh_filter_buttons()
	_rebuild_monster_grid()


func set_keep_menu_open(enabled: bool) -> void:
	keep_menu_open = enabled
	if _keep_open_toggle != null and _keep_open_toggle.button_pressed != enabled:
		_keep_open_toggle.button_pressed = enabled


func get_visible_monster_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if _monster_grid == null:
		return buttons
	for child in _monster_grid.get_children():
		var btn := child as Button
		if btn != null and btn.visible:
			buttons.append(btn)
	return buttons


func _ensure_menu() -> void:
	if _menu_layer != null:
		return

	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MonsterSummonMenu"
	_menu_layer.layer = 96
	_menu_layer.visible = false
	add_child(_menu_layer)

	var root := Control.new()
	root.name = "MenuRoot"
	root.theme = UI_THEME
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(root)

	var shade := ColorRect.new()
	shade.name = "Backdrop"
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.14902, 0.192157, 0.180392, 0.65)
	shade.gui_input.connect(_on_backdrop_gui_input)
	root.add_child(shade)

	var center := CenterContainer.new()
	center.name = "MenuCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "MenuPanel"
	panel.custom_minimum_size = Vector2(540.0, 396.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)

	layout.add_child(_build_header_row())
	layout.add_child(_build_filter_row())

	var scroll := ScrollContainer.new()
	scroll.name = "MonsterScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)

	_monster_grid = GridContainer.new()
	_monster_grid.name = "MonsterGrid"
	_monster_grid.columns = 3
	_monster_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_monster_grid.add_theme_constant_override("h_separation", 6)
	_monster_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_monster_grid)

	layout.add_child(_build_footer_row())


func _build_header_row() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "MONSTER SUMMONER"
	title.theme_type_variation = &"MenuTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "Close"
	_close_button.custom_minimum_size = Vector2(72.0, 28.0)
	_close_button.pressed.connect(close_menu)
	header.add_child(_close_button)
	return header


func _build_filter_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var counts := _count_catalog_categories()
	var defs := [
		{"id": &"all", "label": "All (%d)" % counts["all"]},
		{"id": &"core", "label": "Core (%d)" % counts["core"]},
		{"id": &"pack", "label": "Pack (%d)" % counts["pack"]},
	]
	for entry in defs:
		var cat_id: StringName = entry["id"]
		var btn := Button.new()
		btn.name = "Filter_%s" % String(cat_id)
		btn.text = String(entry["label"])
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(92.0, 28.0)
		btn.pressed.connect(set_category_filter.bind(cat_id))
		row.add_child(btn)
		_filter_buttons[cat_id] = btn
	return row


func _build_footer_row() -> HBoxContainer:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Click a monster to summon at marker"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	footer.add_child(_status_label)

	_keep_open_toggle = CheckButton.new()
	_keep_open_toggle.name = "KeepOpenToggle"
	_keep_open_toggle.text = "Keep Open"
	_keep_open_toggle.button_pressed = keep_menu_open
	_keep_open_toggle.toggled.connect(set_keep_menu_open)
	footer.add_child(_keep_open_toggle)

	var clear_btn := Button.new()
	clear_btn.name = "ClearButton"
	clear_btn.text = "Clear"
	clear_btn.custom_minimum_size = Vector2(68.0, 28.0)
	clear_btn.pressed.connect(clear_summoned_monsters)
	footer.add_child(clear_btn)
	return footer


func _refresh_filter_buttons() -> void:
	for cat_id in _filter_buttons.keys():
		var btn := _filter_buttons[cat_id] as Button
		if btn != null:
			btn.button_pressed = (cat_id == _active_category)


func _rebuild_monster_grid() -> void:
	if _monster_grid == null:
		return
	for child in _monster_grid.get_children():
		child.queue_free()

	for entry in MONSTER_CATALOG:
		var category: StringName = entry["category"]
		if _active_category != &"all" and category != _active_category:
			continue

		var monster_id: StringName = entry["id"]
		var btn := Button.new()
		btn.name = "Summon_%s" % String(monster_id)
		btn.text = String(entry["name"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(158.0, 32.0)
		if category == &"core":
			btn.modulate = Color(1.0, 0.95, 0.78, 1.0)
		btn.pressed.connect(summon_monster.bind(monster_id))
		_monster_grid.add_child(btn)


func _focus_first_monster_button() -> void:
	var buttons := get_visible_monster_buttons()
	if not buttons.is_empty():
		buttons[0].grab_focus()
	elif _close_button != null:
		_close_button.grab_focus()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.is_echo():
		close_menu()


func _trigger_summon_feedback(monster_name: String) -> void:
	feedback_timer = 0.65
	set_process(true)
	_update_world_visuals("SUMMONED!")
	_update_status("Summoned %s! (Live: %d)" % [monster_name, get_live_summoned_count()])


func _update_world_visuals(message: String) -> void:
	if label != null:
		label.text = message
	_refresh_orb_and_label_state()


func _refresh_orb_and_label_state() -> void:
	if label != null:
		label.visible = not menu_open and (interaction_focused or is_mouse_hovered or feedback_timer > 0.0)

	if orb_visual != null:
		if feedback_timer > 0.0:
			orb_visual.color = ORB_FLASH_COLOR
		elif is_mouse_hovered or interaction_focused:
			orb_visual.color = ORB_HOVER_COLOR
		else:
			orb_visual.color = ORB_IDLE_COLOR

	if spawn_visual != null:
		spawn_visual.color = SPAWN_FLASH_COLOR if feedback_timer > 0.0 else SPAWN_IDLE_COLOR


func _update_status(message: String) -> void:
	if _status_label != null:
		_status_label.text = message


func _find_catalog_entry(monster_id: StringName) -> Dictionary:
	for entry in MONSTER_CATALOG:
		if entry["id"] == monster_id:
			return entry
	return {}


func _get_monster_scene(entry: Dictionary) -> PackedScene:
	var scene_path: String = String(entry.get("scene_path", ""))
	if scene_path.is_empty():
		return null
	if _scene_cache.has(scene_path):
		return _scene_cache[scene_path] as PackedScene
	var loaded := ResourceLoader.load(scene_path) as PackedScene
	if loaded != null:
		_scene_cache[scene_path] = loaded
	return loaded


func _count_catalog_categories() -> Dictionary:
	var counts := {"all": MONSTER_CATALOG.size(), "core": 0, "pack": 0}
	for entry in MONSTER_CATALOG:
		var cat: String = String(entry["category"])
		counts[cat] = int(counts.get(cat, 0)) + 1
	return counts


func _prune_summoned_monsters() -> void:
	var kept: Array[Node] = []
	for monster in _summoned_monsters:
		if monster != null and is_instance_valid(monster) and not monster.is_queued_for_deletion():
			kept.append(monster)
	_summoned_monsters = kept


func _is_mouse_event_over_pedestal(mouse_event: InputEventMouse) -> bool:
	if not is_inside_tree() or get_tree().paused or menu_open or mouse_event == null:
		return false
	var viewport := get_viewport()
	if viewport == null:
		return false
	var world_pos := viewport.get_canvas_transform().affine_inverse() * mouse_event.position
	return click_rect.has_point(to_local(world_pos))


func _is_cancel_pressed() -> bool:
	return (
		(InputMap.has_action(&"ui_cancel") and Input.is_action_just_pressed(&"ui_cancel"))
		or (InputMap.has_action(&"pause") and Input.is_action_just_pressed(&"pause"))
	)


func _is_cancel_event(event: InputEvent) -> bool:
	return (
		(InputMap.has_action(&"ui_cancel") and event.is_action_pressed(&"ui_cancel"))
		or (InputMap.has_action(&"pause") and event.is_action_pressed(&"pause"))
	)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_inside = true
		active_player = body
		if body.has_method("register_interaction_candidate"):
			body.call("register_interaction_candidate", self)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		if body.has_method("unregister_interaction_candidate"):
			body.call("unregister_interaction_candidate", self)
		player_inside = false
		if body == active_player:
			active_player = null


func _refresh_player_inside() -> void:
	if active_player != null and is_instance_valid(active_player) and active_player.has_method("unregister_interaction_candidate"):
		active_player.call("unregister_interaction_candidate", self)
	player_inside = false
	active_player = null
	for body in get_overlapping_bodies():
		if body.is_in_group("player"):
			player_inside = true
			active_player = body
			if body.has_method("register_interaction_candidate"):
				body.call("register_interaction_candidate", self)
			break

	set_process(feedback_timer > 0.0 or menu_open)


func _resolve_player() -> Node2D:
	if active_player != null and is_instance_valid(active_player):
		return active_player
	if get_tree() != null:
		return get_tree().get_first_node_in_group("player") as Node2D
	return null


func _acquire_player_control_claim(player: Node2D) -> bool:
	if player_control_claim_token != 0:
		return true
	if not is_inside_tree():
		return false
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow == null or not gameplay_flow.has_method("acquire_player_control_claim"):
		return true
	if gameplay_flow.has_method("is_world_progression_locked") and bool(gameplay_flow.call("is_world_progression_locked")):
		return false
	if player == null or not is_instance_valid(player):
		return true
	player_control_claim_token = int(gameplay_flow.call(
		"acquire_player_control_claim", self, player, &"monster_summon_menu", &"ui_only"
	))
	return player_control_claim_token != 0


func _release_player_control_claim() -> void:
	if player_control_claim_token == 0:
		return
	if not is_inside_tree():
		player_control_claim_token = 0
		return
	var gameplay_flow := get_node_or_null("/root/GameplayFlow")
	if gameplay_flow != null and gameplay_flow.has_method("release_player_control_claim"):
		gameplay_flow.call("release_player_control_claim", player_control_claim_token, self)
	player_control_claim_token = 0


func _get_spawn_position() -> Vector2:
	if spawn_point != null:
		return spawn_point.global_position
	return global_position + spawn_offset


func _refresh_spawn_point_visual() -> void:
	if spawn_point != null:
		spawn_point.position = spawn_offset
		spawn_point.visible = show_spawn_marker

	if spawn_link != null:
		spawn_link.points = PackedVector2Array([Vector2.ZERO, spawn_offset])
		spawn_link.visible = show_spawn_marker


func _get_spawn_parent() -> Node:
	if not String(spawn_parent_path).is_empty():
		var configured_parent := get_node_or_null(spawn_parent_path)
		if configured_parent != null:
			return configured_parent

	if get_tree() != null and get_tree().current_scene != null:
		return get_tree().current_scene

	return get_parent()
