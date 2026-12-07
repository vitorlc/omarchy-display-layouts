import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path

spec = importlib.util.spec_from_file_location('monitor_session', Path(__file__).with_name('monitor-session.py'))
session = importlib.util.module_from_spec(spec)
spec.loader.exec_module(session)

LAPTOP = dict(name='eDP-1', id=0, width=1920, height=1080, refreshRate=60,
              x=0, y=0, scale=1, transform=0, disabled=False, mirrorOf='none')
EXTERNAL = dict(LAPTOP, name='DP-1', id=1, width=2560, height=1440, x=1920, scale=1.25, refreshRate=144)


class RestoreTests(unittest.TestCase):
    def test_exact_geometry_and_reversed_mirror(self):
        original = [dict(LAPTOP, mirrorOf='1'), EXTERNAL]
        with patch.object(session, 'monitors', return_value=original), patch.object(session, 'hyprctl') as ctl:
            session.restore(original)
        calls = [call.args for call in ctl.call_args_list]
        self.assertEqual(calls[0], ('reload',))
        self.assertIn('mode = "2560x1440@144"', calls[2][1])
        self.assertIn('scale = 1.25', calls[2][1])
        self.assertIn('position = "1920x0"', calls[2][1])
        self.assertIn('mirror = "DP-1"', calls[3][1])

    def test_enable_original_before_disabling_other(self):
        original = [LAPTOP, dict(EXTERNAL, disabled=True)]
        with patch.object(session, 'monitors', return_value=original), patch.object(session, 'hyprctl') as ctl:
            session.restore(original)
        self.assertIn('disabled = false', ctl.call_args_list[1].args[1])
        self.assertIn('disabled = true', ctl.call_args_list[-1].args[1])

    def test_unplugged_original_screen_keeps_remaining_screen(self):
        with patch.object(session, 'monitors', return_value=[LAPTOP]), patch.object(session, 'hyprctl') as ctl:
            session.restore([dict(LAPTOP, disabled=True), EXTERNAL])
        ctl.assert_not_called()

    def test_failed_restore_never_disables_other_screen(self):
        def fail(*args):
            if args[0] == 'eval':
                raise RuntimeError('Mode rejected')
        with patch.object(session, 'monitors', return_value=[LAPTOP, EXTERNAL]), patch.object(session, 'hyprctl', side_effect=fail) as ctl:
            with self.assertRaises(RuntimeError):
                session.restore([LAPTOP, dict(EXTERNAL, disabled=True)])
        self.assertFalse(any('disabled = true' in str(c) for c in ctl.call_args_list))

    def test_snapshot_once_and_restore_on_eof(self):
        commands = '[ ["hyprctl", "reload"] ]\n' * 2
        with patch.object(session, 'snapshot', return_value=[LAPTOP]) as snap, patch.object(session, 'restore') as restore, patch.object(session, 'hyprctl'), patch('sys.stdin', io.StringIO(commands)), patch('sys.stdout', io.StringIO()):
            session.main()
        snap.assert_called_once()
        restore.assert_called_once_with([LAPTOP])

    def test_fractional_refresh_rate_is_kept_in_hz(self):
        self.assertIn('mode = "1920x1080@59.94"', session.geometry(dict(LAPTOP, refreshRate=59.94)))

    def test_invalid_snapshot_prevents_action_and_surfaces_details(self):
        output = io.StringIO()
        with patch.object(session, 'snapshot', side_effect=ValueError('invalid layout')), patch.object(session, 'hyprctl') as ctl, patch('sys.stdin', io.StringIO('[["hyprctl","reload"]]\n')), patch('sys.stdout', output), patch('sys.stderr', io.StringIO()):
            session.main()
        ctl.assert_not_called()
        self.assertEqual(json.loads(output.getvalue()), dict(ok=False, error='invalid layout'))

    def test_external_only_restores_both_outputs_after_stdin_closes(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / 'hyprctl'
            log = Path(tmp) / 'commands'
            fake.write_text(f"#!{sys.executable}\n" + """
import json, os, sys
args = sys.argv[1:]
with open(os.environ['MONITOR_TEST_LOG'], 'a') as log:
    print(json.dumps(args), file=log)
if args[0] == 'monitors':
    print(os.environ['MONITOR_TEST_STATE'])
""")
            fake.chmod(0o755)
            change = ['hyprctl', 'eval', 'hl.monitor({ output = "eDP-1", disabled = true })']
            result = subprocess.run(
                [sys.executable, session.__file__],
                input=json.dumps([change]) + '\n',
                capture_output=True, text=True, check=True, timeout=5,
                env={**os.environ, 'PATH': tmp + os.pathsep + os.environ['PATH'],
                     'MONITOR_TEST_LOG': str(log),
                     'MONITOR_TEST_STATE': json.dumps([dict(LAPTOP, refreshRate=59.94), EXTERNAL])},
            )
            self.assertEqual(json.loads(result.stdout), dict(ok=True, error=None))
            commands = [json.loads(line) for line in log.read_text().splitlines()]
            self.assertEqual(commands[0], ['monitors', 'all', '-j'])
            self.assertEqual(commands[1], change[1:])
            self.assertIn(['reload'], commands[2:])
            self.assertTrue(any('1920x1080@59.94' in args[-1] for args in commands[2:]))
            self.assertTrue(any('2560x1440@144' in args[-1] for args in commands[2:]))

    def test_geometry_rejects_injection_and_non_finite_values(self):
        for monitor in [dict(LAPTOP, name='bad"; x'), dict(LAPTOP, scale=float('nan')), dict(LAPTOP, width='1920; x')]:
            with self.assertRaises(ValueError):
                session.geometry(monitor)


if __name__ == '__main__':
    unittest.main()
