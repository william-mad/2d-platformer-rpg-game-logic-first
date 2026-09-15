// PC integration contract: compare against the last desktop commit, not mobile.
// New animation nodes/resources are allowed; existing scene geometry is preserved.
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
const base = 'ac1a95375c104bf627cc1bcea637be3883bb2780';
const git = (...args) => execFileSync('git', args, { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
const text = p => fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');
const old = p => git('show', `${base}:${p}`).replace(/\r\n/g, '\n');
const failures = [];
function expect(ok, message) { if (!ok) failures.push(message); }
const hudScene = '00 _global/player_hud/player hud.tscn';
const hudScript = '00 _global/player_hud/player_hud.gd';
const replacedVitalsRoots = ['Control/hp margin cont', 'Control/mana margin cont', 'Control/HudFrame'];
const inSubtree = (key, root) => key === root || key.startsWith(`${root}/`);
const isReplacedVital = key => replacedVitalsRoots.some(root => inSubtree(key, root));
// Explicit follow-up request: grounded walking now follows 90% of live run
// speed; its old air/jump profile remains 120. Normalize ONLY these authorized
// substitutions before the original exact checks. All other PC protection stays.
function beforeAuthorizedChanges(p, source) {
  // Authorized combat follow-up: defer only a buffered dash's facing until
  // recovery. Preserve all existing cooldown, unlock, movement and input code.
  if (p === 'player/states/dash.gd') {
    source = source.replace(
      'func get_dash_state_from_input(_event: InputEvent, apply_facing: bool = true) -> PlayerState:',
      'func get_dash_state_from_input(_event: InputEvent) -> PlayerState:'
    ).replace(
      '\t# Attack recovery may buffer a dash without turning the still-active fist.\n' +
      '\tif apply_facing:\n\t\tplayer.apply_facing_left(dash_direction < 0.0)',
      '\tplayer.apply_facing_left(dash_direction < 0.0)'
    );
  }
  // Explicit dialogue follow-up: hold Z accelerates letters; only a fresh tap
  // advances, and Z is intercepted before focused Buttons consume ui_accept.
  // All non-input presentation/portrait/layout code remains exact to PC.
  if (p === 'scripts/ui/modal_dialogue_ui.gd') {
    source = source.replace('var held_advance_speed_multiplier: float = 8.0', 'var held_advance_speed_multiplier: float = 4.0')
      .replace('@export_range(0.1, 0.5, 0.01, "suffix:s") var advance_tap_seconds := 0.25\n', '')
      .replace('var _advance_press_started := -1\nvar _advance_tap_eligible := false\n', '')
      .replace(/^func _input\([\s\S]*?(?=^func _unhandled_input\()/m, '');
    source = source.replace(method(source, '_unhandled_input'), method(old(p), '_unhandled_input'))
      .replace('\t\t_advance_tap_eligible = false\n', '')
      .replaceAll('\t_advance_tap_eligible = false\n', '')
      .replaceAll('\t_advance_press_started = -1\n', '');
  }
  if (p === 'player/states/walk.gd') {
    source = source.replace(
      '## Ground walking stays just below the player\'s current, level-scaled run speed.\n' +
      '## Read the live value each movement step so progression/tuning cannot leave it stale.\n' +
      '@export_range(0.1, 0.99, 0.01) var walk_run_speed_ratio: float = 0.9\n' +
      '## Preserve separate horizontal walk air control. Vertical launch height is owned\n' +
      '## by Jump\'s single run profile, so changing this does not create a second arc.\n' +
      '@export var air_profile_speed: float = 120.0',
      '@export var walk_speed: float = 120.0'
    ).replace(
      'var walk_speed: float:\n\tget:\n\t\treturn player.get_run_speed() * clampf(walk_run_speed_ratio, 0.1, 0.99)\n\n', ''
    );
  }
  if (p === 'player/states/00_player_state.gd') {
    source = source.replace(
      '\t# Horizontal air control can retain walk/run identity; vertical jump height\n' +
      '\t# is deliberately independent and uses Jump\'s single run profile.\n' +
      '\treturn player.get_run_speed() if use_running_profile else walk.air_profile_speed',
      '\treturn player.get_run_speed() if use_running_profile else walk.walk_speed'
    );
  }
  // The user explicitly replaced HP/mana presentation. Keep every other HUD
  // line exact, including stat arithmetic, needs, knockout, XP and inventory.
  if (p === hudScript) {
    source = source.replace(
      '@onready var hpbar: PlayerStatBar = $Control/Vitals/HealthBar',
      '@onready var hpbar: TextureProgressBar = $"Control/hp margin cont/NinePatchRect/hpbar"'
    ).replace(
      '@onready var mana_bar: PlayerStatBar = $Control/Vitals/ManaBar',
      '@onready var mana_bar: TextureProgressBar = $"Control/mana margin cont/mana_2/mana"'
    ).replace(
      '@onready var mana_2_bar: Range = $Control/Vitals/ManaBar/Reserve',
      '@onready var mana_2_bar: TextureProgressBar = $"Control/mana margin cont/mana_2"'
    ).replace(
      '\tmana_bar.fill_color = _get_mana_attack_color(next_tier)',
      '\tmana_bar.tint_progress = _get_mana_attack_color(next_tier)'
    );
  }
  return source;
}
function sceneSections(source) {
  return source.split(/(?=^\[)/m).map(section => section.trim()).filter(Boolean);
}
function sectionKey(section) {
  const header = section.split('\n')[0];
  if (header.startsWith('[node ')) {
    const name = header.match(/name="([^"]+)"/)[1];
    const parent = header.match(/parent="([^"]+)"/)?.[1] || '';
    return `node:${parent}/${name}`;
  }
  const resource = header.match(/^\[(ext_resource|sub_resource) .*id="([^"]+)"/);
  return resource ? `${resource[1]}:${resource[2]}` : header.replace(/ load_steps=\d+/, '');
}
function verifyHudScene(before, after) {
  const previous = new Map(sceneSections(before).map(section => [sectionKey(section), section]));
  const current = new Map(sceneSections(after).map(section => [sectionKey(section), section]));
  // These exact resources belong only to the removed texture-based vitals.
  const replacedResources = new Set([
    'ext_resource:5_hud_frame',
    ...['Gradient_3vx8i', 'GradientTexture1D_w6j1a', 'Gradient_74uli',
      'GradientTexture2D_4h0pc', 'Gradient_mana_2', 'GradientTexture2D_mana_2',
      'Gradient_mana', 'GradientTexture2D_mana'].map(id => `sub_resource:${id}`),
  ]);
  for (const [key, section] of previous) {
    if (replacedResources.has(key) || (key.startsWith('node:') && isReplacedVital(key.slice(5)))) continue;
    // Resource count changes with the replacement. All remaining header fields
    // and complete unaffected node/resource bodies must remain unchanged.
    const normalize = value => key.startsWith('[gd_scene ') ? value?.replace(/ load_steps=\d+/, '') : value;
    expect(normalize(current.get(key)) === normalize(section), `Desktop non-vitals HUD section changed: ${key}`);
  }
  for (const key of current.keys()) {
    if (previous.has(key) || key.startsWith('ext_resource:') || key.startsWith('sub_resource:')) continue;
    const authorizedMasteryNotice = key === 'node:Control/CombatMasteryNotice';
    expect(authorizedMasteryNotice || (key.startsWith('node:') && inSubtree(key.slice(5), 'Control/Vitals')), `Unexpected HUD addition outside new vitals/mastery notice: ${key}`);
  }
}
const tracked = git('ls-tree', '-r', '--name-only', base).trim().split('\n');
const exact = [
  'project.godot', 'export_presets.cfg', 'icon.svg',
  '00 _global/player_hud/player hud.tscn', '00 _global/player_hud/player_hud.gd',
  'player/states/00_player_state.gd', 'player/states/dash.gd', 'player/states/walk.gd',
  'data/progression/abilities/dash.tres', 'scenes/levels/start_game_intro.tscn',
  'scenes/levels/title_screen.tscn', 'scripts/instances/title_screen.gd',
  'scripts/instances/intro_phone_minigame.gd', 'scenes/ui/modal_dialogue_ui.tscn',
  'scripts/ui/modal_dialogue_ui.gd', 'scenes/creatures/npc/states/roped.gd',
  // Explicit equipment follow-up authorizes the inventory screen/slot layout
  // and input changes. Focused inventory runtime tests cover their PC behavior.
  'ui/trade/trade_screen.gd', 'ui/trade/trade_screen.tscn',
  'scenes/things/rope.tscn',
  ...tracked.filter(p => /^(fonts\/|ui\/themes\/|scripts\/things\/rope)/.test(p)),
];
for (const p of exact) {
  if (p === hudScene) {
    verifyHudScene(old(p), text(p));
    continue;
  }
  const baseline = execFileSync('git', ['show', `${base}:${p}`]);
  const current = fs.readFileSync(p);
  const isText = !/\.(ttf|otf|png)$/.test(p);
  expect(isText ? old(p) === beforeAuthorizedChanges(p, text(p)) : baseline.equals(current), `Desktop protected file changed outside authorized locomotion/vitals: ${p}`);
}
const geometry = /^(position|scale|rotation|offset|offset_[a-z]+|anchor_[a-z]+|anchors_preset|pivot_offset|custom_minimum_size|texture_filter|stretch_mode|expand_mode|hframes|vframes|zoom|collision_layer|collision_mask|target_position)$/;
function nodes(source) {
  const result = new Map();
  let props;
  for (const line of source.split('\n')) {
    if (line.startsWith('[node ')) {
      const name = line.match(/name="([^"]+)"/)[1];
      const parent = line.match(/parent="([^"]+)"/)?.[1] || '';
      props = new Map(); result.set(`${parent}/${name}`, props);
    } else if (line.startsWith('[')) props = undefined;
    else if (props) {
      const match = line.match(/^([^=]+?) = (.*)$/);
      if (match && geometry.test(match[1])) props.set(match[1], match[2]);
    }
  }
  return result;
}
function shapes(source) {
  return new Map([...source.matchAll(/\[sub_resource type="([^"]*Shape2D)" id="([^"]+)"\]\n([\s\S]*?)(?=\n\[|$)/g)]
    .map(match => [match[2], match[0].trim()]));
}
let sceneCount = 0;
for (const p of tracked.filter(p => p.endsWith('.tscn'))) {
  if (!fs.existsSync(p) || old(p) === text(p)) continue;
  sceneCount++;
  const before = nodes(old(p)), after = nodes(text(p));
  const previousShapes = shapes(old(p)), nextShapes = shapes(text(p));
  for (const [id, definition] of previousShapes) {
    expect(nextShapes.get(id) === definition, `Desktop collision shape changed: ${p}: ${id}`);
  }
  for (const [key, props] of before) {
    // Only this inventory screen was expanded/reparented for the requested
    // equipment slot. Do not relax world, player, trade, or other UI geometry.
    if (p === 'ui/inventory/player_inventory_screen.tscn') continue;
    // Only the explicitly replaced HP/mana/frame subtrees may change geometry
    // or disappear. The rest of this HUD and every other scene remain protected.
    if (p === hudScene && isReplacedVital(key)) continue;
    expect(after.has(key), `Existing scene node removed: ${p}: ${key}`);
    if (!after.has(key)) continue;
    const next = after.get(key);
    for (const field of new Set([...props.keys(), ...next.keys()])) {
      expect(props.get(field) === next.get(field), `Desktop geometry changed: ${p}: ${key}: ${field}`);
    }
  }
}
function method(source, name) {
  return source.match(new RegExp(`^(?:static )?func ${name}\\([\\s\\S]*?(?=\\n(?:static )?func |(?![\\s\\S]))`, 'm'))?.[0].trim();
}
for (const name of ['get_run_speed', 'update_mana_charge', 'clear_mana_charge', 'spend_mana_2', '_handle_rope_input', '_consume_rope_pay_out_input',
  'is_rope_pay_out_control_active', '_move_and_slide_with_rope', '_get_rope_facing_direction']) {
  const p = 'player/scripts/player.gd';
  expect(method(old(p), name) === method(text(p), name), `Desktop movement/rope function changed: ${name}`);
}
for (const p of ['player/states/jump.gd', 'player/states/fall.gd']) {
  expect(method(old(p), 'handle_input') === method(text(p), 'handle_input'), `Desktop airborne input changed: ${p}`);
}
for (const p of ['scripts/ui/mobile_gameplay_controls.gd', 'scripts/ui/mobile_ui.gd', 'scripts/ui/control_hints.gd']) {
  expect(!fs.existsSync(p), `Mobile UI unexpectedly imported: ${p}`);
}
// New art is intentional; neither it nor an engine import may rescale/recompress
// the images already authored for PC. Git handles their binary comparison.
for (const p of git('-c', 'core.safecrlf=false', 'diff', '--name-only', base, '--', 'images', 'fonts').trim().split('\n').filter(Boolean)) {
  expect(!tracked.includes(p), `Existing desktop asset/import configuration changed: ${p}`);
}
console.log(JSON.stringify({ protectedFiles: exact.length, changedScenesChecked: sceneCount, failures }, null, 2));
process.exitCode = failures.length ? 1 : 0;
