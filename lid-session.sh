#!/usr/bin/env bash
# systemd-inhibit owns the lock; stdin ties its lifetime to the plugin.
printf 'ready\n'
while IFS= read -r _; do :; done
