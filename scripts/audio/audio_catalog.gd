class_name AudioCatalog
extends Resource

## Data-driven catalog mapping semantic cue IDs (`music.*`, `stinger.*`, `ambience.*`, `sfx.*`, `ui.*`)
## to AudioCueEntry resources with gain normalization, loop flags, fade times, and cooldown settings.

@export var cues: Array[AudioCueEntry] = []:
	set(value):
		cues = value
		_index_dirty = true

var _cue_by_id: Dictionary = {}
var _index_dirty: bool = true


func get_cue(cue_id: StringName) -> AudioCueEntry:
	if cue_id == &"":
		return null
	_ensure_index()
	return _cue_by_id.get(cue_id, null) as AudioCueEntry


func has_cue(cue_id: StringName) -> bool:
	if cue_id == &"":
		return false
	_ensure_index()
	return _cue_by_id.has(cue_id)


func has_playable_cue(cue_id: StringName) -> bool:
	var cue := get_cue(cue_id)
	return cue != null and cue.has_playable_stream()


func get_all_cue_ids() -> Array[StringName]:
	_ensure_index()
	var ids: Array[StringName] = []
	for key in _cue_by_id.keys():
		ids.append(key as StringName)
	return ids


func rebuild_index() -> void:
	_cue_by_id.clear()
	for entry in cues:
		if entry == null or entry.id == &"":
			continue
		_cue_by_id[entry.id] = entry
	_index_dirty = false


func _ensure_index() -> void:
	if _index_dirty:
		rebuild_index()
