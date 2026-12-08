# Selective mobile-dev → PC integration

Prepared on 2026-09-12 on `codex/pc-shared-mobile-integration`, then committed as
`82e3a448a39948ef15cd5835b4dfcb97b34dc34b`. This PC integration is the main game
state, approved for promotion to `main` and publication to GitHub. The mobile
branch remains separate, with the exclusions below intentionally preserved.
The pre-existing untracked `ebflv 01/` folder is not part of the integration.

## Source and desktop baseline

- Desktop baseline: `ac1a95375c104bf627cc1bcea637be3883bb2780` (`main` and
  fetched `origin/main`). The PC checkout was already up to date with GitHub main.
- Mobile source: `b6bab79fb6fd49f2bf0d1a7202c9d55986124abe`
  (`origin/mobile-dev`, latest crouch/ledge poses and animation sampling).
- The branches had 85 mobile-only commits and one main-only commit. This is a
  selective content port onto the desktop baseline, not a whole-branch merge:
  a future merge still needs to account for the deliberately excluded changes.

## Imported and adapted

| Area | Included | PC adaptation / reason |
| --- | --- | --- |
| Efficiency | Budgeted NPC decision queue, scene-local candidate filtering, activity indexes, meal update batching, cached facing and discrete animation-frame sampling | Shared savings retained. Existing desktop targeting cadence and Mom attack timings are retained; Fight decisions use a 0.1-second budget instead of mobile's 0.4-second delay. No measured FPS gain is claimed. |
| NPC logic | Saved short-term memory, bounded personality choices, idle goal utility, staged routines, work resumption after threats, schedule/social ownership fixes | Uses the existing save, reservation and activity authorities. Does not change PC controls or rope ownership. |
| Relationships and dialogue | Combat social policy, bounded relationship history, expanded love/anger dialogue ladders, Mom variants, Maid/Mom escalation portraits, filtering and response logic | Existing desktop dialogue panel, numbered selection, portrait frame sizes and theme are retained. New history is a collapsed, keyboard-accessible section inside the existing pause-menu scroll column. |
| Story | Revised phone dialogue and three-ring gate, revised memory/montage and goddess sequence, home epilogue, saved 07:20 first-breakfast tutorial, clock/needs holds | Keeps the original PC hand-controlled phone minigame, unrotated phone image, portrait dimensions, image rectangles/stretch, and 1.85 final zoom. Only portrait cleanup and shared sequencing are ported. |
| Player animations | Breathing/blinking idle; three-punch combo and low punch; directional punch impacts; earth casting, projectile/wall/quake art and impacts; velocity-driven jump/fall/landing; crouch, ledge and roll presentation | New layers use the existing native 100-pixel frame grid and player scale. Existing image files/import settings, collision shapes and scene geometry stay unchanged. All new player sprite layers participate in the PC intro's grayscale, pixel snapping and fade effects. |
| Player combat logic | Contact-synchronized attack clock, hitbox deduplication, combo recovery/cancellation, cast synchronization, directional impact effects and short hit-stop | This intentionally updates attack timing/animation logic. Keyboard mappings, desktop movement speeds, jump settings and double-tap dash activation remain PC-native. Hit-stop replays both rope keys' press/releases so input is not lost during the brief pause. |
| Miscellaneous | Level 1 return-to-village door and test slime spawner, shared metric-label wrapping, scene cleanup fixes, source art and relevant tests/docs | Existing level positions and artwork are not moved or resized. The shared additions use the existing PC interaction system. |

Targeted `PC integration:` comments in the affected scripts explain the places
where the port intentionally differs from mobile. Shared system documentation
is included under `docs/`; the historical mobile architecture review is marked
as historical rather than a desktop performance claim.

## Deliberately preserved or excluded

- `project.godot`, export configuration, original icon, viewport/window sizing,
  rendering configuration and InputMap are unchanged.
- Rope scripts, rope scene, NPC roped state, player rope input/payout/facing and
  movement-solver methods are unchanged from `ac1a953`. Rope detection is not
  disabled or detached on PC. Both endpoint activation paths remain available.
- PC run/walk/jump/dash settings and progression requirements are unchanged.
  Touch jump buffering, separate mobile door input, dedicated mobile dash,
  movement multipliers and mobile rope-disable behavior are excluded.
- Original HUD, title screen, inventory/trade screens and modal dialogue UI are
  unchanged. Android Back handling, safe-area/touch controls, enlarged menu
  layouts and mobile phone/portrait reframing are excluded.
- There are **no new or changed font files or theme resources** in the mobile
  diff. Its font-size changes are touch-oriented UI overrides. Those are not
  imported; shared wrapping is retained, and new story/history text uses the
  existing PC typeface and size. The new objective is placed below the original
  HP/MP/needs display rather than over it.
- Phone app-icon experiments, mobile-only UI helpers/tests/docs, mobile-specific
  caller art and the bundled Linux engine archive are not imported.

`tools/verify_pc_integration.mjs` enforces 45 protected files, checks existing
node geometry and collision shapes in all seven changed scenes, verifies the
rope/movement methods, and rejects changes to existing desktop image assets or
their import configuration. New animation resources/nodes are allowed.

## Verification

Validated with the installed Godot 4.6.2 desktop engine; the project's engine and
export settings were not upgraded. The editor asset import completes without
script errors. Saves/settings used by tests are isolated from the player's
normal AppData profile.

- Desktop preservation contract: **45 protected files, seven changed scenes,
  zero failures**.
- Latest results across the broad sweep and focused re-runs: **101 of 108 test
  scripts pass**. All seven remaining failures were reproduced on the untouched
  `ac1a953` desktop checkout, as listed below. This is not an all-green suite.
- All 29 focused story, player-animation, combat/hit-stop, rope, relationship,
  memory, routine, work and scheduling checks have passing runs. The interactive
  activity check needed an isolated re-run after a shutdown crash.
- Rendered checks at the original 754 × 496 logical resolution pass: the PC
  phone interaction and portrait dimensions, longer dialogue choices, new
  breakfast banner/HUD clearance and expanded relationship history. Captures
  were visually inspected, including keyboard focus/scroll presentation.
- `git diff --check` passes.

### Existing failures, not hidden by this integration

| Test | Failure reproduced on original PC baseline |
| --- | --- |
| `test_activity_identity_runtime.gd` | Same-state work retarget/commit/rejection expectations. |
| `test_npc_scripted_control_runtime.gd` | Scripted movement's walk-animation expectation. |
| `test_npc_social_candidate_scorer_runtime.gd` | Two live candidate-ranking expectations. The separate offscreen refusal fixture was updated for the newly imported acceptance policy. |
| `test_talk_behavior_runtime.gd` | Finding/fighting the next monster after a search. |
| `test_trade_service_runtime.gd` | Base-price and trade-screen gold/update expectations. |
| `test_inventory_dump_runtime.gd` | Dumping player eligibility after the exclusion timeout. |
| `test_loot_magnet_runtime.gd` | Test accesses a freed loot instance; the coroutine stops before completing. |

Some headless runs also intermittently crash during engine shutdown after
printing their success marker; this was observed on the baseline too. Clean
focused re-runs passed. Existing Dad placeholder-animation and resource-shutdown
warnings remain. A full human gameplay/feel pass is still advisable; automated
checks and targeted rendered screens are not a complete playthrough.

Local evidence (ignored under `.godot/`): the broad sweep is in
`pc-validation-QoDmdh/`, final focused runs in `pc-validation-LgvFQF/` and
`pc-validation-F9HAqA/`, and rendered output in `pc-visual-check.log` plus
`pc-intro-call.png`, `pc-dialogue-choices.png`, `pc-breakfast.png` and
`pc-relationship-history.png`. Baseline comparison logs are under
`.godot/pc-baseline/.godot/pc-validation-*/`.

## Repeat the checks

From the project root, with `GODOT_BIN` pointing to a local Godot console binary:

```powershell
$env:GODOT_BIN = 'C:\path\to\Godot_console.exe'
& $env:GODOT_BIN --headless --editor --path . --import
node tools/verify_pc_integration.mjs
node tools/run_pc_validation.mjs
```

The runner understands both standalone test scripts and scene-attached tests.
Pass explicit test paths for a focused run, or set `PC_TEST_JOBS=1` to serialize
tests. Logs record failures rather than suppressing them. Optional rendered
coverage is `--script test_pc_story_presentation_runtime.gd -- --pc-capture`
without `--headless`; use an isolated test AppData profile for that as well.
