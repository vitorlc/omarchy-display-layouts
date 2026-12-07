const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const base = __dirname + '/';
const source = fs.readFileSync(base + 'Panel.qml', 'utf8');
const functions = [...source.matchAll(/^  function \w+\([^\n]*\) \{[\s\S]*?^  \}/gm)].map(m => m[0]).join('\n');
const commands = [];
const ctx = vm.createContext({Model: require(base + 'Model.js'), externalDisplay: {name:'DP-1',width:1920,height:1080}, resolutions:[{label:'1920×1080',mode:'1920x1080@60'},{label:'1280×720',mode:'1280x720@60'}], cursor: -1, cursorActive:false, resolutionPicker:false, resolutionOutput:'', lidService:null, lidIgnored:false, strings:{t:k=>k}});
vm.runInContext(functions, ctx);
ctx.enqueue = x => commands.push(...x);
ctx.activate('resolution');
assert.equal(commands.length, 0, 'Opening resolution must not apply the next mode');
assert.equal(ctx.resolutionPicker, true);
ctx.rows = ctx.buildRows();
ctx.moveCursor(1);
assert.equal(commands.length, 0, 'Navigation must not apply a mode');
ctx.activate('resolution:1280x720@60');
assert.deepEqual(commands, ['hl.monitor({ output = "DP-1", mode = "1280x720@60" })']);
assert.equal(ctx.resolutionPicker, false);
ctx.activate('resolution');
ctx.activate('resolution:999x999@60');
assert.equal(commands.length, 1, 'Unknown modes must not apply');
ctx.externalDisplay = {name:'DP-2',width:1920,height:1080};
ctx.activate('resolution:1280x720@60');
assert.equal(commands.length, 1, 'A replacement monitor must not receive the old choice');
ctx.activate('resolution-back');
assert.equal(ctx.resolutionPicker, false);
console.log('Resolution interaction checks passed');

// A desktop without an internal display must never disable its only output.
ctx.internalDisplay = null;
ctx.resolutionPicker = false;
ctx.lidIgnored = false;
ctx.lidService = null;
ctx.rows = ctx.buildRows();
assert.equal(ctx.rows.find(row => row.key === 'laptop').enabled, false);
ctx.laptopOnly();
assert.equal(commands.length, 1, 'Laptop-only must do nothing without an internal display');
console.log('Desktop display safety checks passed');

let lidToggles = 0;
ctx.lidService = {busy: false, toggle: () => lidToggles++};
ctx.toggleLid();
assert.equal(lidToggles, 1);
ctx.lidService = null;
ctx.toggleLid();
assert.equal(lidToggles, 1);
assert.equal(ctx.buildRows().find(row => row.key === 'lid').enabled, false);
console.log('Lid service delegation checks passed');

// Commands that change monitor state must use the service that owns the snapshot.
const routeCtx = vm.createContext({
  Model: require(base + 'Model.js'),
  internalDisplay: {name: 'eDP-1', disabled: false},
  externalDisplay: {name: 'DP-1', disabled: true},
  actionError: '',
  strings: {t: key => key},
});
const batches = [];
routeCtx.lidService = {runCommands: batch => batches.push(JSON.parse(JSON.stringify(batch)))};
vm.runInContext(functions, routeCtx);
routeCtx.externalOnly();
routeCtx.extendBoth();
assert.deepEqual(batches, [
  [
    ['hyprctl', 'eval', 'hl.monitor({ output = "DP-1", disabled = false })'],
    ['hyprctl', 'eval', 'hl.monitor({ output = "eDP-1", disabled = true })'],
  ],
  [['hyprctl', 'reload']],
]);
routeCtx.lidService = null;
routeCtx.externalOnly();
assert.equal(routeCtx.actionError, 'command.error');
assert.equal(batches.length, 2);
console.log('Display changes use the snapshot service');
