// Pure helpers for the Displays plugin: read `hyprctl monitors all -j`, build
// hl.monitor expressions safely, and list distinct resolutions.
//
// Every value interpolated into `hyprctl eval` is Lua source, so each one is
// validated here before it can reach the compositor (Omarchy's own monitor
// scripts do the same for output names).

function isInternal(name) {
  return /^(eDP|LVDS|DSI)-/.test(String(name || ""))
}

function safeName(name) {
  return /^[A-Za-z0-9._-]+$/.test(String(name || ""))
}

var positions = ["auto", "auto-left", "auto-right", "auto-up", "auto-down"]

function monitorEval(name, fields) {
  fields = fields || {}
  if (!safeName(name)) return ""

  var parts = ['output = "' + name + '"']

  if (fields.disabled !== undefined) {
    parts.push("disabled = " + (fields.disabled ? "true" : "false"))
  }

  if (fields.mode !== undefined) {
    var mode = String(fields.mode)
    if (mode !== "preferred" && !/^\d+x\d+@[\d.]+$/.test(mode)) return ""
    parts.push('mode = "' + mode + '"')
  }

  if (fields.position !== undefined) {
    var position = String(fields.position)
    if (positions.indexOf(position) === -1) return ""
    parts.push('position = "' + position + '"')
  }

  if (fields.scale !== undefined) {
    var scale = Number(fields.scale)
    if (!isFinite(scale) || scale < 0.5 || scale > 4) return ""
    parts.push("scale = " + scale)
  }

  if (fields.mirror !== undefined) {
    var mirror = String(fields.mirror)
    if (!safeName(mirror)) return ""
    parts.push('mirror = "' + mirror + '"')
  }

  return "hl.monitor({ " + parts.join(", ") + " })"
}

// A reply is capped and every field clamped: it feeds the panel directly, and
// a malformed or hostile reply should not grow the popup without bound.
function parseDisplays(raw, limit) {
  var parsed
  try {
    parsed = JSON.parse(String(raw || "[]"))
  } catch (e) {
    parsed = []
  }
  if (!Array.isArray(parsed)) return []

  var max = Number(limit) > 0 ? Number(limit) : 16
  var out = []
  for (var i = 0; i < parsed.length && out.length < max; i++) {
    var display = parsed[i]
    if (!display || typeof display.name !== "string" || !safeName(display.name)) continue
    out.push({
      name: display.name,
      id: Number.isInteger(display.id) && display.id >= 0 ? display.id : -1,
      mirrorOf: display.mirrorOf === undefined || display.mirrorOf === null ? "none" : String(display.mirrorOf).slice(0, 128),
      disabled: display.disabled === true,
      focused: display.focused === true,
      width: Math.max(0, Number(display.width) || 0),
      height: Math.max(0, Number(display.height) || 0),
      x: Number(display.x) || 0,
      scale: Math.max(0.5, Math.min(4, Number(display.scale) || 1)),
      availableModes: Array.isArray(display.availableModes)
        ? display.availableModes.slice(0, 128).map(String)
        : []
    })
  }
  return out
}

function findInternal(displays) {
  if (!Array.isArray(displays)) return null
  for (var i = 0; i < displays.length; i++)
    if (isInternal(displays[i].name)) return displays[i]
  return null
}

// First real external output; Hyprland's FALLBACK stand-in is not a monitor.
function findExternal(displays) {
  if (!Array.isArray(displays)) return null
  for (var i = 0; i < displays.length; i++) {
    var display = displays[i]
    if (!isInternal(display.name) && display.name !== "FALLBACK") return display
  }
  return null
}

// Report only layouts represented by the four cards, never the last clicked preset.
function currentLayout(displays) {
  var active = displays.filter(function(display) {
    return !display.disabled && display.name !== "FALLBACK"
  })
  if (active.length === 1)
    return isInternal(active[0].name) ? "laptop" : "external"
  if (active.length !== 2) return ""
  var internal = findInternal(active)
  var external = findExternal(active)
  if (!internal || !external) return ""
  var mirrors = function(display, target) {
    return display.mirrorOf === target.name
      || (target.id >= 0 && display.mirrorOf === String(target.id))
  }
  if (mirrors(external, internal) || mirrors(internal, external)) return "mirror"
  if (internal.mirrorOf === "none" && external.mirrorOf === "none") return "extend"
  return ""
}

// Distinct panel sizes only; keep the first advertised refresh rate per size.
function distinctResolutions(availableModes) {
  if (!Array.isArray(availableModes)) return []
  var seen = ({})
  var out = []
  for (var i = 0; i < availableModes.length; i++) {
    var match = /^(\d+)x(\d+)@([\d.]+)Hz?$/.exec(String(availableModes[i]))
    if (!match) continue
    var key = match[1] + "x" + match[2]
    if (seen[key]) continue
    seen[key] = true
    out.push({ label: match[1] + "×" + match[2], mode: match[1] + "x" + match[2] + "@" + match[3] })
  }
  return out
}

function currentResolutionIndex(resolutions, width, height) {
  if (!Array.isArray(resolutions)) return -1
  for (var i = 0; i < resolutions.length; i++) {
    var match = /^(\d+)x(\d+)@/.exec(String(resolutions[i].mode))
    if (match && Number(match[1]) === Number(width) && Number(match[2]) === Number(height)) return i
  }
  return -1
}

if (typeof module !== "undefined") {
  module.exports = {
    currentLayout: currentLayout,
    isInternal: isInternal,
    safeName: safeName,
    monitorEval: monitorEval,
    parseDisplays: parseDisplays,
    findInternal: findInternal,
    findExternal: findExternal,
    distinctResolutions: distinctResolutions,
    currentResolutionIndex: currentResolutionIndex
  }
}
