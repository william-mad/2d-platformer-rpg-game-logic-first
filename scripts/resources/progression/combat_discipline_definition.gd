class_name CombatDisciplineDefinition extends SkillDomainDefinition

## Registered by the existing skill-domain loader. A sword discipline only needs
## another resource and attacks pointing at its id; it needs no new XP service.
@export_group("Mastery")
## Cumulative XP for ranks 1..N. Keep the first entry at zero and entries increasing.
@export var rank_xp_thresholds: Array[int] = [0, 50, 150, 300, 500]
@export_range(1.0, 1.2, 0.01) var maximum_attack_rate: float = 1.15
@export_range(0, 100, 1) var practice_xp_per_hit: int = 1
@export_range(0, 100, 1) var combat_xp_per_hit: int = 1


func is_valid_definition() -> bool:
	if not super.is_valid_definition() or rank_xp_thresholds.is_empty() or rank_xp_thresholds[0] != 0:
		return false
	for index in range(1, rank_xp_thresholds.size()):
		if rank_xp_thresholds[index] <= rank_xp_thresholds[index - 1]:
			return false
	return is_finite(maximum_attack_rate)


func get_rank_for_xp(xp: int) -> int:
	var rank := 1
	for index in range(1, rank_xp_thresholds.size()):
		if xp < rank_xp_thresholds[index]:
			break
		rank = index + 1
	return rank


func get_attack_rate_for_xp(xp: int) -> float:
	if rank_xp_thresholds.size() <= 1:
		return 1.0
	var fraction := float(get_rank_for_xp(xp) - 1) / float(rank_xp_thresholds.size() - 1)
	# Hard safety cap also protects hand-edited resources. No global time scaling.
	return lerpf(1.0, clampf(maximum_attack_rate, 1.0, 1.2), fraction)
