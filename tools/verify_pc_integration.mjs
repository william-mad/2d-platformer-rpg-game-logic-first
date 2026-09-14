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
// Explicit follow-up request: grounded walking now follows 90% of live run
// speed; its old air/jump profile remains 120. Normalize ONLY these authorized
// substitutions before the original exact checks. All other PC protection stays.
function beforeAuthorizedLocomotion(p, source) {
  if (p === 'player/states/walk.gd') {
    source = source.replace(
      '## Ground walking stays just below the player\'s current, level-scaled run speed.\n' +
      '## Read the live value each movement step so progression/tuning cannot leave it stale.\n' +
      '@export_range(0.1, 0.99, 0.01) var walk_run_speed_ratio: float = 0.9\n' +
      '## Preserve the established PC walk-jump trajectory; faster ground travel must not\n' +
      '## silently retune jump height, air control, or rope-assisted jumps.\n' +
      '@export var air_profile_speed: float = 120.0',
      '@export var walk_speed: float = 120.0'
    ).replace(
      'var walk_speed: float:\n\tget:\n\t\treturn player.get_run_speed() * clampf(walk_run_speed_ratio, 0.1, 0.99)\n\n', ''
    );
  }
  if (p === 'player/states/00_player_state.gd') {
    source = source.replace(
      '\t# Ground walk now follows run speed, but existing PC jump profiles stay authored.\n' +
      '\treturn player.get_run_speed() if use_running_profile else walk.air_profile_speed',
      '\treturn player.get_run_speed() if use_running_profile else walk.walk_speed'
    );
  }
  return source;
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
  'ui/inventory/player_inventory_screen.gd', 'ui/inventory/player_inventory_screen.tscn',
  'ui/trade/trade_screen.gd', 'ui/trade/trade_screen.tscn',
  'scenes/things/rope.tscn',
  ...tracked.filter(p => /^(fonts\/|ui\/themes\/|scripts\/things\/rope)/.test(p)),
];
for (const p of exact) {
  const baseline = execFileSync('git', ['show', `${base}:${p}`]);
  const current = fs.readFileSync(p);
  const isText = !/\.(ttf|otf|png)$/.test(p);
  expect(isText ? old(p) === beforeAuthorizedLocomotion(p, text(p)) : baseline.equals(current), `Desktop protected file changed outside authorized locomotion: ${p}`);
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
for (const name of ['get_run_speed', '_handle_rope_input', '_consume_rope_pay_out_input',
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
