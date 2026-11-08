class_name PoisonCloud
extends Area2D

## Lingering aftermath of a puffshroom detonation: a toxic zone that ticks
## small damage to players and NPCs standing inside it while it slowly thins
## out. Monsters are immune (layer 2 only), and the cloud itself is the damage
## source, so poison kills never credit XP to anyone.

@export var damage_per_tick: float = 0.35
@export var knockout_damage_per_tick: float = 3.0
@export_range(0.1, 5.0, 0.1, "suffix:s") var tick_interval_seconds: float = 0.5
@export_range(0.5, 20.0, 0.5, "suffix:s") var cloud_duration_seconds: float = 4.0
@export_range(0.0, 1.0, 0.05) var initial_damage_flash_alpha: float = 0.85

var _remaining_seconds: float = 0.0
var _tick_timer: float = 0.0
var _wobble_phase: float = 0.0
var _finished: bool = false

@onready var flash_polygon: Polygon2D = get_node_or_null("Flash") as Polygon2D
@onready var haze_polys: Array[Polygon2D] = []
@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	add_to_group(&"poison_cloud")
	_remaining_seconds = maxf(cloud_duration_seconds, 0.2)
	_tick_timer = maxf(tick_interval_seconds, 0.1)
	for child in get_children():
		var polygon := child as Polygon2D
		if polygon != null and polygon.name != &"Flash":
			haze_polys.append(polygon)
	_play_flash()


func _play_flash() -> void:
	if flash_polygon == null:
		return
	flash_polygon.modulate.a = initial_damage_flash_alpha
	var tween := create_tween()
	tween.tween_property(flash_polygon, "modulate:a", 0.0, 0.3)


func _physics_process(delta: float) -> void:
	if _finished:
		return
	_remaining_seconds -= delta
	if _remaining_seconds <= 0.0:
		_dissipate()
		return

	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = maxf(tick_interval_seconds, 0.1)
		_apply_poison_tick()

	_wobble_phase += delta
	_wobble_visuals(delta)


func _apply_poison_tick() -> void:
	if not is_inside_tree():
		return
	for body in get_overlapping_bodies():
		var candidate := body as Node2D
		if candidate == null or not is_instance_valid(candidate):
			continue
		if candidate.is_in_group("monster") or candidate.is_in_group("monsters"):
			continue
		if not candidate.has_method("take_damage"):
			continue
		var dead_value = candidate.get("dead")
		if typeof(dead_value) == TYPE_BOOL and bool(dead_value):
			continue
		if candidate.has_method("get_current_health") and float(candidate.call("get_current_health")) <= 0.0:
			continue
		candidate.call("take_damage", damage_per_tick, global_position, self, knockout_damage_per_tick)


func _wobble_visuals(_delta: float) -> void:
	var thinning := clampf(_remaining_seconds / maxf(cloud_duration_seconds, 0.2), 0.0, 1.0)
	for index in haze_polys.size():
		var polygon := haze_polys[index]
		var offset := float(index) * 2.1
		polygon.position.x = sin(_wobble_phase * 1.7 + offset) * 6.0
		polygon.position.y = cos(_wobble_phase * 1.3 + offset) * 4.0 - 18.0
		polygon.modulate.a = (0.28 + 0.1 * sin(_wobble_phase * 2.0 + offset)) * thinning


func _dissipate() -> void:
	if _finished:
		return
	_finished = true
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_callback(Callable(self, "queue_free"))
