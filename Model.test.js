const assert = require("assert")
const Model = require("./Model.js")

// Expression building: every interpolated value is checked.
assert.strictEqual(
  Model.monitorEval("eDP-1", { disabled: true }),
  'hl.monitor({ output = "eDP-1", disabled = true })'
)
assert.strictEqual(
  Model.monitorEval("HDMI-A-1", { mode: "1920x1080@60.00", position: "auto-right", scale: 1.25 }),
  'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60.00", position = "auto-right", scale = 1.25 })'
)
// Hostile or malformed values must never reach the Lua evaluator.
assert.strictEqual(Model.monitorEval('eDP-1", disabled = true }) --', { disabled: false }), "")
assert.strictEqual(Model.monitorEval("eDP-1", { mode: '1080@60", scale = 4' }), "")
assert.strictEqual(Model.monitorEval("eDP-1", { position: 'auto"; rm -rf /' }), "")
assert.strictEqual(Model.monitorEval("eDP-1", { scale: 99 }), "")
assert.strictEqual(Model.monitorEval("eDP-1", { mirror: "../x" }), "")

// Parsing caps the list and drops entries with unusable names.
const parsed = Model.parseDisplays(JSON.stringify([
  { name: "eDP-1", disabled: false, width: 1366, height: 768, scale: 1 },
  { name: "HDMI-A-1", disabled: true, width: 1920, height: 1080, scale: 1 },
  { name: "bad name", width: 1 }
]))
assert.strictEqual(parsed.length, 2)
assert.strictEqual(Model.findInternal(parsed).name, "eDP-1")
assert.strictEqual(Model.findExternal(parsed).name, "HDMI-A-1")
assert.deepStrictEqual(Model.parseDisplays("not json"), [])

// Distinct sizes keep the first (highest) refresh rate.
const resolutions = Model.distinctResolutions([
  "1920x1080@74.97Hz",
  "1920x1080@60.00Hz",
  "1280x720@60.00Hz"
])
assert.deepStrictEqual(resolutions.map(r => r.mode), ["1920x1080@74.97", "1280x720@60.00"])
assert.strictEqual(Model.currentResolutionIndex(resolutions, 1920, 1080), 0)
assert.strictEqual(Model.currentResolutionIndex(resolutions, 800, 600), -1)

console.log("Model.js: all checks passed")

// Read compositor state, including numeric mirror target zero and reversed mirroring.
const layout = monitors => Model.currentLayout(Model.parseDisplays(JSON.stringify(monitors)))
const laptop = {name: "eDP-1", id: 0, mirrorOf: "none"}
const external = {name: "HDMI-A-1", id: 1, mirrorOf: "none"}
assert.equal(layout([laptop]), "laptop")
assert.equal(layout([laptop, {...external, disabled: true}]), "laptop")
assert.equal(layout([{...laptop, disabled: true}, external]), "external")
assert.equal(layout([external]), "external")
assert.equal(layout([laptop, external]), "extend")
assert.equal(layout([laptop, {...external, mirrorOf: "0"}]), "mirror")
assert.equal(layout([laptop, {...external, mirrorOf: 0}]), "mirror")
assert.equal(layout([laptop, {...external, mirrorOf: "eDP-1"}]), "mirror")
assert.equal(layout([{...laptop, mirrorOf: "1"}, external]), "mirror")
assert.equal(layout([laptop, {...external, mirrorOf: "99"}]), "")
assert.equal(layout([]), "")
assert.equal(layout([{name: "FALLBACK"}]), "")
assert.equal(layout([{...laptop, disabled: true}, {...external, disabled: true}]), "")
assert.equal(layout([laptop, external, {name: "DP-2"}]), "")
console.log("Current layout checks passed")
