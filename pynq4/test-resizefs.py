#!/usr/bin/env python3
"""Exercise first-boot failures without writing any block device."""
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('resizefs', Path(__file__).with_name('resizefs.py'))
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)


class ExpansionTests(unittest.TestCase):
    def setUp(self):
        self.start = 212992
        self.size = 1000000
        self.capacity = 3000000
        self.kernel = self.size
        self.blocks = self.size // 8
        self.fail = None
        self.calls = []

    def command(self, *args, allowed=(0,)):
        self.calls.append(args[0])
        name = args[0]
        if self.fail == name:
            raise RuntimeError('injected failure')
        if name == 'blockdev':
            if args[1] == '--getss':
                return '512'
            return str(self.capacity if args[2] == r.DISK else self.kernel)
        if name == 'sfdisk':
            return json.dumps({'partitiontable': {'label': 'dos', 'unit': 'sectors', 'sectorsize': 512,
                'partitions': [{'node': r.DISK + 'p1', 'type': 'c', 'start': 8192, 'size': 204800},
                               {'node': r.ROOT, 'type': '83', 'start': self.start, 'size': self.size}]}})
        if name == 'growpart':
            self.assertEqual(allowed, (0, 1))
            if self.fail != 'no-growth':
                self.size = self.capacity - self.start
        elif name == 'partx':
            self.kernel = self.size
        elif name == 'dumpe2fs':
            return f'Block count: {self.blocks}\nBlock size: 4096'
        elif name == 'resize2fs' and self.fail != 'no-resize':
            self.blocks = self.kernel // 8
        return ''

    def expand(self):
        with patch.object(r, 'run', side_effect=self.command), patch.object(r.Path, 'read_text', return_value=str(self.start)):
            r.expand_root()

    def test_fresh_growth_and_full_retry(self):
        self.expand()
        self.assertIn('growpart', self.calls)
        self.assertIn('partx', self.calls)
        self.assertIn('resize2fs', self.calls)
        self.calls.clear()
        self.expand()
        self.assertFalse(set(self.calls) & {'growpart', 'partx', 'resize2fs'})

    def test_interrupted_after_partition_growth(self):
        self.size = self.capacity - self.start
        self.expand()
        self.assertNotIn('growpart', self.calls)
        self.assertIn('partx', self.calls)
        self.assertIn('resize2fs', self.calls)

    def test_failures_and_false_success(self):
        for failure in ('growpart', 'no-growth', 'partx', 'resize2fs', 'no-resize'):
            with self.subTest(failure=failure):
                self.setUp()
                self.fail = failure
                with self.assertRaises(RuntimeError):
                    self.expand()

    def test_invalid_partition_layout(self):
        self.start = 100
        with self.assertRaises(RuntimeError):
            self.expand()
        self.assertNotIn('growpart', self.calls)


class InitializationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)
        self.env = self.directory / 'environment'
        self.env.write_text('PATH="/usr/bin"\nRESIZED=1\n')
        self.fstab = self.directory / 'fstab'
        self.fstab.write_text('LABEL=PYNQ /boot vfat defaults 0 2\n')
        self.swap = self.directory / 'swap'

    def test_failed_stage_clears_stale_completion(self):
        for failure in ('expand_root', 'configure_swap'):
            with self.subTest(failure=failure), patch.object(r.os, 'geteuid', return_value=0), patch.object(r, 'check_root'), patch.object(r, 'expand_root') as expand, patch.object(r, 'configure_swap') as swap:
                self.env.write_text('PATH="/usr/bin"\nRESIZED=1\n')
                (expand if failure == 'expand_root' else swap).side_effect = RuntimeError('injected failure')
                with self.assertRaises(RuntimeError):
                    r.initialize(self.env, self.swap, self.fstab)
                self.assertNotIn('RESIZED', self.env.read_text())
                if failure == 'expand_root':
                    swap.assert_not_called()

    def test_success_and_wrong_root(self):
        with patch.object(r.os, 'geteuid', return_value=0), patch.object(r, 'check_root', side_effect=RuntimeError('wrong root')), patch.object(r, 'expand_root') as expand:
            with self.assertRaises(RuntimeError):
                r.initialize(self.env, self.swap, self.fstab)
            expand.assert_not_called()
        with patch.object(r.os, 'geteuid', return_value=0), patch.object(r, 'check_root'), patch.object(r, 'expand_root'), patch.object(r, 'configure_swap'):
            r.initialize(self.env, self.swap, self.fstab)
            r.initialize(self.env, self.swap, self.fstab)
        self.assertEqual(self.env.read_text().count('RESIZED=1'), 1)

    def test_active_swap_uses_explicit_show_columns(self):
        # util-linux 2.39.3 ignores a separate --output NAME selection.
        def command(*args):
            self.assertEqual(args, ('swapon', '--show=NAME', '--noheadings', '--raw'))
            return '/var/swap\n/dev/zram0'
        with patch.object(r, 'run', side_effect=command):
            self.assertTrue(r.active_swap(Path('/var/swap')))
            self.assertFalse(r.active_swap(Path('/var/swap-other')))

    @unittest.skipUnless(os.geteuid() == 0, 'swap ownership validation requires root')
    def test_swap_retry_and_duplicate_fstab(self):
        active = set()
        fail = True
        calls = []
        def command(*args, allowed=(0,)):
            calls.append(args[0])
            if args[0] == 'fallocate':
                with open(args[-1], 'r+b') as stream:
                    stream.truncate(int(args[2]))
            elif args[0] == 'blkid':
                return 'swap'
            elif args[0] == 'swapon':
                if args[1].startswith('--show'):
                    self.assertEqual(args, ('swapon', '--show=NAME', '--noheadings', '--raw'))
                    return '\n'.join(active)
                if fail:
                    raise RuntimeError('injected swapon failure')
                active.add(args[1])
            return ''
        with patch.object(r, 'run', side_effect=command), patch.object(r, 'SWAP_BYTES', 4096):
            with self.assertRaises(RuntimeError):
                r.configure_swap(self.swap, self.fstab)
            self.assertTrue(self.swap.exists())
            self.assertNotIn(f'{self.swap} none swap sw 0 0', self.fstab.read_text())
            fail = False
            # Recover a stale staging file and duplicate valid fstab entries.
            self.swap.with_name('.pynq-swap.tmp').write_text('interrupted')
            with self.fstab.open('a') as stream:
                stream.write((f'{self.swap} none swap sw 0 0\n') * 2)
            r.configure_swap(self.swap, self.fstab)
            r.configure_swap(self.swap, self.fstab)
        self.assertEqual(calls.count('mkswap'), 1)
        self.assertEqual(self.fstab.read_text().count(f'{self.swap} none swap sw 0 0'), 1)
        self.assertEqual(active, {str(self.swap)})


if __name__ == '__main__':
    unittest.main()
