# Dad Combat (melee mid-range fighter)

Dad's Fight state is replaced by his own melee brain
(`scenes/creatures/npc/states/dad_fight.gd`, wired in `dad_npc.tscn` the same
way Mom's fight override is). His root is `scripts/creatures/dad_npc.gd`
(`DadNpc extends SocialNpc`), which adds the deflection blink.

## Fight loop

1. **Stalk** — he keeps a 175-265px band around his target: backs off when
   crowded, closes when far. After every pattern he returns here.
2. **Jump combo** (preferred from 185-340px): 0.14s crouch telegraph with a
   landing marker at the predicted spot -> a committed arc jump (locked
   horizontal velocity, dodgeable mid-air) -> **three fast swings**
   (0.12s windup / 0.13s active each, 1.5 damage + 12 knockout, 92px forward
   arc) -> a hop back for spacing.
3. **Dash strike** (preferred when closer): 0.22s telegraph with ghost
   afterimages -> a 620px/s dash -> one **heavy swing** (2.5 damage + 20
   knockout, 105px arc) -> dash back.
4. Patterns alternate, with a 1.0-1.7s cooldown between them. If the target
   crowds inside 110px, he hop-retreats first.

## Deflection blink

Dad is immune to physical attacks. Damage whose delivery context carries a
physical discipline (`unarmed`, `sword` — the player's fists and swords) never
lands: instead Dad **blinks backward 150px** near-instantly with afterimages
(`DadNpc.take_damage` override). The deflection angers him toward the attacker
and escalates into his Fight state through
`can_start_fight_with -> can_transition_to_state -> request_state` (the same
route the reprimand coordinator uses), once the initial ReactToEvent reaction
has settled. Magic spells and untagged damage (monster contact, blasts) still
hurt him normally — that is the intended counterplay.

## Animation slots

Combat moves reserve named clips in Dad's animation controller: `jump`,
`swing_1`, `swing_2`, `swing_3`, `heavy_swing`, and `dash`. Missing clips are
checked before they are requested, so an unfinished animation slot cannot
cancel the active walk/idle locomotion. `blink` and `hurt` remain future slots.

## Placeholder combat visuals

Every telegraph is a replaceable placeholder node grouped under
`DadCombatVisual` on Dad's root (not under `BodyVisual`) in `dad_fight.gd`
(`_ensure_combat_visuals`). Keeping it separate means tuning combat cues never
scales Dad's sprite or collision:
- **Reach indicators** — a faint filled range wedge and outline, oriented toward
  the current attack direction during windup.
- **Slash motion** — a short curved blade trail with a soft glow sweeps through
  the lane during active frames. Sweep angles are converted to radians before
  applying them to Node2D transforms, and the cue mirrors left/right.
- **Landing marker** — a ground ellipse at the predicted jump landing spot.
- **Dash ghosts** — afterimage copies of Dad's sprite during dashes.

Delete or replace `DadCombatVisual` with pixel art whenever the illustrations
land — the hitboxes are independent of the visuals. Damage lands with a
`PunchImpact` spark at the target.

## Facing and retreating

While in his Fight state Dad faces the threat during spacing, retreats, and
jump-backs. During stalking retreats, the walk clip plays backward instead of
turning his body away; the controller's opt-in
`backward_locomotion_playback` flag (default false) negates only walk playback
speed and is reset outside that stalking retreat.

## Verification

```
godot --headless --path . --script test_dad_fight_runtime.gd
```

Covers script wiring, physical-deflect blink (no damage, repositions,
afterimages, anger, Fight escalation, cooldown immunity), magic and untagged
damage landing normally, and the full melee pressure loop: telegraph, committed
closing movement, swings connecting on a standing target, post-pattern spacing,
stable sprite scale, left-facing visuals, bounded slash rotation, and reversed
walk playback while retreating.
