# Display Layouts for Omarchy

**Close your laptop. Keep working on your external monitor.**

Display Layouts adds quick layout switching, external monitor controls, and a **Keep running** lid option to your Omarchy bar. Use your laptop at a desk with an external display, keyboard, and mouse, then switch back to the laptop screen when you need it.

It complements Omarchy’s built-in display settings, with native theme colors and a dedicated two-monitor icon. Scaling stays in the system display controls.

![Display Layouts for Omarchy: laptop-only, external-only, extended, and mirrored layouts](preview.png)

<details>
<summary>View the plugin panel</summary>

![Display Layouts panel with layout cards, external display controls, and the laptop lid option](panel-screenshot.png)

*Panel rendered with example monitor data and the local Omarchy theme.*

</details>

## Work with the laptop closed

1. Connect your external monitor, keyboard, and mouse.
2. Open **Display Layouts** from the two-monitor icon in the bar.
3. Choose **External only** to use the external monitor and turn off the laptop display.
4. Under **Laptop lid**, set **Lid close** to **Keep running**.
5. Close the lid and continue working on your external monitor.

You can still open the panel from the external screen to change its resolution or choose a different layout. Reopen the laptop and choose **Laptop only** to return to its built-in screen.

**The lid preference is separate from the display layout.** Switching layouts does not turn off **Keep running**. Choose **System default** under **Laptop lid** when you want to restore the system’s normal lid-close behavior. Whether that policy suspends the laptop depends on your system settings. **Keep running is temporary:** disabling, removing, or reloading the plugin—or restarting the shell—releases the inhibitor. Enable it again when needed.

## Control your external display

- **Resolution:** open the available resolutions and select the one to apply.
- **Position:** place the external display to the left or right of the active laptop screen.
- **Layout:** choose laptop-only, external-only, extended, or mirrored output from illustrated cards.
- **Current layout:** a highlighted card and checkmark show the layout reported by the system, rather than the last button clicked.

**Current scope: one laptop and one external monitor.** If several external monitors are connected, the plugin controls only the first external output. It is not a full multi-monitor arrangement editor.

The panel refreshes when opened, after an action, and every five seconds while open. Configurations that do not match one of the four presets have no selected card. English and Brazilian Portuguese follow the shell language.

## Requirements

Omarchy with its Quickshell shell, the Lua-based Hyprland `hyprctl eval` API, systemd, and Python 3 (standard library only). This plugin is designed for a laptop and **one external monitor**; only the first external output is controlled. It does not support older Hyprland releases that lack the Lua monitor API.

## Install

```bash
omarchy plugin add https://github.com/vitorlc/omarchy-display-layouts --enable
```

### Install from a local checkout

```bash
mkdir -p ~/.config/omarchy/plugins/display.layouts
cp Panel.qml Model.js LidService.qml lid-session.sh monitor-session.py manifest.json ~/.config/omarchy/plugins/display.layouts/
cp -R i18n ~/.config/omarchy/plugins/display.layouts/
omarchy plugin enable display.layouts
```

## Keyboard controls

Use arrow keys to move through available actions and Enter to activate; Escape closes the resolution picker or panel. Press R to refresh. Tab switches panels. Right-click the bar icon to refresh the monitor state.

## How changes are applied

Resolution opens a list before applying a choice. Position cycles immediately. **Extend both reloads the Hyprland configuration**, restoring the layout defined there; that configuration must enable both displays in an extended arrangement.

Before the first monitor change, a shared session helper saves the current monitor state **in memory**. Disabling, removing, or reloading the plugin closes the helper's input pipe and restores that saved layout: enabled outputs, resolution, refresh rate, scale, position, rotation, and mirroring. The snapshot is taken before the first change in that plugin session, not before every click. Later changes made through other display tools may therefore be replaced when this original state is restored.

Restoration reloads Hyprland to clear runtime mirroring, then reapplies the saved monitor geometry. That reload also reapplies your saved Hyprland configuration. Disconnected monitors are skipped. If no originally active monitor is still connected, the helper leaves the remaining display alone. Restoration is best-effort if the compositor is unavailable or rejects a mode; it cannot recreate disconnected hardware.

**No user configuration files are overwritten, renamed, or deleted during normal use.** The lid control holds a temporary systemd inhibitor instead of installing a service. It does not disable idle suspension or other power-management policies. If the system already has another lid inhibitor, removing this plugin leaves that inhibitor untouched.

## Remove

```bash
omarchy plugin remove display.layouts
```

Omarchy unloads the plugin, releasing its lid inhibitor and triggering restoration of the saved monitor state. There is no persistent service or settings file to clean up in version 1.2.0 and later. A shell reload also ends this temporary session.

### Upgrading from 1.1.0

Older versions installed `omarchy-lid-ignore.service`. Run this once **from a terminal in your desktop session**, from this repository, before installing the new version:

```bash
bash migrations/disable-legacy-lid.sh
```

The migration accepts only the exact legacy unit shipped by this plugin. It refuses symlinks and modified units, stops and disables the old service, then **moves its file into a uniquely named backup directory** under `${XDG_STATE_HOME:-~/.local/state}/display-layouts/backups/`. It prints the backup path. No existing backup is overwritten. If an older version had already overwritten a custom unit, this migration cannot recover that lost original file.

Then install the local checkout using the commands above and reload it:

```bash
omarchy-shell shell rescanPlugins
```

To reverse the legacy migration deliberately, copy the backed-up unit to its former path **only if that path is still unused**, run `systemctl --user daemon-reload`, and enable `omarchy-lid-ignore.service` again. Doing so restores the old persistent override, not the pre-plugin system policy.

## Validate

```bash
node Model.test.js
node Panel.test.cjs
python3 monitor-session.test.py
node LidService.test.cjs
omarchy plugin validate .
```

No network requests or telemetry. The lifecycle test runs the actual QML service with a simulated compositor and inhibitor; physical monitor switching and the desktop’s real lid policy still require a live-session check.

## License

MIT. See [LICENSE](LICENSE).
