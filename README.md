# Display Layouts for Omarchy

**Close your laptop. Keep working on your external monitor.**

Display Layouts adds quick layout switching, external monitor controls, and a **Keep running** lid option to your Omarchy bar. Use your laptop at a desk with an external display, keyboard, and mouse, then switch back to the laptop screen when you need it.

It complements Omarchy’s built-in display settings, with native theme colors and a dedicated two-monitor icon. Scaling stays in the system display controls.

![Display Layouts panel with layout cards, external display controls, and the laptop lid option](preview.png)

*Preview rendered with example monitor data and the local Omarchy theme.*

## Work with the laptop closed

1. Connect your external monitor, keyboard, and mouse.
2. Open **Display Layouts** from the two-monitor icon in the bar.
3. Choose **External only** to use the external monitor and turn off the laptop display.
4. Under **Laptop lid**, set **Lid close** to **Keep running**.
5. Close the lid and continue working on your external monitor.

You can still open the panel from the external screen to change its resolution or choose a different layout. Reopen the laptop and choose **Laptop only** to return to its built-in screen.

**The lid preference is separate from the display layout.** Switching layouts does not turn off **Keep running**. Choose **Suspend** under **Laptop lid** when you want to restore the system’s normal lid-close behavior. Whether that policy suspends the laptop depends on your system settings.

## Control your external display

- **Resolution:** open the available resolutions and select the one to apply.
- **Position:** place the external display to the left or right of the active laptop screen.
- **Layout:** choose laptop-only, external-only, extended, or mirrored output from illustrated cards.
- **Current layout:** a highlighted card and checkmark show the layout reported by the system, rather than the last button clicked.

**Current scope: one laptop and one external monitor.** If several external monitors are connected, the plugin controls only the first external output. It is not a full multi-monitor arrangement editor.

The panel refreshes when opened, after an action, and every five seconds while open. Configurations that do not match one of the four presets have no selected card. English and Brazilian Portuguese follow the shell language.

## Requirements

Omarchy with its Quickshell shell, the Lua-based Hyprland `hyprctl eval` API, and systemd. This plugin is designed for a laptop and **one external monitor**; only the first external output is controlled. It does not support older Hyprland releases that lack the Lua monitor API.

## Install

```bash
omarchy plugin add https://github.com/vitorlc/omarchy-display-layouts --enable
```

### Install from a local checkout

```bash
mkdir -p ~/.config/omarchy/plugins/display.layouts
cp Panel.qml Model.js manifest.json lid-ignore.service ~/.config/omarchy/plugins/display.layouts/
cp -R i18n ~/.config/omarchy/plugins/display.layouts/
omarchy plugin enable display.layouts
```

## Keyboard controls

Use arrow keys to move through available actions and Enter to activate; Escape closes the resolution picker or panel. Press R to refresh. Tab switches panels. Right-click the bar icon to refresh the monitor state.

## How changes are applied

Resolution opens a list before applying a choice. Position cycles immediately. Display changes are runtime-only and last until Hyprland reloads its configuration or you log out. **Extend both reloads the Hyprland configuration**, restoring the layout defined there; that configuration must enable both displays in an extended arrangement.

“Keep running” installs and enables `~/.config/systemd/user/omarchy-lid-ignore.service`. It uses systemd's lid-switch inhibitor and persists across shell reloads. This prevents lid-close handling; it does not disable idle suspension or other power-management policies. Selecting “Suspend” removes that inhibitor and restores the system's normal lid policy; whether the machine suspends depends on that policy.

## Remove

First choose “Suspend” under Laptop lid to remove the inhibitor, then:

```bash
omarchy plugin remove display.layouts
```

If the plugin was already removed while “Keep running” was active:

```bash
systemctl --user disable --now omarchy-lid-ignore.service
rm -f ~/.config/systemd/user/omarchy-lid-ignore.service
systemctl --user daemon-reload
```

## Validate

```bash
node Model.test.js
node Panel.test.cjs
omarchy plugin validate .
```

No network requests, telemetry, or additional packages. The plugin reads monitor state through `hyprctl` and invokes `hyprctl` or the user systemd manager only for its controls.

## License

MIT. See [LICENSE](LICENSE).
