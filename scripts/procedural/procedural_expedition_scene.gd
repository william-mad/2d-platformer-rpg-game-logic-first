class_name ProceduralExpeditionScene
extends RealTest1TimeView

## Root scene controller for the Procedural Jungle Expedition.
## Inherits daylight/night sky arcs, lighting, and weather integration from
## `RealTest1TimeView`, tags itself for `MotherCareSystem` as `outskirts`,
## and intentionally omits `NpcLocationScene` so social NPCs stay out of
## procedurally generated runs.

@export var mother_care_zone_tag: StringName = &"outskirts"

var _generator: ChunkLevelGenerator


func _enter_tree() -> void:
	var zone_text := String(mother_care_zone_tag).strip_edges()
	if not zone_text.is_empty():
		set_meta(&"mother_care_zone", StringName(zone_text))
		add_to_group(StringName("mother_care_zone:%s" % zone_text))


func _ready() -> void:
	super._ready()
	_generator = get_node_or_null("ChunkLevelGenerator") as ChunkLevelGenerator
	var player := get_node_or_null("Player")
	if _generator != null:
		if not _generator.level_generated.is_connected(_on_level_generated):
			_generator.level_generated.connect(_on_level_generated)
		if player != null:
			_generator.apply_camera_limits(player)
		_sync_expedition_audio(_generator.depth)


func _exit_tree() -> void:
	if _generator != null and is_instance_valid(_generator) and _generator.level_generated.is_connected(_on_level_generated):
		_generator.level_generated.disconnect(_on_level_generated)
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director != null and audio_director.has_method("clear_expedition_context"):
		audio_director.call("clear_expedition_context")


func _on_level_generated(report: Dictionary) -> void:
	var depth := int(report.get("depth", _generator.depth if _generator != null else 1))
	_sync_expedition_audio(depth)


func _sync_expedition_audio(depth: int) -> void:
	var audio_director := get_node_or_null("/root/AudioDirector")
	if audio_director == null or not audio_director.has_method("set_expedition_context"):
		return
	var profile_id := (
		_generator.level_profile.profile_id
		if (_generator != null and _generator.level_profile != null)
		else &""
	)
	audio_director.call("set_expedition_context", maxi(depth, 1), profile_id)
