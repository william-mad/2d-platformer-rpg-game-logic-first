class_name SpellBookPickup
extends Area2D

signal book_read(book_id: StringName, newly_discovered: bool, actor: Node)

const DEFAULT_BOOK_ICON: Texture2D = preload("res://images/sprites/assets/gpticons/book.png")

@export_group("Spell Book")
@export var book_id: StringName = &""
@export var item_definition: ItemDefinition
@export var display_title: String = ""
@export_multiline var discovery_excerpt: String = ""
@export var collect_into_inventory: bool = true
@export var consume_on_interact: bool = true
@export var allow_reread: bool = true

@export_group("Interaction")
@export var player_group: StringName = &"player"
@export var interaction_action: StringName = &"charm"
@export var interaction_priority: int = 85
@export var interaction_prompt: String = "Read Tome"
@export var prompt_offset: Vector2 = Vector2(0.0, -42.0)

@export_group("Visual")
@export var show_floating_tome: bool = true
@export var bob_amplitude: float = 3.0
@export var bob_speed: float = 2.6

var nearby_players: Array[Node2D] = []
var _collected: bool = false
var _bob_elapsed: float = 0.0
var _sprite: Sprite2D
var _base_sprite_y: float = -16.0


func _ready() -> void:
	add_to_group(&"spell_book_pickup")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_ensure_collision_shape()
	_ensure_visual_sprite()
	_connect_progression_signals()
	_sync_discovered_state()


func _exit_tree() -> void:
	_disconnect_progression_signals()
	for player in nearby_players:
		if player != null and is_instance_valid(player) and player.has_method("unregister_interaction_candidate"):
			player.call("unregister_interaction_candidate", self)
	nearby_players.clear()


func _process(delta: float) -> void:
	if not show_floating_tome or _sprite == null or not _sprite.visible:
		return
	_bob_elapsed += maxf(delta, 0.0)
	_sprite.position.y = _base_sprite_y + sin(_bob_elapsed * bob_speed) * bob_amplitude


func get_resolved_book_id() -> StringName:
	if book_id != &"":
		return book_id
	if item_definition != null and item_definition.spell_book_id != &"":
		return item_definition.spell_book_id
	return &""


func get_resolved_title() -> String:
	if not display_title.strip_edges().is_empty():
		return display_title.strip_edges()
	if item_definition != null and not item_definition.display_name.strip_edges().is_empty():
		return item_definition.display_name.strip_edges()
	var resolved_id := get_resolved_book_id()
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression != null and progression.has_method("get_book_display_name"):
		return String(progression.call("get_book_display_name", resolved_id))
	return String(resolved_id).replace("_", " ").capitalize()


func is_collected() -> bool:
	return _collected


func can_interact(actor: Node) -> bool:
	if get_resolved_book_id() == &"":
		return false
	if consume_on_interact and _collected:
		return false
	if not allow_reread and _is_already_discovered():
		return false
	var player := actor as Node2D
	if player == null:
		return false
	if not nearby_players.is_empty() and not nearby_players.has(player):
		return false
	return true


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	return discover_for_actor(actor)


func discover_for_actor(actor: Node = null) -> bool:
	var resolved_id := get_resolved_book_id()
	if resolved_id == &"":
		return false
	if consume_on_interact and _collected:
		return false

	var progression := get_node_or_null("/root/ProgressionSystem")
	var newly_discovered := false
	if progression != null and progression.has_method("discover_book"):
		newly_discovered = bool(progression.call("discover_book", resolved_id))

	if collect_into_inventory and item_definition != null and actor != null and actor.has_method("get_inventory"):
		var inventory := actor.call("get_inventory") as InventoryModel
		if inventory != null and inventory.get_quantity(item_definition.id) <= 0:
			inventory.add(item_definition.id, 1)

	if not newly_discovered and allow_reread:
		var hud := get_node_or_null("/root/PlayerHud")
		if hud != null and hud.has_method("show_progression_notice"):
			var excerpt := discovery_excerpt.strip_edges()
			if excerpt.is_empty() and item_definition != null:
				excerpt = item_definition.book_excerpt.strip_edges()
			if excerpt.is_empty():
				excerpt = "Already studied — check Pause -> Abilities."
			hud.call("show_progression_notice", get_resolved_title(), excerpt, Color(0.88, 0.76, 0.44, 1.0), 3.4)

	if consume_on_interact:
		_mark_collected()

	book_read.emit(resolved_id, newly_discovered, actor)
	return true


func get_interaction_action(_actor: Node) -> StringName:
	return interaction_action


func get_interaction_priority(_actor: Node) -> int:
	return interaction_priority


func get_interaction_prompt(_actor: Node) -> String:
	var title := get_resolved_title()
	if title.is_empty():
		return interaction_prompt
	return "%s: %s" % [interaction_prompt, title]


func get_interaction_prompt_position(_actor: Node) -> Vector2:
	return global_position + prompt_offset


func _on_body_entered(body: Node) -> void:
	if not _is_player_body(body):
		return
	var player := body as Node2D
	if player != null and not nearby_players.has(player):
		nearby_players.append(player)
	if body.has_method("register_interaction_candidate"):
		body.call("register_interaction_candidate", self)


func _on_body_exited(body: Node) -> void:
	var player := body as Node2D
	if player != null:
		nearby_players.erase(player)
	if body != null and body.has_method("unregister_interaction_candidate"):
		body.call("unregister_interaction_candidate", self)


func _is_player_body(body: Node) -> bool:
	return body != null and is_instance_valid(body) and body.is_in_group(player_group)


func _is_already_discovered() -> bool:
	var resolved_id := get_resolved_book_id()
	if resolved_id == &"":
		return false
	var progression := get_node_or_null("/root/ProgressionSystem")
	return (
		progression != null
		and progression.has_method("has_discovered_book")
		and bool(progression.call("has_discovered_book", resolved_id))
	)


func _mark_collected() -> void:
	_collected = true
	monitoring = false
	visible = false
	for player in nearby_players:
		if player != null and is_instance_valid(player) and player.has_method("unregister_interaction_candidate"):
			player.call("unregister_interaction_candidate", self)
	nearby_players.clear()


func _sync_discovered_state() -> void:
	if consume_on_interact and _is_already_discovered():
		_mark_collected()
	elif consume_on_interact:
		_collected = false
		monitoring = true
		visible = true


func _connect_progression_signals() -> void:
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null:
		return
	if progression.has_signal(&"progression_restored") and not progression.is_connected(&"progression_restored", _sync_discovered_state):
		progression.connect(&"progression_restored", _sync_discovered_state)
	if progression.has_signal(&"book_discovered") and not progression.is_connected(&"book_discovered", _on_book_discovered):
		progression.connect(&"book_discovered", _on_book_discovered)


func _disconnect_progression_signals() -> void:
	var progression := get_node_or_null("/root/ProgressionSystem")
	if progression == null:
		return
	if progression.has_signal(&"progression_restored") and progression.is_connected(&"progression_restored", _sync_discovered_state):
		progression.disconnect(&"progression_restored", _sync_discovered_state)
	if progression.has_signal(&"book_discovered") and progression.is_connected(&"book_discovered", _on_book_discovered):
		progression.disconnect(&"book_discovered", _on_book_discovered)


func _on_book_discovered(discovered_id: StringName) -> void:
	if discovered_id == get_resolved_book_id():
		_sync_discovered_state()


func _ensure_collision_shape() -> void:
	for child in get_children():
		if child is CollisionShape2D:
			return
	var shape_node := CollisionShape2D.new()
	shape_node.name = "InteractionShape"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(52.0, 56.0)
	shape_node.shape = rect
	shape_node.position = Vector2(0.0, -24.0)
	add_child(shape_node)


func _ensure_visual_sprite() -> void:
	_sprite = get_node_or_null("BookSprite") as Sprite2D
	if _sprite == null and show_floating_tome:
		_sprite = Sprite2D.new()
		_sprite.name = "BookSprite"
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.position = Vector2(0.0, _base_sprite_y)
		add_child(_sprite)
	if _sprite != null:
		_sprite.visible = show_floating_tome
		_base_sprite_y = _sprite.position.y
		if _sprite.texture == null:
			_sprite.texture = item_definition.icon if (item_definition != null and item_definition.icon != null) else DEFAULT_BOOK_ICON
