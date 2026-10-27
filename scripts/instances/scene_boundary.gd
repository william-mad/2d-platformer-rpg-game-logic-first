class_name SceneBoundary extends NpcTravelDoor


func _init() -> void:
	auto_trigger_for_player = true
	hide_door_visual = true


func _ready() -> void:
	auto_trigger_for_player = true
	hide_door_visual = true
	add_to_group(&"scene_boundary")
	super._ready()
