const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {spawnSync} = require('node:child_process');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'display-layouts-lid-'));
try {
  for (const file of ['LidService.qml', 'lid-session.sh', 'monitor-session.py'])
    fs.copyFileSync(path.join(__dirname, file), path.join(dir, file));
  fs.mkdirSync(path.join(dir, 'bin'));
  fs.mkdirSync(path.join(dir, 'runtime'), {mode: 0o700});
  // Replace only the D-Bus lock acquisition; run the real lifetime helper.
  fs.writeFileSync(path.join(dir, 'bin/systemd-inhibit'), `#!/usr/bin/env bash
printf '%s\\n' "$$" >> "$LID_TEST_PIDS"
while [[ "$1" != bash ]]; do shift; done
exec "$@"
`, {mode: 0o755});
  fs.writeFileSync(path.join(dir, 'bin/hyprctl'), `#!/usr/bin/env python3
import json, os, sys
with open(os.environ['MONITOR_TEST_LOG'], 'a') as log:
    log.write(json.dumps(sys.argv[1:]) + '\\n')
if sys.argv[1] == 'monitors':
    print(json.dumps([dict(name='eDP-1', id=0, width=1920, height=1080, refreshRate=60, x=0, y=0, scale=1, transform=0, disabled=False)]))
else:
    print('ok')
`, {mode: 0o755});
  fs.writeFileSync(path.join(dir, 'shell.qml'), `import QtQuick
import Quickshell
ShellRoot {
  property int phase: 0
  property bool monitorDone: false
  Connections { target: service.item; function onMonitorsChanged() { monitorDone = true } }
  Loader { id: service; source: "LidService.qml" }
  Timer {
    interval: 100; running: true; repeat: true
    onTriggered: {
      if (phase === 0 && service.item) { service.item.toggle(); phase = 1 }
      else if (phase === 1 && service.item.active) { service.item.toggle(); phase = 2 }
      else if (phase === 2 && !service.item.active && !service.item.busy) { service.item.toggle(); phase = 3 }
      else if (phase === 3 && service.item.active) { service.item.runCommands([["hyprctl", "eval", 'hl.monitor({ output = "eDP-1", mode = "1280x720@60" })']]); phase = 4 }
      else if (phase === 4 && monitorDone) { service.active = false; phase = 5 }
      else if (phase === 5) { console.log("LID_LIFECYCLE_OK"); Qt.quit() }
    }
  }
  Timer { interval: 5000; running: true; onTriggered: Qt.quit() }
}
`);
  const result = spawnSync('quickshell', ['-p', dir, '--no-color'], {
    encoding: 'utf8', timeout: 8000,
    env: {...process.env, PATH: path.join(dir, 'bin') + ':' + process.env.PATH,
      LID_TEST_PIDS: path.join(dir, 'pids'), MONITOR_TEST_LOG: path.join(dir, 'monitor-log'), XDG_RUNTIME_DIR: path.join(dir, 'runtime'),
      QT_QPA_PLATFORM: 'offscreen', QT_QPA_PLATFORMTHEME: 'basic'}
  });
  const output = result.stdout + result.stderr;
  assert.equal(result.status, 0, output);
  assert.match(output, /LID_LIFECYCLE_OK/, output);
  const pids = fs.readFileSync(path.join(dir, 'pids'), 'utf8').trim().split('\n');
  assert.equal(pids.length, 2, 'Toggle must acquire a new inhibitor after releasing the first');
  for (const pid of pids) {
    assert.throws(() => process.kill(Number(pid), 0), {code: 'ESRCH'}, 'No inhibitor may survive unload');
  }
  let restored = false;
  for (let attempt = 0; attempt < 40; attempt++) {
    const log = fs.readFileSync(path.join(dir, 'monitor-log'), 'utf8');
    restored = log.includes('1920x1080@60');
    if (restored) break;
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 50);
  }
  assert.equal(restored, true, 'Unloading the real QML service must restore the original resolution');
  console.log('Session lifecycle: lid release and original monitor resolution restored after unload');
} finally {
  fs.rmSync(dir, {recursive: true, force: true});
}
