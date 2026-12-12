class_name CreatureHpBar extends ProgressBar


func _ready() -> void:
	theme_type_variation = &"CreatureHealthBar"
	CleanModeSystem.connect_mode_changed(self, _on_clean_mode_changed)
	_refresh_clean_visibility()


func _exit_tree() -> void:
	CleanModeSystem.disconnect_mode_changed(self, _on_clean_mode_changed)


func setup_hp(max_hp: float, current_hp: float) -> void:
	max_value = max_hp
	set_hp(current_hp)


func set_hp(current_hp: float) -> void:
	value = clampf(current_hp, min_value, max_value)
	_refresh_clean_visibility()


func _on_clean_mode_changed(_clean_enabled: bool) -> void:
	_refresh_clean_visibility()


func _refresh_clean_visibility() -> void:
	if CleanModeSystem.is_clean_active(self):
		visible = value < max_value - 0.001
	else:
		visible = true
