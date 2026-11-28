import importlib.util
import io
import unittest
from unittest.mock import patch
from pathlib import Path

spec = importlib.util.spec_from_file_location('monitor_session', Path(__file__).with_name('monitor-session.py'))
session = importlib.util.module_from_spec(spec)
spec.loader.exec_module(session)

LAPTOP = dict(name='eDP-1', id=0, width=1920, height=1080, refreshRate=60,
              x=0, y=0, scale=1, transform=0, disabled=False, mirrorOf='none')
EXTERNAL = dict(LAPTOP, name='DP-1', id=1, width=2560, height=1440, x=1920, scale=1.25)


class RestoreTests(unittest.TestCase):
    def test_exact_geometry_and_reversed_mirror(self):
        original = [dict(LAPTOP, mirrorOf='1'), EXTERNAL]
        with patch.object(session, 'monitors', return_value=original), patch.object(session, 'hyprctl') as ctl:
            session.restore(original)
        calls = [call.args for call in ctl.call_args_list]
        self.assertEqual(calls[0], ('reload',))
        self.assertIn('mode = "2560x1440@60"', calls[2][1])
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

    def test_invalid_snapshot_prevents_action(self):
        with patch.object(session, 'snapshot', side_effect=ValueError('invalid')), patch.object(session, 'hyprctl') as ctl, patch('sys.stdin', io.StringIO('[["hyprctl","reload"]]\n')), patch('sys.stdout', io.StringIO()), patch('sys.stderr', io.StringIO()):
            session.main()
        ctl.assert_not_called()

    def test_geometry_rejects_injection_and_non_finite_values(self):
        for monitor in [dict(LAPTOP, name='bad"; x'), dict(LAPTOP, scale=float('nan')), dict(LAPTOP, width='1920; x')]:
            with self.assertRaises(ValueError):
                session.geometry(monitor)


if __name__ == '__main__':
    unittest.main()
