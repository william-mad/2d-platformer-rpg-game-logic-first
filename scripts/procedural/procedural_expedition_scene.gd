class_name ProceduralExpeditionScene
extends RealTest1TimeView

## Root scene controller for the Procedural Jungle Expedition.
## Inherits daylight/night sky arcs, lighting, and weather integration from
## `RealTest1TimeView`, tags itself for `MotherCareSystem` as `outskirts`,
## and intentionally omits `NpcLocationScene` so social NPCs stay out of
## procedurally generated runs.

@export var mother_care_zone_tag: StringName = &"outskirts"


func _enter_tree() -> void:
	var zone_text := String(mother_care_zone_tag).strip_edges()
	if not zone_text.is_empty():
		set_meta(&"mother_care_zone", StringName(zone_text))
		add_to_group(StringName("mother_care_zone:%s" % zone_text))


func _ready() -> void:
	super._ready()
	var generator := get_node_or_null("ChunkLevelGenerator") as ChunkLevelGenerator
	var player := get_node_or_null("Player")
	if generator != null and player != null:
		generator.apply_camera_limits(player)
