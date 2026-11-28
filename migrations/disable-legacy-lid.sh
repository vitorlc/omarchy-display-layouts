#!/usr/bin/env bash
# One-time migration from Display Layouts 1.1.0. Preserve the old unit as a backup.
set -euo pipefail
unit=omarchy-lid-ignore.service
unit_path="$HOME/.config/systemd/user/$unit"
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ ! -e "$unit_path" && ! -L "$unit_path" ]]; then
  echo 'No legacy Display Layouts unit found.'
  exit 0
fi
if [[ -L "$unit_path" ]] || ! cmp -s "$unit_path" "$script_dir/legacy-lid-ignore.service"; then
  echo 'Refusing to change an unrecognized or modified unit. Review it manually.' >&2
  exit 1
fi
# Verify session access before changing files or service state.
systemctl --user show-environment >/dev/null
backup_root="${XDG_STATE_HOME:-$HOME/.local/state}/display-layouts/backups"
mkdir -p -- "$backup_root"
backup_dir=$(mktemp -d "$backup_root/legacy-lid.XXXXXXXX")
systemctl --user disable --now "$unit"
mv -- "$unit_path" "$backup_dir/$unit"
systemctl --user daemon-reload
printf 'Legacy lid override disabled. Original unit preserved at: %s\n' "$backup_dir/$unit"
