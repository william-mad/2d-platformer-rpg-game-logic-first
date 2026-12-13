class_name NpcCharacterProfile extends Resource

## Authored presentation metadata for character browsers and other UI. Actor
## identity remains owned by NpcIdentity/SocialNpc and is deliberately absent.
@export var display_name: String = ""
@export var subtitle: String = ""
@export_multiline var description: String = ""
@export var portrait: Texture2D
@export var accent_color: Color = Color(0.31, 0.62, 0.72, 1.0)


const PROFILE_SEARCH_TEMPLATES := [
	"res://data/character_profiles/%s.tres",
]
const DEFAULT_ACCENT := Color(0.31, 0.62, 0.72, 1.0)

static var _authored_snapshot_cache: Dictionary = {}


func get_snapshot() -> Dictionary:
	return {
		"display_name": display_name.strip_edges(),
		"subtitle": subtitle.strip_edges(),
		"description": description.strip_edges(),
		"portrait_path": (
			String(portrait.resource_path).strip_edges()
			if portrait != null
			else ""
		),
		"accent_color": accent_color,
	}


static func get_authored_snapshot_for_id(actor_id: String) -> Dictionary:
	var clean_id := actor_id.strip_edges().to_lower()
	if clean_id.is_empty() or clean_id == "__player__" or clean_id.contains("/"):
		return {}
	if _authored_snapshot_cache.has(clean_id):
		return (_authored_snapshot_cache[clean_id] as Dictionary).duplicate(true)

	var snapshot: Dictionary = {}
	for template in PROFILE_SEARCH_TEMPLATES:
		var path: String = String(template) % clean_id
		if ResourceLoader.exists(path):
			var profile := load(path) as NpcCharacterProfile
			if profile != null:
				snapshot = profile.get_snapshot()
				break
	_authored_snapshot_cache[clean_id] = snapshot
	return snapshot.duplicate(true)


static func apply_authored_defaults(profile: Dictionary, actor_id: String) -> Dictionary:
	var merged := profile.duplicate(true)
	if not String(merged.get("portrait_path", "")).strip_edges().is_empty():
		return merged
	var defaults := get_authored_snapshot_for_id(actor_id)
	if defaults.is_empty():
		return merged

	for field in ["portrait_path", "display_name", "subtitle", "description"]:
		var key := String(field)
		if String(merged.get(key, "")).strip_edges().is_empty():
			var fallback := String(defaults.get(key, "")).strip_edges()
			if not fallback.is_empty():
				merged[key] = fallback
	var current_accent = merged.get("accent_color", DEFAULT_ACCENT)
	if not (current_accent is Color) or (current_accent as Color).is_equal_approx(DEFAULT_ACCENT):
		var default_accent = defaults.get("accent_color", DEFAULT_ACCENT)
		if default_accent is Color:
			merged["accent_color"] = default_accent
	return merged


static func release_shared_resources() -> void:
	_authored_snapshot_cache.clear()
