# Editable PC health and mana bars

The old combined gold image frame and its texture-sized meters are no longer
used by PlayerHud. Two separate pixel-edged, warm-bordered panels now sit four
pixels apart. Health uses coral with a pale damage-loss trail and a low-health
color. Mana shows charged power on the main track and stored mana on a separate
violet rail; **RES** identifies the reserve number. Third markers and the existing
four charge-tier colors are preserved.

## Edit and preview

- Open `scenes/ui/player_health_bar.tscn` or `player_mana_bar.tscn`. Each works
  independently, with no player or running game required for its editor preview.
- Select the root. **Range > Value / Max Value / Min Value / Step** control the
  preview numbers and fill. **Identity** controls the name, number precision and
  whether numbers are visible. The root's size controls width.
- **Layout** controls inset, track height/top and proportional marker positions.
  **Palette** changes the panel, border, empty track, fill and text independently.
  **Health Feedback** controls the loss trail and the low-value warning separately.
- For mana reserve values, enable **Editable Children** on the inherited instance
  if needed, then select **Reserve** and edit its Range values. **Mana Reserve** on
  the root controls the rail and its color. Labels/fonts are ordinary Label nodes
  in the shared `scenes/ui/player_stat_bar.tscn` scene.
- In `00 _global/player_hud/player hud.tscn`, **Control > Vitals** owns the group
  position and width. Its **Separation** setting changes the gap. Its two scene
  instances remain independently styleable. Keep the group's bottom above the
  existing knockout meter and leave the needs/level area to the right clear.

The `@tool` component redraws on edits, not continuously while idle. It derives
geometry from its current size, so there is no PNG to redraw or hard-coded
texture resolution to resize. Numerical labels are exact while the health-loss
trail animates behind the new fill; changing the maximum rebases that trail.

## Runtime ownership and safety

Preview values are not player balance settings. In-game, the existing Player
Inspector values (`max_hp`, `max_mana`) and live damage/charge/spending feed the
same `setup_hp`, `set_hp`, `setup_mana`, `set_mana`, `set_mana_2` HUD methods.
Mana's fill color is selected by its existing attack tier at runtime; adjust
the four `MANA_ATTACK_*_COLOR` constants in the HUD script to retheme those tiers.
No combat arithmetic, regeneration, controls, rope behavior or player art sizes
change. Needs, knockout, XP, inventory and trade retain their existing setup.

`test_player_vitals_hud_runtime.gd` covers clamping, zero maximum, decimals,
changed maxima, independent charge/reserve, actual gameplay bindings, resizing,
instance-local styling, and the original PC HUD clearances. Story/inventory and
combat regressions are also checked using isolated saves.
