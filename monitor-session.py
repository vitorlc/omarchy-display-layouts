#!/usr/bin/env python3
"""Keep the original monitor state in memory; restore it when the plugin's pipe closes."""
import json
import math
import re
import subprocess
import sys


def hyprctl(*args):
    result = subprocess.run(['hyprctl', *args], capture_output=True, text=True, timeout=5)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip() or 'hyprctl failed')
    return result.stdout


def monitors():
    data = json.loads(hyprctl('monitors', 'all', '-j'))
    if not isinstance(data, list) or len(data) > 16:
        raise ValueError('Invalid monitor list')
    return [m for m in data if isinstance(m, dict) and m.get('name') != 'FALLBACK']


def number(value, low, high):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or not low <= value <= high:
        raise ValueError('Invalid monitor geometry')
    return format(value, '.10g')


def rule(monitor, **fields):
    name = monitor['name']
    if not isinstance(name, str) or not re.fullmatch(r'[A-Za-z0-9._-]+', name):
        raise ValueError('Invalid output name')
    parts = ['output = ' + json.dumps(name)]
    for key, value in fields.items():
        parts.append(key + ' = ' + (str(value).lower() if isinstance(value, bool) else json.dumps(value)))
    return 'hl.monitor({ ' + ', '.join(parts) + ' })'


def geometry(m):
    width = number(m.get('width'), 1, 65536)
    height = number(m.get('height'), 1, 65536)
    # hyprctl reports refreshRate in millihertz (e.g. 59940); monitor rules use Hz.
    rate_raw = number(m.get('refreshRate'), 1000, 200000)
    rate = format(float(rate_raw) / 1000, '.10g')
    x = number(m.get('x'), -1000000, 1000000)
    y = number(m.get('y'), -1000000, 1000000)
    scale = float(number(m.get('scale'), 0.25, 8))
    transform = int(number(m.get('transform', 0), 0, 7))
    return rule(m, disabled=False, mode=f'{width}x{height}@{rate}',
                position=f'{x}x{y}', scale=scale, transform=transform)


def snapshot():
    state = monitors()
    if not any(not m.get('disabled', False) for m in state):
        raise ValueError('Cannot save a usable monitor layout')
    for m in state:
        rule(m)
        if not m.get('disabled', False):
            geometry(m)
    return state


def restore(state):
    connected = {m['name'] for m in monitors()}
    active = [m for m in state if not m.get('disabled', False) and m['name'] in connected]
    if not active:
        return  # Never disable the only remaining screen after a dock is unplugged.
    # Hyprland reload clears runtime mirroring before the saved geometry is reapplied.
    hyprctl('reload')
    for m in active:
        hyprctl('eval', geometry(m))
    by_id = {str(m.get('id')): m for m in active}
    by_name = {m['name']: m for m in active}
    for m in active:
        mirror = str(m.get('mirrorOf', 'none'))
        target = by_id.get(mirror) or by_name.get(mirror)
        if target and target['name'] != m['name']:
            hyprctl('eval', rule(m, mirror=target['name']))
    # Do not disable outputs unless at least one original active screen is now usable.
    usable = {m['name'] for m in monitors() if not m.get('disabled', False) and m.get('width', 0) > 0}
    if not usable.intersection(by_name):
        return
    for m in state:
        if m.get('disabled', False) and m['name'] in connected:
            hyprctl('eval', rule(m, disabled=True))


def emit(message):
    try:
        print(message, flush=True)
    except BrokenPipeError:
        pass  # Unload closes stdout too; restoration must still complete.


def main():
    original = None
    try:
        for line in sys.stdin:
            try:
                commands = json.loads(line)
                if not isinstance(commands, list) or not 1 <= len(commands) <= 16:
                    raise ValueError('Invalid command batch')
                for command in commands:
                    if not (command == ['hyprctl', 'reload'] or
                            (isinstance(command, list) and len(command) == 3 and command[:2] == ['hyprctl', 'eval']
                             and isinstance(command[2], str) and len(command[2]) < 4096
                             and command[2].startswith('hl.monitor({ ') and command[2].endswith(' })'))):
                        raise ValueError('Unsupported monitor command')
                if original is None:
                    original = snapshot()
                for command in commands:
                    hyprctl(*command[1:])
                emit('done')
            except (ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as error:
                print(str(error), file=sys.stderr, flush=True)
                emit('error')
    finally:
        if original is not None:
            try:
                restore(original)
            except (ValueError, KeyError, RuntimeError, OSError, subprocess.SubprocessError) as error:
                print('Could not restore monitor layout: ' + str(error), file=sys.stderr, flush=True)


if __name__ == '__main__':
    main()
