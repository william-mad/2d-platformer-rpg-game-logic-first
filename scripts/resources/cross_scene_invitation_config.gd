class_name CrossSceneInvitationConfig
extends Resource

@export var enabled: bool = true
@export var prompt_title: String = ""
@export var prompt_options: PackedStringArray = ["Yes", "Not now"]
@export var invitation_dialogue_definition: DialogueDefinition
@export var invitation_accept_choice_id: StringName = &"accept"
@export var invitation_portrait_expression: StringName = &"neutral"
@export_range(0.5, 60.0, 0.1, "suffix:s") var prompt_timeout_seconds: float = 20.0
@export var mark_spot_unavailable_after_attempt: bool = true
@export var use_npc_arrival_position: bool = false
@export var npc_arrival_position: Vector2 = Vector2.ZERO
@export var player_arrival_spawn_id: StringName = &""
@export var npc_marker_path: NodePath = NodePath("NpcPosition")
@export var player_marker_path: NodePath = NodePath("PlayerPosition")
