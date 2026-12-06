#!/usr/bin/env python3
"""Read-only acceptance checks for a booted corrected SD25 image."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

DISK = '/dev/mmcblk0'
ROOT = DISK + 'p2'
BOOT = DISK + 'p1'
SWAP = '/var/swap'


def require(condition, message):
    if not condition:
        raise RuntimeError(message)
    print('PASS: ' + message, flush=True)


def run(*args):
    p = subprocess.run(args, text=True, capture_output=True,
                       env={**os.environ, 'LC_ALL': 'C'})
    if p.returncode:
        raise RuntimeError(f'{args[0]} exited {p.returncode}: {p.stderr.strip()}')
    return p.stdout.strip()


def properties(text):
    return dict(line.split('=', 1) for line in text.splitlines() if '=' in line)


def partition_geometry(table, disk_sectors, root_start, root_sectors, fs_info):
    require(table['label'] == 'dos' and table['unit'] == 'sectors' and
            table.get('sectorsize', 512) == 512, '512-byte MBR partition table')
    parts = table['partitions']
    require(len(parts) == 2 and [p['node'] for p in parts] == [BOOT, ROOT],
            'expected boot and root partition layout')
    boot, root = parts
    require(boot['start'] > 0 and boot['size'] > 0 and root['size'] > 0 and
            boot['start'] + boot['size'] <= root['start'],
            'valid, non-overlapping partition extents')
    require(root['start'] == root_start and root['size'] == root_sectors,
            'on-disk and kernel root geometry agree')
    require(0 <= disk_sectors - root_start - root_sectors < 2048,
            'root partition fills card within one alignment unit')
    match_count = re.search(r'^Block count:\s+(\d+)$', fs_info, re.M)
    match_size = re.search(r'^Block size:\s+(\d+)$', fs_info, re.M)
    require(match_count is not None and match_size is not None,
            'ext4 superblock geometry available')
    count, block = int(match_count[1]), int(match_size[1])
    require(block in (1024, 2048, 4096) and count > 0 and
            count == root_sectors * 512 // block,
            'ext4 uses the full root partition')


def configuration(environment, fstab, swaps):
    entries = [line for line in environment.splitlines()
               if re.match(r'^\s*(?:export\s+)?RESIZED\s*=', line)]
    require(entries == ['RESIZED=1'], 'one valid completion marker')
    rows = [line.split() for line in fstab.splitlines()
            if line.strip() and not line.lstrip().startswith('#')]
    swap_rows = [row for row in rows if row[0] == SWAP]
    require(swap_rows == [[SWAP, 'none', 'swap', 'sw', '0', '0']],
            'one persistent swap entry')
    boot_rows = [row for row in rows if len(row) >= 2 and row[1] == '/boot']
    require(len(boot_rows) == 1 and boot_rows[0][:3] == ['LABEL=PYNQ', '/boot', 'vfat'],
            'one persistent PYNQ boot mount')
    require(swaps.splitlines().count(SWAP) == 1, 'swap is active')


def active_swap_names():
    # The optional column argument belongs to --show on util-linux 2.39.3.
    return run('swapon', '--show=NAME', '--noheadings', '--raw')


def mount_matches(target, device, filesystem):
    source, kind = run('findmnt', '-n', '-o', 'SOURCE,FSTYPE',
                       '--mountpoint', target).split()
    return os.path.realpath(source) == device and kind == filesystem


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('variant', choices=['4GB', '8GB'])
    parser.add_argument('boot_sha256', help='SHA-256 of the approved matching SD25 BOOT.BIN')
    args = parser.parse_args()
    require(re.fullmatch(r'[a-fA-F0-9]{64}', args.boot_sha256) is not None,
            'valid expected boot firmware digest')
    require(os.geteuid() == 0, 'root access for read-only geometry checks')
    identity = Path('/proc/device-tree/chosen/pynq_board').read_bytes().rstrip(b'\0').decode('ascii')
    require(identity == 'AUP-ZU3-' + args.variant, 'matching board device-tree identity')
    require(mount_matches('/', ROOT, 'ext4'),
            'root mounted from SD ext4 partition')
    require(mount_matches('/boot', BOOT, 'vfat'),
            'boot mounted from SD FAT partition')
    require(run('blkid', '-p', '-s', 'LABEL', '-o', 'value', BOOT) == 'PYNQ',
            'matching PYNQ boot label')
    digest = hashlib.sha256(Path('/boot/BOOT.BIN').read_bytes()).hexdigest()
    require(digest == args.boot_sha256.lower(), 'exact approved boot firmware')
    print('BOOT_SHA256=' + digest)
    service = properties(run('systemctl', 'show', 'resizefs.service', '--no-pager',
                             '-p', 'Result', '-p', 'ExecMainStatus', '-p', 'ActiveState',
                             '-p', 'ExecMainStartTimestampMonotonic'))
    require(service.get('Result') == 'success' and service.get('ExecMainStatus') == '0' and
            service.get('ActiveState') == 'active' and
            int(service.get('ExecMainStartTimestampMonotonic', '0')) > 0,
            'first-boot service executed successfully this boot')
    journal = run('journalctl', '-b', '-u', 'resizefs.service', '--no-pager', '-o', 'cat')
    require('FIRST_BOOT_RESIZE=PASS' in journal.splitlines() and
            'SWAP=PASS' in journal.splitlines() and
            any(line.startswith('ROOT_EXPANSION=PASS ') for line in journal.splitlines()),
            'current boot has all initialization completion evidence')
    require(not any(line.startswith('FIRST_BOOT_RESIZE=FAIL') for line in journal.splitlines()),
            'no initialization failure in current boot journal')
    require(run('blockdev', '--getss', DISK) == '512', '512-byte logical SD sectors')
    sectors = int(run('blockdev', '--getsz', DISK))
    start = int(Path('/sys/class/block/mmcblk0p2/start').read_text())
    size = int(run('blockdev', '--getsz', ROOT))
    partition_geometry(json.loads(run('sfdisk', '--json', DISK))['partitiontable'], sectors,
                       start, size, run('dumpe2fs', '-h', ROOT))
    print(f'DISK_SECTORS={sectors} ROOT_START={start} ROOT_SECTORS={size}')
    configuration(Path('/etc/environment').read_text(), Path('/etc/fstab').read_text(),
                  active_swap_names())
    meta = Path(SWAP).lstat()
    require(stat.S_ISREG(meta.st_mode) and meta.st_uid == 0 and meta.st_nlink == 1 and
            stat.S_IMODE(meta.st_mode) == 0o600 and meta.st_size == 512 * 1024 * 1024,
            'swap file is root-owned, private and exactly 512 MiB')
    require(run('blkid', '-p', '-s', 'TYPE', '-o', 'value', SWAP) == 'swap',
            'swap file contains valid signature')
    machine_id = Path('/etc/machine-id').read_text().strip()
    require(re.fullmatch(r'[a-f0-9]{32}', machine_id) is not None and machine_id != '0' * 32,
            'machine identity initialized')
    print('MACHINE_ID_SHA256=' + hashlib.sha256(machine_id.encode()).hexdigest())
    print('FIRST_BOOT_RUNTIME_VERIFICATION=PASS')


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError) as error:
        sys.exit('FAIL: ' + str(error))
