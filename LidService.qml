import QtQuick
import Quickshell.Io

// One inhibitor shared by all bar instances; no persistent systemd unit.
Item {
  id: root
  property bool active: false
  property string error: ""
  property string monitorError: ""
  property bool monitorReady: false
  property var pendingCommands: []
  signal monitorsChanged()

  function runCommands(commands) {
    pendingCommands = pendingCommands.concat([commands])
    if (!monitorSession.running) monitorSession.running = true
    else if (monitorReady) flushCommands()
  }

  function flushCommands() {
    for (var i = 0; i < pendingCommands.length; i++)
      monitorSession.write(JSON.stringify(pendingCommands[i]) + "\n")
    pendingCommands = []
  }
  readonly property bool busy: inhibitor.running && !active

  function toggle() {
    if (inhibitor.running) {
      inhibitor.stdinEnabled = false
      return
    }
    error = ""
    inhibitor.stdinEnabled = true
    inhibitor.running = true
  }

  Process {
    id: inhibitor
    command: ["systemd-inhibit", "--no-ask-password", "--what=handle-lid-switch",
      "--who=Display Layouts", "--why=Keep running while Display Layouts is enabled",
      "--mode=block", "bash", decodeURIComponent(String(Qt.resolvedUrl("lid-session.sh"))).replace("file://", "")]
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(data) { if (data === "ready") root.active = true }
    }
    stderr: StdioCollector {
      onStreamFinished: if (text.trim()) root.error = text.trim().slice(0, 400)
    }
    onExited: function(exitCode) {
      root.active = false
      if (exitCode !== 0 && !root.error) root.error = "Unable to acquire the lid inhibitor."
    }
  }

  Process {
    id: monitorSession
    // The short-lived launcher may be killed on unload. The Python child
    // retains stdin and restores the snapshot on EOF, even after file removal.
    command: ["bash", "-c", 'python3 "$1" <&0 & wait', "display-layouts",
      decodeURIComponent(String(Qt.resolvedUrl("monitor-session.py"))).replace("file://", "")]
    stdinEnabled: true
    onStarted: {
      root.monitorReady = true
      root.flushCommands()
    }
    stdout: SplitParser {
      onRead: function(data) {
        try {
          const result = JSON.parse(data)
          root.monitorError = result.ok ? "" : (result.error || "Unable to change the monitor layout.")
        } catch (e) {
          root.monitorError = "Unexpected response from the monitor session."
        }
        root.monitorsChanged()
      }
    }
    stderr: StdioCollector {
      onStreamFinished: if (text.trim()) console.warn(text.trim())
    }
    onExited: function(exitCode) {
      root.monitorReady = false
      if (exitCode !== 0 || root.pendingCommands.length) {
        root.pendingCommands = []
        root.monitorError = "The monitor session ended unexpectedly."
        root.monitorsChanged()
      }
    }
  }

  // EOF also reaches the helper if the shell crashes: the inhibitor's child
  // exits and releases the lock even if its parent is terminated first.
  Component.onDestruction: {
    monitorSession.stdinEnabled = false
    inhibitor.stdinEnabled = false
  }
}
