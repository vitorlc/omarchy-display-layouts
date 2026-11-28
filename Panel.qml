import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Monitor layout quick-switcher: laptop-only, external-only, extend and
// mirror presets, plus resolution and position for the external
// display. hyprctl eval is runtime-only, so these changes last until the next
// config reload or logout, which is what a quick switcher should do.
Panel {
  id: root
  moduleName: "display.layouts"
  ipcTarget: "display.layouts"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  property var displays: []
  property int cursor: -1
  property bool cursorActive: false
  property var pending: []
  property bool lidIgnored: false
  property bool resolutionPicker: false
  property string resolutionOutput: ""

  readonly property string lidUnitName: "omarchy-lid-ignore.service"
  readonly property string lidUnitPath: Quickshell.env("HOME") + "/.config/systemd/user/" + lidUnitName
  readonly property string lidUnitSource: String(Qt.resolvedUrl("lid-ignore.service")).replace("file://", "")

  readonly property string activeLayout: Model.currentLayout(displays)
  readonly property var internalDisplay: Model.findInternal(displays)
  readonly property var externalDisplay: Model.findExternal(displays)
  readonly property var resolutions: externalDisplay
    ? Model.distinctResolutions(externalDisplay.availableModes)
    : []

  readonly property var rows: buildRows()
  readonly property var layoutRows: rows.filter(function(row) { return row.section === "layout" })
  readonly property var displayRows: rows.filter(function(row) { return row.section === "display" })
  readonly property var lidRows: rows.filter(function(row) { return row.section === "lid" })

  readonly property string heroMeta: {
    var names = []
    for (var i = 0; i < displays.length; i++)
      if (!displays[i].disabled) names.push(displays[i].name)
    return names.length > 0 ? names.join(" · ") : strings.t("noActive")
  }

  function buildRows() {
    if (resolutionPicker) {
      var choices = [{ key: "resolution-back", label: strings.t("back"), value: "", enabled: true, index: 0 }]
      if (externalDisplay && externalDisplay.name === resolutionOutput) {
        var current = Model.currentResolutionIndex(resolutions, externalDisplay.width, externalDisplay.height)
        for (var r = 0; r < resolutions.length; r++)
          choices.push({ key: "resolution:" + resolutions[r].mode, label: resolutions[r].label,
            value: r === current ? "✓" : "", enabled: true, index: r + 1 })
      }
      return choices
    }
    var internal = internalDisplay
    var external = externalDisplay
    var out = [
      { key: "laptop", section: "layout", label: strings.t("layout.laptopOnly"), value: "", enabled: !!internal },
      { key: "external", section: "layout", label: strings.t("layout.externalOnly"), value: "", enabled: !!external },
      { key: "extend", section: "layout", label: strings.t("layout.extend"), value: "", enabled: !!external },
      { key: "mirror", section: "layout", label: strings.t("layout.mirror"), value: "", enabled: !!(internal && external) }
    ]
    if (external) {
      out.push({ key: "resolution", section: "display", label: strings.t("resolution"), value: resolutionText(external), enabled: resolutions.length > 1 })
      out.push({ key: "position", section: "display", label: strings.t("position"), value: positionText(external), enabled: !!(internal && !internal.disabled) })
    }
    out.push({ key: "lid", section: "lid", label: strings.t("lid.close"), value: lidIgnored ? strings.t("lid.ignore") : strings.t("lid.suspend"), enabled: true })
    for (var i = 0; i < out.length; i++) out[i].index = i
    return out
  }

  function resolutionText(display) {
    if (!display.width || !display.height) return strings.t("unknown")
    return display.width + "×" + display.height
  }

  function positionText(display) {
    var internal = internalDisplay
    if (!internal) return ""
    return Number(display.x) < Number(internal.x) ? strings.t("position.left") : strings.t("position.right")
  }

  function refresh() {
    if (!stateProc.running) stateProc.running = true
    refreshLid()
  }

  function refreshLid() {
    if (!lidStateProc.running) lidStateProc.running = true
  }

  // The inhibitor unit lives outside the plugin so it survives shell and
  // plugin reloads: the plugin only installs, enables or removes it.
  function toggleLid() {
    var script = lidIgnored
      ? 'systemctl --user disable --now "$3"; rm -f "$2"; systemctl --user daemon-reload'
      : 'install -Dm644 "$1" "$2" && systemctl --user daemon-reload && systemctl --user enable --now "$3"'
    runCommands([["bash", "-c", script, "lid", lidUnitSource, lidUnitPath, lidUnitName]])
  }

  function runCommands(commands) {
    if (!commands || commands.length === 0) return
    pending = pending.concat(commands)
    runNext()
  }

  function enqueue(expressions) {
    var commands = []
    for (var i = 0; i < expressions.length; i++)
      if (expressions[i]) commands.push(["hyprctl", "eval", expressions[i]])
    runCommands(commands)
  }

  // One hyprctl at a time: a preset may need to enable one display before it
  // disables the other, and Hyprland must see that order.
  function runNext() {
    if (actionProc.running || pending.length === 0) return
    var command = pending[0]
    pending = pending.slice(1)
    actionProc.command = command
    actionProc.running = true
  }

  function laptopOnly() {
    var internal = internalDisplay
    var external = externalDisplay
    if (!internal) return
    var expressions = []
    if (internal.disabled)
      expressions.push(Model.monitorEval(internal.name, { disabled: false }))
    if (external && !external.disabled)
      expressions.push(Model.monitorEval(external.name, { disabled: true }))
    enqueue(expressions)
  }

  function externalOnly() {
    var internal = internalDisplay
    var external = externalDisplay
    if (!external) return
    var expressions = []
    if (external.disabled)
      expressions.push(Model.monitorEval(external.name, { disabled: false }))
    if (internal && !internal.disabled)
      expressions.push(Model.monitorEval(internal.name, { disabled: true }))
    enqueue(expressions)
  }

  function extendBoth() {
    // A reload restores the config's extended layout and clears a runtime
    // mirror, which no single hl.monitor rule can undo.
    runCommands([["hyprctl", "reload"]])
  }

  function mirrorExternal() {
    var internal = internalDisplay
    var external = externalDisplay
    if (!internal || !external) return
    enqueue([
      Model.monitorEval(external.name, { disabled: false }),
      Model.monitorEval(external.name, { mode: "preferred", position: "auto", scale: 1, mirror: internal.name })
    ])
  }

  function openResolutions() {
    if (!externalDisplay || resolutions.length === 0) return
    resolutionOutput = externalDisplay.name
    resolutionPicker = true
    cursor = Model.currentResolutionIndex(resolutions, externalDisplay.width, externalDisplay.height) + 1
    cursorActive = true
  }

  function closeResolutions() {
    resolutionPicker = false
    resolutionOutput = ""
    cursor = -1
    cursorActive = false
  }

  function selectResolution(mode) {
    if (!resolutionPicker || !externalDisplay || externalDisplay.name !== resolutionOutput) return
    for (var i = 0; i < resolutions.length; i++) {
      if (resolutions[i].mode !== mode) continue
      enqueue([Model.monitorEval(resolutionOutput, { mode: mode })])
      closeResolutions()
      return
    }
  }

  function cyclePosition() {
    var display = externalDisplay
    var internal = internalDisplay
    if (!display || !internal) return
    var left = Number(display.x) < Number(internal.x)
    enqueue([Model.monitorEval(display.name, { position: left ? "auto-right" : "auto-left" })])
  }

  function activate(key) {
    if (key === "laptop") laptopOnly()
    else if (key === "external") externalOnly()
    else if (key === "extend") extendBoth()
    else if (key === "mirror") mirrorExternal()
    else if (key === "resolution") openResolutions()
    else if (key === "resolution-back") closeResolutions()
    else if (key.indexOf("resolution:") === 0) selectResolution(key.slice(11))
    else if (key === "position") cyclePosition()
    else if (key === "lid") toggleLid()
  }

  function moveCursor(delta) {
    if (delta === 0 || rows.length === 0) return
    var index = cursorActive ? cursor : (delta > 0 ? -1 : rows.length)
    var next = index + delta
    while (next >= 0 && next < rows.length) {
      if (rows[next].enabled) {
        cursorActive = true
        cursor = next
        return
      }
      next += delta
    }
  }

  function activateCursor() {
    if (!cursorActive || cursor < 0 || cursor >= rows.length) return
    var row = rows[cursor]
    if (row.enabled) activate(row.key)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: if (bar) refresh()

  onOpenedChanged: if (opened) {
    closeResolutions()
    refresh()
    cursorActive = false
    cursor = -1
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰍺"
    tooltipText: strings.t("title")
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      implicitHeight: root.resolutionPicker ? Math.min(resolutionList.contentHeight, Style.space(460)) : contentColumn.implicitHeight
      anchors.fill: parent

      onMoveRequested: function(dx, dy) {
        if (dy !== 0) root.moveCursor(dy)
        else if (!root.resolutionPicker && dx !== 0) root.moveCursor(dx)
      }
      onActivateRequested: root.activateCursor()
      onCloseRequested: {
        if (root.resolutionPicker) root.closeResolutions()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) { if (text === "r" || text === "R") root.refresh() }

      ListView {
        id: resolutionList
        anchors.fill: parent
        visible: root.resolutionPicker
        clip: true
        spacing: Style.space(4)
        model: root.resolutionPicker ? root.rows : []
        currentIndex: root.cursor
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: ActionRow {
          required property var modelData
          width: resolutionList.width
          action: modelData
        }
      }

      Column {
        id: contentColumn
        visible: !root.resolutionPicker
        width: parent.width
        spacing: Style.space(12)

        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: "󰍺"
            color: root.bar ? root.bar.foreground : Commons.Color.foreground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: strings.t("title")
              color: root.bar ? root.bar.foreground : Commons.Color.foreground
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              textFormat: Text.PlainText
              text: root.heroMeta
              color: root.bar ? root.bar.foreground : Commons.Color.foreground
              opacity: 0.65
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
              width: parent.width
            }
          }
        }

        PanelSectionHeader {
          text: strings.t("layout")
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        }

        GridLayout {
          width: parent.width
          columns: 2
          columnSpacing: Style.space(8)
          rowSpacing: Style.space(8)

          Repeater {
            model: root.layoutRows
            LayoutCard {
              required property var modelData
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              action: modelData
            }
          }
        }

        Text {
          visible: !root.externalDisplay
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("connectExternal")
          color: Commons.Color.foreground
          opacity: 0.65
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        PanelSeparator {
          visible: root.displayRows.length > 0
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(10)
          visible: root.displayRows.length > 0

          PanelSectionHeader {
            text: strings.t("external")
            foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          }

          Repeater {
            model: root.displayRows

            ActionRow {
              required property var modelData
              width: contentColumn.width
              action: modelData
            }
          }
        }

        PanelSeparator {
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: strings.t("lid")
            foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          }

          Repeater {
            model: root.lidRows

            ActionRow {
              required property var modelData
              width: contentColumn.width
              action: modelData
            }
          }
        }
      }
    }
  }

  component LayoutCard: CursorSurface {
    id: card
    required property var action
    readonly property bool selectable: action.enabled !== false
    readonly property color ink: root.bar ? root.bar.foreground : Commons.Color.foreground
    implicitHeight: Math.max(Style.space(94), cardLabel.implicitHeight + Style.space(68))
    hasCursor: root.cursorActive && root.cursor === action.index
    current: root.activeLayout === action.key
    foreground: ink
    bordered: true
    opacity: selectable ? 1 : 0.35

    Text {
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.margins: Style.space(7)
      visible: card.current
      textFormat: Text.PlainText
      text: "✓"
      color: Commons.Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      y: Style.space(16)
      spacing: Style.space(7)

      Repeater {
        model: 2
        Item {
          required property int index
          readonly property bool lit: card.action.key === "extend" || card.action.key === "mirror"
            || (index === 0 ? card.action.key === "laptop" : card.action.key === "external")
          width: Style.space(index === 0 ? 36 : 44)
          height: Style.space(31)
          opacity: lit ? 1 : 0.22
          Rectangle {
            width: parent.width
            height: Style.space(25)
            radius: Style.space(3)
            color: lit ? Util.alpha(Commons.Color.accent, 0.14) : "transparent"
            border.color: lit ? Commons.Color.accent : card.ink
            border.width: 1
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: card.action.key === "mirror" ? "=" : String(index + 1)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              color: card.ink
              visible: lit
            }
          }
          Rectangle {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: index === 0 ? parent.width : Style.space(18)
            height: Style.space(2)
            radius: 1
            color: lit ? Commons.Color.accent : card.ink
          }
        }
      }
    }

    Text {
      id: cardLabel
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.margins: Style.space(10)
      textFormat: Text.PlainText
      text: card.action.label
      color: card.ink
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.caption
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: card.selectable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onContainsMouseChanged: if (containsMouse && card.selectable) {
        root.cursorActive = true
        root.cursor = card.action.index
      }
      onClicked: if (card.selectable) root.activate(card.action.key)
    }
  }

  component ActionRow: CursorSurface {
    id: row
    required property var action

    readonly property bool selectable: action.enabled !== false
    readonly property color foregroundColor: root.bar ? root.bar.foreground : Commons.Color.foreground
    readonly property bool cycles: action.value !== ""

    hasCursor: root.cursorActive && root.cursor === action.index
    foreground: row.foregroundColor
    implicitHeight: rowLayout.implicitHeight + Style.spacing.xl
    opacity: selectable ? 1 : 0.45

    RowLayout {
      id: rowLayout
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(8)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: row.action.label
        color: row.foregroundColor
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        visible: text !== ""
        text: row.action.value
        color: row.foregroundColor
        opacity: 0.65
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        visible: row.selectable && row.cycles
        text: "›"
        color: row.foregroundColor
        opacity: 0.65
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.subtitle
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: row.selectable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onContainsMouseChanged: if (containsMouse && row.selectable) {
        root.cursorActive = true
        root.cursor = row.action.index
      }
      onClicked: if (row.selectable) root.activate(row.action.key)
    }
  }

  Process {
    id: stateProc
    command: ["hyprctl", "monitors", "all", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.displays = Model.parseDisplays(text)
    }
  }

  Process {
    id: lidStateProc
    command: ["systemctl", "--user", "is-active", "--quiet", root.lidUnitName]
    onExited: function(exitCode) { root.lidIgnored = exitCode === 0 }
  }

  Process {
    id: actionProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (running) return
      if (root.pending.length > 0) root.runNext()
      else refreshTimer.restart()
    }
  }

  Timer {
    id: refreshTimer
    interval: 400
    onTriggered: root.refresh()
  }

  // Catch a monitor plugged in while the panel is open.
  Timer {
    interval: 5000
    running: root.opened
    repeat: true
    onTriggered: root.refresh()
  }
}
