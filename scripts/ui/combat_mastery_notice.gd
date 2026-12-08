extends PanelContainer

## Small, separate PC notice. Presentation observes progression; it never pays XP.
@export_range(1, 100, 1) var xp_notice_interval: int = 10
@export_range(1.0, 8.0, 0.5) var xp_notice_seconds: float = 2.0
@export_range(1.0, 8.0, 0.5) var rank_notice_seconds: float = 4.0

@onready var heading: Label = $Rows/Heading
@onready var detail: Label = $Rows/Detail
var _remaining: float = 0.0
var _rank_notice: bool = false


func _ready() -> void:
	hide()
	set_process(false)
	var progression := get_node("/root/ProgressionSystem")
	progression.skill_xp_changed.connect(_on_skill_xp_changed)
	progression.skill_rank_changed.connect(_on_skill_rank_changed)
	progression.progression_restored.connect(_clear)


func _process(delta: float) -> void:
	var flow := get_node("/root/GameplayFlow")
	if get_tree().paused or flow.is_world_progression_locked():
		hide()
		return
	_remaining = maxf(0.0, _remaining - delta)
	visible = _remaining > 0.0
	if not visible:
		_rank_notice = false
		set_process(false)


func _on_skill_xp_changed(domain_id: StringName, xp: int, delta: int, source: StringName, _context: Dictionary) -> void:
	if delta <= 0 or source == &"set" or source == &"reset" or _rank_notice:
		return
	var interval := maxi(xp_notice_interval, 1)
	@warning_ignore("integer_division")
	if xp / interval == (xp - delta) / interval:
		return
	_present(domain_id, false)


func _on_skill_rank_changed(domain_id: StringName, rank: int, previous_rank: int) -> void:
	if rank > previous_rank:
		_present(domain_id, true)


func _present(domain_id: StringName, ranked_up: bool) -> void:
	var summary: Dictionary = get_node("/root/ProgressionSystem").get_discipline_summary(domain_id)
	if summary.is_empty():
		return
	_rank_notice = ranked_up
	heading.text = "%s %d%s" % [summary.display_name, summary.rank, " — rank up!" if ranked_up else ""]
	var xp_text := "%d XP · MAX" % summary.xp if summary.max_rank else "%d/%d XP" % [summary.xp, summary.next_rank_xp]
	detail.text = "%s · +%s%% attack speed" % [xp_text, String.num((float(summary.attack_rate) - 1.0) * 100.0, 1)]
	_remaining = rank_notice_seconds if ranked_up else xp_notice_seconds
	set_process(true)


func _clear() -> void:
	_remaining = 0.0
	_rank_notice = false
	hide()
	set_process(false)
