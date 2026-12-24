class_name AudioCueEntry
extends Resource

## Data entry for a semantic audio cue (music track, stinger, ambience loop, SFX, or UI sound).
## Leaving `stream` null creates a documented drop-in slot that fails silently with zero errors.

@export var id: StringName = &""
@export var stream: AudioStream
@export var bus: StringName = &"SFX"
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var volume_db: float = 0.0
@export var loop: bool = false
@export_range(0.0, 15.0, 0.05, "suffix:s") var fade_in_seconds: float = 1.6
@export_range(0.0, 15.0, 0.05, "suffix:s") var fade_out_seconds: float = 1.4
@export_range(0.25, 2.5, 0.01) var pitch_scale: float = 1.0
@export_range(0.0, 0.5, 0.005) var pitch_jitter: float = 0.0
@export_range(0.0, 10.0, 0.01, "suffix:s") var cooldown_seconds: float = 0.0
## Optional cap for long stingers or samples (0.0 plays the full clip).
@export_range(0.0, 120.0, 0.1, "suffix:s") var max_play_seconds: float = 0.0
@export_multiline var description: String = ""


func has_playable_stream() -> bool:
	return stream != null
