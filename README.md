# Display Layouts for Omarchy

A compact display switcher that complements Omarchy’s built-in display settings and follows your theme. Scaling stays in the system display controls. Choose a layout from illustrated cards, adjust your external display, and control what happens when you close your laptop.

![Displays panel](preview.png)

*Preview rendered with example monitor data and the local Omarchy theme.*

## Features

- Laptop-only, external-only, extended, and mirrored layout shortcuts.
- The current layout is highlighted with a checkmark, based on live monitor state. It refreshes when opened, after an action, and every five seconds while open. Unsupported configurations have no selected card.
- External monitor resolution picker and left/right positioning.
- Keep running or suspend when the laptop lid closes.
- English and Brazilian Portuguese, switching with the shell language.
- Native theme colors, focus surfaces, and keyboard navigation.

## Requirements

Omarchy with its Quickshell shell, the Lua-based Hyprland `hyprctl eval` API, and systemd. This plugin is designed for a laptop and **one external monitor**; only the first external output is controlled. It does not support older Hyprland releases that lack the Lua monitor API.

## Install

```bash
omarchy plugin add https://github.com/vitorlc/omarchy-display-layouts --enable
```

## Install from a local checkout

```bash
mkdir -p ~/.config/omarchy/plugins/display.layouts
cp Panel.qml Model.js manifest.json lid-ignore.service ~/.config/omarchy/plugins/display.layouts/
cp -R i18n ~/.config/omarchy/plugins/display.layouts/
omarchy plugin enable display.layouts
```


## Use

Click the monitor icon in the bar. Use arrow keys to move through available actions and Enter to activate; Escape closes the resolution picker or panel. Press R to refresh. Tab switches panels. Right-click the bar icon to refresh the monitor state.

Resolution opens a list before applying a choice. Position cycles immediately. Display changes are runtime-only and last until Hyprland reloads its configuration or you log out. **Extend both reloads the Hyprland configuration**, restoring the layout defined there; that configuration must enable both displays in an extended arrangement.

“Keep running” installs and enables `~/.config/systemd/user/omarchy-lid-ignore.service`. It uses systemd's lid-switch inhibitor and persists across shell reloads. Selecting “Suspend” removes that inhibitor and restores the system's normal lid policy; whether the machine suspends depends on that policy.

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
