extends GridContainer

const MobileUi = preload("res://scripts/ui/mobile_ui.gd")
# Both Options screens use the same names and the same touch-control help.
const TOUCH_HINTS := {
	"MoveKey": "Right stick",
	"JumpKey": "Stick up",
	"VerticalAction": "CROUCH",
	"VerticalKey": "Stick down",
	"AttackAction": "ATTACK",
	"AttackKey": "Z · ATTACK",
	"DashKey": "X · DASH",
	"InteractAction": "INTERACT",
	"InteractKey": "C · ACT",
	"InventoryKey": "Menu → Inventory",
	"StatsAction": "CHARACTERS",
	"StatsKey": "Menu → Characters",
	"PauseAction": "PAUSE",
	"PauseKey": "MENU",
	"ChoicesAction": "DIALOGUE",
	"ChoicesKey": "Tap text / choice",
}


func _ready() -> void:
	if OS.has_feature("mobile"):
		_apply_touch_hints()


func _apply_touch_hints() -> void:
	for child in get_children():
		var label := child as Label
		if label == null:
			continue
		# Let each column fit its touch hint instead of reserving keyboard widths.
		label.custom_minimum_size.x = 0.0
		label.add_theme_font_size_override("font_size", MobileUi.SECONDARY_FONT_SIZE)
		if TOUCH_HINTS.has(String(label.name)):
			label.text = TOUCH_HINTS[String(label.name)]
