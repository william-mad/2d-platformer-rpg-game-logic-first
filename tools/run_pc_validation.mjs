// Run Godot checks with isolated saves/settings; never use the player's AppData.
// GODOT_BIN selects the existing desktop engine. Pass test paths for a focused run.
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';

const engine = process.env.GODOT_BIN;
if (!engine || !fs.existsSync(engine)) throw new Error('Set GODOT_BIN to the desktop Godot executable.');
const root = process.cwd();
const reportDir = fs.mkdtempSync(path.join(root, '.godot', 'pc-validation-'));
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'godot-pc-validation-'));
const explicit = process.argv.slice(2);
const candidates = explicit.length ? explicit : [
  ...fs.readdirSync(root).filter(p => /^test_.*_runtime\.gd$/.test(p)),
  ...fs.readdirSync('test/unit').filter(p => /^test_.*\.gd$/.test(p)).map(p => 'test/unit/' + p),
];
const skipped = [];
const launches = new Map();
const tests = candidates.filter(p => {
  const source = fs.readFileSync(p, 'utf8');
  if (/^extends (SceneTree|["']res:\/\/test\/native_scene_tree_test\.gd["'])/m.test(source)) {
    launches.set(p, ['--script', p]);
    return true;
  }
  // Scene-attached tests need their ordinary node lifecycle, not --script.
  const scene = p.replace(/\.gd$/, '.tscn');
  if (/^extends Node/m.test(source) && fs.existsSync(scene)) {
    launches.set(p, [scene]);
    return true;
  }
  skipped.push(p);
  return false;
});
const results = [];
let cursor = 0;
async function run(test) {
  const name = test.replace(/[\\/]/g, '_');
  const appdata = path.join(profile, name);
  fs.mkdirSync(appdata, { recursive: true });
  const started = Date.now();
  const child = spawn(engine, ['--headless', '--path', root, ...launches.get(test)], {
    cwd: root, windowsHide: true,
    env: { ...process.env, APPDATA: appdata, XDG_DATA_HOME: appdata, XDG_CONFIG_HOME: appdata },
  });
  let output = '', timeout = false, scriptErrorSeen = false;
  const logPath = path.join(reportDir, name + '.log');
  const append = data => {
    output += data; fs.appendFileSync(logPath, data);
    // A stopped GDScript coroutine may never reach its test's quit(). Preserve
    // its backtrace, then end the failed test instead of waiting 90 seconds.
    if (!scriptErrorSeen && /^SCRIPT ERROR:/m.test(output)) {
      scriptErrorSeen = true;
      setTimeout(() => child.kill(), 250).unref();
    }
  };
  child.stdout.on('data', append);
  child.stderr.on('data', append);
  const timer = setTimeout(() => { timeout = true; child.kill(); }, 90000);
  const code = await new Promise(resolve => {
    child.on('error', error => { output += error.stack; resolve(-1); });
    child.on('close', resolve);
  });
  clearTimeout(timer);
  fs.writeFileSync(path.join(reportDir, name + '.log'), output);
  const scriptErrors = /^SCRIPT ERROR:/m.test(output);
  const result = { test, passed: code === 0 && !timeout && !scriptErrors, code, timeout,
    seconds: (Date.now() - started) / 1000,
    diagnostics: output.split(/\r?\n/).filter(line => /^(SCRIPT ERROR:|ERROR:|WARNING:)/.test(line)) };
  results.push(result);
  console.log(`${result.passed ? 'PASS' : 'FAIL'} ${test} (${result.seconds.toFixed(1)}s)`);
  fs.writeFileSync(path.join(reportDir, 'results.json'), JSON.stringify({ results, skipped, profile }, null, 2));
}
await Promise.all(Array.from({ length: Number(process.env.PC_TEST_JOBS) || 2 }, async () => {
  while (cursor < tests.length) await run(tests[cursor++]);
}));
console.log(JSON.stringify({ passed: results.filter(r => r.passed).length, total: tests.length,
  failed: results.filter(r => !r.passed).map(r => r.test), skipped, reportDir, profile }, null, 2));
process.exitCode = results.every(r => r.passed) ? 0 : 1;
